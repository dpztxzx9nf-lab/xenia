extends RefCounted
## For the tests: what lies on the ground after something was opened.

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const KINDS := {"gun": Pickup.Kind.WEAPON, "ammo": Pickup.Kind.AMMO, "armor": Pickup.Kind.ARMOR, "medkit": Pickup.Kind.MEDKIT,
	"hardware": Pickup.Kind.HARDWARE, "scrap": Pickup.Kind.SCRAP, "bandage": Pickup.Kind.BANDAGE, "food": Pickup.Kind.FOOD, "skin": Pickup.Kind.SKIN}


static func all(world: Node, what: String) -> Array:
	if what == "swap":
		return world.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion() and one.kind in [Pickup.Kind.HARDWARE, Pickup.Kind.GOODS])
	return world.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.kind == KINDS[what] and not one.is_queued_for_deletion())


## How many there are. "swap" is everything people trade in, by what it is worth.
static func amount(world: Node, what: String) -> int:
	if what == "swap":
		var sum := 0
		for one: Variant in world.loot.loose:
			if is_instance_valid(one) and not one.is_queued_for_deletion():
				sum += worth_of(one)
		return sum
	return all(world, what).reduce(func(sum: int, one: Node) -> int: return sum + maxi(one.count, 1), 0)


static func worth_of(one: Node) -> int:
	match one.kind:
		Pickup.Kind.HARDWARE:
			return one.count * Goods.HARDWARE
		Pickup.Kind.GOODS:
			return maxi(one.count, 1) * Goods.worth(one.which)
		Pickup.Kind.ANTIBIOTICS:
			return maxi(one.count, 1) * Goods.worth("antibiotics")
		Pickup.Kind.BANDAGE:
			return maxi(one.count, 1) * Goods.worth("bandage")
	return 0


## Nothing of it hangs in the air, except for guns, which do, and nothing lies out of reach.
static func badly_placed(world: Node) -> Array:
	var bad: Array = []
	for one: Node3D in world.loot.loose.filter(func(it: Variant) -> bool: return is_instance_valid(it)):
		if one.kind == Pickup.Kind.WEAPON or one.age < Pickup.READY_AFTER + 0.5:
			continue
		var ray := PhysicsRayQueryParameters3D.create(one.global_position + Vector3.UP * 0.1, one.global_position + Vector3.DOWN * 3.0, 1)
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or one.global_position.y - hit["position"].y > 0.45:
			bad.append([one.label(), one.global_position, hit.get("position")])
	return bad


## As if somebody had left something in it.
static func fill(world: Node, thing: Variant, part := 1.0) -> void:
	world.stock.rules._put(world.stock.key_of(thing), part)
	world.stock._held.clear()
	world.stock.settle(thing)


static func clear(world: Node) -> void:
	for one: Variant in world.loot.loose:
		if is_instance_valid(one):
			one.queue_free()
	world.loot.loose.clear()
