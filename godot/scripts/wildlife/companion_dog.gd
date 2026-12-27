extends "res://scripts/wildlife/wild_animal.gd"
## A dog. As a stray it wanders by a camp, a barn or a roadside until somebody feeds it or wins
## it over. From then on it goes where its person goes, by the way they went; it barks at what
## hides nearby, flies at whatever comes too close, and lies down hurt rather than ever being lost.

signal warned(at: Vector3, gap: float, what: String)
signal changed

enum Order { STRAY, FOLLOW, STAY }

const NAMES := {
	"shepherd": ["Ranger", "Bramble", "Scout"], "lab": ["Biscuit", "Maple", "Barley"], "husky": ["Frost", "Juniper", "Echo"],
}
const HEALTH := 100.0
const HEEL := 2.3  # It stops this close to its person...
const LAG := 3.6  # ...and gets up once they are this far off.
const FASTEST := 10.5
const TRAIL_STEP := 0.7
const TRAIL_MOST := 120
const LOST := 48.0
const RADAR := 26.0
const NIGHT_RADAR := 36.0
const WANDER := 3.2
const FIRE_PULL := 18.0
const SENSE_EVERY := 0.3
const BARKS_EACH := 4  # For one thing. After that it only stares and growls.
const GUARD := 8.5  # Whatever is awake and this close to its person is fought off.
const LEASH := 15.0
const BITE_REACH := 1.35
const BITE_EVERY := 1.15
const BITE := 0.55  # As the guns count it. A walker has 3.
const PETTING := 1.8
const TRUST_PET := 0.34
const REVIVED := 50.0
const COMES_ROUND := 100.0  # Seconds after which it gets up by itself.
const WAITS_FOR := 60.0  # Left behind this long, one told to stay comes after its person.

var order := Order.STRAY
var dog_name := ""
var site := -1
var downed := false
var trust := 0.0
var foe: Node3D
var barks := 0
var bites := 0
var pets := 0
var home := Vector3.ZERO

var _trail: Array[Vector3] = []
var _on_trail := false
var _resting := true
var _idle := 0.0
var _sense_wait := randf() * SENSE_EVERY
var _bark_wait := 0.0
var _barked_at: Dictionary[int, int] = {}
var _bite_wait := 0.0
var _petted := 0.0
var _down_for := 0.0
var _hurt_wait := 0.0
var _voice_wait := 6.0
var _stuck := 0.0
var _stuck_at := Vector3.ZERO
var _left_behind := 0.0


func setup(manager: Node3D, kind: String, at: Vector3, yaw: float) -> void:
	super(manager, kind, at, yaw)
	full_health = HEALTH
	health = HEALTH
	agile = 6.5
	_acceleration = 14.0
	dog_name = NAMES[kind][0]


func _ready() -> void:
	super()
	add_to_group(&"dogs")
	home = position
	if order == Order.STRAY:
		rig.sit = 1.0
	else:
		rig.wear_collar(Color("E8452C"))
	rig.snap()


func is_companion() -> bool:
	return order != Order.STRAY


## Fed or petted often enough: it is yours now.
func befriend() -> void:
	order = Order.FOLLOW
	trust = 1.0
	rig.wear_collar(Color("E8452C"))
	_trail.clear()
	_petted = PETTING
	changed.emit()


func pet() -> void:
	pets += 1
	_petted = PETTING
	Audio.play("pant", global_position + Vector3.UP * 0.6)
	if order == Order.STRAY:
		trust = minf(1.0, trust + TRUST_PET)


func toggle_order() -> void:
	order = Order.STAY if order == Order.FOLLOW else Order.FOLLOW
	_trail.clear()
	_left_behind = 0.0
	foe = null
	wanted_speed = 0.0
	changed.emit()


func think(delta: float) -> void:
	_petted = maxf(0.0, _petted - delta)
	_bark_wait -= delta
	_bite_wait -= delta
	_voice_wait -= delta
	_hurt_wait -= delta
	if downed:
		_lie_hurt(delta)
		return
	rig.flat = 0.0
	if order == Order.STRAY:
		_wait_for_someone()
		return
	if _hurt_wait <= 0.0 and health < HEALTH:
		health = minf(HEALTH, health + 2.5 * delta)
	_lay_trail()
	_sense_wait -= delta
	if _sense_wait <= 0.0:
		_sense_wait = SENSE_EVERY
		_sense()
	var mine: Vector3 = life.here
	if is_instance_valid(foe) and _fights(foe):
		_fight(delta)
	elif order == Order.FOLLOW:
		_follow(mine, delta)
	else:
		_stay(mine, delta)
	_hold_itself(mine, delta)


# With its person

