extends Node3D
class_name SignalDirector

## SIGNAL // DER LETZTE KANAL — director for the whole 72-second broadcast.
##
## Everything on screen is driven by one clock (demo_time) and one data source
## (the analysed timeline.json). The audio track was synthesised in
## pipeline/generate_signal.py and then put through a real 1024-point STFT at
## 72 Hz; the six envelopes that came out of that analysis (rms, kick, snare,
## hat, onset, spectral centroid) are the only thing the choreography reads.
## Nothing here is animated on a timer that the music does not also touch.
##
## Four acts, 18 s each:
##   01 TRAEGERVERLUST     carrier dying, static, horizontal hold slipping
##   02 SYNC-ERFASSUNG     colour bars lock on, drum steps to channel 2
##   03 VOLLPROGRAMM       full programme, analysers, rain lit by the mix
##   04 AUSSTRAHLUNGSENDE  sign-off circle, collapse, whiteout, blackout

const ENTRY_ROOT := "res://entries/Qwen3.8 Omni Flash"
const SKY_SHADER_PATH := ENTRY_ROOT + "/shaders/night_sky.gdshader"
const PHOSPHOR_SHADER_PATH := ENTRY_ROOT + "/shaders/crt_phosphor.gdshader"
const TARMAC_SHADER_PATH := ENTRY_ROOT + "/shaders/wet_tarmac.gdshader"
const POST_SHADER_PATH := ENTRY_ROOT + "/shaders/post_broadcast.gdshader"
const RAIN_SHADER_PATH := ENTRY_ROOT + "/shaders/rain_streak.gdshader"
const MAST_MESH_PATH := ENTRY_ROOT + "/assets/meshes/transmission_mast.glb"
const DRUM_MESH_PATH := ENTRY_ROOT + "/assets/meshes/channel_drum.glb"
const BEZEL_MESH_PATH := ENTRY_ROOT + "/assets/meshes/crt_housing.glb"
const AUDIO_PATH := ENTRY_ROOT + "/assets/audio/last_channel.wav"

const DURATION_SEC := 72.0
const ACT_COUNT := 4
const ACT_LENGTH_SEC := 18.0
# matches pipeline/build_meshes.py: aperture 1.85 x 1.40 half-extents, tube depth 0.42
const APERTURE_HALF_W := 1.85
const APERTURE_HALF_H := 1.40
const BEZEL_SCALE := 0.78
const SCREEN_BULGE := 0.13

const ACT_NAMES: Array[String] = [
	"01 // TRAEGERVERLUST",
	"02 // SYNC-ERFASSUNG",
	"03 // VOLLPROGRAMM",
	"04 // AUSSTRAHLUNGSENDE",
]
const ACT_SUBTITLE: Array[String] = [
	"Der Sender hält dagegen. Nur Rauschen.",
	"Farbbalken. Synchronisation erfasst.",
	"Vollprogramm. Der Kanal trägt.",
	"Abschaltung. Der Kreis bleibt.",
]

# Per-act phosphor palette: [sky tint, screen tint, key light tint]
const ACT_TINTS: Array[Color] = [
	Color(0.16, 0.62, 0.48),   # sickly green carrier
	Color(0.22, 0.78, 1.00),   # cyan sync
	Color(1.00, 0.34, 0.68),   # magenta programme
	Color(0.96, 0.97, 1.00),   # white collapse
]

# ---------------------------------------------------------------- runtime state
var demo_time := 0.0
var current_act := 0
var paused := false
var free_cam := false
var hud_visible := true
var timeline: SignalTimeline
var glitch_amount := 0.0
var fade_amount := 0.0
var whiteout_amount := 0.0
var flash_amount := 0.0

