# ORBITAL CANTICLE — `entries/Claude Opus 5.5/`

Eine 72 Sekunden lange Echtzeit-Demo (120 BPM, D-Moll) für Godot 4.7 Forward+, komplett geschrieben von **Claude Opus 5.5**.

| Akt | Zeit | Visual | Sync |
|---|---|---|---|
| I · IGNITION | 0–16 s | 6000 GPU-Photonen: Spiralgalaxie → Stern-Sphäre | Pad-Filter öffnet sich, Kick ab Takt 5 |
| II · LATTICE | 16–32 s | 48×48 Metall-Säulen (MultiMesh) | jeder Kick sendet einen Shock Ring, Bänder steuern die Höhen |
| III · CANTICLE | 32–48 s | (3,5)-Torus-Knoten + 1800 Kristall-Shards | jede Lead-Note läuft als Lichtpaket den Knoten entlang |
| IV · SUPERNOVA | 48–64 s | sphere-traced Mandelbulb | Power ∝ Bass, Kick-Glow, Hue-Shift bei Gm/A |
| CODA | 64–72 s | Sphäre bildet sich neu, kollabiert, Schlussglocke bei 70 s | Final Flash + Credits |

## Pipeline

```bash
python3 pipeline/compose_canticle.py   # numpy + ffmpeg -> assets/audio/canticle.mp3 + timeline.json
```

- **Score-first-Sync:** Die Musik wird aus einer symbolischen Partitur synthetisiert (Supersaw-Pads, FM-Lead, Pulse-Arp, 808-artige Drums, STFT-Filter-Sweeps, FFT-Faltungshall, Sidechain). Alle Events (Kick, Snare, Hat, Akkorde, Lead-Noten) werden samplegenau exportiert – es gibt keine fehleranfällige Onset Detection.
- **Analyse:** STFT-Bandenergien (RMS/Low/Mid/High) mit 60 fps.
- **Pure-Function-Choreografie:** `demo_director.gd::compute_state(t)` und `camera_pose(t)` hängen nur von `t` ab → Seek, Akt-Sprünge, Pause und Headless-Tests sind trivial.

## Steuerung

`[1-5]` Akt · `[Space]` Pause · `[←/→]` ±4 s · `[R]` Restart · `[C]` Free-Cam (WASD/QE, RMB-Look, Shift) · `[H]` HUD · `[ESC]` Launcher (global)

Dev-Flags (nach `--`): `--start=<sek>` und `--shot=<pfad.png>` (speichert einen Frame und beendet).
