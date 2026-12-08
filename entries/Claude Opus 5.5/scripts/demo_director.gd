extends Node3D

## ORBITAL CANTICLE -- demo director.
## Every visual parameter is a pure function of demo time t and the score-exact
## timeline (see compute_state / camera_pose). Seeking, act jumps and pausing are
## therefore trivial and the headless test can evaluate any moment of the demo.

const BASE := "res://entries/Claude Opus 5.5/"
const TimelineScript := preload("res://entries/Claude Opus 5.5/scripts/timeline.gd")
const SwarmScript := preload("res://entries/Claude Opus 5.5/scripts/photon_swarm.gd")
const LatticeScript := preload("res://entries/Claude Opus 5.5/scripts/resonant_lattice.gd")
const KnotScript := preload("res://entries/Claude Opus 5.5/scripts/canticle_knot.gd")
const BulbScript := preload("res://entries/Claude Opus 5.5/scripts/supernova_bulb.gd")
const HudScript := preload("res://entries/Claude Opus 5.5/scripts/hud.gd")
const SKY_SHADER := preload("res://entries/Claude Opus 5.5/shaders/nebula_sky.gdshader")
const POST_SHADER := preload("res://entries/Claude Opus 5.5/shaders/post_canticle.gdshader")

const MUSIC_PATH := BASE + "assets/audio/canticle.mp3"
const TIMELINE_PATH := BASE + "assets/audio/timeline.json"
const DURATION := 72.0
const ACT_STARTS: Array[float] = [0.0, 16.0, 32.0, 48.0, 64.0]
const ACT_NAMES: Array[String] = ["I · IGNITION", "II · LATTICE", "III · CANTICLE", "IV · SUPERNOVA", "CODA"]
const ACT_SUBTITLES: Array[String] = [
	"6000 photons condense into a star",
	"2304 columns resonate with every kick",
	"a (3,5) torus knot sings the lead",
	"sphere-traced mandelbulb · power follows the bass",
	"",
]
const SKY_TINTS := [
	[Color(0.04, 0.02, 0.10), Color(0.02, 0.10, 0.22), Color(0.9, 0.3, 0.5)],
	[Color(0.0, 0.015, 0.04), Color(0.0, 0.12, 0.22), Color(0.2, 0.6, 1.0)],
	[Color(0.06, 0.01, 0.08), Color(0.16, 0.04, 0.24), Color(1.0, 0.6, 0.3)],
	[Color(0.07, 0.015, 0.02), Color(0.22, 0.07, 0.05), Color(1.0, 0.4, 0.2)],
	[Color(0.03, 0.02, 0.08), Color(0.03, 0.08, 0.18), Color(0.8, 0.5, 0.9)],
]

var timeline: RefCounted
var demo_time := 0.0
var paused := false
var free_cam := false
var hud_visible := true
var audio_sync := true
var last_state: Dictionary = {}

var camera: Camera3D
var music: AudioStreamPlayer
var env: Environment
var sky_mat: ShaderMaterial
var post_mat: ShaderMaterial
var swarm: MultiMeshInstance3D
var lattice: MultiMeshInstance3D
var knot: Node3D
var bulb: MeshInstance3D
var hud: CanvasLayer
var sun: DirectionalLight3D

var _fc_yaw := 0.0
var _fc_pitch := 0.0
var _fc_look := false


func _ready() -> void:
	timeline = TimelineScript.new()
	timeline.call("load_file", TIMELINE_PATH)
	# headless runs (tests, CI) have no audio device: keep the clock internal and
	# do not spawn audio playbacks at all
	audio_sync = DisplayServer.get_name() != "headless"
	_build_world()
	seek(_parse_user_args())


## Optional dev flags after "--":  --start=<sec>  --shot=<png path> (saves a frame, then quits)
var _shot_path := ""
var _shot_frames := 0


func _parse_user_args() -> float:
	var start := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="):
			start = arg.trim_prefix("--start=").to_float()
		elif arg.begins_with("--shot="):
			_shot_path = arg.trim_prefix("--shot=")
			paused = true
	return start


func _take_shot_if_requested() -> void:
	if _shot_path == "":
		return
	_shot_frames += 1
	if _shot_frames == 20:
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png(_shot_path)
		music.stop()
	elif _shot_frames == 40:  # give the audio thread time to release its playback
		get_tree().quit(0)


