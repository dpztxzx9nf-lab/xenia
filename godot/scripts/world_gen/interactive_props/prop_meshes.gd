extends RefCounted
## The shapes of the interactive props: the fuel drum and its burnt husk, the pump island and
## the two kinds of shootable lamp. Each is one merged mesh, made once and shared, in flat
## saturated paint without outlines.
##
## Everything stands on y = 0. Fronts face +z.

const Kit := preload("res://scripts/map_kit.gd")
const Letters := preload("res://scripts/world_gen/poi/poi_letters.gd")

enum Lamp { STREET, FLOOD }

const DRUM_RADIUS := 0.30
const DRUM_HEIGHT := 0.92
const HUSK_HEIGHT := 0.5

const RED := Color("E0281F")
const RED_LIGHT := Color("F04A35")
const RED_DARK := Color("A81912")
const YELLOW := Color("FFC21F")
const INK := Color("22262E")
const CREAM := Color("FFF1D0")
const STEEL := Color("B4C0CC")
const SLATE := Color("3C4A5E")
const TEAL := Color("159A9C")
const CONCRETE := Color("B9B4A6")
const CHAR := Color("2B2726")
const ASH := Color("4A413D")
const RUST := Color("8C4524")
const EMBER := Color("D9561E")
const WARM := Color("FFE3A3")
const GREEN := Color("8DFFB0")

## The lit glass in the lamp's own space, and the way it looks.
const LENS_AT: Array[Vector3] = [Vector3(0, 5.02, 1.42), Vector3(0, 6.42, 0.34)]
const LENS_TILT: Array[float] = [0.0, 0.72]  # Radians up from straight down.
## What a shot has to meet to break it: the middle and size of the whole head.
const HEAD_AT: Array[Vector3] = [Vector3(0, 5.14, 1.42), Vector3(0, 6.5, 0.22)]
const HEAD_SIZE: Array[Vector3] = [Vector3(0.62, 0.42, 1.06), Vector3(1.86, 0.74, 0.62)]
const POLE_HEIGHT: Array[float] = [5.3, 6.5]

static var _meshes: Dictionary[String, Mesh] = {}
static var _paint: StandardMaterial3D


## A clean satin coat over the colours of the mesh.
static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
		_paint.roughness = 0.5
		_paint.metallic_specular = 0.4
	return _paint


## Unshaded colours, for glass and lit signs. The caller owns it.
static func glow() -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coat.vertex_color_use_as_albedo = true
	coat.vertex_color_is_srgb = true
	return coat


static func drum() -> Mesh:
	return _made("drum", _draw_drum)


static func husk() -> Mesh:
	return _made("husk", _draw_husk)


static func pump() -> Mesh:
	return _made("pump", _draw_pump)


static func pump_glow() -> Mesh:
	return _made("pump_glow", _draw_pump_glow)


static func lamp(kind: Lamp) -> Mesh:
	return _made("lamp%d" % kind, [_draw_street, _draw_flood][kind])


static func lens(kind: Lamp) -> Mesh:
	return _made("lens%d" % kind, _draw_lens.bind(kind))


static func broken_lens(kind: Lamp) -> Mesh:
	return _made("broken%d" % kind, _draw_broken.bind(kind))


## A soft round shadow of soot for the ground.
static func scorch() -> Material:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(0.05, 0.04, 0.04, 0.85), Color(0.07, 0.06, 0.05, 0.6), Color(0.1, 0.08, 0.07, 0.0)])
	var spread := GradientTexture2D.new()
	spread.gradient = fade
	spread.width = 64
	spread.height = 64
	spread.fill = GradientTexture2D.FILL_RADIAL
	spread.fill_from = Vector2(0.5, 0.5)
	spread.fill_to = Vector2(1.0, 0.5)
	var coat := StandardMaterial3D.new()
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.albedo_texture = spread
	coat.roughness = 1.0
	coat.metallic_specular = 0.0
	return coat


static func _made(key: String, draw: Callable) -> Mesh:
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		draw.call(kit)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


# Drawing

