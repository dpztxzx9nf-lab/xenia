extends CanvasLayer
## A plan of the compound to build on. Pick a spot and what goes there, or only what to build, and
## it finds a spot. Opened at an empty pad it is about that one, and shuts to show it come up.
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
const SHORT := {"generator": "POWER", "turret": "TURRET", "gunsmith": "GUNS", "vault": "VAULT", "garage": "GARAGE", "home": "HOME", "tower": "TOWER", "armory": "AMMO"}
const PLAN := 430.0  # How wide the plan is.
const MARK := &"mark"  # What a button that is made anew stands for.

var host: Node  # player_bases_manager.gd
var keeper: Node  # The compound that is being built on.
var open := false
var pick := ""
var bay := -1
var on_spot := false  # Opened at an empty pad.

var _dim: ColorRect
var _drawer: PanelContainer
var _cash: Label
var _note: Label
var _go: Button
var _mend: Button
var _fighting := false  # When the repair button was last drawn.
var _kinds: VBoxContainer
var _bays: Plan
var _about: Label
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


## A controller, or the arrow keys, need something to start from. A mouse never sees it.
func _input(event: InputEvent) -> void:
	if not open or _focused() != null:
		return
	for way: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept"]:
		if event.is_action_pressed(way):
			_focus_first()
			get_viewport().set_input_as_handled()
			return


## What of the drawer has the focus.
func _focused() -> Control:
	var now := get_viewport().gui_get_focus_owner()
	return now if now and _drawer.is_ancestor_of(now) and now.is_visible_in_tree() and not now.is_queued_for_deletion() else null


func _focus_first() -> void:
	_focus_on("b%d" % bay if on_spot else Catalog.KINDS[0] if pick == "" else pick)


func _focus_on(mark: String) -> void:
	for each: Button in _kinds.get_children() + _bays.get_children():
		if each.get_meta(MARK, "") == mark and not each.is_queued_for_deletion():
			each.grab_focus()
			return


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


func show_builder(base: Node = null, at := -1) -> void:
	keeper = base if base else host
	open = true
	visible = true
	pick = ""
	bay = at
	on_spot = at >= 0 and keeper.bay_of(at).is_empty()
	if at >= 0 and not on_spot:
		pick = String(keeper.bay_of(at)["kind"])
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host._player.overlay_locked = true
	refresh()
	if not Input.get_connected_joypads().is_empty():
		_focus_first()


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	_tag.release_focus()
	var held := get_viewport().gui_get_focus_owner()
	if held and _drawer.is_ancestor_of(held):
		held.release_focus()
	host._player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = _prior_mouse


func refresh() -> void:
	if keeper == null or _kinds == null:
		return
	# The buttons are made anew, and the one that was on stays on.
	var held := _focused()
	var mark := String(held.get_meta(MARK, "")) if held else ""
	var trade: Variant = keeper.get("trade")
	var money: Vector2i = trade.within_reach() if trade != null else Vector2i.ZERO
	_cash.text = "CASH $%d    SCRAP %d    CLAN %s" % [money.x, money.y, String(keeper.clan_tag) if String(keeper.clan_tag) != "" else "SOLO"]
	if keeper == host and keeper.tier_of("generator") > 0:
		_cash.text += "    RIG $%d OF $%d" % [int(keeper.rig_cash), keeper.rig_room().x]
	for child in _kinds.get_children():
		child.queue_free()
	for kind in Catalog.KINDS:
		_kinds.add_child(_kind_button(kind))
	for child in _bays.get_children():
		child.queue_free()
	_bays.walls = keeper.walls_tier
	_bays.half = Catalog.COMPOUND
	_bays.queue_redraw()
	for i in Catalog.BAYS:
		_bays.add_child(_bay_button(i))
	_about.text = _next_words()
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
	_go.text = "UPGRADE" if built else "BUILD"
	_show_mend()
	_go.disabled = pick == ""
	# Straight down from the list is the button that builds, and not the one that repairs.
	var last := _kinds.get_child(-1) as Button
	last.focus_neighbor_bottom = last.get_path_to(_go)
	_go.focus_neighbor_top = _go.get_path_to(last)
	if mark != "":
		_focus_on(mark)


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
		return "Pick what to build here." if bay >= 0 else "Pick what to build, or a spot on the plan."
	if pick == "walls":
		return "The wall runs all the way round, with a gate at the front."
	if bay < 0:
		return "No free spot for this. %s" % ("It goes in a corner." if Catalog.spec(pick).get("lot", false) else "It goes on the ring around the core.")
	if pick == "turret" and keeper.bay_of(bay).is_empty() and keeper.count_of("turret") >= keeper.tier_of("generator"):
		return "Each tier of the generator runs one turret. This one would have no power yet."
	return ""


