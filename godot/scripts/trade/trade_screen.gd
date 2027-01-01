extends CanvasLayer
## The one screen for every trade: what the player has on the left, what the other one has on the
## right, and the table between them with both piles and a bar that says whether it is fair. It knows
## no rules of its own, see trade_table.gd, and it is opened and shut by black_market.gd.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const ModIcons := preload("res://scripts/weapon_mods/weapon_mod_icons.gd")
const Table := preload("res://scripts/trade/trade_table.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Goods := preload("res://scripts/trade/goods.gd")

const SIZE := Vector2(1320.0, 730.0)
const SIDE := 410.0
const SHELF := "Supplies"  # The page of everything that says no page of its own.
const UP := "▲"
const DOWN := "▼"
## So many things are named of what somebody wants, or the line runs off the screen.
const NAMES := 5

var page := SHELF
var table: Table
## The buttons on show, by what they move: "have hardware", "want part:x", "give hardware", "get part:x".
var buttons: Dictionary[String, Button] = {}

var _player: Node
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _line: Label
var _wants: Label
var _keys: Label
var _said := ""
var _have: VBoxContainer
var _shelf: VBoxContainer
var _pages: HFlowContainer
var _give: VBoxContainer
var _get: VBoxContainer
var _give_worth: Label
var _get_worth: Label
var _bar: Control
var _verdict: Label
var _fair: Button
var _strike: Button
var _clear: Button
var _dirty := false
var _focus_next := ""


func setup(who: Node) -> void:
	name = "TradeScreen"
	layer = 12
	visible = false
	_player = who


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open(on: Table) -> void:
	if _open:
		return
	table = on
	table.changed.connect(refresh_soon)
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player.overlay_locked = true
	_title.text = table.trader.title
	_line.text = "“%s”" % table.trader.line if table.trader.line != "" else ""
	page = ""
	refresh()
	_first()


## What they would rather have, and what not. It can change while the table is open.
func _say_wants() -> void:
	var likes: Array = table.trader.likes(Bag.name_of)
	var plenty: Array = table.trader.has_plenty(Bag.name_of)
	var said := PackedStringArray()
	if not likes.is_empty():
		said.append("Gives more for %s." % Goods.joined(likes.slice(0, NAMES)))
	if not plenty.is_empty():
		said.append("Gives little for %s." % Goods.joined(plenty.slice(0, NAMES)))
	_said = " ".join(said)


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	table = null
	if is_instance_valid(_player):
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if _dirty and _open:
		refresh()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		close()
		get_viewport().set_input_as_handled()


## Once for everything that moved in one go.
func refresh_soon() -> void:
	_dirty = true


func show_page(id: String) -> void:
	page = id
	refresh()
	_first()


func pages() -> Array[String]:
	var made: Array[String] = []
	for row in table.shelf():
		var on := String(row.get("page", SHELF))
		if on not in made:
			made.append(on)
	return made


func refresh() -> void:
	_dirty = false
	if not _open:
		return
	_keys.text = "Values are in magazines of ammo, as everybody counts. " + Controller.either("Click moves one lot, Shift or the right button all of a kind.", "A moves one lot, X all of a kind.")
	_say_wants()
	_wants.text = (String(table.trader.standing.call()) + " " if table.trader.standing.is_valid() else "") + _said
	var held := _focus_next
	_focus_next = ""
	for id in buttons:
		if held == "" and buttons[id].has_focus():
			held = id
	buttons.clear()
	for list: Container in [_have, _shelf, _pages, _give, _get]:
		for old in list.get_children():
			list.remove_child(old)
			old.queue_free()
	_deal_mine()
	_deal_theirs()
	_deal_piles()
	_weigh()
	if held != "" and not _focus(held):
		_first()


func _deal_mine() -> void:
	for row in table.bag.rows():
		var left: int = row["n"] - int(table.mine.get(row["id"], 0))
		if left <= 0:
			continue
		var id: String = row["id"]
		var wish := table.trader.want(id, Bag.category(id))
		var tell := UP if wish > 1.0 else DOWN if wish < 1.0 else ""
		_row(_have, "have " + id, row, left, _worth_words(table.pays(id) * mini(left, row["step"]), mini(left, row["step"])), tell, func(n: int) -> void: table.put(id, n), left, "")
	if _have.get_child_count() == 0:
		_have.add_child(Sheet.words("You have nothing left to offer", 15, Glass.SOFT, 500))


func _deal_theirs() -> void:
	var all := pages()
	if page not in all:
		page = "" if all.is_empty() else all[0]
	if all.size() > 1:
		for each in all:
			var tab := Sheet.button(each, show_page.bind(each))
			tab.add_theme_font_size_override("font_size", 14)
			tab.custom_minimum_size.y = 32.0
			Sheet.dress(tab, each == page, 12)
			_pages.add_child(tab)
			buttons["page " + each] = tab
	for row in table.shelf():
		if String(row.get("page", SHELF)) != page or row["n"] <= 0:
			continue
		var id: String = row["id"]
		var some := mini(row["n"], row["step"])
		_row(_shelf, "want " + id, row, row["n"] if row["n"] > 1 else 1, _worth_words(table.asks(id) * some, some), "", func(n: int) -> void: table.want(id, n), row["n"], row["why"])


func _deal_piles() -> void:
	for id in table.mine:
		var row := table.bag.about(id)
		if not row.is_empty():
			_row(_give, "give " + id, row, table.mine[id], "", "", func(n: int) -> void: table.back(id, n), table.mine[id], "")
	if table.mine.is_empty():
		_give.add_child(Sheet.words("Nothing yet. Pick from what you have, or press Make It Fair.", 14, Glass.SOFT, 500))
	for id in table.theirs:
		var row: Dictionary = table.trader.about.call(id) if table.trader.about.is_valid() else {}
		if row.is_empty():
			row = Bag.describe(id)
		_row(_get, "get " + id, row, table.theirs[id], "", "", func(n: int) -> void: table.back(id, n, table.theirs), table.theirs[id], "")
	if table.theirs.is_empty():
		_get.add_child(Sheet.words("Nothing yet. Pick from what they have.", 14, Glass.SOFT, 500))
	for list: Container in [_give, _get]:
		for each in list.get_children():
			if each is Label:
				each.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _worth_words(amount: float, some: int) -> String:
	var mags := amount / Goods.MAGAZINE
	var told := "%d" % roundi(mags) if mags >= 9.5 else ("%.1f" % mags).trim_suffix(".0")
	return ("%d for " % some if some > 1 else "") + ("%s mags" % told if told != "1" else "1 mag")


func _weigh() -> void:
	_give_worth.text = _told(table.given())
	_get_worth.text = _told(table.asked())
	_bar.queue_redraw()
	var hitch := table.hitch()
	var short := not table.theirs.is_empty() and not table.is_fair()
	if short:
		_verdict.text = "Not enough"
		_verdict.add_theme_color_override("font_color", Glass.RED)
	elif hitch != "":
		_verdict.text = hitch
		_verdict.add_theme_color_override("font_color", Glass.SOFT)
	else:
		_verdict.text = "Fair" if table.balance() < 1.25 or table.given() - table.asked() < 12.0 else "More than fair"
		_verdict.add_theme_color_override("font_color", Glass.GREEN)
	_strike.disabled = hitch != ""
	_fair.disabled = table.theirs.is_empty() or table.is_fair() and table.given() <= table.asked() + 0.01
	_clear.disabled = table.mine.is_empty() and table.theirs.is_empty()


static func _told(amount: float) -> String:
	return "" if amount <= 0.0 else Goods.in_magazines(amount)


func _draw_bar() -> void:
	if table == null:
		return
	var box := Rect2(Vector2(0, 6), Vector2(_bar.size.x, 12))
	Glass.fill(_bar, box, Glass.CELL_ON)
	# Fair is two thirds along, so that too much can be seen as well.
	var at := box.size.x * 2.0 / 3.0
	var part := 0.0
	if table.asked() > 0.0:
		part = minf(table.balance() * at, box.size.x)
	if part > 1.0:
		Glass.fill(_bar, Rect2(box.position, Vector2(maxf(part, 12.0), 12)), Glass.GREEN if table.is_fair() else Glass.RED)
	_bar.draw_rect(Rect2(at - 1.5, 0, 3, 24), Glass.INK)


func _focus(id: String) -> bool:
	if not buttons.has(id) or buttons[id].disabled:
		return false
	buttons[id].grab_focus()
	return true


func _first() -> void:
	for start: String in ["want ", "have ", "page "]:
		for id in buttons:
			if id.begins_with(start) and _focus(id):
				return


## The lists that say no more of a thing than its name.
func _brief() -> Array:
	return [_give, _get]


## One line that is a button. A press moves as much as people hand over at a time, and with Shift
## held, the right button, or X on a controller, all of it.
func _row(into: Container, key: String, row: Dictionary, n: int, worth: String, tell: String, deed: Callable, all: int, why: String) -> void:
	var button := Sheet.button("", Callable())
	var detail := String(row.get("detail", ""))
	var small := into in _brief()
	button.custom_minimum_size.y = 40.0 if small else (80.0 if detail.length() > 44 else 64.0) if detail != "" else 48.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = why != ""
	button.clip_contents = true
	var step := mini(all, int(row.get("step", 1)))
	button.gui_input.connect(func(event: InputEvent) -> void:
		var whole: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X
		if whole and not button.disabled:
			button.accept_event()
			_move(key, deed, all))
	button.pressed.connect(func() -> void: _move(key, deed, all if Input.is_key_pressed(KEY_SHIFT) else step))
	into.add_child(button)
	buttons[key] = button
	var line := HBoxContainer.new()
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10.0
	line.offset_right = -12.0
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	line.add_child(_picture(row, 30.0 if small else 40.0))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", -1)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var name_line := Sheet.words(String(row["label"]) + ("  ×%d" % n if n > 1 else ""), 15 if small else 16, Glass.INK if why == "" else Glass.SOFT)
	name_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_line)
	if detail != "" and not small:
		var about := Sheet.words(detail, 12, Glass.SOFT, 500)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.max_lines_visible = 2
		words.add_child(about)
	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", -1)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(right)
	var told := Sheet.words(why if why != "" else worth, 13, Glass.SOFT, 500)
	told.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(told)
	if tell != "":
		told.text = "%s %s" % [tell, worth]
		told.add_theme_color_override("font_color", Glass.GREEN if tell == UP else Glass.GOLD)