## A shape turned about y: [radius, height] points from the bottom up on the outside, with a
## colour for each stretch between them. Smooth round, crisp up and down.
static func _turned(kit: Kit, line: Array[Vector2], tints: Array[Color], sides := 28, at := Vector3.ZERO) -> void:
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var lean := Vector2(b.y - a.y, a.x - b.x).normalized()
		var tint := tints[mini(k, tints.size() - 1)]
		for i in sides:
			var d0 := Vector3(cos(TAU * i / sides), 0, -sin(TAU * i / sides))
			var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, -sin(TAU * (i + 1) / sides))
			var spots := [d0 * a.x + Vector3.UP * a.y, d1 * a.x + Vector3.UP * a.y, d1 * b.x + Vector3.UP * b.y, d0 * b.x + Vector3.UP * b.y]
			var ways := [d0, d1, d1, d0]
			for n: int in [0, 2, 1, 0, 3, 2]:
				kit._point(at + spots[n], (ways[n] * lean.x + Vector3.UP * lean.y).normalized(), tint)


## A round bar through several points.
static func _bent(kit: Kit, points: Array[Vector3], radius: float, tint: Color, sides := 8) -> void:
	for i in points.size() - 1:
		kit.tube(points[i], points[i + 1], radius, tint, sides)


## Raised letters centred on a spot, facing +z before `turn`.
static func _words(kit: Kit, text: String, mid: Vector3, tall: float, tint: Color, turn := Basis.IDENTITY) -> void:
	var unit := tall / 7.15
	var step := 6.0
	var x := -(text.length() * step - 2.0) * 0.5
	for letter in text:
		for stroke: String in Letters.STROKES.get(letter, []):
			for run in stroke.split(" ", false):
				for i in range(0, run.length() - 3, 2):
					var a := Vector2(x + int(run[i]), int(run[i + 1]) - 3.0) * unit
					var b := Vector2(x + int(run[i + 2]), int(run[i + 3]) - 3.0) * unit
					var way := b - a
					kit.box(mid + turn * Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0), Vector3(way.length() + unit, unit * 1.15, 0.02), tint, turn * Basis(Vector3.BACK, way.angle()), 0.0)
		x += step


# The drum

