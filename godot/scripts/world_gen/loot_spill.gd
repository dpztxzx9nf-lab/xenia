extends RefCounted
## Whatever is opened throws out what it held, onto the ground, and it belongs to whoever picks it
## up. Every crate, container, wreck, till and cache of the open world comes through here. Nothing
## that was opened puts anything into a player's pockets by itself.
##
## A find is [what, how many, which, how rare]; the last two can be left out. `what` is one of the
## keys of KINDS, "swap" for so much worth of whatever people trade in (`which` is then what kind of place it is from, see trade/goods.gd), an item for the field pack, "rounds", "40mm", "propane", "blueprint" or something to throw.

const GunFind := preload("res://scripts/world_gen/gun_find.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Goods := preload("res://scripts/trade/goods.gd")

const KINDS := {
	"gun": Pickup.Kind.WEAPON, "ammo": Pickup.Kind.AMMO, "rounds": Pickup.Kind.AMMO, "40mm": Pickup.Kind.AMMO, "propane": Pickup.Kind.AMMO, "armor": Pickup.Kind.ARMOR, "medkit": Pickup.Kind.MEDKIT,
	"hardware": Pickup.Kind.HARDWARE, "scrap": Pickup.Kind.SCRAP, "bandage": Pickup.Kind.BANDAGE, "food": Pickup.Kind.FOOD, "skin": Pickup.Kind.SKIN,
	"antibiotics": Pickup.Kind.ANTIBIOTICS,
	"coffee": Pickup.Kind.GOODS, "smokes": Pickup.Kind.GOODS, "whiskey": Pickup.Kind.GOODS, "batteries": Pickup.Kind.GOODS, "soap": Pickup.Kind.GOODS,
}
const PER_BUNDLE := 12  # Pieces of hardware. More than this comes out in several heaps,
const PER_HEAP := 24  # and the same for scrap.
const MOST_PARTS := 4
const NEAR := 1.15  # Metres from where it came out.
const STEP := 0.38
const APART := 0.42
const THICK := 0.24  # Half of the room that one thing needs for itself.
const WIDE := deg_to_rad(82.0)  # To either side of the way to the player.
const FALLS := 6.0
const SMALL_CHANGE := 6  # Hardware, for a blueprint that everybody knows by now.


## What is counted in heaps, and one of everything that is not counted.
static func split(rows: Array) -> Array[Array]:
	var made: Array[Array] = []
	var money := {"hardware": 0, "scrap": 0}
	var plain: Array = []
	for row: Array in rows:
		if row[0] == "swap":
			plain.append_array(Goods.draw(row[1], row[2] if row.size() > 2 else ""))
		else:
			plain.append(row)
	for row: Array in plain:
		var what: String = row[0]
		if money.has(what):
			money[what] += int(row[1])
		elif what in ["gun", "ammo", "medkit", "skin", "blueprint"]:
			for i in int(row[1]):
				made.append(GunFind.dress([what, 1] + row.slice(2)))
		elif int(row[1]) > 0:
			made.append(row)
	for what: String in money:
		var all: int = money[what]
		var parts := clampi(ceili(float(all) / (PER_BUNDLE if what == "hardware" else PER_HEAP)), 1, MOST_PARTS) if all > 0 else 0
		for i in parts:
			made.append([what, all * (i + 1) / parts - all * i / parts])
	return made


## Where the one with this number lands, from where it came out: a fan to both sides of `way`.
static func fan(i: int, count: int, way: Vector3, near := NEAR) -> Vector3:
	var part := 0.5 if count < 2 else float(i) / (count - 1)
	var turn := lerpf(-WIDE, WIDE, part)
	# Not right at their feet, where they would never see it.
	turn += 0.22 * (1.0 if turn >= 0.0 else -1.0) * (1.0 - absf(turn) / WIDE)
	return way.rotated(Vector3.UP, turn) * (near + STEP * [0.0, 1.6, 0.8, 2.2][i % 4])


## Throw all of it out at a place in the scene, towards the player. On water at a height it floats.
static func burst(world: Node, from: Vector3, rows: Array, why := "Loot", water := -INF, near := NEAR) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var loot: Variant = world.get("loot") if world else null
	if not is_instance_valid(loot):
		return out
	var things := split(rows)
	var way: Vector3 = (world.player.global_position - from).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.15 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var taken: Array[Vector3] = []
	for old: Pickup in loot._all_pickups():
		if old.global_position.distance_squared_to(from) < 25.0:
			taken.append(loot.to_global(old._to))
	for i in things.size():
		var at := landing(loot, from, way, i, things.size(), taken, water, near)
		taken.append(at)
		var made := put(world, things[i], from, at, why)
		if made:
			out.append(made)
	return out


## On a floor that the player can get to from where it came out, and clear of the others.
static func landing(loot: Node3D, from: Vector3, way: Vector3, i: int, count: int, taken: Array[Vector3], water := -INF, near := NEAR) -> Vector3:
	var best := Vector3.INF
	var room := -INF
	var eye: Vector3 = loot._player.global_position + Vector3.UP * 1.4
	for attempt in 14:
		var to := fan(i, count, way, near if attempt < 7 else 0.5).rotated(Vector3.UP, [0.0, 0.3, -0.3, 0.6, -0.6, 0.95, -0.95][attempt % 7])
		var ground := _ground(loot, from, from + to, water)
		if not ground.is_finite():
			continue
		var gap := APART
		for other in taken:
			gap = minf(gap, Vector2(other.x - ground.x, other.z - ground.z).length())
		# Behind what it came out of, nobody could reach for it.
		if eye.distance_to(from) < 5.0 and not loot._clear(eye, ground + Vector3.UP * 0.2, [] as Array[RID]):
			gap -= 10.0
		if not _stands_free(loot, ground):
			gap -= 5.0
		# On top of what it came out of it would hang in the air once that is gone. Rather close together.
		if ground.y > from.y:
			gap -= 1.0
		if gap > room:
			room = gap
			best = ground
		if gap >= APART:
			break
	if best.is_finite():
		return best
	# Boxed in on every side: at the feet of whoever opened it.
	var feet: Vector3 = loot._player.global_position
	return feet if feet.distance_to(from) < 5.0 else from


## Where something that is said to lie at `at` can lie: there, or as far that way as it could fly.
static func settle(loot: Node3D, from: Vector3, at: Vector3, water := -INF) -> Vector3:
	var tight := Vector3.INF
	for part: float in [1.0, 0.8, 0.6, 0.4]:
		var ground := _ground(loot, from, from.lerp(at, part), water)
		if not ground.is_finite():
			continue
		if _stands_free(loot, ground):
			return ground
		if not tight.is_finite():
			tight = ground
	return tight


## With nothing solid at its sides: what flies along a wall could end up halfway in it.
static func _stands_free(loot: Node3D, ground: Vector3) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = THICK
	ask.shape = ball
	ask.transform.origin = ground + Vector3.UP * (THICK + 0.12)
	ask.collision_mask = 1
	return loot.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


static func _ground(loot: Node3D, from: Vector3, to: Vector3, water: float) -> Vector3:
	var over := Vector3(to.x, from.y + 0.3, to.z)
	# A little further, so that it does not end up halfway in a wall.
	var past := over + (to - from).slide(Vector3.UP).limit_length(0.3)
	if not loot._clear(from + Vector3.UP * 0.3, past, [] as Array[RID]):
		return Vector3.INF
	var under: Dictionary = loot._floor_under(loot.to_local(over), 0.0, FALLS)
	var floor_at: float = under["position"].y if not under.is_empty() else -INF
	return Vector3(to.x, maxf(floor_at, water), to.z) if maxf(floor_at, water) > -INF else Vector3.INF


## One thing, from one place in the scene to another, which is on the floor. Null if it is nothing.
static func put(world: Node, row: Array, from: Vector3, at: Vector3, why := "Loot") -> Node3D:
	var what: String = row[0]
	var count: int = row[1]
	var which := String(row[2]) if row.size() > 2 else ""
	var loot: Node3D = world.loot
	if what == "blueprint":
		var mods := world.get_node_or_null(^"WeaponMods")
		var id := which if mods and Registry.SPECS.has(which) and not _is_out(mods, which) else _unknown(mods)
		if id != "":
			return mods._drop(id, from, at + Vector3.UP * 0.3)
		what = "hardware"
		count = SMALL_CHANGE
	if KINDS.has(what):
		var pickup := Pickup.new()
		pickup.count = 0 if what in ["gun", "ammo", "medkit"] else count
		pickup.which = Pickup.OWN_KIND[what][0] if Pickup.OWN_KIND.has(what) else which if what in ["food", "rounds"] else what if Goods.is_swap(what) else ""
		pickup.why = why
		pickup.passing = true
		loot.add_child(pickup)
		pickup.setup(KINDS[what], which if what == "gun" else "", loot.to_local(from), loot.to_local(at) + Vector3.UP * Pickup.HOVER, Pickup.HOVER, randf() * TAU, int(row[3]) if row.size() > 3 else -1, row[4] if row.size() > 4 else [])
		loot.loose.append(pickup)
		return pickup
	if Trunk.ITEMS.has(what):
		var logistics: Variant = world.get("logistics")
		return logistics.supplies.toss(what, count, from, at) if is_instance_valid(logistics) else null
	if Gadgets.is_one(what) and is_instance_valid(world.get("throwables")):
		return world.throwables.drop(what, from, at)
	push_warning("Nothing is called %s" % what)
	return null


static func _is_out(mods: Node, id: String) -> bool:
	return mods.knows(id) or mods.pickups.any(func(lying: Variant) -> bool: return is_instance_valid(lying) and lying.id == id)


static func _unknown(mods: Node) -> String:
	var left := Registry.ORDER.filter(func(id: String) -> bool: return not _is_out(mods, id)) if mods else []
	return left.pick_random() if not left.is_empty() else ""
