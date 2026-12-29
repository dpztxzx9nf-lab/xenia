extends CanvasLayer
## Snappy Rob Run-style modular bay builder. Click a station, click a bay, spend cash and scrap.
## The same drawer serves the player's own compound and those of clan mates. Only the owner gets
## the paint and the clan.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const CREAM := UiKit.INK
const AMBER := UiKit.AMBER
const MUTED := UiKit.MUTED
const GOOD := UiKit.GOOD
const BAD := UiKit.BAD
## What fits on a bay.
const SHORT := {"generator": "POWER", "turret": "TURRET", "gunsmith": "GUNS", "vault": "VAULT", "garage": "GARAGE"}

var host: Node  # player_bases_manager.gd
var keeper: Node  # The compound that is being built on.
var open := false
var pick := ""
var bay := -1

var _dim: ColorRect
var _drawer: PanelContainer
var _cash: Label
var _note: Label
var _go: Button
var _mend: Button
var _fighting := false  # When the repair button was last drawn.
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
	if open and (Boot.map_open or host._player.dying or host._player.in_match):
		close()
	# A wave can begin or end while the drawer is open.
	if open and is_instance_valid(keeper) and host.watch.fighting(keeper) != _fighting:
		_show_mend()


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
	_note.add_theme_color_override("font_color", MUTED)
	var built: bool = pick == "walls" and keeper.tier_of("walls") > 0 or bay >= 0 and not keeper.bay_of(bay).is_empty()
	_go.text = "TIER UP" if built else "PLACE"
	_show_mend()
	_go.disabled = pick == ""


## Nothing is repaired in the middle of a wave, but between two of them it is.
func _show_mend() -> void:
	var price: Vector2i = keeper.mend_price()
	_fighting = host.watch.fighting(keeper)
	_mend.visible = not keeper.wear.is_empty()
	_mend.disabled = _fighting
	_mend.text = "REPAIR AFTER THIS WAVE" if _fighting else "REPAIR EVERYTHING  $%d  AND %d SCRAP" % [price.x, price.y]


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
	_dim.color = Color(UiKit.NIGHT, 0.58)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_drawer.grow_vertical = Control.GROW_DIRECTION_BOTH
	_drawer.custom_minimum_size = Vector2(1180, 600)
	_drawer.add_theme_stylebox_override("panel", UiKit.plate())
	add_child(_drawer)
	var col := _column(12)
	_drawer.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	col.add_child(top)
	_title = _label("", 26, CREAM)
	HUD_PREFS.contrast_label(_title)
	top.add_child(_title)
	_cash = _label("", 17, AMBER)
	_cash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cash.clip_text = true
	top.add_child(_cash)
	top.add_child(_action("CLOSE", close))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(row)
	_kinds = _column(6)
	_kinds.custom_minimum_size.x = 440
	row.add_child(_kinds)
	row.add_child(_build_bays())
	_clan = _build_clan()
	row.add_child(_clan)
	_owner_only.append(_clan)


func _build_bays() -> Control:
	var part := _column(8)
	part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part.add_child(_label("BAYS", 15, MUTED))
	_bays = GridContainer.new()
	_bays.columns = 4
	_bays.add_theme_constant_override("h_separation", 6)
	_bays.add_theme_constant_override("v_separation", 6)
	part.add_child(_bays)
	_note = _label("", 16, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.y = 48
	part.add_child(_note)
	_go = _action("PLACE", _place)
	_go.custom_minimum_size.y = 46
	UiKit.main_action(_go)
	part.add_child(_go)
	_mend = _action("", _repair)
	_mend.custom_minimum_size.y = 40
	part.add_child(_mend)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	part.add_child(gap)
	var threat := _label("Players and infected can break in at any time, also while you are away. Whoever breaks the vault open can take half of what is in it. All damage can be repaired.", 13, MUTED)
	threat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	part.add_child(threat)
	part.add_child(_label("LOOK AND GATE", 15, MUTED))
	var looks := GridContainer.new()
	looks.columns = 2
	looks.add_theme_constant_override("h_separation", 6)
	looks.add_theme_constant_override("v_separation", 6)
	part.add_child(looks)
	for each: Button in [
		_action("TRIM COLOR", func() -> void: keeper.cycle_trim(); refresh()),
		_action("ACCENT LIGHT", func() -> void: keeper.cycle_accent(); refresh()),
		_action("CLAN BANNER", func() -> void: keeper.toggle_banner(); refresh()),
	]:
		looks.add_child(each)
		_owner_only.append(each)
	looks.add_child(_action("LOCK / UNLOCK GATE", func() -> void: keeper.toggle_gate(); refresh()))
	var move := _action("MOVE BASE", func() -> void: close(); host.start_placing())
	looks.add_child(move)
	_owner_only.append(move)
	for each: Button in looks.get_children():
		each.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guest = _column(6)
	part.add_child(_guest)
	_guest.add_child(_action("LEAVE THIS CLAN", func() -> void: host.ask(keeper.peer, "leave", {}); close()))
	return part


func _build_clan() -> VBoxContainer:
	var part := _column(8)
	part.custom_minimum_size.x = 290
	part.add_child(_label("CLAN", 15, MUTED))
	var naming := HBoxContainer.new()
	naming.add_theme_constant_override("separation", 6)
	part.add_child(naming)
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
	part.add_child(_share)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	part.add_child(scroll)
	_people = _column(6)
	_people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_people)
	return part


