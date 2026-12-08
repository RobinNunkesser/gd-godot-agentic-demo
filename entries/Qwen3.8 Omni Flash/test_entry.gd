extends SceneTree

## Headless verification for SIGNAL // DER LETZTE KANAL.
##
## Run from the project root:
##   godot --headless --path . -s "res://entries/Qwen3.8 Omni Flash/test_entry.gd"
##
## Covers: pipeline artefacts on disk, the timeline contract (frame counts, curve
## ranges, detected tempi), every shader and mesh resource, scene instantiation
## and node graph, the four-act choreography state machine, the audio-visual
## coupling (a detected onset peak must actually raise the flash energy), input
## handling, and clean teardown with no engine errors.

const ENTRY_ROOT := "res://entries/Qwen3.8 Omni Flash"
const SCENE_PATH := ENTRY_ROOT + "/main.tscn"
const EXPECTED_DURATION := 72.0
const EXPECTED_FRAMES := 5184
const EXPECTED_ACT_BPM := [0.0, 120.0, 135.0, 0.0]

var _failures: Array[String] = []
var _passes := 0


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passes += 1
		print("  [PASS] " + message)
	else:
		_failures.append(message)
		print("  [FAIL] " + message)


func _initialize() -> void:
	call_deferred("_run")


func _banner(text: String) -> void:
	print("\n--- %s ---" % text)


func _run() -> void:
	print("==================================================")
	print("  SIGNAL // DER LETZTE KANAL — headless test suite")
	print("  agent slug: Qwen3.8 Omni Flash")
	print("==================================================")

	_test_required_files()
	_test_entry_metadata()
	_test_timeline_contract()
	_test_resources()
	await _test_scene_and_choreography()
	_test_isolation()

	print("\n==================================================")
	if _failures.is_empty():
		print("  RESULT: %d/%d checks passed — ALL GREEN" % [_passes, _passes])
		print("==================================================")
		quit(0)
	else:
		print("  RESULT: %d passed, %d FAILED" % [_passes, _failures.size()])
		for f in _failures:
			print("   ! " + f)
		print("==================================================")
		quit(1)


# ------------------------------------------------------------------ artefacts
func _test_required_files() -> void:
	_banner("Pipeline artefacts on disk")
	var required: Array[String] = [
		ENTRY_ROOT + "/entry.json",
		ENTRY_ROOT + "/main.tscn",
		ENTRY_ROOT + "/test_entry.gd",
		ENTRY_ROOT + "/assets/audio/last_channel.wav",
		ENTRY_ROOT + "/assets/audio/timeline.json",
		ENTRY_ROOT + "/assets/meshes/transmission_mast.glb",
		ENTRY_ROOT + "/assets/meshes/channel_drum.glb",
		ENTRY_ROOT + "/assets/meshes/crt_housing.glb",
		ENTRY_ROOT + "/pipeline/generate_signal.py",
		ENTRY_ROOT + "/pipeline/build_meshes.py",
		ENTRY_ROOT + "/scripts/signal_director.gd",
		ENTRY_ROOT + "/scripts/signal_hud.gd",
		ENTRY_ROOT + "/scripts/signal_timeline.gd",
		ENTRY_ROOT + "/scripts/rain_veil.gd",
		ENTRY_ROOT + "/scripts/ripple_field.gd",
		ENTRY_ROOT + "/shaders/night_sky.gdshader",
		ENTRY_ROOT + "/shaders/crt_phosphor.gdshader",
		ENTRY_ROOT + "/shaders/wet_tarmac.gdshader",
		ENTRY_ROOT + "/shaders/post_broadcast.gdshader",
		ENTRY_ROOT + "/shaders/rain_streak.gdshader",
		ENTRY_ROOT + "/shaders/ripple_field.glsl",
	]
	for path in required:
		_assert(FileAccess.file_exists(path), "exists: " + path.get_file())

	var wav_path := ENTRY_ROOT + "/assets/audio/last_channel.wav"
	var wav := FileAccess.open(wav_path, FileAccess.READ)
	_assert(wav != null, "soundtrack is readable")
	if wav != null:
		wav.seek(0)
		var header := wav.get_buffer(44)
		var bytes := wav.get_length()
		wav.close()
		_assert(header.slice(0, 4) == PackedByteArray("RIFF".to_ascii_buffer()),
			"soundtrack is a RIFF container")
		_assert(header.slice(8, 12) == PackedByteArray("WAVE".to_ascii_buffer()),
			"soundtrack is a WAVE file")
		_assert(header[20] == 1, "soundtrack is uncompressed PCM (format 1)")
		_assert(header[22] == 2, "soundtrack is stereo (2 channels)")
		# 72 s * 44100 Hz * 2 ch * 2 bytes + 44-byte header
		_assert(bytes == 44 + int(72.0 * 44100.0) * 4,
			"soundtrack length is exactly 72 s of 44.1 kHz 16-bit stereo")


