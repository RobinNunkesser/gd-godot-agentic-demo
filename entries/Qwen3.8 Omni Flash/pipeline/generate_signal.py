#!/usr/bin/env python3
"""SIGNAL // DER LETZTE KANAL — deterministic soundtrack synthesis + FFT analysis.

Stage 1: additive/FM synthesis of a 72 s four-act broadcast signal (44.1 kHz stereo).
Stage 2: real FFT work on the rendered buffer — STFT spectral flux (onset), band-passed
         kick/snare envelopes and broadband RMS — exported as a downsampled timeline the
         Godot director samples at runtime.

No external assets, no network. Pure numpy/scipy. Deterministic (fixed seed).

Run:  python3 pipeline/generate_signal.py
"""

from __future__ import annotations

import json
import struct
from pathlib import Path

import numpy as np
from scipy.signal import butter, lfilter, sosfiltfilt

SR = 44_100
DURATION = 72.0
N = int(SR * DURATION)
SEED = 20_261_208

ACT_LEN = 18.0
ACTS = [
    {"start_sec": 0.0, "name": "01 // TRAEGERVERLUST", "palette": "carrier-amber"},
    {"start_sec": 18.0, "name": "02 // SYNC-ERFASSUNG", "palette": "cyan-lock"},
    {"start_sec": 36.0, "name": "03 // VOLLPROGRAMM", "palette": "magenta-drive"},
    {"start_sec": 54.0, "name": "04 // AUSSTRAHLUNGSENDE", "palette": "collapse-white"},
]

# Analysis grid: 72 Hz -> exactly 5184 frames over 72 s (one per video frame at 72 fps).
ANALYSIS_FPS = 72.0
FRAMES = int(round(DURATION * ANALYSIS_FPS))

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"
WAV_PATH = OUT_DIR / "last_channel.wav"
TIMELINE_PATH = OUT_DIR / "timeline.json"

TAU = 2.0 * np.pi
t_axis = np.arange(N) / SR


# --------------------------------------------------------------------------- helpers
def _rng() -> np.random.Generator:
    return np.random.default_rng(SEED)


def osc(freq: float | np.ndarray, phase0: float = 0.0) -> np.ndarray:
    """Unit-amplitude oscillator; scalar freq is constant, array freq is phase-integrated."""
    f = np.asarray(freq, dtype=np.float64)
    if f.ndim == 0:
        return np.sin(TAU * float(f) * t_axis + phase0)
    return np.sin(TAU * np.cumsum(f) / SR + phase0)


def env_ad(n_attack: int, n_decay: int, curve: float = 1.0) -> np.ndarray:
    a = np.linspace(0.0, 1.0, n_attack, endpoint=False) ** curve
    d = np.linspace(1.0, 0.0, n_decay, endpoint=False) ** curve
    return np.concatenate([a, d])


def place(buf: np.ndarray, sig: np.ndarray, start: int, gain: float = 1.0) -> None:
    s = max(0, int(start))
    e = min(buf.size, s + sig.size)
    if e > s:
        buf[s:e] += sig[: e - s] * gain


def one_shot(f0: float, amp: float, atk_ms: float, dec_ms: float,
             noise: float = 0.0, sweep: float = 0.0, curve: float = 4.0) -> np.ndarray:
    """Exponential-decay percussive voice: pitch-swept sine + optional transient noise."""
    n = int(SR * dec_ms / 1000.0)
    tt = np.arange(n) / SR
    na = max(1, int(SR * atk_ms / 1000.0))
    e = np.exp(-tt * curve)
    e[:na] *= np.linspace(0.0, 1.0, na) ** 2
    freq = f0 * (1.0 + sweep * e)
    ph = TAU * np.cumsum(freq) / SR
    body = np.sin(ph) + 0.35 * np.sin(2.0 * ph) * e
    if noise > 0.0:
        body = body + noise * _rng().standard_normal(n) * np.exp(-tt * curve * 3.0)
    return body * amp


