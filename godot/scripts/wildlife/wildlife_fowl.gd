extends "res://scripts/wildlife/wild_animal.gd"
## Birds worth a shot: turkeys that would rather run, quail that all burst up from under your feet,
## pheasants, geese on the grass, and ducks on the water, which circle and come back once it is quiet.
## One that is hit in the air falls where it was going.

enum Mood { FEED, ALERT, RUN, FLY }

const Bird := preload("res://scripts/wildlife/bird_body.gd")
const BirdRig := preload("res://scripts/wildlife/bird_rig.gd")
const LOOK_EVERY := 0.2
const RANGE := 26.0
const KINDS := {
	"turkey": {"name": "Turkey", "health": 0.9, "walk": 0.7, "run": 7.6, "air": 13.0, "high": 9.0, "far": 5.0, "flush": 9.0, "shy": 1.5, "call": "gobble", "alarm": "cluck", "venison": 3, "scrap": 6, "meat": "Turkey"},
	"turkey_hen": {"like": "turkey", "health": 0.7, "call": "cluck", "venison": 2, "scrap": 4},
	"pheasant": {"name": "Pheasant", "health": 0.4, "walk": 0.6, "run": 5.0, "air": 15.0, "high": 7.0, "far": 6.0, "flush": 5.5, "shy": 0.8, "call": "crow_cock", "alarm": "crow_cock", "venison": 1, "scrap": 4, "meat": "Pheasant"},
	"quail": {"name": "Quail", "health": 0.2, "walk": 0.5, "run": 4.0, "air": 13.5, "high": 4.0, "far": 3.2, "flush": 4.6, "shy": 0.6, "call": "quail", "alarm": "cluck", "voice": 1.7, "venison": 1, "scrap": 1, "meat": "Quail"},
	"mallard": {"name": "Duck", "health": 0.4, "walk": 0.5, "run": 1.2, "air": 16.0, "high": 26.0, "far": 26.0, "flush": 24.0, "shy": 1.3, "call": "quack", "alarm": "quack", "venison": 1, "scrap": 3, "meat": "Duck", "swims": true},
	"mallard_hen": {"like": "mallard"},
	"goose": {"name": "Goose", "health": 0.8, "walk": 0.6, "run": 3.0, "air": 15.0, "high": 30.0, "far": 24.0, "flush": 15.0, "shy": 1.3, "call": "honk", "alarm": "honk", "venison": 2, "scrap": 5, "meat": "Goose"},
}
const SIGHT := Vector3(4.5, 14.0, 24.0)

var mood := Mood.FEED
var home := Vector3.ZERO
var scared_of := Vector3.ZERO
var nature: Dictionary
var velocity := Vector3.ZERO
var bird: BirdRig:
	get:
		return rig as BirdRig

var _look_wait := randf() * LOOK_EVERY
var _left := 0.0
var _stroll_left := 0.0
var _call_wait := randf_range(8.0, 60.0)
var _up_in := -1.0
var _way := Vector3.FORWARD
var _curve := 0.0
var _landing := false


func _make_rig() -> Rig:
	return BirdRig.new()


func _ready() -> void:
	nature = (KINDS[KINDS[coat]["like"]] as Dictionary).duplicate() if KINDS[coat].has("like") else (KINDS[coat] as Dictionary).duplicate()
	nature.merge(KINDS[coat], true)
	super()
	full_health = nature["health"]
	health = full_health
	home = position
	agile = 6.0
	_acceleration = 18.0
	add_to_group(&"wildlife")
	_sit_down()


func pitch() -> float:
	return nature.get("voice", 1.0)


func swims() -> bool:
	return nature.get("swims", false)


func _sit_down() -> void:
	velocity = Vector3.ZERO
	_landing = false
	bird.fly = 0.0
	bird.bank = 0.0
	bird.float_low = 1.0 if swims() and is_finite(life.water_at(position)) else 0.0


func airborne() -> bool:
	return mood == Mood.FLY


func think(delta: float) -> void:
	_left -= delta
	_look_wait -= delta
	_call_wait -= delta
	if _up_in >= 0.0:
		_up_in -= delta
		if _up_in < 0.0:
			take_off(scared_of)
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_notice()
	match mood:
		Mood.FEED:
			_feed(delta)
		Mood.ALERT:
			wanted_speed = 0.0
			bird.peck = 0.0
			rig.neck = 0.6
			watch(scared_of)
			if _left <= 0.0:
				mood = Mood.FEED
		Mood.RUN:
			var out := (position - scared_of) * Vector3(1, 0, 1)
			heading = (out.normalized() if out.length() > 0.3 else forward()).rotated(Vector3.UP, sin(_left * 3.0) * 0.4)
			wanted_speed = nature["run"]
			bird.peck = 0.0
			rig.neck = -0.6
			if _left <= 0.0:
				home = position
				mood = Mood.ALERT
				_left = life.dice.randf_range(3.0, 6.0)