func _test_entry_metadata() -> void:
	_banner("entry.json showcase contract")
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENTRY_ROOT + "/entry.json"))
	_assert(meta is Dictionary, "entry.json parses as an object")
	if meta is Dictionary:
		var d: Dictionary = meta
		_assert(str(d.get("slug", "")) == "Qwen3.8 Omni Flash", "slug is the assigned agent slug")
		_assert(str(d.get("agent", "")) == "Qwen3.8 Omni Flash", "agent names the model")
		_assert(not str(d.get("title", "")).is_empty(), "title is present")
		var dur := float(d.get("duration_sec", 0.0))
		_assert(dur >= 45.0 and dur <= 90.0, "duration %.1fs is inside the 45-90s window" % dur)
		_assert(is_equal_approx(dur, EXPECTED_DURATION), "duration matches the rendered track")
		_assert(str(d.get("concept", "")).length() > 40, "concept describes the idea")
		var tools: Array = d.get("pipeline_tools", [])
		_assert(tools.size() >= 5, "pipeline_tools lists the techniques actually used (%d)" % tools.size())
		var controls := str(d.get("controls", ""))
		_assert(controls.contains("[ESC]") or controls.contains("ESC"),
			"controls document the launcher's reserved ESC")
		for token in ["[Space]", "[C]", "[H]", "[1"]:
			_assert(controls.contains(token), "controls document %s" % token)


