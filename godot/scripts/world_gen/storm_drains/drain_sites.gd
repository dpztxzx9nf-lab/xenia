extends RefCounted
## Where the storm-drain tunnels lie and what shape they are. The footing under the player,
## the dedicated server, the maps and the tunnels themselves all ask here, so they agree.
##
## One network joins every street grate and culvert of poi_interior_sites.gd. The landmarks are
## kilometres apart, so it is built at a walkable scale: each landmark has a landing at the end
## of its own branch, in the direction it lies in on the map, and the shaft between a landing
## and its street is a transition. All of it lies far under empty country in the valley, away
## from every bunker.
##
## Places in here are in the network's own space: metres from the middle of the central
## junction, y over the walkways, with north towards -z as in the world.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Openings := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")

## The middle of the central junction, in world metres.
const HUB := Vector3(2000.0, 40.0, 1000.0)

const HALF := 2.6  # Half the width of a tunnel.
const SPRING := 2.1  # The walls are upright this far, and arched from there on.
const CROWN := 3.6
const FACETS := 8
## The water runs in a trough with sloping sides, so nobody catches a foot on it.
const TROUGH := 0.8
const LIP := 0.5
const DEEP := 0.28
const RIM := TROUGH + LIP
const TRAY_FROM := 1.0  # From the end of a tunnel to where its trough begins,
const TRAY_RAMP := 0.9  # and how long that takes to reach its depth.
const WALL := 4.0  # The walls of a chamber.
const DOME := 1.5  # Its vault over that.
const SHAFT_TOP := 9.0
const SHAFT := Vector3(1.5, 2.7, 1.3)  # The mouth of a ladder shaft and how deep it is.
const NICHE := Vector3(1.6, 2.05, 1.0)
const GRIP := 0.45  # Places this near to a wall's inside still count as in here.

## Chambers. Junctions join tunnels, landings have the ladders of a landmark.
const ROOMS: Dictionary[StringName, Dictionary] = {
	&"central": {"at": Vector2(0, 0), "half": 7.0, "name": "CENTRAL JUNCTION"},
	&"north": {"at": Vector2(0, -64), "half": 6.0, "name": "NORTH JUNCTION"},
	&"east": {"at": Vector2(64, 0), "half": 6.0, "name": "EAST JUNCTION"},
	&"south": {"at": Vector2(0, 64), "half": 6.0, "name": "SOUTH JUNCTION"},
	&"overflow": {"at": Vector2(64, 64), "half": 6.0, "name": "OVERFLOW CHAMBER"},
	&"main_street": {"at": Vector2(-60, 0), "half": 5.0, "name": "MAIN TOWN"},
	&"camp": {"at": Vector2(-54, -64), "half": 5.0, "name": "TRAIL CAMP"},
	&"timber_lodge": {"at": Vector2(0, -120), "half": 5.0, "name": "TIMBER"},
	&"fire_lookout": {"at": Vector2(54, -64), "half": 5.0, "name": "LOOKOUT"},
	&"airfield": {"at": Vector2(124, 0), "half": 5.0, "name": "AIRFIELD"},
	&"desert_rose_motel": {"at": Vector2(120, 64), "half": 5.0, "name": "MOTEL"},
	&"kelp_bay_port": {"at": Vector2(-56, 64), "half": 5.0, "name": "PORT"},
	&"lighthouse": {"at": Vector2(0, 120), "half": 5.0, "name": "LIGHTHOUSE"},
}
## Tunnels between chambers, first to last always towards +x or +z. "dark" ones have no lamps
## but at their ends. "niches" are [metres along, side].
const LINKS: Array[Dictionary] = [
	{"from": &"main_street", "to": &"central", "dark": false, "niches": [[24.0, 1.0]]},
	{"from": &"central", "to": &"east", "dark": false, "niches": []},
	{"from": &"east", "to": &"airfield", "dark": true, "niches": [[25.0, -1.0]]},
	{"from": &"north", "to": &"central", "dark": false, "niches": []},
	{"from": &"camp", "to": &"north", "dark": true, "niches": []},
	{"from": &"north", "to": &"fire_lookout", "dark": false, "niches": [[21.0, 1.0]]},
	{"from": &"timber_lodge", "to": &"north", "dark": true, "niches": []},
	{"from": &"central", "to": &"south", "dark": false, "niches": []},
	{"from": &"kelp_bay_port", "to": &"south", "dark": false, "niches": [[22.0, -1.0]]},
	{"from": &"south", "to": &"lighthouse", "dark": true, "niches": []},
	{"from": &"south", "to": &"overflow", "dark": true, "niches": [[26.0, 1.0]]},
	{"from": &"east", "to": &"overflow", "dark": true, "niches": []},
	{"from": &"overflow", "to": &"desert_rose_motel", "dark": false, "niches": []},
]
const WAYS: Array[Vector2] = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
## Where people may be is inside of this.
const BOUNDS := Rect2(-68, -128, 200, 256)
const LOWEST := -8.0
const HIGHEST := 9.5

