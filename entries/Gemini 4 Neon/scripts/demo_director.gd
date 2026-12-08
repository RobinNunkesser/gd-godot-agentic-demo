extends Node3D

## Master Director for "NEON SINGULARITY // EVENT HORIZON" (Gemini 4 Neon).
## Orchestrates Forward+ WorldEnvironment, Volumetric SDF Raymarching,
## Blender bpy Procedural Architecture, 3000x MultiMesh Swarm, Audio Sync & Camera.

const ENTRY_ROOT := "res://entries/Gemini 4 Neon"
const TimelineSyncScript := preload("res://entries/Gemini 4 Neon/scripts/timeline_sync.gd")
const SwarmControllerScript := preload("res://entries/Gemini 4 Neon/scripts/swarm_controller.gd")
const DemoHUDScript := preload("res://entries/Gemini 4 Neon/scripts/demo_hud.gd")
const AUDIO_PATH := ENTRY_ROOT + "/assets/audio/neon_singularity.mp3"
const CORE_GLB := ENTRY_ROOT + "/assets/meshes/singularity_core.glb"
const MONOLITH_GLB := ENTRY_ROOT + "/assets/meshes/monolith_pillar.glb"
const GATE_GLB := ENTRY_ROOT + "/assets/meshes/torus_gate.glb"

const SKY_SHADER_PATH := ENTRY_ROOT + "/shaders/cosmic_sky.gdshader"
const SDF_SHADER_PATH := ENTRY_ROOT + "/shaders/sdf_singularity.gdshader"
const FLOOR_SHADER_PATH := ENTRY_ROOT + "/shaders/neon_grid_floor.gdshader"
const CORE_SHADER_PATH := ENTRY_ROOT + "/shaders/hologram_core.gdshader"
const POSTFX_SHADER_PATH := ENTRY_ROOT + "/shaders/post_fx.gdshader"

# Act color palettes: [Primary, Secondary, Accent, Zenith]
const PALETTES := [
	[Color(0.06, 0.84, 1.0), Color(0.38, 0.25, 1.0), Color(0.55, 0.96, 1.0), Color(0.012, 0.022, 0.055)],
	[Color(0.05, 0.92, 0.88), Color(1.0, 0.14, 0.68), Color(1.0, 0.78, 0.18), Color(0.020, 0.014, 0.052)],
	[Color(1.0, 0.22, 0.45), Color(1.0, 0.65, 0.10), Color(0.20, 0.90, 1.0), Color(0.038, 0.010, 0.025)],
	[Color(0.14, 0.88, 1.0), Color(0.76, 0.34, 1.0), Color(1.0, 0.85, 0.45), Color(0.014, 0.024, 0.058)],
]

const ACT_SUBTITLES := [
	"BLENDER BPY ASTROLABE  •  3000X QUANTUM HELIX  •  PROCEDURAL SKY",
	"HYPER-LATTICE MATRIX  •  COUNTER-PHASE TORUS GATES  •  128 BPM",
	"GLSL 3D SDF RAYMARCHING  •  ACCRETION VORTEX  •  EVENT HORIZON",
	"HARMONIC LISSAJOUS CONSTELLATION  •  GEMINI 4 NEON FINALE",
]

var timeline: TimelineSyncScript
var audio_player: AudioStreamPlayer
var camera: Camera3D
var hud: DemoHUDScript
var swarm: SwarmControllerScript

var sky_mat: ShaderMaterial
var sdf_mat: ShaderMaterial
var floor_mat: ShaderMaterial
var core_mat: ShaderMaterial
var post_mat: ShaderMaterial

var core_root: Node3D
var gyro_inner: Node3D
var gyro_mid: Node3D
var gyro_outer: Node3D
var sdf_sphere: MeshInstance3D

var monoliths: Array[Node3D] = []
var gates: Array[Node3D] = []
var orbit_lights: Array[OmniLight3D] = []
var core_light: OmniLight3D

var demo_time: float = 0.0
var paused: bool = false
var free_cam: bool = false
var _last_act: int = -1
var _last_beat: int = -1
var _shockwave_radius: float = -10.0
var _shockwave_strength: float = 0.0
var _flash_val: float = 0.0

