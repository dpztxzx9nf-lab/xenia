extends RefCounted
## The shapes of the parts in car_parts.gd: each as it sits on every class of vehicle, and each as it
## lies about and is carried. One merged mesh apiece in the paint of the vehicles, made once and shared.
##
## On a vehicle they are in the space of its body (model.hub), and tires in that of a wheel, whose outer
## face is +X. Loose ones stand on y = 0 with their broad side to +z.

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Old := preload("res://scripts/vehicle_gear/vehicle_fittings_mesh.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")

const KIT := ^"CarParts"
const SEEN_FROM := 130.0
const STEEL := Color("A4ADB5")
const GUN := Color("757C83")
const DARK := Color("33363C")
const BLACK := Color("26282D")
const RUST := Color("7D4B2E")
const RUST_OLD := Color("5E3722")
const PAINTED := Color("59664F")  # Sheet cut from something that was green once.
const SIGN := Color("C9A43A")
const RED := Color("B3352A")
const CANVAS := Color("7B6F4E")
const TYRE := Color("29242F")
const BOLT := Color("C2C8CC")

## Where things go on each class: [z of the face, bottom, top, half width, height of the lamps].
const FRONT := {
	"dune_buggy": [-1.84, 0.40, 0.98, 0.60, 0.86],
	"pickup_truck": [-2.66, 0.50, 1.26, 0.90, 1.04],
	"muscle_car": [-2.36, 0.22, 0.72, 0.84, 0.545],
}
## A flank to cover: [x, from z, to z, bottom, top], and a sheet at the back: [z, half width, bottom, top].
const FLANK := {
	"dune_buggy": [0.685, -0.50, 0.50, 0.40, 0.96],
	"pickup_truck": [0.985, -0.79, 0.60, 0.74, 1.33],
	"muscle_car": [0.945, -0.62, 0.66, 0.28, 0.80],
}
const BACK := {"dune_buggy": [1.50, 0.27, 0.56, 0.86], "pickup_truck": [2.47, 0.36, 0.90, 1.26], "muscle_car": [2.255, 0.55, 0.33, 0.45]}
## [middle, half width, from z, to z], and how far down its legs reach.
const RACK := {
	"dune_buggy": [Vector3(-0.385, 2.045, 0), 0.265, -0.24, 0.80, 0.075],
	"pickup_truck": [Vector3(0, 2.19, 0), 0.72, -0.34, 0.60, 0.09],
	"muscle_car": [Vector3(0, 1.505, 0), 0.60, -0.08, 0.80, 0.12],
}

static var _made: Dictionary[String, Mesh] = {}
static var _coat: ShaderMaterial


static func coat() -> ShaderMaterial:
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = PAINT
	return _coat


static func _mesh(key: String, draw: Callable) -> Mesh:
	if not _made.has(key):
		var kit := Shapes.new()
		draw.call(kit)
		_made[key] = null if kit.is_empty() else kit.mesh()
	return _made[key]


static func _piece(mesh: Mesh, title: String) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = title
	made.mesh = mesh
	made.material_override = coat()
	made.visibility_range_end = SEEN_FROM
	return made


# On a vehicle

## Puts a build on a vehicle and takes off whatever was there.
static func wear(craft: Node3D, build: int) -> void:
	if craft.is_in_group("aircraft"):
		Old.fit_kit(craft, Parts.at(build, "armor") != "", Parts.at(build, "roof") != "")
		return
	var hub := Old._hub_of(craft)
	if hub == null:
		return
	strip(craft)
	if build == 0:
		return
	var kind := String(craft.vehicle_class)
	var kit := Node3D.new()
	kit.name = String(KIT)
	hub.add_child(kit)
	for id in Parts.parts_of(build):
		if Parts.slot_of(id) == "tires":
			continue
		var mesh := _mesh("%s/%s" % [kind, id], _draw_on.bind(id, kind))
		if mesh:
			kit.add_child(_piece(mesh, id))
	var tires := Parts.at(build, "tires")
	if tires != "":
		for tyre: MeshInstance3D in craft.model._tyres:
			var size := tyre.mesh.get_aabb()
			var wheel := Vector2(size.end.y, size.size.x * 0.5)
			var on := _piece(_mesh("%s/%.3f/%.3f" % [tires, wheel.x, wheel.y], _draw_tires.bind(tires, wheel.x, wheel.y)), String(KIT))
			on.position.x = size.get_center().x
			tyre.add_child(on)


static func strip(craft: Node3D) -> void:
	var hub := Old._hub_of(craft)
	var worn: Array = [hub.get_node_or_null(KIT)] if hub else []
	for tyre: MeshInstance3D in craft.model._tyres:
		worn.append(tyre.get_node_or_null(KIT))
	for old: Node in worn:
		if old:
			old.get_parent().remove_child(old)
			old.free()


static func on(craft: Node3D, id: String) -> bool:
	var hub := Old._hub_of(craft)
	if Parts.slot_of(id) == "tires":
		return craft.model._tyres[0].get_node_or_null(KIT) != null
	return hub != null and hub.has_node("%s/%s" % [KIT, id])


static func _draw_on(kit: Shapes, id: String, kind: String) -> void:
	if kind == "dirt_bike":
		_draw_on_bike(kit, id)
		return
	match id:
		"push_bar": _push_bar(kit, FRONT[kind])
		"bull_bar": _bull_bar(kit, FRONT[kind])
		"ram_plow": _ram_plow(kit, FRONT[kind])
		"scrap_plates": _scrap_plates(kit, kind)
		"steel_plates": _steel_plates(kit, kind)
		"heavy_plates": _heavy_plates(kit, kind)
		"roof_rack": _roof_rack(kit, RACK[kind])
		"cargo_box": _cargo_box(kit, kind)
		"jerry_rack": _jerry_rack(kit, kind)
		"long_tank": _long_tank(kit, kind)
		"intake": _intake(kit, kind)
		"supercharger": _supercharger(kit, kind)
		"muffler": _muffler(kit, kind)


# Front

static func _bolts(kit: Shapes, at: Array, facing: Vector3, r := 0.014) -> void:
	for spot: Vector3 in at:
		kit.tube(spot - facing * 0.004, spot + facing * 0.011, r, BOLT, 6)


