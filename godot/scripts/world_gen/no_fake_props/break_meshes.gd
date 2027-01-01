extends RefCounted
## The shapes and coats of the doors, panes, fences and containers. Every shape is one merged
## mesh, made once for each size and colour and shared. Bold and flat, with worked edges.
##
## The coats sit well under the glow of world_grade.gd: nothing here is bare white or mirror
## bright, so AgX keeps the colours and only a lamp ever blooms.

const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const FENCE_TALL := {&"picket": 1.1, &"plank": 1.45, &"split": 1.2, &"field": 1.3}
const LOCKER := Vector3(0.92, 1.9, 0.5)
const TOOLBOX := Vector3(0.64, 0.34, 0.32)
const DUMPSTER := Vector3(1.9, 1.24, 1.1)
const BRASS := Color("d9a02e")
const DARK := Color("23272e")
const SHELF := Color("4a525d")
const WALNUT := Color("7c4f2f")

static var _meshes: Dictionary[String, Mesh] = {}
static var _wood: ShaderMaterial
static var _metal: ShaderMaterial
static var _glass: StandardMaterial3D


## Painted or bare timber: dry, with no shine to speak of.
static func wood() -> ShaderMaterial:
	if _wood == null:
		_wood = WorldStyle.loose(0.8)
	return _wood


## Enamel over sheet steel: a soft highlight, no mirror.
static func metal() -> ShaderMaterial:
	if _metal == null:
		_metal = WorldStyle.loose(0.46, 0.25)
	return _metal


## How clear a part is lies in the alpha of its colour, so bars and glass are one draw.
static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = Kit.painted()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.roughness = 0.16
		_glass.metallic_specular = 0.5
	return _glass


static func _make(key: String, draw: Callable) -> Mesh:
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		draw.call(kit)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


static func _clear(tint: Color, alpha: float) -> Color:
	return Color(tint.r, tint.g, tint.b, alpha)


# Doors

## A leaf hung at x = 0 that reaches to `side` * wide, standing on y = 0.
static func leaf(wide: float, tall: float, side: float, tint: Color, steel: bool) -> Mesh:
	return _make("leaf%.2f_%.2f_%d_%s_%s" % [wide, tall, int(side), tint.to_html(), steel], _draw_leaf.bind(wide, tall, side, tint, steel))


static func _draw_leaf(kit: Kit, wide: float, tall: float, side: float, tint: Color, steel: bool) -> void:
	var x := side * wide * 0.5
	var edge := tint.darkened(0.2)
	kit.box(Vector3(x, tall * 0.5, 0), Vector3(wide, tall, 0.06), tint, Basis.IDENTITY, 0.02)
	for face: float in [-1.0, 1.0]:
		var z := face * 0.034
		if steel:
			# A small wired light, a kick plate and a push bar.
			kit.box(Vector3(x, tall * 0.72, z), Vector3(wide * 0.36, tall * 0.2, 0.02), edge)
			kit.box(Vector3(x, tall * 0.72, z * 1.25), Vector3(wide * 0.28, tall * 0.16, 0.02), P.PANE)
			kit.box(Vector3(x, 0.17, z), Vector3(wide * 0.92, 0.28, 0.02), P.STEEL)
			kit.box(Vector3(x, tall * 0.45, face * 0.075), Vector3(wide * 0.76, 0.07, 0.05), P.STEEL_DARK)
		else:
			# Two sunk panels under a light in four.
			for low: Array in [[0.09, 0.2], [0.33, 0.14]]:
				kit.box(Vector3(x, tall * (low[0] + low[1] * 0.5), z), Vector3(wide * 0.68, tall * low[1], 0.025), edge)
			kit.box(Vector3(x, tall * 0.73, z), Vector3(wide * 0.72, tall * 0.36, 0.02), edge)
			kit.box(Vector3(x, tall * 0.73, z * 1.2), Vector3(wide * 0.6, tall * 0.31, 0.02), P.PANE)
			kit.box(Vector3(x, tall * 0.73, z * 1.45), Vector3(0.035, tall * 0.31, 0.02), edge)
			kit.box(Vector3(x, tall * 0.73, z * 1.45), Vector3(wide * 0.6, 0.035, 0.02), edge)
		var grip := side * (wide - 0.09)
		if not steel:
			kit.box(Vector3(grip, tall * 0.45, z * 1.2), Vector3(0.07, 0.2, 0.02), BRASS)
			kit.box(Vector3(grip - side * 0.04, tall * 0.46, face * 0.075), Vector3(0.13, 0.035, 0.035), BRASS)
	for part: float in [0.12, 0.5, 0.88]:
		kit.box(Vector3(side * 0.012, tall * part, 0), Vector3(0.03, 0.14, 0.085), P.STEEL_DARK)


