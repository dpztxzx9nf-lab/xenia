class_name PlantShapes
extends RefCounted
## Draws trees, plants and rocks the way they are built: a trunk that flares into the ground,
## limbs that carry the leaves, boughs in whorls, ribs on a cactus, stone broken along flat
## planes. Everything is worked out from a seed, so a shape is the same for everyone.
##
## Each kind has a few variants. mid() is what a whole tile of land is drawn with, close() is the
## same plant in full, for the few that stand near the camera: see close_plants.gd. Leaves keep
## their tone in alpha, under WorldShapes.LEAF_TOP, and whatever is no leaf has 1.

const PINE_DEEP := Color("1f5a37")
const LEAF_DEEP := Color("3f7d2b")
const SAGE_DEEP := Color("747f42")
const CACTUS_DEEP := Color("37703c")
const STONE_LIGHT := Color("9b9ca0")
const RED_LIGHT := Color("cf6c42")
const BARK_LIGHT := Color("94674a")
const DEADWOOD := Color("9b8a78")
const NO_TONE := 0.4  # A leaf whose tone is still to be given.

## How many variants there are of each kind.
const VARIANTS: Dictionary[StringName, int] = {&"pine": 4, &"pine_far": 1, &"oak": 3, &"oak_far": 1, &"cactus": 3, &"bush": 2, &"sage": 2,
	&"rock": 3, &"red_rock": 3, &"tuft": 2}
## One pine in this many is dead and bare.
const SNAG_IN := 23

## A planted tree is drawn in two layers: what it is built of, and the loose leaves over that.
enum Part { ALL, BODY, LEAVES }

var spots := PackedVector3Array()
var normals := PackedVector3Array()
var tints := PackedColorArray()
var order := PackedInt32Array()
var _dice := RandomNumberGenerator.new()
var _only := Part.ALL
static var _kept: Dictionary[String, Array] = {}
static var _keeping := Mutex.new()


## What decides about a plant: its place in the world, in metres.
static func dice_at(x: float, z: float) -> int:
	return hash(Vector2i(roundi(x), roundi(z)))


## Where a bird would sit on one.
static func perch(id: StringName, variant: int) -> Vector3:
	if id == &"pine":
		return Vector3(0, float(PINES[variant][0]) - 0.1, 0) if variant < 3 else Vector3(0.12, 7.4, 0)
	var top: Array = OAKS[variant][0]
	return (top[0] as Vector3) + Vector3.UP * ((top[1] as Vector3).y + 0.1)


## Which variant stands at a place in the world. Every ring and the close view agree on it.
static func variant_at(id: StringName, dice: int) -> int:
	var count: int = VARIANTS.get(id, 1)
	if id == &"pine":
		return 3 if posmod(dice >> 9, SNAG_IN) == 0 else posmod(dice >> 4, 3)
	return posmod(dice >> 4, count)


static func mid(id: StringName, variant: int) -> Array:
	return _made(id, variant, false)


static func close(id: StringName, variant: int) -> Array:
	return _made(id, variant, true)


## One layer of the full shape, for the places that are drawn on worker threads: see
## PoiBuilder.grown(). Kept, for a town has many of them.
static func layer(id: StringName, variant: int, part: Part) -> Array:
	var key := "%s%d_%d" % [id, variant, part]
	_keeping.lock()
	if not _kept.has(key):
		_kept[key] = _made(id, variant, true, part)
	var made := _kept[key]
	_keeping.unlock()
	return made


static func _made(id: StringName, variant: int, near: bool, part := Part.ALL) -> Array:
	var it := PlantShapes.new()
	it._only = part
	it._dice.seed = hash([String(id).trim_suffix("_far"), variant])
	match id:
		&"pine":
			if variant == 3:
				it._snag(near)
			elif near:
				it._pine(variant)
			else:
				it._pine_mid(variant)
		&"pine_far":
			it._pine_far()
		&"oak":
			it._oak(variant, near)
		&"oak_far":
			it._oak_far()
		&"cactus":
			it._cactus(variant, near)
		&"bush":
			it._bush(variant, near)
		&"sage":
			it._sage(variant, near)
		&"rock":
			it._rock(variant, near, WorldShapes.STONE, STONE_LIGHT, Vector3(1.2, 1.0, 1.0))
		&"red_rock":
			it._rock(variant, near, WorldShapes.RED_STONE, RED_LIGHT, Vector3(1.05, 1.25, 1.0))
		&"tuft":
			it._tuft(variant, near)
	return it.arrays()