## Old water pipe and a plank of channel iron. It pushes wrecks out of the way.
static func _push_bar(kit: Shapes, f: Array) -> void:
	var z: float = f[0]
	var tall: float = f[2] - f[1]
	var half: float = f[3] * 0.62
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * half * 0.62, f[1] + tall * 0.46, z + 0.03), Vector3(0.085, tall * 0.92, 0.055), RUST, Basis(Vector3.BACK, side * 0.03), 0.008)
		kit.box(Vector3(side * half * 0.62, f[1] + tall * 0.24, z + 0.15), Vector3(0.07, 0.07, 0.24), RUST_OLD, Basis.IDENTITY, 0.006)
		kit.box(Vector3(side * half * 0.62, f[1] + tall * 0.62, z - 0.012), Vector3(0.095, tall * 0.28, 0.03), TYRE, Basis.IDENTITY, 0.008)
	kit.tube(Vector3(-half, f[1] + tall * 0.78, z), Vector3(half, f[1] + tall * 0.76, z), 0.032, RUST, 12)
	kit.tube(Vector3(-half * 0.94, f[1] + tall * 0.34, z), Vector3(half * 0.96, f[1] + tall * 0.35, z), 0.032, RUST_OLD, 12)


## Two hoops of thick tube in front of the lamps and a taller one between them, on a plate.
static func _bull_bar(kit: Shapes, f: Array) -> void:
	var z: float = f[0]
	var low: float = f[1]
	var high: float = f[2]
	var half: float = f[3]
	var r := 0.036 if half > 0.7 else 0.029
	var mid := half * 0.42
	kit.pipe([Vector3(-mid, low, z + 0.05), Vector3(-mid, high, z), Vector3(mid, high, z), Vector3(mid, low, z + 0.05)], r, DARK)
	for side: float in [-1.0, 1.0]:
		var crown := high - (high - low) * 0.16
		kit.pipe([Vector3(side * mid, crown, z + 0.01), Vector3(side * half * 0.97, crown, z + 0.06), Vector3(side * half, low + 0.06, z + 0.10), Vector3(side * mid, low + 0.03, z + 0.05)], r * 0.86, DARK)
		kit.tube(Vector3(side * mid, lerpf(low, high, 0.5), z + 0.02), Vector3(side * half * 0.985, lerpf(low, high, 0.44), z + 0.08), r * 0.6, DARK, 10)
		kit.box(Vector3(side * mid * 0.8, low + 0.08, z + 0.14), Vector3(0.07, 0.10, 0.24), BLACK, Basis.IDENTITY, 0.01)
	for share: float in [0.40, 0.70]:
		kit.tube(Vector3(-mid, lerpf(low, high, share), z + 0.02), Vector3(mid, lerpf(low, high, share), z + 0.02), r * 0.75, DARK, 12)
	# The skid plate under it takes the knocks.
	kit.box(Vector3(0, low + 0.01, z + 0.10), Vector3(half * 1.50, 0.018, 0.22), STEEL, Basis(Vector3.RIGHT, 0.62), 0.006)
	_bolts(kit, [Vector3(-half * 0.6, low + 0.04, z + 0.045), Vector3(half * 0.6, low + 0.04, z + 0.045)], Vector3(0, 0.58, -0.81))


## A blade like a snow plough's, folded in the middle, so that whatever it meets goes to the sides.
static func _ram_plow(kit: Shapes, f: Array) -> void:
	var z: float = f[0] + 0.02
	var low: float = f[1] - (0.16 if f[1] > 0.3 else 0.08)
	var high: float = lerpf(f[1], f[2], 0.72)
	var half: float = f[3] * 1.04
	var nose := 0.36
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		for i in 7:
			var t := i / 6.0
			var x := side * half * t
			var back := z - nose * (1.0 - t)
			var ring := PackedVector3Array()
			# The blade curls: it leans out at its foot and its crown.
			for k in 9:
				var h := k / 8.0
				ring.append(Vector3(x, lerpf(low, high - 0.10 * t, h), back + 0.13 * sin(h * PI) - 0.03 * h))
			for k in 9:
				var h := 1.0 - k / 8.0
				ring.append(Vector3(x, lerpf(low, high - 0.10 * t, h), back + 0.13 * sin(h * PI) - 0.03 * h + 0.022))
			rows.append(ring)
		kit.loft(rows, GUN)
		# A cutting edge bolted along the foot, and ribs behind.
		var foot := Vector3(side * half * 0.5, low + 0.03, z - nose * 0.5 - 0.016)
		var turn := Basis(Vector3.UP, side * -atan2(nose, half))
		kit.box(foot, Vector3(Vector2(half, nose).length() * 0.98, 0.085, 0.022), STEEL, turn, 0.005)
		for share: float in [0.2, 0.5, 0.8]:
			_bolts(kit, [Vector3(side * half * share, low + 0.035, z - nose * (1.0 - share) - 0.028)], turn * Vector3.FORWARD)
		for share: float in [0.45, 0.9]:
			kit.box(Vector3(side * half * share, lerpf(low, high, 0.46), z - nose * (1.0 - share) + 0.17), Vector3(0.022, (high - low) * 0.78, 0.09), DARK, Basis.IDENTITY, 0.004)
		kit.box(Vector3(side * half * 0.45, lerpf(low, high, 0.42), z + 0.14), Vector3(0.09, 0.10, 0.26), DARK, Basis.IDENTITY, 0.01)
		kit.tube(Vector3(side * half * 0.45, high - 0.10, z - 0.02), Vector3(side * half * 0.45, lerpf(low, high, 0.45), z + 0.24), 0.02, DARK, 8)
	kit.box(Vector3(0, lerpf(low, high, 0.5), z - nose + 0.075), Vector3(0.05, (high - low) * 0.96, 0.05), STEEL, Basis(Vector3.UP, PI * 0.25), 0.006)
	# What is left of its warning paint.
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var share := 0.34 + i * 0.22
			kit.box(Vector3(side * half * share, high - 0.055 - 0.10 * share, z - nose * (1.0 - share) + 0.012), Vector3(0.10, 0.055, 0.02), SIGN if i % 2 == 0 else BLACK, Basis(Vector3.UP, side * -atan2(nose, half)), 0.0)