# ---------------------------------------------------------------- node handles
var _camera: Camera3D
var _music: AudioStreamPlayer
var _hud: SignalHud
var _rain: RainVeil
var _ripple: RippleField
var _sky_mat: ShaderMaterial
var _phosphor_mat: ShaderMaterial
var _tarmac_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _screen_mesh: MeshInstance3D
var _mast: Node3D
var _drum: Node3D
var _bezel: Node3D
var _ground: MeshInstance3D
var _screen_light: OmniLight3D
var _beacon_light: OmniLight3D
var _beacon_mesh: MeshInstance3D
var _fill_light: DirectionalLight3D
var _mast_light: SpotLight3D
var _flash_energy := 0.0
var _drum_angle := 0.0
var _drum_target := 0.0
var _cam_yaw := 0.0
var _cam_pitch := -0.06
var _cam_pos := Vector3(0.0, 3.2, 17.0)
var _delta := 0.016


func _ready() -> void:
	name = "SignalDirector"
	_load_timeline()
	_build_environment()
	_build_ground()
	_build_hardware()
	_build_screen()
	_build_rain()
	_build_lights()
	_build_camera()
	_build_post()
	_hud = SignalHud.new()
	_hud.name = "SignalHud"
	add_child(_hud)
	_hud.setup(ACT_NAMES, ACT_SUBTITLE, DURATION_SEC)
	_build_music()
	_set_act(0)
	_choreograph(0.0)


func _load_timeline() -> void:
	timeline = SignalTimeline.new()
	if not timeline.load_timeline():
		push_error("SignalDirector: " + timeline.error)
		timeline = SignalTimeline.new()
		timeline.loaded = false
		timeline.duration_sec = DURATION_SEC
		timeline.analysis_fps = 72.0
		timeline.frame_count = 0
		timeline.acts = []
		for i in ACT_COUNT:
			timeline.acts.append({"start_sec": float(i) * ACT_LENGTH_SEC, "name": ACT_NAMES[i]})


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(SKY_SHADER_PATH)
	sky.sky_material = _sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.06, 0.09, 0.14)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 3.2
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.75
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10
	env.fog_enabled = true
	env.fog_light_color = Color(0.035, 0.055, 0.085)
	env.fog_density = 0.012
	env.fog_aerial_perspective = 0.6
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _build_ground() -> void:
	_ripple = RippleField.new()
	_ripple.name = "RippleField"
	var has_compute := _ripple.setup()
	add_child(_ripple)

	_ground = MeshInstance3D.new()
	_ground.name = "WetTarmac"
	var plane := PlaneMesh.new()
	plane.size = Vector2(96.0, 96.0)
	plane.subdivide_width = 192
	plane.subdivide_depth = 192
	_ground.mesh = plane
	_tarmac_mat = ShaderMaterial.new()
	_tarmac_mat.shader = load(TARMAC_SHADER_PATH)
	if has_compute and _ripple.get_texture() != null:
		_tarmac_mat.set_shader_parameter("u_has_field", 1.0)
		_tarmac_mat.set_shader_parameter("u_field", _ripple.get_texture())
	else:
		_tarmac_mat.set_shader_parameter("u_has_field", 0.0)
	_ground.material_override = _tarmac_mat
	_ground.position = Vector3(0.0, -0.35, 0.0)
	add_child(_ground)


func _build_hardware() -> void:
	_mast = _instantiate_glb(MAST_MESH_PATH, "TransmissionMast")
	_mast.name = "TransmissionMast"
	_mast.position = Vector3(0.0, -0.35, -6.5)
	add_child(_mast)

	_drum = _instantiate_glb(DRUM_MESH_PATH, "ChannelDrum")
	_drum.name = "ChannelDrum"
	_drum.position = Vector3(4.35, -0.35, -0.55)
	_drum.scale = Vector3.ONE * 0.52
	add_child(_drum)

	_bezel = _instantiate_glb(BEZEL_MESH_PATH, "CRTHousing")
	_bezel.name = "CRTHousing"
	_bezel.position = Vector3(0.0, 2.55, 1.2)
	_bezel.scale = Vector3.ONE * BEZEL_SCALE
	# build_meshes.py bakes the Blender->Godot axis correction into the geometry,
	# so the aperture already faces +Z here and nothing may be rotated at runtime
	add_child(_bezel)


