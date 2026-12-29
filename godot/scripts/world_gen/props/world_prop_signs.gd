class_name WorldPropSigns
extends RefCounted
## The big signs where the roads come into each place. Every place has its own shape, out of
## what its country is built from; all of them share a pale frame, a mustard band, the sign
## painter's letters, two lamps in the grass and a goodbye on the back.
##
## A sign's front faces +z, y = 0 is the ground, and it goes well into the ground below that.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")
const Coat := PoiMaterials.Coat
## How far each sign reaches to either side of its middle.
const HALF_WIDE: Dictionary[StringName, float] = {
	&"main_street": 5.4, &"camp": 5.4, &"timber_lodge": 5.4, &"fire_lookout": 3.7,
	&"desert_rose_motel": 5.4, &"airfield": 5.4, &"kelp_bay_port": 5.2, &"lighthouse": 5.4,
	&"kelp_bay_city": 5.4, &"maple_heights": 4.6, &"millbrook": 4.0, &"cinder_ridge": 4.4, &"silver_gulch": 4.6, &"gull_cove": 3.6,
}
const BURY := 2.0


static func draw(b: PoiBuilder, id: StringName) -> void:
	match id:
		&"main_street": _town(b)
		&"camp": _camp(b)
		&"timber_lodge": _lodge(b)
		&"fire_lookout": _lookout(b)
		&"desert_rose_motel": _rose(b)
		&"airfield": _airfield(b)
		&"kelp_bay_port": _harbor(b)
		&"lighthouse": _lighthouse(b)
		&"kelp_bay_city": _city(b)
		&"maple_heights": _maple(b)
		&"millbrook": _mill(b)
		&"cinder_ridge": _mine(b)
		&"silver_gulch": _gulch(b)
		&"gull_cove": _cove(b)
	for x: float in [-2.2, 2.2]:
		_spotlight(b, x, 3.0)


# What they share

static func _line(b: PoiBuilder, text: String, y: float, z: float, tall: float, room: float, tint: Color, lit := false, back := false) -> void:
	# As large as asked for, or as large as fits.
	var units := -PoiLetters.APART
	for letter in text:
		units += PoiLetters._wide(letter) + PoiLetters.THICK + PoiLetters.APART
	var fits := minf(tall, room / (units * PoiLetters.SQUEEZE) * PoiLetters.TALL)
	b.letter(text, Vector3(0, y, -z if back else z), fits, tint, lit, Basis(Vector3.UP, PI) if back else Basis.IDENTITY)


## A board in its frame, its faces 0.2 either side of the middle, and the band along its foot.
static func _board(b: PoiBuilder, wide: float, low: float, high: float, tint: Color, frame := P.CREAM) -> void:
	var y := (low + high) * 0.5
	b.box(Vector3(0, y, 0), Vector3(wide + 0.44, high - low + 0.44, 0.3), frame)
	b.box(Vector3(0, y, 0), Vector3(wide, high - low, 0.4), tint)
	b.box(Vector3(0, low + 0.16, 0), Vector3(wide - 0.3, 0.14, 0.46), P.MUSTARD)
	_line(b, "SAFE TRAVELS", y + 0.1, 0.2, 0.8, wide - 1.2, P.CREAM if tint.get_luminance() < 0.4 else P.NAVY, false, true)


static func _post(b: PoiBuilder, x: float, radius: float, top: float, tint: Color, sides := 8, z := 0.0) -> void:
	b.turned([Vector2(radius, -BURY), Vector2(radius * 0.9, top), Vector2(0, top)], sides, [tint], Vector3(x, 0, z))


static func _spotlight(b: PoiBuilder, x: float, z: float) -> void:
	b.box(Vector3(x, (0.25 - BURY) * 0.5, z), Vector3(0.5, 0.25 + BURY, 0.4), P.CONCRETE)
	var tilt := Basis(Vector3.RIGHT, 0.7)
	b.box(Vector3(x, 0.42, z), Vector3(0.6, 0.4, 0.42), P.CHARCOAL, tilt)
	b.skin = Coat.GLOW
	b.box(Vector3(x, 0.42, z) + tilt * Vector3(0, 0, -0.22), Vector3(0.48, 0.28, 0.04), P.WARM, tilt)
	b.skin = Coat.MATTE


