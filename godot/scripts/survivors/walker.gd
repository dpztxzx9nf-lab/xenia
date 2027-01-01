extends CharacterBody3D
## A survivor on the way home behind the player who got them out. This player's own game thinks for
## them; the others only draw them, see survivors.gd. They have no gun. They keep to their guide's
## heels, get behind them when infected come, and can be told to wait. Bitten too often they go down,
## and somebody has to help them up before they bleed to death.

const People := preload("res://scripts/survivors/survivor_people.gd")
const Folk := preload("res://scripts/survivors/folk_body.gd")
const Way := preload("res://scripts/zombie_way.gd")
const How := preload("res://scripts/survivors/walk_net.gd").How

signal said(line: String)
signal fell()
signal died()

const HEALTH := 100.0
const HELPED := 45.0  # Of that, once they are helped up.
const BLEEDS := 75.0  # Seconds until it is too late.
const HEALS := 1.6  # A second, once nothing has bitten them for a while.
const GRAVITY := 18.0
const HEEL := 2.1
const LAG := 3.4
const RUN := 6.3
const WALK := 2.4
const FLEES := 7.5
const WARY := 17.0
const STEP := 0.42
const TRAIL := 0.7
const TRAIL_MOST := 140
const LOST := 42.0
const STUCK := 2.0
const ASLEEP := 130.0  # Left this far behind they only wait.
const LIES_FOR := 90.0

var life: Node3D  # survivors.gd
var player: Node3D  # Whom the search for a way leaves out: the guide.
var seed := 0
var folk := Folk.new()
var health := HEALTH
var waits := false
var behind := 0.0  # How much further back than right at the heels, for one who follows another.
var down := false
var dead := false
var aboard := false
var bleeds := BLEEDS
var foe: Node3D  # The infected that is nearest and awake.
var words := 0  # What was said last, for the others: the number changes when something is.

var _trail: Array[Vector3] = []
var _way: Way
var _stuck := 0.0
var _hurt := 0.0
var _look := 0.0
var _apart := 0.0
var _speech := 0.0
var _straight := false
var _doubt := 0.0
var _lies := 0.0
var _low := false
var _pace := 0.0


func setup(manager: Node3D, number: int) -> void:
	life = manager
	player = manager.player
	seed = number
	folk.setup(number)
	name = "Walker%d" % number
	collision_layer = 0  # Nobody is ever stuck behind them in a doorway, or shoots them by mistake.
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45


func _ready() -> void:
	var hull := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.7
	hull.shape = capsule
	hull.position.y = 0.86
	add_child(hull)
	add_child(folk)
	_way = Way.new(self)


func how() -> int:
	return How.AWAY if aboard else How.DOWN if down else How.LOW if _low else How.UP


func pace() -> float:
	return _pace


func shift(by: Vector3) -> void:
	_way.shift(by)
	for i in _trail.size():
		_trail[i] += by


func says(from: Array[String], every := 0.0) -> void:
	if every > 0.0 and _speech > 0.0:
		return
	_speech = every
	words = (words + 1) % 1000
	folk.says(People.line(from, words + seed))
	said.emit(folk.said)


# Harm

## By an infected, or by whoever runs them.
func take_bite(harm: float) -> void:
	if down or dead or aboard or not is_finite(harm) or harm <= 0.0:
		return
	health -= harm
	_hurt = 9.0
	folk.humanoid.react_hit()
	WorldSfx.play_impact("flesh", global_position + Vector3.UP)
	if health > 0.0:
		return
	health = 0.0
	down = true
	bleeds = BLEEDS
	velocity = Vector3.ZERO
	folk.set_down(true)
	says(People.FALLS)
	fell.emit()


func help_up() -> void:
	if not down or dead:
		return
	down = false
	waits = false
	health = HELPED
	_hurt = 0.0
	_trail.clear()
	folk.set_down(false)
	says(People.RISES)


## Off to where their guide is, out of sight if there is such a place.
func rejoin() -> void:
	var spots: Array[Vector3] = life.places_behind()
	global_position = life.to_global(spots[0]) + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_trail.clear()
	_way.forget()
	_stuck = 0.0
	_apart = 0.0


# Every step

func _physics_process(delta: float) -> void:
	_speech = maxf(0.0, _speech - delta)
	var gap := global_position.distance_to(player.global_position)
	folk.thin_out(gap)
	if dead or down:
		_lie(delta)
		return
	if _ride(gap):
		return
	_hurt = maxf(0.0, _hurt - delta)
	if _hurt <= 0.0:
		health = minf(HEALTH, health + HEALS * delta)
	if waits and gap > ASLEEP:
		_pace = 0.0
		return
	_doubt = 3.0 if _stuck > 0.4 and _straight else maxf(0.0, _doubt - delta)
	_look -= delta
	if _look <= 0.0:
		_look = 0.2
		foe = _nearest_foe()
		# On stairs only the trail will do: through the air is no way.
		# Nor when it only looks clear, over something low that they have run into.
		_straight = _doubt <= 0.0 and absf(player.global_position.y - global_position.y) < 0.7 and _way._clear(global_position, player.global_position)
	_mark_trail(gap)
	_follow(delta, gap)