var _yaw: float = 0.0
var _pitch: float = -0.15
var _cur_col_a: Color = PALETTES[0][0]
var _cur_col_b: Color = PALETTES[0][1]
var _cur_col_c: Color = PALETTES[0][2]
var _cur_zenith: Color = PALETTES[0][3]


func _ready() -> void:
	timeline = TimelineSyncScript.new()
	timeline.load_timeline()

	_setup_environment()
	_setup_lighting()
	_setup_floor()
	_setup_core_and_sdf()
	_setup_architecture()
	_setup_swarm()
	_setup_camera()
	_setup_post_fx()
	_setup_hud()
	_setup_audio()

	_on_act_changed(0)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER_PATH)
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12

	# Forward+ HDR Glow / Bloom
	env.glow_enabled = true
	env.glow_intensity = 0.95
	env.glow_strength = 1.05
	env.glow_bloom = 0.28
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	# Forward+ Volumetric Fog for atmospheric neon light shafts
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.18, 0.35, 0.55)
	env.volumetric_fog_emission = Color(0.02, 0.05, 0.12)
	env.volumetric_fog_emission_energy = 0.35
	env.volumetric_fog_anisotropy = 0.65

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _setup_lighting() -> void:
	var dir_light := DirectionalLight3D.new()
	dir_light.name = "KeyRimLight"
	dir_light.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	dir_light.light_color = Color(0.65, 0.85, 1.0)
	dir_light.light_energy = 0.9
	add_child(dir_light)

	core_light = OmniLight3D.new()
	core_light.name = "CoreLight"
	core_light.position = Vector3(0.0, 6.5, 0.0)
	core_light.light_color = Color(0.1, 0.85, 1.0)
	core_light.light_energy = 8.0
	core_light.omni_range = 36.0
	core_light.omni_attenuation = 1.1
	add_child(core_light)

	var light_colors := [
		Color(0.08, 0.88, 1.0),
		Color(1.0, 0.16, 0.70),
		Color(1.0, 0.72, 0.15),
	]
	for i in range(3):
		var ol := OmniLight3D.new()
		ol.name = "OrbitLight_%d" % i
		ol.light_color = light_colors[i]
		ol.light_energy = 5.5
		ol.omni_range = 28.0
		ol.omni_attenuation = 1.2
		add_child(ol)
		orbit_lights.append(ol)


func _setup_floor() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(260.0, 260.0)
	floor_mesh.subdivide_width = 2
	floor_mesh.subdivide_depth = 2

	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load(FLOOR_SHADER_PATH)

	var mi := MeshInstance3D.new()
	mi.name = "NeonGridFloor"
	mi.mesh = floor_mesh
	mi.material_override = floor_mat
	add_child(mi)


func _setup_core_and_sdf() -> void:
	core_root = Node3D.new()
	core_root.name = "SingularityCoreRoot"
	core_root.position = Vector3(0.0, 6.5, 0.0)
	add_child(core_root)

	core_mat = ShaderMaterial.new()
	core_mat.shader = load(CORE_SHADER_PATH)

	var core_scene: PackedScene = load(CORE_GLB)
	if core_scene:
		var inst := core_scene.instantiate()
		inst.name = "BlenderCoreMesh"
		core_root.add_child(inst)
		gyro_inner = inst.find_child("GyroRingInner", true, false) as Node3D
		gyro_mid = inst.find_child("GyroRingMid", true, false) as Node3D
		gyro_outer = inst.find_child("GyroRingOuter", true, false) as Node3D
		var crystal := inst.find_child("CoreCrystal", true, false) as MeshInstance3D
		if crystal:
			crystal.material_override = core_mat

	# Volumetric 3D GLSL SDF Raymarching Sphere enveloping the core
	var sphere := SphereMesh.new()
	sphere.radius = 5.5
	sphere.height = 11.0
	sphere.radial_segments = 32
	sphere.rings = 20

	sdf_mat = ShaderMaterial.new()
	sdf_mat.shader = load(SDF_SHADER_PATH)

	sdf_sphere = MeshInstance3D.new()
	sdf_sphere.name = "SDFSingularityVolume"
	sdf_sphere.mesh = sphere
	sdf_sphere.material_override = sdf_mat
	core_root.add_child(sdf_sphere)


