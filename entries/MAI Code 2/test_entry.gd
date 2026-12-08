extends SceneTree

const BASE := "res://entries/MAI Code 2/"
const FRAME_COUNT := 4320


func _init() -> void:
	call_deferred("_run")


func _assert(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("TEST FAILED: " + message)
	quit(1)


func _run() -> void:
	print("[SPECTRAL ARCA] Verifying isolated entry...")
	for path in [
		BASE + "entry.json",
		BASE + "main.tscn",
		BASE + "test_entry.gd",
		BASE + "scripts/main.gd",
		BASE + "shaders/spectral_arca.gdshader",
		BASE + "assets/audio/spectral_arca.wav",
		BASE + "assets/audio/timeline.json",
		BASE + "pipeline/generate_assets.py",
	]:
		_assert(FileAccess.file_exists(path), "Missing " + path)

	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_assert(metadata is Dictionary, "entry.json is not an object")
	_assert(str(metadata.get("slug", "")) == "MAI Code 2", "entry slug mismatch")
	_assert(float(metadata.get("duration_sec", 0.0)) == 72.0, "entry duration mismatch")

	var timeline_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json"))
	_assert(timeline_data is Dictionary, "timeline is not an object")
	_assert(int(timeline_data.get("frame_count", 0)) == FRAME_COUNT, "timeline frame count mismatch")
	_assert((timeline_data.get("rms_curve", []) as Array).size() == FRAME_COUNT, "RMS curve length mismatch")
	_assert((timeline_data.get("kick_env", []) as Array).size() == FRAME_COUNT, "kick curve length mismatch")
	_assert((timeline_data.get("snare_env", []) as Array).size() == FRAME_COUNT, "snare curve length mismatch")

	var packed: PackedScene = load(BASE + "main.tscn")
	_assert(packed != null, "main scene did not load")
	var demo := packed.instantiate()
	_assert(demo != null, "main scene did not instantiate")
	root.add_child(demo)
	await process_frame

	_assert(demo.get_node_or_null("Visual") is ColorRect, "Visual ColorRect missing")
	_assert(demo.get_node_or_null("Visual").material is ShaderMaterial, "ShaderMaterial missing")
	_assert(demo.get_node_or_null("Hud") is CanvasLayer, "HUD missing")
	_assert(demo.get_node_or_null("Music") is AudioStreamPlayer, "Music player missing")
	_assert(demo.get_duration() == 72.0, "runtime duration mismatch")

	for act_index in range(4):
		demo.jump_to_act(act_index)
		await process_frame
		var sample: Dictionary = demo.sample_timeline(float(act_index) * 18.0 + 1.0)
		_assert(int(sample.get("act_idx", -1)) == act_index, "act mapping mismatch")
		_assert(float(sample.get("rms", -1.0)) >= 0.0, "invalid RMS sample")

	demo.queue_free()
	await process_frame
	print("[SPECTRAL ARCA] ALL CHECKS PASSED (72s, 4 acts, synchronized WAV, timeline and shader)")
	quit(0)
