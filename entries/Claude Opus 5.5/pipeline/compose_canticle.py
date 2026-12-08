#!/usr/bin/env python3
"""ORBITAL CANTICLE -- deterministic score-to-audio synthesizer + sync timeline exporter.

Everything you hear is synthesized here from a symbolic score with plain numpy
(no samples, no soundfonts). Because the score is known, the timeline does not
need to *guess* beats via onset detection: every kick, snare, hat, chord change
and lead note is exported with sample-exact timing. On top of that, the rendered
mix is analysed with an STFT to obtain 60 fps RMS / low / mid / high envelopes.

Usage (from anywhere):
    python3 compose_canticle.py
Outputs:
    ../assets/audio/canticle.mp3     (via ffmpeg / libmp3lame)
    ../assets/audio/timeline.json
"""
from __future__ import annotations

import json
import os
import subprocess
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.normpath(os.path.join(HERE, "..", "assets", "audio"))

SR = 44100
BPM = 120.0
BEAT = 60.0 / BPM  # 0.5 s
BAR = 4 * BEAT  # 2.0 s
NBARS = 36
DUR = NBARS * BAR  # 72 s
N = int(SR * DUR)
ENV_FPS = 60.0

rng = np.random.default_rng(5_5)

ACTS = [
    {"id": 0, "name": "I · IGNITION", "start": 0.0, "end": 16.0},
    {"id": 1, "name": "II · LATTICE", "start": 16.0, "end": 32.0},
    {"id": 2, "name": "III · CANTICLE", "start": 32.0, "end": 48.0},
    {"id": 3, "name": "IV · SUPERNOVA", "start": 48.0, "end": 64.0},
    {"id": 4, "name": "CODA", "start": 64.0, "end": 72.0},
]

# --------------------------------------------------------------------------- score
CHORDS = {
    "Dm": ([50, 53, 57, 62], 38),
    "Bb": ([46, 53, 58, 62], 34),
    "F": ([53, 57, 60, 65], 41),
    "C": ([48, 55, 60, 64], 36),
    "Gm": ([55, 58, 62, 67], 43),
    "A": ([57, 61, 64, 69], 45),
}
# one chord per 2 bars (4 s)
PROGRESSION = (
    ["Dm", "Bb", "F", "C"]  # act I   bars 0-7
    + ["Dm", "Bb", "F", "C"]  # act II  bars 8-15
    + ["Dm", "Bb", "F", "C"]  # act III bars 16-23
    + ["Dm", "Bb", "Gm", "A"]  # act IV  bars 24-31
    + ["Dm", "Dm"]  # coda    bars 32-35
)

# (bar, beat_in_bar, midi, dur_beats)
LEAD_A = [
    (16, 0, 69, 1.5), (16, 1.5, 65, 0.5), (16, 2, 74, 2),
    (17, 0, 72, 1), (17, 1, 69, 1), (17, 2, 65, 1), (17, 3, 64, 1),
    (18, 0, 74, 1.5), (18, 1.5, 77, 0.5), (18, 2, 74, 1), (18, 3, 70, 1),
    (19, 0, 69, 3),
    (20, 0, 72, 1.5), (20, 1.5, 69, 0.5), (20, 2, 77, 2),
    (21, 0, 76, 1), (21, 1, 74, 1), (21, 2, 72, 2),
    (22, 0, 76, 1.5), (22, 1.5, 79, 0.5), (22, 2, 76, 1), (22, 3, 72, 1),
    (23, 0, 74, 2), (23, 2, 76, 1), (23, 3, 69, 1),
]
LEAD_B = [
    (24, 0, 74, 1), (24, 1, 69, 0.5), (24, 1.5, 74, 0.5), (24, 2, 77, 1), (24, 3, 76, 1),
    (25, 0, 74, 1.5), (25, 1.5, 72, 0.5), (25, 2, 69, 2),
    (26, 0, 74, 1), (26, 1, 77, 1), (26, 2, 82, 1.5), (26, 3.5, 81, 0.5),
    (27, 0, 77, 3), (27, 3, 74, 1),
    (28, 0, 79, 1), (28, 1, 82, 1), (28, 2, 86, 2),
    (29, 0, 84, 1), (29, 1, 82, 1), (29, 2, 79, 2),
    (30, 0, 81, 1.5), (30, 1.5, 85, 0.5), (30, 2, 88, 2),
    (31, 0, 85, 1), (31, 1, 81, 1), (31, 2, 76, 1), (31, 3, 73, 1),
    (32, 0, 74, 6),
]


