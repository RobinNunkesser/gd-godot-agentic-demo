extends SceneTree

const BASE := "res://entries/Gemini 4 Hydrogen/"


func _init() -> void:
	call_deferred("_run_tests")


func _fail(msg: String) -> void:
	push_error("TEST FAILED: " + msg)
	quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)


func _run_tests() -> void:
	print("[test_entry] Starting headless verification for Gemini 4 Hydrogen...")

	# 1. Verify required files exist
	var required_files := [
		BASE + "entry.json",
		BASE + "main.tscn",
		BASE + "assets/audio/singularity_track.mp3",
		BASE + "assets/audio/timeline.json",
		BASE + "shaders/plasma_field.glsl",
		BASE + "shaders/singularity_sky.gdshader",
		BASE + "shaders/sdf_core.gdshader",
		BASE + "shaders/energy_floor.gdshader",
		BASE + "shaders/swarm_shard.gdshader",
		BASE + "shaders/post_process.gdshader",
	]
	for p in required_files:
		_assert(FileAccess.file_exists(p), "Missing required file: " + p)

	# 2. Validate entry.json schema
	var entry_txt := FileAccess.get_file_as_string(BASE + "entry.json")
	var entry_data: Variant = JSON.parse_string(entry_txt)
	_assert(entry_data is Dictionary, "entry.json must parse as Dictionary")
	_assert(entry_data.get("slug", "") == "Gemini 4 Hydrogen", "entry.json slug mismatch")
	_assert(float(entry_data.get("duration_sec", 0.0)) >= 45.0, "duration_sec must be >= 45s")

	# 3. Validate timeline.json
	var tl_txt := FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json")
	var tl_data: Variant = JSON.parse_string(tl_txt)
	_assert(tl_data is Dictionary, "timeline.json must parse as Dictionary")
	_assert(tl_data.get("rms_curve", []).size() == 3600, "Expected 3600 RMS frames")

	# 4. Instantiate main.tscn and attach to SceneTree
	var packed: PackedScene = load(BASE + "main.tscn")
	_assert(packed != null, "Failed to load main.tscn")
	var director: Node = packed.instantiate()
	_assert(director != null, "Failed to instantiate main.tscn")
	root.add_child(director)

	await process_frame

	# 5. Verify scene nodes & MultiMesh
	var swarm: MultiMeshInstance3D = director.get_node_or_null("KineticSwarm")
	_assert(swarm != null and swarm.multimesh != null, "KineticSwarm MultiMesh missing")
	_assert(swarm.multimesh.instance_count == 2400, "Expected 2400 swarm instances")

	var monoliths: Node = director.get_node_or_null("MonolithRing")
	_assert(monoliths != null and monoliths.get_child_count() == 16, "Expected 16 procedural monoliths")

	var cam: Camera3D = director.get_node_or_null("MainCamera")
	_assert(cam != null, "MainCamera missing")

	var audio: AudioStreamPlayer = director.get_node_or_null("MusicPlayer")
	_assert(audio != null and audio.stream != null, "MusicPlayer or AudioStream missing")

	# 6. Simulate across all 4 acts
	for act_i in range(4):
		director.call("jump_to_act", act_i)
		await process_frame
		var t_sample := float(act_i) * 15.0 + 2.0
		var sample: Dictionary = director.call("sample_timeline", t_sample)
		_assert(int(sample.get("act_idx", -1)) == act_i, "Act index mismatch at t=%s" % t_sample)

	# 7. Clean teardown
	director.queue_free()
	await process_frame

	print("[test_entry] ALL CHECKS PASSED (2400x MultiMesh, 16x Monoliths, 4 Acts, Audio & Shaders OK)")
	quit(0)