# ------------------------------------------------------------------ construction
func _build_world() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.14, 0.22)
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for lvl in range(7):
		env.set_glow_level(lvl, [0.0, 1.0, 1.0, 0.8, 0.6, 0.4, 0.0][lvl])
	env.fog_enabled = true
	env.fog_density = 0.0
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.05, 0.25, 0.45)
	var we := WorldEnvironment.new()
	we.name = "WorldEnv"
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 0.6
	sun.light_color = Color(0.8, 0.85, 1.0)
	sun.shadow_enabled = false
	add_child(sun)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 68.0
	camera.near = 0.05
	camera.far = 600.0
	camera.current = true
	add_child(camera)

	swarm = SwarmScript.new()
	swarm.name = "PhotonSwarm"
	add_child(swarm)
	lattice = LatticeScript.new()
	lattice.name = "ResonantLattice"
	add_child(lattice)
	knot = KnotScript.new()
	knot.name = "CanticleKnot"
	add_child(knot)
	bulb = BulbScript.new()
	bulb.name = "SupernovaBulb"
	add_child(bulb)

	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.stream = load(MUSIC_PATH)
	music.volume_db = -1.0
	add_child(music)

	var post_layer := CanvasLayer.new()
	post_layer.name = "PostFX"
	post_layer.layer = 10
	var rect := ColorRect.new()
	rect.name = "PostRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = POST_SHADER
	rect.material = post_mat
	post_layer.add_child(rect)
	add_child(post_layer)

	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)


# ------------------------------------------------------------------ time control
func seek(t: float) -> void:
	demo_time = clampf(t, 0.0, DURATION - 0.001)
	if music and music.stream and audio_sync:
		music.play(demo_time)
		music.stream_paused = paused
	apply_time(demo_time)


func jump_to_act(i: int) -> void:
	seek(ACT_STARTS[clampi(i, 0, ACT_STARTS.size() - 1)] + 0.001)


func set_paused(p: bool) -> void:
	paused = p
	if music:
		music.stream_paused = p


func act_index_at(t: float) -> int:
	var idx := 0
	for i in range(ACT_STARTS.size()):
		if t >= ACT_STARTS[i]:
			idx = i
	return idx


func get_act_index() -> int:
	return act_index_at(demo_time)


func _process(delta: float) -> void:
	if not paused:
		demo_time += delta
		if audio_sync and music.playing:
			var pos := music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			if pos > 0.05 and absf(pos - demo_time) > 0.06:
				demo_time = pos
		if demo_time >= DURATION:
			seek(0.0)
			return
	apply_time(demo_time)
	if free_cam:
		_update_free_cam(delta)
	_take_shot_if_requested()


# ------------------------------------------------------------------ choreography
static func _ss(e0: float, e1: float, x: float) -> float:
	return smoothstep(e0, e1, x)


func compute_state(t: float) -> Dictionary:
	var s := {}
	var act := act_index_at(t)
	s["act"] = act
	s["local_t"] = t - ACT_STARTS[act]

	# photon swarm (act I + coda)
	var morph := 0.0
	var burst := 0.0
	var collapse := 0.0
	var sfade := 0.0
	if t < 16.0:
		morph = _ss(3.0, 15.0, t)
		sfade = 1.0
	elif t < 18.0:
		morph = 1.0
		burst = 1.0 - pow(1.0 - (t - 16.0) / 2.0, 3.0)
		sfade = 1.0 - (t - 16.0) / 2.0
	elif t >= 64.0:
		morph = 1.0
		sfade = _ss(64.0, 65.0, t)
		burst = 1.6 * pow(1.0 - _ss(64.0, 65.6, t), 2.0)
		if t < 70.0:
			collapse = _ss(66.5, 70.0, t)
		else:
			collapse = 1.0 - _ss(70.0, 70.6, t)
			burst = 2.5 * _ss(70.0, 72.0, t)
	s["swarm_morph"] = morph
	s["swarm_burst"] = burst
	s["swarm_collapse"] = collapse
	s["swarm_fade"] = sfade

	s["lattice_rise"] = _ss(16.0, 19.0, t) if (t >= 16.0 and t < 32.0) else 0.0
	s["knot_reveal"] = clampf((t - 32.0) / 6.0, 0.0001, 1.0) if (t >= 32.0 and t < 48.0) else 0.0
	s["knot_burst"] = _ss(46.5, 48.0, t) if (t >= 32.0 and t < 48.0) else 0.0

	var bsize := 0.0
	if t >= 48.0 and t < 66.5:
		var g := _ss(48.0, 50.5, t)
		bsize = (0.15 + 0.85 * g) * (1.0 - _ss(64.5, 66.5, t))
	s["bulb_size"] = bsize
	s["bulb_power"] = 8.0 + 2.2 * sin(maxf(t - 48.0, 0.0) * 0.35) - 1.5 * _ss(56.0, 60.0, t) * sin((t - 56.0) * 0.8)
	s["bulb_hue"] = (t - 48.0) * 0.015 + (0.35 if t >= 56.0 else 0.0)
	s["bulb_dissolve"] = _ss(64.0, 66.5, t)

	var flash := 0.0
	for b in [16.0, 32.0, 48.0, 64.0]:
		if t >= b:
			flash = maxf(flash, 0.85 * exp(-(t - b) * 5.0))
	if t >= 70.0:
		flash = maxf(flash, exp(-(t - 70.0) * 2.5))
	s["flash"] = flash
	var warp := 0.0
	for b in [16.0, 32.0, 48.0, 64.0]:
		if t < b and t > b - 2.0:
			warp = maxf(warp, _ss(b - 2.0, b, t))
	s["warp"] = warp
	s["fade"] = _ss(0.0, 2.0, t) * (1.0 - _ss(70.8, 72.0, t))

	var lt: float = s["local_t"]
	s["title_alpha"] = _ss(0.15, 0.6, lt) * (1.0 - _ss(2.8, 3.6, lt)) if act < 4 else _ss(64.6, 65.4, t) * (1.0 - _ss(70.0, 71.0, t))
	s["credits_alpha"] = _ss(66.0, 67.0, t) * (1.0 - _ss(71.0, 72.0, t))
	return s


