extends CanvasLayer
## A plan of the compound to build on. Pick a spot and what goes there, or only what to build, and
## it finds a spot. Opened at an empty pad it is about that one, and shuts to show it come up.
## The same drawer serves the player's own compound and those of clan mates. Only the owner gets
## the paint and the clan.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Yard := preload("res://scripts/player_bases/base_yard.gd")
const Frame := preload("res://scripts/player_bases/base_frame.gd")
const Pull := preload("res://scripts/player_bases/base_pull.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")

const INK := Glass.INK
const MUTED := Glass.SOFT
const BAD := Glass.RED
## What fits on a bay.
const SHORT := {"generator": "Power", "turret": "Turret", "gunsmith": "Guns", "vault": "Store", "garage": "Garage", "home": "Home", "tower": "Tower", "armory": "Ammo", "garden": "Garden", "greenhouse": "Glass", "water": "Water", "bunkhouse": "Bunks"}
const PLAN := 430.0  # How wide the plan is.
const GIVES := {
	Pull.Cause.GENERATOR: "Generator", Pull.Cause.LIGHTS: "Lights", Pull.Cause.COOKING: "Cooking", Pull.Cause.PEOPLE: "Voices",
}
const MARK := &"mark"  # What a button that is made anew stands for.

var host: Node  # player_bases_manager.gd
var keeper: Node  # The compound that is being built on.
var open := false
var pick := ""
var bay := -1
var on_spot := false  # Opened at an empty pad.

var _dim: ColorRect
var _drawer: PanelContainer
var _hardware: Label
var _note: Label
var _go: Button
var _mend: Button
var _fighting := false  # When the repair button was last drawn.
var _kinds: VBoxContainer
var _bays: Plan
var _works: VBoxContainer  # What nights that were held have taught.
var _rank: Label
var _rank_need: Label
var _rank_go: Button
var _rank_raid: Button
var _when: Label
var _stir: Label  # How far word of the base has spread,
var _causes: Label  # and by what.
var _power: Button
var _lamps: Button
var _look := 0.0
var _about: Label
var _title: Label
var _clan: VBoxContainer
var _tag: LineEdit
var _share: Button
var _people: VBoxContainer
var _guest: VBoxContainer
var _owner_only: Array[Control] = []
var _look_trim: Button
var _look_accent: Button
var _look_paint: Button
var _look_banner: Button
var _look_flag: Button
var _look_sign: Button
var _look_shape: Button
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


func _process(delta: float) -> void:
	if open and (Boot.map_open or host._player.dying or host._player.in_match):
		close()
	# A wave can begin or end while the drawer is open.
	if open and is_instance_valid(keeper) and host.watch.fighting(keeper) != _fighting:
		_show_mend()
	_look -= delta
	if open and is_instance_valid(keeper) and _look <= 0.0:
		_look = 1.0
		_show_stir()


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
	if Controller.in_hand():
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
	_hardware.text = "%d hardware     %d scrap" % [money.x, money.y]
	if keeper == host and keeper.tier_of("generator") > 0:
		_hardware.text += "     Rig %d of %d" % [int(keeper.rig_hardware), keeper.rig_room().x]
	for child in _kinds.get_children():
		child.queue_free()
	for kind in Catalog.KINDS:
		_kinds.add_child(_kind_button(kind))
	for child in _works.get_children():
		child.queue_free()
	for kind: String in Catalog.WORKS:
		_works.add_child(_kind_button(kind))
	for child in _bays.get_children():
		child.queue_free()
	_bays.walls = keeper.walls_tier
	_bays.half = Catalog.COMPOUND
	_bays.queue_redraw()
	for i in Catalog.BAYS:
		_bays.add_child(_bay_button(i))
	_about.text = _next_words()
	_show_rank()
	_show_looks()
	var mine := keeper == host
	_title.text = "Your base" if mine else "%s's base" % String(keeper.owner_id)
	for each in _owner_only:
		each.visible = mine
	_guest.visible = not mine
	_share.text = "Stop sharing" if keeper.shared else "Share with clan"
	if not _tag.has_focus():
		_tag.text = String(keeper.clan_tag)
	_list_people()
	_note.text = _hint()
	_note.add_theme_color_override("font_color", MUTED)
	var built: bool = (pick == "walls" or Catalog.WORKS.has(pick)) and keeper.tier_of(pick) > 0 or bay >= 0 and not keeper.bay_of(bay).is_empty()
	_go.text = "Upgrade" if built else "Build"
	_show_mend()
	_show_stir()
	_go.disabled = pick == ""
	# Straight down from the list is the button that builds, and not the one that repairs.
	var last := _kinds.get_child(-1) as Button
	last.focus_neighbor_bottom = last.get_path_to(_go)
	_go.focus_neighbor_top = _go.get_path_to(last)
	if mark != "":
		_focus_on(mark)


