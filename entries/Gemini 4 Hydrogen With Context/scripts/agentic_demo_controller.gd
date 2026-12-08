class_name AgenticDemoController
extends Node3D

## SYNTHESIS // 2026 — Agentic Demoscene Showcase in Godot 4
## Demonstriert maximale Agentic-Pipeline-Orchestrierung:
## - NumPy FFT Beat-/Drop-Timeline (timeline.json) aus Logic Pro Bounce
## - Blender 5.2 bpy-generierte PBR-.glb-Architektur & Skulptur
## - Fullscreen GLSL SDF-Raymarching (Akt I) + Portal-Dissolve
## - 2.500x MultiMeshInstance3D Curl/Attractor-Physik + Bullet-Time (Akt II)
## - Live Meta-Telemetry & Free-Fly Camera (Akt III)

const PATH_AUDIO := "res://entries/Gemini 4 Hydrogen With Context/assets/audio/demo_modern_logic.mp3"
const PATH_TIMELINE := "res://entries/Gemini 4 Hydrogen With Context/assets/audio/timeline.json"
const PATH_CATHEDRAL := "res://entries/Gemini 4 Hydrogen With Context/assets/models/agentic_cathedral.glb"
const PATH_SCULPTURE := "res://entries/Gemini 4 Hydrogen With Context/assets/models/kinetic_sculpture.glb"
const PATH_RAYMARCH_SHADER := "res://entries/Gemini 4 Hydrogen With Context/shaders/raymarch_fractal.gdshader"
const PATH_POSTFX_SHADER := "res://entries/Gemini 4 Hydrogen With Context/shaders/post_fx.gdshader"

const PARTICLE_COUNT := 2500

var timeline: Dictionary = {}
var loop_duration: float = 15.738
var total_demo_duration: float = 47.214
var beats: Array = []
var drops: Array = []
var bass_env: Array = []
var mid_env: Array = []
var high_env: Array = []
var envelope_fps: float = 30.0

var demo_time: float = 0.0
var current_act: int = 1
var is_paused: bool = false
var is_free_cam: bool = false
var is_hud_visible: bool = true

var beat_pulse: float = 0.0
var drop_burst: float = 0.0
var last_beat_index: int = -1
var last_drop_index: int = -1
var total_beats_triggered: int = 0

var music_player: AudioStreamPlayer
var world_env: WorldEnvironment
var camera: Camera3D
var light_cyan: OmniLight3D
var light_magenta: OmniLight3D

var stage_3d: Node3D
var cathedral_node: Node3D
var sculpture_node: Node3D
var multimesh_inst: MultiMeshInstance3D
var particle_angles: PackedFloat32Array
var particle_radii: PackedFloat32Array
var particle_heights: PackedFloat32Array
var particle_speeds: PackedFloat32Array

var raymarch_layer: CanvasLayer
var raymarch_rect: ColorRect
var raymarch_mat: ShaderMaterial

var postfx_layer: CanvasLayer
var postfx_rect: ColorRect
var postfx_mat: ShaderMaterial

var hud_layer: CanvasLayer
var hud_act_label: Label
var hud_time_label: Label
var hud_provenance_label: Label
var hud_controls_label: Label

var free_cam_yaw: float = 0.0
var free_cam_pitch: float = -0.2


func _ready() -> void:
	_load_timeline()
	_setup_audio()
	_setup_3d_world()
	_setup_multimesh()
	_setup_shaders()
	_setup_hud()
	_apply_act_visibility()


func _load_timeline() -> void:
	if not FileAccess.file_exists(PATH_TIMELINE):
		return
	var txt := FileAccess.get_file_as_string(PATH_TIMELINE)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		timeline = parsed
		loop_duration = float(timeline.get("loop_duration", 15.738))
		total_demo_duration = float(timeline.get("total_demo_duration", loop_duration * 3.0))
		envelope_fps = float(timeline.get("envelope_fps", 30.0))
		beats = timeline.get("beats", [])
		drops = timeline.get("drops", [])
		bass_env = timeline.get("bass", [])
		mid_env = timeline.get("mid", [])
		high_env = timeline.get("high", [])


func _setup_audio() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -4.0
	var stream := load(PATH_AUDIO) as AudioStream
	if stream:
		music_player.stream = stream
	music_player.finished.connect(_on_music_finished)
	add_child(music_player)
	if music_player.stream and music_player.is_inside_tree():
		music_player.play()


func _on_music_finished() -> void:
	if not is_paused and music_player and music_player.stream and music_player.is_inside_tree():
		music_player.play()


