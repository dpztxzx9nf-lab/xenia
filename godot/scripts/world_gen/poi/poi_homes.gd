class_name PoiHomes
extends RefCounted
## The insides of PoiKitTown.cottage(): the small houses of the towns and roads, the camp's store
## and the rangers' cabins. cottage() draws the shell and the counter at the back on the right.
##
## The front is +z and the floor y = 0. Left clear: a lane from the door to the back wall, the
## counter with its toolbox or till, and the sofas, tables, cabinets and buckets that spots.gd and
## the roadside stops stand in some of these (`seated` is false where they bring a sofa).

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Shop := preload("res://scripts/world_gen/poi/poi_shops.gd")
const Lodge := preload("res://scripts/world_gen/poi/poi_lodges.gd")
const PALE := Color("ece4d2")
const TOP := 3.06  # The ceiling.


static func fit(b: PoiBuilder, wide: float, deep: float, sides: Array, tint: Color, roof: Color, accent: Color, title: String, seated: bool) -> void:
	var half := Vector2(wide, deep) * 0.5 - Vector2.ONE * PoiParts.WALL
	var logs := tint == P.TIMBER
	Shop._begin(b)
	Shop.planks(b, half, Shop.OAK if logs or roof == P.BRICK else Color("c39a63"))
	b.box(Vector3(0, 0.01, half.y + PoiParts.WALL * 0.5), Vector3(1.3, 0.03, PoiParts.WALL + 0.12), Shop.OAK.darkened(0.2))  # The doorstep.
	In._sheet(b, Rect2(-half, half * 2.0), TOP, PALE.lightened(0.2), false)
	if logs:
		var pine := Lodge.PINE
		In.line_walls(b, wide, deep, sides, [[0.0, 0.16, 0.06, Lodge.BEAM], [0.16, 1.0, 0.03, pine.darkened(0.1)], [1.0, 1.08, 0.06, Lodge.BEAM], [1.08, TOP - 0.12, 0.02, pine.lightened(0.12)], [TOP - 0.12, TOP, 0.07, Lodge.BEAM]])
		for k in 4:
			b.box(Vector3(lerpf(-half.x, half.x, (k + 0.5) / 4.0), TOP - 0.1, 0), Vector3(0.18, 0.2, half.y * 2.0), Lodge.BEAM)
	else:
		var paint := PALE.lerp(tint, 0.3)
		In.line_walls(b, wide, deep, sides, [[0.0, 0.16, 0.05, P.WHITE], [0.16, 0.92, 0.03, accent.lerp(PALE, 0.55)], [0.92, 0.99, 0.055, P.WHITE], [0.99, TOP - 0.1, 0.02, paint], [TOP - 0.1, TOP, 0.07, P.WHITE]])
	if title == "CAMP STORE":
		_store(b, half, accent)
	elif logs:
		_rangers(b, wide, half, accent)
	else:
		_home(b, wide, half, roof, accent, seated)
	Shop._end(b)


## Curtains drawn back on each side of a window, on a rail. The wall is behind, at -z.
static func _curtains(b: PoiBuilder, at: Vector3, yaw: float, wide: float, tint: Color) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.pipe(Vector3(-wide * 0.5 - 0.3, 0, 0.13), Vector3(wide * 0.5 + 0.3, 0, 0.13), 0.016, P.TIMBER_DARK, 7)
	for way: float in [-1.0, 1.0]:
		for k in 5:
			var x := way * (wide * 0.5 + 0.22 - k * 0.075)
			b.hull([Vector3(x - 0.042, -1.62, 0.09), Vector3(x + 0.042, -1.62, 0.09), Vector3(x + 0.03, -1.62, 0.17), Vector3(x - 0.03, -1.62, 0.17),
				Vector3(x - 0.042, -0.01, 0.09), Vector3(x + 0.042, -0.01, 0.09), Vector3(x + 0.03, -0.01, 0.17), Vector3(x - 0.03, -0.01, 0.17)], tint.darkened(0.08 * (k % 2)), false)
	b.pop()