func _instantiate_glb(path: String, label: String) -> Node3D:
	var res: Resource = load(path)
	if res == null:
		push_error("SignalDirector: cannot load mesh " + path)
		return Node3D.new()
	var packed := res as PackedScene
	if packed == null:
		push_error("SignalDirector: " + path + " is not a PackedScene")
		return Node3D.new()
	var node := packed.instantiate() as Node3D
	if node == null:
		push_error("SignalDirector: " + path + " root is not a Node3D")
		return Node3D.new()
	node.name = label
	return node


func _build_screen() -> void:
	_screen_mesh = MeshInstance3D.new()
	_screen_mesh.name = "CRT_Phosphor"
	# half extents sit just inside the bezel aperture (1.85 x 1.40 * BEZEL_SCALE)
	# so the chrome lip frames the picture instead of the picture overflowing it
	_screen_mesh.mesh = _build_curved_screen_mesh(
		APERTURE_HALF_W * BEZEL_SCALE - 0.04,
		APERTURE_HALF_H * BEZEL_SCALE - 0.03,
		SCREEN_BULGE, 40, 30)
	_phosphor_mat = ShaderMaterial.new()
	_phosphor_mat.shader = load(PHOSPHOR_SHADER_PATH)
	_screen_mesh.material_override = _phosphor_mat
	# a hair in front of the bezel face so the lip never z-fights with it
	_screen_mesh.position = Vector3(0.0, 2.55, 1.2 + 0.02)
	add_child(_screen_mesh)


func _build_curved_screen_mesh(half_w: float, half_h: float, bulge: float,
		cols: int, rows: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in range(rows + 1):
		var v := float(y) / float(rows)
		for x in range(cols + 1):
			var u := float(x) / float(cols)
			var px := (u * 2.0 - 1.0) * half_w
			var py := (v * 2.0 - 1.0) * half_h
			# spherical-ish barrel: the face bows out towards the viewer
			var nz := 1.0 - (px / half_w) * (px / half_w)
			var ny := 1.0 - (py / half_h) * (py / half_h)
			var pz := bulge * nz * ny
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(px, py, pz))
	# winding matters: the face has to present its front to the +Z camera, because
	# the phosphor shader renders with cull_back. i1 is one step along +X and i2 one
	# step along +Y, so (i0,i2,i1) is the order Godot treats as front-facing here --
	# verified by rendering both orders and diffing the frames.
	for y in rows:
		for x in cols:
			var i0 := y * (cols + 1) + x
			var i1 := i0 + 1
			var i2 := i0 + cols + 1
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _build_rain() -> void:
	_rain = RainVeil.new()
	_rain.name = "RainVeil"
	add_child(_rain)
	if not _rain.setup():
		push_error("SignalDirector: RainVeil.setup() failed")


func _build_lights() -> void:
	_screen_light = OmniLight3D.new()
	_screen_light.name = "ScreenGlow"
	_screen_light.position = Vector3(0.0, 2.6, 3.4)
	_screen_light.light_energy = 2.4
	_screen_light.omni_range = 14.0
	_screen_light.shadow_enabled = false
	add_child(_screen_light)

	_beacon_light = OmniLight3D.new()
	_beacon_light.name = "MastBeacon"
	_beacon_light.position = Vector3(0.0, 8.9, -6.5)
	_beacon_light.light_energy = 1.6
	_beacon_light.omni_range = 13.0
	_beacon_light.light_color = Color(1.0, 0.22, 0.16)
	add_child(_beacon_light)

	_beacon_mesh = MeshInstance3D.new()
	_beacon_mesh.name = "BeaconBulb"
	var bulb := SphereMesh.new()
	bulb.radius = 0.16
	bulb.height = 0.32
	bulb.radial_segments = 12
	bulb.rings = 6
	_beacon_mesh.mesh = bulb
	_beacon_mesh.position = _beacon_light.position
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.2, 0.14)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.22, 0.16)
	bulb_mat.emission_energy_multiplier = 3.0
	_beacon_mesh.material_override = bulb_mat
	add_child(_beacon_mesh)

	# the mast is 9 m of thin lattice against a dark sky; without its own light it
	# collapses into silhouette, so a tight uplight rakes it from the base
	_mast_light = SpotLight3D.new()
	_mast_light.name = "MastUplight"
	_mast_light.position = Vector3(2.9, -0.2, -3.4)
	_mast_light.spot_angle = 22.0
	_mast_light.shadow_enabled = false
	_mast_light.light_color = Color(0.55, 0.78, 0.92)
	_mast_light.light_energy = 2.2
	add_child(_mast_light)
	_mast_light.look_at(Vector3(0.0, 7.4, -6.5), Vector3.UP)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "MoonFill"
	_fill_light.rotation_degrees = Vector3(-38.0, 34.0, 0.0)
	_fill_light.light_color = Color(0.62, 0.74, 0.95)
	_fill_light.light_energy = 0.42
	_fill_light.shadow_enabled = true
	_fill_light.directional_shadow_max_distance = 60.0
	add_child(_fill_light)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 62.0
	_camera.near = 0.05
	_camera.far = 260.0
	_camera.position = _cam_pos
	add_child(_camera)
	_camera.make_current()