func _setup_architecture() -> void:
	var arch_root := Node3D.new()
	arch_root.name = "ArchitectureCathedral"
	add_child(arch_root)

	# 16 towering Blender monolith pillars arranged in a 26m-radius cathedral circle
	var mono_scene: PackedScene = load(MONOLITH_GLB)
	if mono_scene:
		var count := 16
		var radius := 26.0
		for i in range(count):
			var ang := (float(i) / float(count)) * TAU
			var m := mono_scene.instantiate() as Node3D
			m.name = "Monolith_%02d" % i
			m.position = Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
			m.rotation.y = -ang + PI * 0.5
			arch_root.add_child(m)
			monoliths.append(m)

	# 8 segmented Blender torus gates forming a kinetic hyper-tunnel along Z
	var gate_scene: PackedScene = load(GATE_GLB)
	if gate_scene:
		var z_positions := [-34.0, -25.0, -16.0, -8.5, 8.5, 16.0, 25.0, 34.0]
		for i in range(z_positions.size()):
			var g := gate_scene.instantiate() as Node3D
			g.name = "TorusGate_%02d" % i
			g.position = Vector3(0.0, 6.5, z_positions[i])
			g.scale = Vector3.ONE * (1.05 + absf(z_positions[i]) * 0.012)
			arch_root.add_child(g)
			gates.append(g)


func _setup_swarm() -> void:
	swarm = SwarmControllerScript.new()
	swarm.name = "KineticSwarm3000"
	swarm.setup()
	add_child(swarm)


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 64.0
	camera.near = 0.1
	camera.far = 320.0
	camera.position = Vector3(0.0, 9.0, 26.0)
	camera.current = true
	add_child(camera)


func _setup_post_fx() -> void:
	var post_layer := CanvasLayer.new()
	post_layer.name = "PostFXLayer"
	post_layer.layer = 10
	add_child(post_layer)

	post_mat = ShaderMaterial.new()
	post_mat.shader = load(POSTFX_SHADER_PATH)

	var rect := ColorRect.new()
	rect.name = "PostFXRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = post_mat
	post_layer.add_child(rect)


func _setup_hud() -> void:
	hud = DemoHUDScript.new()
	hud.name = "DemoHUD"
	add_child(hud)


func _setup_audio() -> void:
	audio_player = AudioStreamPlayer.new()
	audio_player.name = "SoundtrackPlayer"
	add_child(audio_player)
	var stream: AudioStream = null
	if ResourceLoader.exists(AUDIO_PATH):
		stream = load(AUDIO_PATH)
	if stream == null and FileAccess.file_exists(AUDIO_PATH):
		stream = AudioStreamMP3.load_from_file(AUDIO_PATH)
	if stream != null:
		audio_player.stream = stream
		# Only auto-play audio if we are not in headless mode (avoids dummy driver drift)
		if DisplayServer.get_name() != "headless":
			audio_player.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# Note: KEY_ESCAPE is intentionally NOT handled here (reserved for LauncherNav).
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
				toggle_free_cam()
			KEY_H:
				if hud:
					hud.toggle_hud()
			KEY_R:
				jump_to_time(0.0)

	if free_cam and event is InputEventMouseMotion:
		_yaw -= event.relative.x * 0.0032
		_pitch = clampf(_pitch - event.relative.y * 0.0032, -1.35, 1.35)


func jump_to_act(act_idx: int) -> void:
	var t := timeline.get_act_start_time(act_idx)
	jump_to_time(t)


func jump_to_time(t: float) -> void:
	demo_time = clampf(t, 0.0, timeline.duration_sec)
	if audio_player and audio_player.stream and DisplayServer.get_name() != "headless":
		audio_player.play(demo_time)
		audio_player.stream_paused = paused
	_trigger_shockwave(1.0)


func toggle_pause() -> void:
	paused = not paused
	if audio_player and audio_player.stream:
		audio_player.stream_paused = paused