static func _draw_drum(kit: Kit) -> void:
	var r := DRUM_RADIUS
	var line: Array[Vector2] = [Vector2(r - 0.02, 0), Vector2(r + 0.014, 0.004), Vector2(r + 0.016, 0.034), Vector2(r - 0.004, 0.05)]
	var tints: Array[Color] = [RED_DARK, RED_DARK, RED_DARK]
	# Pressed ribs below and above, two rolling hoops, and a plain middle for the band.
	for rib: Array in [[0.095, 0.012], [0.155, 0.012], [0.215, 0.012], [0.3, 0.024], [0.62, 0.024], [0.705, 0.012], [0.765, 0.012], [0.825, 0.012]]:
		var y: float = rib[0]
		var out: float = rib[1]
		var half := out * 1.35 + 0.006
		var hoop := out > 0.02
		line.append_array([Vector2(r - 0.004, y - half), Vector2(r + out * 0.75, y - half * 0.45), Vector2(r + out * 0.75, y + half * 0.45), Vector2(r - 0.004, y + half)])
		tints.append_array([RED, RED_DARK if hoop else RED, RED_LIGHT, RED_DARK if hoop else RED_LIGHT])
	line.append_array([Vector2(r - 0.004, 0.868), Vector2(r + 0.016, 0.882), Vector2(r + 0.016, 0.912), Vector2(r + 0.004, DRUM_HEIGHT), Vector2(r - 0.018, DRUM_HEIGHT), Vector2(r - 0.026, 0.886), Vector2(0, 0.886)])
	tints.append_array([RED, RED_DARK, STEEL, STEEL, STEEL, RED_DARK, RED])
	_turned(kit, line, tints)
	# The hazard band, with slanted bars all the way round.
	_turned(kit, [Vector2(r - 0.004, 0.352), Vector2(r + 0.006, 0.356), Vector2(r + 0.006, 0.564), Vector2(r - 0.004, 0.568)] as Array[Vector2], [YELLOW])
	var bars := 12
	var wide := TAU / bars * 0.46
	for i in bars:
		# In small pieces that stand clear of the band, so each follows its curve.
		for part in 9:
			var from := TAU * i / bars + wide * (part % 3) / 3.0
			var to := from + wide / 3.0
			var step := floori(part / 3.0)
			var spots: Array[Vector3] = []
			for corner: Array in [[from, step], [to, step], [to, step + 1], [from, step + 1]]:
				var way: float = corner[0] + 0.34 * corner[1] / 3.0
				spots.append(Vector3(cos(way) * (r + 0.013), lerpf(0.366, 0.554, corner[1] / 3.0), sin(way) * (r + 0.013)))
			var out := (from + to) * 0.5 + 0.34 * (step + 0.5) / 3.0
			kit.quad(spots[0], spots[1], spots[2], spots[3], Vector3(cos(out), 0, sin(out)), INK)
	# A flame placard front and back.
	for face: float in [0.0, PI]:
		var turn := Basis(Vector3.UP, face)
		var on := Basis(Vector3.BACK, PI * 0.25)
		kit.box(turn * Vector3(0, 0.46, r + 0.008), Vector3(0.22, 0.22, 0.02), INK, turn * on, 0.0)
		kit.box(turn * Vector3(0, 0.46, r + 0.012), Vector3(0.19, 0.19, 0.02), CREAM, turn * on, 0.0)
		var flame: Array[Vector2] = [Vector2(0.004, 0.092), Vector2(0.03, 0.05), Vector2(0.036, 0.022), Vector2(0.05, 0.034), Vector2(0.058, -0.012), Vector2(0.04, -0.05), Vector2(0, -0.066),
			Vector2(-0.04, -0.05), Vector2(-0.058, -0.012), Vector2(-0.046, 0.026), Vector2(-0.03, 0.012), Vector2(-0.02, 0.05)]
		for i in flame.size():
			var a := flame[i]
			var b := flame[(i + 1) % flame.size()]
			var hub := Vector2(0, -0.02)
			for skin: Array in [[1.0, 0.0245, RED], [0.48, 0.027, YELLOW]]:
				var spots: Array[Vector3] = []
				for point: Vector2 in [hub, hub + (a - hub) * skin[0], hub + (b - hub) * skin[0]]:
					spots.append(turn * Vector3(point.x, 0.46 + point.y - 0.02 * (1.0 - skin[0]), r + skin[1]))
				kit._tri(spots[0], spots[1], spots[2], turn.z, skin[2])
	# The bungs, and a pressed ring in the lid.
	_turned(kit, [Vector2(0.222, 0.886), Vector2(0.214, 0.897), Vector2(0.198, 0.897), Vector2(0.19, 0.886)] as Array[Vector2], [RED_LIGHT])
	_turned(kit, [Vector2(0.05, 0.886), Vector2(0.046, 0.912), Vector2(0.036, 0.918), Vector2(0, 0.918)] as Array[Vector2], [STEEL], 14, Vector3(0.115, 0, 0.04))
	kit.box(Vector3(0.115, 0.922, 0.04), Vector3(0.056, 0.014, 0.014), SLATE, Basis.IDENTITY, 0.0)
	_turned(kit, [Vector2(0.03, 0.886), Vector2(0.026, 0.906), Vector2(0, 0.906)] as Array[Vector2], [YELLOW], 12, Vector3(-0.12, 0, -0.03))