func _lie(delta: float) -> void:
	_pace = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		move_and_slide()
	folk.hold(delta, 0.0, false)
	if dead:
		_lies += delta
		if _lies > LIES_FOR:
			queue_free()
		return
	bleeds -= delta
	if bleeds <= 0.0:
		dead = true
		died.emit()


## In a vehicle with their guide. True while they are.
func _ride(gap: float) -> bool:
	var riding: bool = life.riding()
	if riding and not aboard and not waits and gap < 12.0:
		aboard = true
		folk.visible = false
	elif aboard and not riding:
		aboard = false
		folk.visible = true
		rejoin()
	if aboard:
		_pace = 0.0
		global_position = player.global_position
	return aboard


func _nearest_foe() -> Node3D:
	var best: Node3D = null
	var least := WARY
	for zombie: Variant in life.world._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and not zombie.asleep:
			var off: float = zombie.global_position.distance_to(global_position)
			if off < least:
				least = off
				best = zombie
	return best


func _mark_trail(gap: float) -> void:
	if waits:
		_trail.clear()
		return
	var at: Vector3 = player.global_position
	if (_trail.is_empty() or _trail[-1].distance_to(at) > TRAIL) and player.is_on_floor():
		_trail.append(at)
		if _trail.size() > TRAIL_MOST:
			_trail.pop_front()
	if _straight and gap < 14.0 and _look == 0.2:
		# What lies behind them already is of no use, but the rest is, once the guide is out of sight.
		var nearest := 0
		for i in _trail.size():
			if _trail[i].distance_squared_to(global_position) < _trail[nearest].distance_squared_to(global_position):
				nearest = i
		_trail = _trail.slice(nearest)
	while not _trail.is_empty() and _flat(_trail[0], global_position) < 0.55 and absf(_trail[0].y - global_position.y) < 1.2:
		_trail.pop_front()


func _follow(delta: float, gap: float) -> void:
	var goal := Vector3.INF
	var speed := WALK
	var hunted := is_instance_valid(foe) and foe.global_position.distance_to(global_position) < FLEES
	if hunted:
		says(People.HUNTED, 14.0)
	if not waits:
		if hunted and gap < 11.0 and _straight:
			# With their guide between them and it.
			var away: Vector3 = (player.global_position - foe.global_position).slide(Vector3.UP)
			goal = player.global_position + (away.normalized() if away.length() > 0.3 else Vector3.BACK) * 1.9
			speed = RUN if goal.distance_to(global_position) > 1.0 else WALK
		elif gap > (HEEL if _pace > 0.4 else LAG) + behind:
			goal = player.global_position if _straight or _trail.is_empty() else _trail[0]
			speed = RUN if gap > 6.5 + behind or hunted else clampf(player.velocity.slide(Vector3.UP).length() + 0.3, WALK, RUN)
	_low = waits and is_instance_valid(foe) or not waits and not hunted and player.get("net_crouching") == true
	if _low:
		speed = minf(speed, 1.9)
	var wish := Vector3.ZERO
	if goal.is_finite():
		if _stuck > 0.7:
			_way.seek(goal)
		var next := _way.next(goal, delta)
		var out := (next - global_position).slide(Vector3.UP)
		if out.length() > 0.12:
			wish = out.normalized()
	_move(delta, wish, speed)
	_stuck = _stuck + delta if wish != Vector3.ZERO and _pace < 0.5 else maxf(0.0, _stuck - delta * 2.0)
	var lost := gap > LOST or gap > 5.0 and _stuck > STUCK or absf(player.global_position.y - global_position.y) > 3.5 and gap < 12.0 and _trail.size() < 2
	_apart = _apart + delta if lost and not waits else 0.0
	if _apart > 1.5 and player.is_on_floor() and not player.dying:
		rejoin()


func _move(delta: float, wish: Vector3, speed: float) -> void:
	var planar := velocity.slide(Vector3.UP).move_toward(wish * speed, (18.0 if is_on_floor() else 4.0) * delta)
	velocity = planar + Vector3.UP * (minf(velocity.y, 0.0) if is_on_floor() else maxf(velocity.y - GRAVITY * delta, -30.0))
	var was := global_position
	move_and_slide()
	if wish != Vector3.ZERO and is_on_wall() and is_on_floor():
		_step_up(wish)
	_pace = (global_position - was).slide(Vector3.UP).length() / maxf(delta, 0.001)
	var facing := wish if wish != Vector3.ZERO and _pace > 0.3 else Vector3.ZERO
	if facing == Vector3.ZERO and _speech > 0.0 or facing == Vector3.ZERO and not waits:
		facing = (player.global_position - global_position).slide(Vector3.UP)
	if facing.length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-9.0 * delta))
	folk.hold(delta, _pace, _low, is_on_floor())


## Onto a kerb, a doorstep or a stair, which a capsule by itself stops at.
func _step_up(wish: Vector3) -> void:
	var ahead := wish * 0.28
	var from := global_transform
	if test_move(from, Vector3.UP * STEP):
		return
	from.origin += Vector3.UP * STEP
	if test_move(from, ahead):
		return
	from.origin += ahead
	var ground := KinematicCollision3D.new()
	if test_move(from, Vector3.DOWN * STEP, ground) and ground.get_normal().y > 0.7:
		from.origin += ground.get_travel()
		if from.origin.y > global_position.y + 0.02:
			global_position = from.origin


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