def fm_voice(carrier: float, ratio: float, index: float, dec_ms: float,
             amp: float, vib_hz: float = 5.5, vib_depth: float = 0.0) -> np.ndarray:
    n = int(SR * dec_ms / 1000.0)
    tt = np.arange(n) / SR
    e = np.exp(-tt * (3.0 / (dec_ms / 1000.0)) / 6.0)
    na = max(1, int(SR * 0.004))
    e[:na] *= np.linspace(0.0, 1.0, na)
    mod = np.sin(TAU * carrier * ratio * tt + index * np.sin(TAU * carrier * tt))
    if vib_hz > 0:
        mod = np.sin(TAU * (carrier * ratio + vib_depth * np.sin(TAU * vib_hz * tt)) * tt
                     + index * np.sin(TAU * carrier * tt))
    return mod * e * amp


def noise_burst(dec_ms: float, amp: float, attack_ms: float = 1.0,
                tilt: float = 0.0) -> np.ndarray:
    n = int(SR * dec_ms / 1000.0)
    tt = np.arange(n) / SR
    x = _rng().standard_normal(n)
    if tilt != 0.0:
        x = np.cumsum(x) * tilt + x
    e = np.exp(-tt * (3.0 / (dec_ms / 1000.0)) / 4.0)
    na = max(1, int(SR * attack_ms / 1000.0))
    e[:na] *= np.linspace(0.0, 1.0, na)
    return x / (np.max(np.abs(x)) + 1e-9) * e * amp


def _comb(x: np.ndarray, delay: int, gain: float) -> np.ndarray:
    """Feedback comb via IIR: y[n] = x[n] + gain * y[n-delay]."""
    a = np.zeros(delay + 1)
    a[0] = 1.0
    a[delay] = -gain
    return lfilter(np.ones(1), a, x)


def _allpass(x: np.ndarray, delay: int, gain: float) -> np.ndarray:
    """Schroeder allpass: y[n] = -g x[n] + x[n-d] + g y[n-d]."""
    b = np.zeros(delay + 1)
    b[0] = -gain
    b[delay] = 1.0
    a = np.zeros(delay + 1)
    a[0] = 1.0
    a[delay] = -gain
    return lfilter(b, a, x)


def simple_reverb(x: np.ndarray, predelay_ms: float = 23.0,
                  feedback: float = 0.62, tone: float = 0.92) -> np.ndarray:
    """Schroeder-style comb/allpass cascade — vectorised with lfilter, genuinely spacious."""
    pd = int(SR * predelay_ms / 1000.0)
    x = np.concatenate([np.zeros(pd), x])
    y = np.zeros_like(x)
    for i, (comb_ms, gain) in enumerate(((31.0, 1.0), (47.0, 0.86), (67.0, 0.74), (97.0, 0.63))):
        c = int(SR * comb_ms / 1000.0)
        y += _comb(x, c, gain * feedback) * (tone ** i)
    for ap_ms, g in ((5.0, 0.5), (1.7, 0.5)):
        y = _allpass(y, int(SR * ap_ms / 1000.0), g)
    y = y[pd: pd + x.size - pd]
    return y / 4.0


