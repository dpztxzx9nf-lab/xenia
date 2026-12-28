extends CanvasLayer
## The ringside board up close: who is in, and what is played. Whoever was there first picks.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Look := preload("res://scripts/weapon_mods/weapon_mod_bench_ui.gd")
const Games := preload("res://scripts/matches/match_games.gd")
const Boards := preload("res://scripts/matches/pit_boards.gd")

const GOLD := Color("F2B632")
const SIZE := Vector2(860.0, 560.0)

var buttons: Dictionary[String, Button] = {}

var _desk: Node3D  # matches_manager.gd
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _about: Label
var _note: Label
var _people: VBoxContainer
var _painted := ""


func setup(desk: Node3D) -> void:
	name = "PitBoardUi"
	layer = 12
	visible = false
	_desk = desk


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_desk.player.overlay_locked = true
	_painted = ""
	refresh()
	buttons["start" if not buttons["start"].disabled else "leave"].grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(_desk.player):
		_desk.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -SIZE.x * 0.5
	_panel.offset_right = SIZE.x * 0.5
	_panel.offset_top = -SIZE.y * 0.5
	_panel.offset_bottom = SIZE.y * 0.5
	_panel.pivot_offset = SIZE * 0.5
	_panel.add_theme_stylebox_override("panel", Look._skin(Look.PLATE, GOLD, 20))
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	_panel.add_child(stack)
	stack.add_child(Look._label("THE PIT", 27, GOLD))
	var games := _row(stack)
	for i in Games.NAMES.size():
		_add(games, "game%d" % i, Games.NAMES[i], func() -> void: _desk.ask_board("set", {"game": i}), true)
	_about = Look._label("", 16, Look.INK)
	stack.add_child(_about)
	var goals := _row(stack)
	for i in 4:
		_add(goals, "goal%d" % i, "", func() -> void: _pick_goal(i), true)
	var guns := GridContainer.new()
	guns.columns = 4
	guns.add_theme_constant_override("h_separation", 6)
	guns.add_theme_constant_override("v_separation", 6)
	stack.add_child(guns)
	for i in Games.SETS.size():
		_add(guns, "guns%d" % i, Games.SETS[i][0], func() -> void: _desk.ask_board("set", {"guns": i}), true)
	_people = VBoxContainer.new()
	_people.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_people.add_theme_constant_override("separation", 3)
	stack.add_child(_people)
	_note = Look._label("", 14, Look.MUTED)
	stack.add_child(_note)
	var foot := _row(stack)
	_add(foot, "side", "SWITCH SIDES", func() -> void: _desk.ask_board("side"))
	_add(foot, "leave", "STEP BACK", func() -> void:
		_desk.ask_board("off")
		close())
	_add(foot, "start", "START", func() -> void: _desk.ask_board("start"))


func _row(into: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	into.add_child(row)
	return row


func _add(into: Control, id: String, words: String, press: Callable, stays := false) -> void:
	var button := Look._button(words, func() -> void:
		press.call()
		_painted = "")
	button.toggle_mode = stays
	if stays:
		# What is picked shows whoever may change it.
		var picked := StyleBoxFlat.new()
		picked.bg_color = Color(GOLD, 0.16)
		picked.border_color = GOLD
		picked.set_border_width_all(2)
		picked.set_corner_radius_all(4)
		for state: String in ["pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, picked)
			button.add_theme_color_override("font_%s_color" % state, GOLD)
	into.add_child(button)
	buttons[id] = button


func _pick_goal(i: int) -> void:
	var goals: Array = Games.GOALS[_desk.lobby()["game"]]
	if i < goals.size():
		_desk.ask_board("set", {"goal": goals[i]})


func refresh() -> void:
	var lobby: Dictionary = _desk.lobby()
	if not _open or lobby.is_empty():
		return
	var said := str(lobby)
	if said == _painted:
		return
	_painted = said
	var ids: Array = lobby["who"].keys()
	var me: int = Net.local_id
	var mine: bool = not ids.is_empty() and ids[0] == me
	var game: int = lobby["game"]
	for i in Games.NAMES.size():
		_mark("game%d" % i, i == game, mine)
	_about.text = Games.WORDS[game]
	for i in 4:
		var goals: Array = Games.GOALS[game]
		var button := buttons["goal%d" % i]
		button.visible = i < goals.size() and goals[i] > 0
		if button.visible:
			button.text = Games.goal_words(game, goals[i])
			_mark("goal%d" % i, goals[i] == lobby["goal"], mine)
	for i in Games.SETS.size():
		buttons["guns%d" % i].visible = Games.picks_guns(game)
		_mark("guns%d" % i, i == lobby["guns"], mine)
	for old in _people.get_children():
		_people.remove_child(old)
		old.queue_free()
	for id: int in ids:
		var side: int = lobby["who"][id]
		var words: String = _desk.title_of(id).to_upper()
		var score: String = "" if id == me else _desk.book.words(_desk.uid_of(id))
		var line := HBoxContainer.new()
		var who := Look._label(words, 18, Boards.SIDES[side] if Games.has_sides(game) else Look.INK)
		who.custom_minimum_size.x = 300.0
		line.add_child(who)
		line.add_child(Look._label("You" if id == me else score.capitalize(), 15, Look.MUTED))
		_people.add_child(line)
	_note.text = _words(ids, mine, game, lobby)
	buttons["side"].visible = Games.has_sides(game)
	buttons["start"].disabled = not mine or ids.size() < Games.LEAST[game]
	buttons["start"].visible = mine or ids.is_empty()


func _words(ids: Array, mine: bool, game: int, lobby: Dictionary) -> String:
	if ids.is_empty():
		return ""
	if ids.size() < Games.LEAST[game]:
		return "Waiting for one more. Friends join at this board."
	if not mine:
		return "%s picks the game and starts it." % _desk.title_of(ids[0])
	if Games.has_sides(game) and (not lobby["who"].values().has(0) or not lobby["who"].values().has(1)):
		return "Both sides need somebody."
	if ids.size() > Games.MOST[game]:
		return "The first two at the board fight. The rest have the best seats."
	return ""


func _mark(id: String, on: bool, can: bool) -> void:
	buttons[id].set_pressed_no_signal(on)
	buttons[id].disabled = not can and not on
	buttons[id].mouse_filter = Control.MOUSE_FILTER_STOP if can else Control.MOUSE_FILTER_IGNORE


func _scale() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