def bt(bar: float, beat: float = 0.0) -> float:
    return bar * BAR + beat * BEAT


def midi_hz(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69.0) / 12.0)


# --------------------------------------------------------------------------- helpers
def place(buf: np.ndarray, sig: np.ndarray, t: float, gain: float = 1.0, pan: float = 0.0) -> None:
    """Mix a mono (n,) or stereo (2,n) signal into buf at time t."""
    i = int(round(t * SR))
    if i >= N or i < 0:
        return
    if sig.ndim == 1:
        ang = (pan + 1.0) * np.pi / 4.0
        sig = np.stack([sig * np.cos(ang), sig * np.sin(ang)]) * np.sqrt(2.0)
    j = min(N, i + sig.shape[1])
    buf[:, i:j] += sig[:, : j - i] * gain


def interp_curve(points: list[tuple[float, float]], times: np.ndarray) -> np.ndarray:
    xs, ys = zip(*points)
    return np.interp(times, xs, ys)


def saw(phase: np.ndarray) -> np.ndarray:
    return 2.0 * (phase % 1.0) - 1.0


def stft_filter(x: np.ndarray, gain_fn, win: int = 2048, hop: int = 512) -> np.ndarray:
    """Time-varying spectral filter. gain_fn(frame_times[F,1], freqs[1,B]) -> gains[F,B]."""
    n = len(x)
    w = np.sqrt(np.hanning(win + 1)[:-1]).astype(np.float32)
    pad = np.concatenate([np.zeros(win, np.float32), x.astype(np.float32), np.zeros(win, np.float32)])
    nf = (len(pad) - win) // hop + 1
    idx = np.arange(win)[None, :] + hop * np.arange(nf)[:, None]
    frames = pad[idx] * w
    spec = np.fft.rfft(frames, axis=1)
    freqs = np.fft.rfftfreq(win, 1.0 / SR)[None, :]
    ft = ((np.arange(nf) * hop + win / 2 - win) / SR)[:, None]
    spec *= gain_fn(ft, freqs).astype(np.float32)
    out_frames = np.fft.irfft(spec, n=win, axis=1).astype(np.float32) * w
    out = np.zeros(len(pad), np.float32)
    for k in range(nf):
        out[k * hop : k * hop + win] += out_frames[k]
    out /= 1.5  # sqrt-hann^2 at 75 % overlap sums to 1.5
    return out[win : win + n]


def lowpass_fn(cut_points, order: float = 2.0):
    def g(ft, f):
        c = interp_curve(cut_points, ft[:, 0])[:, None]
        return 1.0 / np.sqrt(1.0 + (f / c) ** (2 * order))

    return g


def fft_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n = len(x) + len(ir) - 1
    nfft = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)
    return y[: len(x)]


# --------------------------------------------------------------------------- instruments
def kick() -> np.ndarray:
    t = np.arange(int(0.55 * SR)) / SR
    f = 43.0 + 115.0 * np.exp(-t * 26.0) + 280.0 * np.exp(-t * 180.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 5.2)
    click = rng.standard_normal(len(t)) * np.exp(-t * 420.0) * 0.35
    return np.tanh(1.8 * (body + click)) * 0.95


def snare() -> np.ndarray:
    t = np.arange(int(0.38 * SR)) / SR
    tone = np.sin(2 * np.pi * 188 * t) * np.exp(-t * 24) * 0.55 + np.sin(2 * np.pi * 334 * t) * np.exp(-t * 32) * 0.25
    nz = np.diff(rng.standard_normal(len(t) + 1)) * 0.5
    return np.tanh(tone + nz * np.exp(-t * 12.5) * 0.7)


