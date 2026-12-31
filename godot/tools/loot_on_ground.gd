extends RefCounted
## For the tests: what lies on the ground after something was opened.

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const KINDS := {"gun": Pickup.Kind.WEAPON, "ammo": Pickup.Kind.AMMO, "armor": Pickup.Kind.ARMOR, "medkit": Pickup.Kind.MEDKIT,
	"cash": Pickup.Kind.CASH, "scrap": Pickup.Kind.SCRAP, "bandage": Pickup.Kind.BANDAGE, "food": Pickup.Kind.FOOD, "skin": Pickup.Kind.SKIN}


static func all(world: Node, what: String) -> Array:
	return world.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.kind == KINDS[what] and not one.is_queued_for_deletion())


## Dollars or scrap, or how many there are of anything else.
static func amount(world: Node, what: String) -> int:
	return all(world, what).reduce(func(sum: int, one: Node) -> int: return sum + maxi(one.count, 1), 0)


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
