extends SceneTree

## Headless Verification Suite for ALLOTROPE // C-6 (entries/Gemini 4 Carbon)
## Run via:
##   godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo -s "res://entries/Gemini 4 Carbon/test_entry.gd"

const BASE := "res://entries/Gemini 4 Carbon"
var _failures: int = 0
var _checks: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("[FAIL] " + msg)
		printerr("  [FAIL] " + msg)
	else:
		print("  [PASS] " + msg)


func _initialize() -> void:
	print("=== ALLOTROPE // C-6 (Gemini 4 Carbon) Headless Verification ===")
	_test_entry_metadata()
	_test_path_isolation()
	_test_assets_and_shaders()
	_test_timeline_integrity()
	await _test_scene_lifecycle_and_choreography()

	if _failures == 0:
		print("=== SUCCESS: All %d checks passed without errors! ===" % _checks)
		quit(0)
	else:
		printerr("=== FAILED: %d of %d checks failed ===" % [_failures, _checks])
		quit(1)


func _test_entry_metadata() -> void:
	var meta_path := BASE + "/entry.json"
	_assert(FileAccess.file_exists(meta_path), "entry.json exists")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	_assert(typeof(parsed) == TYPE_DICTIONARY, "entry.json is valid JSON object")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	_assert(str(d.get("slug", "")) == "Gemini 4 Carbon", "entry.json slug matches 'Gemini 4 Carbon'")
	_assert(str(d.get("title", "")).length() > 3, "entry.json has title")
	var dur := float(d.get("duration_sec", 0.0))
	_assert(dur >= 45.0 and dur <= 90.0, "duration_sec (%.2fs) within 45..90s brief window" % dur)
	var tools: Variant = d.get("pipeline_tools", [])
	_assert(typeof(tools) == TYPE_ARRAY and (tools as Array).size() >= 4, "pipeline_tools populated")
	_assert(not str(d.get("controls", "")).contains("ESC"), "controls do not override reserved [ESC]")


func _test_path_isolation() -> void:
	var files_to_scan := [
		BASE + "/main.tscn",
		BASE + "/scripts/demo_director.gd",
		BASE + "/scripts/hud_overlay.gd",
	]
	var regex := RegEx.new()
	regex.compile("res://[^\"'\\n\\r]+")
	for fp in files_to_scan:
		_assert(FileAccess.file_exists(fp), "File exists for isolation scan: " + fp)
		var content := FileAccess.get_file_as_string(fp)
		for m in regex.search_all(content):
			var found_path := m.get_string()
			_assert(
				found_path.begins_with(BASE),
				"Isolated res:// reference in %s -> %s" % [fp.get_file(), found_path]
			)


func _test_assets_and_shaders() -> void:
	var required_resources := [
		BASE + "/main.tscn",
		BASE + "/assets/audio/allotrope_c6.mp3",
		BASE + "/assets/meshes/buckyball_cage.glb",
		BASE + "/assets/meshes/nanotube_cathedral.glb",
		BASE + "/assets/meshes/gyro_ring.glb",
		BASE + "/assets/meshes/sp3_crystal_node.glb",
		BASE + "/shaders/carbon_raymarch.gdshader",
		BASE + "/shaders/graphene_floor.gdshader",
		BASE + "/shaders/crystal_multimesh.gdshader",
		BASE + "/shaders/cosmos_sky.gdshader",
		BASE + "/shaders/post_cinematic.gdshader",
	]
	for rp in required_resources:
		var exists := ResourceLoader.exists(rp)
		_assert(exists, "ResourceLoader recognizes " + rp.get_file())
		if exists:
			var res := load(rp)
			_assert(res != null, "Loaded resource non-null: " + rp.get_file())


func _test_timeline_integrity() -> void:
	var tl_path := BASE + "/assets/timeline.json"
	_assert(FileAccess.file_exists(tl_path), "timeline.json exists")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(tl_path))
	_assert(typeof(parsed) == TYPE_DICTIONARY, "timeline.json parses cleanly")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var tl: Dictionary = parsed
	var acts: Array = tl.get("acts", [])
	var events: Array = tl.get("events", [])
	var envs: Dictionary = tl.get("envelopes", {})
	_assert(acts.size() == 4, "timeline defines 4 dramaturgical acts")
	_assert(events.size() >= 200, "timeline contains >= 200 musical sync events (%d)" % events.size())
	for band in ["sub", "bass", "mid", "high", "rms"]:
		var arr: Array = envs.get(band, [])
		_assert(arr.size() >= 3500, "FFT envelope '%s' has %d frames (@60Hz)" % [band, arr.size()])


