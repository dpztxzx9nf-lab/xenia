extends "res://scripts/range_site.gd"
## What stands behind the character in the lobby: a hilltop terrace at sunset, with the landmarks of
## Xenia's maps along the skyline. world_look.gd keeps the sky, the light and the ground's body.

const STONE := Color("D9B48E")
const STONE_B := Color("CBA37E")
const EDGE := Color("8A5148")
const DUSK := Color("7E1D3F")
const NEAR_HILL := Color("B02E3C")
const MID_HILL := Color("C93F40")
const FAR_HILL := Color("E05A41")
const SAIL := Color("F7B317")
const CREAM_L := Color("FFE6C2")
const NIGHT := Color("4E1734")

var _sails: Node3D
var _balloons: Array[Node3D] = []
var _age := 0.0


func _ready() -> void:
	_kit = Kit.new()
	_kit.ground_shade = false
	_terrace()
	_hills()
	_skyline()
	var made := _kit.commit(self, Kit.painted(), ["floor", "far", "glow", "fine"])
	made["glow"].material_override = Kit.glowing()
	_moving()


func _ring(inner: float, outer: float, y: float, tones: Array, sides := 64) -> void:
	for k in sides:
		var p := Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides))
		var q := Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides))
		var up := Vector3.UP * y
		_kit.quad(p * inner + up, q * inner + up, q * outer + up, p * outer + up, Vector3.UP, tones[k % tones.size()])


func _terrace() -> void:
	_kit.batch = "floor"
	_kit.frame = Transform3D(Basis.IDENTITY, Vector3(1.4, 0, 0))
	# The compass the character stands on.
	_kit.batch = "glow"
	_ring(0.01, 9.2, -0.012, [NIGHT.lerp(DUSK, 0.6)])
	_kit.batch = "floor"
	for r in 6:
		_ring(1.75 + r * 1.22, 2.93 + r * 1.22, 0.0, [STONE, STONE, STONE_B, STONE, STONE_B, STONE_B] if r % 2 else [STONE_B, STONE_B, STONE, STONE_B, STONE, STONE], 48 + r * 12)
	_ring(1.38, 1.70, 0.001, [SAIL, SAIL, SAIL, EDGE], 64)
	_kit.batch = "fine"
	for k in 8:
		var a := TAU * k / 8.0 + PI * 0.125
		var way := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a)) * 0.17
		var far := 1.28 if k % 2 else 0.85
		# The short points lie just under the long ones, so they never flicker.
		var h := 0.010 if k % 2 else 0.005
		_kit._tri(way * 0.40 - side + Vector3.UP * h, way * 0.40 + side + Vector3.UP * h, way * far + Vector3.UP * h, Vector3.UP, Color("C2503A") if k % 2 else SAIL)
	_kit.batch = "floor"
	_ring(0.26, 0.40, 0.014, [SAIL], 32)
	# A low wall with posts and lanterns round the back.
	_kit.batch = "main"
	for k in 26:
		var a := PI + PI * (k - 1) / 24.0
		var b := PI + PI * k / 24.0
		var p := Vector3(cos(a), 0, sin(a)) * 8.6
		var q := Vector3(cos(b), 0, sin(b)) * 8.6
		var mid := (p + q) * 0.5
		var turn := Basis(Vector3.UP, -(a + b) * 0.5 + PI * 0.5)
		_kit.box(mid + Vector3.UP * 0.24, Vector3(p.distance_to(q) + 0.04, 0.48, 0.34), STONE_B, turn, 0.03)
		_kit.box(mid + Vector3.UP * 0.53, Vector3(p.distance_to(q) + 0.06, 0.10, 0.46), STONE, turn, 0.02)
		if k % 4 == 1:
			_kit.box(p + Vector3.UP * 0.42, Vector3(0.46, 0.84, 0.46), EDGE, turn, 0.04)
			_kit.box(p + Vector3.UP * 0.88, Vector3(0.56, 0.10, 0.56), STONE, turn, 0.02)
			_kit.tube(p + Vector3.UP * 0.93, p + Vector3.UP * 1.02, 0.13, NIGHT, 8)
			_kit.tube(p + Vector3.UP * 1.30, p + Vector3.UP * 1.42, 0.19, NIGHT, 8, 0.04)
			_kit.batch = "glow"
			_kit.tube(p + Vector3.UP * 1.02, p + Vector3.UP * 1.30, 0.13, Color("FFD98A"), 8, 0.16)
			_kit.batch = "main"
	# Flag poles to the right, and a brass telescope aimed at the skyline.
	for k in 3:
		var at := Vector3(6.5 + k * 0.7, 0, -4.2 + k * 1.5)
		_kit.tube(at, at + Vector3.UP * (4.6 - k * 0.3), 0.045, NIGHT, 7)
		_ball(at + Vector3.UP * (4.66 - k * 0.3), 0.09, SAIL, 1.0, 8)
	var stand := Vector3(3.5, 0, -4.6)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		_kit.tube(stand + Vector3(cos(a) * 0.42, 0, sin(a) * 0.42), stand + Vector3.UP * 1.12, 0.03, NIGHT, 6)
	var aim := Vector3(0.45, 0.22, -1).normalized()
	_kit.tube(stand + Vector3.UP * 1.18 - aim * 0.42, stand + Vector3.UP * 1.18 + aim * 0.25, 0.065, SAIL, 10, 0.085)
	_kit.tube(stand + Vector3.UP * 1.18 + aim * 0.25, stand + Vector3.UP * 1.18 + aim * 0.75, 0.10, STONE_B, 10, 0.115)
	_kit.frame = Transform3D.IDENTITY


