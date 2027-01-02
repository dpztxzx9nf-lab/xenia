extends RefCounted
## The shapes and places of everything that is walked through under the ground, worked out from
## drain_plan.gd. The holes in the land, the footing under the player, the dedicated server, the
## maps and the tunnels themselves all ask here, so they agree.
##
## All of it lies at true scale under its own place, and nothing in it moves anybody: people climb
## a ladder under a lid in the street, or walk in through a mouth.
##
## An area's own space is metres from the middle of its place, y over its walkways.

const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## The water of a storm main runs in a trough with sloping sides, so nobody catches a foot on it.
const TROUGH := 0.8
const LIP := 0.5
const DEEP := 0.28
const RIM := TROUGH + LIP
const TROUGH_FROM := 8.0  # A tunnel shorter than this has none.
const TRAY_FROM := 1.0  # From the end of a tunnel to where its trough begins,
const TRAY_RAMP := 0.9  # and how long that takes to reach its depth.
const SHAFT := Vector3(1.5, 2.3, 1.3)  # A ladder's shaft: how wide, how high its doorway is and how deep.
const NICHE := Vector3(1.6, 2.05, 1.0)
const GRIP := 0.45  # Places this near to a wall's inside still count as in here.
const COVER := 0.55  # Of earth over the roof of a mouth where that begins.
const COPING := 0.3  # The walls of an open cut stand this far over the ground.
const STEP := 1.0  # The ground along a cut is measured this often.
const LID_CLEAR := 3.5  # Around a lid,
const MOUTH_CLEAR := 7.0  # and before a mouth, nothing is planted.

const WAYS: Array[Vector2] = [Plan.N, Plan.E, Plan.S, Plan.W]

static var _areas: Dictionary[StringName, Dictionary] = {}
static var _runs: Array[Dictionary] = []
static var _ways: Array[Dictionary] = []
static var _beside: Dictionary[StringName, Dictionary] = {}  # Room -> way -> the tunnel there.
static var _nearest: Dictionary[StringName, Dictionary] = {}
static var _covers: Array[Dictionary] = []

const CELL := 8.0  # Everybody's place is asked for several times a frame, so what lies where is listed by squares this wide.


# What there is

## Work out where it all lies. The terrain is measured on worker threads that only read this, so
## it has to be done before the first tile. bunker_sites.gd does that.
static func survey() -> void:
	if not _areas.is_empty():
		return
	var found: Dictionary[StringName, Dictionary] = {}
	for id in Plan.AREAS:
		var row := Plan.AREAS[id]
		var pad := Places.field().poi(id)
		var middle := Vector3(pad["x"], pad["height"], pad["z"])
		found[id] = {"id": id, "name": row["name"], "wet": row["wet"], "origin": middle + Vector3.UP * float(row["floor"]), "rooms": [] as Array[StringName], "runs": [] as Array[Dictionary], "ways": [] as Array[int], "bounds": AABB()}
	for id in Plan.ROOMS:
		found[Plan.ROOMS[id]["area"]]["rooms"].append(id)
		_beside[id] = {}
	for link in Plan.LINKS:
		var from := Plan.ROOMS[link["from"]]
		var to := Plan.ROOMS[link["to"]]
		var way: Vector2 = ((to["at"] as Vector2) - from["at"]).normalized()
		var a: Vector2 = from["at"] + way * float(from["half"])
		var b: Vector2 = to["at"] - way * float(to["half"])
		var run := _run(from["area"], link.get("made", &"drain"), a, height_of(link["from"]), way, a.distance_to(b), height_of(link["to"]) - height_of(link["from"]))
		run.merge({"from": link["from"], "to": link["to"], "dark": link.get("dark", false), "niches": link.get("niches", [])}, true)
		_beside[link["from"]][way] = run
		_beside[link["to"]][-way] = run
		_keep(found, run)
	for i in Plan.WAYS.size():
		var row := Plan.WAYS[i]
		var room := Plan.ROOMS[row["room"]]
		var area := found[room["area"]]
		var way := row.duplicate()
		way["area"] = room["area"]
		area["ways"].append(i)
		if row["kind"] == &"lid":
			_sink(way, room, area["origin"])
		else:
			_open(way, room, area["origin"], i, found)
		_ways.append(way)
	for area: Dictionary in found.values():
		var box := AABB()
		for id: StringName in area["rooms"]:
			var at := middle_of(id)
			var half: float = Plan.ROOMS[id]["half"] + SHAFT.z + GRIP
			var part := AABB(at - Vector3(half, 2.0, half), Vector3(half * 2.0, 9.0, half * 2.0))
			box = part if not box.has_volume() else box.merge(part)
		for run: Dictionary in area["runs"]:
			var end: Vector3 = run["frame"] * Vector3(0, 0, run["long"])
			box = box.merge(AABB(run["frame"].origin, Vector3.ZERO).expand(end).grow(5.0))
		for i: int in area["ways"]:
			var top: Vector3 = _ways[i]["street"].origin - area["origin"]
			box = box.expand(top + Vector3.UP)
		area["bounds"] = AABB(box.position + area["origin"], box.size)
		area["cells"] = _cells_of(area)
		_covers.append_array(_covers_of(area))
	_areas = found


