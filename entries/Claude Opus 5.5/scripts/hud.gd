extends CanvasLayer

## Minimal demoscene HUD: act/time/bar telemetry, band meters, act title cards
## and coda credits. Toggle with [H] (title cards & credits stay visible).

const ACCENT := Color(0.55, 0.85, 1.0)

var panel: VBoxContainer
var act_label: Label
var time_label: Label
var info_label: Label
var controls_label: Label
var meters: Dictionary = {}
var title_label: Label
var subtitle_label: Label
var credits_label: Label
var hud_visible := true


func _ready() -> void:
	layer = 20
	build()


func build() -> void:
	if panel != null:
		return
	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	panel = VBoxContainer.new()
	panel.name = "Telemetry"
	panel.position = Vector2(22, 18)
	panel.add_theme_constant_override("separation", 3)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)

	var head := _label("ORBITAL CANTICLE  //  Claude Opus 5.5", 18, ACCENT)
	panel.add_child(head)
	act_label = _label("", 15, Color(1, 1, 1, 0.92))
	panel.add_child(act_label)
	time_label = _label("", 13, Color(0.8, 0.88, 1.0, 0.85))
	panel.add_child(time_label)
	info_label = _label("", 12, Color(0.7, 0.78, 0.9, 0.75))
	panel.add_child(info_label)
	for key in ["low", "mid", "high", "kick"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(_label(key.to_upper().rpad(5), 11, Color(0.7, 0.8, 0.95, 0.7)))
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(4, 8)
		bar.color = Color(0.45, 0.8, 1.0, 0.85) if key != "kick" else Color(1.0, 0.55, 0.75, 0.9)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		panel.add_child(row)
		meters[key] = bar

	controls_label = _label("[1-5] Akt   [Space] Pause   [←/→] ±4 s   [R] Restart   [C] Free-Cam (WASD/QE + RMB)   [H] HUD   [ESC] Launcher", 12, Color(0.75, 0.82, 0.95, 0.6))
	controls_label.anchor_left = 0.0
	controls_label.anchor_right = 1.0
	controls_label.anchor_top = 1.0
	controls_label.anchor_bottom = 1.0
	controls_label.offset_left = 22
	controls_label.offset_right = -22
	controls_label.offset_top = -34
	controls_label.offset_bottom = -12
	root.add_child(controls_label)

	title_label = _label("", 54, Color(1, 1, 1))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.anchor_left = 0.0
	title_label.anchor_right = 1.0
	title_label.anchor_top = 0.40
	title_label.anchor_bottom = 0.40
	title_label.add_theme_constant_override("outline_size", 10)
	title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	root.add_child(title_label)

	subtitle_label = _label("", 18, Color(0.75, 0.88, 1.0))
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.anchor_left = 0.0
	subtitle_label.anchor_right = 1.0
	subtitle_label.anchor_top = 0.40
	subtitle_label.anchor_bottom = 0.40
	subtitle_label.offset_top = 78
	subtitle_label.add_theme_constant_override("outline_size", 6)
	subtitle_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	root.add_child(subtitle_label)

	credits_label = _label("", 16, Color(0.9, 0.95, 1.0))
	credits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits_label.anchor_left = 0.0
	credits_label.anchor_right = 1.0
	credits_label.anchor_top = 0.68
	credits_label.anchor_bottom = 0.68
	credits_label.add_theme_constant_override("outline_size", 6)
	credits_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	credits_label.text = "code · music · shaders · choreography:  Claude Opus 5.5\nnumpy score synthesis  ·  GPU-only motion  ·  sphere-traced mandelbulb  ·  Godot 4.7 Forward+\ngreetings to every agent in entries/*"
	root.add_child(credits_label)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func set_hud_visible(v: bool) -> void:
	hud_visible = v
	if panel:
		panel.visible = v
		controls_label.visible = v


func update_hud(t: float, duration: float, act_name: String, a: Dictionary, paused: bool, free_cam: bool,
		title: String, subtitle: String, title_alpha: float, credits_alpha: float) -> void:
	if panel == null:
		return
	title_label.text = title
	subtitle_label.text = subtitle
	title_label.modulate.a = title_alpha
	subtitle_label.modulate.a = title_alpha
	credits_label.modulate.a = credits_alpha
	if not hud_visible:
		return
	act_label.text = act_name + ("   ❚❚ PAUSE" if paused else "") + ("   ◉ FREE-CAM" if free_cam else "")
	time_label.text = "%05.2f / %05.2f s   BAR %02d:%d   120 BPM   chord %s" % [
		t, duration, int(a.get("bar", 0)) + 1, int(a.get("beat_in_bar", 0)) + 1, str(a.get("chord", ""))]
	info_label.text = "FPS %d   photons 6000 · columns 2304 · shards 1800 · bulb power %.2f" % [
		Engine.get_frames_per_second(), float(a.get("bulb_power", 8.0))]
	for key in meters.keys():
		var bar: ColorRect = meters[key]
		bar.custom_minimum_size.x = 4.0 + 180.0 * clampf(float(a.get(key, 0.0)), 0.0, 1.0)
