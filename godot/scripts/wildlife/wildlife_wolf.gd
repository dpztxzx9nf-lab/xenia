extends "res://scripts/wildlife/wild_animal.gd"
## A wolf. It roams the deep country with its pack, follows whoever comes into it at a distance,
## low and slow, and goes in when they look away. It fights zombies as readily, and will not
## come near an open fire.

enum Mood { ROAM, STALK, CHARGE, RETREAT, FLEE }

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
const LOOKED_AT := 0.75  # The cosine of how close to the middle of somebody's view.

var mood := Mood.ROAM
var home := Vector3.ZERO
## Whoever it is after: the player, a zombie or the player's dog.
var prey: Node3D
## The fire that keeps it off just now, or INF.
var fire := Vector3.INF
var bites := 0

var _think_wait := randf() * THINK_EVERY
var _stalked := 0.0
var _patience := 9.0
var _side := 1.0
var _mood_left := 0.0
var _bite_wait := 0.0
var _stroll_left := 0.0
var _voice_wait := randf_range(12.0, 40.0)


func _ready() -> void:
	super()
	full_health = 3.4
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
			wanted_speed = CHARGE if mood == Mood.FLEE else 5.5
			_hold(0.0, -0.3, -0.7)
			if _mood_left <= 0.0:
				mood = Mood.ROAM if mood == Mood.FLEE else Mood.STALK
				_stalked = 0.0
	if fire.is_finite():
		_mind_fire()


func _hold(crouch: float, neck: float, ears: float) -> void:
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
			Audio.play("howl", global_position + Vector3.UP)
			life.crew.howled = 5.0


## Round and round whoever it is, coming no closer than the ring, until they look away.
func _stalk(delta: float) -> void:
	var at := life.to_local(prey.global_position) as Vector3
	_stalked += delta
	var out := (position - at) * Vector3(1, 0, 1)
	var gap := out.length()
	var ring := RING if prey == life.player else 9.0
	var round_it := out.normalized().cross(Vector3.UP) * _side
	heading = (round_it + out.normalized() * clampf((ring - gap) / 6.0, -1.6, 1.6)).normalized()
	wanted_speed = PROWL if gap < ring + 8.0 else TROT
	_hold(1.0 if gap < ring + 8.0 else 0.4, -0.5, -0.4)
	watch(at)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(5.0, 9.0)
		Audio.play("growl", global_position + Vector3.UP * 0.7)
	if not fire.is_finite() and gap < ring + 9.0 and _dares(at):
		mood = Mood.CHARGE
		_mood_left = 5.0
		Audio.play("snarl", global_position + Vector3.UP * 0.7)


## Whether now is the moment.
func _dares(at: Vector3) -> bool:
	if prey != life.player:
		return _stalked > 2.2
	# The shared server looks after health there, so here they only follow and circle.
	if not life.own_health:
		return false
	if _stalked < 3.0:
		return false
	var view: Vector3 = life.player_view()
	var seen := view.dot(((position - at) * Vector3(1, 0, 1)).normalized()) > LOOKED_AT
	return _stalked > _patience if seen else _stalked > 3.0 + _patience * 0.25


func _charge() -> void:
	var at := life.to_local(prey.global_position) as Vector3
	var gap := position.distance_to(at)
	head_for(at)
	wanted_speed = CHARGE if gap > BITE_REACH else 1.0
	_hold(0.25, -0.35, -1.0)
	rig.look = 0.0
	if gap < BITE_REACH + 0.25 and _bite_wait <= 0.0:
		_bite()
	elif _mood_left <= 0.0:
		_fall_back(1.5)


func _bite() -> void:
	_bite_wait = BITE_EVERY
	bites += 1
	rig.lunge = 0.35
	Audio.play("snarl", global_position + Vector3.UP * 0.7)
	if prey == life.player:
		life.player.note_attacker(global_position)
		life.player.take_damage(PLAYER_BITE)
		_fall_back(2.2)
	elif prey is Zombie:
		life.maul_zombie(prey, ZOMBIE_BITE, global_position)
		provoke(prey)
		_mood_left = 5.0
		if bites % 4 == 0:
			_fall_back(1.4)
	else:
		prey.mauled(PLAYER_BITE * 1.4, global_position)
		_fall_back(1.8)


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
	var best: Node3D = null
	var best_gap := INF
	for body: Node3D in life.wolf_prey():
		var gap := position.distance_to(life.to_local(body.global_position))
		if gap > (SIGHT if body == life.player else ZOMBIE_SIGHT):
			continue
		if body == prey:
			gap *= 0.6
		if gap < best_gap:
			best = body
			best_gap = gap
	if best == null:
		if mood != Mood.ROAM:
			mood = Mood.ROAM
			_stroll_left = 0.0
		prey = null
		return
	if best != prey:
		prey = best
		_stalked = 0.0
		_patience = life.dice.randf_range(PATIENCE.x, PATIENCE.y)
		mood = Mood.STALK
	elif mood == Mood.ROAM:
		mood = Mood.STALK
		_stalked = 0.0


func hurt_by(from: Vector3) -> void:
	hit_from = from
	if health < full_health * 0.4:
		mood = Mood.FLEE
		_mood_left = 9.0
		prey = null
		Audio.play("whine", global_position + Vector3.UP * 0.7)
	elif mood != Mood.CHARGE:
		_stalked = maxf(_stalked, _patience)


func yields() -> Dictionary:
	return {"venison": 0, "scrap": 9, "hide": "Wolf Pelt", "pelt": "wolf_pelt"}
