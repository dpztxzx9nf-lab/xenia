extends CharacterBody3D

# Walk / sprint / jump on a sphere. Gravity pulls toward the planet center.

const WALK_SPEED := 3.6
const SPRINT_SPEED := 7.8
# Call of Duty style tactical sprint: double-tap Shift while moving.
const TAC_SPRINT_SPEED := 10.0
const TAC_SPRINT_TIME := 4.5
const TAC_DOUBLE_TAP := 0.32
const SPRINT_TO_FIRE := 0.15
const TAC_TO_FIRE := 0.38
const CROUCH_SPEED := 1.7
const JUMP_VELOCITY := 7.6
const LAND_MIN_AIR := 0.14
const LAND_MIN_SPEED := 2.4
const GRAVITY := 9.8 * 1.85
const ACCEL := 60.0
const AIR_ACCEL := 18.0
const MAX_HEALTH := 100.0
const MELEE_RANGE := 2.3
const MELEE_DAMAGE := 1.0
const MELEE_COOLDOWN := 0.38
const SPAWN_PAD := 0.05
const MAX_CASINGS := 24
const HEADSHOT := 2.0
const FX := preload("res://scripts/combat_fx.gd")
const Zombie := preload("res://scripts/zombie.gd")

signal practice_round_fired

var flat_ground := false
var practice_range := false
var practice_challenge := false
var practice_shot: Callable
var match_hit: Callable
var manual_respawn := false
var match_controls_locked := false
var chat_controls_locked := false
var look_yaw := 0.0
var cam_forward := Vector3.FORWARD
var humanoid: Node3D
var camera_rig: Node3D
var health := MAX_HEALTH
var max_health := MAX_HEALTH
# Zombie rounds only: the guns this player has. Empty means every gun.
var owned_weapons: Array[String] = []
var damage_scale := 1.0
var reload_scale := 1.0
var kills := 0
var _melee_cd := 0.0
var hurt_flash := 0.0
var hurt_react := 0.0
var dying := false
var _die_left := 0.0
var weapon := ""
var _flash: MeshInstance3D
var _flash_core: MeshInstance3D
var _flash_lobes: Array[MeshInstance3D] = []
var _tracers: Array[Node3D] = []
var _shot_left := 0.0
var _audio: Node
var _ammo: Dictionary = {}
var _fire_cd := 0.0
var _reloading := false
var _reload_left := 0.0
var _dry_held := false
var _saw_cut := false
var hit_marker := 0.0
var hit_marker_tint := Color.WHITE
var _picked_zone := 0
var _wall_hit: Dictionary = {}
var _casing_count := 0
var tactical := false
var _tac_left := 0.0
var _shift_tap_age := 99.0
var _aim_latched := false
var _crouch_latched := false
var _sprint_latched := false
var _stance_input_devices: Dictionary = {}
var _resume_from_modal := false
var _modal_held_actions: Array[StringName] = []
var _raise_left := 0.0
var _pending_shot := false
var _hurt_lean_prev := false
var _landing_air := 0.0
var spawn_point := Vector3(0.0, Boot.PLANET_RADIUS + SPAWN_PAD, 0.0)

# Online play: the pose this player sends to a friend.
## Counts up with every shot, so the first-person view can tell when one happens.
var shots_fired := 0
var _casing_wait := -1.0
signal net_shot(from: Vector3, ends: Array)
signal net_swing
var net_speed := 0.0
var net_sprinting := false
var net_tactical := false
var net_crouching := false
var _turning_from_sprint := false
var net_raising := false
var net_pitch := 0.0


func _movement_up() -> Vector3:
	return Vector3.UP if flat_ground else Boot.surface_up(global_position)


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)

	humanoid = Node3D.new()
	humanoid.set_script(load("res://scripts/mockup_human.gd"))
	add_child(humanoid)
	humanoid.setup(Boot.player_female, practice_range, Boot.player_skin, Boot.player_tint)

	_audio = Node.new()
	_audio.set_script(load("res://scripts/gun_audio.gd"))
	add_child(_audio)
	humanoid.foot_contact.connect(_on_foot_contact)

	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)


func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	health = max(health - amount, 0.0)
	hurt_flash = 0.25
	hurt_react = 0.32
	if humanoid:
		var reacted := false
		if humanoid.has_method("react_hit"):
			reacted = humanoid.react_hit()
		if not reacted:
			humanoid.rotation.x = -0.38
		if not bool(Settings.get_value("reduced_flashes")) and humanoid.has_method("flash"):
			humanoid.flash(0.36)
	if health <= 0.0:
		_begin_death()


func _begin_death() -> void:
	_clear_control_latches()
	_clear_landing()
	dying = true
	_die_left = 2.0
	velocity = Vector3.ZERO
	_stop_saw()
	_reloading = false
	if humanoid:
		humanoid.rotation.x = 0.0
		humanoid.set_downed(true)


## Back on your feet where you fell.
func revive(amount: float) -> void:
	_clear_control_latches()
	dying = false
	_die_left = 0.0
	health = clampf(amount, 1.0, max_health)
	hurt_flash = 0.0
	if humanoid:
		humanoid.set_downed(false)


func respawn() -> void:
	_clear_control_latches()
	_clear_landing()
	dying = false
	_die_left = 0.0
	health = max_health
	hurt_flash = 0.0
	hurt_react = 0.0
	if humanoid:
		humanoid.set_downed(false)
	global_position = spawn_point
	velocity = Vector3.ZERO
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)


func _clear_landing() -> void:
	_landing_air = 0.0
	if humanoid:
		humanoid.clear_landing()
	if camera_rig:
		camera_rig.clear_landing()


