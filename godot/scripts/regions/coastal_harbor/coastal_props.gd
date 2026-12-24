extends RefCounted
## The harbor's reusable props at real sizes, all drawn and made solid through a coastal kit.
## Each stands on the kit's current frame with its foot at y = 0. Long things run along Z.

const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")

const RUST := Color("7a4a33")
const DARK := Color("2b2f33")
const RUBBER := Color("1d1f21")
const GALVANISED := Color("8f979b")
const SAFETY := Color("d9a320")
const CONCRETE := Color("a3a49d")
const TIMBER := Color("7d6a54")
const CREOSOTE := Color("463a30")
const CREAM := Color("d8d6ca")
const PINE := Color("3f5a3d")
const PAINTS: Array[Color] = [
	Color("8c3f2f"), Color("274661"), Color("2f6150"), Color("34757c"), Color("bb8630"), Color("868d91"), Color("c4c3b8"), Color("b9602f"), Color("5b2f36"),
]
const LINES: Array[String] = ["TIDELINE", "OSPREY", "NORTHWAY", "KELP & SONS", "GREY WHALE", "MERIDIAN"]

const LONG := 12.19
const SHORT := 6.06
const WIDE := 2.44
const TALL := 2.6

var kit: Kit
var meshes: Dictionary = {}
var rocks: Array[PackedVector3Array] = []


func _init(with: Kit) -> void:
	kit = with
	for i in 4:
		rocks.append(_rock_points(i))
	if kit.drawing:
		_make_meshes()


func _make_meshes() -> void:
	var before := kit.wear
	kit.wear = 1.0
	for size: float in [LONG, SHORT]:
		meshes["box%d" % size] = kit.template(_container_mesh.bind(size, true))
		meshes["far%d" % size] = kit.template(_container_mesh.bind(size, false))
	kit.wear = 0.6
	meshes["rail"] = kit.template(_rail_mesh)
	meshes["rail_far"] = kit.template(_rail_far_mesh)
	kit.wear = 0.3
	for i in 3:
		meshes["pine%d" % i] = kit.template(_pine_mesh.bind(i, 10, 7))
		meshes["pine%d_far" % i] = kit.template(_pine_mesh.bind(i, 5, 4))
	for i in 2:
		meshes["bush%d" % i] = kit.template(_bush_mesh.bind(i))
	meshes["tuft"] = kit.template(_tuft_mesh)
	for i in rocks.size():
		meshes["rock%d" % i] = kit.template(_rock_mesh.bind(i))
	meshes["pillar"] = kit.template(_pillar_mesh)
	meshes["pile"] = kit.template(_pile_mesh)
	meshes["drum"] = kit.template(_drum_mesh)
	meshes["pallet"] = kit.template(_pallet_mesh)
	meshes["cone"] = kit.template(_cone_mesh)
	kit.wear = before


# Containers

func _container_mesh(long: float, near: bool) -> void:
	var paint := Color.WHITE
	var frame := Color(0.86, 0.86, 0.86)
	var half := Vector3(WIDE * 0.5, 0, long * 0.5)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box("steel", Vector3(x * (half.x - 0.08), TALL * 0.5, z * (half.z - 0.08)), Vector3(0.16, TALL, 0.16), frame)
			for y: float in [0.06, TALL - 0.06]:
				kit.box("steel", Vector3(x * (half.x - 0.085), y, z * (half.z - 0.085)), Vector3(0.18, 0.13, 0.18), frame.darkened(0.25))
		kit.box("steel", Vector3(x * (half.x - 0.05), 0.09, 0), Vector3(0.1, 0.18, long - 0.3), frame)
		kit.box("steel", Vector3(x * (half.x - 0.05), TALL - 0.06, 0), Vector3(0.1, 0.12, long - 0.3), frame)
	for z: float in [-1.0, 1.0]:
		for y: float in [0.09, TALL - 0.07]:
			kit.box("steel", Vector3(0, y, z * (half.z - 0.06)), Vector3(WIDE - 0.3, 0.14, 0.12), frame)
	kit.box("steel", Vector3(0, TALL - 0.045, 0), Vector3(WIDE - 0.14, 0.05, long - 0.2), paint)
	kit.quad("steel", Vector3(-half.x + 0.1, 0.12, -half.z), Vector3(half.x - 0.1, 0.12, -half.z), Vector3(half.x - 0.1, 0.12, half.z), Vector3(-half.x + 0.1, 0.12, half.z), frame.darkened(0.5))
	if near:
		for x: float in [-1.0, 1.0]:
			kit.within(Vector3(x * (half.x - 0.02), 0, 0), 90.0 * x, _ribs.bind(long - 0.32, 0.18, TALL - 0.12, paint))
		kit.within(Vector3(0, 0, -half.z + 0.02), 180.0, _ribs.bind(WIDE - 0.32, 0.16, TALL - 0.14, paint))
	else:
		var y := TALL * 0.5
		kit.box("sheet", Vector3(0, y, -0.03), Vector3(WIDE - 0.08, TALL - 0.26, long - 0.12), paint)
	# Doors.
	for x: float in [-0.53, 0.53]:
		kit.box("steel", Vector3(x, TALL * 0.5, half.z - 0.05), Vector3(1.03, TALL - 0.28, 0.06), paint)
		if not near:
			continue
		for rod: float in [-0.3, 0.24]:
			kit.rod("steel", Vector3(x + rod, 0.14, half.z + 0.01), Vector3(x + rod, TALL - 0.12, half.z + 0.01), 0.02, 0.02, Color(0.75, 0.75, 0.75), 5, false)
			kit.box("steel", Vector3(x + rod + 0.13, 1.05, half.z + 0.02), Vector3(0.3, 0.04, 0.025), Color(0.7, 0.7, 0.7))
			for y: float in [0.3, 0.9, 1.7, 2.3]:
				kit.box("steel", Vector3(x + rod, y, half.z - 0.005), Vector3(0.1, 0.07, 0.05), frame.darkened(0.2))


## Corrugated wall facing +Z, from one height to another.
func _ribs(wide: float, low: float, high: float, tint: Color) -> void:
	var count := roundi(wide / 0.28)
	var step := wide / count
	var bottom := PackedVector3Array()
	var top := PackedVector3Array()
	for i in count + 1:
		var x := -wide * 0.5 + i * step
		for p: Vector2 in [Vector2(0, 0), Vector2(0.07, -0.036), Vector2(0.14, -0.036), Vector2(0.21, 0)]:
			if i == count and p.x > 0.0:
				break
			bottom.append(Vector3(x + p.x / 0.28 * step, low, p.y))
			top.append(Vector3(x + p.x / 0.28 * step, high, p.y))
	for i in bottom.size() - 1:
		kit.quad("steel", bottom[i], bottom[i + 1], top[i + 1], top[i], tint.darkened(0.0 if i % 4 != 1 else 0.12))


