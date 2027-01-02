extends RefCounted
## How the farm pieces of a base look: garden beds, a greenhouse, rain barrels with dog bowls, and
## every crop as a sprout, half grown and ripe. +z is the front, y = 0 the top of the slab.

const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const WOOD := Color("9A6B3E")
const OLD_WOOD := Color("7C5C3E")
const STEEL := Color("59636E")
const STEEL_DARK := Color("333B44")
const FRAME := Color("E4E2DA")
const CANVAS := Color("C9B98F")
const HAZARD := Color("E8AE2C")
const WATER := Color("5D9DB5")
const SOIL := Color("6E4E36")
const WET_SOIL := Color("3F2B1F")
const LEAF := Color("5C9440")
const PANE := Color(0.80, 0.93, 0.94, 0.2)
const SOIL_AT := {"garden": 0.3, "greenhouse": 0.44}
const WIDE := 1.36  # Half of the greenhouse, each way.
const EAVE := 1.8
const RIDGE := 2.42
const DOOR := 0.52  # Half of the way in.
const FLEECE := Color(0.90, 0.92, 0.90, 0.66)
const FROSTED := Color("6E5A40")
## How high the hoops stand over the soil, by what grows under them.
const HOOPS := {"corn": [0.34, 0.8, 1.28], "tomato": [0.34, 0.66, 0.98]}
const PUMP := Vector3(-1.02, 0.0, 0.3)


static func _wood(tint := WOOD) -> Color:
	return Surface.marked(tint, Surface.Kind.WOOD)


static func _steel(tint := STEEL) -> Color:
	return Surface.marked(tint, Surface.Kind.STEEL)


## A plot that nothing stands on: four pegs and a low string.
static func draw_plot(kit: Kit, half: float) -> void:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		kit.box(turn * Vector3(half, -0.4, half), Vector3(0.05, 1.2, 0.05), _wood(), Basis.IDENTITY, 0.0)
		kit.box(turn * Vector3(0, 0.13, half), Vector3(half * 2.0, 0.012, 0.012), HAZARD, turn, 0.0)


# The beds

static func _bed(kit: Kit, kind: String, i: int) -> void:
	var box := Farm.bed_box(kind, i)
	var mid := box.get_center()
	var tall := box.size.y
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var y := tall * (0.25 + 0.5 * row)
			var tint := _wood(WOOD.darkened(0.07 * ((i + row) % 3)))
			kit.box(Vector3(mid.x, y, mid.z + side * (box.size.z * 0.5 - 0.03)), Vector3(box.size.x, tall * 0.5 - 0.012, 0.06), tint, Basis.IDENTITY, 0.0)
			kit.box(Vector3(mid.x + side * (box.size.x * 0.5 - 0.03), y, mid.z), Vector3(0.06, tall * 0.5 - 0.012, box.size.z - 0.12), tint.darkened(0.08), Basis.IDENTITY, 0.0)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(mid.x + side * (box.size.x * 0.5 - 0.07), tall * 0.5 + 0.02, mid.z + way * (box.size.z * 0.5 - 0.07)), Vector3(0.08, tall + 0.05, 0.08), _wood(OLD_WOOD), Basis.IDENTITY, 0.0)


## A hose with a drip over each bed, fed from the ground.
static func _drip(kit: Kit, kind: String, beds: int) -> void:
	var hose := Color("23272C")
	for i in beds:
		var box := Farm.bed_box(kind, i)
		var mid := box.get_center()
		var y := box.size.y + 0.03
		var back := mid.z - box.size.z * 0.5
		kit.tube(Vector3(mid.x, 0.0, back - 0.02), Vector3(mid.x, y, back - 0.02), 0.014, hose, 6)
		kit.tube(Vector3(mid.x, y, back - 0.02), Vector3(mid.x, y, back + box.size.z - 0.1), 0.014, hose, 6)
		for k in 4:
			kit.tube(Vector3(mid.x, y - 0.035, back + 0.16 + k * 0.26), Vector3(mid.x, y + 0.02, back + 0.16 + k * 0.26), 0.022, _steel(), 6)