func _on_foot_contact(left: bool) -> void:
	if dying or Boot.map_open or match_controls_locked or not is_on_floor():
		return
	var pace := get_real_velocity().slide(up_direction).length()
	if pace >= 0.55:
		_audio.play_footstep(left, pace, net_crouching, net_sprinting)


func _track_landing(delta: float, approach: float, aiming: bool) -> void:
	if not is_on_floor():
		_landing_air += delta
		return
	# Read approach speed before move_and_slide removes the impact velocity.
	# Ignore spawn contact and one-frame floor gaps on the globe.
	if _landing_air >= LAND_MIN_AIR and approach >= LAND_MIN_SPEED:
		var weight := smoothstep(LAND_MIN_SPEED, 8.5, approach)
		_audio.play_landing(weight)
		if camera_rig:
			camera_rig.land(weight, aiming)
	_landing_air = 0.0


func ammo_text() -> String:
	if weapon == "":
		return ""
	_ensure_ammo(weapon)
	var gun: Dictionary = Weapons.spec(weapon)
	var bag: Dictionary = _ammo[weapon]
	if weapon == "chainsaw":
		return "FUEL  %d / %d" % [int(bag["mag"]), int(bag["reserve"])]
	if _reloading:
		return "RELOAD  %d / %d" % [int(bag["mag"]), int(bag["reserve"])]
	return "%d / %d" % [int(bag["mag"]), int(bag["reserve"])]


func combat_targets() -> Array[Node]:
	var found := get_tree().get_nodes_in_group("range_targets" if practice_range else "zombies")
	if match_hit.is_valid():
		found.append_array(get_tree().get_nodes_in_group("barrels"))
	return found


func combat_target_center(node: Node3D) -> Vector3:
	if practice_range:
		return node.global_position
	return node.aim_center()


func resupply_practice_ammo() -> void:
	if not practice_range:
		return
	_ammo.clear()
	_reloading = false
	_reload_left = 0.0
	_ensure_ammo(weapon)


func resupply_match_ammo() -> void:
	_ammo.clear()
	_reloading = false
	_reload_left = 0.0
	_ensure_ammo(weapon)


## Between rounds: a spare magazine for every gun, and a full pistol.
func grant_round_ammo(pistol: String) -> void:
	for kind: String in _ammo:
		var gun: Dictionary = Weapons.spec(kind)
		var bag: Dictionary = _ammo[kind]
		bag["reserve"] = int(gun["reserve"]) if kind == pistol else mini(int(gun["reserve"]), int(bag["reserve"]) + int(gun["mag"]))


func reload_time() -> float:
	return float(Weapons.spec(weapon)["reload"]) * reload_scale


func rocket_exploded(at: Vector3, damage: float, splash: float) -> void:
	if _audio and _audio.has_method("play_blast"):
		_audio.play_blast()
	if camera_rig and camera_rig.has_method("add_shake"):
		var dist := global_position.distance_to(at)
		var kick := clampf(0.55 / maxf(dist, 6.0), 0.012, 0.04)
		camera_rig.add_shake(kick, randf_range(-kick, kick) * 0.45, 7.0)
	var hit_any := false
	for node in combat_targets():
		if not is_instance_valid(node) or (not practice_range and node.get("dead")):
			continue
		var dist: float = (combat_target_center(node) if practice_range else node.global_position).distance_to(at)
		if dist > splash:
			continue
		var falloff := 1.0 - (dist / splash) * 0.55
		if _hurt_combat_target(node, damage * falloff, Zombie.Zone.BLAST):
			hit_any = true
	if hit_any:
		_mark_hit(Zombie.Zone.BLAST)


func try_attack() -> void:
	if _melee_cd > 0.0 or health <= 0.0:
		return
	net_swing.emit()
	_melee_cd = MELEE_COOLDOWN
	if humanoid:
		humanoid.swing()
	var up := Boot.surface_up(global_position)
	var forward := -global_transform.basis.z
	forward = (forward - up * forward.dot(up)).normalized()
	for node in combat_targets():
		if not is_instance_valid(node) or node.is_in_group("barrels") or (not practice_range and node.get("dead")):
			continue
		var to_z: Vector3 = node.global_position - global_position
		if to_z.length() > MELEE_RANGE:
			continue
		var flat := to_z - up * to_z.dot(up)
		if flat.length() < 0.001:
			continue
		if forward.dot(flat.normalized()) < 0.25:
			continue
		if node.has_method("take_hit"):
			if humanoid and humanoid.has_method("connect_swing"):
				humanoid.connect_swing()
			if _hurt_combat_target(node, MELEE_DAMAGE, Zombie.Zone.MELEE):
				_mark_hit(Zombie.Zone.MELEE)


func _ensure_ammo(kind: String) -> void:
	if kind == "" or _ammo.has(kind):
		return
	var gun: Dictionary = Weapons.spec(kind)
	if gun.is_empty():
		return
	_ammo[kind] = {"mag": int(gun["mag"]), "reserve": int(gun["reserve"])}


func _mag() -> int:
	if weapon == "" or not _ammo.has(weapon):
		return 0
	return int(_ammo[weapon]["mag"])