## A closed container. `label` is an index into LINES, or below zero for a plain one.
func container(spot: Vector3, yaw: float, paint: Color, wear := 0.45, short := false, label := -1) -> void:
	var long := SHORT if short else LONG
	kit.within(spot, yaw, func() -> void:
		var tint := Color(paint.r, paint.g, paint.b, wear)
		kit.stamp("box%d" % long, meshes.get("box%d" % long), Transform3D.IDENTITY, tint, 130.0, meshes.get("far%d" % long))
		kit.solid(Vector3(0, TALL * 0.5, 0), Vector3(WIDE, TALL, long))
		if label >= 0:
			var ink := Color("e6e2d6") if paint.get_luminance() < 0.42 else Color("2c3942")
			for side: float in [-1.0, 1.0]:
				kit.words(LINES[label], Vector3(side * (WIDE * 0.5 + 0.012), 1.5, 0), 0.62 if short else 0.95, ink, 90.0 * side, 0.0, 70.0))


## A container with its doors swung back and both ends clear, to walk or shelter in.
func open_container(spot: Vector3, yaw: float, paint: Color) -> void:
	kit.within(spot, yaw, func() -> void:
		var before := kit.wear
		kit.wear = 0.55
		var half := Vector3(WIDE * 0.5, TALL, LONG * 0.5)
		for x: float in [-1.0, 1.0]:
			kit.within(Vector3(x * (half.x - 0.02), 0, 0), 90.0 * x, _ribs.bind(LONG - 0.32, 0.18, TALL - 0.12, paint))
			kit.within(Vector3(x * (half.x - 0.09), 0, 0), -90.0 * x, _ribs.bind(LONG - 0.32, 0.18, TALL - 0.12, paint.darkened(0.3)))
			kit.solid(Vector3(x * (half.x - 0.05), TALL * 0.5, 0), Vector3(0.1, TALL, LONG))
			for z: float in [-1.0, 1.0]:
				kit.box("steel", Vector3(x * (half.x - 0.08), TALL * 0.5, z * (half.z - 0.08)), Vector3(0.16, TALL, 0.16), paint.darkened(0.15))
				kit.within(Vector3(x * half.x, 0, z * half.z), 0.0, func() -> void:
					kit.box("steel", Vector3(x * 0.05, TALL * 0.5, -z * 0.62), Vector3(0.05, TALL - 0.3, 1.1), paint, true))
			for y: float in [0.09, TALL - 0.06]:
				kit.box("steel", Vector3(x * (half.x - 0.05), y, 0), Vector3(0.1, 0.18, LONG - 0.3), paint.darkened(0.12))
		kit.box("steel", Vector3(0, TALL - 0.03, 0), Vector3(WIDE - 0.04, 0.06, LONG - 0.02), paint, true)
		for z: float in [-1.0, 1.0]:
			kit.box("steel", Vector3(0, TALL - 0.1, z * (half.z - 0.06)), Vector3(WIDE - 0.3, 0.14, 0.12), paint.darkened(0.12))
		kit.box("boards", Vector3(0, 0.03, 0), Vector3(WIDE - 0.16, 0.06, LONG - 0.04), TIMBER)
		_footed("step_metal", func() -> void: kit.solid(Vector3(0, 0.03, 0), Vector3(WIDE - 0.16, 0.06, LONG - 0.04)))
		kit.wear = before)


func _footed(kind: String, work: Callable) -> void:
	var before := kit.footing
	kit.footing = kind
	work.call()
	kit.footing = before


# Vehicles

func _wheel(spot: Vector3, radius: float, wide: float, twin := false) -> void:
	for i in 2 if twin else 1:
		var x := spot.x - signf(spot.x) * i * (wide + 0.05)
		var middle := Vector3(x, radius, spot.z)
		var out := Vector3(wide * 0.5, 0, 0)
		kit.rod("flat", middle - out, middle + out, radius, radius, RUBBER, 16)
		if i == 0:
			var face := middle + out * signf(spot.x)
			kit.rod("steel", face, face + Vector3(signf(spot.x) * 0.02, 0, 0), radius * 0.58, radius * 0.5, GALVANISED, 12)
			kit.rod("steel", face, face + Vector3(signf(spot.x) * 0.09, 0, 0), radius * 0.2, radius * 0.16, DARK, 8)


