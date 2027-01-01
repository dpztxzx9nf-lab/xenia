extends "res://scripts/wildlife/wild_animal.gd"
## A wild boar. A sounder of two or three roots its way through the brush. One that is crowded
## paws the ground, then comes in a straight line with its head down, runs on past and turns for
## another go. It cannot turn at that speed, so a step aside is worth more than running.

enum Mood { ROOT, WARN, CHARGE, PAST, FLEE }

const AMBLE := 1.0
const TROT := 3.0
const CHARGE_SPEED := 10.8
const CROWDED := Vector3(5.0, 9.0, 14.0)  # Somebody creeping, walking or sprinting.
const PAW := 0.85
const HIT := 1.35
const PLAYER_HURT := 17.0
const ZOMBIE_HURT := 0.9
const PASSES := 3
const GIVE_UP := 34.0
const RANGE := 48.0
const THINK_EVERY := 0.2

var mood := Mood.ROOT
var home := Vector3.ZERO
var prey: Node3D
var scared_of := Vector3.ZERO
var hits := 0

var _think_wait := randf() * THINK_EVERY
var _left := 0.0
var _passes := 0
var _stroll_left := 0.0
var _struck := false


func _ready() -> void:
	super()
	full_health = 3.6 if not young() else 0.9
	health = full_health
	home = position
	_acceleration = 13.0
	add_to_group(&"wildlife")


func young() -> bool:
	return coat == "piglet"


func pitch() -> float:
	return 1.0 if not young() else 1.7


func called() -> String:
	return "Wild Boar" if not young() else "Piglet"


func think(delta: float) -> void:
	_left -= delta
	_think_wait -= delta
	if _think_wait <= 0.0:
		_think_wait = THINK_EVERY
		if mood == Mood.ROOT:
			_notice()
	if mood in [Mood.WARN, Mood.CHARGE, Mood.PAST] and not _is_open(prey):
		_settle_down()
	agile = 1.1 if mood == Mood.CHARGE else 4.5
	match mood:
		Mood.ROOT:
			_root(delta)
		Mood.WARN:
			head_for(life.to_local(prey.global_position))
			wanted_speed = 0.0
			_hold(-0.55 + 0.12 * sin(_left * 16.0), -0.6)
			if _left <= 0.0:
				_go()
		Mood.CHARGE:
			_charge()
		Mood.PAST:
			wanted_speed = TROT
			_hold(-0.2, -0.3)
			if _left <= 0.0:
				if _passes >= PASSES or position.distance_to(life.to_local(prey.global_position)) > GIVE_UP:
					flee(life.to_local(prey.global_position))
				else:
					_square_up()
		Mood.FLEE:
			wanted_speed = CHARGE_SPEED * 0.85
			head_for(position * 2.0 - scared_of)
			_hold(-0.05, -0.6)
			rig.tail = 0.8
			if _left <= 0.0:
				home = position
				_settle_down()


func _hold(neck: float, ears: float) -> void:
	rig.neck = neck
	rig.head = 0.0
	rig.ears = ears
	rig.look = 0.0
	rig.tail = 0.0
	wild.graze = 0.0
	wild.bed = 0.0
	wild.jaw = 0.2 if ears < -0.9 else 0.0


## Snout down in the leaves, a few steps at a time.
func _root(delta: float) -> void:
	_stroll_left -= delta
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(4.0, 9.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.4, 1.4))
		if flat_gap(home) > RANGE:
			head_for(home)
		if away < 60.0 and life.dice.randf() < 0.4:
			cry("grunt")
	wanted_speed = AMBLE if _stroll_left > 2.5 else 0.0
	_hold(-0.3, 0.2)
	wild.graze = 1.0


func _notice() -> void:
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise and life.is_loud(noise):
		flee(life.to_local(noise.position))
		return
	var smell: Array = life.hunt.scent_at(position)
	if not smell.is_empty() and smell[1] > Hunt.ALARMS:
		flee(smell[0])
		return
	for who: Array in life.people():
		if position.distance_to(who[0]) < float([CROWDED.x, CROWDED.y, CROWDED.z][who[1]]):
			var body: Node3D = life.person_at(life.to_global(who[0]))
			if body and life.own_health and not young():
				attack(body)
			else:
				flee(who[0])
			return
	for body: Node3D in life.wolf_prey():
		if body is Zombie and not young() and position.distance_to(life.to_local(body.global_position)) < CROWDED.y:
			attack(body)
			return


func attack(whom: Node3D) -> void:
	prey = whom
	_passes = 0
	_square_up()


func _square_up() -> void:
	mood = Mood.WARN
	_left = PAW
	cry("grunt")


func _go() -> void:
	mood = Mood.CHARGE
	_passes += 1
	_struck = false
	_left = clampf(position.distance_to(life.to_local(prey.global_position)) / CHARGE_SPEED + 0.7, 1.0, 3.4)
	cry("squeal")


func _charge() -> void:
	var at := life.to_local(prey.global_position) as Vector3
	wanted_speed = CHARGE_SPEED
	_hold(-0.5, -1.0)
	# It aims until it is close, and is committed after that.
	if position.distance_to(at) > 4.0:
		head_for(at)
	if not _struck and position.distance_to(at) < HIT:
		_struck = true
		_gore()
		_left = minf(_left, 0.7)
	if _left <= 0.0:
		mood = Mood.PAST
		_left = 0.9


func _gore() -> void:
	hits += 1
	snap_at()
	life.hurt(prey, self, PLAYER_HURT, ZOMBIE_HURT)
	if prey is Zombie:
		provoke(prey)


func flee(from: Vector3) -> void:
	if mood != Mood.FLEE and away < 90.0:
		cry("squeal")
	mood = Mood.FLEE
	scared_of = from
	prey = null
	_left = life.dice.randf_range(4.5, 7.0)


func _settle_down() -> void:
	mood = Mood.ROOT
	prey = null
	_stroll_left = 0.0


func _is_open(whom: Variant) -> bool:
	return life.is_open(whom)


## A hurt boar goes for whoever did it, unless it is nearly done for or cannot get at them.
func hurt_by(from: Vector3) -> void:
	hit_from = from
	var by: Node3D = life.person_at(from)
	if health < full_health * 0.3 or by == null or young() or not life.own_health or position.distance_to(life.to_local(from)) > GIVE_UP:
		flee(life.to_local(from))
	elif mood not in [Mood.WARN, Mood.CHARGE]:
		attack(by)


func yields() -> Dictionary:
	if young():
		return {"venison": 1, "scrap": 3, "hide": "Boar Hide", "pelt": "boar_hide", "meat": "Boar Meat"}
	return {"venison": 3, "scrap": 12, "hide": "Boar Hide", "pelt": "boar_hide", "meat": "Boar Meat"}
