extends CanvasLayer
class_name HudController

var _panel: PanelContainer = null
var _title_lbl: Label = null
var _act_lbl: Label = null
var _time_lbl: Label = null
var _meter_rms: ProgressBar = null
var _meter_kick: ProgressBar = null
var _meter_snare: ProgressBar = null
var _controls_lbl: Label = null
var _credits_lbl: Label = null


func setup() -> void:
	layer = 20

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_vbox)

	# Top-left telemetry card
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.09, 0.68)
	style.border_color = Color(0.15, 0.72, 1.0, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	root_vbox.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.text = "KINETIC SINGULARITY // 4.7"
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", Color(0.75, 0.94, 1.0))
	vbox.add_child(_title_lbl)

	_act_lbl = Label.new()
	_act_lbl.text = "ACT I // QUANTUM LATTICE"
	_act_lbl.add_theme_font_size_override("font_size", 13)
	_act_lbl.add_theme_color_override("font_color", Color(0.95, 0.48, 0.78))
	vbox.add_child(_act_lbl)

	_time_lbl = Label.new()
	_time_lbl.text = "00:00.00 / 01:00.00  |  128 BPM  |  BAR 01"
	_time_lbl.add_theme_font_size_override("font_size", 12)
	_time_lbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95))
	vbox.add_child(_time_lbl)

	var meters_hbox := HBoxContainer.new()
	meters_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(meters_hbox)

	_meter_rms = _make_meter("RMS", Color(0.15, 0.82, 1.0), meters_hbox)
	_meter_kick = _make_meter("KICK", Color(1.0, 0.25, 0.58), meters_hbox)
	_meter_snare = _make_meter("SNARE", Color(1.0, 0.82, 0.28), meters_hbox)

	# Spacer
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(spacer)

	# Act IV Credits Scroller
	_credits_lbl = Label.new()
	_credits_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits_lbl.add_theme_font_size_override("font_size", 16)
	_credits_lbl.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0, 0.92))
	_credits_lbl.text = "GREETINGS TO ALL AGENTIC DEMOSCENERS  //  GODOT 4.7 FORWARD+  //  METAL COMPUTE + SDF + 2400x MULTIMESH"
	_credits_lbl.visible = false
	root_vbox.add_child(_credits_lbl)

	# Bottom controls bar
	_controls_lbl = Label.new()
	_controls_lbl.text = "[1-4] Act  |  [Space] Pause  |  [C] Free-Cam  |  [H] HUD  |  [R] Restart  |  [ESC] Launcher"
	_controls_lbl.add_theme_font_size_override("font_size", 12)
	_controls_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95, 0.82))
	root_vbox.add_child(_controls_lbl)


func _make_meter(label_text: String, tint: Color, parent: Control) -> ProgressBar:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(78, 0)
	parent.add_child(box)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", tint)
	box.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(78, 8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = tint
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return bar


func update_hud(
	t: float,
	duration: float,
	act_name: String,
	rms: float,
	kick: float,
	snare: float,
	paused: bool,
	free_cam: bool,
	hud_visible: bool
) -> void:
	visible = hud_visible
	if not hud_visible:
		return

	_act_lbl.text = act_name + ("  [PAUSED]" if paused else "") + ("  [FREE-CAM]" if free_cam else "")
	var bar_num := int(floor(t / 1.875)) + 1
	_time_lbl.text = "%05.2fs / %05.2fs  |  128 BPM  |  BAR %02d" % [t, duration, clampi(bar_num, 1, 32)]
	_meter_rms.value = rms
	_meter_kick.value = kick
	_meter_snare.value = snare

	_credits_lbl.visible = (t >= 48.0)
	if _credits_lbl.visible:
		var pulse := 0.75 + 0.25 * sin(t * 4.0)
		_credits_lbl.modulate = Color(1.0, 1.0, 1.0, pulse)
