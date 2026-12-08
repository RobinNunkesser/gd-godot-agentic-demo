extends CanvasLayer

## Sleek, toggleable demoscene HUD with live audio spectrum visualizer,
## act title cards, timecode, BPM pulse indicator, and control bar.

const BAR_COUNT := 20

var hud_root: Control
var title_label: Label
var act_label: Label
var stats_label: Label
var progress_fill: ColorRect
var beat_dot: ColorRect
var eq_bars: Array[ColorRect] = []

var center_card: VBoxContainer
var center_title: Label
var center_sub: Label
var _card_timer: float = 0.0
var _card_duration: float = 3.6


func _ready() -> void:
	layer = 50
	_build_hud()


func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)

	# Top-left metadata block (leaves top-right clear for [ESC] LAUNCHER)
	var tl_box := VBoxContainer.new()
	tl_box.position = Vector2(24, 18)
	tl_box.add_theme_constant_override("separation", 2)
	hud_root.add_child(tl_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	tl_box.add_child(title_row)

	beat_dot = ColorRect.new()
	beat_dot.custom_minimum_size = Vector2(12, 12)
	beat_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	beat_dot.color = Color(0.1, 0.9, 1.0, 1.0)
	title_row.add_child(beat_dot)

	title_label = Label.new()
	title_label.text = "NEON SINGULARITY // EVENT HORIZON"
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0, 0.95))
	title_row.add_child(title_label)

	act_label = Label.new()
	act_label.text = "01 // QUANTUM GENESIS"
	act_label.add_theme_font_size_override("font_size", 14)
	act_label.add_theme_color_override("font_color", Color(0.18, 0.86, 1.0, 0.92))
	tl_box.add_child(act_label)

	stats_label = Label.new()
	stats_label.text = "00:00.0 / 01:12.0  |  128 BPM  |  AUTO-CAM"
	stats_label.add_theme_font_size_override("font_size", 12)
	stats_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.92, 0.82))
	tl_box.add_child(stats_label)

	# Center cinematic Act Title Card
	center_card = VBoxContainer.new()
	center_card.set_anchors_preset(Control.PRESET_CENTER)
	center_card.offset_left = -360.0
	center_card.offset_right = 360.0
	center_card.offset_top = -55.0
	center_card.offset_bottom = 55.0
	center_card.alignment = BoxContainer.ALIGNMENT_CENTER
	center_card.modulate.a = 0.0
	hud_root.add_child(center_card)

	center_title = Label.new()
	center_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_title.add_theme_font_size_override("font_size", 36)
	center_title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	center_card.add_child(center_title)

	center_sub = Label.new()
	center_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_sub.add_theme_font_size_override("font_size", 15)
	center_sub.add_theme_color_override("font_color", Color(0.25, 0.88, 1.0, 0.92))
	center_card.add_child(center_sub)

	# Bottom bar: Live Spectrum + Progress + Controls
	var bottom_anchor := Control.new()
	bottom_anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_anchor.offset_top = -76.0
	bottom_anchor.offset_left = 24.0
	bottom_anchor.offset_right = -24.0
	bottom_anchor.offset_bottom = -12.0
	bottom_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(bottom_anchor)

	# Live EQ bars on bottom right
	var eq_box := HBoxContainer.new()
	eq_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	eq_box.offset_left = -220.0
	eq_box.offset_top = 0.0
	eq_box.offset_right = 0.0
	eq_box.offset_bottom = 34.0
	eq_box.alignment = BoxContainer.ALIGNMENT_END
	eq_box.add_theme_constant_override("separation", 4)
	bottom_anchor.add_child(eq_box)

	for i in range(BAR_COUNT):
		var col_wrap := Control.new()
		col_wrap.custom_minimum_size = Vector2(7, 34)
		eq_box.add_child(col_wrap)

		var bar := ColorRect.new()
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -4.0
		bar.color = Color(0.12, 0.85, 1.0, 0.88)
		col_wrap.add_child(bar)
		eq_bars.append(bar)

	# Controls hint on bottom left
	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "[1/2/3/4] Act  |  [Space] Pause  |  [C] Free-Cam  |  [H] HUD  |  [R] Restart  |  Gemini 4 Neon"
	ctrl_lbl.position = Vector2(0, 14)
	ctrl_lbl.add_theme_font_size_override("font_size", 12)
	ctrl_lbl.add_theme_color_override("font_color", Color(0.75, 0.84, 0.94, 0.82))
	bottom_anchor.add_child(ctrl_lbl)

	# Progress bar track
	var prog_bg := ColorRect.new()
	prog_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	prog_bg.offset_top = -8.0
	prog_bg.offset_bottom = -2.0
	prog_bg.color = Color(0.15, 0.22, 0.34, 0.65)
	bottom_anchor.add_child(prog_bg)

	progress_fill = ColorRect.new()
	progress_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	progress_fill.anchor_right = 0.0
	progress_fill.color = Color(0.15, 0.88, 1.0, 0.95)
	prog_bg.add_child(progress_fill)


