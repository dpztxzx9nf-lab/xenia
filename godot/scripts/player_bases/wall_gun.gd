extends Node3D
## The machine gun on the wall of a base. It is the one that pickups carry, on a post on the walkway,
## and whoever works it stands behind it until they step away: they look where it points, along one
## side of the base and no further. player_base_compound.gd puts it up.
##
## It has hold of the player as a ladder does (`player.traversal`), so it moves them itself, and
## nothing else can be used meanwhile. Other players' games see who is at it from where that player
## stands and what their own state says of a gun, see gun_mount.gd.

const Mount := preload("res://scripts/vehicles/gun_mount.gd")
const Belt := preload("res://scripts/player_bases/wall_gun_hud.gd")
const BOX := AABB(Vector3(-0.35, 0.6, -0.5), Vector3(0.7, 1.15, 1.1))
const ASIDE := 1.15  # Radians to either side.
const BELT_SCRAP := 25  # For a hundred rounds, once there are no more in reach.
const REACH := 2.6  # Metres from which it can be taken.
const SETTLE := 0.28  # Seconds until they stand right behind it.
const THEIRS := 1.4  # Metres from where they would stand that another player counts as being at it.
const LOOKS := 0.15

var base: Node3D
var mount: Mount
var _player: CharacterBody3D
var _eye: Camera3D
var _hud: Belt
var _since := 0.0
var _from := Vector3.ZERO
var _bump := 0.0
var _look_wait := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 92  # Once bodies are posed and the camera knows where it looks.
	mount = Mount.new("wall_gun")
	mount.holder = self
	add_child(mount)


func taken() -> bool:
	return is_instance_valid(mount.user)


func rounds_words(player: Node3D) -> String:
	var bag: Dictionary = player.belts.get(mount.kind, {"mag": mount.gun["belt"], "reserve": mount.gun["spare"]})
	return "%d rounds" % (int(bag["mag"]) + int(bag["reserve"]))


func attach(player: CharacterBody3D) -> bool:
	if taken() or global_position.distance_to(player.global_position) > REACH or not player.hold_to(self):
		return false
	_player = player
	_from = player.global_position
	_since = 0.0
	_bump = 0.0
	mount.take(player, true)
	var rig: Variant = player.get("camera_rig")
	if is_instance_valid(rig):
		var off := _turned(rig)
		rig.yaw -= off - clampf(off, -ASIDE * 0.6, ASIDE * 0.6)
	_hud = Belt.new()
	_hud.gun = self
	add_child(_hud)
	return true


## Step away from it.
func leave() -> void:
	if _player and _player.traversal == self:
		_player.let_go(Vector3.ZERO)
	_clear()


## The wall under it is gone, or the whole base.
func take_down() -> void:
	leave()
	mount.let_go()
	queue_free()


func _exit_tree() -> void:
	leave()


func _clear() -> void:
	if mount.local:
		mount.let_go()
	if _player:
		_own_eye(false)
	_player = null
	if _hud:
		_hud.queue_free()
		_hud = null


func stand() -> Transform3D:
	return global_transform * mount.stand()


# Every physics step, from the player

## Moves whoever works it, and lets them fire. Returns the way they face.
func carry(delta: float) -> Vector3:
	if _player.global_position.distance_to(global_position) > REACH + 1.5:
		# A respawn or a correction: they are no longer here.
		leave.call_deferred()
		return -global_basis.z
	_since += delta
	var place := stand()
	_player.global_position = _from.lerp(place.origin, smoothstep(0.0, SETTLE, _since))
	_player.velocity = Vector3.ZERO
	var free := _free() and _since >= SETTLE
	if free and Input.is_action_just_pressed("reload"):
		_buy()
	mount.work(delta, free)
	return -place.basis.z


func footed() -> bool:
	return true


func _free() -> bool:
	return not (_player.chat_controls_locked or _player.overlay_locked or _player.match_hold or Boot.map_open)


## The last belt is in, or used up. Another one is made of scrap.
func _buy() -> void:
	var rounds := mount.bag()
	if int(rounds["reserve"]) > 0 or mount.reloading > 0.0 or int(rounds["mag"]) >= int(mount.gun["belt"]):
		return
	if base._pay(0, BELT_SCRAP):
		rounds["reserve"] = int(mount.gun["belt"])
	elif _hud:
		_hud.say(base.last_error)