## Nothing is repaired in the middle of a wave, but between two of them it is.
func _show_rank() -> void:
	if _rank == null or keeper == null:
		return
	var now: int = int(keeper.rank)
	_rank.text = "%s  ·  %d snap slots\n%s" % [Tiers.name_of(now), Tiers.slots(now), Tiers.look_of(now)]
	var next := Tiers.next_rank(now)
	if next == 0:
		_rank_need.text = "Fortress is the last rank."
		_rank_go.visible = false
		_rank_raid.visible = false
		return
	var money: Vector2i = keeper.trade.within_reach() if keeper.trade != null else Vector2i.ZERO
	var have_hw: int = money.x
	var have_sc: int = money.y
	var need_hw := Tiers.cost_hardware(next)
	var need_sc := Tiers.cost_scrap(next)
	var raid: bool = keeper.raid_held
	_rank_need.text = "%s  Materials %d/%d hardware, %d/%d scrap. Raid at %s: %s." % [
		Tiers.goal_words(now, have_hw, have_sc, raid), have_hw, need_hw, have_sc, need_sc, Tiers.name_of(now), "held" if raid else "still to hold"]
	_rank_go.visible = keeper.can_build()
	_rank_go.disabled = not Tiers.ready(now, have_hw, have_sc, raid)
	_rank_go.text = "Raise to %s" % Tiers.name_of(next)
	_rank_raid.visible = keeper.can_build() and not raid
	_rank_raid.disabled = false


func _show_looks() -> void:
	if keeper == null or _look_trim == null:
		return
	var now: int = int(keeper.rank)
	_look_trim.text = "Trim color  %d of %d" % [int(keeper.trim_i) + 1, Tiers.trim_count(now)]
	_look_accent.text = "Accent light  %d of %d" % [int(keeper.accent_i) + 1, Tiers.accent_count(now)]
	_look_paint.text = "Paint  opens at Outpost" if Tiers.paint_count(now) <= 0 else "Paint  %d of %d" % [int(keeper.paint_i) + 1, Tiers.paint_count(now)]
	_look_banner.text = "Clan banner" if Tiers.lets_banner(now) or keeper.banner else "Clan banner  opens at Stronghold"
	_look_flag.text = "Yard flag" if Tiers.lets_flag(now) or keeper.yard_flag else "Yard flag  opens at Outpost"
	_look_sign.text = "Yard sign" if Tiers.lets_sign(now) or String(keeper.sign_text) != "" else "Yard sign  opens at Outpost"
	_look_shape.text = "Wall shape" if Tiers.lets_shape(now) or int(keeper.wall_shape) != 0 else "Wall shape  opens at Compound"


func _raise_rank() -> void:
	if keeper.raise_rank():
		refresh()
	else:
		_note.text = String(keeper.last_error)
		_note.add_theme_color_override("font_color", BAD)


func _call_raid() -> void:
	if keeper.call_rank_raid():
		close()
	else:
		_note.text = String(keeper.last_error)
		_note.add_theme_color_override("font_color", BAD)


func _show_mend() -> void:
	var price: Vector2i = keeper.mend_price()
	_fighting = host.watch.fighting(keeper)
	_mend.visible = not keeper.wear.is_empty()
	_mend.disabled = _fighting
	_mend.text = "Repair after this wave" if _fighting else "Repair everything for %d hardware and %d scrap" % [price.x, price.y]


