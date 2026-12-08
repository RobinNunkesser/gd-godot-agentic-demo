extends SceneTree

const ENTRY_ROOT := "res://entries/GPT-6 Luna"
const SCENE_PATH := ENTRY_ROOT + "/main.tscn"
const EXPECTED_DURATION := 70.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _assert(condition: bool, message: String) -> void:
	if condition:
		print("[PASS] " + message)
	else:
		_failures.append(message)
		push_error("[FAIL] " + message)


func _run_tests() -> void:
	print("=== PELAGIC // THE BLUE ARCHIVE — Headless Verification ===")
	var metadata_path := ENTRY_ROOT + "/entry.json"
	_assert(FileAccess.file_exists(metadata_path), "entry.json exists")
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(metadata_path))
	_assert(metadata is Dictionary, "entry.json parses as an object")
	if metadata is Dictionary:
		_assert(str(metadata.get("slug", "")) == "GPT-6 Luna", "entry slug matches the requested agent")
		_assert(float(metadata.get("duration_sec", 0.0)) == EXPECTED_DURATION, "duration is 70 seconds")

	var timeline_path := ENTRY_ROOT + "/assets/audio/timeline.json"
	_assert(FileAccess.file_exists(timeline_path), "four-act timeline exists")
	var timeline: Variant = JSON.parse_string(FileAccess.get_file_as_string(timeline_path))
	_assert(timeline is Dictionary and timeline.get("acts", []).size() == 4, "timeline defines four acts")
	var score: AudioStream = load(ENTRY_ROOT + "/assets/audio/pelagic_archive.wav")
	_assert(score is AudioStreamWAV, "generated soundtrack imports as WAV")
	if score:
		_assert(is_equal_approx(score.get_length(), EXPECTED_DURATION), "soundtrack duration matches the demo")

	for shader_name in ["abyss_sky.gdshader", "tidal_core.gdshader", "spore_glow.gdshader"]:
		var shader: Resource = load(ENTRY_ROOT + "/shaders/" + shader_name)
		_assert(shader is Shader, "shader loads: " + shader_name)

	var packed_scene: PackedScene = load(SCENE_PATH)
	_assert(packed_scene != null, "main.tscn loads as a PackedScene")
	if packed_scene:
		var demo := packed_scene.instantiate()
		root.add_child(demo)
		await process_frame
		_assert(demo.current_act == 0, "first act initializes")
		_assert(demo._spore_cloud.multimesh.instance_count == 1800, "1,800 deterministic spores are instanced")
		_assert(demo._ring_nodes.size() == 5, "five tidal resonance rings are present")
		_assert(demo._pillars.size() == 14, "fourteen archive pillars are present")
		_assert(demo._camera.current, "archive camera is active")

		for act_index in range(4):
			demo.jump_to_act(act_index)
			_assert(demo.current_act == act_index, "act %d can be selected" % (act_index + 1))
		demo.toggle_pause()
		_assert(demo.paused and (demo._audio == null or demo._audio.stream_paused), "pause stops score and choreography")
		demo.toggle_pause()
		_assert(not demo.paused and (demo._audio == null or not demo._audio.stream_paused), "resume restores the score")
		demo.restart_demo()
		_assert(is_equal_approx(demo.demo_time, 0.0) and demo.current_act == 0, "restart returns to the descent")
		demo.queue_free()
		await process_frame

	if _failures.is_empty():
		print("=== ALL TESTS PASSED ===")
		call_deferred("_finish", 0)
	else:
		push_error("=== TEST SUITE FAILED: %d failure(s) ===" % _failures.size())
		call_deferred("_finish", 1)


func _finish(exit_code: int) -> void:
	quit(exit_code)