func _wait_for_someone() -> void:
	var gap := position.distance_to(life.here)
	var seen := gap < 11.0
	rig.sit = 0.0 if seen and gap < 4.5 or _petted > 0.0 else (0.0 if wanted_speed > 0.2 else 1.0)
	rig.wag = 1.0 if _petted > 0.0 else (0.45 + trust * 0.4 if seen else 0.0)
	rig.ears = 0.6 if seen else 0.0
	rig.neck = 0.15 if seen else 0.0
	rig.tail = 0.45 if seen else 0.0
	if seen:
		wanted_speed = 0.0
		head_for(life.here)
		watch(life.here)
	else:
		_wander()
	if seen and _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(7.0, 13.0)
		Audio.play("whine", global_position + Vector3.UP * 0.6)


## Near its camp, a fire, or somebody carrying meat.
func _wander() -> void:
	var pull := home
	var fire: Vector3 = life.fire_near(position, FIRE_PULL)
	if fire.is_finite():
		pull = fire
	elif life.raw_meat + life.cooked_meat > 0 and position.distance_to(life.here) < 14.0:
		pull = life.here
	if flat_gap(pull) > 1.4 and flat_gap(home) < WANDER + 4.0:
		head_for(pull)
		wanted_speed = 1.15
		rig.sit = 0.0
		return
	if flat_gap(home) > WANDER:
		head_for(home)
		wanted_speed = 1.05
		rig.sit = 0.0
		return
	wanted_speed = 0.0
	if _voice_wait <= 0.0:
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-0.8, 0.8))


## Where its person walked, so that it finds the same doors and stairs.
func _lay_trail() -> void:
	if order != Order.FOLLOW or life.riding():
		_trail.clear()
		return
	var last: Vector3 = _trail[-1] if not _trail.is_empty() else Vector3.INF
	if not last.is_finite() or last.distance_to(life.here) > TRAIL_STEP:
		_trail.append(life.here)
		if _trail.size() > TRAIL_MOST:
			_trail.pop_front()


func _follow(mine: Vector3, delta: float) -> void:
	var gap := position.distance_to(mine)
	_on_trail = false
	if life.riding():
		wanted_speed = 0.0
		return
	if gap > LOST:
		rejoin()
		return
	if _resting and gap < LAG:
		wanted_speed = 0.0
		_trail.clear()
		return
	_resting = gap < HEEL
	if _resting:
		wanted_speed = 0.0
		return
	while _trail.size() > 1 and (flat_gap(_trail[0]) < 0.8 or position.distance_to(_trail[1]) < position.distance_to(_trail[0])):
		_trail.pop_front()
	# Straight there if nothing is in the way, or else by the way its person went.
	if gap < 14.0 and absf(mine.y - position.y) < 0.9 and life.clear_between(position, mine):
		head_for(mine)
	elif not _trail.is_empty():
		head_for(_trail[0])
		_on_trail = true
	else:
		head_for(mine)
	wanted_speed = clampf((gap - HEEL * 0.6) * 1.9, 1.2, FASTEST)
	_mind_stuck(delta)


func _mind_stuck(delta: float) -> void:
	_stuck += delta
	if position.distance_to(_stuck_at) > 0.7:
		_stuck = 0.0
		_stuck_at = position
	elif _stuck > 3.0:
		rejoin()


## Come up from behind, when it has lost the way or its person travelled too fast to follow.
func rejoin() -> void:
	var spot := Vector3.INF
	for back: Vector3 in life.places_behind():
		spot = back
		if life.clear_between(back, life.here):
			break
	if not spot.is_finite():
		return
	position = spot
	away = position.distance_to(life.here)
	head_for(life.here)
	rotation.y = atan2(-heading.x, -heading.z)
	speed = 3.0
	foe = null
	_trail.clear()
	_stuck = 0.0
	_stuck_at = position
	_left_behind = 0.0
	_settle(true)
	rig.snap()


func _stay(mine: Vector3, delta: float) -> void:
	wanted_speed = 0.0
	# It is never lost: left alone for long enough, it comes along again.
	_left_behind = _left_behind + delta if position.distance_to(mine) > 200.0 and not life.riding() else 0.0
	if _left_behind > WAITS_FOR:
		toggle_order()
		rejoin()
		life.say("%s caught up with you" % dog_name)


func _feel_ahead() -> float:
	return 0.0 if _on_trail else super()


## How it stands, sits and looks, by what it is doing.
func _hold_itself(mine: Vector3, delta: float) -> void:
	var still := speed < 0.15 and wanted_speed < 0.1
	_idle = _idle + delta if still and not is_instance_valid(foe) else 0.0
	rig.crouch = 0.0
	rig.sit = 1.0 if _idle > (1.2 if order == Order.STAY else 4.5) and _petted <= 0.0 else 0.0
	if _petted > 0.0:
		rig.wag = 1.0
		rig.tail = 0.6
		rig.ears = -0.35
		rig.neck = 0.30 + 0.08 * sin(_petted * 9.0)
		head_for(mine)
		watch(mine)
		return
	if is_instance_valid(foe):
		# Stiff, and pointing straight at it.
		var at: Vector3 = life.to_local(foe.global_position)
		if still:
			head_for(at)
		watch(at)
		rig.wag = 0.0
		rig.tail = 0.75
		rig.ears = 1.0
		rig.neck = 0.12
		rig.crouch = 0.35
		return
	rig.tail = 0.3
	rig.ears = 0.3
	rig.neck = 0.05 if still else -0.18
	rig.wag = 0.35 if still and position.distance_to(mine) < 4.0 else 0.1
	if still:
		watch(mine)
	else:
		rig.look = 0.0