static func draw_garden(kit: Kit, t: int) -> void:
	for i in Farm.beds_of("garden", t):
		_bed(kit, "garden", i)
	if t > 2:
		_drip(kit, "garden", 4)
	if t > 3:
		kit.box(Vector3(1.15, 0.16, 1.05), Vector3(0.42, 0.32, 0.36), _wood(OLD_WOOD), Basis.IDENTITY, 0.02)
	if t > 4:
		kit.tube(Vector3(-1.15, 0.0, 1.05), Vector3(-1.15, 0.7, 1.05), 0.04, _steel(), 6)
		kit.box(Vector3(-1.15, 0.74, 1.05), Vector3(0.22, 0.08, 0.22), _steel(), Basis.IDENTITY, 0.0)
	if t < 2:
		# Where the other two would go: sacks of soil and a spade.
		for k in 3:
			kit.pillow(Vector3(-0.7 + k * 0.52, 0.12 + 0.02 * k, -0.75), Vector3(0.5, 0.26, 0.72), CANVAS.darkened(0.07 * k), Basis(Vector3.UP, 0.12 * (k - 1)), 10, 4)
	kit.tube(Vector3(0.02, 0.0, -1.28), Vector3(0.1, 1.0, -1.34), 0.018, _wood(), 6)
	kit.box(Vector3(0.015, 0.09, -1.275), Vector3(0.17, 0.24, 0.02), _steel(), Basis(Vector3.RIGHT, -0.06), 0.0)
	kit.box(Vector3(0.1, 1.02, -1.342), Vector3(0.15, 0.03, 0.03), _wood(), Basis.IDENTITY, 0.0)


## [size, middle] of its walls. The way in is in front.
static func greenhouse_walls() -> Array[Array]:
	var side := WIDE - DOOR
	return [
		[Vector3(0.06, EAVE, WIDE * 2.0), Vector3(-WIDE, EAVE * 0.5, 0)], [Vector3(0.06, EAVE, WIDE * 2.0), Vector3(WIDE, EAVE * 0.5, 0)],
		[Vector3(WIDE * 2.0, EAVE, 0.06), Vector3(0, EAVE * 0.5, -WIDE)],
		[Vector3(side, EAVE, 0.06), Vector3(-WIDE + side * 0.5, EAVE * 0.5, WIDE)], [Vector3(side, EAVE, 0.06), Vector3(WIDE - side * 0.5, EAVE * 0.5, WIDE)],
	]


static func draw_greenhouse(kit: Kit, t: int, trim: Color) -> void:
	var bar := _steel(FRAME)
	for i in Farm.beds_of("greenhouse", t):
		_bed(kit, "greenhouse", i)
	if t > 2:
		_drip(kit, "greenhouse", 4)
	if t < 2:
		for side: float in [-1.0, 1.0]:
			for k in 3:
				kit.tube(Vector3(side * 0.95, 0.0, -0.35 - k * 0.33), Vector3(side * 0.95, 0.2, -0.35 - k * 0.33), 0.1, Color("B5653D"), 12, 0.135)
	# The sill, the corners, the ridge and the bars between the panes.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * WIDE, 0.06, 0), Vector3(0.08, 0.12, WIDE * 2.0), trim, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * WIDE, EAVE, 0), Vector3(0.07, 0.07, WIDE * 2.0 + 0.06), bar, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * (WIDE + DOOR) * 0.5, 0.06, WIDE), Vector3(WIDE - DOOR, 0.12, 0.08), trim, Basis.IDENTITY, 0.0)
		for z: float in [-WIDE, -WIDE / 3.0, WIDE / 3.0, WIDE]:
			kit.box(Vector3(side * WIDE, EAVE * 0.5, z), Vector3(0.055, EAVE, 0.055), bar, Basis.IDENTITY, 0.0)
			kit.tube(Vector3(side * WIDE, EAVE, z), Vector3(0, RIDGE, z), 0.026, bar, 6)
		kit.box(Vector3(side * DOOR, (EAVE + 0.38) * 0.5, WIDE), Vector3(0.055, EAVE + 0.38, 0.055), bar, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * DOOR, (EAVE + 0.38) * 0.5, -WIDE), Vector3(0.045, EAVE + 0.38, 0.045), bar, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.06, -WIDE), Vector3(WIDE * 2.0, 0.12, 0.08), trim, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, EAVE, -WIDE), Vector3(WIDE * 2.0, 0.05, 0.05), bar, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, RIDGE, 0), Vector3(0.09, 0.08, WIDE * 2.0 + 0.12), trim, Basis.IDENTITY, 0.0)
	kit.batch = "glass"
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side, 0, 0)
		kit.quad(Vector3(side * WIDE, 0.12, -WIDE), Vector3(side * WIDE, 0.12, WIDE), Vector3(side * WIDE, EAVE, WIDE), Vector3(side * WIDE, EAVE, -WIDE), out, PANE)
		kit.quad(Vector3(side * WIDE, EAVE, -WIDE), Vector3(side * WIDE, EAVE, WIDE), Vector3(0, RIDGE, WIDE), Vector3(0, RIDGE, -WIDE), Vector3(side, 1, 0), PANE)
		kit.quad(Vector3(side * WIDE, 0.12, WIDE), Vector3(side * DOOR, 0.12, WIDE), Vector3(side * DOOR, EAVE, WIDE), Vector3(side * WIDE, EAVE, WIDE), Vector3.BACK, PANE)
		for z: float in [-WIDE, WIDE]:
			kit.quad(Vector3(side * WIDE, EAVE, z), Vector3(side * DOOR, EAVE, z), Vector3(side * DOOR, EAVE + 0.383, z), Vector3(side * WIDE, EAVE, z), Vector3(0, 0, signf(z)), PANE)
	kit.quad(Vector3(-WIDE, 0.12, -WIDE), Vector3(WIDE, 0.12, -WIDE), Vector3(WIDE, EAVE, -WIDE), Vector3(-WIDE, EAVE, -WIDE), Vector3.FORWARD, PANE)
	kit.batch = "main"