# Armor

static func _plate(kit: Shapes, at: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY, bolts := true) -> void:
	kit.box(at, size, color, turn, minf(0.006, size[size.min_axis_index()] * 0.4))
	if not bolts:
		return
	var thin := size.min_axis_index()
	var facing := turn * (Vector3.RIGHT * signf(at.x) if thin == 0 else Vector3.BACK if at.z > 0.0 else Vector3.FORWARD)
	var half := size * 0.5
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			var corner := Vector3(0, a * (half.y - 0.035), b * (half.z - 0.04)) if thin == 0 else Vector3(a * (half.x - 0.04), b * (half.y - 0.035), 0)
			_bolts(kit, [at + turn * corner + facing * half[thin]], facing)


## Whatever sheet there was: a piece of a fence, a road sign, a green door.
static func _scrap_plates(kit: Shapes, kind: String) -> void:
	var f: Array = FLANK[kind]
	var long: float = f[2] - f[1]
	var tall: float = f[4] - f[3]
	for side: float in [-1.0, 1.0]:
		var x: float = side * f[0]
		var flip := side > 0.0
		_plate(kit, Vector3(x, f[3] + tall * 0.44, lerpf(f[1], f[2], 0.27)), Vector3(0.012, tall * 0.84, long * 0.52), RUST if flip else PAINTED, Basis(Vector3.RIGHT, 0.03))
		_plate(kit, Vector3(x + side * 0.014, f[3] + tall * 0.55, lerpf(f[1], f[2], 0.72)), Vector3(0.012, tall * 0.74, long * 0.50), PAINTED if flip else RUST_OLD, Basis(Vector3.RIGHT, -0.05))
		_plate(kit, Vector3(x + side * 0.028, f[3] + tall * 0.66, lerpf(f[1], f[2], 0.50)), Vector3(0.010, tall * 0.34, tall * 0.50), SIGN if flip else STEEL, Basis(Vector3.RIGHT, 0.12 * side))
		# Ribs of a corrugated sheet along the foot.
		for i in 7:
			kit.tube(Vector3(x + side * 0.006, f[3] + tall * 0.02, lerpf(f[1], f[2], 0.08 + i * 0.045)), Vector3(x + side * 0.006, f[3] + tall * 0.24, lerpf(f[1], f[2], 0.08 + i * 0.045)), 0.012, RUST_OLD, 6)
	var b: Array = BACK[kind]
	_plate(kit, Vector3(0.02, lerpf(b[2], b[3], 0.5), b[0]), Vector3(b[1] * 1.9, b[3] - b[2], 0.012), RUST, Basis(Vector3.BACK, 0.03))


## Sheets cut to fit, with a lighter strip welded over the seam.
static func _steel_plates(kit: Shapes, kind: String) -> void:
	var f: Array = FLANK[kind]
	var long: float = f[2] - f[1]
	var tall: float = f[4] - f[3]
	for side: float in [-1.0, 1.0]:
		var x: float = side * f[0]
		for part: float in [0.255, 0.745]:
			_plate(kit, Vector3(x, f[3] + tall * 0.5, lerpf(f[1], f[2], part)), Vector3(0.016, tall, long * 0.48), GUN)
		kit.box(Vector3(x + side * 0.012, f[3] + tall * 0.5, lerpf(f[1], f[2], 0.5)), Vector3(0.014, tall * 0.96, 0.06), STEEL, Basis.IDENTITY, 0.004)
		kit.box(Vector3(x + side * 0.012, f[4] - 0.03, lerpf(f[1], f[2], 0.5)), Vector3(0.020, 0.045, long * 0.97), STEEL, Basis.IDENTITY, 0.005)
	var b: Array = BACK[kind]
	_plate(kit, Vector3(0, lerpf(b[2], b[3], 0.5), b[0]), Vector3(b[1] * 2.0, b[3] - b[2], 0.016), GUN)


## Thick plate with cut corners in two layers, a lip that covers the sill, and slats at the back.
static func _heavy_plates(kit: Shapes, kind: String) -> void:
	var f: Array = FLANK[kind]
	var long: float = f[2] - f[1]
	var tall: float = f[4] - f[3]
	for side: float in [-1.0, 1.0]:
		var x: float = side * (f[0] + 0.008)
		var cut := tall * 0.2
		var face := PackedVector3Array()
		for spot: Vector2 in [Vector2(f[1] + cut, f[3]), Vector2(f[2] - cut, f[3]), Vector2(f[2], f[3] + cut), Vector2(f[2], f[4] - cut * 0.5), Vector2(f[2] - cut * 0.5, f[4] + 0.03), Vector2(f[1] + cut, f[4] + 0.03), Vector2(f[1], f[4] - cut), Vector2(f[1], f[3] + cut)]:
			face.append(Vector3(x, spot.y, spot.x))
		_slab(kit, face, Vector3(side * 0.034, 0, 0), DARK)
		for part: float in [0.28, 0.72]:
			_plate(kit, Vector3(x + side * 0.046, f[3] + tall * 0.5, lerpf(f[1], f[2], part)), Vector3(0.024, tall * 0.62, long * 0.36), GUN)
		kit.box(Vector3(x + side * 0.030, f[3] - 0.005, lerpf(f[1], f[2], 0.5)), Vector3(0.07, 0.05, long * 0.72), STEEL, Basis.IDENTITY, 0.01)
		for i in 5:
			_bolts(kit, [Vector3(x + side * 0.034, f[4] - 0.015, lerpf(f[1], f[2], 0.16 + i * 0.17))], Vector3.RIGHT * side, 0.016)
	var b: Array = BACK[kind]
	_plate(kit, Vector3(0, lerpf(b[2], b[3], 0.5), b[0] + 0.01), Vector3(b[1] * 2.1, b[3] - b[2] + 0.03, 0.03), DARK)
	for i in 3:
		kit.box(Vector3(0, lerpf(b[2], b[3], 0.22 + i * 0.28), b[0] + 0.035), Vector3(b[1] * 1.7, 0.022, 0.022), STEEL, Basis.IDENTITY, 0.004)


