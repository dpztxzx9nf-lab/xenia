extends Node3D
## Modular perimeter fortifications for every clan base: build slots, an operable gate, barbed
## wire, sandbag firing slits and a climbable watchtower. Siege blows wear the walls down to a
## hole, and Scrap puts them back.
##
## clan_bases.gd owns this and passes on the key. Unbuilt slots leave the old yard as it was.

const Aim := preload("res://scripts/aim_use.gd")
const Slots := preload("res://scripts/world_gen/base_fortifications/fort_slots.gd")
const Wall := preload("res://scripts/world_gen/base_fortifications/fort_wall.gd")
const Gate := preload("res://scripts/world_gen/base_fortifications/fort_gate.gd")
const Wire := preload("res://scripts/world_gen/base_fortifications/fort_wire.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Tower := preload("res://scripts/world_gen/base_fortifications/fort_watchtower.gd")
const Bags := preload("res://scripts/world_gen/base_fortifications/fort_sandbags.gd")
const Save := preload("res://scripts/world_gen/base_fortifications/base_fortifications_save.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const YARD_REACH := 100.0  # Metres from the gate. No part of a yard is further off.
const WALL_COST: Array[int] = [18, 36, 54]
const WALL_STEEL: Array[int] = [0, 0, 2]
const WIRE_COST := 10
const REPAIR_COST := 6
const SAVE_EVERY := 8.0

var clan: Node3D
var prompt: LootHud
## When set, used instead of Account so a check can sign a name in.
var owner_name := ""
## One for each base: {walls, wires, gate, tower, bags}
var yards: Array[Dictionary] = []

var _player: CharacterBody3D
var _zone: Node3D
var _landmarks: Node3D
var _save_wait := SAVE_EVERY
var _repair_at := 0  # When the next stroke of a held repair may fall.
var _bodies: Array[Node3D] = []


func setup(bases: Node3D, zone: Node3D, player: CharacterBody3D, landmarks: Node3D) -> void:
	name = "BaseFortifications"
	clan = bases
	_zone = zone
	_player = player
	_landmarks = landmarks


func _ready() -> void:
	prompt = LootHud.new()
	prompt.name = "FortPrompt"
	add_child(prompt)
	for i in clan.bases.size():
		yards.append(_raise(i))
	restore()
	for body in find_children("*", "StaticBody3D", true, false):
		_bodies.append(body)


func _exit_tree() -> void:
	save()


func ui_open() -> bool:
	return false


func offered() -> String:
	return prompt.offered() if prompt else ""


func tick(free: bool, key: String, pressed: bool) -> void:
	if not free or _player == null:
		prompt.offer("", "")
		return
	var hit := _nearest()
	if hit.is_empty():
		prompt.offer("", "")
		return
	var i: int = hit["base"]
	if not clan.claimed(i):
		prompt.offer(key, "Fortifications locked. Claim the base at the terminal")
		return
	if not clan.is_mine(i):
		prompt.offer(key, "Held by [%s]" % clan.bases[i]["tag"])
		return
	prompt.offer(key, String(hit["words"]))
	var holding := Input.is_action_pressed("interact")
	if pressed or (holding and hit["kind"] == &"repair" and Time.get_ticks_msec() >= _repair_at):
		_use(hit)
		if hit["kind"] == &"repair":
			_repair_at = Time.get_ticks_msec() + 350
		prompt.offer("", "")


func present(delta: float) -> void:
	_chew_wire(delta)
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = SAVE_EVERY
		save()
	for yard in yards:
		(yard["tower"] as Tower).report()


func shift_world(_by: Vector3) -> void:
	for body in _bodies:
		if is_instance_valid(body):
			body.force_update_transform()


func wall_of(i: int, id: StringName) -> Wall:
	return yards[i]["walls"][id]


func gate_of(i: int) -> Gate:
	return yards[i]["gate"]


func wire_of(i: int, id: StringName) -> Wire:
	return yards[i]["wires"][id]


func tower_of(i: int) -> Tower:
	return yards[i]["tower"]


func build_wall(i: int, id: StringName) -> bool:
	if not _may(i):
		return false
	var wall := wall_of(i, id)
	if wall.tier >= 3:
		return false
	var next := wall.tier + 1
	if not _pay(WALL_COST[next - 1], WALL_STEEL[next - 1]):
		clan.hud.announce("NEED SCRAP", "That wall tier costs %d Scrap." % WALL_COST[next - 1], "off")
		return false
	wall.raise_to(next)
	_changed()
	return true


func place_wire(i: int, id: StringName) -> bool:
	if not _may(i):
		return false
	var strip := wire_of(i, id)
	if strip.laid:
		return false
	if not _pay(WIRE_COST, 0):
		clan.hud.announce("NEED SCRAP", "Barbed wire costs %d Scrap." % WIRE_COST, "off")
		return false
	strip.set_laid(true)
	_changed()
	return true


func repair_wall(i: int, id: StringName) -> bool:
	if not _may(i):
		return false
	var wall := wall_of(i, id)
	if not wall.built() or wall.hp >= wall.max_hp:
		return false
	if not _pay(REPAIR_COST, 0):
		clan.hud.announce("NEED SCRAP", "A repair costs %d Scrap." % REPAIR_COST, "off")
		return false
	wall.repair()
	_changed()
	return true


func repair_gate(i: int) -> bool:
	if not _may(i):
		return false
	var gate := gate_of(i)
	if gate.hp >= gate.max_hp:
		return false
	if not _pay(REPAIR_COST, 0):
		return false
	gate.repair()
	_changed()
	return true


func reset() -> void:
	for i in yards.size():
		_blank(i)
	Save.forget(Save.owner_key(owner_name))


func save() -> bool:
	var kept := {}
	for i in yards.size():
		kept[String(clan.bases[i]["id"])] = _pack(i)
	return Save.write(Save.owner_key(owner_name), kept)


func restore() -> void:
	var kept := Save.read(Save.owner_key(owner_name))
	for i in yards.size():
		_blank(i)
		var row: Variant = kept.get(String(clan.bases[i]["id"]))
		if row is Dictionary:
			_unpack(i, row)


func _raise(i: int) -> Dictionary:
	var base: Dictionary = clan.bases[i]
	var yard := Node3D.new()
	yard.name = "FortYard"
	yard.transform = Transform3D.IDENTITY
	(base["root"] as Node3D).get_node(^"Yard").add_child(yard)
	var walls := {}
	for row in Slots.WALLS:
		var wall := Wall.new()
		wall.setup(row["id"], row["long"])
		wall.position = row["at"]
		wall.rotation.y = deg_to_rad(row["yaw"])
		yard.add_child(wall)
		walls[row["id"]] = wall
	var wires := {}
	for row in Slots.WIRES:
		var strip := Wire.new()
		strip.setup(row["id"], row["long"])
		strip.position = row["at"]
		strip.rotation.y = deg_to_rad(row["yaw"])
		yard.add_child(strip)
		wires[row["id"]] = strip
	var gate := Gate.new()
	gate.setup()
	gate.position = Slots.GATE
	yard.add_child(gate)
	var tower := Tower.new()
	tower.setup()
	tower.position = Slots.TOWER
	yard.add_child(tower)
	if _landmarks and _landmarks.has_method("add_ladder"):
		var foot := Transform3D(Basis.IDENTITY, Slots.TOWER + Vector3(0, 0, 1.55))
		var world_foot: Transform3D = (base["frame"] as Transform3D) * foot
		# Ladder looks along +z of its own space; stand it on the yard's +z of the tower.
		world_foot.basis = (base["frame"] as Transform3D).basis
		_landmarks.add_ladder(StringName("fort_watch_%d" % i), world_foot, Slots.TOWER_TALL, Vector3(0, Slots.TOWER_TALL, -1.15))
	else:
		tower.plant_ladder(yard, Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.55)))
	var bags: Array[Node3D] = []
	for k in Slots.BAGS.size():
		var pile := Bags.new()
		pile.setup()
		pile.position = Slots.BAGS[k]
		pile.rotation.y = deg_to_rad(Slots.BAG_YAW[k])
		yard.add_child(pile)
		bags.append(pile)
	return {"yard": yard, "walls": walls, "wires": wires, "gate": gate, "tower": tower, "bags": bags}


