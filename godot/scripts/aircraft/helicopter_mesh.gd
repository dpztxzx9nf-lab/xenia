extends Node3D
## The looks of the light utility helicopter: a glass-nosed cabin you can see into, an engine
## cowling, a tapered boom, two rotors, landing skids and lights. Forward is -Z and the skids
## stand on y = 0. It only shows what it is told; helicopter.gd decides everything.

const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")
const BLUR := preload("res://scripts/aircraft/rotor_blur.gdshader")

const LIVERIES := {
	"desert_rescue": {"body": Color("1F4E8C"), "belly": Color("F3E7CB"), "trim": Color("FFA51F"), "cowl": Color("173B6C"), "seat": Color("B5532B")},
	"mountain_patrol": {"body": Color("66752F"), "belly": Color("3E4A52"), "trim": Color("F2B51D"), "cowl": Color("4B5A62"), "seat": Color("8A5A32")},
}
const DARK := Color("24262E")
const METAL := Color("A7AFBA")
const STEEL := Color("6E7682")
const RUBBER := Color("2B2B33")
const SCREEN := Color("63E0C8")
const PORT := Color("FF3040")
const STARBOARD := Color("35F07A")
const WHITE := Color("FFFFFF")

const MAST := Vector3(0, 3.0, 0.1)
const ROTOR_RADIUS := 4.65
const TAIL_HUB := Vector3(-0.27, 1.9, 6.42)
const TAIL_RADIUS := 0.74
const LAMP := Vector3(0, 0.29, -1.78)
const LAMP_DOWN := 0.42  # Radians below the nose.
## Where a seated person's feet go. The pilot flies from the right, as in most helicopters.
const SEAT := Vector3(0.37, 0.56, -1.02)
const STICK := Vector3(0.37, 1.20, -1.08)
const LEVER := Vector3(0.09, 1.06, -0.78)
## The cabin from nose to boom: [z, half width, half height, middle].
const HULL: Array[Vector4] = [
	Vector4(-2.62, 0.10, 0.08, 0.94), Vector4(-2.52, 0.34, 0.29, 0.96), Vector4(-2.30, 0.57, 0.49, 1.01),
	Vector4(-1.85, 0.76, 0.68, 1.11), Vector4(-1.30, 0.86, 0.81, 1.22), Vector4(-0.60, 0.89, 0.87, 1.29),
	Vector4(0.20, 0.89, 0.87, 1.30), Vector4(0.80, 0.83, 0.81, 1.34), Vector4(1.35, 0.66, 0.64, 1.44),
	Vector4(1.90, 0.42, 0.41, 1.56), Vector4(2.40, 0.25, 0.25, 1.63),
]
const ROWS: Array[float] = [
	-2.62, -2.59, -2.52, -2.42, -2.30, -2.15, -2.0, -1.85, -1.7, -1.55, -1.4, -1.25, -1.1, -0.95, -0.80, -0.6, -0.4, -0.2,
	0.0, 0.14, 0.3, 0.45, 0.6, 0.75, 0.9, 1.1, 1.35, 1.6, 1.9, 2.15, 2.40,
]
## Degrees up from the side, for one half of the outline. The other half mirrors it.
const TURNS: Array[float] = [-90, -76, -62, -47, -32, -26, -20, -12, -7, 4, 15, 26, 37, 47, 58, 69, 79, 87, 90]
const HULL_POWER := 2.35
const CABIN_BACK := 0.9

var hub := Node3D.new()  # All of it above the skids, which give a little on landing.
var main_rotor := Node3D.new()
var tail_rotor := Node3D.new()
var searchlight := SpotLight3D.new()
var livery := "desert_rescue"
var _tints: Dictionary
var _paint := ShaderMaterial.new()
var _blades := StandardMaterial3D.new()
var _disc := ShaderMaterial.new()
var _tail_disc := ShaderMaterial.new()
var _disc_node: MeshInstance3D
var _tail_disc_node: MeshInstance3D
var _blade_nodes: Array[MeshInstance3D] = []
var _lens := StandardMaterial3D.new()
var _strobe: MeshInstance3D
var _angle := 0.0
var _blurred := 0.0
var _tail_angle := 0.0


