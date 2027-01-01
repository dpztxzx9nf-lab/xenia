extends Node3D
## A fast-rope hanging under a hovering helicopter. Passengers slide down it onto roofs
## and pads; the landing is slow enough that nobody takes a fall.

const Climb := preload("res://scripts/anim_climb.gd")
const View := preload("res://scripts/vehicles/vehicle_camera.gd")
const Combat := preload("res://scripts/vehicles/passenger_combat.gd")

const LOW := 5.0
const HIGH := 35.0
const SLOW := 6.0  # Horizontal metres a second.
const SLIDE := 3.6
const ROPE_R := 0.035
const ROPE_TINT := Color("C4B48A")
const DARK := Color("3A3428")

var craft: Node3D
var deployed := false
var riders: Array[Node3D] = []

var _rope := MeshInstance3D.new()
var _coil := MeshInstance3D.new()
var _length := 0.0
var _was_health: Dictionary = {}
var _guns: Dictionary[int, String] = {}  # Both hands are on the rope.


func setup(heli: Node3D) -> void:
	craft = heli
	name = "FastRope"
	var rope_mesh := CylinderMesh.new()
	rope_mesh.top_radius = ROPE_R
	rope_mesh.bottom_radius = ROPE_R * 0.85
	rope_mesh.height = 1.0
	rope_mesh.radial_segments = 8
	_rope.mesh = rope_mesh
	_rope.material_override = _paint(ROPE_TINT)
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rope.visible = false
	add_child(_rope)
	var coil := TorusMesh.new()
	coil.inner_radius = 0.08
	coil.outer_radius = 0.16
	_coil.mesh = coil
	_coil.material_override = _paint(DARK)
	_coil.position = Vector3(0.0, 0.18, 0.15)
	add_child(_coil)
	set_physics_process(true)


func can_deploy() -> bool:
	if craft == null:
		return false
	if craft.grounded:
		return false
	var height: float = float(craft.altitude)
	if height < LOW or height > HIGH:
		return false
	var flat := Vector3(craft.velocity.x, 0.0, craft.velocity.z).length()
	return flat <= SLOW


func toggle() -> bool:
	if deployed:
		return stow()
	return deploy()


func deploy() -> bool:
	if deployed:
		return true
	if not can_deploy():
		if craft and craft.hud:
			craft.hud.note("HOVER 5–35 m AND SLOW TO DROP THE ROPE")
		return false
	follow(true)
	if craft.sync.following:
		craft.sync.ask("rope")
	if craft.hud and craft.hud.craft == craft:
		craft.hud.note("FAST ROPE OUT  ·  F TO RAPPEL")
	return true


## As another game says.
func follow(out: bool) -> void:
	deployed = out
	_rope.visible = out


func stow() -> bool:
	if riders.size() > 0:
		if craft and craft.hud:
			craft.hud.note("WAIT UNTIL THE ROPE IS CLEAR")
		return false
	follow(false)
	if craft.sync.following:
		craft.sync.ask("stow")
	if craft.hud and craft.hud.craft == craft:
		craft.hud.note("FAST ROPE STOWED")
	return true


func rappel(player: Node3D) -> bool:
	if player == null or not deployed or not can_deploy():
		return false
	if riders.has(player):
		return false
	if craft.has_method("seat_of") and int(craft.seat_of(player)) < 0:
		return false
	_was_health[player.get_instance_id()] = float(player.get("health")) if player.get("health") != null else 100.0
	if craft.has_method("leave_seat"):
		if not craft.leave_seat(player, true):
			return false
	elif craft.has_method("leave"):
		craft.leave()
	player.set("ride_safe_land", true)
	player.set("ride_vehicle", craft)
	player.set_physics_process(false)
	if player is CollisionObject3D:
		player.collision_layer = 0
		player.collision_mask = 0
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = true
	riders.append(player)
	_guns[player.get_instance_id()] = Combat.holster(player)
	_place(player, 0.4)
	View.hand_back(player, _ahead())
	if craft.hud:
		craft.hud.note("RAPPELLING")
	return true


func riding(player: Node3D) -> bool:
	return riders.has(player)


## A hold lasts for one picture, and there are more of those than steps of the physics.
func _process(_delta: float) -> void:
	for who in riders:
		if is_instance_valid(who) and is_instance_valid(who.get("humanoid")):
			who.humanoid.hold_on("fastrope", 0.0)