## A flat outline with a thickness.
static func _slab(kit: Shapes, face: PackedVector3Array, thick: Vector3, color: Color) -> void:
	var middle := Shapes._middle(face)
	for i in face.size():
		var a := face[i]
		var b := face[(i + 1) % face.size()]
		kit._tri(middle + thick, a + thick, b + thick, thick.normalized(), color)
		kit._tri(middle, a, b, -thick.normalized(), color)
		kit.quad(a, b, b + thick, a + thick, (a + b) * 0.5 - middle, color)


# Cargo

static func _roof_rack(kit: Shapes, r: Array) -> void:
	_rack_frame(kit, r[0], r[1], r[2], r[3], r[4], BLACK)


static func _rack_frame(kit: Shapes, at: Vector3, half: float, from: float, to: float, legs: float, color: Color) -> void:
	var edge := 0.085
	for y: float in [0.0, edge]:
		kit.pipe([at + Vector3(-half, y, from), at + Vector3(half, y, from), at + Vector3(half, y, to), at + Vector3(-half, y, to)], 0.014 if y > 0.0 else 0.017, color, true, 8)
	var bars := maxi(3, roundi((to - from) / 0.15))
	for i in range(1, bars):
		var z := lerpf(from, to, float(i) / bars)
		kit.box(at + Vector3(0, 0, z), Vector3(half * 2.0, 0.014, 0.040), STEEL, Basis.IDENTITY, 0.004)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var z := lerpf(from + 0.04, to - 0.04, i / 3.0)
			kit.tube(at + Vector3(side * half, 0, z), at + Vector3(side * half, edge, z), 0.009, color, 6)
		for z: float in [from + 0.12, to - 0.12]:
			kit.box(at + Vector3(side * (half - 0.03), -legs * 0.5, z), Vector3(0.035, legs, 0.06), color, Basis.IDENTITY, 0.006)
		kit.tube(at + Vector3(side * half * 0.5, 0, from), at + Vector3(side * half * 0.5, edge, from), 0.009, color, 6)


## A hard case for a roof, and for the pickup two lockers along the rails of its bed, under the gun.
static func _cargo_box(kit: Shapes, kind: String) -> void:
	match kind:
		"pickup_truck":
			for side: float in [-1.0, 1.0]:
				_locker(kit, Vector3(side * 0.845, 1.49, 1.84), Vector3(0.27, 0.23, 0.98), side)
		"muscle_car":
			_case(kit, Vector3(0, 1.545, 0.34), 0.46, 0.60)
		_:
			_case(kit, Vector3(-0.385, 2.10, 0.26), 0.25, 0.48)


static func _case(kit: Shapes, at: Vector3, half: float, deep: float) -> void:
	var into := Transform3D(Basis.IDENTITY, at)
	kit.shell(into, [[-deep, half * 0.86, 0.045, -0.02], [-deep * 0.93, half * 0.97, 0.10, 0.0], [-deep * 0.55, half, 0.135, 0.02], [deep * 0.80, half, 0.145, 0.025], [deep * 0.97, half * 0.97, 0.125, 0.015], [deep, half * 0.90, 0.10, 0.0]], DARK, 6.0)
	kit.box(at + Vector3(0, -0.005, 0), Vector3(half * 2.02, 0.022, deep * 1.9), BLACK, Basis.IDENTITY, 0.006)
	for side: float in [-1.0, 1.0]:
		for z: float in [-deep * 0.45, deep * 0.5]:
			kit.box(at + Vector3(side * half * 1.0, 0.0, z), Vector3(0.025, 0.07, 0.06), STEEL, Basis.IDENTITY, 0.006)
			kit.box(at + Vector3(side * half * 0.8, -0.15, z), Vector3(0.05, 0.08, 0.07), BLACK, Basis.IDENTITY, 0.006)
	for z: float in [-deep * 0.35, deep * 0.45]:
		kit.box(at + Vector3(0, 0.162, z), Vector3(half * 1.55, 0.008, 0.045), CANVAS, Basis.IDENTITY, 0.0)


static func _locker(kit: Shapes, at: Vector3, size: Vector3, side: float) -> void:
	kit.box(at, size, GUN, Basis.IDENTITY, 0.014)
	kit.box(at + Vector3(0, size.y * 0.5, 0), Vector3(size.x + 0.025, 0.028, size.z + 0.02), STEEL, Basis.IDENTITY, 0.008)
	for z: float in [-size.z * 0.3, size.z * 0.3]:
		kit.box(at + Vector3(side * size.x * 0.5, size.y * 0.30, z), Vector3(0.018, 0.075, 0.055), BLACK, Basis.IDENTITY, 0.005)
	for z: float in [-size.z * 0.42, 0.0, size.z * 0.42]:
		kit.box(at + Vector3(side * (size.x * 0.5 + 0.003), -0.01, z), Vector3(0.010, size.y * 0.9, 0.025), DARK, Basis.IDENTITY, 0.0)


# Fuel

static func _can(kit: Shapes, at: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var into := Transform3D(turn, at)
	kit.shell(into * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), [[0.0, 0.155, 0.070], [0.02, 0.172, 0.082], [0.36, 0.172, 0.082], [0.42, 0.140, 0.070], [0.44, 0.110, 0.050]], color, 7.0)
	for x: float in [-0.05, 0.0, 0.05]:
		kit.tube(into * Vector3(x - 0.02, 0.475, -0.05), into * Vector3(x - 0.02, 0.475, 0.05), 0.010, color, 6)
	kit.tube(into * Vector3(0.11, 0.41, 0), into * Vector3(0.145, 0.475, 0), 0.026, BLACK, 10)
	for face: float in [-1.0, 1.0]:
		kit.box(into * Vector3(0, 0.19, face * 0.083), Vector3(0.24, 0.030, 0.010), color.darkened(0.25), turn * Basis(Vector3.BACK, 0.72), 0.0)
		kit.box(into * Vector3(0, 0.19, face * 0.083), Vector3(0.24, 0.030, 0.010), color.darkened(0.25), turn * Basis(Vector3.BACK, -0.72), 0.0)


