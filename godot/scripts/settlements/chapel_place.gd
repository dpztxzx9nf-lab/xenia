extends RefCounted
## What three people have made of the church in Silver Gulch: the last pews and the church's own doors
## across the porch, a table for whoever comes in, and candles at the altar. poi_kit_ghost.gd puts it
## up, so it is solid on the world's server too. `b` stands in the church, with +z to the street.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier

const OAK := Color("8f6a45")
const PALE := Color("a98c63")
const WAX := Color("e9dfc4")
const FLAME := Color("ffc766")

const WALL := 10.7
const RIGHT := 3.5  # Past this end of it is the way in.


static func furnish(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	_wall(b)
	# The board by the door. What is on it changes, see table_goods.gd.
	b.box(Vector3(2.75, 1.6, 9.05), Vector3(1.62, 1.02, 0.05), Color("33373a"))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(2.75, 1.6 + side * 0.53, 9.06), Vector3(1.76, 0.07, 0.08), OAK)
		b.box(Vector3(2.75 + side * 0.845, 1.6, 9.06), Vector3(0.07, 1.0, 0.08), OAK)
	b.use(Tier.DETAIL)
	_table(b)
	_candles(b)


## Four pews with their backs to the street, and the doors leaned against them.
static func _wall(b: PoiBuilder) -> void:
	b.solid_box(Vector3((RIGHT - 5.0) * 0.5, 0.58, WALL), Vector3(RIGHT + 5.0, 1.16, 0.6))
	b.solid_box(Vector3(-4.8, 0.58, 9.72), Vector3(0.5, 1.16, 1.4))
	for k in 2:
		var x := -3.0 + k * 4.25
		_pew(b, Vector3(x, 0, WALL - 0.04), 0.012 * (1 - 2 * k), 4.1)
		# Another upside down on top would be too high to shoot over, so those are cut up for planks.
		for n in 2:
			b.box(Vector3(x + 0.06 * n, 1.06 + 0.045 * n, WALL + 0.02 - 0.2 * n), Vector3(4.1 - 0.3 * n, 0.045, 0.24), PALE.darkened(0.1 * (n + k)), Basis(Vector3.UP, 0.014 * (1 - 2 * ((n + k) % 2))))
	_pew(b, Vector3(-4.84, 0, 9.7), PI * 0.5, 1.4)
	b.box(Vector3(-4.8, 1.1, 9.7), Vector3(0.3, 0.05, 1.42), PALE)
	# Each leaf lies on its side, with its panels and its hinges, and leans on the pews.
	for k in 2:
		var turn := Basis(Vector3.BACK, 0.03 * (1 - 2 * k)) * Basis(Vector3.RIGHT, -0.2)
		var mid := Vector3(-2.9 + k * 3.4, 0.45, WALL + 0.4)
		b.box(mid, Vector3(2.76, 0.88, 0.06), P.RED, turn)
		for n in 3:
			b.box(mid + turn * Vector3(-0.88 + 0.88 * n, 0, 0.033), Vector3(0.7, 0.62, 0.012), P.RED.darkened(0.2), turn)
		for n: float in [-1.0, 1.0]:
			b.box(mid + turn * Vector3(n * 1.0, 0.42, 0.034), Vector3(0.14, 0.07, 0.014), P.STEEL_DARK, turn)
	# Braces to the floor of the porch, out of everybody's way.
	for x: float in [-4.2, -0.9, 3.0]:
		b.bar(Vector3(x, 0.9, WALL - 0.3), Vector3(x, 0.03, WALL - 0.62), 0.08, 0.06, OAK.darkened(0.15))


## One whose back is to +z, or to +x with a quarter turn.
static func _pew(b: PoiBuilder, foot: Vector3, turn: float, long: float) -> void:
	var way := Basis(Vector3.UP, turn)
	b.box(foot + way * Vector3(0, 0.44, -0.04), Vector3(long, 0.06, 0.42), P.TIMBER_LIGHT, way)
	b.box(foot + way * Vector3(0, 0.56, 0.22), Vector3(long, 0.94, 0.06), P.TIMBER_LIGHT.darkened(0.08), way)
	b.box(foot + way * Vector3(0, 1.02, 0.21), Vector3(long, 0.05, 0.11), P.TIMBER_LIGHT, way)
	for side: float in [-1.0, 1.0]:
		b.box(foot + way * Vector3(side * (long * 0.5 - 0.03), 0.4, 0.0), Vector3(0.06, 0.8, 0.5), P.TIMBER_LIGHT.darkened(0.16), way)


## The long table from the vestry, with a cloth over it.
static func _table(b: PoiBuilder) -> void:
	b.solid_box(Vector3(2.9, 0.42, 6.0), Vector3(2.0, 0.84, 0.8))
	b.box(Vector3(2.9, 0.805, 6.0), Vector3(2.06, 0.05, 0.84), OAK)
	for x: float in [2.0, 3.8]:
		for z: float in [5.68, 6.32]:
			b.box(Vector3(x, 0.39, z), Vector3(0.09, 0.78, 0.09), OAK.darkened(0.12))
		b.box(Vector3(x, 0.16, 6.0), Vector3(0.06, 0.07, 0.6), OAK.darkened(0.12))
	var cloth := b.clad(PoiBuilder.Surface.Kind.CANVAS)
	b.box(Vector3(2.9, 0.832, 6.0), Vector3(1.1, 0.006, 0.86), P.CREAM)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(2.9, 0.7, 6.0 + side * 0.428), Vector3(1.1, 0.27, 0.006), P.CREAM)
	b.clad(cloth)


## On the step before the altar, one for each of those they have buried.
static func _candles(b: PoiBuilder) -> void:
	b.shaded(false)
	for k in 13:
		var tall := 0.07 + 0.045 * ((k * 5) % 4)
		var foot := Vector3(0.35 + 0.115 * k, 0.24, -5.58 - 0.13 * ((k * 3) % 3))
		b.pipe(foot, foot + Vector3.UP * tall, 0.024, WAX.darkened(0.06 * (k % 3)), 8)
		b.box(foot + Vector3.UP * (tall + 0.03), Vector3(0.02, 0.055, 0.02), FLAME)
	b.shaded(true)
	b.lamp(Vector3(1.0, 0.75, -5.3), 5.0, 0.7)
