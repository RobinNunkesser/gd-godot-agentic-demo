#!/usr/bin/env python3
"""Rebuild the deterministic soundtrack and animation timeline for SPECTRAL ARCA."""

from __future__ import annotations

import json
import math
import random
import struct
import wave
from pathlib import Path


DURATION_SECONDS = 72.0
SAMPLE_RATE = 22050
TIMELINE_FPS = 60
BPM = 96.0
BEAT_SECONDS = 60.0 / BPM
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "assets" / "audio"
TAU = 2.0 * math.pi


def beat_state(time: float) -> tuple[int, float, float, float, float]:
    beat_position = time / BEAT_SECONDS
    beat_index = int(beat_position)
    phase = (beat_position - beat_index) * BEAT_SECONDS
    half_phase = (beat_position * 2.0 % 1.0) * BEAT_SECONDS * 0.5
    kick = math.exp(-phase * 15.0)
    snare = math.exp(-phase * 18.0) if beat_index % 4 in (1, 3) else 0.0
    return beat_index, phase, half_phase, kick, snare


def soft_clip(value: float) -> float:
    return math.tanh(value * 1.35)


def synth_sample(time: float, noise: float) -> tuple[float, float, float, float]:
    beat_index, phase, half_phase, kick, snare = beat_state(time)
    act = min(int(time // 18.0), 3)

    kick_wave = math.sin(TAU * (48.0 * phase + 5.4 * (1.0 - math.exp(-phase * 25.0)))) * kick
    snare_noise = noise * snare
    hat = noise * math.exp(-half_phase * 52.0) * (0.30 if act > 0 else 0.18)

    progression = (55.0, 65.406, 73.416, 48.999)
    root = progression[act]
    bass = math.sin(TAU * root * time) + 0.24 * math.sin(TAU * root * 2.0 * time)
    bass *= (0.16 + kick * 0.15)

    chord_roots = (0.0, 7.0, 12.0)
    pad = 0.0
    for semitone in chord_roots:
        frequency = root * 2.0 ** (semitone / 12.0)
        pad += math.sin(TAU * frequency * time + act * 0.7) * 0.025
    pad *= 0.65 + 0.35 * math.sin(time * 0.23)

    note_pattern = (0, 7, 12, 10, 7, 3, 12, 15)
    note = note_pattern[beat_index % len(note_pattern)]
    pluck_frequency = root * 2.0 * 2.0 ** (note / 12.0)
    pluck = math.sin(TAU * pluck_frequency * time) * math.exp(-phase * 6.5) * (0.07 + act * 0.018)

    transition = 1.0
    local_time = time % 18.0
    if local_time > 16.8:
        transition = 0.55 + 0.45 * math.sin((local_time - 16.8) / 1.2 * math.pi)

    fade_in = min(1.0, time / 1.5)
    fade_out = min(1.0, (DURATION_SECONDS - time) / 2.2)
    envelope = max(0.0, min(fade_in, fade_out))
    value = (kick_wave * 0.68 + snare_noise * 0.24 + hat * 0.10 + bass + pad + pluck) * envelope * transition
    return soft_clip(value), kick, snare, math.exp(-half_phase * 20.0)


def generate_wave(path: Path) -> None:
    random_source = random.Random(0x5A11C)
    frame_count = int(DURATION_SECONDS * SAMPLE_RATE)
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(SAMPLE_RATE)
        chunk = bytearray()
        for index in range(frame_count):
            time = index / SAMPLE_RATE
            noise = random_source.random() * 2.0 - 1.0
            value, _, _, _ = synth_sample(time, noise)
            chunk.extend(struct.pack("<h", int(max(-1.0, min(1.0, value)) * 32767.0)))
            if len(chunk) >= 65536:
                output.writeframesraw(chunk)
                chunk.clear()
        if chunk:
            output.writeframesraw(chunk)


def rounded(value: float) -> float:
    return round(value, 5)


def generate_timeline(path: Path) -> None:
    frame_count = int(DURATION_SECONDS * TIMELINE_FPS)
    rms_curve: list[float] = []
    kick_curve: list[float] = []
    snare_curve: list[float] = []
    for frame in range(frame_count):
        time = frame / TIMELINE_FPS
        _, _, _, kick, snare = beat_state(time)
        act = min(int(time // 18.0), 3)
        harmonic = 0.5 + 0.5 * math.sin(time * (0.43 + act * 0.04) + act)
        rms = 0.22 + 0.22 * harmonic + 0.22 * kick + 0.12 * snare
        rms_curve.append(rounded(rms))
        kick_curve.append(rounded(kick))
        snare_curve.append(rounded(snare))

    payload = {
        "title": "SPECTRAL ARCA",
        "duration_sec": DURATION_SECONDS,
        "sample_rate": SAMPLE_RATE,
        "fps": TIMELINE_FPS,
        "frame_count": frame_count,
        "bpm": BPM,
        "acts": [
            {"start": 0.0, "end": 18.0, "name": "SIGNAL BLOOM"},
            {"start": 18.0, "end": 36.0, "name": "ORBITAL LOGIC"},
            {"start": 36.0, "end": 54.0, "name": "MONOLITH ENGINE"},
            {"start": 54.0, "end": 72.0, "name": "RETURN TO LIGHT"},
        ],
        "rms_curve": rms_curve,
        "kick_env": kick_curve,
        "snare_env": snare_curve,
    }
    path.write_text(json.dumps(payload, separators=(",", ":")), encoding="utf-8")


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    wave_path = OUTPUT_DIR / "spectral_arca.wav"
    timeline_path = OUTPUT_DIR / "timeline.json"
    generate_wave(wave_path)
    generate_timeline(timeline_path)
    print(f"Generated {wave_path}")
    print(f"Generated {timeline_path}")


if __name__ == "__main__":
    main()
