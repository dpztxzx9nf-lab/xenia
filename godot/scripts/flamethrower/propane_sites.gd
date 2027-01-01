extends RefCounted
## Where propane is: a rack of bottles and two tanks at every filling station and hardware store,
## and a grill with its tank at campsites and in back yards. Written in the frame of a building of
## no_fake_props/spots.gd, or as metres from the middle of a place.

const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")

const GRILL := &"grill"
const RACK := &"rack"
const TANK := &"tank"
const CASE := &"case"  # The one that says that it is not a flamethrower.

## Every filling station is built to one plan. By the right wall, short of its window.
const STATION: Array[Array] = [[RACK, 7.80, -7.55, 90.0], [TANK, 7.74, -8.42, 10.0], [TANK, 7.76, -8.80, 60.0]]
const STATIONS: Array[StringName] = [&"gas_station", &"rose_gas", &"city_gas"]

## [building, what, x, z, yaw]. The grills stand in back yards, among the chairs of poi_kit_suburb.gd
## and poi_life.gd.
const AT_BUILDINGS: Array[Array] = [
	[&"home_3", GRILL, 4.6, -7.2, 20.0], [&"home_3", TANK, 5.46, -7.51, 20.0],
	[&"home_5", GRILL, -3.6, -7.0, -20.0], [&"home_5", TANK, -2.73, -6.69, 20.0],
	[&"maple_4", GRILL, 4.4, -7.6, 20.0], [&"maple_4", TANK, 5.26, -7.91, 20.0],
	[&"maple_12", GRILL, 4.4, -7.6, 20.0], [&"maple_12", TANK, 5.26, -7.91, 20.0],
	[&"maple_20", GRILL, 4.4, -7.6, 20.0], [&"maple_20", TANK, 5.26, -7.91, 20.0],
	[&"maple_6", GRILL, -3.0, -8.0, -20.0], [&"maple_6", TANK, -2.13, -7.69, 20.0],
	[&"maple_14", GRILL, -3.0, -8.0, -20.0], [&"maple_14", TANK, -2.13, -7.69, 20.0],
	[&"maple_22", GRILL, -3.0, -8.0, -20.0], [&"maple_22", TANK, -2.13, -7.69, 20.0],
	[&"hardware", RACK, 3.6, -6.42, 180.0], [&"hardware", TANK, 4.45, -6.42, 10.0],
	[&"city_hardware", RACK, 3.6, -8.44, 180.0], [&"city_hardware", TANK, 4.45, -8.52, 10.0],
	[&"mill_hardware", RACK, 3.6, -8.44, 180.0], [&"mill_hardware", TANK, 4.45, -8.52, 10.0],
]
## [place, what, x, z, yaw]
const AT_PLACES: Array[Array] = [
	[&"timber_lodge", GRILL, 10.5, -41.8, -5.0], [&"timber_lodge", TANK, 9.58, -41.86, 20.0],
	[&"camp", GRILL, -4.4, 38.2, 120.0], [&"camp", TANK, -4.86, 37.4, 20.0],
	[&"lighthouse", GRILL, 7.4, 47.4, 0.0], [&"lighthouse", TANK, 8.32, 47.4, 20.0],
]
## In the corner beside the foot of the stairs, where whoever comes down walks past with their back to it.
const CASE_STATION := "canyon_outpost"
const CASE_AT := Vector3(4.02, -Transit.DEPTH, 13.36)


## [what, where in world metres, which way it is turned]
static func all() -> Array[Array]:
	var found: Array[Array] = []
	for building in STATIONS:
		for row in STATION:
			found.append(_by(building, row))
	for row in AT_BUILDINGS:
		found.append(_by(row[0], row.slice(1)))
	for row in AT_PLACES:
		found.append([row[1], Places.stand([row[0], row[2], row[3]]), deg_to_rad(row[4])])
	for stop in Plan.of(Places.field()).stops:
		if stop["kind"] == Plan.Stop.GAS:
			var frame: Transform3D = stop["frame"]
			for row in STATION:
				found.append([row[0], frame * Vector3(row[1], 0.1, row[2]), frame.basis.get_euler().y + deg_to_rad(row[3])])
	var under := Transit.frame_of(Transit.by_id(CASE_STATION))
	found.append([CASE, under * CASE_AT, under.basis.get_euler().y])
	return found


static func _by(building: StringName, row: Array) -> Array:
	var at := Spots.from_pad(building, row[1], row[2])
	return [row[0], Places.stand([Spots.BUILDINGS[building][0], at.x, at.y]), Spots.yaw_of(building, row[3])]