METAL = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]


def hat(open_: bool = False) -> np.ndarray:
    dur = 0.45 if open_ else 0.07
    t = np.arange(int(dur * SR)) / SR
    metal = sum(np.sign(np.sin(2 * np.pi * f * 2.7 * t + rng.uniform(0, 6.28))) for f in METAL) / len(METAL)
    nz = rng.standard_normal(len(t))
    x = 0.55 * nz + 0.45 * metal
    x = np.diff(np.diff(x, prepend=0.0), prepend=0.0) * 0.4
    return x * np.exp(-t * (8.5 if open_ else 75.0))


def supersaw(freq: float, n: int, voices=(-0.14, -0.06, 0.0, 0.06, 0.14)) -> np.ndarray:
    t = np.arange(n) / SR
    out = np.zeros(n)
    for d in voices:
        out += saw(freq * 2 ** (d / 12.0) * t + rng.uniform())
    return out / len(voices)


def pluck(freq: float, dur: float, duty: float = 0.32, decay: float = 14.0) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    ph = (freq * t) % 1.0
    pulse = np.where(ph < duty, 1.0, -1.0) * 0.6 + saw(freq * 1.003 * t) * 0.4
    return pulse * np.exp(-t * decay) * np.clip(t / 0.002, 0, 1)


def fm_lead(freq: float, dur: float, bright: float = 1.0) -> np.ndarray:
    n = int((dur + 0.25) * SR)
    t = np.arange(n) / SR
    vib = 1.0 + 0.0045 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    ph = 2 * np.pi * np.cumsum(freq * vib) / SR
    index = (2.2 * np.exp(-t * 3.5) + 0.7) * bright
    y = np.sin(ph + index * np.sin(2 * ph)) * 0.7 + np.sin(ph * 0.5) * 0.15
    y += saw(freq * 1.004 * t + 0.3) * 0.18 * bright
    e = np.clip(t / 0.012, 0, 1) * (0.72 + 0.28 * np.exp(-t * 4.0))
    e *= np.clip((dur + 0.25 - t) / 0.25, 0, 1)
    return y * e


def bell(freq: float, dur: float = 3.5) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    y = np.sin(2 * np.pi * freq * t + 2.5 * np.exp(-t * 1.5) * np.sin(2 * np.pi * freq * 3.5 * t))
    return y * np.exp(-t * 1.6)


def impact(dur: float = 2.5) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    f = 30.0 + 45.0 * np.exp(-t * 6.0)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.2)
    nz = rng.standard_normal(len(t))
    nz = np.convolve(nz, np.ones(24) / 24, mode="same") * np.exp(-t * 3.5) * 2.0
    return np.tanh(1.5 * (boom + nz * 0.5))


