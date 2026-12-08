extends Control

const BASE := "res://entries/MAI Code 2/"
const TIMELINE_PATH := BASE + "assets/audio/timeline.json"
const AUDIO_PATH := BASE + "assets/audio/spectral_arca.wav"
const DURATION := 72.0
const ACT_DURATION := 18.0

var _time := 0.0
var _paused := false
var _hud_visible := true
var _timeline: Dictionary = {}
var _rms_curve: Array = []
var _kick_curve: Array = []
var _snare_curve: Array = []
var _fps := 60.0
var _verification_release_at := -1.0
var _runtime_elapsed := 0.0

@onready var visual: ColorRect = $Visual
@onready var hud: CanvasLayer = $Hud
@onready var act_label: Label = $Hud/Margin/Root/Header/Act
@onready var readout: Label = $Hud/Margin/Root/Header/Readout

var _audio: AudioStreamPlayer


func _ready() -> void:
	_load_timeline()
	_setup_audio()
	_configure_verification_exit()
	_apply_frame(0.0)


func _load_timeline() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMELINE_PATH))
	if not parsed is Dictionary:
		push_error("Invalid spectral timeline")
		return
	_timeline = parsed
	_fps = float(_timeline.get("fps", 60.0))
	_rms_curve = _timeline.get("rms_curve", [])
	_kick_curve = _timeline.get("kick_env", [])
	_snare_curve = _timeline.get("snare_env", [])


func _setup_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "Music"
	add_child(_audio)
	_audio.stream = load(AUDIO_PATH)
	_audio.volume_db = -2.0
	if DisplayServer.get_name() != "headless":
		_audio.play()


func _configure_verification_exit() -> void:
	var args := OS.get_cmdline_args()
	for index in range(maxi(args.size() - 1, 0)):
		if args[index] == "--quit-after":
			_verification_release_at = maxf(0.1, float(args[index + 1]) - 0.35)
			return


func _release_audio() -> void:
	if _audio == null:
		return
	_audio.stop()
	_audio.stream = null
	remove_child(_audio)
	_audio.free()
	_audio = null


func _exit_tree() -> void:
	_release_audio()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			jump_to_act(0)
		KEY_2:
			jump_to_act(1)
		KEY_3:
			jump_to_act(2)
		KEY_4:
			jump_to_act(3)
		KEY_SPACE:
			_paused = not _paused
			_audio.stream_paused = _paused
		KEY_H:
			_hud_visible = not _hud_visible
			hud.visible = _hud_visible
		KEY_R:
			jump_to_time(0.0)


func jump_to_act(index: int) -> void:
	jump_to_time(float(clampi(index, 0, 3)) * ACT_DURATION)


func jump_to_time(value: float) -> void:
	_time = clampf(value, 0.0, DURATION)
	if DisplayServer.get_name() != "headless":
		_audio.play(_time)
		_audio.stream_paused = _paused


func get_duration() -> float:
	return DURATION


func get_act_index(value: float) -> int:
	return clampi(int(floor(value / ACT_DURATION)), 0, 3)


func sample_timeline(value: float) -> Dictionary:
	var frame := clampi(int(floor(value * _fps)), 0, maxi(0, _rms_curve.size() - 1))
	return {
		"rms": float(_rms_curve[frame]) if frame < _rms_curve.size() else 0.0,
		"kick": float(_kick_curve[frame]) if frame < _kick_curve.size() else 0.0,
		"snare": float(_snare_curve[frame]) if frame < _snare_curve.size() else 0.0,
		"act_idx": get_act_index(value),
	}


func _process(delta: float) -> void:
	_runtime_elapsed += delta
	if _verification_release_at >= 0.0 and _runtime_elapsed >= _verification_release_at:
		_release_audio()
		_verification_release_at = -1.0
	if not _paused:
		if _audio != null and _audio.playing:
			_time = _audio.get_playback_position()
		else:
			_time += delta
		if _time >= DURATION:
			_time = 0.0
			if _audio != null and DisplayServer.get_name() != "headless":
				_audio.play()
	_apply_frame(_time)


func _apply_frame(value: float) -> void:
	var sample := sample_timeline(value)
	var act_index: int = sample["act_idx"]
	var shader_material := visual.material as ShaderMaterial
	shader_material.set_shader_parameter("u_time", value)
	shader_material.set_shader_parameter("u_act", float(act_index))
	shader_material.set_shader_parameter("u_kick", sample["kick"])
	shader_material.set_shader_parameter("u_snare", sample["snare"])
	shader_material.set_shader_parameter("u_energy", sample["rms"])
	shader_material.set_shader_parameter("u_aspect", get_viewport_rect().size.x / maxf(get_viewport_rect().size.y, 1.0))
	shader_material.set_shader_parameter("u_fade", minf(clampf(value / 1.6, 0.0, 1.0), clampf((DURATION - value) / 2.0, 0.0, 1.0)))

	var names := ["ACT I // SIGNAL BLOOM", "ACT II // ORBITAL LOGIC", "ACT III // MONOLITH ENGINE", "ACT IV // RETURN TO LIGHT"]
	act_label.text = names[act_index] + ("  [PAUSED]" if _paused else "")
	readout.text = "%05.2fs / %05.2fs  |  96 BPM  |  SIGNAL %.2f  |  PULSE %.2f" % [
		value, DURATION, float(sample["rms"]), float(sample["kick"])
	]
