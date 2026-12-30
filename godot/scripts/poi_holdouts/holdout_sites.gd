extends RefCounted
## Where the holdout generators stand in the major open-world places and at the road checkpoints.
##
## Places are [pad, x, z, yaw] in metres from the pad's middle, front to +z at yaw 0.
## Each sits on the level pad, clear of the power generators, extract beacons, benches,
## stash lockers, storm-drain grates and the marked drop caches.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Density := preload("res://scripts/world_gen/density/density_plan.gd")

## The first eight places. Walking up and pressing the interact key starts a holdout there.
const SITES: Array[Array] = [
	[&"main_street", 24.0, -52.0, 180.0],
	[&"camp", -16.0, 18.0, 90.0],
	[&"timber_lodge", -20.0, 6.0, 0.0],
	[&"fire_lookout", -10.0, -14.0, 180.0],
	[&"desert_rose_motel", -22.0, 20.0, 90.0],
	[&"airfield", 34.0, -36.0, 0.0],
	[&"kelp_bay_port", -26.0, 42.0, 90.0],
	[&"lighthouse", -14.0, -10.0, 0.0],
]

## Places that came later. They are numbered after the checkpoints, which keep theirs.
const LATER: Array[Array] = [
	[&"kelp_bay_city", -56.0, -32.0, 0.0],  # The hospital's forecourt.
	[&"maple_heights", -49.2, 4.5, 150.0],  # The lawn before the school.
	[&"millbrook", -42.0, -26.0, 90.0],  # The yard before the grain elevator.
	[&"cinder_ridge", -14.0, -58.0, 90.0],  # Between the shaft and the ridge.
	[&"silver_gulch", -4.0, 38.0, 180.0],  # Behind the square, between the shops and the lane.
	[&"gull_cove", 32.0, 54.0, 180.0],  # Between the green and the fish market.
]


## The army's checkpoints along the roads come after those. In a checkpoint's own space, +z to the
## road: behind the sandbags, with the crate beside it.
const POST_FLOOR := 0.1
const POST_AT := Vector3(6.2, POST_FLOOR, -0.4)
const POST_CRATE := Vector3(4.2, POST_FLOOR, -0.35)
## Where a wave comes in, the hounds from the last of them: either side of the drive, through the gap in the back fence, and at both sides.
const POST_WAYS: Array[Vector2] = [Vector2(-6.0, 15.5), Vector2(0.0, -17.0), Vector2(21.0, 6.5), Vector2(-21.0, 6.5), Vector2(6.5, 15.5), Vector2(4.0, -18.0), Vector2(22.0, 8.5), Vector2(-4.0, -18.0), Vector2(-22.0, 8.5)]


static func count() -> int:
	return SITES.size() + posts().size() + LATER.size()


## The checkpoints, as density_plan.gd lays them out.
static func posts() -> Array:
	return Density.of(Places.field()).stops.filter(func(stop: Dictionary) -> bool: return stop["kind"] == Density.Stop.CHECKPOINT)


static func is_post(i: int) -> bool:
	return i >= SITES.size() and i < SITES.size() + posts().size()


static func _row(i: int) -> Array:
	return SITES[i] if i < SITES.size() else LATER[i - SITES.size() - posts().size()]


static func _post_frame(i: int) -> Transform3D:
	return posts()[i - SITES.size()]["frame"]


static func pad_of(i: int) -> StringName:
	return posts()[i - SITES.size()]["id"] if is_post(i) else _row(i)[0]


static func title_of(i: int) -> String:
	return String(posts()[i - SITES.size()]["title"]).capitalize() if is_post(i) else Places.place_name(pad_of(i))


static func stand_of(i: int) -> Vector3:
	if is_post(i):
		return _post_frame(i) * POST_AT
	var row := _row(i)
	return Places.stand([row[0], row[1], row[2]])


static func yaw_of(i: int) -> float:
	return _post_frame(i).basis.get_euler().y if is_post(i) else deg_to_rad(float(_row(i)[3]))


static func crate_of(i: int) -> Vector3:
	if is_post(i):
		return _post_frame(i) * POST_CRATE
	var at := stand_of(i) + Vector3(2.0, 0.0, 0.4)
	at.y = Places.height_at(at.x, at.z)
	return at


## Where number `n` of a wave of `count` comes from.
static func way_in(i: int, n: int, count_in: int) -> Vector3:
	var at: Vector3
	if is_post(i):
		var way := POST_WAYS[n % POST_WAYS.size()]
		at = _post_frame(i) * Vector3(way.x, 0.0, way.y)
	else:
		var out := Vector2.from_angle(float(n) / float(count_in) * TAU + 0.35) * (9.0 + float(n % 3) * 1.6)
		at = stand_of(i) + Vector3(out.x, 0.0, out.y)
	at.y = Places.height_at(at.x, at.z) + 0.05
	return at
