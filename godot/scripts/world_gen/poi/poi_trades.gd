class_name PoiTrades
extends RefCounted
## The inside of the shops that PoiKitCity.store() draws, by the name over the door: 14.8 by 16, front
## to +z and the floor at y = 0. The counter with its till stands at (-3.4, -1.6), and a wall with a
## way through it at x = 3.6 parts the shop from the back room at z = -3.6.
##
## What is searched stands in city_rooms.gd and spots.gd. Nothing here is, and what could be mistaken
## for a container is open, so one sees that it was cleared out. A lane from the door to the counter
## and to the back stays clear, and so does the board that lies across (3.4, 4.4).

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Shops := preload("res://scripts/world_gen/poi/poi_shops.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")
const WIDE := 14.8
const DEEP := 16.0
const HALF := Vector2(WIDE * 0.5 - 0.3, DEEP * 0.5 - 0.3)
const TOP := 4.18  # The ceiling.
const BACK := -3.5  # The wall behind the counter.
const FELT := Color("4c6a4a")


static func fit(b: PoiBuilder, title: String, sides: Array, accent: Color) -> void:
	Shops._begin(b)
	match title:
		"DRUG STORE", "PHARMACY", "FAMILY DRUG": _drugs(b, sides, accent)
		"HARDWARE": _hardware(b, sides, accent)
		"FEED AND SEED": _feed(b, sides, accent)
		"GUNS AND TACKLE", "GUN AND PAWN": _guns(b, title, sides, accent)
		"BARBER": _barber(b, sides, accent)
		"BOOKS": _bookshop(b, sides, accent)
		"VIDEO RENTAL": _video(b, sides, accent)
		"CAFE", "CANTEEN": _cafe(b, title, sides, accent)
		_: _market(b, sides, accent)
	Shops._end(b)
	Shops.pendant(b, 0.0, 3.0, 2.95, TOP, accent)


# Shared pieces

static func _dress(b: PoiBuilder, sides: Array, low: Color, trim: Color, up: Color) -> void:
	Shops._dress(b, WIDE, DEEP, sides, 0.95, low, trim, up, TOP)


static func _tiled(b: PoiBuilder, one: Color, two: Color) -> void:
	In.tiles(b, Rect2(-HALF, HALF * 2.0), 0.6, one, two)


## Shelves back to back, their length along x before the turn.
static func _aisle(b: PoiBuilder, x: float, z: float, wide: float, yaw := 0.0) -> void:
	b.push(x, 0, z, yaw)
	Parts.shelves(b, 0.0, 0.25, wide)
	Parts.shelves(b, 0.0, -0.25, wide, 180.0)
	b.pop()


## A board on the wall behind the counter, with runs of [kind, tint, how many] on it.
static func _ledge(b: PoiBuilder, x: float, y: float, wide: float, tint: Color, runs: Array) -> void:
	b.push(x, y, BACK + 0.17)
	b.box(Vector3(0, 0, 0), Vector3(wide, 0.035, 0.34), tint)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.2), -0.09, -0.04), Vector3(0.03, 0.15, 0.24), tint.darkened(0.2))
	var at := -wide * 0.5 + 0.1
	var dice := roundi(y * 10.0)
	for run: Array in runs:
		dice += 3
		at = Parts._goods(b, Vector3(at, 0.018, 0.02), run[0], run[1], run[2], dice, wide * 0.5 - 0.06) + 0.12
	b.pop()


# Food

