extends CanvasLayer
## Punchy 3-column skill drawer. [O] opens and closes it.

const Trees := preload("res://scripts/skill_tree/run_skill_tree.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const KEY := KEY_O
const PAD := JOY_BUTTON_MISC1
const SLATE := Color("1B212C")
const CREAM := Color("FFF3E6")
const TEAL := Color("3FD6C2")
const AMBER := Color("FFBA73")
const MUTED := Color("AEBBC9")
const GOOD := Color("6FE07F")
const LOCKED := Color("5A6570")

var open := false
var trees: Node
var world: Node
var player: Node

var _dim: ColorRect
var _drawer: PanelContainer
var _points: Label
var _xp: Label
var _columns: HBoxContainer
var _hint: Label
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func setup(host: Node, skills: Node, who: Node) -> void:
	world = host
	trees = skills
	player = who
	name = "RunSkillPanel"
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS


func ui_open() -> bool:
	return open


func _ready() -> void:
	_build()
	visible = false
	if trees and trees.has_signal("changed") and not trees.changed.is_connected(_refresh):
		trees.changed.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY:
		if _blocked():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == PAD:
		if _blocked():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if open and (Boot.map_open or player.dying):
		close()


func toggle() -> void:
	if open:
		close()
	else:
		show_panel()


func show_panel() -> void:
	open = true
	visible = true
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	player.overlay_locked = true


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = _prior_mouse


func _blocked() -> bool:
	if Boot.map_open:
		return true
	if not open and player != null and player.get("overlay_locked") == true:
		return true
	if player != null and player.get("chat_controls_locked") and player.chat_controls_locked:
		return true
	if world != null and world.get("hud") != null and world.hud != null and world.hud.has_method("paused") and world.hud.paused():
		return true
	return false


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.05, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.offset_left = -460
	_drawer.offset_right = 460
	_drawer.offset_top = -250
	_drawer.offset_bottom = 250
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE
	style.border_color = TEAL
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	_drawer.add_theme_stylebox_override("panel", style)
	add_child(_drawer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_drawer.add_child(col)
	var title := Label.new()
	title.text = "SKILL TREE"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", CREAM)
	HUD_PREFS.contrast_label(title)
	col.add_child(title)
	_points = Label.new()
	_points.add_theme_color_override("font_color", AMBER)
	col.add_child(_points)
	_xp = Label.new()
	_xp.add_theme_color_override("font_color", MUTED)
	col.add_child(_xp)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 12)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_columns)
	_hint = Label.new()
	_hint.text = "[O] close    Click a lit perk to spend a point"
	_hint.add_theme_color_override("font_color", MUTED)
	col.add_child(_hint)


func _refresh() -> void:
	if trees == null or _columns == null:
		return
	_points.text = "LEVEL %d    SKILL POINTS %d" % [int(trees.level), int(trees.points)]
	_xp.text = "XP %d / %d" % [int(trees.xp), int(trees.xp_to_next())]
	for child in _columns.get_children():
		child.queue_free()
	for tree: Dictionary in Trees.TREES:
		_columns.add_child(_column(tree))


func _column(tree: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	var head := Label.new()
	head.text = String(tree["title"])
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", TEAL)
	box.add_child(head)
	var blurb := Label.new()
	blurb.text = String(tree["blurb"])
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.add_theme_color_override("font_color", MUTED)
	box.add_child(blurb)
	for perk: Dictionary in tree["perks"]:
		box.add_child(_perk_button(perk))
	return box


func _perk_button(perk: Dictionary) -> Button:
	var id := String(perk["id"])
	var btn := Button.new()
	btn.text = String(perk["title"])
	btn.tooltip_text = String(perk["tip"])
	btn.custom_minimum_size = Vector2(0, 36)
	var owned: bool = trees.has_perk(id)
	var ready: bool = trees.can_unlock(id)
	btn.disabled = owned or not ready
	if owned:
		btn.modulate = GOOD
		btn.text = "%s  ✓" % perk["title"]
	elif ready:
		btn.modulate = AMBER
	else:
		btn.modulate = LOCKED
	btn.pressed.connect(func() -> void:
		if trees.unlock(id):
			_refresh()
	)
	return btn