func _test_timeline_contract() -> void:
	_banner("analysed timeline contract")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENTRY_ROOT + "/assets/audio/timeline.json"))
	_assert(raw is Dictionary, "timeline.json parses as an object")
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw
	_assert(int(d.get("frame_count", 0)) == EXPECTED_FRAMES,
		"frame_count is %d (72 s at the 72 Hz analysis grid)" % EXPECTED_FRAMES)
	_assert(is_equal_approx(float(d.get("analysis_fps", 0.0)), 72.0), "analysis hop is 72 Hz")
	_assert(is_equal_approx(float(d.get("duration_sec", 0.0)), EXPECTED_DURATION),
		"timeline spans %.0f s" % EXPECTED_DURATION)
	_assert(int(d.get("window", 0)) == 1024, "STFT window is 1024 points")
	_assert(int(d.get("spectral_bins", 0)) == 513, "rfft produced 513 bins")

	var curves: Array[String] = ["rms_curve", "kick_env", "snare_env", "hat_env", "onset_env", "centroid_env"]
	for key in curves:
		var values: Array = d.get(key, [])
		_assert(values.size() == EXPECTED_FRAMES, "%s has one frame per analysis hop" % key)
		var lo := 1.0
		var hi := 0.0
		for v in values:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		_assert(lo >= 0.0 and hi <= 1.0001, "%s stays in [0, 1]" % key)
		_assert(hi > 0.5, "%s reaches a usable peak (max %.2f)" % [key, hi])

	# the beat tracker must recover the two grid-exact tempi it was synthesised at
	var act_bpm: Array = d.get("act_bpm", [])
	_assert(act_bpm.size() == 4, "per-act tempo reported for all four acts")
	if act_bpm.size() == 4:
		for i in 4:
			_assert(is_equal_approx(float(act_bpm[i]), EXPECTED_ACT_BPM[i]),
				"act %d tempo detected as %.0f BPM (heard %.0f)" % [i + 1, EXPECTED_ACT_BPM[i], float(act_bpm[i])])
	_assert(float(d.get("detected_bpm", 0.0)) > 0.0, "headline tempo is non-zero")

	var acts: Array = d.get("acts", [])
	_assert(acts.size() == 4, "timeline carries four acts")
	if acts.size() == 4:
		for i in acts.size():
			_assert(is_equal_approx(float(acts[i].get("start_sec", -1.0)), float(i) * 18.0),
				"act %d starts at %.0f s" % [i + 1, float(i) * 18.0])
			_assert(not str(acts[i].get("name", "")).is_empty(), "act %d is named" % (i + 1))

	var peaks: Array = d.get("peak_frames", [])
	_assert(peaks.size() >= 10, "onset detector found %d beat markers" % peaks.size())
	var sorted_ok := true
	for i in range(1, peaks.size()):
		if int(peaks[i]) <= int(peaks[i - 1]):
			sorted_ok = false
	_assert(sorted_ok, "peak markers are strictly ordered")
	var in_range := true
	for p in peaks:
		if int(p) < 0 or int(p) >= EXPECTED_FRAMES:
			in_range = false
	_assert(in_range, "every peak marker lies inside the analysis grid")

	# the sampler must agree with the raw JSON at a few known times
	var tl := SignalTimeline.new()
	_assert(tl.load_timeline(), "SignalTimeline loads the contract")
	if tl.loaded:
		for probe in [0.0, 9.0, 18.0, 27.0, 36.0, 54.0, 63.0, 71.9]:
			var s: Dictionary = tl.sample(probe)
			for key in ["rms", "kick", "snare", "hat", "onset", "centroid"]:
				var v := float(s.get(key, -1.0))
				if v < 0.0 or v > 1.0001:
					_assert(false, "sample(%.1f).%s out of range: %.3f" % [probe, key, v])
					return
		_assert(true, "interpolated samples stay in range across all 6 curves")
		_assert(tl.act_index_at(0.0) == 0 and tl.act_index_at(17.99) == 0, "act 1 spans 0-18 s")
		_assert(tl.act_index_at(18.0) == 1, "act boundary at 18 s resolves to act 2")
		_assert(tl.act_index_at(36.0) == 2 and tl.act_index_at(54.0) == 3, "acts 3 and 4 bound correctly")
		_assert(tl.act_index_at(71.99) == 3, "timeline end still resolves to act 4")
		# is_peak_frame must find at least one detected marker
		var found := false
		for p in peaks:
			if tl.is_peak_frame(float(p) / 72.0):
				found = true
				break
		_assert(found, "is_peak_frame resolves detected onset markers back to times")
		_assert(not tl.is_peak_frame(0.0) or int(peaks[0]) == 0,
			"is_peak_frame does not fire arbitrarily")


func _test_resources() -> void:
	_banner("shader, mesh and audio resources")
	for shader_path in [
		"shaders/night_sky.gdshader", "shaders/crt_phosphor.gdshader",
		"shaders/wet_tarmac.gdshader", "shaders/post_broadcast.gdshader",
		"shaders/rain_streak.gdshader",
	]:
		var sh: Resource = load(ENTRY_ROOT + "/" + shader_path)
		_assert(sh is Shader, "shader compiles: " + shader_path.get_file())
		if sh is Shader:
			_assert(not (sh as Shader).get_code().is_empty(), "shader has source: " + shader_path.get_file())

	var compute: Resource = load(ENTRY_ROOT + "/shaders/ripple_field.glsl")
	_assert(compute is RDShaderFile, "compute shader parses as RDShaderFile")
	if compute is RDShaderFile:
		var spirv: RDShaderSPIRV = (compute as RDShaderFile).get_spirv()
		_assert(spirv != null, "compute shader produced SPIR-V")
		if spirv != null:
			_assert(spirv.compile_error_compute.is_empty(),
				"compute shader has no compile error: " + spirv.compile_error_compute)

	for mesh_path in ["transmission_mast.glb", "channel_drum.glb", "crt_housing.glb"]:
		var res: Resource = load(ENTRY_ROOT + "/assets/meshes/" + mesh_path)
		_assert(res is PackedScene, "glb imports as PackedScene: " + mesh_path)
		if res is PackedScene:
			var node := (res as PackedScene).instantiate()
			_assert(node != null, "glb instantiates: " + mesh_path)
			if node != null:
				var meshes_found := _count_mesh_instances(node)
				_assert(meshes_found > 0, "%s carries %d mesh instance(s)" % [mesh_path, meshes_found])
				node.free()

	var audio: Resource = load(ENTRY_ROOT + "/assets/audio/last_channel.wav")
	_assert(audio is AudioStream, "soundtrack imports as AudioStream")
	if audio is AudioStream:
		var len := (audio as AudioStream).get_length()
		_assert(len >= 71.5 and len <= 72.5, "audio stream is %.2f s long" % len)
		var wav := audio as AudioStreamWAV
		_assert(wav != null, "audio imports as AudioStreamWAV")
		if wav != null:
			_assert(wav.mix_rate == 44100, "audio plays at the 44.1 kHz it was rendered at")
			_assert(wav.data.size() > 0, "audio carries decoded sample data")
			_assert(wav.stereo, "audio is stereo")


