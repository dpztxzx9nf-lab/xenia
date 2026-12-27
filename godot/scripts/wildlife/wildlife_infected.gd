extends "res://scripts/wildlife/wild_animal.gd"
## A blighted wolf or a rabid hound. Weathered charcoal, ash or matted brown, the size of the
## animal it once was. It patrols forested edges, hunts harder after dark, and is drawn to
## gunfire, road flares and an unguarded night campfire.

enum Mood { PATROL, DRAWN, HUNT, STAGGER, FLEE }

const PATROL_SPEED := 1.35
const TROT := 3.8
const CHARGE := 9.0
const NIGHT_CHARGE := 10.2
const SIGHT_DAY := 22.0
const SIGHT_NIGHT := 48.0
const BITE_REACH := 1.5
const BITE_EVERY := 1.2
const PLAYER_BITE := 10.0
const NIGHT_BITE := 13.0
const THINK_EVERY := 0.22
const RANGE := 70.0
const FIRE_REACH := 42.0
const DRAW_REACH := 78.0
const GUARD := 10.0

var mood := Mood.PATROL
var home := Vector3.ZERO
var prey: Node3D
var drawn_to := Vector3.INF
var bites := 0

var _think_wait := randf() * THINK_EVERY
var _mood_left := 0.0
var _bite_wait := 0.0
var _stroll_left := 0.0
var _voice_wait := randf_range(8.0, 22.0)


func _ready() -> void:
	super()
	full_health = 3.1 if coat == "blight" else 2.6
	health = full_health
	home = position
	agile = 5.2
	add_to_group(&"wildlife")
	add_to_group(&"infected_predators")


func night() -> bool:
	return WorldStimuli.darkness >= 0.45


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
		if mood == Mood.HUNT:
			mood = Mood.PATROL
	match mood:
		Mood.PATROL:
			_patrol(delta)
		Mood.DRAWN:
			_drawn()
		Mood.HUNT:
			_hunt()
		Mood.STAGGER:
			wanted_speed = 0.0
			_hold(0.7, -0.2, -1.0)
			if _mood_left <= 0.0:
				mood = Mood.FLEE if health < full_health * 0.4 else (Mood.HUNT if prey else Mood.PATROL)
				_mood_left = 7.0 if mood == Mood.FLEE else 0.0
		Mood.FLEE:
			var from := life.to_local(hit_from) as Vector3
			head_for(position * 2.0 - from)
			wanted_speed = CHARGE
			_hold(0.15, -0.1, -0.8)
			if _mood_left <= 0.0:
				mood = Mood.PATROL
				_stroll_left = 0.0


func _hold(crouch: float, neck: float, ears: float) -> void:
	rig.crouch = crouch
	rig.neck = neck
	rig.head = 0.0
	rig.ears = ears
	rig.tail = -0.4 if ears < 0.0 else 0.05


func _patrol(delta: float) -> void:
	_hold(0.15 if night() else 0.0, -0.2, 0.2)
	rig.look = 0.0
	_stroll_left -= delta
	wanted_speed = PATROL_SPEED if _stroll_left > 1.4 else 0.0
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(4.5, 10.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.15, 1.15))
		if flat_gap(home) > RANGE:
			head_for(home)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(18.0, 40.0) if night() else life.dice.randf_range(40.0, 90.0)
		if wanted_speed == 0.0:
			Audio.play("growl" if night() else "whine", global_position + Vector3.UP * 0.6)


func _drawn() -> void:
	if not drawn_to.is_finite():
		mood = Mood.PATROL
		return
	var gap := flat_gap(drawn_to)
	head_for(drawn_to)
	wanted_speed = TROT if gap > 6.0 else 1.2
	_hold(0.35, -0.15, -0.3)
	watch(drawn_to)
	if gap < 4.0:
		mood = Mood.PATROL
		drawn_to = Vector3.INF