func _init(wanted := "desert_rescue") -> void:
	livery = wanted if LIVERIES.has(wanted) else "desert_rescue"
	_tints = LIVERIES[livery]
	_paint.shader = PAINT
	add_child(hub)
	_build_skids()
	_build_body()
	_build_rotors()
	_build_lights()
	spin(0.0, 0.0)


static func section(z: float) -> Vector3:
	for i in HULL.size() - 1:
		if z <= HULL[i + 1].x:
			var a := HULL[i]
			var b := HULL[i + 1]
			var before := HULL[maxi(i - 1, 0)]
			var after := HULL[mini(i + 2, HULL.size() - 1)]
			var t := clampf((z - a.x) / (b.x - a.x), 0.0, 1.0)
			var span := b.x - a.x
			var into := Vector3(b.y - before.y, b.z - before.z, b.w - before.w) / maxf(b.x - before.x, 0.01) * span
			var out := Vector3(after.y - a.y, after.z - a.z, after.w - a.w) / maxf(after.x - a.x, 0.01) * span
			var from := Vector3(a.y, a.z, a.w)
			var to := Vector3(b.y, b.z, b.w)
			return from * (1.0 + 2.0 * t) * (1.0 - t) * (1.0 - t) + into * t * (1.0 - t) * (1.0 - t) + to * t * t * (3.0 - 2.0 * t) + out * t * t * (t - 1.0)
	return Vector3(HULL[-1].y, HULL[-1].z, HULL[-1].w)


static func _hull_point(z: float, degrees: float, inset := 0.0) -> Vector3:
	var size := section(z)
	var turn := deg_to_rad(degrees)
	var x := signf(cos(turn)) * pow(absf(cos(turn)), 2.0 / HULL_POWER) if absf(cos(turn)) > 0.0001 else 0.0
	var y := signf(sin(turn)) * pow(absf(sin(turn)), 2.0 / HULL_POWER)
	return Vector3(x * maxf(size.x - inset, 0.01), size.z + y * maxf(size.y - inset, 0.01), z)


## What the skin is made of here. up is degrees above the side, the same on both sides.
func _panel(z: float, up: float) -> String:
	if z > -2.42 and z < -0.95 and up > -20.0 and up < 87.0:
		return "glass"  # The bubble, with one slim post down the middle.
	if z > -2.15 and z < -1.4 and up > -62.0 and up < -32.0:
		return "glass"  # Chin windows.
	if up > -7.0 and up < 47.0 and ((z > -0.80 and z < 0.0) or (z > 0.14 and z < 0.75)):
		return "glass"  # Doors, front and rear.
	if up > -20.0 and up < -12.0 and z > -0.95:
		return "trim"
	return "belly" if up < -32.0 else "body"