## A road tractor. It faces -Z and the trailer's kingpin sits at the origin.
func tractor(paint: Color, wear := 0.3) -> void:
	var before := kit.wear
	kit.wear = wear
	kit.box("steel", Vector3(0, 0.86, -2.4), Vector3(0.86, 0.26, 6.6), DARK)
	kit.bevel("steel", Vector3(0, 1.02, 0), Vector3(1.0, 0.14, 1.3), DARK.lightened(0.1), 0.05)
	for z: float in [-0.65, 0.65]:
		for x: float in [-1.1, 1.1]:
			_wheel(Vector3(x, 0, z), 0.51, 0.27, true)
			kit.turned("steel", Vector3(x * 0.92, 1.12, z), Vector3(0.62, 0.04, 0.95), Vector3.ZERO, DARK)
	for x: float in [-1.06, 1.06]:
		_wheel(Vector3(x, 0, -4.75), 0.51, 0.3)
	# Sleeper and cab.
	var low := Kit.ring(Vector3(0, 0.95, -2.35), 2.36, 2.1)
	kit.hull("steel", low, Kit.ring(Vector3(0, 2.72, -2.3), 2.3, 2.0), paint)
	kit.hull("steel", Kit.ring(Vector3(0, 2.72, -2.3), 2.3, 2.0), [Vector3(-1.05, 3.45, -1.35), Vector3(1.05, 3.45, -1.35), Vector3(0.95, 3.2, -2.9), Vector3(-0.95, 3.2, -2.9)], paint)
	# Windscreen and side glass.
	kit.quad("glass", Vector3(1.02, 1.98, -3.415), Vector3(-1.02, 1.98, -3.415), Vector3(-0.98, 2.62, -3.33), Vector3(0.98, 2.62, -3.33), Color("1b252b"))
	for x: float in [-1.0, 1.0]:
		var face := x * 1.182
		var a := Vector3(face, 1.95, -3.15)
		var b := Vector3(face, 1.95, -2.35)
		var c := Vector3(x * 1.168, 2.6, -2.35)
		var d := Vector3(x * 1.168, 2.6, -3.0)
		if x > 0.0:
			kit.quad("glass", b, a, d, c, Color("1b252b"))
		else:
			kit.quad("glass", a, b, c, d, Color("1b252b"))
		kit.box("steel", Vector3(x * 1.4, 2.25, -3.3), Vector3(0.2, 0.62, 0.08), DARK)
		kit.beam("steel", Vector3(x * 1.15, 2.5, -3.2), Vector3(x * 1.4, 2.5, -3.3), 0.03, 0.03, DARK)
		kit.rod("steel", Vector3(x * 0.98, 0.9, -1.18), Vector3(x * 0.98, 3.75, -1.18), 0.075, 0.075, GALVANISED, 8)
		kit.rod("steel", Vector3(x * 1.0, 0.68, -3.0), Vector3(x * 1.0, 0.68, -1.6), 0.3, 0.3, GALVANISED, 12)
		# Wings over the front wheels.
		kit.hull("steel", Kit.ring(Vector3(x * 1.0, 1.05, -4.7), 0.44, 1.6), Kit.ring(Vector3(x * 0.98, 1.3, -4.62), 0.36, 1.0), paint)
		kit.box("glow", Vector3(x * 0.92, 1.12, -5.52), Vector3(0.3, 0.16, 0.04), Color("d8dcd8"))
	# Bonnet, grille and bumper.
	kit.hull("steel", Kit.ring(Vector3(0, 0.92, -4.45), 1.6, 2.1), [Vector3(-0.92, 1.92, -3.4), Vector3(0.92, 1.92, -3.4), Vector3(0.68, 1.62, -5.42), Vector3(-0.68, 1.62, -5.42)], paint)
	kit.box("steel", Vector3(0, 1.2, -5.5), Vector3(1.1, 0.66, 0.05), DARK)
	for i in 5:
		kit.box("steel", Vector3(0, 0.95 + i * 0.13, -5.53), Vector3(1.0, 0.035, 0.03), GALVANISED)
	kit.bevel("steel", Vector3(0, 0.62, -5.5), Vector3(2.3, 0.36, 0.28), GALVANISED, 0.06)
	kit.wear = before
	kit.solid(Vector3(0, 1.95, -2.3), Vector3(2.4, 2.9, 2.2))
	kit.solid(Vector3(0, 1.05, -4.5), Vector3(2.4, 1.6, 2.3))
	kit.solid(Vector3(0, 0.6, -0.2), Vector3(2.5, 1.1, 2.4))


## A low yard tractor for shunting trailers, with its one-man cab on the left. Faces -Z.
func yard_tractor(paint: Color) -> void:
	kit.box("steel", Vector3(0, 0.8, -1.7), Vector3(0.9, 0.3, 4.9), DARK)
	kit.bevel("steel", Vector3(0, 1.02, 0), Vector3(1.0, 0.14, 1.3), DARK, 0.05)
	for x: float in [-1.05, 1.05]:
		_wheel(Vector3(x, 0, 0), 0.51, 0.27, true)
		_wheel(Vector3(x, 0, -3.15), 0.51, 0.3)
	kit.bevel("steel", Vector3(0.05, 0.98, -3.35), Vector3(2.36, 0.62, 1.7), paint, 0.08)
	kit.bevel("steel", Vector3(0.62, 1.55, -3.2), Vector3(1.05, 0.62, 1.4), paint, 0.08)
	kit.bevel("steel", Vector3(-0.58, 1.6, -2.75), Vector3(1.12, 0.9, 1.6), paint, 0.06)
	kit.box("glass", Vector3(-0.58, 2.4, -2.75), Vector3(1.02, 0.76, 1.5), Color("202b31"))
	for x: float in [-1.1, -0.06]:
		for z: float in [-3.5, -2.0]:
			kit.box("steel", Vector3(x, 2.4, z), Vector3(0.09, 0.8, 0.09), paint)
	kit.bevel("steel", Vector3(-0.58, 2.84, -2.75), Vector3(1.2, 0.12, 1.7), CREAM, 0.05)
	kit.rod("glow", Vector3(-0.58, 2.9, -2.4), Vector3(-0.58, 3.08, -2.4), 0.08, 0.07, Color("f0a030"), 8)
	kit.rod("steel", Vector3(0.95, 1.4, -2.3), Vector3(0.95, 2.95, -2.3), 0.07, 0.07, GALVANISED, 8)
	kit.box("steel", Vector3(0, 0.62, -4.24), Vector3(2.36, 0.3, 0.14), SAFETY)
	for x: float in [-0.85, 0.85]:
		kit.box("glow", Vector3(x, 1.02, -4.21), Vector3(0.28, 0.16, 0.03), Color("d8dcd8"))
	kit.solid(Vector3(0, 0.85, -1.8), Vector3(2.4, 1.5, 4.9))
	kit.solid(Vector3(-0.58, 2.1, -2.75), Vector3(1.2, 1.6, 1.7))


## A skeletal container trailer whose kingpin is at the origin, trailing towards +Z.
func chassis(paint: Color, legs_down: bool) -> void:
	for x: float in [-0.46, 0.46]:
		kit.box("steel", Vector3(x, 1.22, 5.5), Vector3(0.14, 0.3, 12.2), paint)
	for z: float in [-0.5, 2.0, 4.5, 7.0, 9.2, 11.5]:
		kit.box("steel", Vector3(0, 1.26, z), Vector3(2.36, 0.16, 0.16), paint)
	for z: float in [8.9, 10.2]:
		for x: float in [-1.08, 1.08]:
			_wheel(Vector3(x, 0, z), 0.51, 0.27, true)
	kit.box("steel", Vector3(0, 0.62, 11.6), Vector3(2.3, 0.12, 0.1), SAFETY)
	for x: float in [-1.0, 1.0]:
		kit.box("steel", Vector3(x * 0.72, 0.86, 11.6), Vector3(0.08, 0.5, 0.08), paint)
		kit.box("glow", Vector3(x, 1.24, 11.62), Vector3(0.26, 0.12, 0.05), Color("7c1f1a"))
		kit.box("steel", Vector3(x * 0.78, 0.66 if legs_down else 0.92, 2.1), Vector3(0.12, 1.2 if legs_down else 0.7, 0.12), GALVANISED)
	kit.solid(Vector3(0, 0.75, 5.5), Vector3(2.44, 1.3, 12.2))


## A truck with its trailer. `load_paint` with no alpha leaves the trailer empty.
func truck(spot: Vector3, yaw: float, paint: Color, load_paint: Color, yard := false) -> void:
	kit.within(spot, yaw, func() -> void:
		var before := kit.ground
		kit.ground = (kit.at * Vector3.ZERO).y - 0.2
		if yard:
			yard_tractor(paint)
		else:
			tractor(paint)
		chassis(Color("4a5257"), false)
		kit.ground = before
		if load_paint.a > 0.0:
			container(Vector3(0, 1.38, 5.45), 0.0, load_paint, 0.4, false, -1))