func _hunt() -> void:
	var at := life.to_local(prey.global_position) as Vector3
	var gap := position.distance_to(at)
	head_for(at)
	wanted_speed = (NIGHT_CHARGE if night() else CHARGE) if gap > BITE_REACH else 1.0
	_hold(0.3, -0.3, -1.0)
	rig.look = 0.0
	if gap < BITE_REACH + 0.25 and _bite_wait <= 0.0:
		_bite()
	elif _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(2.4, 4.5)
		Audio.play("snarl", global_position + Vector3.UP * 0.6)


func _bite() -> void:
	_bite_wait = BITE_EVERY
	bites += 1
	rig.lunge = 0.35
	Audio.play("snarl", global_position + Vector3.UP * 0.6)
	var amount := NIGHT_BITE if night() else PLAYER_BITE
	if prey == life.player:
		life.player.note_attacker(global_position)
		life.player.take_damage(amount)
	elif prey.has_method("mauled"):
		prey.mauled(amount * 1.3, global_position)
	elif prey is Zombie:
		life.maul_zombie(prey, 0.7, global_position)
		provoke(prey)


func _weigh() -> void:
	if mood == Mood.FLEE or mood == Mood.STAGGER:
		return
	var lure := _lure()
	if lure.is_finite() and (prey == null or mood != Mood.HUNT or flat_gap(lure) + 8.0 < position.distance_to(life.to_local(prey.global_position) if prey else lure)):
		drawn_to = lure
		if mood != Mood.HUNT or not night():
			mood = Mood.DRAWN
			prey = null if not night() else prey
	# One that comes with a holdout's wave is on its side, and as keen by day.
	var pressing := has_meta(&"holdout")
	var sight := SIGHT_NIGHT if night() or pressing else SIGHT_DAY
	var best: Node3D = null
	var best_gap := INF
	for body: Node3D in life.wolf_prey():
		if pressing and body is Zombie:
			continue
		var gap := position.distance_to(life.to_local(body.global_position))
		if gap > sight:
			continue
		if body == prey:
			gap *= 0.65
		if gap < best_gap:
			best = body
			best_gap = gap
	if best == null:
		if mood == Mood.HUNT:
			mood = Mood.DRAWN if drawn_to.is_finite() else Mood.PATROL
		prey = null
		return
	# By day it hangs back unless somebody is already close. After dark it comes in.
	if not night() and not pressing and best_gap > SIGHT_DAY * 0.55 and mood != Mood.HUNT:
		if mood != Mood.DRAWN:
			mood = Mood.PATROL
		prey = null
		return
	prey = best
	mood = Mood.HUNT
	drawn_to = Vector3.INF


## Gunfire, a flare, or an unguarded campfire after dark.
func _lure() -> Vector3:
	var noise: WorldStimuli.Stimulus = WorldStimuli.strongest(global_position)
	if noise and noise.kind in [WorldStimuli.Kind.GUNSHOT, WorldStimuli.Kind.FLARE, WorldStimuli.Kind.HORN]:
		var at: Vector3 = life.to_local(noise.position)
		if at.distance_to(position) < DRAW_REACH:
			return at
	var flare := WorldStimuli.strongest(global_position, int(WorldStimuli.PRIORITY[WorldStimuli.Kind.FLARE]))
	if flare:
		var at: Vector3 = life.to_local(flare.position)
		if at.distance_to(position) < DRAW_REACH:
			return at
	if night():
		var fire: Vector3 = life.fire_near(position, FIRE_REACH)
		if fire.is_finite() and life.here.distance_to(fire) > GUARD:
			return fire
	return Vector3.INF


func hurt_by(from: Vector3) -> void:
	hit_from = from
	mood = Mood.STAGGER
	_mood_left = 0.55
	wanted_speed = 0.0
	speed = 0.0
	Audio.play("whine", global_position + Vector3.UP * 0.6)


func called() -> String:
	return "Hound" if coat == "hound" else "Blighted Wolf"


func yields() -> Dictionary:
	return {"venison": 2 if coat == "hound" else 1, "scrap": 8, "hide": "Infected Pelt", "pelt": "infected_pelt"}
