extends RefCounted

## Loads and interpolates 60 Hz FFT + stem-isolated envelopes from timeline.json.

const TIMELINE_PATH := "res://entries/Gemini 4 Neon/assets/audio/timeline.json"

var bpm: float = 128.0
var duration_sec: float = 72.0
var fps: float = 60.0
var acts: Array = []
var events: Array = []

var _bass: PackedFloat32Array = PackedFloat32Array()
var _mid: PackedFloat32Array = PackedFloat32Array()
var _high: PackedFloat32Array = PackedFloat32Array()
var _energy: PackedFloat32Array = PackedFloat32Array()
var _kick: PackedFloat32Array = PackedFloat32Array()
var _snare: PackedFloat32Array = PackedFloat32Array()
var _lead: PackedFloat32Array = PackedFloat32Array()
var _loaded: bool = false


func load_timeline(path: String = TIMELINE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_error("NeonTimelineSync: Missing timeline file at %s" % path)
		return false
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("NeonTimelineSync: Invalid JSON in %s" % path)
		return false

	var data: Dictionary = parsed
	bpm = float(data.get("bpm", 128.0))
	duration_sec = float(data.get("duration_sec", 72.0))
	fps = float(data.get("fps", 60.0))
	acts = data.get("acts", [])
	events = data.get("events", [])

	_bass = _to_packed(data.get("bass", []))
	_mid = _to_packed(data.get("mid", []))
	_high = _to_packed(data.get("high", []))
	_energy = _to_packed(data.get("energy", []))
	_kick = _to_packed(data.get("kick", []))
	_snare = _to_packed(data.get("snare", []))
	_lead = _to_packed(data.get("lead", []))
	_loaded = _kick.size() > 0
	return _loaded


func is_loaded() -> bool:
	return _loaded


func get_frame_count() -> int:
	return _kick.size()


func get_act_start_time(act_index: int) -> float:
	if act_index >= 0 and act_index < acts.size():
		return float(acts[act_index].get("start", 0.0))
	return 0.0


func sample(time_sec: float) -> Dictionary:
	var t := clampf(time_sec, 0.0, maxf(duration_sec, 0.001))
	var act_idx := 0
	var act_name := "01 // QUANTUM GENESIS"
	var act_prog := 0.0

	for i in range(acts.size()):
		var a: Dictionary = acts[i]
		var s := float(a.get("start", 0.0))
		var e := float(a.get("end", duration_sec))
		if t >= s and (t < e or i == acts.size() - 1):
			act_idx = i
			act_name = str(a.get("name", act_name))
			act_prog = clampf((t - s) / maxf(e - s, 0.001), 0.0, 1.0)
			break

	var beat_sec := 60.0 / maxf(bpm, 1.0)
	var beat_float := t / beat_sec
	var beat_phase := fposmod(beat_float, 1.0)

	return {
		"time": t,
		"bass": _interp(_bass, t),
		"mid": _interp(_mid, t),
		"high": _interp(_high, t),
		"energy": _interp(_energy, t),
		"kick": _interp(_kick, t),
		"snare": _interp(_snare, t),
		"lead": _interp(_lead, t),
		"beat_index": int(floor(beat_float)),
		"beat_phase": beat_phase,
		"act_index": act_idx,
		"act_name": act_name,
		"act_progress": act_prog,
	}


func _to_packed(arr: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if typeof(arr) != TYPE_ARRAY:
		return out
	var a: Array = arr
	out.resize(a.size())
	for i in range(a.size()):
		out[i] = float(a[i])
	return out


func _interp(arr: PackedFloat32Array, time_sec: float) -> float:
	var n := arr.size()
	if n == 0:
		return 0.0
	var f := clampf(time_sec * fps, 0.0, float(n - 1))
	var i0 := int(floor(f))
	var i1 := mini(i0 + 1, n - 1)
	var frac := f - float(i0)
	return lerpf(arr[i0], arr[i1], frac)