static func _market(b: PoiBuilder, sides: Array, accent: Color) -> void:
	_tiled(b, Shops.PALE, Shops.PALE.darkened(0.09))
	_dress(b, sides, accent, P.WHITE, Shops.PALE)
	Parts.shelves(b, -HALF.x + 0.4, 3.0, 5.6, 90)
	_aisle(b, -3.7, 3.4, 3.6, 90.0)
	_aisle(b, 3.9, 0.9, 3.8)
	In._chiller(b, HALF.x - 0.4, 3.6, 3.4, accent)
	In._sign(b, Vector3(-HALF.x + 0.02, 2.75, 3.0), 90.0, "GROCERIES", 2.6, accent)
	In._sign(b, Vector3(-3.4, 2.95, BACK + 0.02), 0.0, "TOBACCO AND PAPERS", 3.4, accent)
	_ledge(b, -3.4, 1.5, 4.2, P.WHITE, [[0, P.BRICK, 3], [1, P.TEAL, 4], [0, P.NAVY, 2], [1, P.MUSTARD, 3]])
	_ledge(b, -3.4, 2.1, 4.2, P.WHITE, [[2, P.GREEN, 5], [2, P.ORANGE, 3], [0, P.SKY, 3]])
	# The last of the fruit in the window.
	Shops._table(b, -4.6, HALF.y - 0.6, Vector3(2.4, 0.55, 0.8), Shops.OAK)
	for k in 2:
		Props.produce_crate(b, -5.2 + k * 1.15, HALF.y - 0.6, 0.0, 0.55, k * 2)
	In._magazines(b, 4.6, HALF.y - 0.3, 2.6)
	In._spinner(b, 1.9, -2.6, accent)


# Medicine

static func _drugs(b: PoiBuilder, sides: Array, accent: Color) -> void:
	_tiled(b, P.WHITE, Shops.PALE.darkened(0.08))
	_dress(b, sides, accent.lightened(0.35), P.WHITE, P.WHITE)
	Parts.shelves(b, HALF.x - 0.4, 3.0, 5.6, -90)
	_aisle(b, 3.9, 0.9, 3.8)
	In._sign(b, Vector3(-3.4, 3.05, BACK + 0.02), 0.0, "PRESCRIPTIONS", 3.0, accent)
	In._sign(b, Vector3(HALF.x - 0.02, 2.75, 3.0), -90.0, "FIRST AID", 2.2, accent)
	for k in 3:
		_ledge(b, -3.4, 1.35 + k * 0.5, 5.0, P.WHITE, [
			[[2, P.ORANGE, 6], [1, P.WHITE, 4], [2, P.ORANGE, 3], [2, P.SKY, 5]],
			[[1, P.SKY, 5], [2, P.ORANGE, 4], [1, P.GREEN, 3], [0, P.WHITE, 3]],
			[[0, P.TEAL, 4], [2, P.WHITE, 3], [2, P.ORANGE, 5]]][k])
	# Where people waited: a row of chairs along the wall, papers, and a plant that dried out.
	for k in 5:
		Props.cafe_chair(b, -HALF.x + 0.42, 1.2 + k * 0.72, 90.0, 0.0, accent)
	Shops._table(b, -HALF.x + 0.5, 5.2, Vector3(0.7, 0.45, 0.7), P.WHITE)
	In._magazines(b, -4.4, HALF.y - 0.3, 2.2)
	Shops._palm(b, -HALF.x + 0.5, HALF.y - 0.6, P.WHITE)
	Shops._palm(b, HALF.x - 0.5, HALF.y - 0.6, P.WHITE)
	Shops._notices(b, Vector3(-HALF.x, 2.2, 2.6), 90.0, Vector2(2.0, 0.9))


# Tools

