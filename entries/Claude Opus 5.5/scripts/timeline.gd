extends RefCounted

## ORBITAL CANTICLE -- score-exact sync timeline.
## Loads timeline.json (written by pipeline/compose_canticle.py) and answers
## "what is the music doing at time t?" as a pure function -> seeking is free.

var loaded := false
var duration := 72.0
var bpm := 120.0
var beat_sec := 0.5
var env_fps := 60.0
var acts: Array = []

var rms := PackedFloat32Array()
var low := PackedFloat32Array()
var mid := PackedFloat32Array()
var high := PackedFloat32Array()

var kicks := PackedFloat32Array()
var snares := PackedFloat32Array()
var hats := PackedFloat32Array()
var impacts := PackedFloat32Array()
var arps := PackedFloat32Array()
var finals := PackedFloat32Array()
var note_times := PackedFloat32Array()
var note_midis := PackedFloat32Array()
var chord_times := PackedFloat32Array()
var chord_names: Array[String] = []


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("timeline missing: " + path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("timeline is not a JSON object: " + path)
		return false
	var d: Dictionary = parsed
	duration = float(d.get("duration", 72.0))
	bpm = float(d.get("bpm", 120.0))
	beat_sec = float(d.get("beat_sec", 60.0 / bpm))
	env_fps = float(d.get("envelope_fps", 60.0))
	acts = d.get("acts", [])

	var env: Dictionary = d.get("envelopes", {})
	rms = PackedFloat32Array(env.get("rms", []))
	low = PackedFloat32Array(env.get("low", []))
	mid = PackedFloat32Array(env.get("mid", []))
	high = PackedFloat32Array(env.get("high", []))

	var ev: Dictionary = d.get("events", {})
	kicks = PackedFloat32Array(ev.get("kick", []))
	snares = PackedFloat32Array(ev.get("snare", []))
	hats = PackedFloat32Array(ev.get("hat", []))
	impacts = PackedFloat32Array(ev.get("impact", []))
	arps = PackedFloat32Array(ev.get("arp", []))
	finals = PackedFloat32Array(ev.get("final", []))
	for n in ev.get("lead", []):
		note_times.append(float(n.get("time", 0.0)))
		note_midis.append(float(n.get("midi", 60.0)))
	for c in ev.get("chord", []):
		chord_times.append(float(c.get("time", 0.0)))
		chord_names.append(str(c.get("name", "")))
	loaded = rms.size() > 0 and kicks.size() > 0
	return loaded


func env_at(arr: PackedFloat32Array, t: float) -> float:
	if arr.is_empty():
		return 0.0
	var f := clampf(t * env_fps, 0.0, float(arr.size() - 1))
	var i := int(f)
	var j := mini(i + 1, arr.size() - 1)
	return lerpf(arr[i], arr[j], f - float(i))


## Index of the last event <= t, or -1.
func last_index(arr: PackedFloat32Array, t: float) -> int:
	return arr.bsearch(t, false) - 1


func age_of_last(arr: PackedFloat32Array, t: float) -> float:
	var i := last_index(arr, t)
	return t - arr[i] if i >= 0 else 1000.0


## Ages of the n most recent events (most recent first), -1.0 = no event.
func recent_ages(arr: PackedFloat32Array, t: float, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var i := last_index(arr, t)
	for k in range(n):
		var idx := i - k
		out.append(t - arr[idx] if idx >= 0 else -1.0)
	return out


func chord_at(t: float) -> String:
	var i := last_index(chord_times, t)
	return chord_names[i] if i >= 0 else ""


func sample(t: float) -> Dictionary:
	var beat_f := t / beat_sec
	var note_i := last_index(note_times, t)
	return {
		"t": t,
		"rms": env_at(rms, t),
		"low": env_at(low, t),
		"mid": env_at(mid, t),
		"high": env_at(high, t),
		"kick": exp(-age_of_last(kicks, t) * 7.0),
		"snare": exp(-age_of_last(snares, t) * 8.0),
		"hat": exp(-age_of_last(hats, t) * 22.0),
		"arp": exp(-age_of_last(arps, t) * 18.0),
		"impact": exp(-age_of_last(impacts, t) * 2.5),
		"final": exp(-age_of_last(finals, t) * 1.2),
		"note": exp(-age_of_last(note_times, t) * 3.0),
		"note_midi": note_midis[note_i] if note_i >= 0 else 0.0,
		"beat": int(floor(beat_f)),
		"bar": int(floor(beat_f / 4.0)),
		"beat_in_bar": int(floor(beat_f)) % 4,
		"beat_phase": beat_f - floor(beat_f),
		"chord": chord_at(t),
	}
