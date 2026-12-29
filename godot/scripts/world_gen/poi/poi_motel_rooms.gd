class_name PoiMotelRooms
extends RefCounted
## The rooms of PoiKitTown.motel() that somebody got into, all those of the motels along the roads,
## and what stands along their walkways.
##
## A room is 4.4 wide with its front at +z, the door on the left and the bathroom at the back.
## Left clear: a lane from the door past the bed to the bathroom. Nothing in here can be searched,
## so drawers and cases stand open and empty.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Coat := preload("res://scripts/world_gen/poi/poi_materials.gd").Coat
const Tier := PoiBuilder.Tier
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Shop := preload("res://scripts/world_gen/poi/poi_shops.gd")
const PALE := Color("ece4d2")
const PORCELAIN := Color("eef1ee")
const HALF := Vector2(2.12, 3.2)
const TOP := 2.98  # The ceiling.
const BATH := -1.75  # The wall in front of the bathroom.
const BATH_DOOR := Vector2(-1.55, -0.68)


## Which rooms on the ground floor stand open.
static func is_open(k: int) -> bool:
	return k % 2 == 1


## A door somebody pried the boards off. The planks and the leaf are drawn by room().
static func pried(x: float, w: float, h: float, tint: Color) -> Dictionary:
	return {"kind": &"ajar", "at": Rect2(x - w * 0.5, 0, w, h), "tint": tint}


## Who was in a room last.
enum Left { STAYED, CAMPED, WRECKED, TWINS }


## A whole room, from the middle of its floor. `holes` are its door and window, `back` its other.
## `left` is one of Left, or picked by `k`. `side` are the windows of its right wall. The leaf of a
## pried door is drawn here, a `doorway` has a live one.
static func room(b: PoiBuilder, k: int, holes: Array, back: Array, tint: Color, left := -1, side: Array = []) -> void:
	b.block(Vector3(-2.2, TOP * 0.5, 0), Vector3(0.16, TOP, HALF.y * 2.0), PALE)
	for r in In._around(Rect2(-HALF.y, 0, HALF.y * 2.0, TOP), side):
		b.block(Vector3(2.2, r.get_center().y, -r.get_center().x), Vector3(0.16, r.size.y, r.size.x), PALE)
	b.block(Vector3(0, TOP + 0.06, 0), Vector3(4.5, 0.12, HALF.y * 2.0 + 0.1), PALE)
	Shop._begin(b)
	In._sheet(b, Rect2(-HALF, HALF * 2.0), TOP - 0.01, PALE.lightened(0.2), false)
	var warm: Color = [P.BRICK, P.TEAL, P.MUSTARD, P.NAVY][(k / 2) % 4]
	var second: Color = [P.MUSTARD, P.RUST, P.TEAL, P.RED][(k / 2) % 4]
	In.line_walls(b, HALF.x * 2.0 + PoiParts.WALL * 2.0, 7.0, [holes, back, side, []], [
		[0.0, 0.14, 0.05, P.WHITE], [0.14, 0.94, 0.03, warm.lerp(PALE, 0.35)], [0.94, 1.0, 0.055, P.WHITE],
		[1.0, TOP - 0.1, 0.02, PALE.lerp(second, 0.16)], [TOP - 0.1, TOP, 0.06, P.WHITE]])
	_carpet(b, warm, second)
	if holes[0]["kind"] == &"ajar":
		_door(b, holes[0]["at"], tint, k)
	_bath_wall(b, warm, second)
	_bathroom(b, second, side)
	b.push(0, 0, 0)
	match (k / 2) % 3 if left < 0 else left:
		Left.STAYED: _stayed(b, warm, second)
		Left.CAMPED: _camped(b, warm, second)
		Left.TWINS: _twins(b, warm, second)
		_: _wrecked(b, warm, second)
	b.pop()
	Shop._end(b)
	Shop.pendant(b, -0.75, 1.5, 2.25, TOP, warm)
	b.lamp(Vector3(-0.6, 2.35, 1.2), 5.5, 0.85, P.WARM, 0.7, 18.0)


static func _carpet(b: PoiBuilder, warm: Color, second: Color) -> void:
	var floor_of := Rect2(-HALF.x, BATH, HALF.x * 2.0, HALF.y - BATH)
	var dull := warm.lerp(P.TIMBER, 0.45)
	In._sheet(b, floor_of, 0.012, dull)
	for i in 7:
		for n in 8:
			var at := Vector3(floor_of.position.x + (i + 0.5 + 0.25 * (n % 2 * 2 - 1)) * floor_of.size.x / 7.0, 0.015, floor_of.position.y + (n + 0.5) * floor_of.size.y / 8.0)
			var s := 0.13
			b.face([at + Vector3(-s, 0, 0), at + Vector3(0, 0, -s), at + Vector3(s, 0, 0), at + Vector3(0, 0, s)], at - Vector3.UP, second.lerp(dull, 0.45))
	b.box(Vector3(-1.1, 0.012, HALF.y + 0.15), Vector3(1.0, 0.03, 0.36), P.STEEL)  # The sill of the door.


