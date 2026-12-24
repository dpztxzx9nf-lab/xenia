extends Node3D
## The red-rock desert and its abandoned airfield, as one region that can be dropped anywhere:
##
##     var desert := DesertAirfield.build_region(world, Vector3(0, 0, -900))
##
## The region is a flat plane, like the first zone. Its middle sits at `origin_offset` in the
## parent's space with up along +Y and north along -Z, so on the planet the parent should
## already be lined up with the local surface. It never touches the world's sky or sun, never
## reads the player, and takes the same shape every time, on a dedicated server too.
##
## The dictionary that comes back holds, with every place in the parent's space:
##   node              this region, already added to the parent
##   connectors        highway ends: {id, transform (-Z leads out), half_width, deck, grade, road_s}
##   atmosphere        plain values to blend the world's light towards (see desert_atmosphere.gd)
##   pois              map markers: {id, title, kind, position, radius, color}
##   vehicle_spawns    {id, label, transform (-Z ahead)}, all with room to pull away
##   zombie_spawns     {id, poi, position, radius, count}
##   roads             {id, half_width, points} for the maps
##   bounds            {rect (x and z), aabb, playable} around all of it
##   navigation        {source_group, aabb, agent_radius, agent_height, agent_max_climb,
##                      agent_max_slope}: what a navigation bake needs
##   is_paved          Callable(global position) -> bool, for the buggy
##   height_at         Callable(x, z in the region) -> height in the region

const Builder := preload("res://scripts/regions/desert_airfield/desert_props.gd")
const Land := preload("res://scripts/regions/desert_airfield/desert_land.gd")
const Roadside := preload("res://scripts/regions/desert_airfield/desert_roadside.gd")
const Motel := preload("res://scripts/regions/desert_airfield/desert_motel.gd")
const Airstrip := preload("res://scripts/regions/desert_airfield/desert_airstrip.gd")
const Atmosphere := preload("res://scripts/regions/desert_airfield/desert_atmosphere.gd")

const ID := "desert_airfield"
const TITLE := "Red Mesa"
const NAV_GROUP := "nav_desert_airfield"
const TALLEST := 90.0

const POIS := [
	{"id": "desert_canyon", "title": "Redwall Canyon", "kind": "landmark", "at": Vector2(-215, 34), "radius": 90.0, "color": Color("C4633B")},
	{"id": "desert_motel", "title": "Desert Rose Motel", "kind": "loot", "at": Vector2(98, -116), "radius": 48.0, "color": Color("D98A74")},
	{"id": "desert_diner", "title": "Roadside Diner", "kind": "loot", "at": Vector2(44, -108), "radius": 16.0, "color": Color("4F8C88")},
	{"id": "desert_gas", "title": "Desert Rose Gas", "kind": "vehicle", "at": Vector2(84, -86), "radius": 14.0, "color": Color("D29C34")},
	{"id": "desert_hangar", "title": "Hangar 4", "kind": "loot", "at": Vector2(120, 34), "radius": 30.0, "color": Color("8E9088")},
	{"id": "desert_tower", "title": "Control Tower", "kind": "lookout", "at": Vector2(30, 38), "radius": 12.0, "color": Color("D8D1C0")},
	{"id": "desert_radar", "title": "Radar Dish", "kind": "landmark", "at": Vector2(-44, 66), "radius": 16.0, "color": Color("A79A88")},
	{"id": "desert_runway", "title": "Red Mesa Airstrip", "kind": "airfield", "at": Vector2(135, 150), "radius": 120.0, "color": Color("B7A793")},
	{"id": "desert_gate", "title": "Perimeter Gate", "kind": "checkpoint", "at": Vector2(60, -16), "radius": 14.0, "color": Color("66694A")},
	{"id": "desert_arch", "title": "Window Arch", "kind": "landmark", "at": Vector2(-21, -119), "radius": 26.0, "color": Color("C4633B")},
]
## Places to park a vehicle, and which way it faces in degrees (0 is north).
const PARKING := [
	{"id": "desert_canyon_turnout", "label": "Canyon turnout", "turnout": 0},
	{"id": "desert_gas", "label": "Desert Rose Gas", "at": Vector2(80.0, -79.5), "yaw": -90.0},
	{"id": "desert_motel", "label": "Desert Rose Motel", "at": Vector2(92.3, -126.6), "yaw": 180.0},
	{"id": "desert_apron", "label": "Airfield apron", "at": Vector2(110.0, 72.0), "yaw": -90.0},
	{"id": "desert_hangar", "label": "Hangar 4", "at": Vector2(121.0, 36.0), "yaw": 180.0},
]
const PACKS := [
	{"id": "motel_court", "poi": "desert_motel", "at": Vector2(108, -118), "radius": 7.0, "count": 6},
	{"id": "motel_drive", "poi": "desert_motel", "at": Vector2(116, -88), "radius": 6.0, "count": 4},
	{"id": "diner_front", "poi": "desert_diner", "at": Vector2(42, -98), "radius": 6.0, "count": 4},
	{"id": "gate", "poi": "desert_gate", "at": Vector2(60, 6), "radius": 7.0, "count": 5},
	{"id": "hangar_floor", "poi": "desert_hangar", "at": Vector2(119, 24), "radius": 5.0, "count": 8},
	{"id": "apron", "poi": "desert_hangar", "at": Vector2(118, 86), "radius": 10.0, "count": 6},
	{"id": "tower_foot", "poi": "desert_tower", "at": Vector2(42, 42), "radius": 5.0, "count": 4},
	{"id": "radar", "poi": "desert_radar", "at": Vector2(-30, 78), "radius": 6.0, "count": 4},
	{"id": "runway_east", "poi": "desert_runway", "at": Vector2(250, 150), "radius": 11.0, "count": 6},
	{"id": "runway_west", "poi": "desert_runway", "at": Vector2(10, 150), "radius": 11.0, "count": 5},
	{"id": "arch", "poi": "desert_arch", "at": Vector2(-20, -100), "radius": 6.0, "count": 3},
]

