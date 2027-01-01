extends Node3D
## What every four-legged animal has in common: walking over the ground, being hit, lying dead
## until it is dressed, and thinking less the further off it is. Deer, wolves, dogs and the
## infected predators all stand on this.
##
## Its place is in the space of the wildlife node, which lies over the zone, so `position` is a
## place in world metres and stays right when the floating origin moves.

const Rig := preload("res://scripts/wildlife/wildlife_rig.gd")
const WildRig := preload("res://scripts/wildlife/wild_rig.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Hunt := preload("res://scripts/wildlife/hunt.gd")

const NEAR := 45.0  # Closer than this, the floor is asked for by a ray.
const UNDER_LAND := 3.0  # Further down than this is a tunnel, not a dip in the ground.
const SEEN_FROM := 230.0
const FEEL_EVERY := 0.18
const CARCASS_TIME := 240.0
const FORGET_OWNER := 2.6  # Seconds without a word from the game that thinks for it.

## The wildlife manager.
var life: Node3D
var rig := _make_rig()
## The same, with what only a wild one can do. A dog has none.
var wild: WildRig:
	get:
		return rig as WildRig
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
var _laid := Vector3.INF  # Where a friend's game says that this body is, while it is on its way there.
var _laid_yaw := 0.0
var _laid_for := 0.0
var brought := false
## Which of its herd it is, for the games of everybody else. -1 is known in this game only.
var slot := -1
## The player whose game thinks for it, or 0 when this one does. Then it only follows what it is told.
var led_by := 0
## Its last call, as a number that goes up with each and which it was.
var calls := 0
## How often it has bitten or hooked, so that others see it too.
var snaps := 0
## How much of it something has eaten, 0 to 1.
var eaten := 0.0

## See Hunt.Where. Whoever fires says shot_there() right before the hit.
var where := Hunt.Where.NONE  # What the line last tried would go through. Aiming tries many.
var went_in := Hunt.Where.NONE  # Where the hit that take_hit() is about to take goes in.
var bleed := 0.0  # Health a second.
var torn := 0.0  # How shot up the hide is.
var shots := 0
var mine := false  # This player has hit it.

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
var _going := Vector3.ZERO
var _slid := Vector3.ZERO  # Gone since it last thought, on the way it already had.
var _goal := Vector3.ZERO
var _goal_yaw := 0.0
var _unheard := 0.0
var _heard_calls := -1
var _heard_snaps := -1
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
	return WildRig.new()


## What the rig is told to draw.
func _looks() -> String:
	return coat


func forward() -> Vector3:
	return Basis(Vector3.UP, rotation.y) * Vector3.FORWARD


## Called every frame by the manager. Further off, several frames are thought through at once, and
## in between it only goes on the way it was going.
func tick(delta: float) -> void:
	away = position.distance_to(life.here)
	_skipped += delta
	if _skipped < _patience_of_eyes():
		if not dead and speed > 0.2:
			position += _going * delta
			_slid += _going * delta
		return
	position -= _slid
	_slid = Vector3.ZERO
	delta = minf(_skipped, 0.25)
	_skipped = 0.0
	if dead:
		_lie(delta)
		if led_by != 0:
			_unheard += delta
			if _unheard > FORGET_OWNER:
				life.share.take_over(self)
		return
	var from := rotation.y
	if led_by != 0:
		_follow_lead(delta)
	else:
		_tick_blow(delta)
		if dead or bleed > 0.0 and life.hunt.drain(self, delta):
			return
		think(delta)
		move(delta)
	if wild and away < 4.5:
		_go_round(life.here, delta)
	rig.pace = speed
	if away < SEEN_FROM:
		if wild:
			wild.turning = angle_difference(from, rotation.y) / delta
			wild.show_for(away)
		rig.pose(delta)


## Nobody is walked through: it stops at whoever it goes for, or slides past them.
func _go_round(who: Vector3, delta: float) -> void:
	if absf(who.y - position.y) > 2.0 or float(rig.plan.get("tall", 1.0)) < 0.3:
		return
	var long: float = rig.plan["hind"]["hip"].z
	var nose := position + forward() * (long + float(rig.plan["half"]) * 1.6)
	var tail := position - forward() * long
	var on := Geometry3D.get_closest_point_to_segment(who, nose, tail)
	var out := (on - who) * Vector3(1, 0, 1)
	var least: float = float(rig.plan["half"]) * 1.1 + 0.32
	if out.length() >= least:
		return
	var way := out.normalized() if out.length() > 0.05 else -forward()
	position += way * minf(least - out.length(), 14.0 * delta)
	if led_by == 0 and way.dot(forward()) < -0.6:
		speed = minf(speed, 1.0)


## How long the eye lets it stand before it has to move its legs again.
func _patience_of_eyes() -> float:
	if away < 28.0:
		return 0.0
	var behind: bool = life.player_view().dot((position - life.here).normalized()) < -0.2
	if away < 70.0:
		return 0.05 if behind else 0.022
	return 0.10 if behind else (0.045 if away < 130.0 else 0.09)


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
	_going = forward() * speed * clampf(1.15 - absf(turn) * 0.45, 0.35, 1.0)
	position += _going * delta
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
		if at.y < Places.height_at(at.x, at.z) - UNDER_LAND:
			# One that is under the floor down there finds it again.
			hit = life.ray(at + Vector3.UP * 2.2, at + Vector3.UP * 0.8)
			if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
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
	var zone := _zone_met(from, dir, radius)
	where = Hunt.place_hit(self, from, dir, zone) if zone >= 0 else Hunt.Where.NONE
	return zone


## The next hit is a bullet along that line. Fire, blades, blasts and teeth never say this.
func shot_there() -> void:
	went_in = where


func _zone_met(from: Vector3, dir: Vector3, radius: float) -> int:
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


## It says something, heard here and in the games of others.
func cry(what: String, high := 0.7) -> void:
	calls = (calls / 64 + 1) * 64 + Audio.NAMES.find(what)
	Audio.play(what, global_position + Vector3.UP * high * float(rig.plan.get("tall", 1.0)), pitch())


## How high it speaks: 1 is a middling one of its kind.
func pitch() -> float:
	return 1.0


func snap_at() -> void:
	snaps += 1
	rig.lunge = 0.35


## In the weapons' own damage, about 1 for a rifle round. True if it died of this.
func take_hit(amount: float, zone: int = 0) -> bool:
	var died := _take_hit(amount, zone)
	went_in = Hunt.Where.NONE  # Whatever comes next says so itself.
	return died


func _take_hit(amount: float, zone: int) -> bool:
	if dead or not is_finite(amount) or amount <= 0.0:
		return false
	health -= amount
	life.hunt.wound(self, amount, went_in, zone == Zombie.Zone.BLAST)
	WorldSfx.play_impact("flesh", aim_center())
	if led_by != 0:
		life.share.pass_hit(self, amount, Hunt.BLASTED if zone == Zombie.Zone.BLAST else int(went_in))
	if health <= 0.0:
		die()
		return true
	if led_by == 0:
		hurt_by(hit_from)
	return false


func is_bleeding() -> bool:
	return bleed > 0.0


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
	if wild:
		wild.graze = 0.0
		wild.bed = 0.0
		wild.droop = 0.0
		wild.jaw = 0.10
	life.note_death(self)
	if mine:
		life.hunt.fell(self)


# When another player's game thinks for it

## A row of wild_net.gd, from the game that does.
func told(row: Array) -> void:
	_unheard = 0.0
	_goal = Vector3(row[1], row[2], row[3])
	_goal_yaw = row[4]
	speed = row[5]
	wanted_speed = speed
	health = minf(health, row[7])
	if _heard_calls >= 0 and int(row[8]) != _heard_calls and int(row[8]) % 64 < Audio.NAMES.size():
		Audio.play(Audio.NAMES[int(row[8]) % 64], global_position + Vector3.UP * 0.7 * float(rig.plan.get("tall", 1.0)), pitch())
	_heard_calls = int(row[8])
	if _heard_snaps >= 0 and int(row[9]) != _heard_snaps:
		rig.lunge = 0.35
	_heard_snaps = int(row[9])
	hold_like(int(row[6]))
	Hunt.read_wounds(self, int(row[6]))


## How it holds itself, in one number: see hold_like().
func holding() -> int:
	var bits := (4 if rig.crouch > 0.3 else 0) | (8 if rig.tail > 0.5 else 0) | (16 if rig.ears < -0.4 else 0) | (32 if rig.ears > 0.6 else 0) | (256 if rig.neck > 0.15 else 0) | (512 if rig.neck < -0.4 else 0) | Hunt.wounds_of(self)
	if wild:
		bits |= (1 if wild.graze > 0.5 else 0) | (2 if wild.bed > 0.5 else 0) | (64 if wild.droop > 0.3 else 0) | (128 if wild.jaw > 0.15 else 0)
	return bits


func hold_like(bits: int) -> void:
	rig.crouch = 1.0 if bits & 4 else 0.0
	rig.tail = 1.0 if bits & 8 else 0.0
	rig.ears = -0.9 if bits & 16 else (1.0 if bits & 32 else 0.1)
	rig.neck = 0.22 if bits & 256 else (-0.5 if bits & 512 else -0.05)
	rig.look = 0.0
	if wild:
		wild.graze = 1.0 if bits & 1 else 0.0
		wild.bed = 1.0 if bits & 2 else 0.0
		wild.droop = 1.0 if bits & 64 else 0.0
		wild.jaw = 0.35 if bits & 128 else 0.0


func _follow_lead(delta: float) -> void:
	_unheard += delta
	if _unheard > FORGET_OWNER:
		life.share.take_over(self)
		return
	_goal += Basis(Vector3.UP, _goal_yaw) * Vector3.FORWARD * speed * delta
	var from := position
	position = _goal if position.distance_to(_goal) > 12.0 else position.lerp(_goal, 1.0 - exp(-7.0 * delta))
	_going = (position - from) / delta * Vector3(1, 0, 1)
	rotation.y = lerp_angle(rotation.y, _goal_yaw, 1.0 - exp(-9.0 * delta))
	heading = forward()
	_settle(false, delta)


func _lie(delta: float) -> void:
	_gone_for += delta
	if not _is_moved(delta):
		_settle(false, delta)
	if away < SEEN_FROM and _gone_for < 4.0:
		rig.pose(delta)
	elif away > 60.0 and _gone_for > CARCASS_TIME or eaten >= 1.0 and away > 45.0 or dressed and _gone_for > 1.5:
		queue_free()


## A dog of a friend carries this body, or has put it down somewhere else.
func laid(at: Vector3, yaw: float) -> void:
	if _gone_for < 2.0 or is_instance_valid(held_by) or not _laid.is_finite() and position.distance_to(at) < 0.3:
		return
	_laid = at
	_laid_yaw = yaw
	_laid_for = 0.0


## Whether something other than the ground says where this body is.
func _is_moved(delta: float) -> bool:
	if is_instance_valid(held_by):
		_laid = Vector3.INF
		return true
	if not _laid.is_finite():
		return false
	_laid_for += delta
	position = position.lerp(_laid, 1.0 - exp(-7.0 * delta)) if position.distance_to(_laid) < 12.0 else _laid
	rotation.y = lerp_angle(rotation.y, _laid_yaw, 1.0 - exp(-9.0 * delta))
	if _laid_for > 1.2:
		position = _laid
		_laid = Vector3.INF
		_settle(true)
	return true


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
