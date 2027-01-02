extends RefCounted
## What sets some zombies apart: what they wore, how they were hurt, and how the infection
## took them. Both games that can run the open world, a player's own and the dedicated
## server, share these rules, so a zombie behaves the same whoever runs it.

const Places := preload("res://scripts/world_gen/live_places.gd")

## The order is sent to other players, so only ever add to the end.
enum { PLAIN, ARMORED, CRAWLER, LURKER, HOWLER, FLANKER, FRESH }
const NAMES := ["PLAIN", "ARMORED", "CRAWLER", "LURKER", "HOWLER", "FLANKER", "FRESH"]

# Out of every hundred walkers. The rest are plain. Half of all runners are freshly turned.
const WALKERS := {ARMORED: 10, CRAWLER: 8, LURKER: 10, HOWLER: 5, FLANKER: 10}
const FRESH_SHARE := 0.5

## What sort of place a pack belongs to. It decides who is likely to have turned there.
enum Setting { ROAD, TOWN, LODGING, MILITARY, INDUSTRIAL, OUTPOST, INTERIOR }
const SETTINGS: Dictionary[StringName, Setting] = {
	&"main_street": Setting.TOWN, &"desert_rose_motel": Setting.LODGING, &"timber_lodge": Setting.LODGING,
	&"airfield": Setting.MILITARY, &"kelp_bay_port": Setting.INDUSTRIAL,
	&"camp": Setting.OUTPOST, &"fire_lookout": Setting.OUTPOST, &"lighthouse": Setting.OUTPOST,
	&"kelp_bay_city": Setting.TOWN,
	&"maple_heights": Setting.TOWN,
	&"millbrook": Setting.TOWN,
	&"cinder_ridge": Setting.INDUSTRIAL,
	&"silver_gulch": Setting.TOWN,
	&"gull_cove": Setting.TOWN,
}
## WALKERS again for each of those, and the share of runners that are freshly turned there.
const LOCALS := {
	Setting.ROAD: {ARMORED: 5, CRAWLER: 8, LURKER: 7, HOWLER: 8, FLANKER: 16},
	Setting.TOWN: {ARMORED: 7, CRAWLER: 8, LURKER: 10, HOWLER: 8, FLANKER: 14},
	Setting.LODGING: {ARMORED: 4, CRAWLER: 8, LURKER: 17, HOWLER: 5, FLANKER: 9},
	Setting.MILITARY: {ARMORED: 26, CRAWLER: 7, LURKER: 13, HOWLER: 4, FLANKER: 6},
	Setting.INDUSTRIAL: {ARMORED: 17, CRAWLER: 8, LURKER: 14, HOWLER: 5, FLANKER: 8},
	Setting.OUTPOST: {ARMORED: 7, CRAWLER: 8, LURKER: 12, HOWLER: 7, FLANKER: 10},
	Setting.INTERIOR: {ARMORED: 9, CRAWLER: 10, LURKER: 38, HOWLER: 2, FLANKER: 4},
}
const LOCAL_FRESH := {
	Setting.ROAD: 0.5, Setting.TOWN: 0.75, Setting.LODGING: 0.75, Setting.MILITARY: 0.35,
	Setting.INDUSTRIAL: 0.4, Setting.OUTPOST: 0.6, Setting.INTERIOR: 0.4,
}
## After sunset more of them stand idle, hunt and scream.
const AT_NIGHT := {LURKER: 1.25, HOWLER: 1.5, FLANKER: 1.3}
## Dark halls near a pack, where some stand idle: [pad, x, z, spread].
const LAIRS: Array[Array] = [
	[&"airfield", -104.0, -58.0, 11.0], [&"airfield", -68.0, -58.0, 11.0], [&"airfield", -32.0, -58.0, 11.0],
]
const LAIR_REACH := 75.0
const ROOF_WITHIN := 14.0
# Where this differs from the usual pace of its kind.
const PACE := {FLANKER: 4.2, FRESH: 3.7}

