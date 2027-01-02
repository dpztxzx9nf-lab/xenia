extends CanvasLayer
## The sheet at a bay: its level, what the next level costs, the specialization if it has one,
## and moving it to another snap slot. The same sheet serves the player's own compound and a
## clan mate's.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const INK := Glass.INK
const MUTED := Glass.SOFT
const BAD := Glass.RED
const MARK := "mark"

var host: Node
var keeper: Node
var bay := -1
var open := false
var moving := false

var _dim: ColorRect
var _drawer: PanelContainer
var _title: Label
var _level: Label
var _about: Label
var _cost: Label
var _note: Label
var _branch: VBoxContainer
var _move: VBoxContainer
var _up: Button
var _shift: Button
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func setup(manager: Node) -> void:
	host = manager
	name = "BayUpgrade"
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS


func ui_open() -> bool:
	return open


func _ready() -> void:
	_build()
	visible = false


## A controller, or the arrow keys, need something to start from. A mouse never sees it.
func _input(event: InputEvent) -> void:
	if not open or _focused() != null:
		return
	for way: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept"]:
		if event.is_action_pressed(way):
			_focus_first()
			get_viewport().set_input_as_handled()
			return


## What of the sheet has the focus.
func _focused() -> Control:
	var now := get_viewport().gui_get_focus_owner()
	return now if now and _drawer.is_ancestor_of(now) and now.is_visible_in_tree() and not now.is_queued_for_deletion() else null


func _focus_first() -> void:
	_focus_on("up")


func _focus_on(mark: String) -> void:
	var fallback: Button = null
	for each: Button in _drawer.find_children("*", "Button", true, false):
		if each.is_queued_for_deletion() or not each.is_visible_in_tree():
			continue
		if fallback == null and not each.disabled:
			fallback = each
		if String(each.get_meta(MARK, "")) == mark and not each.disabled:
			each.grab_focus()
			return
	if fallback:
		fallback.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if open and (Boot.map_open or host._player.dying or host._player.in_match):
		close()


func show_bay(base: Node, at: int) -> void:
	keeper = base
	bay = at
	moving = false
	open = true
	visible = true
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host._player.overlay_locked = true
	refresh()
	if Controller.in_hand():
		_focus_first()


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	moving = false
	var held := get_viewport().gui_get_focus_owner()
	if held and _drawer.is_ancestor_of(held):
		held.release_focus()
	host._player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = _prior_mouse


func refresh() -> void:
	if keeper == null or bay < 0:
		return
	var held: Dictionary = keeper.bay_of(bay)
	if held.is_empty():
		close()
		return
	var focus := _focused()
	var mark := String(focus.get_meta(MARK, "")) if focus else ""
	var kind := String(held.get("kind", ""))
	var spec: Dictionary = Catalog.spec(kind)
	var tier := int(held.get("tier", 1))
	var branch := String(held.get("branch", ""))
	_title.text = String(spec.get("title", kind.capitalize()))
	_level.text = "Level %d of %d" % [tier, Catalog.max_tier(kind)]
	if branch != "":
		_level.text += "   ·   %s" % Catalog.branch_title(kind, branch)
	var words := String(spec.get("blurb", ""))
	if branch != "":
		words = String(Catalog.branch_spec(kind, branch).get("blurb", words))
	if tier < Catalog.max_tier(kind):
		words += "\nNext: %s." % (spec["next"] as Array)[tier]
	else:
		words += "\nAs good as it gets."
	_about.text = words
	var next := tier + 1
	if next <= Catalog.max_tier(kind):
		_cost.text = "Upgrade: %d hardware + %s" % [keeper.priced_hardware(kind, next), Materials.cost_words(keeper.priced_scrap(kind, next))]
		_up.disabled = false
		_up.text = "Upgrade to level %d" % next
	else:
		_cost.text = "This bay is at its last level."
		_up.disabled = true
		_up.text = "Fully upgraded"
	_fill_branch(kind, tier, branch)
	_fill_move(kind)
	_shift.text = "Cancel move" if moving else "Move this bay"
	_note.text = "Pick an empty snap slot." if moving else ""
	_note.add_theme_color_override("font_color", MUTED)
	if Controller.in_hand() or mark != "":
		_focus_on(mark if mark != "" else "up")