func arrays() -> Array:
	# Every face is seen from the side it is lit from.
	for f in range(0, order.size(), 3):
		var a := order[f]
		var b := order[f + 1]
		var c := order[f + 2]
		if (spots[c] - spots[a]).cross(spots[b] - spots[a]).dot(normals[a] + normals[b] + normals[c]) < 0.0:
			order[f + 1] = c
			order[f + 2] = b
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = spots
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_COLOR] = tints
	made[Mesh.ARRAY_INDEX] = order
	return made


## Start again from another seed, for whoever draws with the pieces.
func shuffle(dice: int) -> void:
	_dice.seed = dice


static func leaf(tint: Color) -> Color:
	return Color(tint, NO_TONE)


# The pieces

func _corner(at: Vector3, normal: Vector3, tint: Color) -> int:
	spots.append(at)
	normals.append(normal.normalized())
	tints.append(tint)
	return spots.size() - 1


## A tapering limb through some points, shaded round. `reach` is its radius at each of them.
func limb(path: Array[Vector3], reach: Array[float], sides: int, tint: Color, tip := true) -> void:
	if _only == Part.LEAVES:
		return
	var side := Vector3.ZERO
	var first := spots.size()
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = side.slide(along) if side != Vector3.ZERO else along.cross(Vector3.FORWARD if absf(along.z) < 0.8 else Vector3.RIGHT)
		side = side.normalized()
		var other := side.cross(along)
		for k in sides:
			var turn := TAU * k / sides
			var out := side * cos(turn) + other * sin(turn)
			_corner(path[i] + out * reach[i], out, tint)
	for i in path.size() - 1:
		for k in sides:
			var a := first + i * sides + k
			var b := first + i * sides + (k + 1) % sides
			order.append_array([a, b, a + sides, b, b + sides, a + sides])
	if tip:
		var last := first + (path.size() - 1) * sides
		for k in range(1, sides - 1):
			order.append_array([last, last + k, last + k + 1])


## The corners of a ball of twenty faces, each split into four `finer` times, and its faces.
static func ball(finer: int) -> Array:
	var tips := PackedVector3Array([Vector3.UP])
	for ring in 2:
		for i in 5:
			var turn := TAU * (i + 0.5 * ring) / 5.0
			tips.append(Vector3(cos(turn) * 0.894, 0.447 if ring == 0 else -0.447, sin(turn) * 0.894))
	tips.append(Vector3.DOWN)
	var faces := PackedInt32Array()
	for i in 5:
		var a := 1 + i
		var b := 1 + (i + 1) % 5
		var c := 6 + i
		var d := 6 + (i + 1) % 5
		faces.append_array([0, a, b, a, c, b, b, c, d, 11, d, c])
	for step in finer:
		var split := PackedInt32Array()
		var halves: Dictionary[Vector2i, int] = {}
		for f in range(0, faces.size(), 3):
			var mids: Array[int] = []
			for k in 3:
				var from := faces[f + k]
				var to := faces[f + (k + 1) % 3]
				var key := Vector2i(mini(from, to), maxi(from, to))
				if not halves.has(key):
					halves[key] = tips.size()
					tips.append((tips[from] + tips[to]).normalized())
				mids.append(halves[key])
			split.append_array([faces[f], mids[0], mids[2], mids[0], faces[f + 1], mids[1], mids[2], mids[1], faces[f + 2], mids[0], mids[1], mids[2]])
		faces = split
	return [tips, faces]


## A lumpy mass of leaves, lit as the round thing it is. The dark underside is part of the paint.
func clump(at: Vector3, size: Vector3, finer: int, dark: Color, light: Color, rough := 0.16) -> void:
	if _only == Part.LEAVES:
		return
	var round_one := ball(finer)
	var tips: PackedVector3Array = round_one[0]
	var turn := Basis(Vector3.UP, _dice.randf() * TAU)
	var first := spots.size()
	for tip in tips:
		var way := turn * tip
		var here := at + way * size * (1.0 + _dice.randf_range(-rough, rough))
		_corner(here, way / size, leaf(dark.lerp(light, smoothstep(-0.45, 0.55, way.y))))
	for i: int in round_one[1]:
		order.append(first + i)