## How each carries itself, on top of the gait of its kind, so that one can be told from another
## by its outline alone. In radians, and small: `back` stoops (or straightens, below 0), `neck`
## drops the chin, `cock` hangs the head to one side, `list` drops one hip, `shoulders` draws them
## up, `knees` bends them, `sway` rolls with each step and `twitch` jerks the head. `limp` is the
## unevenness of its stride. None of it changes how fast one moves.
const BEARING := {
	ARMORED: {"back": 0.10, "neck": -0.07, "cock": 0.05, "list": 0.03, "shoulders": -0.06, "knees": 0.05, "sway": 0.06, "limp": 0.12},
	CRAWLER: {"back": 0.06, "neck": 0.0, "cock": 0.22, "list": 0.14, "limp": 0.30},
	LURKER: {"back": 0.20, "neck": 0.16, "cock": 0.20, "list": 0.05, "shoulders": 0.12, "knees": 0.07, "sway": 0.02, "limp": 0.16},
	HOWLER: {"back": -0.20, "neck": -0.10, "cock": 0.34, "list": 0.09, "shoulders": -0.08, "sway": 0.05, "limp": 0.34},
	FLANKER: {"back": 0.05, "neck": 0.04, "cock": -0.16, "list": -0.04, "shoulders": 0.10, "twitch": 0.10, "limp": 0.08},
	FRESH: {"back": -0.14, "neck": -0.02, "cock": 0.12, "list": 0.07, "shoulders": 0.04, "twitch": 0.22, "limp": 0.06},
}

# How a zombie's state is packed into the one number that has always been sent for it.
# Games from before the variants read the first two bits and leave the rest alone.
const CRAWLS := 1
const SWINGS := 2
const VARIANT_SHIFT := 2
const VEST_SHIFT := 5
const HELMET_SHIFT := 7
const POSTED := 1 << 9
const HOWLS := 1 << 10
const BURSTS := 1 << 11
const WINDED := 1 << 12
## It came for somebody and knows where they are, seen or not. Whoever runs it next must know that.
const KNOWS := 1 << 13
## From here on, what it has lost: two bits for each limb, see zombie_limbs.gd.
const LIMB_SHIFT := 14
## Above those: it looks at whoever is nearest, or at some place that it goes to see.
const WATCHES := 1 << 22
## It is down on its knees over something that it eats.
const FEEDS := 1 << 23
## It hauls itself over the wall of a base.
const CLIMBS := 1 << 24
## A heavy blow has knocked it flat. It gets up again.
const FLOORED := 1 << 25
## On fire.
const BURNS := 1 << 26
## It was taken for dead once. The first time others hear of it, with FLOORED, it lies there and does not stir.
const PLAYS_DEAD := 1 << 27
## It was hit hard enough to fight for its balance.
const REELS := 1 << 28
## It has somebody by the shoulders, or by the ankle.
const GRIPS := 1 << 29

# How far a shot is heard by those standing idle and by howlers.
const LOUD_SHOT := 32.0
const QUIET_SHOT := 6.0
const SHOT_DRAWS := 52.0  # A loud shot still turns those on their feet who stand further off.
const MOST_POSTED := 5
# A weapon light held on an idle one: how far, how close to the middle of the beam.
const LAMP_RANGE := 14.0
const LAMP_ANGLE := 0.40
const BEAM_REACH := 22.0  # The same for any other beam: headlights, or a friend's lamp.
const NO_MESH := 60.0  # Nothing to walk on for this many meters: the region was never baked.
const HOWL_RANGE := 45.0
const HOWL_HOLD := 13.0  # Seconds the others keep coming, however far away that is.


## `setting` is one of Setting, or -1 for the usual mix.
static func pick(kind: int, setting := -1, night := false) -> int:
	if kind == 1:
		return FRESH if randf() < float(LOCAL_FRESH.get(setting, FRESH_SHARE)) else PLAIN
	if kind != 0:
		return PLAIN
	var shares: Dictionary = LOCALS.get(setting, WALKERS)
	var roll := randf() * 100.0
	for variant: int in shares:
		roll -= float(shares[variant]) * (float(AT_NIGHT.get(variant, 1.0)) if night else 1.0)
		if roll < 0.0:
			return variant
	return PLAIN