func toggle_free_cam() -> void:
	free_cam = not free_cam
	if free_cam:
		var euler := camera.global_transform.basis.get_euler()
		_yaw = euler.y
		_pitch = euler.x
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _trigger_shockwave(strength: float = 1.0) -> void:
	_shockwave_radius = 0.0
	_shockwave_strength = maxf(_shockwave_strength, strength)
	_flash_val = maxf(_flash_val, strength * 0.85)


func _on_act_changed(act_idx: int) -> void:
	_last_act = act_idx
	var sample_data := timeline.sample(demo_time)
	var act_title := str(sample_data.get("act_name", "01 // QUANTUM GENESIS"))
	var sub: String = str(ACT_SUBTITLES[clampi(act_idx, 0, ACT_SUBTITLES.size() - 1)])
	if hud:
		hud.show_title_card(act_title, sub, 3.8)
	_trigger_shockwave(1.25)


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)

	if not paused:
		if audio_player and audio_player.playing and DisplayServer.get_name() != "headless":
			var pos := audio_player.get_playback_position() + AudioServer.get_time_since_last_mix()
			demo_time = clampf(pos, 0.0, timeline.duration_sec)
		else:
			demo_time += dt
			if demo_time >= timeline.duration_sec:
				demo_time = fmod(demo_time, timeline.duration_sec)

	var audio := timeline.sample(demo_time)
	var act_idx := int(audio.get("act_index", 0))
	if act_idx != _last_act:
		_on_act_changed(act_idx)

	var beat_idx := int(audio.get("beat_index", 0))
	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))
	var high := float(audio.get("high", 0.0))
	var energy := float(audio.get("energy", 0.0))
	var snare := float(audio.get("snare", 0.0))

	if beat_idx != _last_beat:
		_last_beat = beat_idx
		if kick > 0.45 and (beat_idx % 4 == 0):
			_trigger_shockwave(0.75)
	if snare > 0.72:
		_flash_val = maxf(_flash_val, snare * 0.25)

	# Smooth palette interpolation across acts
	var pal: Array = PALETTES[clampi(act_idx, 0, PALETTES.size() - 1)]
	var lerp_rate := clampf(dt * 2.2, 0.0, 1.0)
	_cur_col_a = _cur_col_a.lerp(pal[0], lerp_rate)
	_cur_col_b = _cur_col_b.lerp(pal[1], lerp_rate)
	_cur_col_c = _cur_col_c.lerp(pal[2], lerp_rate)
	_cur_zenith = _cur_zenith.lerp(pal[3], lerp_rate)

	# Shockwave & flash decay
	if _shockwave_strength > 0.001:
		_shockwave_radius += dt * 32.0
		_shockwave_strength = maxf(0.0, _shockwave_strength - dt * 0.72)
	_flash_val = maxf(0.0, _flash_val - dt * 2.8)

	_update_shaders(audio)
	_update_core_and_architecture(dt, audio)
	_update_lights(audio)

	if swarm:
		swarm.update_swarm(demo_time, audio, _cur_col_a, _cur_col_b, _cur_col_c)

	if free_cam:
		_update_free_cam(dt)
	else:
		_update_choreographed_camera(dt, audio)

	if hud:
		hud.update_hud(dt, demo_time, timeline.duration_sec, audio, paused, free_cam, _cur_col_a, _cur_col_b)