## One spray of leaves: a folded, pointed blade, seen from both sides.
func spray(at: Vector3, way: Vector3, face: Vector3, long: float, wide: float, dark: Color, light: Color, lit := Vector3.ZERO) -> void:
	way = way.normalized()
	var side := way.cross(face).normalized()
	face = side.cross(way)
	var normal := face if lit == Vector3.ZERO else lit
	var a := _corner(at, normal, leaf(dark))
	var b := _corner(at + way * long * 0.42 + side * wide - face * wide * 0.25, normal + side * 0.35, leaf(dark.lerp(light, 0.55)))
	var c := _corner(at + way * long - face * long * 0.12, normal, leaf(light))
	var d := _corner(at + way * long * 0.42 - side * wide - face * wide * 0.25, normal - side * 0.35, leaf(dark.lerp(light, 0.55)))
	order.append_array([a, b, c, a, c, d])


## Leaves all over a clump, denser on top and thin underneath, where the limbs show.
func _leaves(at: Vector3, size: Vector3, count: int, long: float, dark: Color, light: Color, crown: Vector3) -> void:
	if _only == Part.BODY:
		return
	for k in count:
		# Evenly over the ball, along a spiral.
		var y := 1.0 - 2.0 * (k + 0.5) / count
		var turn := k * 2.39996 + _dice.randf_range(-0.3, 0.3)
		var flat := sqrt(1.0 - y * y)
		var way := Vector3(cos(turn) * flat, y, sin(turn) * flat)
		var foot := at + way * size * _dice.randf_range(0.72, 1.0)
		var loose := Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1), _dice.randf_range(-1, 1))
		var out := (way.cross(loose).normalized() + way * _dice.randf_range(0.2, 0.7) + Vector3.DOWN * 0.18).normalized()
		var big := long * _dice.randf_range(0.7, 1.25)
		var sky := smoothstep(-0.6, 0.75, way.y)
		var lit := (way * 1.2 + (foot - crown).normalized() + loose * 0.22).normalized()
		spray(foot, out, way + loose * 0.35, big, big * 0.34, dark.lerp(light, sky * 0.45), dark.lerp(light, 0.25 + sky * 0.75), lit)


# Trees

## Height, how wide its lowest boughs reach, where they start, and how much of a taper it has.
const PINES: Array[Array] = [[9.6, 2.35, 1.35, 1.0], [10.6, 1.85, 1.0, 0.9], [9.0, 2.5, 2.3, 1.2]]


func _pine_trunk(tall: float, sides: int) -> void:
	limb([Vector3(0, -0.6, 0), Vector3(0, 0.1, 0), Vector3(0, 0.6, 0), Vector3(0.03, tall * 0.5, 0), Vector3(0, tall * 0.97, 0)],
		[0.36, 0.31, 0.22, 0.15, 0.03], sides, WorldShapes.BARK, false)