# --------------------------------------------------------------------------- stage 1
def synth_act1_carrier() -> tuple[np.ndarray, np.ndarray]:
    """Loss of carrier: dial tone, drifting hum, tuning noise, a single lonely ping."""
    L = np.zeros(N)
    R = np.zeros(N)

    # 350 Hz + 440 Hz dial tone, amplitude-fluttering like an unstable line
    flutter = 0.55 + 0.45 * np.sin(TAU * 0.7 * t_axis) * np.sin(TAU * 0.13 * t_axis)
    tone = (osc(350.0) + 0.8 * osc(440.0, 0.7)) * 0.16 * flutter
    gate = np.clip((t_axis - 0.6) * 3.0, 0.0, 1.0) * np.clip((9.5 - t_axis) * 0.8, 0.0, 1.0)
    tone *= gate
    place(L, tone, 0, 1.0)
    place(R, np.roll(tone, int(0.0009 * SR)), 0, 1.0)

    # mains hum 50 Hz with odd harmonics, slow beat between two channels
    hum = np.zeros(N)
    for k, a in ((1, 1.0), (3, 0.42), (5, 0.2), (7, 0.11)):
        hum += a * osc(50.0 * k, 0.3 * k)
    hum *= 0.05 * (0.6 + 0.4 * np.sin(TAU * 0.21 * t_axis))
    place(L, hum, 0, 1.0)
    place(R, hum * 0.9, 0, 1.0)

    # analogue tuning noise, band-limited by simple smoothing
    hiss = _rng().standard_normal(N) * 0.055
    kernel = np.hanning(9)
    kernel /= kernel.sum()
    hiss_s = np.convolve(hiss, kernel, mode="same")
    swell = np.clip(t_axis / 6.0, 0.0, 1.0) * np.clip((18.0 - t_axis) / 3.0, 0.0, 1.0)
    place(L, hiss_s * swell, 0, 1.0)
    place(R, np.roll(hiss_s, int(0.0014 * SR)) * swell, 0, 1.0)

    # descending radar pings (FM pairs) that "search" the band
    for i, start in enumerate((2.2, 4.4, 6.9, 9.6, 12.1, 14.8, 16.4)):
        n = int(SR * 0.9)
        tt = np.arange(n) / SR
        f = 1400.0 - 180.0 * i + 260.0 * np.exp(-tt * 6.0)
        ping = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-tt * 5.0) * 0.11
        pan = 0.5 + 0.5 * np.sin(i * 1.7)
        place(L, ping, int(start * SR), 1.0 - pan * 0.6)
        place(R, ping, int(start * SR), 1.0 - (1.0 - pan) * 0.6)

    # rising tuning sweep into act 2
    n = int(SR * 3.2)
    tt = np.arange(n) / SR
    sweep_f = 180.0 * np.exp(tt * np.log(2600.0 / 180.0) / (tt[-1]))
    sw = np.sin(TAU * np.cumsum(sweep_f) / SR) * np.linspace(0.0, 0.1, n) ** 1.5
    sw *= np.exp(-tt * 0.6)
    place(L, sw, int((18.0 - 3.2) * SR), 1.0)
    place(R, sw, int((18.0 - 3.2) * SR), 0.9)
    return L, R


def synth_act2_sync() -> np.ndarray:
    """Sync acquisition: four-on-the-floor kick, hats, sub bass, FM bell arpeggio."""
    x = np.zeros(N)
    beat = 60.0 / 120.0  # grid-exact at 72 fps: 0.5 s per beat = 36 frames, 9 bars per act
    start = 18.0
    steps = int(ACT_LEN / beat * 2)  # eighth notes

    for s in range(steps):
        at = start + s * beat / 2.0
        if at >= 36.0:
            break
        bar = s // 8
        pos = s % 8
        prog = min(1.0, (at - start) / 9.0)

        if pos % 2 == 0:  # quarter notes
            kick = one_shot(58.0 + 6.0 * np.sin(bar), 0.62 * (0.5 + 0.5 * prog),
                            1.0, 300.0, noise=0.05 * prog, sweep=5.0, curve=9.0)
            place(x, kick, int(at * SR), 1.0)
        if pos in (3, 7) and bar >= 1:
            sn = noise_burst(190.0, 0.30 * prog, attack_ms=0.6, tilt=0.35)
            place(x, sn, int(at * SR), 1.0)
        if bar >= 1:
            hat = noise_burst(46.0, 0.13 * prog, attack_ms=0.3, tilt=-0.1)
            place(x, hat, int(at * SR), 1.0)

        # sub bass following a i-VI-III-VII line in A minor
        roots = (55.0, 73.42, 82.41, 61.74)
        f = roots[bar % 4]
        if pos % 2 == 1:
            f *= 2.0
        n = int(SR * beat * 0.62)
        tt = np.arange(n) / SR
        e = np.exp(-tt * 4.0)
        na = max(1, int(SR * 0.006))
        e[:na] *= np.linspace(0.0, 1.0, na)
        bass = (np.sin(TAU * f * tt) + 0.4 * np.sin(2 * TAU * f * tt) * e) * 0.30 * prog
        place(x, bass, int(at * SR), 1.0)

        # FM bell arpeggio, enters after two bars
        if bar >= 2:
            scale = (440.0, 523.25, 659.25, 783.99, 880.0, 1046.5)
            note = scale[(s * 3 + bar) % len(scale)]
            bell = fm_voice(note, 3.0, 2.4 - 1.6 * prog, 620.0, 0.13 * prog)
            place(x, bell, int(at * SR), 1.0)

    # vertical-integration pulse: a short broadband burst on every bar line
    for bar in range(int(ACT_LEN / (beat * 4)) + 1):
        at = start + bar * beat * 4.0
        if at >= 36.0:
            break
        vi = noise_burst(120.0, 0.10, attack_ms=0.4)
        place(x, vi, int(at * SR), 1.0)
    return x


