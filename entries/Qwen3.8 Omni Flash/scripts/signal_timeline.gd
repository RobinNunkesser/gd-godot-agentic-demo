extends RefCounted
class_name SignalTimeline

## Deterministic sampler over the analysed audio timeline.
##
## pipeline/generate_signal.py renders the track and then runs a real STFT
## (1024-window, 72 Hz hop) over it, exporting six envelope curves plus the
## beat markers it detected. This class is the read side of that contract: it
## loads the JSON once, converts every curve into a PackedFloat32Array and
## interpolates linearly between analysis frames so the visuals ride the beat
## grid instead of stepping on it.

const TIMELINE_PATH := "res://entries/Qwen3.8 Omni Flash/assets/audio/timeline.json"

const CURVE_KEYS: Array[String] = [
	"rms_curve", "kick_env", "snare_env", "hat_env", "onset_env", "centroid_env",
]

var loaded := false
var error := ""
var duration_sec := 0.0
var analysis_fps := 72.0
var frame_count := 0
var detected_bpm := 0.0
var act_bpm: Array = []
var acts: Array = []
var peak_frames: PackedInt32Array = PackedInt32Array()

var _curves: Dictionary = {}


func load_timeline(path := TIMELINE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		error = "missing timeline.json at " + path
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		error = "timeline.json did not parse as an object"
		return false
	var data: Dictionary = raw

	duration_sec = float(data.get("duration_sec", 0.0))
	analysis_fps = float(data.get("analysis_fps", 72.0))
	frame_count = int(data.get("frame_count", 0))
	detected_bpm = float(data.get("detected_bpm", 0.0))
	act_bpm = data.get("act_bpm", [])
	acts = data.get("acts", [])
	peak_frames = PackedInt32Array(data.get("peak_frames", []))

	if duration_sec <= 0.0 or frame_count <= 0:
		error = "timeline.json has no usable duration/frame_count"
		return false

	for key in CURVE_KEYS:
		var values: Array = data.get(key, [])
		if values.size() != frame_count:
			error = "curve %s has %d frames, expected %d" % [key, values.size(), frame_count]
			return false
		var packed := PackedFloat32Array()
		packed.resize(frame_count)
		for i in frame_count:
			packed[i] = float(values[i])
		_curves[key] = packed

	loaded = true
	return true


## Interpolated value of one curve at a time in seconds.
func value_at(curve: String, t: float) -> float:
	if not loaded or not _curves.has(curve):
		return 0.0
	var packed: PackedFloat32Array = _curves[curve]
	var f := _frame_for(t, packed.size())
	var i0 := int(floor(f))
	var i1 := mini(i0 + 1, packed.size() - 1)
	var frac := f - float(i0)
	return lerpf(packed[i0], packed[i1], frac)


## All six curves at once, in the order of CURVE_KEYS.
func sample(t: float) -> Dictionary:
	var out := {}
	for key in CURVE_KEYS:
		out[key.trim_suffix("_curve").trim_suffix("_env")] = value_at(key, t)
	out["time"] = clampf(t, 0.0, duration_sec)
	out["act_idx"] = act_index_at(t)
	out["act_name"] = act_name_at(t)
	out["act_bpm"] = float(act_bpm[act_index_at(t)]) if act_index_at(t) < act_bpm.size() else 0.0
	return out


func _frame_for(t: float, size: int) -> float:
	var f := clampf(t, 0.0, duration_sec) * analysis_fps
	return clampf(f, 0.0, float(maxi(size - 1, 0)))


func act_index_at(t: float) -> int:
	var idx := 0
	for i in acts.size():
		if t >= float(acts[i].get("start_sec", 0.0)):
			idx = i
		else:
			break
	return idx


func act_name_at(t: float) -> String:
	var i := act_index_at(t)
	if i < acts.size():
		return str(acts[i].get("name", ""))
	return ""


func act_start(index: int) -> float:
	if index < 0 or index >= acts.size():
		return 0.0
	return float(acts[index].get("start_sec", 0.0))


## True on the frame where a detected onset peak lands, so the director can fire
## a one-shot (lightning, drum detent, screen tear) exactly on the music.
func is_peak_frame(t: float) -> bool:
	if peak_frames.is_empty():
		return false
	var f := int(round(_frame_for(t, frame_count)))
	var lo := 0
	var hi := peak_frames.size() - 1
	while lo <= hi:
		var mid := (lo + hi) / 2
		if peak_frames[mid] == f:
			return true
		if peak_frames[mid] < f:
			lo = mid + 1
		else:
			hi = mid - 1
	return false