## Rolling country in flat bands, each paler toward the sun.
func _hills() -> void:
	_kit.batch = "glow"
	var bands: Array = [[-13.0, 0.0, NIGHT.lerp(DUSK, 0.6), 0.5], [-24.0, 0.6, DUSK, 1.0], [-42.0, 1.4, NEAR_HILL, 1.8], [-70.0, 2.6, MID_HILL, 3.0], [-110.0, 4.4, FAR_HILL, 5.0]]
	for i in bands.size():
		var z: float = bands[i][0]
		var tall: float = bands[i][3]
		var span := -z * 1.35 + 14.0
		for k in 48:
			var x0 := -span + span * 2.0 * k / 48.0
			var x1 := -span + span * 2.0 * (k + 1) / 48.0
			var h0 := float(bands[i][1]) + tall * 0.5 * sin(x0 * 6.0 / span + i * 1.7) + tall * 0.25 * sin(x0 * 15.0 / span + i)
			var h1 := float(bands[i][1]) + tall * 0.5 * sin(x1 * 6.0 / span + i * 1.7) + tall * 0.25 * sin(x1 * 15.0 / span + i)
			_kit.quad(Vector3(x0, -30, z), Vector3(x1, -30, z), Vector3(x1, h1, z), Vector3(x0, h0, z), Vector3.BACK, bands[i][2])
	# Little trees on the two nearest ridges.
	for k in 34:
		var near := k % 2 == 0
		var z := -23.8 if near else -12.9
		var span := -z * 1.35 + 14.0
		var x := -span * 0.9 + span * 1.8 * k / 34.0 + sin(k * 2.7)
		var i := 1 if near else 0
		var h := float(bands[i][1]) + float(bands[i][3]) * (0.5 * sin(x * 6.0 / span + i * 1.7) + 0.25 * sin(x * 15.0 / span + i))
		var tone: Color = bands[i][2]
		_kit.tube(Vector3(x, h - 0.3, z), Vector3(x, h + 0.9 + 0.5 * (k % 3), z), 0.28 + 0.06 * (k % 3), tone.darkened(0.12), 6, 0.0)


func _tower(at: Vector3, wide: float, tall: float, roof: float, color: Color, cap: Color) -> void:
	_kit.box(at + Vector3.UP * tall * 0.5, Vector3(wide, tall, wide), color, Basis.IDENTITY, 0.0)
	_kit.tube(at + Vector3.UP * tall, at + Vector3.UP * (tall + roof), wide * 0.78, cap, 8, 0.0)


