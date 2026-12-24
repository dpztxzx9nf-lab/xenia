extends RefCounted
## The Port of Kelp Bay: a concrete pier with a container yard, three gantry cranes, a transit
## shed that can be walked through, a truck park and a gate on the highway.

const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")
const Props := preload("res://scripts/regions/coastal_harbor/coastal_props.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")

const Y := Layout.PORT
const CRANE_PAINT := Color("c4632c")
const SHED := Rect2(26, -66, 28, 40)
const SHED_WALL := 8.0
const SHED_RIDGE := 10.8
const CLADDING := Color("7f949b")
## Container rows by the X of their middle stack, and the bays along Z with lanes between them.
const ROWS: Array[float] = [-33.0, -16.0, 1.0]
const BAYS: Array[float] = [-60.0, -47.2, -26.0, -13.2, -0.4, 21.0, 33.8, 55.0, 67.8, 80.6]
## How many boxes stand in each of a bay's three stacks, for each row. 9 is an open box.
const STACKS: Array = [
	[[2, 3, 2], [3, 4, 2], [1, 3, 3], [2, 2, 9], [3, 4, 3], [2, 3, 1], [1, 9, 2], [3, 3, 4], [2, 4, 3], [1, 2, 2]],
	[[3, 2, 1], [2, 9, 2], [3, 3, 2], [4, 3, 1], [1, 2, 0], [3, 4, 3], [2, 2, 2], [9, 1, 2], [3, 2, 3], [2, 3, 1]],
	[[1, 2, 2], [2, 3, 1], [0, 1, 9], [2, 2, 1], [3, 1, 0], [1, 2, 1], [2, 2, 2], [1, 2, 9], [2, 1, 1], [0, 2, 1]],
]

var kit: Kit
var props: Props
var land: Layout


func _init(with: Props, layout: Layout) -> void:
	props = with
	kit = with.kit
	land = layout


func build() -> void:
	kit.ground = Y - 0.1
	_pier()
	_paint()
	_yard()
	_walkway()
	_crane(-44.0, true)
	_crane(8.0, false)
	_crane(62.0, false)
	_shed()
	_trucks()
	_gate()
	_clutter()
	kit.ground = NAN


func _pier() -> void:
	var area := Layout.PIER
	var luck := RandomNumberGenerator.new()
	luck.seed = 2
	kit.wear = 0.55
	const SLAB := 8.0
	for j in ceili(area.size.y / SLAB):
		for i in ceili(area.size.x / SLAB):
			var a := area.position + Vector2(i, j) * SLAB
			var b := (a + Vector2.ONE * SLAB).min(area.end)
			var tint := Color("8e908b").darkened(luck.randf_range(0.0, 0.09))
			kit.quad("concrete", Vector3(a.x, Y, b.y), Vector3(b.x, Y, b.y), Vector3(b.x, Y, a.y), Vector3(a.x, Y, a.y), tint)
	kit.footing = "paving"
	# Several slabs, so that each body stays near what it holds up.
	for j in 2:
		for i in 2:
			var size := Vector2(area.size.x, area.size.y) * 0.5
			var middle := area.position + size * (Vector2(i, j) + Vector2(0.5, 0.5))
			kit.solid(Vector3(middle.x, Y - 0.7, middle.y), Vector3(size.x, 1.4, size.y))
	kit.ground = NAN
	var edge := Color("7d7f79")
	var corners: Array[Vector2] = [area.position, Vector2(area.position.x, area.end.y), area.end, Vector2(area.end.x, area.position.y)]
	for i in 4:
		if i == 2:
			continue
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var way := (b - a).normalized()
		var long := a.distance_to(b)
		var out := Vector2(-way.y, way.x)
		for k in ceili(long / 6.0):
			var from := a + way * k * 6.0
			var to := a + way * minf((k + 1) * 6.0, long)
			var wall := Vector3(0, -1.4, 0)
			var p := Vector3(from.x, Y, from.y)
			var q := Vector3(to.x, Y, to.y)
			kit.quad("concrete", p + wall, q + wall, q, p, edge)
			# A yellow kerb that stops wheels, not people.
			var inward := Vector3(-out.x, 0, -out.y) * 0.2
			if i == 2 or (i == 1 and to.x > 52.0) or (i == 3 and from.x > 52.0):
				continue
			var middle := (p + q) * 0.5 + inward
			kit.within(middle, rad_to_deg(atan2(way.x, way.y)), kit.bevel.bind("concrete", Vector3(0, 0.13, 0), Vector3(0.34, 0.26, 5.6), Props.SAFETY.darkened(0.12), 0.05, true))
			var foot := (p + q) * 0.5 + inward * 6.0
			for row in 3:
				var inside := foot + inward * row * 25.0
				kit.stamp("pile", props.meshes.get("pile"), Transform3D(Basis.from_scale(Vector3(1.2, 9.0, 1.2)), Vector3(inside.x, Y - 10.2, inside.z)), Color(0.45, 0.45, 0.42, 1.0))
	kit.footing = "step_metal"
	for i in 14:
		var z := area.position.y + 9.0 + i * 12.4
		props.bollard(Vector3(area.position.x + 1.1, Y, z))
		# Rubber fenders on the quay face.
		var x := area.position.x - 0.35
		kit.box("flat", Vector3(x, Y - 1.5, z + 5.0), Vector3(0.7, 2.7, 1.5), Props.RUBBER)
		kit.box("steel", Vector3(x - 0.4, Y - 1.4, z + 5.0), Vector3(0.12, 3.1, 1.9), Props.DARK)
	kit.ground = Y - 0.1
	# Sheer walls where the pier meets the land, closed in with rock.
	var stones := RandomNumberGenerator.new()
	stones.seed = 44
	for i in 26:
		var south := i >= 13
		var x := 44.0 + (i % 13) * 1.9
		var z := area.end.y + stones.randf_range(1.0, 3.6) if south else area.position.y - stones.randf_range(1.0, 3.6)
		var size := stones.randf_range(1.6, 3.0)
		var level := maxf(land.soil_at(x, z), Layout.WADE)
		props.rock(Vector3(x, level + size * 0.2, z), Vector3(stones.randf(), stones.randf() * TAU, stones.randf()), Vector3(size, size * 0.85, size), i % 4, Color("5e6265").darkened(stones.randf() * 0.2))


