extends StaticBody3D

signal struck

const RADIUS := 0.62
const FACE_COLORS := [Color("21303D"), Color("F7EAD2"), Color("DD5A39")]
const FLASH_COLORS := [Color("FFB450"), Color("FFF3D0"), Color("FFE093")]

var ping: AudioStreamWAV
var show_stand := true
var _plate: Node3D
var _face_materials: Array[StandardMaterial3D] = []
var _flash: Tween
var _motion: Tween
var _voice: AudioStreamPlayer3D
var _next_ping := 0


func _ready() -> void:
	add_to_group("range_targets")
	collision_layer = 2 # Practice rays only.
	collision_mask = 0
	var collision := CollisionShape3D.new()
	var face := CylinderShape3D.new()
	face.radius = RADIUS
	face.height = 0.07
	collision.shape = face
	collision.rotation.x = PI * 0.5
	add_child(collision)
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

	_voice = AudioStreamPlayer3D.new()
	_voice.stream = ping
	_voice.bus = "Effects"
	_voice.unit_size = 9.0
	_voice.max_distance = 52.0
	_voice.volume_db = -6.0
	add_child(_voice)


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


func take_hit(_amount: float) -> bool:
	if _motion and _motion.is_running():
		_motion.kill()
	if _flash and _flash.is_running():
		_flash.kill()
	if Settings.get_value("reduced_flashes"):
		_set_flash(0.0)
	else:
		_set_flash(1.0)
		_flash = create_tween()
		_flash.tween_interval(0.045)
		_flash.tween_method(_set_flash, 1.0, 0.0, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion = create_tween()
	_motion.tween_property(_plate, "rotation:x", -0.105, 0.035)
	_motion.tween_property(_plate, "rotation:x", 0.035, 0.065)
	_motion.tween_property(_plate, "rotation:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE)
	var now := Time.get_ticks_msec()
	if ping and now >= _next_ping:
		_next_ping = now + 70
		_voice.play()
	struck.emit()
	# Targets stay up and never count as zombie kills.
	return false


func _set_flash(strength: float) -> void:
	for material in _face_materials:
		material.emission_energy_multiplier = strength
