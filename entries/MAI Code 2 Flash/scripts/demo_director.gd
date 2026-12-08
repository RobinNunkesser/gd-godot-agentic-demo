extends Node3D
class_name PhaseShiftDirector

const BASE := "res://entries/MAI Code 2 Flash/"
const TIMELINE_PATH := BASE + "assets/audio/timeline.json"
const AUDIO_PATH := BASE + "assets/audio/phase_shift.wav"
const SURFACE_SHADER_PATH := BASE + "shaders/neon_surface.gdshader"
const POST_SHADER_PATH := BASE + "shaders/post_process.gdshader"
const SWARM_SCRIPT_PATH := BASE + "scripts/kinetic_swarm.gd"

var _timeline: Dictionary = {}
var _duration := 60.0
var _fps := 60.0
var _rms_curve: Array = []
var _kick_env: Array = []
var _snare_env: Array = []
var _acts: Array = []
var _time := 0.0
var _paused := false
var _free_cam := false
var _hud_visible := true
var _camera: Camera3D
var _audio: AudioStreamPlayer
var _core: MeshInstance3D
var _core_mat: ShaderMaterial
var _swarm: PhaseShiftSwarm
var _ring_root: Node3D
var _ring_mats: Array[ShaderMaterial] = []
var _hud: CanvasLayer
var _hud_title: Label
var _hud_act: Label
var _hud_time: Label
var _post_mat: ShaderMaterial
var _cam_yaw := 0.0
var _cam_pitch := -0.12


func _ready() -> void:
	_load_timeline()
	_build_environment()
	_build_scene()
	_build_hud()
	_start_audio()
	_apply_frame(0.0)


func _load_timeline() -> void:
	if FileAccess.file_exists(TIMELINE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMELINE_PATH))
		if parsed is Dictionary:
			_timeline = parsed
			_duration = float(_timeline.get("duration_sec", 60.0))
			_fps = float(_timeline.get("fps", 60.0))
			_rms_curve = _timeline.get("rms_curve", [])
			_kick_env = _timeline.get("kick_env", [])
			_snare_env = _timeline.get("snare_env", [])
			_acts = _timeline.get("acts", [])


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.012, 0.018, 0.045)
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.glow_enabled = true
	environment.glow_intensity = 1.05
	environment.glow_bloom = 0.38
	environment.glow_hdr_threshold = 0.55
	environment.fog_enabled = true
	environment.fog_density = 0.006
	environment.fog_light_color = Color(0.06, 0.12, 0.24)

	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	add_child(world)

	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	key.light_energy = 2.0
	key.shadow_enabled = true
	add_child(key)