## Flat paint on the concrete. It casts no shadow and stops being drawn far away.
func _stripe(x: float, z: float, wide: float, deep: float, tint: Color) -> void:
	kit.quad("flat", Vector3(x - wide * 0.5, Y + 0.012, z + deep * 0.5), Vector3(x + wide * 0.5, Y + 0.012, z + deep * 0.5), Vector3(x + wide * 0.5, Y + 0.012, z - deep * 0.5), Vector3(x - wide * 0.5, Y + 0.012, z - deep * 0.5), tint)


func _paint() -> void:
	kit.shade = false
	kit.reach = 330.0
	var white := Color("b9b9b0")
	var yellow := Color("b98f2c")
	for x: float in [-70.0, -52.0]:
		# Crane rails, set flush in the concrete.
		kit.quad("steel", Vector3(x - 0.3, Y + 0.008, 103), Vector3(x + 0.3, Y + 0.008, 103), Vector3(x + 0.3, Y + 0.008, -73), Vector3(x - 0.3, Y + 0.008, -73), Color("4a4d4e"))
		kit.quad("steel", Vector3(x - 0.06, Y + 0.02, 103), Vector3(x + 0.06, Y + 0.02, 103), Vector3(x + 0.06, Y + 0.02, -73), Vector3(x - 0.06, Y + 0.02, -73), Color("8d8882"))
	for x: float in [-48.6, -40.2, 7.2, 15.4]:
		for i in 22:
			_stripe(x, -72.0 + i * 8.0, 0.14, 5.0, yellow)
	for x: float in [-24.5, -7.5]:
		for i in 28:
			_stripe(x, -72.0 + i * 6.2, 0.12, 2.6, white)
	for row in ROWS:
		for bay in BAYS:
			for x: float in [-4.1, 4.1]:
				_stripe(row + x, bay, 0.1, 12.3, white)
	for i in 8:
		_stripe(25.0 + i * 4.9, 60.0, 0.12, 21.0, white)
		_stripe(25.0 + i * 4.9, 88.0, 0.12, 20.0, white)
	for i in 7:
		_stripe(20.0 + i * 5.6, 13.0, 3.0, 0.16, yellow)
	for i in 6:
		_stripe(20.8, -61.5 + i * 0.9, 3.6, 0.45, yellow)
	kit.words("4", Vector3(20.4, Y + 0.02, -38), 5.0, white, 90.0, -90.0, 150.0)
	kit.words("SLOW", Vector3(44, Y + 0.02, 8), 2.4, white, -90.0, -90.0, 150.0)
	kit.shade = true
	kit.reach = 0.0


func _yard() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 31
	kit.footing = "step_metal"
	for r in ROWS.size():
		for b in BAYS.size():
			for column in 3:
				var tall: int = STACKS[r][b][column]
				var x := ROWS[r] + (column - 1) * 2.62
				if tall == 9:
					props.open_container(Vector3(x, Y, BAYS[b]), 180.0, Props.PAINTS[(r + b) % 4])
					props.container(Vector3(x, Y + Props.TALL, BAYS[b]), 0.0, Props.PAINTS[(r * 2 + b) % 9], 0.5)
					continue
				for level in tall:
					var paint := Props.PAINTS[luck.randi() % 9]
					var spot := Vector3(x + luck.randf_range(-0.05, 0.05), Y + level * Props.TALL, BAYS[b] + luck.randf_range(-0.1, 0.1))
					var label := luck.randi() % 6 if luck.randf() < 0.45 and (column != 1 or level > 1) else -1
					var short := luck.randf() < 0.14 and level == tall - 1
					var turn := 180.0 if luck.randf() < 0.5 else 0.0
					if short:
						for end: float in [-3.07, 3.07]:
							props.container(spot + Vector3(0, 0, end), turn, paint if end < 0.0 else Props.PAINTS[luck.randi() % 9], luck.randf_range(0.25, 0.6), true)
					else:
						props.container(spot, turn, paint, luck.randf_range(0.2, 0.62), false, label)
	# A few boxes set down across the lanes, to break up the long views.
	for loose: Array in [[Vector3(-24.6, Y, 45.0), 78.0, 4, 0.7], [Vector3(-7.6, Y, -37.0), 96.0, 1, 0.4], [Vector3(11.8, Y, 48.0), 12.0, 7, 0.6], [Vector3(-44.0, Y, 95.0), 90.0, 0, 0.8], [Vector3(-44.0, Y + 2.6, 95.2), 88.0, 5, 0.4]]:
		props.container(loose[0], loose[1], Props.PAINTS[loose[2]], loose[3], false, loose[2] % 6)


