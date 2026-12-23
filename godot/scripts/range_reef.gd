extends "res://scripts/range_site.gd"
## Moving Targets: a glass hall on the sea bed. Fish and a whale pass outside while the plate swims inside.

const STEEL := Color("DDE6E4")
const STEEL_B := Color("B9C9CA")
const TILE := Color("5D8794")
const TILE_B := Color("547D8B")
const DEEP := Color("1D4C66")
const SAND := Color("B8AE84")
const CORAL := Color("E8705C")
const PINK := Color("E08AAE")
const YOLK := Color("F0BE4A")
const VIOLET := Color("8E6CB8")
const KELP := Color("3F8F62")

var _shoals: Array[Node3D] = []
var _whale: Node3D
var _age := 0.0


func _light() -> void:
	_sky("res://shaders/reef_sky.gdshader")
	_air(Color("16527E"), Color("BFE8F2"), 0.60, Color("1F6F98"), 0.012)
	_sun(Vector3(-0.25, 1.0, 0.3), Color("D6F6F2"), 0.62, 45.0)


func _dress(made: Dictionary) -> void:
	var pane := StandardMaterial3D.new()
	pane.albedo_color = Color(0.72, 0.93, 0.97, 0.13)
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	made["glass"].material_override = pane
	made["glass"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build() -> void:
	_hall()
	_bed()
	_life()
	_lines(Color("BFEBE4"))


func _hall() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for x in 11:
		for z in 13:
			_flat(-11 + x * 2, -18 + z * 2, -9.04 + x * 2, minf(-16.04 + z * 2, 7), 0.0, TILE if (x + z) % 2 else TILE_B)
	_flat(-11, -18, 11, 7, -0.01, DEEP)
	# A nautilus set into the floor.
	for k in 50:
		var a := TAU * k / 20.0
		var b := TAU * (k + 1) / 20.0
		var r0 := 0.25 * pow(1.075, k * 0.62)
		var r1 := 0.25 * pow(1.075, (k + 1) * 0.62)
		var c := Vector3(0, 0.006, -8.6)
		_kit.quad(c + Vector3(cos(a), 0, sin(a)) * r0 * 0.78, c + Vector3(cos(b), 0, sin(b)) * r1 * 0.78, c + Vector3(cos(b), 0, sin(b)) * r1, c + Vector3(cos(a), 0, sin(a)) * r0, Vector3.UP, STEEL if k % 2 else YOLK)
	_kit.ground_shade = true
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		_brick(Vector3(s * SIDE, 0, stop), Vector3(s * 11.25, 0.72, BACK), STEEL_B, 0.0)
		_brick(Vector3(s * 10.66, 0.66, stop), Vector3(s * 11.3, 0.82, BACK), YOLK, 0.02)
		_brick(Vector3(s * SIDE, 3.62, stop), Vector3(s * 11.25, 3.84, BACK), STEEL, 0.0)
	_brick(Vector3(-11.2, 0, stop - 0.5), Vector3(11.2, 0.72, stop), STEEL_B, 0.0)
	_brick(Vector3(-11.2, 0.66, stop - 0.5), Vector3(11.2, 0.82, stop + 0.08), YOLK, 0.02)
	_brick(Vector3(-11.2, 4.62, stop - 0.5), Vector3(11.2, 4.84, stop), STEEL, 0.0)
	# The way in: a round pressure door in a white wall.
	_brick(Vector3(-11, 0, BACK), Vector3(11, 3.84, BACK + 0.5), STEEL, 0.0)
	_kit.tube(Vector3(0, 1.75, BACK + 0.1), Vector3(0, 1.75, BACK - 0.03), 1.7, YOLK, 28)
	_kit.tube(Vector3(0, 1.75, BACK), Vector3(0, 1.75, BACK - 0.05), 1.42, TILE, 28)
	_kit.tube(Vector3(0, 1.75, BACK), Vector3(0, 1.75, BACK - 0.10), 0.5, STEEL_B, 20)
	_words("MOVING TARGETS", Vector3(-6.2, 2.2, BACK - 0.02), 180.0, 110, DEEP)
	_words("REEF HALL", Vector3(6.2, 2.2, BACK - 0.02), 180.0, 110, DEEP)
	# Ribs carry the glass over in a barrel.
	for k in 7:
		var z := stop + 0.2 + k * 4.05
		for m in 12:
			var a := PI * m / 12.0
			var b := PI * (m + 1) / 12.0
			_kit.tube(Vector3(cos(a) * 11.0, 3.8 + sin(a) * 6.2, z), Vector3(cos(b) * 11.0, 3.8 + sin(b) * 6.2, z), 0.16, STEEL, 6)
		for s: float in [-1.0, 1.0]:
			_brick(Vector3(s * (SIDE + 0.01), 0.8, z - 0.14), Vector3(s * 11.2, 3.7, z + 0.14), STEEL, 0.0)
	for m: int in [2, 4, 6, 8, 10]:
		var a := PI * m / 12.0
		_kit.tube(Vector3(cos(a) * 11.0, 3.8 + sin(a) * 6.2, stop), Vector3(cos(a) * 11.0, 3.8 + sin(a) * 6.2, BACK), 0.09, STEEL_B, 5)
	for x: float in [-7.2, -3.6, 0.0, 3.6, 7.2]:
		_brick(Vector3(x - 0.09, 4.8, stop - 0.3), Vector3(x + 0.09, 3.8 + 6.2 * sqrt(1.0 - x * x / 121.0), stop - 0.12), STEEL, 0.0)
	_kit.batch = "glass"
	_kit.ground_shade = false
	for s: float in [-1.0, 1.0]:
		_kit.quad(Vector3(s * SIDE, 0.8, stop), Vector3(s * SIDE, 0.8, BACK), Vector3(s * SIDE, 3.65, BACK), Vector3(s * SIDE, 3.65, stop), Vector3(-s, 0, 0), Color.WHITE)
	_kit.quad(Vector3(-SIDE, 0.8, stop), Vector3(SIDE, 0.8, stop), Vector3(SIDE, 4.7, stop), Vector3(-SIDE, 4.7, stop), Vector3.BACK, Color.WHITE)
	_kit.ground_shade = true


func _bed() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	for i in 24:
		for k in 24:
			var spot := func(x: int, z: int) -> Vector3:
				var p := Vector3(-72 + x * 6, 0, -78 + z * 6)
				p.y = -0.6 + 1.2 * sin(p.x * 0.16 + 1.0) * cos(p.z * 0.13) + 0.02 * maxf(0.0, Vector2(p.x, p.z + 6).length() - 26.0) * 6.0
				if absf(p.x) < 14.0 and p.z > -21.0 and p.z < 12.0:
					p.y = -0.6
				return p
			var a: Vector3 = spot.call(i, k)
			var b: Vector3 = spot.call(i + 1, k)
			var c: Vector3 = spot.call(i + 1, k + 1)
			var d: Vector3 = spot.call(i, k + 1)
			_kit._tri(a, b, c, Vector3.UP, SAND.darkened(0.04 * ((i + k) % 3)))
			_kit._tri(a, c, d, Vector3.UP, SAND.darkened(0.04 * ((i * 2 + k) % 3)))
	var tints: Array[Color] = [CORAL, PINK, YOLK, VIOLET, Color("4FB7A6")]
	for k in 90:
		var a := _dice.randf() * TAU
		var out := _dice.randf_range(14.5, 40.0)
		var at := Vector3(cos(a) * out, -0.5, -5.5 + sin(a) * out * 1.15)
		if absf(at.x) < 12.6 and at.z > -19.5 and at.z < 9.0:
			continue
		var tint := tints[k % 5]
		match k % 4:
			0:
				for m in 6:
					var way := Vector3(cos(m * 1.05), 1.6, sin(m * 1.05)).normalized()
					_kit.tube(at, at + way * _dice.randf_range(1.2, 2.6), 0.24, tint, 6, 0.13)
			1:
				_ball(at + Vector3.UP * 0.4, _dice.randf_range(0.7, 1.5), tint, 0.75, 10)
			2:
				for m in 3:
					_kit.tube(at + Vector3(m * 0.6 - 0.6, 0, 0.3 * (m % 2)), at + Vector3(m * 0.6 - 0.6, 1.2 + 0.7 * m, 0.3 * (m % 2)), 0.26, tint, 8, 0.36)
			3:
				for m in 4:
					var p := at + Vector3(m * 0.5, 0, sin(m * 2.0) * 0.6)
					var bend := p
					for n in 7:
						var next := bend + Vector3(sin(n * 0.9 + m) * 0.28, 1.0, 0)
						_kit.quad(bend + Vector3(-0.18, 0, 0), bend + Vector3(0.18, 0, 0), next + Vector3(0.18, 0, 0), next + Vector3(-0.18, 0, 0), Vector3.BACK, KELP)
						_kit.quad(bend + Vector3(-0.18, 0, 0), bend + Vector3(0.18, 0, 0), next + Vector3(0.18, 0, 0), next + Vector3(-0.18, 0, 0), Vector3.FORWARD, KELP.darkened(0.1))
						bend = next
	# A wreck leaning on the sand off to the right.
	_kit.frame = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, 0.24), Vector3(29, 0, -27))
	for k in 9:
		var w := 3.6 * sin(PI * (k + 1.2) / 11.0)
		var x := (k - 4) * 2.2
		_brick(Vector3(x - 1.05, 0, -w), Vector3(x + 1.05, 3.4 + 0.5 * absf(k - 4.0), w), Color("4E4238").lightened(0.05 * (k % 2)), 0.1)
	_kit.tube(Vector3(0, 3, 0), Vector3(0, 14, 0), 0.3, Color("5B4A3C"), 7, 0.2)
	_kit.tube(Vector3(0, 10, -4), Vector3(0, 10, 4), 0.16, Color("5B4A3C"), 6)
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = true