# The water

static func barrels(t: int) -> Array[Vector3]:
	if t < 2:
		return [Vector3(-0.42, 0, -0.66), Vector3(0.42, 0, -0.66)]
	if t < 4:
		return [Vector3(-0.84, 0, -0.66), Vector3(0, 0, -0.66), Vector3(0.84, 0, -0.66)]
	return [Vector3(-0.84, 0, -0.66), Vector3(0, 0, -0.66), Vector3(0.84, 0, -0.66), Vector3(0.0, 0, 0.55)]


static func draw_water(kit: Kit, t: int, trim: Color) -> void:
	var wood := _wood(OLD_WOOD)
	for at in barrels(t):
		kit.tube(at, at + Vector3.UP * 0.46, 0.27, wood, 16, 0.345)
		kit.tube(at + Vector3.UP * 0.46, at + Vector3.UP * 0.94, 0.345, wood, 16, 0.28, false)
		for hoop: Array in [[0.12, 0.298], [0.34, 0.334], [0.6, 0.335], [0.84, 0.302]]:
			kit.tube(at + Vector3.UP * (hoop[0] - 0.025), at + Vector3.UP * (hoop[0] + 0.025), hoop[1], _steel(STEEL_DARK), 16, -1.0, false)
		kit.tube(at + Vector3(0, 0.26, 0.3), at + Vector3(0, 0.26, 0.4), 0.022, _steel(HAZARD), 8)
	# A sheet that catches the rain and lets it run into the barrels.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.26, 1.05, -1.3), Vector3(0.08, 2.1, 0.08), _wood(), Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.26, 0.72, -0.28), Vector3(0.08, 1.44, 0.08), _wood(), Basis.IDENTITY, 0.0)
	var sheet := trim.lerp(CANVAS, 0.45)
	for k in 6:
		var x0 := -1.32 + k * 0.44
		var sag := func(x: float) -> float: return -0.1 * (1.0 - pow(x / 1.32, 2.0))
		for over: float in [0.0, -0.012]:
			var facing := Vector3(0, 1, 0.5) * (1.0 if over == 0.0 else -1.0)
			kit.quad(Vector3(x0, 2.12 + sag.call(x0) + over, -1.34), Vector3(x0 + 0.44, 2.12 + sag.call(x0 + 0.44) + over, -1.34), Vector3(x0 + 0.44, 1.44 + sag.call(x0 + 0.44) + over, -0.24), Vector3(x0, 1.44 + sag.call(x0) + over, -0.24), facing, sheet if over == 0.0 else sheet.darkened(0.25))
	kit.box(Vector3(0, 1.27, -0.24), Vector3(2.66, 0.02, 0.14), _steel(), Basis.IDENTITY, 0.0)
	for z: float in [-0.31, -0.17]:
		kit.box(Vector3(0, 1.31, z), Vector3(2.66, 0.1, 0.014), _steel(), Basis.IDENTITY, 0.0)
	for at in barrels(t):
		kit.tube(Vector3(at.x, 1.27, -0.26), Vector3(at.x, 0.9, at.z + 0.12), 0.03, _steel(), 8)
	if t > 2:
		var iron := _steel(Color("3F6B57"))
		kit.tube(PUMP, PUMP + Vector3.UP * 0.05, 0.19, iron, 14)
		kit.tube(PUMP + Vector3.UP * 0.05, PUMP + Vector3.UP * 0.86, 0.065, iron, 12)
		kit.tube(PUMP + Vector3.UP * 0.86, PUMP + Vector3.UP * 1.1, 0.1, iron, 12)
		kit.tube(PUMP + Vector3.UP * 1.1, PUMP + Vector3.UP * 1.2, 0.1, iron, 12, 0.03)
		kit.tube(PUMP + Vector3(0, 0.94, 0.08), PUMP + Vector3(0, 0.9, 0.3), 0.036, iron, 8)
		kit.tube(PUMP + Vector3(0, 0.9, 0.29), PUMP + Vector3(0, 0.8, 0.32), 0.036, iron, 8)
		kit.tube(PUMP + Vector3(0, 1.12, -0.04), PUMP + Vector3(0, 1.26, -0.2), 0.02, iron, 6)
		kit.tube(PUMP + Vector3(0, 1.26, -0.2), PUMP + Vector3(0, 0.62, -0.42), 0.02, iron, 6)
		kit.tube(PUMP + Vector3(0, 0.0, 0.32), PUMP + Vector3(0, 0.28, 0.32), 0.13, _steel(Color("AEB6BC")), 14, 0.165, false)
	for bowl: Vector3 in [_bowl(0), _bowl(1)]:
		kit.tube(bowl, bowl + Vector3.UP * 0.11, 0.2, _steel(Color("AEB6BC")), 18, 0.165)
		kit.tube(bowl + Vector3.UP * 0.1, bowl + Vector3.UP * 0.115, 0.172, _steel(Color("8B95A2")), 18)