## The door of a strongroom, a hand thick: a wheel and a dial outside, and inside the works of its
## bolts with a wheel of their own. It hangs like leaf() with a side of 1.
static func vault_leaf(wide: float, tall: float, tint: Color) -> Mesh:
	return _make("vault%.2f_%.2f_%s" % [wide, tall, tint.to_html()], _draw_vault_leaf.bind(wide, tall, tint))


static func _draw_vault_leaf(kit: Kit, wide: float, tall: float, tint: Color) -> void:
	var x := wide * 0.5
	var y := tall * 0.5
	kit.box(Vector3(x, y, 0), Vector3(wide, tall, 0.26), tint, Basis.IDENTITY, 0.03)
	kit.box(Vector3(x, y, 0.15), Vector3(wide * 0.86, tall * 0.88, 0.05), tint.lightened(0.14), Basis.IDENTITY, 0.02)
	kit.box(Vector3(x, y, -0.15), Vector3(wide * 0.8, tall * 0.84, 0.05), P.STEEL_DARK, Basis.IDENTITY, 0.02)
	for face: float in [-1.0, 1.0]:
		# The wheel, with three spokes that run on past its rim.
		var hub := Vector3(x, tall * 0.44, face * 0.18)
		var out := Vector3(0, 0, face)
		kit.tube(hub, hub + out * 0.14, 0.06, P.STEEL_DARK, 14)
		for k in 16:
			var a := Vector3.RIGHT.rotated(Vector3.BACK, k * TAU / 16.0) * 0.27
			var c := Vector3.RIGHT.rotated(Vector3.BACK, (k + 1) * TAU / 16.0) * 0.27
			kit.tube(hub + out * 0.11 + a, hub + out * 0.11 + c, 0.02, BRASS, 8)
		for k in 3:
			var way := Vector3.UP.rotated(Vector3.BACK, k * PI / 3.0) * 0.35
			kit.tube(hub + out * 0.11 - way, hub + out * 0.11 + way, 0.016, BRASS, 8)
	# The dial over it.
	var dial := Vector3(x, tall * 0.68, 0.17)
	kit.tube(dial, dial + Vector3(0, 0, 0.05), 0.11, P.STEEL_DARK, 24)
	kit.tube(dial + Vector3(0, 0, 0.05), dial + Vector3(0, 0, 0.09), 0.075, P.CREAM, 24)
	kit.tube(dial + Vector3(0, 0, 0.09), dial + Vector3(0, 0, 0.13), 0.035, P.STEEL_DARK, 16)
	# Bolts, four to a side, and the bars that move them.
	for part: float in [0.2, 0.4, 0.6, 0.8]:
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(x + side * wide * 0.24, tall * part, -0.2), Vector3(x + side * wide * 0.46, tall * part, -0.2), 0.035, P.STEEL, 10)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(x + side * wide * 0.25, y, -0.2), Vector3(0.05, tall * 0.68, 0.05), P.STEEL)
	for part: float in [0.16, 0.84]:
		kit.tube(Vector3(0.02, tall * part - 0.16, 0.12), Vector3(0.02, tall * part + 0.16, 0.12), 0.07, P.STEEL_DARK, 14)


## What stays on the hinges when a leaf is broken down.
static func leaf_stub(tall: float, side: float, tint: Color) -> Mesh:
	return _make("stub%.2f_%d_%s" % [tall, int(side), tint.to_html()], func(kit: Kit) -> void:
		for part: Array in [[0.14, 0.2, 0.2], [0.5, 0.13, 0.13], [0.86, 0.22, 0.17]]:
			kit.box(Vector3(side * part[1] * 0.5, tall * part[0], 0), Vector3(part[1], part[2], 0.06), tint, Basis(Vector3.BACK, side * 0.14))
			kit.box(Vector3(side * 0.012, tall * part[0], 0), Vector3(0.03, 0.14, 0.085), P.STEEL_DARK))


## What keeps a door shut: four planks nailed over the way out, or a plate welded to the frame.
## Its middle is at x = 0, the floor at y = 0 and the way out along +z.
static func seal(wide: float, tall: float, steel: bool) -> Mesh:
	return _make("seal%.2f_%.2f_%s" % [wide, tall, steel], _draw_seal.bind(wide, tall, steel))