func show_title_card(main_text: String, sub_text: String, duration: float = 3.5) -> void:
	if not center_title or not center_sub:
		return
	center_title.text = main_text
	center_sub.text = sub_text
	_card_duration = duration
	_card_timer = duration


func update_hud(delta: float, time_sec: float, duration_sec: float, audio: Dictionary,
				paused: bool, free_cam: bool, col_a: Color, col_b: Color) -> void:
	if not hud_root:
		return

	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))
	var high := float(audio.get("high", 0.0))
	var snare := float(audio.get("snare", 0.0))

	act_label.text = str(audio.get("act_name", "01 // QUANTUM GENESIS"))
	act_label.add_theme_color_override("font_color", col_a.lightened(0.15))

	var cam_str := "FREE-CAM (WASD+Mouse)" if free_cam else "AUTO-CAM"
	var state_str := " [PAUSED]" if paused else ""
	stats_label.text = "%s / %s  |  128 BPM  |  %d FPS  |  %s%s" % [
		_fmt_time(time_sec),
		_fmt_time(duration_sec),
		Engine.get_frames_per_second(),
		cam_str,
		state_str,
	]

	beat_dot.color = col_a.lerp(col_b, kick).lightened(kick * 0.4)
	progress_fill.anchor_right = clampf(time_sec / maxf(duration_sec, 0.01), 0.0, 1.0)
	progress_fill.color = col_a.lerp(col_b, 0.45)

	# Animate 20-band visualizer from bass/mid/high + kick/snare
	for i in range(eq_bars.size()):
		var f := float(i) / float(BAR_COUNT - 1)
		var val := 0.0
		if f < 0.33:
			val = bass * (0.8 + 0.35 * sin(time_sec * 11.0 + float(i))) + kick * 0.45
		elif f < 0.68:
			val = mid * (0.85 + 0.3 * cos(time_sec * 14.0 + float(i) * 1.4)) + snare * 0.35
		else:
			val = high * (0.9 + 0.35 * sin(time_sec * 19.0 + float(i) * 2.1))
		var h := clampf(val, 0.08, 1.0) * 32.0
		eq_bars[i].offset_top = -h
		eq_bars[i].color = col_a.lerp(col_b, f)

	# Fade cinematic act title card
	if _card_timer > 0.0:
		_card_timer = maxf(0.0, _card_timer - delta)
		var elapsed := _card_duration - _card_timer
		var alpha := 1.0
		if elapsed < 0.45:
			alpha = elapsed / 0.45
		elif _card_timer < 0.85:
			alpha = _card_timer / 0.85
		center_card.modulate.a = clampf(alpha, 0.0, 1.0)
	else:
		center_card.modulate.a = 0.0


func toggle_hud() -> void:
	if hud_root:
		hud_root.visible = not hud_root.visible


func _fmt_time(sec: float) -> String:
	var s := maxf(sec, 0.0)
	var mins := int(s) / 60
	var rem := s - float(mins * 60)
	return "%02d:%04.1f" % [mins, rem]