static func _can_bracket(kit: Shapes, at: Vector3, color: Color) -> void:
	_can(kit, at, color)
	kit.box(at + Vector3(0, -0.008, 0), Vector3(0.40, 0.022, 0.22), BLACK, Basis.IDENTITY, 0.005)
	for x: float in [-0.19, 0.19]:
		kit.box(at + Vector3(x, 0.10, 0), Vector3(0.016, 0.22, 0.21), BLACK, Basis.IDENTITY, 0.004)
	kit.box(at + Vector3(0, 0.27, 0.088), Vector3(0.40, 0.030, 0.008), CANVAS, Basis.IDENTITY, 0.0)
	kit.box(at + Vector3(0, 0.12, -0.13), Vector3(0.10, 0.10, 0.10), BLACK, Basis.IDENTITY, 0.005)


static func _jerry_rack(kit: Shapes, kind: String) -> void:
	match kind:
		"pickup_truck":
			for side: float in [-1.0, 1.0]:
				_can_bracket(kit, Vector3(side * 0.59, 0.80, 2.60), RED if side < 0.0 else PAINTED)
		"muscle_car":
			_can_bracket(kit, Vector3(0, 0.50, 2.37), RED)
		_:
			_can_bracket(kit, Vector3(0, 0.56, 1.66), RED)


static func _drum(kit: Shapes, at: Vector3, half: float, r: float, along_z := false) -> void:
	var frame := kit.frame
	kit.frame = frame * Transform3D(Basis(Vector3.UP, PI * 0.5) if along_z else Basis.IDENTITY, at)
	kit.turned(Vector3.ZERO, [[-half, r * 0.35], [-half * 0.985, r * 0.72], [-half * 0.93, r * 0.94], [-half * 0.86, r], [half * 0.86, r], [half * 0.93, r * 0.94], [half * 0.985, r * 0.72], [half, r * 0.35]], STEEL, 24)
	for x: float in [-half * 0.55, half * 0.55]:
		kit.turned(Vector3(x, 0, 0), [[-0.022, r + 0.004], [-0.022, r + 0.010], [0.022, r + 0.010], [0.022, r + 0.004]], BLACK, 24)
	kit.tube(Vector3(half * 0.2, r * 0.9, 0), Vector3(half * 0.2, r + 0.045, 0), 0.034, RED, 12)
	kit.frame = frame


static func _long_tank(kit: Shapes, kind: String) -> void:
	match kind:
		"pickup_truck":
			# A saddle tank on each side, under the doors.
			for side: float in [-1.0, 1.0]:
				_drum(kit, Vector3(side * 0.80, 0.53, -0.04), 0.52, 0.135, true)
				for z: float in [-0.30, 0.24]:
					kit.box(Vector3(side * 0.62, 0.62, z), Vector3(0.36, 0.045, 0.05), BLACK, Basis.IDENTITY, 0.005)
		"muscle_car":
			_drum(kit, Vector3(0, 1.12, 1.90), 0.44, 0.115)
			for x: float in [-0.25, 0.25]:
				kit.box(Vector3(x, 1.00, 1.90), Vector3(0.05, 0.10, 0.20), BLACK, Basis.IDENTITY, 0.005)
		_:
			_drum(kit, Vector3(0, 1.00, 1.76), 0.46, 0.125)
			for x: float in [-0.26, 0.26]:
				kit.tube(Vector3(x, 0.72, 1.44), Vector3(x, 0.90, 1.72), 0.022, BLACK, 8)
				kit.tube(Vector3(x, 1.02, 1.42), Vector3(x, 1.00, 1.66), 0.018, BLACK, 8)


# Engine

static func _filter(kit: Shapes, at: Vector3, r: float, tall: float) -> void:
	kit.frame = Transform3D(Basis(Vector3.BACK, PI * 0.5), at)
	kit.turned(Vector3.ZERO, [[0.0, r * 0.9], [0.012, r], [tall * 0.86, r * 0.94], [tall, r * 0.86]], RED, 20)
	for i in 5:
		kit.turned(Vector3(tall * (0.14 + 0.15 * i), 0, 0), [[-0.007, r * 1.01], [0.0, r * 1.05], [0.007, r * 1.01]], RED.darkened(0.3), 20)
	kit.turned(Vector3(tall, 0, 0), [[-0.01, r * 0.94], [0.014, r * 0.9], [0.022, r * 0.5]], STEEL, 20)
	kit.frame = Transform3D.IDENTITY


static func _intake(kit: Shapes, kind: String) -> void:
	match kind:
		"pickup_truck":
			# A snorkel: out of the fender and up beside the windshield.
			kit.box(Vector3(0.945, 1.24, -1.20), Vector3(0.06, 0.15, 0.30), BLACK, Basis.IDENTITY, 0.02)
			kit.pipe([Vector3(0.96, 1.24, -1.18), Vector3(0.985, 1.36, -0.92), Vector3(0.855, 2.06, -0.46), Vector3(0.845, 2.24, -0.42)], 0.038, BLACK)
			kit.box(Vector3(0.845, 2.27, -0.45), Vector3(0.10, 0.11, 0.15), BLACK, Basis.IDENTITY, 0.02)
			for i in 3:
				kit.box(Vector3(0.845, 2.245 + i * 0.026, -0.528), Vector3(0.075, 0.009, 0.008), STEEL, Basis.IDENTITY, 0.0)
		"muscle_car":
			# A taller scoop over the old one, with a mesh in its mouth.
			kit.shell(Transform3D.IDENTITY, [[-1.47, 0.27, 0.055, 0.955], [-1.42, 0.30, 0.085, 0.965], [-1.05, 0.29, 0.078, 0.965], [-0.78, 0.23, 0.030, 0.935]], BLACK, 5.0)
			kit.box(Vector3(0, 0.985, -1.468), Vector3(0.45, 0.070, 0.010), STEEL, Basis.IDENTITY, 0.0)
			for i in 5:
				kit.box(Vector3(-0.18 + i * 0.09, 0.985, -1.475), Vector3(0.012, 0.070, 0.008), BLACK, Basis.IDENTITY, 0.0)
			for side: float in [-1.0, 1.0]:
				_bolts(kit, [Vector3(side * 0.24, 1.030, -1.30), Vector3(side * 0.24, 1.022, -0.95)], Vector3.UP)
		_:
			for side: float in [-1.0, 1.0]:
				kit.pipe([Vector3(side * 0.30, 0.86, 1.34), Vector3(side * 0.60, 0.98, 1.30), Vector3(side * 0.66, 1.22, 1.22)], 0.030, BLACK)
				_filter(kit, Vector3(side * 0.66, 1.21, 1.22), 0.070, 0.15)