# Every frame

func _process(delta: float) -> void:
	_bump *= exp(-delta * 14.0)
	if _player:
		if not is_instance_valid(_player) or _player.traversal != self:
			_clear()
			return
		if _since >= SETTLE and _free() and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("jump")):
			leave()
			return
		_look()
		_hold(_player, smoothstep(0.0, SETTLE, _since))
		return
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOKS
		_see_who()
	if taken():
		var said: Array = mount.user.at_gun()
		if not said.is_empty():
			mount.follow(said[0], said[1], delta)
			mount.reloading = (1.0 - float(said[2])) * float(mount.gun["reload"]) if float(said[2]) > 0.0 else 0.0
			_hold(mount.user, 1.0)


## How far the player looks to the left of straight out.
func _turned(rig: Node3D) -> float:
	var way: Vector3 = global_basis.inverse() * (Basis(rig._up, rig.yaw) * rig._heading)
	return atan2(-way.x, -way.z)


## The gun goes where they look, and they look no further than it goes.
func _look() -> void:
	var rig: Variant = _player.get("camera_rig")
	if not is_instance_valid(rig):
		return
	var off := _turned(rig)
	var turn := clampf(off, -ASIDE, ASIDE)
	rig.yaw -= off - turn
	rig.pitch = clampf(rig.pitch, mount.lowest(turn), float(mount.gun["high"]))
	mount.point(turn, rig.pitch)
	var eyes: bool = rig.in_eye_view()
	_own_eye(eyes)
	mount.show_hands(eyes)
	if not eyes:
		return
	var aiming: bool = _free() and Input.is_action_pressed("weapon_aim")
	_eye.fov = lerpf(_eye.fov, float(Settings.get_value("fov_first")) * (0.72 if aiming else 1.0), 1.0 - exp(-get_process_delta_time() * 9.0))
	var place := mount.eye()
	place.basis = place.basis * Basis(Vector3.RIGHT, _bump * float(Settings.get_value("shake")) * 0.55)
	_eye.global_transform = (global_transform * place).interpolate_with(rig.camera.global_transform, 1.0 - smoothstep(0.0, SETTLE, _since))


## In first person the view is along the sights, and the camera they walk with rests.
func _own_eye(on: bool) -> void:
	if on == (_eye != null):
		return
	var rig: Node3D = _player.camera_rig
	rig.visible = not on
	if on:
		_eye = Camera3D.new()
		_eye.top_level = true
		_eye.near = 0.045
		_eye.far = rig.camera.far
		_eye.fov = rig.camera.fov
		_eye.cull_mask = rig.camera.cull_mask
		_eye.environment = rig.camera.environment
		_eye.attributes = rig.camera.attributes
		add_child(_eye)
		_eye.make_current()
		return
	if rig.is_inside_tree():
		rig.camera.make_current()
	_eye.queue_free()
	_eye = null


## A round went off.
func bump(kick: float) -> void:
	_bump = minf(_bump + kick, 0.03)
	if _eye == null and is_instance_valid(_player.camera_rig):
		_player.camera_rig.add_shake(kick * 0.4, randf_range(-kick, kick) * 0.2, 12.0)


## Their hands on the handles.
func _hold(who: Node3D, share: float) -> void:
	var human: Variant = who.get("humanoid")
	if not is_instance_valid(human) or not human.visible or not human.has_method("_reach_arm"):
		return
	for limb: Array in mount.limbs():
		human._reach_arm(limb[0], limb[1], limb[2], (human._bone_pos(limb[2]) as Vector3).lerp(limb[3], share), (human._bone_pos(limb[1]) as Vector3).lerp(limb[4], share))


## Another player who stands here and says that they are at a gun.
func _see_who() -> void:
	var world: Variant = base.get("_world")
	if world == null and base.get_parent():
		world = base.get_parent().get("_world")
	var there: Node3D = null
	if world and world.get("remotes") is Dictionary:
		for friend: Variant in world.remotes.values():
			if is_instance_valid(friend) and not is_instance_valid(friend.ride_vehicle) and not friend.at_gun().is_empty() and friend.global_position.distance_to(stand().origin) < THEIRS:
				there = friend
	if there == mount.user:
		return
	if is_instance_valid(mount.user):
		mount.user.wall_gun = null
	mount.let_go()
	if there:
		mount.take(there, false)
		there.wall_gun = mount
