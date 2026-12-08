extends SceneTree

## Headless verification test suite for "NEON SINGULARITY // EVENT HORIZON" (Gemini 4 Neon).
## Run via:
##   godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo -s "res://entries/Gemini 4 Neon/test_entry.gd"

const ENTRY_ROOT := "res://entries/Gemini 4 Neon"
const ENTRY_JSON := ENTRY_ROOT + "/entry.json"
const MAIN_SCENE := ENTRY_ROOT + "/main.tscn"
const AUDIO_PATH := ENTRY_ROOT + "/assets/audio/neon_singularity.mp3"
const TIMELINE_PATH := ENTRY_ROOT + "/assets/audio/timeline.json"

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("[FAIL] " + msg)
	else:
		print("[PASS] " + msg)


func _initialize() -> void:
	print("=== Gemini 4 Neon // Headless Verification Suite ===")

	# 1. Verify entry.json metadata
	_assert(FileAccess.file_exists(ENTRY_JSON), "entry.json exists")
	if FileAccess.file_exists(ENTRY_JSON):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENTRY_JSON))
		_assert(typeof(meta) == TYPE_DICTIONARY, "entry.json parses as Dictionary")
		if typeof(meta) == TYPE_DICTIONARY:
			_assert(str(meta.get("slug", "")) == "Gemini 4 Neon", "entry.json slug matches 'Gemini 4 Neon'")
			_assert(float(meta.get("duration_sec", 0.0)) >= 45.0, "duration_sec >= 45.0s")
			_assert(str(meta.get("title", "")).length() > 0, "title is non-empty")

	# 2. Verify assets & shaders exist and load cleanly
	_assert(ResourceLoader.exists(AUDIO_PATH), "Synthesized audio MP3 resource exists")
	_assert(FileAccess.file_exists(TIMELINE_PATH), "timeline.json exists")

	var mesh_paths := [
		ENTRY_ROOT + "/assets/meshes/singularity_core.glb",
		ENTRY_ROOT + "/assets/meshes/monolith_pillar.glb",
		ENTRY_ROOT + "/assets/meshes/torus_gate.glb",
	]
	for mp in mesh_paths:
		_assert(ResourceLoader.exists(mp), "Blender GLB exists: " + mp.get_file())

	var shader_paths := [
		ENTRY_ROOT + "/shaders/cosmic_sky.gdshader",
		ENTRY_ROOT + "/shaders/sdf_singularity.gdshader",
		ENTRY_ROOT + "/shaders/neon_grid_floor.gdshader",
		ENTRY_ROOT + "/shaders/hologram_core.gdshader",
		ENTRY_ROOT + "/shaders/post_fx.gdshader",
	]
	for sp in shader_paths:
		var sh: Resource = load(sp)
		_assert(sh is Shader, "Shader loads cleanly: " + sp.get_file())

	# 3. Instantiate main.tscn and verify scene tree & choreography across all 4 acts
	_assert(ResourceLoader.exists(MAIN_SCENE), "main.tscn exists")
	var packed: PackedScene = load(MAIN_SCENE)
	_assert(packed != null, "main.tscn loads as PackedScene")

	if packed:
		var scene_inst := packed.instantiate()
		root.add_child(scene_inst)
		await process_frame

		_assert(scene_inst.timeline != null and scene_inst.timeline.is_loaded(), "Timeline loaded inside director")
		_assert(scene_inst.timeline.get_frame_count() == 4320, "Timeline has 4320 frames (72s @ 60Hz)")
		_assert(scene_inst.swarm != null and scene_inst.swarm.multimesh != null, "MultiMesh swarm initialized")
		_assert(scene_inst.swarm.multimesh.instance_count == 3000, "MultiMesh has 3000 instances")
		_assert(scene_inst.monoliths.size() == 16, "16 Blender monolith pillars instantiated")
		_assert(scene_inst.gates.size() == 8, "8 Blender torus gates instantiated")
		_assert(scene_inst.camera != null and scene_inst.camera.current, "MainCamera active")

		# Step through all 4 acts to verify zero runtime errors
		for act_i in range(4):
			scene_inst.jump_to_act(act_i)
			for _step in range(3):
				scene_inst._process(0.016)
			var sample: Dictionary = scene_inst.timeline.sample(scene_inst.demo_time + 2.0)
			_assert(int(sample.get("act_index", -1)) == act_i, "Act %d active and sampling cleanly" % (act_i + 1))

		# Verify pause & restart logic
		scene_inst.toggle_pause()
		_assert(scene_inst.paused == true, "Pause toggle works")
		scene_inst.toggle_pause()
		_assert(scene_inst.paused == false, "Resume toggle works")

		scene_inst.queue_free()
		await process_frame

	if _failures.size() > 0:
		push_error("=== TEST SUITE FAILED (%d failure(s)) ===" % _failures.size())
		quit(1)
	else:
		print("=== ALL TESTS PASSED (0 failures) ===")
		quit(0)