func forklift(spot: Vector3, yaw: float) -> void:
	kit.within(spot, yaw, func() -> void:
		for x: float in [-0.48, 0.48]:
			_wheel(Vector3(x, 0, -0.75), 0.34, 0.24)
			_wheel(Vector3(x, 0, 0.72), 0.27, 0.2)
			kit.box("steel", Vector3(x * 0.72, 1.25, -1.2), Vector3(0.1, 2.3, 0.12), DARK)
			kit.box("steel", Vector3(x * 0.55, 0.12, -1.78), Vector3(0.12, 0.05, 1.05), GALVANISED)
			for z: float in [-0.55, 0.62]:
				kit.beam("steel", Vector3(x, 0.9, z), Vector3(x * 0.92, 2.12, z * 0.85), 0.07, 0.07, DARK)
		for y: float in [0.3, 0.75, 2.35]:
			kit.box("steel", Vector3(0, y, -1.24), Vector3(0.95, 0.1, 0.1), DARK)
		kit.bevel("steel", Vector3(0, 0.6, -0.15), Vector3(1.06, 0.6, 1.5), SAFETY, 0.07)
		kit.bevel("steel", Vector3(0, 0.8, 0.85), Vector3(1.1, 0.95, 0.6), DARK, 0.1)
		kit.box("flat", Vector3(0, 1.0, 0.2), Vector3(0.52, 0.16, 0.5), RUBBER)
		kit.box("flat", Vector3(0, 1.32, 0.46), Vector3(0.5, 0.55, 0.12), RUBBER)
		kit.box("steel", Vector3(0, 2.14, 0), Vector3(1.0, 0.06, 1.1), DARK)
		kit.solid(Vector3(0, 0.75, -0.05), Vector3(1.1, 1.5, 2.4)))


# Rails, steps and platforms

## Four metres of rusted W-beam guardrail with a post at its start, facing +X, the road.
func _rail_mesh() -> void:
	var rows: Array[PackedVector3Array] = []
	for z: float in [2.0, -2.0]:
		var row := PackedVector3Array()
		for p: Vector2 in [Vector2(0.0, 0.42), Vector2(0.085, 0.49), Vector2(0.085, 0.53), Vector2(0.01, 0.58), Vector2(0.085, 0.63), Vector2(0.085, 0.67), Vector2(0.0, 0.74)]:
			row.append(Vector3(0.1 + p.x, p.y, z))
		rows.append(row)
	kit.skin("steel", [rows[1], rows[0]], [GALVANISED.darkened(0.12)])
	rows.reverse()
	kit.skin("steel", [rows[1], rows[0]], [GALVANISED.darkened(0.4)])
	for z: float in [-1.0, 1.0]:
		kit.box("boards", Vector3(-0.08, 0.2, z), Vector3(0.18, 1.2, 0.16), CREOSOTE.lightened(0.12))
		kit.box("steel", Vector3(0.05, 0.58, z), Vector3(0.12, 0.3, 0.1), GALVANISED.darkened(0.25))


func _rail_far_mesh() -> void:
	kit.box("steel", Vector3(0.14, 0.58, 0), Vector3(0.08, 0.32, 4.0), GALVANISED.darkened(0.15))
	for z: float in [-1.0, 1.0]:
		kit.box("boards", Vector3(-0.08, 0.2, z), Vector3(0.18, 1.2, 0.16), CREOSOTE)


## Guardrail through a line of points, facing the right-hand side of the line. The solid part
## is taller than the steel, because a buggy's body rides above a real rail's height.
func guardrail(line: PackedVector3Array) -> void:
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		var long := from.distance_to(to)
		var z := (from - to) / long
		var x := Vector3.UP.cross(z).normalized()
		var place := Transform3D(Basis(x, z.cross(x), z * long / 4.0), (from + to) * 0.5)
		kit.stamp("rail", meshes.get("rail"), place, Color.WHITE, 120.0, meshes.get("rail_far"))
		kit.inside(place.orthonormalized(), kit.solid.bind(Vector3(0.05, 0.5, 0), Vector3(0.26, 1.3, long + 0.04)))
	for end: int in [0, line.size() - 1]:
		var way := (line[1] - line[0]) if end == 0 else (line[-2] - line[-1])
		var yaw := rad_to_deg(atan2(way.x, way.z))
		kit.within(line[end], yaw, func() -> void:
			kit.box("steel", Vector3(0, 0.58, 0.05), Vector3(0.34, 0.36, 0.1), SAFETY)
			for k in 3:
				kit.turned("flat", Vector3(0, 0.48 + k * 0.1, -0.005), Vector3(0.3, 0.04, 0.02), Vector3(0, 0, 30), DARK))


## Pipe railing through a line of points at the height of the deck.
func railing(line: PackedVector3Array, tint: Color, tall := 1.05, solid_too := true) -> void:
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		var long := from.distance_to(to)
		var posts := maxi(roundi(long / 1.8), 1)
		for k in posts + (1 if i == line.size() - 2 else 0):
			var foot := from.lerp(to, float(k) / posts)
			kit.rod("steel", foot, foot + Vector3(0, tall, 0), 0.026, 0.026, tint, 5, false)
		for y: float in [tall * 0.5, tall]:
			kit.rod("steel", from + Vector3(0, y, 0), to + Vector3(0, y, 0), 0.026, 0.026, tint, 5, false)
		if solid_too:
			kit.solid_beam(from + Vector3(0, tall * 0.5, 0), to + Vector3(0, tall * 0.5, 0), 0.08, tall)


## Open steel stairs climbing towards -Z from the origin. The solid is a smooth ramp.
func stairs(rise: float, run: float, wide: float, tint: Color, rails := true) -> void:
	var count := ceili(rise / 0.19)
	for i in count:
		kit.box("steel", Vector3(0, rise * (i + 1.0) / count - 0.02, -run * (i + 0.5) / count), Vector3(wide, 0.04, run / count + 0.03), tint.darkened(0.1))
	for x: float in [-1.0, 1.0]:
		var side := x * (wide * 0.5 + 0.03)
		kit.beam("steel", Vector3(side, 0.02, 0.1), Vector3(side, rise - 0.08, -run), 0.05, 0.24, tint)
		if rails:
			railing([Vector3(side, 0, 0), Vector3(side, rise, -run)], tint)
	_footed("step_metal", func() -> void:
		# It crests level with the landing and 3 cm short of it. Any closer and the landing's edge
		# feels like a wall to a walker's collision margin, up where the shared world is.
		var slope := Vector2(run, rise).normalized()
		var drop := Vector3(0, -0.1 * slope.x, 0.03 - 0.1 * slope.y)
		kit.solid_beam(drop, Vector3(0, rise, -run) + drop, wide, 0.2))


