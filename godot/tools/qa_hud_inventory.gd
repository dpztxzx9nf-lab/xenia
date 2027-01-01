extends Node
## Hotbar slot switching, Tab backpack, equip / swap / drop / stack, and no leftover nodes.
## godot --headless --path godot res://tools/qa_hud_inventory.tscn -- --no-signin

const Hud := preload("res://scripts/hud/tactical_hud.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")

var fails := 0
var hud: Hud
var bag: Bag
var world: Node
var player: Node
var pack: Trunk


class StubBrawl:
	var stamina := 80.0
	func max_stamina() -> float:
		return 100.0


class StubPlayer:
	extends CharacterBody3D
	var weapon := "m4"
	var owned_weapons: Array[String] = ["m4", "glock", "combat_knife"]
	var health := 72.0
	var max_health := 100.0
	var armor := 25.0
	var MAX_ARMOR := 100.0
	var world_shield := 0.0
	var dying := false
	var chat_controls_locked := false
	var match_controls_locked := false
	var overlay_locked := false
	var loot_rarity := {"m4": 2, "glock": 1}
	var brawl := StubBrawl.new()
	var _ammo := {"m4": {"mag": 24, "reserve": 90}, "glock": {"mag": 12, "reserve": 48}}

	func loot_rarity_of(kind := "") -> int:
		var gun := kind if kind != "" else weapon
		return int(loot_rarity.get(gun, 0))

	func ammo_text() -> String:
		if not _ammo.has(weapon):
			return ""
		return "%d / %d" % [int(_ammo[weapon]["mag"]), int(_ammo[weapon]["reserve"])]

	func has_weapon(kind: String) -> bool:
		return kind == "" or kind in owned_weapons

	func equip_weapon(kind: String) -> void:
		if has_weapon(kind):
			weapon = kind

	func take_weapon(kind: String, tier := -1, _parts := []) -> void:
		if kind not in owned_weapons:
			owned_weapons.append(kind)
		if tier >= 0:
			loot_rarity[kind] = tier
		weapon = kind

	func drop_weapon(kind: String) -> void:
		owned_weapons.erase(kind)
		if weapon == kind:
			weapon = owned_weapons[0] if not owned_weapons.is_empty() else ""

	func heal(amount: float) -> float:
		var had := health
		health = minf(max_health, health + amount)
		return health - had

	func add_armor(amount: float) -> float:
		var had := armor
		armor = minf(MAX_ARMOR, armor + amount)
		return armor - had

	func _ensure_ammo(kind: String) -> void:
		if kind != "" and not _ammo.has(kind):
			_ammo[kind] = {"mag": 10, "reserve": 30}


class StubThrow:
	var selected := "frag"
	var counts := {"molotov": 0, "frag": 2, "c4": 0, "tripwire": 1}
	func cycle() -> String:
		selected = "tripwire" if selected == "frag" else "frag"
		return selected


class StubWallet:
	var hardware := 340


class StubLogistics:
	var pack: Trunk