func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostProcessLayer"
	layer.layer = 20
	add_child(layer)

	var rect := ColorRect.new()
	rect.name = "PostProcessRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load(POST_SHADER_PATH)
	rect.material = _post_mat
	layer.add_child(rect)


func _build_music() -> void:
	_music = AudioStreamPlayer.new()
	_music.name = "MusicPlayer"
	_music.bus = "Master"
	var stream: AudioStream = load(AUDIO_PATH)
	if stream == null:
		push_error("SignalDirector: cannot load audio at " + AUDIO_PATH)
	else:
		_music.stream = stream
	_music.volume_db = -1.5
	add_child(_music)
	_music.finished.connect(func() -> void:
		if demo_time < DURATION_SEC - 0.5:
			_music.play()
	)
	if _music.stream != null:
		_music.play()


# ------------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				toggle_pause()
			KEY_C:
				toggle_free_cam()
			KEY_H:
				toggle_hud()
			KEY_R:
				restart_demo()
			KEY_1:
				jump_to_act(0)
			KEY_2:
				jump_to_act(1)
			KEY_3:
				jump_to_act(2)
			KEY_4:
				jump_to_act(3)
	elif event is InputEventMouseMotion and free_cam:
		_cam_yaw -= event.relative.x * 0.0026
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.0022, -0.85, 0.65)


func _process(delta: float) -> void:
	_delta = delta
	_track_keys(delta)
	if paused:
		return
	demo_time = minf(DURATION_SEC, demo_time + delta)
	advance_to(demo_time)
	if demo_time >= DURATION_SEC and _music != null and _music.playing:
		_music.stop()


func _track_keys(delta: float) -> void:
	if not free_cam:
		return
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_Q):
		move.y += 1.0
	if Input.is_key_pressed(KEY_E):
		move.y -= 1.0
	if move != Vector3.ZERO:
		_cam_pos += _camera.global_transform.basis * move.normalized() * 9.0 * delta


## Move the whole production to an absolute point on the 72 s clock.
## _process drives it every frame; the headless suite drives it directly so the
## act transitions it asserts on are the real ones, not a test-local copy.
func advance_to(t: float) -> void:
	var act := timeline.act_index_at(t) if (timeline != null and timeline.loaded) else _act_index(t)
	if act != current_act:
		_set_act(act)
	_choreograph(t)


func _act_index(t: float) -> int:
	return clampi(int(t / ACT_LENGTH_SEC), 0, ACT_COUNT - 1)


# ------------------------------------------------------------------ public API
func toggle_pause() -> void:
	paused = not paused
	if _music != null:
		_music.stream_paused = paused
	if _hud != null:
		_hud.set_paused(paused)


func toggle_free_cam() -> void:
	free_cam = not free_cam
	if _hud != null:
		_hud.set_free_cam(free_cam)


func toggle_hud() -> void:
	hud_visible = not hud_visible
	if _hud != null:
		_hud.set_visible_layer(hud_visible)


