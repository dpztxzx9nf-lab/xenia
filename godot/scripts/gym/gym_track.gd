extends Node3D
## The car track of the motion gym: tight bends, a fast sweeper and an open drift area, with one of
## each vehicle parked beside it. The bends have their radius written on them.

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Kit := preload("res://scripts/hud/ui_kit.gd")

const ASPHALT := Color("4A4E58")
const GRASS := Color("6C8A58")
const LINE := Color("F4EFE2")
const KERB := Color("D3503F")
const CONE := Color("E8803A")
const HALF := 6.0
## The corners of the loop on the map, as x and z, and the radius each is rounded with.
const CORNERS := [
	[Vector2(140, -600), 110.0], [Vector2(-20, -600), 40.0], [Vector2(-20, -470), 14.0], [Vector2(-90, -470), 14.0],
	[Vector2(-90, -590), 28.0], [Vector2(-150, -590), 28.0], [Vector2(-150, -330), 18.0], [Vector2(-60, -330), 22.0],
	[Vector2(-60, -130), 35.0], [Vector2(140, -130), 35.0],
]
const PAD_AT := Vector2(50, -330)
const PAD := 58.0
const PIT := Rect2(143, -205, 24, 50)
const RUNG := 8.0  # Metres between the points that the road is looked up by.
const KINDS: Array[String] = ["muscle_car", "dune_buggy", "pickup_truck", "dirt_bike"]

## What the ground looks like: the road, the grass, and how rough the road is.
const WEATHER := {
	"Dry": [ASPHALT, GRASS, 0.9],
	"Rain": [Color("2B2E37"), Color("55704A"), 0.25],
	"Snow": [Color("6C7482"), Color("A9B1BE"), 0.9],
}

var weather := "Dry"
var line := PackedVector2Array()  # The middle of the road, a point about every two metres.
var cars: Array[Buggy] = []
var laps: Array = [0.0, 0.0, 0.0]  # Last, best, and the one being driven.
var longest := 0.0  # The longest slide held, in seconds.
var _sliding := 0.0
var _half_way := false
var _near: Dictionary[Vector2i, PackedInt32Array] = {}
var _paints: Dictionary[Color, StandardMaterial3D] = {}


func _ready() -> void:
	_trace()
	_ground()
	_road()
	_marks()


# --- The road ---------------------------------------------------------------------------