static func _home(b: PoiBuilder, wide: float, half: Vector2, roof: Color, accent: Color, seated: bool) -> void:
	var warm := accent if accent != P.WHITE else P.BRICK
	var second := P.NAVY if warm != P.NAVY else P.BRICK
	# The kitchen, round the counter at the back.
	In.tiles(b, Rect2(0.75, -half.y, half.x - 0.75, 2.1), 0.42, Color("dfe4e2"), Color("b9c7c6"), 0.015)
	var x := wide * 0.25
	for side: float in [-1.0, 1.0]:
		var at := x + side * 1.18
		b.box(Vector3(at, 1.95, -half.y + 0.15), Vector3(0.62, 0.035, 0.26), P.TIMBER_LIGHT)
		for n: float in [-0.24, 0.24]:
			b.box(Vector3(at + n, 1.87, -half.y + 0.11), Vector3(0.03, 0.13, 0.18), P.TIMBER)
		if side < 0.0:
			for k in 4:
				In._mug(b, Vector3(at - 0.21 + k * 0.14, 1.968, -half.y + 0.15), [warm, P.CREAM, second, P.CREAM][k])
		else:
			for k in 5:
				In._plate(b, Vector3(at - 0.13, 1.968 + k * 0.014, -half.y + 0.16))
			b.turned([Vector2(0.06, 0), Vector2(0.09, 0.09), Vector2(0.085, 0.09), Vector2(0.05, 0.02), Vector2(0, 0.02)], 12, [warm], Vector3(at + 0.17, 1.968, -half.y + 0.15))
	Lodge._stove(b, half.x - 0.48, -half.y + 2.35, -90.0, TOP)
	# A table with a cloth and two chairs by the window on the right.
	Shop._table(b, half.x - 1.35, 1.2, Vector3(0.9, 0.74, 1.3), Shop.OAK)
	b.box(Vector3(half.x - 1.35, 0.744, 1.2), Vector3(0.5, 0.008, 1.32), warm.lerp(P.CREAM, 0.3))
	PoiProps.cafe_chair(b, half.x - 1.35, 0.22, 0.0, 0.0, second)
	PoiProps.cafe_chair(b, half.x - 1.35, 2.18, 180.0, 0.0, second)
	for way: float in [-1.0, 1.0]:
		In._plate(b, Vector3(half.x - 1.35, 0.75, 1.2 + way * 0.38))
	b.turned([Vector2(0.045, 0), Vector2(0.06, 0.08), Vector2(0.03, 0.17), Vector2(0.04, 0.2)], 12, [P.SKY], Vector3(half.x - 1.35, 0.75, 1.2))
	for k in 3:
		var tip := Vector3(half.x - 1.35 + 0.06 * (k - 1), 1.07 + 0.03 * (k % 2), 1.2 + 0.05 * (k % 2))
		b.pipe(Vector3(half.x - 1.35, 0.9, 1.2), tip, 0.006, P.LEAF, 5)
		b.turned([Vector2(0, -0.02), Vector2(0.035, 0.0), Vector2(0, 0.03)], 7, [[P.RED, P.MUSTARD, P.WHITE][k]], tip)
	# The bed in the back corner, and a stand with a lamp beside it.
	Lodge._bed(b, -half.x + 0.86, -half.y + 1.13, 0.0, 1.35, second)
	Shop._table(b, -half.x + 1.86, -half.y + 0.35, Vector3(0.42, 0.52, 0.42), Shop.WALNUT)
	Lodge._oil_lamp(b, Vector3(-half.x + 1.86, 0.52, -half.y + 0.33))
	Shop._rug(b, Rect2(-half.x + 1.0, -0.35, 2.3, 1.9), warm, P.CREAM)
	if seated:
		Shop._sofa(b, -half.x + 0.55, 0.75, 90.0, 1.75, second)
		Shop._table(b, -half.x + 1.75, 0.75, Vector3(0.55, 0.42, 0.95), Shop.OAK)
		In._mug(b, Vector3(-half.x + 1.72, 0.42, 0.55), warm)
		b.box(Vector3(-half.x + 1.78, 0.43, 0.9), Vector3(0.22, 0.012, 0.3), P.SKY, Basis(Vector3.UP, 0.4))
	Shop._ledgers(b, -half.x + 0.19, half.y - 0.85, 90.0, 1.1, 1.35, roundi(wide * 3.0) + int(roof == P.SLATE) * 4)
	Shop._picture(b, Vector3(-0.35, 1.8, -half.y), 0.0, Vector2(0.8, 0.6), 0)
	Shop._picture(b, Vector3(half.x, 1.85, -half.y + 1.3), -90.0, Vector2(0.5, 0.66), 1 if roof == P.BRICK else 2)
	# Coats on pegs by the door.
	b.push(1.3, 1.72, half.y, 180)
	b.box(Vector3(0, 0, 0.02), Vector3(0.62, 0.1, 0.03), Shop.OAK)
	for k in 3:
		b.pipe(Vector3(-0.2 + k * 0.2, 0, 0.03), Vector3(-0.2 + k * 0.2, 0.02, 0.11), 0.012, P.CHARCOAL, 6)
		if k != 1:
			b.hull([Vector3(-0.31 + k * 0.2, -0.85, 0.04), Vector3(-0.09 + k * 0.2, -0.85, 0.04), Vector3(-0.1 + k * 0.2, -0.85, 0.16), Vector3(-0.3 + k * 0.2, -0.85, 0.16),
				Vector3(-0.25 + k * 0.2, 0.0, 0.05), Vector3(-0.15 + k * 0.2, 0.0, 0.05), Vector3(-0.15 + k * 0.2, 0.0, 0.11), Vector3(-0.25 + k * 0.2, 0.0, 0.11)], warm if k == 0 else P.SAGE, false)
	b.pop()
	var cloth := warm.lerp(P.CREAM, 0.45)
	for way: float in [-1.0, 1.0]:
		_curtains(b, Vector3(way * wide * 0.3, 2.45, half.y), 180.0, 1.6, cloth)
		_curtains(b, Vector3(way * half.x, 2.45, 0), -90.0 * way, 1.6, cloth)
	_curtains(b, Vector3(-wide * 0.25, 2.45, -half.y), 0.0, 1.4, cloth)


