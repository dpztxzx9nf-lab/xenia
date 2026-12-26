extends Node
## What an open vault holds for this player: three weapon crates that are rare at the least,
## each under the beam of its tier, ammunition and medicine, a strongbox of scrap, and a
## stash locker that has power for as long as the door stands open.

const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const View := preload("res://scripts/world_gen/bunker_vaults/bunker_view.gd")
const Hud := preload("res://scripts/world_gen/bunker_vaults/bunker_hud.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootBeam := preload("res://scripts/world_gen/loot_beam.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const REACH := 2.3
const FLOOR := -Sites.DEPTH
## Weights of RARE, EPIC and LEGENDARY for the crate that is left to luck.
const THIRD := [30, 45, 25]
const SCRAP := Vector2i(60, 120)
const CASH := Vector2i(50, 100)
## Where they stand in a bunker's own space, and which way they face.
const WEAPONS: Array[Vector3] = [Vector3(-2.2, FLOOR, 43.2), Vector3(0.0, FLOOR, 43.2), Vector3(2.2, FLOOR, 43.2)]
const AMMO := Vector3(-4.3, FLOOR, 38.4)
const MEDS := Vector3(4.3, FLOOR, 38.4)
const STRONGBOX := Vector3(4.3, FLOOR, 41.0)
const LOCKER := Vector3(-4.5, FLOOR, 41.0)

var dice := RandomNumberGenerator.new()
## The crates on show: {crate, bunker, tier or -1, beam}.
var crates: Array[Dictionary] = []
## The strongboxes: {node, lid, bunker, taken}.
var boxes: Array[Dictionary] = []

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _filled: Dictionary[int, int] = {}  # Bunker -> the cycle it was last filled in.
var _lockers: Dictionary[int, int] = {}  # Bunker -> its stash locker.


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "BunkerArmory"
	_host = world
	_zone = zone
	_player = player
	dice.randomize()


## Once for each time that the vault has been opened, however often that is heard of.
func fill(i: int, cycle: int) -> void:
	if _filled.get(i, -1) == cycle or _host.loot == null:
		return
	_filled[i] = cycle
	empty(i)
	var tiers: Array[int] = [Rarity.Tier.RARE, Rarity.Tier.EPIC, _lucky()]
	tiers.sort()
	# The best one in the middle.
	for k in 3:
		_stand(i, Meshes.Kind.SUPPLY, WEAPONS[k], PI, tiers[[0, 2, 1][k]])
	_stand(i, Meshes.Kind.AMMO, AMMO, PI * 0.5)
	# The shared world keeps everybody's health itself, so there it is more ammunition.
	_stand(i, Meshes.Kind.MED if _host.loot.own_health else Meshes.Kind.AMMO, MEDS, -PI * 0.5)
	_raise_strongbox(i)
	_raise_locker(i)


func _lucky() -> int:
	var roll := dice.randi() % (THIRD[0] + THIRD[1] + THIRD[2])
	if roll < THIRD[0]:
		return Rarity.Tier.RARE
	return Rarity.Tier.EPIC if roll < THIRD[0] + THIRD[1] else Rarity.Tier.LEGENDARY


func _stand(i: int, kind: Meshes.Kind, at: Vector3, yaw: float, tier := -1) -> void:
	var frame := Sites.frame_of(i)
	var spot := frame * at
	var crate := Crate.new()
	crate.setup(kind, &"", spot, frame.basis.get_euler().y + yaw)
	# The loot node lies over the zone too, and moves with the world.
	_host.loot.add_child(crate)
	crate.ground(spot, Vector3.UP)
	var beam: LootBeam = null
	if tier >= 0:
		beam = LootBeam.new()
		beam.setup(tier)
		beam.position.y = Meshes.SIZES[kind].y
		# Vaults are lower than the open sky these are made for.
		beam.scale.y = 0.42
		crate.add_child(beam)
	crates.append({"crate": crate, "bunker": i, "tier": tier, "beam": beam})


func _raise_strongbox(i: int) -> void:
	var frame := Sites.frame_of(i)
	var node := Node3D.new()
	node.name = "Strongbox"
	node.position = frame * STRONGBOX
	node.rotation.y = frame.basis.get_euler().y - PI * 0.5
	_host.loot.add_child(node)
	_box(node, Vector3(0, 0.3, 0), Vector3(0.8, 0.6, 0.5), View.paint(Color("3E4A44")))
	_box(node, Vector3(0, 0.3, 0.255), Vector3(0.3, 0.2, 0.02), View.paint(Color("E2A92A")))
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.6, -0.25)
	node.add_child(lid)
	_box(lid, Vector3(0, 0.04, 0.25), Vector3(0.84, 0.08, 0.54), View.paint(Color("56655D")))
	var pile := Node3D.new()
	pile.name = "Scrap"
	node.add_child(pile)
	for k in 7:
		var bit := _box(pile, Vector3(-0.27 + k * 0.09, 0.62, 0.06 * sin(k * 2.3)), Vector3(0.1, 0.05, 0.16), View.paint(Color("C98B3C") if k % 2 == 0 else Color("A9B0B5")))
		bit.rotation = Vector3(0.2 * sin(k * 1.7), k * 0.9, 0.2)
	pile.visible = false
	var body := StaticBody3D.new()
	body.name = "steel_strongbox"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(0.84, 0.68, 0.54)
	shape.shape = block
	shape.position.y = 0.34
	body.add_child(shape)
	node.add_child(body)
	boxes.append({"node": node, "lid": lid, "pile": pile, "bunker": i, "taken": false})