## Split open, squashed on one side and burnt through, with its lid lying against it.
static func _draw_husk(kit: Kit) -> void:
	var sides := 20
	var rows: Array[float] = [0.0, 0.07, 0.16, 0.25, 0.34, 0.42]
	var rim := func(i: int, row: int, inset: float) -> Vector3:
		i = posmod(i, sides)
		var way := TAU * i / sides
		var up: float = rows[row] / rows[-1]
		# One long dent, and a crease that comes and goes round the wall.
		var dent := 0.1 * pow(maxf(0.0, cos(way - 0.9)), 3.0) * sin(up * PI * 0.8)
		var crease := 0.024 * sin(way * 5.0 + row * 2.3) * up
		var out := DRUM_RADIUS + 0.02 * float(row == 1 or row == 3) + 0.05 * up * up - dent + crease - inset
		var y := rows[row] + (0.07 * sin(way * 3.0 + 0.6) + 0.045 * (1 if i % 2 else -1)) * pow(up, 3.0)
		return Vector3(cos(way) * out + 0.05 * up, y, sin(way) * out)
	for row in rows.size() - 1:
		for i in sides:
			var way := TAU * (i + 0.5) / sides
			var out := Vector3(cos(way), 0, sin(way))
			var tint: Color = [CHAR, RUST, CHAR, ASH, CHAR][row] if (i * 7 + row * 3) % 5 else (RUST if row != 1 else RED_DARK.darkened(0.45))
			kit.quad(rim.call(i, row, 0.0), rim.call(i + 1, row, 0.0), rim.call(i + 1, row + 1, 0.0), rim.call(i, row + 1, 0.0), out, tint)
			kit.quad(rim.call(i, row, 0.02), rim.call(i + 1, row, 0.02), rim.call(i + 1, row + 1, 0.02), rim.call(i, row + 1, 0.02), -out, CHAR.darkened(0.25) if row else EMBER.darkened(0.35))
		if row == rows.size() - 2:
			for i in sides:
				kit.quad(rim.call(i, row + 1, 0.0), rim.call(i + 1, row + 1, 0.0), rim.call(i + 1, row + 1, 0.02), rim.call(i, row + 1, 0.02), Vector3.UP, ASH.lightened(0.15))
	# Torn strips of the wall, bent outwards.
	for i in 6:
		var way := TAU * i / 6.0 + 0.35 * sin(i * 2.0)
		var turn := Basis(Vector3.UP, -way + PI * 0.5)
		var root := Vector3(cos(way) * 0.33 + 0.05, 0.4, sin(way) * 0.33)
		kit.box(root + turn * Vector3(0, 0.045, 0.045), Vector3(0.12, 0.13, 0.016), CHAR if i % 2 else RUST, turn * Basis(Vector3.RIGHT, 0.75 + 0.2 * sin(i * 3.0)), 0.0)
	# What is left inside, still hot.
	for i in 7:
		var way := i * 2.4
		kit.box(Vector3(cos(way) * 0.13, 0.05 + 0.012 * (i % 3), sin(way) * 0.13), Vector3(0.12, 0.09, 0.1), EMBER if i % 3 == 0 else CHAR, Basis(Vector3.UP, way) * Basis(Vector3.RIGHT, 0.4), 0.0)
	# The lid.
	kit.frame = Transform3D(Basis(Vector3.BACK, 1.05), Vector3(-0.42, 0.2, 0.12))
	_turned(kit, [Vector2(0, -0.012), Vector2(0.27, -0.012), Vector2(0.285, 0.0), Vector2(0.27, 0.016), Vector2(0.24, 0.006), Vector2(0, 0.012)] as Array[Vector2], [CHAR, ASH, RUST, CHAR, ASH], 18)
	kit.frame = Transform3D.IDENTITY


# The pump