static func _ball(b: PoiBuilder, mid: Vector3, radius: float, tint: Color, sides := 10) -> void:
	var profile: Array[Vector2] = []
	for k in 7:
		var angle := -PI * 0.5 + PI * k / 6.0
		profile.append(Vector2(cos(angle), sin(angle)) * radius)
	b.turned(profile, sides, [tint], mid)


static func _stone(b: PoiBuilder, x: float, z: float, size: float, tint: Color) -> void:
	b.boulder(Vector3(x, 0.1 * size, z), Vector3(1.3, 1.12, 1.2) * size, tint, tint.lightened(0.16), roundi(x * 37.0) + roundi(z * 11.0))


static func _wedge(b: PoiBuilder, outline: Array[Vector2], from: float, to: float, tint: Color) -> void:
	b.prism(outline, from, to, tint, false)


# The places

## Brick pillars, an arched navy board with the town clock in it, and flowers at its foot.
static func _town(b: PoiBuilder) -> void:
	for x: float in [-4.7, 4.7]:
		b.box(Vector3(x, 1.1, 0), Vector3(1.15, 6.2, 1.15), P.BRICK)
		b.box(Vector3(x, 0.3, 0), Vector3(1.4, 1.0, 1.4), P.BRICK_DARK)
		b.box(Vector3(x, 4.3, 0), Vector3(1.5, 0.28, 1.5), P.CREAM)
		b.skin = Coat.GLOW
		_ball(b, Vector3(x, 4.85, 0), 0.44, P.WARM)
		b.skin = Coat.MATTE
	b.box(Vector3(0, -0.55, 0), Vector3(8.4, 2.6, 0.9), P.BRICK_DARK)
	for part: Array in [[3.75, 1.95, 0.15, P.CREAM], [3.45, 1.65, 0.2, P.NAVY]]:
		var arch: Array[Vector2] = []
		for k in 15:
			var angle := PI * k / 14.0
			arch.append(Vector2(cos(angle) * part[0], 3.9 + sin(angle) * part[1]))
		_wedge(b, arch, -part[2], part[2], part[3])
	_board(b, 7.7, 1.1, 4.0, P.NAVY)
	b.box(Vector3(0, 4.12, 0), Vector3(6.8, 0.3, 0.4), P.NAVY)
	var flat := Basis(Vector3.RIGHT, PI * 0.5)
	b.turned([Vector2(0.84, 0), Vector2(0.84, 0.12), Vector2(0, 0.12)], 20, [P.CREAM], Vector3(0, 4.62, 0.18), flat)
	b.skin = Coat.GLOW
	b.turned([Vector2(0.68, 0), Vector2(0.68, 0.05), Vector2(0, 0.05)], 20, [P.WARM], Vector3(0, 4.62, 0.29), flat)
	b.skin = Coat.MATTE
	b.bar(Vector3(0, 4.62, 0.37), Vector3(0, 5.12, 0.37), 0.09, 0.05, P.CHARCOAL)
	b.bar(Vector3(0, 4.62, 0.37), Vector3(0.34, 4.44, 0.37), 0.09, 0.05, P.CHARCOAL)
	_line(b, "WELCOME TO", 3.42, 0.2, 0.52, 6.4, P.MUSTARD, true)
	_line(b, "MAIN TOWN", 2.2, 0.2, 1.3, 7.2, P.CREAM, true)
	b.box(Vector3(0, -0.6, 1.2), Vector3(8.2, 2.3, 1.1), P.BRICK)
	b.box(Vector3(0, 0.56, 1.2), Vector3(8.4, 0.14, 1.3), P.CREAM)
	b.box(Vector3(0, 0.62, 1.2), Vector3(7.9, 0.1, 0.8), P.SOIL)
	for k in 9:
		var x := -3.6 + k * 0.9
		b.grown(&"bush", k % 2, Vector3(x, 0.58, 1.2), k * 2.1, 0.55)
		for n in 3:
			var out := Vector2.from_angle(n * 2.1 + k) * 0.24
			b.box(Vector3(x + out.x, 0.98, 1.2 + out.y), Vector3(0.17, 0.15, 0.17), [P.RED, P.MUSTARD, P.WHITE][k % 3])