static func _bowl(i: int) -> Vector3:
	return Vector3(0.32 + i * 0.46, 0.0, 0.87)


# What changes

static func draw_growth(kit: Kit, kind: String, tier: int, row: Dictionary) -> void:
	if kind == "water":
		var full := clampf(float(row["water"]) / Farm.holds(tier), 0.0, 1.0)
		if full > 0.0:
			for at in barrels(tier):
				var y := lerpf(0.2, 0.86, ceilf(full * 6.0) / 6.0)
				kit.tube(at + Vector3.UP * (y - 0.01), at + Vector3.UP * y, 0.275, WATER, 16)
			kit.tube(_bowl(0) + Vector3.UP * 0.115, _bowl(0) + Vector3.UP * 0.12, 0.15, WATER, 16)
		var heap := ceilf(float(row["food"]) / Farm.BOWL * 4.0)
		if heap > 0.0:
			for k in int(heap) * 4:
				var a := k * 2.4
				var out := 0.13 * sqrt((k % 7) / 7.0)
				kit.pillow(_bowl(1) + Vector3(cos(a) * out, 0.12 + 0.012 * (k / 4), sin(a) * out), Vector3(0.075, 0.05, 0.06), Color("8E4A33").lightened(0.06 * (k % 3)), Basis(Vector3.UP, a), 6, 3)
		return
	var beds: Array = row["beds"]
	for i in beds.size():
		var box := Farm.bed_box(kind, i)
		var top := Vector3(box.get_center().x, SOIL_AT[kind], box.get_center().z)
		var soil := WET_SOIL if beds[i][2] > 0.0 else SOIL
		if kind == "garden" and not row.get("cloth", false):
			soil = Surface.marked(soil, Surface.Kind.EARTH)  # Snow comes to lie on it.
		if row.get("cloth", false):
			_fleece(kit, box, i, 0 if beds[i][0] < 0 else Farm.stage(beds[i]), "" if beds[i][0] < 0 else Farm.CROPS[beds[i][0]])
		kit.box(top - Vector3.UP * 0.04, Vector3(box.size.x - 0.12, 0.08, box.size.z - 0.12), soil, Basis.IDENTITY, 0.0)
		var rows := 3 if box.size.x > 1.0 else 2
		var room := box.size.x - 0.16
		for k in rows:
			# The ridges it was sown in.
			kit.pillow(top + Vector3((k + 0.5) / rows * room - room * 0.5, 0.0, 0), Vector3(room / rows * 0.78, 0.09, box.size.z - 0.2), Color(soil.lightened(0.05), soil.a), Basis.IDENTITY, 8, 4)
		if beds[i][0] < 0:
			continue
		var stage := Farm.stage(beds[i])
		var many := 3
		for k in rows:
			for n in many:
				var at := top + Vector3((k + 0.5) / rows * room - room * 0.5, 0.03, ((n + 0.5) / many - 0.5) * (box.size.z - 0.22))
				_plant(kit, Farm.CROPS[beds[i][0]], stage, at, k * 7 + n * 3 + i * 5, Farm.nipped(row["nip"][i]) if row.has("nip") else 0)
	if row.get("warm", false):
		_heater(kit)