## The leaf, swung right in, and what is left of the boards.
static func _door(b: PoiBuilder, r: Rect2, tint: Color, k: int) -> void:
	b.push(r.position.x + 0.02, 0, HALF.y + 0.02, 98.0)
	var w := r.size.x - 0.04
	var h := r.size.y - 0.03
	b.block(Vector3(w * 0.5, h * 0.5 + 0.02, 0), Vector3(w, h, 0.05), tint)
	for face: float in [-1.0, 1.0]:
		for part: Array in [[0.22, 0.26], [0.5, 0.18], [0.79, 0.28]]:
			b.box(Vector3(w * 0.5, h * float(part[0]), face * 0.026), Vector3(w * 0.7, h * float(part[1]), 0.016), tint.darkened(0.14))
			b.box(Vector3(w * 0.5, h * float(part[0]), face * 0.032), Vector3(w * 0.6, h * float(part[1]) - 0.1, 0.016), tint.lightened(0.05))
		b.turned([Vector2(0.02, 0), Vector2(0.02, 0.04), Vector2(0.04, 0.055), Vector2(0.03, 0.09), Vector2(0, 0.095)], 12, [P.MUSTARD], Vector3(w - 0.08, 0.98, face * 0.025), Basis(Vector3.RIGHT, face * PI * 0.5))
	b.pop()
	# Snapped ends still nailed to the frame, and two of the planks on the ground outside.
	for n in 4:
		var way := 1.0 if (n + k) % 2 == 0 else -1.0
		var long := 0.26 + 0.05 * (n % 3)
		var at := Vector3(r.get_center().x + way * (r.size.x * 0.5 + 0.2 - long * 0.5), 0.45 + n * 0.47, HALF.y + 0.42)
		b.box(at, Vector3(long, 0.17, 0.045), P.TIMBER_LIGHT if n % 2 else P.TIMBER, Basis(Vector3.BACK, 0.13 * way))
		b.box(at + Vector3(way * long * 0.3, 0, 0.026), Vector3(0.03, 0.03, 0.012), P.CHARCOAL)
	for n in 2:
		b.box(Vector3(r.end.x + 0.75 + n * 0.12, 0.025 + n * 0.045, HALF.y + 0.62 + n * 0.1), Vector3(1.25 - n * 0.2, 0.045, 0.17), P.TIMBER_LIGHT if n else P.TIMBER, Basis(Vector3.UP, 0.16 - n * 0.5))


static func _bath_wall(b: PoiBuilder, warm: Color, second: Color) -> void:
	var tall := 2.1
	var paint := PALE.lerp(second, 0.16)
	for part: Array in [[-HALF.x, BATH_DOOR.x, 0.0, TOP], [BATH_DOOR.y, HALF.x, 0.0, TOP], [BATH_DOOR.x, BATH_DOOR.y, tall, TOP]]:
		var mid := Vector3((part[0] + part[1]) * 0.5, (part[2] + part[3]) * 0.5, BATH)
		var size := Vector3(part[1] - part[0], part[3] - part[2], 0.12)
		b.block(mid, size, paint)
		if part[2] == 0.0:
			b.box(Vector3(mid.x, 0.54, BATH + 0.06), Vector3(size.x, 0.8, 0.03), warm.lerp(PALE, 0.35))
			b.box(Vector3(mid.x, 0.07, BATH + 0.07), Vector3(size.x, 0.14, 0.05), P.WHITE)
			b.box(Vector3(mid.x, 0.97, BATH + 0.07), Vector3(size.x, 0.06, 0.055), P.WHITE)
	for face: float in [-1.0, 1.0]:
		for x: float in [BATH_DOOR.x, BATH_DOOR.y]:
			b.box(Vector3(x + (0.03 if x == BATH_DOOR.y else -0.03), tall * 0.5, BATH + face * 0.07), Vector3(0.1, tall, 0.07), P.WHITE)
		b.box(Vector3((BATH_DOOR.x + BATH_DOOR.y) * 0.5, tall + 0.04, BATH + face * 0.07), Vector3(BATH_DOOR.y - BATH_DOOR.x + 0.18, 0.1, 0.075), P.WHITE)