## A grated steel platform with its top at y.
func platform(middle: Vector3, size: Vector2, tint: Color) -> void:
	kit.box("steel", middle - Vector3(0, 0.05, 0), Vector3(size.x, 0.1, size.y), tint.darkened(0.15))
	for x: float in [-0.5, 0.5]:
		kit.box("steel", middle + Vector3(x * size.x, -0.1, 0), Vector3(0.08, 0.2, size.y), tint)
	for z: float in [-0.5, 0.5]:
		kit.box("steel", middle + Vector3(0, -0.1, z * size.y), Vector3(size.x, 0.2, 0.08), tint)
	_footed("step_metal", kit.solid.bind(middle - Vector3(0, 0.1, 0), Vector3(size.x, 0.2, size.y)))


## Zigzag stairs with a landing at the top of every flight. The first climbs towards -Z from the
## origin and the next comes back beside it. Returns where the top landing's middle is.
func stair_tower(tint: Color, flights: int, rise: float, run: float, wide := 1.1) -> Vector3:
	var lane := wide + 0.24
	var top := Vector3.ZERO
	for i in flights:
		var back := i % 2 == 1
		var foot := Vector3(lane if back else 0.0, i * rise, -run if back else 0.0)
		kit.within(foot, 180.0 if back else 0.0, stairs.bind(rise, run, wide, tint))
		var z := 0.62 if back else -run - 0.62
		top = Vector3(lane * 0.5, (i + 1) * rise, z)
		platform(top, Vector2(lane + wide + 0.1, 1.24), tint)
		if i < flights - 1:
			var far := z + (0.6 if back else -0.6)
			railing([Vector3(-wide * 0.5, top.y, far), Vector3(lane + wide * 0.5, top.y, far)], tint)
			for x: float in [-wide * 0.5, lane + wide * 0.5]:
				railing([Vector3(x, top.y, far), Vector3(x, top.y, z + (-0.6 if back else 0.6))], tint)
	for x: float in [-wide * 0.5 - 0.08, lane + wide * 0.5 + 0.08]:
		for z: float in [-run - 1.2, 1.2]:
			var tall := top.y if (z > 0.0) == (flights % 2 == 0) else top.y - rise
			if tall > 0.0:
				kit.box("steel", Vector3(x, tall * 0.5, z), Vector3(0.14, tall, 0.14), tint)
	return top


## A straight wall with openings in it, each [metres along, width, bottom, top]. The frame round
## every opening is drawn too, and `glazed` ones are closed with a pane.
func wall(from: Vector3, to: Vector3, tall: float, thick: float, kind: String, tint: Color, openings: Array = [], trim := CREAM, glazed := false) -> void:
	var long := from.distance_to(to)
	var yaw := rad_to_deg(atan2(from.z - to.z, to.x - from.x))
	kit.within(from, yaw, func() -> void:
		var at := 0.0
		for hole: Array in openings + [[long, 0.0, 0.0, 0.0]]:
			var left: float = hole[0] - hole[1] * 0.5
			var right: float = hole[0] + hole[1] * 0.5
			if left - at > 0.01:
				kit.box(kind, Vector3((at + left) * 0.5, tall * 0.5, 0), Vector3(left - at, tall, thick), tint, true)
			at = right
			if hole[1] <= 0.0:
				continue
			if hole[2] > 0.0:
				kit.box(kind, Vector3(hole[0], hole[2] * 0.5, 0), Vector3(hole[1], hole[2], thick), tint, true)
			if hole[3] < tall:
				kit.box(kind, Vector3(hole[0], (hole[3] + tall) * 0.5, 0), Vector3(hole[1], tall - hole[3], thick), tint, true)
			var high: float = hole[3] - hole[2]
			for x: float in [left, right]:
				kit.box("boards" if glazed else "steel", Vector3(x, hole[2] + high * 0.5, 0), Vector3(0.12, high + 0.12, thick + 0.1), trim)
			kit.box("boards" if glazed else "steel", Vector3(hole[0], hole[3], 0), Vector3(hole[1] + 0.12, 0.12, thick + 0.1), trim)
			if hole[2] > 0.0:
				kit.box("boards" if glazed else "steel", Vector3(hole[0], hole[2], 0), Vector3(hole[1] + 0.2, 0.09, thick + 0.18), trim)
				if glazed:
					kit.box("glass", Vector3(hole[0], hole[2] + high * 0.5, 0), Vector3(hole[1], high, 0.03), Color("2e3f47"), true)
					kit.box("boards", Vector3(hole[0], hole[2] + high * 0.5, 0), Vector3(0.05, high, 0.07), trim)
					kit.box("boards", Vector3(hole[0], hole[2] + high * 0.5, 0), Vector3(hole[1], 0.05, 0.07), trim))


func ladder(foot: Vector3, tall: float, tint: Color) -> void:
	for x: float in [-0.22, 0.22]:
		kit.rod("steel", foot + Vector3(x, 0, 0), foot + Vector3(x, tall, 0), 0.025, 0.025, tint, 5, false)
	for i in int(tall / 0.32):
		var y := 0.2 + i * 0.32
		kit.rod("steel", foot + Vector3(-0.22, y, 0), foot + Vector3(0.22, y, 0), 0.016, 0.016, tint, 4, false)


## Chain-link fence through a line of points.
func fence(line: PackedVector3Array, tall := 2.4) -> void:
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		var long := from.distance_to(to)
		var posts := maxi(roundi(long / 3.0), 1)
		kit.reach = 220.0
		for k in posts + (1 if i == line.size() - 2 else 0):
			var foot := from.lerp(to, float(k) / posts)
			kit.rod("steel", foot, foot + Vector3(0, tall, 0), 0.035, 0.035, GALVANISED, 6)
		for y: float in [0.08, tall - 0.04]:
			kit.rod("steel", from + Vector3(0, y, 0), to + Vector3(0, y, 0), 0.022, 0.022, GALVANISED, 5, false)
		# Wire: a loose diagonal weave, only drawn up close where it can be seen.
		kit.reach = 60.0
		kit.shade = false
		var count := int(long / 0.5)
		for k in count:
			var a := from.lerp(to, float(k) / count)
			var b := from.lerp(to, minf((k + 1.6) / count, 1.0))
			for pair: Array in [[a, b + Vector3(0, tall, 0)], [b, a + Vector3(0, tall, 0)]]:
				kit.rod("flat", pair[0], pair[1], 0.007, 0.007, GALVANISED.darkened(0.2), 3, false)
		kit.shade = true
		kit.reach = 0.0
		kit.solid_beam(from + Vector3(0, tall * 0.5, 0), to + Vector3(0, tall * 0.5, 0), 0.08, tall)


