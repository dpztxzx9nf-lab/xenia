extends Node3D
## The Coastal Harbor & Industrial Docks region, ready to be placed anywhere:
##
##   const Harbor := preload("res://scripts/regions/coastal_harbor/coastal_harbor_region.gd")
##   var region := Harbor.build_region(world, Vector3(0, 0, 1000))
##
## Region space is in metres with north at -Z. The highway comes in at the middle of the north
## edge and leaves at the south edge, both level at y = 0, so regions can be laid end to end.
## Everything in the result is in the parent's space and is ready before the parent is in the
## tree. A headless server builds the same solids and skips everything that is only seen.

const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")
const Props := preload("res://scripts/regions/coastal_harbor/coastal_props.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")
const Cliffs := preload("res://scripts/regions/coastal_harbor/coastal_cliffs.gd")
const Port := preload("res://scripts/regions/coastal_harbor/coastal_port.gd")
const Headland := preload("res://scripts/regions/coastal_harbor/coastal_headland.gd")
const Atmosphere := preload("res://scripts/regions/coastal_harbor/coastal_atmosphere.gd")

const ID := "coastal_harbor"
const VERSION := 1
const NAV := "res://scripts/regions/coastal_harbor/coastal_nav.scn"
const MARK := 0.05  # Spawn points sit this far above the ground.

## Map markers: id, label, kind, x, z, height above the ground, radius, colour, hero.
const POIS: Array = [
	["container_port", "KELP BAY PORT", "industrial", -16.0, 12.0, 0.0, 95.0, Color("c4632c"), true],
	["lighthouse", "KELP HEAD LIGHT", "landmark", -98.0, 292.0, 0.0, 42.0, Color("d9d7cc"), true],
	["freighter", "BRINE QUEEN", "wreck", 24.0, 184.0, 7.0, 58.0, Color("83392c"), true],
	["overlook", "CLIFF OVERLOOK", "scenic", 2.0, -327.0, 0.0, 26.0, Color("6f8f78"), false],
	["shed_4", "SHED 4", "interior", 40.0, -46.0, 0.0, 24.0, Color("7f949b"), false],
	["port_gate", "PORT GATE", "gate", 82.0, 13.0, 0.0, 22.0, Color("2d4d5c"), false],
	["salvage_beach", "SALVAGE BEACH", "beach", 92.0, 162.0, 0.0, 30.0, Color("8b7c58"), false],
]
## Where a car can wait: id, label, x, z and yaw in degrees. Yaw 0 faces north.
const PARKING: Array = [
	["overlook_a", "OVERLOOK", -1.8, -342.2, 90.0], ["overlook_b", "OVERLOOK", -1.8, -320.6, 90.0], ["port_gate", "PORT GATE", 88.0, 20.5, -90.0],
	["truck_park", "TRUCK PARK", 42.2, 53.0, 0.0], ["shed_4", "SHED 4", 19.0, -58.0, 180.0], ["quay", "QUAY", -46.0, 72.0, 0.0],
	["lighthouse", "LIGHTHOUSE", -66.0, 296.0, -90.0], ["beach_track", "BEACH TRACK", 101.6, 135.5, 139.0],
]
## Zombie packs: place, x, z, how far they spread and how many.
const PACKS: Array = [
	["stacks_west", -24.5, 30.0, 13.0, 5], ["stacks_east", -7.6, -14.0, 14.0, 5], ["quay", -61.0, -20.0, 13.0, 4], ["shed_4", 37.0, -40.0, 8.0, 5],
	["truck_park", 40.0, 72.0, 13.0, 5], ["port_gate", 80.0, 13.0, 9.0, 3], ["freighter", 0.0, 0.0, 0.0, 6], ["salvage_beach", 90.0, 164.0, 14.0, 5],
	["overlook", 4.0, -326.0, 12.0, 4], ["lighthouse", -86.0, 290.0, 12.0, 4], ["north_woods", 92.0, -410.0, 16.0, 4], ["cove_woods", 152.0, 196.0, 14.0, 4], ["south_woods", 92.0, 418.0, 14.0, 4],
]
## The freighter's pack stands on her deck, in the ship's own space.
const DECK_SPOTS: Array[Vector3] = [Vector3(33, 0, 2), Vector3(17, 0, 7), Vector3(1, 0, -6.9), Vector3(-14.6, 0, 7), Vector3(-30.6, 0, -3), Vector3(-30.6, 0, 3.6)]
const ARRIVALS: Array = [["north_road", 55.4, -482.0, 180.0], ["overlook", 6.0, -345.0, 180.0], ["port_gate", 92.0, 7.0, 90.0], ["lighthouse", -76.0, 296.0, 90.0], ["south_road", 64.6, 482.0, 0.0]]