## Stairs onto the stacks and a steel bridge over one lane.
func _walkway() -> void:
	var steel := Props.SAFETY.darkened(0.08)
	var high := Props.TALL * 2.0
	kit.wear = 0.45
	kit.within(Vector3(5.6, Y, 31.0), 0.0, func() -> void:
		var top := props.stair_tower(steel, 2, high * 0.5, 3.4, 1.0)
		props.railing([Vector3(1.8, top.y, 1.2), Vector3(-0.5, top.y, 1.2)], steel)
		props.railing([Vector3(1.8, top.y, 1.2), Vector3(1.8, top.y, 0.05)], steel))
	var y := Y + high
	props.platform(Vector3(-7.6, y + 0.02, 33.8), Vector2(9.7, 1.8), steel)
	for z: float in [32.92, 34.68]:
		props.railing([Vector3(-12.4, y + 0.02, z), Vector3(-2.8, y + 0.02, z)], steel)
	for x: float in [-11.6, -3.6]:
		kit.beam("steel", Vector3(x, y - 0.2, 33.8), Vector3(x + (1.6 if x < -8.0 else -1.6), y - 1.7, 33.8), 0.12, 0.12, steel)
	# Handrails on the seaward edge of the stacks it leads to.
	props.railing([Vector3(-19.8, y, 28.2), Vector3(-19.8, y, 39.4)], steel)


