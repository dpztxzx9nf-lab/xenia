extends RefCounted
## The plants themselves, leaf by leaf: the wild patches, the same patches picked over, and what
## stands in a bed at each stage. Every shape is one merged mesh, made once and shared.

const Kit := preload("res://scripts/map_kit.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const Stage := Crops.Stage

const SHOOT := Color("8DB85A")
const HERB := Color("5C8F4E")
const ROOT_LEAF := Color("4C7A3C")
const HEMP := Color("7C9A4A")
const BLOSSOM_LEAF := Color("56804A")
const STEM := Color("6F7F45")
const ROOT := Color("B98A5A")
const UMBEL := Color("E6E2D0")
const BERRY := Color("A93B2E")
const HEMP_BUD := Color("D8C04E")
const PETAL := Color("DDA12C")
const HEART := Color("7A4A22")
const DRY := Color("8A7A55")
## Where the plants of one bed stand, from its middle.
const IN_BED: Array[Vector2] = [Vector2(-0.3, -0.42), Vector2(0.28, -0.36), Vector2(0.0, 0.02), Vector2(-0.28, 0.42), Vector2(0.3, 0.4)]

static var _meshes: Dictionary[String, Mesh] = {}
static var _foliage: StandardMaterial3D


## Both sides of a leaf are drawn, without a shine.
static func foliage() -> StandardMaterial3D:
	if _foliage == null:
		_foliage = Kit.painted()
		_foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
		_foliage.roughness = 0.82
	return _foliage


## What stands in a bed, on y = 0. Nothing at all in an empty one.
static func in_bed(crop: String, stage: Stage) -> Mesh:
	if crop == "" or stage == Stage.EMPTY:
		return null
	return _make("bed_%s_%d" % [crop, stage], func(kit: Kit, dice: RandomNumberGenerator) -> void:
		for spot in IN_BED:
			_plant(kit, dice, crop, stage, Vector3(spot.x, 0, spot.y), dice.randf_range(0.85, 1.1)))


## A patch in the wild, about a metre and a half across, or the stubble that picking leaves.
static func wild(crop: String, picked: bool) -> Mesh:
	return _make("wild_%s_%s" % [crop, picked], func(kit: Kit, dice: RandomNumberGenerator) -> void:
		for i in 8:
			var out := Vector2.from_angle(TAU * i / 7.0 + dice.randf() * 0.5) * (0.0 if i == 7 else dice.randf_range(0.45, 0.8))
			var at := Vector3(out.x, -0.02, out.y)
			if picked:
				_stubble(kit, dice, at)
			else:
				_plant(kit, dice, crop, Stage.MATURE, at, dice.randf_range(0.8, 1.2)))


static func _make(key: String, draw: Callable) -> Mesh:
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		var dice := RandomNumberGenerator.new()
		dice.seed = hash(key)
		draw.call(kit, dice)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


static func _plant(kit: Kit, dice: RandomNumberGenerator, crop: String, stage: Stage, at: Vector3, size: float) -> void:
	if stage == Stage.SPROUT:
		kit.tube(at, at + Vector3.UP * 0.07 * size, 0.008, SHOOT, 4, 0.005, false)
		_rosette(kit, dice, at + Vector3.UP * 0.06 * size, 4, 0.1 * size, 0.045, 0.7, SHOOT)
		return
	var ripe := stage == Stage.MATURE
	match crop:
		"med_herb":
			# A low rosette of broad leaves, and flat white heads over it once it is ready.
			_rosette(kit, dice, at, 7, (0.3 if ripe else 0.22) * size, 0.1, 0.35, HERB)
			_rosette(kit, dice, at + Vector3.UP * 0.06, 6, 0.2 * size, 0.08, 1.1, HERB.lightened(0.1))
			if ripe:
				for i in 3:
					var top := at + _around(dice, 0.13) + Vector3.UP * dice.randf_range(0.36, 0.48) * size
					kit.tube(at, top, 0.008, STEM, 4, 0.006, false)
					for k in 6:
						kit.box(top + _around(dice, 0.055) + Vector3.UP * 0.01, Vector3(0.036, 0.022, 0.036), UMBEL.darkened(0.07 * (k % 3)), Basis(Vector3.UP, k * 0.7))
		"stamina_root":
			# Upright stalks from the shoulder of a fat root, with a knot of red berries.
			kit.tube(at + Vector3.DOWN * 0.02, at + Vector3.UP * (0.07 if ripe else 0.035) * size, 0.06 * size, ROOT, 7, 0.035 * size)
			for i in 5:
				var way := _around(dice, 0.16)
				var top := at + way + Vector3.UP * (0.34 if ripe else 0.22) * size
				kit.tube(at + Vector3.UP * 0.04, top, 0.01, STEM.lerp(BERRY, 0.25), 4, 0.006, false)
				_rosette(kit, dice, top, 5, 0.13 * size, 0.055, 0.15, ROOT_LEAF)
			if ripe:
				var top := at + Vector3.UP * 0.42 * size
				kit.tube(at, top, 0.009, STEM, 4, 0.007, false)
				for k in 7:
					kit.box(top + _around(dice, 0.04) + Vector3.UP * dice.randf_range(-0.02, 0.04), Vector3.ONE * 0.028, BERRY.lightened(0.06 * (k % 3)), Basis(Vector3(1, 1, 0).normalized(), k * 0.9))
		"sun_hemp":
			# One tall fibrous stalk with narrow leaves all the way up it.
			var tall := (1.0 if ripe else 0.5) * size
			var top := at + _around(dice, 0.06) + Vector3.UP * tall
			kit.tube(at, top, 0.016, STEM.lerp(DRY, 0.35), 5, 0.007, false)
			var rows := 7 if ripe else 4
			for i in rows:
				var part := (i + 1.0) / rows
				_rosette(kit, dice, at.lerp(top, part), 4, lerpf(0.26, 0.13, part) * size, 0.03, 0.45, HEMP.lightened(0.08 * part))
			if ripe:
				for k in 7:
					kit.box(top + _around(dice, 0.03) + Vector3.UP * (0.02 - k * 0.025), Vector3(0.034, 0.03, 0.034), HEMP_BUD.darkened(0.06 * (k % 3)), Basis(Vector3.UP, k * 0.8))
		"golden_blossom":
			# Grey-green leaves close to the ground, and deep yellow flowers on short stems.
			_rosette(kit, dice, at, 8, (0.24 if ripe else 0.2) * size, 0.06, 0.5, BLOSSOM_LEAF)
			for i in 3:
				var top := at + _around(dice, 0.14) + Vector3.UP * dice.randf_range(0.26, 0.4) * size * (1.0 if ripe else 0.7)
				kit.tube(at, top, 0.008, STEM, 4, 0.006, false)
				if ripe:
					_flower(kit, dice, top, 0.085 * size)
				else:
					kit.box(top, Vector3(0.026, 0.04, 0.026), BLOSSOM_LEAF.lightened(0.12))


static func _stubble(kit: Kit, dice: RandomNumberGenerator, at: Vector3) -> void:
	for i in 3:
		var foot := at + _around(dice, 0.09)
		kit.tube(foot, foot + _around(dice, 0.03) + Vector3.UP * dice.randf_range(0.05, 0.12), 0.01, DRY, 4)
	_rosette(kit, dice, at, 2, 0.13, 0.04, 0.12, DRY.lerp(HERB, 0.3))


static func _flower(kit: Kit, dice: RandomNumberGenerator, at: Vector3, reach: float) -> void:
	var tilt := Basis(Vector3(dice.randf_range(-1, 1), 0, dice.randf_range(-1, 1)).normalized() if dice.randf() > 0.01 else Vector3.RIGHT, 0.4)
	for k in 9:
		var way := tilt * (Basis(Vector3.UP, TAU * k / 9.0) * Vector3(1, 0.22, 0)).normalized()
		_leaf(kit, at, way, reach, reach * 0.26, PETAL.darkened(0.08 * (k % 2)))
	kit.tube(at - tilt.y * 0.01, at + tilt.y * 0.018, reach * 0.3, HEART, 7)


## Leaves all round one point. `lift` is how steeply they rise.
static func _rosette(kit: Kit, dice: RandomNumberGenerator, at: Vector3, count: int, long: float, wide: float, lift: float, tint: Color) -> void:
	var turn := dice.randf() * TAU
	for i in count:
		var way := Vector3(cos(turn + TAU * i / count), lift * dice.randf_range(0.7, 1.3), sin(turn + TAU * i / count)).normalized()
		_leaf(kit, at, way, long * dice.randf_range(0.8, 1.15), wide * 0.5, tint.darkened(dice.randf() * 0.16))


## Two halves folded along the middle, with a tip that hangs a little.
static func _leaf(kit: Kit, at: Vector3, way: Vector3, long: float, half: float, tint: Color) -> void:
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.99 else Vector3.RIGHT
	var up := side.cross(way)
	var middle := at + way * long * 0.45
	var tip := at + way * long + Vector3.DOWN * long * 0.16
	for hand: float in [-1.0, 1.0]:
		var edge := middle + side * half * hand + up * half * 0.35
		var normal := (up - side * hand * 0.3).normalized()
		kit._tri(at, edge, tip, normal, tint if hand > 0.0 else tint.darkened(0.08))


static func _around(dice: RandomNumberGenerator, reach: float) -> Vector3:
	var way := Vector2.from_angle(dice.randf() * TAU) * reach * dice.randf_range(0.4, 1.0)
	return Vector3(way.x, 0, way.y)