func _tick_combat(delta: float) -> void:
	_fire_cd = maxf(_fire_cd - delta, 0.0)
	_raise_left = maxf(_raise_left - delta, 0.0)
	_tick_casing(delta)
	if humanoid and humanoid.has_method("set_empty"):
		humanoid.set_empty(_mag() <= 0)
	hit_marker = maxf(hit_marker - delta, 0.0)
	if _reloading:
		var previous_left := _reload_left
		_reload_left -= delta
		if _audio and weapon != "":
			var duration := reload_time()
			_audio.follow_reload(weapon, 1.0 - previous_left / duration, 1.0 - _reload_left / duration, _mag() <= 0)
		if _reload_left <= 0.0:
			_finish_reload()
	if chat_controls_locked:
		_pending_shot = false
		_stop_saw()
		return
	if weapon == "":
		_stop_saw()
		if Input.is_action_just_pressed("attack"):
			try_attack()
		return
	_ensure_ammo(weapon)
	var gun: Dictionary = Weapons.spec(weapon)
	if gun.is_empty():
		return
	var mode := String(gun["mode"])
	if mode == "saw":
		_tick_saw(delta, gun)
		return
	_stop_saw()
	var want := false
	if mode == "auto":
		want = Input.is_action_pressed("attack")
	else:
		want = Input.is_action_just_pressed("attack")
	if not want and not _pending_shot:
		_dry_held = false
		return
	if want and mode != "auto":
		_pending_shot = true
	if _raise_left > 0.0:
		return
	_pending_shot = false
	if _reloading or _fire_cd > 0.0:
		return
	if _mag() <= 0:
		if not _dry_held:
			if _audio:
				_audio.play_dry()
			_dry_held = true
		return
	_fire_cd = Weapons.cycle_time(weapon)
	_shoot(gun)


func _tick_saw(delta: float, gun: Dictionary) -> void:
	var held := Input.is_action_pressed("attack") and not _reloading and health > 0.0
	if not held:
		_stop_saw(not _reloading and health > 0.0 and float(_ammo[weapon]["mag"]) > 0.0)
		_dry_held = false
		return
	if float(_ammo[weapon]["mag"]) <= 0.0:
		_stop_saw()
		if not _dry_held:
			if _audio:
				_audio.play_dry()
			_dry_held = true
		return
	if _audio:
		_audio.set_saw("cut" if _saw_cut else "rev")
	var bag: Dictionary = _ammo[weapon]
	bag["mag"] = maxf(float(bag["mag"]) - 18.0 * delta, 0.0)
	_ammo[weapon] = bag
	_saw_cut = _cut_combat_targets(gun)
	if humanoid and humanoid.has_method("kick"):
		humanoid.kick(0.035)
		humanoid.set_saw_running(true)
	if camera_rig and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.004, randf_range(-0.006, 0.006), 12.0)


func _cut_combat_targets(gun: Dictionary) -> bool:
	var up := Boot.surface_up(global_position)
	var forward := cam_forward - up * cam_forward.dot(up)
	if forward.length() < 0.001:
		forward = -global_transform.basis.z
		forward = forward - up * forward.dot(up)
	forward = forward.normalized()
	var reach := float(gun["range"])
	var cut := false
	for node in combat_targets():
		if not is_instance_valid(node) or node.is_in_group("barrels") or (not practice_range and node.get("dead")):
			continue
		var to_z: Vector3 = node.global_position - global_position
		if to_z.length() > reach:
			continue
		var flat := to_z - up * to_z.dot(up)
		if flat.length() < 0.001:
			continue
		if forward.dot(flat.normalized()) < 0.2:
			continue
		cut = true
		_hurt_combat_target(node, float(gun["damage"]))
	if cut:
		hit_marker = 0.08
	return cut


func _stop_saw(ticking_over: bool = false) -> void:
	_saw_cut = false
	if humanoid and humanoid.has_method("set_saw_running"):
		humanoid.set_saw_running(false)
	if _audio and _audio.has_method("set_saw"):
		_audio.set_saw("idle" if ticking_over else "")


func _input(event: InputEvent) -> void:
	if Boot.map_open or chat_controls_locked or match_controls_locked or dying:
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion \
			or event is InputEventMouseButton or event is InputEventKey):
		return
	for action: StringName in [&"weapon_aim", &"crouch", &"sprint"]:
		if event.is_action_pressed(action):
			var controller := event is InputEventJoypadButton or event is InputEventJoypadMotion
			_stance_input_devices[action] = event.device if controller else -1


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	if _stance_input_devices.get(&"weapon_aim", -1) == device:
		_aim_latched = false
		_stance_input_devices.erase(&"weapon_aim")
	if _stance_input_devices.get(&"crouch", -1) == device:
		_crouch_latched = false
		_stance_input_devices.erase(&"crouch")
	if _stance_input_devices.get(&"sprint", -1) == device:
		_sprint_latched = false
		tactical = false
		_shift_tap_age = 99.0
		_stance_input_devices.erase(&"sprint")


func _update_modal_release_gate() -> void:
	if _resume_from_modal:
		_resume_from_modal = false
		# Accept / Back may also be Jump / Crouch. The same press must not do both.
		for action: StringName in [&"jump", &"crouch"]:
			if Input.is_action_pressed(action) and not _modal_held_actions.has(action):
				_modal_held_actions.append(action)
	for i in range(_modal_held_actions.size() - 1, -1, -1):
		if not Input.is_action_pressed(_modal_held_actions[i]):
			_modal_held_actions.remove_at(i)


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open or chat_controls_locked or match_controls_locked or dying or health <= 0.0 or practice_challenge:
		return
	# Read the press event so quick taps do not depend on physics polling.
	if event.is_action_pressed("reload"):
		_start_reload()


func _ease_facing(up: Vector3, direction: Vector3, delta: float) -> void:
	var current := (-global_basis.z).slide(up).normalized()
	var desired := direction.slide(up).normalized()
	if current.is_zero_approx() or desired.is_zero_approx():
		Boot.face_direction(self, up, direction)
		return
	# Ease only the avatar's facing. The camera and reticle still respond immediately.
	var angle := current.signed_angle_to(desired, up)
	var max_step := TAU * 2.0 * delta
	var step := clampf(angle * (1.0 - exp(-20.0 * delta)), -max_step, max_step)
	Boot.face_direction(self, up, current.rotated(up, step))