## One landmark from each family of maps, drawn as flat evening shapes.
func _skyline() -> void:
	_kit.batch = "glow"
	# The castle with its crown.
	var c := Vector3(38.5, 1.6, -66)
	var wall := Color("8E2340")
	_kit.box(c + Vector3(0, 2.4, 0), Vector3(15, 6.4, 4), wall, Basis.IDENTITY, 0.0)
	for k in 8:
		_kit.box(c + Vector3(-7 + k * 2, 6.0, 0), Vector3(1.1, 0.9, 4), wall, Basis.IDENTITY, 0.0)
	for s: float in [-1.0, 1.0]:
		_tower(c + Vector3(s * 8, -1, 1), 2.6, 9.6, 4.2, wall.darkened(0.12), DUSK)
	_kit.box(c + Vector3(0, 7, 0.5), Vector3(5.4, 6, 3), wall.darkened(0.08), Basis.IDENTITY, 0.0)
	for k in 5:
		var x := (k - 2) * 1.05
		_kit._tri(c + Vector3(x - 0.62, 10.6, 2.1), c + Vector3(x + 0.62, 10.6, 2.1), c + Vector3(x * 1.18, 13.2 - 0.3 * absf(k - 2.0), 2.1), Vector3.BACK, SAIL)
	_kit.box(c + Vector3(0, 10.4, 2.1), Vector3(5.5, 0.9, 0.2), SAIL, Basis.IDENTITY, 0.0)
	for k in 6:
		_kit.box(c + Vector3(-5.5 + k * 2.2, 2.6, 2.06), Vector3(0.45, 0.9, 0.1), CREAM_L, Basis.IDENTITY, 0.0)
	# The bell tower and dome of the courtyard.
	var b := Vector3(-19.5, 1.6, -60)
	var plum := Color("93263F")
	_kit.box(b + Vector3(0, 5, 0), Vector3(3.2, 13, 3.2), plum, Basis.IDENTITY, 0.0)
	_kit.box(b + Vector3(0, 11.9, 0), Vector3(4, 0.7, 4), plum.darkened(0.15), Basis.IDENTITY, 0.0)
	for s: float in [-1.0, 1.0]:
		_kit.box(b + Vector3(s * 1.3, 13.8, 0), Vector3(0.6, 3.4, 2.6), plum, Basis.IDENTITY, 0.0)
	_ball(b + Vector3(0, 15.6, 0), 2.0, plum.darkened(0.15), 0.9, 12)
	_kit.box(b + Vector3(7, 1.4, 0), Vector3(11, 5, 3), plum.darkened(0.06), Basis.IDENTITY, 0.0)
	_ball(b + Vector3(7, 4.9, -0.5), 2.8, plum.darkened(0.18), 1.0, 14)
	for k in 4:
		_kit.box(b + Vector3(3.4 + k * 2.4, 1.6, 1.6), Vector3(0.6, 1.2, 0.1), CREAM_L, Basis.IDENTITY, 0.0)
	# The stone arch, far out on the left.
	var a_mid := Vector3(-41, 0.5, -74)
	for k in 14:
		var t0 := PI * k / 14.0
		var t1 := PI * (k + 1) / 14.0
		_kit.tube(a_mid + Vector3(cos(t0) * 9, sin(t0) * 13, 0), a_mid + Vector3(cos(t1) * 9, sin(t1) * 13, 0), 2.3 - 0.9 * sin(t0), Color("B8353E"), 7, 2.3 - 0.9 * sin(t1))


func _moving() -> void:
	# The windmill.
	var mill := Vector3(-0.9, 0.9, -40)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "glow"
	kit.tube(mill, mill + Vector3.UP * 6.6, 1.7, Color("7A1C3B"), 10, 1.15)
	kit.tube(mill + Vector3.UP * 6.6, mill + Vector3.UP * 8.1, 1.35, NIGHT, 10, 0.2)
	kit.box(mill + Vector3(0, 2.2, 1.6), Vector3(0.5, 0.8, 0.1), CREAM_L, Basis.IDENTITY, 0.0)
	_glow(kit, self)
	_sails = Node3D.new()
	_sails.position = mill + Vector3(0, 6.7, 1.7)
	kit = Kit.new()
	kit.ground_shade = false
	kit.batch = "glow"
	for k in 4:
		kit.frame = Transform3D(Basis(Vector3.BACK, TAU * k / 4.0), Vector3.ZERO)
		kit.box(Vector3(0, 2.3, 0), Vector3(0.14, 4.6, 0.1), NIGHT, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.42, 2.7, 0), Vector3(0.72, 3.5, 0.05), Color("D8574A"), Basis.IDENTITY, 0.0)
	_glow(kit, _sails)
	add_child(_sails)
	# Balloons over the hills.
	for spec: Array in [[Vector3(17.5, 11.3, -50), 1.9, CREAM_L, Color("D9413F")], [Vector3(3.6, 15.5, -62), 1.8, SAIL, Color("A32743")], [Vector3(52, 19, -76), 2.2, SAIL, CREAM_L]]:
		var node := Node3D.new()
		node.position = spec[0]
		kit = Kit.new()
		kit.ground_shade = false
		load("res://scripts/parkour_canyon.gd")._balloon(kit, Vector3.ZERO, spec[1], spec[2], spec[3], true)
		kit.commit(node, Kit.glowing(), ["far"])
		add_child(node)
		_balloons.append(node)
	# Three pennants.
	for k in 3:
		var node := Node3D.new()
		node.position = Vector3(7.9 + k * 0.7, 4.5 - k * 0.3, -4.2 + k * 1.5)
		kit = Kit.new()
		kit.ground_shade = false
		kit.batch = "far"
		for f: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
			kit._tri(Vector3(0, 0, 0), Vector3(0, -0.62, 0), Vector3(1.5, -0.31, 0), f, [SAIL, CREAM_L, Color("D9413F")][k])
		_glow(kit, node, "far")
		add_child(node)
		_balloons.append(node)


func _glow(kit: Kit, root: Node3D, batch := "glow") -> void:
	var made := kit.commit(root, Kit.glowing(), [batch])
	made[batch].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	_age += delta
	_sails.rotation.z -= delta * 0.3
	for i in _balloons.size():
		if i < 3:
			_balloons[i].position.y += sin(_age * 0.4 + i * 2.0) * 0.12 * delta
		else:
			_balloons[i].rotation.y = 0.35 * sin(_age * 1.3 + i) - 0.2
