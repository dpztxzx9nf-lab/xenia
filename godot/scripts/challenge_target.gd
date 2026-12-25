extends "res://scripts/range_target.gd"
## The Timed Challenge plate: the range plate's exact size and rings in louder colours, on a numbered stand.

const Kit := preload("res://scripts/map_kit.gd")
const RINGS := [Color("14213F"), Color("FFFFFF"), Color("FF2F43")]
const RADII := [RADIUS, 0.44, 0.23]
const STEEL := Color("22365F")
const YELLOW := Color("FFC928")

var number := 0
## Finished stands by height and tag, so a restart only places them again.
static var _stands: Dictionary = {}


func _build_face() -> void:
	if show_stand:
		build_stand(self, position.y - Boot.PLANET_RADIUS, number)
	_plate = Node3D.new()
	add_child(_plate)
	for ring in 3:
		var disk := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = RADII[ring]
		mesh.bottom_radius = RADII[ring]
		mesh.height = 0.06
		mesh.radial_segments = 40
		disk.mesh = mesh
		disk.rotation.x = PI * 0.5
		disk.position.z = ring * 0.018
		var paint := Boot.matte(RINGS[ring])
		paint.emission_enabled = true
		paint.emission = FLASH_COLORS[ring]
		paint.emission_energy_multiplier = 0.0
		_face_materials.append(paint)
		disk.material_override = paint
		_plate.add_child(disk)


## A steel stand under a plate's centre, with the ring it hangs in. The tag's number is the order to shoot in.
static func build_stand(host: Node3D, height: float, tag: int) -> void:
	var key := Vector2(snappedf(height, 0.01), tag)
	if not _stands.has(key):
		var draft := Node3D.new()
		_stands[key] = _draw_stand(draft, height, tag)["main"].mesh
		draft.free()
	var steel := MeshInstance3D.new()
	steel.mesh = _stands[key]
	steel.material_override = Kit.painted()
	host.add_child(steel)
	if tag > 0:
		var word := Label3D.new()
		word.text = str(tag)
		word.font_size = 80
		word.pixel_size = 0.0038
		word.outline_size = 0
		word.modulate = STEEL
		word.double_sided = false
		word.position = Vector3(0, -RADIUS - 0.23, 0.02)
		host.add_child(word)


static func _draw_stand(host: Node3D, height: float, tag: int) -> Dictionary:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0.07 - height, -0.12), Vector3(0.82, 0.14, 0.56), STEEL, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, -(height + RADIUS) * 0.5, -0.13), Vector3(0.15, height - RADIUS, 0.13), STEEL, Basis.IDENTITY, 0.03)
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		kit.tube(Vector3(cos(a), sin(a), 0) * 0.60 + Vector3.FORWARD * 0.10, Vector3(cos(b), sin(b), 0) * 0.60 + Vector3.FORWARD * 0.10, 0.045, YELLOW, 6, -1.0, false)
	if tag > 0:
		kit.box(Vector3(0, -RADIUS - 0.23, -0.03), Vector3(0.44, 0.32, 0.08), YELLOW, Basis.IDENTITY, 0.0)
	return kit.commit(host, Kit.painted())