func _fish(kit: Kit, at: Vector3, big: float, tint: Color, band: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var side := Vector3(0, 0, s * big * 0.22)
		kit._tri(at + Vector3(big, 0, 0), at + Vector3(0.1 * big, big * 0.45, 0), at + side, Vector3(0.4, 0.4, s), tint)
		kit._tri(at + Vector3(big, 0, 0), at + Vector3(0.1 * big, -big * 0.45, 0), at + side, Vector3(0.4, -0.4, s), tint)
		kit._tri(at + Vector3(-big * 0.75, 0, 0), at + Vector3(0.1 * big, big * 0.45, 0), at + side, Vector3(-0.4, 0.4, s), band)
		kit._tri(at + Vector3(-big * 0.75, 0, 0), at + Vector3(0.1 * big, -big * 0.45, 0), at + side, Vector3(-0.4, -0.4, s), band)
		kit._tri(at + Vector3(-big * 0.65, 0, 0), at + Vector3(-big * 1.25, big * 0.42, 0), at + Vector3(-big * 1.25, -big * 0.42, 0), Vector3(0, 0, s), tint)


## Shoals circle the hall; the whale goes round once in a while. Looks only.
func _life() -> void:
	var tints: Array = [[YOLK, Color("F6E6B0")], [CORAL, Color("F8E3D2")], [Color("7FD6DE"), Color("DDF4F2")], [PINK, VIOLET], [Color("F2F0DC"), Color("4F88B8")]]
	for g in 7:
		var node := Node3D.new()
		var kit := Kit.new()
		kit.batch = "far"
		kit.ground_shade = false
		var reach := 16.0 + 3.5 * g
		for k in 13:
			var a := k * 0.055 + 0.04 * sin(k * 2.3)
			var way := Vector3(cos(a), 0, sin(a))
			kit.frame = Transform3D(Basis(Vector3.UP, -a - PI * 0.5), way * (reach + 1.3 * sin(k * 1.9)) + Vector3.UP * (3.0 + 1.3 * (g % 4) + 1.1 * sin(k * 2.7)))
			_fish(kit, Vector3.ZERO, 0.45 + 0.13 * (g % 3), tints[g % 5][0], tints[g % 5][1])
		kit.commit(node, Kit.painted(), ["far"])
		node.position.z = -6.0
		node.rotation.y = g * 1.35
		add_child(node)
		_shoals.append(node)
	_whale = Node3D.new()
	var kit := Kit.new()
	kit.batch = "far"
	kit.ground_shade = false
	kit.frame = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(31, 13, 0))
	var width: Array[float] = [0.5, 1.7, 2.4, 2.6, 2.3, 1.7, 1.0, 0.45]
	for i in 7:
		for k in 14:
			var u := TAU * k / 14.0
			var v := TAU * (k + 1) / 14.0
			var p := Vector3(9 - i * 2.7, sin(u) * width[i], cos(u) * width[i] * 0.95)
			var q := Vector3(9 - i * 2.7, sin(v) * width[i], cos(v) * width[i] * 0.95)
			var r := Vector3(6.3 - i * 2.7, sin(v) * width[i + 1], cos(v) * width[i + 1] * 0.95)
			var t := Vector3(6.3 - i * 2.7, sin(u) * width[i + 1], cos(u) * width[i + 1] * 0.95)
			kit.quad(p, q, r, t, Vector3(0, sin((u + v) * 0.5), cos((u + v) * 0.5)), Color("3E6D8E") if sin((u + v) * 0.5) > -0.35 else Color("C9DEDF"))
	for s: float in [-1.0, 1.0]:
		for up: Vector3 in [Vector3.UP, Vector3.DOWN]:
			kit._tri(Vector3(-9, 0, 0), Vector3(-12.4, 0.5, s * 3.4), Vector3(-10.6, 0.1, 0), up, Color("36607E"))
			kit._tri(Vector3(3.6, -1.1, s * 2.2), Vector3(-0.6, -2.6, s * 5.8), Vector3(1.2, -1.2, s * 2.3), up, Color("36607E"))
	kit.commit(_whale, Kit.painted(), ["far"])
	_whale.position.z = -6.0
	_whale.rotation.y = 0.8
	add_child(_whale)


func _process(delta: float) -> void:
	_age += delta
	for g in _shoals.size():
		_shoals[g].rotation.y += delta * (0.09 + 0.018 * (g % 3)) * (1.0 if g % 2 else -1.0) * (1.0 if g % 2 else 0.0) + (delta * 0.07 if g % 2 == 0 else 0.0)
		_shoals[g].position.y = 0.5 * sin(_age * 0.5 + g)
	_whale.rotation.y += delta * 0.035
	_whale.position.y = 1.2 * sin(_age * 0.2)
