extends "res://scripts/wildlife/wild_animal.gd"
## A deer, and everything else that grazes in a herd and runs: elk, pronghorn, bighorn sheep and
## horses that got loose when it all began. They feed with their heads down and one looking up, drift
## after the oldest of them, lie down in the heat of the day and at night, and when one bolts, all do.

enum Mood { GRAZE, ALERT, BOLT }

const WALK := 1.05
const BOLT := 12.5
const SIGHT := Vector3(8.0, 26.0, 44.0)  # Somebody crouching, walking or sprinting.
const WOLF_SIGHT := 26.0
const INFECTED_SIGHT := 17.0  # They have learnt how far one of those can run.
const LOOK_EVERY := 0.2
const RANGE := 34.0  # How far it strays from its meadow.
const HERD := 11.0  # And from the one it follows.
const CARRIES := 32.0  # An alarm, from one to the next.

const PLAIN := {"name": "Deer", "health": 2.1, "bolt": BOLT, "shy": 1.0, "venison": 3, "scrap": 10, "hide": "Deer Hide", "pelt": "deer_hide", "alarm": "snort", "call": "", "voice": 1.0}
const NATURES := {
	"buck": {"health": 2.6, "venison": 4, "scrap": 14},
	"fawn": {"health": 1.0, "venison": 1, "scrap": 4, "bolt": 11.6},
	"elk_cow": {"name": "Elk", "health": 4.2, "bolt": 12.0, "venison": 6, "scrap": 20, "hide": "Elk Hide", "pelt": "elk_hide", "call": "mew", "voice": 0.75},
	"elk_bull": {"name": "Bull Elk", "health": 5.4, "bolt": 11.6, "venison": 8, "scrap": 28, "hide": "Elk Hide", "pelt": "elk_hide", "call": "bugle", "voice": 0.6},
	"elk_calf": {"name": "Elk Calf", "health": 1.8, "bolt": 11.4, "venison": 2, "scrap": 7, "hide": "Elk Hide", "pelt": "elk_hide", "voice": 1.1},
	"pronghorn": {"name": "Pronghorn", "health": 2.0, "bolt": 16.0, "shy": 1.75, "venison": 3, "scrap": 13, "hide": "Pronghorn Hide", "pelt": "pronghorn_hide", "voice": 1.15},
	"ewe": {"name": "Bighorn Ewe", "health": 2.6, "bolt": 10.5, "shy": 0.9, "venison": 3, "scrap": 13, "hide": "Bighorn Hide", "pelt": "bighorn_hide", "alarm": "snort", "call": "bleat"},
	"ram": {"name": "Bighorn Ram", "health": 3.4, "bolt": 10.2, "shy": 0.8, "venison": 5, "scrap": 24, "hide": "Bighorn Hide", "pelt": "bighorn_hide", "call": "bleat", "voice": 0.7},
	"bay": {"name": "Wild Horse", "health": 5.0, "bolt": 14.5, "shy": 0.95, "venison": 6, "scrap": 16, "hide": "Horse Hide", "pelt": "horse_hide", "meat": "Horse Meat", "alarm": "whinny", "call": "nicker"},
	"buckskin": {"like": "bay"}, "pinto": {"like": "bay"}, "grey": {"like": "bay"},
}

static var _natures: Dictionary[String, Dictionary] = {}

var mood := Mood.GRAZE
## Away from here is where it runs, in world metres.
var scared_of := Vector3.ZERO
var home := Vector3.ZERO
var nature: Dictionary

var _look_wait := randf() * LOOK_EVERY
var _mood_left := 0.0
var _graze_left := 0.0
var _stroll_left := 0.0
var _rest_left := 0.0
var _bolt_in := -1.0
var _bolt_way := Vector3.ZERO
var _lame := 0.0
var _call_wait := randf_range(10.0, 60.0)


## Everything about one coat, in a table that starts from PLAIN.
func _table() -> Dictionary:
	return NATURES


func _nature_of(kind: String) -> Dictionary:
	if not _natures.has(kind):
		var made := PLAIN.duplicate()
		var row: Dictionary = _table().get(kind, {})
		if row.has("like"):
			made.merge(_table()[row["like"]], true)
		made.merge(row, true)
		_natures[kind] = made
	return _natures[kind]