func _box(into: Node3D, at: Vector3, size: Vector3, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.material_override = coat
	piece.position = at
	into.add_child(piece)
	return piece


# One more way into the player's own stash. It stays where it is once the vault has shut.
func _raise_locker(i: int) -> void:
	var stash: Node = _host.get("stash")
	if stash == null or _lockers.has(i):
		return
	var frame := Sites.frame_of(i)
	var at := frame * LOCKER
	var row: Dictionary = stash._raise(stash.lockers.size(), [Sites.SITES[i]["at"][0], 0.0, 0.0, rad_to_deg(frame.basis.get_euler().y) + 90.0])
	row["node"].position = at
	row["spot"] = at
	# Its power is the bunker's, not that of the generator up in the yard.
	row["pad"] = &"bunker_vault"
	_lockers[i] = stash.lockers.size()
	stash.lockers.append(row)


## The vault has shut: whatever was left in it is gone.
func empty(i: int) -> void:
	for row in crates.filter(func(row: Dictionary) -> bool: return row["bunker"] == i):
		row["crate"].queue_free()
		crates.erase(row)
	for row in boxes.filter(func(row: Dictionary) -> bool: return row["bunker"] == i):
		row["node"].queue_free()
		boxes.erase(row)
	if _host.loot == null:
		return
	for pickup: Variant in _host.loot.loose.duplicate():
		if is_instance_valid(pickup) and Sites.inside(pickup.position) == i:
			_host.loot.loose.erase(pickup)
			pickup.leave()


func count(i: int) -> int:
	return crates.reduce(func(sum: int, row: Dictionary) -> int: return sum + int(row["bunker"] == i), 0)


# What a player does

## True if there is something here for the key.
func tick(i: int, key: String, pressed: bool, hud: Hud) -> bool:
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var best := {}
	var best_gap := REACH
	for row: Dictionary in crates + boxes:
		var node: Node3D = row.get("crate", row.get("node"))
		if row["bunker"] != i or row.get("taken", false) or row.has("crate") and row["crate"].is_open:
			continue
		var gap := node.position.distance_to(spot)
		if gap < best_gap:
			best_gap = gap
			best = row
	if best.is_empty():
		return false
	if best.has("node"):
		hud.offer(key, "Empty the strongbox")
		if pressed:
			take_scrap(best)
	else:
		var tier: int = best["tier"]
		if tier >= 0:
			hud.offer(key, "Open the vault crate", Rarity.color_of(tier), "%s weapon" % Rarity.tier_name(tier))
		else:
			hud.offer(key, "Open " + best["crate"].title())
		if pressed:
			open(best)
	if pressed:
		hud.offer("", "")
	return true


func open(row: Dictionary) -> void:
	var crate: Crate = row["crate"]
	if crate.is_open:
		return
	crate.open(9999.0)
	if _player and _player.has_method("act"):
		_player.act("loot")
	if row["beam"]:
		row["beam"].queue_free()
		row["beam"] = null
	var loot: Node = _host.loot
	loot._play("open", crate.mouth())
	loot._shine(crate)
	var ammo := [Pickup.Kind.AMMO, ""]
	var armor := [Pickup.Kind.ARMOR, ""] if loot.own_health else ammo
	var found: Array = [ammo, ammo]
	if row["tier"] >= 0:
		found = [[Pickup.Kind.WEAPON, _gun(row["tier"]), row["tier"]], armor]
	elif crate.kind == Meshes.Kind.MED:
		found = [[Pickup.Kind.MEDKIT, ""], armor]
	for k in found.size():
		loot._pop(crate, found[k], k, found.size())
	# From here on they lie about like any others.
	loot.loose.append_array(crate.pickups)
	crate.pickups.clear()
	Career.note_loot("crate")
	if _host.trading:
		_host.trading.note_loot()


func _gun(tier: int) -> String:
	var choices: Array = _host.loot.GUNS.filter(func(gun: String) -> bool: return gun != _player.weapon and (tier < Rarity.Tier.EPIC or gun in Pickup.RARE or gun in Pickup.HEAVY))
	return choices[dice.randi() % choices.size()]


func take_scrap(row: Dictionary) -> void:
	if row["taken"]:
		return
	row["taken"] = true
	row["pile"].visible = true
	var swing: Tween = row["node"].create_tween()
	swing.tween_property(row["lid"], "rotation:x", -1.7, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	swing.tween_interval(0.5)
	swing.tween_callback(row["pile"].hide)
	_host.loot._play("open", row["node"].position)
	if _host.trading:
		_host.trading.earn(dice.randi_range(SCRAP.x, SCRAP.y), "Vault")
		var cash := Weekly.scaled_int(dice.randi_range(CASH.x, CASH.y), Weekly.cash_scale("bunker"))
		_host.trading.add_cash(cash, "Vault")
