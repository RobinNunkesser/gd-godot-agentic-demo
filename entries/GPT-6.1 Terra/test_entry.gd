extends SceneTree

const BASE := "res://entries/GPT-6.1 Terra/"
const DURATION := 72.0
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: ", message)


func _press(scene: Control, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	scene._unhandled_input(event)


func _run() -> void:
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_check(metadata is Dictionary, "entry.json must be a JSON object")
	if metadata is Dictionary:
		_check(metadata.get("slug") == "GPT-6.1 Terra", "launcher slug must match directory")
		_check(float(metadata.get("duration_sec", 0.0)) == DURATION, "metadata duration")
		_check(not str(metadata.get("title", "")).is_empty(), "metadata title")
		_check(not str(metadata.get("controls", "")).is_empty(), "metadata controls")

	var packed := load(BASE + "main.tscn") as PackedScene
	_check(packed != null, "scene and its resources load")
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate() as Control
	_check(scene != null, "scene root is a Control")
	if scene == null:
		quit(1)
		return
	if scene.get_script() == null:
		printerr("FAIL: scene script did not load")
		scene.free()
		quit(1)
		return
	root.add_child(scene)
	await process_frame
	var music := scene.get_node("Music") as AudioStreamPlayer
	var visual := scene.get_node("Visual") as ColorRect
	var material := visual.material as ShaderMaterial
	_check(music.stream != null and absf(music.stream.get_length() - DURATION) < 0.01, "audio is exactly 72 seconds")
	_check(music.playing, "music starts with the scene")
	_check(material != null and material.shader != null, "visual shader is attached")

	_press(scene, KEY_SPACE)
	var paused_at: float = scene.clock
	await create_timer(0.1).timeout
	_check(scene.paused and music.stream_paused, "space pauses music")
	_check(absf(scene.clock - paused_at) < 0.001, "visual clock stays frozen while paused")
	_press(scene, KEY_2)
	_check(absf(scene.clock - 24.0) < 0.001, "act 2 seeks to 24 seconds")
	_check(scene.paused and music.stream_paused, "seeking preserves pause state")
	_check(int(material.get_shader_parameter("act")) == 1, "act 2 updates shader")
	_press(scene, KEY_SPACE)
	await create_timer(0.2).timeout
	_check(scene.clock > 24.0 and scene.clock < 25.0, "playback resumes from the selected act")
	_press(scene, KEY_SPACE)
	_press(scene, KEY_3)
	_check(absf(scene.clock - 48.0) < 0.001, "act 3 seeks to 48 seconds")
	_check(int(material.get_shader_parameter("act")) == 2, "act 3 updates shader")
	_press(scene, KEY_1)
	_check(absf(scene.clock) < 0.001, "act 1 seeks to start")
	_check(int(material.get_shader_parameter("act")) == 0, "act 1 updates shader")
	_press(scene, KEY_H)
	_check(not scene.hud.visible, "H hides HUD")
	_press(scene, KEY_H)
	_check(scene.hud.visible, "H restores HUD")
	_press(scene, KEY_SPACE)
	_check(not scene.paused and not music.stream_paused, "space resumes music")
	await create_timer(0.15).timeout
	_check(scene.clock > 0.0, "visual clock advances with audio")
	scene.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	if failures.is_empty():
		print("PASS: metadata, scene, audio clock, pause, act seeking, shader and HUD")
		quit(0)
	else:
		printerr("%d test(s) failed" % failures.size())
		quit(1)