## What gives the base away, and what that will bring.
func _show_stir() -> void:
	_when.text = "%s  ·  Nights held: %d" % [host.watch.night.when_words(keeper), keeper.nights_held]
	var out := Pull.given(keeper, 1.0)
	var later := Pull.reach(out)
	var now: float = keeper.stir if keeper.stir >= 0.0 else later
	var trend := "rising" if later > now + 25.0 else "fading" if later < now - 25.0 else "steady"
	_stir.text = "Noticed from %d m away, and %s" % [roundi(now / 10.0) * 10, trend] if now >= 10.0 else "Nobody has noticed this base yet"
	var many: int = host.watch.night.expected(keeper)
	if many > 0 and many < Pull.PLENTY:
		_stir.text += ".  Few live near enough to come"
	elif many >= Pull.PLENTY_MORE:
		_stir.text += ".  Many live near enough to come"
	var loud: Array = out.keys()
	loud.sort_custom(func(a: int, b: int) -> bool: return out[a] > out[b])
	_causes.text = "At night:  %s" % "   ".join(PackedStringArray(loud.map(func(cause: int) -> String: return "%s %d m" % [GIVES[cause], roundi(out[cause] / 10.0) * 10])))
	_power.visible = keeper.works("generator")
	_power.text = "Start the generator" if keeper.shut_down else "Shut down the generator"
	_lamps.visible = _power.visible
	_lamps.disabled = keeper.shut_down
	_lamps.text = "Lights on" if keeper.unlit else "Lights off"


## Who asks to be let in, and who is in.
func _list_people() -> void:
	for child in _people.get_children():
		child.queue_free()
	for uid: String in host.wishes:
		_people.add_child(_person("%s asks to join" % host.wishes[uid]["name"], "Let in", func() -> void: host.accept_wish(uid); refresh(), Glass.GOLD))
	for uid: String in host.crew:
		_people.add_child(_person(String(host.crew[uid]), "Remove", func() -> void: host.drop_mate(uid); refresh(), INK))
	if _people.get_child_count() == 0 or host.wishes.is_empty() and host.crew.is_empty():
		var none := _label("", 14, MUTED)
		none.text = "Nobody yet. Friends ask to join at your core." if host.shared and host.clan_tag != "" else "Pick a tag and share the base. Then friends can ask to join at your core."
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_people.add_child(none)


func _person(who: String, deed: String, cb: Callable, tint: Color) -> Control:
	var row := HBoxContainer.new()
	var label := _label(who, 15, tint)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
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
	if Catalog.WORKS.has(pick):
		var kept := String(keeper.last_error)
		var trouble := "" if keeper.next_tier(pick, -1) > 0 else String(keeper.last_error)
		keeper.last_error = kept
		return trouble
	if bay < 0:
		return "No free spot for this. %s" % ("It goes in a corner." if Catalog.spec(pick).get("lot", false) else "It goes on a plot in the yard or along the wall." if Catalog.spec(pick).get("plot", false) else "It goes on the ring around the core.")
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
	return keeper.tier_of(kind) if keeper.count_of(kind) >= Catalog.most_of(kind) or kind == "walls" or Catalog.WORKS.has(kind) else 0


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.024, 0.047, 0.35)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_drawer.grow_vertical = Control.GROW_DIRECTION_BOTH
	_drawer.custom_minimum_size = Vector2(1360, 700)
	add_child(_drawer)
	Sheet.frost(_drawer)
	var col := _column(12)
	_drawer.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	col.add_child(top)
	_title = Sheet.words("", 26, INK, 700)
	top.add_child(_title)
	_hardware = _label("", 17, MUTED)
	_hardware.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hardware.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hardware.clip_text = true
	top.add_child(_hardware)
	top.add_child(_action("Close", close))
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
	_rank = _label("", 16, INK)
	_rank.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rank.custom_minimum_size.x = PLAN
	part.add_child(_rank)
	_rank_need = _label("", 14, MUTED)
	_rank_need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rank_need.custom_minimum_size.x = PLAN
	part.add_child(_rank_need)
	var ranks := HBoxContainer.new()
	ranks.add_theme_constant_override("separation", 8)
	part.add_child(ranks)
	_rank_raid = _action("Call the proving raid", _call_raid)
	_rank_go = _action("Raise rank", _raise_rank)
	for each: Button in [_rank_raid, _rank_go]:
		each.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ranks.add_child(each)
	_mend = _action("", _repair)
	_mend.custom_minimum_size.y = 40
	part.add_child(_mend)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	part.add_child(gap)
	_works = _column(4)
	part.add_child(_works)
	_when = _label("", 15, INK)
	part.add_child(_when)
	var threat := _label("A night horde that breaks into your storage takes a quarter of it, never what you built. Players can break in at any time and take half of an open vault. All damage can be repaired.", 13, MUTED)
	threat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	threat.custom_minimum_size.x = PLAN
	part.add_child(threat)
	return part