func _trace() -> void:
	var many := CORNERS.size()
	for i in many:
		var at: Vector2 = CORNERS[i][0]
		var radius: float = CORNERS[i][1]
		var from: Vector2 = (at - CORNERS[(i + many - 1) % many][0]).normalized()
		var to: Vector2 = (CORNERS[(i + 1) % many][0] - at).normalized()
		var turn := from.angle_to(to)
		var cut := radius * tan(absf(turn) * 0.5)
		var start := at - from * cut
		if not line.is_empty():
			_straight(line[-1], start)
		var middle := start + from.orthogonal() * -signf(turn) * radius
		var steps := maxi(ceili(absf(turn) * radius / 2.0), 6)
		for k in steps + 1:
			line.append(middle + (start - middle).rotated(turn * k / steps))
	_straight(line[-1], line[0])
	for i in line.size():
		var cell := Vector2i((line[i] / RUNG).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell + Vector2i(x, y)
				if not _near.has(key):
					_near[key] = PackedInt32Array()
				_near[key].append(i)


func _straight(from: Vector2, to: Vector2) -> void:
	var steps := maxi(roundi(from.distance_to(to) / 2.0), 1)
	for k in range(1, steps):
		line.append(from.lerp(to, float(k) / steps))


## How far a place is from the middle of the road. INF when it is nowhere near.
func off_line(at: Vector2) -> float:
	var least := INF
	for i in _near.get(Vector2i((at / RUNG).floor()), PackedInt32Array()):
		var close := Geometry2D.get_closest_point_to_segment(at, line[i], line[(i + 1) % line.size()])
		least = minf(least, close.distance_to(at))
	return least


func paved(at: Vector3) -> bool:
	var spot := Vector2(at.x, at.z)
	if at.z > -92.0:
		return true
	return off_line(spot) < HALF + 0.5 or spot.distance_to(PAD_AT) < PAD or PIT.has_point(spot) or _lane().has_point(spot)


func set_weather(to: String) -> void:
	weather = to
	var look: Array = WEATHER[to]
	_paints[ASPHALT].albedo_color = look[0]
	_paints[ASPHALT].roughness = look[2]
	_paints[GRASS].albedo_color = look[1]


func _tyre_ground(_at: Vector3, _steep: float, hard: bool) -> String:
	if weather == "Snow":
		return "packed" if hard else "snow"
	return "asphalt" if hard else "grass"


func _wet() -> float:
	return 1.0 if weather == "Rain" else 0.0


## Between the long straight and the drift area.
func _lane() -> Rect2:
	return Rect2(PAD_AT.x + PAD - 6.0, PAD_AT.y - 7.0, 140.0 - PAD_AT.x - PAD + 2.0, 14.0)


func _ground() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(440, 2, 620)
	shape.shape = box
	slab.add_child(shape)
	slab.position = Vector3(0, -1, -399)
	add_child(slab)
	_flat([Vector2(-220, -709), Vector2(220, -709), Vector2(220, -89.5), Vector2(-220, -89.5)], -0.002, GRASS)
	# Low walls keep everyone in.
	for row: Array in [[Vector3(0, 0.6, -708), Vector3(440, 1.2, 1)], [Vector3(-219, 0.6, -399), Vector3(1, 1.2, 620)], [Vector3(219, 0.6, -399), Vector3(1, 1.2, 620)], [Vector3(-155, 0.6, -90), Vector3(129, 1.2, 1)], [Vector3(155, 0.6, -90), Vector3(129, 1.2, 1)]]:
		get_parent().block(row[0], row[1], Color("B7BCC4"))


func _road() -> void:
	_ribbon(-HALF, HALF, 0.010, ASPHALT)
	_flat(_corners(PIT), 0.008, ASPHALT)
	_flat(_corners(_lane()), 0.008, ASPHALT)
	_ring(PAD_AT, 0.0, PAD, 0.009, ASPHALT)
	_ribbon(-HALF + 0.25, -HALF + 0.45, 0.020, LINE)
	_ribbon(HALF - 0.45, HALF - 0.25, 0.020, LINE)
	_ribbon(-0.08, 0.08, 0.020, LINE, 4, 2)
	for ring: float in [12.0, 25.0, 40.0]:
		_ring(PAD_AT, ring - 0.15, ring + 0.15, 0.020, LINE)


## A band along the road, from one distance to the side to another. Of every `every` pieces only the
## first `shown` are drawn.
func _ribbon(inner: float, outer: float, height: float, tint: Color, every := 1, shown := 1) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var many := line.size()
	for i in many:
		if i % every >= shown:
			continue
		var k := (i + 1) % many
		var a := _aside(i)
		var b := _aside(k)
		_quad(tool, [line[i] + a * inner, line[i] + a * outer, line[k] + b * outer, line[k] + b * inner], height)
	_show(tool, tint)


func _aside(i: int) -> Vector2:
	return (line[(i + 1) % line.size()] - line[(i + line.size() - 1) % line.size()]).normalized().orthogonal()


func _ring(middle: Vector2, inner: float, outer: float, height: float, tint: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 72:
		var a := Vector2.from_angle(TAU * i / 72.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 72.0)
		_quad(tool, [middle + a * inner, middle + a * outer, middle + b * outer, middle + b * inner], height)
	_show(tool, tint)


static func _corners(of: Rect2) -> Array:
	return [of.position, Vector2(of.end.x, of.position.y), of.end, Vector2(of.position.x, of.end.y)]


func _flat(corners: Array, height: float, tint: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	_quad(tool, corners, height)
	_show(tool, tint)


static func _quad(tool: SurfaceTool, corners: Array, height: float) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.add_vertex(Vector3(corners[i].x, height, corners[i].y))


func _show(tool: SurfaceTool, tint: Color) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.material_override = _paint(tint)
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)


# Large ground keeps the squares of the room, which show how fast it goes by.
func _paint(tint: Color) -> StandardMaterial3D:
	if not _paints.has(tint):
		var made: StandardMaterial3D
		if tint in [ASPHALT, GRASS]:
			made = get_parent()._paint(tint).duplicate()
		else:
			made = StandardMaterial3D.new()
			made.albedo_color = tint
			made.roughness = 0.9
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paints[tint] = made
	return _paints[tint]


# --- What stands beside it --------------------------------------------------------------

func _marks() -> void:
	var cones: Array[Transform3D] = []
	var kerbs: Array[Transform3D] = []
	for i in line.size():
		var here := line[i]
		var before := line[(i + line.size() - 3) % line.size()]
		var after := line[(i + 3) % line.size()]
		var bend := (here - before).angle_to(after - here)
		var aside := _aside(i)
		var out := -signf(bend) if absf(bend) > 0.02 else 0.0
		if out != 0.0:
			# A kerb on the inside of the bend and cones on the outside.
			var angle := -aside.angle()
			if i % 2 == 0:
				kerbs.append(_stood(here + _inside(aside, bend) * (HALF + 0.35), Basis(Vector3.UP, angle).scaled(Vector3(0.7, 0.03, 1.9))))
			if i % 4 == 0:
				cones.append(_stood(here - _inside(aside, bend) * (HALF + 1.4), Basis.IDENTITY))
		elif i % 10 == 0:
			for side: float in [-1.0, 1.0]:
				cones.append(_stood(here + aside * side * (HALF + 1.6), Basis.IDENTITY))
	for ring: float in [12.0]:
		for i in 12:
			cones.append(_stood(PAD_AT + Vector2.from_angle(TAU * i / 12.0) * ring, Basis.IDENTITY))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 0.20
	cone.height = 0.7
	cone.radial_segments = 8
	cone.rings = 1
	_many(cone, cones, CONE, 0.35)
	_many(BoxMesh.new(), kerbs, KERB, 0.0)
	for row: Array in CORNERS:
		var toward: Vector2 = row[0]
		var sign_at := toward.lerp(Vector2(0, -360), 0.0)
		get_parent()._sign("%d m bend" % roundi(row[1]), Vector3(sign_at.x, 2.2, sign_at.y), _facing(row[0]), false, 1.6)
	get_parent()._sign("DRIFT AREA", Vector3(PAD_AT.x + PAD - 4.0, 0.03, PAD_AT.y), 90.0, true, 3.0)
	get_parent()._sign("CAR TRACK\nR puts the car back on the road", Vector3(155, 3.2, -207), 0.0, false, 0.8)


## The side of the road that is inside of the bend.
static func _inside(aside: Vector2, bend: float) -> Vector2:
	return aside * -signf(bend)


# A corner's sign looks at whoever drives up to it.
func _facing(corner: Vector2) -> float:
	for i in CORNERS.size():
		if CORNERS[i][0] == corner:
			var from: Vector2 = CORNERS[(i + CORNERS.size() - 1) % CORNERS.size()][0] - corner
			return rad_to_deg(atan2(from.x, from.y))
	return 0.0


static func _stood(at: Vector2, turn: Basis) -> Transform3D:
	return Transform3D(turn, Vector3(at.x, 0.0, at.y))


func _many(mesh: Mesh, places: Array[Transform3D], tint: Color, lift: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i].translated(Vector3.UP * lift))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = _paint(tint)
	add_child(shown)


# --- The cars ---------------------------------------------------------------------------

func park(player: Node3D) -> void:
	for kind in KINDS:
		var car := Buggy.new()
		car.set_class(kind)
		car.flat_ground = true
		car.has_key = true
		car.local_player = player
		car.is_paved = paved
		car.tyre_ground = _tyre_ground
		car.road_wet = _wet
		add_child(car)
		cars.append(car)
	line_up(0, null)


## Side by side where the player will be: beside the road, or at the edge of the drift area. The one
## that is being driven goes to the start of either.
func line_up(where: int, driven: Node3D) -> void:
	for i in cars.size():
		var beside := Transform3D(Basis.IDENTITY, Vector3(147.0 + i * 4.6, 0.05, -178))
		if where == 1:
			beside = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(102, 0.05, -318.5 - i * 4.6))
		if cars[i] == driven:
			beside = Transform3D(Basis.IDENTITY, Vector3(140, 0.05, -172)) if where == 0 else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(94, 0.05, -330))
		elif cars[i].occupant(0) or cars[i].occupant(1):
			continue
		_place(cars[i], beside)
	laps[2] = 0.0
	_half_way = false


