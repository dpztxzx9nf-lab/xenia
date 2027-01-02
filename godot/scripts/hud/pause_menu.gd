extends CanvasLayer
## The open world's pause menu. The world is shared, so it goes on; only this player's controls
## are held, the same way the full map and the settings hold them.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const LOBBY := "res://scenes/lobby.tscn"
const INK := UiKit.INK
const MUTED := UiKit.MUTED
const PANEL := UiKit.PLATE
## What the menu itself needs. Every other key and button stops here.
const MENU_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]

var is_open := false

var _world: Node
var _resume: Button
var _settings: Button
var _core: Button
var _journal: Button
var _skills: Button
var _skip: Button
var _clan: Button


func setup(world: Node) -> void:
	_world = world
	name = "PauseMenu"
	layer = 29  # Under the settings.
	visible = false
	add_to_group(HudCurtain.KEEP)


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var panel := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = PANEL
	skin.set_corner_radius_all(12)
	skin.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", skin)
	middle.add_child(panel)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 340
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	_words(stack, "PAUSED", 30, INK)
	_words(stack, "The world keeps going while you are here", 15, MUTED)
	_resume = _button(stack, "RESUME", resume)
	_settings = _button(stack, "SETTINGS", func() -> void: Settings.open_menu(_settings))
	_journal = _button(stack, "JOURNAL", _open_journal)
	_skills = _button(stack, "SKILLS", _open_skills)
	_core = _button(stack, "PLACE BASE CORE", _place_core)
	_clan = _button(stack, "CLAN", _open_clan)
	_skip = _button(stack, "SKIP FIRST STEPS", _skip_steps)
	_button(stack, "RETURN TO LOBBY", return_to_lobby)
	preload("res://scripts/menu_feedback.gd").install(middle)


func _exit_tree() -> void:
	if is_open:
		is_open = false
		Boot.map_open = false


func open() -> void:
	if is_open or Boot.map_open or Settings.menu_open():
		return
	is_open = true
	visible = true
	var bases: Variant = _world.get("player_bases")
	_core.visible = is_instance_valid(bases) and not _world.player.dying
	if _core.visible:
		_core.text = bases.place_words()
	_skills.visible = _world.get("skill_panel") != null and not _world.player.dying and not _world.player.in_match
	_journal.visible = _world.get("stories") != null and not _world.player.dying
	_clan.visible = _world.get("clans") != null and not _world.player.dying
	_skip.visible = _world.get("first_steps") != null
	# Last in the world, so it hears input before the game does.
	_world.move_child(self, -1)
	# F10 opens the settings from here, but only while this is up.
	_settings.add_to_group(&"pause_settings")
	HudCurtain.of(_world).hold(&"pause")
	_hold()
	_resume.grab_focus()


func resume() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_settings.remove_from_group(&"pause_settings")
	HudCurtain.of(_world).release(&"pause")
	Boot.map_open = false
	Input.mouse_mode = Boot.gameplay_mouse_mode()


func _place_core() -> void:
	resume()
	_world.player_bases.start_placing()


func _open_journal() -> void:
	resume()
	_world.stories.open_journal()


func _open_clan() -> void:
	resume()
	_world.clans.open_roster()


## The button for it is one that many controllers do not have.
func _open_skills() -> void:
	resume()
	_world.skill_panel.show_skills()


func _skip_steps() -> void:
	_world.first_steps.skip()
	resume()


func return_to_lobby() -> void:
	resume()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(LOBBY)


func _process(_delta: float) -> void:
	# A respawn can take the pointer back while this is open.
	if is_open:
		_hold()


func _hold() -> void:
	Boot.map_open = true
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not is_open or Settings.menu_open():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		# The same button may also crouch.
		Controller.consume_gameplay_button(event)
		resume()
		get_viewport().set_input_as_handled()
	elif _is_game_input(event):
		get_viewport().set_input_as_handled()


func _is_game_input(event: InputEvent) -> bool:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return false
	if event is InputEventKey and event.physical_keycode == KEY_F10:
		return false
	return not MENU_ACTIONS.any(func(action: StringName) -> bool: return event.is_action(action))


func _words(into: Control, text: String, size: int, tint: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)


func _button(into: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	into.add_child(button)
	return button