# --------------------------------------------------------------------------- render
def render():
    times = np.arange(N) / SR
    drums = np.zeros((2, N))
    bass = np.zeros(N)
    pad = np.zeros((2, N))
    arp = np.zeros((2, N))
    lead = np.zeros((2, N))
    fx = np.zeros((2, N))

    ev = {"kick": [], "snare": [], "hat": [], "impact": [], "riser": [], "chord": [], "lead": [], "arp": [], "final": []}

    k_sig, s_sig, h_sig, ho_sig = kick(), snare(), hat(False), hat(True)

    # ---- drums
    for bar in range(NBARS):
        for beat in range(4):
            t = bt(bar, beat)
            if 4 <= bar <= 7 and beat in (0, 2):
                place(drums, k_sig, t, 0.62)
                ev["kick"].append(t)
            elif 8 <= bar <= 31:
                if bar in (15, 23, 31) and beat >= 2:
                    pass  # breath before the next act
                else:
                    place(drums, k_sig, t, 0.95)
                    ev["kick"].append(t)
            if 16 <= bar <= 31 and beat in (1, 3) and not (bar in (23, 31) and beat == 3):
                place(drums, s_sig, t, 0.5, 0.05)
                ev["snare"].append(t)
            if 8 <= bar <= 31:
                off = t + BEAT / 2
                if bar >= 24:
                    place(drums, ho_sig, off, 0.22, 0.25)
                else:
                    place(drums, h_sig, off, 0.32, 0.25)
                ev["hat"].append(off)
                if bar >= 16:
                    for sub in (0.25, 0.75):
                        place(drums, h_sig, t + sub * BEAT, 0.12, -0.3)
    # snare rolls into acts III / IV / coda
    for bar in (15, 23, 31):
        for k in range(8 if bar != 15 else 4):
            t = bt(bar, 2 + k * 0.25) if bar != 15 else bt(bar, 3 + k * 0.25)
            g = 0.18 + 0.5 * (k / 7.0)
            place(drums, s_sig, t, g, 0.1 * ((k % 2) * 2 - 1))
            ev["snare"].append(t)
    # final kick + impacts
    place(drums, k_sig, bt(32), 1.0)
    ev["kick"].append(bt(32))
    imp = impact()
    for bar in (8, 16, 24, 32):
        place(fx, imp, bt(bar), 0.55 if bar != 32 else 0.8)
        ev["impact"].append(bt(bar))

    # ---- risers (one bar before each impact)
    for bar in (7, 15, 23, 31):
        t0 = bt(bar)
        n = int(BAR * SR)
        tt = np.arange(n) / SR
        nz = rng.standard_normal(n)

        def bp(ft, f):
            c = 300.0 * (8000.0 / 300.0) ** np.clip(ft[:, 0] / BAR, 0, 1)
            c = c[:, None]
            return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / c) / 0.5) ** 2)

        r = stft_filter(nz, bp) * (tt / BAR) ** 2.2
        r += np.sin(2 * np.pi * np.cumsum(200 * 6 ** (tt / BAR)) / SR) * 0.15 * (tt / BAR) ** 3
        stereo = np.stack([r, np.roll(r, 300)])
        place(fx, stereo, t0, 0.32)
        ev["riser"].append(t0)

    # ---- harmony: pad + bass + arp
    for ci, name in enumerate(PROGRESSION):
        notes, root = CHORDS[name]
        t0 = ci * 2 * BAR
        ev["chord"].append({"time": t0, "name": name})
        span = 2 * BAR + 1.2
        n = int(span * SR)
        e = np.clip(np.arange(n) / SR / 0.7, 0, 1) * np.clip((span - np.arange(n) / SR) / 1.2, 0, 1)
        for vi, m in enumerate(notes):
            v = supersaw(midi_hz(m), n) * e
            place(pad, v, t0, 0.32, (-0.6, 0.6, -0.3, 0.3)[vi])
        # sub-only bass in act I second half, coda
        bar0 = ci * 2
        if 4 <= bar0 <= 6 or bar0 >= 32:
            tt = np.arange(int(2 * BAR * SR)) / SR
            sub = np.sin(2 * np.pi * midi_hz(root) * tt) * np.clip(tt / 0.3, 0, 1) * np.clip((2 * BAR - tt) / 0.3, 0, 1)
            place2 = np.zeros(N)
            i = int(t0 * SR)
            j = min(N, i + len(sub))
            place2[i:j] = sub[: j - i]
            bass += place2 * (0.8 if bar0 < 32 else 0.6 * np.exp(-(times - 64.0).clip(0) * 0.4))
        # rolling offbeat bass acts II-IV
        if 8 <= bar0 <= 30:
            for k in range(16):  # 8ths over 2 bars
                t = t0 + k * BEAT / 2
                f = midi_hz(root + (12 if k % 4 == 3 else 0))
                dur = 0.22
                tt = np.arange(int(dur * SR)) / SR
                tone = (saw(f * tt) * 0.6 + np.sin(2 * np.pi * f * 0.5 * tt) * 0.6) * np.exp(-tt * 9) * np.clip((dur - tt) / 0.02, 0, 1)
                i = int(t * SR)
                j = min(N, i + len(tone))
                bass[i:j] += tone[: j - i] * (0.55 if k % 2 else 0.85)
        # arpeggio 16ths, acts I(end)-IV
        if 6 <= bar0 <= 30:
            seq = [notes[0], notes[1], notes[2], notes[3], notes[2] + 12, notes[3], notes[1] + 12, notes[2]]
            for k in range(32):
                t = t0 + k * BEAT / 4
                m = seq[k % 8] + 12
                g = 0.35 if bar0 == 6 else 1.0
                if 16 <= bar0 <= 22:
                    g = 0.7
                accent = 1.0 if k % 4 == 0 else 0.7
                place(arp, pluck(midi_hz(m), 0.22), t, g * accent, 0.5 * np.sin(k * 0.9))
                ev["arp"].append(round(t, 4))

    # ---- lead
    for (bar, beat, m, d) in LEAD_A + LEAD_B:
        t = bt(bar, beat)
        dur = d * BEAT
        bright = 1.35 if bar >= 24 else 1.0
        sig = fm_lead(midi_hz(m), dur, bright)
        place(lead, sig, t, 0.36)
        if bar >= 24:  # octave-down double for weight in act IV
            place(lead, fm_lead(midi_hz(m - 12), dur, 0.8), t, 0.18, -0.2)
        ev["lead"].append({"time": t, "midi": m, "dur": dur})

    # ---- coda bell
    for m, g in ((86, 0.35), (93, 0.22), (74, 0.3)):
        place(fx, bell(midi_hz(m)), 70.0, g, 0.0)
    ev["final"].append(70.0)

    # ---- processing
    pad_cut = [(0, 220), (14, 2200), (16, 1400), (30, 2600), (32, 1700), (46, 3200), (48, 2600), (62, 6500), (64, 3200), (72, 380)]
    for c in range(2):
        pad[c] = stft_filter(pad[c], lowpass_fn(pad_cut, 2.0))
    arp_cut = [(12, 450), (16, 900), (24, 3800), (31.5, 1200), (32, 2200), (48, 2600), (56, 7000), (64, 1500)]
    for c in range(2):
        arp[c] = stft_filter(arp[c], lowpass_fn(arp_cut, 1.5))
    bass_cut = [(0, 400), (16, 700), (24, 1400), (32, 900), (48, 1100), (56, 2400), (64, 300)]
    bass = stft_filter(bass, lowpass_fn(bass_cut, 2.0))

    # ping-pong delay on arp + lead (dotted 8th)
    def pingpong(x, delay_s=0.375, fb=0.42, taps=5):
        y = x.copy()
        d = int(delay_s * SR)
        mono = x.mean(axis=0)
        for k in range(1, taps + 1):
            src = mono  # echoes alternate right/left
            shifted = np.zeros(N)
            shifted[k * d :] = src[: N - k * d] * fb**k
            y[k % 2] += shifted
        return y

    arp = pingpong(arp)
    lead = pingpong(lead, fb=0.3, taps=3)

    # sidechain from kicks
    kicks = np.array(sorted(ev["kick"]))
    ki = np.searchsorted(kicks, times, side="right") - 1
    age = np.where(ki >= 0, times - kicks[np.maximum(ki, 0)], 10.0)
    duck = 1.0 - 0.65 * np.exp(-age * 9.0)

    # reverb
    ir_len = int(2.8 * SR)
    ti = np.arange(ir_len) / SR
    ir = []
    for c in range(2):
        nz = rng.standard_normal(ir_len) * np.exp(-ti * 6.9 / 2.6)
        nz = np.convolve(nz, np.ones(6) / 6, mode="same")
        nz[: int(0.018 * SR)] = 0
        ir.append(nz / np.sqrt(np.sum(nz**2)))
    send = pad * 0.45 + lead * 0.35 + arp * 0.3 + fx * 0.35
    send[:, :] += drums * 0.08
    verb = np.stack([fft_convolve(send[c], ir[c]) for c in range(2)]) * 0.55

    mix = drums * 0.95 + fx * 0.8 + verb
    mix += (pad * 0.38 + arp * 0.22) * duck
    mix += np.stack([bass, bass]) * 0.42 * duck
    mix += lead * 0.42
    mix /= np.max(np.abs(mix)) + 1e-9
    mix = np.tanh(mix * 1.6) / np.tanh(1.6)
    fade = np.clip((DUR - times) / 0.6, 0, 1) * np.clip(times / 0.05, 0, 1)
    mix *= fade
    mix *= 0.89 / (np.max(np.abs(mix)) + 1e-9)
    return mix, ev