func _build_list() -> Control:
	var part := _column(8)
	part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kinds = _column(4)
	part.add_child(_kinds)
	_about = _label("", 15, INK)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 64
	part.add_child(_about)
	_note = _label("", 15, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.y = 40
	part.add_child(_note)
	_go = _action("Build", _place)
	_go.custom_minimum_size.y = 48
	Sheet.main(_go)
	part.add_child(_go)
	part.add_child(_action("Upgrade and move this bay", _open_upgrade))
	_stir = _label("", 15, INK)
	part.add_child(_stir)
	_causes = _label("", 14, MUTED)
	part.add_child(_causes)
	var switches := HBoxContainer.new()
	switches.add_theme_constant_override("separation", 8)
	part.add_child(switches)
	_power = _action("", func() -> void: keeper.toggle_power(); _show_stir())
	_lamps = _action("", func() -> void: keeper.toggle_lamps(); _show_stir())
	for each: Button in [_power, _lamps]:
		each.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		switches.add_child(each)
	return part


func _build_looks() -> Control:
	var part := _column(6)
	part.add_child(_label("Look and gate", 15, MUTED))
	_look_trim = _action("Trim color", func() -> void: keeper.cycle_trim(); refresh())
	_look_accent = _action("Accent light", func() -> void: keeper.cycle_accent(); refresh())
	_look_paint = _action("Paint", func() -> void: _yard_look("paint"); refresh())
	_look_banner = _action("Clan banner", func() -> void: keeper.toggle_banner(); refresh())
	_look_flag = _action("Yard flag", func() -> void: _yard_look("flag"); refresh())
	_look_sign = _action("Yard sign", func() -> void: _yard_look("sign"); refresh())
	_look_shape = _action("Wall shape", func() -> void: _yard_look("shape"); refresh())
	for each: Button in [
		_look_trim, _look_accent, _look_paint, _look_banner, _look_flag, _look_sign,
		_action("Gate side", func() -> void: _yard_look("gate"); refresh()),
		_look_shape,
		_action("Move base", func() -> void: close(); host.start_placing()),
	]:
		part.add_child(each)
		_owner_only.append(each)
	part.add_child(_action("Lock or unlock gate", func() -> void: keeper.toggle_gate(); refresh()))
	part.add_child(_label("Rooms", 15, MUTED))
	part.add_child(_action("Material", func() -> void: host.cycle_frame_mat(); refresh()))
	part.add_child(_action("Story", func() -> void: host.cycle_frame_story(); refresh()))
	for kind: String in Frame.KINDS:
		part.add_child(_action(String(Frame.spec(kind).get("short", kind)), func() -> void: close(); host.start_frame(kind)))
	part.add_child(_label("Yard", 15, MUTED))
	var yard_kinds: Array[String] = ["turret", "spikes", "wire", "propane", "flood", "wall", "corner", "sign", "flag", "lamp", "bench", "crate", "table", "cot"]
	for kind: String in yard_kinds:
		part.add_child(_action(String({"turret": "Yard turret", "spikes": "Spike strip", "wire": "Barbed wire", "propane": "Propane trap", "flood": "Floodlight", "wall": "Wall panel", "corner": "Corner brace", "sign": "Sign", "flag": "Flag", "lamp": "Lamp", "bench": "Bench", "crate": "Crate", "table": "Table", "cot": "Cot"}[kind]), func() -> void: close(); host.start_yard(kind)))
	_guest = _column(6)
	part.add_child(_guest)
	_guest.add_child(_action("Leave this clan", func() -> void: host.ask(keeper.peer, "leave", {}); close()))
	return part


func _build_clan() -> VBoxContainer:
	var part := _column(8)
	part.custom_minimum_size.x = 270
	part.add_child(_build_looks())
	var own := _column(8)
	own.size_flags_vertical = Control.SIZE_EXPAND_FILL
	part.add_child(own)
	_owner_only.append(own)
	own.add_child(_label("Clan", 15, MUTED))
	var naming := HBoxContainer.new()
	naming.add_theme_constant_override("separation", 6)
	own.add_child(naming)
	_tag = LineEdit.new()
	_tag.placeholder_text = "Tag"
	_tag.max_length = ClanTag.LONGEST
	_tag.add_theme_stylebox_override("normal", Glass.pane(Color(0, 0, 0, 0.25), 14, Vector2(14, 6)))
	_tag.add_theme_stylebox_override("focus", Glass.pane(Glass.CELL_ON, 14, Vector2(14, 6)))
	_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag.text_submitted.connect(func(_words: String) -> void: _set_tag())
	_tag.focus_exited.connect(func() -> void:
		if open and keeper == host and ClanTag.clean_tag(_tag.text) != String(host.clan_tag):
			host.set_clan(_tag.text)
			refresh.call_deferred())
	naming.add_child(_tag)
	# A controller has no keys to type one with.
	naming.add_child(_action("Next name", func() -> void: _tag.text = ClanTag.READY_MADE[(ClanTag.READY_MADE.find(_tag.text) + 1) % ClanTag.READY_MADE.size()]; _set_tag()))
	_share = _action("Share with clan", func() -> void: keeper.toggle_share(); refresh())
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
	var btn := _action("", Callable())
	btn.set_meta(MARK, kind)
	btn.custom_minimum_size.y = 34
	Sheet.dress(btn, pick == kind)
	# With a spot chosen, what does not go there steps back.
	var here: bool = pick == kind or bay < 0 or kind != "walls" and not Catalog.WORKS.has(kind) and keeper.bay_of(bay).is_empty() and Catalog.fits(kind, bay) and not Catalog.hindered(kind, bay, keeper._bays) and keeper.count_of(kind) < Catalog.most_of(kind)
	btn.modulate.a = 1.0 if here else 0.5
	var inside := HBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 14
	inside.offset_right = -14
	inside.add_theme_constant_override("separation", 12)
	btn.add_child(inside)
	var title := _label(Glass.calm(spec["title"]), 16, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	inside.add_child(title)
	var most := Catalog.most_of(kind)
	if most > 1:
		inside.add_child(_label("%d of %d" % [keeper.count_of(kind), most], 13, MUTED))
	if tier > 0:
		inside.add_child(_label("Built" if Catalog.max_tier(kind) == 1 and Catalog.WORKS.has(kind) else "Level %d%s" % [tier, "" if next <= Catalog.max_tier(kind) else ", best"], 13, MUTED))
	var nights: int = Catalog.WORKS[kind]["nights"][next - 1] if Catalog.WORKS.has(kind) and next <= Catalog.max_tier(kind) else 0
	if keeper.nights_held < nights:
		btn.modulate.a = 0.6
		inside.add_child(_label("Hold %d %s" % [nights, "night" if nights == 1 else "nights"], 14, MUTED))
	elif next <= Catalog.max_tier(kind):
		var price := _label("%d hardware + %d scrap" % [keeper.priced_hardware(kind, next), keeper.priced_scrap(kind, next)], 14, INK)
		price.custom_minimum_size.x = 124
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		inside.add_child(price)
	for each: Control in inside.find_children("*", "Control", true, false) + [inside]:
		each.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if each is Label:
			each.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func() -> void:
		pick = kind
		if kind == "walls" or Catalog.WORKS.has(kind):
			bay = -1
		elif bay < 0 or String(keeper.bay_of(bay).get("kind", "")) != kind and not (keeper.bay_of(bay).is_empty() and Catalog.fits(kind, bay) and not Catalog.hindered(kind, bay, keeper._bays) and keeper.count_of(kind) < Catalog.most_of(kind)):
			bay = keeper.snap_bay_for(kind)
		refresh()
	)
	return btn


func _bay_button(i: int) -> Button:
	var held: Dictionary = keeper.bay_of(i)
	var btn := _action("", Callable())
	btn.set_meta(MARK, "b%d" % i)
	btn.visible = not held.is_empty() or (not Catalog.hindered("", i, keeper._bays) and keeper.slot_open(i))
	var size := Vector2(74, 74) if Catalog.is_lot(i) else Vector2(62, 42) if i >= Catalog.PLOTS else Vector2(68, 46)
	var scale_by := PLAN / (Catalog.COMPOUND * 2.0 + 3.0)
	var off := Catalog.bay_offset(i) * scale_by
	btn.position = Vector2(PLAN, PLAN) * 0.5 + Vector2(off.x, off.z) - size * 0.5
	btn.custom_minimum_size = size
	btn.size = size
	btn.add_theme_font_size_override("font_size", 12)
	btn.clip_text = true
	Sheet.dress(btn, bay == i, 12)
	for state: String in ["normal", "hover", "pressed"]:
		var box := btn.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_left = 2.0
		box.content_margin_right = 2.0
		btn.add_theme_stylebox_override(state, box)
	if held.is_empty():
		btn.text = "+"
		btn.add_theme_font_size_override("font_size", 20)
		btn.add_theme_color_override("font_color", INK if bay == i else MUTED)
	else:
		var broken: bool = keeper.stage_of("b%d" % i) == 2
		var branch := String(held.get("branch", ""))
		var mark := String(Catalog.branch_spec(String(held.get("kind", "")), branch).get("short", ""))
		btn.text = "%s\n%s" % [String(SHORT.get(held.get("kind", ""), "")), "Broken" if broken else ("L%d %s" % [int(held.get("tier", 1)), mark]).strip_edges()]
		btn.add_theme_color_override("font_color", BAD if broken else INK)
	btn.pressed.connect(func() -> void:
		bay = i
		if not held.is_empty():
			pick = String(held.get("kind", pick))
		elif pick != "" and (not Catalog.fits(pick, i) or Catalog.hindered(pick, i, keeper._bays) or keeper.count_of(pick) >= Catalog.most_of(pick)):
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
		Glass.fill(self, Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.2), 20.0)
		var ring := Rect2(middle - Vector2.ONE * half * by, Vector2.ONE * half * by * 2.0)
		var line := Glass.FAINT if walls <= 0 else Color(1, 1, 1, 0.6)
		var gate := 2.0 * by
		var low := ring.end.y
		if walls <= 0:
			for side: Array in [[ring.position, Vector2(ring.end.x, ring.position.y)], [ring.position, Vector2(ring.position.x, low)], [Vector2(ring.end.x, ring.position.y), ring.end], [Vector2(ring.position.x, low), ring.end]]:
				draw_dashed_line(side[0], side[1], line, 2.0, 8.0)
		else:
			var wide := 2.0 + walls * 1.5
			draw_polyline([Vector2(middle.x - gate, low), Vector2(ring.position.x, low), ring.position, Vector2(ring.end.x, ring.position.y), ring.end, Vector2(middle.x + gate, low)], line, wide)
			draw_line(Vector2(middle.x - gate, low), Vector2(middle.x + gate, low), Glass.FAINT, 2.0)
		draw_circle(middle, 26.0, Glass.CELL_ON, true, -1.0, true)
		Glass.write(self, middle + Vector2(0, 5), "Core", 13, Glass.INK, 0.5, 600, false)
		Glass.write(self, Vector2(middle.x, low - 9), "Gate", 12, Glass.SOFT, 0.5, 600, false)


static func _column(gap: int) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", gap)
	return made


static func _label(words: String, size: int, tint: Color) -> Label:
	return Sheet.words(words, size, tint, 600 if tint == INK else 500)


func _open_upgrade() -> void:
	if bay < 0 or keeper.bay_of(bay).is_empty():
		_note.text = "Pick a bay that already has something in it."
		_note.add_theme_color_override("font_color", BAD)
		return
	close()
	host.upgrade.show_bay(keeper, bay)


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
	_note.add_theme_color_override("font_color", Glass.GREEN if ok else BAD)
	if not ok:
		_note.text = String(keeper.last_error)


func _repair() -> void:
	var ok: bool = keeper.mend()
	refresh()
	_note.text = ("Everything is repaired." if keeper == host else "Asked for the repairs.") if ok else String(keeper.last_error)
	_note.add_theme_color_override("font_color", Glass.GREEN if ok else BAD)


func _yard_look(what: String) -> void:
	if keeper == host:
		match what:
			"paint":
				host.cycle_paint()
			"flag":
				host.toggle_yard_flag()
			"sign":
				host.cycle_sign()
			"gate":
				host.cycle_gate_side()
			"shape":
				host.cycle_wall_shape()
		return
	match what:
		"paint":
			var open := maxi(Tiers.paint_count(int(keeper.rank)), int(keeper.paint_i) + 1)
			host.ask(keeper.peer, "look", {"paint": (int(keeper.paint_i) + 1) % mini(open, Yard.PAINT.size())})
		"flag":
			host.ask(keeper.peer, "look", {"yard_flag": not keeper.yard_flag})
		"sign":
			var words: Array[String] = ["", "HOME", "KEEP OUT", "CLAN"]
			var i := words.find(String(keeper.sign_text))
			host.ask(keeper.peer, "look", {"sign": words[(i + 1) % words.size()]})
		"gate":
			host.ask(keeper.peer, "look", {"gate_side": (int(keeper.gate_side) + 1) % 4})
		"shape":
			host.ask(keeper.peer, "look", {"wall_shape": (int(keeper.wall_shape) + 1) % 3})


func _action(label: String, cb: Callable) -> Button:
	return Sheet.button(label, cb)
