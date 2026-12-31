extends "res://scripts/wildlife/wild_animal.gd"
## A wolf. It roams the deep country with its pack, follows whoever comes into it at a distance,
## low and slow, and goes in when they look away. It fights zombies as readily, and will not
## come near an open fire. When it is hungry it hunts what grazes there, and eats what it brings down.
## wildlife_hunter.gd has the other hunters, which differ by a table.

enum Mood { ROAM, STALK, CHARGE, RETREAT, FLEE, EAT }

const ROAM_SPEED := 1.3
const PROWL := 1.9
const TROT := 3.6
const CHARGE := 9.2
const SIGHT := 46.0
const ZOMBIE_SIGHT := 30.0
const RING := 15.0  # How far off it keeps while it stalks.
const FIRE_FEAR := 15.0
const BITE_REACH := 1.55
const BITE_EVERY := 1.15
const PLAYER_BITE := 11.0
const ZOMBIE_BITE := 0.75
const THINK_EVERY := 0.25
const RANGE := 85.0
const PATIENCE := Vector2(7.0, 13.0)
const CHASE := 13.6  # After game, and not for long.
const POUNCE := 15.0  # How close it creeps before it runs.
const HUNGRY_AFTER := Vector2(50.0, 170.0)
const SMELLS := 90.0
const EATS := 0.004  # The share of a carcass in a second: a pack is busy with an elk for about a minute.
const EATS_SMALL := 0.012
const GREY := {"name": "Wolf", "health": 3.4, "sight": SIGHT, "ring": RING, "charge": CHARGE, "bite": PLAYER_BITE, "zombie_bite": ZOMBIE_BITE, "hunts": &"large", "scraps": true, "timid": 0.0, "bold": true, "call": "howl", "voice": 0.8, "scrap": 9, "hide": "Wolf Pelt", "pelt": "wolf_pelt"}
const LOOKED_AT := 0.75  # The cosine of how close to the middle of somebody's view.

var mood := Mood.ROAM
var home := Vector3.ZERO
## Whoever it is after: the player, a zombie or the player's dog.
var prey: Node3D
## The fire that keeps it off just now, or INF.
var fire := Vector3.INF
var bites := 0
var nature: Dictionary
## What it eats at just now.
var meal: Node3D

var _think_wait := randf() * THINK_EVERY
var _stalked := 0.0
var _patience := 9.0
var _side := 1.0
var _mood_left := 0.0
var _bite_wait := 0.0
var _stroll_left := 0.0
var _voice_wait := randf_range(12.0, 40.0)
var _hungry_in := randf_range(8.0, 120.0)
var _chew_wait := 0.0


func _nature_of(_kind: String) -> Dictionary:
	return GREY


func pitch() -> float:
	return nature["voice"]


func _ready() -> void:
	nature = _nature_of(coat)
	super()
	full_health = nature["health"]
	health = full_health
	home = position
	agile = 5.0
	_side = 1.0 if life.dice.randf() < 0.5 else -1.0
	add_to_group(&"wildlife")


func think(delta: float) -> void:
	_mood_left -= delta
	_bite_wait -= delta
	_voice_wait -= delta
	_think_wait -= delta
	_hungry_in -= delta
	if _think_wait <= 0.0:
		_think_wait = THINK_EVERY
		_weigh()
	if not is_instance_valid(prey) or prey.get("dead") == true:
		prey = null
		if mood == Mood.STALK or mood == Mood.CHARGE:
			mood = Mood.ROAM
	match mood:
		Mood.ROAM:
			_roam(delta)
		Mood.STALK:
			_stalk(delta)
		Mood.CHARGE:
			_charge()
		Mood.RETREAT, Mood.FLEE:
			var from := life.to_local(prey.global_position) as Vector3 if is_instance_valid(prey) else life.to_local(hit_from) as Vector3
			head_for(position * 2.0 - from)
			wanted_speed = float(nature["charge"]) if mood == Mood.FLEE else 5.5
			_hold(0.0, -0.3, -0.7)
			if _mood_left <= 0.0:
				mood = Mood.ROAM if mood == Mood.FLEE else Mood.STALK
				_stalked = 0.0
		Mood.EAT:
			_eat(delta)
	if fire.is_finite():
		_mind_fire()


func _hold(crouch: float, neck: float, ears: float) -> void:
	wild.graze = 0.0
	wild.bed = 0.0
	wild.jaw = 0.3 if ears < -0.9 else 0.0
	rig.crouch = crouch
	rig.neck = neck
	rig.head = 0.0
	rig.ears = ears
	rig.tail = -0.35 if ears < 0.0 else 0.1