## Square -> [rooms, tunnels, ladders] that reach into it, each in the order of the whole area.
static func _cells_of(area: Dictionary) -> Dictionary[Vector2i, Array]:
	const SPARE := 1.0
	var cells: Dictionary[Vector2i, Array] = {}
	var list := func(kind: int, what: Variant, on: Rect2) -> void:
		var last := Vector2i((on.end / CELL).floor())
		var first := Vector2i((on.position / CELL).floor())
		for x in range(first.x, last.x + 1):
			for z in range(first.y, last.y + 1):
				cells.get_or_add(Vector2i(x, z), [[] as Array[StringName], [] as Array[Dictionary], [] as Array[int]])[kind].append(what)
	for id: StringName in area["rooms"]:
		list.call(0, id, Rect2(Plan.ROOMS[id]["at"], Vector2.ZERO).grow(float(Plan.ROOMS[id]["half"]) + GRIP + SPARE))
	for run: Dictionary in area["runs"]:
		var a: Vector2 = run["a"]
		list.call(1, run, Rect2(a, Vector2.ZERO).expand(a + (run["way"] as Vector2) * float(run["long"])).grow(float(run["half"]) + NICHE.z + GRIP + SPARE))
	for i: int in area["ways"]:
		if _ways[i]["kind"] == &"lid":
			var foot: Vector3 = (_ways[i]["frame"] as Transform3D).origin
			list.call(2, i, Rect2(Vector2(foot.x, foot.z), Vector2.ZERO).grow(SHAFT.x + SHAFT.z + SPARE))
	return cells


# What of the map each part lies under, in world metres, and how high it reaches.
static func _covers_of(area: Dictionary) -> Array[Dictionary]:
	const PART := 8.0
	const SHELL := 0.45
	var found: Array[Dictionary] = []
	var origin: Vector3 = area["origin"]
	for id: StringName in area["rooms"]:
		var shape := Plan.CHAMBERS[made_of(id)]
		var half: float = Plan.ROOMS[id]["half"] + SHELL
		var at := origin + middle_of(id)
		found.append({"on": Rect2(at.x - half, at.z - half, half * 2.0, half * 2.0), "top": at.y + float(shape["tall"]) + float(shape["dome"]) + SHELL})
	for run: Dictionary in area["runs"]:
		var long := minf(run["long"], run["roof"])
		var parts := ceili(long / PART)
		for k in parts:
			var a: Vector3 = origin + run["frame"] * Vector3(-float(run["half"]) - SHELL, 0, k * long / parts)
			var b: Vector3 = origin + run["frame"] * Vector3(float(run["half"]) + SHELL, 0, (k + 1) * long / parts)
			found.append({"on": Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs(), "top": maxf(a.y, b.y) + float(run["crown"]) + SHELL})
	for i: int in area["ways"]:
		found.append({"on": _ways[i]["hole"], "top": INF})
	return found