## Peeled logs with a plank board hung from the crossbeam, a tent on top, pines beside it.
static func _camp(b: PoiBuilder) -> void:
	for x: float in [-4.0, 4.0]:
		_post(b, x, 0.3, 5.3, P.TIMBER_DARK)
		_stone(b, x + 0.3, 0.6, 0.55, P.STONE)
		_stone(b, x - 0.5, 0.3, 0.42, P.STONE_LIGHT)
		b.bar(Vector3(x, 4.0, 0), Vector3(x - signf(x) * 1.0, 4.85, 0), 0.22, 0.22, P.TIMBER)
		b.bar(Vector3(x * 0.72, 4.0, 0), Vector3(x * 0.72, 4.9, 0), 0.1, 0.1, P.CHARCOAL)
	b.pipe(Vector3(-4.9, 5.0, 0), Vector3(4.9, 5.0, 0), 0.27, P.TIMBER)
	_board(b, 6.9, 1.25, 4.0, P.GREEN, P.TIMBER_LIGHT)
	_line(b, "TRAIL CAMP", 2.95, 0.2, 1.1, 6.3, P.CREAM, true)
	_line(b, "PINE FLAT", 1.88, 0.2, 0.5, 5.0, P.MUSTARD, true)
	_wedge(b, [Vector2(-1.5, 5.2), Vector2(1.5, 5.2), Vector2(0, 6.8)], -0.5, 0.5, P.ORANGE)
	_wedge(b, [Vector2(-0.5, 5.2), Vector2(0.5, 5.2), Vector2(0, 6.2)], -0.54, 0.54, P.SOIL)
	for x: float in [-4.9, 4.95]:
		var size := 1.0 if x < 0.0 else 0.8
		b.turned([Vector2(0.16, -1.0), Vector2(0.14, 0.9)], 6, [P.TIMBER_DARK], Vector3(x, 0, -1.3))
		b.turned([Vector2(0.2, 0.6) * size, Vector2(1.2, 0.8) * size, Vector2(0.45, 2.2) * size, Vector2(0.9, 2.3) * size, Vector2(0.3, 3.5) * size, Vector2(0.62, 3.6) * size, Vector2(0, 5.0) * size],
			7, [P.GREEN, P.GREEN, P.GREEN, P.GREEN, P.GREEN.lightened(0.12)], Vector3(x, 0, -1.3))


## A lodge front: fieldstone piers, a steep green roof, and the snowy pass in its gable.
static func _lodge(b: PoiBuilder) -> void:
	for x: float in [-4.2, 4.2]:
		b.hull(PoiBuilder.corners_of(Rect2(x - 0.95, -0.85, 1.9, 1.7), -BURY, Rect2(x - 0.7, -0.65, 1.4, 1.3), 1.9), P.STONE, false, P.STONE_LIGHT)
		for k in 4:
			b.box(Vector3(x + (0.3 if k % 2 else -0.3), 0.2 + k * 0.42, 0.72 - k * 0.05), Vector3(0.7, 0.32, 0.2), P.STONE_LIGHT)
		b.box(Vector3(x, 3.1, 0), Vector3(0.5, 2.6, 0.5), P.TIMBER_DARK)
	_wedge(b, [Vector2(-4.7, 4.2), Vector2(4.7, 4.2), Vector2(0, 6.75)], -0.12, 0.12, P.TIMBER_LIGHT)
	_wedge(b, [Vector2(-2.3, 4.45), Vector2(1.0, 4.45), Vector2(-0.6, 5.85)], 0.1, 0.24, P.SLATE)
	_wedge(b, [Vector2(-1.0, 5.5), Vector2(-0.18, 5.5), Vector2(-0.6, 5.85)], 0.1, 0.28, P.WHITE)
	_wedge(b, [Vector2(-0.6, 4.45), Vector2(2.4, 4.45), Vector2(0.9, 5.55)], 0.1, 0.32, P.STONE)
	_wedge(b, [Vector2(0.49, 5.25), Vector2(1.31, 5.25), Vector2(0.9, 5.55)], 0.1, 0.36, P.WHITE)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * 5.35, 4.02, 0), Vector3(0, 6.92, 0), 1.7, 0.26, P.GREEN)
		b.bar(Vector3(way * 5.35, 3.9, 0.78), Vector3(0, 6.8, 0.78), 0.12, 0.34, P.CREAM)
		b.bar(Vector3(way * 5.35, 3.9, -0.78), Vector3(0, 6.8, -0.78), 0.12, 0.34, P.CREAM)
	_board(b, 7.4, 1.5, 3.9, P.TIMBER_DARK)
	_line(b, "TIMBER LODGE", 2.98, 0.2, 1.1, 6.9, P.CREAM, true)
	_line(b, "ROCKY MOUNTAIN PASS", 2.05, 0.2, 0.44, 6.6, P.MUSTARD, true)


