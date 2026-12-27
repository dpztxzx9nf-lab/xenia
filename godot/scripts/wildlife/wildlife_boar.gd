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
	full_health = 3.6
	health = full_health
	home = position
	_acceleration = 13.0
	add_to_group(&"wildlife")


func called() -> String:
	return "Wild Boar"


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


## Snout down in the leaves, a few steps at a time.
func _root(delta: float) -> void:
	_stroll_left -= delta
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(4.0, 9.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.4, 1.4))
		if flat_gap(home) > RANGE:
			head_for(home)
		if away < 60.0 and life.dice.randf() < 0.4:
			Audio.play("grunt", global_position + Vector3.UP * 0.5)
	wanted_speed = AMBLE if _stroll_left > 2.5 else 0.0
	_hold(-0.75, 0.2)
	rig.head = 0.0 if wanted_speed > 0.0 else 0.14 * sin(_stroll_left * 6.0)


func _notice() -> void:
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise and life.is_loud(noise):
		flee(life.to_local(noise.position))
		return
	for who: Array in life.people():
		if position.distance_to(who[0]) < float([CROWDED.x, CROWDED.y, CROWDED.z][who[1]]):
			if life._player_open() and life.own_health and position.distance_to(life.here) < CROWDED.z:
				attack(life.player)
			else:
				flee(who[0])
			return
	for body: Node3D in life.wolf_prey():
		if body is Zombie and position.distance_to(life.to_local(body.global_position)) < CROWDED.y:
			attack(body)
			return


func attack(whom: Node3D) -> void:
	prey = whom
	_passes = 0
	_square_up()


func _square_up() -> void:
	mood = Mood.WARN
	_left = PAW
	Audio.play("grunt", global_position + Vector3.UP * 0.5)


func _go() -> void:
	mood = Mood.CHARGE
	_passes += 1
	_struck = false
	_left = clampf(position.distance_to(life.to_local(prey.global_position)) / CHARGE_SPEED + 0.7, 1.0, 3.4)
	Audio.play("squeal", global_position + Vector3.UP * 0.5)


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
	rig.lunge = 0.35
	if prey == life.player:
		life.player.note_attacker(global_position)
		life.player.take_damage(PLAYER_HURT)
	elif prey is Zombie:
		life.maul_zombie(prey, ZOMBIE_HURT, global_position)
		provoke(prey)
	else:
		prey.mauled(PLAYER_HURT, global_position)


func flee(from: Vector3) -> void:
	if mood != Mood.FLEE and away < 90.0:
		Audio.play("squeal", global_position + Vector3.UP * 0.5)
	mood = Mood.FLEE
	scared_of = from
	prey = null
	_left = life.dice.randf_range(4.5, 7.0)


func _settle_down() -> void:
	mood = Mood.ROOT
	prey = null
	_stroll_left = 0.0


func _is_open(whom: Node3D) -> bool:
	if not is_instance_valid(whom) or whom.get("dead") == true or whom.get("downed") == true:
		return false
	return whom != life.player or life._player_open()


## A hurt boar goes for whoever did it, unless it is nearly done for or cannot get at them.
func hurt_by(from: Vector3) -> void:
	hit_from = from
	var by_player: bool = life._player_open() and from.distance_to(life.player.global_position) < 3.0
	if health < full_health * 0.3 or not by_player or not life.own_health or position.distance_to(life.here) > GIVE_UP:
		flee(life.to_local(from))
	elif mood not in [Mood.WARN, Mood.CHARGE]:
		attack(life.player)


func yields() -> Dictionary:
	return {"venison": 3, "scrap": 12, "hide": "Boar Hide", "pelt": "boar_hide", "meat": "Boar Meat"}
