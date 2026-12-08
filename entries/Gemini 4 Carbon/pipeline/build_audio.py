#!/usr/bin/env python3
"""
ALLOTROPE // C-6 — Procedural Demoscene Audio Synthesizer & Timeline Generator
Generates a 64.0s (128 BPM, 32 bars) stereo electronic/demoscene soundtrack
using pure NumPy DSP (polyphonic supersaws, FM metallic bells, acid resonant bass,
punchy synthesized drums, C64-style 50Hz fast arpeggios, stereo Haas/chorus & Schroeder reverb),
encodes to MP3 via ffmpeg, and exports 60 Hz FFT multi-band envelopes + exact note/beat cues
to assets/timeline.json.
"""

from __future__ import annotations

import json
import math
import os
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

SR = 44100
BPM = 128.0
BEAT_SEC = 60.0 / BPM          # 0.46875 s
STEP_SEC = BEAT_SEC / 4.0      # 0.1171875 s (16th note)
BAR_SEC = BEAT_SEC * 4.0       # 1.875 s
NUM_BARS = 32
DURATION = NUM_BARS * BAR_SEC  # 60.0 s + 4.0 s tail = let's use 34 bars = 63.75 s (~64.0 s)
NUM_BARS = 34
DURATION = NUM_BARS * BAR_SEC  # 63.75 seconds exact!
TOTAL_SAMPLES = int(round(DURATION * SR))


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def soft_clip(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    return np.tanh(x * drive)


def one_pole_lp(signal: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Fast vectorized-ish or block low-pass filter; using FFT frequency-domain shaping or IIR."""
    # Exact IIR 1-pole via scipy-free cumulative or small loop over chunks; even faster: FFT brick/smooth rolloff for static cutoffs,
    # or simple biquad in Python over downsampled blocks. Actually 2-pole SVF in pure C-speed? Let's do time-varying SVF on blocks of 256 samples!
    out = np.empty_like(signal)
    rc = 1.0 / (2.0 * math.pi * max(cutoff_hz, 20.0))
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    # Process in blocks of 64 or simple loop? 2.8M samples loop in Python takes ~0.4s, let's use FFT smooth lowpass for static filters (0.01s!).
    freqs = np.fft.rfftfreq(len(signal), d=1.0 / SR)
    spec = np.fft.rfft(signal)
    transfer = 1.0 / np.sqrt(1.0 + (freqs / max(cutoff_hz, 20.0)) ** 4)  # 24dB/oct Butterworth magnitude
    return np.fft.irfft(spec * transfer, n=len(signal))


def add_segment(buf: np.ndarray, start_sec: float, seg_l: np.ndarray, seg_r: np.ndarray | None = None) -> None:
    idx0 = int(round(start_sec * SR))
    if idx0 >= TOTAL_SAMPLES or idx0 < 0:
        return
    n = min(len(seg_l), TOTAL_SAMPLES - idx0)
    if n <= 0:
        return
    buf[idx0:idx0 + n, 0] += seg_l[:n]
    buf[idx0:idx0 + n, 1] += (seg_r[:n] if seg_r is not None else seg_l[:n])


def synth_kick(length_sec: float = 0.38, punch: float = 1.0) -> np.ndarray:
    n = int(length_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Pitch envelope: 165 Hz -> 43.65 Hz (F1)
    freq = 43.65 + 135.0 * np.exp(-t * 36.0) + 220.0 * np.exp(-t * 180.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t * 8.5)
    click = np.sin(2.0 * np.pi * 1400.0 * t) * np.exp(-t * 140.0) * 0.25
    sub = np.sin(phase * 0.5) * np.exp(-t * 6.5) * 0.35
    fade = np.clip((length_sec - t) * 40.0, 0.0, 1.0)
    return soft_clip((body + click + sub) * punch, 1.35) * fade


def synth_snare(rng: np.random.Generator, length_sec: float = 0.28) -> tuple[np.ndarray, np.ndarray]:
    n = int(length_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    freq = 185.0 + 140.0 * np.exp(-t * 55.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    tonal = np.sin(phase) * np.exp(-t * 24.0) * 0.65
    noise_l = rng.standard_normal(n)
    noise_r = rng.standard_normal(n)
    # Bandpass noise via FFT
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    bp = ((freqs > 900.0) & (freqs < 11000.0)).astype(np.float64)
    bp *= np.exp(-((freqs - 3800.0) / 3600.0) ** 2) * 0.8 + 0.2
    nl = np.fft.irfft(np.fft.rfft(noise_l) * bp, n=n)
    nr = np.fft.irfft(np.fft.rfft(noise_r) * bp, n=n)
    env = np.exp(-t * 15.5)
    snap = np.exp(-t * 95.0) * 0.45
    l = soft_clip(tonal + nl * (env + snap) * 0.75, 1.3)
    r = soft_clip(tonal + nr * (env + snap) * 0.75, 1.3)
    return l, r


def synth_hat(rng: np.random.Generator, open_hat: bool = False) -> tuple[np.ndarray, np.ndarray]:
    dur = 0.24 if open_hat else 0.065
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Metallic 6-oscillator square cluster + crisp high noise
    ratios = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
    metal = sum(np.sign(np.sin(2.0 * np.pi * f * 6.2 * t)) for f in ratios) / 6.0
    nl = rng.standard_normal(n) * 0.7 + metal * 0.35
    nr = rng.standard_normal(n) * 0.7 - metal * 0.35
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    hp = 1.0 / (1.0 + (6500.0 / np.maximum(freqs, 1.0)) ** 4)
    nl = np.fft.irfft(np.fft.rfft(nl) * hp, n=n)
    nr = np.fft.irfft(np.fft.rfft(nr) * hp, n=n)
    decay = 13.0 if open_hat else 58.0
    env = np.exp(-t * decay)
    return nl * env * 0.32, nr * env * 0.32


def synth_acid_bass(note: float, dur_sec: float, accent: float = 0.0) -> tuple[np.ndarray, np.ndarray]:
    n = int(dur_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    f0 = midi_to_hz(note)
    # Band-limited sawtooth + sub square
    max_h = min(42, int((SR * 0.45) / f0))
    saw = np.zeros(n, dtype=np.float64)
    # Resonant filter envelope simulated per harmonic! Super clean, zero aliasing, genuine 303 acid squelch!
    cutoff_start = 420.0 + 2100.0 * accent
    cutoff_end = 130.0 + 180.0 * accent
    cutoff_t = cutoff_end + (cutoff_start - cutoff_end) * np.exp(-t * (14.0 + 6.0 * accent))
    res_gain = 1.6 + 1.8 * accent

    for h in range(1, max_h + 1):
        fh = f0 * h
        # Time-varying lowpass + resonant peak at cutoff_t
        ratio = fh / cutoff_t
        lp_mag = 1.0 / np.sqrt(1.0 + ratio ** 6)
        res_mag = res_gain * np.exp(-((ratio - 1.0) / 0.18) ** 2)
        amp = ((-1.0) ** (h + 1)) / h * (lp_mag + res_mag * 0.42)
        saw += amp * np.sin(2.0 * np.pi * fh * t)

    sub = np.sin(2.0 * np.pi * (f0 * 0.5) * t) * 0.45
    amp_env = (1.0 - np.exp(-t * 320.0)) * np.exp(-t * 3.5)
    amp_env *= np.clip((dur_sec - t) * 80.0, 0.0, 1.0)
    sig = soft_clip((saw * 0.85 + sub) * (1.0 + 0.35 * accent), 1.4) * amp_env * 0.42
    # Slight stereo widening on upper harmonics
    delay = min(18, n - 1)
    sig_r = np.roll(sig, delay)
    sig_r[:delay] = 0.0
    return sig, sig * 0.7 + sig_r * 0.3


def synth_fm_carbon_pluck(note: float, dur_sec: float, bright: float = 0.5) -> tuple[np.ndarray, np.ndarray]:
    """Crystalline hexagonal FM bell/pluck representing carbon sp2 lattice vibrations."""
    n = int(dur_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    fc = midi_to_hz(note)
    fm1 = fc * 2.0
    fm2 = fc * 3.007
    idx1 = (1.4 + 2.8 * bright) * np.exp(-t * 11.0)
    idx2 = (0.7 + 1.8 * bright) * np.exp(-t * 22.0)
    mod = idx1 * np.sin(2.0 * np.pi * fm1 * t) + idx2 * np.sin(2.0 * np.pi * fm2 * t)
    sig_l = np.sin(2.0 * np.pi * fc * t + mod)
    sig_r = np.sin(2.0 * np.pi * (fc * 1.0025) * t + mod * 0.96 + 0.35)
    env = (1.0 - np.exp(-t * 450.0)) * np.exp(-t * 5.2)
    env *= np.clip((dur_sec - t) * 50.0, 0.0, 1.0)
    return sig_l * env * 0.24, sig_r * env * 0.24


def synth_c64_arp(chord_notes: list[float], dur_sec: float) -> tuple[np.ndarray, np.ndarray]:
    """Classic 50 Hz Demoscene SID pulse-width-modulated fast arpeggio!"""
    n = int(dur_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    arp_rate = 50.0  # PAL 50Hz frame tick!
    step_idx = (t * arp_rate).astype(np.int64) % len(chord_notes)
    freqs = np.array([midi_to_hz(m) for m in chord_notes], dtype=np.float64)[step_idx]
    phase = np.cumsum(freqs / SR) % 1.0
    pwm = 0.32 + 0.18 * np.sin(2.0 * np.pi * 2.5 * t)
    pulse = np.where(phase < pwm, 1.0, -1.0)
    # Smooth harshness with 5.5 kHz lowpass
    pulse = one_pole_lp(pulse, 5500.0)
    env = (1.0 - np.exp(-t * 160.0)) * np.exp(-t * 2.2)
    env *= np.clip((dur_sec - t) * 45.0, 0.0, 1.0)
    pan = 0.5 + 0.32 * np.sin(2.0 * np.pi * 1.5 * t)
    return pulse * env * 0.17 * pan, pulse * env * 0.17 * (1.0 - pan)


def synth_supersaw_chord(notes: list[float], dur_sec: float, brightness: float = 1.0) -> tuple[np.ndarray, np.ndarray]:
    """Lush stereo detuned 5-voice supersaw pad for dramatic harmonic progression."""
    n = int(dur_sec * SR)
    t = np.arange(n, dtype=np.float64) / SR
    detunes = [(-0.0085, 0.9, 0.15), (-0.0035, 0.7, 0.35), (0.0, 0.5, 0.5), (0.0038, 0.35, 0.7), (0.0088, 0.15, 0.9)]
    left = np.zeros(n, dtype=np.float64)
    right = np.zeros(n, dtype=np.float64)
    for note in notes:
        f0 = midi_to_hz(note)
        for det, gl, gr in detunes:
            f = f0 * (1.0 + det)
            ph = ((t * f + abs(det) * 37.0) % 1.0) * 2.0 - 1.0
            left += ph * gl
            right += ph * gr
    scale = 1.0 / (len(notes) * 3.2)
    cutoff = 1100.0 + 3600.0 * brightness
    left = one_pole_lp(left * scale, cutoff)
    right = one_pole_lp(right * scale, cutoff)
    attack = 1.0 - np.exp(-t * 4.5)
    release = np.clip((dur_sec - t) / 0.45, 0.0, 1.0)
    return left * attack * release * 0.28, right * attack * release * 0.28


def apply_stereo_delay_reverb(mix: np.ndarray) -> np.ndarray:
    """Ping-pong dotted-8th stereo delay + lush multi-tap Feedback Delay Network approximation."""
    out = mix.copy()
    d_dotted8 = int(STEP_SEC * 3.0 * SR)
    wet_l = np.zeros(len(mix), dtype=np.float64)
    wet_r = np.zeros(len(mix), dtype=np.float64)

    # High-passed source for clean low-end (no muddy sub reverb)
    src_l = mix[:, 0] - one_pole_lp(mix[:, 0], 220.0)
    src_r = mix[:, 1] - one_pole_lp(mix[:, 1], 220.0)

    # 3 ping-pong echoes
    for tap in range(1, 4):
        sh = d_dotted8 * tap
        gain = 0.24 * (0.46 ** (tap - 1))
        if sh < len(mix):
            if tap % 2 == 1:
                wet_l[sh:] += src_r[:-sh] * gain
                wet_r[sh:] += src_l[:-sh] * gain * 0.85
            else:
                wet_l[sh:] += src_l[:-sh] * gain
                wet_r[sh:] += src_r[:-sh] * gain

    # Prime-spaced diffuser taps (hall shimmer)
    taps_ms = [29.3, 43.7, 61.1, 89.3, 127.7, 173.9, 241.1, 331.7]
    for idx, ms in enumerate(taps_ms):
        sh = int(ms * 0.001 * SR)
        g = 0.11 * (0.82 ** idx)
        if sh < len(mix):
            if idx % 2 == 0:
                wet_l[sh:] += src_l[:-sh] * g
                wet_r[sh:] += src_r[:-sh] * g * 0.7
            else:
                wet_l[sh:] += src_r[:-sh] * g * 0.7
                wet_r[sh:] += src_r[:-sh] * g

    wet_l = one_pole_lp(wet_l, 6800.0)
    wet_r = one_pole_lp(wet_r, 6800.0)
    out[:, 0] += wet_l
    out[:, 1] += wet_r
    return out


def build_soundtrack_and_events() -> tuple[np.ndarray, list[dict], list[dict]]:
    rng = np.random.default_rng(60612)  # Carbon-12 seed!
    mix = np.zeros((TOTAL_SAMPLES, 2), dtype=np.float64)
    events: list[dict] = []

    acts = [
        {"id": 1, "name": "ACT I // GRAPHENE HORIZON", "subtitle": "sp2 Hexagonal Emergence", "start": 0.0, "end": 8 * BAR_SEC},
        {"id": 2, "name": "ACT II // FULLERENE SINGULARITY", "subtitle": "C60 Raymarched Morphogenesis", "start": 8 * BAR_SEC, "end": 16 * BAR_SEC},
        {"id": 3, "name": "ACT III // DIAMOND LATTICE OVERDRIVE", "subtitle": "3600x Tetrahedral Crystal Swarm", "start": 16 * BAR_SEC, "end": 26 * BAR_SEC},
        {"id": 4, "name": "ACT IV // SUPERNOVA ALLOTROPE", "subtitle": "Chiral Convergence & Finale", "start": 26 * BAR_SEC, "end": DURATION},
    ]

    # Harmonic progression in F Minor / Phrygian Dominant / Dorian shifts (epic demoscene sci-fi)
    # Fm9 -> DbMaj7#11 -> Bbm7 -> C7sus4 / C7b9
    prog = [
        {"root": 41, "chord": [53, 56, 60, 63, 67], "arp": [65, 68, 72, 79], "scale": [53, 55, 56, 60, 63, 65, 67, 68]},   # Fm9
        {"root": 37, "chord": [49, 56, 60, 63, 67], "arp": [65, 68, 73, 80], "scale": [49, 53, 56, 60, 61, 65, 67, 68]},   # DbMaj9
        {"root": 34, "chord": [46, 53, 58, 61, 65], "arp": [65, 70, 73, 77], "scale": [46, 53, 56, 58, 61, 65, 68, 70]},   # Bbm7
        {"root": 36, "chord": [48, 55, 58, 60, 64], "arp": [64, 67, 72, 79], "scale": [48, 52, 55, 58, 60, 64, 67, 70]},   # C7 (Phrygian lift)
    ]

    kick_sample = synth_kick(0.38, 1.05)
    kick_soft = synth_kick(0.34, 0.78)

    # 16-step melody motif offsets into scale
    motif_a = [0, 2, 3, 5, 4, 3, 6, 5, 7, 5, 4, 3, 2, 4, 3, 1]
    motif_b = [7, 6, 5, 3, 4, 5, 7, 6, 5, 4, 3, 2, 3, 5, 4, 7]

    for bar in range(NUM_BARS):
        bar_t0 = bar * BAR_SEC
        harmony = prog[bar % 4]
        root = harmony["root"]

        # Determine section
        is_act1 = bar < 8
        is_act2 = 8 <= bar < 16
        is_act3 = 16 <= bar < 26
        is_act4 = bar >= 26
        is_final_decay = bar >= 32

        # --- PAD / CHORD ---
        if not is_final_decay:
            bright = 0.28 if is_act1 else (0.55 if is_act2 else (0.95 if is_act3 else 0.65))
            if bar >= 2:
                pad_l, pad_r = synth_supersaw_chord(harmony["chord"], BAR_SEC + 0.25, bright)
                # Sidechain pumping envelope in Act II & III
                if is_act2 or is_act3 or (is_act4 and bar < 30):
                    n_pad = len(pad_l)
                    t_pad = np.arange(n_pad, dtype=np.float64) / SR
                    beat_phase = (t_pad % BEAT_SEC) / BEAT_SEC
                    pump = 0.28 + 0.72 * np.clip(beat_phase * 2.2, 0.0, 1.0) ** 0.7
                    pad_l *= pump
                    pad_r *= pump
                add_segment(mix, bar_t0, pad_l, pad_r)
                events.append({"time": round(bar_t0, 4), "type": "chord", "bar": bar, "intensity": round(bright, 3)})
        elif bar == 32:
            # Final glorious 2-bar Fm9 resonant resolve chord!
            pad_l, pad_r = synth_supersaw_chord([41, 53, 56, 60, 63, 67, 72], BAR_SEC * 2.0, 0.75)
            t_end = np.linspace(0.0, 1.0, len(pad_l))
            fade = (1.0 - t_end) ** 1.6
            add_segment(mix, bar_t0, pad_l * fade * 1.2, pad_r * fade * 1.2)
            p_l, p_r = synth_fm_carbon_pluck(77, BAR_SEC * 1.9, 0.8)
            add_segment(mix, bar_t0, p_l, p_r)
            events.append({"time": round(bar_t0, 4), "type": "finale", "bar": bar, "intensity": 1.0})

        if is_final_decay:
            continue

        # --- RISER BEFORE DROPS (Bar 7, Bar 15, Bar 25) ---
        if bar in (7, 15, 25):
            n_r = int(BAR_SEC * SR)
            tr = np.arange(n_r, dtype=np.float64) / SR
            frac = tr / BAR_SEC
            sweep_f = 220.0 * (2.0 ** (frac * 3.5))
            ph = 2.0 * np.pi * np.cumsum(sweep_f) / SR
            riser = (np.sin(ph) * 0.4 + rng.standard_normal(n_r) * 0.35) * (frac ** 2.2) * 0.32
            riser = one_pole_lp(riser, 5200.0)
            add_segment(mix, bar_t0, riser, riser * 0.9)
            events.append({"time": round(bar_t0, 4), "type": "riser", "bar": bar, "intensity": 0.9})

        # --- 16TH-NOTE SEQUENCER ---
        motif = motif_a if (bar % 2 == 0) else motif_b
        for step in range(16):
            st_t = bar_t0 + step * STEP_SEC

            # 1. KICK
            fire_kick = False
            kick_vel = 1.0
            if is_act1:
                if bar >= 2 and step in (0, 8):
                    fire_kick = True
                    kick_vel = 0.82
                elif bar == 7 and step in (0, 4, 8, 12, 14):
                    fire_kick = True
                    kick_vel = 0.95
            elif is_act2:
                if step in (0, 6, 10) or (bar % 2 == 1 and step == 14):  # Syncopated break/electro pulse
                    fire_kick = True
                    kick_vel = 0.95
            elif is_act3:
                # Driving 4-on-the-floor + offbeat ghost kicks
                if step in (0, 4, 8, 12):
                    fire_kick = True
                    kick_vel = 1.05
                elif bar % 2 == 1 and step == 15:
                    fire_kick = True
                    kick_vel = 0.72
            elif is_act4 and bar < 30:
                if step in (0, 8) or (bar < 28 and step in (4, 12)):
                    fire_kick = True
                    kick_vel = 0.9

            if fire_kick:
                ks = kick_sample if kick_vel >= 0.9 else kick_soft
                add_segment(mix, st_t, ks * kick_vel)
                events.append({"time": round(st_t, 4), "type": "kick", "bar": bar, "step": step, "intensity": round(kick_vel, 3)})

            # 2. SNARE
            fire_snare = False
            sn_vel = 1.0
            if is_act2 and step in (4, 12):
                fire_snare = True
                sn_vel = 0.88
            elif is_act3:
                if step in (4, 12):
                    fire_snare = True
                    sn_vel = 1.0
                elif bar in (19, 23, 25) and step in (14, 15):
                    fire_snare = True
                    sn_vel = 0.72
            elif is_act4 and bar < 30 and step == 8:  # Half-time majestic snare in Act IV
                fire_snare = True
                sn_vel = 0.92
            elif bar == 7 and step in (12, 14, 15):
                fire_snare = True
                sn_vel = 0.65 + 0.1 * (step - 12)

            if fire_snare:
                sl, sr = synth_snare(rng, 0.27)
                add_segment(mix, st_t, sl * sn_vel, sr * sn_vel)
                events.append({"time": round(st_t, 4), "type": "snare", "bar": bar, "step": step, "intensity": round(sn_vel, 3)})

            # 3. HI-HATS
            if (is_act1 and bar >= 4 and step % 2 == 0) or is_act2 or is_act3 or (is_act4 and bar < 30 and step % 2 == 0):
                is_open = is_act3 and (step % 4 == 2)
                hl, hr = synth_hat(rng, open_hat=is_open)
                h_gain = 0.55 if is_act1 else (0.85 if is_open else 0.72)
                if step % 2 == 1:
                    h_gain *= 0.62
                add_segment(mix, st_t, hl * h_gain, hr * h_gain)

            # 4. ACID / SUB BASSLINE
            if is_act1:
                if step in (0, 8):
                    bl, br = synth_acid_bass(root, STEP_SEC * 7.5, accent=0.15)
                    add_segment(mix, st_t, bl, br)
            elif is_act2:
                bass_pat = [0, 0, 12, 0, 7, 0, 10, 12, 0, 0, 12, 7, 5, 7, 10, 12]
                if step in (0, 2, 3, 6, 8, 10, 12, 14):
                    acc = 0.65 if step in (2, 6, 14) else 0.25
                    bl, br = synth_acid_bass(root + bass_pat[step], STEP_SEC * 1.85, accent=acc)
                    add_segment(mix, st_t, bl, br)
            elif is_act3:
                # Relentless rolling 16th octave acid bass!
                oct_shift = 12 if (step % 2 == 1) else 0
                fifth = 7 if step in (6, 14) else 0
                acc = 0.95 if step in (2, 6, 11, 14) else 0.35
                bl, br = synth_acid_bass(root + oct_shift + fifth, STEP_SEC * 0.95, accent=acc)
                add_segment(mix, st_t, bl, br)
            elif is_act4:
                if step == 0:
                    bl, br = synth_acid_bass(root, BAR_SEC * 0.95, accent=0.3)
                    add_segment(mix, st_t, bl, br)

            # 5. FM HEXAGONAL CARBON PLUCK / LEAD
            fire_pluck = False
            if is_act1 and (step % 2 == 0 or (bar >= 4 and step in (3, 11))):
                fire_pluck = True
            elif is_act2 and step in (0, 3, 6, 8, 11, 14):
                fire_pluck = True
            elif is_act3 and step % 2 == 0:
                fire_pluck = True
            elif is_act4 and step in (0, 4, 8, 12):
                fire_pluck = True

            if fire_pluck:
                note = harmony["scale"][motif[step] % len(harmony["scale"])] + (12 if is_act3 else 0)
                bright_p = 0.35 + 0.55 * ((step % 4 == 0) or is_act3)
                pl, pr = synth_fm_carbon_pluck(note, STEP_SEC * 3.2, bright=bright_p)
                add_segment(mix, st_t, pl, pr)
                if step % 4 == 0:
                    events.append({"time": round(st_t, 4), "type": "arp", "bar": bar, "step": step, "note": int(note), "intensity": round(bright_p, 3)})

            # 6. C64 DEMOSCENE 50Hz FAST ARPEGGIO TRIBUTE (Act II climax & Act III & Act IV shimmer)
            if (is_act2 and bar >= 12 and step in (0, 8)) or (is_act3 and step in (0, 6, 12)) or (is_act4 and bar < 31 and step == 0):
                dur_arp = STEP_SEC * (5.5 if is_act3 else 7.5)
                al, ar = synth_c64_arp(harmony["arp"], dur_arp)
                add_segment(mix, st_t, al, ar)

    # Spatial FX + Mastering Limiter
    mix = apply_stereo_delay_reverb(mix)

    # Subtle DC block + master bus glue saturation + true-peak normalization (-1.0 dBFS)
    mix -= np.mean(mix, axis=0, keepdims=True)
    mix = soft_clip(mix, 1.15)
    peak = float(np.max(np.abs(mix)))
    if peak > 1e-6:
        mix = mix * (0.89 / peak)

    # Smooth 25ms fade-in and 400ms fade-out
    fi = int(0.025 * SR)
    fo = int(0.45 * SR)
    mix[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
    mix[-fo:] *= np.linspace(1.0, 0.0, fo)[:, None]

    events.sort(key=lambda e: e["time"])
    return mix, acts, events


def compute_fft_envelopes(mix: np.ndarray, fps: int = 60) -> dict:
    """Computes 60 Hz normalized multi-band spectral energy envelopes (sub, bass, mid, high, rms)."""
    mono = 0.5 * (mix[:, 0] + mix[:, 1])
    num_frames = int(math.ceil(DURATION * fps))
    win_size = 2048
    hann = np.hanning(win_size)
    freqs = np.fft.rfftfreq(win_size, d=1.0 / SR)

    mask_sub = (freqs >= 25.0) & (freqs < 95.0)
    mask_bass = (freqs >= 95.0) & (freqs < 280.0)
    mask_mid = (freqs >= 280.0) & (freqs < 2400.0)
    mask_high = (freqs >= 2400.0) & (freqs <= 12000.0)

    sub_arr = np.zeros(num_frames, dtype=np.float64)
    bass_arr = np.zeros(num_frames, dtype=np.float64)
    mid_arr = np.zeros(num_frames, dtype=np.float64)
    high_arr = np.zeros(num_frames, dtype=np.float64)
    rms_arr = np.zeros(num_frames, dtype=np.float64)

    padded = np.pad(mono, (win_size // 2, win_size // 2))
    for i in range(num_frames):
        center = min(int(round((i / fps) * SR)), len(mono) - 1)
        chunk = padded[center:center + win_size] * hann
        rms_arr[i] = math.sqrt(float(np.mean(chunk * chunk)) + 1e-12)
        mag = np.abs(np.fft.rfft(chunk))
        sub_arr[i] = float(np.mean(mag[mask_sub]))
        bass_arr[i] = float(np.mean(mag[mask_bass]))
        mid_arr[i] = float(np.mean(mag[mask_mid]))
        high_arr[i] = float(np.mean(mag[mask_high]))

    def norm_smooth(arr: np.ndarray) -> list[float]:
        p98 = float(np.percentile(arr, 98.5))
        scaled = np.clip(arr / max(p98, 1e-6), 0.0, 1.25)
        # Asymmetric attack/release smoothing for buttery visuals
        out = np.zeros_like(scaled)
        cur = 0.0
        for idx, val in enumerate(scaled):
            coeff = 0.62 if val > cur else 0.22
            cur = cur + coeff * (float(val) - cur)
            out[idx] = round(min(cur, 1.25), 4)
        return out.tolist()

    return {
        "fps": fps,
        "frame_count": num_frames,
        "sub": norm_smooth(sub_arr),
        "bass": norm_smooth(bass_arr),
        "mid": norm_smooth(mid_arr),
        "high": norm_smooth(high_arr),
        "rms": norm_smooth(rms_arr),
    }


def export_audio_and_timeline(entry_root: Path) -> None:
    audio_dir = entry_root / "assets" / "audio"
    audio_dir.mkdir(parents=True, exist_ok=True)
    mp3_path = audio_dir / "allotrope_c6.mp3"
    timeline_path = entry_root / "assets" / "timeline.json"

    print(f"[ALLOTROPE // C-6] Synthesizing {DURATION:.2f}s stereo soundtrack @ {SR} Hz ({BPM} BPM)...")
    mix, acts, events = build_soundtrack_and_events()
    envelopes = compute_fft_envelopes(mix, fps=60)

    # Write temporary 16-bit PCM WAV and encode to high-bitrate MP3 via ffmpeg
    pcm16 = np.clip(mix * 32767.0, -32768, 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp_wav:
        tmp_wav_path = Path(tmp_wav.name)

    try:
        with wave.open(str(tmp_wav_path), "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            wf.writeframes(pcm16.tobytes())

        subprocess.run(
            [
                "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
                "-i", str(tmp_wav_path),
                "-codec:a", "libmp3lame", "-b:a", "256k",
                str(mp3_path),
            ],
            check=True,
        )
    finally:
        if tmp_wav_path.exists():
            tmp_wav_path.unlink()

    timeline = {
        "title": "ALLOTROPE // C-6",
        "bpm": BPM,
        "beat_sec": BEAT_SEC,
        "bar_sec": BAR_SEC,
        "num_bars": NUM_BARS,
        "duration_sec": DURATION,
        "acts": acts,
        "envelopes": envelopes,
        "events": events,
    }
    timeline_path.write_text(json.dumps(timeline, indent=2), encoding="utf-8")
    print(f"[ALLOTROPE // C-6] Wrote {mp3_path} ({mp3_path.stat().st_size / 1024:.1f} KB)")
    print(f"[ALLOTROPE // C-6] Wrote {timeline_path} ({len(events)} sync events, {envelopes['frame_count']} FFT frames)")


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    export_audio_and_timeline(root)