## A little lookout cab over a red board, with the fire danger dial everybody checks.
static func _lookout(b: PoiBuilder) -> void:
	b.hull(PoiBuilder.corners_of(Rect2(-3.3, -0.9, 6.6, 1.8), -BURY, Rect2(-3.0, -0.65, 6.0, 1.3), 0.55), P.STONE, false, P.STONE_LIGHT)
	for x: float in [-2.9, 2.9]:
		b.box(Vector3(x, 2.2, 0), Vector3(0.42, 4.8, 0.42), P.TIMBER_DARK)
	_board(b, 5.3, 0.95, 4.4, P.BRICK)
	_line(b, "FIRE LOOKOUT", 3.8, 0.2, 0.8, 4.9, P.CREAM, true)
	var tints: Array[Color] = [P.GREEN, P.SKY, P.MUSTARD, P.ORANGE, P.RED]
	var hub := Vector2(0, 1.42)
	b.box(Vector3(0, 1.38, 0.24), Vector3(4.2, 0.16, 0.12), P.CREAM)
	for k in 5:
		var fan: Array[Vector2] = [hub]
		for n in 4:
			fan.append(hub + Vector2.from_angle(PI - PI * (k + n / 3.0) / 5.0) * 1.75)
		_wedge(b, fan, 0.18, 0.27, tints[k])
	b.bar(Vector3(0, hub.y, 0.36), Vector3(0.85, hub.y + 1.25, 0.36), 0.16, 0.08, P.CHARCOAL)
	b.turned([Vector2(0.24, 0), Vector2(0.24, 0.16), Vector2(0, 0.16)], 12, [P.CHARCOAL], Vector3(hub.x, hub.y, 0.26), Basis(Vector3.RIGHT, PI * 0.5))
	b.box(Vector3(0, 4.75, 0), Vector3(2.3, 0.16, 1.7), P.TIMBER_DARK)
	b.box(Vector3(0, 5.0, 0), Vector3(1.6, 0.4, 1.1), P.WHITE)
	b.skin = Coat.GLOW
	b.box(Vector3(0, 5.42, 0), Vector3(1.5, 0.46, 1.0), P.PANE_WARM)
	b.skin = Coat.MATTE
	for x: float in [-0.75, 0.0, 0.75]:
		b.box(Vector3(x, 5.42, 0), Vector3(0.1, 0.46, 1.08), P.WHITE)
	b.hull(PoiBuilder.corners_of(Rect2(-1.2, -0.95, 2.4, 1.9), 5.64, Rect2(-0.08, -0.08, 0.16, 0.16), 6.4), P.GREEN, false)