func restart_demo() -> void:
	demo_time = 0.0
	_flash_energy = 0.0
	_drum_angle = 0.0
	_cam_yaw = 0.0
	_cam_pitch = -0.06
	_cam_pos = Vector3(0.0, 3.2, 17.0)
	_set_act(0)
	if _music != null and _music.stream != null:
		_music.stop()
		_music.play()
		_music.stream_paused = paused
	_choreograph(0.0)


func jump_to_act(index: int) -> void:
	if index < 0 or index >= ACT_COUNT:
		push_error("SignalDirector: act index out of range %d" % index)
		return
	current_act = index
	demo_time = float(index) * ACT_LENGTH_SEC + 0.001
	_flash_energy = 0.0
	if _music != null and _music.stream != null:
		_music.seek(demo_time)
		_music.stream_paused = paused
	_set_act(index)
	_choreograph(demo_time)


func set_act_direct(index: int) -> void:
	jump_to_act(index)


func sample_now() -> Dictionary:
	if timeline != null and timeline.loaded:
		return timeline.sample(demo_time)
	# analytic fallback so the demo still runs if timeline.json is absent
	var k := 0.5 + 0.5 * sin(demo_time * 6.28318 * 2.0)
	return {
		"rms": 0.35 + 0.25 * k,
		"kick": k * k,
		"snare": maxf(0.0, sin(demo_time * 3.1) * 0.5),
		"hat": fposmod(demo_time * 4.0, 1.0),
		"onset": k * 0.4,
		"centroid": 0.3 + 0.2 * sin(demo_time * 0.7),
		"time": demo_time,
		"act_idx": _act_index(demo_time),
		"act_name": ACT_NAMES[_act_index(demo_time)],
		"act_bpm": 120.0,
	}


func act_progress() -> float:
	return fmod(demo_time, ACT_LENGTH_SEC) / ACT_LENGTH_SEC


# ----------------------------------------------------------------- choreography
func _set_act(index: int) -> void:
	current_act = clampi(index, 0, ACT_COUNT - 1)
	if _hud != null:
		_hud.set_act(current_act, ACT_NAMES[current_act], ACT_SUBTITLE[current_act])
	# the selector drum physically turns to the channel for this act
	_drum_target = float(current_act) * (TAU / 4.0) + TAU / 32.0
	if _rain != null:
		_rain.set_act(float(current_act))


