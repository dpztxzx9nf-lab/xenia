extends RefCounted
## The Fortnite-style hotbar and the field pack behind Tab / I.
##
## Slots 1–6 are Primary, Secondary, Melee, Heal, Throwable and Kit. The pack is a fixed grid:
## click or drag swaps, matching stacks merge, a gun equips, and Drop leaves the item in the world.
## The live pack in vehicle_logistics.gd stays the save; this only grows it to PACK tiles.
## Weapons take no tile. A player carries as many as they can lift, see survival/carry.gd. Slots 1 to 3
## hold one each, and turn() brings up the next.

const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const SLOTS := 6
const PACK := 24  # The least there ever is. Pack perks add tiles up to MOST.
const MOST := 40
const ROLES: Array[String] = ["PRIMARY", "SECONDARY", "MELEE", "HEAL", "THROW", "KIT"]
const PISTOLS: Array[String] = ["glock", "m18", "staccato", "m1911", "deagle", "revolver"]
const KIT_IDS: Array[String] = ["fuel_can", "repair_kit", "barricade", "roadblock", "road_flare"]
const HEAL_IDS: Array[String] = ["medkit", "armor"]

var world: Node
var player: Node
var pack: Trunk
var throwables: Variant
var logistics: Variant

var active := 0
var open := false
var tiles: Array[Dictionary] = []
var dropped: Array[Dictionary] = []  # QA reads what left the pack when there is no world.
var primary := ""
var secondary := ""
var melee := ""

var _seen_weapon := ""


func setup(host: Node, who: Node, box: Trunk = null) -> void:
	world = host
	player = who
	pack = box
	if pack == null and host:
		var logistics_node: Variant = host.get("logistics")
		if logistics_node:
			logistics = logistics_node
			pack = logistics_node.get("pack")
	if host:
		throwables = host.get("throwables")
		if logistics == null:
			logistics = host.get("logistics")
	if pack:
		pack.capacity = maxi(pack.capacity, PACK)
	_blank()
	sync()


## How many tiles there are to put things in just now.
func room() -> int:
	return clampi(pack.capacity, PACK, MOST) if pack else PACK


func _blank() -> void:
	tiles.clear()
	for i in MOST:
		tiles.append({})


func sync() -> void:
	_read_pack()
	_read_guns()


func select(slot: int) -> bool:
	if slot < 0 or slot >= SLOTS:
		return false
	var again := active == slot
	active = slot
	_apply_slot(again)
	return true


func cycle(step: int) -> int:
	if step == 0:
		return active
	active = posmod(active + step, SLOTS)
	_apply_slot(false)
	return active


func toggle() -> bool:
	open = not open
	if open:
		sync()
	return open


func close() -> void:
	open = false


func tile(index: int) -> Dictionary:
	if index < 0 or index >= MOST:
		return {}
	return tiles[index]


func swap(a: int, b: int) -> bool:
	if not _in_pack(a) or not _in_pack(b) or a == b:
		return false
	if _can_stack(tiles[a], tiles[b]):
		return stack(a, b)
	var hold := tiles[a]
	tiles[a] = tiles[b]
	tiles[b] = hold
	_write_pack()
	return true


func stack(a: int, b: int) -> bool:
	if not _in_pack(a) or not _in_pack(b) or a == b:
		return false
	if not _can_stack(tiles[a], tiles[b]):
		return false
	var room := Trunk.stack_of(tiles[b]) - int(tiles[b]["n"])
	if room <= 0:
		return swap_force(a, b)
	var move := mini(room, int(tiles[a]["n"]))
	tiles[b]["n"] = int(tiles[b]["n"]) + move
	tiles[a]["n"] = int(tiles[a]["n"]) - move
	if int(tiles[a]["n"]) <= 0:
		tiles[a] = {}
	_write_pack()
	return true


func swap_force(a: int, b: int) -> bool:
	if not _in_pack(a) or not _in_pack(b) or a == b:
		return false
	var hold := tiles[a]
	tiles[a] = tiles[b]
	tiles[b] = hold
	_write_pack()
	return true