static func _draw_seal(kit: Kit, wide: float, tall: float, steel: bool) -> void:
	if steel:
		var plate := Vector2(wide + 0.28, tall - 0.28)
		kit.box(Vector3(0, tall * 0.5, 0.08), Vector3(plate.x, plate.y, 0.05), P.STEEL)
		for part: float in [-0.28, 0.28]:
			kit.box(Vector3(0, tall * (0.5 + part), 0.12), Vector3(wide + 0.36, 0.14, 0.05), P.STEEL_DARK)
			for way: float in [-1.0, 1.0]:
				kit.box(Vector3(way * plate.x * 0.44, tall * (0.5 + part), 0.15), Vector3(0.07, 0.07, 0.03), P.CHARCOAL)
		# The weld, in burnt beads down both sides.
		for k in 9:
			for way: float in [-1.0, 1.0]:
				kit.box(Vector3(way * plate.x * 0.5, tall * 0.5 + ((k + 0.5) / 9.0 - 0.5) * plate.y, 0.09), Vector3(0.05, 0.13, 0.06), P.RUST)
		return
	var tints: Array[Color] = [P.TIMBER_LIGHT, P.TIMBER, P.TIMBER_LIGHT, P.TIMBER_DARK.lightened(0.12)]
	var leans: Array[float] = [6.0, -9.0, 8.0, -4.0]
	for k in 4:
		var spot := Vector3(0, tall * (0.18 + 0.22 * k), 0.1 + 0.012 * k)
		var turn := Basis(Vector3.BACK, deg_to_rad(leans[k]))
		kit.box(spot, Vector3(wide + 0.46, 0.2, 0.05), tints[k], turn)
		for way: float in [-1.0, 1.0]:
			for up: float in [-0.05, 0.05]:
				kit.box(spot + turn * Vector3(way * (wide * 0.5 + 0.14), up, 0.03), Vector3(0.035, 0.035, 0.02), P.CHARCOAL, turn)


# Glass

## A pane standing on y = 0 with its bars, in the plane z = 0.
static func pane(size: Vector2, tint: Color, bars: Color, barred: bool) -> Mesh:
	return _make("pane%.2f_%.2f_%s_%s_%s" % [size.x, size.y, tint.to_html(), bars.to_html(), barred], _draw_pane.bind(size, tint, bars, barred))


static func _draw_pane(kit: Kit, size: Vector2, tint: Color, bars: Color, barred: bool) -> void:
	var half := size.x * 0.5
	kit.quad(Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, size.y, 0), Vector3(-half, size.y, 0), Vector3.BACK, _clear(tint, 0.3))
	# One bold slanted glint, as every window here has.
	var lean := minf(size.x, size.y) * 0.3
	var x := -half + size.x * 0.2
	for wide: Array in [[0.0, 0.13], [0.18, 0.05]]:
		var from: float = x + size.x * wide[0]
		var to: float = from + size.x * wide[1]
		kit.quad(Vector3(from, 0, 0.006), Vector3(to, 0, 0.006), Vector3(to + lean, size.y, 0.006), Vector3(from + lean, size.y, 0.006), Vector3.BACK, _clear(P.PANE_LIGHT.lightened(0.25), 0.34))
	if not barred:
		return
	var count := maxi(roundi(size.x / 1.3), 1)
	for k in range(1, count):
		kit.box(Vector3(-half + size.x * k / count, size.y * 0.5, 0), Vector3(0.07, size.y, 0.08), _clear(bars, 1.0))
	if size.y > 1.1:
		kit.box(Vector3(0, size.y * 0.62, 0), Vector3(size.x, 0.07, 0.08), _clear(bars, 1.0))


## The teeth left in the frame.
static func broken_pane(size: Vector2, tint: Color) -> Mesh:
	return _make("teeth%.2f_%.2f_%s" % [size.x, size.y, tint.to_html()], func(kit: Kit) -> void:
		var half := size.x * 0.5
		_teeth(kit, [Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, size.y, 0), Vector3(-half, size.y, 0)], tint))


## A flat pane between any four corners, foot first, and the same one broken.
static func leaning_pane(key: String, corners: Array[Vector3], tint: Color, broken: bool) -> Mesh:
	return _make("lean%s_%s" % [key, broken], func(kit: Kit) -> void:
		if broken:
			_teeth(kit, corners, tint)
		else:
			kit.quad(corners[0], corners[1], corners[2], corners[3], corners[0], _clear(tint, 0.34)))