static func _hardware(b: PoiBuilder, sides: Array, accent: Color) -> void:
	Shops.planks(b, HALF, Shops.WALNUT.lightened(0.1))
	_dress(b, sides, Shops.OAK, Shops.WALNUT, Shops.PALE)
	b.push(-HALF.x + 0.32, 0, 3.4, 90)
	Shops._paint_shelf(b, 0, 0, 4.6)
	b.pop()
	In._sign(b, Vector3(-HALF.x + 0.02, 2.75, 3.4), 90.0, "PAINT", 1.8, accent)
	In._workbench(b, HALF.x - 0.42, 0.6, -90.0)
	In._sign(b, Vector3(HALF.x - 0.02, 2.75, 0.6), -90.0, "TOOLS", 1.8, accent)
	_lumber(b, HALF.x - 0.34, 4.6, -90.0)
	In._sign(b, Vector3(HALF.x - 0.02, 2.95, 4.6), -90.0, "LUMBER", 1.8, accent)
	_ledge(b, -3.4, 1.5, 4.6, Shops.WALNUT, [[1, P.STEEL_DARK, 6], [1, P.BRICK, 4], [0, P.MUSTARD, 3]])
	_ledge(b, -3.4, 2.1, 4.6, Shops.WALNUT, [[0, P.NAVY, 4], [1, P.ORANGE, 5], [0, P.RED, 3]])
	for k in 6:
		Shops._keg(b, Vector3(-3.6 + 0.62 * (k % 3), 0, 2.6 + 0.6 * (k / 3)), k % 3)
	for k in 3:
		for up in 4 - k:
			Props._hoop(b, Vector3(-3.6 + k * 0.62, 0.05 + up * 0.09, 4.1), 0.21, 0.048, [Props.ROPE, P.SKY, P.ORANGE][k], Basis.IDENTITY, 14)
	b.solid_box(Vector3(-3.0, 0.15, 4.1), Vector3(1.7, 0.3, 0.5))
	_aisle(b, 3.4, 1.0, 3.0)
	Props.wheelbarrow(b, -4.6, HALF.y - 1.0, 70.0, 0.0)
	In.pallet(b, Vector3(3.6, 0, HALF.y - 0.85))
	In._sacks(b, Vector3(3.6, 0.145, HALF.y - 0.85), 3)


## Boards on end, each length in its own stall.
static func _lumber(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 1.2, 0), Vector3(3.0, 2.4, 0.6))
	for k in 5:
		b.box(Vector3(-1.5 + k * 0.75, 0.62, 0.0), Vector3(0.05, 1.24, 0.6), Shops.WALNUT)
	b.box(Vector3(0, 1.0, 0.29), Vector3(3.05, 0.09, 0.04), Shops.WALNUT)
	b.box(Vector3(0, 0.06, 0), Vector3(3.0, 0.12, 0.6), Shops.WALNUT)
	for k in 4:
		var tall := 2.45 - 0.2 * k
		for n in 6 - k % 2:
			var lean := Basis(Vector3.RIGHT, -0.05 - 0.02 * (n / 3))
			b.box(Vector3(-1.2 + k * 0.75 + (n % 3) * 0.17 - 0.06, 0.12 + tall * 0.5 - 0.04 * (n % 2), 0.12 - 0.1 * (n / 3)), Vector3(0.15, tall - 0.08 * (n % 3), 0.045), [Shops.OAK, Shops.PALE.darkened(0.12), P.TIMBER_LIGHT, Shops.OAK.darkened(0.12)][k], lean)
	b.pop()


# The farm's

static func _feed(b: PoiBuilder, sides: Array, accent: Color) -> void:
	Shops.planks(b, HALF, Shops.OAK.darkened(0.1))
	_dress(b, sides, P.TIMBER_LIGHT, Shops.WALNUT, Shops.PALE)
	In._sign(b, Vector3(-HALF.x + 0.02, 2.75, 3.2), 90.0, "FEED", 1.8, accent)
	In._sign(b, Vector3(HALF.x - 0.02, 2.75, 3.0), -90.0, "SEED", 1.8, accent)
	In._sign(b, Vector3(-3.4, 3.0, BACK + 0.02), 0.0, "CASH ONLY", 2.2, accent)
	for k in 3:
		In.pallet(b, Vector3(-HALF.x + 0.75, 0, 1.4 + k * 1.75), 90.0)
		b.push(-HALF.x + 0.75, 0.145, 1.4 + k * 1.75, 90.0)
		In._sacks(b, Vector3.ZERO, [6, 3, 5][k])
		b.pop()
	In.pallet(b, Vector3(-3.6, 0, 3.4))
	In._sacks(b, Vector3(-3.6, 0.145, 3.4), 2)
	# Seed by the scoop: open bins along the wall, each with its own.
	b.push(HALF.x - 0.5, 0, 3.0, -90)
	b.solid_box(Vector3(0, 0.45, 0), Vector3(5.0, 0.9, 0.8))
	b.box(Vector3(0, 0.05, 0), Vector3(4.9, 0.1, 0.7), P.CHARCOAL)
	b.box(Vector3(0, 0.55, -0.38), Vector3(5.0, 0.9, 0.04), P.TIMBER)
	b.box(Vector3(0, 0.42, 0.38), Vector3(5.0, 0.64, 0.04), P.TIMBER)
	var grain: Array[Color] = [Color("d9b45a"), Color("8a5a33"), Color("e6d6a8"), Color("5d5148"), Color("c98d3e")]
	for k in 6:
		b.box(Vector3(-2.5 + k, 0.5, 0), Vector3(0.05, 0.8, 0.76), P.TIMBER_LIGHT)
		if k < 5:
			var full := 0.62 - 0.14 * (k * 3 % 4)
			b.box(Vector3(-2.0 + k, full * 0.5 + 0.05, 0), Vector3(0.95, full, 0.72), grain[k])
			b.box(Vector3(-2.0 + k, 0.62, 0.405), Vector3(0.36, 0.16, 0.012), P.WHITE)
	b.pop()
	_ledge(b, -3.4, 1.5, 4.6, Shops.WALNUT, [[0, P.LEAF, 4], [0, P.RED, 3], [0, P.MUSTARD, 4], [1, P.STEEL, 3]])
	_ledge(b, -3.4, 2.1, 4.6, Shops.WALNUT, [[1, P.GREEN, 5], [2, P.BRICK, 4], [0, P.SKY, 3]])
	_aisle(b, 3.2, 1.0, 2.6)
	Props.milk_churns(b, -4.8, HALF.y - 0.9, 0.0, 0.0)
	Props.wheelbarrow(b, 4.9, HALF.y - 0.9, -60.0, 0.0)