func _feed(delta: float) -> void:
	rig.look = 0.0
	rig.neck = 0.0
	_stroll_left -= delta
	if _stroll_left <= 0.0:
		_stroll_left = life.dice.randf_range(3.0, 8.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-1.4, 1.4))
		if flat_gap(home) > RANGE:
			head_for(home)
	var walks := _stroll_left > 2.6
	wanted_speed = float(nature["walk"]) if walks else 0.0
	bird.peck = 1.0 if not walks and sin(_stroll_left * 3.4) > -0.2 and bird.float_low < 0.5 else 0.0
	bird.strut = move_toward(bird.strut, 0.0, delta * 0.2)
	if _call_wait <= 0.0:
		_call_wait = life.dice.randf_range(18.0, 70.0)
		if away < 150.0:
			bird.peck = 0.0
			if coat == "turkey":
				bird.strut = 1.0
			cry(nature["call"], 0.8)


func _notice() -> void:
	if mood == Mood.FLY:
		return
	var noise: WorldStimuli.Stimulus = life.heard(global_position)
	if noise:
		var at: Vector3 = life.to_local(noise.position)
		if life.is_loud(noise):
			bolt(at)
			return
		_worry(at)
	for who: Array in life.people():
		var gap := position.distance_to(who[0])
		var sees: float = [SIGHT.x, SIGHT.y, SIGHT.z][who[1]] * float(nature["shy"])
		if gap < minf(sees, float(nature["flush"]) * (0.6 if who[1] == 0 else 1.0)):
			_all_up(who[0])
			return
		if gap < sees * 0.75 and float(nature["run"]) > 3.5 and coat != "quail":
			_run_from(who[0])
			return
		if gap < sees:
			_worry(who[0])
	var hunter: Array = life.hunter_near(position, 13.0)
	if not hunter.is_empty():
		_all_up(hunter[0])
		return
	var infected: Vector3 = life.infected_near_to(position, 9.0)
	if infected.is_finite():
		_all_up(infected)


func _worry(at: Vector3) -> void:
	if mood == Mood.FEED or mood == Mood.ALERT:
		mood = Mood.ALERT
		scared_of = at
		_left = maxf(_left, 2.0)


func _run_from(at: Vector3) -> void:
	if mood != Mood.RUN and away < 60.0:
		cry(nature["alarm"], 0.8)
	mood = Mood.RUN
	scared_of = at
	_left = life.dice.randf_range(2.0, 3.5)


func bolt(from: Vector3) -> void:
	if led_by == 0:
		_all_up(from)


## One goes up, and the others with it.
func _all_up(from: Vector3) -> void:
	for other: Variant in life.herd_of(self):
		if is_instance_valid(other) and other.led_by == 0 and other.mood != Mood.FLY and other._up_in < 0.0 and other.position.distance_to(position) < 25.0:
			other.scared_of = from
			other._up_in = life.dice.randf_range(0.0, 0.5) if other != self else 0.0


func take_off(from: Vector3) -> void:
	if mood == Mood.FLY:
		return
	mood = Mood.FLY
	_landing = false
	scared_of = from
	_left = float(nature["far"]) * life.dice.randf_range(0.8, 1.3)
	_curve = life.dice.randf_range(-0.22, 0.22) if not swims() else life.dice.randf_range(0.12, 0.2) * (1.0 if home.x > from.x else -1.0)
	var out := (position - from) * Vector3(1, 0, 1)
	_way = (out.normalized() if out.length() > 0.3 else forward()).rotated(Vector3.UP, life.dice.randf_range(-0.6, 0.6))
	velocity = _way * 4.0 + Vector3.UP * 4.5
	bird.fly = 1.0
	bird.beat = 1.0
	bird.float_low = 0.0
	bird.peck = 0.0
	rig.look = 0.0
	Audio.play("flap", global_position)
	if life.dice.randf() < 0.5:
		cry(nature["alarm"], 0.8)


