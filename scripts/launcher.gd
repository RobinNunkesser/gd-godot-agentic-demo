class_name AgenticLauncher
extends Control

## Dynamic Showcase Launcher for SYNTHESIS // 2026 & all entries/<agent-slug>/ demos.

const ENTRIES_DIR := "res://entries"

var entries: Array[Dictionary] = []
var list_vbox: VBoxContainer
var status_label: Label


func _ready() -> void:
	_build_ui()
	refresh_entries()
	if OS.has_feature("web") and ResourceLoader.exists("res://entries/Claude Opus 5.5/main.tscn"):
		call_deferred("_launch_scene", "res://entries/Claude Opus 5.5/main.tscn")


func _build_ui() -> void:
	set_anchors_preset(PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.05, 0.095, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	var header := Label.new()
	header.text = "AGENTIC DEMOSCENE SHOWCASE // LAUNCHER"
	header.add_theme_font_size_override("font_size", 30)
	header.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	root_vbox.add_child(header)

	var sub := Label.new()
	sub.text = "Wähle eine Demo zum Starten ([ESC] kehrt jederzeit aus jeder Demo hierher zurück):"
	sub.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92))
	root_vbox.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(scroll)

	list_vbox = VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(list_vbox)

	var footer_hbox := HBoxContainer.new()
	footer_hbox.add_theme_constant_override("separation", 16)
	root_vbox.add_child(footer_hbox)

	status_label = Label.new()
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.add_theme_color_override("font_color", Color(0.58, 0.68, 0.8))
	footer_hbox.add_child(status_label)

	var refresh_btn := Button.new()
	refresh_btn.text = "Einträge neu scannen"
	refresh_btn.pressed.connect(refresh_entries)
	footer_hbox.add_child(refresh_btn)


func refresh_entries() -> void:
	entries = discover_entries()
	if not list_vbox:
		return
	for child in list_vbox.get_children():
		child.queue_free()

	for entry in entries:
		list_vbox.add_child(_create_entry_card(entry))

	if status_label:
		status_label.text = "%d Demo(s) gefunden (entries/*)" % entries.size()


static func discover_entries() -> Array[Dictionary]:
	var found: Array[Dictionary] = []

	# Agent & reference submissions under res://entries/<slug>/
	var dir := DirAccess.open(ENTRIES_DIR)
	if dir:
		dir.list_dir_begin()
		var sub := dir.get_next()
		var slugs: Array[String] = []
		while sub != "":
			if dir.current_is_dir() and not sub.begins_with("."):
				slugs.append(sub)
			sub = dir.get_next()
		dir.list_dir_end()
		slugs.sort()

		for slug in slugs:
			var base := "%s/%s" % [ENTRIES_DIR, slug]
			var scene_path := "%s/main.tscn" % base
			if not ResourceLoader.exists(scene_path) and not FileAccess.file_exists(scene_path):
				continue
			var meta_path := "%s/entry.json" % base
			var meta := {
				"slug": slug,
				"title": slug,
				"agent": slug,
				"duration_sec": 60.0,
				"concept": "Agentic Demoscene Entry (%s)" % slug,
				"pipeline_tools": [],
				"scene_path": scene_path,
			}
			if FileAccess.file_exists(meta_path):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
				if typeof(parsed) == TYPE_DICTIONARY:
					for k in parsed.keys():
						meta[k] = parsed[k]
			meta["scene_path"] = scene_path
			found.append(meta)

	return found


func _create_entry_card(entry: Dictionary) -> Control:
	var target_scene := str(entry.get("scene_path", ""))
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.1, 0.17, 0.95)
	style.border_color = Color(0.22, 0.55, 0.85, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)

	panel.mouse_entered.connect(func() -> void:
		style.bg_color = Color(0.11, 0.16, 0.27, 0.98)
		style.border_color = Color(0.22, 0.78, 0.98, 0.95)
	)
	panel.mouse_exited.connect(func() -> void:
		style.bg_color = Color(0.07, 0.1, 0.17, 0.95)
		style.border_color = Color(0.22, 0.55, 0.85, 0.65)
	)
	panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			_launch_scene(target_scene)
	)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_theme_constant_override("separation", 20)
	panel.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "%s  —  %s" % [str(entry.get("title", "")), str(entry.get("agent", ""))]
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	info_vbox.add_child(title_lbl)

	var concept_lbl := Label.new()
	concept_lbl.text = str(entry.get("concept", ""))
	concept_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	concept_lbl.add_theme_color_override("font_color", Color(0.75, 0.84, 0.94))
	info_vbox.add_child(concept_lbl)

	var tools: Array = entry.get("pipeline_tools", [])
	var meta_lbl := Label.new()
	meta_lbl.text = "Ordner: %s  |  Dauer: %.1fs  |  Tools: %s" % [
		str(entry.get("slug", "")),
		float(entry.get("duration_sec", 60.0)),
		", ".join(tools) if tools.size() > 0 else "—"
	]
	meta_lbl.add_theme_color_override("font_color", Color(0.55, 0.72, 0.88))
	info_vbox.add_child(meta_lbl)

	var launch_btn := Button.new()
	launch_btn.text = "▶ Starten"
	launch_btn.custom_minimum_size = Vector2(130, 48)
	launch_btn.pressed.connect(func() -> void: _launch_scene(target_scene))
	hbox.add_child(launch_btn)

	return panel


func _launch_scene(scene_path: String) -> void:
	if scene_path == "":
		return
	if not ResourceLoader.exists(scene_path) and not FileAccess.file_exists(scene_path):
		var msg := "Szene nicht gefunden: %s" % scene_path
		push_error(msg)
		if status_label:
			status_label.text = msg
		return
	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		var msg := "Start fehlgeschlagen (%s): Error %d" % [scene_path, err]
		push_error(msg)
		if status_label:
			status_label.text = msg