func _roam(delta: float) -> void:
	_hold(0.0, -0.25, 0.3)
	rig.look = 0.0
	_stroll_left -= delta
	wanted_speed = ROAM_SPEED if _stroll_left > 1.5 else 0.0
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(5.0, 11.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.2, 1.2))
		if flat_gap(home) > RANGE:
			head_for(home)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(45.0, 110.0)
		if wanted_speed == 0.0:
			rig.neck = 0.7
			cry(nature["call"], 1.0)
			life.crew.howled = 5.0


## Round and round whoever it is, coming no closer than the ring, until they look away.
func _stalk(delta: float) -> void:
	var at := life.to_local(prey.global_position) as Vector3
	_stalked += delta
	var out := (position - at) * Vector3(1, 0, 1)
	var gap := out.length()
	if _is_game(prey):
		_creep(at, gap)
		return
	var ring: float = nature["ring"] if life.is_person(prey) else 9.0
	var round_it := out.normalized().cross(Vector3.UP) * _side
	heading = (round_it + out.normalized() * clampf((ring - gap) / 6.0, -1.6, 1.6)).normalized()
	wanted_speed = PROWL if gap < ring + 8.0 else TROT
	_hold(1.0 if gap < ring + 8.0 else 0.4, -0.5, -0.4)
	watch(at)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(5.0, 9.0)
		if coat != "cougar":
			cry("growl")
	if not fire.is_finite() and gap < ring + 9.0 and _dares(at):
		mood = Mood.CHARGE
		_mood_left = 5.0
		cry("snarl")


## Whether now is the moment.
func _dares(at: Vector3) -> bool:
	if not life.is_person(prey):
		return _stalked > 2.2
	if not nature["bold"]:
		return false
	# The shared server looks after health there, so here they only follow and circle.
	if not life.own_health:
		return false
	if _stalked < 3.0:
		return false
	var view: Vector3 = life.view_of(prey)
	var seen := view.dot(((position - at) * Vector3(1, 0, 1)).normalized()) > LOOKED_AT
	if coat == "cougar":
		return not seen and _stalked > 4.0
	return _stalked > _patience if seen else _stalked > 3.0 + _patience * 0.25


func _charge() -> void:
	var at := life.to_local(prey.global_position) as Vector3
	var gap := position.distance_to(at)
	head_for(at)
	wanted_speed = (float(nature.get("chase", CHASE)) if _is_game(prey) else float(nature["charge"])) if gap > BITE_REACH else 1.0
	_hold(0.25, -0.35, -1.0)
	rig.look = 0.0
	if gap < BITE_REACH + 0.25 and _bite_wait <= 0.0:
		_bite()
	elif _mood_left <= 0.0:
		_fall_back(1.5)


func _bite() -> void:
	_bite_wait = BITE_EVERY
	bites += 1
	snap_at()
	cry("snarl")
	var game := _is_game(prey)
	life.hurt(prey, self, float(nature["bite"]) * (2.2 if game else (1.4 if prey is not Zombie else 1.0)), nature["zombie_bite"])
	if game:
		if prey.dead:
			_dine(prey)
		return
	if prey is Zombie:
		provoke(prey)
		_mood_left = 5.0
		if bites % 4 == 0:
			_fall_back(1.4)
	else:
		_fall_back(2.2 if coat != "cougar" else 6.0)


# Food

static func _is_game(whom: Variant) -> bool:
	return is_instance_valid(whom) and whom.has_method("bolt")


## Flat to the ground and straight on, slower the closer it is, and then all at once.
func _creep(at: Vector3, gap: float) -> void:
	head_for(at)
	watch(at)
	wanted_speed = TROT if gap > 45.0 else PROWL * 1.35
	_hold(1.0 if gap < 45.0 else 0.3, -0.45, -0.2)
	if gap < POUNCE or prey.get("mood") == 2 and gap < 34.0:
		mood = Mood.CHARGE
		_mood_left = 7.0
	elif _stalked > 45.0 or gap > 110.0:
		_hungry_in = 40.0
		prey = null
		mood = Mood.ROAM


func _dine(on: Node3D) -> void:
	meal = on
	prey = null
	mood = Mood.EAT
	_mood_left = life.dice.randf_range(40.0, 80.0)
	life.share_meal(self, on)


