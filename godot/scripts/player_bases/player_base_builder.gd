extends CanvasLayer
## Snappy Rob Run-style modular bay builder. Click a station, click a bay, spend cash and scrap.
## The same drawer serves the player's own compound and those of clan mates. Only the owner gets
## the paint and the clan.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const SLATE := Color("1B212C")
const CREAM := Color("FFF3E6")
const TEAL := Color("3FD6C2")
const AMBER := Color("FFBA73")
const MUTED := Color("AEBBC9")
const GOOD := Color("6FE07F")
const BAD := Color("FF5A4A")

var host: Node  # player_bases_manager.gd
var keeper: Node  # The compound that is being built on.
var open := false
var pick := ""
var bay := -1

var _dim: ColorRect
var _drawer: PanelContainer
var _cash: Label
var _note: Label
var _kinds: VBoxContainer
var _bays: GridContainer
var _title: Label
var _clan: VBoxContainer
var _tag: LineEdit
var _share: Button
var _people: VBoxContainer
var _guest: VBoxContainer
var _owner_only: Array[Control] = []
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func setup(manager: Node) -> void:
	host = manager
	keeper = manager
	name = "PlayerBaseBuilder"
	layer = 17
	process_mode = Node.PROCESS_MODE_ALWAYS


func ui_open() -> bool:
	return open


func _ready() -> void:
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if open and (Boot.map_open or host._player.dying):
		close()


func show_builder(base: Node = null) -> void:
	keeper = base if base else host
	open = true
	visible = true
	pick = ""
	bay = -1
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host._player.overlay_locked = true
	refresh()


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	_tag.release_focus()
	host._player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = _prior_mouse


func refresh() -> void:
	if keeper == null or _kinds == null:
		return
	var trade: Variant = keeper.get("trade")
	var cash := int(trade.cash) if trade != null and trade.get("cash") != null else 0
	var scrap := int(trade.scrap) if trade != null and trade.get("scrap") != null else 0
	_cash.text = "CASH $%d    SCRAP %d    CLAN %s" % [cash, scrap, String(keeper.clan_tag) if String(keeper.clan_tag) != "" else "SOLO"]
	if keeper == host and keeper.tier_of("generator") > 0:
		_cash.text += "    RIG $%d OF $%d" % [int(keeper.rig_cash), keeper.rig_room().x]
	for child in _kinds.get_children():
		child.queue_free()
	for kind in Catalog.KINDS:
		_kinds.add_child(_kind_button(kind))
	for child in _bays.get_children():
		child.queue_free()
	for i in Catalog.BAYS:
		_bays.add_child(_bay_button(i))
	var mine := keeper == host
	_title.text = "COMPOUND BUILDER" if mine else "%s'S COMPOUND" % String(keeper.owner_id).to_upper()
	for each in _owner_only:
		each.visible = mine
	_guest.visible = not mine
	_share.text = "STOP SHARING WITH CLAN" if keeper.shared else "SHARE WITH CLAN"
	if not _tag.has_focus():
		_tag.text = String(keeper.clan_tag)
	_list_people()
	_note.text = _hint()


## Who asks to be let in, and who is in.
func _list_people() -> void:
	for child in _people.get_children():
		child.queue_free()
	for uid: String in host.wishes:
		_people.add_child(_person("%s ASKS TO JOIN" % host.wishes[uid]["name"], "LET IN", func() -> void: host.accept_wish(uid); refresh(), AMBER))
	for uid: String in host.crew:
		_people.add_child(_person(String(host.crew[uid]), "REMOVE", func() -> void: host.drop_mate(uid); refresh(), CREAM))
	if _people.get_child_count() == 0 or host.wishes.is_empty() and host.crew.is_empty():
		var none := Label.new()
		none.text = "Nobody yet. Friends ask to join at your core." if host.shared and host.clan_tag != "" else "Pick a tag and share the base. Then friends can ask to join at your core."
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_color_override("font_color", MUTED)
		_people.add_child(none)


func _person(who: String, deed: String, cb: Callable, tint: Color) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = who
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.add_theme_color_override("font_color", tint)
	row.add_child(label)
	row.add_child(_action(deed, cb))
	return row


## A letter that is typed into the tag is not a key of the game.
func typing() -> bool:
	return open and _tag != null and _tag.has_focus()


func _set_tag() -> void:
	keeper.set_clan(_tag.text)
	_tag.release_focus()
	refresh()