func _choreograph(t: float) -> void:
	var s := sample_now()
	var rms := float(s.get("rms", 0.0))
	var kick := float(s.get("kick", 0.0))
	var snare := float(s.get("snare", 0.0))
	var hat := float(s.get("hat", 0.0))
	var onset := float(s.get("onset", 0.0))
	var centroid := float(s.get("centroid", 0.0))
	var act_f := _smooth_act_position(t)
	var prog := act_progress()

	# ---- glitch / hold / whiteout envelopes, per act -------------------------
	match current_act:
		0:
			glitch_amount = lerpf(0.92, 0.34, prog)
			fade_amount = clampf((t - 0.6) / 1.8, 0.0, 1.0)
		1:
			glitch_amount = lerpf(0.30, 0.02, clampf(prog / 0.45, 0.0, 1.0))
			fade_amount = 1.0
		2:
			glitch_amount = 0.015 + onset * 0.06
			fade_amount = 1.0
		_:
			glitch_amount = lerpf(0.04, 0.98, clampf((prog - 0.25) / 0.62, 0.0, 1.0))
			fade_amount = clampf((t - 0.6) / 1.8, 0.0, 1.0)
	whiteout_amount = 0.0
	if current_act == 3:
		whiteout_amount = clampf((prog - 0.62) / 0.26, 0.0, 1.0)
		fade_amount *= 1.0 - clampf((prog - 0.90) / 0.10, 0.0, 1.0)
	var whiteout := whiteout_amount

	# ---- lightning: detected onset peaks fire a real flash ------------------
	if timeline != null and timeline.loaded and timeline.is_peak_frame(t):
		_flash_energy = minf(1.6, _flash_energy + 0.55 + onset * 1.1)
	_flash_energy = maxf(0.0, _flash_energy - _delta * 3.4)
	var flash := clampf(_flash_energy, 0.0, 1.0)
	flash_amount = flash

	# ---- sky -----------------------------------------------------------------
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_time", t)
		_sky_mat.set_shader_parameter("u_rms", rms)
		_sky_mat.set_shader_parameter("u_kick", kick)
		_sky_mat.set_shader_parameter("u_flash", flash)
		_sky_mat.set_shader_parameter("u_act", act_f)

	# ---- phosphor screen ------------------------------------------------------
	if _phosphor_mat != null:
		_phosphor_mat.set_shader_parameter("u_time", t)
		_phosphor_mat.set_shader_parameter("u_act", act_f)
		_phosphor_mat.set_shader_parameter("u_rms", rms)
		_phosphor_mat.set_shader_parameter("u_kick", kick)
		_phosphor_mat.set_shader_parameter("u_snare", snare)
		_phosphor_mat.set_shader_parameter("u_hat", hat)
		_phosphor_mat.set_shader_parameter("u_onset", onset)
		_phosphor_mat.set_shader_parameter("u_centroid", centroid)
		_phosphor_mat.set_shader_parameter("u_glitch", glitch_amount)
		_phosphor_mat.set_shader_parameter("u_hold", glitch_amount * (1.0 - act_f / 3.0 * 0.6))
		_phosphor_mat.set_shader_parameter("u_whiteout", whiteout)
		_phosphor_mat.set_shader_parameter("u_fade", fade_amount)

	# ---- tarmac field --------------------------------------------------------
	if _tarmac_mat != null:
		_tarmac_mat.set_shader_parameter("u_time", t)
		_tarmac_mat.set_shader_parameter("u_rms", rms)
		_tarmac_mat.set_shader_parameter("u_kick", kick)
		_tarmac_mat.set_shader_parameter("u_snare", snare)
		_tarmac_mat.set_shader_parameter("u_act", act_f)
		_tarmac_mat.set_shader_parameter("u_glitch", glitch_amount)
	if _ripple != null and _ripple.is_active():
		_ripple.dispatch(t, kick, snare, rms, onset, act_f, glitch_amount)

	# ---- rain ----------------------------------------------------------------
	if _rain != null:
		_rain.tick(t, lerpf(-0.25, 0.55, centroid) + glitch_amount * 0.4, rms, kick)

	# ---- lights --------------------------------------------------------------
	var tint: Color = ACT_TINTS[current_act]
	if _screen_light != null:
		_screen_light.light_color = tint
		_screen_light.light_energy = 0.6 + rms * 3.4 + kick * 2.2 + whiteout * 6.0
		_screen_light.omni_range = 10.0 + rms * 12.0
	if _beacon_light != null and _beacon_mesh != null:
		# 1.1 Hz is the classic aircraft-warning-flash cadence
		var blink := pow(0.5 + 0.5 * sin(t * 6.9115), 6.0)
		_beacon_light.light_energy = (0.25 + blink * 4.4) * (1.0 - whiteout)
		if _beacon_mesh.material_override is StandardMaterial3D:
			var bulb: StandardMaterial3D = _beacon_mesh.material_override
			bulb.emission_energy_multiplier = (0.5 + blink * 7.0) * (1.0 - whiteout)
	if _fill_light != null:
		_fill_light.light_energy = 0.34 + flash * 1.6 + rms * 0.20
	if _mast_light != null:
		# the uplight breathes with the programme and dies with the carrier
		_mast_light.light_energy = (0.9 + rms * 3.2 + kick * 1.6) * (1.0 - whiteout * 0.9)
		_mast_light.spot_angle = 20.0 + flash * 8.0

	# ---- drum: physical channel selector, detents on the beat ---------------
	if _drum != null:
		_drum_angle = lerp_angle(_drum_angle, _drum_target, _delta * 4.5)
		var jitter := onset * 0.06 + glitch_amount * 0.05
		_drum.rotation.y = _drum_angle + jitter * sin(t * 41.0)
		_drum.position.y = -0.35 + kick * 0.03

	# ---- camera --------------------------------------------------------------
	_update_camera(t, act_f, rms, kick, flash, prog)

	# ---- post ----------------------------------------------------------------
	if _post_mat != null:
		_post_mat.set_shader_parameter("u_time", t)
		_post_mat.set_shader_parameter("u_rms", rms)
		_post_mat.set_shader_parameter("u_kick", kick)
		_post_mat.set_shader_parameter("u_snare", snare)
		_post_mat.set_shader_parameter("u_onset", onset)
		_post_mat.set_shader_parameter("u_centroid", centroid)
		_post_mat.set_shader_parameter("u_glitch", glitch_amount)
		_post_mat.set_shader_parameter("u_flash", flash)
		_post_mat.set_shader_parameter("u_fade", fade_amount)
		_post_mat.set_shader_parameter("u_scanroll", t * 2.2)

	if _hud != null:
		_hud.tick(t, rms, kick, snare, onset, glitch_amount, whiteout,
			float(s.get("act_bpm", 0.0)), fade_amount)