static func _teeth(kit: Kit, corners: Array[Vector3], tint: Color) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 17
	var middle := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
	var out := (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized()
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var count := maxi(roundi(a.distance_to(b) / 0.17), 3)
		for k in count:
			if dice.randf() < 0.22:
				continue
			var from := a.lerp(b, float(k) / count)
			var to := a.lerp(b, float(k + 1) / count)
			var root := from.lerp(to, dice.randf_range(0.2, 0.8))
			var tip := root + (middle - root).normalized() * dice.randf_range(0.07, 0.24)
			kit._tri(from, to, tip, out, _clear(tint.lightened(0.15), 0.62))


# Fences

## A length of fence from x = -half to half, on y = 0. The far post is only for the last one.
static func fence(style: StringName, long: float, tint: Color, last: bool) -> Mesh:
	return _make("fence%s_%.2f_%s_%s" % [style, long, tint.to_html(), last], _draw_fence.bind(style, long, tint, last))


static func _draw_fence(kit: Kit, style: StringName, long: float, tint: Color, last: bool) -> void:
	var half := long * 0.5
	if style in [&"split", &"field"]:
		_draw_rails(kit, style, long, tint, last)
		return
	var tall: float = FENCE_TALL[style]
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var posts: Array[float] = [-half]
	if last:
		posts.append(half)
	for x in posts:
		kit.box(Vector3(x, tall * 0.5 - 0.12, 0), Vector3(0.13, tall + 0.3, 0.13), tint.darkened(0.18), Basis.IDENTITY, 0.02)
		# A cap that sheds the rain.
		kit.box(Vector3(x, tall + 0.045, 0), Vector3(0.18, 0.035, 0.18), tint.darkened(0.08), Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x, tall + 0.062, 0), Vector3(x, tall + 0.12, 0), 0.105, tint.darkened(0.08), 4, 0.0, false)
	for part: float in [0.27, 0.76]:
		kit.box(Vector3(0, tall * part, -0.055), Vector3(long, 0.1, 0.05), tint.darkened(0.12))
	var step := 0.24 if style == &"picket" else 0.2
	var wide := 0.13 if style == &"picket" else 0.185
	var count := floori((long - 0.12) / step)
	for k in count:
		var x := (k - (count - 1) * 0.5) * step
		if style == &"picket":
			kit.box(Vector3(x, tall * 0.48 + 0.04, 0), Vector3(wide, tall * 0.88, 0.035), tint)
			# Two slopes make the point.
			var y := tall * 0.92 + 0.04
			kit._tri(Vector3(x - wide * 0.5, y, 0.0175), Vector3(x + wide * 0.5, y, 0.0175), Vector3(x, y + 0.09, 0.0175), Vector3.BACK, tint)
			kit._tri(Vector3(x - wide * 0.5, y, -0.0175), Vector3(x + wide * 0.5, y, -0.0175), Vector3(x, y + 0.09, -0.0175), Vector3.FORWARD, tint)
			for way: float in [-1.0, 1.0]:
				kit.quad(Vector3(x + way * wide * 0.5, y, 0.0175), Vector3(x + way * wide * 0.5, y, -0.0175), Vector3(x, y + 0.09, -0.0175), Vector3(x, y + 0.09, 0.0175), Vector3(way, 1, 0), tint)
		else:
			var high := tall - dice.randf_range(0.0, 0.14)
			kit.box(Vector3(x, high * 0.5 + 0.03, 0), Vector3(wide, high - 0.06, 0.04), tint.darkened(dice.randf_range(0.0, 0.2)), Basis(Vector3.BACK, dice.randf_range(-0.025, 0.025)))


## The open kinds of the countryside, two rails between posts, as in world_prop_shapes.gd.
static func _draw_rails(kit: Kit, style: StringName, long: float, tint: Color, last: bool) -> void:
	var half := long * 0.5
	var split := style == &"split"
	var wide := 0.2 if split else 0.14
	var posts: Array[float] = [-half + (0.15 if split else 0.0)]
	if split or last:
		posts.append(half - (0.15 if split else 0.0))
	if split:
		# Round posts with a worn top, and rails split from a log: thick in the middle, thin where
		# they go into the post.
		for x in posts:
			kit.tube(Vector3(x, -0.6, 0), Vector3(x, 1.14, 0), 0.115, P.TIMBER_DARK, 9, 0.1)
			kit.tube(Vector3(x, 1.14, 0), Vector3(x, 1.2, 0), 0.1, P.TIMBER_DARK.lightened(0.12), 9, 0.06)
		for y: float in [0.48, 0.93]:
			for way: float in [-1.0, 1.0]:
				kit.tube(Vector3(0, y, 0), Vector3(way * half, y + 0.012 * way, 0), 0.088, tint, 7, 0.06)
		return
	for x in posts:
		kit.box(Vector3(x, 0.45, 0), Vector3(wide, 1.7, wide), P.TIMBER, Basis.IDENTITY, 0.02)
	for y: float in [0.5, 1.05]:
		kit.box(Vector3(0, y, 0), Vector3(long, 0.13, 0.06), tint)


