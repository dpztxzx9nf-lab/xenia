extends Node3D
## A crow. It sits on a post, a pole or a treetop, turns its head and shifts about, and goes up
## with a caw when something loud happens. Later, when it is quiet again, it comes back.

enum Mood { PERCHED, FLYING, GONE, LANDING }

const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Hunt := preload("res://scripts/wildlife/hunt.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const SEEN_FROM := 200.0
const CLIMB := 5.5
const CRUISE := 11.0
const FLY_TIME := 11.0
const BEAT := 4.6  # Wing beats a second as it climbs.
const GIRTH := 0.16

var life: Node3D
var mood := Mood.PERCHED
var perch := Vector3.ZERO
var facing := 0.0
var wait := 0.0  # Before it reacts, so they do not all go in the same moment.
var velocity := Vector3.ZERO
## Set once the fence or the pole it sat on is gone.
var homeless := false
var coat := "crow"
var health := 0.18
var full_health := 0.18
var dead := false
var dressed := false
var eaten := 0.0
var mine := false
var shots := 0
var torn := 0.0
var bleed := 0.0
var led_by := 0
var slot := -1
var held_by: Node3D
var hit_from := Vector3.ZERO
var where := Hunt.Where.NONE
var went_in := Hunt.Where.NONE
var _gone_for := 0.0

var _still := MeshInstance3D.new()
var _body := MeshInstance3D.new()
var _wings: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _clock := randf() * 10.0
var _way := Vector3.FORWARD
var _left := 0.0
var _caws := false
var _shuffle := 0.0


func setup(manager: Node3D, at: Vector3, yaw: float, caws: bool) -> void:
	life = manager
	perch = at
	facing = yaw
	position = at
	rotation.y = yaw
	_caws = caws


func _ready() -> void:
	add_to_group(&"wildlife")
	_still.mesh = Builder.crow(&"perched")
	_body.mesh = Builder.crow(&"body")
	for part: MeshInstance3D in [_still, _body]:
		part.visibility_range_end = SEEN_FROM
		add_child(part)
	for way: float in [1.0, -1.0]:
		var wing := MeshInstance3D.new()
		wing.mesh = Builder.crow(&"inner")
		wing.position = Vector3(0.035 * way, 0.025, -0.03)
		# The other wing is the same one turned over.
		if way < 0.0:
			wing.rotation.z = PI
		var tip := MeshInstance3D.new()
		tip.mesh = Builder.crow(&"outer")
		tip.position.x = Builder.WING_SPAN
		for part: MeshInstance3D in [wing, tip]:
			part.visibility_range_end = SEEN_FROM
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wing.add_child(tip)
		_body.add_child(wing)
		_wings.append(wing)
		_tips.append(tip)
	_show_sitting(true)


func airborne() -> bool:
	return mood == Mood.FLYING or mood == Mood.LANDING


func _show_sitting(sits: bool) -> void:
	_still.visible = sits
	_body.visible = not sits


## Something frightened it, over there in world metres.
func startle(from: Vector3, after: float) -> void:
	if mood != Mood.PERCHED or wait > 0.0:
		return
	wait = maxf(after, 0.01)
	var out := (position - from) * Vector3(1, 0, 1)
	_way = (out.normalized() if out.length() > 0.5 else Vector3.FORWARD.rotated(Vector3.UP, facing)).rotated(Vector3.UP, randf_range(-0.7, 0.7))


func tick(delta: float) -> void:
	if dead:
		return
	_clock += delta
	match mood:
		Mood.PERCHED:
			_sit(delta)
		Mood.FLYING:
			_fly(delta)
		Mood.GONE:
			_left -= delta
			if _left <= 0.0 and not homeless and life.quiet_at(perch):
				mood = Mood.LANDING
				visible = true
				position = perch + _way * 70.0 + Vector3.UP * 24.0
				velocity = -_way * CRUISE
				_show_sitting(false)
		Mood.LANDING:
			_land(delta)


func _sit(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		if wait <= 0.0:
			_take_off()
		return
	_shuffle -= delta
	if _shuffle <= 0.0:
		_shuffle = randf_range(1.2, 5.0)
		facing += randf_range(-0.5, 0.5)
	# Most of the time it only sits there, and then it need not be moved at all.
	if absf(angle_difference(rotation.y, facing)) > 0.002:
		rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-9.0 * delta))
	var nod := 0.07 * maxf(0.0, sin(_clock * 0.8) - 0.6) * sin(_clock * 9.0)
	if absf(nod - rotation.x) > 0.0005 or nod == 0.0 and rotation.x != 0.0:
		rotation.x = nod