## A cloth over three hoops, open at neither end, and held down by boards.
static func _fleece(kit: Kit, box: AABB, i: int, stage: int, crop: String) -> void:
	var mid := box.get_center()
	var tall: float = (HOOPS[crop] as Array)[maxi(stage, 1) - 1] if HOOPS.has(crop) else [0.3, 0.3, 0.42, 0.56][stage]
	var foot := box.size.y - 0.04
	var half := Vector2(box.size.x * 0.5 + 0.015, box.size.z * 0.5 + 0.015)
	var arc := func(t: float, z: float, grow: float) -> Vector3:
		# Flatter on top than a circle, so tall plants have room at the sides too.
		var a := PI * t
		return Vector3(mid.x - signf(cos(a)) * pow(absf(cos(a)), 0.7) * (half.x + grow), foot + pow(sin(a), 0.7) * (tall + grow), mid.z + z)
	for z: float in [-half.y, 0.0, half.y]:
		for k in 10:
			kit.tube(arc.call(k / 10.0, z, -0.012), arc.call((k + 1) / 10.0, z, -0.012), 0.009, _steel(), 5)
	kit.batch = "glass"
	var tint := Color(FLEECE.darkened(0.03 * (i % 2)), FLEECE.a)
	for k in 12:
		var t0 := k / 12.0
		var t1 := (k + 1) / 12.0
		for part in 4:
			var z0 := lerpf(-half.y, half.y, part / 4.0)
			var z1 := lerpf(-half.y, half.y, (part + 1) / 4.0)
			# It hangs a little between two hoops.
			var s0 := -0.03 if part % 2 == 1 else 0.0
			var s1 := -0.03 if part % 2 == 0 else 0.0
			var a: Vector3 = arc.call(t0, z0, s0)
			var b: Vector3 = arc.call(t1, z0, s0)
			var c: Vector3 = arc.call(t1, z1, s1)
			var d: Vector3 = arc.call(t0, z1, s1)
			kit.quad(a, b, c, d, ((a + b) * 0.5 - Vector3(mid.x, foot, mid.z + (z0 + z1) * 0.5)) * Vector3(1, 1, 0), tint)
		for z: float in [-half.y, half.y]:
			var low := Vector3(mid.x, foot, mid.z + z)
			kit.quad(low, arc.call(t0, z, 0.0), arc.call(t1, z, 0.0), low, Vector3(0, 0, signf(z)), Color(tint.darkened(0.05), tint.a))
	kit.batch = "main"
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(mid.x + side * (half.x + 0.012), foot + 0.01, mid.z), Vector3(0.035, 0.05, half.y * 2.0), _wood(OLD_WOOD), Basis.IDENTITY, 0.0)