static func _draw_pump(kit: Kit) -> void:
	# The island: a kerb painted yellow, and a bollard at each end.
	kit.box(Vector3(0, 0.08, 0), Vector3(3.3, 0.16, 1.3), CONCRETE, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.07, 0), Vector3(3.36, 0.09, 1.36), YELLOW, Basis.IDENTITY, 0.02)
	for way: float in [-1.0, 1.0]:
		_turned(kit, [Vector2(0.1, 0.16), Vector2(0.1, 0.34), Vector2(0.1, 0.52), Vector2(0.1, 0.7), Vector2(0.1, 0.86), Vector2(0.07, 0.93), Vector2(0, 0.95)] as Array[Vector2], [YELLOW, INK, YELLOW, INK, YELLOW, YELLOW], 14, Vector3(way * 1.4, 0, 0.42))
		_turned(kit, [Vector2(0.1, 0.16), Vector2(0.1, 0.34), Vector2(0.1, 0.52), Vector2(0.1, 0.7), Vector2(0.1, 0.86), Vector2(0.07, 0.93), Vector2(0, 0.95)] as Array[Vector2], [YELLOW, INK, YELLOW, INK, YELLOW, YELLOW], 14, Vector3(way * 1.4, 0, -0.42))
		# Posts up to the canopy.
		kit.box(Vector3(way * 1.05, 0.24, 0), Vector3(0.3, 0.16, 0.3), SLATE)
		kit.box(Vector3(way * 1.05, 1.6, 0), Vector3(0.16, 2.8, 0.16), CREAM, Basis.IDENTITY, 0.025)
		kit.box(Vector3(way * 1.05, 0.72, 0), Vector3(0.19, 0.5, 0.19), TEAL)
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(way * 1.05, 2.5, 0), Vector3(way * 1.05, 2.96, side * 0.6), 0.035, STEEL, 8)
	# The canopy, and the frame of the sign on it.
	kit.box(Vector3(0, 3.08, 0), Vector3(3.3, 0.24, 1.9), CREAM, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 3.1, 0), Vector3(3.36, 0.12, 1.96), RED, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 3.23, 0), Vector3(3.1, 0.08, 1.7), STEEL)
	kit.box(Vector3(0, 3.8, 0), Vector3(2.04, 0.74, 0.26), RED, Basis.IDENTITY, 0.05)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * 0.7, 3.36, 0), Vector3(0.12, 0.26, 0.12), SLATE)
	# The housing: a dark foot, a painted belly, cream shoulders and a rounded crown.
	kit.box(Vector3(0, 0.23, 0), Vector3(1.0, 0.16, 0.66), INK)
	kit.box(Vector3(0, 0.78, 0), Vector3(0.92, 0.98, 0.58), RED, Basis.IDENTITY, 0.06)
	kit.box(Vector3(0, 1.56, 0), Vector3(1.0, 0.66, 0.64), CREAM, Basis.IDENTITY, 0.07)
	kit.box(Vector3(0, 1.94, 0), Vector3(0.84, 0.16, 0.5), RED, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 1.245, 0), Vector3(0.96, 0.05, 0.62), STEEL)
	for face: float in [0.0, PI]:
		var turn := Basis(Vector3.UP, face)
		# A raised panel with three pressed louvres.
		kit.box(turn * Vector3(0, 0.76, 0.3), Vector3(0.68, 0.7, 0.03), RED_DARK, turn, 0.012)
		for i in 3:
			kit.box(turn * Vector3(0, 0.52 + i * 0.09, 0.322), Vector3(0.5, 0.035, 0.03), RED_LIGHT, turn, 0.0)
		kit.box(turn * Vector3(0, 0.95, 0.322), Vector3(0.34, 0.16, 0.02), CREAM, turn, 0.0)
		kit.box(turn * Vector3(-0.06, 0.95, 0.334), Vector3(0.1, 0.1, 0.02), TEAL, turn * Basis(Vector3.BACK, PI * 0.25), 0.0)
		kit.box(turn * Vector3(0.07, 0.95, 0.334), Vector3(0.08, 0.05, 0.02), TEAL, turn, 0.0)
		# The dark window for the figures, and the dial beside it.
		kit.box(turn * Vector3(-0.15, 1.6, 0.325), Vector3(0.56, 0.44, 0.03), INK, turn, 0.012)
		kit.frame = Transform3D(turn * Basis(Vector3.RIGHT, PI * 0.5), turn * Vector3(0.31, 1.6, 0.31))
		_turned(kit, [Vector2(0.15, 0), Vector2(0.15, 0.03), Vector2(0.128, 0.044), Vector2(0.12, 0.03), Vector2(0, 0.03)] as Array[Vector2], [SLATE, STEEL, STEEL, CREAM], 22)
		kit.frame = Transform3D.IDENTITY
		for i in 7:
			var way := Vector2.from_angle(lerpf(PI * 1.2, -PI * 0.2, i / 6.0))
			kit.box(turn * Vector3(0.31 + way.x * 0.098, 1.6 + way.y * 0.098, 0.342), Vector3(0.03, 0.013, 0.008), INK if i < 5 else RED, turn * Basis(Vector3.BACK, way.angle()), 0.0)
		kit.box(turn * Vector3(0.33, 1.628, 0.346), Vector3(0.09, 0.016, 0.01), RED, turn * Basis(Vector3.BACK, 0.95), 0.0)
	# On each side a holster with its nozzle, and a hose hanging in a long loop.
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * 0.53, 1.3, 0.06), Vector3(0.12, 0.44, 0.3), SLATE, Basis.IDENTITY, 0.03)
		kit.box(Vector3(way * 0.6, 1.4, 0.06), Vector3(0.08, 0.16, 0.13), INK)
		kit.box(Vector3(way * 0.63, 1.5, 0.05), Vector3(0.075, 0.09, 0.3), TEAL if way < 0.0 else YELLOW, Basis(Vector3.RIGHT, -0.25), 0.02)
		kit.box(Vector3(way * 0.63, 1.37, 0.14), Vector3(0.06, 0.2, 0.05), INK, Basis(Vector3.RIGHT, 0.3), 0.0)
		kit.tube(Vector3(way * 0.63, 1.47, -0.08), Vector3(way * 0.63, 1.34, -0.2), 0.022, STEEL, 8)
		var hose: Array[Vector3] = [Vector3(way * 0.63, 1.54, 0.19)]
		for k in 13:
			var part := k / 12.0
			hose.append(Vector3(way * (0.64 + sin(part * PI) * 0.1), 1.5 - sin(part * PI) * 1.12 + part * 0.42, 0.26 - part * 0.46))
		hose.append(Vector3(way * 0.46, 1.94, -0.2))
		_bent(kit, hose, 0.028, INK)
		_turned(kit, [Vector2(0.05, 0), Vector2(0.05, 0.05), Vector2(0, 0.06)] as Array[Vector2], [STEEL], 10, Vector3(way * 0.46, 1.9, -0.2))


