#!/usr/bin/env python3
"""Rebuild the deterministic stereo soundtrack for PELAGIC // THE BLUE ARCHIVE."""

import math
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets" / "audio" / "pelagic_archive.wav"
SAMPLE_RATE = 22050
DURATION = 70.0
BPM = 96.0
ACT_LENGTH = 17.5
TAU = math.tau
CHORDS = (
    (110.0, 130.813, 164.814),
    (98.0, 123.471, 146.832),
    (130.813, 155.563, 196.0),
    (87.307, 110.0, 130.813),
)
LEAD_NOTES = (
    (440.0, 523.251, 659.255, 783.991),
    (392.0, 493.883, 587.330, 783.991),
    (523.251, 622.254, 783.991, 932.328),
    (349.228, 440.0, 523.251, 698.456),
)
LEAD_PATTERN = (0, 2, 1, 2, 3, 2, 1, 0)


def sample_at(time: float) -> tuple[float, float]:
    act = min(3, int(time // ACT_LENGTH))
    beat_length = 60.0 / BPM
    beat_position = time / beat_length
    beat_index = int(beat_position)
    beat_age = (beat_position - beat_index) * beat_length
    beat_in_bar = beat_index % 4
    chord = CHORDS[act]
    bass = math.sin(TAU * chord[0] * 0.5 * time) * 0.11
    pad = 0.0
    for voice, frequency in enumerate(chord):
        phase = TAU * frequency * time + voice * 0.37
        pad += math.sin(phase) * 0.035
        pad += math.sin(phase * 2.0 + 0.2) * 0.009

    kick = 0.0
    if beat_in_bar in (0, 2):
        kick_phase = TAU * (45.0 * beat_age + 43.0 * 0.035 * (1.0 - math.exp(-beat_age / 0.035)))
        kick = math.sin(kick_phase) * math.exp(-beat_age * 19.0) * 0.24

    snare = 0.0
    if beat_in_bar in (1, 3):
        snare_envelope = math.exp(-beat_age * 24.0)
        snare = (
            math.sin(TAU * 190.0 * beat_age)
            + 0.55 * math.sin(TAU * 920.0 * beat_age)
            + 0.28 * math.sin(TAU * 1680.0 * beat_age)
        ) * snare_envelope * 0.055

    subdivision = beat_length * 0.5
    step_position = time / subdivision
    step_index = int(step_position)
    step_age = (step_position - step_index) * subdivision
    step_in_bar = step_index % 8
    lead = 0.0
    if step_in_bar in (0, 2, 3, 5, 7):
        note = LEAD_NOTES[act][LEAD_PATTERN[step_in_bar]]
        envelope = math.exp(-step_age * 4.8)
        lead = (
            math.sin(TAU * note * step_age)
            + 0.24 * math.sin(TAU * note * 2.0 * step_age + 0.35)
        ) * envelope * 0.105

    hat = 0.0
    if step_in_bar % 2 == 1:
        hat_envelope = math.exp(-step_age * 58.0)
        hat = (
            math.sin(TAU * 1780.0 * time)
            * math.sin(TAU * 2933.0 * time)
            * hat_envelope
            * 0.035
        )

    shimmer = math.sin(TAU * chord[2] * 3.0 * time + math.sin(time * 0.21) * 1.5) * 0.012
    swell = 0.78 + 0.22 * math.sin(TAU * time / ACT_LENGTH - math.pi * 0.5) ** 2
    center = (bass + pad + kick + snare + lead + hat + shimmer) * swell
    stereo = lead * math.sin(TAU * time / 11.0) * 0.18 + shimmer * math.cos(TAU * time / 7.0) * 0.2
    left = center - stereo
    right = center + stereo
    return left, right


def main() -> None:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    frame_count = int(SAMPLE_RATE * DURATION)
    with wave.open(str(OUTPUT), "wb") as stream:
        stream.setnchannels(2)
        stream.setsampwidth(2)
        stream.setframerate(SAMPLE_RATE)
        block = bytearray()
        for frame in range(frame_count):
            time = frame / SAMPLE_RATE
            fade_in = min(1.0, time / 0.45)
            fade_out = min(1.0, (DURATION - time) / 2.8)
            left, right = sample_at(time)
            for value in (left, right):
                scaled = max(-0.92, min(0.92, value * fade_in * fade_out))
                block.extend(struct.pack("<h", int(scaled * 32767)))
            if len(block) >= 65536:
                stream.writeframesraw(block)
                block.clear()
        if block:
            stream.writeframesraw(block)
    print(f"Wrote {OUTPUT} ({DURATION:.0f}s, {SAMPLE_RATE} Hz, stereo)")


if __name__ == "__main__":
    main()
