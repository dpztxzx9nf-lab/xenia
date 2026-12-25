extends "res://scripts/range_target.gd"
## The torso target that rides a rail. Its head is a separate zone and flashes on its own.

const Kit := preload("res://scripts/map_kit.gd")
const BODY := Color("F7EAD2")
const HEAD := Color("F0A93A")
const CENTRE := Color("E2553A")
const NECK := 0.46
const HALF_DEPTH := 0.03
const TORSO: Array[Vector2] = [
	Vector2(-0.24, -0.46), Vector2(0.24, -0.46), Vector2(0.39, 0.05), Vector2(0.39, 0.32),
	Vector2(0.27, 0.46), Vector2(-0.27, 0.46), Vector2(-0.39, 0.32), Vector2(-0.39, 0.05),
]
const SKULL: Array[Vector2] = [
	Vector2(-0.13, 0.46), Vector2(0.13, 0.46), Vector2(0.19, 0.55), Vector2(0.19, 0.74),
	Vector2(0.11, 0.84), Vector2(-0.11, 0.84), Vector2(-0.19, 0.74), Vector2(-0.19, 0.55),
]


func _build_shape() -> void:
	plain_zone = "BODY"
	for outline: Array[Vector2] in [TORSO, SKULL]:
		var points := PackedVector3Array()
		for p in outline:
			points.append(Vector3(p.x, p.y, -HALF_DEPTH))
			points.append(Vector3(p.x, p.y, HALF_DEPTH))
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var collision := CollisionShape3D.new()
		collision.shape = hull
		add_child(collision)


func _build_face() -> void:
	_plate = Node3D.new()
	add_child(_plate)
	_part(TORSO, BODY, true)
	_part(SKULL, HEAD, false)


func _part(outline: Array[Vector2], color: Color, centred: bool, stem := Color.TRANSPARENT) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	# The kit raises flat shapes upward; turn that to face the shooter.
	kit.frame = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	var flat := PackedVector2Array()
	for p in outline:
		flat.append(Vector2(p.x, -p.y))
	kit.plate(flat, -HALF_DEPTH, HALF_DEPTH, color)
	kit.frame = Transform3D.IDENTITY
	if centred:
		kit.tube(Vector3(0, 0.12, HALF_DEPTH), Vector3(0, 0.12, HALF_DEPTH + 0.008), 0.16, CENTRE, 24)
	if stem.a > 0.0:
		kit.box(Vector3(0, -0.53, 0), Vector3(0.20, 0.18, 0.05), stem, Basis.IDENTITY, 0.0)
	var paint := Kit.painted()
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.emission_enabled = true
	paint.emission = Color("FFB450") if centred else Color("FFF6C8")
	paint.emission_energy_multiplier = 0.0
	_face_materials.append(paint)
	kit.commit(_plate, paint)


func zone_at(at: Vector3) -> String:
	return "HEADSHOT" if to_local(at).y >= NECK else "BODY"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	_stick(mark, at, normal, 0.012)


func _set_flash(strength: float, zone: String) -> void:
	_face_materials[0].emission_energy_multiplier = strength if zone != "HEADSHOT" else 0.0
	_face_materials[1].emission_energy_multiplier = strength * 1.6 if zone == "HEADSHOT" else 0.0