var land: Layout
var details: Dictionary = {}  # What build_region() returned.
var stats: Dictionary = {}


## Builds the region under `parent` and says where everything is. `options` may hold:
##   visuals: bool, to force the looks on or off. By default a headless server skips them.
##   bounds: bool, false to leave out the walls along the region's edges.
static func build_region(parent: Node3D, origin_offset: Vector3 = Vector3.ZERO, options: Dictionary = {}) -> Dictionary:
	var region: Node3D = load("res://scripts/regions/coastal_harbor/coastal_harbor_region.gd").new()
	region.name = "CoastalHarbor"
	region.position = origin_offset
	region._raise(bool(options.get("visuals", DisplayServer.get_name() != "headless")), bool(options.get("bounds", true)))
	parent.add_child(region)
	return region.details


func _raise(visuals: bool, bounds: bool) -> void:
	var began := Time.get_ticks_usec()
	land = Layout.new()
	var kit := Kit.new(self, visuals)
	var props := Props.new(kit)
	var cliffs := Cliffs.new(props, land)
	cliffs.build()
	Port.new(props, land).build()
	Headland.new(props, land).build()
	kit.finish()
	if bounds:
		_bounds()
	if ResourceLoader.exists(NAV):
		add_child(load(NAV).instantiate())
	details = _describe()
	stats = {"build_ms": (Time.get_ticks_usec() - began) / 1000.0, "visuals": visuals, "trees": cliffs.trees, "columns": cliffs.pillars, "guardrail_spans": cliffs.rails, "lamps": kit.lamps}


## Invisible walls where the visible ones could be beaten: out in the water, behind the last
## ridge and along both ends beside the road. They have bodies of their own, so a streamer can
## free the "north" or "south" one when another region is joined on there.
func _bounds() -> void:
	const LOW := Layout.SEA - 8.0
	const TALL := 150.0
	var middle := LOW + TALL * 0.5
	var sea := _bound("sea")
	var line := land.sea_wall()
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		_slab(sea, Vector3((from.x + to.x) * 0.5, LOW + 35.0, (from.y + to.y) * 0.5), Vector3(0.8, 70.0, from.distance_to(to) + 0.8), atan2(to.x - from.x, to.y - from.y))
	_slab(_bound("east"), Vector3(Layout.EAST - 1.5, middle, 0), Vector3(1.0, TALL, Layout.HALF * 2.0), 0.0)
	for end: Array in [["north", -Layout.HALF + 0.5], ["south", Layout.HALF - 0.5]]:
		var body := _bound(end[0])
		# The way through is as wide as the highway and both verges.
		var left := 60.0 - 14.0
		var right := 60.0 + 14.0
		_slab(body, Vector3((Layout.WEST + left) * 0.5, middle, end[1]), Vector3(left - Layout.WEST, TALL, 1.0), 0.0)
		_slab(body, Vector3((right + Layout.EAST) * 0.5, middle, end[1]), Vector3(Layout.EAST - right, TALL, 1.0), 0.0)