## Everything on the pump that shines: the figures, the strip lights and the sign.
static func _draw_pump_glow(kit: Kit) -> void:
	for face: float in [0.0, PI]:
		var turn := Basis(Vector3.UP, face)
		kit.box(turn * Vector3(0, 3.8, 0.13), Vector3(1.86, 0.56, 0.02), WARM, turn, 0.0)
		_words(kit, "FUEL", turn * Vector3(-0.1, 3.8, 0.148), 0.36, RED, turn)
		kit.box(turn * Vector3(0.74, 3.8, 0.148), Vector3(0.17, 0.17, 0.02), TEAL, turn * Basis(Vector3.BACK, PI * 0.25), 0.0)
		for i in 3:
			_words(kit, ["8888", "1290", "360"][i], turn * Vector3(-0.15, 1.73 - i * 0.13, 0.345), 0.085, GREEN if i < 2 else YELLOW, turn)
	for x: float in [-0.6, 0.6]:
		kit.box(Vector3(x, 2.95, 0), Vector3(0.8, 0.04, 0.34), WARM, Basis.IDENTITY, 0.0)


# The lamps

static func _draw_street(kit: Kit) -> void:
	_foot(kit, 0.2)
	_turned(kit, [Vector2(0.15, 0.2), Vector2(0.15, 0.62), Vector2(0.115, 0.74), Vector2(0.1, 0.78), Vector2(0.066, 4.7), Vector2(0.09, 4.72), Vector2(0.09, 4.84), Vector2(0.066, 4.86), Vector2(0.06, 4.95)] as Array[Vector2],
		[TEAL, TEAL, YELLOW, SLATE, YELLOW, YELLOW, YELLOW, SLATE], 16)
	# A swan neck out over the road, with a stay under it.
	var neck: Array[Vector3] = []
	for k in 8:
		var part := k / 7.0
		neck.append(Vector3(0, 4.92 + sin(part * PI * 0.5) * 0.36, (1.0 - cos(part * PI * 0.5)) * 1.0))
	_bent(kit, neck, 0.055, SLATE, 12)
	kit.tube(Vector3(0, 4.45, 0.05), Vector3(0, 5.12, 0.62), 0.022, STEEL, 8)
	# The hood: a deep shell with a bright lip.
	kit.box(Vector3(0, 5.28, 1.02), Vector3(0.2, 0.16, 0.24), YELLOW, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 5.25, 1.42), Vector3(0.44, 0.13, 0.84), SLATE, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 5.15, 1.42), Vector3(0.58, 0.13, 1.0), SLATE, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 5.085, 1.42), Vector3(0.61, 0.035, 1.03), YELLOW, Basis.IDENTITY, 0.0)
	for k in 4:
		kit.box(Vector3(0, 5.325, 1.18 + k * 0.16), Vector3(0.34, 0.035, 0.05), SLATE.lightened(0.16), Basis.IDENTITY, 0.0)