## Boughs in whorls round the trunk. The low ones hang, the high ones reach up.
func _pine(variant: int) -> void:
	var plan := PINES[variant]
	var tall: float = plan[0]
	_pine_trunk(tall, 9)
	# The shade inside the tree: a dark ragged core that hides the trunk behind the boughs.
	for k in 7:
		var up := k / 7.0
		_skirt(lerpf(plan[2] + 0.1, tall - 1.5, up), (float(plan[1]) * pow(1.0 - up * 0.9, float(plan[3]) * 0.85)) * 0.55, (tall - float(plan[2])) / 7.0 * 1.8, 5, k * 0.8, PINE_DEEP, PINE_DEEP.darkened(0.3))
	var y: float = plan[2]
	# A few dead stubs under the green ones.
	for k in 5:
		var turn := k * 2.4 + variant
		var out := Vector3(cos(turn), -0.12, sin(turn))
		var foot := Vector3(0, y * (0.45 + 0.1 * k), 0)
		limb([foot, foot + out * _dice.randf_range(0.4, 0.8)], [0.035, 0.012], 3, DEADWOOD, false)
	var whorl := 0
	while y < tall - 0.35:
		var up: float = (y - plan[2]) / (tall - plan[2])
		var reach: float = plan[1] * pow(1.0 - up, plan[3] * 0.85) + 0.12
		var count := maxi(roundi(lerpf(10.0, 6.0, up)), 4)
		for k in count:
			var turn := TAU * (k + _dice.randf_range(-0.22, 0.22)) / count + whorl * 1.1
			_bough(Vector3(0, y + _dice.randf_range(-0.14, 0.14), 0), turn, reach * _dice.randf_range(0.8, 1.12), lerpf(-0.22, 0.4, up), up)
		y += lerpf(0.46, 0.27, up)
		whorl += 1
	for k in 4:
		var turn := k * TAU / 4.0
		spray(Vector3(0, tall - 0.5, 0), Vector3(cos(turn) * 0.28, 1.0, sin(turn) * 0.28), Vector3(cos(turn), 0.3, sin(turn)), 0.62, 0.09, WorldShapes.PINE, WorldShapes.PINE_LIGHT, Vector3(cos(turn), 1.0, sin(turn)))


## One bough: needles hanging to both sides of a drooping spine, in fingers.
func _bough(foot: Vector3, turn: float, long: float, lift: float, up: float) -> void:
	var out := Vector3(cos(turn), 0, sin(turn))
	var side := Vector3(-out.z, 0, out.x)
	var fingers := maxi(roundi(long / 0.42), 2)
	var dark := PINE_DEEP.lerp(WorldShapes.PINE, up * 0.5)
	var sag := long * 0.20
	var spine: Array[Vector3] = []
	for i in fingers + 1:
		var t := float(i) / fingers
		spine.append(foot + out * long * t + Vector3.UP * (lift * long * t - sag * t * t * 1.6 + sag * 0.45 * t * t * t))
	for i in fingers:
		var t := (i + 0.5) / fingers
		var wide := long * lerpf(0.36, 0.5, up) * (1.0 - t * 0.62) * smoothstep(-0.15, 0.3, t) + 0.06
		var lit := (Vector3.UP * 0.9 + out * 0.65)
		var near_tint := dark.lerp(WorldShapes.PINE, t * 0.6)
		var far_tint := WorldShapes.PINE.lerp(WorldShapes.PINE_LIGHT, t * 0.75 + up * 0.25)
		for way: float in [-1.0, 1.0]:
			var a := _corner(spine[i], lit, leaf(near_tint))
			var b := _corner(spine[i + 1], lit, leaf(near_tint.lerp(far_tint, 0.5)))
			var hang := Vector3.DOWN * wide * 0.62
			var tip := _corner(spine[i + 1] + out * wide * 0.5 + side * way * wide + hang * _dice.randf_range(0.7, 1.3), lit + side * way * 0.6, leaf(far_tint))
			var back := _corner(spine[i].lerp(spine[i + 1], 0.35) + side * way * wide * 0.62 + hang * 0.6, lit + side * way * 0.6, leaf(near_tint.lerp(far_tint, 0.6)))
			order.append_array([a, back, tip, a, tip, b])
	var end := spine[-1]
	spray(spine[-2], end - spine[-2], Vector3.UP, spine[-2].distance_to(end) + 0.24, 0.12, WorldShapes.PINE, WorldShapes.PINE_LIGHT, Vector3.UP + out * 0.6)


## The same tree as a stack of ragged skirts.
func _pine_mid(variant: int) -> void:
	var plan := PINES[variant]
	var tall: float = plan[0]
	limb([Vector3(0, -0.6, 0), Vector3(0, 0.5, 0), Vector3(0, tall * 0.55, 0)], [0.34, 0.22, 0.14], 5, WorldShapes.BARK, false)
	var layers := 6
	for k in layers:
		var up := float(k) / layers
		var foot: float = lerpf(plan[2] - 0.35, tall - 1.3, up)
		var reach: float = plan[1] * pow(1.0 - up * 0.9, plan[3] * 0.85) + 0.15
		_skirt(foot, reach, (tall - plan[2]) / layers * 1.7, 6, k * 0.7, WorldShapes.PINE.lerp(WorldShapes.PINE_LIGHT, up), PINE_DEEP)


