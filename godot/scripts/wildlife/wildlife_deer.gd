extends "res://scripts/wildlife/wild_animal.gd"
## A deer. It grazes with its head down, looks up at whatever it hears or sees, and bolts away
## from anything loud or close with its white tail up.

enum Mood { GRAZE, ALERT, BOLT }

const WALK := 1.05
const BOLT := 12.5
const SIGHT := Vector3(7.0, 17.0, 30.0)  # Somebody crouching, walking or sprinting.
const WOLF_SIGHT := 26.0
const LOOK_EVERY := 0.2
const RANGE := 34.0  # How far it strays from its meadow.

var mood := Mood.GRAZE
## Away from here is where it runs, in world metres.
var scared_of := Vector3.ZERO
var home := Vector3.ZERO

var _look_wait := randf() * LOOK_EVERY
var _mood_left := 0.0
var _graze_left := 0.0
var _stroll_left := 0.0


func _ready() -> void:
	super()
	full_health = 2.6 if coat == "buck" else 2.1
	health = full_health
	home = position
	agile = 4.2
	_acceleration = 11.0
	_graze_left = life.dice.randf_range(3.0, 9.0)
	add_to_group(&"wildlife")
	rig.neck = -2.25
	rig.snap()


func think(delta: float) -> void:
	_mood_left -= delta
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_notice()
	match mood:
		Mood.GRAZE:
			_graze(delta)
		Mood.ALERT:
			wanted_speed = 0.0
			rig.neck = 0.22
			rig.head = 0.0
			rig.ears = 1.0
			rig.tail = 0.35
			watch(scared_of)
			if _mood_left <= 0.0:
				_calm_down()
		Mood.BOLT:
			wanted_speed = BOLT
			var out := (position - scared_of) * Vector3(1, 0, 1)
			var way := out.normalized() if out.length() > 0.5 else forward()
			# Not in a straight line: it jinks a little as it goes.
			heading = way.rotated(Vector3.UP, sin(_mood_left * 1.7 + float(get_instance_id() % 7)) * 0.28)
			rig.neck = 0.05
			rig.head = 0.0
			rig.ears = -0.6
			rig.tail = 1.0
			rig.look = 0.0
			if _mood_left <= 0.0:
				# Once clear it stops and looks back.
				home = position
				mood = Mood.ALERT
				_mood_left = life.dice.randf_range(4.0, 7.0)


func _graze(delta: float) -> void:
	rig.ears = 0.1
	rig.tail = 0.0
	rig.look = 0.0
	if _stroll_left > 0.0:
		_stroll_left -= delta
		wanted_speed = WALK
		rig.neck = -0.45
		rig.head = 0.0
		if _stroll_left <= 0.0:
			_graze_left = life.dice.randf_range(5.0, 12.0)
		return
	wanted_speed = 0.0
	_graze_left -= delta
	# Head down in the grass, tearing at it.
	rig.neck = -2.25
	rig.head = 0.10 + 0.13 * sin(_graze_left * 5.2)
	if _graze_left <= 0.0:
		_stroll_left = life.dice.randf_range(1.6, 4.0)
		if flat_gap(home) > RANGE:
			head_for(home)
		else:
			heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.3, 1.3))


func _calm_down() -> void:
	mood = Mood.GRAZE
	_stroll_left = 0.0
	_graze_left = life.dice.randf_range(4.0, 9.0)


func _notice() -> void:
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise:
		var at: Vector3 = life.to_local(noise.position)
		if life.is_loud(noise):
			bolt(at)
			return
		worry(at)
	for who: Array in life.people():
		var gap := position.distance_to(who[0])
		var sees: float = [SIGHT.x, SIGHT.y, SIGHT.z][who[1]]
		if gap < sees * 0.55:
			bolt(who[0])
			return
		if gap < sees:
			worry(who[0])
	for wolf: Node3D in life.wolves:
		if is_instance_valid(wolf) and not wolf.dead and position.distance_to(wolf.position) < WOLF_SIGHT:
			bolt(wolf.position)
			return


## Something is there. Listen, and get ready to go.
func worry(at: Vector3) -> void:
	if mood == Mood.BOLT:
		return
	scared_of = at
	mood = Mood.ALERT
	_mood_left = maxf(_mood_left, 3.5)


func bolt(from: Vector3) -> void:
	if mood != Mood.BOLT and away < 90.0:
		Audio.play("snort", global_position + Vector3.UP * 1.2)
	mood = Mood.BOLT
	scared_of = from
	_mood_left = life.dice.randf_range(5.0, 7.5)
	_stroll_left = 0.0


func hurt_by(from: Vector3) -> void:
	life.startle_herd(self, life.to_local(from))


func called() -> String:
	return "Deer"


## What dressing it gives.
func yields() -> Dictionary:
	return {"venison": 4 if coat == "buck" else 3, "scrap": 14 if coat == "buck" else 10, "hide": "Deer Hide", "pelt": "deer_hide"}
