extends RefCounted
## What sets some zombies apart: what they wore, how they were hurt, and how the infection
## took them. Both games that can run the open world, a player's own and the dedicated
## server, share these rules, so a zombie behaves the same whoever runs it.

## The order is sent to other players, so only ever add to the end.
enum { PLAIN, ARMORED, CRAWLER, LURKER, HOWLER, FLANKER, FRESH }
const NAMES := ["PLAIN", "ARMORED", "CRAWLER", "LURKER", "HOWLER", "FLANKER", "FRESH"]

# Out of every hundred walkers. The rest are plain. Half of all runners are freshly turned.
const WALKERS := {ARMORED: 10, CRAWLER: 8, LURKER: 10, HOWLER: 5, FLANKER: 10}
const FRESH_SHARE := 0.5
# Where this differs from the usual pace of its kind.
const PACE := {FLANKER: 2.9, FRESH: 3.7}

# How a zombie's state is packed into the one number that has always been sent for it.
# Games from before the variants read the first two bits and leave the rest alone.
const CRAWLS := 1
const SWINGS := 2
const VARIANT_SHIFT := 2
const VEST_SHIFT := 5
const HELMET_SHIFT := 7
const ASLEEP := 1 << 9
const HOWLS := 1 << 10
const BURSTS := 1 << 11
const WINDED := 1 << 12

# How far a sleeper notices someone, in meters: walking, creeping and running.
const WAKE_WALK := 4.5
const WAKE_CREEP := 2.4
const WAKE_RUN := 7.0
# How far a shot is heard by those lying still and by howlers.
const LOUD_SHOT := 32.0
const QUIET_SHOT := 6.0
const MOST_ASLEEP := 5
const HOWL_RANGE := 45.0
const HOWL_HOLD := 13.0  # Seconds the others keep coming, however far away that is.


static func pick(kind: int) -> int:
	if kind == 1:
		return FRESH if randf() < FRESH_SHARE else PLAIN
	if kind != 0:
		return PLAIN
	var roll := randf() * 100.0
	for variant: int in WALKERS:
		roll -= WALKERS[variant]
		if roll < 0.0:
			return variant
	return PLAIN


static func of(flags: int) -> int:
	var variant := (flags >> VARIANT_SHIFT) & 7
	return variant if variant < NAMES.size() else PLAIN


## What the next zombie of a pack is, and where: {"variant", "at", "yaw"}. A sleeper needs a
## place to lie, and only so many may wait at once, because nobody is chasing the player
## in their stead.
static func arrival(kind: int, spot: Vector3, zone: Node3D, middle: Vector3, spread: float, others: Array) -> Dictionary:
	var variant := pick(kind)
	var plan := {"variant": variant, "at": spot, "yaw": 0.0}
	if variant != LURKER:
		return plan
	var waiting := others.filter(func(other: Node) -> bool: return other.asleep).size()
	var bed := find_bed(zone, middle, spread) if waiting < MOST_ASLEEP else {}
	if bed.is_empty():
		plan["variant"] = PLAIN
	else:
		plan["at"] = bed["at"] + Vector3.UP * 0.03
		plan["yaw"] = bed["yaw"]
	return plan


## The state a new zombie starts in.
static func first_state(variant: int) -> int:
	return int(variant == CRAWLER) | variant << VARIANT_SHIFT | (ASLEEP if variant == LURKER else 0)


## Tell every zombie in earshot about a shot. Only sleepers and howlers act on it.
static func hear_shot(zombies: Array, by: Node3D, quiet: bool) -> void:
	var reach := QUIET_SHOT if quiet else LOUD_SHOT
	for zombie: Node3D in zombies:
		if is_instance_valid(zombie) and not zombie.dead and zombie.global_position.distance_to(by.global_position) <= reach:
			zombie.hear_shot(by)


## Who a zombie goes for: whoever the howl was about, while that lasts, or else the nearest.
static func prey(zombie: Node3D, open: Array[Node3D], nearest: Node3D) -> Node3D:
	return zombie.called_to if zombie.is_called() and zombie.called_to in open else nearest


static func creeping(body: Node3D) -> bool:
	return body.get("net_crouching") == true or body.get_meta("crouching", false) == true


## A place for a sleeper near `spot`: against a wreck or a wall, down in a ditch, or on the
## floor of a building. Returns {"at", "yaw"}, or nothing when no candidate has room to lie.
static func find_bed(zone: Node3D, middle: Vector3, spread: float) -> Dictionary:
	var space := zone.get_world_3d().direct_space_state
	var best := {}
	var best_score := -1.0
	for attempt in 14:
		var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * spread
		var x := middle.x + out.x
		var z := middle.z + out.y
		var ground: float = zone.height_at(x, z)
		# From just over head height, so floors under a roof count as well.
		var over: Vector3 = zone.to_global(Vector3(x, ground + 1.9, z))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 2.6, 1))
		if hit.is_empty() or absf(hit["position"].y - zone.global_position.y - ground) > 0.4 or hit["normal"].y < 0.86:
			continue
		var at: Vector3 = hit["position"]
		if not _reachable(zone, at):
			continue
		var score := randf() * 0.5
		var yaw := randf() * TAU
		var chest := at + Vector3.UP * 0.4
		var nearest := 1.7
		for n in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / 8.0)
			var side := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + way * 1.7, 1))
			if side.is_empty() or absf(side["normal"].y) > 0.5:
				continue
			var gap := chest.distance_to(side["position"])
			if gap < nearest:
				nearest = gap
				# Stretched out along whatever it lies against.
				var along: Vector3 = side["normal"].cross(Vector3.UP)
				yaw = atan2(-along.x, -along.z) + (PI if randf() < 0.5 else 0.0)
		if nearest < 1.7:
			score += 2.0
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + Vector3.UP * 7.0, 1)).is_empty():
			score += 1.5
		var rim := 0.0
		for n in 6:
			var way := Vector2.from_angle(TAU * n / 6.0) * 3.0
			rim += zone.height_at(x + way.x, z + way.y) / 6.0
		score += clampf((rim - ground - 0.12) * 5.0, 0.0, 1.5)
		if score > best_score and _has_room(space, at, yaw):
			best_score = score
			best = {"at": at, "yaw": yaw}
	return best


static func _reachable(zone: Node3D, at: Vector3) -> bool:
	if not zone.nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(zone.nav_map) == 0:
		return true
	return NavigationServer3D.map_get_closest_point(zone.nav_map, at).distance_to(at) < 0.9


static func _has_room(space: PhysicsDirectSpaceState3D, at: Vector3, yaw: float) -> bool:
	var body := BoxShape3D.new()
	body.size = Vector3(0.6, 0.2, 1.7)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	query.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.42)
	return space.intersect_shape(query, 1).is_empty()


## How fast someone moves, from their own game's account of it.
static func pace_of(body: Node3D) -> float:
	return float(body.get_meta("pace", 0.0)) if body.get("net_speed") == null else float(body.net_speed)