static func _bathroom(b: PoiBuilder, second: Color, side: Array) -> void:
	var back := -HALF.y
	In.tiles(b, Rect2(-HALF.x, back, HALF.x * 2.0, BATH - 0.06 - back), 0.24, PORCELAIN, second.lerp(PORCELAIN, 0.45), 0.004)
	var glaze := second.lerp(PORCELAIN, 0.7)
	b.box(Vector3(0, 0.62, back + 0.035), Vector3(HALF.x * 2.0, 1.24, 0.03), glaze)
	b.box(Vector3(0, 1.25, back + 0.045), Vector3(HALF.x * 2.0, 0.05, 0.05), second)
	for way: float in [-1.0, 1.0]:
		for r in In._around(Rect2(-BATH, 0, BATH - back, 2.0), side if way > 0.0 else []):
			b.box(Vector3(way * (HALF.x - 0.035), r.get_center().y, -r.get_center().x), Vector3(0.03, r.size.y, r.size.x), glaze)
		b.box(Vector3(way * (HALF.x - 0.045), 2.0, (back + BATH) * 0.5), Vector3(0.05, 0.05, BATH - back), second)
	# The bath, along the right wall: four sides round a hollow.
	var x := HALF.x - 0.43
	var z := (back + BATH) * 0.5 - 0.02
	var long := BATH - back - 0.16
	b.solid_box(Vector3(x, 0.27, z), Vector3(0.78, 0.54, long))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(x + way * 0.35, 0.27, z), Vector3(0.08, 0.54, long), PORCELAIN)
		b.box(Vector3(x, 0.27, z + way * (long * 0.5 - 0.04)), Vector3(0.7, 0.54, 0.08), PORCELAIN)
		b.pipe(Vector3(x + way * 0.35, 0.54, z - long * 0.5), Vector3(x + way * 0.35, 0.54, z + long * 0.5), 0.05, PORCELAIN, 10)
	b.box(Vector3(x, 0.12, z), Vector3(0.66, 0.04, long - 0.1), PORCELAIN.darkened(0.08))
	b.pipe(Vector3(x, 0.72, back + 0.05), Vector3(x, 0.72, back + 0.2), 0.025, P.STEEL, 10)
	for way: float in [-0.12, 0.12]:
		b.pipe(Vector3(x + way, 0.86, back + 0.05), Vector3(x + way, 0.86, back + 0.11), 0.035, P.STEEL, 10)
	PoiProps._rod(b, [Vector3(x, 1.5, back + 0.05), Vector3(x, 2.05, back + 0.06), Vector3(x, 2.1, back + 0.22)], 0.012, P.STEEL)
	b.turned([Vector2(0.06, 0), Vector2(0.065, 0.02), Vector2(0.02, 0.05), Vector2(0, 0.05)], 12, [P.STEEL], Vector3(x, 2.05, back + 0.24))
	# Its curtain, pulled back.
	b.pipe(Vector3(x - 0.38, 2.05, back + 0.04), Vector3(x - 0.38, 2.05, BATH - 0.06), 0.014, P.STEEL, 8)
	for k in 7:
		var at := BATH - 0.12 - k * 0.07
		b.box(Vector3(x - 0.38 + (0.025 if k % 2 else -0.025), 1.23, at), Vector3(0.022, 1.6, 0.075), second.lerp(P.WHITE, 0.25 if k % 2 else 0.6))
	# The toilet: a foot, a bowl, its seat put up and the tank behind it.
	b.push(0.72, 0, back + 0.06)
	b.solid_box(Vector3(0, 0.35, 0.3), Vector3(0.44, 0.7, 0.6))
	b.turned([Vector2(0.13, 0), Vector2(0.1, 0.16), Vector2(0.19, 0.36), Vector2(0.2, 0.4), Vector2(0.14, 0.4), Vector2(0.1, 0.28), Vector2(0, 0.27)], 16, [PORCELAIN, PORCELAIN, PORCELAIN, PORCELAIN, PORCELAIN, P.SKY.lightened(0.3)], Vector3(0, 0, 0.4))
	b.box(Vector3(0, 0.6, 0.1), Vector3(0.44, 0.4, 0.18), PORCELAIN)
	b.box(Vector3(0, 0.815, 0.1), Vector3(0.48, 0.035, 0.21), PORCELAIN.darkened(0.04))
	b.box(Vector3(0, 0.6, 0.215), Vector3(0.35, 0.38, 0.03), P.TIMBER_LIGHT, Basis(Vector3.RIGHT, -0.12))
	b.box(Vector3(-0.15, 0.72, 0.2), Vector3(0.07, 0.02, 0.03), P.STEEL)
	b.pop()
	# The basin on its foot, under the window.
	b.push(-0.08, 0, back + 0.06)
	b.solid_box(Vector3(0, 0.42, 0.2), Vector3(0.5, 0.84, 0.4))
	b.turned([Vector2(0.13, 0), Vector2(0.075, 0.08), Vector2(0.07, 0.62), Vector2(0.12, 0.7)], 14, [PORCELAIN], Vector3(0, 0, 0.17))
	b.turned([Vector2(0.1, 0.68), Vector2(0.23, 0.76), Vector2(0.25, 0.85), Vector2(0.2, 0.85), Vector2(0.15, 0.76), Vector2(0, 0.74)], 18, [PORCELAIN], Vector3(0, 0, 0.24))
	b.box(Vector3(0, 0.83, 0.04), Vector3(0.5, 0.06, 0.09), PORCELAIN)
	PoiProps._rod(b, [Vector3(0, 0.85, 0.05), Vector3(0, 0.97, 0.06), Vector3(0, 0.96, 0.16)], 0.014, P.STEEL)
	b.pop()
	# A towel on its rail and the mat.
	b.pipe(Vector3(-HALF.x + 0.11, 1.35, z - 0.35), Vector3(-HALF.x + 0.11, 1.35, z + 0.35), 0.012, P.STEEL, 8)
	b.box(Vector3(-HALF.x + 0.11, 1.08, z), Vector3(0.04, 0.56, 0.42), P.WHITE)
	b.box(Vector3(-HALF.x + 0.11, 0.92, z), Vector3(0.046, 0.06, 0.424), second)
	In._sheet(b, Rect2(0.55, BATH - 0.65, 0.62, 0.48), 0.024, second)


# What stands in the room

## A wide bed with its head to the right wall. Bare, it is only the springs and the mattress.
static func _bed(b: PoiBuilder, z: float, quilt: Color, band: Color, made := true, wide := 1.5) -> void:
	b.push(HALF.x - 0.05, 0, z, -90)
	var single := wide < 1.2
	b.solid_box(Vector3(0, 0.29, 1.03), Vector3(wide, 0.58, 2.06))
	# The head: a padded board fixed to the wall.
	b.box(Vector3(0, 0.72, 0.03), Vector3(wide + 0.12, 0.92, 0.06), Shop.WALNUT)
	for k in 3:
		In._puffed(b, Vector3((k - 1) * wide / 3.0, 0.83, 0.075), Vector3(wide / 3.0 - 0.01, 0.1, 0.62), band.lerp(PALE, 0.25), Basis(Vector3.RIGHT, PI * 0.5))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [0.2, 1.9]:
			b.box(Vector3(sx * (wide * 0.5 - 0.1), 0.06, sz), Vector3(0.07, 0.12, 0.07), P.CHARCOAL)
	b.box(Vector3(0, 0.2, 1.05), Vector3(wide - 0.04, 0.18, 1.98), PALE.darkened(0.12))
	if not made:
		b.pop()
		return
	b.box(Vector3(0, 0.4, 1.05), Vector3(wide, 0.23, 2.0), P.WHITE)
	b.box(Vector3(0, 0.4, 1.36), Vector3(wide + 0.05, 0.28, 1.43), quilt)
	for k in 4:
		b.box(Vector3(0, 0.401, 0.82 + k * 0.36), Vector3(wide + 0.056, 0.288, 0.1), band if k % 2 == 0 else P.CREAM)
	b.box(Vector3(0, 0.53, 0.62), Vector3(wide + 0.03, 0.05, 0.2), P.WHITE)
	for way: float in [0.0] if single else [-1.0, 1.0]:
		In._puffed(b, Vector3(way * 0.36, 0.56, 0.34), Vector3(0.62, 0.17, 0.4), P.WHITE)
	b.pop()