## The parts under this stretch of the map: {on, top}. Nothing of the land may hang down into them.
static func covers_in(stretch: Rect2) -> Array[Dictionary]:
	survey()
	return _covers.filter(func(part: Dictionary) -> bool: return stretch.intersects(part["on"]))


static func _keep(found: Dictionary[StringName, Dictionary], run: Dictionary) -> void:
	run["i"] = _runs.size()
	_runs.append(run)
	found[run["area"]]["runs"].append(run)


static func _run(area: StringName, made: StringName, a: Vector2, y: float, way: Vector2, long: float, rise: float) -> Dictionary:
	# Its walls stay upright on a slope, so every metre along it is a metre on the map.
	var along := Vector3(way.x, 0, way.y)
	var frame := Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along + Vector3.UP * rise / long), Vector3(a.x, y, a.y))
	var run := {"area": area, "made": made, "a": a, "way": way, "long": long, "frame": frame, "inverse": frame.affine_inverse(), "from": &"", "to": &"", "dark": true, "niches": [], "mouth": -1, "roof": INF}
	run.merge(Plan.TUNNELS[made])
	run["trough"] = run["trough"] and long > TROUGH_FROM
	return run


# A ladder in a shaft that comes up right under its lid.
static func _sink(way: Dictionary, room: Dictionary, origin: Vector3) -> void:
	var out: Vector2 = way["wall"]
	var turn := Basis(Vector3.UP, atan2(-out.x, -out.y))
	var wall: Vector2 = room["at"] + out * float(room["half"])
	var frame := Transform3D(turn, Vector3(wall.x, room.get("y", 0.0), wall.y)) * Transform3D(Basis.IDENTITY, Vector3(way.get("shift", 0.0), 0, 0))
	var mid := origin + frame * Vector3(0, 0, -SHAFT.z * 0.5)
	var top := Places.height_at(mid.x, mid.z) + float(way.get("lift", 0.0))
	way["frame"] = frame  # At the wall, +z looks into the room.
	way["tall"] = top - origin.y - frame.origin.y
	way["street"] = Transform3D(turn, Vector3(mid.x, top, mid.z))
	var a := mid + turn * Vector3(-SHAFT.x * 0.5, 0, -SHAFT.z * 0.5)
	var b := mid + turn * Vector3(SHAFT.x * 0.5, 0, SHAFT.z * 0.5)
	way["hole"] = Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)).abs()


# A tunnel that goes level, then up into the open. Its roof ends where the earth over it does.
static func _open(way: Dictionary, room: Dictionary, origin: Vector3, i: int, found: Dictionary[StringName, Dictionary]) -> void:
	var out: Vector2 = way["wall"]
	var made: StringName = way.get("made", &"drain")
	var shape := Plan.TUNNELS[made]
	var y: float = room.get("y", 0.0)
	var a: Vector2 = room["at"] + out * float(room["half"])
	var level := _run(room["area"], made, a, y, out, way["flat"], 0.0)
	level["from"] = way["room"]
	level["mouth"] = i
	_beside[way["room"]][out] = level
	_keep(found, level)
	var b: Vector2 = a + out * float(way["flat"])
	var side := out.orthogonal() * float(shape["half"])
	var slope: float = shape["slope"]
	var roof := -1.0
	var end := 0.0
	var tops: Array[Vector2] = []  # The ground on the left and on the right, over the walkways.
	while end < 60.0:
		var spots: Array[float] = []
		for k: float in [-1.0, 0.0, 1.0]:
			var at := b + out * end + side * k
			spots.append(Places.height_at(origin.x + at.x, origin.z + at.y) - origin.y - y)
		tops.append(Vector2(spots[0], spots[2]))
		var under: float = spots.min() - slope * end
		if under >= float(shape["crown"]) + COVER:
			roof = end
		if slope * end >= spots.max() - 0.02:
			break
		end += STEP * 0.25
	var climb := _run(room["area"], made, b, y, out, end, slope * end)
	climb["mouth"] = i
	climb["trough"] = false
	climb["roof"] = maxf(roof, 0.0)
	climb["tops"] = tops
	_keep(found, climb)
	way["runs"] = [level, climb]
	var top := origin + Vector3(b.x + out.x * end, y + slope * end, b.y + out.y * end)
	# +z looks out of it.
	way["street"] = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), top)
	var c: Vector2 = b + out * float(climb["roof"]) - side
	var d: Vector2 = b + out * end + side
	way["hole"] = Rect2(Vector2(origin.x + c.x, origin.z + c.y), d - c).abs()