# Yard and quay

func jersey_barrier(spot: Vector3, yaw: float, tint := CONCRETE) -> void:
	kit.within(spot, yaw, func() -> void:
		kit.hull("concrete", Kit.ring(Vector3.ZERO, 0.6, 3.0), Kit.ring(Vector3(0, 0.32, 0), 0.32, 3.0), tint)
		kit.hull("concrete", Kit.ring(Vector3(0, 0.32, 0), 0.32, 3.0), Kit.ring(Vector3(0, 0.86, 0), 0.17, 3.0), tint)
		kit.solid(Vector3(0, 0.6, 0), Vector3(0.45, 1.2, 3.0)))


func bollard(spot: Vector3) -> void:
	kit.lathe("steel", spot, [Vector2(0.34, 0), Vector2(0.34, 0.06), Vector2(0.2, 0.1), Vector2(0.17, 0.4), Vector2(0.3, 0.52), Vector2(0.3, 0.62), Vector2(0.18, 0.7), Vector2(0, 0.7)], Color("3a4044"), 12)
	kit.column(spot, 0.28, 0.7)


## A steel post filled with concrete that keeps trucks off a doorway.
func guard_post(spot: Vector3) -> void:
	kit.rod("steel", spot, spot + Vector3(0, 1.05, 0), 0.085, 0.085, SAFETY, 10)
	kit.lathe("steel", spot, [Vector2(0.085, 1.05), Vector2(0.06, 1.1), Vector2(0, 1.12)], SAFETY, 10)
	kit.column(spot, 0.1, 1.1)


func light_mast(spot: Vector3, tall: float) -> void:
	kit.bevel("concrete", spot + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0), CONCRETE, 0.08, true)
	kit.rod("steel", spot + Vector3(0, 0.8, 0), spot + Vector3(0, tall, 0), 0.24, 0.11, GALVANISED, 10)
	kit.column(spot + Vector3(0, 0.8, 0), 0.24, tall - 0.8)
	kit.lathe("steel", spot + Vector3(0, tall - 0.3, 0), [Vector2(0, 0), Vector2(1.0, 0), Vector2(1.0, 0.12), Vector2(0, 0.12)], GALVANISED, 12)
	for i in 6:
		kit.within(spot + Vector3(0, tall, 0), i * 60.0, func() -> void:
			kit.turned("steel", Vector3(0, 0.1, 1.05), Vector3(0.62, 0.42, 0.24), Vector3(35, 0, 0), DARK)
			kit.turned("glow", Vector3(0, 0.03, 1.15), Vector3(0.5, 0.3, 0.06), Vector3(35, 0, 0), Color("e9e6d6")))


func _drum_mesh() -> void:
	kit.lathe("steel", Vector3.ZERO, [Vector2(0.28, 0), Vector2(0.29, 0.02), Vector2(0.28, 0.05), Vector2(0.28, 0.28), Vector2(0.3, 0.3), Vector2(0.28, 0.32), Vector2(0.28, 0.57), Vector2(0.3, 0.59), Vector2(0.28, 0.61), Vector2(0.28, 0.85), Vector2(0.295, 0.88), Vector2(0.27, 0.88), Vector2(0.27, 0.85), Vector2(0, 0.85)], Color.WHITE, 14)


func drum(spot: Vector3, paint: Color) -> void:
	kit.stamp("drum", meshes.get("drum"), Transform3D(Basis.IDENTITY, spot), Color(paint.r, paint.g, paint.b, 1.6), 110.0)
	kit.column(spot, 0.29, 0.88)


func _pallet_mesh() -> void:
	for i in 7:
		kit.box("boards", Vector3(-0.54 + i * 0.18, 0.13, 0), Vector3(0.13, 0.022, 1.0), Color.WHITE)
	for z: float in [-0.44, 0.0, 0.44]:
		kit.box("boards", Vector3(0, 0.07, z), Vector3(1.2, 0.1, 0.1), Color(0.85, 0.85, 0.85))
		kit.box("boards", Vector3(0, 0.01, z), Vector3(1.2, 0.02, 0.12), Color(0.8, 0.8, 0.8))


func pallets(spot: Vector3, yaw: float, count: int) -> void:
	for i in count:
		kit.stamp("pallet", meshes.get("pallet"), Transform3D(Basis(Vector3.UP, deg_to_rad(yaw + fmod(i * 37.0, 7.0) - 3.0)), spot + Vector3(0, i * 0.145, 0)), Color(TIMBER.lightened(0.18), 1.0), 90.0)
	kit.within(spot, yaw, kit.solid.bind(Vector3(0, count * 0.0725, 0), Vector3(1.2, count * 0.145, 1.0)))


## A pallet of crates or wrapped goods.
func cargo(spot: Vector3, yaw: float, tint: Color, tall := 1.1) -> void:
	pallets(spot, yaw, 1)
	kit.within(spot + Vector3(0, 0.145, 0), yaw, func() -> void:
		kit.bevel("boards", Vector3(0, tall * 0.5, 0), Vector3(1.1, tall, 0.92), tint, 0.03, true)
		for x: float in [-0.3, 0.3]:
			kit.box("flat", Vector3(x, tall * 0.5, 0), Vector3(0.03, tall + 0.012, 0.935), DARK))


func _cone_mesh() -> void:
	kit.box("flat", Vector3(0, 0.02, 0), Vector3(0.36, 0.04, 0.36), DARK)
	kit.lathe("flat", Vector3.ZERO, [Vector2(0.14, 0.04), Vector2(0.1, 0.27), Vector2(0.066, 0.45), Vector2(0.03, 0.7), Vector2(0, 0.7)], Color("d8571f"), 10, [Color("d8571f"), Color("e8e4d8"), Color("d8571f")])


func cone(spot: Vector3) -> void:
	kit.stamp("cone", meshes.get("cone"), Transform3D(Basis.IDENTITY, spot), Color.WHITE, 80.0)


func _pile_mesh() -> void:
	kit.lathe("concrete", Vector3.ZERO, [Vector2(0.38, 0), Vector2(0.38, 1)], Color.WHITE, 10)


