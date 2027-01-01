extends CanvasLayer
## The trunk on the screen: what the player carries on the left, what is in the trunk on the
## right, and the tank and the engine above them. It only shows and asks; vehicle_logistics.gd
## does the moving. Mouse, keyboard and controller all work the same buttons.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Gauges := preload("res://scripts/vehicles/vehicle_hud.gd")  # For the colours of its bars.

const INK := UiKit.INK
const AMBER := UiKit.AMBER
const DULL := UiKit.MUTED
const PLATE := Color(UiKit.PLATE, 0.92)
const WIDE := 820.0
const TALL := 470.0

var keeper: Node
var vehicle: Node3D

var _panel: PanelContainer
var _title: Label
var _fuel: ProgressBar
var _engine: ProgressBar
var _fuel_words: Label
var _engine_words: Label
var _pour: Button
var _mend: Button
var _mine: VBoxContainer
var _theirs: VBoxContainer
var _mine_head: Label
var _theirs_head: Label
var _note: Label
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func _init() -> void:
	name = "TrunkUi"
	layer = 12
	visible = false


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -WIDE * 0.5
	_panel.offset_right = WIDE * 0.5
	_panel.offset_top = -TALL * 0.5
	_panel.offset_bottom = TALL * 0.5
	_panel.pivot_offset = Vector2(WIDE, TALL) * 0.5
	_panel.add_theme_stylebox_override("panel", UiKit.plate())
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_title = _label(column, 24, AMBER)
	var care := HBoxContainer.new()
	care.add_theme_constant_override("separation", 14)
	column.add_child(care)
	_fuel_words = _label(care, 15, INK)
	_fuel = _bar(care)
	_pour = _button(care, "", _on_pour, "pour")
	_engine_words = _label(care, 15, INK)
	_engine = _bar(care)
	_mend = _button(care, "", _on_mend, "mend")
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 22)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(halves)
	var left := _half(halves)
	_mine_head = left[0]
	_mine = left[1]
	var right := _half(halves)
	_theirs_head = right[0]
	_theirs = right[1]
	var foot := HBoxContainer.new()
	column.add_child(foot)
	_note = _label(foot, 14, DULL)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(foot, "Close", func() -> void: keeper.close_trunk(), "close")


func is_open() -> bool:
	return visible


func open(craft: Node3D) -> void:
	vehicle = craft
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	keeper._player.overlay_locked = true
	_panel.scale = Vector2.ONE * Prefs.hud_scale()
	say(Controller.either("E or Esc closes it", "B closes it"))
	refresh()


func close() -> void:
	visible = false
	vehicle = null
	keeper._player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func say(words: String) -> void:
	_note.text = words


func _on_pour() -> void:
	_use("fuel_can")


func _on_mend() -> void:
	_use("repair_kit")


## The one in the trunk goes first, so what is on the player's back stays there.
func _use(item: String) -> void:
	keeper.use_on(vehicle, item, vehicle.trunk if vehicle.trunk.count(item) > 0 else keeper.pack)