# Guns, which went first

static func _guns(b: PoiBuilder, title: String, sides: Array, accent: Color) -> void:
	Shops.planks(b, HALF, Shops.WALNUT.lightened(0.05))
	_dress(b, sides, Shops.WALNUT, Shops.WALNUT.darkened(0.2), P.SAGE.lightened(0.2))
	_bare_rack(b, -3.4, BACK + 0.12, 0.0, 5.6)
	_bare_rack(b, -HALF.x + 0.12, 3.2, 90.0, 5.4)
	In._sign(b, Vector3(-3.4, 3.05, BACK + 0.02), 0.0, "RIFLES", 2.0, accent)
	In._sign(b, Vector3(-HALF.x + 0.02, 3.05, 3.2), 90.0, "SHOTGUNS", 2.2, accent)
	In._workbench(b, HALF.x - 0.42, 0.6, -90.0)
	In._sign(b, Vector3(HALF.x - 0.02, 2.75, 0.6), -90.0, "REPAIRS", 2.0, accent)
	Parts.shelves(b, HALF.x - 0.4, 4.6, 3.6, -90)
	In._sign(b, Vector3(HALF.x - 0.02, 2.75, 4.6), -90.0, "CAMPING" if title.ends_with("PAWN") else "TACKLE", 2.0, accent)
	_empty_case(b, -3.6, 3.6, 90.0, 3.4)
	_empty_case(b, 3.0, 1.0, 0.0, 2.8)
	for k in 3:
		_target(b, Vector3(-HALF.x, 1.9, -2.6 + k * 1.0), k)


## A rack for long guns, its back to the wall: felt, a rail to stand them in and pegs, all bare.
static func _bare_rack(b: PoiBuilder, x: float, z: float, yaw: float, wide: float) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 1.2, 0.08), Vector3(wide, 2.4, 0.36))
	b.box(Vector3(0, 1.5, -0.06), Vector3(wide, 1.7, 0.04), FELT)
	b.box(Vector3(0, 0.34, 0.07), Vector3(wide, 0.68, 0.34), Shops.WALNUT)
	b.box(Vector3(0, 0.7, 0.07), Vector3(wide + 0.06, 0.05, 0.38), Shops.OAK)
	b.box(Vector3(0, 2.38, 0.02), Vector3(wide + 0.06, 0.1, 0.2), Shops.OAK)
	b.box(Vector3(0, 1.62, 0.02), Vector3(wide, 0.09, 0.12), Shops.OAK)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.03), 1.2, 0.05), Vector3(0.07, 2.4, 0.28), Shops.OAK)
	var count := int((wide - 0.3) / 0.24)
	for k in count:
		var at := (k + 0.5) / count * (wide - 0.3) - wide * 0.5 + 0.15
		# Prongs that held a barrel, and the hollow for its butt.
		for way: float in [-0.035, 0.035]:
			b.box(Vector3(at + way, 1.63, 0.11), Vector3(0.022, 0.06, 0.09), Shops.WALNUT)
		b.box(Vector3(at, 0.727, 0.1), Vector3(0.09, 0.006, 0.2), P.CHARCOAL)
	b.pop()