func _skirt(foot: float, reach: float, tall: float, points: int, turned: float, light: Color, dark: Color) -> void:
	var top := _corner(Vector3(0, foot + tall, 0), Vector3.UP, leaf(dark.lerp(light, 0.4)))
	var first := spots.size()
	for k in points * 2:
		var turn := TAU * k / (points * 2) + turned
		var out := Vector3(cos(turn), 0, sin(turn))
		var tip := k % 2 == 0
		var far := reach * (_dice.randf_range(0.92, 1.12) if tip else 0.6)
		_corner(out * far + Vector3.UP * (foot + (0.0 if tip else tall * 0.22) + _dice.randf_range(-0.08, 0.08)), out + Vector3.UP * 0.3, leaf(light.darkened(0.06) if tip else dark))
	for k in points * 2:
		order.append_array([top, first + (k + 1) % (points * 2), first + k])


func _pine_far() -> void:
	for k in 3:
		_skirt([0.7, 3.2, 5.9][k], [2.2, 1.7, 1.05][k], [4.0, 3.7, 3.7][k], 3, k * 0.9, WorldShapes.PINE.lerp(WorldShapes.PINE_LIGHT, k * 0.25), PINE_DEEP)


## A pine that died standing.
func _snag(near: bool) -> void:
	var tall := 7.4
	limb([Vector3(0, -0.6, 0), Vector3(0, 0.1, 0), Vector3(0, 0.6, 0), Vector3(0.05, 3.6, 0.04), Vector3(0.12, tall, 0)],
		[0.38, 0.32, 0.23, 0.16, 0.05], 8 if near else 5, DEADWOOD)
	for k in 22 if near else 9:
		var y := lerpf(1.5, tall - 0.4, float(k) / (22.0 if near else 9.0))
		var turn := k * 2.4
		var long := lerpf(1.5, 0.35, y / tall) * _dice.randf_range(0.4, 1.1)
		var out := Vector3(cos(turn), _dice.randf_range(-0.25, 0.2), sin(turn))
		var foot := Vector3(0.05, y, 0.02)
		limb([foot, foot + out * long * 0.6, foot + out * long + Vector3.DOWN * long * 0.2], [0.05, 0.03, 0.008], 4 if near else 3, DEADWOOD.darkened(0.12), false)


## Where the leaves are on each oak: middle and size.
const OAKS: Array[Array] = [
	[[Vector3(0.1, 5.5, 0), Vector3(1.55, 1.25, 1.5)], [Vector3(1.6, 4.5, 0.5), Vector3(1.3, 1.0, 1.25)], [Vector3(-1.5, 4.7, 0.6), Vector3(1.35, 1.05, 1.3)],
		[Vector3(-0.6, 4.3, -1.5), Vector3(1.4, 1.0, 1.25)], [Vector3(0.9, 4.9, -1.2), Vector3(1.2, 1.0, 1.15)], [Vector3(0.3, 4.0, 1.6), Vector3(1.2, 0.9, 1.1)]],
	[[Vector3(-0.3, 6.3, 0.1), Vector3(1.3, 1.25, 1.3)], [Vector3(0.9, 5.3, 0.7), Vector3(1.25, 1.1, 1.2)], [Vector3(-1.2, 5.0, -0.5), Vector3(1.25, 1.1, 1.25)],
		[Vector3(0.6, 4.3, -1.1), Vector3(1.2, 1.0, 1.2)], [Vector3(-0.6, 4.0, 1.2), Vector3(1.15, 0.9, 1.1)]],
	[[Vector3(0.8, 5.1, 0.2), Vector3(1.6, 1.1, 1.5)], [Vector3(-1.1, 5.2, -0.3), Vector3(1.4, 1.1, 1.35)], [Vector3(2.1, 4.1, -0.6), Vector3(1.2, 0.85, 1.15)],
		[Vector3(-2.0, 4.0, 0.7), Vector3(1.25, 0.9, 1.2)], [Vector3(0.1, 4.2, 1.7), Vector3(1.3, 0.9, 1.1)], [Vector3(0.2, 4.3, -1.7), Vector3(1.3, 0.9, 1.15)]],
]


