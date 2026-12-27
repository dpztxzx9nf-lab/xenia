extends "res://scripts/wildlife/wild_animal.gd"
## A black bear. It forages alone and minds its own business until somebody comes too close. Then
## it squares up and huffs, and whoever backs away is left alone. Whoever stays, comes nearer or
## hurts it gets the whole bear, until it has driven them off its ground.

enum Mood { FORAGE, WARN, CHARGE, LEAVE }

const AMBLE := 1.05
const CHARGE_SPEED := 10.3  # Faster than anybody runs for long.
const GROUND := 21.0  # Closer than this, it wants you gone.
const TOO_CLOSE := 8.5
const EASED := 27.0
const PATIENCE := 5.0
const CHASE := 15.0
const RANGE := 60.0  # How far from its own ground it hunts anyone.
const REACH := 1.9
const SWIPE_EVERY := 1.5
const PLAYER_HURT := 30.0
const ZOMBIE_HURT := 1.6
const ZOMBIE_NEAR := 9.0
const THINK_EVERY := 0.25

var mood := Mood.FORAGE
var home := Vector3.ZERO
var prey: Node3D
var swipes := 0

var _think_wait := randf() * THINK_EVERY
var _warned := 0.0
var _left := 0.0
var _swipe_wait := 0.0
var _voice_wait := 0.0
var _stroll_left := 0.0


func _ready() -> void:
	super()
	full_health = 8.0
	health = full_health
	home = position
	agile = 3.4
	_acceleration = 8.0
	add_to_group(&"wildlife")


func called() -> String:
	return "Black Bear"


func think(delta: float) -> void:
	_left -= delta
	_swipe_wait -= delta
	_voice_wait -= delta
	_think_wait -= delta
	if _think_wait <= 0.0:
		_think_wait = THINK_EVERY
		_weigh()
	if mood in [Mood.WARN, Mood.CHARGE] and not _is_open(prey):
		_calm_down()
	match mood:
		Mood.FORAGE:
			_forage(delta)
		Mood.WARN:
			_warn(delta)
		Mood.CHARGE:
			_charge()
		Mood.LEAVE:
			wanted_speed = 7.5
			head_for(position * 2.0 - life.to_local(hit_from))
			_hold(-0.1, -0.8)
			if _left <= 0.0:
				home = position
				_calm_down()


func _hold(neck: float, ears: float) -> void:
	rig.neck = neck
	rig.head = 0.0
	rig.ears = ears
	rig.crouch = 0.0


func _forage(delta: float) -> void:
	rig.look = 0.0
	_stroll_left -= delta
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(7.0, 14.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.2, 1.2))
		if flat_gap(home) > RANGE * 0.6:
			head_for(home)
	var walks := _stroll_left > 5.0
	wanted_speed = AMBLE if walks else 0.0
	_hold(-0.35 if walks else -0.95, 0.2)
	if not walks:
		rig.head = 0.12 * sin(_stroll_left * 3.4)


## Head low, face on, and loud about it.
func _warn(delta: float) -> void:
	var at := life.to_local(prey.global_position) as Vector3
	var gap := position.distance_to(at)
	_warned += delta
	head_for(at)
	wanted_speed = 0.0
	_hold(-0.55 + 0.10 * sin(_warned * 4.0), -0.7)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(1.6, 2.6)
		Audio.play("huff", global_position + Vector3.UP)
	if gap > EASED:
		_calm_down()
	elif (gap < TOO_CLOSE or _warned > PATIENCE) and _dares():
		charge(prey)


## The shared server looks after health there, so there it only ever threatens.
func _dares() -> bool:
	return prey != life.player or life.own_health


func charge(whom: Node3D) -> void:
	if mood != Mood.CHARGE:
		Audio.play("roar", global_position + Vector3.UP)
	prey = whom
	mood = Mood.CHARGE
	_left = CHASE


func _charge() -> void:
	var at := life.to_local(prey.global_position) as Vector3
	var gap := position.distance_to(at)
	head_for(at)
	rig.look = 0.0
	_hold(-0.25, -1.0)
	wanted_speed = CHARGE_SPEED if gap > REACH else 0.6
	if gap < REACH + 0.25 and _swipe_wait <= 0.0:
		_swipe()
	elif _left <= 0.0 or flat_gap(home) > RANGE:
		_calm_down()


func _swipe() -> void:
	_swipe_wait = SWIPE_EVERY
	swipes += 1
	rig.lunge = 0.35
	Audio.play("roar", global_position + Vector3.UP)
	if prey == life.player:
		life.player.note_attacker(global_position)
		life.player.take_damage(PLAYER_HURT)
	elif prey is Zombie:
		life.maul_zombie(prey, ZOMBIE_HURT, global_position)
		provoke(prey)
	else:
		prey.mauled(PLAYER_HURT, global_position)


func _calm_down() -> void:
	mood = Mood.FORAGE
	prey = null
	_warned = 0.0
	_stroll_left = 0.0
	head_for(home)


func _is_open(whom: Node3D) -> bool:
	if not is_instance_valid(whom) or whom.get("dead") == true or whom.get("downed") == true:
		return false
	return whom != life.player or life._player_open()


func _weigh() -> void:
	if mood in [Mood.CHARGE, Mood.LEAVE]:
		return
	var best: Node3D = null
	var best_gap := INF
	for body: Node3D in life.wolf_prey():
		var gap := position.distance_to(life.to_local(body.global_position))
		if gap < (GROUND if body == life.player else ZOMBIE_NEAR) and gap < best_gap:
			best = body
			best_gap = gap
	if best == null:
		return
	if best is Zombie:
		charge(best)
	elif mood == Mood.FORAGE:
		mood = Mood.WARN
		prey = best
		_warned = 0.0
		_voice_wait = 0.0


func hurt_by(from: Vector3) -> void:
	hit_from = from
	if health < full_health * 0.18:
		if mood != Mood.LEAVE:
			Audio.play("huff", global_position + Vector3.UP)
		mood = Mood.LEAVE
		_left = 9.0
		prey = null
	elif life._player_open() and from.distance_to(life.player.global_position) < 3.0:
		if life.own_health:
			charge(life.player)
		else:
			mood = Mood.LEAVE
			_left = 7.0
	home = position  # Wherever it was hurt is worth fighting over.


func yields() -> Dictionary:
	return {"venison": 6, "scrap": 22, "hide": "Black Bear Pelt", "pelt": "bear_pelt", "meat": "Bear Meat"}