func _update_shaders(audio: Dictionary) -> void:
	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))
	var high := float(audio.get("high", 0.0))
	var energy := float(audio.get("energy", 0.0))
	var act_idx := float(audio.get("act_index", 0))
	var act_prog := float(audio.get("act_progress", 0.0))

	if sky_mat:
		sky_mat.set_shader_parameter("u_time", demo_time)
		sky_mat.set_shader_parameter("u_bass", bass)
		sky_mat.set_shader_parameter("u_mid", mid)
		sky_mat.set_shader_parameter("u_high", high)
		sky_mat.set_shader_parameter("u_energy", energy)
		sky_mat.set_shader_parameter("u_color_primary", _cur_col_a)
		sky_mat.set_shader_parameter("u_color_secondary", _cur_col_b)
		sky_mat.set_shader_parameter("u_color_zenith", _cur_zenith)

	if sdf_mat:
		sdf_mat.set_shader_parameter("u_time", demo_time)
		sdf_mat.set_shader_parameter("u_kick", kick)
		sdf_mat.set_shader_parameter("u_bass", bass)
		sdf_mat.set_shader_parameter("u_mid", mid)
		sdf_mat.set_shader_parameter("u_high", high)
		sdf_mat.set_shader_parameter("u_morph", act_idx + act_prog)
		sdf_mat.set_shader_parameter("u_intensity", 0.85 + 0.65 * energy + 0.45 * kick)
		sdf_mat.set_shader_parameter("u_color_a", _cur_col_a)
		sdf_mat.set_shader_parameter("u_color_b", _cur_col_b)
		sdf_mat.set_shader_parameter("u_color_c", _cur_col_c)

	if floor_mat:
		floor_mat.set_shader_parameter("u_time", demo_time)
		floor_mat.set_shader_parameter("u_kick", kick)
		floor_mat.set_shader_parameter("u_bass", bass)
		floor_mat.set_shader_parameter("u_mid", mid)
		floor_mat.set_shader_parameter("u_shockwave_radius", _shockwave_radius)
		floor_mat.set_shader_parameter("u_shockwave_strength", _shockwave_strength)
		floor_mat.set_shader_parameter("u_grid_color", _cur_col_a)
		floor_mat.set_shader_parameter("u_pulse_color", _cur_col_b)

	if core_mat:
		core_mat.set_shader_parameter("u_time", demo_time)
		core_mat.set_shader_parameter("u_kick", kick)
		core_mat.set_shader_parameter("u_mid", mid)
		core_mat.set_shader_parameter("u_high", high)
		core_mat.set_shader_parameter("u_color_primary", _cur_col_a)
		core_mat.set_shader_parameter("u_color_secondary", _cur_col_b)

	if post_mat:
		post_mat.set_shader_parameter("u_time", demo_time)
		post_mat.set_shader_parameter("u_kick", kick)
		post_mat.set_shader_parameter("u_energy", energy)
		post_mat.set_shader_parameter("u_flash", _flash_val)


func _update_core_and_architecture(dt: float, audio: Dictionary) -> void:
	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))
	var high := float(audio.get("high", 0.0))
	var energy := float(audio.get("energy", 0.0))

	if core_root:
		core_root.position.y = 6.5 + sin(demo_time * 1.4) * 0.55 + kick * 0.35
		var pulse_s := 1.0 + kick * 0.14
		core_root.scale = Vector3.ONE * pulse_s

	if gyro_inner:
		gyro_inner.rotate_x(dt * (1.2 + high * 2.6))
		gyro_inner.rotate_y(dt * (0.9 + mid * 1.8))
	if gyro_mid:
		gyro_mid.rotate_y(-dt * (0.85 + bass * 2.0))
		gyro_mid.rotate_z(dt * (0.65 + kick * 2.2))
	if gyro_outer:
		gyro_outer.rotate_z(-dt * (0.55 + energy * 1.4))
		gyro_outer.rotate_x(dt * (0.42 + mid * 1.1))

	# Monoliths breathe vertically with travelling wave around the cathedral ring
	for i in range(monoliths.size()):
		var m := monoliths[i]
		var wave := sin(demo_time * 2.4 + float(i) * 0.785) * 0.5 + 0.5
		m.position.y = -1.2 + wave * (1.4 + bass * 2.8) + kick * 0.6

	# Torus gates spin in alternating counter-phase
	for i in range(gates.size()):
		var g := gates[i]
		var dir := 1.0 if (i % 2 == 0) else -1.0
		g.rotate_z(dt * dir * (0.45 + kick * 1.9 + mid * 0.8))