## A leaning roadside board from the motor-court years, its arrow and its lit rose.
static func _rose(b: PoiBuilder) -> void:
	b.bar(Vector3(-3.4, -BURY, 0), Vector3(-2.9, 5.9, 0), 0.42, 0.42, P.WHITE)
	b.bar(Vector3(3.0, -BURY, 0), Vector3(3.7, 6.6, 0), 0.42, 0.42, P.WHITE)
	_wedge(b, [Vector2(-4.9, 2.35), Vector2(4.6, 2.35), Vector2(5.2, 5.05), Vector2(-4.3, 5.05)], -0.24, 0.24, P.CREAM)
	_wedge(b, [Vector2(-4.6, 2.57), Vector2(4.4, 2.57), Vector2(4.9, 4.83), Vector2(-4.1, 4.83)], -0.3, 0.3, P.TEAL)
	b.box(Vector3(0, 2.72, 0), Vector3(8.6, 0.13, 0.68), P.MUSTARD)
	_line(b, "DESERT ROSE", 3.78, 0.3, 1.25, 7.9, P.WARM, true)
	_line(b, "SAFE TRAVELS", 3.78, 0.3, 0.9, 7.4, P.CREAM, false, true)
	b.box(Vector3(0, 1.55, 0), Vector3(5.4, 1.2, 0.3), P.CREAM)
	_line(b, "MOTEL  GAS", 1.55, 0.15, 0.72, 4.9, P.RUST)
	# The arrow swings over the top and down towards the road.
	b.box(Vector3(1.0, 5.55, 0), Vector3(6.6, 0.42, 0.34), P.MUSTARD)
	_wedge(b, [Vector2(-3.4, 5.55), Vector2(-2.1, 4.95), Vector2(-2.1, 6.15)], -0.17, 0.17, P.MUSTARD)
	b.skin = Coat.GLOW
	for k in 8:
		b.box(Vector3(-1.7 + k * 0.62, 5.55, 0.18), Vector3(0.18, 0.18, 0.1), P.WARM)
	for k in 5:
		var way := Vector2.from_angle(TAU * k / 5.0 + 0.3) * 0.56
		b.box(Vector3(3.9 + way.x, 6.0 + way.y, 0), Vector3(0.8, 0.8, 0.5), Color("ff5d7a"), Basis(Vector3.BACK, TAU * k / 5.0 + 0.3))
	b.box(Vector3(3.9, 6.0, 0), Vector3(0.6, 0.6, 0.62), P.WARM, Basis(Vector3.BACK, PI * 0.25))
	b.skin = Coat.MATTE
	for spot: Array in [[-3.6, 0.9, 0.85], [-2.5, 0.5, 0.5], [3.4, 0.8, 0.7], [4.4, 0.2, 0.5]]:
		_stone(b, spot[0], spot[1], spot[2], WorldShapes.RED_STONE)


## Steel, rust and a winged propeller, with the windsock up beside it.
static func _airfield(b: PoiBuilder) -> void:
	for x: float in [-3.6, 3.6]:
		b.box(Vector3(x, 1.2, -0.32), Vector3(0.36, 6.6, 0.3), P.STEEL_DARK)
		b.box(Vector3(x, -0.6, -0.1), Vector3(1.2, 2.2, 1.2), P.CONCRETE)
	_board(b, 7.9, 1.2, 4.5, P.RUST, P.WHITE)
	_line(b, "RED MESA", 3.62, 0.2, 1.2, 7.2, P.CREAM, true)
	_line(b, "AIRFIELD", 2.15, 0.2, 1.05, 6.4, P.MUSTARD, true)
	for k in 14:
		for row in 2:
			b.box(Vector3(-3.77 + k * 0.58, 0.74 - row * 0.24, 0), Vector3(0.58, 0.24, 0.26), P.RED if (k + row) % 2 else P.WHITE)
	for way: float in [-1.0, 1.0]:
		for k in 3:
			_wedge(b, [Vector2(way * 0.3, 5.05 + k * 0.32), Vector2(way * (2.5 + k * 0.45), 5.1 + k * 0.36), Vector2(way * (2.8 + k * 0.45), 5.38 + k * 0.36), Vector2(way * 0.3, 5.36 + k * 0.32)], -0.1, 0.1, P.STEEL if k % 2 else P.WHITE)
	for k in 3:
		var way := Vector2.from_angle(PI * 0.5 + TAU * k / 3.0)
		b.bar(Vector3(0, 5.55, 0.24), Vector3(way.x * 1.15, 5.55 + way.y * 1.15, 0.24), 0.34, 0.1, P.CHARCOAL)
	b.turned([Vector2(0.4, 0), Vector2(0.34, 0.2), Vector2(0, 0.46)], 12, [P.RED], Vector3(0, 5.55, 0.18), Basis(Vector3.RIGHT, PI * 0.5))
	_post(b, 4.95, 0.1, 6.7, P.WHITE, 6, -0.4)
	var from := Vector3(4.95, 6.45, -0.4)
	for k in 4:
		var turn := PoiBuilder.along(Vector3(0.12, -0.2, -1.0))
		var wide := 0.42 - k * 0.06
		b.turned([Vector2(wide, 0), Vector2(wide - 0.06, 0.55)], 10, [P.ORANGE if k % 2 == 0 else P.WHITE], from + turn.z * k * 0.55, Basis(turn.x, turn.z, -turn.y))


