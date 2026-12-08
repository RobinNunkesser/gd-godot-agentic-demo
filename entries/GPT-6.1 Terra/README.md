# PHASE / MATTER

A 72-second audiovisual study in three 24-second acts: a signal becomes a
crystal, travels through a machine, and returns to light. The soundtrack and
visuals share a 120 BPM timeline; the audio playback position is the clock.

Controls: **1/2/3** jump to an act, **Space** pauses or resumes, **H** toggles
the HUD, and **Esc** returns to the showcase launcher.

The soundtrack is original, deterministic procedural synthesis. To regenerate
it from the project root:

```sh
godot --headless --path . -s 'res://entries/GPT-6.1 Terra/pipeline/generate_audio.gd'
```

The fullscreen shader uses signed-distance fields and raymarching; all geometry
and illumination are calculated in real time. The music fades out at 72 seconds,
after which the final frame remains on screen until the viewer selects an act
or returns to the launcher.