## A night table with its drawer pulled out, and a lamp.
static func _night_table(b: PoiBuilder, z: float, tint: Color, lit := true) -> void:
	b.push(HALF.x - 0.28, 0, z, -90)
	b.solid_box(Vector3(0, 0.27, 0), Vector3(0.44, 0.54, 0.42))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.205, 0.27, 0), Vector3(0.03, 0.54, 0.4), Shop.WALNUT)
	b.box(Vector3(0, 0.53, 0), Vector3(0.46, 0.035, 0.43), Shop.WALNUT.lightened(0.08))
	b.box(Vector3(0, 0.14, 0), Vector3(0.4, 0.03, 0.38), Shop.WALNUT.darkened(0.15))
	b.box(Vector3(0, 0.27, -0.18), Vector3(0.4, 0.5, 0.02), Shop.WALNUT.darkened(0.25))
	b.box(Vector3(0, 0.36, 0.15), Vector3(0.37, 0.02, 0.36), Shop.OAK.darkened(0.1))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.18, 0.41, 0.15), Vector3(0.015, 0.11, 0.36), Shop.OAK.darkened(0.1))
	b.box(Vector3(0, 0.415, 0.33), Vector3(0.39, 0.14, 0.02), Shop.WALNUT.lightened(0.05))
	b.box(Vector3(0, 0.42, 0.35), Vector3(0.09, 0.02, 0.02), P.MUSTARD)
	if lit:
		b.turned([Vector2(0.07, 0), Vector2(0.075, 0.015), Vector2(0.03, 0.04), Vector2(0.055, 0.12), Vector2(0.02, 0.2), Vector2(0.012, 0.27)], 14, [tint], Vector3(0, 0.548, -0.04))
		b.turned([Vector2(0.14, 0.24), Vector2(0.09, 0.42), Vector2(0, 0.42)], 16, [P.CREAM], Vector3(0, 0.548, -0.04))
		b.turned([Vector2(0.03, 0.4), Vector2(0.135, 0.245)], 16, [P.CREAM.darkened(0.15)], Vector3(0, 0.548, -0.04))
	b.pop()


## A low chest along the left wall, its drawers open and empty, with a dead television on it.
static func _chest(b: PoiBuilder, z: float, tint: Color, fallen := false) -> void:
	b.push(-HALF.x + 0.27, 0, z, 90)
	b.solid_box(Vector3(0, 0.36, 0), Vector3(1.4, 0.72, 0.46))
	b.box(Vector3(0, 0.7, 0), Vector3(1.44, 0.04, 0.48), Shop.WALNUT.lightened(0.08))
	for x: float in [-0.69, 0.0, 0.69]:
		b.box(Vector3(x, 0.38, 0), Vector3(0.035, 0.64, 0.44), Shop.WALNUT)
	b.box(Vector3(0, 0.38, -0.21), Vector3(1.38, 0.62, 0.02), Shop.WALNUT.darkened(0.3))
	b.box(Vector3(0, 0.08, 0), Vector3(1.38, 0.04, 0.44), Shop.WALNUT.darkened(0.15))
	for k in 4:
		var out := [0.0, 0.17, 0.1, 0.0][k] as float
		var at := Vector3(-0.345 if k < 2 else 0.345, 0.24 if k % 2 == 0 else 0.53, out)
		b.box(at + Vector3(0, 0, 0.215), Vector3(0.64, 0.26, 0.025), Shop.OAK)
		b.box(at + Vector3(0, 0, 0.24), Vector3(0.14, 0.025, 0.025), P.MUSTARD)
		if out > 0.0:
			b.box(at + Vector3(0, -0.1, 0.0), Vector3(0.6, 0.015, 0.42), Shop.OAK.darkened(0.2))
			for way: float in [-1.0, 1.0]:
				b.box(at + Vector3(way * 0.3, -0.02, 0.0), Vector3(0.015, 0.18, 0.42), Shop.OAK.darkened(0.12))
	if fallen:
		b.push(0.1, 0.0, 0.62, 14)
		b.at = b.at * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.24, 0))
	else:
		b.push(-0.18, 0.72, -0.02, 6)
	_television(b, tint)
	b.pop()
	b.pop()


static func _television(b: PoiBuilder, tint: Color) -> void:
	b.box(Vector3(0, 0.27, -0.02), Vector3(0.68, 0.46, 0.34), Shop.WALNUT.darkened(0.12))
	b.box(Vector3(0, 0.27, 0.155), Vector3(0.7, 0.48, 0.03), Shop.OAK)
	b.box(Vector3(-0.07, 0.28, 0.17), Vector3(0.5, 0.4, 0.02), P.CHARCOAL)
	b.box(Vector3(-0.07, 0.28, 0.178), Vector3(0.44, 0.34, 0.016), Color("55686b"))
	# The hole in the glass and the cracks that run from it.
	b.turned([Vector2(0.05, 0), Vector2(0, 0.004)], 7, [P.CHARCOAL.darkened(0.5)], Vector3(-0.02, 0.31, 0.187), Basis(Vector3.RIGHT, PI * 0.5))
	for k in 6:
		var way := Vector3(cos(k * 1.05 + 0.3), sin(k * 1.05 + 0.3), 0)
		b.bar(Vector3(-0.02, 0.31, 0.188) + way * 0.045, Vector3(-0.02, 0.31, 0.188) + way * (0.11 + 0.03 * (k % 3)), 0.007, 0.003, P.WHITE)
	for y: float in [0.38, 0.27]:
		b.pipe(Vector3(0.26, y, 0.165), Vector3(0.26, y, 0.2), 0.033, tint, 12)
	for k in 4:
		b.box(Vector3(0.26, 0.19 - k * 0.025, 0.172), Vector3(0.1, 0.01, 0.01), P.CHARCOAL)
	b.box(Vector3(0, 0.02, -0.02), Vector3(0.56, 0.04, 0.28), P.CHARCOAL)
	for way: float in [-1.0, 1.0]:
		b.pipe(Vector3(way * 0.02, 0.5, -0.03), Vector3(way * 0.26, 0.88, -0.09), 0.006, P.STEEL, 6)