## Tarred pilings and rope, a navy board with the sea along its foot, and an anchor.
static func _harbor(b: PoiBuilder) -> void:
	var tops: Array[Vector3] = [Vector3(-4.6, 4.9, 0), Vector3(4.6, 4.5, 0)]
	for top in tops:
		_post(b, top.x, 0.42, top.y, P.TIMBER_DARK, 9)
		b.turned([Vector2(0.46, 0), Vector2(0.46, 0.22), Vector2(0, 0.36)], 9, [P.WHITE], top)
		for y: float in [1.5, 1.68, 1.86]:
			b.turned([Vector2(0.42, 0), Vector2(0.49, 0.08), Vector2(0.42, 0.16)], 9, [P.SAND], Vector3(top.x, y, 0))
	_post(b, -5.0, 0.34, 1.9, P.TIMBER_DARK, 9, 0.9)
	_board(b, 7.9, 1.2, 4.3, P.NAVY, P.WHITE)
	for k in 13:
		var x := -3.72 + k * 0.62
		_wedge(b, [Vector2(x - 0.31, 1.32), Vector2(x + 0.31, 1.32), Vector2(x + 0.12, 1.66)], 0.2, 0.28, P.TEAL)
	_line(b, "KELP BAY", 3.5, 0.2, 1.15, 7.0, P.WHITE, true)
	_line(b, "HARBOR", 2.3, 0.2, 0.95, 6.0, P.MUSTARD, true)
	b.bar(Vector3(0, 4.55, 0), Vector3(0, 6.5, 0), 0.26, 0.26, P.WHITE)
	b.bar(Vector3(-0.62, 6.1, 0), Vector3(0.62, 6.1, 0), 0.22, 0.2, P.WHITE)
	for k in 8:
		var a := Vector2.from_angle(TAU * k / 8.0) * 0.27
		var c := Vector2.from_angle(TAU * (k + 1) / 8.0) * 0.27
		b.bar(Vector3(a.x, 6.72 + a.y, 0), Vector3(c.x, 6.72 + c.y, 0), 0.14, 0.12, P.WHITE)
	for k in 6:
		var a := Vector2.from_angle(PI + PI * k / 6.0) * Vector2(1.15, 0.75)
		var c := Vector2.from_angle(PI + PI * (k + 1) / 6.0) * Vector2(1.15, 0.75)
		b.bar(Vector3(a.x, 5.45 + a.y, 0), Vector3(c.x, 5.45 + c.y, 0), 0.24, 0.22, P.WHITE)
	for way: float in [-1.0, 1.0]:
		_wedge(b, [Vector2(way * 0.82, 5.42), Vector2(way * 1.5, 5.42), Vector2(way * 1.18, 5.95)], -0.12, 0.12, P.WHITE)
	# A channel buoy pulled up for paint.
	var lean := Basis(Vector3.BACK, -0.2)
	b.turned([Vector2(0.3, -0.5), Vector2(0.75, 0.1), Vector2(0.75, 0.6), Vector2(0.42, 0.9), Vector2(0.34, 1.5), Vector2(0.28, 2.1), Vector2(0, 2.4)], 12, [P.RED, P.RED, P.WHITE, P.WHITE, P.RED, P.CHARCOAL], Vector3(3.7, 0.1, 1.5), lean)


## A brick wall with a white board on it, as a developer would put up at the gate.
static func _maple(b: PoiBuilder) -> void:
	b.hull(PoiBuilder.corners_of(Rect2(-4.6, -0.5, 9.2, 1.0), -BURY, Rect2(-4.6, -0.5, 9.2, 1.0), 2.1), P.BRICK, false)
	b.box(Vector3(0, 2.18, 0), Vector3(9.5, 0.18, 1.2), P.STONE_LIGHT)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 4.4, 1.4, 0), Vector3(1.1, 2.8, 1.3), P.BRICK_DARK)
		b.box(Vector3(side * 4.4, 2.88, 0), Vector3(1.4, 0.2, 1.6), P.STONE_LIGHT)
	b.push(0, 0, 0.42)
	_board(b, 7.2, 0.7, 3.5, P.WHITE, P.GREEN)
	_line(b, "MAPLE HEIGHTS", 2.45, 0.2, 0.8, 6.6, P.GREEN, true)
	_line(b, "A PLACE TO COME HOME TO", 1.45, 0.2, 0.34, 6.4, P.NAVY)
	b.pop()


