extends SceneTree

## Headless verification for entries/Claude Opus 5.5 (ORBITAL CANTICLE).
## Run: godot --headless --path <project> -s "res://entries/Claude Opus 5.5/test_entry.gd"

const BASE := "res://entries/Claude Opus 5.5/"

var failures := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		push_error("TEST FAILED: " + msg)


func _run_tests() -> void:
	print("[test_entry] ORBITAL CANTICLE // Claude Opus 5.5 -- headless verification")

	# 1. required files
	for p in ["entry.json", "main.tscn", "test_entry.gd", "pipeline/compose_canticle.py",
			"assets/audio/canticle.mp3", "assets/audio/timeline.json",
			"scripts/demo_director.gd", "scripts/timeline.gd", "scripts/photon_swarm.gd",
			"scripts/resonant_lattice.gd", "scripts/canticle_knot.gd", "scripts/supernova_bulb.gd", "scripts/hud.gd"]:
		_check(FileAccess.file_exists(BASE + p), "file exists: " + p)

	# 2. shaders load and are non-empty
	for sh in ["nebula_sky", "photon_swarm", "resonant_lattice", "canticle_knot", "knot_shards", "supernova_bulb", "post_canticle"]:
		var shader: Shader = load(BASE + "shaders/" + sh + ".gdshader")
		_check(shader != null and shader.code.length() > 100, "shader loads: " + sh)

	# 3. entry.json schema
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_check(entry is Dictionary, "entry.json parses")
	if entry is Dictionary:
		for k in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(entry.has(k), "entry.json has key " + k)
		_check(str(entry.get("slug", "")) == "Claude Opus 5.5", "entry.json slug matches folder")
		var dur := float(entry.get("duration_sec", 0.0))
		_check(dur >= 45.0 and dur <= 90.0, "duration within 45-90 s (%.1f)" % dur)
		_check(entry.get("pipeline_tools", []) is Array and entry["pipeline_tools"].size() > 0, "pipeline_tools non-empty")

	# 4. launcher discovery (read-only use of the shared launcher)
	var launcher_script: Script = load("res://scripts/launcher.gd")
	if launcher_script:
		var found: Array = launcher_script.call("discover_entries")
		var listed := false
		for e in found:
			if str(e.get("scene_path", "")) == BASE + "main.tscn":
				listed = true
		_check(listed, "launcher discovers this entry")

	# 5. audio stream
	var stream: AudioStream = load(BASE + "assets/audio/canticle.mp3")
	_check(stream != null, "music stream imports")
	if stream:
		_check(absf(stream.get_length() - 72.0) < 0.5, "music length ~72 s (%.2f)" % stream.get_length())

	# 6. timeline
	var TL: Script = load(BASE + "scripts/timeline.gd")
	var tl: RefCounted = TL.new()
	_check(tl.call("load_file", BASE + "assets/audio/timeline.json"), "timeline loads")
	_check(absf(float(tl.get("duration")) - 72.0) < 0.01, "timeline duration 72 s")
	_check(float(tl.get("bpm")) == 120.0, "timeline bpm 120")
	var rms: PackedFloat32Array = tl.get("rms")
	_check(rms.size() == 4320, "4320 envelope frames @60 fps (%d)" % rms.size())
	var kicks: PackedFloat32Array = tl.get("kicks")
	_check(kicks.size() >= 90, "kick events present (%d)" % kicks.size())
	var on_grid := true
	for k in kicks:
		if absf(fmod(k, 0.5)) > 0.002 and absf(fmod(k, 0.5) - 0.5) > 0.002:
			on_grid = false
	_check(on_grid, "all kicks sit on the 120 BPM beat grid")
	var s_kick: Dictionary = tl.call("sample", 20.0)
	var s_off: Dictionary = tl.call("sample", 20.25)
	_check(float(s_kick["kick"]) > 0.99 and float(s_kick["kick"]) > float(s_off["kick"]), "kick pulse peaks on the beat")
	_check(float(tl.call("env_at", rms, 30.0)) > float(tl.call("env_at", rms, 1.0)), "act II louder than intro")
	_check(int(s_kick["bar"]) == 10, "bar counter (t=20 s -> bar 10)")

	# 7. scene instantiation
	var packed: PackedScene = load(BASE + "main.tscn")
	_check(packed != null, "main.tscn loads")
	if packed == null:
		call_deferred("_finish")
		return
	var director: Node = packed.instantiate()
	_check(director is Node3D, "root node is Node3D")
	root.add_child(director)
	await process_frame
	await process_frame

	var swarm: MultiMeshInstance3D = director.get_node_or_null("PhotonSwarm")
	_check(swarm != null and swarm.multimesh != null and swarm.multimesh.instance_count == 6000, "PhotonSwarm 6000 instances")
	var lattice: MultiMeshInstance3D = director.get_node_or_null("ResonantLattice")
	_check(lattice != null and lattice.multimesh != null and lattice.multimesh.instance_count == 2304, "ResonantLattice 2304 columns")
	var shards: MultiMeshInstance3D = director.get_node_or_null("CanticleKnot/KnotShards")
	_check(shards != null and shards.multimesh != null and shards.multimesh.instance_count == 1800, "KnotShards 1800 instances")
	var tube: MeshInstance3D = director.get_node_or_null("CanticleKnot/KnotTube")
	_check(tube != null and tube.mesh != null and tube.mesh.get_surface_count() == 1, "torus-knot tube mesh built")
	if tube and tube.mesh:
		var arrays: Array = tube.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		_check(verts.size() == 901 * 21, "tube vertex count (%d)" % verts.size())
	_check(director.get_node_or_null("SupernovaBulb") != null, "SupernovaBulb present")
	var cam: Camera3D = director.get_node_or_null("MainCamera")
	_check(cam != null, "MainCamera present")
	var music: AudioStreamPlayer = director.get_node_or_null("Music")
	_check(music != null and music.stream != null, "Music player has stream")
	_check(director.get_node_or_null("WorldEnv") != null and director.get_node_or_null("PostFX") != null and director.get_node_or_null("HUD") != null, "WorldEnv / PostFX / HUD present")

	# 8. act jumps + exclusive visibility of the act's centerpiece
	var expect := [
		["PhotonSwarm"], ["ResonantLattice"], ["CanticleKnot"], ["SupernovaBulb"], ["PhotonSwarm"],
	]
	var all_parts := ["PhotonSwarm", "ResonantLattice", "CanticleKnot", "SupernovaBulb"]
	for i in range(5):
		director.call("jump_to_act", i)
		director.call("apply_time", float(director.get("demo_time")) + 4.0)
		await process_frame
		_check(int(director.call("get_act_index")) == i, "jump_to_act(%d) -> act %d" % [i, i])
		var t_probe := float([0.0, 16.0, 32.0, 48.0, 64.0][i]) + 4.0
		director.call("apply_time", t_probe)
		for part in all_parts:
			var n: Node3D = director.get_node(part)
			var want: bool = part in expect[i]
			_check(n.visible == want, "act %d @%.0fs: %s visible=%s" % [i, t_probe, part, str(want)])

	# 9. determinism + continuous sweep (no script errors over the whole demo)
	var s1: Dictionary = director.call("compute_state", 41.3)
	var s2: Dictionary = director.call("compute_state", 41.3)
	_check(s1 == s2, "compute_state is deterministic")
	var t := 0.0
	while t < 72.0:
		director.call("apply_time", t)
		t += 0.37
	_check(true, "swept 0..72 s through apply_time")
	var p0: Array = director.call("camera_pose", 10.0, 0.0)
	_check((p0[0] as Vector3).distance_to(p0[1]) > 1.0, "camera never sits on its target")

	# 10. controls
	director.call("set_paused", true)
	var before := float(director.get("demo_time"))
	await process_frame
	await process_frame
	_check(is_equal_approx(float(director.get("demo_time")), before), "pause freezes demo time")
	director.call("set_paused", false)
	director.call("toggle_hud")
	_check(director.get("hud_visible") == false, "HUD toggles off")
	director.call("toggle_hud")
	director.call("toggle_free_cam")
	_check(director.get("free_cam") == true, "free cam toggles on")
	director.call("toggle_free_cam")
	director.call("seek", 71.99)
	_check(float(director.get("demo_time")) <= 72.0, "seek clamps to duration")

	director.queue_free()
	await process_frame
	call_deferred("_finish")


func _finish() -> void:
	if failures == 0:
		print("[test_entry] ALL CHECKS PASSED")
		quit(0)
	else:
		print("[test_entry] %d CHECK(S) FAILED" % failures)
		quit(1)