static var _runs: Array[Dictionary] = []
static var _entrances: Array[Dictionary] = []
static var _streets: Array[Transform3D] = []


# The network

## Every tunnel as {from, to, a, b, way, long, dark, niches}: a and b are where it leaves the
## one chamber and enters the other.
static func runs() -> Array[Dictionary]:
	if _runs.is_empty():
		for link in LINKS:
			var from := ROOMS[link["from"]]
			var to := ROOMS[link["to"]]
			var way: Vector2 = ((to["at"] as Vector2) - from["at"]).normalized()
			var a: Vector2 = from["at"] + way * float(from["half"])
			var b: Vector2 = to["at"] - way * float(to["half"])
			var along := Vector3(way.x, 0, way.y)
			var frame := Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along), Vector3(a.x, 0, a.y))
			_runs.append({"from": link["from"], "to": link["to"], "a": a, "b": b, "way": way, "long": a.distance_to(b), "dark": link["dark"], "niches": link["niches"], "frame": frame, "inverse": frame.affine_inverse()})
	return _runs


## A tunnel's own space: +z along it from its first end, y up from the walkways.
static func frame_of(run: Dictionary) -> Transform3D:
	return run["frame"]


## The chamber across the tunnel that leaves this one in this direction, or nothing.
static func neighbour(room: StringName, way: Vector2) -> StringName:
	for run in runs():
		if run["from"] == room and run["way"].is_equal_approx(way):
			return run["to"]
		if run["to"] == room and run["way"].is_equal_approx(-way):
			return run["from"]
	return &""


## The chambers from one to another by the shortest way, both ends included.
static func route(from: StringName, to: StringName) -> Array[StringName]:
	var gone: Dictionary[StringName, float] = {from: 0.0}
	var came: Dictionary[StringName, StringName] = {}
	var open: Array[StringName] = [from]
	while not open.is_empty():
		open.sort_custom(func(a: StringName, b: StringName) -> bool: return gone[a] < gone[b])
		var here: StringName = open.pop_front()
		for way in WAYS:
			var next := neighbour(here, way)
			if next == &"":
				continue
			var far: float = gone[here] + (ROOMS[here]["at"] as Vector2).distance_to(ROOMS[next]["at"])
			if far < gone.get(next, INF):
				gone[next] = far
				came[next] = here
				if next not in open:
					open.append(next)
	var found: Array[StringName] = []
	if not gone.has(to):
		return found
	var at := to
	while at != from:
		found.push_front(at)
		at = came[at]
	found.push_front(from)
	return found


## The landmarks that are nearest through the mouth of a chamber on this side.
static func reached_by(room: StringName, way: Vector2) -> Array[StringName]:
	var next := neighbour(room, way)
	var found: Array[StringName] = []
	for id in ROOMS:
		if next != &"" and id != room and is_landing(id) and route(room, id)[1] == next:
			found.append(id)
	return found


static func is_landing(room: StringName) -> bool:
	return Places.PLACES.has(room)


# The ways in and out

## Every street grate, then every culvert, as they are numbered everywhere:
## {id, pad, kind, name, room, wall (the way its ladder's wall lies)}.
static func entrances() -> Array[Dictionary]:
	if _entrances.is_empty():
		var used: Dictionary[StringName, int] = {}
		for kind: StringName in [&"grate", &"culvert"]:
			for row: Array in (Openings.GRATES if kind == &"grate" else Openings.CULVERTS):
				var pad: StringName = row[0]
				var number: int = used.get(pad, 0)
				used[pad] = number + 1
				_entrances.append({"id": "%s_%d" % [pad, number], "pad": pad, "kind": kind, "row": row, "name": Places.place_name(pad), "wall": _free_walls(pad)[number]})
	return _entrances


# Opposite the tunnel first, then the two sides.
static func _free_walls(room: StringName) -> Array[Vector2]:
	var mouth := Vector2.ZERO
	for way in WAYS:
		if neighbour(room, way) != &"":
			mouth = way
	var found: Array[Vector2] = [-mouth, mouth.orthogonal(), -mouth.orthogonal()]
	return found