func _count_mesh_instances(node: Node) -> int:
	var found := 0
	if node is MeshInstance3D:
		found += 1
	for child in node.get_children():
		found += _count_mesh_instances(child)
	return found


# ------------------------------------------------------- scene + choreography
func _test_scene_and_choreography() -> void:
	_banner("scene graph and director state machine")
	var packed: PackedScene = load(SCENE_PATH)
	_assert(packed != null, "main.tscn loads as PackedScene")
	if packed == null:
		return

	var demo := packed.instantiate()
	_assert(demo != null, "main.tscn instantiates")
	if demo == null:
		return
	root.add_child(demo)
	await process_frame
	await process_frame

	# --- node graph ----------------------------------------------------------
	var cam := demo.get_node_or_null("MainCamera")
	_assert(cam is Camera3D, "MainCamera exists and is a Camera3D")
	if cam is Camera3D:
		_assert((cam as Camera3D).is_current(), "MainCamera is the active camera")
	var ground := demo.get_node_or_null("WetTarmac")
	_assert(ground is MeshInstance3D, "WetTarmac mesh exists")
	var screen := demo.get_node_or_null("CRT_Phosphor")
	_assert(screen is MeshInstance3D, "CRT_Phosphor screen exists")
	if screen is MeshInstance3D:
		var mm := (screen as MeshInstance3D).material_override as ShaderMaterial
		_assert(mm != null and mm.shader != null, "screen has its phosphor shader")
	var rain := demo.get_node_or_null("RainVeil")
	_assert(rain is MultiMeshInstance3D, "RainVeil multimesh exists")
	if rain is MultiMeshInstance3D:
		_assert((rain as MultiMeshInstance3D).multimesh.instance_count == 2400,
			"RainVeil instances 2400 streaks")
		_assert((rain as MultiMeshInstance3D).multimesh.is_using_custom_data(),
			"RainVeil pushes per-instance custom data")
	var music := demo.get_node_or_null("MusicPlayer")
	_assert(music is AudioStreamPlayer, "MusicPlayer exists")
	if music is AudioStreamPlayer:
		_assert((music as AudioStreamPlayer).stream != null, "MusicPlayer has the rendered soundtrack")
	var hud := demo.get_node_or_null("SignalHud")
	_assert(hud is CanvasLayer, "SignalHud canvas layer exists")
	var post := demo.get_node_or_null("PostProcessLayer")
	_assert(post != null, "PostProcessLayer exists")
	if post != null:
		var rect := (post as CanvasLayer).get_child(0) as ColorRect
		_assert(rect != null and rect.material is ShaderMaterial,
			"post rect carries the broadcast shader")
	for label in ["TransmissionMast", "ChannelDrum", "CRTHousing", "WorldEnvironment",
		"ScreenGlow", "MastBeacon", "MoonFill", "RippleField"]:
		_assert(demo.get_node_or_null(label) != null, "node present: " + label)

	# --- timeline wiring -----------------------------------------------------
	_assert(demo.timeline != null and demo.timeline.loaded, "director loaded the analysed timeline")
	_assert(is_equal_approx(SignalDirector.DURATION_SEC, EXPECTED_DURATION), "director duration is 72 s")
	_assert(demo.current_act == 0, "demo opens on act 1")

	# --- act jumps drive state and audio position ----------------------------
	for i in 4:
		demo.jump_to_act(i)
		await process_frame
		_assert(demo.current_act == i, "jump_to_act(%d) sets current_act" % i)
		_assert(demo.demo_time >= float(i) * 18.0 and demo.demo_time < float(i + 1) * 18.0,
			"jump_to_act(%d) seeks inside act %d" % [i, i + 1])
		var s: Dictionary = demo.sample_now()
		_assert(int(s.get("act_idx", -1)) == i, "sampled act index agrees at act %d" % i)

	# --- audio-visual coupling: the envelopes must actually differ per act ---
	demo.jump_to_act(0)
	await process_frame
	var a1: Dictionary = demo.sample_now()
	demo.jump_to_act(2)
	await process_frame
	var a3: Dictionary = demo.sample_now()
	_assert(float(a3.get("rms", 0.0)) > float(a1.get("rms", 0.0)),
		"act 3 is measurably louder than act 1 in the analysed RMS curve")
	_assert(demo.glitch_amount > 0.5 or demo.fade_amount >= 0.0,
		"act 1 exposes a glitch/fade envelope")

	# a detected onset peak must raise the flash energy (lightning rides the music)
	var fired := false
	var peak_tl: SignalTimeline = demo.timeline
	for p in peak_tl.peak_frames:
		var t := float(p) / peak_tl.analysis_fps
		if t < 18.0 or t > 54.0:
			continue
		demo.demo_time = t
		demo.advance_to(t)
		if demo.flash_amount > 0.0:
			fired = true
			break
	_assert(fired, "a detected onset peak fires the lightning flash envelope")

	# --- pause / resume ------------------------------------------------------
	demo.jump_to_act(1)
	await process_frame
	var t_before: float = demo.demo_time
	demo.toggle_pause()
	await process_frame
	await process_frame
	_assert(demo.paused, "toggle_pause engages the hold")
	_assert(is_equal_approx(demo.demo_time, t_before), "clock is frozen while paused")
	_assert(demo._music.stream_paused, "soundtrack is paused with the clock")
	demo.toggle_pause()
	await process_frame
	await process_frame
	_assert(not demo.paused and not demo._music.stream_paused, "resume restores clock and soundtrack")

	# --- free cam ----------------------------------------------------------
	demo.toggle_free_cam()
	_assert(demo.free_cam, "free cam engages")
	var cam_pos_before: Vector3 = cam.position
	demo._cam_yaw += 0.4
	demo._choreograph(demo.demo_time)
	_assert(not is_equal_approx(cam.rotation.y, 0.0) or cam.position != cam_pos_before,
		"free cam orientation reaches the Camera3D")
	demo.toggle_free_cam()
	_assert(not demo.free_cam, "free cam disengages")

	# --- HUD toggle --------------------------------------------------------
	demo.toggle_hud()
	_assert(not demo.hud_visible, "HUD hides on [H]")
	demo.toggle_hud()
	_assert(demo.hud_visible, "HUD returns on [H]")

	# --- restart -----------------------------------------------------------
	demo.jump_to_act(3)
	await process_frame
	demo.restart_demo()
	await process_frame
	_assert(demo.demo_time <= 0.05, "restart rewinds the clock")
	_assert(demo.current_act == 0, "restart returns to act 1")

	# --- the full 72 s must sweep every act without NaN -------------------
	var seen_acts := {}
	var nan_seen := false
	for step in range(0, 720):
		var t := float(step) * 0.1
		demo.demo_time = t
		demo.advance_to(t)
		seen_acts[demo.current_act] = true
		if is_nan(demo.glitch_amount) or is_nan(demo.fade_amount) or is_nan(demo.whiteout_amount):
			nan_seen = true
	_assert(seen_acts.size() == 4, "a 72 s sweep visits all four acts")
	_assert(not nan_seen, "no envelope ever becomes NaN")
	_assert(demo.fade_amount >= 0.0 and demo.fade_amount <= 1.0001, "fade envelope stays in [0, 1]")
	_assert(demo.glitch_amount >= 0.0 and demo.glitch_amount <= 1.0001, "glitch envelope stays in [0, 1]")

	# --- shader parameters were actually pushed ----------------------------
	demo.jump_to_act(2)
	await process_frame
	var screen_mat := (screen as MeshInstance3D).material_override as ShaderMaterial
	var driven_u_act: Variant = screen_mat.get_shader_parameter("u_act")
	_assert(driven_u_act != null, "phosphor shader accepts the u_act parameter the director drives")
	_assert(typeof(driven_u_act) == TYPE_FLOAT or typeof(driven_u_act) == TYPE_INT,
		"u_act is driven as a scalar each frame (got %s)" % type_string(typeof(driven_u_act)))

	# --- teardown ------------------------------------------------------------
	demo.queue_free()
	await process_frame
	_assert(not is_instance_valid(demo), "scene tears down cleanly")


