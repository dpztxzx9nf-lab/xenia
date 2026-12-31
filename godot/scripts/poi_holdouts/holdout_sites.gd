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
## Inside the fence at either end of the yard. The last number is the way each faces, in degrees.
const POST_RACK := Vector4(-15.0, POST_FLOOR, 3.4, 90.0)
const POST_STORE := Vector4(14.4, POST_FLOOR, -1.7, 270.0)
## Where a wave comes in, the hounds from the last of them: either side of the drive, through the gap in the back fence, and at both sides.
const POST_WAYS: Array[Vector2] = [Vector2(-6.0, 15.5), Vector2(0.0, -17.0), Vector2(21.0, 6.5), Vector2(-21.0, 6.5), Vector2(6.5, 15.5), Vector2(4.0, -18.0), Vector2(22.0, 8.5), Vector2(-4.0, -18.0), Vector2(-22.0, 8.5)]


## What else stands at each place, by its name, for the jobs that take two (team_job.gd) and the
## store that is pried open at the end (pry_doors.gd). Both are [x, z, yaw] from the generator, in
## metres and degrees. tools/find_team_spots.gd looks for them. The checkpoints are all laid out
## alike, so theirs are POST_RACK and POST_STORE.
const RACKS: Dictionary[StringName, Array] = {
	&"main_street": [20.0, -6.0, 270.0],
	&"camp": [25.0, 5.0, 270.0],
	&"timber_lodge": [0.0, -24.5, 0.0],
	&"fire_lookout": [-21.0, 0.0, 90.0],
	&"desert_rose_motel": [21.0, 6.0, 270.0],
	&"airfield": [-19.5, 8.0, 90.0],
	&"kelp_bay_port": [14.5, -14.0, 270.0],
	&"lighthouse": [0.0, -21.0, 0.0],
	&"kelp_bay_city": [-7.5, -19.5, 0.0],
	&"maple_heights": [-16.0, 15.5, 180.0],
	&"millbrook": [2.0, -19.0, 0.0],
	&"cinder_ridge": [-13.5, -16.0, 0.0],
	&"silver_gulch": [13.0, -16.5, 0.0],
	&"gull_cove": [-10.5, 18.0, 180.0],
}
const STORES: Dictionary[StringName, Array] = {
	&"main_street": [-6.0, 8.5, 180.0],
	&"camp": [-8.0, 0.0, 90.0],
	&"timber_lodge": [-5.0, 6.0, 180.0],
	&"fire_lookout": [9.5, 3.0, 270.0],
	&"desert_rose_motel": [0.0, -8.0, 0.0],
	&"airfield": [7.0, 2.0, 270.0],
	&"kelp_bay_port": [1.0, -7.0, 0.0],
	&"lighthouse": [5.5, -8.0, 0.0],
	&"kelp_bay_city": [12.5, -3.5, 270.0],
	&"maple_heights": [-8.0, 0.0, 90.0],
	&"millbrook": [-8.0, 0.0, 90.0],
	&"cinder_ridge": [-8.0, 0.0, 90.0],
	&"silver_gulch": [-8.0, 0.0, 90.0],
	&"gull_cove": [4.0, -6.0, 0.0],
}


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


static func _beside(i: int, table: Dictionary[StringName, Array], at_post: Vector4) -> Transform3D:
	if is_post(i):
		return _post_frame(i) * Transform3D(Basis(Vector3.UP, deg_to_rad(at_post.w)), Vector3(at_post.x, at_post.y, at_post.z))
	var row := table[pad_of(i)]
	var at := stand_of(i) + Vector3(row[0], 0.0, row[1])
	at.y = Places.height_at(at.x, at.z)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(row[2])), at)


## The battery rack with the second breaker, some way off.
static func rack_of(i: int) -> Vector3:
	return _beside(i, RACKS, POST_RACK).origin


static func rack_yaw_of(i: int) -> float:
	return _beside(i, RACKS, POST_RACK).basis.get_euler().y


## The steel store, not far from the generator.
static func store_of(i: int) -> Vector3:
	return _beside(i, STORES, POST_STORE).origin


static func store_yaw_of(i: int) -> float:
	return _beside(i, STORES, POST_STORE).basis.get_euler().y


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
