extends RefCounted
## Lets a passenger keep their gun, look, aim and fire from a moving seat.
## Drivers and pilots stay locked as before. The vehicle that owns the seat calls these.

const SAFE_SWAP := 4.0  # Metres a second: C only swaps seats when the ride is this slow.


## Seat 0 is the wheel or the cyclic. Everyone else rides and can shoot.
static func is_passenger(seat: int) -> bool:
	return seat > 0


static func arm(player: Node3D, vehicle: Node3D) -> void:
	if player == null or vehicle == null:
		return
	player.set("ride_vehicle", vehicle)
	player.set("ride_safe_land", false)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = false
	player.set_physics_process(true)
	player.set_process(true)
	if player is CollisionObject3D:
		player.collision_layer = 0
		player.collision_mask = 0
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO


static func disarm(player: Node3D) -> void:
	if player == null:
		return
	if player.get("ride_vehicle") != null:
		player.ride_vehicle = null


static func hold_weapon(player: Node3D, kept: String) -> void:
	if player == null or player.get("weapon") == null:
		return  # Another player's gun is what their own state says.
	if String(player.get("weapon")) != "":
		return
	if kept != "" and player.has_method("_set_weapon"):
		player._set_weapon(kept)
	elif kept != "" and player.has_method("equip_weapon"):
		player.equip_weapon(kept)


static func holster(player: Node3D) -> String:
	var held := String(player.get("weapon")) if player.get("weapon") != null else ""
	if player.has_method("_set_weapon"):
		player._set_weapon("")
	elif player.get("humanoid") != null:
		var held_body: Variant = player.get("humanoid")
		if is_instance_valid(held_body) and held_body.has_method("set_weapon"):
			held_body.set_weapon("")
	var body: Variant = player.get("humanoid")
	if is_instance_valid(body) and body.has_method("put_away"):
		body.put_away()
	return held


static func lock_driver(player: Node3D) -> void:
	disarm(player)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = true
	player.set_physics_process(false)


static func skip_rids(player: Node3D) -> Array[RID]:
	var skip: Array[RID] = []
	if player is CollisionObject3D:
		skip.append(player.get_rid())
	var ride: Variant = player.get("ride_vehicle")
	if is_instance_valid(ride) and ride is CollisionObject3D:
		skip.append(ride.get_rid())
	return skip


static func swap_safe(speed: float) -> bool:
	return absf(speed) <= SAFE_SWAP


static func kick_camera(camera: Camera3D, amount: float) -> void:
	if camera == null or amount <= 0.0:
		return
	camera.rotate_object_local(Vector3.RIGHT, amount * 0.012)
	camera.rotate_object_local(Vector3.UP, randf_range(-amount, amount) * 0.004)


static func ads_fov(base: float, aiming: bool) -> float:
	return base * (0.72 if aiming else 1.0)