## A case lying open with clothes in it.
static func _suitcase(b: PoiBuilder, at: Vector3, yaw: float, tint: Color) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0.02, 0), Vector3(0.66, 0.04, 0.44), tint)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.32, 0.08, 0), Vector3(0.025, 0.14, 0.44), tint)
		b.box(Vector3(0, 0.08, way * 0.21), Vector3(0.66, 0.14, 0.025), tint)
		b.box(Vector3(way * 0.2, 0.08, 0.226), Vector3(0.05, 0.05, 0.012), P.MUSTARD)
	var lid := Basis(Vector3.RIGHT, -0.35)
	b.box(Vector3(0, 0.36, -0.3), Vector3(0.66, 0.44, 0.03), tint, lid)
	b.box(Vector3(0, 0.36, -0.28), Vector3(0.58, 0.36, 0.02), P.CREAM.darkened(0.1), lid)
	for k in 3:
		b.box(Vector3(-0.2 + k * 0.2, 0.1 + 0.015 * (k % 2), 0), Vector3(0.18, 0.09, 0.34), [P.SKY, P.WHITE, P.RED][k])
	b.pop()


static func _curtains(b: PoiBuilder, tint: Color) -> void:
	PoiHomes._curtains(b, Vector3(0.75, 2.4, HALF.y), 180.0, 1.9, tint)


## A tub chair and a round table by the window.
static func _corner(b: PoiBuilder, tint: Color) -> void:
	b.push(1.45, 0, 2.3, -125)
	b.solid_box(Vector3(0, 0.35, 0), Vector3(0.66, 0.7, 0.62))
	for sx: float in [-0.24, 0.24]:
		for sz: float in [-0.22, 0.22]:
			b.pipe(Vector3(sx, 0, sz), Vector3(sx * 0.85, 0.24, sz * 0.85), 0.02, Shop.WALNUT, 8)
	b.box(Vector3(0, 0.3, 0.02), Vector3(0.6, 0.12, 0.56), tint.darkened(0.12))
	In._puffed(b, Vector3(0, 0.38, 0.04), Vector3(0.52, 0.14, 0.52), tint.lightened(0.08))
	for k in 7:
		var a := PI + PI * k / 6.0
		b.box(Vector3(cos(a) * 0.3, 0.52, sin(a) * 0.27), Vector3(0.17, 0.46 if k > 0 and k < 6 else 0.36, 0.09), tint, Basis(Vector3.UP, PI * 0.5 - a))
	b.pop()
	b.push(0.45, 0, 2.55)
	b.solid_box(Vector3(0, 0.33, 0), Vector3(0.5, 0.66, 0.5))
	b.turned([Vector2(0.2, 0), Vector2(0.2, 0.02), Vector2(0.03, 0.05), Vector2(0.03, 0.62), Vector2(0.3, 0.63), Vector2(0.31, 0.65), Vector2(0.3, 0.67), Vector2(0, 0.67)], 18, [P.CHARCOAL, P.CHARCOAL, P.STEEL, Shop.OAK, Shop.OAK, Shop.OAK, Shop.OAK])
	b.pop()


