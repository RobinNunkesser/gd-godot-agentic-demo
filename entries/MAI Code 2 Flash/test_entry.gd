extends SceneTree

const BASE := "res://entries/MAI Code 2 Flash/"


func _init() -> void:
	call_deferred("_run_tests")


func _fail(message: String) -> void:
	push_error("TEST FAILED: " + message)
	quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _run_tests() -> void:
	print("[test_entry] Starting verification for MAI Code 2 Flash...")

	var required := [
		BASE + "entry.json",
		BASE + "main.tscn",
		BASE + "assets/audio/phase_shift.wav",
		BASE + "assets/audio/timeline.json",
		BASE + "scripts/demo_director.gd",
		BASE + "scripts/kinetic_swarm.gd",
		BASE + "shaders/neon_surface.gdshader",
		BASE + "shaders/post_process.gdshader",
	]
	for path in required:
		_assert(FileAccess.file_exists(path), "Missing required file: " + path)

	var entry_variant: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_assert(entry_variant is Dictionary, "entry.json must be a JSON object")
	_assert(entry_variant.get("slug", "") == "MAI Code 2 Flash", "entry.json slug mismatch")
	_assert(float(entry_variant.get("duration_sec", 0.0)) >= 45.0, "duration_sec must be at least 45")

	var timeline_variant: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json"))
	_assert(timeline_variant is Dictionary, "timeline.json must be a JSON object")
	var timeline := timeline_variant as Dictionary
	_assert(timeline.get("rms_curve", []).size() == 3600, "timeline RMS curve must contain 3600 frames")
	_assert(timeline.get("kick_env", []).size() == 3600, "timeline kick curve must contain 3600 frames")
	_assert(timeline.get("snare_env", []).size() == 3600, "timeline snare curve must contain 3600 frames")

	var packed: PackedScene = load(BASE + "main.tscn")
	_assert(packed != null, "Failed to load main.tscn")
	var director: Node = packed.instantiate()
	_assert(director != null, "Failed to instantiate main.tscn")
	root.add_child(director)
	await process_frame

	var camera := director.get_node_or_null("MainCamera")
	_assert(camera is Camera3D, "MainCamera missing")
	var core := director.get_node_or_null("PhaseCore")
	_assert(core is MeshInstance3D, "PhaseCore missing")
	var swarm := director.get_node_or_null("KineticSwarm")
	_assert(swarm is MultiMeshInstance3D, "KineticSwarm missing")
	_assert(swarm.multimesh != null, "KineticSwarm multimesh missing")
	_assert(swarm.multimesh.instance_count == 1800, "Expected 1800 swarm instances")
	var rings := director.get_node_or_null("SignalRings")
	_assert(rings != null and rings.get_child_count() == 6, "Expected 6 signal rings")
	var music := director.get_node_or_null("MusicPlayer")
	_assert(music is AudioStreamPlayer and music.stream != null, "MusicPlayer or WAV stream missing")
	var hud := director.get_node_or_null("Hud")
	_assert(hud is CanvasLayer, "HUD missing")

	for act_index in range(4):
		director.call("jump_to_act", act_index)
		await process_frame
		var sample: Dictionary = director.call("sample_timeline", float(act_index) * 15.0 + 2.0)
		_assert(int(sample.get("act_idx", -1)) == act_index, "Act timeline mismatch")

	director.queue_free()
	await process_frame
	print("[test_entry] ALL CHECKS PASSED (60s timeline, 4 acts, 1800 particles, 6 rings, WAV & shaders)")
	quit(0)