func car_of(player: Node3D) -> Buggy:
	for car in cars:
		if is_instance_valid(car) and car.seat_of(player) >= 0:
			return car
	return null


## Back on the middle of the road, the right way up and pointing along it. In the drift area it stays
## where it is and only stands up.
func set_right(car: Buggy) -> void:
	var here := Vector2(car.global_position.x, car.global_position.z)
	if here.distance_to(PAD_AT) < PAD:
		_place(car, Transform3D(Basis(Vector3.UP, car.global_rotation.y), Vector3(here.x, 0.05, here.y)))
		return
	var best := 0
	for i in line.size():
		if line[i].distance_squared_to(here) < line[best].distance_squared_to(here):
			best = i
	var way := line[(best + 1) % line.size()] - line[best]
	_place(car, Transform3D(Basis.looking_at(Vector3(way.x, 0, way.y).normalized()), Vector3(line[best].x, 0.05, line[best].y)))


static func _place(car: Buggy, to: Transform3D) -> void:
	car.velocity = Vector3.ZERO
	car.global_transform = to
	car.settle()


## Nothing runs dry or breaks in here. Also times the laps and the slides.
func look_after() -> void:
	for car in cars:
		car.fuel = car.fuel_max
		car.health = 100.0
		if car.occupant(0) == null:
			continue
		var delta := get_physics_process_delta_time()
		_sliding = _sliding + delta if car.drifting() else maxf(0.0, _sliding - delta * 3.0)
		longest = maxf(longest, _sliding)
		laps[2] += delta
		var at := car.global_position
		if at.x < -140.0 and at.z > -500.0 and at.z < -400.0:
			_half_way = true
		if at.z < -200.0 and at.z > -215.0 and absf(at.x - 140.0) < HALF + 1.0 and _half_way:
			_half_way = false
			laps[0] = laps[2]
			laps[1] = laps[2] if laps[1] == 0.0 else minf(laps[1], laps[2])
			laps[2] = 0.0
		elif at.z < -200.0 and at.z > -215.0 and absf(at.x - 140.0) < HALF + 1.0 and not _half_way:
			laps[2] = 0.0