const CROWNS: Array[Vector3] = [Vector3(0.1, 4.6, 0), Vector3(0.0, 4.9, 0.1), Vector3(0.1, 4.5, 0)]


func _oak(variant: int, near: bool) -> void:
	var fork := Vector3(0.05, 2.2 if variant != 1 else 2.7, 0)
	var sides := 9 if near else 5
	if near:
		limb([Vector3(0, -0.6, 0), Vector3(0, 0.05, 0), Vector3(0, 0.5, 0), Vector3(-0.06, 1.4, 0.03), fork], [0.55, 0.44, 0.29, 0.24, 0.23], sides, WorldShapes.BARK, false)
	else:
		limb([Vector3(0, -0.6, 0), Vector3(0, 0.4, 0), fork + Vector3.UP], [0.5, 0.29, 0.18], sides, WorldShapes.BARK, false)
	var crown := Vector3(0, 4.3, 0)
	var masses := OAKS[variant]
	# The heart of the crown, which fills the gaps between the masses.
	var heart: Vector3 = CROWNS[variant]
	if near:
		clump(heart, Vector3(1.6, 1.2, 1.5), 1, LEAF_DEEP.darkened(0.35), LEAF_DEEP.darkened(0.1))
	else:
		clump(heart, Vector3(1.9, 1.35, 1.8), 1, LEAF_DEEP.darkened(0.12), LEAF_DEEP.lerp(WorldShapes.LEAF, 0.6), 0.12)
	for i in masses.size():
		var at: Vector3 = masses[i][0]
		var size: Vector3 = masses[i][1]
		if near or i % 2 == 1:
			var bend := fork.lerp(at, 0.5) + Vector3.UP * 0.12 + Vector3(at.x, 0, at.z) * 0.1
			limb([fork + Vector3.DOWN * 0.15, bend, at], [0.15, 0.10, 0.04], 6 if near else 3, WorldShapes.BARK, false)
		if near:
			# From further off only the body of a planted tree is left, so it is fuller and lighter.
			if _only == Part.BODY:
				clump(at, size * 0.86, 1, LEAF_DEEP.darkened(0.08), WorldShapes.LEAF, 0.2)
			else:
				clump(at, size * 0.74, 1, LEAF_DEEP.darkened(0.3), LEAF_DEEP)
			_leaves(at, size * 1.06, 230 if _only == Part.ALL else 140, 0.4, LEAF_DEEP, WorldShapes.LEAF_LIGHT, crown)
		else:
			clump(at, size * Vector3(1.05, 1.2, 1.05), 1, LEAF_DEEP, WorldShapes.LEAF, 0.2)


func _oak_far() -> void:
	clump(Vector3(0.5, 4.9, 0), Vector3(2.0, 1.6, 2.0), 0, LEAF_DEEP, WorldShapes.LEAF, 0.1)
	clump(Vector3(-1.1, 4.1, 0.4), Vector3(1.7, 1.4, 1.7), 0, LEAF_DEEP, WorldShapes.LEAF, 0.1)
	limb([Vector3(0, -0.5, 0), Vector3(0, 3.6, 0)], [0.36, 0.2], 3, WorldShapes.BARK, false)


# Smaller plants

const CACTI: Array[float] = [4.7, 3.6, 5.2]  # How tall each is.