func _nearest() -> Dictionary:
	var look := Aim.new(_player)
	for i in yards.size():
		var yard: Dictionary = yards[i]
		var gate: Gate = yard["gate"]
		if gate.global_position.distance_squared_to(_player.global_position) > YARD_REACH * YARD_REACH:
			continue
		var swing := {"base": i, "kind": &"gate", "id": &"gate", "words": _gate_words(gate), "node": gate}
		var mend := {"base": i, "kind": &"repair_gate", "id": &"gate", "words": "Repair Gate  %d Scrap" % REPAIR_COST, "node": gate}
		if gate.open:
			# One that was beaten open does not shut before it is mended.
			if gate.hp <= 0.0:
				swing = mend
			# From the middle of the way through, both leaves are a long arm's reach off.
			look.thing(swing, gate._left, 3.2)
			look.thing(swing, gate._right, 3.2)
		else:
			look.thing(swing, gate)
			if gate.hp < gate.max_hp:
				# Its lower half, where the blows went. The upper half still opens it.
				look.area(mend, gate.global_transform, AABB(Vector3(Slots.GATE_WIDE * -0.5, 0.0, -0.1), Vector3(Slots.GATE_WIDE, 0.95, 0.2)), Aim.REACH, gate)
			look.area({"base": i, "kind": &"unlock" if gate.locked else &"lock", "id": &"gate", "words": "Unlock Gate" if gate.locked else "Lock Gate", "node": gate}, gate.global_transform, AABB(Vector3(Slots.GATE_WIDE * 0.5, 0.5, -0.3), Vector3(0.7, 1.3, 0.6)), Aim.REACH, gate)
		var tower: Tower = yard["tower"]
		look.area({"base": i, "kind": &"flood", "id": &"tower", "words": "Floodlight: Off" if tower.lit else "Floodlight: On", "node": tower}, tower.global_transform, Tower.SWITCH_BOX, Aim.REACH, tower)
		for id: StringName in yard["walls"]:
			var wall: Wall = yard["walls"][id]
			if not wall.built():
				look.area({"base": i, "kind": &"build", "id": id, "words": "Build Timber Palings  %d Scrap" % WALL_COST[0], "node": wall}, wall.global_transform, AABB(Vector3(wall.long * -0.5, 0.0, -0.3), Vector3(wall.long, 1.0, 0.6)), Aim.REACH, wall)
			elif wall.hp < wall.max_hp:
				look.thing({"base": i, "kind": &"repair", "id": id, "words": "Repair Wall  %d Scrap" % REPAIR_COST, "node": wall}, wall)
			elif wall.tier < 3:
				var title := "Corrugated Steel" if wall.tier == 1 else "Concrete / Rebar"
				look.thing({"base": i, "kind": &"build", "id": id, "words": "Upgrade to %s  %d Scrap" % [title, WALL_COST[wall.tier]], "node": wall}, wall)
			else:
				look.thing({"base": i, "kind": &"wall", "id": id, "words": "Concrete Wall", "node": wall}, wall)
		for id: StringName in yard["wires"]:
			var strip: Wire = yard["wires"][id]
			if not strip.laid:
				look.area({"base": i, "kind": &"wire", "id": id, "words": "Place Barbed Wire  %d Scrap" % WIRE_COST, "node": strip}, strip.global_transform, AABB(Vector3(strip.long * -0.5, -0.1, -0.35), Vector3(strip.long, 0.6, 0.7)), Aim.REACH, strip)
	var found: Variant = look.take()
	return found if found != null else {}