func _setup_3d_world() -> void:
	stage_3d = Node3D.new()
	add_child(stage_3d)

	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.045)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 1.15
	env.glow_bloom = 0.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.028
	env.volumetric_fog_albedo = Color(0.18, 0.35, 0.55)
	world_env.environment = env
	stage_3d.add_child(world_env)

	var dir_light := DirectionalLight3D.new()
	dir_light.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	dir_light.light_energy = 1.1
	dir_light.light_color = Color(0.75, 0.88, 1.0)
	stage_3d.add_child(dir_light)

	light_cyan = OmniLight3D.new()
	light_cyan.light_color = Color(0.0, 0.9, 1.0)
	light_cyan.light_energy = 4.5
	light_cyan.omni_range = 24.0
	stage_3d.add_child(light_cyan)

	light_magenta = OmniLight3D.new()
	light_magenta.light_color = Color(1.0, 0.15, 0.65)
	light_magenta.light_energy = 4.0
	light_magenta.omni_range = 24.0
	stage_3d.add_child(light_magenta)

	var cathedral_scene := load(PATH_CATHEDRAL) as PackedScene
	if cathedral_scene:
		cathedral_node = cathedral_scene.instantiate()
		stage_3d.add_child(cathedral_node)

	var sculpture_scene := load(PATH_SCULPTURE) as PackedScene
	if sculpture_scene:
		sculpture_node = sculpture_scene.instantiate()
		sculpture_node.position = Vector3(0.0, 4.2, 0.0)
		stage_3d.add_child(sculpture_node)

	camera = Camera3D.new()
	camera.fov = 62.0
	stage_3d.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 4.5, 13.5), Vector3(0.0, 4.0, 0.0))


func _setup_multimesh() -> void:
	multimesh_inst = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = PARTICLE_COUNT

	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.85
	mat.roughness = 0.18
	box.material = mat
	mm.mesh = box

	multimesh_inst.multimesh = mm
	stage_3d.add_child(multimesh_inst)

	particle_angles.resize(PARTICLE_COUNT)
	particle_radii.resize(PARTICLE_COUNT)
	particle_heights.resize(PARTICLE_COUNT)
	particle_speeds.resize(PARTICLE_COUNT)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260408
	for i in range(PARTICLE_COUNT):
		particle_angles[i] = rng.randf_range(0.0, TAU)
		particle_radii[i] = rng.randf_range(2.2, 9.6)
		particle_heights[i] = rng.randf_range(0.6, 8.6)
		particle_speeds[i] = rng.randf_range(0.35, 1.45)
		var col := Color.from_hsv(fmod(float(i) / 400.0, 1.0), 0.78, 1.0)
		mm.set_instance_color(i, col)


func _setup_shaders() -> void:
	raymarch_layer = CanvasLayer.new()
	raymarch_layer.layer = 1
	add_child(raymarch_layer)

	raymarch_rect = ColorRect.new()
	raymarch_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	raymarch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rm_shader := load(PATH_RAYMARCH_SHADER) as Shader
	if rm_shader:
		raymarch_mat = ShaderMaterial.new()
		raymarch_mat.shader = rm_shader
		raymarch_rect.material = raymarch_mat
	raymarch_layer.add_child(raymarch_rect)

	postfx_layer = CanvasLayer.new()
	postfx_layer.layer = 5
	add_child(postfx_layer)

	postfx_rect = ColorRect.new()
	postfx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	postfx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pfx_shader := load(PATH_POSTFX_SHADER) as Shader
	if pfx_shader:
		postfx_mat = ShaderMaterial.new()
		postfx_mat.shader = pfx_shader
		postfx_rect.material = postfx_mat
	postfx_layer.add_child(postfx_rect)


func _setup_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_bottom = 54.0
	hud_layer.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 24)
	top_panel.add_child(top_hbox)

	var title_lbl := Label.new()
	title_lbl.text = "  SYNTHESIS // 2026"
	title_lbl.add_theme_color_override("font_color", Color(0.0, 0.95, 1.0))
	top_hbox.add_child(title_lbl)

	hud_act_label = Label.new()
	hud_act_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(hud_act_label)

	hud_time_label = Label.new()
	top_hbox.add_child(hud_time_label)

	hud_provenance_label = Label.new()
	hud_provenance_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_provenance_label.offset_left = 18.0
	hud_provenance_label.offset_top = -115.0
	hud_provenance_label.offset_right = 560.0
	hud_provenance_label.offset_bottom = -16.0
	hud_provenance_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 0.92))
	hud_layer.add_child(hud_provenance_label)

	hud_controls_label = Label.new()
	hud_controls_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hud_controls_label.offset_left = -460.0
	hud_controls_label.offset_top = -46.0
	hud_controls_label.offset_right = -18.0
	hud_controls_label.offset_bottom = -16.0
	hud_controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_controls_label.text = "[1/2/3] ACT   [SPACE] PAUSE   [C] FREE CAM   [H] HUD"
	hud_controls_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.35))
	hud_layer.add_child(hud_controls_label)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				jump_to_act(1)
			KEY_2:
				jump_to_act(2)
			KEY_3:
				jump_to_act(3)
			KEY_SPACE:
				is_paused = not is_paused
				if music_player:
					music_player.stream_paused = is_paused
			KEY_C:
				is_free_cam = not is_free_cam
			KEY_H:
				is_hud_visible = not is_hud_visible
				if hud_layer:
					hud_layer.visible = is_hud_visible