# The camp's store

static func _store(b: PoiBuilder, half: Vector2, accent: Color) -> void:
	PoiParts.shelves(b, -half.x + 0.42, -2.3, 2.7, 90)
	PoiParts.shelves(b, half.x - 0.42, 2.5, 2.2, -90)
	b.shaded(false)
	In._sign(b, Vector3(0.0, 2.6, -half.y + 0.02), 0.0, "BAIT AND TACKLE", 3.2, P.GREEN)
	# Rods in a rack on the back wall.
	b.push(-1.4, 0, -half.y + 0.2)
	b.solid_box(Vector3(0, 0.3, 0.1), Vector3(1.8, 0.6, 0.36))
	b.box(Vector3(0, 0.12, 0.1), Vector3(1.8, 0.24, 0.34), Shop.WALNUT)
	b.box(Vector3(0, 1.3, 0.0), Vector3(1.8, 0.08, 0.1), Shop.WALNUT)
	for k in 7:
		var x := -0.75 + k * 0.25
		b.pipe(Vector3(x, 0.24, 0.12), Vector3(x, 0.62, 0.09), 0.02, Color("c79a63"), 7)
		b.pipe(Vector3(x, 0.6, 0.09), Vector3(x + 0.03, 2.25, -0.02), 0.009, [P.CHARCOAL, P.RED, P.NAVY][k % 3], 6)
		b.pipe(Vector3(x - 0.035, 0.68, 0.13), Vector3(x + 0.035, 0.68, 0.13), 0.035, P.STEEL, 9)
	b.pop()
	# Produce on a table, sleeping rolls and packs on another.
	Shop._table(b, -2.5, 0.9, Vector3(0.9, 0.62, 1.9), Shop.OAK)
	for k in 2:
		PoiProps.produce_crate(b, -2.5, 0.42 + k * 0.96, 90.0, 0.62, k)
	Shop._table(b, 2.7, 1.2, Vector3(1.0, 0.62, 2.0), Shop.OAK)
	for k in 5:
		var z := 0.45 + k * 0.36
		var tint: Color = [P.RED, P.NAVY, P.GREEN, P.MUSTARD, P.RED][k]
		b.pipe(Vector3(2.38, 0.79, z), Vector3(3.02, 0.79, z), 0.15, tint, 14)
		for x: float in [2.52, 2.88]:
			b.pipe(Vector3(x - 0.02, 0.79, z), Vector3(x + 0.02, 0.79, z), 0.156, P.CREAM, 14)
	# Snowshoes and a paddle or two on the wall, a notice board by the door.
	Lodge._on_wall(b, Vector3(-half.x, 1.9, 1.75), 90.0, 1)
	Shop._notices(b, Vector3(1.6, 1.75, half.y), 180.0, Vector2(1.1, 0.8))
	for k in 2:
		b.bar(Vector3(-half.x + 0.3, 0.02, 2.7 + k * 0.3), Vector3(-half.x + 0.12, 1.3, 2.7 + k * 0.3), 0.035, 0.035, Shop.OAK)
		b.bar(Vector3(-half.x + 0.12, 1.3, 2.7 + k * 0.3), Vector3(-half.x + 0.07, 1.8, 2.7 + k * 0.3), 0.17, 0.025, accent)
	for k in 3:
		_lantern(b, Vector3(half.x - 2.3 - k * 0.5, TOP - 0.42, 0.0), [P.RED, P.GREEN, P.MUSTARD][k])
	b.box(Vector3(0, 0.02, half.y - 0.55), Vector3(1.4, 0.03, 0.8), P.GREEN.darkened(0.3))