## What the next tier of the chosen station brings.
func _next_words() -> String:
	if pick == "":
		return ""
	var spec: Dictionary = Catalog.spec(pick)
	var tier := _tier_at(pick)
	var words := String(spec["blurb"])
	if tier < Catalog.max_tier(pick):
		words += "\n%s: %s." % ["Next" if tier > 0 else "First", (spec["next"] as Array)[tier]]
	else:
		words += "\nAs good as it gets."
	return words


## The tier of what the button would work on: at the chosen spot, or of all there is.
func _tier_at(kind: String) -> int:
	if Catalog.spec(kind).get("bay", false) and kind == pick and bay >= 0:
		var held: Dictionary = keeper.bay_of(bay)
		return int(held["tier"]) if held.get("kind", "") == kind else 0
	return keeper.tier_of(kind) if keeper.count_of(kind) >= Catalog.most_of(kind) or kind == "walls" else 0


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(UiKit.NIGHT, 0.58)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_drawer.grow_vertical = Control.GROW_DIRECTION_BOTH
	_drawer.custom_minimum_size = Vector2(1360, 700)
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
	row.add_child(_build_plan())
	row.add_child(_build_list())
	_clan = _build_clan()
	row.add_child(_clan)


func _build_plan() -> Control:
	var part := _column(8)
	_bays = Plan.new()
	_bays.custom_minimum_size = Vector2(PLAN, PLAN)
	part.add_child(_bays)
	_mend = _action("", _repair)
	_mend.custom_minimum_size.y = 40
	part.add_child(_mend)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	part.add_child(gap)
	var threat := _label("Players and infected can break in at any time, also while you are away. Whoever breaks the vault open can take half of what is in it. All damage can be repaired.", 13, MUTED)
	threat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	threat.custom_minimum_size.x = PLAN
	part.add_child(threat)
	return part


func _build_list() -> Control:
	var part := _column(8)
	part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kinds = _column(4)
	part.add_child(_kinds)
	_about = _label("", 15, CREAM)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 64
	part.add_child(_about)
	_note = _label("", 15, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.y = 40
	part.add_child(_note)
	_go = _action("BUILD", _place)
	_go.custom_minimum_size.y = 48
	UiKit.main_action(_go)
	part.add_child(_go)
	return part


func _build_looks() -> Control:
	var part := _column(6)
	part.add_child(_label("LOOK AND GATE", 15, MUTED))
	for each: Button in [
		_action("TRIM COLOR", func() -> void: keeper.cycle_trim(); refresh()),
		_action("ACCENT LIGHT", func() -> void: keeper.cycle_accent(); refresh()),
		_action("CLAN BANNER", func() -> void: keeper.toggle_banner(); refresh()),
		_action("MOVE BASE", func() -> void: close(); host.start_placing()),
	]:
		part.add_child(each)
		_owner_only.append(each)
	part.add_child(_action("LOCK / UNLOCK GATE", func() -> void: keeper.toggle_gate(); refresh()))
	_guest = _column(6)
	part.add_child(_guest)
	_guest.add_child(_action("LEAVE THIS CLAN", func() -> void: host.ask(keeper.peer, "leave", {}); close()))
	return part


func _build_clan() -> VBoxContainer:
	var part := _column(8)
	part.custom_minimum_size.x = 270
	part.add_child(_build_looks())
	var own := _column(8)
	own.size_flags_vertical = Control.SIZE_EXPAND_FILL
	part.add_child(own)
	_owner_only.append(own)
	own.add_child(_label("CLAN", 15, MUTED))
	var naming := HBoxContainer.new()
	naming.add_theme_constant_override("separation", 6)
	own.add_child(naming)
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
	own.add_child(_share)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	own.add_child(scroll)
	_people = _column(6)
	_people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_people)
	return part


## One line for each thing to build: what it is on the left, what the next step costs on the right.
func _kind_button(kind: String) -> Button:
	var spec: Dictionary = Catalog.spec(kind)
	var tier := _tier_at(kind)
	var next := tier + 1
	var btn := Button.new()
	btn.set_meta(MARK, kind)
	btn.custom_minimum_size.y = 42
	UiKit.choose(btn, pick == kind)
	# With a spot chosen, what does not go there steps back.
	var here: bool = pick == kind or bay < 0 or kind != "walls" and keeper.bay_of(bay).is_empty() and Catalog.fits(kind, bay) and keeper.count_of(kind) < Catalog.most_of(kind)
	btn.modulate.a = 1.0 if here else 0.5
	var inside := HBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 14
	inside.offset_right = -14
	inside.add_theme_constant_override("separation", 12)
	btn.add_child(inside)
	var title := _label(String(spec["title"]), 16, CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	inside.add_child(title)
	var most := Catalog.most_of(kind)
	if most > 1:
		inside.add_child(_label("%d OF %d" % [keeper.count_of(kind), most], 13, MUTED))
	if tier > 0:
		inside.add_child(_label("TIER %d%s" % [tier, "" if next <= Catalog.max_tier(kind) else ", MAX"], 13, GOOD))
	if next <= Catalog.max_tier(kind):
		var price := _label("$%d + %d scrap" % [keeper.priced_cash(kind, next), keeper.priced_scrap(kind, next)], 14, AMBER)
		price.custom_minimum_size.x = 124
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		inside.add_child(price)
	for each: Control in inside.find_children("*", "Control", true, false) + [inside]:
		each.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if each is Label:
			each.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func() -> void:
		pick = kind
		if kind == "walls":
			bay = -1
		elif bay < 0 or String(keeper.bay_of(bay).get("kind", "")) != kind and not (keeper.bay_of(bay).is_empty() and Catalog.fits(kind, bay) and keeper.count_of(kind) < Catalog.most_of(kind)):
			bay = keeper.snap_bay_for(kind)
		refresh()
	)
	return btn