## A glass counter without its glass: a frame, and shelves of bare felt.
static func _empty_case(b: PoiBuilder, x: float, z: float, yaw: float, wide: float) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(wide, 1.0, 0.6))
	b.box(Vector3(0, 0.16, 0), Vector3(wide, 0.32, 0.6), Shops.WALNUT)
	for y: float in [0.34, 0.66]:
		b.box(Vector3(0, y, 0), Vector3(wide - 0.06, 0.025, 0.54), FELT)
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.box(Vector3(sx * (wide * 0.5 - 0.02), 0.65, sz * 0.28), Vector3(0.035, 0.68, 0.035), P.STEEL)
	for sz: float in [-1.0, 1.0]:
		b.box(Vector3(0, 0.98, sz * 0.28), Vector3(wide, 0.04, 0.04), P.STEEL)
	for sx: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(sx * (wide * 0.5 - 0.02), 0.98, 0), Vector3(0.04, 0.04, 0.6), P.STEEL)
	# What is left of the pane.
	for k in 7:
		var foot := Vector3((k / 6.0 - 0.5) * (wide - 0.3), 0.36, 0.1 * sin(k * 2.3))
		b.box(foot, Vector3(0.09 + 0.04 * (k % 3), 0.006, 0.06), Shops.ICE, Basis(Vector3.UP, k * 1.1))
	b.pop()


## A paper target on the left-hand wall, shot at.
static func _target(b: PoiBuilder, at: Vector3, dice: int) -> void:
	b.push(at.x, at.y, at.z, 90.0)
	b.box(Vector3(0, 0, 0.03), Vector3(0.7, 0.9, 0.012), Shops.PAPER)
	for k in 4:
		var wide := 0.29 - k * 0.07
		b.turned([Vector2(wide, 0), Vector2(0, 0.003 + k * 0.001)], 20, [P.CHARCOAL if k % 2 == 0 else Shops.PAPER], Vector3(0, 0, 0.037 + k * 0.001), Basis(Vector3.RIGHT, PI * 0.5))
	for k in 5:
		var a := k * 2.4 + dice
		b.box(Vector3(cos(a), sin(a), 0) * 0.05 * (1 + (k + dice) % 4) + Vector3(0, 0, 0.046), Vector3(0.018, 0.018, 0.004), P.RED)
	b.pop()


# Hair

static func _barber(b: PoiBuilder, sides: Array, accent: Color) -> void:
	In.tiles(b, Rect2(-HALF, HALF * 2.0), 0.6, P.WHITE, P.CHARCOAL.lightened(0.1))
	_dress(b, sides, P.WHITE, accent, P.SKY.lightened(0.45))
	# Four chairs before their mirrors along the right-hand wall.
	for k in 4:
		var z := -1.0 + k * 2.1
		b.push(HALF.x, 0, z, -90)
		b.box(Vector3(0, 1.65, 0.04), Vector3(1.3, 1.3, 0.06), Shops.WALNUT)
		b.box(Vector3(0, 1.65, 0.06), Vector3(1.16, 1.16, 0.05), Shops.ICE)
		b.box(Vector3(0, 0.88, 0.2), Vector3(1.5, 0.05, 0.4), P.WHITE)
		b.box(Vector3(0, 0.74, 0.17), Vector3(1.4, 0.24, 0.32), Shops.WALNUT)
		b.solid_box(Vector3(0, 0.76, 0.2), Vector3(1.5, 0.3, 0.4))
		Parts._goods(b, Vector3(-0.62, 0.905, 0.12), 2, [P.TEAL, P.ORANGE, P.GREEN, P.SKY][k], 3, k, 0.1)
		Parts._goods(b, Vector3(0.28, 0.905, 0.12), 1, P.WHITE, 2, k + 1, 0.7)
		b.pop()
		_barber_chair(b, 5.2, z, 90.0 + 14.0 * sin(k * 2.0), accent)
	# And a bench for those who waited, with something to read.
	for k in 6:
		Props.cafe_chair(b, -HALF.x + 0.42, 0.6 + k * 0.76, 90.0, 0.0, accent)
	Shops._table(b, -5.1, 2.6, Vector3(0.7, 0.42, 1.4), Shops.WALNUT)
	In._magazines(b, -4.2, HALF.y - 0.3, 2.2)
	Shops._palm(b, -HALF.x + 0.5, HALF.y - 0.6, P.BRICK)
	for k in 3:
		Shops._picture(b, Vector3(-HALF.x, 2.1, 0.8 + k * 1.7), 90.0, Vector2(0.8, 1.0), 1 + k % 2)
	In._sign(b, Vector3(-3.4, 2.95, BACK + 0.02), 0.0, "HAIRCUTS AND SHAVES", 3.6, accent)
	_ledge(b, -3.4, 1.55, 3.6, P.WHITE, [[2, P.SKY, 5], [2, P.TEAL, 4], [1, P.WHITE, 4]])