## What sort of place this is, in metres of the live world.
static func setting_of(x: float, z: float) -> int:
	return SETTINGS.get(Places.place_at(x, z), Setting.ROAD)


## The same for a spot in a zone, which may also have a roof over it.
static func setting_at(zone: Node3D, at: Vector3) -> int:
	return Setting.INTERIOR if _roofed(zone, zone.to_global(at)) else setting_of(at.x, at.z)


static func _roofed(zone: Node3D, at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.UP * ROOF_WITHIN, 1)
	return not zone.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# A place to stand in one of the dark halls within reach of the pack, or nothing.
static func _find_lair(zone: Node3D, middle: Vector3) -> Dictionary:
	var near: Array[Vector4] = []
	for lair in LAIRS:
		var at := Places.stand(lair.slice(0, 3))
		if Vector2(at.x - middle.x, at.z - middle.z).length() < LAIR_REACH:
			near.append(Vector4(at.x, at.y, at.z, lair[3]))
	if near.is_empty():
		return {}
	var hall: Vector4 = near.pick_random()
	var post := find_post(zone, Vector3(hall.x, hall.y, hall.z), hall.w)
	return post if not post.is_empty() and _roofed(zone, post["at"]) else {}


static func of(flags: int) -> int:
	var variant := (flags >> VARIANT_SHIFT) & 7
	return variant if variant < NAMES.size() else PLAIN


## What the next zombie of a pack is, and where: {"variant", "at", "yaw"}. One that stands
## idle needs a place in a building or beside a car, and only so many wait at once.
static func arrival(kind: int, spot: Vector3, zone: Node3D, middle: Vector3, spread: float, others: Array) -> Dictionary:
	var variant := pick(kind, setting_at(zone, middle), PublicWorldEvents.alertness_scale() > 1.0)
	var plan := {"variant": variant, "at": spot, "yaw": 0.0}
	if variant != LURKER:
		return plan
	var waiting := others.filter(func(other: Node) -> bool: return other.posted).size()
	var post := _find_lair(zone, middle) if waiting < MOST_POSTED else {}
	if post.is_empty() and waiting < MOST_POSTED:
		post = find_post(zone, middle, spread)
	if post.is_empty():
		plan["variant"] = PLAIN
	else:
		plan["at"] = post["at"] + Vector3.UP * 0.03
		plan["yaw"] = post["yaw"]
	return plan


## The state a new zombie starts in.
static func first_state(variant: int) -> int:
	return int(variant == CRAWLER) | variant << VARIANT_SHIFT | (POSTED if variant == LURKER else 0)


## Tell every zombie in earshot about a shot. Idle ones and howlers act on the close one.
## Those already on their feet also come from further off, so a fight draws a horde.
static func hear_shot(zombies: Array, by: Node3D, quiet: bool, hush := 1.0) -> void:
	var reach := (QUIET_SHOT if quiet else LOUD_SHOT) * WorldStimuli.shot_scale() * hush
	var draws := (QUIET_SHOT if quiet else SHOT_DRAWS) * WorldStimuli.shot_scale() * hush
	for zombie: Node3D in zombies:
		if not is_instance_valid(zombie) or zombie.dead:
			continue
		var gap: float = zombie.global_position.distance_to(by.global_position)
		if gap <= reach or gap <= draws and not zombie.posted and zombie.variant != HOWLER:
			zombie.hear_shot(by)


## Who a zombie goes for: whoever the howl was about, while that lasts, or else the nearest.
static func prey(zombie: Node3D, open: Array[Node3D], nearest: Node3D) -> Node3D:
	return zombie.called_to if zombie.is_called() and zombie.called_to in open else nearest


static func creeping(body: Node3D) -> bool:
	return body.get("net_crouching") == true or body.get("net_prone") == true or body.get_meta("crouching", false) == true