## A storm lantern hung from a beam.
static func _lantern(b: PoiBuilder, at: Vector3, tint: Color) -> void:
	b.turned([Vector2(0.075, 0), Vector2(0.08, 0.05), Vector2(0.05, 0.07)], 10, [tint], at)
	b.turned([Vector2(0.05, 0.07), Vector2(0.062, 0.13), Vector2(0.045, 0.2)], 10, [Color("dfeaec")], at)
	b.turned([Vector2(0.06, 0.2), Vector2(0.05, 0.25), Vector2(0, 0.27)], 10, [tint], at)
	b.pipe(at + Vector3(0, 0.26, 0), Vector3(at.x, TOP - 0.02, at.z), 0.012, P.CHARCOAL, 5)


# A rangers' cabin by the road

static func _rangers(b: PoiBuilder, wide: float, half: Vector2, accent: Color) -> void:
	Lodge._map(b, Vector3(-1.0, 1.95, -half.y), 0.0)
	Lodge._radio(b, Vector3(wide * 0.25 + 1.1, 1.072, -half.y + 0.55), 0.0)
	# Two bunks along the left wall's back corner, and a stove across from them.
	Lodge._bed(b, -half.x + 0.55, -half.y + 1.13, 0.0, 0.92, P.GREEN)
	Lodge._bed(b, -half.x + 1.85, -half.y + 1.13, 0.0, 0.92, P.GREEN)
	Lodge._stove(b, half.x - 0.48, 1.7, -90.0, TOP)
	Lodge._wood_rack(b, half.x - 0.34, 2.75, -90.0, 0.8, 4)
	Shop._rug(b, Rect2(-1.0, -0.4, 2.0, 2.4), P.GREEN, P.CREAM)
	Shop._sofa(b, half.x - 2.3, 2.6, 180.0, 1.0, P.BRICK)
	Shop._notices(b, Vector3(1.45, 1.75, half.y), 180.0, Vector2(0.9, 0.8))
	Shop._ledgers(b, -half.x + 0.19, half.y - 0.85, 90.0, 1.1, 1.35, 5)
	Lodge._on_wall(b, Vector3(half.x, 1.95, -half.y + 1.7), -90.0, 1)
	Lodge._oil_lamp(b, Vector3(wide * 0.25 + 0.3, 1.072, -half.y + 0.5))
	for way: float in [-1.0, 1.0]:
		_curtains(b, Vector3(way * wide * 0.3, 2.45, half.y), 180.0, 1.6, accent)
