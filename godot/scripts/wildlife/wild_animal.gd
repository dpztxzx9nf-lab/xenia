extends Node3D
## What every four-legged animal has in common: walking over the ground, being hit, lying dead
## until it is dressed, and thinking less the further off it is. Deer, wolves, dogs and the
## infected predators all stand on this.
##
## Its place is in the space of the wildlife node, which lies over the zone, so `position` is a
## place in world metres and stays right when the floating origin moves.

const Rig := preload("res://scripts/wildlife/wildlife_rig.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const NEAR := 45.0  # Closer than this, the floor is asked for by a ray.
const UNDER_LAND := 3.0  # Further down than this is a tunnel, not a dip in the ground.
const SEEN_FROM := 230.0
const FEEL_EVERY := 0.18
const CARCASS_TIME := 240.0

## The wildlife manager.
var life: Node3D
var rig := _make_rig()
var coat := ""
var health := 2.0
var full_health := 2.0
var dead := false
## Where the last hit came from, in the scene. Set by blasts as well.
var hit_from := Vector3.ZERO
var speed := 0.0
var wanted_speed := 0.0
## Which way it wants to go, flat. It turns as fast as `agile` lets it.
var heading := Vector3.FORWARD
var agile := 3.5
var dressed := false
## Metres from the player, seen a few times a second.
var away := INF

## A dog has it in its mouth, or has laid it at its person's feet.
var held_by: Node3D
var brought := false
## How often it has sprung clear when a zombie swings back at it.
var dodges := 0.45

var _acceleration := 9.0
var _floor_at := Vector2.INF  # Where the floor was last asked for,
var _floor_y := 0.0  # what it was there,
var _slope := Vector2.ZERO  # and how it runs along x and z.
var _feel_wait := randf() * FEEL_EVERY
var _swerve := 0.0
var _skipped := 0.0
var _gone_for := 0.0
var _blow_left := -1.0  # A zombie is about to land one on it.
var _blow_by: Node3D


func setup(manager: Node3D, kind: String, at: Vector3, yaw: float) -> void:
	life = manager
	coat = kind
	position = at
	rotation.y = yaw
	heading = forward()


func _ready() -> void:
	add_child(rig)
	rig.setup(_looks())
	rig.shown.visibility_range_end = SEEN_FROM
	away = position.distance_to(life.here)  # So that the first floor asked for can be indoors.
	_settle(true)


func _make_rig() -> Rig:
	return Rig.new()


## What the rig is told to draw.
func _looks() -> String:
	return coat


func forward() -> Vector3:
	return Basis(Vector3.UP, rotation.y) * Vector3.FORWARD


## Called every frame by the manager. Far off, several frames are taken at once.
func tick(delta: float) -> void:
	away = position.distance_to(life.here)
	_skipped += delta
	var every := 0.0 if away < 60.0 else (0.05 if away < 120.0 else 0.12)
	if _skipped < every:
		return
	delta = minf(_skipped, 0.25)
	_skipped = 0.0
	if dead:
		_lie(delta)
		return
	_tick_blow(delta)
	if dead:
		return
	think(delta)
	move(delta)
	rig.pace = speed
	if away < SEEN_FROM:
		rig.pose(delta)


## What the prompt calls it.
func called() -> String:
	return coat.capitalize()


## The mind of each kind.
func think(_delta: float) -> void:
	pass


# Getting about

func move(delta: float) -> void:
	speed = move_toward(speed, wanted_speed, _acceleration * delta)
	var way := heading
	if speed > 0.1:
		_feel_wait -= delta
		if _feel_wait <= 0.0:
			_feel_wait = FEEL_EVERY
			_swerve = _feel_ahead()
		way = heading.rotated(Vector3.UP, _swerve)
	var turn := angle_difference(rotation.y, atan2(-way.x, -way.z))
	if speed > 0.1 or absf(turn) > 0.35:
		rotation.y += clampf(turn, -agile * delta, agile * delta)
	# It slows down into a sharp turn instead of sliding round it.
	var going := forward() * speed * clampf(1.15 - absf(turn) * 0.45, 0.35, 1.0)
	position += going * delta
	_settle(false, delta)


## Stand on the floor, leaning with it.
func _settle(at_once: bool, delta := 0.0) -> void:
	var flat := Vector2(position.x, position.z)
	if at_once or flat.distance_to(_floor_at) > 0.3:
		_floor_at = flat
		var y := floor_y(position)
		var ahead := forward() * 0.55
		var front := floor_y(position + ahead)
		# A step up or down is no slope.
		var tilt := (front - y) / 0.55 if absf(front - y) < 0.5 else 0.0
		_slope = Vector2(ahead.x, ahead.z).normalized() * tilt
		_floor_y = y
	var on := _floor_y + _slope.dot(flat - _floor_at)
	position.y = on if at_once else lerpf(position.y, on, 1.0 - exp(-14.0 * delta))
	var lean := atan(_slope.dot(Vector2(forward().x, forward().z)))
	rotation.x = lean if at_once else lerp_angle(rotation.x, lean, 1.0 - exp(-7.0 * delta))


## The height of whatever is underfoot, floors and stairs too when somebody is near enough to see.
func floor_y(at: Vector3) -> float:
	if away < NEAR:
		var hit: Dictionary = life.ray(at + Vector3.UP * 0.9, at + Vector3.DOWN * 1.8)
		if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.4:
			return life.to_local(hit["position"]).y
	# Down in the tunnels or a bunker the land is overhead, so it stays on the level it is on.
	var land := Places.height_at(at.x, at.z)
	return at.y if at.y < land - UNDER_LAND else land


## How far to turn aside, for a wall, a car or water in front.
func _feel_ahead() -> float:
	var reach := 1.6 + speed * 0.45
	if _open(heading, reach):
		return 0.0
	for turn: float in [0.6, 1.2, 1.9]:
		# Rather go on round the same side.
		for way: float in ([1.0, -1.0] if _swerve >= 0.0 else [-1.0, 1.0]):
			if _open(heading.rotated(Vector3.UP, turn * way), reach):
				return turn * way
	return PI


func _open(way: Vector3, reach: float) -> bool:
	var to := position + way * reach
	if away < 90.0:
		var hit: Dictionary = life.ray(position + Vector3.UP * 0.55, to + Vector3.UP * 0.55 + Vector3.UP * maxf(0.0, _slope.dot(Vector2(way.x, way.z)) * reach))
		if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.6:
			return false
	return _dry(to)


func _dry(at: Vector3) -> bool:
	return Places.height_at(at.x, at.z) > 0.6


func head_for(at: Vector3) -> void:
	var out := (at - position) * Vector3(1, 0, 1)
	if out.length() > 0.05:
		heading = out.normalized()


## Turn the head towards something, as far as a neck goes.
func watch(at: Vector3) -> void:
	var out := at - position
	rig.look = clampf(angle_difference(rotation.y, atan2(-out.x, -out.z)), -1.1, 1.1)


func flat_gap(at: Vector3) -> float:
	return Vector2(at.x - position.x, at.z - position.z).length()


# Being hit. player.gd asks for these of whatever it aims at.

func aim_center() -> Vector3:
	return global_position + Vector3.UP * (0.2 if dead else float((rig.plan["root"] as Vector3).y))


## The box that it stands or lies in, in its own space.
func bulk() -> AABB:
	var girth: float = rig.plan["half"]
	var tall: float = 0.55 if dead else (rig.plan["root"] as Vector3).y + girth + 0.12
	var long: float = rig.plan["hind"]["hip"].z + girth + 0.12
	var wide := maxf(girth * 1.25, 0.4 if dead else 0.0)
	return AABB(Vector3(-wide, 0.0, -long - 0.15), Vector3(wide * 2.0, tall, long * 2.0 + 0.15))


## Which part a shot along this line touches, or -1 for a miss.
func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var girth: float = rig.plan["half"]
	var skull := to_global(rig.skull())
	if _miss(from, dir, skull, skull) <= girth * 0.72 + radius * 0.05:
		return Zombie.Zone.HEAD
	var tall: float = (rig.plan["root"] as Vector3).y
	var long: float = rig.plan["hind"]["hip"].z
	var rump := to_global(Vector3(0, tall, long))
	var chest := to_global(Vector3(0, tall, -long))
	if _miss(from, dir, chest, rump) <= girth * 1.25 + radius * 0.10:
		return Zombie.Zone.BODY
	if _miss(from, dir, chest, skull) <= girth * 0.7 + radius * 0.06:
		return Zombie.Zone.BODY
	for z: float in [-long, long]:
		if _miss(from, dir, to_global(Vector3(0, 0.05, z)), to_global(Vector3(0, tall, z))) <= girth * 0.8 + radius * 0.05:
			return Zombie.Zone.LEGS
	return -1


## The closest that a line comes to a stretch between two points.
static func _miss(from: Vector3, dir: Vector3, low: Vector3, high: Vector3) -> float:
	var span := high - low
	var gap := from - low
	var across := span.dot(dir)
	var size := span.length_squared() - across * across
	var t := 0.5 if size < 0.0001 else clampf((span.dot(gap) - across * dir.dot(gap)) / size, 0.0, 1.0)
	var out := low + span * t - from
	return (out - dir * out.dot(dir)).length()


## In the weapons' own damage, about 1 for a rifle round. True if it died of this.
func take_hit(amount: float, _zone: int = 0) -> bool:
	if dead or not is_finite(amount) or amount <= 0.0:
		return false
	health -= amount
	WorldSfx.play_impact("flesh", aim_center())
	if health <= 0.0:
		die()
		return true
	hurt_by(hit_from)
	return false


## It was hurt from there, a place in the scene.
func hurt_by(_from: Vector3) -> void:
	pass


func die() -> void:
	dead = true
	health = 0.0
	speed = 0.0
	wanted_speed = 0.0
	remove_from_group(&"wildlife")
	rig.pace = 0.0
	rig.flat = 1.0
	rig.sit = 0.0
	rig.crouch = 0.0
	rig.neck = -0.25
	rig.head = 0.1
	rig.look = 0.0
	rig.ears = -0.5
	rig.tail = 0.0
	rig.wag = 0.0
	life.note_death(self)


func _lie(delta: float) -> void:
	_gone_for += delta
	if not is_instance_valid(held_by):
		_settle(false, delta)
	if away < SEEN_FROM and _gone_for < 4.0:
		rig.pose(delta)
	elif away > 60.0 and _gone_for > CARCASS_TIME or dressed and _gone_for > 1.5:
		queue_free()


# Zombies give as good as they get

## This animal has just bitten that zombie, and keeps it busy. It swings back when it can.
func provoke(zombie: Node3D) -> void:
	if not is_instance_valid(zombie) or zombie.get("dead") == true or zombie.get("replica") == true:
		return
	zombie._lure = global_position
	zombie._lure_left = 1.6
	zombie._listen_wait = 1.6
	if _blow_left >= 0.0 or zombie._hit_cd > 0.0 or zombie._stunned > 0.0 or zombie.asleep:
		return
	zombie._hit_cd = float(Zombie.HIT_COOLDOWN[zombie.kind])
	zombie.humanoid.attack()
	_blow_left = float(Zombie.Humanoid.ATTACK_LANDS[zombie.kind])
	_blow_by = zombie


func _tick_blow(delta: float) -> void:
	if _blow_left < 0.0:
		return
	_blow_left -= delta
	if _blow_left >= 0.0:
		return
	# Often enough it has sprung clear by then.
	if is_instance_valid(_blow_by) and _blow_by.get("dead") != true and _blow_by.global_position.distance_to(global_position) < 2.3 and life.dice.randf() > dodges:
		mauled(float(Zombie.DAMAGE[_blow_by.kind]), _blow_by.global_position)


## A blow in the player's kind of damage, out of 100.
func mauled(amount: float, from: Vector3) -> void:
	hit_from = from
	take_hit(amount * 0.045)