func camera_pose(t: float, kick: float) -> Array:
	var act := act_index_at(t)
	var lt := t - ACT_STARTS[act]
	var pos := Vector3.ZERO
	var target := Vector3.ZERO
	match act:
		0:
			var ang := 0.6 + lt * 0.16
			var r := lerpf(36.0, 13.0, _ss(0.0, 16.0, lt))
			pos = Vector3(cos(ang) * r, lerpf(10.0, 2.0, _ss(0.0, 16.0, lt)), sin(ang) * r)
		1:
			if lt < 8.0:
				pos = Vector3(sin(lt * 0.35) * 6.0, 8.5 + sin(lt * 0.5) * 0.8, 30.0 - lt * 4.0)
				target = pos + Vector3(sin(lt * 0.3) * 3.0, -4.5, -12.0)
			else:
				var a2 := 0.4 + (lt - 8.0) * 0.22
				pos = Vector3(cos(a2) * 25.0, 21.0 - (lt - 8.0) * 0.9, sin(a2) * 25.0)
		2:
			if lt < 8.0:
				var a3 := lt * 0.3
				var r3 := lerpf(19.0, 12.0, lt / 8.0)
				pos = Vector3(cos(a3) * r3, 3.0 + sin(lt * 0.4) * 4.0, sin(a3) * r3)
			else:
				var s := 0.1 + (lt - 8.0) * 0.032
				pos = KnotScript.knot_point(s) * 1.5 + Vector3(0.0, 1.4, 0.0)
				target = KnotScript.knot_point(s + 0.045)
		3:
			if lt < 8.0:
				var a4 := lt * 0.22
				var r4 := lerpf(17.0, 9.0, lt / 8.0)
				pos = Vector3(cos(a4) * r4, sin(lt * 0.3) * 3.0 + 1.0, sin(a4) * r4)
			else:
				var a5 := 1.0 + (lt - 8.0) * 0.14
				var r5 := 6.6 - (lt - 8.0) * 0.08
				pos = Vector3(cos(a5) * r5, 1.6 + sin(lt * 0.5) * 0.8, sin(a5) * r5)
		_:
			var a6 := lt * 0.12 + 2.0
			var r6 := lerpf(10.0, 30.0, _ss(0.0, 8.0, lt))
			pos = Vector3(cos(a6) * r6, 2.0 + lt * 0.7, sin(a6) * r6)
	pos += Vector3(sin(t * 53.0), sin(t * 41.0), sin(t * 37.0)) * 0.07 * kick
	return [pos, target]


