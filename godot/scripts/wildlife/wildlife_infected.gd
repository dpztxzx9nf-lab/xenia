extends "res://scripts/wildlife/wild_animal.gd"
## A wild animal that the infection has: wolves, hounds and coyotes that hunt in the open, a stag that
## stands there with its head hanging until somebody comes near, a boar, and now and then a bear.
## Weathered charcoal, ash or matted brown, the size of the animal it once was. They keep to forested
## edges, hunt harder after dark, are drawn to gunfire, road flares and an unguarded night campfire,
## and what they bite to death gets up again if nobody gets to it first.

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
const PASSES := 1.6  # Nearer than this, blood on a poncho fools no nose.

const TURNS_AFTER := 26.0  # Seconds from the bite to when it gets up.
const PLAIN := {"name": "Blighted Wolf", "health": 3.1, "charge": 1.0, "sight": 1.0, "harm": 1.0, "zombie": 0.7, "every": BITE_EVERY, "reach": BITE_REACH, "horns": false, "sways": false, "flees": true, "stagger": 1.0, "voice": 0.8, "venison": 1, "scrap": 8, "pelt": "infected_pelt", "hide": "Infected Pelt"}
const KINDS := {
	"blight": {}, "hound": {"name": "Hound", "health": 2.6, "venison": 2, "voice": 0.95},
	"blight_coyote": {"name": "Blighted Coyote", "health": 1.5, "charge": 1.08, "harm": 0.65, "voice": 1.3, "scrap": 6, "flees": false},
	# It has forgotten what it ran from. The horns it still knows.
	"blight_stag": {"name": "Blighted Stag", "health": 3.6, "charge": 0.92, "sight": 0.62, "harm": 1.9, "every": 2.1, "reach": 1.9, "horns": true, "sways": true, "flees": false, "stagger": 0.6, "voice": 0.7, "venison": 0, "scrap": 12},
	"blight_boar": {"name": "Blighted Boar", "health": 5.0, "charge": 1.02, "sight": 0.8, "harm": 1.7, "every": 1.5, "horns": true, "sways": true, "flees": false, "stagger": 0.4, "voice": 0.75, "scrap": 13},
	"blight_bear": {"name": "Blighted Bear", "health": 17.0, "charge": 0.86, "sight": 0.95, "harm": 3.2, "zombie": 2.0, "every": 1.7, "reach": 2.2, "sways": true, "flees": false, "stagger": 0.12, "voice": 0.62, "scrap": 48, "pelt": "blighted_bear_pelt", "hide": "Blighted Bear Pelt"},
}
## What each kind of animal becomes.
const BECOMES := {"wolf": "blight", "wolf_black": "blight", "coyote": "blight_coyote", "fox": "", "buck": "blight_stag", "elk_bull": "blight_stag", "boar": "blight_boar", "bear": "blight_bear", "cinnamon": "blight_bear", "grizzly": "blight_bear"}

var mood := Mood.PATROL
var home := Vector3.ZERO
var prey: Node3D
var drawn_to := Vector3.INF
var bites := 0
var nature: Dictionary

var _think_wait := randf() * THINK_EVERY
var _mood_left := 0.0
var _bite_wait := 0.0
var _stroll_left := 0.0
var _voice_wait := randf_range(8.0, 22.0)


func pitch() -> float:
	return nature["voice"]


func _ready() -> void:
	nature = PLAIN.duplicate()
	nature.merge(KINDS.get(coat, {}), true)
	super()
	full_health = nature["health"]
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
				mood = Mood.FLEE if nature["flees"] and health < full_health * 0.4 else (Mood.HUNT if prey else Mood.PATROL)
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
	wild.graze = 0.0
	wild.droop = (1.0 if mood == Mood.PATROL else 0.45) if nature["sways"] else 0.15
	wild.jaw = 0.4 if mood == Mood.HUNT else 0.12


func _patrol(delta: float) -> void:
	_hold(0.15 if night() else 0.0, -0.2, 0.2)
	rig.look = 0.0
	_stroll_left -= delta
	wanted_speed = PATROL_SPEED if _stroll_left > (6.5 if nature["sways"] else 1.4) else 0.0
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(4.5, 10.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.15, 1.15))
		if flat_gap(home) > RANGE:
			head_for(home)
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(18.0, 40.0) if night() else life.dice.randf_range(40.0, 90.0)
		if wanted_speed == 0.0:
			cry("growl" if night() else "whine")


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
	wanted_speed = (NIGHT_CHARGE if night() else CHARGE) * float(nature["charge"]) if gap > float(nature["reach"]) else 1.0
	_hold(0.3, -0.3, -1.0)
	rig.look = 0.0
	if gap < float(nature["reach"]) + 0.25 and _bite_wait <= 0.0:
		_bite()
	elif _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(2.4, 4.5)
		cry("snarl")


func _bite() -> void:
	_bite_wait = nature["every"]
	bites += 1
	snap_at()
	cry("snarl")
	if nature["horns"]:
		wild.toss = 0.55
	var amount: float = (NIGHT_BITE if night() else PLAYER_BITE) * float(nature["harm"])
	var beast := prey is Node3D and prey.has_method("bolt")
	life.hurt(prey, self, amount * (1.0 if life.is_person(prey) else (2.4 if beast else 1.3)), nature["zombie"])
	if prey is Zombie:
		provoke(prey)
	elif beast and prey.dead:
		life.will_turn(prey)
		prey = null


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
	var sight := (SIGHT_NIGHT if night() or pressing else SIGHT_DAY) * float(nature["sight"])
	var best: Node3D = null
	var best_gap := INF
	for body: Node3D in life.wolf_prey():
		if pressing and body is Zombie:
			continue
		var gap := position.distance_to(life.to_local(body.global_position))
		if gap > sight:
			continue
		# Whoever wears the blood of the infected is one of them, as long as it has not found out.
		if body != prey and not pressing and gap > PASSES and body.get_meta(&"masked", false) == true:
			continue
		if body == prey:
			gap *= 0.65
		if gap < best_gap:
			best = body
			best_gap = gap
	# With nobody about, whatever grazes too close will do.
	if best == null and not pressing:
		best = life.game_near(position, 15.0 if not night() else 24.0, &"large")
		best_gap = 0.0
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
	if life.dice.randf() > float(nature["stagger"]):
		return
	mood = Mood.STAGGER
	_mood_left = 0.55
	wanted_speed = 0.0
	speed = 0.0
	cry("whine")


func called() -> String:
	return nature["name"]


func yields() -> Dictionary:
	return {"venison": nature["venison"], "scrap": nature["scrap"], "hide": nature["hide"], "pelt": nature["pelt"]}


## `from` is where the fire is, in the space of the wildlife.
func run_from_fire(from: Vector3) -> void:
	mood = Mood.FLEE
	hit_from = life.to_global(from)
	_mood_left = 6.0
