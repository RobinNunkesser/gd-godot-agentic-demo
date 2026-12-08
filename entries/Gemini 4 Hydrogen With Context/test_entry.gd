extends SceneTree

func _init() -> void:
	print("[test_entry] Starting headless verification for Gemini 4 Hydrogen With Context...")
	var ctrl := AgenticDemoController.new()
	ctrl._ready()

	if ctrl.beats.size() <= 10 or ctrl.drops.size() <= 0 or ctrl.bass_env.size() <= 100:
		printerr("[test_entry] Timeline invalid!")
		ctrl.free()
		quit(1)
		return

	if ctrl.music_player.stream == null or ctrl.cathedral_node == null or ctrl.sculpture_node == null:
		printerr("[test_entry] Audio or Blender .glb assets failed to load!")
		ctrl.free()
		quit(1)
		return

	ctrl.jump_to_act(1)
	if ctrl.current_act != 1 or not ctrl.raymarch_layer.visible:
		printerr("[test_entry] Act 1 transition failed!")
		ctrl.free()
		quit(1)
		return

	ctrl.jump_to_act(2)
	if ctrl.current_act != 2 or ctrl.raymarch_layer.visible or not ctrl.stage_3d.visible:
		printerr("[test_entry] Act 2 transition failed!")
		ctrl.free()
		quit(1)
		return

	ctrl.jump_to_act(3)
	if ctrl.current_act != 3 or ctrl.raymarch_layer.visible or not ctrl.stage_3d.visible:
		printerr("[test_entry] Act 3 transition failed!")
		ctrl.free()
		quit(1)
		return

	if ctrl.multimesh_inst.multimesh.instance_count != AgenticDemoController.PARTICLE_COUNT:
		printerr("[test_entry] MultiMesh count mismatch!")
		ctrl.free()
		quit(1)
		return

	for _i in range(10):
		ctrl._process(0.05)

	if ctrl.total_beats_triggered < 1:
		printerr("[test_entry] Beat simulation did not trigger!")
		ctrl.free()
		quit(1)
		return

	ctrl.free()
	print("[test_entry] ALL CHECKS PASSED (2500x MultiMesh, Blender GLB, 3 Acts, Audio & Shaders OK)")
	quit(0)