func apply_time(t: float) -> void:
	if timeline == null:
		return
	var a: Dictionary = timeline.call("sample", t)
	var s := compute_state(t)
	a["bulb_power"] = s["bulb_power"]
	last_state = s
	var act: int = s["act"]
	var kick := float(a["kick"])

	var kick_ages: PackedFloat32Array = timeline.call("recent_ages", timeline.get("kicks"), t, 4)
	var note_ages: PackedFloat32Array = timeline.call("recent_ages", timeline.get("note_times"), t, 4)
	var note_pos := PackedFloat32Array()
	var notes_t: PackedFloat32Array = timeline.get("note_times")
	var notes_m: PackedFloat32Array = timeline.get("note_midis")
	var ni: int = timeline.call("last_index", notes_t, t)
	for k in range(4):
		var idx := ni - k
		note_pos.append(fposmod((notes_m[idx] - 60.0) / 29.0 + float(idx) * 0.137, 1.0) if idx >= 0 else 0.0)

	swarm.call("apply", t, a, s["swarm_morph"], s["swarm_burst"], s["swarm_collapse"], s["swarm_fade"])
	lattice.call("apply", t, a, kick_ages, s["lattice_rise"], 1.0)
	knot.call("apply", t, a, s["knot_reveal"], s["knot_burst"], note_ages, note_pos, 1.0)
	bulb.call("apply", t, a, s["bulb_size"], s["bulb_power"], s["bulb_hue"], s["bulb_dissolve"], 1.0)

	# sky + environment
	var tint: Array = SKY_TINTS[act]
	sky_mat.set_shader_parameter("u_time", t)
	sky_mat.set_shader_parameter("u_low", float(a["low"]))
	sky_mat.set_shader_parameter("u_high", float(a["high"]))
	sky_mat.set_shader_parameter("u_flash", float(s["flash"]) * 0.6)
	sky_mat.set_shader_parameter("u_warp", s["warp"])
	sky_mat.set_shader_parameter("u_tint_a", tint[0])
	sky_mat.set_shader_parameter("u_tint_b", tint[1])
	sky_mat.set_shader_parameter("u_tint_c", tint[2])
	sky_mat.set_shader_parameter("u_nebula_gain", [0.7, 0.55, 0.9, 1.0, 0.85][act])
	env.glow_intensity = ([0.8, 0.75, 0.5, 0.6, 0.8][act] as float) * (1.0 + kick * 0.6 + float(a["impact"]) * 0.6)
	env.fog_density = 0.016 if act == 1 else 0.0
	env.fog_light_color = tint[1]
	sun.light_energy = 0.9 if act == 1 else 0.35

	# post
	post_mat.set_shader_parameter("u_time", t)
	post_mat.set_shader_parameter("u_aberration", float(a["snare"]) * 0.8 + float(s["flash"]) * 1.5 + kick * 0.2)
	post_mat.set_shader_parameter("u_flash", s["flash"])
	post_mat.set_shader_parameter("u_fade", s["fade"])
	post_mat.set_shader_parameter("u_scan", 0.6 if act == 1 else 0.15)

	if not free_cam:
		var pose := camera_pose(t, kick)
		var p: Vector3 = pose[0]
		var tg: Vector3 = pose[1]
		if p.distance_to(tg) > 0.01:
			camera.look_at_from_position(p, tg, Vector3.UP)
		camera.fov = 68.0 + kick * 1.6 + float(s["flash"]) * 6.0

	hud.call("update_hud", t, DURATION, ACT_NAMES[act], a, paused, free_cam,
			"ORBITAL CANTICLE" if act == 4 else ACT_NAMES[act],
			"a 72-second audio-visual canticle by Claude Opus 5.5" if act == 4 else ACT_SUBTITLES[act],
			s["title_alpha"], s["credits_alpha"])


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				jump_to_act(int(key - KEY_1))
			KEY_SPACE:
				set_paused(not paused)
			KEY_C:
				toggle_free_cam()
			KEY_H:
				toggle_hud()
			KEY_LEFT:
				seek(demo_time - 4.0)
			KEY_RIGHT:
				seek(demo_time + 4.0)
			KEY_R:
				seek(0.0)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_fc_look = (event as InputEventMouseButton).pressed and free_cam
	elif event is InputEventMouseMotion and free_cam and _fc_look:
		var rel := (event as InputEventMouseMotion).relative
		_fc_yaw -= rel.x * 0.004
		_fc_pitch = clampf(_fc_pitch - rel.y * 0.004, -1.5, 1.5)


func toggle_free_cam() -> void:
	free_cam = not free_cam
	if free_cam:
		var e := camera.global_transform.basis.get_euler()
		_fc_pitch = e.x
		_fc_yaw = e.y


func toggle_hud() -> void:
	hud_visible = not hud_visible
	hud.call("set_hud_visible", hud_visible)


func _update_free_cam(delta: float) -> void:
	camera.rotation = Vector3(_fc_pitch, _fc_yaw, 0.0)
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		dir.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		dir.z += 1.0
	if Input.is_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_E):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_Q):
		dir.y -= 1.0
	var spd := 24.0 if Input.is_key_pressed(KEY_SHIFT) else 8.0
	camera.global_position += camera.global_transform.basis * dir * spd * delta


func _exit_tree() -> void:
	if music:
		music.stop()