func _build_hull(kit: Shapes) -> void:
	var ring: Array[float] = []
	for up in TURNS:
		ring.append(up)
	for i in range(TURNS.size() - 2, 0, -1):
		ring.append(180.0 - TURNS[i])
	var sides := ring.size()
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	for z in ROWS:
		var row := PackedVector3Array()
		for up in ring:
			row.append(_hull_point(z, up))
		rows.append(row)
		var blank := PackedVector3Array()
		blank.resize(sides)
		normals.append(blank)
	for j in rows.size() - 1:
		for i in sides:
			var n := (i + 1) % sides
			var face := (rows[j + 1][n] - rows[j][i]).cross(rows[j + 1][i] - rows[j][n])
			if face.dot(rows[j][i] - Vector3(0, section(ROWS[j]).z, ROWS[j])) < 0.0:
				face = -face
			for spot: Array in [[j, i], [j, n], [j + 1, i], [j + 1, n]]:
				normals[spot[0]][spot[1]] += face
	for j in rows.size() - 1:
		var z := (ROWS[j] + ROWS[j + 1]) * 0.5
		for i in sides:
			var n := (i + 1) % sides
			var up := (ring[i] + (ring[n] if n > 0 else 270.0)) * 0.5
			var what := _panel(z, up if up <= 90.0 else 180.0 - up)
			kit.batch = "glass" if what == "glass" else "paint"
			var tint: Color = Color.WHITE if what == "glass" else _tints[what]
			kit._smooth([rows[j][i], rows[j][n], rows[j + 1][n]], [normals[j][i], normals[j][n], normals[j + 1][n]], 1.0, tint)
			kit._smooth([rows[j][i], rows[j + 1][n], rows[j + 1][i]], [normals[j][i], normals[j + 1][n], normals[j + 1][i]], 1.0, tint)
			if what != "glass" and z < CABIN_BACK:
				# A lining, so the far wall is there when seen through the glass.
				var a := _hull_point(ROWS[j], ring[i], 0.035)
				var b := _hull_point(ROWS[j], ring[n], 0.035)
				var c := _hull_point(ROWS[j + 1], ring[n], 0.035)
				var d := _hull_point(ROWS[j + 1], ring[i], 0.035)
				if a.distance_squared_to(c) > 0.0001 and b.distance_squared_to(d) > 0.0001:
					kit.quad(a, b, c, d, Vector3(0, section(z).z, z) - (a + c) * 0.5, DARK.lightened(0.16))
	kit.batch = "paint"
	# The very tip of the nose.
	var tip := Vector3(0, section(ROWS[0]).z, ROWS[0] - 0.012)
	for i in sides:
		kit._tri(tip, rows[0][i], rows[0][(i + 1) % sides], Vector3.FORWARD, _tints["body"])
	# The wall behind the cabin.
	var middle := Vector3(0, section(CABIN_BACK).z, CABIN_BACK)
	for i in sides:
		kit._tri(middle, _hull_point(CABIN_BACK, ring[i], 0.02), _hull_point(CABIN_BACK, ring[(i + 1) % sides], 0.02), Vector3.FORWARD, DARK.lightened(0.1))


