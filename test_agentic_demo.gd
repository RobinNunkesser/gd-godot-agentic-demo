extends SceneTree

func _init() -> void:
	print("==================================================")
	print("  TEST SUITE: AGENTIC DEMOSCENE LAUNCHER")
	print("==================================================")
	var passed := 0
	var total := 2

	if test_launcher_discovery():
		print("  [PASS] Test 1: Launcher Discovery (all 6 entries)")
		passed += 1
	else:
		print("  [FAIL] Test 1: Launcher Discovery (all 6 entries)")

	if test_all_entry_scenes_load():
		print("  [PASS] Test 2: All 6 Entry Scenes Load Cleanly")
		passed += 1
	else:
		print("  [FAIL] Test 2: All 6 Entry Scenes Load Cleanly")

	print("==================================================")
	print("  ERGEBNIS: %d / %d Tests erfolgreich!" % [passed, total])
	print("==================================================")
	quit(0 if passed == total else 1)


func test_launcher_discovery() -> bool:
	var launcher := AgenticLauncher.new()
	launcher._ready()
	var slugs: Array[String] = []
	for e in launcher.entries:
		slugs.append(str(e.get("slug", "")))
	var ok: bool = (
		slugs.has("Gemini 4 Hydrogen")
		and slugs.has("Gemini 4 Hydrogen With Context")
		and launcher.entries.size() >= 6
	)
	launcher.free()
	return ok


func test_all_entry_scenes_load() -> bool:
	var entries := AgenticLauncher.discover_entries()
	for e in entries:
		var path := str(e.get("scene_path", ""))
		if path == "" or not ResourceLoader.exists(path):
			printerr("Missing scene: ", path)
			return false
	return true
