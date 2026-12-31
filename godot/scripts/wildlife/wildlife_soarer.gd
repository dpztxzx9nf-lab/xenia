extends Node3D
## A bird that is only ever seen from below: vultures that turn over something dead and come down to it
## once nobody is near, a hawk or an eagle over open country, and gulls along the shore. Which way they
## circle and where says something to anyone who looks up.

enum Mood { SOAR, DOWN, EAT, LEAVE }

const BirdRig := preload("res://scripts/wildlife/bird_rig.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const SPEEDS := {"vulture": 9.0, "hawk": 10.0, "eagle": 11.0, "gull": 8.5}
const CALLS := {"hawk": "hawk", "eagle": "hawk", "gull": "mewl"}
const SHY := 24.0
const EATS := 0.006

var life: Node3D
var kind := "vulture"
var mood := Mood.SOAR
var middle := Vector3.ZERO  # What it turns about, in world metres.
var wide := 30.0
var high := 34.0
var body: Node3D  # The dead animal that it came for.
var rig := BirdRig.new()

var _turn := 0.0
var _side := 1.0
var _wait := 0.0
var _call_wait := randf_range(4.0, 30.0)
var _flap := 0.0
var _speed := 9.0
var _spot := Vector3.ZERO
var _skipped := 0.0


func setup(manager: Node3D, what: String, about: Vector3, radius: float, height: float, turn: float) -> void:
	life = manager
	kind = what
	middle = about
	wide = radius
	high = height
	_turn = turn
	_side = 1.0 if int(absf(about.x)) % 2 == 0 else -1.0
	_speed = SPEEDS[what]
	position = _on_circle()


func _ready() -> void:
	add_child(rig)
	rig.setup(kind)
	rig.fly = 1.0
	rig.beat = 0.0
	rig.snap()
	_wait = randf_range(14.0, 40.0)


func _on_circle() -> Vector3:
	return middle + Vector3(cos(_turn) * wide, high + sin(_turn * 0.7 + wide) * 2.5, sin(_turn) * wide)


func tick(delta: float) -> void:
	_skipped += delta
	var away := position.distance_to(life.here)
	if _skipped < (0.0 if away < 60.0 else (0.03 if away < 160.0 else 0.07)):
		return
	delta = minf(_skipped, 0.25)
	_skipped = 0.0
	_wait -= delta
	match mood:
		Mood.SOAR:
			_soar(delta)
		Mood.DOWN:
			var out := _spot - position
			var fast := clampf(out.length() * 0.6, 1.5, _speed)
			position += out.normalized() * minf(fast * delta, out.length())
			_face(out, delta)
			rig.beat = 1.0 if out.length() < 8.0 else 0.0
			if out.length() < 0.15:
				mood = Mood.EAT
				rig.fly = 0.0
				rotation = Vector3(0, rotation.y, 0)
			elif _disturbed():
				_leave()
		Mood.EAT:
			_eat(delta)
		Mood.LEAVE:
			var up := _on_circle() - position
			position += up.normalized() * minf(_speed * delta, up.length())
			_face(up, delta)
			rig.beat = 1.0
			if up.length() < 3.0:
				mood = Mood.SOAR
				_wait = randf_range(20.0, 45.0)
	rig.pose(delta)


func _soar(delta: float) -> void:
	_turn += _side * _speed / wide * delta
	var to := _on_circle()
	var out := to - position
	position = to
	_face(out, delta)
	rig.bank = -_side * clampf(_speed * _speed / (wide * 14.0), 0.1, 0.55)
	# A few beats now and then, and between them it only holds out its wings.
	_flap -= delta
	if _flap < -randf_range(6.0, 14.0):
		_flap = randf_range(0.8, 1.8)
	rig.beat = 1.0 if _flap > 0.0 else 0.0
	_call_wait -= delta
	if _call_wait <= 0.0 and CALLS.has(kind):
		_call_wait = randf_range(14.0, 50.0)
		Audio.play(CALLS[kind], global_position, 0.85 if kind == "eagle" else 1.0)
	if kind == "vulture" and _wait <= 0.0:
		_wait = randf_range(5.0, 12.0)
		if is_instance_valid(body) and not body.dressed and body.eaten < 1.0 and not _disturbed():
			var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * (0.9 + float(body.rig.plan["half"]))
			_spot = body.position + way
			_spot.y = Places.height_at(_spot.x, _spot.z)
			mood = Mood.DOWN


func _eat(delta: float) -> void:
	rig.beat = 1.0
	rig.bank = 0.0
	if not is_instance_valid(body) or body.dressed or body.eaten >= 1.0 or _disturbed():
		_leave()
		return
	var out := body.position - position
	rotation.y = lerp_angle(rotation.y, atan2(-out.x, -out.z), 1.0 - exp(-4.0 * delta))
	rig.peck = 1.0 if sin(_wait * 2.3) > -0.3 else 0.0
	body.eaten += EATS * delta


## People, a loud noise, the infected, or something larger at the table.
func _disturbed() -> bool:
	var at: Vector3 = body.position if is_instance_valid(body) else _spot
	for who: Array in life.people():
		if (who[0] as Vector3).distance_to(at) < SHY:
			return true
	var noise: WorldStimuli.Stimulus = life.heard(life.to_global(at))
	return noise != null and life.is_loud(noise) or life.infected_near_to(at, 9.0).is_finite() or not life.hunter_near(at, 9.0).is_empty()


func _leave() -> void:
	mood = Mood.LEAVE
	rig.fly = 1.0
	rig.peck = 0.0
	Audio.play("flap", global_position)


func _face(out: Vector3, delta: float) -> void:
	if Vector2(out.x, out.z).length() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(-out.x, -out.z), 1.0 - exp(-7.0 * delta))