func _ready() -> void:
	nature = _nature_of(coat)
	super()
	full_health = nature["health"]
	health = full_health
	home = position
	agile = 4.2
	_acceleration = 11.0
	_graze_left = life.dice.randf_range(3.0, 9.0)
	add_to_group(&"wildlife")
	add_to_group(&"grazers")
	wild.graze = 1.0
	if life.resting_hour() and life.dice.randf() < 0.45:
		_rest_left = life.dice.randf_range(20.0, 90.0)
		wild.graze = 0.0
		wild.bed = 1.0
	rig.snap()


func pitch() -> float:
	return nature["voice"]


func think(delta: float) -> void:
	_mood_left -= delta
	_look_wait -= delta
	_call_wait -= delta
	if bleed <= 0.0:
		_lame = maxf(0.0, _lame - delta * 0.02)
	if _bolt_in >= 0.0:
		_bolt_in -= delta
		if _bolt_in < 0.0:
			bolt(scared_of)
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_notice()
	match mood:
		Mood.GRAZE:
			_graze(delta)
		Mood.ALERT:
			wanted_speed = 0.0
			wild.graze = 0.0
			wild.bed = 0.0
			rig.neck = 0.22
			rig.head = 0.0
			rig.ears = 1.0
			rig.tail = 0.35
			watch(scared_of)
			if _mood_left <= 0.0:
				_calm_down()
		Mood.BOLT:
			_run()


func _run() -> void:
	wanted_speed = float(nature["bolt"]) * (1.0 - _lame)
	var out := (position - scared_of) * Vector3(1, 0, 1)
	var way := out.normalized() if out.length() > 0.5 else forward()
	# A herd goes the same way, or it would be no herd by the end of it.
	if _bolt_way != Vector3.ZERO:
		way = (way + _bolt_way * 1.4).normalized()
	# Not in a straight line: it jinks a little as it goes.
	heading = way.rotated(Vector3.UP, sin(_mood_left * 1.7 + float(get_instance_id() % 7)) * 0.28)
	wild.graze = 0.0
	wild.bed = 0.0
	rig.neck = 0.05
	rig.head = 0.0
	rig.ears = -0.6
	rig.tail = 1.0
	rig.look = 0.0
	if _mood_left <= 0.0:
		# Once clear it stops and looks back.
		home = position
		_bolt_way = Vector3.ZERO
		mood = Mood.ALERT
		_mood_left = life.dice.randf_range(4.0, 7.0)


func _graze(delta: float) -> void:
	rig.ears = 0.1
	rig.tail = 0.0
	rig.look = 0.0
	rig.neck = 0.0
	rig.head = 0.0
	if _call_wait <= 0.0:
		_call_wait = life.dice.randf_range(35.0, 110.0)
		if nature["call"] != "" and away < 200.0:
			wild.graze = 0.0
			wild.bed = 0.0
			_rest_left = 0.0
			_graze_left = 2.4
			rig.neck = 0.5
			cry(nature["call"], 1.1)
	var lead := _leader()
	if _rest_left > 0.0:
		_rest_left -= delta
		wanted_speed = 0.0
		wild.graze = 0.0
		wild.bed = 1.0
		wild.chew = 1.0
		if _rest_left <= 0.0:
			wild.bed = 0.0
			wild.chew = 0.0
			_graze_left = 3.0
		return
	if _stroll_left > 0.0:
		_stroll_left -= delta
		wanted_speed = WALK
		wild.graze = 0.0
		rig.neck = -0.30
		if _stroll_left <= 0.0:
			_graze_left = life.dice.randf_range(5.0, 12.0)
		return
	wanted_speed = 0.0
	_graze_left -= delta
	# One in a few keeps its head up for the rest.
	wild.graze = 0.0 if rig.neck > 0.3 or sin(_graze_left * 0.45 + float(get_instance_id() % 11)) > 0.86 else 1.0
	if _graze_left <= 0.0:
		if life.dice.randf() < (0.34 if life.resting_hour() else 0.05):
			_rest_left = life.dice.randf_range(35.0, 120.0)
			return
		_stroll_left = life.dice.randf_range(1.6, 4.0)
		if lead != self and flat_gap(lead.position) > HERD:
			head_for(lead.position)
			_stroll_left = minf(9.0, (flat_gap(lead.position) - HERD * 0.5) / WALK)
		elif flat_gap(home) > RANGE and lead == self:
			head_for(home)
			_stroll_left = 6.0
		else:
			heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.3, 1.3))