## The foot of an entrance's ladder in the network's space. +z looks back into the chamber.
static func ladder_of(i: int) -> Transform3D:
	var entrance := entrances()[i]
	var room := ROOMS[entrance["pad"]]
	var out: Vector2 = entrance["wall"]
	var at: Vector2 = room["at"] + out * (float(room["half"]) + SHAFT.z)
	return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(at.x, 0, at.y))


## Where someone who comes down it stands, in world metres, and which way they then look.
static func landing_of(i: int) -> Transform3D:
	var foot := ladder_of(i)
	return Transform3D(foot.basis, HUB + foot * Vector3(0, 0.03, SHAFT.z + 1.1))


## Where its grate or culvert is in the street, turned as that is. In world metres.
static func street_of(i: int) -> Transform3D:
	if _streets.is_empty():
		for entrance in entrances():
			var row: Array = entrance["row"]
			_streets.append(Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Places.stand([row[0], row[1], row[2]])))
	return _streets[i]


## The places beside it to climb out at, the best one first. In world metres.
static func exits_of(i: int) -> Array[Vector3]:
	var street := street_of(i)
	var found: Array[Vector3] = []
	var culvert: bool = entrances()[i]["kind"] == &"culvert"
	for k: int in [0, 1, -1, 2, -2, 3, -3, 4]:
		var out := street.basis * (Basis(Vector3.UP, k * PI * 0.25) * Vector3(0, 0, 1.75 if culvert else 1.25))
		var at := street.origin + out
		found.append(Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z))
	return found


## What an entrance is called, told apart from others at the same landmark.
static func title_of(i: int) -> String:
	var mine := entrances()[i]
	var same := entrances().filter(func(row: Dictionary) -> bool: return row["pad"] == mine["pad"])
	if same.size() == 1:
		return mine["name"]
	if mine["kind"] == &"culvert":
		return "%s Culvert" % mine["name"]
	var streets := same.filter(func(row: Dictionary) -> bool: return row["kind"] == &"grate")
	if streets.size() == 1:
		return "%s Street" % mine["name"]
	return "%s %s Street" % [mine["name"], "North" if mine["row"][2] < 0.0 else "South"]


# Whether something is in here, and what is under its feet

static func into(spot: Vector3) -> Vector3:
	return spot - HUB


static func _tall(at: Vector3) -> bool:
	return at.y > LOWEST and at.y < HIGHEST and BOUNDS.has_point(Vector2(at.x, at.z))


## The chamber or the tunnel at a place in world metres, as {room} or {run, at (in its frame)}.
static func where(spot: Vector3) -> Dictionary:
	var at := into(spot)
	if not _tall(at):
		return {}
	var flat := Vector2(at.x, at.z)
	for id in ROOMS:
		var off: Vector2 = (flat - ROOMS[id]["at"]).abs()
		if maxf(off.x, off.y) <= float(ROOMS[id]["half"]):
			return {"room": id}
	for run in runs():
		var off: Vector2 = flat - run["a"]
		var along: float = off.dot(run["way"])
		if along < 0.0 or along > run["long"]:
			continue
		var here: Vector3 = run["inverse"] * at
		if absf(here.x) <= HALF + GRIP:
			return {"run": run, "at": here}
		for niche: Array in run["niches"]:
			if absf(along - niche[0]) <= NICHE.x * 0.5 + GRIP and here.x * niche[1] > 0.0 and absf(here.x) <= HALF + NICHE.z + GRIP:
				return {"run": run, "at": here}
	# The foot of a shaft, or a little way into a wall.
	for id in ROOMS:
		var off: Vector2 = (flat - ROOMS[id]["at"]).abs()
		var reach: float = float(ROOMS[id]["half"]) + (SHAFT.z if is_landing(id) else 0.0) + GRIP
		if maxf(off.x, off.y) <= reach:
			return {"room": id}
	return {}


static func inside(spot: Vector3) -> bool:
	return not where(spot).is_empty()


