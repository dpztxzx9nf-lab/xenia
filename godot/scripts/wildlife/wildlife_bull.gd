extends "res://scripts/wildlife/wildlife_deer.gd"
## Whatever is too big to run from everything: bison, moose and cattle. One that is crowded turns to
## face you, paws and swings its horns. Whoever does not back off is run down. A herd of bison that
## does run goes over anything in its way, the infected too.

enum Stand { NONE, WARN, CHARGE, PAST }

const PAW := 1.6
const CHARGE_TIME := 3.2
const TRAMPLE_EVERY := 0.4
const TOUGH := {
	"bison_cow": {"name": "Bison", "health": 9.0, "bolt": 12.4, "shy": 0.75, "venison": 10, "scrap": 40, "hide": "Bison Robe", "pelt": "bison_robe", "meat": "Bison Meat", "alarm": "huff", "call": "grunt", "voice": 0.55, "crowd": 9.0, "nerve": 0.35, "harm": 30.0},
	"bison_bull": {"like": "bison_cow", "name": "Bison Bull", "health": 12.0, "bolt": 11.8, "venison": 12, "scrap": 55, "voice": 0.42, "crowd": 13.0, "nerve": 0.85, "harm": 42.0},
	"bison_calf": {"like": "bison_cow", "name": "Bison Calf", "health": 2.6, "venison": 4, "scrap": 14, "voice": 0.9, "crowd": 0.0, "nerve": 0.0, "harm": 0.0},
	"moose_bull": {"name": "Bull Moose", "health": 9.5, "bolt": 11.0, "shy": 0.6, "venison": 11, "scrap": 48, "hide": "Moose Hide", "pelt": "moose_hide", "meat": "Moose Meat", "alarm": "huff", "call": "grunt", "voice": 0.5, "crowd": 15.0, "nerve": 0.9, "harm": 40.0},
	"moose_cow": {"like": "moose_bull", "name": "Moose", "health": 7.5, "venison": 9, "scrap": 38, "voice": 0.65, "crowd": 12.0, "nerve": 0.55, "harm": 30.0},
	"hereford": {"name": "Cow", "health": 6.0, "bolt": 7.6, "shy": 0.28, "venison": 9, "scrap": 22, "hide": "Cowhide", "pelt": "cowhide", "meat": "Beef", "alarm": "moo", "call": "moo", "voice": 0.95, "crowd": 0.0, "nerve": 0.0, "harm": 18.0},
	"angus": {"like": "hereford", "name": "Black Cow"}, "holstein": {"like": "hereford", "name": "Dairy Cow", "voice": 1.05},
}

var stand := Stand.NONE
var foe: Node3D
var hits := 0
var trampled := 0

var _stand_left := 0.0
var _struck := false
var _trample_wait := 0.0
var _passes := 0


func _table() -> Dictionary:
	return TOUGH


func _ready() -> void:
	super()
	_acceleration = 8.5
	agile = 2.8