static func _can(b: PoiBuilder, at: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	b.turned([Vector2(0.034, 0), Vector2(0.036, 0.006), Vector2(0.036, 0.1), Vector2(0.034, 0.106), Vector2(0.03, 0.1), Vector2(0, 0.1)], 10, [P.STEEL, tint, P.STEEL, P.STEEL, P.STEEL_DARK], at, turn)


## Somebody checked in and never checked out.
static func _stayed(b: PoiBuilder, warm: Color, second: Color) -> void:
	_bed(b, -0.45, warm, second)
	_night_table(b, -1.45, second)
	_night_table(b, 0.6, second)
	_chest(b, -0.2, second)
	_corner(b, second)
	_curtains(b, second.lerp(P.CREAM, 0.35))
	_suitcase(b, Vector3(0.62, 0.55, -0.35), 78.0, P.NAVY)
	In._mug(b, Vector3(0.36, 0.67, 2.5), warm)
	b.box(Vector3(0.55, 0.678, 2.62), Vector3(0.2, 0.012, 0.28), P.SKY, Basis(Vector3.UP, 0.5))
	Shop._picture(b, Vector3(HALF.x, 1.75, -0.45), -90.0, Vector2(0.95, 0.62), 0)
	Shop._picture(b, Vector3(0.6, 1.7, BATH + 0.06), 0.0, Vector2(0.5, 0.62), 1)


## Somebody hid out in here for a while.
static func _camped(b: PoiBuilder, warm: Color, second: Color) -> void:
	_bed(b, -0.45, second, warm)
	_night_table(b, 0.6, warm, false)
	_chest(b, -0.2, warm)
	_curtains(b, warm.lerp(P.CREAM, 0.3))
	# A sleeping bag under the window, out of sight of it.
	In._puffed(b, Vector3(0.85, 0.1, 2.35), Vector3(1.85, 0.18, 0.72), P.GREEN)
	for k in 4:
		b.box(Vector3(0.3 + k * 0.32, 0.105, 2.35), Vector3(0.03, 0.175, 0.7), P.GREEN.darkened(0.22))
	In._puffed(b, Vector3(1.62, 0.2, 2.35), Vector3(0.34, 0.14, 0.5), P.CREAM)
	# Their stove, tins and a jug.
	b.push(-0.35, 0, 2.55)
	b.turned([Vector2(0.09, 0), Vector2(0.095, 0.02), Vector2(0.075, 0.12), Vector2(0.03, 0.14), Vector2(0, 0.14)], 14, [P.SKY.darkened(0.15)])
	for k in 3:
		var a := TAU * k / 3.0
		b.box(Vector3(cos(a) * 0.055, 0.16, sin(a) * 0.055), Vector3(0.012, 0.05, 0.06), P.STEEL_DARK, Basis(Vector3.UP, -a))
	b.turned([Vector2(0.09, 0.185), Vector2(0.1, 0.2), Vector2(0.1, 0.31), Vector2(0.092, 0.31), Vector2(0.09, 0.21), Vector2(0, 0.21)], 16, [P.STEEL_DARK])
	b.pipe(Vector3(0.1, 0.29, 0), Vector3(0.27, 0.3, 0.02), 0.012, P.CHARCOAL, 7)
	b.pop()
	for k in 5:
		_can(b, Vector3(-0.05 + 0.13 * (k % 3), 0.012, 2.9 - 0.12 * (k / 3)), [P.RED, P.MUSTARD, P.GREEN][k % 3])
	_can(b, Vector3(-0.3, 0.048, 2.1), P.MUSTARD, Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, 0.7))
	# The map on the wall: where they had been, and where they meant to go next.
	b.push(HALF.x, 1.7, -0.45, -90)
	b.box(Vector3(0, 0, 0.012), Vector3(1.25, 0.85, 0.012), Shop.PAPER)
	for part: Array in [[-0.3, 0.12, 0.44, 0.4, P.SAGE], [0.24, 0.2, 0.5, 0.3, P.SAND], [0.1, -0.22, 0.7, 0.26, P.SKY.lightened(0.2)]]:
		b.box(Vector3(part[0], part[1], 0.019), Vector3(part[2], part[3], 0.004), part[4])
	var spots: Array[Vector3] = [Vector3(-0.42, 0.22, 0.03), Vector3(-0.12, 0.05, 0.03), Vector3(0.12, 0.22, 0.03), Vector3(0.4, -0.05, 0.03)]
	for k in 4:
		b.pipe(spots[k], spots[k] + Vector3(0, 0, 0.025), 0.016, P.RED, 8)
		if k:
			b.pipe(spots[k - 1] + Vector3(0, 0, 0.012), spots[k] + Vector3(0, 0, 0.012), 0.004, P.RED, 5)
	b.pop()
	b.letter("STAY QUIET", Vector3(0.62, 1.62, BATH + 0.066), 0.24, P.CHARCOAL)
	for k in 9:
		b.box(Vector3(0.1 + k * 0.1, 1.34, BATH + 0.064), Vector3(0.018, 0.16, 0.006), P.CHARCOAL, Basis(Vector3.BACK, 0.06 * (k % 3 - 1)) if k % 5 != 4 else Basis(Vector3.BACK, 1.2))


## A family stopped here: two narrow beds, one of them made into a den for a child.
static func _twins(b: PoiBuilder, warm: Color, second: Color) -> void:
	_bed(b, -1.08, warm, second, true, 0.95)
	_bed(b, 0.72, warm, second, true, 0.95)
	_night_table(b, -0.18, second)
	_chest(b, -0.2, second)
	_curtains(b, second.lerp(P.CREAM, 0.35))
	Shop._picture(b, Vector3(HALF.x, 1.75, -0.18), -90.0, Vector2(0.95, 0.62), 1)
	# Their cases by the window, the small one still shut.
	_suitcase(b, Vector3(1.35, 0.012, 2.35), -62.0, P.RED)
	b.box(Vector3(0.42, 0.2, 2.75), Vector3(0.46, 0.36, 0.17), P.MUSTARD, Basis(Vector3.UP, 0.2))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0.42 + way * 0.13, 0.2, 2.75 - way * 0.026), Vector3(0.035, 0.365, 0.176), Shop.WALNUT, Basis(Vector3.UP, 0.2))
	PoiProps._rod(b, [Vector3(0.34, 0.38, 2.767), Vector3(0.35, 0.44, 2.765), Vector3(0.49, 0.44, 2.735), Vector3(0.5, 0.38, 2.733)], 0.011, Shop.WALNUT)
	_bear(b, Vector3(1.28, 0.55, 0.66), -70.0)
	# What the child drew, pinned up low on the wall.
	for k in 3:
		b.push(0.05 + k * 0.42, 1.42 + 0.05 * (k % 2), BATH + 0.062)
		b.box(Vector3.ZERO, Vector3(0.3, 0.22, 0.006), Shop.PAPER, Basis(Vector3.BACK, 0.05 * (k - 1)))
		b.box(Vector3(0, -0.075, 0.005), Vector3(0.26, 0.04, 0.004), P.GREEN)
		b.turned([Vector2(0.03, 0), Vector2(0, 0.004)], 10, [P.MUSTARD], Vector3(0.09, 0.06, 0.003), Basis(Vector3.RIGHT, PI * 0.5))
		b.box(Vector3(-0.05, -0.02, 0.006), Vector3(0.08, 0.07, 0.004), [P.RED, P.SKY, P.TEAL][k])
		b.pop()


