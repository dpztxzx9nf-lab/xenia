extends CanvasLayer
## The pantry or the fridge of a base, open: what the player has on them on the left, what is stored on
## the right. A click moves one across, a right click all of that kind. player_bases_manager.gd moves it.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Larder := preload("res://scripts/player_bases/base_larder.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")

const SIZE := Vector2(860.0, 560.0)
const REACH := 3.4  # From where it was opened. Whoever is pushed away from it lets go.

var host: Node3D  # player_bases_manager.gd
var base: Node3D
var where := ""
## "m|potato" for what is carried, "s|potato" for what is stored.
var buttons: Dictionary[String, Button] = {}
var store: Button

var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _from := Vector3.ZERO
var _seen := ""
var _panel: PanelContainer
var _title: Label
var _hint: Label
var _weights: Array[Label] = []
var _lists: Array[VBoxContainer] = []


func setup(manager: Node3D) -> void:
	host = manager
	name = "LarderUi"
	layer = 12
	visible = false


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open(at: Node3D, which: String) -> void:
	if _open:
		return
	base = at
	where = which
	_open = true
	visible = true
	_from = host._player.global_position
	base.fridge_open = which == Larder.FRIDGE
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host._player.overlay_locked = true
	_seen = ""
	refresh()
	if Controller.in_hand():
		_focus("")


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(base):
		base.fridge_open = false
	base = null
	if is_instance_valid(host._player):
		host._player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if not _open:
		return
	var player: Node3D = host._player
	if not is_instance_valid(base) or not base._planted or Boot.map_open or player.dying or player.in_match \
			or player.global_position.distance_to(_from) > REACH or base.tier_of("home") <= 0:
		close()
		return
	# Somebody else may be at it too.
	if _seen != _state():
		refresh()


func _state() -> String:
	return "%s|%s|%s" % [base.larder, _carried(), Controller.in_hand()]


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X:
		for id in buttons:
			if buttons[id].has_focus():
				_move(id, true)
				get_viewport().set_input_as_handled()
				return
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		if get_viewport().gui_get_focus_owner() == null:
			_focus("")
			get_viewport().set_input_as_handled()


## What is on the player that belongs in here.
func _carried() -> Dictionary:
	var found := {}
	var satchel: RefCounted = host._kit().satchel
	for id: String in Food.FOOD:
		if Larder.keeps(id) and Larder.place_of(id) == where and satchel.count(id) > 0:
			found[id] = satchel.count(id)
	return found


func _stored() -> Dictionary:
	var found := {}
	for id: String in Food.FOOD:
		if int(base.larder.get(id, 0)) > 0 and Larder.place_of(id) == where:
			found[id] = int(base.larder[id])
	return found


func refresh() -> void:
	if not _open:
		return
	_seen = _state()
	var held := ""
	for id in buttons:
		if buttons[id].has_focus():
			held = id
	var tier: int = base.tier_of("home")
	_title.text = Larder.TITLES[where]
	_weights[0].text = "%s of %d lb" % [String.num(host._kit().satchel.pounds(), 1), roundi(Food.CARRY)]
	_weights[0].add_theme_color_override("font_color", Glass.GOLD if host._kit().satchel.full() else Glass.SOFT)
	_weights[1].text = "%s of %d lb" % [String.num(Larder.pounds(base.larder, where), 1), roundi(Larder.room(where, tier))]
	buttons.clear()
	_fill(0, "m|", _carried(), "Nothing on you that goes in here")
	_fill(1, "s|", _stored(), "Empty")
	store.disabled = _all().is_empty()
	var keys := "A moves one, X all of a kind." if Controller.in_hand() else "Click moves one, right click all of a kind."
	var more := "Meat, fish and cooked meals go in the fridge." if where == Larder.PANTRY else "Whole fish are cut up when you put them in." if host._kit().satchel.count(Food.FISH) > host._kit().satchel.creel.fillets else ""
	if where == Larder.PANTRY and tier < 2:
		more = "Meat, fish and cooked meals need a fridge. It comes with the kitchen."
	_hint.text = "%s %s" % [keys, more]
	if held != "":
		_focus(held)