def synth_act3_program() -> np.ndarray:
    """Full programme: driving breakbeat, saw pad with stereo chorus, acid lead, claps."""
    x = np.zeros(N)
    beat = 60.0 / 135.0  # grid-exact at 72 fps: quarter = 32 frames, sixteenth = 8
    start = 36.0
    steps = int(ACT_LEN / beat * 4)  # sixteenth notes

    # 135 BPM driving pattern on a strict 16-step bar so the beat grid stays exact:
    # kick on every quarter plus a push, clap on the backbeats, hats on the eighths.
    kick_pat = (0, 4, 8, 12, 14)
    snare_pat = (4, 12)
    for s in range(steps):
        at = start + s * beat / 4.0
        if at >= 54.0:
            break
        bar = s // 16
        pos = s % 16
        drive = min(1.0, 0.55 + (at - start) / 14.0)

        if pos in kick_pat:
            k = one_shot(52.0 + 4.0 * (pos % 5), 0.66 * drive, 0.8, 260.0,
                         noise=0.04, sweep=6.0, curve=11.0)
            place(x, k, int(at * SR), 1.0)
        if pos in snare_pat:
            sn = noise_burst(210.0, 0.34 * drive, attack_ms=0.5, tilt=0.45)
            place(x, sn, int(at * SR), 1.0)
            place(x, noise_burst(150.0, 0.22 * drive, 0.4), int(at * SR) + int(0.012 * SR), 1.0)
        if pos % 2 == 0:
            hat = noise_burst(38.0, 0.11 * drive, 0.3, tilt=-0.15)
            place(x, hat, int(at * SR), 1.0)
        if pos in (6, 14):
            ride = noise_burst(320.0, 0.07 * drive, 0.5, tilt=0.1)
            place(x, ride, int(at * SR), 1.0)

        # acid line: resonant-ish FM with a cutoff-like amplitude envelope
        seq = (110.0, 110.0, 164.81, 110.0, 220.0, 146.83, 110.0, 329.63)
        f = seq[pos % 8] * (1.0 + 0.5 * (bar % 2))
        n = int(SR * beat / 4 * 1.6)
        tt = np.arange(n) / SR
        e = np.exp(-tt * 7.0)
        idx = 6.0 * np.exp(-tt * 9.0) + 0.6
        acid = np.sin(TAU * f * tt + idx * np.sin(TAU * f * 2.0 * tt)) * 0.17 * drive
        place(x, acid, int(at * SR), 1.0)

    # saw pad on Am9 / Fmaj9 / Cmaj9 / G6, stereo-detuned with vibrato
    chords = (
        (220.0, 261.63, 329.63, 392.0, 493.88),
        (174.61, 220.0, 261.63, 349.23, 440.0),
        (261.63, 329.63, 392.0, 493.88, 587.33),
        (196.0, 246.94, 293.66, 392.0, 440.0),
    )
    pad_len = ACT_LEN / len(chords)
    for c, chord in enumerate(chords):
        at = start + c * pad_len
        n = int(SR * (pad_len + 1.2))
        tt = np.arange(n) / SR
        e = np.ones(n)
        na = int(SR * 1.1)
        nd = int(SR * 1.2)
        e[:na] = np.linspace(0.0, 1.0, na) ** 2
        e[-nd:] = np.linspace(1.0, 0.0, nd) ** 1.5
        voice = np.zeros(n)
        for i, f in enumerate(chord):
            vib = 1.0 + 0.004 * np.sin(TAU * (4.7 + i * 0.3) * tt)
            ph = TAU * np.cumsum(f * vib) / SR
            saw = 2.0 * (ph / TAU - np.floor(0.5 + ph / TAU))
            voice += saw / len(chord)
        voice *= e * 0.16
        place(x, voice, int(at * SR), 1.0)

    # riser into act 4
    n = int(SR * 2.6)
    tt = np.arange(n) / SR
    f = 200.0 * np.exp(tt * np.log(6000.0 / 200.0) / tt[-1])
    riser = np.sin(TAU * np.cumsum(f) / SR) * np.linspace(0.0, 0.14, n) ** 2
    riser += noise_burst(2600.0, 0.09, attack_ms=2200.0, tilt=0.2)
    place(x, riser, int((54.0 - 2.6) * SR), 1.0)
    return x