static func _bear(b: PoiBuilder, at: Vector3, yaw: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	var fur := Color("a8733f")
	b.turned([Vector2(0, 0), Vector2(0.07, 0.02), Vector2(0.085, 0.08), Vector2(0.05, 0.15), Vector2(0, 0.16)], 10, [fur])
	b.turned([Vector2(0, 0), Vector2(0.05, 0.02), Vector2(0.062, 0.06), Vector2(0.045, 0.1), Vector2(0, 0.115)], 10, [fur], Vector3(0, 0.14, 0))
	b.turned([Vector2(0.028, 0), Vector2(0.02, 0.025), Vector2(0, 0.03)], 8, [P.CREAM], Vector3(0, 0.185, 0.045), Basis(Vector3.RIGHT, PI * 0.5))
	for way: float in [-1.0, 1.0]:
		b.pipe(Vector3(way * 0.045, 0.24, -0.012), Vector3(way * 0.045, 0.24, 0.012), 0.024, fur, 8)
		b.pipe(Vector3(way * 0.06, 0.11, 0.01), Vector3(way * 0.11, 0.05, 0.05), 0.024, fur, 8)
		b.pipe(Vector3(way * 0.045, 0.028, 0.04), Vector3(way * 0.065, 0.028, 0.14), 0.028, fur, 8)
		b.box(Vector3(way * 0.022, 0.215, 0.056), Vector3(0.011, 0.011, 0.01), P.CHARCOAL)
	b.pop()


## Turned over by whoever came through first.
static func _wrecked(b: PoiBuilder, warm: Color, second: Color) -> void:
	_bed(b, -0.45, warm, second, false)
	# The mattress slid half off the springs.
	var lean := Basis(Vector3.BACK, 0.13) * Basis(Vector3.UP, 0.12)
	b.box(Vector3(0.78, 0.42, -0.3), Vector3(1.95, 0.22, 1.42), P.WHITE, lean)
	for k in 5:
		b.box(Vector3(0.78, 0.42, -0.3) + lean * Vector3((k - 2) * 0.38, 0, 0), Vector3(0.05, 0.226, 1.424), P.SKY.lightened(0.25), lean)
	In._puffed(b, Vector3(0.1, 0.1, 0.95), Vector3(0.6, 0.17, 0.42), P.WHITE, Basis(Vector3.UP, 0.7))
	_night_table(b, 0.6, second, false)
	_chest(b, -0.2, second, true)
	_corner(b, warm)
	_curtains(b, second.lerp(P.CREAM, 0.35))
	Shop._picture(b, Vector3(0.6, 1.7, BATH + 0.06), 0.0, Vector2(0.5, 0.62), 2)
	b.push(HALF.x, 1.72, -0.45, -90)
	b.at = b.at * Transform3D(Basis(Vector3.BACK, 0.2), Vector3.ZERO)
	Shop._picture(b, Vector3.ZERO, 0.0, Vector2(0.95, 0.62), 0)
	b.pop()
	for k in 5:
		b.box(Vector3(-0.5 + 0.27 * k, 0.022, 1.3 + 0.22 * ((k * 2) % 3)), Vector3(0.2, 0.006, 0.28), Shop.PAPER, Basis(Vector3.UP, k * 1.3))


# Outside

## Numbers, lights and coolers along the front, and what stands on the walkways. The wall's face
## is at `front` and the rooms are `each` wide.
static func dress(b: PoiBuilder, rooms: int, each: float, storey: float, front: float, accent: Color, other: Color, floors := 2) -> void:
	Shop._begin(b)
	for k in rooms:
		var x := (k + 0.5 - rooms * 0.5) * each
		for floor_at in floors:
			b.push(x, floor_at * storey, front)
			# A plate with the number, and a lantern over it.
			b.box(Vector3(-1.99, 1.62, 0.02), Vector3(0.34, 0.24, 0.03), P.WHITE)
			b.letter(str((floor_at + 1) * 100 + k + 1), Vector3(-1.99, 1.62, 0.042), 0.17, P.CHARCOAL)
			b.box(Vector3(-1.99, 2.1, 0.02), Vector3(0.12, 0.2, 0.04), P.CHARCOAL)
			b.pipe(Vector3(-1.99, 2.16, 0.03), Vector3(-1.99, 2.16, 0.13), 0.014, P.CHARCOAL, 7)
			b.turned([Vector2(0.02, 0.17), Vector2(0.09, 0.1), Vector2(0.085, 0.09), Vector2(0.02, 0.09)], 12, [P.CHARCOAL], Vector3(-1.99, 2.02, 0.13))
			b.skin = Coat.GLOW
			b.turned([Vector2(0, -0.06), Vector2(0.05, -0.04), Vector2(0.06, 0.04), Vector2(0.05, 0.09)], 12, [P.WARM], Vector3(-1.99, 2.02, 0.13))
			b.skin = Coat.MATTE
			# The cooler under the window, and its drip down the wall.
			var paint := accent if (k + floor_at) % 2 else other
			b.box(Vector3(0.75, 0.52, 0.1), Vector3(0.86, 0.4, 0.2), PALE.darkened(0.08))
			b.box(Vector3(0.75, 0.52, 0.2), Vector3(0.78, 0.32, 0.02), P.STEEL_DARK)
			for n in 7:
				b.box(Vector3(0.75, 0.39 + n * 0.043, 0.212), Vector3(0.76, 0.02, 0.025), PALE, Basis(Vector3.RIGHT, 0.5))
			b.box(Vector3(0.75, 0.74, 0.1), Vector3(0.9, 0.03, 0.23), PALE.lightened(0.1))
			# A mat, worn in the middle.
			b.box(Vector3(-1.1, 0.012, 0.5), Vector3(0.8, 0.024, 0.45), paint.darkened(0.35))
			b.box(Vector3(-1.1, 0.014, 0.5), Vector3(0.68, 0.024, 0.33), paint.lerp(P.TIMBER_LIGHT, 0.5))
			b.pop()
	Shop._end(b)
	for k in rooms:
		var x := (k + 0.5 - rooms * 0.5) * each
		match k % 4:
			0:
				_planter(b, x + 1.75, front + 0.35, accent)
				PoiProps.lawn_chair(b, x + 0.3, front + 0.62, 8.0, 0.0, other)
			1: _planter(b, x + 1.95, front + 0.35, other)
			2: _ice_box(b, x + (2.2 if each > 4.6 else 0.75), front + 0.56)  # Beside the window where there is room.
			3: _linen_cart(b, x + 0.8, front + 0.62, accent)


static func _planter(b: PoiBuilder, x: float, z: float, tint: Color) -> void:
	b.push(x, 0, z)
	b.hold(Tier.DETAIL)
	b.solid_box(Vector3(0, 0.3, 0), Vector3(0.44, 0.6, 0.44))
	b.turned([Vector2(0.16, 0), Vector2(0.21, 0.36), Vector2(0.24, 0.37), Vector2(0.24, 0.43), Vector2(0.2, 0.43), Vector2(0.19, 0.38), Vector2(0, 0.38)], 14, [tint, tint, tint, tint, tint, P.SOIL])
	# A cactus with two arms, in flower.
	var flesh := Color("5f9a52")
	b.turned([Vector2(0.07, 0.36), Vector2(0.09, 0.6), Vector2(0.085, 0.9), Vector2(0.05, 1.02), Vector2(0, 1.05)], 10, [flesh])
	for way: float in [-1.0, 1.0]:
		var y := 0.66 + 0.09 * way
		b.pipe(Vector3(way * 0.06, y, 0), Vector3(way * 0.17, y + 0.02, 0), 0.042, flesh, 9)
		b.turned([Vector2(0.044, 0), Vector2(0.046, 0.16), Vector2(0.025, 0.23), Vector2(0, 0.24)], 9, [flesh.lightened(0.06)], Vector3(way * 0.17, y, 0))
	b.turned([Vector2(0.03, 0), Vector2(0.055, 0.05), Vector2(0, 0.03)], 7, [Color("ff7d92")], Vector3(0, 1.04, 0))
	b.release()
	b.pop()


## The ice machine: its flap is up, and all that is left inside is a scoop.
static func _ice_box(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z)
	Shop._begin(b)
	b.shaded(true)
	b.solid_box(Vector3(0, 0.95, 0), Vector3(1.0, 1.9, 0.76))
	b.box(Vector3(0, 1.42, 0), Vector3(1.0, 0.94, 0.76), P.WHITE)
	b.box(Vector3(0, 0.05, -0.02), Vector3(0.94, 0.1, 0.66), P.CHARCOAL)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.475, 0.52, 0), Vector3(0.05, 0.86, 0.76), P.WHITE)
	b.box(Vector3(0, 0.52, -0.35), Vector3(0.9, 0.86, 0.05), P.WHITE.darkened(0.08))
	b.box(Vector3(0, 0.33, 0.355), Vector3(0.9, 0.48, 0.05), P.WHITE)
	b.box(Vector3(0, 0.15, 0), Vector3(0.9, 0.06, 0.66), P.STEEL)
	b.box(Vector3(0, 0.97, 0.5), Vector3(0.9, 0.03, 0.34), P.STEEL, Basis(Vector3.RIGHT, 0.3))
	b.box(Vector3(0, 1.62, 0.385), Vector3(0.9, 0.42, 0.012), P.SKY.darkened(0.12))
	b.letter("ICE", Vector3(0, 1.62, 0.394), 0.34, P.WHITE)
	for k in 6:
		b.box(Vector3(0, 1.08 + k * 0.045, 0.386), Vector3(0.8, 0.018, 0.012), P.STEEL)
	b.box(Vector3(0.12, 0.2, 0.05), Vector3(0.16, 0.05, 0.2), P.STEEL, Basis(Vector3.UP, 0.5))
	b.pipe(Vector3(0.05, 0.22, -0.04), Vector3(-0.06, 0.24, -0.16), 0.014, P.STEEL, 7)
	Shop._end(b)
	b.pop()