## A coil of rope on the deck.
func rope(spot: Vector3) -> void:
	for i in 4:
		kit.lathe("flat", spot + Vector3(0, i * 0.07, 0), [Vector2(0.3, 0.035), Vector2(0.42 - i * 0.02, 0), Vector2(0.46 - i * 0.02, 0.035), Vector2(0.42 - i * 0.02, 0.07), Vector2(0.3, 0.05)], Color("9c8a63").darkened(i * 0.04), 14)


# Roadside

## A road sign on two posts, facing +Z.
func road_sign(spot: Vector3, yaw: float, text: String, board := Color("2d5a45"), high := 1.9, letters := 0.26) -> void:
	kit.within(spot, yaw, func() -> void:
		var rows := text.split("\n")
		var wide := 0.0
		for row in rows:
			wide = maxf(wide, row.length() * letters * 0.62)
		wide += 0.5
		var tall := rows.size() * letters * 1.45 + 0.3
		for x: float in [-wide * 0.34, wide * 0.34]:
			kit.box("steel", Vector3(x, (high + tall) * 0.5 - 0.3, -0.06), Vector3(0.09, high + tall + 0.6, 0.06), GALVANISED)
			kit.column(Vector3(x, 0, -0.06), 0.08, high + tall)
		kit.box("steel", Vector3(0, high + tall * 0.5, 0), Vector3(wide, tall, 0.035), CREAM)
		kit.box("steel", Vector3(0, high + tall * 0.5, 0.012), Vector3(wide - 0.1, tall - 0.1, 0.035), board)
		kit.words(text, Vector3(0, high + tall * 0.5, 0.034), letters, Color("efece0"), 0.0, 0.0, 130.0))


func bench(spot: Vector3, yaw: float) -> void:
	kit.within(spot, yaw, func() -> void:
		for x: float in [-0.75, 0.75]:
			kit.bevel("concrete", Vector3(x, 0.2, 0), Vector3(0.14, 0.4, 0.48), CONCRETE, 0.03)
			kit.beam("steel", Vector3(x, 0.4, -0.2), Vector3(x, 0.92, -0.34), 0.06, 0.05, DARK)
		for i in 3:
			kit.box("boards", Vector3(0, 0.43, -0.15 + i * 0.16), Vector3(1.9, 0.05, 0.14), TIMBER)
			kit.turned("boards", Vector3(0, 0.6 + i * 0.13, -0.24 - i * 0.035), Vector3(1.9, 0.11, 0.04), Vector3(-15, 0, 0), TIMBER)
		kit.solid(Vector3(0, 0.23, 0), Vector3(1.9, 0.46, 0.5)))


func utility_pole(spot: Vector3, yaw: float, tall := 10.5) -> void:
	kit.within(spot, yaw, func() -> void:
		kit.rod("boards", Vector3(0, -0.8, 0), Vector3(0, tall, 0), 0.17, 0.11, CREOSOTE.lightened(0.1), 8)
		kit.box("boards", Vector3(0, tall - 0.7, 0.13), Vector3(2.5, 0.13, 0.1), CREOSOTE)
		for x: float in [-1.1, -0.45, 1.1]:
			kit.rod("flat", Vector3(x, tall - 0.64, 0.13), Vector3(x, tall - 0.44, 0.13), 0.05, 0.035, Color("5e7a78"), 6)
		kit.column(Vector3(0, -0.4, 0), 0.17, tall))


# Nature

## An evergreen about one unit wide at the skirt and ten tall: rings of drooping boughs that get
## shorter towards a thin leader.
func _pine_mesh(form: int, layers: int, points: int) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 90 + form
	kit.rod("boards", Vector3(0, -0.3, 0), Vector3(0, 9.6, 0), 0.17, 0.03, Color("54463a"), 6, false)
	var bottom: float = [1.5, 2.3, 1.1][form]
	var spread: float = [2.05, 1.75, 2.35][form]
	for layer in layers:
		var t := float(layer) / layers
		var y := lerpf(bottom, 9.3, pow(t, 0.92))
		var wide := spread * pow(1.0 - t, 0.85) * luck.randf_range(0.86, 1.12) + 0.12
		var drop := wide * 0.42 + 0.12
		var rise := (9.3 - bottom) / layers * 1.35 + 0.1
		var inner := PackedVector3Array()
		var middle := PackedVector3Array()
		var outer := PackedVector3Array()
		var turn := luck.randf() * TAU
		for i in points * 2:
			var angle := turn + TAU * i / (points * 2)
			var out := Vector3(sin(angle), 0, cos(angle))
			var tip := i % 2 == 0
			var far := wide * (luck.randf_range(0.82, 1.15) if tip else luck.randf_range(0.42, 0.55))
			inner.append(Vector3(0, y + rise, 0) + out * 0.05)
			middle.append(Vector3(0, y + rise * 0.3 - (0.05 if tip else 0.0), 0) + out * far * 0.52)
			outer.append(Vector3(0, y - (drop * luck.randf_range(0.7, 1.15) if tip else drop * 0.12), 0) + out * far)
		for ring: PackedVector3Array in [inner, middle, outer]:
			ring.append(ring[0])
		var deep := Color(0.52, 0.55, 0.52)
		kit.skin("needles", [outer, middle, inner], [Color(1.0, 1.0, 0.94), Color(0.72, 0.76, 0.72)], true)
		if layers < 8:
			continue
		var under := PackedVector3Array()
		for i in inner.size():
			under.append(Vector3(0, y + rise * 0.1, 0) + (inner[i] - Vector3(0, y + rise, 0)))
		kit.skin("needles", [under, outer], [deep.darkened(0.35)], true)


func pine(spot: Vector3, yaw: float, tall: float, form: int, tint: Color, solid_too := true) -> void:
	var size := tall / 10.0
	var wide := size * 1.08
	var place := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(wide, size, wide)), spot)
	kit.stamp("pine%d" % form, meshes.get("pine%d" % form), place, Color(tint.r, tint.g, tint.b, 1.0), 105.0, meshes.get("pine%d_far" % form))
	if solid_too:
		kit.column(spot - Vector3(0, 0.5, 0), 0.3, 5.0)


func _bush_mesh(form: int) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 40 + form
	for blob in 4 + form:
		var middle := Vector3(luck.randf_range(-0.5, 0.5), luck.randf_range(0.2, 0.5), luck.randf_range(-0.5, 0.5))
		var size := luck.randf_range(0.36, 0.6)
		var rows: Array[PackedVector3Array] = []
		for ring in 5:
			var lift := -PI * 0.5 + PI * ring / 4.0
			var row := PackedVector3Array()
			for i in 8:
				var angle := TAU * i / 7.0
				var rough := 1.0 + 0.2 * sin(i % 7 * 2.7 + ring * 1.9 + blob)
				row.append(middle + Vector3(sin(angle) * cos(lift), sin(lift) * 0.8, cos(angle) * cos(lift)) * size * rough)
			rows.append(row)
		kit.skin("needles", rows, [Color(0.5, 0.52, 0.5), Color(0.75, 0.78, 0.72), Color(1, 1, 0.95), Color(1.1, 1.1, 1.0)], true)