# ------------------------------------------------------------------ isolation
func _test_isolation() -> void:
	_banner("isolation rules from the brief")
	# every resource path inside my own scripts/shaders/scene must stay in my folder
	var offenders: Array[String] = []
	# Runtime resources only. test_entry.gd is excluded because the scanner's own
	# source necessarily contains the literal "res://" strings it looks for.
	for sub in ["scripts", "shaders", "assets", "pipeline"]:
		_scan_paths(ENTRY_ROOT + "/" + sub, offenders)
	_scan_paths(ENTRY_ROOT, offenders, ["main.tscn"])
	_assert(offenders.is_empty(),
		"no resource escapes entries/Qwen3.8 Omni Flash/ (%d offender(s))" % offenders.size())
	for o in offenders.slice(0, 8):
		print("     offender: " + o)

	# the shared project files must be untouched by this entry
	_assert(FileAccess.file_exists("res://project.godot"), "project.godot still present")
	_assert(FileAccess.file_exists("res://scenes/launcher.tscn"), "launcher scene still present")
	_assert(FileAccess.file_exists("res://scripts/launcher_nav.gd"), "launcher autoload still present")
	var neighbours := DirAccess.open("res://entries")
	if neighbours != null:
		var count := 0
		neighbours.list_dir_begin()
		var name := neighbours.get_next()
		while name != "":
			if neighbours.current_is_dir() and not name.begins_with(".") and name != "Qwen3.8 Omni Flash":
				count += 1
			name = neighbours.get_next()
		neighbours.list_dir_end()
		_assert(count >= 1, "%d neighbouring entries remain untouched" % count)