var land: Land


static func build_region(parent: Node3D, origin_offset: Vector3 = Vector3.ZERO) -> Dictionary:
	return build_region_with(parent, origin_offset, DisplayServer.get_name() != "headless")


## The same, choosing whether anything is drawn. Solids and data never depend on it.
static func build_region_with(parent: Node3D, origin_offset: Vector3, visuals: bool) -> Dictionary:
	var region = new()
	region.name = "DesertAirfield"
	region.position = origin_offset
	region._build(visuals)
	parent.add_child(region)
	return region.describe()


func _build(visuals: bool) -> void:
	var ground := _part("Land", Builder.new(), visuals)
	land = Land.new(ground)
	land.build()
	ground.finish()
	var side: Roadside = _part("Roadside", Roadside.new(), visuals)
	side.build_roadside(land)
	side.finish()
	var motel: Motel = _part("Motel", Motel.new(), visuals)
	motel.build_motel()
	motel.finish()
	var field: Airstrip = _part("Airstrip", Airstrip.new(), visuals)
	field.build_airstrip(land.height_at)
	field.finish()
	for part in get_children():
		for body in part.get_children():
			if body is StaticBody3D:
				body.add_to_group(NAV_GROUP)


func _part(named: String, part: Builder, visuals: bool) -> Builder:
	part.name = named
	part.visuals = visuals
	add_child(part)
	return part


func describe() -> Dictionary:
	var box := AABB(position + Vector3(-Land.HALF.x, -8.0, -Land.HALF.y), Vector3(Land.HALF.x * 2.0, TALLEST + 8.0, Land.HALF.y * 2.0))
	return {
		"id": ID, "title": TITLE, "node": self,
		"connectors": connectors(), "atmosphere": Atmosphere.config(),
		"pois": _placed(POIS), "vehicle_spawns": vehicle_spawns(), "zombie_spawns": _placed(PACKS),
		"roads": _road_lines(),
		"bounds": {
			"rect": Rect2(Vector2(position.x, position.z) - Land.HALF, Land.HALF * 2.0), "aabb": box,
			"playable": Rect2(Vector2(position.x, position.z) + Vector2(-420, -205), Vector2(840, 425)),
		},
		"navigation": {
			"source_group": NAV_GROUP, "aabb": box, "agent_radius": 0.4, "agent_height": 1.8, "agent_max_climb": 0.1, "agent_max_slope": 42.0,
		},
		"is_paved": is_paved, "height_at": height_at,
	}


func height_at(x: float, z: float) -> float:
	return land.height_at(x, z)


func is_paved(at: Vector3) -> bool:
	var spot := to_local(at)
	return land.on_deck(Vector2(spot.x, spot.z))


## Both ends of the highway. Each frame stands on the middle of the deck and faces out of the
## region with -Z, so the next road's first piece lines up with it as it is.
func connectors() -> Array[Dictionary]:
	var road := land.highway
	var out: Array[Dictionary] = []
	for end: Array in [["west", 0.0, PI], ["east", road.length, 0.0]]:
		var frame := road.frame(end[1], Land.DECK)
		frame.basis = frame.basis * Basis(Vector3.UP, end[2])
		frame.origin += position
		out.append({
			"id": end[0], "transform": frame, "half_width": Land.HIGHWAY, "lane_line": Land.HIGHWAY - 1.55, "verge": Land.VERGE,
			"deck": Land.DECK, "grade": road.height(minf(end[1] + 1.0, road.length)) - road.height(maxf(end[1] - 1.0, 0.0)), "road_s": end[1],
		})
	return out


func vehicle_spawns() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one: Dictionary in PARKING:
		var spot: Vector2
		var yaw := 0.0
		if one.has("turnout"):
			spot = land.turnout(one["turnout"])
			var ahead := land.highway.at(Land.TURNOUTS[one["turnout"]][0]).x
			yaw = atan2(-ahead.x, -ahead.y)
		else:
			spot = one["at"]
			yaw = deg_to_rad(one["yaw"])
		out.append({
			"id": one["id"], "label": one["label"],
			"transform": Transform3D(Basis(Vector3.UP, yaw), position + Vector3(spot.x, land.height_at(spot.x, spot.y), spot.y)),
		})
	return out


func _placed(places: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one: Dictionary in places:
		var copy := one.duplicate()
		var spot: Vector2 = one["at"]
		copy.erase("at")
		copy["position"] = position + Vector3(spot.x, land.height_at(spot.x, spot.y), spot.y)
		out.append(copy)
	return out


func _road_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for road in land.roads:
		var points := PackedVector3Array()
		var count := ceili(road.length / 10.0)
		for i in count + 1:
			var s := road.length * i / count
			var where := road.at(s).origin
			points.append(position + Vector3(where.x, road.height(s) + Land.DECK, where.y))
		out.append({"id": road.label, "half_width": road.half, "points": points})
	return out