func _move(key: String, deed: Callable, n: int) -> void:
	_focus_next = key
	deed.call(n)


static func _picture(row: Dictionary, size: float) -> Control:
	var id := String(row.get("picture", ""))
	var shown := Glass.picture(id) if id != "" else null
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size * 1.35, size)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.draw.connect(func() -> void:
		var room := Rect2(Vector2.ZERO, holder.size)
		var tint: Color = row.get("tint", Glass.INK)
		if shown:
			holder.draw_texture_rect(shown, Glass.fitted(shown, room), false)
		elif row.has("mod"):
			ModIcons.draw(holder, row["mod"], room.get_center(), size * 0.36, tint)
		else:
			holder.draw_circle(room.get_center(), size * 0.2, tint))
	return holder


func _scale() -> void:
	_panel.scale = Vector2.ONE * minf(Prefs.hud_scale(), 1.15)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.047, 0.35)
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
	stack.add_theme_constant_override("separation", 12)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	stack.add_child(top)
	var said := VBoxContainer.new()
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.add_theme_constant_override("separation", 0)
	top.add_child(said)
	_title = Sheet.words("", 26, Glass.INK, 700)
	said.add_child(_title)
	_line = Sheet.words("", 16, Glass.INK, 500)
	said.add_child(_line)
	_wants = Sheet.words("", 14, Glass.SOFT, 500)
	said.add_child(_wants)
	var leave := Sheet.button("Close", close)
	leave.custom_minimum_size.y = 38.0
	leave.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(leave)
	var three := HBoxContainer.new()
	three.size_flags_vertical = Control.SIZE_EXPAND_FILL
	three.add_theme_constant_override("separation", 20)
	stack.add_child(three)
	_lay_out(three)
	_keys = Sheet.words("", 13, Glass.SOFT, 500)
	stack.add_child(_keys)