func _physics_process(delta: float) -> void:
	if craft == null or not is_instance_valid(craft):
		return
	global_transform = craft.global_transform
	if deployed or not riders.is_empty():
		_length = _drop_length()
	_pose_rope()
	if deployed and not craft.sync.following and not can_deploy() and riders.is_empty():
		# Keep the rope visible while someone is on it; otherwise pull it in if the hover is lost.
		if float(craft.altitude) < LOW * 0.5 or float(craft.altitude) > HIGH + 4.0:
			stow()
	var i := 0
	while i < riders.size():
		var who := riders[i]
		if not is_instance_valid(who):
			riders.remove_at(i)
			continue
		var along := _along(who)
		along += SLIDE * delta
		if along >= _length - 0.15 or _grounded(who):
			_land(who)
			riders.remove_at(i)
			continue
		_place(who, along)
		i += 1


func _drop_length() -> float:
	if craft == null:
		return 1.0
	var from: Vector3 = craft.global_position + Vector3.DOWN * 0.05
	var reach: float = clampf(float(craft.altitude) + 1.2, 2.0, HIGH + 6.0)  # Nobody reckons how high one far off is.
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach, 1)
	var skip: Array[RID] = [craft.get_rid()]
	query.exclude = skip
	var hit := craft.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return clampf(float(craft.altitude), 1.0, HIGH + 2.0)
	return maxf(0.8, from.y - (hit["position"] as Vector3).y)


func _pose_rope() -> void:
	_rope.visible = deployed
	if not deployed:
		return
	# From the coil under the belly, and straight down however the machine leans.
	var top := _coil.global_position
	var long := maxf(0.3, top.y - craft.global_position.y + _length)
	_rope.global_transform = Transform3D(Basis.from_scale(Vector3(1.0, long, 1.0)), top + Vector3.DOWN * long * 0.5)


## The way that whoever is on it faces: where the nose points.
func _ahead() -> Vector3:
	return (-craft.global_basis.z).slide(Vector3.UP).normalized()


func _along(player: Node3D) -> float:
	var top: Vector3 = craft.global_position + Vector3(0.0, 0.2, 0.0)
	return clampf(top.y - player.global_position.y, 0.0, _length)


func _place(player: Node3D, along: float) -> void:
	var ahead := _ahead()
	var hang := Vector3(_coil.global_position.x, craft.global_position.y + 0.2 - along, _coil.global_position.z) - ahead * Climb.FAST_ROPE_AHEAD
	player.global_position = hang
	Boot.face_direction(player, Vector3.UP, ahead)
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.visible = true
		human.force_clip("Idle_Loop", 0.0)


func _grounded(player: Node3D) -> bool:
	var from := player.global_position + Vector3.UP * 0.4
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.3, 1)
	var skip: Array[RID] = [craft.get_rid()]
	if player is CollisionObject3D:
		skip.append(player.get_rid())
	query.exclude = skip
	var hit := craft.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and player.global_position.y - (hit["position"] as Vector3).y < 0.55


func _land(player: Node3D) -> void:
	var from := player.global_position + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1, [craft.get_rid()])
	var hit := craft.get_world_3d().direct_space_state.intersect_ray(query)
	var at := player.global_position
	if not hit.is_empty():
		at = hit["position"] + Vector3.UP * 0.06
	elif craft.height_of.is_valid():
		at.y = float(craft.height_of.call(at)) + 0.08
	player.global_position = at
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	if player is CollisionObject3D:
		player.collision_layer = 1
		player.collision_mask = 1
	player.set_physics_process(true)
	player.set_process(true)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = false
	Combat.disarm(player)
	player.set("ride_safe_land", true)
	var kept: float = float(_was_health.get(player.get_instance_id(), player.get("health")))
	if player.get("health") != null:
		player.health = maxf(float(player.health), kept)
	_was_health.erase(player.get_instance_id())
	Combat.hold_weapon(player, _guns.get(player.get_instance_id(), ""))
	_guns.erase(player.get_instance_id())
	if craft.hud:
		craft.hud.note("ON THE GROUND")


static func _paint(color: Color) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = color
	coat.roughness = 0.86
	return coat