def analyse(mix: np.ndarray) -> dict:
    mono = mix.mean(axis=0)
    hop = int(SR / ENV_FPS)  # 735
    frames = int(DUR * ENV_FPS)
    win = 2048
    w = np.hanning(win)
    pad = np.concatenate([np.zeros(win // 2), mono, np.zeros(win)])
    idx = np.arange(win)[None, :] + hop * np.arange(frames)[:, None]
    fr = pad[idx]
    spec = np.abs(np.fft.rfft(fr * w, axis=1)) ** 2
    freqs = np.fft.rfftfreq(win, 1 / SR)

    def band(lo, hi):
        m = (freqs >= lo) & (freqs < hi)
        return np.sqrt(spec[:, m].sum(axis=1))

    raw = {
        "rms": np.sqrt((fr**2).mean(axis=1)),
        "low": band(20, 160),
        "mid": band(160, 2500),
        "high": band(2500, 14000),
    }
    out = {}
    for k, v in raw.items():
        v = v / (np.percentile(v, 98) + 1e-9)
        v = np.clip(v, 0, 1)
        sm = np.zeros_like(v)
        acc = 0.0
        for i, x in enumerate(v):  # fast attack, slower release
            acc = acc + (x - acc) * (0.65 if x > acc else 0.14)
            sm[i] = acc
        out[k] = [round(float(x), 4) for x in sm]
    return out


def write_outputs(mix: np.ndarray, ev: dict) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    pcm = (np.clip(mix.T, -1, 1) * 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as td:
        wav_path = os.path.join(td, "canticle.wav")
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            wf.writeframes(pcm.tobytes())
        mp3_path = os.path.join(OUT_DIR, "canticle.mp3")
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-codec:a", "libmp3lame", "-b:a", "224k", mp3_path],
            check=True,
        )
    env = analyse(mix)
    timeline = {
        "title": "ORBITAL CANTICLE",
        "generator": "pipeline/compose_canticle.py (numpy synthesis, score-exact events)",
        "bpm": BPM,
        "beat_sec": BEAT,
        "bar_sec": BAR,
        "duration": DUR,
        "sample_rate": SR,
        "envelope_fps": ENV_FPS,
        "frames": int(DUR * ENV_FPS),
        "acts": ACTS,
        "events": {
            "kick": [round(t, 4) for t in sorted(ev["kick"])],
            "snare": [round(t, 4) for t in sorted(ev["snare"])],
            "hat": [round(t, 4) for t in sorted(ev["hat"])],
            "impact": ev["impact"],
            "riser": ev["riser"],
            "final": ev["final"],
            "arp": sorted(ev["arp"]),
            "chord": ev["chord"],
            "lead": ev["lead"],
        },
        "envelopes": env,
    }
    with open(os.path.join(OUT_DIR, "timeline.json"), "w", encoding="utf-8") as f:
        json.dump(timeline, f, ensure_ascii=False, separators=(",", ":"))
    print(f"wrote {mp3_path} and timeline.json  "
          f"(kicks={len(ev['kick'])}, snares={len(ev['snare'])}, lead notes={len(ev['lead'])})")


if __name__ == "__main__":
    m, e = render()
    write_outputs(m, e)
