extends CanvasLayer
## Bottom hotbar, vitals and the Tab / I backpack. GL Compatibility: flat panels, no shaders.
## Tiles and labels are made once and only rewritten when the loadout changes.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const POINTER := &"pointer_panels"

const INK := UiKit.INK
const MUTED := UiKit.MUTED
const PLATE := Color(UiKit.PLATE, 0.88)
const PLATE_ON := Color(UiKit.CARD_HOT, 0.94)
const GOLD := UiKit.AMBER
const HEALTH := UiKit.BAD
const ARMOR := UiKit.BLUE
const STAMINA := UiKit.AMBER
const TILE := Vector2(92, 80)
const PACK_TILE := Vector2(82, 74)
const ACROSS := 8  # Tiles of the pack in a row. The cards above them are as wide together.
const EDGE := 24.0
const PACK_AT := 172.0
const SHEET_WIDE := EDGE * 2.0 + ACROSS * PACK_TILE.x + (ACROSS - 1) * 8.0
const GAP := 8.0
const LOOK_EVERY := 0.1
## The gear that is always carried. Its plates only show while they have something to say.
const GEAR_KEYS := "F  Light     T  Flare     U  Grapple     X  Drone     `  Decoy     O  Skills"

var bag: Bag
var _keys: Label
var world: Node
var player: Node

var _hotbar: Control
var _vitals: Control
var _pack_root: Control
var _slots: Array[Panel] = []
var _slot_role: Array[Label] = []
var _slot_name: Array[Label] = []
var _slot_ammo: Array[Label] = []
var _slot_key: Array[Label] = []
var _pack_tiles: Array[Panel] = []
var _pack_name: Array[Label] = []
var _pack_n: Array[Label] = []
var _cards: Array[Panel] = []
var _card_title: Array[Label] = []
var _card_mods: Array[Label] = []
var _armor_card: Label
var _cash: Label
var _tip: PanelContainer
var _tip_title: Label
var _tip_line: Label
var _tip_value: Label
var _health_fill: ColorRect
var _armor_fill: ColorRect
var _stamina_fill: ColorRect
var _health_words: Label
var _armor_words: Label
var _stamina_words: Label
var _drop_btn: Button
var _core_btn: Button
var _picked := -1
var _hover_pack := -1
var _paint := ""
var _hands := ""  # What is held and what is left in it.
var _look_wait := 0.0
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _open_nodes := 0


func setup(host: Node) -> void:
	world = host
	player = host.get("player")
	name = "TacticalHud"
	layer = 11
	bag = Bag.new()
	var box: Variant = null
	if host.get("logistics"):
		box = host.logistics.pack
	bag.setup(host, player, box)
	if player:
		player.set_meta("tactical_hotbar", true)
	_open_nodes = _count_nodes()


func _ready() -> void:
	_build()
	_hide_old_hud()
	_open_nodes = _count_nodes()
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()
	_refresh(true)


func is_open() -> bool:
	return bag != null and bag.open


func node_count() -> int:
	return _count_nodes()


func closed_node_count() -> int:
	return _open_nodes