func drop(index: int) -> Dictionary:
	if not _in_pack(index) or tiles[index].is_empty():
		return {}
	var item := tiles[index].duplicate(true)
	if item["id"] in ["armor", "medkit"] and int(item["n"]) > 1:
		item["n"] = 1  # They lie there one by one.
		tiles[index]["n"] = int(tiles[index]["n"]) - 1
	else:
		tiles[index] = {}
	_write_pack()
	_leave_in_world(item)
	dropped.append(item)
	sync()
	return item


func equip(index: int) -> bool:
	if not _in_pack(index) or tiles[index].is_empty():
		return false
	var item := tiles[index]
	match String(item.get("id", "")):
		"weapon":
			return _equip_gun(index)
		"medkit", "armor":
			active = 3
			return _use_heal(index)
		"ammo":
			return _take_ammo(index)
		_:
			if String(item.get("id", "")) in KIT_IDS:
				active = 5
			return true
	return false


## Does with one of these what the world does with it: a barricade is placed, an ingot melted down.
func use(index: int) -> bool:
	if pack == null or logistics == null or not logistics.has_method("use_item"):
		return false
	var live := _live_index(index)
	var done: bool = live >= 0 and logistics.use_item(pack, live)
	sync()
	return done


func put(item: Dictionary) -> int:
	var clean := Trunk.checked(item) if item.get("id", "") != "" else {}
	if clean.is_empty() and item.get("id", "") != "":
		clean = item.duplicate(true)
	if clean.is_empty():
		return 0
	var left := int(clean.get("n", 1))
	var stack_n := Trunk.stack_of(clean) if Trunk.ITEMS.has(String(clean.get("id", ""))) else 1
	for i in room():
		if left <= 0:
			break
		if _alike(tiles[i], clean):
			var room := stack_n - int(tiles[i]["n"])
			var add := mini(room, left)
			if add > 0:
				tiles[i]["n"] = int(tiles[i]["n"]) + add
				left -= add
	for i in room():
		if left <= 0:
			break
		if tiles[i].is_empty():
			var fresh := clean.duplicate(true)
			fresh["n"] = mini(left, stack_n)
			tiles[i] = fresh
			left -= int(fresh["n"])
	_write_pack()
	sync()
	return int(clean.get("n", 1)) - left


func hotbar_view() -> Array[Dictionary]:
	sync()
	var rows: Array[Dictionary] = []
	rows.append(_gun_tile(primary, "PRIMARY"))
	rows.append(_gun_tile(secondary, "SECONDARY"))
	rows.append(_gun_tile(melee if melee != "" else "", "MELEE"))
	rows.append(_heal_tile())
	rows.append(_throw_tile())
	rows.append(_kit_tile())
	return rows