## The posts snapped off, and a few planks still standing knee-high.
static func fence_stub(style: StringName, long: float, tint: Color, last: bool) -> Mesh:
	return _make("fstub%s_%.2f_%s_%s" % [style, long, tint.to_html(), last], func(kit: Kit) -> void:
		var half := long * 0.5
		var spots: Array[Array] = [[-half, 0.42, 0.13], [-half * 0.55, 0.24, 0.12], [half * 0.2, 0.3, 0.13], [half * 0.6, 0.18, 0.12]]
		if last:
			spots.append([half, 0.36, 0.13])
		for spot: Array in spots:
			var deep := 0.13 if absf(spot[0]) == half else 0.04
			kit.box(Vector3(spot[0], spot[1] * 0.5 - 0.1, 0), Vector3(spot[2], spot[1] + 0.2, deep), tint.darkened(0.14))
			# A pale split end.
			kit.box(Vector3(spot[0] - 0.025, spot[1] + 0.04, 0), Vector3(0.045, 0.12, deep * 0.7), P.TIMBER_LIGHT.lightened(0.12), Basis(Vector3.BACK, 0.2)))


# Containers: the fixed part, then the part that swings, drawn round its own hinge

static func locker_body() -> Mesh:
	return _make("locker", func(kit: Kit) -> void:
		var s := LOCKER
		var tint := Color("5d7f92")
		var dark := tint.darkened(0.28)
		kit.box(Vector3(0, s.y * 0.5, -s.z * 0.5 + 0.015), Vector3(s.x, s.y, 0.03), dark)
		for x: float in [-s.x * 0.5 + 0.015, 0.0, s.x * 0.5 - 0.015]:
			kit.box(Vector3(x, s.y * 0.5, 0), Vector3(0.03, s.y, s.z), tint)
		for y: float in [0.04, s.y - 0.02]:
			kit.box(Vector3(0, y, 0), Vector3(s.x, 0.05 if y > 1.0 else 0.08, s.z), tint)
		# The open half has a shelf, a rail and something left on it.
		kit.box(Vector3(-s.x * 0.25, 1.46, -0.02), Vector3(s.x * 0.47, 0.03, s.z - 0.08), SHELF)
		kit.box(Vector3(-s.x * 0.25, 1.3, 0), Vector3(s.x * 0.47, 0.025, 0.025), P.STEEL)
		for x: float in [-0.27, -0.17]:
			kit.tube(Vector3(x, 1.3, 0), Vector3(x, 1.22, 0), 0.008, P.STEEL, 6)
		# A pair of boots at the bottom, and a flask and a tin on the shelf.
		for x: float in [-0.3, -0.18]:
			kit.box(Vector3(x, 0.11, 0.0), Vector3(0.09, 0.07, 0.26), P.RUST.darkened(0.2), Basis.IDENTITY, 0.03)
			kit.tube(Vector3(x, 0.12, -0.07), Vector3(x, 0.32, -0.08), 0.05, P.RUST, 10, 0.055)
		kit.tube(Vector3(-0.32, 1.475, -0.04), Vector3(-0.32, 1.66, -0.04), 0.042, P.GREEN, 12)
		kit.tube(Vector3(-0.32, 1.66, -0.04), Vector3(-0.32, 1.7, -0.04), 0.03, P.STEEL, 10)
		kit.tube(Vector3(-0.16, 1.475, -0.06), Vector3(-0.16, 1.57, -0.06), 0.06, P.MUSTARD, 12)
		# A hem round the top, and feet to stand it off the wet.
		kit.box(Vector3(0, s.y + 0.012, 0), Vector3(s.x + 0.03, 0.03, s.z + 0.03), dark)
		# The other door has rusted shut.
		_locker_door(kit, Vector3(0.015, 0.08, s.z * 0.5 - 0.02), 1.0, tint)
		kit.box(Vector3(s.x * 0.25, 0.62, s.z * 0.5 + 0.005), Vector3(0.3, 0.2, 0.012), P.RUST.darkened(0.1)))


static func locker_door() -> Mesh:
	return _make("locker_door", func(kit: Kit) -> void: _locker_door(kit, Vector3.ZERO, 1.0, Color("5d7f92")))


## Hinged at `at`, reaching along +x.
static func _locker_door(kit: Kit, at: Vector3, side: float, tint: Color) -> void:
	var wide := LOCKER.x * 0.5 - 0.035
	var tall := LOCKER.y - 0.13
	var x := side * wide * 0.5
	kit.box(at + Vector3(x, tall * 0.5, 0), Vector3(wide, tall, 0.028), tint.lightened(0.06))
	for k in 4:
		kit.box(at + Vector3(x, tall * 0.86 - k * 0.055, 0.017), Vector3(wide * 0.6, 0.022, 0.014), DARK)
		kit.box(at + Vector3(x, tall * 0.2 - k * 0.055, 0.017), Vector3(wide * 0.6, 0.022, 0.014), DARK)
	# A turned edge all round, three hinges, and a latch in its own dish.
	for y: float in [0.012, tall - 0.012]:
		kit.box(at + Vector3(x, y, 0.018), Vector3(wide, 0.024, 0.012), tint)
	for part: float in [0.012, wide - 0.012]:
		kit.box(at + Vector3(side * part, tall * 0.5, 0.018), Vector3(0.024, tall, 0.012), tint)
	for part: float in [0.12, 0.5, 0.88]:
		kit.tube(at + Vector3(0, tall * part - 0.05, 0.016), at + Vector3(0, tall * part + 0.05, 0.016), 0.012, P.STEEL, 8)
	kit.box(at + Vector3(side * (wide - 0.075), tall * 0.5, 0.017), Vector3(0.075, 0.24, 0.012), tint.darkened(0.28))
	kit.box(at + Vector3(side * (wide - 0.075), tall * 0.5, 0.032), Vector3(0.028, 0.17, 0.026), P.STEEL)
	kit.box(at + Vector3(x, tall * 0.68, 0.017), Vector3(0.15, 0.07, 0.014), P.CREAM)