def synth_act4_collapse() -> tuple[np.ndarray, np.ndarray]:
    """Transmission collapse: impact, descending master sweep, granular stutter, whiteout."""
    L = np.zeros(N)
    R = np.zeros(N)
    start = 54.0

    boom = one_shot(41.0, 0.85, 1.0, 2400.0, noise=0.30, sweep=2.2, curve=1.6)
    place(L, boom, int(start * SR), 1.0)
    place(R, boom, int(start * SR), 0.95)

    # descending "sign-off" sweep, detuned across channels
    n = int(SR * 6.5)
    tt = np.arange(n) / SR
    for chan, f_hi, f_lo, gain in ((L, 3600.0, 70.0, 1.0), (R, 3480.0, 68.0, 0.9)):
        f = f_hi * np.exp(tt * np.log(f_lo / f_hi) / tt[-1])
        vib = 1.0 + 0.02 * np.sin(TAU * 6.2 * tt)
        sw = np.sin(TAU * np.cumsum(f * vib) / SR) * 0.16
        sw *= np.exp(-tt * 0.35) * np.minimum(1.0, tt * 6.0)
        place(chan, sw, int((start + 0.4) * SR), gain)

    # granular stutter: the signal breaks into shrinking copies of itself
    rng = np.random.default_rng(SEED + 7)
    at = start + 1.2
    grain = 0.34
    while at < 66.0:
        n = int(SR * grain)
        g = rng.standard_normal(n)
        tt = np.arange(n) / SR
        carrier = 900.0 * (1.0 + 0.4 * np.sin(at * 3.1))
        g = (np.sin(TAU * carrier * tt) * 0.5 + g * 0.5) * np.exp(-tt * 9.0) * 0.16
        pan = rng.random()
        place(L, g, int(at * SR), 1.0 - pan * 0.7)
        place(R, g, int(at * SR), 1.0 - (1.0 - pan) * 0.7)
        at += grain + 0.05 + 0.30 * (at - start) / 12.0
        grain *= 0.90

    # whiteout: full-band noise bloom, then the carrier dies
    n = int(SR * 8.0)
    tt = np.arange(n) / SR
    bloom = rng.standard_normal(n)
    shape = np.sin(np.pi * np.clip(tt / 7.4, 0.0, 1.0)) ** 1.4
    bloom = bloom * shape * 0.20
    place(L, bloom, int(62.0 * SR), 1.0)
    place(R, np.roll(bloom, int(0.0011 * SR)), int(62.0 * SR), 1.0)

    # final 50 Hz hum fade-out — the amplifier going cold
    n2 = N - int(66.0 * SR)
    tt2 = np.arange(n2) / SR + 66.0
    hum = (osc(50.0)[:n2] + 0.3 * osc(150.0)[:n2]) * 0.05
    hum *= np.exp(-(tt2 - 66.0) * 1.4)
    place(L, hum, 66 * SR, 1.0)
    place(R, hum, 66 * SR, 0.85)
    return L, R