## An electric heater against the back wall, for as long as the base has power and it is cold out.
static func _heater(kit: Kit) -> void:
	var at := Vector3(0, 0, -WIDE + 0.16)
	kit.box(at + Vector3(0, 0.3, 0), Vector3(0.42, 0.46, 0.15), _steel(STEEL_DARK), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(at + Vector3(side * 0.16, 0.04, 0.02), Vector3(0.05, 0.08, 0.24), _steel(), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	for k in 3:
		kit.box(at + Vector3(0, 0.18 + 0.11 * k, 0.08), Vector3(0.32, 0.022, 0.012), Color("FF7A30"), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	for k in 7:
		kit.box(at + Vector3(-0.18 + 0.06 * k, 0.3, 0.095), Vector3(0.008, 0.4, 0.008), _steel(), Basis.IDENTITY, 0.0)


## A leaf that bends over, seen from both sides.
static func _leaf(kit: Kit, from: Vector3, way: float, long: float, wide: float, rise: float, tint: Color) -> void:
	var out := Vector3(sin(way), 0, cos(way))
	var side := Vector3(out.z, 0, -out.x) * wide * 0.5
	var mid := from + out * long * 0.5 + Vector3.UP * rise
	var tip := from + out * long + Vector3.UP * rise * 0.45
	for facing: float in [1.0, -1.0]:
		var up := (Vector3.UP - out * 0.3) * facing
		kit.quad(from - side * 0.25, from + side * 0.25, mid + side, mid - side, up, tint)
		kit.quad(mid - side, mid + side, tip + side * 0.12, tip - side * 0.12, (Vector3.UP + out * 0.3) * facing, tint.lightened(0.05))


static func _plant(kit: Kit, crop: String, stage: int, at: Vector3, dice: int, nip := 0) -> void:
	var turn := dice * 1.7
	var green := LEAF.lightened(0.05 * (dice % 3)).lerp(FROSTED, 0.45 * nip)
	if nip == 2 and dice % 2 == 1:
		stage = maxi(stage - 1, 1)  # Half of them have gone down.
	if stage == 1:
		for k in 3:
			_leaf(kit, at, turn + TAU * k / 3.0, 0.1, 0.05, 0.05, green.lightened(0.1))
		return
	var ripe := stage == 3
	match crop:
		"corn":
			var tall := 1.05 if ripe else 0.55
			kit.tube(at, at + Vector3.UP * tall, 0.016, green, 5, 0.01)
			for k in 6 if ripe else 4:
				_leaf(kit, at + Vector3.UP * tall * (0.16 + 0.13 * k), turn + k * 2.6, 0.32, 0.06, 0.1, green)
			if ripe:
				for k in 2:
					var a := turn + 1.2 + k * PI
					var ear := at + Vector3(sin(a) * 0.05, 0.42 + 0.16 * k, cos(a) * 0.05)
					var lean := Vector3(sin(a) * 0.09, 0.2, cos(a) * 0.09)
					kit.tube(ear, ear + lean, 0.032, Color("EDC03C"), 8, 0.014)
					kit.tube(ear - lean * 0.12, ear + lean * 0.5, 0.036, green.lightened(0.12), 7, 0.036, false)
				for k in 4:
					_leaf(kit, at + Vector3.UP * tall, turn + k * 1.57, 0.1, 0.02, 0.1, Color("D9BE72"))
		"tomato":
			var tall := 0.78 if ripe else 0.42
			kit.tube(at, at + Vector3.UP * (tall + 0.08), 0.01, _wood(), 5)
			for k in 9 if ripe else 5:
				_leaf(kit, at + Vector3.UP * (0.08 + tall * 0.09 * k), turn + k * 2.4, 0.19, 0.1, 0.05, green.darkened(0.08))
			if ripe:
				for k in 5:
					var a := turn + k * 2.4 + 0.5
					kit.pillow(at + Vector3(sin(a) * 0.1, 0.2 + 0.11 * k, cos(a) * 0.1), Vector3(0.085, 0.075, 0.085), Color("DD3B2A") if k < 4 else Color("E88A34"), Basis.IDENTITY, 8, 5)
		"fresh_berries":
			var size := 0.34 if ripe else 0.22
			for k in 14 if ripe else 8:
				_leaf(kit, at + Vector3.UP * (0.03 + size * 0.055 * k), turn + k * 2.4, size * 0.62, 0.09, 0.07, green.darkened(0.14))
			if ripe:
				for k in 8:
					var a := turn + k * 2.4
					kit.pillow(at + Vector3(sin(a) * 0.15, 0.1 + 0.03 * k, cos(a) * 0.15), Vector3.ONE * 0.042, Color("C62F55"), Basis.IDENTITY, 6, 4)
		"greenhouse_greens":
			for k in 13 if ripe else 7:
				var inner := k / 13.0
				_leaf(kit, at, turn + k * 2.4, lerpf(0.21, 0.08, inner) * (1.0 if ripe else 0.6), 0.13 if ripe else 0.07, lerpf(0.05, 0.17, inner) * (1.0 if ripe else 0.6), Color("86BF4C").lightened(0.18 * inner))
		_:
			for k in 11 if ripe else 6:
				_leaf(kit, at + Vector3.UP * 0.02 * k, turn + k * 2.4, 0.22 if ripe else 0.14, 0.1, 0.09, green.darkened(0.05))
			if ripe:
				# They push up out of the ridge once they are ready.
				for k in 3:
					var a := turn + k * 2.1
					kit.pillow(at + Vector3(sin(a) * 0.11, 0.0, cos(a) * 0.11), Vector3(0.11, 0.075, 0.085), Color("C99B58"), Basis(Vector3.UP, a), 8, 5)
