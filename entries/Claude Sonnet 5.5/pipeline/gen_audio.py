#!/usr/bin/env python3
"""Reproducible audio + timeline generator (numpy only).
Usage: python3 gen_audio.py   (writes ../assets/audio/track.wav + timeline.json)
120 BPM, 32 bars = 64 s, 3 acts (bars 0-8, 8-20, 20-32)."""
import json, wave, pathlib
import numpy as np

SR = 32000
BPM = 120.0
BEAT = 60.0 / BPM
BARS = 32
DUR = BARS * 4 * BEAT
N = int(SR * DUR)
FPS = 60
rng = np.random.default_rng(55)
out = pathlib.Path(__file__).resolve().parent.parent / "assets" / "audio"
out.mkdir(parents=True, exist_ok=True)

mix = np.zeros(N, dtype=np.float64)
kick_env = np.zeros(N)
bass_env = np.zeros(N)
hat_env = np.zeros(N)

def add(buf, start, sig, gain=1.0):
    i = int(start * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i] * gain

def kick():
    t = np.arange(int(0.35 * SR)) / SR
    f = 45 + 110 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 9)

def hat(open_=False):
    n = int((0.25 if open_ else 0.05) * SR)
    t = np.arange(n) / SR
    x = rng.standard_normal(n)
    x = np.diff(x, prepend=0)  # crude highpass
    return x * np.exp(-t * (14 if open_ else 70))

def snare():
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    return (rng.standard_normal(n) * 0.8 + np.sin(2 * np.pi * 190 * t)) * np.exp(-t * 18)

def saw(f, n):
    t = np.arange(n) / SR
    return 2 * ((t * f) % 1.0) - 1

def lowpass_env(sig, a):
    # one-pole lowpass, vectorised via cumulative trick (cheap approximation)
    y = np.zeros_like(sig); s = 0.0
    for i, v in enumerate(sig):
        s += a * (v - s); y[i] = s
    return y

def bass_note(f, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = saw(f, n) * 0.6 + np.sin(2 * np.pi * f * t) * 0.6
    return lowpass_env(s, 0.12) * np.minimum(1, t * 200) * np.exp(-t * 2.2)

def pluck(f, dur=0.3):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = (saw(f, n) + saw(f * 1.005, n)) * 0.5
    return lowpass_env(s, 0.35) * np.exp(-t * 9)

def pad(freqs, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = sum(np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.003 * t) for f in freqs)
    env = np.minimum(1, t * 2) * np.minimum(1, (dur - t) * 2)
    return s / len(freqs) * env

mid = lambda m: 440.0 * 2 ** ((m - 69) / 12)
# Am - F - C - G progression, 2 bars each chord pair per bar
prog = [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [55, 60, 64]), (43, [55, 59, 62])]

for bar in range(BARS):
    t0 = bar * 4 * BEAT
    root, chord = prog[bar % 4]
    act = 0 if bar < 8 else (1 if bar < 20 else 2)
    add(mix, t0, pad([mid(m) for m in chord], 4 * BEAT), 0.16 if act == 0 else 0.10)
    kicks_on = bar >= 4
    for b in range(4):
        tb = t0 + b * BEAT
        if kicks_on:
            k = kick(); add(mix, tb, k, 0.95); add(kick_env, tb, np.exp(-np.arange(len(k)) / SR * 7), 1.0)
        if act >= 1 and b in (1, 3):
            add(mix, tb, snare(), 0.35)
        for h in range(2):
            th = tb + h * BEAT / 2
            if bar >= 2:
                hs = hat(h == 1 and act >= 1)
                add(mix, th, hs, 0.12 if h == 0 else 0.2)
                add(hat_env, th, np.exp(-np.arange(len(hs)) / SR * 25), 1.0)
    if bar >= 4:
        for q in range(8):  # offbeat 8th bass
            tn = t0 + q * BEAT / 2
            if q % 2 == 1 or act == 2:
                f = mid(root + (12 if (q % 4 == 3 and act >= 1) else 0))
                bn = bass_note(f, BEAT / 2 * 0.95); add(mix, tn, bn, 0.55)
                add(bass_env, tn, np.exp(-np.arange(len(bn)) / SR * 6), 1.0)
    if act >= 1:
        arp = [chord[0], chord[1], chord[2], chord[1] + 12]
        for s in range(16):
            add(mix, t0 + s * BEAT / 4, pluck(mid(arp[s % 4] + 12 + (12 if act == 2 and s % 8 > 4 else 0))), 0.16)

# riser into act 2 (bars 18-20) and fade tail
rs0 = 18 * 4 * BEAT; rn = int(2 * 4 * BEAT * SR)
t = np.arange(rn) / SR
add(mix, rs0, rng.standard_normal(rn) * (t / t[-1]) ** 2 * 0.25)
mix *= np.minimum(1, (DUR - np.arange(N) / SR) / 1.5)
mix = np.tanh(mix * 1.3)
mix /= np.max(np.abs(mix)) / 0.92

with wave.open(str(out / "track.wav"), "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())

frames = int(DUR * FPS)
def sample(env):
    idx = (np.arange(frames) / FPS * SR).astype(int)
    return [round(float(v), 3) for v in np.clip(env[np.minimum(idx, N - 1)], 0, 1)]
chunk = int(SR / FPS)
rms = [round(float(np.sqrt(np.mean(mix[i*chunk:(i+1)*chunk] ** 2))) * 2.2, 3) for i in range(frames)]
tl = {
    "bpm": BPM, "fps": FPS, "duration": DUR, "frames": frames,
    "acts": [{"name": "I // AWAKEN", "start": 0.0}, {"name": "II // FRACTURE", "start": 8 * 4 * BEAT},
             {"name": "III // SINGULARITY", "start": 20 * 4 * BEAT}],
    "kick": sample(kick_env), "bass": sample(bass_env), "hat": sample(hat_env), "rms": [min(1.0, r) for r in rms],
}
(out / "timeline.json").write_text(json.dumps(tl, separators=(",", ":")))
print(f"wrote track.wav ({DUR:.1f}s) and timeline.json ({frames} frames)")
