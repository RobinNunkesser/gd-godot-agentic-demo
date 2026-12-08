#!/usr/bin/env python3
"""
Procedural Demoscene Audio & Timeline Synthesizer for "KINETIC SINGULARITY // 4.7".
Generates a 60.0s, 128 BPM stereo soundtrack (48 kHz) and frame-accurate timeline.json.
"""

import json
import math
import os
import subprocess
import wave
import numpy as np

SAMPLE_RATE = 48000
BPM = 128.0
BEAT_SEC = 60.0 / BPM  # 0.46875s
BAR_SEC = BEAT_SEC * 4.0  # 1.875s
TOTAL_BARS = 32
DURATION_SEC = TOTAL_BARS * BAR_SEC  # 60.0s
NUM_SAMPLES = int(SAMPLE_RATE * DURATION_SEC)
FPS = 60

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO_DIR = os.path.join(ROOT_DIR, "assets", "audio")
WAV_PATH = os.path.join(AUDIO_DIR, "singularity_track.wav")
OGG_PATH = os.path.join(AUDIO_DIR, "singularity_track.mp3")
TIMELINE_PATH = os.path.join(AUDIO_DIR, "timeline.json")


def midi_to_hz(midi_note: float) -> float:
    return 440.0 * (2.0 ** ((midi_note - 69.0) / 12.0))