## A ship-to-shore gantry crane. The water is towards -X and the rails are 18 m apart.
func _crane(z: float, raised: bool) -> void:
	kit.wear = 0.42
	kit.footing = "step_metal"
	kit.within(Vector3(-61, Y, z), 0.0, func() -> void:
		var paint := CRANE_PAINT
		var dim := paint.darkened(0.18)
		var white := Color("c9c8bf")
		for x: float in [-9.0, 9.0]:
			# Bogies and the sill beam that ties each pair of legs together.
			for end: float in [-1.0, 1.0]:
				for k in 4:
					var spot := Vector3(x, 0.42, end * (6.3 + k * 1.25))
					kit.rod("steel", spot - Vector3(0.12, 0, 0), spot + Vector3(0.12, 0, 0), 0.4, 0.4, Props.DARK, 14)
				kit.bevel("steel", Vector3(x, 0.95, end * 6.9), Vector3(0.75, 0.62, 2.4), Props.DARK, 0.08)
				kit.bevel("steel", Vector3(x, 0.95, end * 9.45), Vector3(0.75, 0.62, 2.4), Props.DARK, 0.08)
				kit.solid(Vector3(x, 0.7, end * 8.2), Vector3(0.9, 1.4, 5.2))
				kit.bevel("steel", Vector3(x, 1.0, end * 11.1), Vector3(0.5, 0.5, 0.6), Props.SAFETY, 0.06)
				kit.bevel("steel", Vector3(x, 15.8, end * 8.2), Vector3(1.35, 27.4, 1.15), paint, 0.1, true)
			kit.bevel("steel", Vector3(x, 2.35, 0), Vector3(1.15, 1.7, 19.4), paint, 0.1, true)
			kit.bevel("steel", Vector3(x, 14.2, 0), Vector3(1.0, 1.3, 15.4), paint, 0.1, true)
			kit.bevel("steel", Vector3(x, 28.6, 0), Vector3(1.3, 1.8, 18.0), paint, 0.1)
			for end: float in [-1.0, 1.0]:
				kit.beam("steel", Vector3(x, 14.6, end * 7.6), Vector3(x, 27.8, end * 0.6), 0.5, 0.5, dim)
		for end: float in [-1.0, 1.0]:
			kit.bevel("steel", Vector3(0, 13.9, end * 8.2), Vector3(17.0, 1.3, 1.0), paint, 0.1, true)
			kit.beam("steel", Vector3(8.4, 14.6, end * 8.2), Vector3(-8.4, 27.6, end * 8.2), 0.62, 0.62, dim)
			# Backreach: the girders behind the hinge.
			kit.bevel("steel", Vector3(6.6, 30.6, end * 2.5), Vector3(33.0, 1.9, 0.85), paint, 0.1)
			kit.rod("steel", Vector3(9, 29.4, end * 8.0), Vector3(-7.6, 46.4, end * 1.5), 0.42, 0.34, paint, 8, false)
			kit.bevel("steel", Vector3(-8.6, 38.0, end * 4.8), Vector3(0.1, 0.1, 0.1), paint, 0.02)
			kit.beam("steel", Vector3(-9, 29.4, end * 8.0), Vector3(-8.4, 46.6, end * 1.5), 0.9, 0.8, paint)
			kit.rod("steel", Vector3(-8.2, 46.6, end * 1.4), Vector3(22.0, 31.8, end * 2.5), 0.15, 0.15, dim, 6, false)
		for i in 6:
			kit.box("steel", Vector3(-8.0 + i * 6.0, 30.2, 0), Vector3(0.45, 0.7, 4.6), dim)
		kit.bevel("steel", Vector3(-8.4, 46.9, 0), Vector3(1.5, 1.1, 4.2), paint, 0.1)
		kit.bevel("steel", Vector3(-8.75, 38.0, 0), Vector3(0.6, 0.7, 8.6), dim, 0.06)
		kit.rod("steel", Vector3(-8.4, 47.4, 0), Vector3(-8.4, 51.0, 0), 0.06, 0.03, Props.GALVANISED, 6)
		kit.box("glow", Vector3(-8.4, 47.7, 1.6), Vector3(0.3, 0.4, 0.3), Color("c8382a"))
		# Machinery house over the backreach.
		kit.bevel("sheet", Vector3(14.5, 33.7, 0), Vector3(10.5, 4.2, 6.6), white, 0.1)
		kit.box("steel", Vector3(14.5, 35.95, 0), Vector3(10.9, 0.3, 7.0), dim)
		for i in 3:
			kit.box("glass", Vector3(11.4 + i * 3.1, 34.2, 3.32), Vector3(1.3, 1.0, 0.05), Color("26333a"))
		props.railing([Vector3(9.0, 31.6, 3.9), Vector3(22.6, 31.6, 3.9), Vector3(22.6, 31.6, -3.9), Vector3(9.0, 31.6, -3.9)], Props.SAFETY, 1.05, false)
		kit.box("steel", Vector3(15.8, 31.55, 0), Vector3(13.8, 0.1, 7.9), dim)
		kit.words("KELP BAY", Vector3(3.4, 30.62, 2.95), 1.5, Color("ece7da"), 0.0, 0.0, 420.0)
		kit.words("KELP BAY", Vector3(3.4, 30.62, -2.95), 1.5, Color("ece7da"), 180.0, 0.0, 420.0)
		# The boom, hinged by the waterside legs.
		var lift := deg_to_rad(-79.0 if raised else 0.0)
		kit.inside(Transform3D(Basis(Vector3.BACK, lift), Vector3(-10.4, 30.6, 0)), func() -> void:
			for end: float in [-1.0, 1.0]:
				kit.bevel("steel", Vector3(-19.5, 0, end * 2.5), Vector3(38.6, 1.7, 0.75), paint, 0.1)
				props.railing([Vector3(-0.6, 0.85, end * 3.1), Vector3(-38.0, 0.85, end * 3.1)], Props.SAFETY, 1.05, false)
			for i in 9:
				kit.box("steel", Vector3(-1.5 - i * 4.6, -0.2, 0), Vector3(0.4, 0.7, 4.6), dim)
			kit.bevel("steel", Vector3(-39.0, 0, 0), Vector3(0.9, 1.7, 6.0), paint, 0.1)
			kit.box("glow", Vector3(-39.6, 0.6, 0), Vector3(0.2, 0.3, 0.3), Color("c8382a")))
		var tip := Transform3D(Basis(Vector3.BACK, lift), Vector3(-10.4, 30.6, 0))
		for end: float in [-1.0, 1.0]:
			for out: float in [-15.0, -33.0]:
				var hold: Vector3 = tip * Vector3(out, 0.9, end * 2.4)
				kit.rod("steel", Vector3(-8.7, 46.8, end * 1.3), hold, 0.16, 0.16, dim, 6, false)
		# Trolley, driver's cab and spreader.
		var trolley := -26.0 if not raised else 2.0
		if z > 40.0:
			trolley = 0.5
		kit.bevel("steel", Vector3(trolley, 29.2, 0), Vector3(4.6, 0.9, 5.4), Props.GALVANISED.darkened(0.2), 0.08)
		kit.bevel("steel", Vector3(trolley + 3.6, 27.6, 1.4), Vector3(2.1, 2.3, 2.0), white, 0.1)
		kit.box("glass", Vector3(trolley + 3.6, 27.3, 1.4), Vector3(2.16, 1.4, 2.06), Color("1f2b31"))
		if not raised:
			var hook := 15.5 if z < 40.0 else 8.4
			for x: float in [-1.0, 1.0]:
				for end: float in [-2.2, 2.2]:
					kit.rod("flat", Vector3(trolley + x, 28.8, end * 0.8), Vector3(trolley + x, hook + 3.4, end), 0.035, 0.035, Props.DARK, 4, false)
			kit.bevel("steel", Vector3(trolley, hook + 3.3, 0), Vector3(2.0, 0.5, 5.0), Props.SAFETY, 0.06)
			kit.bevel("steel", Vector3(trolley, hook + 2.85, 0), Vector3(0.7, 0.42, 12.0), Props.SAFETY, 0.06)
			for end: float in [-6.0, 6.0]:
				kit.box("steel", Vector3(trolley, hook + 2.8, end), Vector3(2.4, 0.4, 0.3), Props.SAFETY)
			props.container(Vector3(trolley, hook, 0), 0.0, Props.PAINTS[4 if z < 40.0 else 0], 0.4, false, 5)
		# Stairs up the landward leg to the portal beam, which is a lookout over the whole yard.
		kit.within(Vector3(11.0, 0, 5.2), 0.0, func() -> void:
			var top := props.stair_tower(Props.GALVANISED.darkened(0.12), 5, 2.992, 3.5, 0.95)
			props.railing([Vector3(1.68, top.y, top.z + 0.6), Vector3(1.68, top.y, top.z - 0.6), Vector3(-0.5, top.y, top.z - 0.6)], Props.SAFETY))
		props.platform(Vector3(9.09, 14.96, 0), Vector2(2.78, 14.4), dim)
		props.railing([Vector3(7.7, 14.96, 7.2), Vector3(7.7, 14.96, -7.2), Vector3(10.3, 14.96, -7.2), Vector3(10.3, 14.96, -1.0)], Props.SAFETY)
		props.railing([Vector3(10.3, 14.96, 2.2), Vector3(10.3, 14.96, 7.2), Vector3(7.7, 14.96, 7.2)], Props.SAFETY))