## Ribbed case, a belt in front of it and a scoop with three throats on top.
static func _blower(kit: Shapes, at: Vector3, size := 1.0) -> void:
	kit.frame = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	kit.box(Vector3(0, 0.035, 0), Vector3(0.30, 0.07, 0.50), DARK, Basis.IDENTITY, 0.01)
	kit.shell(Transform3D.IDENTITY, [[-0.25, 0.135, 0.085, 0.155], [-0.235, 0.155, 0.10, 0.155], [0.235, 0.155, 0.10, 0.155], [0.25, 0.135, 0.085, 0.155]], STEEL, 3.0)
	for i in 8:
		kit.box(Vector3(0, 0.155, -0.20 + i * 0.057), Vector3(0.325, 0.19, 0.012), STEEL, Basis.IDENTITY, 0.004)
	# Pulleys and belt.
	for wheel: Array in [[Vector3(0, 0.155, -0.305), 0.075], [Vector3(0, -0.02, -0.305), 0.10]]:
		kit.frame = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * size), at + (wheel[0] as Vector3) * size)
		kit.turned(Vector3.ZERO, [[-0.035, 0.02], [-0.032, wheel[1]], [0.032, wheel[1]], [0.035, 0.02]], GUN, 20)
	kit.frame = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.088, 0.065, -0.305), Vector3(0.010, 0.20, 0.055), BLACK, Basis(Vector3.BACK, side * 0.13), 0.0)
	kit.box(Vector3(0, 0.235, -0.305), Vector3(0.10, 0.010, 0.055), BLACK, Basis.IDENTITY, 0.0)
	# The scoop.
	kit.box(Vector3(0, 0.275, 0.0), Vector3(0.26, 0.05, 0.34), GUN, Basis.IDENTITY, 0.01)
	kit.shell(Transform3D.IDENTITY, [[-0.20, 0.17, 0.060, 0.365], [-0.17, 0.175, 0.066, 0.365], [0.08, 0.165, 0.058, 0.355], [0.19, 0.12, 0.030, 0.325]], STEEL, 4.5)
	for x: float in [-0.105, 0.0, 0.105]:
		kit.disc(Vector3(x, 0.366, -0.2035), Vector3.FORWARD, 0.044, BLACK, 18)
		kit.box(Vector3(x, 0.366, -0.206), Vector3(0.082, 0.007, 0.006), SIGN, Basis.IDENTITY, 0.0)
	kit.frame = Transform3D.IDENTITY


static func _supercharger(kit: Shapes, kind: String) -> void:
	match kind:
		"pickup_truck":
			_blower(kit, Vector3(0, 1.335, -1.52), 0.95)
		"muscle_car":
			_blower(kit, Vector3(0, 0.915, -1.14), 0.92)
		_:
			# The engine is in the back, so it sits at the corner of that, on a bracket.
			_blower(kit, Vector3(0.50, 0.98, 1.28), 0.62)
			kit.box(Vector3(0.44, 0.94, 1.28), Vector3(0.26, 0.05, 0.34), BLACK, Basis.IDENTITY, 0.008)
			kit.pipe([Vector3(0.50, 1.05, 1.44), Vector3(0.46, 0.98, 1.54), Vector3(0.30, 0.80, 1.44)], 0.032, GUN)


# Exhaust

static func _muffler(kit: Shapes, kind: String) -> void:
	var can := func(at: Vector3, wide: float, tall: float, long: float) -> void:
		kit.shell(Transform3D(Basis.IDENTITY, at), [[-long, wide * 0.45, tall * 0.45], [-long * 0.90, wide * 0.92, tall * 0.92], [-long * 0.84, wide, tall], [long * 0.84, wide, tall], [long * 0.90, wide * 0.92, tall * 0.92], [long, wide * 0.45, tall * 0.45]], GUN, 2.4)
		for z: float in [-long * 0.5, long * 0.5]:
			kit.shell(Transform3D(Basis.IDENTITY, at + Vector3(0, 0, z)), [[-0.014, wide + 0.006, tall + 0.006], [0.014, wide + 0.006, tall + 0.006]], BLACK, 2.4)
	match kind:
		"pickup_truck":
			can.call(Vector3(0.66, 0.50, 2.20), 0.115, 0.105, 0.30)
		"muscle_car":
			for side: float in [-1.0, 1.0]:
				can.call(Vector3(side * 0.50, 0.262, 1.98), 0.145, 0.072, 0.26)
		_:
			can.call(Vector3(0.30, 0.41, 1.42), 0.085, 0.085, 0.20)


# Tires

## `r` is the radius of the tyre and `half` half its width.
static func _draw_tires(kit: Shapes, id: String, r: float, half: float) -> void:
	match id:
		"mud_tires":
			var lugs := 15 if half > 0.08 else 22
			var deep := minf(0.036, half * 0.34)
			for i in lugs:
				for side: float in [-1.0, 1.0]:
					var turn := Basis(Vector3.RIGHT, TAU * (i + (0.5 if side > 0.0 else 0.0)) / lugs)
					var size := Vector3(half * 1.02, deep, TAU * r / lugs * 0.40)
					kit.box(turn * Vector3(side * half * 0.56, r + 0.008, 0), size, TYRE, turn * Basis(Vector3.UP, side * 0.42), 0.004)
					# They reach down over the shoulder.
					kit.box(turn * Vector3(side * half * 1.00, r * (0.93 if half > 0.08 else 0.97), 0), Vector3(deep * 0.72, r * (0.19 if half > 0.08 else 0.10), size.z * 0.9), TYRE, turn, 0.003)
		"chains":
			var links := 10
			for side: float in [-1.0, 1.0]:
				var ring: Array[Vector3] = []
				for i in 20:
					ring.append(Basis(Vector3.RIGHT, TAU * i / 20.0) * Vector3(side * half * 1.05, r * 0.80, 0))
				kit.pipe(ring, 0.010, STEEL, true, 6)
			for i in links:
				var turn := Basis(Vector3.RIGHT, TAU * i / links)
				var path: Array[Vector3] = [turn * Vector3(-half * 1.05, r * 0.80, 0), turn * Vector3(-half * 1.02, r * 1.005, 0.01), turn * Vector3(half * 1.02, r * 1.005, -0.01), turn * Vector3(half * 1.05, r * 0.80, 0)]
				kit.pipe(path, 0.011, STEEL, false, 6)
				for k in 4:
					kit.box(turn * Vector3(half * (-0.72 + k * 0.48), r + 0.006, 0), Vector3(0.036, 0.022, 0.030), GUN, turn * Basis(Vector3.UP, 0.5 if k % 2 == 0 else -0.5), 0.004)
		"run_flats":
			# A hard band in each sidewall, held by a ring of bolts.
			for side: float in [-1.0, 1.0]:
				_band(kit, Vector3(side * half * 1.0, 0, 0), [[-0.016, r * 0.70], [-0.012, r * 0.90], [0.0, r * 0.915], [0.014, r * 0.88], [0.014, r * 0.72], [0.0, r * 0.69]], GUN)
				for i in 12:
					var turn := Basis(Vector3.RIGHT, TAU * i / 12.0)
					_bolts(kit, [turn * Vector3(side * (half + 0.012), r * 0.80, 0)], Vector3.RIGHT * side, 0.011)


