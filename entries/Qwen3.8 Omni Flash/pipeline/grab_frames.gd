extends SceneTree

## Development aid: render the demo at chosen clock positions and write PNG frames
## so the choreography can be eyeballed without a screen recorder.
##
##   godot --path . -s "res://entries/Qwen3.8 Omni Flash/pipeline/grab_frames.gd"
##
## Writes into the folder given by GODOT_FRAME_OUT (default: /tmp). Not part of the
## runtime scene; the director never references it.

const SCENE_PATH := "res://entries/Qwen3.8 Omni Flash/main.tscn"
const PROBES: Array[float] = [1.5, 8.0, 14.0, 20.0, 27.0, 33.0, 40.0, 47.0, 52.0, 58.0, 65.0, 70.5]


func _initialize() -> void:
	var out := OS.get_environment("GODOT_FRAME_OUT")
	if out.is_empty():
		out = "/tmp"
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		printerr("cannot load " + SCENE_PATH)
		quit(1)
		return
	var demo := packed.instantiate()
	root.add_child(demo)
	demo.paused = true
	if demo._music != null:
		demo._music.stream_paused = true
	await process_frame
	await process_frame
	for t in PROBES:
		demo.demo_time = t
		demo.advance_to(t)
		await process_frame
		await process_frame
		await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var path := "%s/signal_%05.1f.png" % [out, t]
		img.save_png(path)
		print("wrote %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	demo.queue_free()
	await process_frame
	quit(0)
