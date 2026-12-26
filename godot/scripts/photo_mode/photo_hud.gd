extends CanvasLayer
## Photo-mode overlay: fly hints, filter name, snap, gallery and a toast.

const TopBanners := preload("res://scripts/hud/top_banners.gd")

signal snap_pressed
signal gallery_pressed
signal filter_pressed
signal exit_pressed

var manager: Node

var _root: Control
var _hint: Label
var _filter: Label
var _toast: Label
var _toast_left := 0.0
var _grade: ColorRect
var _hidden := false


func setup(owner: Node) -> void:
	manager = owner
	name = "PhotoHud"
	layer = 24
	add_to_group(&"over_the_hud")


func _ready() -> void:
	_grade = ColorRect.new()
	_grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade.color = Color(1, 1, 1, 0)
	add_child(_grade)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_hint = _label(Vector2(28, 24), Vector2(720, 86), 16)
	_hint.text = "PHOTO MODE    WASD fly    SPACE / CTRL up / down    Q / E tilt    WHEEL FOV\nSNAP  Enter or Snap    H hide HUD    G gallery    P / ESC leave"
	_root.add_child(_hint)

	_filter = _label(Vector2(28, 112), Vector2(420, 28), 18)
	_root.add_child(_filter)

	var bar := HBoxContainer.new()
	bar.position = Vector2(28, 150)
	bar.add_theme_constant_override("separation", 10)
	_root.add_child(bar)
	bar.add_child(_button("SNAP", func() -> void: snap_pressed.emit()))
	bar.add_child(_button("FILTER", func() -> void: filter_pressed.emit()))
	bar.add_child(_button("GALLERY", func() -> void: gallery_pressed.emit()))
	bar.add_child(_button("LEAVE", func() -> void: exit_pressed.emit()))

	_toast = _label(Vector2(0, 0), Vector2(520, 36), 20)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -260
	_toast.offset_right = 260
	_toast.offset_top = 196  # Under the controls.
	_toast.offset_bottom = 232
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	add_child(_toast)
	TopBanners.join(_toast, TopBanners.Row.PHOTO)
	visible = false


func set_photo_visible(on: bool) -> void:
	visible = on
	if on:
		_hidden = false
		_root.visible = true


## A word about a saved highlight during play, without the photo controls.
func show_toast_only() -> void:
	visible = true
	_root.visible = false


func toggle_chrome() -> void:
	_hidden = not _hidden
	_root.visible = not _hidden


func chrome_visible() -> bool:
	return visible and _root.visible


func set_filter_name(title: String) -> void:
	_filter.text = "FILTER    %s" % title.to_upper()


func set_grade(color: Color) -> void:
	_grade.color = color


func toast(text: String, seconds: float = 2.2) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = seconds


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false


func _label(at: Vector2, size: Vector2, font: int) -> Label:
	var label := Label.new()
	label.position = at
	label.size = size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color("16141A"))
	label.add_theme_constant_override("outline_size", 6)
	return label


func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(110, 36)
	button.pressed.connect(pressed)
	return button