func jump_to_act(act_id: int) -> void:
	current_act = clampi(act_id, 1, 3)
	demo_time = float(current_act - 1) * loop_duration
	last_beat_index = -1
	last_drop_index = -1
	_apply_act_visibility()


func _apply_act_visibility() -> void:
	var show_raymarch := (current_act == 1)
	if raymarch_layer:
		raymarch_layer.visible = show_raymarch
	if stage_3d:
		stage_3d.visible = (current_act >= 2) or (demo_time > loop_duration - 2.2)


func _process(delta: float) -> void:
	if not is_paused:
		demo_time += delta
		if demo_time >= total_demo_duration:
			demo_time = fmod(demo_time, total_demo_duration)
			last_beat_index = -1
			last_drop_index = -1

	var new_act := 1
	if demo_time >= loop_duration * 2.0:
		new_act = 3
	elif demo_time >= loop_duration:
		new_act = 2

	if new_act != current_act:
		current_act = new_act
		_apply_act_visibility()
	elif current_act == 1 and demo_time > loop_duration - 2.2 and stage_3d and not stage_3d.visible:
		stage_3d.visible = true

	var loop_t := fmod(demo_time, loop_duration)
	var env_idx := clampi(int(loop_t * envelope_fps), 0, maxi(0, bass_env.size() - 1))
	var bass := float(bass_env[env_idx]) if env_idx < bass_env.size() else 0.0
	var mid := float(mid_env[env_idx]) if env_idx < mid_env.size() else 0.0
	var high := float(high_env[env_idx]) if env_idx < high_env.size() else 0.0

	_update_beats_and_drops(loop_t, delta)
	_update_shaders(bass, mid, high)
	_update_3d_stage(delta, bass, mid, high)
	_update_hud(bass, mid, high)


func _update_beats_and_drops(loop_t: float, delta: float) -> void:
	beat_pulse = maxf(0.0, beat_pulse - delta * 4.2)
	drop_burst = maxf(0.0, drop_burst - delta * 1.8)

	if loop_t < 0.15:
		last_beat_index = -1
		last_drop_index = -1

	for i in range(last_beat_index + 1, beats.size()):
		var b: Dictionary = beats[i]
		if float(b.get("time", 999.0)) <= loop_t:
			beat_pulse = clampf(float(b.get("strength", 0.8)), 0.4, 1.0)
			last_beat_index = i
			total_beats_triggered += 1
		else:
			break

	for j in range(last_drop_index + 1, drops.size()):
		if float(drops[j]) <= loop_t:
			drop_burst = 1.0
			last_drop_index = j
		else:
			break


func _update_shaders(bass: float, mid: float, high: float) -> void:
	if raymarch_mat and current_act == 1:
		raymarch_mat.set_shader_parameter("u_time", demo_time)
		raymarch_mat.set_shader_parameter("u_bass", bass)
		raymarch_mat.set_shader_parameter("u_mid", mid)
		raymarch_mat.set_shader_parameter("u_high", high)
		raymarch_mat.set_shader_parameter("u_beat_pulse", beat_pulse)
		var dissolve := clampf((demo_time - (loop_duration - 2.0)) / 2.0, 0.0, 1.0)
		raymarch_mat.set_shader_parameter("u_portal_dissolve", dissolve)

	if postfx_mat:
		postfx_mat.set_shader_parameter("u_aberration", drop_burst * 0.85 + beat_pulse * 0.25)


func _update_3d_stage(delta: float, bass: float, mid: float, high: float) -> void:
	if sculpture_node:
		var spin_scale := 1.0 + drop_burst * 2.5
		sculpture_node.rotate_y(delta * 0.8 * spin_scale)
		sculpture_node.rotate_x(delta * 0.45 * spin_scale)
		var s := 1.0 + beat_pulse * 0.18
		sculpture_node.scale = Vector3(s, s, s)

	if light_cyan:
		light_cyan.position = Vector3(cos(demo_time * 1.4) * 6.5, 4.5 + sin(demo_time * 2.0) * 1.8, sin(demo_time * 1.4) * 6.5)
		light_cyan.light_energy = 3.5 + bass * 4.5
	if light_magenta:
		light_magenta.position = Vector3(cos(demo_time * 1.4 + PI) * 6.5, 4.5 + cos(demo_time * 1.7) * 1.8, sin(demo_time * 1.4 + PI) * 6.5)
		light_magenta.light_energy = 3.0 + mid * 4.5

	_update_multimesh_particles(delta, high)
	_update_camera(delta)