static func _draw_flood(kit: Kit) -> void:
	_foot(kit, 0.24)
	_turned(kit, [Vector2(0.17, 0.2), Vector2(0.17, 0.5), Vector2(0.17, 0.8), Vector2(0.17, 1.1), Vector2(0.12, 1.2), Vector2(0.08, 6.1), Vector2(0.11, 6.12), Vector2(0.11, 6.26), Vector2(0, 6.28)] as Array[Vector2],
		[YELLOW, INK, YELLOW, YELLOW, STEEL, YELLOW, YELLOW, YELLOW], 16)
	# Climbing pegs, a switch box and the bar the lights hang on.
	for k in 9:
		var way := 1.0 if k % 2 else -1.0
		kit.tube(Vector3(0, 1.9 + k * 0.44, 0), Vector3(way * 0.24, 1.9 + k * 0.44, 0), 0.016, SLATE, 6)
	kit.box(Vector3(0, 1.5, -0.17), Vector3(0.26, 0.38, 0.14), SLATE)
	kit.box(Vector3(0, 1.55, -0.245), Vector3(0.14, 0.12, 0.02), YELLOW, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 6.24, 0.02), Vector3(1.9, 0.1, 0.12), SLATE, Basis.IDENTITY, 0.02)
	var tilt := Basis(Vector3.RIGHT, PI * 0.5 - LENS_TILT[Lamp.FLOOD])
	for way: float in [-0.48, 0.48]:
		var mid := LENS_AT[Lamp.FLOOD] + Vector3(way, 0, 0)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(way + side * 0.43, 6.36, 0.1), Vector3(0.04, 0.34, 0.12), STEEL, Basis.IDENTITY, 0.0)
		kit.box(mid + tilt * Vector3(0, 0, -0.13), Vector3(0.8, 0.5, 0.2), SLATE, tilt, 0.05)
		kit.box(mid + tilt * Vector3(0, 0, -0.03), Vector3(0.82, 0.53, 0.06), YELLOW, tilt, 0.015)
		kit.box(mid + tilt * Vector3(0, 0.27, 0.09), Vector3(0.82, 0.03, 0.26), SLATE, tilt * Basis(Vector3.RIGHT, -0.1), 0.0)
		for k in 5:
			kit.box(mid + tilt * Vector3(-0.28 + k * 0.14, 0, -0.26), Vector3(0.035, 0.42, 0.1), SLATE.lightened(0.16), tilt, 0.0)


static func _foot(kit: Kit, wide: float) -> void:
	kit.box(Vector3(0, 0.07, 0), Vector3(wide * 3.0, 0.14, wide * 3.0), CONCRETE, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.17, 0), Vector3(wide * 2.0, 0.06, wide * 2.0), SLATE, Basis.IDENTITY, 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.tube(Vector3(x * wide * 0.78, 0.18, z * wide * 0.78), Vector3(x * wide * 0.78, 0.235, z * wide * 0.78), 0.026, STEEL, 6)


## Each pane of a head: [middle, size, turn], with its face to local +z.
static func _panes(kind: Lamp) -> Array[Array]:
	var turn := Basis(Vector3.RIGHT, PI * 0.5 - LENS_TILT[kind])
	if kind == Lamp.STREET:
		return [[LENS_AT[kind], Vector2(0.48, 0.88), turn]]
	return [[LENS_AT[kind] - Vector3(0.48, 0, 0), Vector2(0.7, 0.42), turn], [LENS_AT[kind] + Vector3(0.48, 0, 0), Vector2(0.7, 0.42), turn]]


static func _draw_lens(kit: Kit, kind: Lamp) -> void:
	for pane in _panes(kind):
		var size: Vector2 = pane[1]
		var turn: Basis = pane[2]
		kit.box(pane[0], Vector3(size.x, size.y, 0.1), WARM, turn, 0.03)
		# A hotter heart, so the glass reads as lit and not as a painted plate.
		kit.box(pane[0] + turn * Vector3(0, 0, 0.032), Vector3(size.x * 0.62, size.y * 0.62, 0.05), Color("FFF8E2"), turn, 0.0)


## An empty dark socket with a few teeth of glass left in the frame.
static func _draw_broken(kit: Kit, kind: Lamp) -> void:
	for pane in _panes(kind):
		var size: Vector2 = pane[1]
		var turn: Basis = pane[2]
		var mid: Vector3 = pane[0]
		kit.box(mid + turn * Vector3(0, 0, -0.02), Vector3(size.x, size.y, 0.03), Color("14161B"), turn, 0.0)
		kit.box(mid + turn * Vector3(0.02, 0.01, 0.0), Vector3(0.07, size.y * 0.5, 0.05), Color("4A4038"), turn * Basis(Vector3.BACK, 0.4), 0.0)
		for i in 10:
			var way := TAU * i / 10.0 + 0.2
			var edge := Vector2(cos(way), sin(way))
			edge = edge / maxf(absf(edge.x), absf(edge.y)) * size * 0.5
			var inward := -edge * (0.3 + 0.24 * absf(sin(i * 2.7)))
			var side := edge.orthogonal().normalized() * 0.06
			var spots: Array[Vector3] = []
			for point: Vector2 in [edge + side, edge - side, edge + inward]:
				spots.append(mid + turn * Vector3(point.x, point.y, 0.035))
			for facing: float in [-1.0, 1.0]:
				kit._tri(spots[0], spots[1], spots[2], turn.z * facing, Color("9FC4CE") if i % 2 else Color("6F97A4"))
