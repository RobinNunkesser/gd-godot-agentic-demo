#!/usr/bin/env python3
"""
Procedural Demoscene Soundtrack & Exact Audio-Visual Timeline Generator
for "NEON SINGULARITY // EVENT HORIZON" (Gemini 4 Neon).

Generates:
  - assets/audio/neon_singularity.mp3  (72.0s, 128 BPM, stereo 44.1 kHz)
  - assets/audio/timeline.json         (60 Hz FFT + stem-isolated envelopes + cue events)
"""

import json
import math
import os
import subprocess
import wave
from pathlib import Path
import numpy as np

SR = 44100
BPM = 128.0
BEAT_SEC = 60.0 / BPM          # 0.46875 s
BAR_SEC = BEAT_SEC * 4.0       # 1.875 s
DURATION_SEC = 72.0
N_SAMPLES = int(SR * DURATION_SEC)

# D minor / Phrygian harmonic palette (MIDI note numbers)
# Dm9 -> Bbmaj7 -> Gm9 -> A7sus4/A7
CHORDS = [
    [50, 57, 60, 64, 69],  # Dm9
    [46, 53, 57, 60, 65],  # Bbmaj7
    [43, 50, 53, 57, 62],  # Gm9
    [45, 52, 55, 61, 64],  # A7
]

BASS_ROOTS = [38, 34, 31, 33]  # D2, Bb1, G1, A1

ARP_PATTERNS = [
    [62, 65, 69, 72, 74, 72, 69, 65],  # Dm
    [58, 62, 65, 69, 70, 69, 65, 62],  # Bb
    [55, 58, 62, 65, 67, 65, 62, 58],  # Gm
    [57, 61, 64, 67, 69, 67, 64, 61],  # A7
]

LEAD_MELODY_ACT3 = [
    # (beat_offset_in_4bar_loop, duration_beats, midi_note)
    (0.0, 1.5, 74), (1.5, 0.5, 77), (2.0, 1.0, 81), (3.0, 1.0, 79),
    (4.0, 1.5, 77), (5.5, 0.5, 74), (6.0, 2.0, 72),
    (8.0, 1.5, 70), (9.5, 0.5, 74), (10.0, 1.0, 77), (11.0, 1.0, 76),
    (12.0, 1.5, 73), (13.5, 0.5, 76), (14.0, 2.0, 81),
]