func _build() -> void:
	_hotbar = Control.new()
	_hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	add_child(_hotbar)
	for i in Bag.SLOTS:
		var tile := _tile(TILE)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.gui_input.connect(_on_hotbar_input.bind(i))
		_hotbar.add_child(tile)
		_slots.append(tile)
		_slot_key.append(_label(tile, 12, GOLD, Vector2(6, 1)))
		_slot_role.append(_label(tile, 11, UiKit.MUTED, Vector2(6, 19)))
		_slot_name.append(_label(tile, 12, INK, Vector2(6, 36)))
		_slot_ammo.append(_label(tile, 14, INK, Vector2(6, 54)))
		_slot_key[i].size = Vector2(TILE.x - 12, 16)
		_slot_role[i].size = Vector2(TILE.x - 12, 16)
		_slot_ammo[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_slot_ammo[i].size = Vector2(TILE.x - 12, 18)
		_slot_name[i].size = Vector2(TILE.x - 12, 18)
		_slot_name[i].clip_text = true
		_slot_role[i].clip_text = true

	_vitals = Control.new()
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	add_child(_vitals)
	var plate := Panel.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = Vector2(-10, -8)
	plate.size = Vector2(240, 108)
	plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PLATE, 0.72)))
	_vitals.add_child(plate)
	_health_words = _label(_vitals, 13, INK, Vector2(0, 0))
	_health_fill = _bar(_vitals, Vector2(0, 18), HEALTH)
	_armor_words = _label(_vitals, 13, ARMOR, Vector2(0, 32))
	_armor_fill = _bar(_vitals, Vector2(0, 50), ARMOR)
	_stamina_words = _label(_vitals, 13, STAMINA, Vector2(0, 64))
	_stamina_fill = _bar(_vitals, Vector2(0, 82), STAMINA)

	_pack_root = Control.new()
	_pack_root.visible = false
	_pack_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pack_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_pack_root)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	_pack_root.add_child(dim)

	var sheet := Panel.new()
	sheet.name = "Sheet"
	sheet.add_theme_stylebox_override("panel", UiKit.plate())
	_pack_root.add_child(sheet)

	var heading := _label(sheet, 20, INK, Vector2(24, 16))
	heading.text = "BACKPACK"
	_cash = _label(sheet, 16, GOLD, Vector2(SHEET_WIDE - EDGE - 200, 18))
	_cash.size = Vector2(200, 22)
	_cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	for i in 2:
		var card := _tile(Vector2(272, 108))
		card.position = Vector2(EDGE + i * 284, 52)
		sheet.add_child(card)
		_cards.append(card)
		_card_title.append(_label(card, 16, INK, Vector2(12, 10)))
		_card_mods.append(_label(card, 12, MUTED, Vector2(12, 40)))
		_card_mods[i].size = Vector2(248, 64)
		_card_mods[i].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.gui_input.connect(_on_card_input.bind(i))

	var rig := _tile(Vector2(144, 108))
	rig.position = Vector2(EDGE + 568, 52)
	sheet.add_child(rig)
	_armor_card = _label(rig, 14, ARMOR, Vector2(12, 12))
	_armor_card.size = Vector2(120, 90)
	_armor_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	for i in Bag.MOST:
		var tile := _tile(PACK_TILE)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.gui_input.connect(_on_pack_input.bind(i))
		tile.mouse_entered.connect(_on_pack_hover.bind(i))
		tile.mouse_exited.connect(_on_pack_leave.bind(i))
		sheet.add_child(tile)
		_pack_tiles.append(tile)
		_pack_name.append(_label(tile, 11, INK, Vector2(6, 8)))
		_pack_name[i].size = Vector2(PACK_TILE.x - 12, 36)
		_pack_name[i].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_pack_name[i].clip_text = true
		_pack_n.append(_label(tile, 14, GOLD, Vector2(6, 48)))
		_pack_n[i].size = Vector2(PACK_TILE.x - 12, 18)
		_pack_n[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_drop_btn = Button.new()
	_drop_btn.text = "DROP"
	_drop_btn.custom_minimum_size = Vector2(88, 32)
	_drop_btn.pressed.connect(_drop_picked)
	sheet.add_child(_drop_btn)
	_core_btn = Button.new()
	_core_btn.text = "PLACE BASE CORE"
	_core_btn.custom_minimum_size = Vector2(196, 32)
	_core_btn.pressed.connect(_place_core)
	sheet.add_child(_core_btn)
	_keys = _label(sheet, 13, MUTED, Vector2.ZERO)
	_keys.size = Vector2(400, 20)
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_keys.text = GEAR_KEYS

	_tip = PanelContainer.new()
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip_skin := StyleBoxFlat.new()
	tip_skin.bg_color = Color(UiKit.PLATE, 0.96)
	tip_skin.set_corner_radius_all(6)
	tip_skin.set_content_margin_all(10)
	_tip.add_theme_stylebox_override("panel", tip_skin)
	_pack_root.add_child(_tip)
	var tip_col := VBoxContainer.new()
	_tip.add_child(tip_col)
	_tip_title = Label.new()
	_tip_title.add_theme_font_size_override("font_size", 15)
	_tip_title.add_theme_color_override("font_color", INK)
	tip_col.add_child(_tip_title)
	_tip_line = Label.new()
	_tip_line.add_theme_font_size_override("font_size", 12)
	_tip_line.add_theme_color_override("font_color", MUTED)
	tip_col.add_child(_tip_line)
	_tip_value = Label.new()
	_tip_value.add_theme_font_size_override("font_size", 13)
	_tip_value.add_theme_color_override("font_color", GOLD)
	tip_col.add_child(_tip_value)


func _tile(size: Vector2) -> Panel:
	var tile := Panel.new()
	tile.custom_minimum_size = size
	tile.size = size
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(6)
	skin.border_width_left = 2
	skin.border_width_top = 2
	skin.border_width_right = 2
	skin.border_width_bottom = 2
	skin.border_color = Color(UiKit.LINE, 0.9)
	tile.add_theme_stylebox_override("panel", skin)
	return tile


func _label(into: Control, size: int, tint: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(label)
	Prefs.contrast_label(label, 0)  # It is on a plate of its own.
	return label


func _bar(into: Control, at: Vector2, tint: Color) -> ColorRect:
	var back := ColorRect.new()
	back.position = at
	back.size = Vector2(220, 10)
	back.color = Color(UiKit.WELL, 0.85)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(back)
	var fill := ColorRect.new()
	fill.position = at
	fill.size = Vector2(220, 10)
	fill.color = tint
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(fill)
	return fill


func _fit() -> void:
	var scale := Prefs.hud_scale()
	_hotbar.scale = Vector2.ONE * scale
	var wide := Bag.SLOTS * TILE.x + (Bag.SLOTS - 1) * GAP
	_hotbar.offset_left = -wide * 0.5 * scale
	_hotbar.offset_right = wide * 0.5 * scale
	_hotbar.offset_top = -TILE.y * scale - 18.0
	_hotbar.offset_bottom = -18.0
	for i in Bag.SLOTS:
		_slots[i].position = Vector2(i * (TILE.x + GAP), 0)
	_vitals.scale = Vector2.ONE * scale
	_vitals.offset_left = 28
	_vitals.offset_top = -118
	_vitals.offset_right = 260
	_vitals.offset_bottom = -18
	_lay_sheet()


## The sheet is as tall as the rows of the pack that are there, with the buttons under the last.
func _lay_sheet() -> void:
	var rows := 1
	for i in Bag.MOST:
		var row := i / ACROSS
		_pack_tiles[i].position = Vector2(EDGE + i % ACROSS * (PACK_TILE.x + 8), PACK_AT + row * (PACK_TILE.y + 8))
		if _pack_tiles[i].visible:
			rows = row + 1
	var under := PACK_AT + rows * (PACK_TILE.y + 8) + 10
	_drop_btn.position = Vector2(EDGE, under)
	_core_btn.position = Vector2(EDGE + 96, under)
	_keys.position = Vector2(SHEET_WIDE - EDGE - _keys.size.x, under + 7)
	var sheet: Panel = _pack_root.get_node("Sheet")
	sheet.size = Vector2(SHEET_WIDE, under + 34 + 20)
	sheet.position = (get_viewport().get_visible_rect().size - sheet.size) * 0.5


func _process(delta: float) -> void:
	var hide := player == null or Boot.map_open or bool(player.get("dying")) \
			or bool(player.get("chat_controls_locked")) or bool(player.get("match_controls_locked"))
	visible = not hide
	_hotbar.visible = not bag.open
	_vitals.visible = true
	if hide:
		if bag.open:
			_close_pack()
		return
	# What is in the hands shows at once. The rest is only looked over a few times a second.
	_look_wait -= delta
	var hands := "%s %s %d" % [player.get("weapon"), player.ammo_text() if player.has_method("ammo_text") else "", bag.active]
	if hands != _hands or bag.open or _look_wait <= 0.0:
		_hands = hands
		_look_wait = LOOK_EVERY
		_refresh(false)
	_paint_vitals()
	if bag.open:
		_tip.position = get_viewport().get_mouse_position() + Vector2(16, 18)


func _refresh(force: bool) -> void:
	var view := bag.hotbar_view()
	var key := str(bag.active) + str(bag.open) + str(view) + str(bag.tiles) + str(bag.room()) + str(bag.cash()) + str(player.get("_reloading") if player else false)
	if not force and key == _paint:
		return
	_paint = key
	for i in Bag.SLOTS:
		var row: Dictionary = view[i]
		_slot_key[i].text = str(i + 1)
		_slot_role[i].text = "RELOADING" if i == bag.active and player and player.get("_reloading") == true else String(row.get("role", ""))
		_slot_name[i].text = _short_hotbar(row)
		_slot_ammo[i].text = String(row.get("ammo", ""))
		_paint_tile(_slots[i], i == bag.active, int(row.get("rarity", 0)), String(row.get("label", "")) != "—")
	if not bag.open:
		return
	_cash.text = "CASH  %d" % bag.cash()
	_paint_card(0, bag.primary)
	_paint_card(1, bag.secondary)
	var armor := float(player.get("armor")) if player else 0.0
	_armor_card.text = "ARMOR / RIG\n%d\n%s" % [ceili(armor), "Plate ready" if bag._find_id(Bag.HEAL_IDS) >= 0 else "No spare plate"]
	for i in Bag.MOST:
		var item := bag.tile(i)
		_pack_tiles[i].visible = i < bag.room() or not item.is_empty()
		if item.is_empty():
			_pack_name[i].text = ""
			_pack_n[i].text = ""
			_paint_tile(_pack_tiles[i], i == _picked, 0, false)
		else:
			var tip := bag.tooltip(item)
			_pack_name[i].text = bag.short_name(item)
			_pack_n[i].text = String(tip["value"])
			_paint_tile(_pack_tiles[i], i == _picked, int(item.get("rarity", 0)), true)
	_lay_sheet()


func _paint_card(index: int, kind: String) -> void:
	if kind == "":
		_card_title[index].text = "PRIMARY" if index == 0 else "SECONDARY"
		_card_mods[index].text = "Empty"
		_paint_tile(_cards[index], false, 0, false)
		return
	var spec: Dictionary = Weapons.spec(kind)
	_card_title[index].text = "%s   %s" % ["PRIMARY" if index == 0 else "SECONDARY", spec.get("label", kind)]
	var bits: PackedStringArray = []
	for chip: Dictionary in bag.mods_of(kind):
		bits.append("%s %s" % [chip["slot"], _chip_part(String(chip["part"]))])
	if bits.is_empty():
		_card_mods[index].text = "No mod slots"
	else:
		var mid := ceili(bits.size() / 2.0)
		_card_mods[index].text = "   ".join(bits.slice(0, mid)) + "\n" + "   ".join(bits.slice(mid))
	_paint_tile(_cards[index], String(player.get("weapon")) == kind, bag.rarity_of(kind), true)


func _paint_tile(tile: Panel, on: bool, rarity: int, filled: bool) -> void:
	var skin := tile.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	skin.bg_color = PLATE_ON if on else PLATE
	var edge := GOLD if on else Color(UiKit.LINE, 0.9)
	if filled and rarity > 0:
		edge = Rarity.color_of(rarity).lerp(edge, 0.35 if not on else 0.0)
	skin.border_color = edge
	tile.add_theme_stylebox_override("panel", skin)


func _paint_vitals() -> void:
	if player == null:
		return
	var hp := float(player.get("health"))
	var hp_max := maxf(float(player.get("max_health")), 1.0)
	_health_fill.size.x = 220.0 * clampf(hp / hp_max, 0.0, 1.0)
	_health_words.text = "HEALTH  %d" % int(round(hp))
	var armor := float(player.get("armor"))
	var armor_max := float(player.get("MAX_ARMOR")) if player.get("MAX_ARMOR") != null else 100.0
	_armor_fill.size.x = 220.0 * clampf(armor / maxf(armor_max, 1.0), 0.0, 1.0)
	_armor_words.text = "ARMOR  %d" % ceili(armor)
	_armor_words.visible = true
	var stamina := 1.0
	var brawl: Variant = player.get("brawl")
	if brawl:
		var pool: float = brawl.max_stamina() if brawl.has_method("max_stamina") else 100.0
		stamina = float(brawl.stamina) / maxf(pool, 1.0)
	_stamina_fill.size.x = 220.0 * clampf(stamina, 0.0, 1.0)
	_stamina_words.text = "STAMINA  %d" % int(round(stamina * 100.0))


func _input(event: InputEvent) -> void:
	if player == null or Boot.map_open or Settings.menu_open():
		return
	if world and world.get("hud") and world.hud.has_method("paused") and world.hud.paused():
		return
	if _emote_open():
		return
	if player.overlay_locked and not bag.open:
		return  # Another menu, such as a market stall, has the keys.
	if _keys_elsewhere():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_TAB, KEY_I] or event.is_action_pressed("inventory_toggle"):
			_toggle_pack()
			get_viewport().set_input_as_handled()
			return
		if bag.open and (event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("ui_cancel")):
			_close_pack()
			get_viewport().set_input_as_handled()
			return
		if bag.open:
			return
		if is_instance_valid(player.get("ride_vehicle")):
			return  # A passenger's numbers are the seats.
		for i in Bag.SLOTS:
			if event.is_action_pressed("hotbar_%d" % (i + 1)) or event.physical_keycode == KEY_1 + i:
				bag.select(i)
				_refresh(true)
				get_viewport().set_input_as_handled()
				return
	if bag.open:
		return
	if event.is_action_pressed("weapon_next"):
		bag.cycle(1)
		_refresh(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_prev"):
		bag.cycle(-1)
		_refresh(true)
		get_viewport().set_input_as_handled()


## Whoever types in the chat or lies bleeding changes nothing. The recon drone has the wheel for its zoom, a driver the numbers for the seats, and an open
## dashboard the wheel for its list. The backpack stays shut for as long.
func _keys_elsewhere() -> bool:
	if bag.open:
		return false
	if player.dying or player.chat_controls_locked:
		return true
	var gear: Node = world.get_node_or_null(^"AerialGear") if world else null
	if gear and gear.piloting():
		return true
	var ride: Variant = player.get("ride_vehicle")
	if not is_instance_valid(ride):
		return world != null and world.has_method("_riding") and world._riding()
	var dash: Variant = ride.get("hud")
	return is_instance_valid(dash) and dash.get("is_open") == true


func _toggle_pack() -> void:
	if bag.open:
		_close_pack()
	else:
		_open_pack()


func _open_pack() -> void:
	if player and player.get("in_match") == true:
		return  # Nothing changes hands in the middle of a match.
	bag.open = true
	bag.sync()
	_pack_root.visible = true
	var bases: Variant = world.get("player_bases") if world else null
	_core_btn.visible = is_instance_valid(bases)
	if _core_btn.visible:
		_core_btn.text = bases.place_words()
	_picked = -1
	add_to_group(POINTER)
	if player:
		player.overlay_locked = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh(true)


func _close_pack() -> void:
	bag.close()
	_pack_root.visible = false
	_tip.visible = false
	_picked = -1
	if is_in_group(POINTER):
		remove_from_group(POINTER)
	if player:
		player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = Boot.gameplay_mouse_mode()
	_refresh(true)


func _on_hotbar_input(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		bag.select(slot)
		_refresh(true)


func _on_pack_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.double_click:
				bag.equip(index)
				_picked = -1
			elif _picked < 0:
				_picked = index if not bag.tile(index).is_empty() else -1
			elif _picked == index:
				_picked = -1
			else:
				bag.swap(_picked, index)
				_picked = -1
			_refresh(true)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			bag.drop(index)
			_picked = -1
			_refresh(true)
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _picked >= 0 and _picked != index:
			bag.swap(_picked, index)
			_picked = -1
			_refresh(true)


func _on_pack_hover(index: int) -> void:
	_hover_pack = index
	var item := bag.tile(index)
	if item.is_empty():
		_tip.visible = false
		return
	var tip := bag.tooltip(item)
	_tip_title.text = String(tip["title"])
	_tip_line.text = String(tip["line"])
	_tip_value.text = String(tip["value"])
	_tip.visible = bag.open


func _on_pack_leave(index: int) -> void:
	if _hover_pack == index:
		_hover_pack = -1
		_tip.visible = false


func _on_card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		bag.select(index)
		_refresh(true)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _picked >= 0:
			bag.drop(_picked)
			_picked = -1
			_refresh(true)


func _place_core() -> void:
	_close_pack()
	world.player_bases.start_placing()


func _drop_picked() -> void:
	if _picked >= 0:
		bag.drop(_picked)
		_picked = -1
		_refresh(true)


func _emote_open() -> bool:
	if world == null:
		return false
	var emotes: Variant = world.get("emotes")
	if emotes == null:
		emotes = world.get("player_emotes")
	return emotes != null and bool(emotes.get("wheel_open"))


func _short_hotbar(row: Dictionary) -> String:
	var label := String(row.get("label", "—"))
	if label == "—" or label == "":
		return "—"
	var cut := label.find("  ×")
	if cut >= 0:
		label = label.substr(0, cut)
	if label.length() > 11:
		var words := label.split(" ")
		if words.size() > 1:
			return words[words.size() - 1]
	return label


func _chip_part(part: String) -> String:
	if part == "" or part == "—":
		return "—"
	return part.replace("_", " ").to_upper()


func _hide_old_hud() -> void:
	if world == null:
		return
	for group_name in ["_hud_left", "_hud_right"]:
		var group: Variant = world.get(group_name)
		if group is CanvasItem:
			group.visible = false
	for child in world.find_children("*", "Control", true, false):
		var script: Script = child.get_script()
		if script and String(script.resource_path).ends_with("stamina_bar.gd"):
			child.visible = false
			child.set_process(false)


func _count_nodes() -> int:
	return get_tree().get_node_count() if is_inside_tree() else 0