func _start_reload() -> void:
	if weapon == "" or _reloading:
		return
	_ensure_ammo(weapon)
	var gun: Dictionary = Weapons.spec(weapon)
	var bag: Dictionary = _ammo[weapon]
	if int(bag["mag"]) >= int(gun["mag"]):
		return
	if int(bag["reserve"]) <= 0:
		return
	_reloading = true
	_reload_left = reload_time()
	_stop_saw()


func _finish_reload() -> void:
	_reloading = false
	_reload_left = 0.0
	if weapon == "" or not _ammo.has(weapon):
		return
	var gun: Dictionary = Weapons.spec(weapon)
	var bag: Dictionary = _ammo[weapon]
	var need := int(gun["mag"]) - int(bag["mag"])
	var take := mini(need, int(bag["reserve"]))
	bag["mag"] = int(bag["mag"]) + take
	bag["reserve"] = int(bag["reserve"]) - take
	_ammo[weapon] = bag


func _shoot(gun: Dictionary) -> void:
	if practice_challenge:
		practice_round_fired.emit()
	if not practice_challenge:
		var bag: Dictionary = _ammo[weapon]
		bag["mag"] = int(bag["mag"]) - 1
		_ammo[weapon] = bag
	if _audio:
		_audio.play_shot(weapon)
	var mode := String(gun["mode"])
	if mode == "rocket":
		_shot_left = 0.12
		_fire_rocket(gun)
	elif int(gun["pellets"]) > 1:
		_fire_pellets(gun)
	else:
		_fire_hitscan(gun, 0.0)
	_apply_kick(gun)
	shots_fired += 1
	if humanoid and humanoid.has_method("fire"):
		humanoid.fire()
	if bool(gun.get("casing", false)):
		_casing_wait = WeaponHandling.eject_delay(weapon)
		if _casing_wait == 0.0:
			_casing_wait = -1.0
			_eject_casing()


func _aim() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var screen := get_viewport().get_visible_rect().size * 0.5
	return {
		"from": cam.project_ray_origin(screen),
		"dir": cam.project_ray_normal(screen),
	}


func _muzzle() -> Vector3:
	var muzzle := global_position + Boot.surface_up(global_position) * 1.25
	if humanoid and humanoid.has_method("muzzle_position"):
		muzzle = humanoid.muzzle_position()
	return muzzle


func _fire_hitscan(gun: Dictionary, extra_spread: float) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var from: Vector3 = aim["from"]
	var dir: Vector3 = aim["dir"]
	var spread := float(gun["spread"]) + extra_spread
	if spread > 0.0:
		dir = _spread_dir(dir, spread)
	var reach := float(gun["range"])
	if practice_shot.is_valid():
		var impact: Dictionary = practice_shot.call(from, dir, reach, float(gun["damage"]))
		_show_shot(_muzzle(), [impact["position"]], float(gun["flash"]))
		if impact["hit"]:
			hit_marker = 0.12
		return
	var best := _pick_combat_target(from, dir, reach, float(gun["aim"]))
	var muzzle := _muzzle()
	var end := _shot_end(best, from, dir, reach)
	var hit := false
	if best != null:
		hit = _hurt_combat_target(best, float(gun["damage"]), _picked_zone)
	_show_shot(muzzle, [end], float(gun["flash"]))
	if hit:
		_mark_hit(_picked_zone)


func _fire_pellets(gun: Dictionary) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var from: Vector3 = aim["from"]
	var dir: Vector3 = aim["dir"]
	var reach := float(gun["range"])
	var pellets := int(gun["pellets"])
	var ends: Array[Vector3] = []
	var hit := false
	var best_zone := 0
	var falloff_start := float(gun.get("falloff", 8.0))
	for i in pellets:
		var pellet_dir := _spread_dir(dir, float(gun["spread"]))
		if practice_shot.is_valid():
			var impact: Dictionary = practice_shot.call(from, pellet_dir, reach, float(gun["damage"]))
			ends.append(impact["position"])
			hit = hit or bool(impact["hit"])
			continue
		var best := _pick_combat_target(from, pellet_dir, reach, float(gun["aim"]))
		var end := _shot_end(best, from, pellet_dir, reach)
		if best != null:
			var along := (end - from).dot(pellet_dir)
			var dmg := float(gun["damage"])
			if along > falloff_start:
				var t := clampf((along - falloff_start) / maxf(reach - falloff_start, 0.01), 0.0, 1.0)
				dmg *= lerpf(1.0, 0.18, t)
			if _hurt_combat_target(best, dmg, _picked_zone):
				hit = true
				if _picked_zone == Zombie.Zone.HEAD:
					best_zone = _picked_zone
		ends.append(end)
	_show_shot(_muzzle(), ends, float(gun["flash"]))
	if hit and practice_shot.is_valid():
		hit_marker = 0.12
	elif hit:
		_mark_hit(best_zone)


func _fire_rocket(gun: Dictionary) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var muzzle := _muzzle()
	var dir: Vector3 = (aim["dir"] as Vector3).normalized()
	_show_shot(muzzle, [muzzle + dir * 1.4], float(gun["flash"]))
	_shot_left = 0.16
	var rocket := Node3D.new()
	rocket.set_script(load("res://scripts/rocket.gd"))
	var host := get_parent()
	if host:
		host.add_child(rocket)
	else:
		add_child(rocket)
	rocket.launch(muzzle + dir * 0.35, dir, self, float(gun["damage"]), float(gun.get("splash", 4.6)), float(gun["range"]))


func _spread_dir(dir: Vector3, spread: float) -> Vector3:
	var up := Boot.surface_up(global_position)
	var right := dir.cross(up)
	if right.length() < 0.001:
		right = dir.cross(Vector3.RIGHT)
	right = right.normalized()
	var lift := right.cross(dir).normalized()
	return (dir + right * randf_range(-spread, spread) + lift * randf_range(-spread, spread)).normalized()


