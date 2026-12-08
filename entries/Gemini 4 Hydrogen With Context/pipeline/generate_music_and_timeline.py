#!/usr/bin/env python3
"""
Agentic Audio & Beat-Timeline Pipeline:
Reads /Users/nunkesser/Music/Logic/Bounces/demo_modern_logic.wav,
extracts exact RMS energy envelopes (bass / mid / high) and spectral-flux
beat/drop timestamps using NumPy FFT, and writes:
  - assets/audio/demo_modern_logic.mp3 (copied/encoded)
  - assets/audio/timeline.json (beat timestamps & 30Hz energy curve)
"""

import json
import os
import shutil
import subprocess
import wave
import numpy as np

WAV_SRC = "/Users/nunkesser/Music/Logic/Bounces/demo_modern_logic.wav"
DEMO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO_DIR = os.path.join(DEMO_ROOT, "assets", "audio")
os.makedirs(AUDIO_DIR, exist_ok=True)

MP3_OUT = os.path.join(AUDIO_DIR, "demo_modern_logic.mp3")
TIMELINE_OUT = os.path.join(AUDIO_DIR, "timeline.json")


def read_wav_mono(path: str) -> tuple[int, np.ndarray]:
    with wave.open(path, "rb") as wf:
        sr = wf.getframerate()
        n_channels = wf.getnchannels()
        n_frames = wf.getnframes()
        raw = wf.readframes(n_frames)
    samples = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    if n_channels > 1:
        samples = samples.reshape(-1, n_channels).mean(axis=1)
    return sr, samples


def analyze_audio(sr: int, samples: np.ndarray) -> dict:
    duration = len(samples) / sr
    fps = 30.0
    hop = int(sr / fps)
    win_size = 2048
    window = np.hanning(win_size)
    freqs = np.fft.rfftfreq(win_size, 1.0 / sr)

    bass_mask = (freqs >= 30.0) & (freqs < 180.0)
    mid_mask = (freqs >= 180.0) & (freqs < 2200.0)
    high_mask = (freqs >= 2200.0) & (freqs < 10000.0)

    bass_env = []
    mid_env = []
    high_env = []
    flux = []
    prev_mag = None

    for start in range(0, len(samples) - win_size, hop):
        frame = samples[start : start + win_size] * window
        mag = np.abs(np.fft.rfft(frame))
        bass_env.append(float(np.sqrt(np.mean(mag[bass_mask] ** 2))))
        mid_env.append(float(np.sqrt(np.mean(mag[mid_mask] ** 2))))
        high_env.append(float(np.sqrt(np.mean(mag[high_mask] ** 2))))
        if prev_mag is None:
            flux.append(0.0)
        else:
            diff = np.maximum(0.0, mag - prev_mag)
            flux.append(float(np.sum(diff)))
        prev_mag = mag

    def norm(arr: list[float]) -> list[float]:
        a = np.array(arr, dtype=np.float32)
        p98 = float(np.percentile(a, 98)) if len(a) > 0 else 1.0
        if p98 <= 1e-6:
            return [0.0] * len(arr)
        return [round(float(np.clip(v / p98, 0.0, 1.0)), 4) for v in a]

    bass_n = norm(bass_env)
    mid_n = norm(mid_env)
    high_n = norm(high_env)

    # Peak-picking on spectral flux with minimum 0.28s spacing
    flux_arr = np.array(flux, dtype=np.float32)
    threshold = float(np.mean(flux_arr) + 0.85 * np.std(flux_arr))
    min_gap = int(0.28 * fps)
    beats = []
    drops = []
    last_beat_idx = -min_gap
    for i in range(1, len(flux_arr) - 1):
        if (
            flux_arr[i] > threshold
            and flux_arr[i] >= flux_arr[i - 1]
            and flux_arr[i] >= flux_arr[i + 1]
            and (i - last_beat_idx) >= min_gap
        ):
            t = round(i / fps, 3)
            strength = round(float(min(1.0, flux_arr[i] / (threshold * 1.8))), 3)
            beats.append({"time": t, "strength": strength})
            if bass_n[i] > 0.72 and strength > 0.65:
                drops.append(t)
            last_beat_idx = i

    return {
        "source": "demo_modern_logic.wav",
        "loop_duration": round(duration, 3),
        "total_demo_duration": round(duration * 3.0, 3),
        "sample_rate": sr,
        "envelope_fps": fps,
        "acts": [
            {"id": 1, "name": "ACT I // SDF RAYMARCHING (PURE MATH)", "start": 0.0, "end": round(duration, 3)},
            {"id": 2, "name": "ACT II // PROCEDURAL BPY + MULTIMESH PHYSICS", "start": round(duration, 3), "end": round(duration * 2.0, 3)},
            {"id": 3, "name": "ACT III // META-TELEMETRY & FREE CAMERA", "start": round(duration * 2.0, 3), "end": round(duration * 3.0, 3)},
        ],
        "beats": beats,
        "drops": drops,
        "bass": bass_n,
        "mid": mid_n,
        "high": high_n,
    }


def main() -> None:
    if not os.path.exists(WAV_SRC):
        raise FileNotFoundError(f"Missing Logic Pro bounce: {WAV_SRC}")

    subprocess.run(
        ["ffmpeg", "-y", "-i", WAV_SRC, "-c:a", "libmp3lame", "-q:a", "2", MP3_OUT],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    sr, samples = read_wav_mono(WAV_SRC)
    timeline = analyze_audio(sr, samples)
    with open(TIMELINE_OUT, "w", encoding="utf-8") as f:
        json.dump(timeline, f, indent=2)
    print(
        f"Generated {MP3_OUT} and {TIMELINE_OUT}: "
        f"loop={timeline['loop_duration']}s, beats={len(timeline['beats'])}, drops={len(timeline['drops'])}"
    )


if __name__ == "__main__":
    main()
