extends RefCounted
## What the bodies of all animals share: the one paint they wear, and how a leg is bent. The wild ones
## are drawn by wild_body.gd, the dogs by dog_body.gd, the birds by bird_body.gd, and the crows here.

const Kit := preload("res://scripts/map_kit.gd")
const Wild := preload("res://scripts/wildlife/wild_body.gd")
const Birds := preload("res://scripts/wildlife/bird_body.gd")

## The bones that every four-legged one has, in this order.
enum Bone { ROOT, NECK, HEAD, EAR_L, EAR_R, TAIL, FL, FL2, FL3, FR, FR2, FR3, BL, BL2, BL3, BR, BR2, BR3 }
const LEGS: Array[int] = [Bone.FL, Bone.FR, Bone.BL, Bone.BR]

const DARK := Color("1E1A1C")

static var _meshes: Dictionary[String, Mesh] = {}
static var _paint: ShaderMaterial


static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = WorldStyle.loose()
	return _paint


## Let go of the shared meshes, so nothing outlives the renderer at exit.
static func clear() -> void:
	Wild.clear()
	Birds.clear()
	_meshes.clear()
	_paint = null


## Which half of a plan a leg goes by, and the side it is on.
static func leg(made: Dictionary, which: int) -> Dictionary:
	return made["fore"] if which < 2 else made["hind"]


## The angles of a leg, about x, that put the end of it at a place under the hip. All in the
## (z, y) plane: [upper, lower, cannon], each turned from straight up.
static func reach(plan_leg: Dictionary, hip: Vector2, foot: Vector2, tilt: float, hind: bool) -> Array[float]:
	var a: float = plan_leg["a"]
	var b: float = plan_leg["b"]
	var hock := foot + Vector2(sin(tilt), cos(tilt)) * float(plan_leg["c"])
	var out := hock - hip
	var far := clampf(out.length(), absf(a - b) + 0.01, a + b - 0.002)
	var way := atan2(out.x, out.y)
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var upper := way + (bend if hind else -bend)
	var knee := hip + Vector2(sin(upper), cos(upper)) * a
	var end := hip + Vector2(sin(way), cos(way)) * far
	var shin := end - knee
	return [upper, atan2(shin.x, shin.y), tilt + PI]


# Birds. A crow is some 45 cm long and 90 cm across the wings.

const CROW := Color("23262F")
const CROW_LIGHT := Color("38404F")
const WING_SPAN := 0.21  # Each of the two parts of a wing.


static func crow(part: StringName) -> Mesh:
	var key := "crow_%s" % part
	if not _meshes.has(key):
		_meshes[key] = new()._draw_crow(part)
	return _meshes[key]


func _draw_crow(part: StringName) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	match part:
		&"perched", &"body":
			# Upright on a perch, level in the air.
			var lean := Basis(Vector3.RIGHT, 0.62) if part == &"perched" else Basis.IDENTITY
			var lift := Vector3(0, 0.145, 0) if part == &"perched" else Vector3.ZERO
			var at := func(x: float, y: float, z: float) -> Vector3: return lean * Vector3(x, y, z) + lift
			kit.tube(at.call(0, -0.004, 0.11), at.call(0, -0.012, 0.25), 0.026, CROW, 6, 0.036)
			var head: Vector3 = at.call(0, 0.03, -0.145)
			if part == &"perched":
				head += Vector3(0, 0.020, -0.010)
			# One skin from the root of the tail to the bill.
			_loft(kit, [at.call(0, 0.0, 0.14), at.call(0, 0.0, 0.07), at.call(0, 0.0, 0.0), at.call(0, 0.008, -0.06), at.call(0, 0.018, -0.100), head + Vector3(0, 0.002, 0.0), head + Vector3(0, 0.0, -0.022), head + Vector3(0, -0.004, -0.040)] as Array[Vector3],
				[0.024, 0.046, 0.060, 0.058, 0.044, 0.036, 0.031, 0.014] as Array[float], CROW)
			kit.tube(head + Vector3(0, -0.004, -0.034), head + Vector3(0, -0.012, -0.092), 0.013, DARK, 6, 0.003)
			for way: float in [-1.0, 1.0]:
				kit.box(head + Vector3(0.030 * way, 0.009, -0.016), Vector3(0.006, 0.007, 0.007), Color("A7B0BF"))
				if part == &"perched":
					# Wings laid along the back, and two thin legs to the perch.
					kit.tube(at.call(0.047 * way, 0.012, -0.06), at.call(0.03 * way, 0.012, 0.20), 0.034, CROW_LIGHT, 6, 0.008)
					kit.tube(Vector3(0.024 * way, 0.10, 0.02), Vector3(0.024 * way, 0.0, 0.0), 0.006, DARK, 5)
					kit.box(Vector3(0.024 * way, 0.004, -0.014), Vector3(0.012, 0.008, 0.05), DARK)
		&"inner":
			_wing(kit, 0.0, WING_SPAN, 0.085, 0.10, CROW_LIGHT)
		&"outer":
			_wing(kit, 0.0, WING_SPAN * 1.15, 0.10, 0.035, CROW)
	var root := Node3D.new()
	kit.commit(root, paint())
	var made := (root.get_child(0) as MeshInstance3D).mesh
	made.surface_set_material(0, paint())
	root.free()
	return made


# A round body through these points, this thick at each.
func _loft(kit: Kit, spine: Array[Vector3], thick: Array[float], tint: Color) -> void:
	const SIDES := 10
	var rings: Array[PackedVector3Array] = []
	for i in spine.size():
		var along := (spine[mini(i + 1, spine.size() - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var up := Vector3.RIGHT.cross(along).normalized()
		var ring := PackedVector3Array()
		for k in SIDES:
			var turn := TAU * k / SIDES
			ring.append(spine[i] + (Vector3.RIGHT * cos(turn) + up * sin(turn)) * thick[i])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in SIDES:
			var next := (k + 1) % SIDES
			var out := (rings[i][k] + rings[i][next] + rings[i + 1][k] + rings[i + 1][next] - (spine[i] + spine[i + 1]) * 2.0).normalized()
			kit.quad(rings[i][k], rings[i][next], rings[i + 1][next], rings[i + 1][k], out, tint)


# One part of a wing, from the shoulder out along +x, thin and tapering.
func _wing(kit: Kit, from: float, to: float, deep: float, end_deep: float, tint: Color) -> void:
	for side_up: float in [-1.0, 1.0]:
		var a := Vector3(from, 0.006 * side_up, -0.05)
		var b := Vector3(to, 0.003 * side_up, -0.035)
		var c := Vector3(to, 0.003 * side_up, end_deep)
		var d := Vector3(from, 0.006 * side_up, deep)
		kit.quad(a, b, c, d, Vector3.UP * side_up, tint)
