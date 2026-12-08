#!/usr/bin/env python3
import json
import math
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
ASSET_DIR = ROOT / "assets" / "audio"
ASSET_DIR.mkdir(parents=True, exist_ok=True)

duration = 60.0
fps = 60
sr = 44100
bpm = 120
beat = 60.0 / bpm

t = np.arange(int(duration * sr), dtype=np.float64) / sr
mix = np.zeros_like(t)
rms = []
kick_env = []
snare_env = []

for i, ti in enumerate(t):
    phase = ti % beat
    beat_index = int(ti / beat)
    act = min(3, int(ti / 15.0))

    kick = math.exp(-phase * 18.0) * math.sin(2 * math.pi * (48.0 - 24.0 * phase) * ti)
    kick = kick if beat_index % 2 == 0 else kick * 0.72

    snare_phase = (ti - beat * 0.5) % (beat * 2.0)
    snare = math.exp(-snare_phase * 24.0) * np.random.default_rng(beat_index).standard_normal() * 0.18

    scale = [0.0, 2.0, 5.0, 7.0]
    degree = (beat_index + act * 2) % 7
    midi = 48 + scale[act] + degree
    if act == 3:
        midi = 48 + (degree * 2 % 12)
    freq = 440.0 * (2.0 ** ((midi - 69) / 12.0))
    pad = (math.sin(2 * math.pi * freq * ti) +
           0.45 * math.sin(2 * math.pi * freq * 2.01 * ti)) * (0.07 + act * 0.012)

    arp_step = beat_index % 8
    arp_freq = 440.0 * (2.0 ** (((60 + [0, 7, 12, 15, 10, 7, 3, 5][arp_step] - 69) / 12.0)))
    arp_phase = ti % beat
    arp = math.sin(2 * math.pi * arp_freq * ti) * math.exp(-arp_phase * 7.0) * 0.10

    bass_freq = 55.0 * (1.0 + act * 0.08)
    bass = math.sin(2 * math.pi * bass_freq * ti) * math.exp(-phase * 2.5) * 0.15

    mix[i] = kick * 0.42 + snare + pad + arp + bass

# Fade and soft limiting
fade = np.minimum(np.arange(len(t)) / (sr * 1.5), 1.0)
fade *= np.minimum((len(t) - np.arange(len(t))) / (sr * 2.0), 1.0)
mix = np.tanh(mix * 1.35) * fade * 0.72

pcm = np.clip(mix * 32767.0, -32768, 32767).astype("<i2")
with wave.open(str(ASSET_DIR / "phase_shift.wav"), "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(sr)
    wav.writeframes(pcm.tobytes())

for frame in range(fps * int(duration)):
    start = int(frame * sr / fps)
    end = int((frame + 1) * sr / fps)
    window = mix[start:end]
    rms.append(float(min(1.0, np.sqrt(np.mean(window * window)) * 4.5)))
    ti = frame / fps
    beat_phase = (ti % beat) / beat
    kick_env.append(float(math.exp(-beat_phase * 12.0) if int(ti / beat) % 2 == 0 else math.exp(-beat_phase * 9.0) * 0.55))
    snare_phase = (ti - beat * 0.5) % (beat * 2.0)
    snare_env.append(float(math.exp(-snare_phase * 16.0)))

timeline = {
    "duration_sec": duration,
    "fps": fps,
    "bpm": bpm,
    "rms_curve": rms,
    "kick_env": kick_env,
    "snare_env": snare_env,
    "acts": [
        {"name": "ACT I // BLUEPRINT"},
        {"name": "ACT II // FRACTURE"},
        {"name": "ACT III // OVERDRIVE"},
        {"name": "ACT IV // RESOLUTION"}
    ]
}
with (ASSET_DIR / "timeline.json").open("w", encoding="utf-8") as handle:
    json.dump(timeline, handle)

print("Generated", ASSET_DIR / "phase_shift.wav")
print("Generated", ASSET_DIR / "timeline.json")