## The same size and hinge as the locker, but made for a bedroom.
static func wardrobe_body() -> Mesh:
	return _make("wardrobe", func(kit: Kit) -> void:
		var s := LOCKER
		var dark := WALNUT.darkened(0.25)
		kit.box(Vector3(0, s.y * 0.5, -s.z * 0.5 + 0.015), Vector3(s.x - 0.02, s.y - 0.1, 0.03), dark)
		for x: float in [-s.x * 0.5 + 0.015, 0.0, s.x * 0.5 - 0.015]:
			kit.box(Vector3(x, s.y * 0.5 + 0.03, -0.012), Vector3(0.03, s.y - 0.06, s.z - 0.024), WALNUT)
		for y: float in [0.1, s.y - 0.03]:
			kit.box(Vector3(0, y, -0.012), Vector3(s.x - 0.02, 0.04, s.z - 0.03), WALNUT)
		# A turned top, a skirt and four feet.
		kit.box(Vector3(0, s.y + 0.005, 0), Vector3(s.x + 0.07, 0.035, s.z + 0.04), WALNUT.lightened(0.1))
		kit.box(Vector3(0, s.y - 0.025, 0), Vector3(s.x + 0.03, 0.03, s.z + 0.01), dark)
		kit.box(Vector3(0, 0.075, s.z * 0.5 - 0.03), Vector3(s.x - 0.08, 0.05, 0.02), dark)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				kit.tube(Vector3(x * (s.x * 0.5 - 0.05), 0, z * (s.z * 0.5 - 0.06)), Vector3(x * (s.x * 0.5 - 0.05), 0.1, z * (s.z * 0.5 - 0.06)), 0.022, dark, 10, 0.034)
		# The open half: a shelf with a spare blanket, a rail, hangers and one coat.
		var mid := -s.x * 0.25
		kit.box(Vector3(mid, 1.56, -0.02), Vector3(s.x * 0.47, 0.025, s.z - 0.08), WALNUT.lightened(0.05))
		for k in 3:
			kit.box(Vector3(mid, 1.6 + k * 0.055, -0.03), Vector3(0.34, 0.05, 0.32), P.CREAM if k % 2 else P.RED, Basis.IDENTITY, 0.02)
		kit.tube(Vector3(-s.x * 0.5 + 0.02, 1.47, 0), Vector3(0, 1.47, 0), 0.012, P.STEEL, 8)
		for x: float in [-0.36, -0.28, -0.14]:
			kit.tube(Vector3(x, 1.47, 0), Vector3(x, 1.42, 0), 0.006, P.STEEL, 6)
			for way: float in [-1.0, 1.0]:
				kit.tube(Vector3(x, 1.42, 0), Vector3(x, 1.35, way * 0.17), 0.009, WALNUT.lightened(0.2), 6)
		kit.box(Vector3(-0.14, 0.98, 0), Vector3(0.09, 0.72, 0.32), P.NAVY, Basis.IDENTITY, 0.035)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(-0.14, 1.04, way * 0.18), Vector3(0.08, 0.56, 0.08), P.NAVY.darkened(0.12), Basis(Vector3.RIGHT, way * -0.06), 0.03)
		for x: float in [-0.35, -0.26]:
			kit.box(Vector3(x, 0.155, 0.02), Vector3(0.075, 0.06, 0.25), P.CHARCOAL, Basis.IDENTITY, 0.025)
		# The other door is swollen shut.
		_wardrobe_door(kit, Vector3(s.x * 0.5 - 0.015, 0.08, s.z * 0.5 - 0.02), -1.0))


static func wardrobe_door() -> Mesh:
	return _make("wardrobe_door", func(kit: Kit) -> void: _wardrobe_door(kit, Vector3.ZERO, 1.0))