func _build_body() -> void:
	var kit := Shapes.new()
	_build_hull(kit)
	_build_cabin(kit)
	_build_engine(kit)
	_build_tail(kit)
	var made := kit.commit(hub, _paint)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.20, 0.42, 0.50, 0.34)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.7
	made["glass"].material_override = glass
	made["glass"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made["glass"].name = "Canopy"
	made["paint"].name = "Fuselage"
	made["glow"].name = "Instruments"
	made["glow"].material_override = Shapes.glowing()


func _build_cabin(kit: Shapes) -> void:
	var seat: Color = _tints["seat"]
	kit.box(Vector3(0, 0.59, -0.45), Vector3(1.10, 0.05, 2.6), DARK.lightened(0.08))
	for x: float in [-0.37, 0.37]:
		var foot := Vector3(x, SEAT.y, SEAT.z)
		kit.box(foot + Vector3(0, 0.18, 0.42), Vector3(0.36, 0.26, 0.40), DARK)
		kit.box(foot + Vector3(0, 0.36, 0.40), Vector3(0.44, 0.13, 0.48), seat)
		kit.box(foot + Vector3(0, 0.72, 0.68), Vector3(0.44, 0.68, 0.12), seat, Basis(Vector3.RIGHT, 0.14))
		kit.box(foot + Vector3(0, 1.13, 0.75), Vector3(0.25, 0.18, 0.10), seat.darkened(0.25), Basis(Vector3.RIGHT, 0.14))
		# Pedals.
		for side: float in [-0.09, 0.09]:
			kit.box(Vector3(x + side, 0.72, -1.62), Vector3(0.09, 0.17, 0.03), METAL, Basis(Vector3.RIGHT, -0.5))
		kit.tube(Vector3(x, 0.61, -1.24), Vector3(x, 1.14, -1.10), 0.018, STEEL)
		kit.box(Vector3(x, 1.20, -1.08), Vector3(0.05, 0.14, 0.05), RUBBER)
		kit.tube(Vector3(x - 0.28, 0.72, -0.40), Vector3(x - 0.28, 1.00, -0.70), 0.02, STEEL)
		kit.tube(Vector3(x - 0.28, 0.99, -0.69), Vector3(x - 0.28, 1.08, -0.80), 0.03, RUBBER)
	# A bench across the back.
	kit.box(Vector3(0, 0.86, 0.44), Vector3(1.30, 0.14, 0.46), seat)
	kit.box(Vector3(0, 1.24, 0.74), Vector3(1.30, 0.62, 0.12), seat, Basis(Vector3.RIGHT, 0.12))
	# The console between the seats, and the panel on top of it.
	kit.box(Vector3(0, 0.78, -1.40), Vector3(0.22, 0.36, 0.62), DARK)
	kit.box(Vector3(0, 1.12, -1.72), Vector3(0.86, 0.34, 0.16), DARK, Basis(Vector3.RIGHT, -0.22))
	kit.box(Vector3(0, 1.31, -1.77), Vector3(0.94, 0.05, 0.28), DARK.lightened(0.1), Basis(Vector3.RIGHT, -0.1))
	kit.batch = "glow"
	for k in 4:
		var lean := Basis(Vector3.RIGHT, -0.22)
		var at := Vector3(0, 1.12, -1.72) + lean * Vector3(-0.30 + k * 0.20, 0.02, 0.085)
		kit.box(at, Vector3(0.15, 0.15, 0.012), SCREEN if k % 2 == 0 else Color("FFC861"), lean)
	kit.box(Vector3(0, 0.98, -1.30), Vector3(0.12, 0.012, 0.16), Color("7FC8FF"))
	kit.batch = "paint"


func _build_engine(kit: Shapes) -> void:
	var cowl: Color = _tints["cowl"]
	kit.shell(Transform3D.IDENTITY, [
		[-0.92, 0.10, 0.03, 2.09], [-0.78, 0.26, 0.12, 2.11], [-0.5, 0.38, 0.23, 2.16], [-0.1, 0.44, 0.31, 2.19],
		[0.6, 0.45, 0.33, 2.19], [1.2, 0.41, 0.31, 2.13], [1.8, 0.30, 0.25, 2.01], [2.3, 0.17, 0.16, 1.86], [2.7, 0.05, 0.05, 1.78]], cowl, 2.6, 28)
	for side: float in [-1.0, 1.0]:
		# Turbine intake: a bright lip round a dark mouth with vanes.
		var mouth := Vector3(side * 0.50, 2.25, -0.28)
		var way := Vector3(side * 0.62, 0.10, -0.78).normalized()
		kit.tube(mouth - way * 0.30, mouth, 0.17, cowl, 18, 0.18)
		kit.tube(mouth - way * 0.02, mouth + way * 0.03, 0.18, METAL, 18, 0.165)
		kit.disc(mouth + way * 0.034, way, 0.14, DARK.darkened(0.4), 18)
		var across := way.cross(Vector3.UP).normalized()
		for k in 3:
			var off := across * (k - 1) * 0.08
			var tall := Vector3.UP * (0.13 if k == 1 else 0.11)
			kit.tube(mouth + way * 0.04 + off - tall, mouth + way * 0.04 + off + tall, 0.009, STEEL, 6)
		# Exhaust stacks, turned up and out.
		var stack: Array[Vector3] = [Vector3(side * 0.20, 2.18, 1.10), Vector3(side * 0.24, 2.42, 1.38), Vector3(side * 0.34, 2.56, 1.82)]
		kit.pipe(stack, 0.105, STEEL, false, 14)
		kit.disc(stack[2] + (stack[2] - stack[1]).normalized() * 0.004, (stack[2] - stack[1]).normalized(), 0.085, Color("120F12"), 14)
		# Vents along the cowling, door handles and a boarding step.
		for k in 4:
			kit.box(Vector3(side * 0.445, 2.20, 0.30 + k * 0.13), Vector3(0.035, 0.20, 0.05), DARK)
		for z: float in [-0.08, 0.68]:
			var grip := _hull_point(z, -9.5)
			kit.box(Vector3(side * (grip.x + 0.012), grip.y, z), Vector3(0.03, 0.035, 0.13), METAL)
		# Pitot probes.
		kit.tube(Vector3(side * 0.24, 0.82, -2.45), Vector3(side * 0.24, 0.82, -2.86), 0.014, METAL, 6)
	kit.tube(Vector3(0, 2.4, 0.1), Vector3(0, 2.98, 0.1), 0.065, METAL, 12)
	kit.tube(Vector3(0, 2.46, 0.1), Vector3(0, 2.60, 0.1), 0.17, STEEL, 16, 0.13)
	# Whip aerial on the roof and one under the belly.
	kit.tube(Vector3(0.22, 2.05, -0.72), Vector3(0.24, 2.44, -0.55), 0.012, DARK, 6)


func _build_tail(kit: Shapes) -> void:
	var body: Color = _tints["body"]
	var trim: Color = _tints["trim"]
	kit.shell(Transform3D.IDENTITY, [[1.7, 0.27, 0.28, 1.60], [2.4, 0.235, 0.245, 1.635], [3.4, 0.19, 0.20, 1.68], [4.6, 0.15, 0.155, 1.75], [5.6, 0.12, 0.125, 1.81], [6.45, 0.095, 0.10, 1.86], [6.56, 0.05, 0.05, 1.865]], body, 2.2, 22)
	for band: Array in [[3.55, 3.80, 0.190, 0.200, 1.693], [5.20, 5.50, 0.137, 0.142, 1.795]]:
		kit.shell(Transform3D.IDENTITY, [[band[0], band[2], band[3], band[4]], [band[1], band[2] - 0.004, band[3] - 0.004, band[4] + 0.013]], trim, 2.2, 22)
	kit.tube(Vector3(0, 1.90, 2.2), Vector3(0, 1.99, 6.1), 0.035, _tints["cowl"], 8)  # The drive shaft's cover.
	_fin(kit, [Vector2(5.72, 1.86), Vector2(6.40, 1.86), Vector2(7.02, 3.0), Vector2(6.66, 3.0)], 0.0, 0.035, body)
	_fin(kit, [Vector2(6.56, 2.76), Vector2(6.91, 2.76), Vector2(7.03, 3.01), Vector2(6.67, 3.01)], 0.0, 0.041, trim)
	_fin(kit, [Vector2(5.90, 1.84), Vector2(6.36, 1.84), Vector2(6.68, 1.08), Vector2(6.42, 1.08)], 0.0, 0.03, body)
	for side: float in [-1.0, 1.0]:
		_fin(kit, [Vector2(4.52, 1.70), Vector2(4.72, 2.16), Vector2(5.08, 2.16), Vector2(5.02, 1.40), Vector2(4.76, 1.40)], side * 1.04, 0.022, trim)
	kit.box(Vector3(0, 1.77, 4.80), Vector3(2.06, 0.055, 0.40), body, Basis.IDENTITY, 0.02)
	kit.pipe([Vector3(0, 1.10, 6.50), Vector3(0, 0.98, 6.66), Vector3(0, 1.02, 6.92)] as Array[Vector3], 0.022, STEEL)
	kit.tube(Vector3(0, TAIL_HUB.y, TAIL_HUB.z), TAIL_HUB, 0.06, STEEL, 12, 0.045)


## An upright plate. Points are (z, y) round a convex outline.
static func _fin(kit: Shapes, outline: Array[Vector2], x: float, half: float, color: Color) -> void:
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		for side: float in [-1.0, 1.0]:
			var out := x + side * half
			kit._tri(Vector3(out, middle.y, middle.x), Vector3(out, a.y, a.x), Vector3(out, b.y, b.x), Vector3(side, 0, 0), color)
		var away := (a + b) * 0.5 - middle
		kit.quad(Vector3(x - half, a.y, a.x), Vector3(x - half, b.y, b.x), Vector3(x + half, b.y, b.x), Vector3(x + half, a.y, a.x), Vector3(0, away.y, away.x), color)


func _build_skids() -> void:
	var kit := Shapes.new()
	for side: float in [-1.0, 1.0]:
		var rail: Array[Vector3] = [Vector3(side * 1.08, 0.42, -2.28), Vector3(side * 1.08, 0.05, -1.78), Vector3(side * 1.08, 0.05, 1.42)]
		kit.pipe(rail, 0.05, DARK, false, 12)
		kit.tube(Vector3(side * 1.08, 0.054, 1.34), Vector3(side * 1.08, 0.054, 1.46), 0.054, _tints["trim"], 12)
		kit.pipe([Vector3(side * 0.96, 0.27, -1.0), Vector3(side * 0.96, 0.27, 0.62)] as Array[Vector3], 0.028, STEEL)
		for z: float in [-1.0, 0.62]:
			kit.tube(Vector3(side * 1.08, 0.062, z - 0.09), Vector3(side * 1.08, 0.062, z + 0.09), 0.062, STEEL, 12)
	for z: float in [-1.0, 0.62]:
		kit.pipe([Vector3(-1.08, 0.07, z), Vector3(-0.80, 0.44, z), Vector3(0.80, 0.44, z), Vector3(1.08, 0.07, z)] as Array[Vector3], 0.042, DARK, false, 12)
	kit.single(self, _paint, "Skids")


func _build_rotors() -> void:
	_blades.vertex_color_use_as_albedo = true
	_blades.vertex_color_is_srgb = true
	_blades.roughness = 0.6
	# See-through from the start, so nothing has to be compiled as the rotor comes up to speed.
	_blades.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blades.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	main_rotor.name = "MainRotor"
	main_rotor.position = MAST
	hub.add_child(main_rotor)
	var kit := Shapes.new()
	kit.tube(Vector3(0, -0.09, 0), Vector3(0, 0.09, 0), 0.15, STEEL, 18)
	kit.tube(Vector3(0, 0.09, 0), Vector3(0, 0.17, 0), 0.12, DARK, 18, 0.05)
	for k in 4:
		kit.frame = Transform3D(Basis(Vector3.UP, k * PI * 0.5 + PI * 0.25), Vector3.ZERO)
		kit.box(Vector3(0.36, 0, 0), Vector3(0.52, 0.08, 0.12), METAL)
		kit.tube(Vector3(0.24, -0.04, 0.10), Vector3(0.15, -0.44, 0.02), 0.014, METAL, 6)
	kit.single(main_rotor, _paint, "Hub")
	kit = Shapes.new()
	for k in 4:
		kit.frame = Transform3D(Basis(Vector3.UP, k * PI * 0.5 + PI * 0.25), Vector3.ZERO)
		kit.box(Vector3(2.46, 0, 0.03), Vector3(3.72, 0.04, 0.27), DARK, Basis(Vector3.RIGHT, 0.07))
		kit.box(Vector3(4.485, 0, 0.03), Vector3(0.33, 0.042, 0.27), Color("F7B317"), Basis(Vector3.RIGHT, 0.07))
	_blade_nodes.append(kit.single(main_rotor, _blades, "Blades"))
	_disc_node = _blur(_disc, ROTOR_RADIUS, 4.0)
	_disc_node.position = MAST + Vector3(0, 0.03, 0)
	tail_rotor.name = "TailRotor"
	tail_rotor.position = TAIL_HUB
	hub.add_child(tail_rotor)
	kit = Shapes.new()
	kit.tube(Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), 0.07, METAL, 14)
	kit.single(tail_rotor, _paint, "Hub")
	kit = Shapes.new()
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(0, way * 0.36, 0), Vector3(0.025, 0.60, 0.13), DARK, Basis(Vector3.UP, 0.12 * way))
		kit.box(Vector3(0, way * 0.70, 0), Vector3(0.027, 0.08, 0.13), Color("F7B317"), Basis(Vector3.UP, 0.12 * way))
	_blade_nodes.append(kit.single(tail_rotor, _blades, "Blades"))
	_tail_disc_node = _blur(_tail_disc, TAIL_RADIUS, 2.0)
	_tail_disc_node.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), TAIL_HUB)