def render_track() -> tuple[np.ndarray, np.ndarray]:
    a1L, a1R = synth_act1_carrier()
    a2 = synth_act2_sync()
    a3 = synth_act3_program()
    a4L, a4R = synth_act4_collapse()

    L = a1L + a4L
    R = a1R + a4R

    # music bed gets a shared reverb send so the acts sit in one room
    bed = a2 + a3
    wet = simple_reverb(bed * 0.5 + np.roll(bed, int(0.011 * SR)) * 0.5,
                        predelay_ms=27.0, feedback=0.60, tone=0.93)
    send = np.clip((np.arange(N) / SR - 18.0) / 6.0, 0.0, 1.0)
    send *= np.clip((60.0 - np.arange(N) / SR) / 6.0, 0.0, 1.0)
    wet *= send * 0.55
    L += wet
    R += np.roll(wet, int(0.017 * SR))

    return L, R


def soft_clip(x: np.ndarray, drive: float = 1.25) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def write_wav(path: Path, L: np.ndarray, R: np.ndarray) -> None:
    data = np.stack([L, R], axis=1)
    peak = float(np.max(np.abs(data)))
    if peak > 0.999:
        data = data / peak * 0.999
    pcm = (data * 32767.0).astype("<i2")
    n_frames = pcm.shape[0]
    byte_rate = SR * 4
    header = struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF", 36 + n_frames * 4, b"WAVE",
        b"fmt ", 16, 1, 2, SR, byte_rate, 4, 16,
        b"data", n_frames * 4,
    )
    path.write_bytes(header + pcm.tobytes())


