extends CanvasLayer
class_name SignalHud

## Minimal broadcast HUD: act card, timecode, an audio meter fed by the analysed
## envelopes, and the control legend. Toggle with [H]; it never blocks the picture.

const FONT_SIZE_TITLE := 26
const FONT_SIZE_META := 13
const METER_SEGMENTS := 48

var _root: Control
var _act_label: Label
var _sub_label: Label
var _time_label: Label
var _meta_label: Label
var _legend: Label
var _meter: ColorRect
var _meter_bg: ColorRect
var _paused_stamp: Label
var _act_names: Array = []
var _act_subs: Array = []
var _duration := 72.0


func setup(act_names: Array, act_subs: Array, duration: float) -> void:
	_act_names = act_names
	_act_subs = act_subs
	_duration = duration
	layer = 30
	_build()


func _build() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	_root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var top := Label.new()
	top.name = "StationID"
	top.text = "SIGNAL // DER LETZTE KANAL"
	top.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	top.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0, 0.92))
	vbox.add_child(top)

	_act_label = Label.new()
	_act_label.name = "ActLabel"
	_act_label.add_theme_font_size_override("font_size", 17)
	_act_label.add_theme_color_override("font_color", Color(0.35, 0.92, 0.72, 0.95))
	vbox.add_child(_act_label)

	_sub_label = Label.new()
	_sub_label.name = "ActSubtitle"
	_sub_label.add_theme_font_size_override("font_size", FONT_SIZE_META)
	_sub_label.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90, 0.75))
	vbox.add_child(_sub_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# bottom row: timecode + meter + legend
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 18)
	vbox.add_child(bottom)

	_time_label = Label.new()
	_time_label.name = "Timecode"
	_time_label.add_theme_font_size_override("font_size", 20)
	_time_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.9))
	bottom.add_child(_time_label)

	var meter_box := VBoxContainer.new()
	meter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(meter_box)

	_meta_label = Label.new()
	_meta_label.name = "Meta"
	_meta_label.add_theme_font_size_override("font_size", FONT_SIZE_META)
	_meta_label.add_theme_color_override("font_color", Color(0.55, 0.72, 0.88, 0.85))
	meter_box.add_child(_meta_label)

	var meter_holder := Control.new()
	meter_holder.custom_minimum_size = Vector2(0, 14)
	meter_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter_box.add_child(meter_holder)

	_meter_bg = ColorRect.new()
	_meter_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_meter_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_bg.color = Color(0.10, 0.14, 0.20, 0.55)
	meter_holder.add_child(_meter_bg)

	_meter = ColorRect.new()
	_meter.name = "Meter"
	_meter.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_meter.anchor_right = 0.0
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.color = Color(0.30, 0.95, 0.70, 0.95)
	meter_holder.add_child(_meter)

	_legend = Label.new()
	_legend.name = "Legend"
	_legend.add_theme_font_size_override("font_size", FONT_SIZE_META)
	_legend.add_theme_color_override("font_color", Color(0.58, 0.68, 0.82, 0.72))
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_legend.size_flags_horizontal = Control.SIZE_SHRINK_END
	bottom.add_child(_legend)

	_paused_stamp = Label.new()
	_paused_stamp.name = "PausedStamp"
	_paused_stamp.text = "PAUSE"
	_paused_stamp.add_theme_font_size_override("font_size", 34)
	_paused_stamp.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 0.92))
	_paused_stamp.set_anchors_preset(Control.PRESET_CENTER)
	_paused_stamp.visible = false
	_root.add_child(_paused_stamp)


func set_act(index: int, title: String, subtitle: String) -> void:
	if _act_label != null:
		_act_label.text = title
	if _sub_label != null:
		_sub_label.text = subtitle


func set_paused(value: bool) -> void:
	if _paused_stamp != null:
		_paused_stamp.visible = value


func set_free_cam(value: bool) -> void:
	if _legend != null:
		_legend.text = _legend_text(value)


func set_visible_layer(value: bool) -> void:
	if _root != null:
		_root.visible = value


func tick(t: float, rms: float, kick: float, snare: float, onset: float,
		glitch: float, whiteout: float, bpm: float, fade: float) -> void:
	if _root == null or not _root.visible:
		return
	if _time_label != null:
		_time_label.text = "%02d:%02d.%02d" % [int(t) / 60, int(t) % 60, int(fmod(t, 1.0) * 100)]
	if _meter != null:
		var level := clampf(rms * 1.35 + kick * 0.4 + onset * 0.3, 0.0, 1.0)
		_meter.anchor_right = level
		var hue := lerpf(0.34, 0.02, clampf(level * 1.15 - 0.35, 0.0, 1.0))
		_meter.color = Color.from_hsv(hue, 0.72, 0.98, 0.95)
	if _meta_label != null:
		var bits: Array[String] = []
		bits.append("T %.2fs" % t)
		if bpm > 0.0:
			bits.append("%.0f BPM" % bpm)
		bits.append("SYNC %.2f" % (1.0 - glitch))
		if whiteout > 0.001:
			bits.append("WHITEOUT %.2f" % whiteout)
		bits.append("FADE %.2f" % fade)
		_meta_label.text = "  ·  ".join(bits)
	if _legend != null and _legend.text.is_empty():
		_legend.text = _legend_text(false)


func _legend_text(free_cam: bool) -> String:
	var base := "[1..4] Akt  ·  [Space] Pause  ·  [H] HUD  ·  [R] Neustart  ·  [ESC] Launcher"
	if free_cam:
		return "[WASD/QE] Bewegen · Maus Blick · " + base
	return "[C] Free-Cam  ·  " + base