## The three columns. A table of another kind has others, see swap_screen.gd.
func _lay_out(three: Container) -> void:
	var left := _column(three, "You Have", SIDE)
	_have = _list(left)
	var middle := _column(three, "", 0.0)
	_give_worth = _headed(middle, "You Give")
	_give = _list(middle)
	_get_worth = _headed(middle, "You Get")
	_get = _list(middle)
	_foot(middle)
	var right := _column(three, "They Have", SIDE)
	_pages = HFlowContainer.new()
	_pages.add_theme_constant_override("h_separation", 6)
	_pages.add_theme_constant_override("v_separation", 6)
	right.add_child(_pages)
	_shelf = _list(right)


## How it stands, and what can be done about it.
func _foot(middle: Container) -> void:
	_verdict = Sheet.words("", 22, Glass.INK, 700)
	_verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(_verdict)
	_bar = Control.new()
	_bar.custom_minimum_size.y = 24.0
	_bar.draw.connect(_draw_bar)
	middle.add_child(_bar)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 10)
	middle.add_child(keys)
	_clear = Sheet.button("Clear", func() -> void: table.clear())
	_fair = Sheet.button("Make It Fair", _on_fair)
	_strike = Sheet.button("Trade", _on_strike)
	for each: Button in [_clear, _fair, _strike]:
		each.custom_minimum_size.y = 46.0
		each.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keys.add_child(each)
	Sheet.main(_strike)


func _on_fair() -> void:
	table.make_fair()
	refresh()
	if table.hitch() == "":
		_strike.grab_focus()


func _on_strike() -> void:
	var done := table.strike()
	if _player.get("_audio"):
		_player._audio.play_cue("buy" if done else "deny")
	refresh()
	if done:
		_verdict.text = "Done"
		_verdict.add_theme_color_override("font_color", Glass.GREEN)
		_first()


func _column(into: Container, head: String, wide: float) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", 8)
	if wide > 0.0:
		made.custom_minimum_size.x = wide
	else:
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(made)
	if head != "":
		made.add_child(Sheet.words(head, 17, Glass.INK, 700))
	return made


func _headed(into: Container, head: String) -> Label:
	var line := HBoxContainer.new()
	into.add_child(line)
	var words := Sheet.words(head, 17, Glass.INK, 700)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	var worth := Sheet.words("", 14, Glass.SOFT, 500)
	line.add_child(worth)
	return worth


func _list(into: Container) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	into.add_child(scroll)
	# Room for the ring round what a controller is on.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "right", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 6 if side == "right" else 4)
	scroll.add_child(room)
	var made := VBoxContainer.new()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_theme_constant_override("separation", 5)
	room.add_child(made)
	return made