def midi_to_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def one_pole_lowpass(sig: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Fast vectorized-ish smoothing via FFT brickwall/butterworth-like filter."""
    n = len(sig)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(sig)
    # 2nd-order smooth roll-off
    resp = 1.0 / np.sqrt(1.0 + (freqs / max(cutoff_hz, 20.0)) ** 4)
    return np.fft.irfft(spec * resp, n=n)


def bandpass_fft(sig: np.ndarray, lo_hz: float, hi_hz: float) -> np.ndarray:
    n = len(sig)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(sig)
    hp = 1.0 / np.sqrt(1.0 + (lo_hz / np.maximum(freqs, 1e-3)) ** 4)
    lp = 1.0 / np.sqrt(1.0 + (freqs / hi_hz) ** 4)
    return np.fft.irfft(spec * hp * lp, n=n)


def synth_kick(length_sec: float = 0.42, punch: float = 1.0) -> np.ndarray:
    n = int(SR * length_sec)
    t = np.arange(n, dtype=np.float64) / SR
    # Pitch drops from 155 Hz -> 42 Hz rapidly
    freq = 42.0 + 115.0 * np.exp(-t * 36.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t * 7.5)
    # Click transient
    click = np.sin(2.0 * np.pi * 1800.0 * t) * np.exp(-t * 160.0) * 0.35 * punch
    kick = np.tanh((body * 1.45 + click) * punch) * 0.95
    return kick


def synth_snare(length_sec: float = 0.26) -> np.ndarray:
    n = int(SR * length_sec)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(1042)
    noise = rng.standard_normal(n)
    noise = bandpass_fft(noise, 900.0, 9500.0) * np.exp(-t * 15.0)
    tone = np.sin(2.0 * np.pi * (185.0 + 90.0 * np.exp(-t * 45.0)) * t) * np.exp(-t * 22.0)
    return np.tanh((noise * 0.75 + tone * 0.55) * 1.3) * 0.72


def synth_hat(length_sec: float = 0.08, open_hat: bool = False) -> np.ndarray:
    n = int(SR * (0.28 if open_hat else length_sec))
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(2042 if open_hat else 2043)
    noise = rng.standard_normal(n)
    noise = bandpass_fft(noise, 6500.0, 15500.0)
    decay = 12.0 if open_hat else 58.0
    return noise * np.exp(-t * decay) * (0.28 if open_hat else 0.22)


def synth_supersaw_note(freq: float, dur_sec: float, detune_cents: float = 14.0,
                        voices: int = 5, attack: float = 0.015, release: float = 0.12) -> tuple[np.ndarray, np.ndarray]:
    n = int(SR * dur_sec)
    if n <= 0:
        return np.zeros(0), np.zeros(0)
    t = np.arange(n, dtype=np.float64) / SR
    left = np.zeros(n, dtype=np.float64)
    right = np.zeros(n, dtype=np.float64)
    offsets = np.linspace(-detune_cents, detune_cents, voices)
    for i, c in enumerate(offsets):
        f = freq * (2.0 ** (c / 1200.0))
        phase = (t * f + i * 0.193) % 1.0
        # Band-limited-ish saw + subtle sub-sine
        saw = 2.0 * phase - 1.0
        pan = (i / max(voices - 1, 1))  # 0..1
        left += saw * math.cos(pan * math.pi * 0.5)
        right += saw * math.sin(pan * math.pi * 0.5)
    left /= voices
    right /= voices

    env = np.ones(n, dtype=np.float64)
    att_n = min(int(SR * attack), n)
    rel_n = min(int(SR * release), n)
    if att_n > 0:
        env[:att_n] = np.linspace(0.0, 1.0, att_n)
    if rel_n > 0:
        env[-rel_n:] *= np.linspace(1.0, 0.0, rel_n)
    return left * env, right * env


def synth_bass_note(freq: float, dur_sec: float, cutoff_mult: float = 1.0) -> np.ndarray:
    n = int(SR * dur_sec)
    if n <= 0:
        return np.zeros(0)
    t = np.arange(n, dtype=np.float64) / SR
    p1 = (t * freq) % 1.0
    p2 = (t * freq * 0.996 + 0.37) % 1.0
    saw = (2.0 * p1 - 1.0) * 0.6 + (2.0 * p2 - 1.0) * 0.4
    sub = np.sin(2.0 * np.pi * freq * t) * 0.65
    # Plucky filter envelope approximated by blending filtered + raw
    env = np.exp(-t * 9.5) * 0.75 + 0.25
    env *= np.minimum(1.0, t / 0.006)
    rel_n = min(int(SR * 0.025), n)
    if rel_n > 0:
        env[-rel_n:] *= np.linspace(1.0, 0.0, rel_n)
    bright = one_pole_lowpass(saw, 1400.0 * cutoff_mult)
    dark = one_pole_lowpass(saw, 280.0 * cutoff_mult)
    sig = (bright * np.exp(-t * 14.0) + dark * 0.85 + sub) * env
    return np.tanh(sig * 1.15) * 0.68


def synth_bell_note(freq: float, dur_sec: float) -> np.ndarray:
    n = int(SR * dur_sec)
    if n <= 0:
        return np.zeros(0)
    t = np.arange(n, dtype=np.float64) / SR
    # Glassy FM bell
    mod = np.sin(2.0 * np.pi * freq * 3.0 * t) * (2.2 * np.exp(-t * 7.0))
    car = np.sin(2.0 * np.pi * freq * t + mod)
    env = np.minimum(1.0, t / 0.005) * np.exp(-t * 3.8)
    return car * env * 0.38


def add_mono(buf: np.ndarray, sig: np.ndarray, start_idx: int, gain: float = 1.0) -> None:
    if start_idx >= len(buf) or len(sig) == 0:
        return
    end_idx = min(start_idx + len(sig), len(buf))
    buf[start_idx:end_idx] += sig[: end_idx - start_idx] * gain


def add_stereo(buf_l: np.ndarray, buf_r: np.ndarray, sig_l: np.ndarray, sig_r: np.ndarray,
               start_idx: int, gain: float = 1.0) -> None:
    if start_idx >= len(buf_l) or len(sig_l) == 0:
        return
    end_idx = min(start_idx + len(sig_l), len(buf_l))
    length = end_idx - start_idx
    buf_l[start_idx:end_idx] += sig_l[:length] * gain
    buf_r[start_idx:end_idx] += sig_r[:length] * gain


def apply_stereo_delay(l: np.ndarray, r: np.ndarray, delay_sec: float, feedback: float = 0.38, wet: float = 0.32) -> tuple[np.ndarray, np.ndarray]:
    d_l = int(SR * delay_sec)
    d_r = int(SR * delay_sec * 1.5)
    out_l = l.copy()
    out_r = r.copy()
    tap_l = l.copy()
    tap_r = r.copy()
    g = wet
    for _ in range(4):
        if d_l < len(out_l):
            out_l[d_l:] += tap_r[:-d_l] * g
        if d_r < len(out_r):
            out_r[d_r:] += tap_l[:-d_r] * g
        tap_l = np.roll(tap_l, d_l)
        tap_l[:d_l] = 0.0
        tap_r = np.roll(tap_r, d_r)
        tap_r[:d_r] = 0.0
        g *= feedback
    return out_l, out_r


def generate_track() -> tuple[np.ndarray, np.ndarray, dict]:
    kick_stem = np.zeros(N_SAMPLES, dtype=np.float64)
    snare_stem = np.zeros(N_SAMPLES, dtype=np.float64)
    perc_l = np.zeros(N_SAMPLES, dtype=np.float64)
    perc_r = np.zeros(N_SAMPLES, dtype=np.float64)
    bass_stem = np.zeros(N_SAMPLES, dtype=np.float64)
    pad_l = np.zeros(N_SAMPLES, dtype=np.float64)
    pad_r = np.zeros(N_SAMPLES, dtype=np.float64)
    arp_l = np.zeros(N_SAMPLES, dtype=np.float64)
    arp_r = np.zeros(N_SAMPLES, dtype=np.float64)
    lead_l = np.zeros(N_SAMPLES, dtype=np.float64)
    lead_r = np.zeros(N_SAMPLES, dtype=np.float64)
    fx_l = np.zeros(N_SAMPLES, dtype=np.float64)
    fx_r = np.zeros(N_SAMPLES, dtype=np.float64)

    kick_sample = synth_kick(0.42, 1.05)
    soft_kick = one_pole_lowpass(synth_kick(0.36, 0.75), 260.0)
    snare_sample = synth_snare(0.26)
    ch_sample = synth_hat(0.07, False)
    oh_sample = synth_hat(0.26, True)

    total_beats = int(DURATION_SEC / BEAT_SEC)

    # 1. Drums & Percussion
    for b in range(total_beats):
        t_sec = b * BEAT_SEC
        idx = int(t_sec * SR)
        beat_in_bar = b % 4

        # Act I (0-18s): filtered heartbeat kick from 9.0s to 17.5s
        if 9.0 <= t_sec < 17.0:
            add_mono(kick_stem, soft_kick, idx, 0.55)
            # Crisp 8th hi-hats
            add_mono(perc_l, ch_sample, idx + int(0.5 * BEAT_SEC * SR), 0.35)
            add_mono(perc_r, ch_sample, idx + int(0.5 * BEAT_SEC * SR), 0.25)
        # Act II (18-38s): Full driving 4-on-the-floor techno/synthwave
        elif 18.0 <= t_sec < 37.5:
            add_mono(kick_stem, kick_sample, idx, 0.95)
            if beat_in_bar in (1, 3):
                add_mono(snare_stem, snare_sample, idx, 0.85)
            # 16th hats
            for sub in range(4):
                s_idx = idx + int(sub * 0.25 * BEAT_SEC * SR)
                if sub == 2:
                    add_mono(perc_l, oh_sample, s_idx, 0.55)
                    add_mono(perc_r, oh_sample, s_idx, 0.65)
                else:
                    g = 0.25 if sub == 0 else 0.42
                    add_mono(perc_l, ch_sample, s_idx, g)
                    add_mono(perc_r, ch_sample, s_idx, g * 0.85)
        # Act III Breakdown (38-44s): cinematic half-time boom on bar 1
        elif 38.0 <= t_sec < 43.5:
            if beat_in_bar == 0:
                add_mono(kick_stem, kick_sample, idx, 0.85)
            if beat_in_bar == 2:
                add_mono(snare_stem, snare_sample, idx, 0.55)
        # Act III Climax (44-56s): Massive full-energy drop
        elif 44.0 <= t_sec < 55.8:
            add_mono(kick_stem, kick_sample, idx, 1.05)
            if beat_in_bar in (1, 3):
                add_mono(snare_stem, snare_sample, idx, 0.95)
            for sub in range(4):
                s_idx = idx + int(sub * 0.25 * BEAT_SEC * SR)
                hat = oh_sample if sub == 2 else ch_sample
                add_mono(perc_l, hat, s_idx, 0.65 if sub == 2 else 0.45)
                add_mono(perc_r, hat, s_idx, 0.55 if sub == 2 else 0.50)
        # Act IV Outro (56-68s): Gentle pulsing kick fading out
        elif 56.0 <= t_sec < 65.5:
            fade = max(0.0, 1.0 - (t_sec - 56.0) / 10.0)
            if beat_in_bar in (0, 2):
                add_mono(kick_stem, soft_kick, idx, 0.55 * fade)

    # 2. Chords & Atmospheric Pads (every 2 bars = 3.75s)
    num_chord_steps = int(DURATION_SEC / (BAR_SEC * 2.0)) + 1
    for step in range(num_chord_steps):
        t_sec = step * BAR_SEC * 2.0
        if t_sec >= 69.5:
            break
        chord = CHORDS[step % len(CHORDS)]
        dur = min(BAR_SEC * 2.05, DURATION_SEC - t_sec)
        idx = int(t_sec * SR)
        # Gain envelope by act
        if t_sec < 18.0:
            gain = 0.22 + 0.16 * (t_sec / 18.0)
        elif t_sec < 38.0:
            gain = 0.26
        elif t_sec < 56.0:
            gain = 0.34
        else:
            gain = 0.32 * max(0.0, 1.0 - (t_sec - 58.0) / 12.0)

        for note in chord:
            sl, sr = synth_supersaw_note(
                midi_to_hz(note), dur, detune_cents=16.0, voices=5, attack=0.35, release=0.55
            )
            add_stereo(pad_l, pad_r, sl, sr, idx, gain / len(chord))

    pad_l = one_pole_lowpass(pad_l, 1650.0)
    pad_r = one_pole_lowpass(pad_r, 1650.0)

    # 3. Rolling 16th-Note Acid/Synthwave Bassline (Act II + Act III Climax)
    total_16ths = int(DURATION_SEC / (BEAT_SEC * 0.25))
    for step16 in range(total_16ths):
        t_sec = step16 * BEAT_SEC * 0.25
        bar_idx = int(t_sec / BAR_SEC)
        chord_idx = (bar_idx // 2) % len(BASS_ROOTS)
        root = BASS_ROOTS[chord_idx]
        idx = int(t_sec * SR)

        if 18.0 <= t_sec < 37.5 or 44.0 <= t_sec < 56.0:
            # Octave-jumping rolling bass pattern
            octave_jump = 12 if (step16 % 4 == 2 or step16 % 8 == 7) else 0
            cutoff_m = 1.6 if t_sec >= 44.0 else (0.9 + 0.7 * ((t_sec - 18.0) / 20.0))
            b_note = synth_bass_note(midi_to_hz(root + octave_jump), BEAT_SEC * 0.23, cutoff_m)
            # Sidechain ducking on beat downbeats
            sc = 0.35 if (step16 % 4 == 0) else 1.0
            add_mono(bass_stem, b_note, idx, 0.78 * sc)
        elif 0.0 <= t_sec < 18.0 and step16 % 16 == 0:
            # Deep sustained sub drone in Act I
            b_note = synth_bass_note(midi_to_hz(root), BAR_SEC * 0.98, 0.35)
            add_mono(bass_stem, b_note, idx, 0.55)
        elif 56.0 <= t_sec < 68.0 and step16 % 16 == 0:
            fade = max(0.0, 1.0 - (t_sec - 56.0) / 12.0)
            b_note = synth_bass_note(midi_to_hz(root), BAR_SEC * 0.98, 0.32)
            add_mono(bass_stem, b_note, idx, 0.50 * fade)

    # 4. Crystalline Arpeggios (Act I bar 3+, Act II, Act III, Act IV)
    total_8ths = int(DURATION_SEC / (BEAT_SEC * 0.5))
    for step8 in range(total_8ths):
        t_sec = step8 * BEAT_SEC * 0.5
        if t_sec < 4.5 or t_sec >= 69.0:
            continue
        bar_idx = int(t_sec / BAR_SEC)
        chord_idx = (bar_idx // 2) % len(ARP_PATTERNS)
        pat = ARP_PATTERNS[chord_idx]
        note = pat[step8 % len(pat)]
        if t_sec >= 44.0 and t_sec < 56.0 and step8 % 4 == 3:
            note += 12  # Sparkle octave jump in climax
        idx = int(t_sec * SR)
        bell = synth_bell_note(midi_to_hz(note), BEAT_SEC * 0.62)
        pan = 0.5 + 0.38 * math.sin(step8 * 0.85)
        gain = 0.35 if t_sec < 18.0 else (0.42 if t_sec < 56.0 else 0.40 * max(0.0, 1.0 - (t_sec - 56.0) / 13.0))
        add_stereo(arp_l, arp_r, bell * (1.0 - pan * 0.5), bell * (0.5 + pan * 0.5), idx, gain)

    arp_l, arp_r = apply_stereo_delay(arp_l, arp_r, BEAT_SEC * 0.75, feedback=0.42, wet=0.35)

    # 5. Soaring Lead Synth (Act III Breakdown & Climax: 38.0s - 56.0s)
    for loop_start in (38.0, 45.5):
        for beat_off, dur_b, midi_n in LEAD_MELODY_ACT3:
            t_sec = loop_start + beat_off * BEAT_SEC
            if t_sec >= 56.0:
                continue
            dur = min(dur_b * BEAT_SEC, 56.5 - t_sec)
            sl, sr = synth_supersaw_note(
                midi_to_hz(midi_n), dur, detune_cents=18.0, voices=7, attack=0.02, release=0.14
            )
            g = 0.34 if loop_start < 44.0 else 0.44
            add_stereo(lead_l, lead_r, sl, sr, int(t_sec * SR), g)

    lead_l = one_pole_lowpass(lead_l, 5200.0)
    lead_r = one_pole_lowpass(lead_r, 5200.0)
    lead_l, lead_r = apply_stereo_delay(lead_l, lead_r, BEAT_SEC * 0.75, feedback=0.45, wet=0.38)

    # 6. Cinematic Risers & Impact Sweeps at Act Transitions (18s, 38s, 44s, 56s)
    rng = np.random.default_rng(9001)
    for drop_t in (18.0, 44.0):
        # 2-second white-noise riser leading into drop
        dur = 2.0
        n = int(SR * dur)
        t = np.arange(n, dtype=np.float64) / SR
        noise = rng.standard_normal(n)
        sweep = bandpass_fft(noise, 600.0, 7500.0) * (t / dur) ** 2.4 * 0.34
        start_idx = int((drop_t - dur) * SR)
        add_stereo(fx_l, fx_r, sweep, sweep * 0.92, start_idx, 1.0)
        # Sub-impact boom right on the drop
        imp_n = int(SR * 1.4)
        it = np.arange(imp_n, dtype=np.float64) / SR
        imp = np.sin(2.0 * np.pi * (90.0 * np.exp(-it * 3.2) + 32.0) * it) * np.exp(-it * 2.5) * 0.65
        add_stereo(fx_l, fx_r, imp, imp, int(drop_t * SR), 1.0)

    # 7. Final Stereo Mix + Mastering Soft Limiter
    mix_l = kick_stem * 0.92 + snare_stem * 0.78 + perc_l * 0.65 + bass_stem * 0.85 + pad_l * 0.95 + arp_l * 0.85 + lead_l * 0.85 + fx_l * 0.85
    mix_r = kick_stem * 0.92 + snare_stem * 0.78 + perc_r * 0.65 + bass_stem * 0.85 + pad_r * 0.95 + arp_r * 0.85 + lead_r * 0.85 + fx_r * 0.85

    # Gentle fade-in (0.4s) & fade-out (3.5s)
    fi = int(SR * 0.4)
    fo = int(SR * 3.5)
    mix_l[:fi] *= np.linspace(0.0, 1.0, fi)
    mix_r[:fi] *= np.linspace(0.0, 1.0, fi)
    mix_l[-fo:] *= np.linspace(1.0, 0.0, fo)
    mix_r[-fo:] *= np.linspace(1.0, 0.0, fo)

    # Soft saturation mastering
    mix_l = np.tanh(mix_l * 0.92) * 0.95
    mix_r = np.tanh(mix_r * 0.92) * 0.95

    # 8. Build 60 Hz Precision Timeline (FFT + Stem Envelopes)
    fps = 60
    num_frames = int(DURATION_SEC * fps)
    hop = SR // fps
    win = np.hanning(2048)
    freqs = np.fft.rfftfreq(2048, 1.0 / SR)
    mono = 0.5 * (mix_l + mix_r)
    lead_mono = 0.5 * (lead_l + lead_r)

    bass_arr = np.zeros(num_frames, dtype=np.float64)
    mid_arr = np.zeros(num_frames, dtype=np.float64)
    high_arr = np.zeros(num_frames, dtype=np.float64)
    energy_arr = np.zeros(num_frames, dtype=np.float64)
    kick_arr = np.zeros(num_frames, dtype=np.float64)
    snare_arr = np.zeros(num_frames, dtype=np.float64)
    lead_arr = np.zeros(num_frames, dtype=np.float64)

    for f in range(num_frames):
        center = f * hop
        s0 = max(0, center - 1024)
        s1 = min(N_SAMPLES, s0 + 2048)
        chunk = np.zeros(2048, dtype=np.float64)
        chunk[: s1 - s0] = mono[s0:s1]
        mag = np.abs(np.fft.rfft(chunk * win))
        bass_arr[f] = np.mean(mag[(freqs >= 25) & (freqs < 160)])
        mid_arr[f] = np.mean(mag[(freqs >= 160) & (freqs < 2200)])
        high_arr[f] = np.mean(mag[(freqs >= 2200) & (freqs < 12000)])
        energy_arr[f] = np.sqrt(np.mean(chunk ** 2))

        e0 = max(0, center - hop // 2)
        e1 = min(N_SAMPLES, center + hop // 2)
        kick_arr[f] = np.sqrt(np.mean(kick_stem[e0:e1] ** 2)) if e1 > e0 else 0.0
        snare_arr[f] = np.sqrt(np.mean(snare_stem[e0:e1] ** 2)) if e1 > e0 else 0.0
        lead_arr[f] = np.sqrt(np.mean(lead_mono[e0:e1] ** 2)) if e1 > e0 else 0.0

    def norm_smooth(arr: np.ndarray, attack: float = 0.65, release: float = 0.18) -> list[float]:
        p99 = float(np.percentile(arr, 99.2)) if np.max(arr) > 1e-6 else 1.0
        scaled = np.clip(arr / max(p99, 1e-6), 0.0, 1.0)
        out = np.zeros_like(scaled)
        cur = 0.0
        for i, val in enumerate(scaled):
            alpha = attack if val > cur else release
            cur = cur + alpha * (val - cur)
            out[i] = cur
        return [round(float(x), 4) for x in out]

    timeline = {
        "title": "NEON SINGULARITY // EVENT HORIZON",
        "bpm": BPM,
        "duration_sec": DURATION_SEC,
        "fps": fps,
        "acts": [
            {"id": 0, "name": "01 // QUANTUM GENESIS", "start": 0.0, "end": 18.0},
            {"id": 1, "name": "02 // HYPER-LATTICE", "start": 18.0, "end": 38.0},
            {"id": 2, "name": "03 // SINGULARITY COLLAPSE", "start": 38.0, "end": 56.0},
            {"id": 3, "name": "04 // NEON HORIZON", "start": 56.0, "end": 72.0},
        ],
        "events": [
            {"time": 0.0, "type": "act_start", "label": "ACT I // QUANTUM GENESIS"},
            {"time": 9.0, "type": "pulse_awake", "label": "CORE IGNITION"},
            {"time": 18.0, "type": "shockwave", "label": "ACT II // HYPER-LATTICE"},
            {"time": 38.0, "type": "breakdown", "label": "ACT III // SINGULARITY COLLAPSE"},
            {"time": 44.0, "type": "shockwave", "label": "EVENT HORIZON CLIMAX"},
            {"time": 56.0, "type": "act_start", "label": "ACT IV // NEON HORIZON"},
        ],
        "bass": norm_smooth(bass_arr, 0.72, 0.20),
        "mid": norm_smooth(mid_arr, 0.65, 0.22),
        "high": norm_smooth(high_arr, 0.70, 0.25),
        "energy": norm_smooth(energy_arr, 0.60, 0.16),
        "kick": norm_smooth(kick_arr, 0.90, 0.22),
        "snare": norm_smooth(snare_arr, 0.92, 0.26),
        "lead": norm_smooth(lead_arr, 0.65, 0.18),
    }

    return mix_l, mix_r, timeline


def main() -> None:
    entry_dir = Path(__file__).resolve().parent.parent
    audio_dir = entry_dir / "assets" / "audio"
    audio_dir.mkdir(parents=True, exist_ok=True)

    print("[generate_audio] Synthesizing 72.0s 128 BPM stereo soundtrack...")
    mix_l, mix_r, timeline = generate_track()

    wav_path = audio_dir / "_tmp_neon_singularity.wav"
    mp3_path = audio_dir / "neon_singularity.mp3"
    timeline_path = audio_dir / "timeline.json"

    interleaved = np.empty(N_SAMPLES * 2, dtype=np.int16)
    interleaved[0::2] = np.clip(mix_l * 32767.0, -32767, 32767).astype(np.int16)
    interleaved[1::2] = np.clip(mix_r * 32767.0, -32767, 32767).astype(np.int16)

    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(interleaved.tobytes())

    print("[generate_audio] Encoding MP3 via ffmpeg...")
    subprocess.run(
        ["ffmpeg", "-y", "-i", str(wav_path), "-codec:a", "libmp3lame", "-b:a", "192k", str(mp3_path)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    wav_path.unlink(missing_ok=True)

    with open(timeline_path, "w", encoding="utf-8") as f:
        json.dump(timeline, f, separators=(",", ":"))

    print(f"[generate_audio] Wrote {mp3_path.name} ({mp3_path.stat().st_size // 1024} KB) and {timeline_path.name} ({len(timeline['kick'])} frames).")


if __name__ == "__main__":
    main()