func _eat(delta: float) -> void:
	if not is_instance_valid(meal) or meal.dressed or meal.eaten >= 1.0 or _mood_left <= 0.0:
		meal = null
		mood = Mood.ROAM
		_stroll_left = 0.0
		_hungry_in = life.dice.randf_range(HUNGRY_AFTER.x, HUNGRY_AFTER.y) * 2.0
		return
	var gap := flat_gap(meal.position)
	var near: float = 0.9 + float(meal.rig.plan["half"])
	if gap > near:
		head_for(meal.position)
		wanted_speed = TROT
		_hold(0.0, -0.3, 0.2)
		return
	head_for(meal.position)
	wanted_speed = 0.0
	_hold(0.15, 0.0, -0.2)
	wild.graze = 1.0
	meal.eaten += (EATS_SMALL if life.is_small(meal) else EATS) * delta
	_chew_wait -= delta
	if _chew_wait <= 0.0:
		_chew_wait = life.dice.randf_range(2.0, 5.0)
		if away < 40.0:
			cry("gnaw", 0.3)


func _fall_back(seconds: float) -> void:
	mood = Mood.RETREAT
	_mood_left = seconds
	_patience = life.dice.randf_range(PATIENCE.x, PATIENCE.y)
	_side = -_side


## It shies from a fire, and circles just out of its light.
func _mind_fire() -> void:
	var out := (position - fire) * Vector3(1, 0, 1)
	var gap := out.length()
	if gap > FIRE_FEAR + 5.0:
		return
	var way := out.normalized() if gap > 0.1 else forward()
	if mood == Mood.CHARGE:
		_fall_back(1.0)
		mood = Mood.STALK
	if gap < FIRE_FEAR:
		heading = (way + way.cross(Vector3.UP) * _side * 0.35).normalized()
		wanted_speed = TROT if gap > FIRE_FEAR * 0.6 else 5.5
		_hold(0.6, -0.2, -1.0)
	else:
		# At the edge of the light it hangs back and paces.
		heading = (way.cross(Vector3.UP) * _side + way * 0.15).normalized()
		wanted_speed = minf(wanted_speed, PROWL)


## Whom to go after, and whether there is a fire in the way.
func _weigh() -> void:
	fire = life.fire_near(position, FIRE_FEAR + 6.0)
	if mood == Mood.FLEE:
		return
	var timid: float = nature["timid"]
	if timid > 0.0 and _shies(timid):
		return
	var best: Node3D = null
	var best_gap := INF
	var sight: float = nature["sight"]
	for body: Node3D in (life.wolf_prey() if nature["bold"] else []):
		var gap := position.distance_to(life.to_local(body.global_position))
		if gap > (sight if life.is_person(body) else minf(ZOMBIE_SIGHT, sight * 0.7)):
			continue
		if body == prey:
			gap *= 0.6
		if gap < best_gap:
			best = body
			best_gap = gap
	if best == null and _is_game(prey) and not prey.dead:
		return
	if best == null and mood == Mood.EAT:
		return
	if best == null and _hungry_in <= 0.0:
		best = _find_food()
		if mood == Mood.EAT:
			return
	if best == null:
		if mood != Mood.ROAM:
			mood = Mood.ROAM
			_stroll_left = 0.0
		prey = null
		return
	if best != prey:
		prey = best
		meal = null
		_stalked = 0.0
		_patience = life.dice.randf_range(PATIENCE.x, PATIENCE.y)
		mood = Mood.STALK
	elif mood == Mood.ROAM or mood == Mood.EAT:
		mood = Mood.STALK
		_stalked = 0.0


## Something dead is less work than something that runs.
func _find_food() -> Node3D:
	_hungry_in = 6.0
	if nature["scraps"]:
		var left: Node3D = life.carcass_near(position, SMELLS)
		if left:
			_dine(left)
			return null
	return life.game_near(position, SMELLS, nature["hunts"])


## Away from people and loud noises, long before they are close.
func _shies(timid: float) -> bool:
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	var from := Vector3.INF
	if noise and life.is_loud(noise):
		from = life.to_local(noise.position)
	for who: Array in life.people():
		if position.distance_to(who[0]) < timid * [0.5, 1.0, 1.6][who[1]]:
			from = who[0]
	if not from.is_finite():
		return false
	mood = Mood.FLEE
	hit_from = life.to_global(from)
	prey = null
	_mood_left = 4.5
	return true


func hurt_by(from: Vector3) -> void:
	hit_from = from
	meal = null
	if health < full_health * 0.4 or not nature["bold"]:
		mood = Mood.FLEE
		_mood_left = 9.0
		prey = null
		cry("whine")
	elif mood != Mood.CHARGE:
		_stalked = maxf(_stalked, _patience)


func called() -> String:
	return nature["name"]


func yields() -> Dictionary:
	return {"venison": 0, "scrap": nature["scrap"], "hide": nature["hide"], "pelt": nature["pelt"]}


## `from` is where the fire is, in the space of the wildlife.
func run_from_fire(from: Vector3) -> void:
	mood = Mood.FLEE
	hit_from = life.to_global(from)
	prey = null
	_mood_left = 6.0