static func areas() -> Dictionary[StringName, Dictionary]:
	survey()
	return _areas


static func runs() -> Array[Dictionary]:
	survey()
	return _runs


## Every way in, as they are numbered everywhere. What drain_plan.gd says and {area, street (its
## place in world metres), hole}, a lid's {frame, tall} or a mouth's {runs}.
static func ways() -> Array[Dictionary]:
	survey()
	return _ways


## The holes over the shafts and the open cuts, by world x and z.
static func holes() -> Array[Rect2]:
	survey()
	var found: Array[Rect2] = []
	for way in _ways:
		found.append(way["hole"])
	return found


## The way in that is this near to a place in world metres, on the flat, or -1.
static func way_near(spot: Vector3, reach: float) -> int:
	survey()
	for i in _ways.size():
		var hole: Rect2 = _ways[i]["hole"]
		var flat := Vector2(spot.x, spot.z)
		if flat.distance_to(flat.clamp(hole.position, hole.end)) < reach:
			return i
	return -1


static func area_of(room: StringName) -> StringName:
	return Plan.ROOMS[room]["area"]


static func height_of(room: StringName) -> float:
	return Plan.ROOMS[room].get("y", 0.0)


## The middle of a room's floor in its area's space.
static func middle_of(room: StringName) -> Vector3:
	var row := Plan.ROOMS[room]
	return Vector3(row["at"].x, row.get("y", 0.0), row["at"].y)


static func made_of(room: StringName) -> StringName:
	return Plan.ROOMS[room].get("made", &"drain")


## The same in world metres.
static func stand_in(room: StringName, off := Vector2.ZERO) -> Vector3:
	return areas()[area_of(room)]["origin"] + middle_of(room) + Vector3(off.x, 0.03, off.y)


## A tunnel's own space: +z along it from its first end, y up from the walkways.
static func frame_in(run: Dictionary) -> Transform3D:
	return run["frame"]


## The tunnel that leaves a room in this direction, or nothing.
static func run_at(room: StringName, way: Vector2) -> Dictionary:
	survey()
	return _beside[room].get(way, {})


static func run_between(from: StringName, to: StringName) -> Dictionary:
	survey()
	for run: Dictionary in _beside[from].values():
		if run["from"] == from and run["to"] == to:
			return run
	return {}


## The lids of a room, by their numbers.
static func lids_of(room: StringName) -> Array[int]:
	var found: Array[int] = []
	for i in ways().size():
		if _ways[i]["room"] == room and _ways[i]["kind"] == &"lid":
			found.append(i)
	return found


# Ways through