## The floor under a place in world metres. Its normal is zero where there is only the land.
static func footing(spot: Vector3) -> Plane:
	var here := where(spot)
	if here.is_empty():
		return Plane()
	var level := Plane(Vector3.UP, HUB)
	if here.has("room"):
		return level
	var at: Vector3 = here["at"]
	var across := (RIM - absf(at.x)) / LIP
	var near := (at.z - TRAY_FROM) / TRAY_RAMP
	var far: float = (here["run"]["long"] - TRAY_FROM - at.z) / TRAY_RAMP
	var least := minf(across, minf(near, far))
	if least <= 0.0:
		return level
	if least >= 1.0:
		return Plane(Vector3.UP, HUB - Vector3.UP * DEEP)
	# On one of the slopes that lead down into the water.
	var fall := Vector3(-signf(at.x) * DEEP / LIP, 0, 0)
	if near <= across and near <= far:
		fall = Vector3(0, 0, DEEP / TRAY_RAMP)
	elif far <= across:
		fall = Vector3(0, 0, -DEEP / TRAY_RAMP)
	var frame := frame_of(here["run"])
	return Plane(frame.basis * (fall + Vector3.UP).normalized(), HUB + frame * Vector3(at.x, -DEEP * least, at.z))


# Zombies

## Where they lie in the dark stretches: [tunnel, metres along, side, yaw degrees].
const BEDS: Array[Array] = [
	[2, 15.0, 1.0, 20.0], [2, 34.0, -1.0, 200.0], [4, 20.0, -1.0, 70.0], [6, 24.0, 1.0, 310.0],
	[9, 22.0, -1.0, 140.0], [10, 16.0, 1.0, 250.0], [10, 36.0, -1.0, 30.0], [11, 26.0, 1.0, 180.0],
]


static func bed_of(k: int) -> Transform3D:
	var bed := BEDS[k]
	var frame := frame_of(runs()[bed[0]])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(bed[3])), HUB + frame * Vector3(bed[2] * 1.9, 0.03, bed[1]))


## Where they may walk: one mesh whose parts share their corners, so nothing has to be joined.
static func walkways() -> NavigationMesh:
	const EDGE := 2.0
	const OFF := 0.6
	var spots := PackedVector3Array()
	var known: Dictionary[Vector2i, int] = {}
	var mesh := NavigationMesh.new()
	var rects: Array[Rect2] = []
	for id in ROOMS:
		var at: Vector2 = ROOMS[id]["at"]
		var far: float = float(ROOMS[id]["half"]) - OFF
		var stops: Array[float] = [-far, -EDGE, EDGE, far]
		for i in 3:
			for j in 3:
				rects.append(Rect2(at + Vector2(stops[i], stops[j]), Vector2(stops[i + 1] - stops[i], stops[j + 1] - stops[j])))
	for run in runs():
		var side: Vector2 = (run["way"] as Vector2).orthogonal().abs() * EDGE
		rects.append(Rect2(run["a"] - run["way"] * OFF - side, Vector2.ZERO).expand(run["b"] + run["way"] * OFF + side))
	var polygons: Array[PackedInt32Array] = []
	for rect in rects:
		var polygon := PackedInt32Array()
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var key := Vector2i((corner * 100.0).round())
			if not known.has(key):
				known[key] = spots.size()
				spots.append(Vector3(key.x * 0.01, 0, key.y * 0.01))
			polygon.append(known[key])
		polygons.append(polygon)
	mesh.vertices = spots
	for polygon in polygons:
		mesh.add_polygon(polygon)
	return mesh


# Things to search

## [kind, room or tunnel, x, z, yaw degrees]. A crate stands in a chamber, x and z from its
## middle; a locker stands in a tunnel's niche, which is the number that x gives.
const CACHES: Array[Array] = [
	[&"crate", &"central", -5.6, -5.6, 45.0], [&"crate", &"north", 4.7, 4.7, 225.0], [&"crate", &"overflow", 4.7, 4.7, 225.0],
	[&"crate", &"east", 4.7, -4.7, 315.0], [&"crate", &"kelp_bay_port", -3.7, -3.7, 45.0], [&"crate", &"timber_lodge", 3.7, 3.7, 225.0],
	[&"locker", 0, 0, 0, 0.0], [&"locker", 2, 0, 0, 0.0], [&"locker", 5, 0, 0, 0.0], [&"locker", 8, 0, 0, 0.0], [&"locker", 10, 0, 0, 0.0],
]


## In the network's space.
static func cache_at(k: int) -> Transform3D:
	var row := CACHES[k]
	if row[0] == &"crate":
		var at: Vector2 = ROOMS[row[1]]["at"]
		return Transform3D(Basis(Vector3.UP, deg_to_rad(row[4])), Vector3(at.x + row[2], 0, at.y + row[3]))
	var run := runs()[row[1]]
	var niche: Array = run["niches"][row[2]]
	return frame_of(run) * Transform3D(Basis(Vector3.UP, -PI * 0.5 * niche[1]), Vector3(niche[1] * (HALF + NICHE.z - 0.3), 0, niche[0]))