func _take_off() -> void:
	mood = Mood.FLYING
	_left = FLY_TIME
	_show_sitting(false)
	velocity = _way * 3.0 + Vector3.UP * CLIMB
	Audio.play("flap", global_position)
	if _caws:
		Audio.play("caw", global_position)


func _fly(delta: float) -> void:
	_left -= delta
	var gone := FLY_TIME - _left
	# Hard up at first, then level and away, in a wide curve.
	_way = _way.rotated(Vector3.UP, delta * 0.12 * (1.0 if perch.x + perch.z > 0.0 else -1.0))
	var wish := _way * CRUISE + Vector3.UP * (CLIMB if gone < 2.6 else 0.5 * sin(gone))
	velocity = velocity.lerp(wish, 1.0 - exp(-1.6 * delta))
	_glide(delta, 1.0 if gone < 3.2 else 0.62)
	if _left <= 0.0:
		mood = Mood.GONE
		visible = false
		_left = randf_range(45.0, 80.0)


func _land(delta: float) -> void:
	var out := perch - position
	var gap := out.length()
	if gap < 0.25 or homeless:
		position = perch
		rotation = Vector3(0, facing, 0)
		mood = Mood.PERCHED
		_show_sitting(true)
		if homeless:
			visible = false
			mood = Mood.GONE
			_left = INF
		return
	var fast := clampf(gap * 0.75, 1.6, CRUISE)
	velocity = velocity.lerp(out.normalized() * fast, 1.0 - exp(-3.5 * delta))
	if gap < 1.2:
		velocity = out.normalized() * fast
	_glide(delta, 0.4 if gap > 14.0 else 1.0)


func _glide(delta: float, effort: float) -> void:
	position += velocity * delta
	var flat := Vector2(velocity.x, velocity.z).length()
	if flat > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-6.0 * delta))
	rotation.x = lerpf(rotation.x, clampf(atan2(velocity.y, flat) * 0.6, -0.5, 0.7), 1.0 - exp(-6.0 * delta))
	var beat := _clock * TAU * BEAT * lerpf(0.6, 1.0, effort)
	var lift := sin(beat) * 0.75 * effort + 0.10
	var bend := sin(beat - 0.9) * 0.6 * effort
	_wings[0].rotation.z = lift
	_wings[1].rotation.z = PI - lift
	_tips[0].rotation.z = bend
	_tips[1].rotation.z = -bend


## How far up a wing is, for a check that it really beats.
func wing_angle() -> float:
	return _wings[0].rotation.z


func called() -> String:
	return "Crow"


func aim_center() -> Vector3:
	return global_position + Vector3.UP * (0.04 if dead else 0.12)


func bulk() -> AABB:
	return AABB(Vector3(-0.18, -0.04, -0.22), Vector3(0.36, 0.28 if not dead else 0.12, 0.44))


func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var mid := aim_center()
	var gap := mid - from
	var along := gap.dot(dir)
	if along < 0.0:
		return -1
	var miss := (gap - dir * along).length()
	if miss > GIRTH + radius * 0.08:
		return -1
	where = Hunt.Where.HEAD if miss < GIRTH * 0.45 else Hunt.Where.VITALS
	return Zombie.Zone.HEAD if where == Hunt.Where.HEAD else Zombie.Zone.BODY


func shot_there() -> void:
	went_in = where


func take_hit(amount: float, zone: int = 0) -> bool:
	if dead or not is_finite(amount) or amount <= 0.0:
		return false
	health -= amount
	shots += 1
	torn += 0.35
	WorldSfx.play_impact("flesh", aim_center())
	if health <= 0.0:
		die()
		return true
	startle(hit_from if hit_from != Vector3.ZERO else position, 0.05)
	return false


func die() -> void:
	if dead:
		return
	dead = true
	health = 0.0
	remove_from_group(&"wildlife")
	mood = Mood.GONE
	_left = INF
	visible = true
	_show_sitting(true)
	rotation.x = 1.2
	position.y = Places.height_at(position.x, position.z) + 0.04
	if life:
		life.note_death(self)
		if mine:
			life.hunt.fell(self)


func yields() -> Dictionary:
	return {"venison": 0, "scrap": 2, "hide": "Bundle of Feathers", "pelt": "feathers", "meat": "Crow"}


func is_bleeding() -> bool:
	return false


func flat_gap(at: Vector3) -> float:
	return Vector2(at.x - position.x, at.z - position.z).length()


func forward() -> Vector3:
	return -global_basis.z
