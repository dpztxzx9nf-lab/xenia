extends RefCounted
## A dog in a pod of scripts/tunnel_transit. It goes in through the doors behind its person, sits or lies
## in the aisle, and goes out after them. All of it is in the space of the pod, so the dog is as still
## in there at full speed as it is at the platform. companion_dog.gd has one of these while it is aboard.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Poses := preload("res://scripts/wildlife/dog_poses.gd")

const FLOOR := 0.03
const ASIDE := 0.34  # From the middle of the aisle: two lie next to each other.
const SQUEEZED := 0.53  # As far as it makes way for somebody who walks by.
const COMES := 9.0  # Metres from the doors from where it walks in by itself.
const BRISK := 8.5
## Across the pod and along it. +y is the end away from the open doors.
const PLACES: Array[Vector2] = [Vector2(-ASIDE, 1.75), Vector2(ASIDE, 1.75), Vector2(-ASIDE, 0.45), Vector2(ASIDE, 0.45), Vector2(-ASIDE, -0.85), Vector2(ASIDE, -0.85)]

var pod: Node3D
var at := Vector3.ZERO
var yaw := 0.0
var _dog: Node3D
var _way: Array[Vector3] = []  # What is left of the way in or out.
var _place := Vector2.ZERO
var _out := false
var _rests := 0.0
var _after := 0.0  # Seconds that it lets the others go first.


## Whether it can walk in from where it is, in the space of that pod.
static func can_walk(cabin: Dictionary, spot: Vector3) -> bool:
	var end: float = cabin["end"]
	return absf(spot.y) < 1.0 and spot.z * end > -Sites.POD_LONG and Vector2(spot.x, spot.z - end * Sites.POD_LONG).length() < COMES


func _init(dog: Node3D, cabin: Dictionary) -> void:
	_dog = dog
	pod = cabin["pod"]
	var end: float = cabin["end"]
	var own := pod.global_transform.orthonormalized().affine_inverse() * dog.global_transform
	at = own.origin
	var ahead := own.basis * Vector3.FORWARD
	yaw = atan2(-ahead.x, -ahead.z)
	_place = _free_place(end)
	dog.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # It is placed on every frame.
	if cabin["moving"]:
		# Too late for the doors. Nobody is left behind for that.
		at = Vector3(_place.x, FLOOR, _place.y)
		yaw = _faces(end)
		return
	if at.z * end > Sites.POD_LONG:
		_way.append(Vector3(0, FLOOR, end * (Sites.POD_LONG + 1.0)))
	_way.append(Vector3(signf(_place.x) * ASIDE, FLOOR, end * 2.5))
	_way.append(Vector3(_place.x, FLOOR, _place.y))


# The first one that no dog has, this player's or a friend's.
func _free_place(end: float) -> Vector2:
	var taken: Array[Vector2] = []
	for other: Node3D in _dog.life.guests.everybodys():
		var ride: RefCounted = other.get("ride")
		if other == _dog:
			continue
		if ride and ride.pod == pod:
			taken.append(ride._place)
		elif not ride:
			var spot := pod.global_transform.affine_inverse() * other.global_position
			if absf(spot.x) < Sites.POD_HALF and absf(spot.z) < Sites.POD_LONG:
				taken.append(Vector2(spot.x, spot.z))
	# Two players who get in at once do not both start with the same one.
	var first := absi(Net.local_id) * 2
	for k in PLACES.size():
		var place := PLACES[(first + k) % PLACES.size()]
		var mine := Vector2(place.x, place.y * -end)
		if taken.all(func(spot: Vector2) -> bool: return spot.distance_to(mine) > 0.5):
			return mine
	return Vector2(PLACES[_dog.soul % PLACES.size()].x, PLACES[_dog.soul % PLACES.size()].y * -end)


# Towards the doors that were open, where its person is.
static func _faces(end: float) -> float:
	return 0.0 if end < 0.0 else PI


