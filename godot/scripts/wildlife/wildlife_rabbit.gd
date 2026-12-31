extends "res://scripts/wildlife/wild_animal.gd"
## The small ones: a cottontail rabbit nibbles, sits up at a footstep, and is gone in a zigzag at the
## next. A jackrabbit goes sooner and much faster. A raccoon turns over what people left, at night, and
## only waddles off.

enum Mood { NIBBLE, FREEZE, BOLT }

const HOP := 0.9
const DASH := 9.5
const SIGHT := Vector3(4.0, 11.0, 19.0)  # Somebody creeping, walking or sprinting.
const KINDS := {
	"rabbit": {"name": "Rabbit", "health": 0.35, "dash": DASH, "shy": 1.0, "jinks": 1.0, "venison": 1, "scrap": 2, "hide": "Rabbit Pelt", "pelt": "rabbit_pelt", "meat": "Rabbit Meat"},
	"jackrabbit": {"name": "Jackrabbit", "health": 0.4, "dash": 15.0, "shy": 1.35, "jinks": 0.7, "venison": 1, "scrap": 3, "hide": "Rabbit Pelt", "pelt": "rabbit_pelt", "meat": "Rabbit Meat"},
	"raccoon": {"name": "Raccoon", "health": 0.8, "dash": 5.6, "shy": 0.75, "jinks": 0.3, "venison": 1, "scrap": 5, "hide": "Raccoon Pelt", "pelt": "raccoon_pelt", "meat": "Raccoon Meat"},
}
const LOOK_EVERY := 0.2
const RANGE := 18.0

var mood := Mood.NIBBLE
var home := Vector3.ZERO
var scared_of := Vector3.ZERO
var nature: Dictionary

var _look_wait := randf() * LOOK_EVERY
var _left := 0.0
var _hop_left := 0.0
var _jink := 0.0
var _jink_wait := 0.0


func _ready() -> void:
	nature = KINDS[coat]
	super()
	full_health = nature["health"]
	health = full_health
	home = position
	agile = 9.0
	_acceleration = 30.0
	rig.shown.visibility_range_end = 85.0
	add_to_group(&"wildlife")


func think(delta: float) -> void:
	_left -= delta
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_notice()
	match mood:
		Mood.NIBBLE:
			_nibble(delta)
		Mood.FREEZE:
			wanted_speed = 0.0
			wild.graze = 0.0
			rig.neck = 0.45
			rig.head = 0.0
			rig.ears = 1.0
			watch(scared_of)
			if _left <= 0.0:
				mood = Mood.NIBBLE
		Mood.BOLT:
			_jink_wait -= delta
			if _jink_wait <= 0.0:
				_jink_wait = life.dice.randf_range(0.25, 0.55)
				_jink = life.dice.randf_range(0.35, 0.8) * (-1.0 if _jink > 0.0 else 1.0)
			wanted_speed = nature["dash"]
			var out := (position - scared_of) * Vector3(1, 0, 1)
			heading = (out.normalized() if out.length() > 0.3 else forward()).rotated(Vector3.UP, _jink * float(nature["jinks"]))
			wild.graze = 0.0
			rig.neck = 0.0
			rig.head = 0.0
			rig.ears = -1.0
			rig.look = 0.0
			if _left <= 0.0:
				home = position
				mood = Mood.FREEZE
				_left = life.dice.randf_range(3.0, 6.0)


func _nibble(delta: float) -> void:
	rig.look = 0.0
	rig.ears = 0.2
	_hop_left -= delta
	if _hop_left <= -life.dice.randf_range(1.5, 5.0):
		_hop_left = life.dice.randf_range(0.5, 1.3)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.6, 1.6))
		if flat_gap(home) > RANGE:
			head_for(home)
	wanted_speed = HOP if _hop_left > 0.0 else 0.0
	rig.neck = -0.1
	rig.head = 0.0
	wild.graze = 0.0 if _hop_left > 0.0 else 0.9


func _notice() -> void:
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise:
		if life.is_loud(noise):
			bolt(life.to_local(noise.position))
			return
		_worry(life.to_local(noise.position))
	for who: Array in life.people():
		var gap := position.distance_to(who[0])
		var sees: float = [SIGHT.x, SIGHT.y, SIGHT.z][who[1]] * float(nature["shy"])
		if gap < sees * 0.65:
			bolt(who[0])
			return
		if gap < sees:
			_worry(who[0])
	var hunter: Array = life.hunter_near(position, 15.0)
	if not hunter.is_empty():
		bolt(hunter[0])
		return
	var infected: Vector3 = life.infected_near_to(position, 8.0)
	if infected.is_finite():
		bolt(infected)


func _worry(at: Vector3) -> void:
	if mood == Mood.BOLT:
		return
	mood = Mood.FREEZE
	scared_of = at
	_left = maxf(_left, 2.0)


func bolt(from: Vector3) -> void:
	mood = Mood.BOLT
	scared_of = from
	_left = life.dice.randf_range(2.6, 4.2)


func hurt_by(from: Vector3) -> void:
	bolt(life.to_local(from))


func called() -> String:
	return nature["name"]


func yields() -> Dictionary:
	return {"venison": nature["venison"], "scrap": nature["scrap"], "hide": nature["hide"], "pelt": nature["pelt"], "meat": nature["meat"]}