func _bound(side: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Bounds_" + side
	body.add_to_group("region_bounds")
	add_child(body)
	return body


func _slab(body: StaticBody3D, middle: Vector3, size: Vector3, yaw: float) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.transform = Transform3D(Basis(Vector3.UP, yaw), middle)
	body.add_child(shape)


# What a streamer needs to know

func _on_ground(x: float, z: float, yaw := 0.0, lift := MARK) -> Transform3D:
	return transform * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, land.height_at(x, z) + lift, z))


func _describe() -> Dictionary:
	var entry := transform * Transform3D(Basis(Vector3.UP, PI), Vector3(60, Layout.DECK, -Layout.HALF))
	var leave := transform * Transform3D(Basis(Vector3.UP, PI), Vector3(60, Layout.DECK, Layout.HALF))
	var pois: Array[Dictionary] = []
	for poi: Array in POIS:
		pois.append({"id": poi[0], "label": poi[1], "kind": poi[2], "position": _on_ground(poi[3], poi[4], 0.0, poi[5]).origin, "radius": poi[6], "color": poi[7], "hero": poi[8]})
	var cars: Array[Dictionary] = []
	for spot: Array in PARKING:
		var place := _on_ground(spot[2], spot[3], spot[4])
		# A car leans with the ground it stands on.
		var up := land.ground_plane(spot[2], spot[3]).normal
		place.basis = Basis(Quaternion(Vector3.UP, up)) * place.basis
		cars.append({"id": spot[0], "label": spot[1], "transform": place, "position": place.origin, "yaw": deg_to_rad(spot[4])})
	var arrivals: Array[Dictionary] = []
	for spot: Array in ARRIVALS:
		arrivals.append({"id": spot[0], "transform": _on_ground(spot[1], spot[2], spot[3])})
	var roads: Array[Dictionary] = []
	for route in land.routes:
		var line := PackedVector3Array()
		for i in route.points.size():
			line.append(transform * (route.points[i] + Vector3(0, Layout.DECK, 0)))
		roads.append({"label": route.label, "points": line, "half_width": route.half, "verge": route.verge, "lanes": 2, "length": route.length, "max_grade": _steepest(route)})
	var from := transform * Vector3(Layout.WEST, 0, -Layout.HALF)
	return {
		"id": ID, "version": VERSION, "label": "Coastal Harbor", "root": self,
		# -Z of each connector points south, the way a car on the entry side would drive in.
		"entry": entry, "exit": leave,
		"connectors": [
			{"id": "north", "transform": entry, "road": "COAST HIGHWAY", "half_width": Layout.HIGHWAY, "verge": Layout.VERGE, "lanes": 2, "lane_offset": 1.9, "grade": 0.0, "bounds": "Bounds_north"},
			{"id": "south", "transform": leave, "road": "COAST HIGHWAY", "half_width": Layout.HIGHWAY, "verge": Layout.VERGE, "lanes": 2, "lane_offset": 1.9, "grade": 0.0, "bounds": "Bounds_south"},
		],
		"atmosphere": Atmosphere.CONFIG.duplicate(true),
		"roads": roads,
		"pois": pois,
		"vehicle_spawns": cars,
		"zombie_spawns": _packs(),
		"player_spawns": arrivals,
		"bounds": AABB(from + Vector3(0, Layout.SEA - 8.0, 0), Vector3(Layout.EAST - Layout.WEST, 120.0, Layout.HALF * 2.0)),
		"map_rect": Rect2(from.x, from.z, Layout.EAST - Layout.WEST, Layout.HALF * 2.0),
		"shoreline": _shoreline(),
		"sea_level": position.y + Layout.SEA,
		# The port and the sea lie below the connectors, so whatever ground the world already
		# has there must be cut away down to this height under `map_rect`.
		"lowest_floor": position.y + Layout.WADE,
		"nav": {"ready": ResourceLoader.exists(NAV), "scene": NAV, "cell_size": 0.25, "agent_radius": 0.5, "agent_height": 2.0},
	}


static func _steepest(route: Layout.Route) -> float:
	var most := 0.0
	for i in route.points.size() - 1:
		var step := route.points[i + 1] - route.points[i]
		most = maxf(most, absf(step.y) / Vector2(step.x, step.z).length())
	return most


