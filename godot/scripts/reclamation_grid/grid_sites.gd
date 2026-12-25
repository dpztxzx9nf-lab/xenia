extends RefCounted
## Where the Reclamation Grid stands: town substations, radio repeaters, rail switches and
## Outpost Market Docks along the 24 km freight loop, and the highway corridors that join them.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")

enum Kind { SUBSTATION, REPEATER, SWITCH, DOCK, POLE }

## Town substations are the live sources. They start online so the existing freight and
## night-light loops keep running; a trip or cascade is what puts a town back to reclaim.
const SUBSTATIONS: Array[Dictionary] = [
	{"id": &"main_street", "spot": [&"main_street", 42.0, -38.0], "start": true},
	{"id": &"timber_lodge", "spot": [&"timber_lodge", 22.0, 18.0], "start": true},
	{"id": &"desert_rose_motel", "spot": [&"desert_rose_motel", 24.0, -18.0], "start": true},
	{"id": &"airfield", "spot": [&"airfield", -28.0, 36.0], "start": true},
	{"id": &"kelp_bay_port", "spot": [&"kelp_bay_port", 22.0, -24.0], "start": true},
]

const REPEATERS: Array[Dictionary] = [
	{"id": &"camp", "spot": [&"camp", 18.0, 12.0], "feed": &"main_street", "start": true},
	{"id": &"fire_lookout", "spot": [&"fire_lookout", 10.0, 8.0], "feed": &"timber_lodge", "start": true},
	{"id": &"lighthouse", "spot": [&"lighthouse", 14.0, 10.0], "feed": &"kelp_bay_port", "start": true},
]

## Highway sectors between towns. A trip on either end, or on a pole along the way, blacks the
## sector out and can strand the freight on the switches that sit in it.
const CORRIDORS: Array[Dictionary] = [
	{"id": &"valley_north", "from": &"main_street", "to": &"camp", "road": &"valley_highway"},
	{"id": &"pass_road", "from": &"camp", "to": &"timber_lodge", "road": &"valley_highway"},
	{"id": &"lookout_spur", "from": &"timber_lodge", "to": &"fire_lookout", "road": &"valley_highway"},
	{"id": &"mesa_road", "from": &"main_street", "to": &"desert_rose_motel", "road": &"scrubland_highway"},
	{"id": &"airfield_road", "from": &"desert_rose_motel", "to": &"airfield", "road": &"red_mesa_highway"},
	{"id": &"lookout_mesa", "from": &"fire_lookout", "to": &"airfield", "road": &"red_mesa_highway"},
	{"id": &"bay_road", "from": &"main_street", "to": &"kelp_bay_port", "road": &"bay_highway"},
	{"id": &"coast_road", "from": &"kelp_bay_port", "to": &"lighthouse", "road": &"coast_highway"},
]

const DOCK_TOWNS: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"fire_lookout",
	&"desert_rose_motel", &"airfield", &"kelp_bay_port", &"lighthouse",
]

const CARGO: Array[Dictionary] = [
	{"id": "crops", "label": "Crops", "pay": 70, "load": {"supplies": 4}},
	{"id": "ammo", "label": "Ammo crates", "pay": 95, "load": {"ammo": 6}},
	{"id": "gear", "label": "Crafted gear", "pay": 120, "load": {"scrap": 8, "supplies": 2}},
]


static func town_feed(id: StringName) -> StringName:
	for row in SUBSTATIONS:
		if row["id"] == id:
			return id
	for row in REPEATERS:
		if row["id"] == id:
			return row["feed"]
	return &"main_street"


static func nearest_rail(plan: Plan, xz: Vector2) -> Dictionary:
	var best := 0
	var gap := INF
	if plan == null or plan.rail_count() <= 0:
		return {"i": 0, "metres": 0.0, "at": Vector3(xz.x, Places.height_at(xz.x, xz.y), xz.y)}
	for i in plan.rail_count():
		var d := plan.rail_flat(i).distance_squared_to(xz)
		if d < gap:
			gap = d
			best = i
	return {"i": best, "metres": float(best) * plan.rail_step, "at": plan.rail_point(best)}


static func dock_pose(plan: Plan, town: StringName) -> Dictionary:
	var pad := Places.flat([town, 0.0, 0.0])
	var rail := nearest_rail(plan, pad)
	var at: Vector3 = rail["at"]
	var side := Vector3.RIGHT
	if plan and plan.rail_count() > 0:
		side = plan.rail_side(int(rail["i"]))
	var stand := at + side * 7.4
	stand.y = Places.height_at(stand.x, stand.z)
	return {"at": stand, "metres": float(rail["metres"]), "rail": at, "town": town}


static func switch_pose(plan: Plan, town: StringName) -> Dictionary:
	var dock := dock_pose(plan, town)
	var at: Vector3 = dock["rail"]
	var side := Vector3.RIGHT
	if plan and plan.rail_count() > 0:
		side = plan.rail_side(int(nearest_rail(plan, Vector2(at.x, at.z))["i"]))
	var stand := at - side * 4.2
	stand.y = Places.height_at(stand.x, stand.z)
	return {"at": stand, "metres": float(dock["metres"]), "town": town}