## One drawn frame. `cabin` is where the player is. False once it is out on the platform.
func tick(delta: float, cabin: Dictionary, moving: bool, end: float) -> bool:
	var stays: bool = cabin.get("pod") == pod and _dog.order == _dog.Order.FOLLOW
	if not stays and not moving and not _out:
		_out = true
		_after = 0.12 + 0.35 * maxi(_dog.crew.dogs.find(_dog), 0)
		var side: float = signf(at.x) if absf(at.x) > 0.05 else 1.0
		_way = [Vector3(side * 0.2, FLOOR, end * 2.5), Vector3(side * 0.25, FLOOR, end * (Sites.POD_LONG + 1.0)), Vector3(side * 0.6, FLOOR, end * (Sites.POD_LONG + 1.9))]
	elif stays and _out:
		# They have gone in again.
		_out = false
		_way = [Vector3(_place.x, FLOOR, _place.y)]
	if moving and not _way.is_empty():
		_way.clear()
		at = Vector3(_place.x, FLOOR, _place.y)
		yaw = _faces(end)
	while not _way.is_empty() and at.distance_to(_way[0]) < 0.03:
		_way.pop_front()
	_after = maxf(0.0, _after - delta)
	var goal := at
	var left := 0.0
	if not _way.is_empty() and _after <= 0.0:
		goal = _way[0]
		left = at.distance_to(goal)
		for k in range(1, _way.size()):
			left += _way[k - 1].distance_to(_way[k])
	elif _way.is_empty():
		goal = Vector3(_give_way(), FLOOR, _place.y)
		left = at.distance_to(goal)
	var wants := 0.0
	if left > 0.02:
		wants = clampf(left * (1.6 if _out else 1.3), 0.5 if _way.is_empty() else 1.6, 2.8 if _out else BRISK)
	_dog.speed = move_toward(_dog.speed, wants, 22.0 * delta)
	var step: float = _dog.speed * delta
	while step > 0.0 and left > 0.02:
		var gap := at.distance_to(goal)
		var go := goal - at
		if gap > 0.02 and not _way.is_empty():
			yaw = lerp_angle(yaw, atan2(-go.x, -go.z), 1.0 - exp(-11.0 * delta))
		at = at.move_toward(goal, step)
		step -= gap
		if step >= 0.0 and not _way.is_empty():
			_way.pop_front()
			if _way.is_empty():
				break
			goal = _way[0]
		elif step >= 0.0:
			break
	if _way.is_empty() and not _out:
		yaw = lerp_angle(yaw, _faces(end if not moving else signf(_place.y) * -1.0), 1.0 - exp(-5.0 * delta)) if _rests < 1.0 else yaw
	_rests = _rests + delta if _way.is_empty() and _dog.speed < 0.3 else 0.0
	put()
	return not (_out and _way.is_empty())


# Somebody who stands or walks at its side of the aisle gets a little more of it.
func _give_way() -> float:
	var who: Vector3 = pod.global_transform.affine_inverse() * _dog.life.player.global_position
	return signf(_place.x) * (SQUEEZED if absf(who.z - _place.y) < 0.95 and absf(who.x) < 0.75 else ASIDE)


## Where that is in the world by now, as the pod is drawn between two steps.
func put() -> void:
	_dog.global_transform = pod.get_global_transform_interpolated().orthonormalized() * Transform3D(Basis(Vector3.UP, yaw), at)


## It sits down, and one that takes things easy lies down after a while.
func pose_of(moving: bool) -> int:
	if _rests <= 0.35:
		return Poses.Pose.GO if _dog.speed > 0.3 else Poses.Pose.STAND
	if not moving:
		return Poses.Pose.SIT if _rests > 1.2 and not _out else Poses.Pose.STAND
	return Poses.Pose.LIE if _rests > 2.5 + 5.0 * _dog.nature["lively"] else Poses.Pose.SIT


func end_it() -> void:
	_dog.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	_dog.rotation = Vector3(0, _dog.rotation.y, 0)
	_dog.heading = _dog.forward()
	_dog.reset_physics_interpolation()