func show_gauges() -> void:
	if not is_instance_valid(vehicle):
		return
	_fuel.value = vehicle.fuel
	_engine.value = vehicle.health
	_fuel_words.text = "FUEL  %d%%" % ceili(vehicle.fuel) if vehicle.fuel > 0.0 else "FUEL  EMPTY"
	_engine_words.text = "ENGINE  %d%%" % roundi(vehicle.health)
	(_fuel.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Gauges.fuel_tone(vehicle.fuel)
	(_engine.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Gauges.health_tone(vehicle.health)
	var cans: int = vehicle.trunk.count("fuel_can") + keeper.pack.count("fuel_can")
	var kits: int = vehicle.trunk.count("repair_kit") + keeper.pack.count("repair_kit")
	_pour.text = "Refuel  (%d)" % cans
	_mend.text = "Repair  (%d)" % kits
	_pour.disabled = cans < 1 or vehicle.is_fuel_full()
	_mend.disabled = kits < 1 or vehicle.health >= Condition.FULL


## Writes both lists out again.
func refresh() -> void:
	if not visible or not is_instance_valid(vehicle):
		return
	var held := _focused()
	var trunk: Trunk = vehicle.trunk
	var pack: Trunk = keeper.pack
	_title.text = "%s   ·   %s" % [vehicle.class_title(), "CARGO BAY" if vehicle.is_in_group("aircraft") else "TRUNK"]
	_mine_head.text = "ON YOU   ·   FIELD PACK  %d/%d   ·   WEAPONS AND PLATES  %s" % [pack.used(), pack.capacity, keeper._player.carry.words()]
	_theirs_head.text = "STORED  %d/%d" % [trunk.used(), trunk.capacity]
	for list: VBoxContainer in [_mine, _theirs]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	_list_hands(trunk)
	for i in pack.slots.size():
		_row(_mine, pack.slots[i], "mine%d" % i, [["Use", keeper.use_item.bind(pack, i)] if _usable(pack.slots[i]) else [], ["Stow", keeper.stow.bind(trunk, i)]])
	for i in trunk.slots.size():
		_row(_theirs, trunk.slots[i], "theirs%d" % i, [["Use", keeper.use_item.bind(trunk, i)] if _usable(trunk.slots[i]) else [], ["Carry" if Trunk.size_of(trunk.slots[i]) > 1 else "Take", keeper.withdraw.bind(trunk, i)]])
	if trunk.used() < trunk.capacity:
		_label(_theirs, 14, DULL).text = "%d free" % (trunk.capacity - trunk.used())
	show_gauges()
	_focus(held)


## The gun, its spare rounds and the armor, which are not in the pack.
func _list_hands(trunk: Trunk) -> void:
	var player: Node = keeper._player
	var kind: String = player.weapon
	if kind != "" and not Weapons.is_melee(kind):
		var tier: int = player.loot_rarity_of(kind)
		_row(_mine, {"id": "weapon", "n": 1, "weapon": kind, "rarity": tier}, "gun", [["Stow", keeper.stow_weapon.bind(trunk)]])
		var spare: int = player._ammo[kind]["reserve"] if player._ammo.has(kind) else 0
		if spare > 0:
			_row(_mine, {"id": "ammo", "n": spare, "weapon": kind}, "ammo", [["Stow", keeper.stow_ammo.bind(trunk)]])
	for other: String in player.owned_weapons:
		if other != kind and not Weapons.is_melee(other):
			_row(_mine, {"id": "weapon", "n": 1, "weapon": other, "rarity": player.loot_rarity_of(other)}, "gun" + other, [["Stow", keeper.stow_weapon.bind(trunk, other)]])
	if player.armor >= keeper.PLATE:
		_row(_mine, {"id": "armor", "n": int(player.armor / keeper.PLATE)}, "plate", [["Stow", keeper.stow_armor.bind(trunk)]])


func _usable(slot: Dictionary) -> bool:
	match slot["id"]:
		"weapon", "ammo":
			return false
	return Trunk.size_of(slot) == 1


func _row(into: VBoxContainer, slot: Dictionary, spot: String, acts: Array) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	into.add_child(line)
	var words := _label(line, 16, Rarity.word_of(int(slot["rarity"])) if slot["id"] == "weapon" else INK)
	words.text = Trunk.label_of(slot)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.clip_text = true
	for act: Array in acts:
		if not act.is_empty():
			# After this frame, because it writes the list that the button is in.
			_button(line, act[0], func() -> void: (act[1] as Callable).call_deferred(), spot + act[0])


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
		if first == null or first in [_pour, _mend]:
			first = button
	if first:
		first.grab_focus()


func _half(into: Control) -> Array:
	var half := VBoxContainer.new()
	half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	half.add_theme_constant_override("separation", 6)
	into.add_child(half)
	var head := _label(half, 14, AMBER)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	half.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return [head, list]


func _bar(into: Control) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(110, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for part: Array in [["background", Color(1, 1, 1, 0.16)], ["fill", INK]]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = part[1]
		skin.set_corner_radius_all(4)
		bar.add_theme_stylebox_override(part[0], skin)
	into.add_child(bar)
	return bar


func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


func _button(into: Control, words: String, does: Callable, spot: String) -> Button:
	var button := Button.new()
	button.text = words
	button.set_meta("spot", spot)
	button.pressed.connect(does)
	into.add_child(button)
	return button
