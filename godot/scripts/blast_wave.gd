extends RefCounted
## The shove of an explosion on what is only there to be seen: dead zombies and broken pieces.
## Each player's own game works this out for itself. Damage is settled by whoever set it off.

const LIFT := 0.55  # How much of the shove goes up, on top of straight out.
const RISES := 9  # Bodies already at rest that one blast may throw again, the nearest first.
const COVER := 0.3  # What gets round a wall.
const LATE := 1500  # Milliseconds in which a death still belongs to a blast. Servers take a moment.

static var _last_at := Vector3.INF
static var _last_reach := 0.0
static var _last_ms := -100000


## Call it before the damage is dealt: whoever this kills is thrown by its own death.
static func push(from: Node3D, at: Vector3, radius: float) -> void:
	if not at.is_finite() or radius <= 0.0 or not from.is_inside_tree():
		return
	_last_at = at
	_last_reach = radius
	_last_ms = Time.get_ticks_msec()
	from.get_tree().call_group(&"debris_pools", &"shove", at, radius)
	var space := from.get_world_3d().direct_space_state
	var near: Array[Array] = []
	for corpse: Node3D in from.get_tree().get_nodes_in_group(&"fallen_zombies"):
		if corpse.sinking():
			continue
		var gap: float = corpse.lies_at().distance_to(at)
		if gap < radius:
			near.append([gap, corpse])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(near.size(), RISES):
		var corpse: Node3D = near[i][1]
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, corpse.lies_at() + Vector3.UP * 0.25, 1)
		corpse.thrown_by_blast(at, radius, 1.0 if space.intersect_ray(ray).is_empty() else COVER)


## From 1 in the middle to a quarter at the rim, and 0 beyond it.
static func share(gap: float, radius: float) -> float:
	return lerpf(1.0, 0.25, gap / radius) if gap <= radius else 0.0


## The speed a blast gives something at this place: straight out, and up.
static func speed_at(spot: Vector3, at: Vector3, radius: float, most: float) -> Vector3:
	var out := spot - at
	var part := share(out.length(), radius)
	return ((out.normalized() if out.length() > 0.05 else Vector3.UP) + Vector3.UP * LIFT) * most * part


## How a zombie that has just died of a blast at this place is thrown, or nothing if no blast
## was seen here lately.
static func throw_of(spot: Vector3, most: float) -> Vector3:
	if Time.get_ticks_msec() - _last_ms > LATE:
		return Vector3.ZERO
	# Zombies are hurt a little past the rim, where their feet are within it.
	return speed_at(spot, _last_at, _last_reach * 1.2, most)
