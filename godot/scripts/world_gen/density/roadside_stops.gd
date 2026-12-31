extends Node3D
## The stops along the roads: filling stations, diners, motels and little rows of houses here, and
## the larger places in roadside_places.gd.
##
## The buildings are drawn with the same kits as the towns'. What answers back is not made here:
## doors, glass, fences and containers are handed to no_fake_props.gd, pumps and fuel barrels to
## world_interactive_props.gd and junk cars to searchable_wrecks.gd, so each works, sounds, hurts
## and comes back exactly as it does in town, with the same key and the same prompts.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Station := preload("res://scripts/world_gen/interactive_props/gas_pump_station.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Rooms := preload("res://scripts/world_gen/poi/poi_motel_rooms.gd")
const Tier := PoiBuilder.Tier
const Yards := preload("res://scripts/world_gen/density/roadside_places.gd")

const PAD := &"roadside"
const LOCKER := Searchable.Kind.LOCKER
const TOOLBOX := Searchable.Kind.TOOLBOX
const DUMPSTER := Searchable.Kind.DUMPSTER
const FLOOR := 0.1
## Who was in each room of a motel last.
const LEFT: Array[int] = [Rooms.Left.STAYED, Rooms.Left.WRECKED, Rooms.Left.TWINS, Rooms.Left.CAMPED, Rooms.Left.STAYED]
## And the colors of it, by number.
const PAINTS: Array[int] = [0, 1, 2, 3, 5]
const FENCE_LONG := 2.4
const SHELL_SEEN := 1400.0
const DETAIL_SEEN := 240.0
const WEATHERED := Color("93704c")
const CREAM := Color("d9cfb4")
## How far off the highest ground a row of houses may put its middle one.
const HOUSE_APART := 20.5


var plan: Plan
## For the world's server, which only has to know what is solid: nothing is drawn, and what answers
## back is left to whoever asks for it here.
var bare := false
var openings: Array[Array] = []  # [row, where, number] of each door and pane, for the same.
var wreck_stands: Array[Transform3D] = []
var heaps: Array[Array] = []  # [where, what the kit left to stand about there].
var rails: Array[Array] = []  # And the lengths of its fences.
## {id, kind, title, at, frame, node, doors, panes, fences, containers, barrels, furniture, ladders, station, wrecks}
var stops: Array[Dictionary] = []

var _zone: Node3D
var _no_fake: Node3D
var _props: Node3D
var _wrecks: Node3D
var _landmarks: Node3D  # Every ladder is climbed through it.
var _now: Dictionary  # The stop being put up.


func setup(zone: Node3D, layout: Plan, no_fake: Node3D, props: Node3D, wrecks: Node3D, landmarks: Node3D) -> void:
	name = "RoadsideStops"
	_zone = zone
	plan = layout
	_no_fake = no_fake
	_props = props
	_wrecks = wrecks
	_landmarks = landmarks


func _ready() -> void:
	for row in plan.stops:
		_raise(row)


func force_update() -> void:
	for stop in stops:
		for body: Node in stop["bodies"]:
			(body as Node3D).force_update_transform()