func _gate_words(gate: Gate) -> String:
	if gate.locked:
		return "Unlock Gate"
	if gate.open:
		return "Close Gate"
	return "Open Gate"


func _use(hit: Dictionary) -> void:
	var i: int = hit["base"]
	match hit["kind"]:
		&"gate":
			var gate: Gate = yards[i]["gate"]
			if gate.locked:
				gate.set_locked(false)
			elif gate.open:
				gate.set_open(false)
			else:
				gate.set_open(true)
			_changed()
		&"lock":
			(yards[i]["gate"] as Gate).set_locked(true)
			_changed()
		&"unlock":
			(yards[i]["gate"] as Gate).set_locked(false)
			_changed()
		&"flood":
			(yards[i]["tower"] as Tower).toggle()
			_changed()
		&"build":
			build_wall(i, hit["id"])
		&"repair":
			repair_wall(i, hit["id"])
		&"repair_gate":
			repair_gate(i)
		&"wire":
			place_wire(i, hit["id"])


func lock_gate(i: int) -> bool:
	if not _may(i):
		return false
	var gate := gate_of(i)
	gate.set_locked(true)
	_changed()
	return gate.locked


func unlock_gate(i: int) -> bool:
	if not _may(i):
		return false
	gate_of(i).set_locked(false)
	_changed()
	return not gate_of(i).locked


func toggle_gate(i: int) -> void:
	if not _may(i):
		return
	gate_of(i).toggle()
	_changed()