func bush(spot: Vector3, yaw: float, size: float, form: int, tint: Color) -> void:
	kit.stamp("bush%d" % form, meshes.get("bush%d" % form), Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size * 0.85, size)), spot), Color(tint.r, tint.g, tint.b, 1.0), 150.0, null, false)


func _tuft_mesh() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 7
	for i in 16:
		var angle := luck.randf() * TAU
		var out := Vector3(sin(angle), 0, cos(angle))
		var side := out.cross(Vector3.UP) * 0.035
		var foot := out * luck.randf() * 0.2
		var tip := foot + out * luck.randf_range(0.15, 0.4) + Vector3(0, luck.randf_range(0.45, 0.95), 0)
		var mid := foot.lerp(tip, 0.55) + Vector3(0, 0.1, 0)
		for face: float in [1.0, -1.0]:
			kit.quad("flat", foot - side * face, foot + side * face, mid + side * face * 0.8, mid - side * face * 0.8, Color(0.62, 0.64, 0.55))
			kit.quad("flat", mid - side * face * 0.8, mid + side * face * 0.8, tip, tip, Color(0.95, 0.95, 0.85))


func tuft(spot: Vector3, yaw: float, size: float, tint: Color) -> void:
	kit.stamp("tuft", meshes.get("tuft"), Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), spot), tint, 95.0, null, false)


## A blunt boulder about a metre across: a rough ball cut flat by a few planes.
static func _rock_points(form: int) -> PackedVector3Array:
	var luck := RandomNumberGenerator.new()
	luck.seed = 300 + form
	var cuts: Array[Plane] = []
	for i in 9:
		var way := Vector3(luck.randf_range(-1, 1), luck.randf_range(-0.6, 1), luck.randf_range(-1, 1)).normalized()
		cuts.append(Plane(way, luck.randf_range(0.36, 0.5)))
	cuts.append(Plane(Vector3(0.1, 1, 0.05).normalized(), 0.34))
	var spots := PackedVector3Array()
	for ring in 7:
		var lift := -PI * 0.5 + PI * ring / 6.0
		for i in 10:
			var angle := TAU * (i + ring * 0.5) / 10.0
			var p := Vector3(sin(angle) * cos(lift), sin(lift) * 0.8, cos(angle) * cos(lift)) * 0.62
			for cut in cuts:
				var over := cut.distance_to(p)
				if over > 0.0:
					p -= cut.normal * over
			spots.append(p)
	return spots


func _rock_mesh(form: int) -> void:
	var spots := rocks[form]
	for ring in 6:
		for i in 10:
			var a := spots[ring * 10 + i]
			var b := spots[ring * 10 + (i + 1) % 10]
			var c := spots[(ring + 1) * 10 + (i + 1) % 10]
			var d := spots[(ring + 1) * 10 + i]
			for face: Array in [[a, b, c], [a, c, d]]:
				var n: Vector3 = (face[1] - face[0]).cross(face[2] - face[0])
				if n.length_squared() < 0.0000001:
					continue
				var tone := lerpf(0.62, 1.12, n.normalized().y * 0.5 + 0.5)
				kit.quad("rock", face[0], face[1], face[2], face[2], Color(tone, tone, tone))


## A boulder. Its solid is the shape you see.
func rock(spot: Vector3, turn: Vector3, size: Vector3, form: int, tint: Color, solid_too := true) -> void:
	var basis := Basis.from_euler(turn) * Basis.from_scale(size)
	kit.stamp("rock%d" % form, meshes.get("rock%d" % form), Transform3D(basis, spot), Color(tint.r, tint.g, tint.b, 1.0), 0.0 if size.x > 3.0 else 200.0)
	if solid_too:
		var corners := PackedVector3Array()
		for p in rocks[form]:
			corners.append(spot + basis * p)
		kit.convex(corners)


## A six-sided basalt column one metre across the corners and one tall, with a worn top.
func _pillar_mesh() -> void:
	var rings: Array[PackedVector3Array] = []
	for step: Vector2 in [Vector2(0.5, 0), Vector2(0.5, 0.5), Vector2(0.5, 0.985), Vector2(0.42, 1.0)]:
		var row := PackedVector3Array()
		for i in 7:
			row.append(Vector3(sin(TAU * i / 6.0) * step.x, step.y, cos(TAU * i / 6.0) * step.x))
		rings.append(row)
	for level in 3:
		for i in 6:
			var tone: float = [0.82, 1.0, 0.9, 0.74, 1.06, 0.92][i] * [0.96, 1.0, 1.3][level]
			kit.quad("rock", rings[level][i], rings[level][i + 1], rings[level + 1][i + 1], rings[level + 1][i], Color(tone, tone, tone))
	var cap := rings[3].slice(0, 6)
	kit.fan("rock", cap, Color(1.22, 1.24, 1.2))


func pillar(foot: Vector3, across: float, tall: float, yaw: float, tint: Color, solid_too := true) -> void:
	kit.stamp("pillar", meshes.get("pillar"), Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(across, tall, across)), foot), Color(tint.r, tint.g, tint.b, 1.0))
	if solid_too:
		kit.column(foot, across * 0.46, tall)


## A bleached log washed up on the beach.
func driftwood(spot: Vector3, yaw: float, long: float, thick: float) -> void:
	kit.within(spot, yaw, func() -> void:
		var tint := Color("a59c8c")
		kit.rod("boards", Vector3(0, thick * 0.7, -long * 0.5), Vector3(0, thick * 0.8, long * 0.5), thick, thick * 0.6, tint, 8)
		kit.rod("boards", Vector3(0, thick, long * 0.1), Vector3(long * 0.12, thick * 3.4, long * 0.25), thick * 0.3, thick * 0.1, tint, 5)
		for i in 5:
			var turn := TAU * i / 5.0
			kit.rod("boards", Vector3(0, thick * 0.7, -long * 0.48), Vector3(cos(turn) * thick * 2.0, thick * 0.9 + sin(turn) * thick * 1.7, -long * 0.53), thick * 0.35, thick * 0.08, tint.darkened(0.1), 5)
		kit.solid(Vector3(0, thick * 0.75, 0), Vector3(thick * 1.7, thick * 1.5, long)))
