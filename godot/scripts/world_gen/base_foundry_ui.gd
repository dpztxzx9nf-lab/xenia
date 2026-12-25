extends CanvasLayer
## The foundry on the screen: the hopper and the job in hand at the top, what it can make on the
## left, the line and the finished goods on the right. It only shows and asks; base_foundry.gd does
## the work. Mouse, keyboard and controller all use the same buttons.

const Prefs := preload("res://scripts/hud_preferences.gd")
const Parts := preload("res://scripts/world_gen/clan_base_terminal.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")

const EMBER := Color("FF8A3C")
const INK := Color("FFF4D6")
const DIM := Color("9AA7B8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)
const SIZE := Vector2(860, 580)

var keeper: Node
var base := -1

var _panel: PanelContainer
var _title: Label
var _state: Label
var _bar: ProgressBar
var _stores: Label
var _note: Label
var _makes: VBoxContainer
var _line_head: Label
var _line: VBoxContainer
var _tray_head: Label
var _tray: VBoxContainer
var _foot: HBoxContainer
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func _init() -> void:
	name = "FoundryUi"
	layer = 12
	visible = false


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -SIZE.x * 0.5
	_panel.offset_right = SIZE.x * 0.5
	_panel.offset_top = -SIZE.y * 0.5
	_panel.offset_bottom = SIZE.y * 0.5
	_panel.pivot_offset = SIZE * 0.5
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(10)
	skin.border_width_left = 5
	skin.border_color = EMBER
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	_panel.add_child(column)
	_title = Parts._label(column, 24, EMBER)
	_state = Parts._label(column, 16, INK)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(0, 10)
	for part: Array in [["background", Color(1, 1, 1, 0.14)], ["fill", EMBER]]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = part[1]
		fill.set_corner_radius_all(4)
		_bar.add_theme_stylebox_override(part[0], fill)
	column.add_child(_bar)
	_stores = Parts._label(column, 15, DIM)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 24)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(halves)
	var left := _half(halves)
	Parts._label(left, 14, EMBER).text = "SMELT AND CRAFT"
	_makes = _list(left)
	var right := _half(halves)
	_line_head = Parts._label(right, 14, EMBER)
	_line = _list(right)
	_tray_head = Parts._label(right, 14, EMBER)
	_tray = _list(right)
	_foot = Parts._row(column)
	_note = Parts._label(column, 14, DIM)


static func _half(into: Control) -> VBoxContainer:
	var half := VBoxContainer.new()
	half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	half.add_theme_constant_override("separation", 6)
	into.add_child(half)
	return half


static func _list(into: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	into.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return list


func is_open() -> bool:
	return visible


func open(which: int) -> void:
	base = which
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	keeper._player.overlay_locked = true
	_panel.scale = Vector2.ONE * Prefs.hud_scale()
	say("While it burns it glows and roars. Bank the fire or throw the breaker to go dark.   E or Esc closes")
	refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	base = -1
	if is_instance_valid(keeper._player):
		keeper._player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func say(words: String) -> void:
	_note.text = words


func _process(_delta: float) -> void:
	if visible:
		_show_work()


func _show_work() -> void:
	_state.text = keeper.status(base)
	_bar.value = maxf(keeper.progress(base), 0.0)


## Writes the lists out again.
func refresh() -> void:
	if not visible:
		return
	var held := _focused()
	var row: Dictionary = keeper.rows[base]
	var plan: Dictionary = keeper.plan(base)
	var pack: Trunk = keeper.pack()
	var carried := pack.count("salvage") if pack else 0
	_title.text = "FOUNDRY   ·   TIER %d  %s" % [row["tier"], String(plan["name"]).to_upper()]
	_stores.text = "HOPPER  %d/%d Raw Salvage      STEEL  %d      SCRAP  %d      SPEED  ×%.1f" % [row["salvage"], plan["hopper"], keeper.steel_at(base), keeper.scrap(), plan["speed"]]
	for list: Control in [_makes, _line, _tray, _foot]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	for what: Dictionary in keeper.RECIPES:
		var why: String = keeper.hindrance(base, what["id"])
		var takes := "%d salvage" % keeper.salvage_need(what) + (" + %d steel" % what["steel"] if what["steel"] > 0 else "")
		var locked: bool = row["tier"] < what["tier"]
		var words := "%s\n%s" % [what["label"], why if locked else "%s   ·   %d s" % [takes, ceili(what["seconds"] / float(plan["speed"]))]]
		var button := _button(_makes, words, keeper.enqueue.bind(base, what["id"]), "make_" + String(what["id"]), why != "")
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
	var line: Array = row["line"]
	_line_head.text = "IN LINE  %d/%d" % [line.size(), plan["line"]]
	for k in line.size():
		_entry(_line, "%d.  %s" % [k + 1, keeper.recipe(line[k]["id"])["label"]], "Cancel", keeper.cancel.bind(base, k), "line%d" % k)
	var tray: Trunk = row["tray"]
	_tray_head.text = "FINISHED GOODS  %d/%d" % [tray.used(), tray.capacity]
	for k in tray.slots.size():
		_entry(_tray, Trunk.label_of(tray.slots[k]), "Take", keeper.collect.bind(base, k), "tray%d" % k)
	_button(_foot, "Feed Salvage (%d)" % carried, keeper.feed.bind(base), "feed", carried < 1 or row["salvage"] >= plan["hopper"])
	_button(_foot, "Open the Fire" if row["banked"] else "Bank the Fire", keeper.set_banked.bind(base, not row["banked"]), "bank", false)
	var next: Dictionary = keeper.next_plan(base)
	if not next.is_empty():
		_button(_foot, "Upgrade: %s (%d Scrap)" % [next["name"], SkillTrees.scaled_cost(int(next["cost"]))], keeper.upgrade.bind(base), "upgrade", keeper.scrap() < SkillTrees.scaled_cost(int(next["cost"])))
	_button(_foot, "Take All", keeper.collect_all.bind(base), "all", tray.used() < 1)
	_button(_foot, "Close", close, "close", false)
	_show_work()
	_focus(held)


func _entry(into: Control, words: String, act: String, does: Callable, spot: String) -> void:
	var entry := Parts._row(into)
	var label := Parts._label(entry, 16, INK)
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	_button(entry, act, does, spot, false)


## Pressed only after this frame, because it writes the list that the button is in.
func _button(into: Control, words: String, does: Callable, spot: String, off: bool) -> Button:
	var button := Parts._button(into, words, func() -> void: does.call_deferred())
	button.set_meta("spot", spot)
	button.disabled = off
	button.focus_mode = Control.FOCUS_NONE if off else Control.FOCUS_ALL
	return button


func _focused() -> String:
	var held := get_viewport().gui_get_focus_owner()
	return String(held.get_meta("spot", "")) if held and is_ancestor_of(held) else ""


## Keeps a controller where it was, or as near to that as there still is.
func _focus(spot: String) -> void:
	var first: Button = null
	for button: Button in _panel.find_children("*", "Button", true, false):
		if button.disabled:
			continue
		if String(button.get_meta("spot", "")) == spot:
			button.grab_focus()
			return
		if first == null or button.get_meta("spot", "") == "feed":
			first = button
	if first:
		first.grab_focus()