func _blur(paint: ShaderMaterial, radius: float, blades: float) -> MeshInstance3D:
	paint.shader = BLUR
	paint.set_shader_parameter("blades", blades)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * radius * 2.0
	var made := MeshInstance3D.new()
	made.name = "RotorBlur" if blades > 3.0 else "TailBlur"
	made.mesh = flat
	made.material_override = paint
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hub.add_child(made)
	return made


func _build_lights() -> void:
	var kit := Shapes.new()
	# The searchlight's housing under the nose, on a yoke.
	var way := Vector3(0, -sin(LAMP_DOWN), -cos(LAMP_DOWN))
	kit.tube(Vector3(0, 0.62, LAMP.z), Vector3(0, 0.44, LAMP.z), 0.10, STEEL, 14)
	for side: float in [-1.0, 1.0]:
		kit.box(LAMP + Vector3(side * 0.165, 0.09, 0), Vector3(0.025, 0.24, 0.07), STEEL)
	kit.box(LAMP + Vector3(0, 0.19, 0), Vector3(0.35, 0.03, 0.09), STEEL)
	kit.tube(LAMP - way * 0.15, LAMP + way * 0.13, 0.095, DARK, 18, 0.14)
	kit.tube(LAMP + way * 0.13, LAMP + way * 0.15, 0.148, METAL, 18)
	kit.single(hub, _paint, "SearchlightHousing")
	kit = Shapes.new()
	kit.disc(LAMP + way * 0.153, way, 0.125, Color.WHITE, 20)
	_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	kit.single(hub, _lens, "SearchlightLens").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	searchlight.name = "Searchlight"
	searchlight.position = LAMP + way * 0.2
	searchlight.rotation.x = -LAMP_DOWN
	searchlight.light_color = Color("FFF3D8")
	searchlight.light_energy = 16.0
	searchlight.spot_range = 110.0
	searchlight.spot_angle = 24.0
	searchlight.spot_attenuation = 0.7
	searchlight.spot_angle_attenuation = 0.8
	searchlight.shadow_enabled = false
	hub.add_child(searchlight)
	show_searchlight(false)
	kit = Shapes.new()
	kit.turned(Vector3(-1.09, 1.77, 4.72), [[-0.035, 0.02], [-0.01, 0.05], [0.03, 0.055]], PORT, 12)
	kit.turned(Vector3(1.09, 1.77, 4.72), [[-0.03, 0.055], [0.01, 0.05], [0.035, 0.02]], STARBOARD, 12)
	kit.single(hub, Shapes.glowing(WorldGrade.HOT), "NavLights").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit = Shapes.new()
	kit.turned(Vector3(0, 3.05, 6.84), [[-0.07, 0.02], [-0.03, 0.065], [0.03, 0.065], [0.07, 0.02]], WHITE, 12)
	_strobe = kit.single(hub, Shapes.glowing(WorldGrade.HOT), "TailStrobe")
	_strobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Turns both rotors. rpm runs from 0, stopped, to 1, flying speed.