## The cart that the towels came round on.
static func _linen_cart(b: PoiBuilder, x: float, z: float, tint: Color) -> void:
	b.push(x, 0, z, 6)
	Shop._begin(b)
	b.shaded(true)
	b.solid_box(Vector3(0, 0.52, 0), Vector3(1.1, 1.04, 0.52))
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.21, 0.21]:
			b.pipe(Vector3(sx, 0.12, sz), Vector3(sx, 1.02, sz), 0.018, P.STEEL, 8)
			b.pipe(Vector3(sx - 0.02, 0.06, sz), Vector3(sx + 0.02, 0.06, sz), 0.06, P.RUBBER, 12)
		b.pipe(Vector3(sx, 1.02, -0.21), Vector3(sx, 1.02, 0.21), 0.018, P.STEEL, 8)
	for y: float in [0.2, 0.58, 0.94]:
		b.box(Vector3(0, y, 0), Vector3(1.0, 0.03, 0.46), P.STEEL)
	for k in 3:
		for n in 4 - k:
			b.box(Vector3(-0.32 + k * 0.32, 0.625 + n * 0.055, 0), Vector3(0.28, 0.05, 0.36), P.WHITE if n % 2 == 0 else tint.lerp(P.WHITE, 0.55))
	for k in 2:
		In._puffed(b, Vector3(-0.24 + k * 0.46, 0.29, 0), Vector3(0.44, 0.16, 0.36), P.WHITE)
	for k in 5:
		b.turned([Vector2(0.026, 0), Vector2(0.028, 0.09), Vector2(0.011, 0.12), Vector2(0.011, 0.15), Vector2(0, 0.15)], 9, [[P.SKY, P.MUSTARD, P.WHITE][k % 3], [P.SKY, P.MUSTARD, P.WHITE][k % 3], P.WHITE, P.WHITE], Vector3(-0.38 + k * 0.09, 0.955, 0.1))
	b.box(Vector3(0.24, 1.0, 0), Vector3(0.34, 0.09, 0.3), Shop.OAK)
	# The bag for the washing, on its hoop.
	b.turned([Vector2(0.12, 0.3), Vector2(0.2, 0.42), Vector2(0.19, 0.9), Vector2(0.21, 0.96), Vector2(0.17, 0.94), Vector2(0, 0.8)], 12, [tint, tint, tint, P.STEEL, P.WHITE], Vector3(0.74, 0, 0))
	b.solid_box(Vector3(0.74, 0.5, 0), Vector3(0.38, 0.95, 0.38))
	Shop._end(b)
	b.pop()