func _bay_button(i: int) -> Button:
	var held: Dictionary = keeper.bay_of(i)
	var btn := Button.new()
	btn.set_meta(MARK, "b%d" % i)
	var size := Vector2(68, 46) if i < Catalog.RING else Vector2(74, 74)
	var scale_by := PLAN / (Catalog.COMPOUND * 2.0 + 3.0)
	var off := Catalog.bay_offset(i) * scale_by
	btn.position = Vector2(PLAN, PLAN) * 0.5 + Vector2(off.x, off.z) - size * 0.5
	btn.custom_minimum_size = size
	btn.size = size
	btn.add_theme_font_size_override("font_size", 12)
	btn.clip_text = true
	UiKit.choose(btn, bay == i)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := btn.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_left = 2.0
		box.content_margin_right = 2.0
		btn.add_theme_stylebox_override(state, box)
	if held.is_empty():
		btn.text = "+"
		btn.add_theme_font_size_override("font_size", 20)
		btn.add_theme_color_override("font_color", CREAM if bay == i else MUTED)
	else:
		var broken: bool = keeper.stage_of("b%d" % i) == 2
		btn.text = "%s\n%s" % [String(SHORT.get(held.get("kind", ""), "")), "BROKEN" if broken else "TIER %d" % int(held.get("tier", 1))]
		btn.add_theme_color_override("font_color", BAD if broken else GOOD)
	btn.pressed.connect(func() -> void:
		bay = i
		if not held.is_empty():
			pick = String(held.get("kind", pick))
		elif pick != "" and (not Catalog.fits(pick, i) or keeper.count_of(pick) >= Catalog.most_of(pick)):
			pick = ""
		refresh()
	)
	return btn


## The compound from above: the walls with the gate at the bottom, and the core. The bays are the
## buttons on it.
class Plan:
	extends Control

	var walls := 0
	var half := 14.0

	func _draw() -> void:
		var middle := size * 0.5
		var by := size.x / (half * 2.0 + 3.0)
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.WELL)
		var ring := Rect2(middle - Vector2.ONE * half * by, Vector2.ONE * half * by * 2.0)
		var line := UiKit.FAINT if walls <= 0 else UiKit.AMBER
		var gate := 2.0 * by
		var low := ring.end.y
		if walls <= 0:
			for side: Array in [[ring.position, Vector2(ring.end.x, ring.position.y)], [ring.position, Vector2(ring.position.x, low)], [Vector2(ring.end.x, ring.position.y), ring.end], [Vector2(ring.position.x, low), ring.end]]:
				draw_dashed_line(side[0], side[1], line, 2.0, 8.0)
		else:
			var wide := 2.0 + walls * 1.5
			draw_polyline([Vector2(middle.x - gate, low), Vector2(ring.position.x, low), ring.position, Vector2(ring.end.x, ring.position.y), ring.end, Vector2(middle.x + gate, low)], line, wide)
			draw_line(Vector2(middle.x - gate, low), Vector2(middle.x + gate, low), UiKit.INK, 2.0)
		draw_circle(middle, 26.0, UiKit.AMBER_DEEP)
		draw_arc(middle, 26.0, 0.0, TAU, 32, UiKit.AMBER, 2.0, true)
		var font := get_theme_default_font()
		draw_string(font, middle + Vector2(-26, 5), "CORE", HORIZONTAL_ALIGNMENT_CENTER, 52, 13, UiKit.INK)
		draw_string(font, Vector2(middle.x - 40, low - 8), "GATE", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, UiKit.MUTED)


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
		_note.text = "Pick what to build first."
		_note.add_theme_color_override("font_color", BAD)
		return
	var ok: bool = keeper.place_or_upgrade(pick, bay)
	if ok and on_spot:
		close()
		return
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