## A ring around the axle, open in the middle.
static func _band(kit: Shapes, at: Vector3, profile: Array, color: Color) -> void:
	var rows: Array[PackedVector3Array] = []
	for stop: Array in profile:
		rows.append(Shapes.outline(at + Vector3(stop[0], 0, 0), Vector3.UP, Vector3.BACK, Vector2.ONE * stop[1], 2.0, 30))
	kit.loft(rows, color, false, true)


# The dirt bike, which has its own ideas of where things go

static func _draw_on_bike(kit: Shapes, id: String) -> void:
	match id:
		"crash_bars":
			for side: float in [-1.0, 1.0]:
				kit.pipe([Vector3(side * 0.05, 0.74, -0.35), Vector3(side * 0.25, 0.66, -0.31), Vector3(side * 0.29, 0.50, -0.22), Vector3(side * 0.24, 0.37, -0.12), Vector3(side * 0.09, 0.345, -0.06)], 0.015, STEEL)
				kit.tube(Vector3(side * 0.275, 0.49, -0.225), Vector3(side * 0.285, 0.59, -0.27), 0.021, SIGN, 12)
		"scrap_plates", "steel_plates":
			var tone := RUST if id == "scrap_plates" else GUN
			kit.box(Vector3(0, 0.285, -0.06), Vector3(0.27, 0.014, 0.44), tone, Basis.IDENTITY, 0.004)
			kit.box(Vector3(0, 0.375, -0.335), Vector3(0.25, 0.014, 0.20), tone, Basis(Vector3.RIGHT, 0.95), 0.004)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(side * 0.150, 0.40, 0.0), Vector3(0.012, 0.19, 0.30), tone, Basis(Vector3.BACK, side * -0.10), 0.004)
				kit.box(Vector3(side * 0.192, 0.88, -0.27), Vector3(0.010, 0.17, 0.30), PAINTED if id == "scrap_plates" and side > 0.0 else tone, Basis(Vector3.RIGHT, -0.15), 0.003)
				_bolts(kit, [Vector3(side * 0.158, 0.46, 0.11), Vector3(side * 0.158, 0.46, -0.11), Vector3(side * 0.198, 0.90, -0.38), Vector3(side * 0.198, 0.90, -0.17)], Vector3.RIGHT * side, 0.010)
		"roof_rack":
			kit.tube(Vector3(-0.24, 0.955, 0.70), Vector3(0.24, 0.955, 0.70), 0.012, STEEL, 8)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(side * 0.305, 0.80, 0.70), Vector3(0.15, 0.27, 0.36), DARK, Basis.IDENTITY, 0.022)
				kit.box(Vector3(side * 0.305, 0.945, 0.70), Vector3(0.165, 0.032, 0.375), STEEL, Basis.IDENTITY, 0.012)
				for z: float in [0.60, 0.80]:
					kit.box(Vector3(side * 0.384, 0.90, z), Vector3(0.014, 0.10, 0.028), SIGN, Basis.IDENTITY, 0.004)
		"jerry_rack":
			kit.frame = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3.ONE * 0.62), Vector3(0.145, 1.055, 0.84))
			_can(kit, Vector3.ZERO, RED)
			kit.frame = Transform3D.IDENTITY
			for z: float in [0.76, 0.92]:
				kit.box(Vector3(0, 1.00, z), Vector3(0.22, 0.014, 0.024), BLACK, Basis.IDENTITY, 0.003)
				kit.box(Vector3(0, 1.110, z), Vector3(0.20, 0.006, 0.020), CANVAS, Basis.IDENTITY, 0.0)
		"long_tank":
			# Two cells that hang over the tank, in front of the knees.
			for side: float in [-1.0, 1.0]:
				kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * 0.185, 0.90, 0)), [[-0.40, 0.030, 0.06], [-0.36, 0.050, 0.11], [-0.14, 0.055, 0.13], [-0.06, 0.035, 0.10], [-0.04, 0.020, 0.07]], DARK, 3.6)
				kit.tube(Vector3(side * 0.19, 1.01, -0.27), Vector3(side * 0.19, 1.050, -0.27), 0.026, RED, 12)
				kit.box(Vector3(side * 0.10, 1.045, -0.20), Vector3(0.20, 0.010, 0.035), CANVAS, Basis(Vector3.BACK, side * -0.42), 0.0)
		"intake":
			kit.pipe([Vector3(-0.03, 0.66, 0.06), Vector3(-0.16, 0.66, 0.12), Vector3(-0.185, 0.66, 0.22)], 0.024, BLACK)
			kit.frame = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-0.185, 0.66, 0.20))
			kit.turned(Vector3.ZERO, [[0.0, 0.048], [0.012, 0.056], [0.13, 0.050], [0.14, 0.044]], RED, 18)
			kit.turned(Vector3(0.14, 0, 0), [[-0.01, 0.048], [0.012, 0.045], [0.018, 0.02]], STEEL, 18)
			kit.frame = Transform3D.IDENTITY
		"muffler":
			kit.shell(Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.160, 0.765, 0.44)), [[-0.04, 0.030, 0.032], [0.0, 0.062, 0.078], [0.40, 0.062, 0.078], [0.45, 0.040, 0.044], [0.452, 0.020, 0.022]], GUN, 2.6)
			for z: float in [0.08, 0.32]:
				kit.shell(Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.160, 0.765, 0.44)), [[z - 0.012, 0.067, 0.083], [z + 0.012, 0.067, 0.083]], BLACK, 2.6)


