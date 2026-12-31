extends Node
## Standing, crouched and prone. player.gd still walks; this lowers the capsule and the eye,
## checks the ceiling before standing up, and keeps crawl speed believable.
##
## Hold crouch to crouch. A second tap of crouch, or Z while already crouched, goes prone.
## With toggle-crouch on, keep holding crouch to drop prone. Z still pings while standing.

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.18
const PRONE_HEIGHT := 0.58
const STAND_RADIUS := 0.32
static var PRONE_SPEED := 0.92
const HOLD_TO_PRONE := 0.38
const EYE_PRONE := 1.18
const Sounds := preload("res://scripts/stealth/stealth_sounds.gd")
const Clearance := preload("res://scripts/stance_clearance.gd")

enum Stance { STAND, CROUCH, PRONE }

var body: CharacterBody3D
var stance := Stance.STAND
var prone_weight := 0.0

var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _hold := 0.0
var _z_was := false
var _crouch_was := false
## After a dive the body stays prone until crouch, jump or sprint asks to rise.
var prone_latched := false
## QA and scripted drops. Below zero, input owns the stance.
var forced := -1


func setup(player: CharacterBody3D) -> void:
	body = player
	name = "StealthStance"
	_find_shape()
	_ensure_action()


func holds_capsule() -> bool:
	return stance != Stance.STAND or prone_weight > 0.02


func is_prone() -> bool:
	return stance == Stance.PRONE


func is_crouch() -> bool:
	return stance == Stance.CROUCH


func is_low() -> bool:
	return stance != Stance.STAND


func crawl_speed() -> float:
	return PRONE_SPEED


func ads_crawl_speed() -> float:
	return PRONE_SPEED * 0.52


func blocks_jump() -> bool:
	return false


func enter_prone(latch := true) -> void:
	_go(Stance.PRONE)
	if stance == Stance.PRONE:
		prone_latched = latch


func try_stand() -> bool:
	if stance == Stance.STAND:
		prone_latched = false
		return true
	if not _can_rise(STAND_HEIGHT):
		return false
	_go(Stance.STAND)
	if stance == Stance.STAND:
		prone_latched = false
	return stance == Stance.STAND


func try_crouch() -> bool:
	if stance == Stance.CROUCH:
		prone_latched = false
		return true
	if stance == Stance.PRONE and not _can_rise(CROUCH_HEIGHT):
		return false
	if stance == Stance.STAND:
		_go(Stance.CROUCH)
		return true
	_go(Stance.CROUCH)
	if stance == Stance.CROUCH:
		prone_latched = false
	return stance == Stance.CROUCH


func blocks_sprint() -> bool:
	return stance != Stance.STAND


## Called with the crouch the rest of the player already asked for. Returns whether the
## body should still count as crouched for speed, pose and footsteps.
func filter_crouch(delta: float, crouching: bool, locked: bool) -> bool:
	if body == null:
		return crouching
	var tapped := crouching and not _crouch_was
	_crouch_was = crouching
	if locked or body.dying or body.traversal or is_instance_valid(body.ride_vehicle):
		_hold = 0.0
		if stance != Stance.STAND:
			try_stand()
		return crouching
	if forced >= 0:
		if forced < stance and not _can_rise(CROUCH_HEIGHT if forced == Stance.CROUCH else STAND_HEIGHT):
			return stance != Stance.STAND
		stance = forced
		return stance != Stance.STAND
	if body.movement_tech and body.movement_tech.busy():
		return crouching
	var z_now := Input.is_physical_key_pressed(KEY_Z)
	var z_tap := z_now and not _z_was
	_z_was = z_now
	var toggle := bool(Settings.get_value("toggle_crouch"))
	if stance == Stance.PRONE:
		_hold = 0.0
		if tapped or z_tap:
			try_crouch()
		elif not prone_latched and not crouching and not toggle:
			try_stand()
		elif not prone_latched and toggle and not crouching:
			try_stand()
		return stance != Stance.STAND
	if crouching:
		_hold += delta
		var drop := z_tap or (stance == Stance.CROUCH and tapped) \
				or (toggle and stance == Stance.CROUCH and _hold >= HOLD_TO_PRONE)
		if drop:
			_go(Stance.PRONE)
			_hold = 0.0
			return true
		_go(Stance.CROUCH)
		return true
	_hold = 0.0
	if stance == Stance.CROUCH and not _can_rise(STAND_HEIGHT):
		return true
	if stance == Stance.PRONE and not _can_rise(CROUCH_HEIGHT):
		return true
	try_stand()
	return stance != Stance.STAND


func after_move(delta: float) -> void:
	if body == null:
		return
	if body.movement_tech and body.movement_tech.busy():
		return
	_find_shape()
	var goal := STAND_HEIGHT
	if stance == Stance.PRONE:
		goal = PRONE_HEIGHT
	elif stance == Stance.CROUCH:
		goal = CROUCH_HEIGHT
	_set_capsule_toward(goal, delta, 14.0)
	prone_weight = move_toward(prone_weight, 1.0 if stance == Stance.PRONE else 0.0, delta / 0.16)
	if body.humanoid and body.humanoid.has_method("set_move_tech_pose"):
		var tech_kind := "" if body.movement_tech == null else String(body.movement_tech.pose_kind)
		if prone_weight > 0.01 and tech_kind == "":
			body.humanoid.set_move_tech_pose("prone", prone_weight)
		elif prone_weight <= 0.01 and tech_kind == "" and stance != Stance.PRONE:
			body.humanoid.set_move_tech_pose("", 0.0)
	if body.camera_rig and body.camera_rig.has_method("set_move_tech") and stance == Stance.PRONE:
		body.camera_rig.set_move_tech(EYE_PRONE, 0.0)


func force(next: int) -> void:
	forced = next
	if next < 0:
		return
	if next < stance and not _can_rise(CROUCH_HEIGHT if next == Stance.CROUCH else STAND_HEIGHT):
		return
	var was := stance
	stance = next
	if next != Stance.PRONE:
		prone_latched = false
	if next == Stance.PRONE and was != Stance.PRONE:
		Sounds.play("prone", body.global_position if body else Vector3.ZERO)


func capsule_height() -> float:
	return _capsule.height if _capsule else STAND_HEIGHT


func _go(next: int) -> void:
	if stance == next:
		return
	if next < stance and not _can_rise(CROUCH_HEIGHT if next == Stance.CROUCH else STAND_HEIGHT):
		return
	var was := stance
	stance = next
	if next != Stance.PRONE:
		prone_latched = false
	if next == Stance.PRONE and was != Stance.PRONE and body:
		Sounds.play("prone", body.global_position)


func _can_rise(height: float) -> bool:
	return Clearance.can_rise(body, height)


func _find_shape() -> void:
	if body == null:
		return
	for child in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is CapsuleShape3D:
			_shape = child
			_capsule = _shape.shape as CapsuleShape3D
			return


func _set_capsule_toward(height: float, delta: float, rate: float) -> void:
	if _capsule == null or _shape == null:
		return
	height = maxf(height, STAND_RADIUS * 2.0 + 0.02)
	var now := lerpf(_capsule.height, height, 1.0 - exp(-rate * delta))
	_capsule.height = now
	_shape.position = body.up_direction * (now * 0.5)


func _ensure_action() -> void:
	if InputMap.has_action("prone"):
		return
	InputMap.add_action("prone")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Z
	InputMap.action_add_event("prone", key)