func _pick_combat_target(from: Vector3, dir: Vector3, reach: float, aim_radius: float) -> Node:
	var best: Node = null
	var best_along := reach
	_picked_zone = 0
	_wall_hit = _world_hit(from, dir, reach)
	var wall_along: float = reach if _wall_hit.is_empty() else (_wall_hit["position"] - from).dot(dir)
	for node in combat_targets():
		if not is_instance_valid(node) or (not practice_range and node.get("dead")):
			continue
		var aim: Vector3 = combat_target_center(node)
		var to_aim := aim - from
		var along := to_aim.dot(dir)
		if along < 0.4 or along > reach:
			continue
		if along > wall_along + 0.25 or along >= best_along:
			continue
		var zone: int = node.zone_on_ray(from, dir, aim_radius)
		if zone < 0:
			continue
		best_along = along
		best = node
		_picked_zone = zone
	return best


# First solid thing on the way, starting level with the player so the wall
# behind the shoulder camera does not block shots.
func _world_hit(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var start := from + dir * maxf(0.0, (global_position - from).dot(dir))
	var query := PhysicsRayQueryParameters3D.create(start, from + dir * reach, 1)
	var skip: Array[RID] = [get_rid()]
	for node in combat_targets():
		if node is CollisionObject3D:
			skip.append(node.get_rid())
	query.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(query)


func _shot_end(best: Node, from: Vector3, dir: Vector3, reach: float) -> Vector3:
	if best != null:
		return from + dir * (combat_target_center(best) - from).dot(dir)
	if _wall_hit.is_empty():
		return from + dir * reach
	FX.impact(get_parent(), _wall_hit["position"], _wall_hit["normal"])
	return _wall_hit["position"]


func _mark_hit(zone: int) -> void:
	hit_marker = 0.14
	hit_marker_tint = Color("FFC23D") if zone == Zombie.Zone.HEAD else Color.WHITE
	if _audio:
		_audio.play_cue("headshot" if zone == Zombie.Zone.HEAD else "hit")


func confirm_kill() -> void:
	hit_marker = 0.24
	hit_marker_tint = Color("F0402E")
	if _audio:
		_audio.play_cue("kill")


func _hurt_combat_target(node: Node, amount: float, zone: int = Zombie.Zone.BODY) -> bool:
	if node == null or not node.has_method("take_hit"):
		return false
	if practice_range:
		node.take_hit(amount)
		return true
	amount *= damage_scale * (HEADSHOT if zone == Zombie.Zone.HEAD else 1.0)
	if match_hit.is_valid():
		return bool(match_hit.call(node, amount, zone))
	var killed: bool = node.take_hit(amount, zone)
	if killed:
		confirm_kill.call_deferred()
		kills += 1
	return true if not bool(node.get("dead")) or killed else false


func _apply_kick(gun: Dictionary) -> void:
	if humanoid and humanoid.has_method("kick"):
		humanoid.kick(float(gun["kick"]))
	if camera_rig and camera_rig.has_method("add_recoil"):
		var view_kick := float(gun["recoil"])
		var recovery := float(gun["recover"])
		if practice_range and weapon == "m4":
			# Let the M4 pose and impact convey the shot rather than shaking the whole view.
			view_kick *= 0.58
			recovery *= 1.35
		var yaw_kick := randf_range(-0.35, 0.35) * view_kick
		camera_rig.add_recoil(view_kick, yaw_kick, recovery)


func _tick_casing(delta: float) -> void:
	# A bolt, a pump, or the M99's breech throws the case only when it opens.
	if _casing_wait > 0.0:
		_casing_wait -= delta
		if _casing_wait <= 0.0:
			_casing_wait = -1.0
			_eject_casing()
	if weapon == "m99" and _reloading:
		var phase := 1.0 - _reload_left / reload_time()
		if phase >= 0.16 and phase - delta / reload_time() < 0.16:
			_eject_casing()


func _eject_casing() -> void:
	if _casing_count >= MAX_CASINGS:
		return
	var host := get_parent()
	if host == null:
		return
	if not WeaponHandling.PORTS.has(weapon) or humanoid == null:
		return
	var shell := MeshInstance3D.new()
	shell.set_script(load("res://scripts/casing.gd"))
	host.add_child(shell)
	var port: Array = WeaponHandling.PORTS[weapon]
	shell.shape(float(port[1]), float(port[2]), bool(port[3]))
	var at: Vector3 = humanoid.gun_point(port[0])
	var up := Boot.surface_up(global_position)
	var barrel: Vector3 = (humanoid.gun_point((port[0] as Vector3) + Vector3.RIGHT) - at).normalized()
	var right := barrel.cross(up)
	right = right.normalized() if right.length() > 0.001 else global_transform.basis.x
	shell.global_basis = Basis(right, barrel, right.cross(barrel))
	shell.global_position = at
	shell.vel = right * randf_range(1.6, 2.6) + up * randf_range(1.2, 2.0) - barrel * randf_range(0.1, 0.6) + velocity
	_casing_count += 1
	shell.tree_exited.connect(_on_casing_gone)


func _on_casing_gone() -> void:
	_casing_count = maxi(_casing_count - 1, 0)


func _show_shot(from: Vector3, ends: Array, flash_size: float) -> void:
	net_shot.emit(from, ends)
	var practice_m4 := practice_range and weapon == "m4"
	_shot_left = 0.065 if practice_m4 else 0.28
	_ensure_flash()
	var flash_scale := clampf(flash_size / 0.055, 0.85, 1.7)
	if practice_m4:
		flash_scale *= 0.48
	_flash.scale = Vector3.ONE * flash_scale
	_flash.global_position = from
	var show_flash := flash_size > 0.0 and not bool(Settings.get_value("reduced_flashes"))
	_flash.visible = show_flash
	if _flash_core:
		_flash_core.scale = Vector3.ONE * flash_scale * 0.62
		_flash_core.global_position = from
		_flash_core.visible = show_flash
	_place_flash_lobes(from, flash_scale, show_flash)
	_ensure_tracers(ends.size())
	var pellet := ends.size() > 1
	for i in _tracers.size():
		var tracer := _tracers[i]
		if i >= ends.size():
			tracer.visible = false
			continue
		var to: Vector3 = ends[i]
		var delta := to - from
		var full := delta.length()
		var length := minf(full, 8.0 if pellet else 14.0)
		tracer.visible = length > 0.2
		if not tracer.visible:
			continue
		var dir := delta / full
		var glow := tracer.get_child(0) as MeshInstance3D
		var core := tracer.get_child(1) as MeshInstance3D
		var glow_mesh := glow.mesh as CylinderMesh
		var core_mesh := core.mesh as CylinderMesh
		var glow_r := 0.015 if practice_m4 else (0.022 if pellet else 0.034)
		var core_r := 0.007 if practice_m4 else (0.010 if pellet else 0.015)
		glow_mesh.top_radius = glow_r * 0.45
		glow_mesh.bottom_radius = glow_r
		glow_mesh.height = length
		core_mesh.top_radius = core_r * 0.4
		core_mesh.bottom_radius = core_r
		core_mesh.height = length * 0.98
		tracer.global_transform = Transform3D(_shot_basis(dir), from + dir * (length * 0.5))
		glow.material_override = Boot.unshaded(Color("F7B317"))
		core.material_override = Boot.unshaded(Color("FFF4D6"))
		glow.visible = true
		core.visible = true
		tracer.visible = true


func _shot_basis(dir: Vector3) -> Basis:
	var up := dir.normalized()
	var side := up.cross(Vector3.UP)
	if side.length() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var other := side.cross(up).normalized()
	return Basis(side, up, other)


func _place_flash_lobes(from: Vector3, flash_scale: float, show: bool) -> void:
	_ensure_flash()
	var cam := get_viewport().get_camera_3d()
	var right := Vector3.RIGHT
	var lift := Vector3.UP
	if cam:
		right = cam.global_transform.basis.x
		lift = cam.global_transform.basis.y
	var reach := 0.045 * flash_scale
	for i in _flash_lobes.size():
		var lobe := _flash_lobes[i]
		var ang := float(i) * TAU / float(_flash_lobes.size())
		var offset := (right * cos(ang) + lift * sin(ang)) * reach
		lobe.global_position = from + offset
		lobe.scale = Vector3.ONE * flash_scale * (0.55 if i % 2 == 0 else 0.38)
		lobe.visible = show


func _ensure_flash() -> void:
	if _flash == null:
		_flash = MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.085
		ball.height = 0.17
		_flash.mesh = ball
		_flash.material_override = Boot.unshaded(Color("F56B1A"))
		if practice_range:
			_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)
	if _flash_core == null:
		_flash_core = MeshInstance3D.new()
		var core := SphereMesh.new()
		core.radius = 0.042
		core.height = 0.084
		_flash_core.mesh = core
		_flash_core.material_override = Boot.unshaded(Color("FFF4D6"))
		if practice_range:
			_flash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash_core)
	while _flash_lobes.size() < 6:
		var lobe := MeshInstance3D.new()
		var puff := SphereMesh.new()
		puff.radius = 0.028
		puff.height = 0.056
		lobe.mesh = puff
		var warm := _flash_lobes.size() % 2 == 0
		lobe.material_override = Boot.unshaded(Color("F7B317") if warm else Color("F56B1A"))
		if practice_range:
			lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lobe)
		_flash_lobes.append(lobe)