## How far every other room is from this one and which way it lies: {room: [metres, way]}.
static func reach_from(room: StringName) -> Dictionary:
	survey()
	if not _nearest.has(room):
		var known := {room: [0.0, Vector2.ZERO]}
		var open: Array[StringName] = [room]
		while not open.is_empty():
			var here: StringName = open.pop_front()
			for way: Vector2 in _beside[here]:
				var run: Dictionary = _beside[here][way]
				var next: StringName = run["to"] if run["from"] == here else run["from"]
				if next == &"":
					continue
				var far: float = known[here][0] + (Plan.ROOMS[here]["at"] as Vector2).distance_to(Plan.ROOMS[next]["at"])
				if not known.has(next) or far < known[next][0] - 0.01:
					known[next] = [far, way if here == room else known[here][1]]
					open.append(next)
		_nearest[room] = known
	return _nearest[room]


## The ways out that are nearest through the mouth of a room on this side, the nearest first.
static func ways_by(room: StringName, side: Vector2) -> Array[int]:
	var known := reach_from(room)
	var found: Array[int] = []
	for i in ways().size():
		var end: StringName = _ways[i]["room"]
		if end == room and _ways[i]["kind"] == &"mouth" and _ways[i]["wall"] == side or end != room and known.has(end) and known[end][1] == side:
			found.append(i)
	var far := func(i: int) -> float: return known[_ways[i]["room"]][0]
	found.sort_custom(func(a: int, b: int) -> bool: return far.call(a) < far.call(b))
	return found


# Whether something is in here, and what is under its feet

static func into(area: StringName, spot: Vector3) -> Vector3:
	return spot - areas()[area]["origin"]


## The area that a place in world metres may be in, or nothing.
static func area_at(spot: Vector3) -> StringName:
	survey()
	for area: Dictionary in _areas.values():
		if (area["bounds"] as AABB).has_point(spot):
			return area["id"]
	return &""


## The room or the tunnel at a place in world metres, as {area, room} or {area, run, at (in the
## tunnel's own space)}. A shaft counts as its room, with {lid}.
static func where(spot: Vector3) -> Dictionary:
	survey()
	for area: Dictionary in _areas.values():
		if (area["bounds"] as AABB).has_point(spot):
			var here := _where(area, spot)
			if not here.is_empty():
				return here
	return {}


static func _where(area: Dictionary, spot: Vector3) -> Dictionary:
	var at: Vector3 = spot - area["origin"]
	var flat := Vector2(at.x, at.z)
	var cell: Array = (area["cells"] as Dictionary).get(Vector2i((flat / CELL).floor()), [])
	if cell.is_empty():
		return {}
	for id: StringName in cell[0]:
		var room := Plan.ROOMS[id]
		var off: Vector2 = (flat - room["at"]).abs()
		if maxf(off.x, off.y) <= float(room["half"]) and _between(at.y - room.get("y", 0.0), id):
			return {"area": area["id"], "room": id}
	for run: Dictionary in cell[1]:
		var off: Vector2 = flat - run["a"]
		var along: float = off.dot(run["way"])
		if along < 0.0 or along > run["long"]:
			continue
		var here: Vector3 = run["inverse"] * at
		if here.y < -2.0 or here.y > float(run["crown"]) + GRIP and along < run["roof"]:
			continue
		if along >= run["roof"] and here.y > top_at(run, along) + 0.6:
			continue
		if absf(here.x) <= float(run["half"]) + (GRIP if along < run["roof"] else 0.02):
			return {"area": area["id"], "run": run, "at": here}
		for niche: Array in run["niches"]:
			if absf(along - niche[0]) <= NICHE.x * 0.5 + GRIP and here.x * niche[1] > 0.0 and absf(here.x) <= float(run["half"]) + NICHE.z + GRIP:
				return {"area": area["id"], "run": run, "at": here}
	# A shaft, up to its lid, or a little way into a wall.
	for i: int in cell[2]:
		var way := _ways[i]
		var here: Vector3 = (way["frame"] as Transform3D).affine_inverse() * at
		if absf(here.x) <= SHAFT.x * 0.5 + 0.1 and here.z <= 0.1 and here.z >= -SHAFT.z - 0.1 and here.y > -2.0 and here.y < float(way["tall"]) - 0.35:
			return {"area": area["id"], "room": way["room"], "lid": i, "at": here}
	for id: StringName in cell[0]:
		var room := Plan.ROOMS[id]
		var off: Vector2 = (flat - room["at"]).abs()
		if maxf(off.x, off.y) <= float(room["half"]) + GRIP and _between(at.y - room.get("y", 0.0), id):
			return {"area": area["id"], "room": id}
	return {}


