extends CanvasLayer

## Global Autoload: provides [ESC] return-to-launcher from any demo entry.

const LAUNCHER_SCENE := "res://scenes/launcher.tscn"

var badge_label: Label


func _ready() -> void:
	layer = 100
	badge_label = Label.new()
	badge_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge_label.offset_left = -180.0
	badge_label.offset_top = 14.0
	badge_label.offset_right = -16.0
	badge_label.offset_bottom = 40.0
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_label.text = "[ESC] LAUNCHER"
	badge_label.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0, 0.75))
	add_child(badge_label)
	_sync_visibility()


func _process(_delta: float) -> void:
	_sync_visibility()


func _sync_visibility() -> void:
	if not badge_label or not get_tree() or not get_tree().current_scene:
		return
	var scene_path := get_tree().current_scene.scene_file_path
	badge_label.visible = (scene_path != LAUNCHER_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if get_tree() and get_tree().current_scene and get_tree().current_scene.scene_file_path != LAUNCHER_SCENE:
			return_to_launcher()


func return_to_launcher() -> void:
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ResourceLoader.exists(LAUNCHER_SCENE):
		get_tree().change_scene_to_file(LAUNCHER_SCENE)