func move(delta: float) -> void:
	if mood != Mood.FLY:
		super(delta)
		return
	var land := _surface(position)
	var over := position.y - land
	var fast: float = nature["air"]
	_way = _way.rotated(Vector3.UP, _curve * delta)
	var wish := _way * fast
	if _left > 0.0:
		wish.y = clampf((float(nature["high"]) - over) * 0.8, -3.0, 5.5)
	else:
		if swims() and not _landing:
			# Back over the water that it came from.
			var back := (home - position) * Vector3(1, 0, 1)
			_way = _way.slerp(back.normalized(), minf(1.0, delta * 1.6)).normalized() if back.length() > 1.0 and _way.dot(back.normalized()) > -0.98 else _way
			if back.length() < 34.0:
				_landing = true
				if not life.quiet_at(home):
					_landing = false
					_left = 14.0
		else:
			_landing = true
		wish = _way * fast * (1.0 if not _landing else clampf(over / 9.0, 0.25, 1.0))
		wish.y = -clampf(over * 0.55, 0.8, 5.0) if _landing else clampf((14.0 - over) * 0.4, -2.0, 2.0)
		if swims() and _landing:
			# Straight down to its own piece of water.
			var left := (home - position) * Vector3(1, 0, 1)
			var pace := clampf(left.length() * 0.7, 1.0, fast)
			if left.length() > 0.5:
				_way = left.normalized()
			wish = _way * pace
			wish.y = -clampf(over * 1.1 / maxf(0.7, left.length() / pace), 0.5, 9.0)
	velocity = velocity.lerp(wish, 1.0 - exp(-2.2 * delta))
	position += velocity * delta
	_going = velocity
	speed = Vector2(velocity.x, velocity.z).length()
	rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-6.0 * delta))
	rotation.x = lerpf(rotation.x, clampf(atan2(velocity.y, speed) * 0.6, -0.5, 0.7), 1.0 - exp(-6.0 * delta))
	heading = forward()
	bird.bank = clampf(_curve * 2.0, -0.5, 0.5)
	bird.beat = 1.0 if velocity.y > 0.5 or swims() and not _landing or over < 2.0 else 0.15
	position.y = maxf(position.y, land)
	if _landing and over < 0.35:
		if is_finite(life.water_at(position)) if swims() else _dry(position):
			mood = Mood.ALERT
			_left = 3.0
			home = position if not swims() else home
			rotation.x = 0.0
			speed = 1.0
			_sit_down()
			_settle(true)
		elif not swims():
			_landing = false
			_left = 3.0


## Ground or water, whichever is on top.
func _surface(at: Vector3) -> float:
	var wet: float = life.water_at(at)
	return wet if is_finite(wet) else Places.height_at(at.x, at.z)


func floor_y(at: Vector3) -> float:
	var wet: float = life.water_at(at) if swims() or dead else INF
	return wet - 0.03 if is_finite(wet) else super(at)


func _dry(at: Vector3) -> bool:
	return is_finite(life.water_at(at)) if swims() and bird.float_low > 0.5 else super(at)


func hurt_by(from: Vector3) -> void:
	_all_up(life.to_local(from))


func die() -> void:
	bird.fly = 0.0
	bird.float_low = 0.0
	bird.peck = 0.0
	bird.strut = 0.0
	rotation.x = 0.0
	if mood != Mood.FLY:
		velocity = Vector3.ZERO
	super()


func _lie(delta: float) -> void:
	var land := floor_y(position) if away < NEAR else _surface(position)
	if position.y > land + 0.12 and not is_instance_valid(held_by) and not _laid.is_finite():
		# It comes down in a tumble.
		velocity = Vector3(velocity.x * exp(-0.7 * delta), velocity.y - 9.8 * delta, velocity.z * exp(-0.7 * delta))
		position += velocity * delta
		rotation.x += delta * 6.0
		_gone_for = 0.0
		if position.y <= land + 0.12:
			position.y = land
			rotation.x = 0.0
			WorldSfx.play_impact("flesh", global_position)
			_settle(true)
		rig.pose(delta)
		return
	super(delta)


func holding() -> int:
	return (1024 if bird.fly > 0.5 else 0) | (2048 if bird.float_low > 0.5 else 0) | (1 if bird.peck > 0.5 else 0) | (4096 if bird.strut > 0.4 else 0) | (8192 if bird.beat < 0.5 else 0) | (256 if rig.neck > 0.3 else 0)


func hold_like(bits: int) -> void:
	if bits & 1024 and bird.fly < 0.5:
		Audio.play("flap", global_position)
	bird.fly = 1.0 if bits & 1024 else 0.0
	mood = Mood.FLY if bits & 1024 else Mood.ALERT
	bird.float_low = 1.0 if bits & 2048 else 0.0
	bird.peck = 1.0 if bits & 1 else 0.0
	bird.strut = 1.0 if bits & 4096 else 0.0
	bird.beat = 0.15 if bits & 8192 else 1.0
	rig.neck = 0.6 if bits & 256 else 0.0


func _follow_lead(delta: float) -> void:
	var high := _goal.y
	super(delta)
	if mood == Mood.FLY:
		position.y = lerpf(position.y, high, 1.0 - exp(-7.0 * delta))
		velocity = _going


func _settle(at_once: bool, delta := 0.0) -> void:
	if mood != Mood.FLY or dead:
		super(at_once, delta)


func called() -> String:
	return nature["name"]


func yields() -> Dictionary:
	return {"venison": nature["venison"], "scrap": nature["scrap"], "hide": "Bundle of Feathers", "pelt": "feathers", "meat": nature["meat"]}