func _fill(side: int, mark: String, what: Dictionary, none: String) -> void:
	for old in _lists[side].get_children():
		_lists[side].remove_child(old)
		old.queue_free()
	for id: String in what:
		var row := Sheet.button("", _move.bind(mark + id, false))
		row.custom_minimum_size.y = 42.0
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				_move(mark + id, true))
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
		line.offset_left = 16.0
		line.offset_right = -16.0
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var label := Sheet.words(Food.label(id), 17, Food.tint(id).lerp(Color.WHITE, 0.45))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(label)
		var count := Sheet.words(str(what[id]), 17, Glass.INK, 700)
		count.size_flags_vertical = Control.SIZE_EXPAND_FILL
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(count)
		_lists[side].add_child(row)
		buttons[mark + id] = row
	if what.is_empty():
		_lists[side].add_child(Sheet.words(none, 15, Glass.SOFT, 500))


func _focus(id: String) -> void:
	var next: Button = buttons.get(id)
	if next == null and id != "":
		for each in buttons:
			if each[0] == id[0]:
				next = buttons[each]
				break
	if next == null:
		next = store if not store.disabled else buttons.values()[0] if not buttons.is_empty() else null
	if next:
		next.grab_focus()


func _move(what: String, all: bool) -> void:
	var id := what.substr(2)
	var satchel: RefCounted = host._kit().satchel
	var n := 0
	if what[0] == "m":
		n = mini(satchel.count(id) if all else 1, Larder.fits(base.larder, base.tier_of("home"), id))
		if n <= 0:
			host.prompt.toast("The %s is full" % where, host.AMBER)
			return
	else:
		if host.pantry_owes():
			return
		n = -mini(int(base.larder.get(id, 0)) if all else 1, satchel.fits(id))
		if n == 0:
			host.prompt.toast("You carry all the food you can", host.AMBER)
			return
	host.move_food(base, {id: n})
	WorldSfx.play_2d("ui_click", -14.0)
	refresh()


## Everything that goes in here, but for whole fish: somebody may want to sell those.
func _all() -> Dictionary:
	var wants := _carried()
	if wants.has(Food.FISH):
		wants[Food.FISH] = int(host._kit().satchel.creel.fillets)
	var left := {}
	var after: Dictionary = base.larder.duplicate()
	for id: String in wants:
		var n := mini(wants[id], Larder.fits(after, base.tier_of("home"), id))
		if n > 0:
			left[id] = n
			after[id] = int(after.get(id, 0)) + n
	return left


func store_all() -> void:
	var wants := _all()
	if not wants.is_empty():
		host.move_food(base, wants)
		WorldSfx.play_pickup(host._player.global_position)
	refresh()


func _scale() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.047, 0.25)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -SIZE.x * 0.5
	_panel.offset_right = SIZE.x * 0.5
	_panel.offset_top = -SIZE.y * 0.5
	_panel.offset_bottom = SIZE.y * 0.5
	_panel.pivot_offset = SIZE * 0.5
	add_child(_panel)
	Sheet.frost(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	stack.add_child(top)
	_title = Sheet.words("", 26, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	store = Sheet.button("Put Everything Away", store_all)
	Sheet.main(store, 19)
	store.custom_minimum_size = Vector2(210.0, 38.0)
	top.add_child(store)
	var leave := Sheet.button("Close", close)
	leave.custom_minimum_size.y = 38.0
	top.add_child(leave)
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 26)
	stack.add_child(halves)
	for title: String in ["On You", "Stored"]:
		var half := VBoxContainer.new()
		half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		half.size_flags_stretch_ratio = 1.0
		half.add_theme_constant_override("separation", 10)
		halves.add_child(half)
		var head := HBoxContainer.new()
		half.add_child(head)
		var word := Sheet.words(title, 17, Glass.INK, 700)
		word.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(word)
		var weight := Sheet.words("", 16, Glass.SOFT, 600)
		head.add_child(weight)
		_weights.append(weight)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		half.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		scroll.add_child(list)
		_lists.append(list)
	_hint = Sheet.words("", 15, Glass.SOFT, 500)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_hint)