func _shed() -> void:
	var area := SHED
	var a := Vector3(area.position.x, Y, area.position.y)
	var b := Vector3(area.end.x, Y, area.position.y)
	var c := Vector3(area.end.x, Y, area.end.y)
	var d := Vector3(area.position.x, Y, area.end.y)
	kit.footing = "paving"
	kit.wear = 0.4
	var trim := Color("48575e")
	# West side with two truck doors, south gable with one, and a small door at the back.
	props.wall(a, d, SHED_WALL, 0.24, "sheet", CLADDING, [[10.0, 6.0, 0.0, 5.4], [29.0, 6.0, 0.0, 5.4]], trim)
	props.wall(d, c, SHED_WALL, 0.24, "sheet", CLADDING, [[5.0, 1.5, 0.0, 2.4], [15.0, 7.0, 0.0, 5.6]], trim)
	props.wall(c, b, SHED_WALL, 0.24, "sheet", CLADDING, [[8.0, 1.5, 0.0, 2.4], [32.0, 1.5, 0.0, 2.4]], trim)
	props.wall(b, a, SHED_WALL, 0.24, "sheet", CLADDING, [], trim)
	var middle := area.get_center()
	var half := area.size.x * 0.5
	var slope := atan2(SHED_RIDGE - SHED_WALL, half)
	var wide := half / cos(slope) + 0.7
	for side: float in [-1.0, 1.0]:
		# Gable triangles.
		for z: float in [area.position.y, area.end.y]:
			var out := 1.0 if z > middle.y else -1.0
			for face: float in [out, -out]:
				var x := half * face
				var at := z + face * 0.12
				if side > 0.0:
					kit.quad("sheet", Vector3(middle.x - x, Y + SHED_WALL, at), Vector3(middle.x + x, Y + SHED_WALL, at), Vector3(middle.x, Y + SHED_RIDGE, at), Vector3(middle.x, Y + SHED_RIDGE, at), CLADDING)
		var mid := Vector3(middle.x + side * (half * 0.5 + 0.3), Y + (SHED_WALL + SHED_RIDGE) * 0.5 + 0.02, middle.y)
		kit.turned("sheet", mid, Vector3(wide, 0.16, area.size.y + 1.4), Vector3(0, 0, -side * rad_to_deg(slope)), Color("66757a"), true)
		for i in 4:
			kit.turned("glow", mid + Vector3(0, 0, -14.4 + i * 9.6), Vector3(5.0, 0.2, 1.3), Vector3(0, 0, -side * rad_to_deg(slope)), Color("b9c4c6"))
	# Concrete upstand round the foot of the walls, and frames every 8 m.
	for run: Array in [[a, Vector3(a.x, Y, a.z + 6.9)], [Vector3(a.x, Y, a.z + 13.1), Vector3(a.x, Y, a.z + 25.9)], [Vector3(a.x, Y, a.z + 32.1), d], [b, Vector3(b.x, Y, b.z + 7.1)], [Vector3(b.x, Y, b.z + 8.9), Vector3(b.x, Y, b.z + 31.1)], [Vector3(b.x, Y, b.z + 32.9), c]]:
		var long: float = run[0].distance_to(run[1])
		kit.box("concrete", (run[0] + run[1]) * 0.5 + Vector3(0, 0.5, 0), Vector3(0.42, 1.0, long), Props.CONCRETE.darkened(0.12))
	for i in 6:
		var z := area.position.y + 0.4 + i * (area.size.y - 0.8) / 5.0
		for side: float in [-1.0, 1.0]:
			var x := middle.x + side * (half - 0.4)
			kit.box("steel", Vector3(x, Y + SHED_WALL * 0.5, z), Vector3(0.36, SHED_WALL, 0.26), trim, true)
			kit.beam("steel", Vector3(x, Y + SHED_WALL - 0.2, z), Vector3(middle.x, Y + SHED_RIDGE - 0.35, z), 0.22, 0.32, trim)
			kit.beam("steel", Vector3(middle.x + side * half * 0.5, Y + SHED_WALL - 0.1, z), Vector3(middle.x + side * half * 0.5, Y + 9.2, z), 0.1, 0.1, trim)
		kit.beam("steel", Vector3(middle.x - half + 0.5, Y + SHED_WALL - 0.15, z), Vector3(middle.x + half - 0.5, Y + SHED_WALL - 0.15, z), 0.16, 0.2, trim)
	# Roller doors, wound up above their openings.
	for door: Array in [[Vector3(a.x, Y, a.z + 10.0), 90.0, 6.4], [Vector3(a.x, Y, a.z + 29.0), 90.0, 6.4], [Vector3(d.x + 15.0, Y, d.z), 0.0, 7.4]]:
		kit.within(door[0], door[1], func() -> void:
			var y: float = 5.75 if door[2] < 7.0 else 5.95
			kit.rod("sheet", Vector3(-door[2] * 0.5, y, 0.42), Vector3(door[2] * 0.5, y, 0.42), 0.36, 0.36, Color("9aa4a6"), 12)
			kit.box("sheet", Vector3(0, y - 0.55, 0.16), Vector3(door[2] - 0.5, 0.7, 0.07), Color("b0b6b4")))
		for side: float in [-1.0, 1.0]:
			var post: Vector3 = door[0] + Basis(Vector3.UP, deg_to_rad(door[1])) * Vector3(side * (door[2] * 0.5 + 0.25), 0, 0)
			props.guard_post(post + (Vector3(-0.7, 0, 0) if door[1] > 1.0 else Vector3(0, 0, 0.7)))
	kit.words("KELP BAY TERMINAL", Vector3(a.x - 0.15, Y + 6.9, middle.y), 1.35, Color("e4e2d6"), -90.0, 0.0, 260.0)
	kit.words("SHED 4", Vector3(middle.x, Y + 8.6, d.z + 0.15), 1.5, Color("e4e2d6"), 0.0, 0.0, 260.0)
	for z: float in [-61.0, -46.5, -31.0]:
		props.kit.box("steel", Vector3(b.x + 0.3, Y + 5.6, z), Vector3(0.5, 0.9, 1.4), Props.GALVANISED)
	_shed_inside(area)


