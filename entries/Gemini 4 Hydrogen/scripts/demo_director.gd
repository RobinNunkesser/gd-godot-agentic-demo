extends Node3D
class_name DemoDirector

const TIMELINE_PATH := "res://entries/Gemini 4 Hydrogen/assets/audio/timeline.json"
const AUDIO_PATH := "res://entries/Gemini 4 Hydrogen/assets/audio/singularity_track.mp3"
const SKY_SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/singularity_sky.gdshader"
const CORE_SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/sdf_core.gdshader"
const FLOOR_SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/energy_floor.gdshader"
const SHARD_SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/swarm_shard.gdshader"
const POST_SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/post_process.gdshader"

var _timeline: Dictionary = {}
var _duration_sec: float = 60.0
var _fps: float = 60.0
var _rms_curve: Array = []
var _kick_env: Array = []
var _snare_env: Array = []
var _acts: Array = []

var _time: float = 0.0
var _paused: bool = false
var _free_cam: bool = false
var _hud_visible: bool = true
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.15

var _audio: AudioStreamPlayer = null
var _camera: Camera3D = null
var _core_light: OmniLight3D = null
var _sky_mat: ShaderMaterial = null
var _core_mat: ShaderMaterial = null
var _floor_mat: ShaderMaterial = null
var _post_mat: ShaderMaterial = null

var _compute_field: ComputeField = null
var _swarm: KineticSwarm = null
var _monoliths: MonolithRing = null
var _hud: HudController = null


func _ready() -> void:
	_load_timeline()
	_build_environment()
	_build_scene_nodes()
	_start_audio()
	_apply_frame(0.0)