func _raise(row: Dictionary) -> void:
	var at: Vector3 = row["at"]
	var frame: Transform3D = row["frame"]
	var root := Node3D.new()
	root.name = String(row["id"]).to_pascal_case()
	root.position = at
	add_child(root)
	_now = {"id": row["id"], "kind": row["kind"], "title": row["title"], "at": at, "frame": frame, "road_point": row["road_point"], "node": root,
		"doors": [], "panes": [], "fences": [], "containers": [], "barrels": [], "furniture": [], "ladders": [], "station": null, "wrecks": []}
	var b := PoiBuilder.new(_zone.field, {"x": at.x, "z": at.z, "height": at.y})
	b.at = Transform3D(frame.basis, Vector3.ZERO)
	b.group(&"Building")
	match row["kind"]:
		Plan.Stop.GAS:
			_gas(b, row)
		Plan.Stop.DINER:
			_diner(b, row)
		Plan.Stop.MOTEL:
			_motel(b, row)
		Plan.Stop.HOUSES:
			_houses(b, row)
		Plan.Stop.SCRAPYARD:
			Yards.scrapyard(self, b, row)
		Plan.Stop.CHECKPOINT:
			Yards.checkpoint(self, b, row)
		Plan.Stop.FARM:
			Yards.farm(self, b, row)
		Plan.Stop.RANGER:
			Yards.ranger(self, b, row)
		Plan.Stop.SHOP:
			Yards.shop(self, b, row)
	for part: int in [] if bare else [PoiBuilder.DRAW_SKYLINE, PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var tier := PoiStreamer._make_tier(b, part)
		for piece in tier.get_children():
			if piece is MeshInstance3D:
				piece.visibility_range_end = DETAIL_SEEN if part == PoiBuilder.DRAW_DETAIL else SHELL_SEEN
		root.add_child(tier)
	var solids := PoiStreamer._make_solids(b)
	root.add_child(solids)
	for body: Node in solids.get_children():
		body.add_to_group("step_concrete")
	_now["bodies"] = solids.get_children()
	var base := Transform3D(Basis.IDENTITY, at)
	for k in b.openings.size():
		var opening := b.openings[k]
		if opening["kind"] == &"sealed" and not opening.get("live", false):
			continue
		if bare:
			openings.append([opening, base * (opening["xf"] as Transform3D), k])
			continue
		var live: Node3D = _no_fake.fit(PAD, opening, base, k)
		if opening["kind"] == &"sealed":
			continue  # Pried or shot off like those in town.
		(_now["doors"] if opening["kind"] == &"door" else _now["panes"]).append(live)
	if bare:
		heaps.append([base, b.live])
	else:
		_now["containers"].append_array(_no_fake.hang_all(PAD, b, at))
	stops.append(_now)
	_now = {}


# Live things, placed in the space the builder is in just then

func _world(b: PoiBuilder, spot: Vector3) -> Vector3:
	return (_now["at"] as Vector3) + b.at * spot


static func _yaw(b: PoiBuilder, degrees: float) -> float:
	return b.at.basis.get_euler().y + deg_to_rad(degrees)


## `spot` may be a little over the floor it belongs on, but not above a ceiling.
func _container(b: PoiBuilder, kind: Searchable.Kind, spot: Vector3, yaw := 0.0, tint := P.RED, wardrobe := false) -> void:
	if bare:
		return
	var made := Searchable.new()
	made.wardrobe = wardrobe
	made.setup(kind, PAD, _world(b, spot), _yaw(b, yaw), tint)
	_no_fake.add_child(made)
	_no_fake.containers.append(made)
	_now["containers"].append(made)


## A SimReady crate, locker, cabinet or trash can to search, or a pallet, table, bucket or sofa.
func _simready(b: PoiBuilder, what: StringName, spot: Vector3, yaw := 0.0) -> void:
	if bare:
		return
	var made: Node3D = _no_fake.put_simready(what, PAD, _world(b, spot), _yaw(b, yaw))
	(_now["containers"] if made is Searchable else _now["furniture"]).append(made)


## The floor has to be right: a ladder is not let down onto it like the rest.
func _step_ladder(b: PoiBuilder, spot: Vector3, yaw: float) -> void:
	if bare:
		return
	_now["ladders"].append(_landmarks.add_step_ladder(StringName("%s_step" % _now["id"]), Transform3D(Basis(Vector3.UP, _yaw(b, yaw)), _world(b, spot))))


func _barrel(b: PoiBuilder, x: float, y: float, z: float, yaw: float, plastic := false) -> void:
	if bare:
		return
	var made := Barrel.new()
	made.setup(PAD, _world(b, Vector3(x, y, z)), _yaw(b, yaw), plastic)
	made.struck.connect(_props._on_barrel_struck)
	made.burst.connect(_props._on_barrel_burst)
	made.burst.connect(func(gone: Node3D) -> void: _no_fake.blast(gone.aim_center(), _props.BLAST_RADIUS))
	_props.add_child(made)
	_props.barrels.append(made)
	_now["barrels"].append(made)


func _pumps(b: PoiBuilder, spot: Vector3, yaw: float, bays: Array[Vector3]) -> void:
	if bare:
		return
	var made := Station.new()
	var others: Array[Vector3] = []
	for bay in bays:
		others.append(_world(b, bay))
	made.setup(PAD, _world(b, spot), _yaw(b, yaw), others)
	_props.add_child(made)
	_props.stations.append(made)
	_now["station"] = made


## A burnt-out car to search. There is no other kind: nothing here looks as if it would drive.
func _wreck(b: PoiBuilder, x: float, z: float, yaw: float, floor_at := NAN) -> void:
	var y := b.ground(x, z) if is_nan(floor_at) else floor_at
	if bare:
		wreck_stands.append(Transform3D(Basis(Vector3.UP, _yaw(b, yaw)), _world(b, Vector3(x, y, z))))
		return
	var made: Dictionary = _wrecks._raise(_wrecks.wrecks.size(), PAD, _world(b, Vector3(x, y, z)), _yaw(b, yaw))
	# _raise() rolls its find; from here on it is refilled like the rest.
	made["spot"].y += 0.2
	_wrecks.wrecks.append(made)
	_now["wrecks"].append(made)


func _fence(b: PoiBuilder, style: StringName, tint: Color, line: Array[Vector2], floor_at := NAN) -> void:
	for i in line.size() - 1:
		var count := maxi(roundi(line[i].distance_to(line[i + 1]) / FENCE_LONG), 1)
		for k in count:
			var ends: Array[Vector3] = []
			for part: int in [k, k + 1]:
				var spot := line[i].lerp(line[i + 1], float(part) / count)
				ends.append(_world(b, Vector3(spot.x, b.ground(spot.x, spot.y) if is_nan(floor_at) else floor_at, spot.y)))
			if bare:
				rails.append([style, tint, ends[0], ends[1]])
				continue
			_now["fences"].append(_no_fake.put_fence(PAD, style, tint, ends[0], ends[1], i == line.size() - 2 and k == count - 1))


## A paved way from the forecourt, whose front edge is at `z`, up or down to the road.
func _driveway(b: PoiBuilder, x: float, z: float, top: float, wide := 7.0) -> void:
	b.group(&"Driveways")
	var roads: WorldRoadSplines = _zone.field.roads
	var edge: float = Plan.SETBACK[_now["kind"]]
	var ends: Array[Vector3] = []
	for way: float in [-1.0, 1.0]:
		# Straight out from this corner until the paving starts, for the road may bend or climb.
		var far := z
		while far < edge + 8.0:
			var spot := _world(b, Vector3(x + way * wide * 0.5, 0, far))
			if roads.gap_at(spot.x, spot.z) < -0.35:
				break
			far += 0.1
		var there := _world(b, Vector3(x + way * wide * 0.5, 0, far))
		ends.append(Vector3(x + way * wide * 0.5, _zone.field.height_at(there.x, there.z) - (_now["at"] as Vector3).y - b.at.origin.y - 0.01, far))
	var near: Array[Vector3] = [Vector3(x - wide * 0.5, top - 0.01, z - 0.3), Vector3(x + wide * 0.5, top - 0.01, z - 0.3)]
	var down := Vector3.DOWN * 1.1
	b.hull([near[0] + down, near[1] + down, ends[1] + down, ends[0] + down, near[0], near[1], ends[1], ends[0]], P.ASPHALT)


# Kinds of stop

func _gas(b: PoiBuilder, row: Dictionary) -> void:
	var accent: Color = row["paint"][0]
	PoiKitTown.gas_station(b, row["title"], accent, row["id"] == &"mesa_gas")
	_driveway(b, -8.6, 11.0, FLOOR, 7.0)
	_driveway(b, 8.6, 11.0, FLOOR, 7.0)
	_pumps(b, Vector3(-11.3, FLOOR, 3.0), -90.0, [Vector3(-2.4, 0.2, 4.0), Vector3(2.4, 0.2, 4.0)])
	for spot: Array in [[-10.8, -13.4, 20.0], [-11.7, -12.9, 75.0], [-10.9, -12.4, 140.0]]:
		_barrel(b, spot[0], FLOOR, spot[1], spot[2])
	for spot: Array in [[-12.6, -11.2, 10.0], [-12.0, -10.5, 70.0]]:
		_barrel(b, spot[0], FLOOR, spot[1], spot[2], true)
	_simready(b, &"crate", Vector3(-8.5, FLOOR, -7.6), -90.0)
	_simready(b, &"pallet", Vector3(-7.85, FLOOR, -13.75), -90.0)
	_simready(b, &"trash_can", Vector3(6.5, FLOOR, -5.6))
	if row["id"] in [&"valley_gas", &"mesa_gas"]:
		_simready(b, &"locker", Vector3(-8.1, FLOOR, -10.9), -90.0)
	else:
		_simready(b, &"bucket", Vector3(-7.2, FLOOR, 4.6), 30.0)
	if row["id"] != &"mesa_gas":
		# From its top one steps over onto the dumpster.
		_step_ladder(b, Vector3(9.2, FLOOR, -14.6), -90.0)
	_container(b, LOCKER, Vector3(6.6, FLOOR, -13.92))
	_container(b, TOOLBOX, Vector3(4.6, FLOOR + 0.9, -11.9), -90.0)
	_container(b, DUMPSTER, Vector3(10.6, FLOOR, -14.6))
	_wreck(b, 11.2, -8.2, 12.0)
	_fence(b, &"plank", WEATHERED, [Vector2(-15.6, -6.0), Vector2(-15.6, -17.4), Vector2(-3.6, -17.4)])


func _diner(b: PoiBuilder, row: Dictionary) -> void:
	b.plinth(Rect2(-11, -7.5, 22, 20), FLOOR, P.PAVING, P.CONCRETE)
	b.push(0, FLOOR, 0)
	PoiKitTown.diner(b, row["title"])
	# Bays painted in front.
	var was := b.use(Tier.DETAIL)
	for k in 6:
		b.box(Vector3(-9.0 + k * 3.2, 0.015, 9.6), Vector3(0.12, 0.03, 4.6), P.WHITE)
	b.use(was)
	_container(b, TOOLBOX, Vector3(-2.6, 0.9, -1.2), 0.0, P.STEEL_DARK)
	_container(b, LOCKER, Vector3(-6.0, 0.0, -3.42))
	_container(b, DUMPSTER, Vector3(2.0, 0.0, -5.6), 180.0)
	b.pop()
	_driveway(b, -6.0, 12.5, FLOOR, 7.0)
	_driveway(b, 6.0, 12.5, FLOOR, 7.0)
	PoiParts.pylon(b, -13.2, 9.5, 90, 7.6, "EAT", P.WARM, P.RED, ["OPEN 24"] as Array[String])
	_wreck(b, 8.7, 9.4, 6.0)
	_fence(b, &"plank", WEATHERED, [Vector2(-12.4, -2.0), Vector2(-12.4, -11.0), Vector2(8.6, -11.0)])


## One long low building of rooms that all open, with a walkway and bays in front.
func _motel(b: PoiBuilder, row: Dictionary) -> void:
	var accent: Color = row["paint"][0]
	var wall: Color = row["paint"][1]
	var other: Color = row["paint"][2]
	var rooms := 5
	var each := 4.8
	var wide := rooms * each + 0.3
	var side := [PoiParts.clear_window(2.45, 1.25, 0.7, 0.6)]
	var deep := 7.0
	var tall := 3.1
	b.plinth(Rect2(-13.0, -7.8, 26.0, 19.2), FLOOR, P.PAVING, P.CONCRETE)
	b.push(0, FLOOR, -3.7)
	var front := []
	var back := []
	for k in rooms:
		var x := (k + 0.5 - rooms * 0.5) * each
		front.append(PoiParts.doorway(x - 1.1, 1.0, 2.15, accent if k % 2 == 0 else other))
		front.append(PoiParts.clear_window(x + 0.75, 0.85, 1.9, 1.3))
		back.append(PoiParts.clear_window(x, 1.5, 0.9, 0.7))
	PoiParts.walls(b, wide, deep, tall, wall, front, back, side, [], P.WHITE)
	for k in rooms:
		b.push((k + 0.5 - rooms * 0.5) * each, 0, 0)
		var paint := accent if k % 2 == 0 else other
		Rooms.room(b, PAINTS[k] * 2, [PoiParts.doorway(-1.1, 1.0, 2.15, paint), PoiParts.clear_window(0.75, 0.85, 1.9, 1.3)],
			[PoiParts.clear_window(0, 1.5, 0.9, 0.7)], paint, LEFT[k], side if k == rooms - 1 else [])
		b.pop()
		if k % 2 == 0:
			_container(b, LOCKER, Vector3((k + 0.5 - rooms * 0.5) * each - 1.84, 0.0, 1.25), 90.0, P.RED, true)
	Rooms.dress(b, rooms, each, tall, deep * 0.5, accent, other, 1)
	# A flat roof that carries on over the walkway, with a lit edge.
	b.block(Vector3(0, tall + 0.14, 1.1), Vector3(wide + 1.0, 0.28, deep + 3.2), P.WHITE)
	b.box(Vector3(0, tall + 0.14, 1.1), Vector3(wide + 1.14, 0.15, deep + 3.34), accent)
	var was := b.use(Tier.DETAIL)
	b.skin = PoiMaterials.Coat.GLOW
	b.box(Vector3(0, tall + 0.31, 1.1), Vector3(wide + 1.04, 0.05, deep + 3.24), P.WARM)
	b.skin = PoiMaterials.Coat.MATTE
	b.use(was)
	for k in rooms + 1:
		b.block(Vector3(clampf((k - rooms * 0.5) * each, -wide * 0.5 + 0.1, wide * 0.5 - 0.1), tall * 0.5, deep * 0.5 + 2.3), Vector3(0.16, tall, 0.16), P.WHITE)
	b.block(Vector3(0, tall + 1.0, deep * 0.5 + 2.2), Vector3(11.4, 1.4, 0.3), accent)
	b.use(Tier.DETAIL)
	b.letter(row["title"], Vector3(0, tall + 1.0, deep * 0.5 + 2.36), 0.82, P.WARM, true)
	PoiParts.roof_box(b, Vector3(-7.0, tall + 0.28, -1.2))
	PoiParts.roof_box(b, Vector3(6.0, tall + 0.28, -1.0))
	b.lamp(Vector3(-6.0, 2.7, deep * 0.5 + 1.4), 7.0, 0.7)
	b.lamp(Vector3(6.0, 2.7, deep * 0.5 + 1.4), 7.0, 0.7)
	b.box(Vector3(0, 0.012, deep * 0.5 + 5.5), Vector3(wide, 0.02, 0.12), P.WHITE)
	for k in rooms * 2 + 1:
		b.box(Vector3((k - rooms) * each * 0.5, 0.015, deep * 0.5 + 7.6), Vector3(0.12, 0.03, 4.2), P.WHITE)
	b.use(was)
	b.pop()
	_driveway(b, -6.5, 11.4, FLOOR, 7.0)
	_driveway(b, 6.5, 11.4, FLOOR, 7.0)
	PoiParts.pylon(b, -14.6, 9.0, 90, 7.8, "MOTEL", P.WARM, accent, ["VACANCY"] as Array[String])
	_container(b, DUMPSTER, Vector3(13.9, 0.0, -4.0), 90.0)
	_wreck(b, 10.8, 7.2, -8.0)
	_fence(b, &"plank", WEATHERED, [Vector2(-14.4, 0.0), Vector2(-14.4, -9.6), Vector2(14.4, -9.6)])


## Three small houses in a row, each in its own picket yard.
func _houses(b: PoiBuilder, row: Dictionary) -> void:
	var base := b.at
	for k in 3:
		var paint: Array = row["paint"][k]
		var x := (k - 1) * HOUSE_APART
		b.group(StringName("House%d" % k))
		b.at = base
		b.push(x, b.ground(x, 0), 0)
		var top := maxf(b.survey(Rect2(-5.55, -4.3, 11.1, 11.2)).y, 0.0) + 0.1  # Where cottage() lays its floor.
		PoiKitTown.cottage(b, 10.5, 8.0, paint[0], paint[1], paint[2], "", k == 1)
		_container(b, TOOLBOX, Vector3(1.7, top + 0.9, -3.2), 0.0, P.RED if k != 1 else P.STEEL_DARK)
		if k != 1:
			_simready(b, &"sofa", Vector3(-4.6, top, 0.6), 90.0)
			_simready(b, &"table", Vector3(-3.3, top, 0.6), 90.0)
		if k != 0:
			_simready(b, &"cabinet", Vector3(0.45, top, -3.4))
		if k != 2:
			_simready(b, &"bucket", Vector3(4.6, top, -2.3), 20.0)
			_simready(b, &"trash_can", Vector3(6.5, b.ground(6.5, 2.8) + 0.1, 2.8), 90.0)
		_fence(b, &"picket", CREAM, [Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)])
		_fence(b, &"picket", CREAM, [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)])
		b.path([Vector2(0, 7.4), Vector2(0, 14.6)] as Array[Vector2], 1.8, P.PAVING)
		if k != 1:
			_container(b, DUMPSTER, Vector3(-7.0, b.ground(-7.0, -5.4) + 0.1, -5.4), 0.0)
	b.at = base
	b.group(&"Trees")
	for spot: Vector2 in [Vector2(-10.3, -9.0), Vector2(11.0, -9.6), Vector2(27.5, -9.0)]:
		PoiParts.tree(b, spot.x, spot.y, 1.0 + 0.1 * sin(spot.x))
	_wreck(b, -10.25, 4.2, 4.0)
	_wreck(b, 10.25, 1.0, 184.0)
	_fence(b, &"plank", WEATHERED, [Vector2(-29.0, -11.8), Vector2(-14.0, -11.8)])
	_fence(b, &"plank", WEATHERED, [Vector2(14.0, -11.8), Vector2(24.0, -11.8)])