func _shed_inside(area: Rect2) -> void:
	var left := area.position.x
	var right := area.end.x
	var north := area.position.y
	var steel := Color("3f5f78")
	# Office floor across the north end, with stairs along the west wall.
	kit.wear = 0.3
	props.platform(Vector3(left + 14.0, Y + 3.6, north + 3.4), Vector2(27.2, 6.2), steel)
	for i in 5:
		kit.box("steel", Vector3(left + 1.4 + i * 6.3, Y + 1.7, north + 6.3), Vector3(0.22, 3.4, 0.22), steel, true)
	props.railing([Vector3(left + 0.5, Y + 3.6, north + 6.4), Vector3(right - 4.6, Y + 3.6, north + 6.4)], Props.SAFETY)
	kit.within(Vector3(right - 3.6, Y, north + 11.4), 0.0, props.stairs.bind(3.6, 4.9, 1.3, steel))
	props.wall(Vector3(left + 3.0, Y + 3.6, north + 4.6), Vector3(left + 14.0, Y + 3.6, north + 4.6), 2.7, 0.12, "plaster", Color("b9bdb6"), [[2.0, 1.1, 0.0, 2.1], [5.4, 2.6, 1.0, 2.1], [8.9, 2.6, 1.0, 2.1]], steel)
	for x: float in [left + 3.0, left + 14.0]:
		props.wall(Vector3(x, Y + 3.6, north + 0.2), Vector3(x, Y + 3.6, north + 4.6), 2.7, 0.12, "plaster", Color("b9bdb6"))
	kit.box("plaster", Vector3(left + 8.5, Y + 6.34, north + 2.4), Vector3(11.3, 0.1, 4.7), Color("9da39f"), true)
	kit.bevel("boards", Vector3(left + 8.0, Y + 3.98, north + 1.2), Vector3(2.6, 0.76, 0.8), Props.TIMBER, 0.03, true)
	# Pallet racking down the east side and one island in the middle.
	for rack: Array in [[right - 1.4, -52.0], [right - 1.4, -45.8], [right - 1.4, -39.0], [left + 15.2, -49.0], [left + 15.2, -42.8]]:
		_rack(Vector3(rack[0], Y, rack[1]), int(absf(rack[0] + rack[1])))
	for spot: Array in [[left + 4.0, -45.0, 8.0], [left + 5.7, -44.6, -5.0], [left + 4.4, -43.0, 20.0], [left + 8.6, -31.0, 0.0], [left + 21.8, -30.0, 12.0], [left + 23.4, -29.4, -9.0]]:
		props.cargo(Vector3(spot[0], Y, spot[1]), spot[2], Color("a08a64").darkened(fmod(absf(spot[0]), 0.2)), 0.9 + fmod(absf(spot[1]), 0.5))
	props.cargo(Vector3(left + 4.2, Y + 1.05, -44.9), 14.0, Color("8b7a5c"), 0.8)
	props.forklift(Vector3(left + 9.6, Y, -39.0), 205.0)
	props.pallets(Vector3(left + 2.2, Y, -48.4), 4.0, 6)
	for i in 4:
		props.drum(Vector3(left + 1.5 + (i % 2) * 0.64, Y, -34.0 + (i / 2) * 0.64), Props.PAINTS[i])
	for i in 3:
		for x: float in [middle_x(area) - 6.5, middle_x(area) + 6.5]:
			var z := -57.0 + i * 12.0
			kit.rod("flat", Vector3(x, Y + 7.8, z), Vector3(x, Y + 7.0, z), 0.015, 0.015, Props.DARK, 4)
			kit.lathe("steel", Vector3(x, Y + 6.7, z), [Vector2(0.34, 0), Vector2(0.24, 0.16), Vector2(0.08, 0.3), Vector2(0, 0.32)], Color("39434a"), 12)
			kit.lathe("glow", Vector3(x, Y + 6.68, z), [Vector2(0, 0), Vector2(0.27, 0.02), Vector2(0.2, 0.1)], Color("fff0cc"), 12)
			kit.box("glow", Vector3(x, Y + 6.68, z), Vector3(0.4, 0.03, 0.4), Color("fff0cc"))
		kit.shade = true
	for z: float in [-54.0, -36.0]:
		kit.lamp(Vector3(middle_x(area), Y + 6.0, z), Color("ffe2b0"), 0.85, 19.0)