# On guard

func _sense() -> void:
	var best: Node3D = null
	var best_gap := NIGHT_RADAR if WorldStimuli.darkness >= 0.45 else RADAR
	for body: Node3D in life.dog_foes():
		var gap := position.distance_to(life.to_local(body.global_position))
		if body == foe:
			gap -= 2.0
		if gap < best_gap:
			best = body
			best_gap = gap
	foe = best
	if best == null:
		_barked_at.clear()
		return
	var id := best.get_instance_id()
	var said: int = _barked_at.get(id, 0)
	if _bark_wait > 0.0 or said >= BARKS_EACH and best_gap > 7.0:
		return
	_barked_at[id] = said + 1
	_bark_wait = life.dice.randf_range(0.75, 1.1) if said % 2 == 0 else 2.6
	bark_at(best)


func bark_at(body: Node3D) -> void:
	barks += 1
	rig.lunge = maxf(rig.lunge, 0.16)
	Audio.play("bark", global_position + Vector3.UP * 0.6)
	var at: Vector3 = life.to_local(body.global_position)
	head_for(at)
	var what := "INFECTED"
	if body.is_in_group(&"infected_predators"):
		what = "HOUND" if body.get("coat") == "hound" else "WOLF"
	elif body.is_in_group(&"wildlife"):
		what = "WOLF"
	warned.emit(at, position.distance_to(at), what)


## It goes for whatever is awake and near its person. One that plays dead it only points out.
func _fights(body: Node3D) -> bool:
	if body.get("asleep") == true or health < 25.0:
		return false
	var at: Vector3 = life.to_local(body.global_position)
	if absf(at.y - position.y) > 1.6:
		return false
	if order == Order.STAY:
		return position.distance_to(at) < 3.0
	return at.distance_to(life.here) < (LEASH if bites > 0 and _bite_wait > -2.0 else GUARD)


func _fight(_delta: float) -> void:
	var at: Vector3 = life.to_local(foe.global_position)
	var gap := position.distance_to(at)
	_on_trail = false
	_resting = false
	# In, a bite, and out of reach again.
	if _bite_wait > 0.35:
		heading = ((position - at) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 0.7)
		wanted_speed = 4.5 if gap < 2.4 else 0.0
		return
	head_for(at)
	wanted_speed = FASTEST if gap > BITE_REACH else 0.6
	if gap < BITE_REACH + 0.25 and _bite_wait <= 0.0:
		_bite_wait = BITE_EVERY
		bites += 1
		rig.lunge = 0.35
		Audio.play("snarl", global_position + Vector3.UP * 0.6)
		life.dog_bites(self, foe, BITE)


# Hurt

## In the player's kind of damage, out of 100.
func mauled(amount: float, from: Vector3) -> void:
	if downed or order == Order.STRAY or not is_finite(amount) or amount <= 0.0:
		return
	hit_from = from
	health = maxf(0.0, health - amount)
	_hurt_wait = 8.0
	Audio.play("whine", global_position + Vector3.UP * 0.5)
	if health <= 0.0:
		_go_down()


func take_hit(amount: float, _zone: int = 0) -> bool:
	mauled(amount * 22.0, hit_from)
	return false


## A dog is only ever down, never dead.
func die() -> void:
	_go_down()


func _go_down() -> void:
	if downed:
		return
	downed = true
	health = 0.0
	foe = null
	speed = 0.0
	wanted_speed = 0.0
	_down_for = 0.0
	_blow_left = -1.0
	_voice_wait = 0.0
	changed.emit()


func _lie_hurt(delta: float) -> void:
	_down_for += delta
	wanted_speed = 0.0
	speed = 0.0
	rig.flat = 1.0
	rig.sit = 0.0
	rig.crouch = 0.0
	rig.neck = -0.15 + 0.1 * sin(_down_for * 1.4)
	rig.head = 0.0
	rig.look = 0.0
	rig.ears = -0.6
	rig.tail = 0.0
	rig.wag = 0.12
	if _voice_wait <= 0.0:
		_voice_wait = 5.0
		Audio.play("whine", global_position + Vector3.UP * 0.3)
		life.show_downed(self)
	if _down_for > COMES_ROUND:
		revive()


func revive() -> void:
	if not downed:
		return
	downed = false
	health = REVIVED
	_petted = PETTING
	_hurt_wait = 4.0
	_stuck = 0.0
	_resting = true
	rig.flat = 0.0
	changed.emit()


# Keeping

func pack_state() -> Dictionary:
	return {
		"coat": coat, "name": dog_name, "order": "stay" if order == Order.STAY else "follow", "health": snappedf(health, 0.1),
		"downed": downed, "site": site, "at": [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)],
	}