func _load_timeline() -> void:
	if not FileAccess.file_exists(TIMELINE_PATH):
		push_warning("DemoDirector: Missing timeline.json at " + TIMELINE_PATH)
		return
	var txt := FileAccess.get_file_as_string(TIMELINE_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		_timeline = parsed
		_duration_sec = float(_timeline.get("duration_sec", 60.0))
		_fps = float(_timeline.get("fps", 60.0))
		_rms_curve = _timeline.get("rms_curve", [])
		_kick_env = _timeline.get("kick_env", [])
		_snare_env = _timeline.get("snare_env", [])
		_acts = _timeline.get("acts", [])


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(SKY_SHADER_PATH)
	sky.sky_material = _sky_mat
	env.sky = sky

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.32
	env.glow_hdr_threshold = 0.85

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var dir_light := DirectionalLight3D.new()
	dir_light.name = "KeyLight"
	dir_light.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	dir_light.light_energy = 1.6
	dir_light.shadow_enabled = true
	add_child(dir_light)

	_core_light = OmniLight3D.new()
	_core_light.name = "CoreLight"
	_core_light.position = Vector3(0.0, 2.5, 0.0)
	_core_light.omni_range = 28.0
	_core_light.light_energy = 3.5
	add_child(_core_light)


func _build_scene_nodes() -> void:
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 70.0
	_camera.near = 0.1
	_camera.far = 200.0
	_camera.position = Vector3(0.0, 4.5, 16.0)
	add_child(_camera)

	# Compute shader field
	_compute_field = ComputeField.new()
	_compute_field.name = "ComputeField"
	add_child(_compute_field)
	var compute_ok := _compute_field.setup()

	# Raymarched SDF Core
	var core_mesh := MeshInstance3D.new()
	core_mesh.name = "SDFCore"
	var sphere := SphereMesh.new()
	sphere.radius = 5.0
	sphere.height = 10.0
	sphere.radial_segments = 48
	sphere.rings = 24
	core_mesh.mesh = sphere
	core_mesh.position = Vector3(0.0, 2.5, 0.0)
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = load(CORE_SHADER_PATH)
	core_mesh.material_override = _core_mat
	add_child(core_mesh)

	# Compute-driven Energy Floor
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "EnergyFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(36.0, 36.0)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0.0, -2.2, 0.0)
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = load(FLOOR_SHADER_PATH)
	_floor_mat.set_shader_parameter("u_has_compute", 1.0 if compute_ok else 0.0)
	if compute_ok and _compute_field.get_texture() != null:
		_floor_mat.set_shader_parameter("u_compute_tex", _compute_field.get_texture())
	floor_mesh.material_override = _floor_mat
	add_child(floor_mesh)

	# 2,400-instance MultiMesh Kinetic Swarm
	_swarm = KineticSwarm.new()
	_swarm.name = "KineticSwarm"
	add_child(_swarm)
	_swarm.setup(load(SHARD_SHADER_PATH))

	# Procedural Monolith Ring
	_monoliths = MonolithRing.new()
	_monoliths.name = "MonolithRing"
	add_child(_monoliths)
	_monoliths.setup()

	# Post-processing CanvasLayer
	var post_layer := CanvasLayer.new()
	post_layer.name = "PostProcessLayer"
	post_layer.layer = 10
	add_child(post_layer)

	var post_rect := ColorRect.new()
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load(POST_SHADER_PATH)
	post_rect.material = _post_mat
	post_layer.add_child(post_rect)

	# HUD
	_hud = HudController.new()
	_hud.name = "HudController"
	add_child(_hud)
	_hud.setup()


func _start_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "MusicPlayer"
	add_child(_audio)
	if ResourceLoader.exists(AUDIO_PATH):
		var stream: AudioStream = load(AUDIO_PATH)
		if stream != null:
			_audio.stream = stream
			if DisplayServer.get_name() != "headless":
				_audio.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# Note: Never intercept KEY_ESCAPE (reserved by Showcase Launcher).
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


func jump_to_act(act_idx: int) -> void:
	var start_t := float(clampi(act_idx, 0, 3)) * 15.0
	jump_to_time(start_t)


func jump_to_time(t: float) -> void:
	_time = clampf(t, 0.0, _duration_sec)
	if _audio != null and _audio.stream != null and DisplayServer.get_name() != "headless":
		_audio.play(_time)
		_audio.stream_paused = _paused


func toggle_pause() -> void:
	_paused = not _paused
	if _audio != null:
		_audio.stream_paused = _paused


func _process(delta: float) -> void:
	if not _paused:
		if _audio != null and _audio.playing and not _audio.stream_paused:
			var pos := _audio.get_playback_position()
			if absf(pos - _time) < 0.25:
				_time = pos
			else:
				_time += delta
		else:
			_time += delta

		if _time >= _duration_sec:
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
		_camera.position += move.normalized() * 10.0 * delta


func sample_timeline(t: float) -> Dictionary:
	var frame := clampi(int(floor(t * _fps)), 0, maxi(0, _rms_curve.size() - 1))
	var rms := float(_rms_curve[frame]) if frame < _rms_curve.size() else 0.3
	var kick := float(_kick_env[frame]) if frame < _kick_env.size() else 0.0
	var snare := float(_snare_env[frame]) if frame < _snare_env.size() else 0.0
	var act_idx := get_act_index(t)
	var act_name := "ACT %d" % (act_idx + 1)
	if act_idx < _acts.size():
		act_name = str(_acts[act_idx].get("name", act_name))
	return {
		"rms": rms,
		"kick": kick,
		"snare": snare,
		"act_idx": act_idx,
		"act_name": act_name,
	}


func get_act_index(t: float) -> int:
	return clampi(int(floor(t / 15.0)), 0, 3)


func get_duration() -> float:
	return _duration_sec


func _apply_frame(t: float) -> void:
	var s := sample_timeline(t)
	var rms: float = s["rms"]
	var kick: float = s["kick"]
	var snare: float = s["snare"]
	var act_f := clampf(t / 15.0, 0.0, 3.0)

	# Compute shader dispatch
	if _compute_field != null:
		_compute_field.dispatch(t, kick, snare, rms, act_f)

	# Update Sky, Core, Floor
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_time", t)
		_sky_mat.set_shader_parameter("u_kick", kick)
		_sky_mat.set_shader_parameter("u_snare", snare)
		_sky_mat.set_shader_parameter("u_rms", rms)
		_sky_mat.set_shader_parameter("u_act", act_f)

	if _core_mat != null:
		_core_mat.set_shader_parameter("u_time", t)
		_core_mat.set_shader_parameter("u_kick", kick)
		_core_mat.set_shader_parameter("u_snare", snare)
		_core_mat.set_shader_parameter("u_rms", rms)
		_core_mat.set_shader_parameter("u_act", act_f)

	if _floor_mat != null:
		_floor_mat.set_shader_parameter("u_time", t)
		_floor_mat.set_shader_parameter("u_kick", kick)
		_floor_mat.set_shader_parameter("u_rms", rms)
		_floor_mat.set_shader_parameter("u_act", act_f)

	# Update Swarm & Monoliths
	if _swarm != null:
		_swarm.update_swarm(t, kick, snare, rms, act_f)
	if _monoliths != null:
		_monoliths.update_ring(t, kick, snare, rms, act_f)

	# Core light color & intensity
	if _core_light != null:
		var c0 := Color(0.1, 0.85, 1.0)
		var c1 := Color(1.0, 0.25, 0.65)
		var c2 := Color(0.25, 1.0, 0.78)
		var c3 := Color(1.0, 0.78, 0.25)
		var lc := c0.lerp(c1, clampf(act_f, 0.0, 1.0))
		lc = lc.lerp(c2, clampf(act_f - 1.0, 0.0, 1.0))
		lc = lc.lerp(c3, clampf(act_f - 2.0, 0.0, 1.0))
		_core_light.light_color = lc
		_core_light.light_energy = 2.5 + kick * 4.5 + rms * 2.0

	# Choreographed Camera Rig (unless Free-Cam is active)
	if not _free_cam and _camera != null:
		var orbit_speed := 0.22 + act_f * 0.09
		var radius := 15.5 - sin(t * 0.35) * 3.5 - kick * 0.65
		if t >= 30.0 and t < 45.0:
			# Act III: Closer spiral sweep through the cathedral
			radius = 10.5 + sin(t * 0.6) * 2.5
		elif t >= 45.0:
			# Act IV: Pull back for grand supernova reveal
			radius = lerpf(11.0, 19.0, clampf((t - 45.0) / 15.0, 0.0, 1.0))

		var cam_angle := t * orbit_speed
		var cam_y := 3.5 + sin(t * 0.45) * 2.8 + snare * 0.22
		_camera.position = Vector3(cos(cam_angle) * radius, cam_y, sin(cam_angle) * radius)
		_camera.look_at(Vector3(0.0, 2.5, 0.0), Vector3.UP)
		_camera.fov = 68.0 + kick * 5.5 + rms * 2.0

	# Post-process fade & aberration
	if _post_mat != null:
		var fade_in := clampf(t / 1.2, 0.0, 1.0)
		var fade_out := clampf((_duration_sec - t) / 1.8, 0.0, 1.0)
		_post_mat.set_shader_parameter("u_time", t)
		_post_mat.set_shader_parameter("u_kick", kick)
		_post_mat.set_shader_parameter("u_snare", snare)
		_post_mat.set_shader_parameter("u_fade", minf(fade_in, fade_out))

	# HUD
	if _hud != null:
		_hud.update_hud(t, _duration_sec, s["act_name"], rms, kick, snare, _paused, _free_cam, _hud_visible)


func _exit_tree() -> void:
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("u_compute_tex", null)