func _ensure_tracers(count: int) -> void:
	while _tracers.size() < count:
		var tracer := Node3D.new()
		var host := get_parent()
		if host:
			host.add_child(tracer)
		else:
			add_child(tracer)
		var glow := MeshInstance3D.new()
		var glow_mesh := CylinderMesh.new()
		glow_mesh.top_radius = 0.16
		glow_mesh.bottom_radius = 0.12
		glow_mesh.height = 1.0
		glow.mesh = glow_mesh
		glow.material_override = Boot.unshaded(Color("F7B317"))
		if practice_range:
			glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tracer.add_child(glow)
		var core := MeshInstance3D.new()
		var core_mesh := CylinderMesh.new()
		core_mesh.top_radius = 0.07
		core_mesh.bottom_radius = 0.05
		core_mesh.height = 1.0
		core.mesh = core_mesh
		core.material_override = Boot.unshaded(Color("FFF4D6"))
		if practice_range:
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tracer.add_child(core)
		_tracers.append(tracer)


func _process(delta: float) -> void:
	if _shot_left <= 0.0:
		return
	_shot_left = maxf(_shot_left - delta, 0.0)
	if _shot_left <= 0.0:
		if _flash:
			_flash.visible = false
		if _flash_core:
			_flash_core.visible = false
		for lobe in _flash_lobes:
			lobe.visible = false
		for tracer in _tracers:
			tracer.visible = false


func _clear_control_latches() -> void:
	_aim_latched = false
	_crouch_latched = false
	_sprint_latched = false
	_shift_tap_age = 99.0
	tactical = false


func is_aiming() -> bool:
	if Boot.map_open or match_controls_locked or chat_controls_locked or dying \
			or weapon.is_empty() or weapon == "chainsaw" or _reloading:
		return false
	return _aim_latched if bool(Settings.get_value("toggle_aim")) else Input.is_action_pressed("weapon_aim")