## A saguaro: pleated, a little waisted, with arms that turn up at the elbow.
func _cactus(variant: int, near: bool) -> void:
	var tall := CACTI[variant]
	_pleated([Vector3(0, -0.4, 0), Vector3(0, 0.3, 0), Vector3(0.02, tall * 0.35, 0), Vector3(0.04, tall * 0.7, 0), Vector3(0.05, tall * 0.92, 0), Vector3(0.05, tall * 0.985, 0), Vector3(0.05, tall, 0)],
		[0.27, 0.29, 0.34, 0.33, 0.25, 0.13, 0.0], 13 if near else 5)
	var arms: Array = [[[0.0, 0.42, 1.5], [2.9, 0.33, 1.2]], [[1.0, 0.45, 0.9]], [[0.3, 0.36, 2.1], [2.4, 0.46, 1.4], [4.3, 0.4, 0.9]]][variant]
	for arm: Array in arms:
		var out := Vector3(cos(arm[0]), 0, sin(arm[0]))
		var from := Vector3(0.02, tall * arm[1], 0)
		var up: float = arm[2]
		var elbow := from + out * 0.82
		_pleated([from + out * 0.15, from + out * 0.5 + Vector3.UP * 0.02, elbow + Vector3.UP * 0.2, elbow + out * 0.06 + Vector3.UP * (0.3 + up * 0.5), elbow + out * 0.06 + Vector3.UP * (up + 0.12), elbow + out * 0.06 + Vector3.UP * (up + 0.27)],
			[0.17, 0.18, 0.2, 0.21, 0.13, 0.0], 9 if near else 4)


## A barrel cactus, as round as it is high, with a ring of flowers on its crown.
func barrel_cactus(reach: float) -> void:
	_pleated([Vector3(0, -0.2, 0), Vector3(0, reach * 0.35, 0), Vector3(0, reach * 0.95, 0), Vector3(0, reach * 1.45, 0), Vector3(0, reach * 1.72, 0), Vector3(0, reach * 1.76, 0)],
		[reach * 0.72, reach * 0.95, reach, reach * 0.8, reach * 0.4, 0.0], 13)


func _pleated(path: Array[Vector3], reach: Array[float], ribs: int) -> void:
	if _only == Part.LEAVES:
		return
	var side := Vector3.ZERO
	var first := spots.size()
	var sides := ribs * 2
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = side.slide(along) if side != Vector3.ZERO else along.cross(Vector3.FORWARD if absf(along.z) < 0.8 else Vector3.RIGHT)
		side = side.normalized()
		var other := side.cross(along)
		for k in sides:
			var turn := TAU * k / sides
			var out := side * cos(turn) + other * sin(turn)
			var proud := k % 2 == 0
			_corner(path[i] + out * reach[i] * (1.0 if proud else 0.84), out + along * (0.5 if i > path.size() - 3 else 0.0), leaf(WorldShapes.CACTUS.lightened(0.12) if proud else CACTUS_DEEP))
	for i in path.size() - 1:
		for k in sides:
			var a := first + i * sides + k
			var b := first + i * sides + (k + 1) % sides
			order.append_array([a, b, a + sides, b, b + sides, a + sides])


func _bush(variant: int, near: bool) -> void:
	var masses: Array = [[[Vector3(0, 0.5, 0), Vector3(0.7, 0.55, 0.65)], [Vector3(0.5, 0.32, 0.25), Vector3(0.5, 0.4, 0.5)], [Vector3(-0.45, 0.36, -0.2), Vector3(0.5, 0.42, 0.5)]],
		[[Vector3(0.1, 0.62, 0), Vector3(0.55, 0.6, 0.55)], [Vector3(-0.35, 0.4, 0.3), Vector3(0.5, 0.45, 0.45)]]][variant]
	for mass: Array in masses:
		if near:
			clump(mass[0], mass[1] * 0.72, 1, LEAF_DEEP.darkened(0.3), LEAF_DEEP.darkened(0.05))
			_leaves(mass[0], mass[1], 120 if _only == Part.ALL else 45, 0.2 if _only == Part.ALL else 0.27, LEAF_DEEP, WorldShapes.LEAF, Vector3(0, 0.2, 0))
		else:
			clump(mass[0], mass[1] * 1.02, 1, LEAF_DEEP, WorldShapes.LEAF, 0.2)