func _build_scene() -> void:
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 66.0
	_camera.near = 0.1
	_camera.far = 180.0
	_camera.position = Vector3(0.0, 4.0, 16.0)
	add_child(_camera)

	_core = MeshInstance3D.new()
	_core.name = "PhaseCore"
	var sphere := SphereMesh.new()
	sphere.radius = 3.2
	sphere.height = 6.4
	sphere.radial_segments = 48
	sphere.rings = 24
	_core.mesh = sphere
	_core.position = Vector3(0.0, 2.0, 0.0)
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = load(SURFACE_SHADER_PATH)
	_core.material_override = _core_mat
	add_child(_core)

	var core_light := OmniLight3D.new()
	core_light.name = "CoreLight"
	core_light.position = Vector3(0.0, 2.0, 0.0)
	core_light.omni_range = 24.0
	core_light.light_energy = 3.0
	add_child(core_light)

	_ring_root = Node3D.new()
	_ring_root.name = "SignalRings"
	add_child(_ring_root)
	for ring_index in range(6):
		var ring := MeshInstance3D.new()
		ring.name = "Ring%02d" % ring_index
		var torus := TorusMesh.new()
		torus.inner_radius = 0.09
		torus.outer_radius = 5.0 + ring_index * 0.55
		torus.rings = 32
		torus.ring_segments = 12
		ring.mesh = torus
		ring.position = Vector3(0.0, 2.0, 0.0)
		ring.rotation = Vector3(ring_index * 0.22, ring_index * PI / 6.0, ring_index * 0.11)
		var mat := ShaderMaterial.new()
		mat.shader = load(SURFACE_SHADER_PATH)
		ring.material_override = mat
		_ring_mats.append(mat)
		_ring_root.add_child(ring)

	_swarm = PhaseShiftSwarm.new()
	_swarm.name = "KineticSwarm"
	add_child(_swarm)
	_swarm.setup(load(SURFACE_SHADER_PATH))

	var floor := MeshInstance3D.new()
	floor.name = "DataFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(42.0, 42.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48
	floor.mesh = plane
	floor.position = Vector3(0.0, -3.5, 0.0)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load(SURFACE_SHADER_PATH)
	floor.material_override = floor_mat
	add_child(floor)

	var post_layer := CanvasLayer.new()
	post_layer.name = "PostProcess"
	post_layer.layer = 10
	add_child(post_layer)
	var post_rect := ColorRect.new()
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load(POST_SHADER_PATH)
	post_rect.material = _post_mat
	post_layer.add_child(post_rect)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "Hud"
	_hud.layer = 20
	add_child(_hud)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 18)
	_hud.add_child(margin)

	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.075, 0.74)
	style.border_color = Color(0.18, 0.72, 1.0, 0.58)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)

	_hud_title = Label.new()
	_hud_title.text = "PHASE//SHIFT"
	_hud_title.add_theme_font_size_override("font_size", 18)
	_hud_title.add_theme_color_override("font_color", Color(0.75, 0.94, 1.0))
	box.add_child(_hud_title)

	_hud_act = Label.new()
	_hud_act.text = "ACT I // BLUEPRINT"
	_hud_act.add_theme_color_override("font_color", Color(1.0, 0.42, 0.72))
	box.add_child(_hud_act)

	_hud_time = Label.new()
	_hud_time.text = "00:00.00 / 01:00.00"
	_hud_time.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	box.add_child(_hud_time)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(spacer)

	var controls := Label.new()
	controls.text = "[1-4] Act  |  [Space] Pause  |  [C] Free-Cam  |  [H] HUD  |  [R] Restart  |  [ESC] Launcher"
	controls.add_theme_font_size_override("font_size", 12)
	controls.add_theme_color_override("font_color", Color(0.74, 0.84, 0.96, 0.84))
	root.add_child(controls)


func _start_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "MusicPlayer"
	add_child(_audio)
	if ResourceLoader.exists(AUDIO_PATH):
		_audio.stream = load(AUDIO_PATH)
		if DisplayServer.get_name() != "headless":
			_audio.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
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
				toggle_pause()
			KEY_C:
				_free_cam = not _free_cam
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _free_cam else Input.MOUSE_MODE_VISIBLE
			KEY_H:
				_hud_visible = not _hud_visible
			KEY_R:
				jump_to_time(0.0)
	if _free_cam and event is InputEventMouseMotion:
		_cam_yaw -= event.relative.x * 0.003
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.003, -1.4, 1.4)


func jump_to_act(act_index: int) -> void:
	jump_to_time(clampf(float(clampi(act_index, 0, 3)) * 15.0, 0.0, _duration))


func jump_to_time(t: float) -> void:
	_time = clampf(t, 0.0, _duration)
	if _audio != null and _audio.stream != null and DisplayServer.get_name() != "headless":
		_audio.play(_time)
		_audio.stream_paused = _paused


func toggle_pause() -> void:
	_paused = not _paused
	if _audio != null:
		_audio.stream_paused = _paused


func get_act_index(t: float) -> int:
	return clampi(int(floor(t / 15.0)), 0, 3)


func get_duration() -> float:
	return _duration


