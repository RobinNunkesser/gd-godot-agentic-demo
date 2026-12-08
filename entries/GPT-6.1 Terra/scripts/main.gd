extends Control

const DURATION := 72.0
const ACT_LENGTH := 24.0
const BPM := 120.0
const ACT_NAMES := ["01 / EMERGENCE", "02 / TRANSMISSION", "03 / RESONANCE"]
const ACT_SUBTITLES := ["THE SIGNAL BECOMES MATTER", "THROUGH THE MACHINE", "EVERYTHING RETURNS TO LIGHT"]

@onready var visual: ColorRect = $Visual
@onready var music: AudioStreamPlayer = $Music

var clock := 0.0
var paused := false
var hud_visible := true
var heading: Label
var subtitle: Label
var number: Label
var progress: ColorRect
var hud: Control


func _ready() -> void:
	_build_hud()
	music.tree_exiting.connect(_stop_music)
	music.play()
	_update_visuals()


func _stop_music() -> void:
	music.stop()
	# AudioServer releases stopped playbacks asynchronously (Godot issue #76745).
	OS.delay_msec(150)


func _process(_delta: float) -> void:
	if not paused:
		if music.playing:
			clock = clampf(music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency(), 0.0, DURATION)
		else:
			clock = DURATION
	_update_visuals()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			seek_to_act(0)
		KEY_2:
			seek_to_act(1)
		KEY_3:
			seek_to_act(2)
		KEY_SPACE:
			set_paused(not paused)
		KEY_H:
			hud_visible = not hud_visible
			hud.visible = hud_visible
		_:
			return
	get_viewport().set_input_as_handled()


func seek_to_act(index: int) -> void:
	if index < 0 or index >= ACT_NAMES.size():
		push_error("Invalid act index: %d" % index)
		return
	clock = index * ACT_LENGTH
	music.stream_paused = false
	music.play(clock)
	music.stream_paused = paused
	_update_visuals()


func set_paused(value: bool) -> void:
	paused = value
	music.stream_paused = value
	_update_visuals()


func _update_visuals() -> void:
	var act := mini(int(clock / ACT_LENGTH), ACT_NAMES.size() - 1)
	var beat_position := clock * BPM / 60.0
	var beat_pulse := exp(-fmod(beat_position, 1.0) * 7.0)
	var material := visual.material as ShaderMaterial
	material.set_shader_parameter("clock", clock)
	material.set_shader_parameter("act", act)
	material.set_shader_parameter("beat_pulse", beat_pulse)
	heading.text = ACT_NAMES[act]
	subtitle.text = ACT_SUBTITLES[act]
	number.text = "%02d:%02d  /  01:12%s" % [int(clock) / 60, int(clock) % 60, "  // PAUSED" if paused else ""]
	progress.anchor_right = clock / DURATION
	var local_time := fmod(clock, ACT_LENGTH)
	var reveal := smoothstep(0.0, 1.5, local_time) * (1.0 - smoothstep(19.0, 23.8, local_time))
	heading.modulate.a = reveal
	subtitle.modulate.a = reveal


func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)

	var title := _label("P H A S E   /   M A T T E R", 19, Color(0.8, 0.93, 1.0))
	title.position = Vector2(48, 34)
	hud.add_child(title)
	var author := _label("A REALTIME AUDIOVISUAL EXPERIMENT  /  GPT-6.1 TERRA", 11, Color(0.48, 0.68, 0.76))
	author.position = Vector2(49, 62)
	hud.add_child(author)

	heading = _label("", 32, Color(0.95, 0.99, 1.0))
	heading.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	heading.position = Vector2(48, -176)
	hud.add_child(heading)
	subtitle = _label("", 13, Color(0.55, 0.9, 0.95))
	subtitle.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	subtitle.position = Vector2(50, -129)
	hud.add_child(subtitle)

	var controls := _label("[1 / 2 / 3] ACT     [SPACE] PAUSE     [H] HUD", 11, Color(0.58, 0.71, 0.76))
	controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	controls.position = Vector2(49, -55)
	hud.add_child(controls)
	number = _label("", 12, Color(0.74, 0.86, 0.88))
	number.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	number.position = Vector2(-190, -55)
	number.size = Vector2(142, 20)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(number)

	var track := ColorRect.new()
	track.color = Color(0.4, 0.7, 0.75, 0.22)
	track.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	track.offset_left = 48
	track.offset_right = -48
	track.offset_top = -27
	track.offset_bottom = -25
	hud.add_child(track)
	progress = ColorRect.new()
	progress.color = Color(0.6, 1.0, 0.95, 0.9)
	progress.anchor_bottom = 1.0
	track.add_child(progress)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