## A rowing boat stood on its end, and the name on the board beside it.
static func _cove(b: PoiBuilder) -> void:
	for x: float in [-1.6, 3.2]:
		b.pipe(Vector3(x, -BURY, 0), Vector3(x, 2.9, 0), 0.13, P.WHITE, 9)
	b.box(Vector3(0.8, 1.9, 0), Vector3(5.4, 1.7, 0.16), P.NAVY)
	b.box(Vector3(0.8, 1.9, 0), Vector3(5.6, 1.9, 0.1), P.WHITE)
	b.push(0.8, 0, 0.1)
	_line(b, "GULL COVE", 2.15, 0.1, 0.78, 4.9, P.WHITE)
	_line(b, "HARBOR  BOATS  FISH", 1.42, 0.1, 0.32, 4.9, P.MUSTARD)
	b.pop()
	var was := b.at
	b.at = b.at * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-3.0, 1.75, -0.2))
	Props.hull_of(b, 3.7, 1.36, 0.52, P.SKY, P.WHITE)
	b.at = was


## Two poles, a beam and a board that hangs from it by its chains, a little crooked.
static func _gulch(b: PoiBuilder) -> void:
	for side: float in [-1.0, 1.0]:
		b.pipe(Vector3(side * 3.7, -BURY, 0), Vector3(side * 3.7, 4.6, 0), 0.2, P.TIMBER_DARK, 9)
	b.bar(Vector3(-4.5, 4.3, 0), Vector3(4.5, 4.3, 0), 0.3, 0.3, P.TIMBER_DARK)
	for side: float in [-2.6, 2.6]:
		b.box(Vector3(side, 3.85, 0), Vector3(0.05, 0.7, 0.05), P.STEEL_DARK)
	b.box(Vector3(0, 2.7, 0), Vector3(6.6, 1.8, 0.16), P.TIMBER_LIGHT, Basis(Vector3.BACK, 0.025))
	b.push(0, 0, 0.1)
	_line(b, "SILVER GULCH", 2.9, 0.1, 0.8, 6.0, P.CHARCOAL)
	_line(b, "POPULATION 412  0", 2.15, 0.1, 0.36, 6.0, P.RUST)
	b.pop()


## Heavy timber, as it props the tunnels, with an iron plate hung under it.
static func _mine(b: PoiBuilder) -> void:
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 3.8, 2.0 - BURY * 0.5, 0), Vector3(0.6, 4.0 + BURY, 0.6), P.TIMBER_DARK)
		b.bar(Vector3(side * 3.8, 2.9, 0), Vector3(side * 2.9, 3.9, 0), 0.26, 0.26, P.TIMBER_DARK)
	b.box(Vector3(0, 4.1, 0), Vector3(9.0, 0.6, 0.7), P.TIMBER_DARK)
	b.box(Vector3(0, 2.5, 0), Vector3(6.6, 2.1, 0.2), P.CHARCOAL)
	for side: float in [-2.6, 2.6]:
		b.box(Vector3(side, 3.7, 0), Vector3(0.08, 0.5, 0.08), P.STEEL)
	b.push(0, 0, 0.11)
	_line(b, "CINDER RIDGE", 2.9, 0.1, 0.8, 6.0, P.ORANGE, true)
	_line(b, "COPPER   EST. 1911", 1.95, 0.1, 0.34, 6.0, P.CREAM)
	b.pop()


## Barn boards on two posts, under a little roof.
static func _mill(b: PoiBuilder) -> void:
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 3.6, 1.9 - BURY * 0.5, 0), Vector3(0.36, 3.8 + BURY, 0.36), P.TIMBER_DARK)
	b.box(Vector3(0, 2.4, 0), Vector3(7.0, 2.3, 0.24), P.RED)
	b.hull(PoiBuilder.corners_of(Rect2(-4.1, -0.7, 8.2, 1.4), 3.7, Rect2(-4.1, -0.05, 8.2, 0.1), 4.4), P.STEEL_DARK, false)
	b.push(0, 0, 0.13)
	_line(b, "MILLBROOK", 2.85, 0.1, 0.9, 6.4, P.WHITE, true)
	_line(b, "WHERE THE ROAD MET THE RAILWAY", 1.8, 0.1, 0.32, 6.4, P.CREAM)
	b.pop()


