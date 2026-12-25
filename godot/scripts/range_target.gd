extends StaticBody3D
## A round practice plate. The rack plates, gongs and runners build on it with their own shapes.

signal struck
signal damaged(amount: float, zone: String)

const RADIUS := 0.62
const FACE_COLORS := [Color("21303D"), Color("F7EAD2"), Color("DD5A39")]
const FLASH_COLORS := [Color("FFB450"), Color("FFF3D0"), Color("FFE093")]

var ping: AudioStreamWAV
var show_stand := true
## "steel" rings and sparks. Paper does neither, and keeps its holes for longer.
var surface := "steel"
var mark_time := 0.30
var _plate: Node3D
var _face_materials: Array[StandardMaterial3D] = []
var _flash: Tween
var _motion: Tween
var _voice: AudioStreamPlayer3D
var _next_ping := 0
## The part named when something hits without a line of fire, such as a blast.
var plain_zone := "PLATE"
var _zone := ""


func _ready() -> void:
	add_to_group("range_targets")
	collision_layer = 2 # Practice rays only.
	collision_mask = 0
	_build_shape()
	_build_face()

	_voice = AudioStreamPlayer3D.new()
	_voice.stream = ping
	_voice.bus = "Effects"
	_voice.unit_size = 9.0
	_voice.max_distance = 52.0
	_voice.volume_db = -6.0
	add_child(_voice)


func _build_shape() -> void:
	var collision := CollisionShape3D.new()
	var face := CylinderShape3D.new()
	face.radius = RADIUS
	face.height = 0.07
	collision.shape = face
	collision.rotation.x = PI * 0.5
	add_child(collision)


func _build_face() -> void:
	if show_stand:
		var post := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.10, position.y - Boot.PLANET_RADIUS, 0.10)
		post.mesh = box
		post.position = Vector3(0, -box.size.y * 0.5, -0.05)
		post.material_override = Boot.matte(Color("394652"))
		add_child(post)

	_plate = Node3D.new()
	add_child(_plate)
	for ring in 3:
		var disk := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = [RADIUS, 0.44, 0.23][ring]
		mesh.bottom_radius = mesh.top_radius
		mesh.height = 0.06
		mesh.radial_segments = 40
		disk.mesh = mesh
		disk.rotation.x = PI * 0.5
		disk.position.z = float(ring) * 0.018
		var material := Boot.matte(FACE_COLORS[ring])
		material.emission_enabled = true
		material.emission = FLASH_COLORS[ring]
		material.emission_energy_multiplier = 0.0
		_face_materials.append(material)
		disk.material_override = material
		_plate.add_child(disk)


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	var local_at := to_local(at)
	var local_normal := global_basis.inverse() * normal
	# Put marks on the visible stepped face and let them follow the plate's twitch.
	if local_normal.z > 0.5:
		var radial := Vector2(local_at.x, local_at.y).length()
		local_at.z = 0.03 + (0.036 if radial <= 0.23 else (0.018 if radial <= 0.44 else 0.0))
	mark.position = local_at + local_normal * 0.010
	mark.quaternion = Quaternion(Vector3.UP, local_normal.normalized())
	_plate.add_child(mark)


## A mark on a flat face, wherever the plate has swung to.
func _stick(mark: MeshInstance3D, at: Vector3, normal: Vector3, lift: float) -> void:
	var way := (_plate.global_basis.inverse() * normal).normalized()
	mark.position = _plate.to_local(at) + way * lift
	mark.quaternion = Quaternion(Vector3.UP, way)
	_plate.add_child(mark)


## Which part of the target a point on its face belongs to.
func zone_at(at: Vector3) -> String:
	var spot := to_local(at)
	return "BULLSEYE" if Vector2(spot.x, spot.y).length() <= 0.23 else "PLATE"


## A shot that met the target at a known point.
func strike(at: Vector3, amount: float) -> void:
	_zone = zone_at(at)
	take_hit(amount)
	_zone = ""


func take_hit(amount: float) -> bool:
	if _zone.is_empty():
		_zone = plain_zone
		take_hit(amount)
		_zone = ""
		return false
	_react()
	var now := Time.get_ticks_msec()
	if ping and now >= _next_ping:
		_next_ping = now + 70
		_voice.play()
	damaged.emit(amount, _zone)
	struck.emit()
	# Targets stay up and never count as zombie kills.
	return false


func _react() -> void:
	_light_up()
	if _motion and _motion.is_running():
		_motion.kill()
	_motion = create_tween()
	_motion.tween_property(_plate, "rotation:x", -0.105, 0.035)
	_motion.tween_property(_plate, "rotation:x", 0.035, 0.065)
	_motion.tween_property(_plate, "rotation:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE)


## The hit part flashes. A bullseye lights the whole face, anything else only the outer rings.
func _light_up() -> void:
	if _flash and _flash.is_running():
		_flash.kill()
	_set_flash(0.0, _zone)
	if Settings.get_value("reduced_flashes"):
		return
	var precise := _zone in ["BULLSEYE", "HEADSHOT"]
	_set_flash(1.0, _zone)
	_flash = create_tween()
	_flash.tween_interval(0.10 if precise else 0.045)
	_flash.tween_method(_set_flash.bind(_zone), 1.0, 0.0, 0.20 if precise else 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_flash(strength: float, zone: String) -> void:
	for ring in _face_materials.size():
		var lit := zone == "BULLSEYE" or ring < 2
		_face_materials[ring].emission_energy_multiplier = strength * (1.5 if zone == "BULLSEYE" else 1.0) if lit else 0.0
