extends CanvasLayer
## A small stance word: Stand, Crouch or Prone. It stays quiet while standing and
## fades in only while the body is low, so the rest of the HUD stays clear.

var player: CharacterBody3D
var _label: Label
var _shown := 0.0


func setup(body: CharacterBody3D) -> void:
	player = body
	name = "StanceHud"
	layer = 6


func _ready() -> void:
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color(0.93, 0.95, 0.90, 0.0))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)
	_place()


func _process(delta: float) -> void:
	if _label == null:
		return
	_place()
	var word := _word()
	var want := 0.0 if word == "STAND" or word == "" else 1.0
	_shown = move_toward(_shown, want, delta * 6.0)
	_label.text = word.capitalize()
	_label.modulate.a = _shown
	_label.visible = _shown > 0.02


func shown_word() -> String:
	return _word()


func _word() -> String:
	if player == null or not is_instance_valid(player) or player.dying:
		return ""
	if player.stealth and player.stealth.is_prone():
		return "PRONE"
	if player.net_prone:
		return "PRONE"
	if player.net_crouching or (player.stealth and player.stealth.is_crouch()):
		return "CROUCH"
	if player.movement_tech and String(player.movement_tech.pose_kind) in ["slide", "dive"]:
		return "CROUCH" if String(player.movement_tech.pose_kind) == "slide" else "PRONE"
	return "STAND"


func _place() -> void:
	if _label == null:
		return
	var view := get_viewport().get_visible_rect().size
	_label.position = Vector2(28.0, view.y - 86.0)