## Its own skyline over dressed stone.
static func _city(b: PoiBuilder) -> void:
	b.hull(PoiBuilder.corners_of(Rect2(-5.0, -0.8, 10.0, 1.6), -BURY, Rect2(-4.9, -0.7, 9.8, 1.4), 0.9), P.STONE_LIGHT, false)
	b.box(Vector3(0, 0.98, 0), Vector3(10.0, 0.18, 1.6), P.CHARCOAL)
	var x := -4.4
	for part: Array in [[1.0, 5.0, P.STONE], [1.3, 5.9, P.SLATE], [0.9, 5.3, P.BRICK], [1.5, 7.4, P.NAVY], [1.0, 6.1, P.STONE], [1.4, 5.5, P.SLATE], [1.0, 6.4, P.BRICK_DARK], [0.7, 4.9, P.STONE]]:
		var mid: float = x + part[0] * 0.5
		b.box(Vector3(mid, 1.0 + (part[1] - 1.0) * 0.5, -0.05), Vector3(part[0] - 0.06, part[1] - 1.0, 0.24), part[2])
		b.skin = Coat.GLOW
		for k in 3:
			b.box(Vector3(mid - 0.2 + 0.4 * (k % 2), part[1] - 0.3 - k * 0.26, 0.08), Vector3(0.16, 0.14, 0.03), P.WARM)
		b.skin = Coat.MATTE
		x += part[0]
	b.push(0, 0, 0.12)
	_board(b, 8.6, 1.4, 4.2, P.CHARCOAL, P.STONE_LIGHT)
	_line(b, "KELP BAY", 3.35, 0.2, 1.1, 7.6, P.CREAM, true)
	_line(b, "CITY", 2.1, 0.2, 1.1, 7.6, P.MUSTARD, true)
	b.pop()


## The headland's own light in small, over a drystone wall.
static func _lighthouse(b: PoiBuilder) -> void:
	b.hull(PoiBuilder.corners_of(Rect2(-4.9, -0.75, 9.8, 1.5), -BURY, Rect2(-4.7, -0.55, 9.4, 1.1), 0.9), P.STONE, false)
	for k in 12:
		b.box(Vector3(-4.2 + k * 0.76, 0.3 + 0.32 * (k % 2), 0.6), Vector3(0.6, 0.26, 0.16), P.STONE_LIGHT)
	b.box(Vector3(0, 0.98, 0), Vector3(9.7, 0.18, 1.35), P.WHITE)
	b.push(1.2, 0, 0)
	_board(b, 6.5, 1.5, 4.4, P.WHITE, P.RED)
	_line(b, "KELP BAY", 3.6, 0.2, 0.95, 5.8, P.NAVY)
	_line(b, "LIGHTHOUSE", 2.45, 0.2, 0.95, 5.9, P.RED)
	b.pop()
	var tall := 4.6
	for k in 4:
		var from := lerpf(1.0, 0.66, k / 4.0)
		var to := lerpf(1.0, 0.66, (k + 1) / 4.0)
		b.turned([Vector2(from, k * tall / 4.0), Vector2(to, (k + 1) * tall / 4.0)], 14, [P.RED if k % 2 == 0 else P.WHITE], Vector3(-3.6, 0.95, 0))
	b.push(-3.6, 0.95 + tall, 0)
	b.turned([Vector2(0.6, 0), Vector2(0.98, 0.1), Vector2(0.98, 0.24), Vector2(0, 0.24)], 14, [P.CHARCOAL])
	b.skin = Coat.GLOW
	b.turned([Vector2(0.48, 0.2), Vector2(0.48, 0.95)], 10, [P.BEACON])
	b.skin = Coat.MATTE
	for k in 6:
		var way := Vector2.from_angle(TAU * k / 6.0) * 0.5
		b.box(Vector3(way.x, 0.58, way.y), Vector3(0.08, 0.76, 0.08), P.CHARCOAL)
	b.turned([Vector2(0.7, 0.92), Vector2(0.7, 1.02), Vector2(0.12, 1.5), Vector2(0, 1.72)], 14, [P.RED])
	b.pop()