## Sagebrush: grey-green sprigs fanning out of one woody foot.
func _sage(variant: int, near: bool) -> void:
	if not near:
		clump(Vector3(0, 0.3, 0), Vector3(0.52, 0.36, 0.5), 0, SAGE_DEEP, WorldShapes.SAGE, 0.2)
		_leaves(Vector3(0, 0.34, 0), Vector3(0.6, 0.42, 0.56), 12, 0.36, SAGE_DEEP, WorldShapes.SAGE, Vector3.ZERO)
		return
	for k in 7:
		var turn := k * 0.9 + variant
		limb([Vector3(0, -0.1, 0), Vector3(cos(turn) * 0.32, 0.3, sin(turn) * 0.32)], [0.035, 0.012], 3, DEADWOOD.darkened(0.25), false)
	for k in 120:
		var turn := k * 2.39996
		var lean := sqrt((k + 0.5) / 120.0)
		var way := Vector3(cos(turn) * lean, 1.05 - lean * 0.75, sin(turn) * lean).normalized()
		var foot := way * Vector3(0.62, 0.5, 0.58) * _dice.randf_range(0.45, 0.95)
		var big := _dice.randf_range(0.2, 0.34)
		spray(foot, way + Vector3(_dice.randf_range(-0.3, 0.3), 0.25, _dice.randf_range(-0.3, 0.3)), Vector3(-way.x, 0.6, -way.z), big, big * 0.16, SAGE_DEEP, WorldShapes.SAGE.lightened(0.08), way + Vector3.UP * 0.4)


## Blades that rise together and bow over.
func _tuft(variant: int, near: bool) -> void:
	var count := 26 if near else 7
	for k in count:
		var turn := k * 2.39996 + variant
		var out := Vector3(cos(turn), 0, sin(turn))
		var side := Vector3(-out.z, 0, out.x) * (0.016 if near else 0.035)
		var foot := out * 0.24 * sqrt(float(k) / count) + Vector3.DOWN * 0.08
		var tall := _dice.randf_range(0.36, 0.72)
		var bow := _dice.randf_range(0.12, 0.34)
		var half := foot + out * bow * 0.3 + Vector3.UP * tall * 0.62
		var tip := foot + out * bow + Vector3.UP * tall
		var normal := Vector3.UP + out * 0.4
		var a := _corner(foot - side, normal, leaf(LEAF_DEEP))
		var b := _corner(foot + side, normal, leaf(LEAF_DEEP))
		if near:
			var c := _corner(half - side * 0.8, normal, leaf(WorldShapes.LEAF))
			var d := _corner(half + side * 0.8, normal, leaf(WorldShapes.LEAF))
			var e := _corner(tip, normal, leaf(WorldShapes.LEAF_LIGHT))
			order.append_array([a, c, b, b, c, d, c, e, d])
		else:
			order.append_array([a, _corner(tip, normal, leaf(WorldShapes.LEAF_LIGHT)), b])


# Stone

## A boulder split along flat planes, sunk a little into the ground.
func _rock(variant: int, near: bool, dark: Color, light: Color, size: Vector3) -> void:
	stone(Vector3(0, 0.28, 0), size, 2 if near else 1, dark, light, 11 + variant)


## `deep` is how far the planes cut in: 0.68 leaves it round, less makes it blocky.
func stone(at: Vector3, size: Vector3, finer: int, dark: Color, light: Color, cuts: int, deep := 0.68) -> void:
	var planes: Array[Plane] = [Plane(Vector3(0.1, 1.0, -0.06).normalized(), _dice.randf_range(0.62, 0.8))]
	for k in cuts:
		var y := 1.0 - 2.0 * (k + 0.5) / cuts
		var around := k * 2.39996 + _dice.randf_range(-0.5, 0.5)
		var flat := sqrt(1.0 - y * y)
		planes.append(Plane(Vector3(cos(around) * flat, y, sin(around) * flat), _dice.randf_range(deep, deep + 0.26)))
	var round_one := ball(finer)
	var cut := PackedVector3Array()
	for tip: Vector3 in round_one[0]:
		var far := 1.0
		for plane in planes:
			var facing := plane.normal.dot(tip)
			if facing > 0.05:
				far = minf(far, plane.d / facing)
		cut.append(at + tip * far * size)
	var faces: PackedInt32Array = round_one[1]
	for f in range(0, faces.size(), 3):
		var a := cut[faces[f]]
		var b := cut[faces[f + 1]]
		var c := cut[faces[f + 2]]
		if maxf(a.y, maxf(b.y, c.y)) < -0.45:
			continue
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-10:
			continue
		normal = normal.normalized()
		var tint := dark.lerp(light, smoothstep(0.35, 0.95, normal.y) * 0.8)
		for spot in [a, b, c]:
			order.append(_corner(spot, normal, tint))