func _test_scene_lifecycle_and_choreography() -> void:
	var packed := load(BASE + "/main.tscn") as PackedScene
	_assert(packed != null, "main.tscn loads as PackedScene")
	if packed == null:
		return

	var demo := packed.instantiate()
	_assert(demo is Node3D, "Root node is Node3D")
	root.add_child(demo)
	await process_frame

	# Verify constructed hierarchy
	var cam := demo.get_node_or_null("DirectorCamera") as Camera3D
	var env_node := demo.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var swarm := demo.get_node_or_null("CarbonCrystalSwarm") as MultiMeshInstance3D
	var floor_node := demo.get_node_or_null("GrapheneFloor") as MeshInstance3D
	var cathedral := demo.get_node_or_null("NanotubeCathedral") as Node3D
	var pivot := demo.get_node_or_null("SingularityCorePivot") as Node3D
	var player := demo.get_node_or_null("SoundtrackPlayer") as AudioStreamPlayer

	_assert(cam != null, "DirectorCamera initialized")
	_assert(env_node != null and env_node.environment != null, "WorldEnvironment configured")
	_assert(floor_node != null, "GrapheneFloor initialized")
	_assert(cathedral != null and cathedral.get_child_count() > 0, "Blender NanotubeCathedral instantiated with geometry")
	_assert(pivot != null and pivot.get_node_or_null("RaymarchCarbonCore") != null, "SDF RaymarchCarbonCore present")
	_assert(pivot != null and pivot.get_node_or_null("BuckyballC60Cage") != null, "Blender BuckyballC60Cage present")
	_assert(player != null and player.stream != null, "SoundtrackPlayer loaded MP3 stream")
	_assert(swarm != null and swarm.multimesh != null and swarm.multimesh.instance_count == 3600, "MultiMesh swarm has 3600 crystal instances")

	# Capture Act I crystal #42 position, then jump through Acts II, III, IV and verify choreography morphs!
	var pos_act1: Vector3 = demo.call("get_crystal_position", 42)
	_assert(pos_act1.is_finite() and pos_act1.length() > 0.1, "Act I MultiMesh crystal position is finite and non-zero")

	demo.call("jump_to_act", 2)
	demo.call("step_demo", 0.5)
	_assert(int(demo.call("get_current_act_id")) == 2, "Act jump to Act II succeeded")
	var pos_act2: Vector3 = demo.call("get_crystal_position", 42)
	_assert(pos_act2.distance_to(pos_act1) > 0.25, "MultiMesh swarm morphed from Graphene (Act I) to Nanotube/Fullerene (Act II)")

	demo.call("jump_to_act", 3)
	demo.call("step_demo", 1.0)
	_assert(int(demo.call("get_current_act_id")) == 3, "Act jump to Act III succeeded")
	var pos_act3: Vector3 = demo.call("get_crystal_position", 42)
	_assert(pos_act3.distance_to(pos_act2) > 0.25, "MultiMesh swarm morphed to Accelerator Vortex (Act III)")

	demo.call("jump_to_act", 4)
	demo.call("step_demo", 2.0)
	_assert(int(demo.call("get_current_act_id")) == 4, "Act jump to Act IV succeeded")
	var pos_act4: Vector3 = demo.call("get_crystal_position", 42)
	_assert(pos_act4.is_finite() and pos_act4.distance_to(pos_act3) > 0.25, "MultiMesh swarm crystallized into sp3 Diamond Superlattice (Act IV)")

	# Test interactive controls
	demo.call("toggle_pause")
	_assert(bool(demo.get("is_paused")) == true, "Pause toggle activates")
	demo.call("toggle_pause")
	_assert(bool(demo.get("is_paused")) == false, "Pause toggle resumes")

	demo.call("toggle_freecam")
	_assert(bool(demo.get("is_freecam")) == true, "Free-Cam toggle activates")
	demo.call("toggle_freecam")
	_assert(bool(demo.get("is_freecam")) == false, "Free-Cam toggle returns to Director Cam")

	demo.call("toggle_hud")
	_assert(bool(demo.get("hud_visible")) == false, "HUD toggle hides overlay")
	demo.call("toggle_hud")
	_assert(bool(demo.get("hud_visible")) == true, "HUD toggle restores overlay")

	root.remove_child(demo)
	demo.free()
	await process_frame