static func middle_x(area: Rect2) -> float:
	return area.get_center().x


func _rack(spot: Vector3, pick: int) -> void:
	var post := Color("35506e")
	for z: float in [-2.9, 0.0, 2.9]:
		for x: float in [-0.5, 0.5]:
			kit.box("steel", spot + Vector3(x, 2.5, z), Vector3(0.09, 5.0, 0.09), post)
	for level in 3:
		var y := 0.18 + level * 1.65
		for x: float in [-0.5, 0.5]:
			kit.box("steel", spot + Vector3(x, y, 0), Vector3(0.06, 0.13, 5.8), Color("c06a2c"))
		kit.box("boards", spot + Vector3(0, y + 0.07, 0), Vector3(1.0, 0.03, 5.7), Props.TIMBER)
		for i in 4:
			if (pick * 7 + level * 5 + i * 3) % 5 == 0:
				continue
			var tall := 0.7 + (pick + i * level) % 4 * 0.14
			kit.bevel("boards", spot + Vector3(0, y + 0.09 + tall * 0.5, -2.15 + i * 1.44), Vector3(0.9, tall, 1.15), Color("a8936c").darkened(((pick + i + level) % 4) * 0.08), 0.03)
	kit.solid(spot + Vector3(0, 2.6, 0), Vector3(1.1, 5.2, 5.9))


func _trucks() -> void:
	kit.footing = "step_metal"
	var none := Color(0, 0, 0, 0)
	for truck: Array in [
		[27.4, 55.0, 0.0, Color("8f2f29"), Props.PAINTS[1], false], [32.4, 54.6, 0.0, Color("2f5a7a"), Props.PAINTS[4], false], [37.3, 55.2, 0.0, Color("c9c5b6"), none, false],
		[47.1, 54.8, 0.0, Color("37694f"), Props.PAINTS[7], false], [52.0, 55.0, 0.0, Color("c38a2c"), Props.PAINTS[3], false],
		[29.8, 82.0, 0.0, Props.CREAM, none, true], [44.6, 82.0, 0.0, Color("d0a02e"), Props.PAINTS[5], true],
		[-61.0, 24.0, 180.0, Color("d0a02e"), Props.PAINTS[2], true], [-46.0, -22.0, 0.0, Props.CREAM, Props.PAINTS[0], true], [18.6, -6.0, 176.0, Color("d0a02e"), none, true],
	]:
		props.truck(Vector3(truck[0], Y, truck[1]), truck[2], truck[3], truck[4], truck[5])