func _update_lights(audio: Dictionary) -> void:
	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))

	if core_light:
		core_light.light_color = _cur_col_a.lerp(_cur_col_b, kick)
		core_light.light_energy = 7.5 + kick * 11.0 + bass * 4.5

	for i in range(orbit_lights.size()):
		var ol := orbit_lights[i]
		var ang := demo_time * (0.65 + float(i) * 0.28) + float(i) * (TAU / 3.0)
		var r := 13.5 + sin(demo_time * 1.1 + float(i)) * 4.5
		ol.position = Vector3(cos(ang) * r, 4.5 + sin(demo_time * 1.7 + float(i) * 2.0) * 3.5, sin(ang) * r)
		ol.light_energy = 4.5 + mid * 6.0 + kick * 4.0
		ol.light_color = _cur_col_a if i == 0 else (_cur_col_b if i == 1 else _cur_col_c)


func _update_choreographed_camera(dt: float, audio: Dictionary) -> void:
	var act_idx := int(audio.get("act_index", 0))
	var act_prog := float(audio.get("act_progress", 0.0))
	var kick := float(audio.get("kick", 0.0))
	var energy := float(audio.get("energy", 0.0))

	var target_pos := Vector3(0.0, 8.0, 22.0)
	var look_target := Vector3(0.0, 6.5, 0.0)
	var target_fov := 64.0 + kick * 4.8 + energy * 4.0

	match act_idx:
		0:
			# Act I: Majestic wide reveal sweeping upward around the cathedral
			var ang := -0.65 + act_prog * 2.1
			var dist := lerpf(32.0, 17.5, act_prog)
			target_pos = Vector3(cos(ang) * dist, lerpf(3.2, 11.5, act_prog), sin(ang) * dist)
			look_target = Vector3(0.0, 6.4, 0.0)
		1:
			# Act II: Kinetic hyper-tunnel fly-through along the Torus Gates + sweeping orbit
			var z_sweep := lerpf(36.0, -28.0, act_prog)
			var sway_x := sin(demo_time * 0.9) * 6.5
			var sway_y := 6.5 + cos(demo_time * 0.7) * 2.8
			# Sidestep the core smoothly at z ~ 0
			if absf(z_sweep) < 8.5:
				sway_x += signf(sway_x + 0.01) * (8.5 - absf(z_sweep)) * 0.85
			target_pos = Vector3(sway_x, sway_y, z_sweep)
			look_target = Vector3(0.0, 6.5, z_sweep * 0.12)
			target_fov = 72.0 + kick * 6.5
		2:
			# Act III: Dramatic low-angle spiral around the raging SDF Singularity
			var ang := demo_time * 0.78
			var dist := 13.5 + sin(demo_time * 1.4) * 3.8
			var h := 4.5 + sin(demo_time * 0.85) * 4.2
			target_pos = Vector3(cos(ang) * dist, h, sin(ang) * dist)
			look_target = Vector3(0.0, 6.5 + sin(demo_time * 2.0) * 0.6, 0.0)
			target_fov = 68.0 + kick * 7.5
		3:
			# Act IV: Serene ascending grand pull-back viewing the entire Neon Horizon
			var ang := demo_time * 0.28
			var dist := lerpf(16.0, 38.0, act_prog)
			var h := lerpf(8.5, 19.5, act_prog)
			target_pos = Vector3(cos(ang) * dist, h, sin(ang) * dist)
			look_target = Vector3(0.0, 6.0, 0.0)
			target_fov = 60.0 + kick * 2.5

	camera.position = camera.position.lerp(target_pos, clampf(dt * 3.5, 0.0, 1.0))
	camera.look_at(look_target, Vector3.UP)
	# Subtle energetic dutch roll on high-energy sections
	camera.rotate_object_local(Vector3.FORWARD, sin(demo_time * 0.65) * 0.065 * energy)
	camera.fov = lerpf(camera.fov, target_fov, clampf(dt * 8.0, 0.0, 1.0))


func _update_free_cam(dt: float) -> void:
	camera.rotation = Vector3(_pitch, _yaw, 0.0)
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move -= camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S):
		move += camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A):
		move -= camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D):
		move += camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		move -= Vector3.UP
	var speed := 24.0 if Input.is_key_pressed(KEY_SHIFT) else 12.0
	if move.length_squared() > 0.001:
		camera.position += move.normalized() * speed * dt