static func _barber_chair(b: PoiBuilder, x: float, z: float, yaw: float, tint: Color) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.55, 0), Vector3(0.7, 1.1, 0.8))
	b.turned([Vector2(0.34, 0), Vector2(0.34, 0.03), Vector2(0.12, 0.08), Vector2(0.07, 0.14), Vector2(0.07, 0.42)], 16, [P.STEEL])
	b.box(Vector3(0, 0.46, 0), Vector3(0.56, 0.08, 0.56), P.STEEL)
	b.box(Vector3(0, 0.55, 0.02), Vector3(0.54, 0.13, 0.56), tint)
	b.box(Vector3(0, 0.92, -0.27), Vector3(0.52, 0.66, 0.12), tint, Basis(Vector3.RIGHT, -0.12))
	b.box(Vector3(0, 1.32, -0.34), Vector3(0.3, 0.16, 0.1), tint, Basis(Vector3.RIGHT, -0.12))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.32, 0.78, -0.02), Vector3(0.1, 0.07, 0.5), P.WHITE)
		b.pipe(Vector3(side * 0.32, 0.46, 0.16), Vector3(side * 0.32, 0.76, 0.16), 0.022, P.STEEL)
		b.pipe(Vector3(side * 0.2, 0.46, 0.26), Vector3(side * 0.2, 0.2, 0.52), 0.018, P.STEEL)
	b.box(Vector3(0, 0.2, 0.54), Vector3(0.48, 0.03, 0.2), P.STEEL, Basis(Vector3.RIGHT, 0.3))
	b.pop()


# Books and films

static func _bookshop(b: PoiBuilder, sides: Array, accent: Color) -> void:
	Shops.planks(b, HALF, Shops.OAK)
	_dress(b, sides, Shops.WALNUT, Shops.WALNUT.darkened(0.15), Shops.PALE)
	for k in 3:
		Shops._ledgers(b, -HALF.x + 0.2, 0.9 + k * 2.0, 90.0, 1.9, 2.5, 3 + k * 17)
		Shops._ledgers(b, HALF.x - 0.2, 0.9 + k * 2.0, -90.0, 1.9, 2.5, 5 + k * 13)
	for k in 2:
		Shops._ledgers(b, -4.7 + k * 2.3, BACK + 0.2, 0.0, 2.2, 2.5, 7 + k * 11)
	# Two rows down the middle, one looks over them.
	for x: float in [-3.9, 3.9]:
		for way: float in [-1.0, 1.0]:
			Shops._ledgers(b, x + way * 0.19, 1.7, way * 90.0, 2.6, 1.42, roundi(x * way * 5.0) + 40)
	for side: Array in [[-HALF.x + 0.02, 90.0, "NOVELS"], [HALF.x - 0.02, -90.0, "TRAVEL"]]:
		In._sign(b, Vector3(side[0], 2.95, 2.9), side[1], side[2], 1.9, accent)
	# Somewhere to sit down with one.
	Shops._rug(b, Rect2(-6.3, 5.0, 3.4, 2.3), accent, P.CREAM)
	Shops._sofa(b, -4.6, 6.9, 180.0, 1.9, P.GREEN)
	Shops._table(b, -4.6, 5.6, Vector3(1.0, 0.42, 0.6), Shops.WALNUT)
	Shops._books(b, Vector3(-4.95, 0.42, 5.6), 0.4, 3)
	Shops._table(b, 4.9, 6.7, Vector3(1.9, 0.7, 0.9), Shops.OAK)
	for k in 3:
		for up in 4 - k:
			b.box(Vector3(4.3 + k * 0.5, 0.72 + up * 0.045, 6.7), Vector3(0.2, 0.04, 0.28), [P.NAVY, P.MUSTARD, P.BRICK][(k + up) % 3], Basis(Vector3.UP, 0.2 * up - 0.3))