func _shoreline() -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in range(0, land.shore.size(), 4):
		if absf(land.shore[i].y) <= Layout.HALF:
			line.append(land.shore[i] + Vector2(position.x, position.z))
	return line


## Each pack has a middle, a spread and a count, and one checked place to stand for each zombie.
func _packs() -> Array[Dictionary]:
	var packs: Array[Dictionary] = []
	for pack: Array in PACKS:
		var spots := PackedVector3Array()
		if pack[0] == "freighter":
			for spot in DECK_SPOTS:
				spots.append(transform * (Layout.ship_place() * spot + Vector3(0, MARK, 0)))
		else:
			for spot: Vector2 in STANDS[pack[0]]:
				spots.append(_on_ground(spot.x, spot.y).origin)
		var middle := spots[0] if pack[0] == "freighter" else _on_ground(pack[1], pack[2]).origin
		packs.append({"id": pack[0], "position": middle, "spread": pack[3], "count": pack[4], "points": spots})
	return packs


const STANDS := {
	"stacks_west": [Vector2(-24.5, 22), Vector2(-23.0, 30), Vector2(-26.0, 36), Vector2(-22.4, 58), Vector2(-26.5, 66)],
	"stacks_east": [Vector2(-7.5, -8), Vector2(-9.0, -22), Vector2(-6.0, -28), Vector2(-7.0, 2), Vector2(-8.4, -52)],
	"quay": [Vector2(-61, -14), Vector2(-66, -24), Vector2(-56, -30), Vector2(-62, 34)],
	"shed_4": [Vector2(34, -30), Vector2(44, -34), Vector2(33, -50), Vector2(47, -48), Vector2(30, -56)],
	"truck_park": [Vector2(42, 74), Vector2(36, 80), Vector2(54, 82), Vector2(22, 66), Vector2(39, 92)],
	"port_gate": [Vector2(76, 6), Vector2(82, 19), Vector2(90, 11)],
	"salvage_beach": [Vector2(88, 162), Vector2(94, 168), Vector2(98, 172), Vector2(88, 180), Vector2(100, 154)],
	"overlook": [Vector2(4, -346), Vector2(8, -330), Vector2(5, -316), Vector2(7, -306)],
	"lighthouse": [Vector2(-90, 296), Vector2(-79.5, 293), Vector2(-104, 284), Vector2(-66, 284)],
	"north_woods": [Vector2(88, -414), Vector2(97, -402), Vector2(103, -418), Vector2(84, -400)],
	"cove_woods": [Vector2(150, 192), Vector2(158, 204), Vector2(146, 206), Vector2(162, 188)],
	"south_woods": [Vector2(90, 414), Vector2(97, 424), Vector2(86, 428), Vector2(101, 408)],
}


# The same questions the live zone answers, in region space unless they take a Vector3

func on_deck(spot: Vector2) -> bool:
	return land.on_deck(spot)


func height_at(x: float, z: float) -> float:
	return land.height_at(x, z)


func ground_plane(x: float, z: float) -> Plane:
	return land.ground_plane(x, z)


func footstep_surface(spot: Vector3) -> String:
	var local := to_local(spot)
	var soil := land.soil_at(local.x, local.z)
	if on_deck(Vector2(local.x, local.z)) or soil < Layout.SEA + 3.0:
		return "dirt"
	return "grass"


## The nearest place on a road for anyone who ends up somewhere they cannot leave, in world space.
func rescue_spot(spot: Vector3) -> Vector3:
	var local := to_local(spot)
	var flat := Vector2(local.x, local.z)
	var best := INF
	var found := Vector3.ZERO
	for route in land.routes:
		var place := route.at(route.nearest(flat) * route.spacing())
		var gap := flat.distance_squared_to(Vector2(place.origin.x, place.origin.z))
		if gap < best:
			best = gap
			found = place.origin
	return to_global(found + Vector3(0, 0.1, 0))
