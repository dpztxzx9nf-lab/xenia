extends RefCounted
## Where the holdout generators stand in the major open-world places.
##
## Places are [pad, x, z, yaw] in metres from the pad's middle, front to +z at yaw 0.
## Each sits on the level pad, clear of the power generators, extract beacons, benches,
## stash lockers, storm-drain grates and the marked drop caches.

const Places := preload("res://scripts/world_gen/live_places.gd")

## Eight live POIs. Walking up and pressing the interact key starts a holdout there.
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


static func count() -> int:
	return SITES.size()


static func pad_of(i: int) -> StringName:
	return SITES[i][0]


static func title_of(i: int) -> String:
	return Places.place_name(pad_of(i))


static func stand_of(i: int) -> Vector3:
	var row: Array = SITES[i]
	return Places.stand([row[0], row[1], row[2]])


static func yaw_of(i: int) -> float:
	return deg_to_rad(float(SITES[i][3]))