func sample_timeline(t: float) -> Dictionary:
	var frame := clampi(int(floor(t * _fps)), 0, maxi(0, _rms_curve.size() - 1))
	var rms := float(_rms_curve[frame]) if frame < _rms_curve.size() else 0.3
	var kick := float(_kick_env[frame]) if frame < _kick_env.size() else 0.0
	var snare := float(_snare_env[frame]) if frame < _snare_env.size() else 0.0
	var act_idx := get_act_index(t)
	var act_name := "ACT %d" % (act_idx + 1)
	if act_idx < _acts.size():
		act_name = str(_acts[act_idx].get("name", act_name))
	return {"rms": rms, "kick": kick, "snare": snare, "act_idx": act_idx, "act_name": act_name}


func _process(delta: float) -> void:
	if not _paused:
		if _audio != null and _audio.playing and not _audio.stream_paused:
			_time = _audio.get_playback_position()
		else:
			_time += delta
		if _time >= _duration:
			_time = 0.0
			if _audio != null and _audio.stream != null and DisplayServer.get_name() != "headless":
				_audio.play(0.0)

	if _free_cam:
		_update_free_cam(delta)
	_apply_frame(_time)


func _update_free_cam(delta: float) -> void:
	_camera.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move -= _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S):
		move += _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A):
		move -= _camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D):
		move += _camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		move -= Vector3.UP
	if move.length_squared() > 0.0:
		_camera.position += move.normalized() * 9.0 * delta


func _apply_frame(t: float) -> void:
	var sample := sample_timeline(t)
	var rms: float = sample["rms"]
	var kick: float = sample["kick"]
	var snare: float = sample["snare"]
	var act := float(sample["act_idx"])

	if _core_mat != null:
		_core_mat.set_shader_parameter("u_time", t)
		_core_mat.set_shader_parameter("u_act", act)
		_core_mat.set_shader_parameter("u_kick", kick)
		_core_mat.set_shader_parameter("u_rms", rms)
		_core.scale = Vector3.ONE * (1.0 + kick * 0.18 + sin(t * 1.8) * 0.025)
		_core.rotation.y = t * (0.12 + act * 0.025)

	for i in range(_ring_mats.size()):
		var mat := _ring_mats[i]
		mat.set_shader_parameter("u_time", t)
		mat.set_shader_parameter("u_act", act)
		mat.set_shader_parameter("u_kick", kick)
		mat.set_shader_parameter("u_rms", rms)
		var ring := _ring_root.get_child(i) as MeshInstance3D
		ring.rotation.x += 0.0015 * (1.0 + act)
		ring.rotation.z -= 0.0010 * (1.0 + snare)

	if _swarm != null:
		_swarm.update_swarm(t, kick, snare, rms, act)

	if not _free_cam:
		var radius := 15.0 - sin(t * 0.28) * 3.5 - kick * 0.8
		if act >= 3.0:
			radius = lerpf(13.0, 18.5, clampf((t - 45.0) / 15.0, 0.0, 1.0))
		var angle := t * (0.16 + act * 0.025)
		_camera.position = Vector3(cos(angle) * radius, 3.2 + sin(t * 0.38) * 2.5 + snare * 0.3, sin(angle) * radius)
		_camera.look_at(Vector3(0.0, 1.5, 0.0), Vector3.UP)
		_camera.fov = 66.0 + kick * 4.5 + rms * 2.0

	if _post_mat != null:
		_post_mat.set_shader_parameter("u_time", t)
		_post_mat.set_shader_parameter("u_kick", kick)
		_post_mat.set_shader_parameter("u_snare", snare)
		_post_mat.set_shader_parameter("u_fade", minf(clampf(t / 1.5, 0.0, 1.0), clampf((_duration - t) / 2.0, 0.0, 1.0)))

	if _hud != null:
		_hud.visible = _hud_visible
		_hud_act.text = str(sample["act_name"]) + ("  [PAUSED]" if _paused else "") + ("  [FREE-CAM]" if _free_cam else "")
		_hud_time.text = "%05.2fs / %05.2fs  |  120 BPM  |  RMS %.2f  |  KICK %.2f" % [t, _duration, rms, kick]