func _fill_branch(kind: String, tier: int, branch: String) -> void:
	for child in _branch.get_children():
		child.queue_free()
	if not Catalog.has_branch(kind):
		_branch.add_child(_label("This bay has no specialization.", 14, MUTED))
		return
	if tier < Catalog.BRANCH_FROM:
		_branch.add_child(_label("A specialization opens at level %d." % Catalog.BRANCH_FROM, 14, MUTED))
		return
	_branch.add_child(_label("Specialization", 15, MUTED))
	var kinds: Dictionary = Catalog.BRANCHES[kind]
	for id: String in kinds:
		var row: Dictionary = kinds[id]
		var chosen := branch == id
		var words := String(row["title"])
		if chosen:
			words += "  ·  chosen"
		elif branch != "":
			words += "  ·  %d hardware + %s to change" % [keeper.priced_hardware_respec(tier), Materials.cost_words(keeper.priced_scrap_respec(tier))]
		var btn := Sheet.button(words, func() -> void: _pick_branch(id))
		Sheet.dress(btn, chosen)
		btn.disabled = chosen or not keeper.can_build()
		btn.set_meta(MARK, id)
		_branch.add_child(btn)
		var blurb := _label(String(row["blurb"]), 13, MUTED)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_branch.add_child(blurb)


func _fill_move(kind: String) -> void:
	for child in _move.get_children():
		child.queue_free()
	if not moving:
		return
	_move.add_child(_label("Empty slots this bay can take", 15, MUTED))
	var any := false
	for i in Catalog.BAYS:
		if keeper.bay_of(i).is_empty() and Catalog.fits(kind, i):
			var kept := String(keeper.last_error)
			var ok: bool = keeper.can_move_bay(bay, i)
			keeper.last_error = kept
			if not ok:
				continue
			any = true
			var btn := Sheet.button("Slot %d" % (i + 1), func() -> void: _move_to(i))
			btn.set_meta(MARK, "slot%d" % i)
			_move.add_child(btn)
	if not any:
		_move.add_child(_label("No free slot fits this bay.", 14, MUTED))


func _pick_branch(branch: String) -> void:
	var ok: bool = keeper.set_branch(bay, branch)
	refresh()
	_note.text = "Specialization set." if ok else String(keeper.last_error)
	_note.add_theme_color_override("font_color", Glass.GREEN if ok else BAD)


func _upgrade() -> void:
	var held: Dictionary = keeper.bay_of(bay)
	var ok: bool = keeper.place_or_upgrade(String(held.get("kind", "")), bay)
	refresh()
	_note.text = "Upgraded." if ok else String(keeper.last_error)
	_note.add_theme_color_override("font_color", Glass.GREEN if ok else BAD)


func _toggle_move() -> void:
	moving = not moving
	refresh()


func _move_to(to: int) -> void:
	var ok: bool = keeper.move_bay(bay, to)
	if ok:
		bay = to
		moving = false
	refresh()
	_note.text = "Moved." if ok else String(keeper.last_error)
	_note.add_theme_color_override("font_color", Glass.GREEN if ok else BAD)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.024, 0.047, 0.35)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_drawer.grow_vertical = Control.GROW_DIRECTION_BOTH
	_drawer.custom_minimum_size = Vector2(560, 520)
	add_child(_drawer)
	Sheet.frost(_drawer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_drawer.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	_title = Sheet.words("", 24, INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var shut := Sheet.button("Close", close)
	shut.set_meta(MARK, "close")
	top.add_child(shut)
	_level = _label("", 16, INK)
	col.add_child(_level)
	_about = _label("", 15, INK)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_about)
	_cost = _label("", 15, MUTED)
	col.add_child(_cost)
	_up = Sheet.button("Upgrade", _upgrade)
	Sheet.main(_up)
	_up.set_meta(MARK, "up")
	col.add_child(_up)
	_branch = VBoxContainer.new()
	_branch.add_theme_constant_override("separation", 6)
	col.add_child(_branch)
	_shift = Sheet.button("Move this bay", _toggle_move)
	_shift.set_meta(MARK, "move")
	col.add_child(_shift)
	_move = VBoxContainer.new()
	_move.add_theme_constant_override("separation", 6)
	col.add_child(_move)
	_note = _label("", 15, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_note)


static func _label(words: String, size: int, tint: Color) -> Label:
	return Sheet.words(words, size, tint, 600 if tint == INK else 500)