func short_name(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	match String(item.get("id", "")):
		"weapon":
			return String(Weapons.spec(String(item.get("weapon", ""))).get("label", item.get("weapon", "")))
		"ammo":
			var own: Array = Pickup.OWN_KIND.get(Weapons.spec(String(item.get("weapon", ""))).get("caliber", ""), [])
			if own:
				return own[2]
			return "%s Ammo" % Weapons.spec(String(item.get("weapon", ""))).get("label", "")
		_:
			if Trunk.ITEMS.has(String(item.get("id", ""))):
				var named := String(Trunk.ITEMS[item["id"]]["label"])
				return "Steel" if named == "Refined Steel" else named
			return String(item.get("label", item.get("id", "")))
	return ""


func tooltip(item: Dictionary) -> Dictionary:
	if item.is_empty():
		return {"title": "", "line": "", "value": ""}
	var title := Trunk.label_of(item) if Trunk.ITEMS.has(String(item.get("id", ""))) else String(item.get("label", item.get("id", "")))
	var line := ""
	var value := ""
	match String(item.get("id", "")):
		"weapon":
			var gun := String(item.get("weapon", ""))
			var spec: Dictionary = Weapons.spec(gun)
			title = String(spec.get("label", gun))
			line = "%s   DMG %s   MAG %d" % [
				Rarity.tier_name(int(item.get("rarity", 0))),
				Weapons.damage_words(float(spec["damage"])) if spec.has("damage") else "",
				int(spec.get("mag", 0)),
			]
			value = Rarity.tier_name(int(item.get("rarity", 0)))
		"ammo":
			line = "Spare %s for %s" % ["bottles" if item.get("weapon") == "flamethrower" else "rounds", ("the M79 and the MGL-6" if Weapons.spec(String(item.get("weapon", ""))).get("caliber", "") == "40mm" else String(Weapons.spec(String(item.get("weapon", ""))).get("label", "")))]
			value = "×%d" % int(item.get("n", 0))
		"medkit":
			line = "Restores health"
			value = "×%d" % int(item.get("n", 1))
		"armor":
			line = "Adds an armor plate"
			value = "×%d" % int(item.get("n", 1))
		_:
			line = "Field pack"
			value = "×%d" % int(item.get("n", 1))
	return {"title": title, "line": line, "value": value}


func hardware() -> int:
	if world == null:
		return 0
	var wallet: Variant = world.get("trading")
	return int(wallet.hardware) if wallet else 0


func rarity_of(kind: String) -> int:
	if player and player.has_method("loot_rarity_of"):
		return int(player.loot_rarity_of(kind))
	return 0


func ammo_of(kind: String) -> String:
	if kind == "" or player == null:
		return ""
	if Weapons.is_melee(kind):
		return ""
	if String(player.get("weapon")) == kind and player.has_method("ammo_text"):
		# Only the numbers fit in a slot. The HUD says it is reloading where the slot's role stands.
		return String(player.ammo_text()).trim_prefix("RELOAD").trim_prefix("FUEL").strip_edges()
	var bags: Variant = player.get("_ammo")
	if bags is Dictionary and bags.has(kind):
		var bag: Dictionary = bags[kind]
		return "%d / %d" % [int(bag.get("mag", 0)), player.spare_rounds(kind) if player.has_method("spare_rounds") else int(bag.get("reserve", 0))]
	return ""


## The carried guns that take this part.
func guns_for(part: String) -> Array:
	return player.owned_weapons.filter(func(kind: String) -> bool: return GunParts.fits(kind, part)) if player else []


## What is on the carried gun of this kind, or on one with these parts.
func mods_of(kind: String, parts: Variant = null) -> Array[Dictionary]:
	var chips: Array[Dictionary] = []
	if kind == "" or Weapons.is_melee(kind) or not WeaponBuild.supports(kind):
		return chips
	var build: Dictionary = WeaponBuild.build_with(kind, parts) if parts is Array else WeaponBuild.current(kind)
	for pair: Array in [["optic", "OPTIC"], ["muzzle", "MUZZLE"], ["magazine", "MAG"], ["underbarrel", "GRIP"], ["side", "LIGHT"], ["stock", "STOCK"]]:
		var id := String(pair[0])
		if id not in WeaponBuild.slots(kind) and id != "side":
			continue
		var part := String(build.get(id, ""))
		chips.append({"slot": String(pair[1]), "part": part if part != "" else "—"})
	return chips


func _apply_slot(again: bool) -> void:
	var hold: Node3D = player.get("throw_hold") if player else null
	if hold and hold.is_held():
		hold.drop()  # An arm drawn back to throw comes down again, whichever slot it is for.
		if active == 4:
			return
	match active:
		0:
			_equip_kind(primary)
		1:
			_equip_kind(secondary)
		2:
			_equip_kind(melee)
		3:
			if again:
				_use_heal(_find_id(HEAL_IDS))
		4:
			if again and throwables and throwables.has_method("cycle"):
				throwables.cycle()
			elif throwables and throwables.get("selected"):
				pass
		5:
			if again:
				var kit := _find_id(KIT_IDS)
				if kit >= 0 and logistics and logistics.has_method("use_item") and pack:
					var live := _live_index(kit)
					if live >= 0:
						logistics.use_item(pack, live)
						sync()


func _equip_kind(kind: String) -> void:
	if player == null:
		return
	if kind == "":
		if player.has_method("equip_weapon"):
			player.equip_weapon("")
		return
	if player.has_method("has_weapon") and not player.has_weapon(kind):
		return
	if player.has_method("equip_weapon"):
		player.equip_weapon(kind)
	elif player.get("weapon") != null:
		player.weapon = kind


func _equip_gun(index: int) -> bool:
	var item := tiles[index]
	var kind := String(item.get("weapon", ""))
	if kind == "" or player == null:
		return false
	if player.has_method("unload_special") and player.loaded_round(kind) != "":
		player.unload_special(kind)  # Into this pack, which may move what is in it.
		index = tiles.find(item)
	# One of the same kind that is carried stays as it is. The parts of this one go into the pack,
	# but only after the pack has been written back.
	var spare: Array = GunParts.in_row(kind, item) if kind in player.owned_weapons else []
	if player.has_method("take_weapon"):
		player.take_weapon(kind, int(item.get("rarity", 0)), GunParts.in_row(kind, item) if spare.is_empty() else [])
	else:
		_equip_kind(kind)
	tiles[index] = {}
	_write_pack()
	GunParts.stripped(kind, spare)
	sync()
	active = _slot_of(kind)
	return true


func _use_heal(index: int) -> bool:
	if index < 0:
		return false
	if logistics and logistics.has_method("use_item") and pack:
		var live := _live_index(index)
		if live >= 0 and logistics.use_item(pack, live):
			sync()
			return true
	var item := tiles[index]
	if player == null:
		return false
	if String(item.get("id", "")) == "medkit" and player.has_method("heal"):
		if player.heal(35.0) <= 0.0:
			return false
	elif String(item.get("id", "")) == "armor" and player.has_method("add_armor"):
		if player.add_armor(50.0) <= 0.0:
			return false
	else:
		return false
	item["n"] = int(item["n"]) - 1
	if int(item["n"]) <= 0:
		tiles[index] = {}
	_write_pack()
	sync()
	return true


func _take_ammo(index: int) -> bool:
	var item := tiles[index]
	var kind := String(item.get("weapon", ""))
	if player == null or kind == "":
		return false
	var caliber := String(Weapons.spec(kind).get("caliber", ""))
	if caliber != "" and player.has_method("gun_for"):
		kind = player.gun_for(caliber)
		if kind == "":
			return false  # Nothing carried fires them yet, so they stay in the pack.
	if player.has_method("_ensure_ammo"):
		player._ensure_ammo(kind)
		var bags: Variant = player.get("_ammo")
		if bags is Dictionary and bags.has(kind):
			bags[kind]["reserve"] = int(bags[kind].get("reserve", 0)) + int(item.get("n", 0))
	elif player.has_method("add_ammo"):
		player.add_ammo()
	tiles[index] = {}
	_write_pack()
	sync()
	return true


func _read_pack() -> void:
	if pack == null:
		return
	# Keep holes the player made. Fill from the live pack only when the live pack grew from loot.
	var live: Array = pack.slots
	var mine := _compact()
	if _same_rows(mine, live):
		return
	_blank()
	for i in mini(MOST, live.size()):
		tiles[i] = live[i].duplicate(true)


func _write_pack() -> void:
	if pack == null:
		return
	pack.slots.clear()
	for tile_row in tiles:
		if tile_row.is_empty():
			continue
		pack.slots.append(tile_row.duplicate(true))


func _compact() -> Array:
	var rows: Array = []
	for tile_row in tiles:
		if not tile_row.is_empty():
			rows.append(tile_row)
	return rows


func _same_rows(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if str(a[i]) != str(b[i]):
			return false
	return true


func _read_guns() -> void:
	if player == null:
		return
	var guns := _carried()
	if primary not in guns or primary == secondary:
		primary = ""
	if secondary not in guns:
		secondary = ""
	if melee not in guns:
		melee = ""
	var held := String(player.get("weapon"))
	if held in guns:
		if _slot_of(held) == 2:
			melee = held
		elif held != primary and held != secondary:
			if held in PISTOLS:
				secondary = held
			else:
				primary = held
		if held != _seen_weapon and (active < 3 or _slot_of(held) == 2):
			active = _slot_of(held)
	_seen_weapon = held
	for kind in guns:
		if Weapons.is_melee(kind):
			if melee == "":
				melee = kind
		elif kind in PISTOLS:
			if secondary == "":
				secondary = kind
		elif primary == "" and kind != secondary:
			primary = kind
	for kind in guns:
		if secondary == "" and kind != primary and not Weapons.is_melee(kind):
			secondary = kind


func _carried() -> Array[String]:
	var owned: Variant = player.get("owned_weapons") if player else null
	var guns: Array[String] = []
	guns.assign(Weapons.ORDER if owned == null or owned.is_empty() else owned)
	guns.erase("")
	return guns


## The number key that brings this one to hand, from 0.
func _slot_of(kind: String) -> int:
	if Weapons.is_melee(kind):
		return 2
	if kind == primary or kind == secondary:
		return 0 if kind == primary else 1
	return 1 if kind in PISTOLS else 0


## Every weapon on the player: long guns, then sidearms, then what one swings.
func all_guns() -> Array[String]:
	var guns := _carried()
	var rank := func(kind: String) -> int:
		return Weapons.ORDER.find(kind) + (200 if Weapons.is_melee(kind) else 100 if kind in PISTOLS else 0)
	guns.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	return guns


## Those that no number key holds just now.
func spares() -> Array[String]:
	return all_guns().filter(func(kind: String) -> bool: return kind not in [primary, secondary, melee])


## Puts the next weapon of its kind in one of the first three slots, and in the hands.
func turn(slot: int) -> void:
	var guns := all_guns().filter(func(kind: String) -> bool:
		match slot:
			0: return not Weapons.is_melee(kind) and kind not in PISTOLS and kind != secondary
			1: return kind in PISTOLS or kind == secondary
		return Weapons.is_melee(kind))
	if not guns.is_empty():
		assign(slot, guns[(guns.find([primary, secondary, melee][slot]) + 1) % guns.size()])


## This weapon in that slot from now on. What was there is still carried.
func assign(slot: int, kind: String) -> bool:
	if kind not in _carried() or (slot == 2) != Weapons.is_melee(kind) or slot == 0 and kind in PISTOLS:
		return false
	match slot:
		0:
			if kind == secondary:
				secondary = primary
			primary = kind
		1:
			if kind == primary:
				primary = secondary if secondary not in PISTOLS else ""
			secondary = kind
		2:
			melee = kind
	active = slot
	_equip_kind(kind)
	_seen_weapon = String(player.get("weapon"))
	return true


func take_up(kind: String) -> bool:
	return assign(_slot_of(kind), kind)


## The sidearm that everybody starts with stays. It would be back with the next start anyway.
func can_drop_gun(kind: String) -> bool:
	return kind != "" and kind != DevMode.STARTER and kind in _carried() and player.get("in_match") != true and not DevMode.enabled()


## Puts a carried weapon down, with the rounds that are in it.
func drop_gun(kind: String) -> bool:
	if not can_drop_gun(kind):
		return false
	if player.has_method("unload_special"):
		player.unload_special(kind)
	var bag: Dictionary = player.get("_ammo").get(kind, {})
	var item := {"id": "weapon", "n": 1, "weapon": kind, "rarity": rarity_of(kind), "mag": int(bag.get("mag", 0)), "dirt": Carry.dirt_on(player, kind), "parts": GunParts.on(kind).duplicate(),
		"reserve": player.spare_with(kind) if player.has_method("spare_with") else int(bag.get("reserve", 0))}
	if String(player.get("weapon")) == kind:
		turn(_slot_of(kind))  # The next of its kind comes to hand, if there is one.
	player.drop_weapon(kind)
	_leave_in_world(item)
	dropped.append(item)
	sync()
	return true


func _gun_tile(kind: String, role: String) -> Dictionary:
	if kind == "":
		return {"role": role, "id": "", "label": "—", "ammo": "", "rarity": 0, "kind": ""}
	var spec: Dictionary = Weapons.spec(kind)
	return {
		"role": role,
		"id": "weapon",
		"kind": kind,
		"label": String(spec.get("label", kind)),
		"ammo": ammo_of(kind),
		"rarity": rarity_of(kind),
	}


func _heal_tile() -> Dictionary:
	var index := _find_id(HEAL_IDS)
	if index < 0:
		return {"role": "HEAL", "id": "", "label": "—", "ammo": "", "rarity": 0}
	var item := tiles[index]
	return {"role": "HEAL", "id": item["id"], "label": Trunk.label_of(item), "ammo": "×%d" % int(item["n"]), "rarity": 1}


func _throw_tile() -> Dictionary:
	if throwables == null:
		return {"role": "THROW", "id": "", "label": "—", "ammo": "", "rarity": 0}
	var id := String(throwables.get("selected"))
	var counts: Variant = throwables.get("counts")
	var n := int(counts.get(id, 0)) if counts is Dictionary else 0
	if n <= 0:
		return {"role": "THROW", "id": "", "label": "—", "ammo": "", "rarity": 0}
	return {"role": "THROW", "id": id, "label": Gadgets.label_of(id), "ammo": "×%d" % n, "rarity": 2}


func _kit_tile() -> Dictionary:
	var index := _find_id(KIT_IDS)
	if index < 0:
		return {"role": "KIT", "id": "", "label": "—", "ammo": "", "rarity": 0}
	var item := tiles[index]
	return {"role": "KIT", "id": item["id"], "label": Trunk.label_of(item), "ammo": "×%d" % int(item["n"]), "rarity": 1}


func _find_id(ids: Array[String]) -> int:
	for i in MOST:
		if not tiles[i].is_empty() and String(tiles[i].get("id", "")) in ids:
			return i
	return -1


func _live_index(tile_index: int) -> int:
	if pack == null or not _in_pack(tile_index) or tiles[tile_index].is_empty():
		return -1
	var want := tiles[tile_index]
	for i in pack.slots.size():
		if str(pack.slots[i]) == str(want):
			return i
	return pack.find(String(want.get("id", "")))


func _leave_in_world(item: Dictionary) -> void:
	if world == null or player == null:
		return
	var at: Vector3 = player.global_position + Vector3(0.7, 0.0, 0.7)
	var loot: Variant = world.get("loot")
	var id := String(item.get("id", ""))
	if loot and id in ["weapon", "ammo", "armor", "medkit"]:
		var pickup := Pickup.new()
		loot.add_child(pickup)
		var kind := Pickup.Kind.AMMO
		var gun := String(item.get("weapon", ""))
		match id:
			"weapon":
				kind = Pickup.Kind.WEAPON
			"armor":
				kind = Pickup.Kind.ARMOR
			"medkit":
				kind = Pickup.Kind.MEDKIT
		var local: Vector3 = loot.to_local(at)
		var hover := local + Vector3.UP * Pickup.HOVER
		pickup.setup(kind, gun, hover, hover, Pickup.HOVER, 0.0, int(item.get("rarity", 0)), GunParts.in_row(gun, item) if gun != "" else [])
		if id == "weapon" and item.has("mag"):
			pickup.rounds = Vector2i(int(item["mag"]), int(item["reserve"]))
			pickup.dirt = float(item.get("dirt", 0.0))
		if loot.get("loose") is Array:
			loot.loose.append(pickup)
		return
	var supplies: Variant = logistics.get("supplies") if logistics else null
	if supplies and supplies.has_method("leave") and id in Trunk.ITEMS:
		supplies.leave(id, int(item.get("n", 1)), at).since = float(item.get("since", 0.0))


func _can_stack(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and not b.is_empty() and _alike(a, b) and String(a.get("id", "")) != "weapon"


func _alike(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return a.get("id") == b.get("id") and a.get("id") != "weapon" and a.get("weapon", "") == b.get("weapon", "")


func _in_pack(index: int) -> bool:
	return index >= 0 and (index < room() or index < MOST and not tiles[index].is_empty())