def make_kick(length_sec: float = 0.38) -> np.ndarray:
    n = int(SAMPLE_RATE * length_sec)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # Exponential pitch sweep from 165 Hz down to 44 Hz
    freq = 44.0 + 121.0 * np.exp(-t * 28.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SAMPLE_RATE
    body = np.sin(phase) * np.exp(-t * 7.5)
    # Click transient
    click = np.sin(2.0 * np.pi * 1800.0 * t) * np.exp(-t * 95.0) * 0.35
    env = np.minimum(1.0, t / 0.002)
    sig = np.tanh((body + click) * 1.45) * env * 0.92
    return np.stack([sig, sig], axis=1)


def make_snare(length_sec: float = 0.28, seed: int = 42) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = int(SAMPLE_RATE * length_sec)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # Body tone
    freq = 185.0 + 110.0 * np.exp(-t * 35.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SAMPLE_RATE
    tone = np.sin(phase) * np.exp(-t * 16.0) * 0.45
    # Stereo white noise burst, high-passed via simple diff
    noise_l = rng.standard_normal(n)
    noise_r = rng.standard_normal(n)
    noise_l = np.diff(noise_l, prepend=0.0)
    noise_r = np.diff(noise_r, prepend=0.0)
    noise_env = np.exp(-t * 14.0)
    l = np.tanh((tone + noise_l * noise_env * 0.55) * 1.3) * 0.65
    r = np.tanh((tone + noise_r * noise_env * 0.55) * 1.3) * 0.65
    return np.stack([l, r], axis=1)


def make_hihat(closed: bool = True, seed: int = 99) -> np.ndarray:
    rng = np.random.default_rng(seed)
    length_sec = 0.075 if closed else 0.26
    n = int(SAMPLE_RATE * length_sec)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # Metallic FM cluster + crisp noise
    freqs = [312.0, 445.0, 588.0, 790.0, 1040.0]
    metal = np.zeros(n)
    for f in freqs:
        metal += np.sign(np.sin(2.0 * np.pi * f * t))
    metal /= len(freqs)
    noise = rng.standard_normal(n)
    raw = metal * 0.4 + noise * 0.6
    # Simple 2nd-order high-pass approximation
    hp = np.diff(np.diff(raw, prepend=0.0), prepend=0.0)
    decay = 48.0 if closed else 14.0
    env = np.exp(-t * decay) * np.minimum(1.0, t / 0.001)
    sig = np.tanh(hp * 0.6) * env * (0.28 if closed else 0.34)
    return np.stack([sig * 0.95, sig * 1.05], axis=1)


def place_sample(buf: np.ndarray, sample: np.ndarray, start_sec: float, gain: float = 1.0) -> None:
    idx = int(round(start_sec * SAMPLE_RATE))
    if idx >= buf.shape[0] or idx < 0:
        return
    end = min(buf.shape[0], idx + sample.shape[0])
    count = end - idx
    buf[idx:end] += sample[:count] * gain


def synth_bass_note(freq: float, dur_sec: float, cutoff_mod: float = 1.0) -> np.ndarray:
    n = int(round(dur_sec * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # Saw + Sub + FM grit
    phase = 2.0 * np.pi * freq * t
    sub = np.sin(phase * 0.5) * 0.55
    mod = np.sin(phase * 2.0) * (1.2 * cutoff_mod * np.exp(-t * 8.0) + 0.35)
    fm = np.sin(phase + mod) * 0.55
    env = np.minimum(1.0, t / 0.004) * np.exp(-t * 4.5) * np.minimum(1.0, (dur_sec - t) / 0.01)
    sig = np.tanh((sub + fm) * 1.2) * env * 0.48
    return np.stack([sig, sig], axis=1)


def synth_arp_note(freq: float, dur_sec: float, pan: float = 0.0, bright: float = 1.0) -> np.ndarray:
    n = int(round(dur_sec * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # Detuned supersaw-ish pair + shimmer octave
    p1 = 2.0 * np.pi * freq * 0.996 * t
    p2 = 2.0 * np.pi * freq * 1.004 * t
    p3 = 2.0 * np.pi * freq * 2.0 * t
    wave_sig = (
        np.sin(p1 + 0.6 * bright * np.sin(p1 * 2.0) * np.exp(-t * 10.0))
        + np.sin(p2 + 0.6 * bright * np.sin(p2 * 2.0) * np.exp(-t * 10.0))
        + 0.35 * bright * np.sin(p3)
    ) / 2.2
    env = np.minimum(1.0, t / 0.003) * np.exp(-t * 9.5) * np.minimum(1.0, (dur_sec - t) / 0.008)
    sig = wave_sig * env * 0.30
    l_gain = math.cos((pan + 1.0) * math.pi * 0.25)
    r_gain = math.sin((pan + 1.0) * math.pi * 0.25)
    return np.stack([sig * l_gain, sig * r_gain], axis=1)


def synth_pad_chord(freqs: list[float], dur_sec: float, brightness: float = 0.7) -> np.ndarray:
    n = int(round(dur_sec * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    l = np.zeros(n)
    r = np.zeros(n)
    for i, f in enumerate(freqs):
        detune = 1.0 + (i - 1.5) * 0.0035
        l += np.sin(2.0 * np.pi * f * detune * t)
        r += np.sin(2.0 * np.pi * f * (2.0 - detune) * t)
        l += 0.25 * brightness * np.sin(2.0 * np.pi * f * 2.0 * detune * t)
        r += 0.25 * brightness * np.sin(2.0 * np.pi * f * 2.0 * (2.0 - detune) * t)
    l /= max(1.0, len(freqs))
    r /= max(1.0, len(freqs))
    attack = np.minimum(1.0, t / 0.35)
    release = np.minimum(1.0, (dur_sec - t) / 0.35)
    env = attack * release
    return np.stack([l * env * 0.22, r * env * 0.22], axis=1)


def generate() -> None:
    os.makedirs(AUDIO_DIR, exist_ok=True)
    buf = np.zeros((NUM_SAMPLES, 2), dtype=np.float64)

    kick = make_kick()
    snare = make_snare()
    hat_c = make_hihat(closed=True)
    hat_o = make_hihat(closed=False)

    # Harmonic progression (C minor -> Ab major -> Eb major -> Bb major / G minor)
    chords = [
        [48, 55, 60, 63, 67],  # Cm9-ish
        [44, 51, 56, 60, 63],  # Abmaj7
        [51, 58, 63, 67, 70],  # Ebmaj7
        [46, 53, 58, 62, 65],  # Bb
    ]
    arp_scales = [
        [60, 63, 67, 70, 72, 75, 79],
        [56, 60, 63, 67, 68, 72, 75],
        [63, 67, 70, 74, 75, 79, 82],
        [58, 62, 65, 69, 70, 74, 77],
    ]

    beat_times = []
    kick_times = []
    snare_times = []

    for bar in range(TOTAL_BARS):
        bar_start = bar * BAR_SEC
        act = bar // 8  # 0, 1, 2, 3
        chord_idx = bar % 4
        chord_freqs = [midi_to_hz(m) for m in chords[chord_idx][1:]]
        bass_midi = chords[chord_idx][0] - 12

        # Pad chord on every bar (stronger in Act 1, 3, 4)
        pad_gain = [0.75, 0.45, 1.05, 0.95][act]
        if not (act == 3 and bar == 31):
            place_sample(buf, synth_pad_chord(chord_freqs, BAR_SEC * 1.02, brightness=0.5 + 0.2 * act), bar_start, pad_gain)

        for beat in range(4):
            t_beat = bar_start + beat * BEAT_SEC
            beat_times.append(round(t_beat, 5))

            # Kick pattern
            play_kick = False
            if act == 0:
                play_kick = (bar >= 4 and beat in (0, 2)) or (bar >= 6)
            elif act in (1, 2):
                play_kick = True
            elif act == 3:
                play_kick = (bar < 30) or (bar == 30 and beat < 2)
            if play_kick:
                place_sample(buf, kick, t_beat, 1.0 if act >= 1 else 0.78)
                kick_times.append(round(t_beat, 5))

            # Snare / clap on 2 and 4
            if act >= 1 and beat in (1, 3) and bar < 31:
                place_sample(buf, snare, t_beat, 0.92)
                snare_times.append(round(t_beat, 5))

            # 16th-note grid per beat
            for sub in range(4):
                t_sub = t_beat + sub * (BEAT_SEC / 4.0)
                step = beat * 4 + sub

                # Hi-hats
                if act == 0 and bar >= 2 and sub in (0, 2):
                    place_sample(buf, hat_c, t_sub, 0.45)
                elif act >= 1 and bar < 31:
                    if sub == 2:
                        place_sample(buf, hat_o if act >= 2 else hat_c, t_sub, 0.75)
                    elif sub in (1, 3):
                        place_sample(buf, hat_c, t_sub, 0.50)

                # Rolling 16th bassline
                if (act == 0 and bar >= 4 and sub in (0, 2)) or (act >= 1 and bar < 30):
                    oct_shift = 12 if (sub == 2 and act >= 1) else 0
                    b_freq = midi_to_hz(bass_midi + oct_shift)
                    b_gain = 0.85 if sub != 0 else 0.55  # subtle sidechain duck on kick
                    place_sample(buf, synth_bass_note(b_freq, BEAT_SEC * 0.24, cutoff_mod=0.7 + 0.35 * act), t_sub, b_gain)

                # Arpeggio lead
                if bar < 31 and (act != 0 or sub % 2 == 0):
                    scale = arp_scales[chord_idx]
                    note_midi = scale[(step + bar * 3) % len(scale)]
                    if act == 2 and step % 4 == 0:
                        note_midi += 12
                    pan = math.sin(step * 0.7 + bar) * 0.65
                    a_gain = [0.55, 0.75, 0.95, 0.85][act]
                    place_sample(buf, synth_arp_note(midi_to_hz(note_midi), BEAT_SEC * 0.28, pan=pan, bright=0.6 + 0.25 * act), t_sub, a_gain)

    # Final crystalline tail fade in last 2.0s
    fade_samples = int(2.0 * SAMPLE_RATE)
    buf[-fade_samples:, 0] *= np.linspace(1.0, 0.0, fade_samples)
    buf[-fade_samples:, 1] *= np.linspace(1.0, 0.0, fade_samples)

    # Master soft limiter & normalization
    buf = np.tanh(buf * 1.08)
    peak = np.max(np.abs(buf))
    if peak > 0.0:
        buf = buf / peak * 0.92

    pcm = np.clip(buf * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(WAV_PATH, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm.tobytes())

    # Convert to MP3 with ffmpeg
    subprocess.run(
        ["ffmpeg", "-y", "-i", WAV_PATH, "-c:a", "libmp3lame", "-b:a", "192k", OGG_PATH],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    os.remove(WAV_PATH)

    # Compute 60 fps envelope curves from synthesized buffer for zero-latency Godot reactivity
    hop = SAMPLE_RATE // FPS
    num_frames = int(DURATION_SEC * FPS)
    rms_curve = []
    kick_env = []
    snare_env = []

    kick_set = np.array(kick_times)
    snare_set = np.array(snare_times)

    for f in range(num_frames):
        s0 = f * hop
        s1 = min(NUM_SAMPLES, s0 + hop)
        chunk = buf[s0:s1]
        rms = float(np.sqrt(np.mean(chunk ** 2))) if len(chunk) > 0 else 0.0
        rms_curve.append(round(min(1.0, rms * 2.1), 4))

        t = f / float(FPS)
        # Kick decay envelope
        prev_k = kick_set[kick_set <= t]
        k_val = float(np.exp(-(t - prev_k[-1]) * 8.5)) if len(prev_k) > 0 else 0.0
        kick_env.append(round(k_val, 4))

        prev_s = snare_set[snare_set <= t]
        s_val = float(np.exp(-(t - prev_s[-1]) * 10.0)) if len(prev_s) > 0 else 0.0
        snare_env.append(round(s_val, 4))

    timeline = {
        "title": "KINETIC SINGULARITY // 4.7",
        "bpm": BPM,
        "duration_sec": DURATION_SEC,
        "fps": FPS,
        "acts": [
            {"id": 0, "name": "ACT I // QUANTUM LATTICE", "start_sec": 0.0, "end_sec": 15.0},
            {"id": 1, "name": "ACT II // KINETIC SWARM", "start_sec": 15.0, "end_sec": 30.0},
            {"id": 2, "name": "ACT III // GYROID CATHEDRAL", "start_sec": 30.0, "end_sec": 45.0},
            {"id": 3, "name": "ACT IV // SINGULARITY COLLAPSE", "start_sec": 45.0, "end_sec": 60.0},
        ],
        "beat_times": beat_times,
        "kick_times": kick_times,
        "snare_times": snare_times,
        "rms_curve": rms_curve,
        "kick_env": kick_env,
        "snare_env": snare_env,
    }

    with open(TIMELINE_PATH, "w", encoding="utf-8") as fp:
        json.dump(timeline, fp, separators=(",", ":"))

    print(f"Generated {OGG_PATH} ({os.path.getsize(OGG_PATH)} bytes) and {TIMELINE_PATH} ({num_frames} frames)")


if __name__ == "__main__":
    generate()