## Which way someone looks, or zero when that is not known. A player's own game knows the
## view itself. The dedicated server only has the last pose they sent.
static func facing(body: Node3D, host: Node) -> Vector3:
	var rig: Variant = body.get("camera_rig")
	if is_instance_valid(rig) and is_instance_valid(rig.camera):
		return -rig.camera.global_basis.z
	if host == null or not host.has_method("_record_for_body"):
		return -body.global_basis.z
	var turn: Variant = (host._record_for_body(body).get("pose", {}) as Dictionary).get("q")
	if not turn is Array or turn.size() != 4 or not turn.all(func(part: Variant) -> bool: return typeof(part) in [TYPE_INT, TYPE_FLOAT] and is_finite(part)):
		return Vector3.ZERO
	var spin := Quaternion(turn[0], turn[1], turn[2], turn[3])
	return Basis(spin.normalized()) * Vector3.FORWARD if spin.length() > 0.5 else Vector3.ZERO


## Whether someone has a light on, in the hand or on the weapon. Their own game sees it. Others
## go by the pose they sent, and one from an older game just never says so.
static func lamp_lit(body: Node3D) -> bool:
	if body.get_meta("lamp", false) == true:
		return true
	return body.find_children("Flashlight", "SpotLight3D", true, false).any(func(lamp: Node) -> bool: return lamp.is_visible_in_tree())


## Whether that light rests on this spot. `host` is whoever runs the zombies.
static func lit_by(body: Node3D, spot: Vector3, world: World3D, host: Node = null) -> bool:
	var eye := body.global_position + body.global_basis.y * 1.5
	var gap := spot - eye
	if gap.length() > LAMP_RANGE:
		return false
	var view := facing(body, host)
	if view == Vector3.ZERO or view.angle_to(gap) > LAMP_ANGLE or not lamp_lit(body):
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, spot, 1)
	if body is CollisionObject3D:
		query.exclude = [body.get_rid()]
	return world.direct_space_state.intersect_ray(query).is_empty()


## A place to stand idle near `spot`: in a building, beside a car, or against a wall.
## Returns {"at", "yaw"}, or nothing when no candidate has room to stand.
static func find_post(zone: Node3D, middle: Vector3, spread: float) -> Dictionary:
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
				# Face along the wall it stands by.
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
	if best.is_empty():
		return _beside_car(zone, middle, spread)
	return best


static func _reachable(zone: Node3D, at: Vector3) -> bool:
	if not zone.nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(zone.nav_map) == 0:
		return true
	var gap := NavigationServer3D.map_get_closest_point(zone.nav_map, at).distance_to(at)
	# Some regions have no mesh at all, and zombies there walk straight at their prey.
	return gap < 0.9 or gap > NO_MESH


static func _has_room(space: PhysicsDirectSpaceState3D, at: Vector3, yaw: float) -> bool:
	var body := BoxShape3D.new()
	body.size = Vector3(0.55, 1.7, 0.55)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	query.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.9)
	return space.intersect_shape(query, 1).is_empty()


## A parked car near the pack, with room to stand beside it.
static func _beside_car(zone: Node3D, middle: Vector3, spread: float) -> Dictionary:
	var tree := zone.get_tree()
	if tree == null:
		return {}
	var space := zone.get_world_3d().direct_space_state
	var origin := zone.to_global(middle)
	for car in tree.get_nodes_in_group("vehicles"):
		if not car is Node3D:
			continue
		var at: Vector3 = (car as Node3D).global_position
		if Vector2(at.x - origin.x, at.z - origin.z).length() > spread + 10.0:
			continue
		for n in 4:
			var side := at + Vector3.RIGHT.rotated(Vector3.UP, TAU * n / 4.0) * 1.7
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(side + Vector3.UP * 1.6, side + Vector3.DOWN * 2.0, 1))
			if ground.is_empty():
				continue
			var stand: Vector3 = ground["position"]
			if _reachable(zone, stand) and _has_room(space, stand, 0.0):
				return {"at": stand, "yaw": atan2(at.x - stand.x, at.z - stand.z)}
	return {}


## How fast someone moves, from their own game's account of it.
static func pace_of(body: Node3D) -> float:
	return float(body.get_meta("pace", 0.0)) if body.get("net_speed") == null else float(body.net_speed)