func think(delta: float) -> void:
	_trample_wait -= delta
	if stand == Stand.NONE:
		agile = 2.8
		super(delta)
		if mood == Mood.BOLT and speed > 6.5 and full_health > 5.0:
			_trample()
		return
	_stand_left -= delta
	_mood_left -= delta
	if not life.is_open(foe):
		_stand_down()
		return
	var at := life.to_local(foe.global_position) as Vector3
	var gap := position.distance_to(at)
	wild.graze = 0.0
	wild.bed = 0.0
	_rest_left = 0.0
	match stand:
		Stand.WARN:
			head_for(at)
			wanted_speed = 0.0
			rig.neck = -0.55 + 0.10 * sin(_stand_left * 5.0)
			rig.ears = -0.9
			rig.tail = 0.9
			if fposmod(_stand_left, 2.0) < delta:
				wild.toss = 0.55
				cry("huff", 1.0)
			if gap > float(nature["crowd"]) * 1.7:
				_stand_down()
			elif _stand_left <= 0.0 or gap < float(nature["crowd"]) * 0.42:
				if life.dice.randf() < float(nature["nerve"]) and (life.own_health or not life.is_person(foe)):
					_go(gap)
				else:
					_stand_left = PAW * 1.5
					if gap < float(nature["crowd"]) * 0.5:
						_stand_down()
						raise_alarm(at)
		Stand.CHARGE:
			# Heavy: it cannot turn once it is under way.
			agile = 0.9
			wanted_speed = float(nature["bolt"]) * 0.92
			rig.neck = -0.75
			rig.ears = -1.0
			if gap > 5.0:
				head_for(at)
			if not _struck and gap < _horns() + 0.75:
				_struck = true
				_strike(foe, float(nature["harm"]))
				_stand_left = minf(_stand_left, 0.7)
			if _stand_left <= 0.0:
				stand = Stand.PAST
				_stand_left = 1.6
		Stand.PAST:
			agile = 2.8
			wanted_speed = 2.0
			rig.neck = -0.2
			if _stand_left <= 0.0:
				if _passes < 2 and gap < float(nature["crowd"]) * 1.3:
					stand = Stand.WARN
					_stand_left = PAW * 0.7
				else:
					_stand_down()
					home = position


func _go(gap: float) -> void:
	stand = Stand.CHARGE
	_passes += 1
	_struck = false
	_stand_left = clampf(gap / 9.0 + 0.9, 1.0, CHARGE_TIME)
	cry("roar" if pitch() < 0.6 else "huff", 1.0)


func _strike(whom: Node3D, harm: float) -> void:
	hits += 1
	wild.toss = 0.55
	snaps += 1
	WorldSfx.play_3d("heavy_thud", global_position, -5.0, 48.0, 8.0)
	life.hurt(whom, self, harm, harm * 0.07)


## How far in front of its middle its forehead is.
func _horns() -> float:
	return (rig.plan["hind"]["hip"] as Vector3).z + float(rig.plan["half"]) * 1.6


func _stand_down() -> void:
	stand = Stand.NONE
	foe = null
	_passes = 0
	_calm_down()


## Over whatever is in front of it.
func _trample() -> void:
	if _trample_wait > 0.0:
		return
	for body: Node3D in life.wolf_prey():
		var at := life.to_local(body.global_position) as Vector3
		if position.distance_to(at) < _horns() + 0.6 and (at - position).dot(forward()) > -0.4:
			_trample_wait = TRAMPLE_EVERY
			trampled += 1
			_strike(body, float(nature["harm"]) * 0.7)
			return


func _notice() -> void:
	if stand != Stand.NONE:
		return
	var crowd: float = nature["crowd"]
	if mood != Mood.BOLT and crowd > 0.0:
		for body: Node3D in life.wolf_prey():
			if position.distance_to(life.to_local(body.global_position)) < crowd:
				face_up(body)
				return
	super()


## The big ones do not run from one wolf, nor from a few of the dead.
func _mind_hunters(shy: float) -> void:
	if full_health < 5.0 or float(nature["crowd"]) <= 0.0:
		super(shy)


func face_up(to: Node3D) -> void:
	if led_by != 0:
		return
	foe = to
	stand = Stand.WARN
	_stand_left = PAW * life.dice.randf_range(1.2, 2.2)


func bolt(from: Vector3) -> void:
	stand = Stand.NONE
	foe = null
	super(from)


func hurt_by(from: Vector3) -> void:
	var by: Node3D = life.person_at(from)
	if by and life.own_health and health > full_health * 0.25 and life.dice.randf() < float(nature["nerve"]) and position.distance_to(life.to_local(from)) < 38.0:
		foe = by
		_passes = 0
		_go(position.distance_to(life.to_local(from)))
		for other: Variant in life.herd_of(self):
			if is_instance_valid(other) and other != self and other.stand == Stand.NONE and other.led_by == 0:
				other.raise_alarm(life.to_local(from))
		return
	super(from)