static func _video(b: PoiBuilder, sides: Array, accent: Color) -> void:
	_tiled(b, accent.lightened(0.25), accent.lightened(0.18))
	_dress(b, sides, P.MUSTARD, accent, Shops.PALE)
	_tapes(b, -HALF.x + 0.14, 3.0, 90.0, 6.0, 2.1, 3)
	_tapes(b, HALF.x - 0.14, 3.0, -90.0, 6.0, 2.1, 8)
	for side: Array in [[-HALF.x + 0.02, 90.0, "NEW RELEASES"], [HALF.x - 0.02, -90.0, "COMEDY"]]:
		In._sign(b, Vector3(side[0], 2.75, 3.0), side[1], side[2], 3.0, accent)
	for x: float in [-3.9, 3.9]:
		for way: float in [-1.0, 1.0]:
			_tapes(b, x + way * 0.13, 1.5, way * 90.0, 3.0, 1.45, roundi(x * way * 3.0) + 30)
	In._sign(b, Vector3(-3.4, 2.95, BACK + 0.02), 0.0, "BE KIND, REWIND", 3.2, accent)
	_ledge(b, -3.4, 1.55, 4.2, P.WHITE, [[0, P.NAVY, 5], [0, P.CHARCOAL, 4], [0, P.RED, 4]])
	In._spinner(b, 1.9, -2.6, accent)
	for k in 2:
		_poster(b, Vector3(-HALF.x, 1.9, -2.5 + k * 1.3), 90.0, k)
		_poster(b, Vector3(HALF.x, 1.9, -2.5 + k * 1.3), -90.0, k + 2)


## Boxes with their fronts to the room, on narrow boards. Some are out, and stay out.
static func _tapes(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, tall: float, dice: int) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, tall * 0.5, 0), Vector3(wide, tall, 0.26))
	b.box(Vector3(0, tall * 0.5, -0.1), Vector3(wide, tall, 0.04), P.CHARCOAL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.02), tall * 0.5, 0), Vector3(0.04, tall, 0.24), P.CHARCOAL)
	b.box(Vector3(0, 0.08, 0), Vector3(wide, 0.16, 0.24), P.CHARCOAL)
	var tints: Array[Color] = [P.RED, P.NAVY, P.TEAL, P.ORANGE, P.BRICK_DARK, P.MUSTARD, P.GREEN]
	var lean := Basis(Vector3.RIGHT, -0.2)
	var rows := int((tall - 0.2) / 0.3)
	var count := int((wide - 0.12) / 0.17)
	for row in rows:
		var y := 0.18 + row * (tall - 0.2) / rows
		b.box(Vector3(0, y, 0), Vector3(wide - 0.08, 0.02, 0.2), P.WHITE)
		for k in count:
			dice += 1
			var luck := posmod(hash(dice), 23)
			if luck < 4:
				continue
			var mid := Vector3((k + 0.5) / count * (wide - 0.12) - wide * 0.5 + 0.06, y + 0.115, 0.03)
			var tint := tints[luck % 7]
			b.box(mid, Vector3(0.13, 0.2, 0.028), tint, lean)
			b.box(mid + lean * Vector3(0, 0.05 if luck % 2 else -0.05, 0.015), Vector3(0.1, 0.045, 0.003), P.CREAM, lean)
	b.pop()