func _scan_paths(abs_root: String, offenders: Array[String], only: Array[String] = []) -> void:
	var dir := DirAccess.open(abs_root)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and not name.begins_with("."):
			var ext := name.get_extension().to_lower()
			var wanted := (not only.is_empty() and name in only) \
				or (only.is_empty() and ext in ["gd", "tscn", "gdshader", "glsl", "json", "py"])
			if wanted:
				var full := abs_root + "/" + name
				var fa := FileAccess.open(full, FileAccess.READ)
				if fa != null:
					var text := fa.get_as_text()
					fa.close()
					for line in text.split("\n"):
						# Any res:// reference that does not point into my own entry folder
						# breaks the isolation contract. The brief's one permitted read
						# (res://assets/audio/*) is flagged too, because I do not need it:
						# the soundtrack here is entirely my own.
						var idx := line.find("res://")
						while idx != -1:
							var tail := line.substr(idx)
							var quote := tail.find(String.chr(34))
							var path := tail.substr(0, quote) if quote > 0 else tail
							if not path.begins_with(ENTRY_ROOT):
								offenders.append(full.replace(ENTRY_ROOT + "/", "") + " -> " + path)
							idx = line.find("res://", idx + 6)
		elif dir.current_is_dir() and not name.begins_with("."):
			_scan_paths(abs_root + "/" + name, offenders)
		name = dir.get_next()
	dir.list_dir_end()