## Hinged at `at`, reaching along +x or -x: a frame with two sunk panels and a brass knob.
static func _wardrobe_door(kit: Kit, at: Vector3, side: float) -> void:
	var wide := LOCKER.x * 0.5 - 0.02
	var tall := LOCKER.y - 0.13
	kit.box(at + Vector3(side * wide * 0.5, 0.03 + tall * 0.5, 0), Vector3(wide, tall - 0.04, 0.026), WALNUT.lightened(0.04))
	for part: Array in [[0.33, 0.5], [0.8, 0.28]]:
		kit.box(at + Vector3(side * wide * 0.5, tall * float(part[0]), 0.013), Vector3(wide - 0.12, tall * float(part[1]), 0.012), WALNUT.darkened(0.2))
		kit.box(at + Vector3(side * wide * 0.5, tall * float(part[0]), 0.018), Vector3(wide - 0.17, tall * float(part[1]) - 0.05, 0.012), WALNUT.lightened(0.12), Basis.IDENTITY, 0.005)
	kit.tube(at + Vector3(side * (wide - 0.035), tall * 0.55, 0.012), at + Vector3(side * (wide - 0.035), tall * 0.55, 0.04), 0.009, P.MUSTARD, 8)
	kit.pillow(at + Vector3(side * (wide - 0.035), tall * 0.55, 0.05), Vector3.ONE * 0.042, P.MUSTARD)


static func toolbox_body(tint: Color) -> Mesh:
	return _make("toolbox%s" % tint.to_html(), func(kit: Kit) -> void:
		var s := TOOLBOX
		var tall := s.y * 0.62
		kit.box(Vector3(0, 0.015, 0), Vector3(s.x, 0.03, s.z), tint.darkened(0.3))
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(way * (s.x * 0.5 - 0.012), tall * 0.5, 0), Vector3(0.024, tall, s.z), tint)
			kit.box(Vector3(0, tall * 0.5, way * (s.z * 0.5 - 0.012)), Vector3(s.x, tall, 0.024), tint)
			kit.box(Vector3(way * s.x * 0.3, tall - 0.03, s.z * 0.5 + 0.012), Vector3(0.06, 0.09, 0.024), P.STEEL)
		kit.box(Vector3(0, tall * 0.4, 0), Vector3(s.x - 0.05, 0.02, s.z - 0.05), DARK)
		# A tray of tools.
		var lie := tall * 0.58
		# A wrench, a screwdriver and a hammer.
		var turn := Basis(Vector3.UP, 0.2)
		var at := Vector3(-0.08, lie, -0.06)
		kit.box(at, Vector3(0.26, 0.016, 0.026), P.STEEL, turn)
		for way: float in [-1.0, 1.0]:
			for jaw: float in [-1.0, 1.0]:
				kit.box(at + turn * Vector3(way * 0.145, 0, jaw * 0.018), Vector3(0.05, 0.018, 0.018), P.STEEL, turn * Basis(Vector3.UP, -way * jaw * 0.35))
		var along := Basis(Vector3.UP, -0.35) * Vector3.RIGHT
		at = Vector3(0.12, lie + 0.01, 0.05)
		kit.tube(at, at + along * 0.12, 0.02, P.MUSTARD, 8, 0.016)
		kit.tube(at - along * 0.14, at, 0.007, P.STEEL, 6)
		along = Basis(Vector3.UP, 0.5) * Vector3.RIGHT
		at = Vector3(-0.17, lie, 0.07)
		kit.tube(at - along * 0.1, at + along * 0.12, 0.013, P.TIMBER_LIGHT, 8)
		var cross := along.cross(Vector3.UP)
		kit.tube(at + along * 0.12 - cross * 0.045, at + along * 0.12 + cross * 0.045, 0.02, P.STEEL_DARK, 8)
		# The rolled lip the lid shuts on.
		for way: float in [-1.0, 1.0]:
			kit.tube(Vector3(-s.x * 0.5, tall - 0.004, way * (s.z * 0.5 - 0.006)), Vector3(s.x * 0.5, tall - 0.004, way * (s.z * 0.5 - 0.006)), 0.01, tint.darkened(0.2), 6))


## Hinged along its back edge, reaching out along +z.
static func toolbox_lid(tint: Color) -> Mesh:
	return _make("toolbox_lid%s" % tint.to_html(), func(kit: Kit) -> void:
		var s := TOOLBOX
		kit.box(Vector3(0, s.y * 0.14, s.z * 0.5), Vector3(s.x + 0.012, s.y * 0.28, s.z + 0.012), tint.lightened(0.05), Basis.IDENTITY, 0.03)
		# A raised ridge along the top, and a round grip.
		kit.box(Vector3(0, s.y * 0.28 + 0.008, s.z * 0.5), Vector3(s.x * 0.8, 0.03, s.z * 0.5), tint.darkened(0.1))
		kit.tube(Vector3(-0.125, s.y * 0.28 + 0.055, s.z * 0.5), Vector3(0.125, s.y * 0.28 + 0.055, s.z * 0.5), 0.016, DARK, 10)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(way * s.x * 0.3, s.y * 0.1, s.z + 0.014), Vector3(0.05, 0.08, 0.02), P.STEEL)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(way * 0.11, s.y * 0.28 + 0.02, s.z * 0.5), Vector3(0.028, 0.05, 0.04), DARK))