## The first of its herd that still stands.
func _leader() -> Node3D:
	if has_meta(&"group"):
		for one: Variant in life._groups.get(get_meta(&"group"), []):
			if is_instance_valid(one) and not one.dead:
				return one
	return self


func _calm_down() -> void:
	mood = Mood.GRAZE
	_stroll_left = 0.0
	_graze_left = life.dice.randf_range(4.0, 9.0)
	if bleed > 0.0:
		_rest_left = Hunt.LIES_UP  # Nobody came after it, so it lies down.


func _notice() -> void:
	var shy: float = nature["shy"]
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise:
		var at: Vector3 = life.to_local(noise.position)
		if life.is_loud(noise):
			raise_alarm(at)
			return
		worry(at)
	for who: Array in life.people():
		var gap := position.distance_to(who[0])
		var sees: float = [SIGHT.x, SIGHT.y, SIGHT.z][who[1]] * shy
		if gap < sees * 0.55:
			raise_alarm(who[0])
			return
		if gap < sees:
			worry(who[0])
	var smell: Array = life.hunt.scent_at(position)
	if not smell.is_empty():
		if smell[1] > Hunt.ALARMS:
			raise_alarm(smell[0])
			return
		worry(smell[0])
	_mind_hunters(shy)


func _mind_hunters(shy: float) -> void:
	var hunter: Array = life.hunter_near(position, WOLF_SIGHT * maxf(shy, 1.0))
	if not hunter.is_empty():
		raise_alarm(hunter[0])
		return
	var infected: Vector3 = life.infected_near_to(position, INFECTED_SIGHT * 1.7)
	if infected.is_finite():
		if position.distance_to(infected) < INFECTED_SIGHT * (0.75 if mood == Mood.GRAZE else 1.0):
			raise_alarm(infected)
		else:
			worry(infected)


## Something is there. Listen, and get ready to go.
func worry(at: Vector3) -> void:
	if mood == Mood.BOLT:
		return
	scared_of = at
	mood = Mood.ALERT
	_rest_left = 0.0
	_mood_left = maxf(_mood_left, 3.5)


## It goes, and takes the others along: each a moment behind the one before it, all the same way.
func raise_alarm(from: Vector3) -> void:
	if mood == Mood.BOLT:
		_mood_left = maxf(_mood_left, 2.5)
		scared_of = from
		return
	var way := ((position - from) * Vector3(1, 0, 1)).normalized()
	bolt(from)
	_bolt_way = way
	for other: Variant in life.herd_of(self):
		if is_instance_valid(other) and other != self and other.led_by == 0 and other.position.distance_to(position) < CARRIES and other.mood != Mood.BOLT and other._bolt_in < 0.0:
			other.scared_of = from
			other._bolt_way = way
			other._bolt_in = life.dice.randf_range(0.08, 0.45)


func bolt(from: Vector3) -> void:
	if led_by != 0:
		return
	if mood != Mood.BOLT and away < 90.0:
		cry(nature["alarm"], 1.0)
	mood = Mood.BOLT
	scared_of = from
	_rest_left = 0.0
	_bolt_in = -1.0
	_mood_left = life.dice.randf_range(5.0, 7.5)
	_stroll_left = 0.0


## Whatever else startled it, now or before, it does not run into the flames.
func run_from_fire(from: Vector3) -> void:
	bolt(from)
	if led_by == 0:
		_bolt_way = ((position - from) * Vector3(1, 0, 1)).normalized()


func hurt_by(from: Vector3) -> void:
	_lame = minf(0.62, _lame + (0.42 if went_in == Hunt.Where.LEGS else 0.18))
	life.startle_herd(self, life.to_local(from))


func called() -> String:
	return nature["name"]


## What dressing it gives.
func yields() -> Dictionary:
	var gives := {"venison": nature["venison"], "scrap": nature["scrap"], "hide": nature["hide"], "pelt": nature["pelt"]}
	if nature.has("meat"):
		gives["meat"] = nature["meat"]
	return gives