func _chew_wire(delta: float) -> void:
	var world: Node = clan.get_parent()
	var pack: Variant = world.get("_zombies") if world else null
	if pack is not Dictionary:
		return
	for yard in yards:
		for id: StringName in yard["wires"]:
			var strip: Wire = yard["wires"][id]
			if not strip.laid:
				continue
			for zombie: Variant in (pack as Dictionary).values():
				if is_instance_valid(zombie) and zombie is Node3D and strip.covers((zombie as Node3D).global_position):
					if strip.bite(zombie, delta):
						_bury(world, zombie)


## The same steps as the world's own `_land_hit`, but nobody gets the credit.
func _bury(world: Node, zombie: Node3D) -> void:
	var id: int = zombie.arena_id
	if world._zombies.get(id) != zombie:
		return
	world._zombies.erase(id)
	var pack := int(zombie.get_meta("pack", -1))
	if pack >= 0:
		world._packs[pack]["left"] -= 1
		world._note_hotspot_clear(pack)
	if not Net.peers.is_empty():
		world._deaths.append([id, 0, Zombie.Zone.BODY, zombie.death_word()])


func _may(i: int) -> bool:
	return i >= 0 and i < yards.size() and clan.is_mine(i)


func _pay(scrap: int, steel: int) -> bool:
	scrap = SkillTrees.scaled_cost(scrap)
	var purse: Node = clan.get_parent().get("trading") if clan.get_parent() else null
	if purse == null or purse.within_reach().y < scrap:
		return false
	if steel > 0:
		var pack: Variant = null
		var logistics: Variant = clan.get_parent().get("logistics")
		if is_instance_valid(logistics):
			pack = logistics.pack
		var have := int(pack.count("steel")) if pack and pack.has_method("count") else 0
		if have < steel:
			scrap += steel * 8
			steel = 0
			if purse.within_reach().y < scrap:
				return false
		else:
			for _k in steel:
				pack.spend("steel")
	return purse.spend_scrap(scrap)


func _pack(i: int) -> Dictionary:
	var walls := {}
	for id: StringName in yards[i]["walls"]:
		var wall: Wall = yards[i]["walls"][id]
		walls[String(id)] = {"tier": wall.tier, "hp": wall.hp}
	var wires := {}
	for id: StringName in yards[i]["wires"]:
		wires[String(id)] = (yards[i]["wires"][id] as Wire).laid
	var gate: Gate = yards[i]["gate"]
	var tower: Tower = yards[i]["tower"]
	return {
		"walls": walls, "wires": wires,
		"gate_open": gate.open, "gate_locked": gate.locked, "gate_hp": gate.hp,
		"flood": tower.lit,
	}


func _unpack(i: int, row: Dictionary) -> void:
	var walls: Variant = row.get("walls", {})
	if walls is Dictionary:
		for id: StringName in yards[i]["walls"]:
			var got: Variant = walls.get(String(id), {})
			if got is Dictionary:
				var wall: Wall = yards[i]["walls"][id]
				var tier := clampi(int(got.get("tier", 0)), 0, 3)
				wall.raise_to(tier)
				if tier > 0 and (got.get("hp") is float or got.get("hp") is int):
					wall.hp = clampf(float(got["hp"]), 0.0, wall.max_hp)
					wall._paint()
	var wires: Variant = row.get("wires", {})
	if wires is Dictionary:
		for id: StringName in yards[i]["wires"]:
			(yards[i]["wires"][id] as Wire).set_laid(wires.get(String(id)) == true)
	var gate: Gate = yards[i]["gate"]
	if row.get("gate_hp") is float or row.get("gate_hp") is int:
		gate.hp = clampf(float(row["gate_hp"]), 0.0, gate.max_hp)
	gate.set_open(row.get("gate_open", true) == true, true)
	gate.set_locked(row.get("gate_locked") == true)
	(yards[i]["tower"] as Tower).set_lit(row.get("flood") == true)


func _blank(i: int) -> void:
	for id: StringName in yards[i]["walls"]:
		(yards[i]["walls"][id] as Wall).raise_to(0)
	for id: StringName in yards[i]["wires"]:
		(yards[i]["wires"][id] as Wire).set_laid(false)
	var gate: Gate = yards[i]["gate"]
	gate.hp = gate.max_hp
	gate.set_locked(false)
	gate.set_open(true, true)
	(yards[i]["tower"] as Tower).set_lit(false)


func _changed() -> void:
	_save_wait = minf(_save_wait, 0.4)
	save()