func _gate() -> void:
	kit.footing = "step_dirt"
	kit.wear = 0.4
	# Fence along the landward edge, open at the gate.
	props.fence([Vector3(61.6, Y, -74.6), Vector3(61.6, Y, 0.2)])
	props.fence([Vector3(61.6, Y, 25.8), Vector3(61.6, Y, 104.6)])
	kit.footing = "paving"
	kit.within(Vector3(66.5, Y + 0.02, 13.0), 0.0, func() -> void:
		# The gatehouse stands on an island between the lanes.
		kit.bevel("concrete", Vector3(0, 0.08, 0), Vector3(9.0, 0.16, 3.4), Props.CONCRETE, 0.04, true)
		var paint := Color("c7c5b8")
		props.wall(Vector3(-2.4, 0.16, 1.4), Vector3(2.4, 0.16, 1.4), 2.7, 0.14, "plaster", paint, [[2.4, 3.0, 1.0, 2.2]], Color("48575e"), true)
		props.wall(Vector3(2.4, 0.16, 1.4), Vector3(2.4, 0.16, -1.4), 2.7, 0.14, "plaster", paint, [[1.4, 1.6, 1.0, 2.2]], Color("48575e"), true)
		props.wall(Vector3(2.4, 0.16, -1.4), Vector3(-2.4, 0.16, -1.4), 2.7, 0.14, "plaster", paint, [[2.4, 3.0, 1.0, 2.2]], Color("48575e"), true)
		props.wall(Vector3(-2.4, 0.16, -1.4), Vector3(-2.4, 0.16, 1.4), 2.7, 0.14, "plaster", paint, [[1.4, 1.0, 0.0, 2.1]], Color("48575e"))
		kit.bevel("steel", Vector3(0, 2.98, 0), Vector3(5.8, 0.24, 3.8), Color("48575e"), 0.06, true)
		for x: float in [-3.9, 3.9]:
			props.guard_post(Vector3(x, 0.16, 0)))
	# A canopy over both lanes with the port's name on it.
	kit.wear = 0.35
	for z: float in [0.8, 25.2]:
		kit.bevel("steel", Vector3(66.5, Y + 3.0, z), Vector3(0.5, 6.0, 0.5), Color("48575e"), 0.05, true)
		kit.bevel("concrete", Vector3(66.5, Y + 0.45, z), Vector3(1.0, 0.9, 1.0), Props.CONCRETE, 0.08, true)
	kit.bevel("steel", Vector3(66.5, Y + 6.6, 13.0), Vector3(1.1, 1.5, 25.4), Color("2d4d5c"), 0.08)
	kit.words("PORT OF KELP BAY", Vector3(67.08, Y + 6.6, 13.0), 1.15, Color("e8e4d6"), 90.0, 0.0, 320.0)
	kit.words("DRIVE SAFELY", Vector3(65.92, Y + 6.6, 13.0), 0.9, Color("e8e4d6"), -90.0, 0.0, 200.0)
	# Barrier arms, both raised so that the yard is open.
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(66.0, Y + 0.02, 13.0 + side * 2.6)
		kit.bevel("steel", foot + Vector3(0, 0.55, 0), Vector3(0.4, 1.1, 0.4), Props.SAFETY, 0.05, true)
		kit.inside(Transform3D(Basis(Vector3.RIGHT, -side * deg_to_rad(76.0)), foot + Vector3(0, 1.0, 0)), func() -> void:
			for i in 8:
				kit.box("steel", Vector3(0, 0, side * (0.45 + i * 0.7)), Vector3(0.07, 0.13, 0.7), Color("b03328") if i % 2 == 0 else Props.CREAM))
	for spot: Vector2 in [Vector2(72, 1.0), Vector2(76.4, 1.0), Vector2(72, 25.0), Vector2(76.4, 25.0)]:
		props.jersey_barrier(Vector3(spot.x, Y + 0.02, spot.y), 90.0)
	props.road_sign(Vector3(94, Y + 0.01, -2.4), 65.0, "PORT ENTRANCE\nSHED 4 • TRUCK PARK", Color("2d4d5c"), 1.4, 0.3)


func _clutter() -> void:
	kit.footing = "step_metal"
	kit.wear = 0.35
	for spot: Vector2 in [Vector2(-43, -68), Vector2(11.4, -21), Vector2(20.5, 36), Vector2(-43, 45), Vector2(11.4, 98), Vector2(58, 98)]:
		props.light_mast(Vector3(spot.x, Y, spot.y), 24.0)
	for i in 9:
		props.drum(Vector3(56.6 + i % 3 * 0.68, Y, -22.0 + i / 3 * 0.68), Props.PAINTS[[2, 0, 2, 4, 2, 0, 1, 4, 2][i]])
	props.drum(Vector3(55.4, Y, -21.0), Props.PAINTS[0])
	for i in 5:
		props.pallets(Vector3(22.0, Y, -20.0 + i * 1.5), i * 5.0, [7, 4, 6, 2, 5][i])
	for spot: Array in [[-55.0, 40.0, 10.0], [-56.6, 41.4, 40.0], [-54.8, -12.0, -20.0], [20.6, 30.4, 4.0], [22.0, 31.2, 30.0], [-7.0, 44.0, 12.0], [-24.0, -37.0, 5.0], [-25.8, -36.4, -12.0]]:
		props.cargo(Vector3(spot[0], Y, spot[1]), spot[2], Color("98835e"), 1.1)
	for spot: Array in [[-24.6, -35.0, 88.0], [-22.0, 10.0, 90.0], [-26.8, 10.2, 84.0], [-7.4, 11.0, 90.0], [-9.4, 47.6, 92.0], [16.0, -22.0, 4.0], [16.0, -25.4, -3.0], [-49.0, 34.0, 0.0], [22.0, 1.0, 90.0], [22.0, 25.0, 90.0]]:
		props.jersey_barrier(Vector3(spot[0], Y, spot[1]), spot[2])
	for spot: Vector2 in [Vector2(18, 3), Vector2(18, 7), Vector2(18, 19), Vector2(18, 23), Vector2(24.6, -52), Vector2(24.6, -60), Vector2(-57, 14), Vector2(-65, 14), Vector2(-57, 34), Vector2(-65, 34)]:
		props.cone(Vector3(spot.x, Y, spot.y))
	for i in 5:
		props.rope(Vector3(-71.2, Y, -55.0 + i * 31.0))
	props.ladder(Vector3(-74.2, Y - 5.0, 30.0), 5.2, Props.SAFETY)
	props.forklift(Vector3(21.4, Y, -45.0), 100.0)
	props.forklift(Vector3(-24.0, Y, 13.6), 20.0)