# --------------------------------------------------------------------------- stage 2
def analyse(L: np.ndarray, R: np.ndarray) -> dict:
    mono = (L + R) * 0.5
    hop = SR / ANALYSIS_FPS
    win = 1024
    hann = np.hanning(win)

    # --- STFT magnitude spectrogram (real FFT work, not a guess) -----------------
    n_frames = FRAMES
    pad = win // 2
    xp = np.concatenate([np.zeros(pad), mono, np.zeros(pad + win)])
    idx = np.arange(n_frames)
    starts = (idx * hop).astype(int)
    frames = xp[starts[:, None] + np.arange(win)] * hann
    spec = np.fft.rfft(frames)
    mag = np.abs(spec)
    freqs = np.fft.rfftfreq(win, 1.0 / SR)

    # spectral flux -> onset curve (log-compressed, adaptive median thresholding)
    log_mag = np.log1p(mag * 8.0)
    flux = np.zeros(n_frames)
    flux[1:] = np.maximum(log_mag[1:] - log_mag[:-1], 0.0).sum(axis=1)
    k = 3
    med = np.array([np.median(flux[max(0, i - k): i + k + 1]) for i in range(n_frames)])
    thresh = med * 1.25 + 1e-6
    novelty = np.maximum(flux - thresh, 0.0)
    novelty /= float(np.percentile(novelty, 99.5)) + 1e-9
    onset = np.clip(novelty, 0.0, 1.0)

    # --- band energies from the spectrogram -------------------------------------
    # Per-band robust scaling (99.5th percentile) instead of a single global max:
    # otherwise one loud collapse transient in act 4 flattens every other act.
    def band(lo: float, hi: float, power: float = 1.0) -> np.ndarray:
        m = (freqs >= lo) & (freqs < hi)
        e = mag[:, m].sum(axis=1)
        ref = float(np.percentile(e, 99.5)) + 1e-9
        return np.clip(e / ref, 0.0, 1.6) ** power

    def band_flux(lo: float, hi: float) -> np.ndarray:
        """Rectified spectral change inside a band: measures transients, not sustain.

        The snare and hat bands are full of sustained pad/acid energy, so absolute
        magnitude there tracks loudness rather than hits. Differencing the band
        spectrum isolates the attack of a drum hit instead.
        """
        m = (freqs >= lo) & (freqs < hi)
        e = mag[:, m].sum(axis=1)
        d = np.zeros_like(e)
        d[1:] = np.maximum(e[1:] - e[:-1], 0.0)
        ref = float(np.percentile(d, 99.5)) + 1e-9
        return np.clip(d / ref, 0.0, 1.6)

    kick_raw = band(28.0, 105.0, 1.2)
    snare_raw = band_flux(1800.0, 4200.0)
    hat_raw = band_flux(7000.0, 14000.0)

    # Rectified low-band increase: the cleanest kick-transient carrier, used only by
    # the beat tracker below (the shaped kick_raw drives the visuals).
    kick_delta = band_flux(28.0, 110.0)
    rms_raw = np.sqrt((frames ** 2).mean(axis=1))
    rms_raw = rms_raw / (float(np.percentile(rms_raw, 99.5)) + 1e-9)

    # --- time-domain transient shaping (attack/release envelopes) ---------------
    # release is expressed in frames of decay, matching the 72 Hz analysis grid.
    def shape(env: np.ndarray, attack: int, release: float) -> np.ndarray:
        out = np.zeros_like(env)
        peak = 0.0
        for i in range(env.size):
            peak = max(env[i], peak - release)
            out[i] = peak
        a = np.ones(attack) / attack
        return np.convolve(out, a, mode="same")

    kick = shape(kick_raw, 2, 0.030)
    snare = shape(snare_raw, 3, 0.024)
    hat = shape(hat_raw, 2, 0.035)
    rms = shape(rms_raw, 6, 0.012)
    onset_s = shape(onset, 2, 0.045)

    # Reference level for the transient curves is taken from the rhythmic bed (acts
    # 2-3), not from the whole track: act 4's whiteout is deliberately louder, and
    # normalising against it would flatten the very beats the choreography rides on.
    bed_slice = slice(int(18.0 * ANALYSIS_FPS), int(54.0 * ANALYSIS_FPS))

    def norm(v: np.ndarray, use_bed_reference: bool = False) -> np.ndarray:
        src = v[bed_slice] if use_bed_reference else v
        ref = float(np.percentile(src, 99.5)) + 1e-9
        return np.round(np.clip(v / ref, 0.0, 1.0), 4)

    # --- detected tempo (phase-aware comb score, estimated per rhythmic act) -----
    # Acts 1 and 4 are arrhythmic, so the tracker only sees the two groove acts, and
    # they run at different tempi -- averaging them would be meaningless.
    # Plain autocorrelation and modal peak spacing both failed here: the sub bass
    # shares the kick band and the master filter delays the first hit, so a fixed
    # grid misses the downbeat. Each candidate BPM therefore searches its own phase
    # and is scored on the squared kick envelope its grid lands on.
    def estimate_bpm(segment: np.ndarray) -> float:
        x = np.maximum(segment - np.percentile(segment, 50) * 0.55, 0.0) ** 2.0
        best_bpm, best_score = 0.0, 0.0
        for candidate in range(70, 181):
            period = 60.0 * ANALYSIS_FPS / candidate
            score = 0.0
            for offset in np.arange(0.0, period, period / 6.0):
                slots = np.arange(offset, segment.size, period)
                slots = slots[slots >= 1]
                if slots.size < 3:
                    continue
                score = max(score, float(x[slots.astype(int)].mean()))
            if score > best_score:
                best_score, best_bpm = score, float(candidate)
        return best_bpm

    act_bpm: list[float] = []
    for spec_act in ACTS:
        a = int(spec_act["start_sec"] * ANALYSIS_FPS)
        b = int((spec_act["start_sec"] + ACT_LEN) * ANALYSIS_FPS)
        seg = kick[a:b]
        rhythmic = spec_act["name"].startswith(("02", "03"))
        act_bpm.append(estimate_bpm(seg) if rhythmic else 0.0)
    bpm = max(act_bpm, key=lambda v: v) if act_bpm else 0.0

    # --- spectral centroid per frame (drives the CRT chroma wobble) -------------
    centroid = (mag * freqs).sum(axis=1) / (mag.sum(axis=1) + 1e-9)
    centroid = centroid / (float(np.percentile(centroid, 99.5)) + 1e-9)

    # --- drop / peak markers ----------------------------------------------------
    # Local maxima of the onset novelty, de-duplicated inside a six-frame window.
    peaks: list[int] = []
    for i in range(2, onset_s.size - 2):
        if onset_s[i] > 0.30 and onset_s[i] >= onset_s[i - 1] and onset_s[i] > onset_s[i + 1]:
            if not peaks or (i - peaks[-1]) > ANALYSIS_FPS * 0.14:
                peaks.append(i)
    peak_frames = [int(p) for p in peaks[:160]]

    return {
        "analysis_fps": ANALYSIS_FPS,
        "frame_count": n_frames,
        "detected_bpm": bpm,
        "act_bpm": act_bpm,
        "window": win,
        "spectral_bins": int(mag.shape[1]),
        "rms_curve": norm(rms, True).tolist(),
        "kick_env": norm(kick, True).tolist(),
        "snare_env": norm(snare, True).tolist(),
        "hat_env": norm(hat, True).tolist(),
        "onset_env": norm(onset_s, True).tolist(),
        "centroid_env": norm(centroid).tolist(),
        "peak_frames": peak_frames,
        "acts": ACTS,
        "duration_sec": DURATION,
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print(f"[signal] synthesising {DURATION:.1f}s @ {SR} Hz (seed={SEED}) ...")
    L, R = render_track()
    L = soft_clip(L, 1.22)
    R = soft_clip(R, 1.22)

    # master DC-block + air-band trim, then brick-wall safe headroom
    sos = butter(3, [30.0, SR * 0.48], btype="band", fs=SR, output="sos")
    L = sosfiltfilt(sos, L, axis=0)
    R = sosfiltfilt(sos, R, axis=0)
    peak = max(float(np.max(np.abs(L))), float(np.max(np.abs(R))))
    if peak > 0.98:
        L *= 0.98 / peak
        R *= 0.98 / peak

    write_wav(WAV_PATH, L.astype(np.float32), R.astype(np.float32))
    print(f"[signal] wrote {WAV_PATH.name} ({WAV_PATH.stat().st_size / 1e6:.2f} MB)")

    print("[signal] running STFT beat/onset analysis ...")
    timeline = analyse(L, R)
    TIMELINE_PATH.write_text(json.dumps(timeline, separators=(",", ":")))
    print(
        "[signal] timeline: {frames} frames @ {fps} Hz, detected {bpm} BPM, "
        "{bins} FFT bins, {peaks} onset peaks".format(
            frames=timeline["frame_count"], fps=timeline["analysis_fps"],
            bpm=timeline["detected_bpm"], bins=timeline["spectral_bins"],
            peaks=len(timeline["peak_frames"]),
        )
    )
    print(f"[signal] wrote {TIMELINE_PATH.name} ({TIMELINE_PATH.stat().st_size / 1e3:.0f} kB)")


if __name__ == "__main__":
    main()
