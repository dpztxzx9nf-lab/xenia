extends RefCounted
## What the last jump, slide, start and stop came to, measured from the body itself.

const STILL := 0.15
const ALMOST := 0.95  # Of the speed that is asked for: from here on it counts as reached.

var speed := 0.0
var climb := 0.0
var state := "Standing"
var jump := {}  # high, far, long
var slide := {}  # far, long, from
var fall := 0.0
var start_time := 0.0
var stop_time := 0.0
var stop_far := 0.0

var _in_air := false
var _air := 0.0
var _left := Vector3.ZERO
var _peak := 0.0
var _sliding := false
var _slid := 0.0
var _slide_from := Vector3.ZERO
var _slide_speed := 0.0
var _starting := -1.0
var _stopping := -1.0
var _stop_from := Vector3.ZERO
var _stop_reached := 0.0
var _last := Vector3.INF


func forget() -> void:
	_last = Vector3.INF
	_in_air = false
	_sliding = false
	_starting = -1.0
	_stopping = -1.0


## Once a physics step, after the player has moved.
func note(player: CharacterBody3D, delta: float) -> void:
	var here := player.global_position
	if _last != Vector3.INF and here.distance_to(_last) > 1.5:
		forget()  # Carried off to another part of the room.
	_last = here
	var real := player.get_real_velocity()
	var before := speed
	speed = Vector2(real.x, real.z).length()
	climb = real.y
	var tech: Node = player.movement_tech
	var held := is_instance_valid(player.traversal)
	var grounded: bool = player.is_on_floor() or held or tech.climbing()
	_note_air(here, grounded, delta)
	_note_slide(here, tech.state == tech.Move.SLIDE, delta)
	_note_pace(player, here, before, grounded and not _sliding, delta)
	state = _name_state(player, tech, held)


func _note_air(here: Vector3, grounded: bool, delta: float) -> void:
	if not grounded:
		if not _in_air:
			_in_air = true
			_air = 0.0
			_left = here
			_peak = here.y
		_air += delta
		_peak = maxf(_peak, here.y)
	elif _in_air:
		_in_air = false
		if _air > 0.12:
			jump = {"high": _peak - _left.y, "far": Vector2(here.x - _left.x, here.z - _left.z).length(), "long": _air}
			fall = _peak - here.y


func _note_slide(here: Vector3, now: bool, delta: float) -> void:
	if now and not _sliding:
		_slid = 0.0
		_slide_from = here
		_slide_speed = speed
	if now:
		_slid += delta
	elif _sliding:
		slide = {"far": here.distance_to(_slide_from), "long": _slid, "from": _slide_speed}
	_sliding = now


# From standing to full speed, and from letting go of the keys to standing.
func _note_pace(player: CharacterBody3D, here: Vector3, before: float, grounded: bool, delta: float) -> void:
	var asked: bool = not player.overlay_locked and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.1
	if not grounded:
		_starting = -1.0
		_stopping = -1.0
		return
	if asked:
		_stopping = -1.0
		if _starting < 0.0 and before < STILL:
			_starting = 0.0
		if _starting >= 0.0:
			_starting += delta
			var goal: float = player.TAC_SPRINT_SPEED if player.tactical else (player.SPRINT_SPEED if player.net_sprinting else (player.CROUCH_SPEED if player.net_crouching else player.WALK_SPEED))
			if speed >= goal * ALMOST:
				start_time = _starting
				_starting = -INF  # Until the next time they stand.
	else:
		_starting = -1.0
		if _stopping < 0.0 and before > 1.0:
			_stopping = 0.0
			_stop_from = here
		if _stopping >= 0.0:
			_stopping += delta
			if speed < STILL:
				stop_time = _stopping
				stop_far = here.distance_to(_stop_from)
				_stopping = -1.0


func _name_state(player: CharacterBody3D, tech: Node, held: bool) -> String:
	if held:
		return "Holding on"
	if tech.state != tech.Move.NONE:
		return ["", "Sliding", "Diving", "Skidding", "Getting up", "Vaulting", "Climbing"][tech.state]
	if not player.is_on_floor():
		return "In the air"
	if player.net_prone:
		return "Lying down"
	if player.net_crouching:
		return "Crouched"
	if speed < STILL:
		return "Standing"
	return "Tactical sprint" if player.net_tactical else ("Sprinting" if player.net_sprinting else "Walking")