## A film nobody made, on a side wall.
static func _poster(b: PoiBuilder, at: Vector3, yaw: float, kind: int) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.02), Vector3(0.9, 1.3, 0.04), P.CHARCOAL)
	var sky: Color = [P.ORANGE, P.NAVY, P.TEAL, P.BRICK][kind]
	b.box(Vector3(0, 0, 0.035), Vector3(0.8, 1.2, 0.03), sky)
	b.box(Vector3(0, -0.36, 0.04), Vector3(0.8, 0.46, 0.03), sky.darkened(0.45))
	b.turned([Vector2(0.2, 0), Vector2(0, 0.004)], 20, [P.CREAM], Vector3(0.12, 0.14, 0.052), Basis(Vector3.RIGHT, PI * 0.5))
	b.letter(["DUST", "TIDE", "NORTH", "EMBER"][kind], Vector3(0, -0.4, 0.058), 0.17, P.CREAM)
	b.pop()


# A bite to eat

static func _cafe(b: PoiBuilder, title: String, sides: Array, accent: Color) -> void:
	var works := title == "CANTEEN"
	if works:
		_tiled(b, Shops.PALE, P.SAGE)
	else:
		Shops.planks(b, HALF, Shops.OAK)
	_dress(b, sides, accent if works else Shops.WALNUT, P.WHITE, Shops.PALE)
	for k in 5:
		In._stool(b, -5.2 + k * 0.9, -0.62)
	In._sign(b, Vector3(-3.4, 3.05, BACK + 0.02), 0.0, "HOT MEALS" if works else "COFFEE AND CAKE", 3.0, accent)
	_ledge(b, -3.4, 1.5, 4.6, P.WHITE, [[1, P.CREAM, 6], [2, P.BRICK, 4], [1, P.TEAL, 5]])
	_ledge(b, -3.4, 2.1, 4.6, P.WHITE, [[1, P.WHITE, 8], [2, P.GREEN, 3], [0, P.MUSTARD, 4]])
	if works:
		# Long tables with benches, as everybody ate at once.
		for x: float in [-4.6, 5.3]:
			for z: float in [2.2, 5.6]:
				if x > 0.0 and z > 3.0:
					continue
				_long_table(b, x, z, 2.6 if x > 0.0 else 3.6)
		Shops._bread_rack(b, HALF.x - 0.35, 6.0, -90.0, 2.0)
	else:
		for spot: Vector2 in [Vector2(-5.6, 2.0), Vector2(-3.0, 3.4), Vector2(-5.4, 5.6), Vector2(5.6, 1.0), Vector2(5.7, 6.2)]:
			Shops._round_table(b, spot.x, spot.y)
			for k in 2:
				var yaw := 90.0 + k * 180.0 + spot.x * 9.0
				var out := Vector2(sin(deg_to_rad(yaw)), cos(deg_to_rad(yaw))) * -0.68
				Props.cafe_chair(b, spot.x + out.x, spot.y + out.y, yaw, 0.0, accent)
		Shops._bread_rack(b, HALF.x - 0.35, 3.4, -90.0, 1.8)
	for k in 2:
		Shops._picture(b, Vector3(-HALF.x, 2.2, 1.8 + k * 3.2), 90.0, Vector2(1.5, 0.95), 0)
	Shops._notices(b, Vector3(HALF.x, 2.3, 0.6), -90.0, Vector2(1.6, 0.8))


static func _long_table(b: PoiBuilder, x: float, z: float, wide: float) -> void:
	Shops._table(b, x, z, Vector3(wide, 0.74, 0.8), P.TIMBER_LIGHT)
	for way: float in [-1.0, 1.0]:
		Shops._table(b, x, z + way * 0.75, Vector3(wide - 0.2, 0.45, 0.3), P.TIMBER)
	for k in 3:
		var at := Vector3(x + (k - 1) * wide * 0.3, 0.74, z + 0.18 * (1 if k % 2 else -1))
		In._plate(b, at)
		In._mug(b, at + Vector3(0.22, 0, 0.05), P.CREAM)
	In._table_set(b, Vector3(x, 0.74, z))