# Lying about

static func loose(id: String) -> Mesh:
	return _mesh("loose/" + id, _draw_loose.bind(id))


static func make(id: String) -> MeshInstance3D:
	return _piece(loose(id), id)


## How tall and how wide one is, and how far each hand is from its middle.
static func size_of(id: String) -> Vector3:
	return loose(id).get_aabb().size


static func grips_of(id: String) -> float:
	return clampf(size_of(id).x * 0.5 - 0.02, 0.14, 0.30)


static func _draw_loose(kit: Shapes, id: String) -> void:
	match id:
		"push_bar":
			_push_bar(kit, [0.0, 0.0, 0.52, 0.86, 0.3])
		"bull_bar":
			_bull_bar(kit, [-0.05, 0.03, 0.60, 0.68, 0.3])
		"ram_plow":
			_ram_plow(kit, [0.05, 0.08, 0.62, 0.66, 0.3])
		"crash_bars":
			kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, -0.33, 0.2))
			_draw_on_bike(kit, id)
			kit.frame = Transform3D.IDENTITY
		"scrap_plates", "steel_plates", "heavy_plates":
			var tones: Array = {"scrap_plates": [RUST, PAINTED, SIGN], "steel_plates": [GUN, GUN, STEEL], "heavy_plates": [DARK, DARK, GUN]}[id]
			var thick := 0.034 if id == "heavy_plates" else 0.018
			for i in 3:
				kit.box(Vector3([0.0, 0.03, -0.02][i], 0.25 - i * 0.012, (i - 1) * thick * 1.25), Vector3(0.74 - i * 0.05, 0.50 - i * 0.024, thick), tones[i], Basis(Vector3.BACK, [0.0, 0.02, -0.015][i]), 0.006)
			for x: float in [-0.2, 0.2]:
				kit.box(Vector3(x, 0.25, 0), Vector3(0.040, 0.515, thick * 4.4), CANVAS, Basis.IDENTITY, 0.004)
			for x: float in [-0.31, 0.31]:
				_bolts(kit, [Vector3(x, 0.42, thick * 1.8), Vector3(x, 0.07, thick * 1.8)], Vector3.BACK)
		"roof_rack":
			_rack_frame(kit, Vector3(0, 0.05, 0), 0.44, -0.30, 0.30, 0.05, BLACK)
		"cargo_box":
			_case(kit, Vector3(0, 0.19, 0), 0.42, 0.30)
		"jerry_rack":
			for side: float in [-1.0, 1.0]:
				_can_bracket(kit, Vector3(side * 0.205, 0.02, 0), RED if side < 0.0 else PAINTED)
		"long_tank":
			_drum(kit, Vector3(0, 0.16, 0), 0.46, 0.145)
			for x: float in [-0.26, 0.26]:
				kit.box(Vector3(x, 0.022, 0), Vector3(0.05, 0.044, 0.24), BLACK, Basis.IDENTITY, 0.005)
		"intake":
			kit.pipe([Vector3(-0.24, 0.08, 0.0), Vector3(0.05, 0.08, 0.02), Vector3(0.20, 0.08, -0.02), Vector3(0.20, 0.20, -0.02)], 0.042, BLACK)
			_filter(kit, Vector3(0.20, 0.19, -0.02), 0.085, 0.17)
			kit.turned(Vector3(-0.24, 0.08, 0), [[-0.015, 0.05], [-0.01, 0.056], [0.02, 0.056], [0.025, 0.05]], STEEL, 18)
		"supercharger":
			_blower(kit, Vector3(0, 0.10, 0.03), 0.95)
		"mud_tires", "run_flats":
			for i in 2:
				kit.frame = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.13 + i * 0.25, 0))
				kit.turned(Vector3.ZERO, [[-0.085, 0.20], [-0.115, 0.26], [-0.108, 0.32], [-0.08, 0.345], [0.08, 0.345], [0.108, 0.32], [0.115, 0.26], [0.085, 0.20], [-0.085, 0.20]], TYRE, 30)
				_draw_tires(kit, id, 0.345, 0.115)
			kit.frame = Transform3D.IDENTITY
			kit.box(Vector3(0, 0.255, 0.372), Vector3(0.05, 0.50, 0.008), CANVAS, Basis.IDENTITY, 0.0)
		"chains":
			# Coiled up in a crate.
			kit.box(Vector3(0, 0.02, 0), Vector3(0.46, 0.03, 0.32), CANVAS, Basis.IDENTITY, 0.004)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(0, 0.11, side * 0.155), Vector3(0.46, 0.17, 0.016), CANVAS, Basis.IDENTITY, 0.004)
				kit.box(Vector3(side * 0.225, 0.11, 0), Vector3(0.016, 0.17, 0.30), CANVAS, Basis.IDENTITY, 0.004)
			for k in 4:
				var ring: Array[Vector3] = []
				for i in 16:
					ring.append(Vector3(cos(TAU * i / 16.0) * (0.19 - k * 0.022), 0.09 + k * 0.032 + 0.008 * (i % 2), sin(TAU * i / 16.0) * (0.125 - k * 0.014)))
				kit.pipe(ring, 0.014, STEEL if k % 2 == 0 else GUN, true, 6)
		"muffler":
			kit.shell(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.12, 0)), [[-0.30, 0.035, 0.035], [-0.24, 0.04, 0.04], [-0.22, 0.12, 0.10], [0.22, 0.12, 0.10], [0.24, 0.04, 0.04], [0.30, 0.035, 0.035]], GUN, 2.4)
			for x: float in [-0.12, 0.12]:
				kit.shell(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.12, 0)), [[-0.014, 0.126, 0.106], [0.014, 0.126, 0.106]], BLACK, 2.4)