func spin(rpm: float, delta: float) -> void:
	# Slower than the real thing, because 60 pictures a second cannot show more.
	_angle = wrapf(_angle + rpm * 21.0 * delta, 0.0, TAU)
	_tail_angle = wrapf(_tail_angle + rpm * 34.0 * delta, 0.0, TAU)
	main_rotor.rotation.y = _angle
	tail_rotor.rotation.x = _tail_angle
	var blur := smoothstep(0.35, 0.85, rpm)
	_blurred = blur
	_blades.albedo_color.a = 1.0 - 0.72 * blur
	for blades in _blade_nodes:
		blades.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if blur < 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc_node.visible = blur > 0.01
	_tail_disc_node.visible = blur > 0.01
	_disc.set_shader_parameter("amount", blur)
	_disc.set_shader_parameter("turn", _angle)
	_tail_disc.set_shader_parameter("amount", blur)
	_tail_disc.set_shader_parameter("turn", _tail_angle)


func rotor_blur() -> float:
	return _blurred


func show_searchlight(on: bool) -> void:
	searchlight.visible = on
	_lens.albedo_color = WorldGrade.hot(Color("FFF9E8")) if on else Color("8FA3AD")


func show_strobe(on: bool) -> void:
	_strobe.visible = on


func seat_place() -> Transform3D:
	return Transform3D(Basis.IDENTITY, SEAT)


## Hands on the controls: [upper arm, forearm, hand, where the wrist goes, where the elbow points].
func pilot_limbs() -> Array:
	return [
		["upperarm_r", "lowerarm_r", "hand_r", STICK + Vector3(0.01, 0.0, 0.06), SEAT + Vector3(0.45, 0.45, 0.35)],
		["upperarm_l", "lowerarm_l", "hand_l", LEVER + Vector3(0.0, 0.03, 0.05), SEAT + Vector3(-0.45, 0.45, 0.45)],
	]