static func _between(y: float, room: StringName) -> bool:
	var made := Plan.CHAMBERS[made_of(room)]
	return y > -2.0 and y < float(made["tall"]) + float(made["dome"]) + 0.1


static func inside(spot: Vector3) -> bool:
	return not where(spot).is_empty()


## Whether that is in the water of a trough.
static func in_water(spot: Vector3, over: float) -> bool:
	var here := where(spot)
	return here.has("run") and here["run"]["trough"] and here["at"].y < over and absf(here["at"].x) < RIM


## How dark it is here by day: 0 in the open, 1 out of its reach.
static func depth_at(spot: Vector3) -> float:
	var here := where(spot)
	if here.is_empty():
		return 0.0
	if here.has("lid"):
		return clampf((float(_ways[here["lid"]]["tall"]) - here["at"].y - 0.6) / 3.0, 0.0, 1.0)
	if here.has("run") and here["run"]["roof"] != INF:
		return clampf((float(here["run"]["roof"]) - here["at"].z) / 7.0 + 0.15, 0.0, 1.0)
	return 1.0


## The ground beside an open cut over its own floor there, the higher side.
static func top_at(run: Dictionary, along: float) -> float:
	var top := tops_at(run, along)
	return maxf(top.x, top.y)


## The ground on the left and the right of a mouth, over its floor there.
static func tops_at(run: Dictionary, along: float) -> Vector2:
	var tops: Array[Vector2] = run["tops"]
	var k := clampf(along / (STEP * 0.25), 0.0, tops.size() - 1.0)
	return tops[floori(k)].lerp(tops[ceili(k)], k - floorf(k)) - Vector2.ONE * along * float(run["slope"])


## The floor under a place in world metres. Its normal is zero where there is only the land.
static func footing(spot: Vector3) -> Plane:
	var here := where(spot)
	if here.is_empty():
		return Plane()
	var origin: Vector3 = _areas[here["area"]]["origin"]
	if here.has("room"):
		return Plane(Vector3.UP, origin + Vector3.UP * height_of(here["room"]))
	var run: Dictionary = here["run"]
	var at: Vector3 = here["at"]
	var frame: Transform3D = run["frame"]
	var least := -1.0
	var fall := Vector3.ZERO
	if run["trough"]:
		var across := (RIM - absf(at.x)) / LIP
		var near := (at.z - TRAY_FROM) / TRAY_RAMP
		var far: float = (run["long"] - TRAY_FROM - at.z) / TRAY_RAMP
		least = minf(across, minf(near, far))
		if least > 0.0 and least < 1.0:
			# On one of the slopes that lead down into the water.
			fall = Vector3(-signf(at.x) / LIP, 0, 0)
			if near <= across and near <= far:
				fall = Vector3(0, 0, 1.0 / TRAY_RAMP)
			elif far <= across:
				fall = Vector3(0, 0, -1.0 / TRAY_RAMP)
	var y := -DEEP * clampf(least, 0.0, 1.0)
	# Two ways along the floor, which goes down by `fall`.
	var ahead := frame.basis * Vector3(0, -DEEP * fall.z, 1)
	var aside := frame.basis * Vector3(1, -DEEP * fall.x, 0)
	return Plane(ahead.cross(aside).normalized(), origin + frame * Vector3(at.x, y, at.z))


# Zombies