func _hint() -> String:
	if pick == "":
		return "Pick a station, then a free bay. Walls raise the whole ring."
	if pick == "walls":
		return "Walls snap to the compound ring. Place or tier them up."
	if bay < 0:
		return "Choose a bay for %s." % Catalog.spec(pick).get("title", pick)
	return "Bay %d ready for %s." % [bay + 1, Catalog.spec(pick).get("title", pick)]


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.05, 0.58)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.offset_left = -610
	_drawer.offset_right = 610
	_drawer.offset_top = -270
	_drawer.offset_bottom = 270
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE
	style.border_color = AMBER
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	_drawer.add_theme_stylebox_override("panel", style)
	add_child(_drawer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_drawer.add_child(col)
	_title = Label.new()
	var title := _title
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", CREAM)
	HUD_PREFS.contrast_label(title)
	col.add_child(title)
	_cash = Label.new()
	_cash.add_theme_color_override("font_color", AMBER)
	col.add_child(_cash)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(row)
	_kinds = VBoxContainer.new()
	_kinds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kinds.add_theme_constant_override("separation", 4)
	row.add_child(_kinds)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	var bay_title := Label.new()
	bay_title.text = "BAYS"
	bay_title.add_theme_color_override("font_color", TEAL)
	right.add_child(bay_title)
	_bays = GridContainer.new()
	_bays.columns = 4
	right.add_child(_bays)
	right.add_child(_action("PLACE / TIER UP", _place))
	for each: Button in [
		_action("CYCLE TRIM COLOR", func() -> void: keeper.cycle_trim(); refresh()),
		_action("CYCLE ACCENT LIGHT", func() -> void: keeper.cycle_accent(); refresh()),
		_action("TOGGLE CLAN BANNER", func() -> void: keeper.toggle_banner(); refresh()),
	]:
		right.add_child(each)
		_owner_only.append(each)
	right.add_child(_action("LOCK / UNLOCK GATE", func() -> void: keeper.toggle_gate(); refresh()))
	_clan = VBoxContainer.new()
	_clan.custom_minimum_size.x = 330
	_clan.add_theme_constant_override("separation", 6)
	row.add_child(_clan)
	_owner_only.append(_clan)
	var clan_title := Label.new()
	clan_title.text = "CLAN"
	clan_title.add_theme_color_override("font_color", TEAL)
	_clan.add_child(clan_title)
	var naming := HBoxContainer.new()
	_clan.add_child(naming)
	_tag = LineEdit.new()
	_tag.placeholder_text = "TAG"
	_tag.max_length = Terminal.LONGEST
	_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag.text_submitted.connect(func(_words: String) -> void: _set_tag())
	_tag.focus_exited.connect(func() -> void:
		if open and keeper == host and Terminal.clean_tag(_tag.text) != String(host.clan_tag):
			host.set_clan(_tag.text)
			refresh.call_deferred())
	naming.add_child(_tag)
	# A controller has no keys to type one with.
	naming.add_child(_action("NEXT NAME", func() -> void: _tag.text = Terminal.READY_MADE[(Terminal.READY_MADE.find(_tag.text) + 1) % Terminal.READY_MADE.size()]; _set_tag()))
	_share = _action("SHARE WITH CLAN", func() -> void: keeper.toggle_share(); refresh())
	_clan.add_child(_share)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_clan.add_child(scroll)
	_people = VBoxContainer.new()
	_people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_people)
	_guest = VBoxContainer.new()
	right.add_child(_guest)
	_guest.add_child(_action("LEAVE THIS CLAN", func() -> void: host.ask(keeper.peer, "leave", {}); close()))
	_note = Label.new()
	_note.add_theme_color_override("font_color", MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_note)
	var close_btn := _action("CLOSE", close)
	col.add_child(close_btn)


func _kind_button(kind: String) -> Button:
	var spec: Dictionary = Catalog.spec(kind)
	var tier: int = keeper.tier_of(kind)
	var btn := Button.new()
	var next := tier + 1
	var label := String(spec["title"])
	if tier > 0:
		label += "  T%d" % tier
	if next <= Catalog.max_tier(kind):
		label += "   $%d / %d scrap" % [keeper.priced_cash(kind, next), keeper.priced_scrap(kind, next)]
	else:
		label += "   MAX"
	btn.text = label
	btn.tooltip_text = String(spec["blurb"])
	btn.modulate = TEAL if pick == kind else CREAM
	btn.pressed.connect(func() -> void:
		pick = kind
		if kind == "walls":
			bay = -1
		refresh()
	)
	return btn


func _bay_button(i: int) -> Button:
	var held: Dictionary = keeper.bay_of(i)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(88, 40)
	if held.is_empty():
		btn.text = "BAY %d" % (i + 1)
		btn.modulate = AMBER if bay == i else MUTED
	else:
		btn.text = "%s T%d" % [String(held.get("kind", "")).substr(0, 4).to_upper(), int(held.get("tier", 1))]
		btn.modulate = GOOD
	btn.pressed.connect(func() -> void:
		bay = i
		if not held.is_empty():
			pick = String(held.get("kind", pick))
		refresh()
	)
	return btn


func _place() -> void:
	if keeper == null or pick == "":
		_note.text = "Pick a station first."
		_note.add_theme_color_override("font_color", BAD)
		return
	var ok: bool = keeper.place_or_upgrade(pick, bay)
	_note.add_theme_color_override("font_color", GOOD if ok else BAD)
	refresh()
	if not ok:
		_note.text = String(keeper.last_error)


func _action(label: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.pressed.connect(cb)
	return btn