func _update_stance_inputs() -> bool:
	var aim_toggle := bool(Settings.get_value("toggle_aim"))
	var crouch_toggle := bool(Settings.get_value("toggle_crouch"))
	if not aim_toggle or chat_controls_locked or weapon.is_empty() or weapon == "chainsaw" or _reloading:
		_aim_latched = false
	elif Input.is_action_just_pressed("weapon_aim"):
		_aim_latched = not _aim_latched
	if not crouch_toggle or chat_controls_locked or practice_challenge:
		_crouch_latched = false
	elif Input.is_action_just_pressed("crouch") and not _modal_held_actions.has(&"crouch"):
		_crouch_latched = not _crouch_latched
	return not chat_controls_locked and not practice_challenge \
			and (_crouch_latched if crouch_toggle else (Input.is_action_pressed("crouch") and not _modal_held_actions.has(&"crouch")))


func _update_sprint(delta: float, moving: bool, crouching: bool, aiming: bool) -> bool:
	var eligible := moving and not crouching and not aiming and not chat_controls_locked
	var toggle := bool(Settings.get_value("toggle_sprint"))
	var pressed := not chat_controls_locked and Input.is_action_just_pressed("sprint")
	_shift_tap_age += delta
	# A quick second press upgrades an active sprint instead of switching it off.
	var double_tap := pressed and eligible and not tactical and _shift_tap_age <= TAC_DOUBLE_TAP
	if not toggle or not eligible:
		_sprint_latched = false
	elif pressed and not double_tap:
		_sprint_latched = not _sprint_latched
	if double_tap:
		tactical = true
		_tac_left = TAC_SPRINT_TIME
	if pressed:
		_shift_tap_age = 0.0
	var requested := _sprint_latched if toggle else Input.is_action_pressed("sprint")
	if double_tap and toggle:
		_sprint_latched = true
		requested = true
	if tactical:
		_tac_left -= delta
		if _tac_left <= 0.0 or not eligible or not requested or \
				(not weapon.is_empty() and Input.is_action_pressed("attack")):
			tactical = false
	return eligible and requested