func _smooth_act_position(t: float) -> float:
	# continuous 0..3 so shaders can crossfade between acts
	var raw := t / ACT_LENGTH_SEC
	var idx := clampi(int(raw), 0, ACT_COUNT - 1)
	var next_idx := mini(idx + 1, ACT_COUNT - 1)
	var within := raw - float(idx)
	# hold the act look for most of its length, then crossfade over ~2.2 s
	var fade_start := 1.0 - 2.2 / ACT_LENGTH_SEC
	if within <= fade_start or idx == next_idx:
		return float(idx)
	return lerpf(float(idx), float(next_idx), (within - fade_start) / (1.0 - fade_start))


func _update_camera(t: float, act_f: float, rms: float, kick: float,
		flash: float, prog: float) -> void:
	if free_cam:
		_camera.position = _cam_pos
		_camera.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
		_camera.fov = 62.0
		return

	var target := Vector3(0.0, 2.6, 0.0)
	var pos := Vector3.ZERO
	match current_act:
		0:
			# the mast is the subject here: frame it from the base upwards so the
			# whole 9 m lattice is visible against the sky. The tube stays a dark
			# foreground silhouette because nothing is broadcasting yet.
			var drift := sin(t * 0.20) * 0.9
			pos = Vector3(-5.4 + drift, 0.55 + prog * 1.15, 6.9 - prog * 0.8)
			target = Vector3(0.0, 5.15, -6.5)
		1:
			# push in on the tube face as the bars lock, but stop well outside the
			# bezel: crossing it would put the camera inside the funnel and show the
			# neck from behind instead of the picture
			var ease := clampf(prog / 0.60, 0.0, 1.0)
			pos = Vector3(lerpf(-4.6, 0.35, ease), lerpf(2.55, 2.62, ease), lerpf(10.5, 6.9, ease))
			target = Vector3(0.0, 2.55, 1.3)
		2:
			# swing across the site, but never further than ~37 deg off the tube axis:
			# past that the camera looks at the funnel and yoke instead of the picture,
			# and act 3 is precisely the act that has to show the programme
			var ang := 0.30 + 0.34 * sin(t * 0.20)
			var radius := 12.5 - rms * 1.2
			pos = Vector3(sin(ang) * radius, 3.4 + sin(t * 0.45) * 1.1, cos(ang) * radius - 1.0)
			target = Vector3(0.0, 4.1, -4.0)
		_:
			# pull back and up as the carrier dies, ending on the dark site
			var ease := clampf((prog - 0.15) / 0.75, 0.0, 1.0)
			pos = Vector3(lerpf(2.6, 0.0, ease), lerpf(2.7, 8.0, ease), lerpf(6.5, 21.0, ease))
			target = Vector3(0.0, lerpf(2.55, 4.2, ease), -2.0)

	_camera.position = pos
	_camera.look_at(target, Vector3.UP)
	# kick and lightning breathe the focal length
	_camera.fov = 54.0 + rms * 4.0 + kick * 2.6 + flash * 1.8
	if glitch_amount > 0.5:
		_camera.rotation.y += sin(t * 27.0) * (glitch_amount - 0.5) * 0.02


func _exit_tree() -> void:
	if _ripple != null:
		_ripple.release()
	if _music != null and _music.playing:
		_music.stop()