static func post_of(k: int) -> Transform3D:
	var post := Plan.POSTS[k]
	var run := run_between(post[0], post[1])
	var origin: Vector3 = _areas[run["area"]]["origin"]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(post[4])), origin + run["frame"] * Vector3(post[3] * (float(run["half"]) - 0.7), 0.03, post[2]))


## Where they may walk in one area: one mesh whose parts share their corners, so nothing has to be
## joined. In the area's space.
static func walkways(area: StringName) -> NavigationMesh:
	const WIDE := 2.0
	const SLIM := 0.9
	const OFF := 0.6
	var spots := PackedVector3Array()
	var known: Dictionary[Vector2i, int] = {}
	var mesh := NavigationMesh.new()
	var polygons: Array[PackedInt32Array] = []
	var lay := func(corners: Array[Vector3]) -> void:
		var polygon := PackedInt32Array()
		for corner in corners:
			var key := Vector2i(roundi(corner.x * 100.0), roundi(corner.z * 100.0))
			if not known.has(key):
				known[key] = spots.size()
				spots.append(Vector3(key.x * 0.01, corner.y, key.y * 0.01))
			polygon.append(known[key])
		polygons.append(polygon)
	for id: StringName in areas()[area]["rooms"]:
		var mid := middle_of(id)
		var far: float = float(Plan.ROOMS[id]["half"]) - OFF
		var stops: Array[float] = [-far]
		for stop: float in [-WIDE, -SLIM, SLIM, WIDE]:
			if absf(stop) < far - 0.3:
				stops.append(stop)
		stops.append(far)
		for i in stops.size() - 1:
			for j in stops.size() - 1:
				lay.call([mid + Vector3(stops[i], 0, stops[j]), mid + Vector3(stops[i + 1], 0, stops[j]), mid + Vector3(stops[i + 1], 0, stops[j + 1]), mid + Vector3(stops[i], 0, stops[j + 1])] as Array[Vector3])
	for run: Dictionary in areas()[area]["runs"]:
		var frame: Transform3D = run["frame"]
		var long: float = run["long"]
		var from := -OFF if run["from"] != &"" else 0.0
		var to := long + OFF if run["to"] != &"" else long
		var stops: Array[float] = [-SLIM, SLIM]
		if float(run["half"]) > WIDE:
			stops = [-WIDE, -SLIM, SLIM, WIDE]
		elif float(run["half"]) < 1.2:
			stops = [-SLIM, SLIM]
		for k in stops.size() - 1:
			var corners: Array[Vector3] = []
			for spot: Vector2 in [Vector2(stops[k], from), Vector2(stops[k + 1], from), Vector2(stops[k + 1], to), Vector2(stops[k], to)]:
				var at := frame * Vector3(spot.x, 0, clampf(spot.y, 0.0, long))
				corners.append(at + Vector3(run["way"].x, 0, run["way"].y) * (spot.y - clampf(spot.y, 0.0, long)))
			lay.call(corners)
	mesh.vertices = spots
	for polygon in polygons:
		mesh.add_polygon(polygon)
	return mesh


# Things to search

## In its area's space.
static func cache_at(k: int) -> Transform3D:
	var row := Plan.CACHES[k]
	if row[0] == &"crate":
		return Transform3D(Basis(Vector3.UP, deg_to_rad(row[4])), middle_of(row[1]) + Vector3(row[2], 0, row[3]))
	var run := run_between(row[1], row[2])
	var niche: Array = run["niches"][0]
	return level_in(run, Vector3(niche[1] * (float(run["half"]) + NICHE.z - 0.3), 0, niche[0]), -PI * 0.5 * niche[1])


static func cache_area(k: int) -> StringName:
	return area_of(Plan.CACHES[k][1])


## Something that stands upright in a tunnel, sloping or not, in its area's space.
static func level_in(run: Dictionary, at: Vector3, yaw := 0.0) -> Transform3D:
	var way: Vector2 = run["way"]
	return Transform3D(Basis(Vector3.UP, atan2(way.x, way.y) + yaw), run["frame"] * at)