func _physics_process(delta: float) -> void:
	_melee_cd = max(_melee_cd - delta, 0.0)
	hurt_flash = max(hurt_flash - delta, 0.0)
	hurt_react = max(hurt_react - delta, 0.0)
	if humanoid:
		var reacting: bool = humanoid.has_method("is_reacting") and humanoid.is_reacting()
		if reacting:
			humanoid.rotation.x = 0.0
		elif hurt_react > 0.0:
			humanoid.rotation.x = -0.38 * (hurt_react / 0.32)
		elif _hurt_lean_prev:
			humanoid.rotation.x = 0.0
		_hurt_lean_prev = hurt_react > 0.0
	if dying:
		_die_left -= delta
		velocity = Vector3.ZERO
		if _die_left <= 0.0 and not manual_respawn:
			respawn()
		return
	if Boot.map_open or match_controls_locked:
		_resume_from_modal = true
		_clear_control_latches()
		_stop_saw()
		return
	if chat_controls_locked:
		_resume_from_modal = true
		_clear_control_latches()
	else:
		_update_modal_release_gate()
		if Input.is_action_just_pressed("weapon_unarmed"):
			_set_weapon("")
		elif Input.is_action_just_pressed("weapon_ak"):
			_set_weapon("ak")
		elif Input.is_action_just_pressed("weapon_m4"):
			_set_weapon("m4")
		elif Input.is_action_just_pressed("weapon_scar"):
			_set_weapon("scar")
		elif Input.is_action_just_pressed("weapon_tavor"):
			_set_weapon("tavor")
		elif Input.is_action_just_pressed("weapon_rattler"):
			_set_weapon("rattler")
		elif Input.is_action_just_pressed("weapon_uzi"):
			_set_weapon("uzi")
		elif Input.is_action_just_pressed("weapon_rpg"):
			_set_weapon("rpg")
		elif Input.is_action_just_pressed("weapon_glock"):
			_set_weapon("glock")
		elif Input.is_action_just_pressed("weapon_mpx"):
			_set_weapon("mpx")
		elif Input.is_action_just_pressed("weapon_m18"):
			_set_weapon("m18")
		elif Input.is_action_just_pressed("weapon_hti"):
			_set_weapon("hti")
		elif Input.is_action_just_pressed("weapon_m99"):
			_set_weapon("m99")
		elif Input.is_action_just_pressed("weapon_xm500"):
			_set_weapon("xm500")
		elif Input.is_action_just_pressed("weapon_svch"):
			_set_weapon("svch")
		elif Input.is_action_just_pressed("weapon_ballista"):
			_set_weapon("ballista")
		elif Input.is_action_just_pressed("weapon_bolt"):
			_set_weapon("bolt")
		elif Input.is_action_just_pressed("weapon_lmg_tan"):
			_set_weapon("lmg_tan")
		elif Input.is_action_just_pressed("weapon_lmg_black"):
			_set_weapon("lmg_black")
		elif Input.is_action_just_pressed("weapon_mossberg"):
			_set_weapon("mossberg")
		elif Input.is_action_just_pressed("weapon_gauge12"):
			_set_weapon("gauge12")
		elif Input.is_action_just_pressed("weapon_mac1014"):
			_set_weapon("mac1014")
		elif Input.is_action_just_pressed("weapon_sawed_off"):
			_set_weapon("sawed_off")
		elif Input.is_action_just_pressed("weapon_chainsaw"):
			_set_weapon("chainsaw")
		elif Input.is_action_just_pressed("weapon_deagle"):
			_set_weapon("deagle")
		elif Input.is_action_just_pressed("weapon_cal50"):
			_set_weapon("cal50")
		elif Input.is_action_just_pressed("weapon_next"):
			_cycle_weapon(1)
		elif Input.is_action_just_pressed("weapon_prev"):
			_cycle_weapon(-1)
	var up := _movement_up()
	up_direction = up
	Boot.align_to_up(self, up)

	var radial := velocity.dot(up)
	var tangent := velocity - up * radial

	if not is_on_floor():
		radial -= GRAVITY * delta
	elif not chat_controls_locked and not practice_challenge and not _modal_held_actions.has(&"jump") and Input.is_action_just_pressed("jump"):
		radial = JUMP_VELOCITY

	var input := Vector2.ZERO if practice_challenge or chat_controls_locked else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var crouching := _update_stance_inputs()
	var moving := input.length() > 0.1
	var aiming_pose := is_aiming()
	var sprinting := _update_sprint(delta, moving, crouching, aiming_pose)
	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif tactical:
		speed = TAC_SPRINT_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	var forward := cam_forward - up * cam_forward.dot(up)
	if forward.length() < 0.001:
		forward = -global_transform.basis.z
		forward = forward - up * forward.dot(up)
	forward = forward.normalized()
	var right := forward.cross(up).normalized()
	var wish := (right * input.x + forward * (-input.y))
	if wish.length() > 1.0:
		wish = wish.normalized()
	var accel := ACCEL if is_on_floor() else AIR_ACCEL
	var target := wish * speed
	tangent = tangent.move_toward(target, accel * delta)
	if input.length() < 0.1 and is_on_floor():
		tangent = tangent.move_toward(Vector3.ZERO, ACCEL * delta)

	velocity = tangent + up * radial
	move_and_slide()
	_track_landing(delta, -radial, aiming_pose)

	up = _movement_up()
	up_direction = up
	var planar := velocity - up * velocity.dot(up)
	var camera := get_viewport().get_camera_3d()
	var view_dir := -camera.global_basis.z if camera else forward
	var shooting := not chat_controls_locked and (Input.is_action_pressed("attack") or _pending_shot or _fire_cd > 0.0)
	# In shoulder view the camera sets aim, not the direction the feet travel.
	# Keep the existing free turn during a sprint until the player raises the weapon.
	var shoulder_aim := camera != null and weapon != "" and (not sprinting or shooting or aiming_pose)
	if shoulder_aim:
		var aim_forward := view_dir.slide(up)
		aim_forward = aim_forward.normalized() if aim_forward.length_squared() > 0.001 else forward
		# Ease the feet back after free-running, but never make the shot wait for the turn.
		_turning_from_sprint = (_turning_from_sprint or net_sprinting) and not (shooting or aiming_pose)
		if _turning_from_sprint and (-global_basis.z).dot(aim_forward) < 0.9986:
			_ease_facing(up, aim_forward, delta)
		else:
			_turning_from_sprint = false
			Boot.face_direction(self, up, aim_forward)
	elif practice_challenge:
		Boot.face_direction(self, up, forward)
	elif planar.length() > 0.2:
		_ease_facing(up, planar, delta)
	else:
		Boot.align_to_up(self, up)
	# Resolve shots only after the body is facing the same direction as the reticle.
	_tick_combat(delta)
	if sprinting and weapon != "" and not _pending_shot and not Input.is_action_pressed("attack"):
		_raise_left = maxf(_raise_left, TAC_TO_FIRE if tactical else SPRINT_TO_FIRE)
	var raising := weapon != "" and (aiming_pose or shooting)
	humanoid.set_sprint_style(tactical and sprinting, raising)
	var reload_phase := -1.0
	if _reloading:
		reload_phase = 1.0 - _reload_left / reload_time()
	var pitch := asin(clampf(view_dir.dot(up), -1.0, 1.0)) if camera else 0.0
	# Animate actual travel (including when a wall stops the capsule), not
	# requested speed. Keep acceleration and combat movement unchanged.
	var travel := get_real_velocity().slide(up)
	humanoid.set_player_stance(crouching, travel, shoulder_aim and is_on_floor())
	humanoid.set_weapon_pose(reload_phase, pitch)
	humanoid.animate(delta, travel.length(), sprinting, is_on_floor(), crouching, weapon != "")
	net_speed = travel.length()
	net_sprinting = sprinting
	net_tactical = tactical and sprinting
	net_crouching = crouching
	net_raising = raising
	net_pitch = pitch
	if camera_rig:
		camera_rig.set_framing(crouching, aiming_pose, tactical and sprinting)


func equip_weapon(kind: String) -> void:
	if kind in Weapons.ORDER:
		_set_weapon(kind)


func _set_weapon(kind: String) -> void:
	if practice_challenge and kind != "m4":
		return
	if kind == weapon or not has_weapon(kind):
		return
	_reloading = false
	_reload_left = 0.0
	_dry_held = false
	_stop_saw()
	_pending_shot = false
	_aim_latched = false
	weapon = kind
	_ensure_ammo(kind)
	if humanoid and humanoid.has_method("set_weapon"):
		humanoid.set_weapon(kind)
	_casing_wait = -1.0
	if _audio and _audio.has_method("ready_weapon"):
		_audio.ready_weapon(kind)


func has_weapon(kind: String) -> bool:
	return kind == "" or owned_weapons.is_empty() or kind in owned_weapons


func _cycle_weapon(step: int) -> void:
	var order: Array[String] = Weapons.ORDER.filter(has_weapon)
	var index := order.find(weapon)
	if index < 0:
		index = 0
	_set_weapon(order[(index + step + order.size()) % order.size()])


func net_state() -> Dictionary:
	var pos := global_position
	var q := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var rl := -1.0
	if _reloading and weapon != "":
		rl = 1.0 - _reload_left / reload_time()
	return {
		"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)],
		"s": snappedf(net_speed, 0.1),
		"spr": net_sprinting,
		"tac": net_tactical,
		"cr": net_crouching,
		"fl": is_on_floor(),
		"raise": net_raising,
		"rl": snappedf(rl, 0.01),
		"pitch": snappedf(net_pitch, 0.01),
		"w": weapon,
		"dn": dying,
	}