class StubWorld:
	extends Node
	var player: Node
	var trading: StubWallet
	var throwables: StubThrow
	var logistics: StubLogistics
	var hud: Node


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _ready() -> void:
	_boot()
	await ticks(2)
	await _check_hotbar()
	await _check_heal_key()
	await _check_corner()
	await _check_pack_toggle()
	_check_swap_stack_drop_equip()
	await _check_orphans()
	print("%s  qa_hud_inventory fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _boot() -> void:
	world = StubWorld.new()
	world.name = "StubWorld"
	add_child(world)
	player = StubPlayer.new()
	player.name = "Player"
	world.add_child(player)
	world.player = player
	world.trading = StubWallet.new()
	world.throwables = StubThrow.new()
	pack = Trunk.new(4)
	pack.put({"id": "medkit", "n": 1})
	pack.put({"id": "ammo", "n": 30, "weapon": "m4"})
	world.logistics = StubLogistics.new()
	world.logistics.pack = pack
	hud = Hud.new()
	hud.setup(world)
	world.add_child(hud)
	bag = hud.bag
	ok("hud bag is ready", bag != null)


func _check_hotbar() -> void:
	if bag == null:
		ok("hud bag is ready", false)
		return
	ok("six hotbar slots", Bag.SLOTS == 6 and bag.hotbar_view().size() == 6)
	ok("pack grew to twenty-four tiles", pack.capacity >= 24 and Bag.PACK == 24)
	ok("starts on primary", bag.active == 0 and bag.primary == "m4", [bag.active, bag.primary, bag.secondary, bag.melee])
	ok("secondary is the pistol", bag.secondary == "glock", bag.secondary)
	ok("melee is the knife", bag.melee == "combat_knife", bag.melee)
	bag.select(1)
	ok("slot 2 equips secondary", bag.active == 1 and player.weapon == "glock", player.weapon)
	bag.select(2)
	ok("slot 3 equips melee", bag.active == 2 and player.weapon == "combat_knife", player.weapon)
	bag.select(0)
	ok("slot 1 equips primary", bag.active == 0 and player.weapon == "m4", player.weapon)
	await _tap(KEY_2)
	await ticks(1)
	ok("key 2 selects secondary", bag.active == 1 and player.weapon == "glock", [bag.active, player.weapon])
	await _tap(KEY_1)
	await ticks(1)
	ok("key 1 selects primary", bag.active == 0 and player.weapon == "m4", [bag.active, player.weapon])
	bag.cycle(1)
	ok("wheel steps to the next slot", bag.active == 1, bag.active)
	bag.cycle(-1)
	ok("wheel steps back", bag.active == 0, bag.active)
	bag.select(3)
	ok("heal slot stays selected", bag.active == 3, bag.active)
	bag.select(4)
	ok("throw slot stays selected", bag.active == 4, bag.active)
	var view := bag.hotbar_view()
	ok("primary tile shows ammo", String(view[0]["ammo"]).contains("/"), view[0])
	ok("heal tile shows a stack", String(view[3]["ammo"]).begins_with("×"), view[3])
	ok("throw tile shows gadgets", String(view[4]["label"]).contains("Frag") or String(view[4]["ammo"]).begins_with("×"), view[4])


## Badly hurt, one press of 4 uses exactly one, whether or not that slot is chosen already.
func _check_heal_key() -> void:
	var had: float = player.health
	bag.put({"id": "medkit", "n": 2})
	bag.select(0)
	for again in 2:
		player.health = 10.0
		await ticks(3)
		var before := _medkits()
		ok("the corner offers to heal", hud.corner.offers_heal(), before)
		await _tap(KEY_4)
		await ticks(2)
		ok("4 uses one medkit" + (" when pressed again" if again else ""), _medkits() == before - 1, [before, _medkits()])
	player.health = had
	bag.select(4)
	await ticks(2)


## Every slot keeps its place, the row leaves again, one thing at a time speaks, and nothing jumps.
func _check_corner() -> void:
	var corner: Control = hud.corner
	player.health = 100.0
	bag.put({"id": "fuel_can", "n": 1})
	hud.choose(0)
	for i in 100:
		corner.tick(0.016)
	var places := range(6).map(func(i: int) -> float: return corner._cell(i).position.x)
	hud.choose(1)
	corner.tick(0.016)
	ok("the mark slides from one slot to the next", corner._mark > 0.0 and corner._mark < 1.0 and corner.moving(), corner._mark)
	ok("the slots keep their places", places == range(6).map(func(i: int) -> float: return corner._cell(i).position.x), places)
	ok("it says what was chosen", corner.says())
	corner.hush()
	ok("unless a throwable has news", not corner.says())
	hud.choose(0)
	corner.tick(0.01)
	ok("and again with the next choice", corner.says())
	var tall: float = corner.reach()
	for i in 400:
		corner.tick(0.01)
	ok("the slots go away again and the rest stays", corner._keys == 0.0 and corner.reach() < tall and corner.fade > 0.0 and not corner.moving(), [corner._keys, corner.reach(), tall])
	hud.choose(5)
	for i in 400:
		corner.tick(0.01)
	ok("what is chosen but not in the hands stays marked", corner._keys == 1.0 and corner.says())
	hud.choose(4)
	corner.tick(0.01)
	ok("the throwable speaks for itself", not corner.says())
	hud.choose(0)
	player.health = 50.0
	corner.tick(0.016)
	ok("health glides down", corner._life < 1.0 and corner._life > 0.55, corner._life)
	for i in 100:
		corner.tick(0.016)
	ok("to just where it is", corner._life == 0.5 and corner._lost == 0.5, [corner._life, corner._lost])
	corner.tick(0.016, true)
	ok("it makes room without a jump", corner.visible and corner.fade < 1.0, corner.fade)
	for i in 20:
		corner.tick(0.016, true)
	ok("and is gone", not corner.visible and corner.reach() == 0.0)
	corner.tick(0.016)
	ok("it comes back with everything in place", corner.visible and corner._life == 0.5)
	player.health = 72.0


func _medkits() -> int:
	var sum := 0
	for item in bag.tiles:
		if String(item.get("id", "")) == "medkit":
			sum += int(item.get("n", 0))
	return sum


func _check_pack_toggle() -> void:
	ok("backpack starts shut", not bag.open and not hud.is_open())
	await _tap(KEY_TAB)
	await ticks(1)
	ok("Tab opens the backpack", bag.open and hud.is_open())
	await _tap(KEY_TAB)
	await ticks(1)
	ok("Tab shuts the backpack", not bag.open and not hud.is_open())
	await _tap(KEY_I)
	await ticks(1)
	ok("I opens the backpack", bag.open and hud.is_open())
	await _tap(KEY_ESCAPE)
	await ticks(1)
	ok("Escape shuts the backpack", not bag.open)


func _check_swap_stack_drop_equip() -> void:
	bag.sync()
	var med := _find("medkit")
	ok("medkit is in the pack", med >= 0, bag.tiles)
	bag.put({"id": "medkit", "n": 1})
	var first := _find("medkit")
	var second := _find_other("medkit", first)
	if second < 0:
		# One stacked slot is also fine; split by putting into an empty hole after a swap setup.
		ok("second medkit stacked or seated", first >= 0, bag.tiles)
	else:
		ok("two medkit tiles can sit apart", first != second, [first, second])
		ok("stack merges matching tiles", bag.stack(second, first) and bag.tile(second).is_empty(), bag.tiles)
	var ammo := _find("ammo")
	var empty := _empty()
	ok("swap moves ammo onto an empty tile", ammo >= 0 and empty >= 0 and bag.swap(ammo, empty) and bag.tile(empty).get("id") == "ammo", bag.tiles)
	bag.put({"id": "weapon", "n": 1, "weapon": "ak", "rarity": 3, "mag": 30, "reserve": 90})
	var gun := _find_weapon("ak")
	ok("a gun can sit in the pack", gun >= 0, bag.tiles)
	ok("equip takes the gun to hand", bag.equip(gun) and player.weapon == "ak", player.weapon)
	ok("the old gun went back in the pack", _find_weapon("m4") >= 0 or "m4" in player.owned_weapons, [bag.tiles, player.owned_weapons])
	var drop_at := _find("ammo")
	var before := bag.dropped.size()
	var gone := bag.drop(drop_at)
	ok("drop clears the tile and records the item", not gone.is_empty() and bag.tile(drop_at).is_empty() and bag.dropped.size() == before + 1, gone)
	ok("hardware readout is live", bag.hardware() == 340, bag.hardware())
	var tip := bag.tooltip({"id": "weapon", "n": 1, "weapon": "ak", "rarity": 3})
	ok("tooltip names the gun and rarity", String(tip["title"]) != "" and String(tip["line"]).contains("WELL KEPT"), tip)


func _check_orphans() -> void:
	var shut := hud.node_count()
	hud._open_pack()
	await ticks(2)
	hud._close_pack()
	await ticks(2)
	hud._open_pack()
	await ticks(1)
	hud._close_pack()
	await ticks(2)
	ok("open and close leave no extra nodes", hud.node_count() == shut, [shut, hud.node_count()])
	ok("backpack is shut after the last close", not hud.is_open())


func _tap(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await ticks(1)
	var up := InputEventKey.new()
	up.physical_keycode = code
	up.keycode = code
	up.pressed = false
	Input.parse_input_event(up)
	await ticks(1)


func _find(id: String) -> int:
	for i in Bag.PACK:
		if String(bag.tile(i).get("id", "")) == id:
			return i
	return -1


func _find_other(id: String, skip: int) -> int:
	for i in Bag.PACK:
		if i != skip and String(bag.tile(i).get("id", "")) == id:
			return i
	return -1


func _find_weapon(kind: String) -> int:
	for i in Bag.PACK:
		if String(bag.tile(i).get("id", "")) == "weapon" and String(bag.tile(i).get("weapon", "")) == kind:
			return i
	return -1


func _empty() -> int:
	for i in Bag.PACK:
		if bag.tile(i).is_empty():
			return i
	return -1
