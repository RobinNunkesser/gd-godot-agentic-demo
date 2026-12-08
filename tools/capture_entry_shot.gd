extends Node

## Helper scene runner for tools/capture_gallery.py:
## Loads any res://entries/<slug>/main.tscn, waits --wait=<s>, saves --shot=<out.png>, and quits.

func _ready() -> void:
	var scene_path := ""
	var shot_path := ""
	var wait_sec := 2.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--entry-scene="):
			scene_path = arg.substr(14)
		elif arg.begins_with("--shot="):
			shot_path = arg.substr(7)
		elif arg.begins_with("--wait="):
			wait_sec = maxf(0.2, float(arg.substr(7)))

	if scene_path.is_empty() or shot_path.is_empty():
		printerr("[capture_entry_shot] Missing --entry-scene= or --shot=")
		get_tree().quit(1)
		return

	var packed := load(scene_path) as PackedScene
	if packed == null:
		printerr("[capture_entry_shot] Failed to load: ", scene_path)
		get_tree().quit(1)
		return

	var inst := packed.instantiate()
	add_child(inst)
	await get_tree().create_timer(wait_sec).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var err := img.save_png(shot_path)
		print("[capture_entry_shot] Saved %s (err=%d)" % [shot_path, err])
	get_tree().quit(0)