## A station: what it is and does on the left, what the next tier costs on the right.
func _kind_button(kind: String) -> Button:
	var spec: Dictionary = Catalog.spec(kind)
	var tier: int = keeper.tier_of(kind)
	var btn := Button.new()
	btn.custom_minimum_size.y = 78
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiKit.choose(btn, pick == kind)
	var inside := HBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 14
	inside.offset_right = -14
	inside.add_theme_constant_override("separation", 14)
	btn.add_child(inside)
	var words := _column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.add_child(words)
	words.add_child(_label(String(spec["title"]), 17, CREAM))
	var blurb := _label(String(spec["blurb"]), 13, MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(blurb)
	var price := _column(2)
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.custom_minimum_size.x = 84
	inside.add_child(price)
	var next := tier + 1
	var lines: Array[Label] = []
	if next <= Catalog.max_tier(kind):
		lines = [_label("$%d" % keeper.priced_cash(kind, next), 17, AMBER), _label("%d scrap" % keeper.priced_scrap(kind, next), 13, MUTED)]
	if tier > 0:
		lines.append(_label("TIER %d%s" % [tier, "" if next <= Catalog.max_tier(kind) else " MAX"], 13, GOOD))
	for line in lines:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.add_child(line)
	for each: Control in inside.find_children("*", "Control", true, false) + [inside]:
		each.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	btn.custom_minimum_size = Vector2(0, 56)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 14)
	btn.clip_text = true
	UiKit.choose(btn, bay == i)
	if held.is_empty():
		btn.text = "BAY %d" % (i + 1)
		btn.add_theme_color_override("font_color", CREAM if bay == i else MUTED)
	else:
		var broken: bool = keeper.stage_of("b%d" % i) == 2
		btn.text = "%s\n%s" % [String(SHORT.get(held.get("kind", ""), "")), "BROKEN" if broken else "TIER %d" % int(held.get("tier", 1))]
		btn.add_theme_color_override("font_color", BAD if broken else GOOD)
	btn.pressed.connect(func() -> void:
		bay = i
		if not held.is_empty():
			pick = String(held.get("kind", pick))
		refresh()
	)
	return btn


static func _column(gap: int) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", gap)
	return made


static func _label(words: String, size: int, tint: Color) -> Label:
	var made := Label.new()
	made.text = words
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	return made


func _place() -> void:
	if keeper == null or pick == "":
		_note.text = "Pick a station first."
		_note.add_theme_color_override("font_color", BAD)
		return
	var ok: bool = keeper.place_or_upgrade(pick, bay)
	refresh()
	_note.add_theme_color_override("font_color", GOOD if ok else BAD)
	if not ok:
		_note.text = String(keeper.last_error)


func _repair() -> void:
	var ok: bool = keeper.mend()
	refresh()
	_note.text = ("Everything is repaired." if keeper == host else "Asked for the repairs.") if ok else String(keeper.last_error)
	_note.add_theme_color_override("font_color", GOOD if ok else BAD)


func _action(label: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.pressed.connect(cb)
	return btn