static func dumpster_body() -> Mesh:
	return _make("dumpster", func(kit: Kit) -> void:
		var s := DUMPSTER
		var tint := P.GREEN
		var dark := tint.darkened(0.25)
		var tall := s.y - 0.16
		kit.box(Vector3(0, 0.19, 0), Vector3(s.x - 0.06, 0.06, s.z - 0.06), dark)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(way * (s.x * 0.5 - 0.03), 0.16 + tall * 0.5, 0), Vector3(0.06, tall, s.z), tint)
			kit.box(Vector3(0, 0.16 + tall * 0.5, way * (s.z * 0.5 - 0.03)), Vector3(s.x, tall, 0.06), tint)
			# Sleeves for the truck's forks, and small wheels.
			kit.box(Vector3(way * (s.x * 0.5 + 0.05), 0.82, 0), Vector3(0.12, 0.16, s.z * 0.7), dark)
			for z: float in [-0.38, 0.38]:
				kit.tube(Vector3(way * 0.74 - 0.03, 0.08, z), Vector3(way * 0.74 + 0.03, 0.08, z), 0.08, DARK, 12)
				kit.tube(Vector3(way * 0.74 - 0.036, 0.08, z), Vector3(way * 0.74 + 0.036, 0.08, z), 0.035, P.STEEL, 8)
				for leg: float in [-0.045, 0.045]:
					kit.box(Vector3(way * 0.74 + leg, 0.12, z), Vector3(0.012, 0.11, 0.06), P.STEEL_DARK)
			for x: float in [-0.48, 0.48]:
				kit.box(Vector3(x, 0.16 + tall * 0.5, way * (s.z * 0.5 + 0.015)), Vector3(0.09, tall, 0.05), dark)
		kit.box(Vector3(0, 0.74, s.z * 0.5 + 0.022), Vector3(0.62, 0.3, 0.03), P.CREAM)
		kit.box(Vector3(0, 0.74, s.z * 0.5 + 0.034), Vector3(0.48, 0.07, 0.03), P.RED)
		for way: float in [-1.0, 1.0]:
			# A rolled rim, and a rail along the foot.
			kit.tube(Vector3(-s.x * 0.5, s.y - 0.03, way * (s.z * 0.5 + 0.012)), Vector3(s.x * 0.5, s.y - 0.03, way * (s.z * 0.5 + 0.012)), 0.036, dark, 10)
			kit.tube(Vector3(way * (s.x * 0.5 + 0.012), s.y - 0.03, -s.z * 0.5), Vector3(way * (s.x * 0.5 + 0.012), s.y - 0.03, s.z * 0.5), 0.036, dark, 10)
			kit.box(Vector3(0, 0.2, way * (s.z * 0.5 + 0.015)), Vector3(s.x, 0.08, 0.05), dark)
		# Bags, to be seen once it is open.
		for bag: Array in [[-0.5, 0.0, 0.52], [0.12, -0.12, 0.6], [0.6, 0.1, 0.46]]:
			kit.pillow(Vector3(bag[0], 0.5, bag[1]), Vector3(bag[2] * 1.1, 0.56, 0.66), DARK, Basis(Vector3.UP, bag[0]))
			kit.tube(Vector3(bag[0], 0.76, bag[1]), Vector3(bag[0], 0.86, bag[1]), 0.035, DARK, 8, 0.075))


## Two flaps on one hinge along the back, reaching out along +z.
static func dumpster_lid() -> Mesh:
	return _make("dumpster_lid", func(kit: Kit) -> void:
		var s := DUMPSTER
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(way * s.x * 0.25, 0.03, s.z * 0.5 + 0.02), Vector3(s.x * 0.5 - 0.01, 0.05, s.z + 0.08), P.CHARCOAL.lightened(0.08), Basis.IDENTITY, 0.02)
			for k in 3:
				kit.box(Vector3(way * s.x * 0.25, 0.062, s.z * (0.25 + 0.25 * k)), Vector3(s.x * 0.4, 0.02, 0.06), P.CHARCOAL)
			kit.box(Vector3(way * s.x * 0.25, 0.05, s.z + 0.07), Vector3(0.24, 0.05, 0.05), P.STEEL_DARK))