func _update_multimesh_particles(delta: float, high: float) -> void:
	if not multimesh_inst or not multimesh_inst.multimesh:
		return
	var mm := multimesh_inst.multimesh
	var burst_offset := drop_burst * 3.8
	var t_scale := 0.28 if drop_burst > 0.6 else 1.0 # Bullet-time slowdown on major drops

	for i in range(PARTICLE_COUNT):
		var ang := particle_angles[i] + demo_time * particle_speeds[i] * t_scale
		var r := particle_radii[i] + sin(demo_time * 2.2 + float(i) * 0.05) * 0.45 + burst_offset
		var y := particle_heights[i] + cos(demo_time * 1.8 + float(i) * 0.03) * (0.6 + high * 0.8)
		var pos := Vector3(cos(ang) * r, y, sin(ang) * r)
		var sc := 0.75 + beat_pulse * 0.85
		var basis := Basis.from_euler(Vector3(ang, demo_time + float(i) * 0.01, 0.0)).scaled(Vector3(sc, sc, sc))
		mm.set_instance_transform(i, Transform3D(basis, pos))


func _update_camera(delta: float) -> void:
	if not camera:
		return
	if is_free_cam:
		var move := Vector3.ZERO
		if Input.is_key_pressed(KEY_W):
			move -= camera.global_transform.basis.z
		if Input.is_key_pressed(KEY_S):
			move += camera.global_transform.basis.z
		if Input.is_key_pressed(KEY_A):
			move -= camera.global_transform.basis.x
		if Input.is_key_pressed(KEY_D):
			move += camera.global_transform.basis.x
		if Input.is_key_pressed(KEY_LEFT):
			free_cam_yaw += delta * 1.8
		if Input.is_key_pressed(KEY_RIGHT):
			free_cam_yaw -= delta * 1.8
		if Input.is_key_pressed(KEY_UP):
			free_cam_pitch = clampf(free_cam_pitch + delta * 1.4, -1.2, 1.2)
		if Input.is_key_pressed(KEY_DOWN):
			free_cam_pitch = clampf(free_cam_pitch - delta * 1.4, -1.2, 1.2)
		camera.rotation = Vector3(free_cam_pitch, free_cam_yaw, 0.0)
		camera.position += move.normalized() * delta * 8.5
		return

	if current_act == 2:
		var orbit_a := demo_time * 0.42
		var dist := 13.5 - beat_pulse * 1.1
		var cam_pos := Vector3(cos(orbit_a) * dist, 4.2 + sin(demo_time * 0.7) * 2.2, sin(orbit_a) * dist)
		camera.look_at_from_position(cam_pos, Vector3(0.0, 4.2, 0.0))
	else:
		var orbit_b := demo_time * 0.24
		var cam_pos := Vector3(cos(orbit_b) * 16.0, 7.5 + sin(demo_time * 0.5) * 1.5, sin(orbit_b) * 16.0)
		camera.look_at_from_position(cam_pos, Vector3(0.0, 3.8, 0.0))


func _update_hud(bass: float, mid: float, high: float) -> void:
	var act_names := {
		1: "ACT I // GLSL SDF RAYMARCHING (PURE MATH)",
		2: "ACT II // BLENDER BPY CATHEDRAL + 2500x MULTIMESH",
		3: "ACT III // AGENTIC TELEMETRY & FREE CAMERA"
	}
	if hud_act_label:
		hud_act_label.text = "%s%s" % [act_names.get(current_act, ""), "  [FREE CAM]" if is_free_cam else ""]
	if hud_time_label:
		hud_time_label.text = "t=%.2fs / %.2fs  |  BEATS: %d  " % [demo_time, total_demo_duration, total_beats_triggered]
	if hud_provenance_label:
		var fps := Engine.get_frames_per_second()
		hud_provenance_label.text = (
			"AGENTIC PIPELINE PROVENANCE:\n"
			+ "• Audio: Logic Pro Bounce + NumPy FFT (%d beats / %d drops)\n" % [beats.size(), drops.size()]
			+ "• 3D: Blender 5.2 bpy (.glb) + Godot 4.7 Forward+ Volumetric Fog\n"
			+ "• Shaders/GPU: GLSL SDF Raymarcher + %dx MultiMesh | %d FPS (B:%.2f M:%.2f H:%.2f)" % [PARTICLE_COUNT, fps, bass, mid, high]
		)
