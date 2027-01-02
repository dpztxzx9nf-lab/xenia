extends RefCounted
## What one infected knows. It has to see, hear or smell somebody before it goes for them, it
## follows them only for as long as it can, and then it looks where it lost them. A place where it
## once found somebody stays with it, and now and then it goes back there.
##
## Whoever runs the zombies calls `think` for each of them, five times a second. The waves of a
## holdout and of the arenas have none of this: they come for the players whatever they see.
## Places are in the scene, and `shift` moves them along with the floating origin.

const Variants := preload("res://scripts/zombie_variants.gd")
const Meals := preload("res://scripts/zombie_meals.gd")

enum Mood { IDLE, HUNT, SEARCH }

# Sight. Angles are from straight ahead, in radians.
const AHEAD := 1.05
const ASIDE := 1.75  # Out of the corner of an eye, half as far.
const ASIDE_SHARE := 0.5
const HUNTING := 2.0  # One that is after somebody hardly lets them out of its sight.
const EYES := 1.55
const EYES_LOW := 0.45
const EYES_FED := 0.85  # On its knees, with its face up.
const SURE_WITHIN := 6.0  # Metres at which it needs no second look.
const DAWNS := Vector2(0.9, 5.0)  # How fast it makes somebody out each second, at its limit and close by.
const FADES := 0.35
const GLIMPSE := 0.4  # From here on it goes to see what that was.
# Somebody this near is felt, whichever way it faces. The second is for one who creeps.
const FELT := Vector2(2.4, 1.2)
const CROUCHED := 0.72
const PRONE := 0.46
const DARK := 0.62
const LIT := 1.15
# One covered in their own kind's blood, see survival/quick_items.gd. They take no notice, unless it
# runs as they never do, or walks into them.
const MASK_RUNS := 4.6  # Metres a second.
const MASK_NEAR := 7.0
const MASK_TOUCH := 0.75
const MASK_BRUSH := 0.02
# Smell.
const BLEEDING := 50.0  # Below this much health somebody leaves blood.
const SCENT := 18.0
const SCENT_OFF := 3.0  # How far from the spot it may be wrong.
# Losing somebody.
const FOLLOWS := 1.2  # Seconds that it still knows where they went.
const BEATS := 30.0  # Seconds that it goes on at a door or a board they went behind.
const OWN_NOISE := 4.0  # What breaks this near to it, and this soon after its blow, was itself.
const OWN_FOR := 6.0
const AHEAD_OF := 5.0  # Metres past where it lost them, the way they were going.
const LOOKS := 3  # Places it tries. Some try up to two more.
const LOOKS_NOISE := 2
const NEARBY := Vector2(4.5, 9.0)
const TRIES := 6
# Memory.
const SAME_PLACE := 15.0
const MOST_PLACES := 4
const WORTH_MOST := 3.0
const WORTH_LEAST := 0.3
const BACK_WITHIN := 70.0
const BACK := 0.05  # The chance, each time that it wanders on.
const THERE := 4.0
const MINDS := 14
# Going along with others.
const ALONG := 9.0
const ALONG_SOON := 0.7  # The chance in a second, for one that always follows.
const ALONG_OFF := 3.0
const SUSPECTS := 0.12  # From this much doubt on, it stares at whoever that is.

# With its face in something it eats.
const FED_EYES := 0.55
const FED_EARS := 0.65
const FED_NEAR := 0.22
# In company. One that has nothing on its mind drifts the way that those around it go.
const COMPANY := Vector2(3.5, 18.0)

## What tells it of people, and not of a machine or a lamp that is always there.
const TELLING: Array[WorldStimuli.Kind] = [
	WorldStimuli.Kind.FOOTSTEP, WorldStimuli.Kind.SWING, WorldStimuli.Kind.ENGINE, WorldStimuli.Kind.GUNSHOT,
	WorldStimuli.Kind.HORN, WorldStimuli.Kind.CRASH, WorldStimuli.Kind.TOOLS, WorldStimuli.Kind.RADIO,
	WorldStimuli.Kind.BREAKER, WorldStimuli.Kind.DECOY, WorldStimuli.Kind.HOWL,
]
const AMBIENT: Array[WorldStimuli.Kind] = [WorldStimuli.Kind.HUM, WorldStimuli.Kind.GLOW]

var me: CharacterBody3D
var mood := Mood.IDLE
var quarry: Node3D
var last_seen := Vector3.INF
var heading := Vector3.ZERO  # How they moved when it saw them last.
var places: Array[Dictionary] = []  # {"at", "worth"}
var march_to := Vector3.INF  # Its place in a horde on the move, see hordes.gd.
var _doubts: Dictionary[int, float] = {}  # Instance id of a body -> 0 to 1, how sure it is of them.
var _unseen := 0.0
var _beaten := 0.0
var _struck_at := -INF
var second_hand := false  # It only goes along with another one, and nobody goes along with it.
var _went_with := 0
var meal: Meals.Meal  # What it smells, and goes to or eats.
var _seat := -1
var _no_way := 0.0  # Seconds that it has got no nearer.
var _least := INF
var _met := false  # Whether it really saw the one it looks for.
var _leads: Array[Vector3] = []
var _planned := false
var _back_to := Vector3.INF
var _back_left := 0.0
var _turn_from := Vector3.ZERO
var _turn := 0.0


func _init(body: CharacterBody3D) -> void:
	me = body


func hunting() -> bool:
	return mood == Mood.HUNT


func searching() -> bool:
	return mood == Mood.SEARCH


func shift(by: Vector3) -> void:
	march_to += by
	last_seen += by
	_back_to += by
	for i in _leads.size():
		_leads[i] += by
	for place in places:
		place["at"] += by


## Look about. Returns who it is after, or else `nearest`, whom it does not know of.
func think(open: Array[Node3D], nearest: Node3D, step: float) -> Node3D:
	if me.dead or me.asleep:
		leave_meal()
		return nearest
	if mood == Mood.HUNT and (not is_instance_valid(quarry) or quarry not in open):
		_give_up(false)  # They are down, or somewhere that it leaves alone.
	var seen: Node3D = null
	var seen_gap := INF
	for body in open:
		if not _makes_out(body, step):
			continue
		var gap := me.global_position.distance_squared_to(body.global_position)
		if body == quarry:
			gap *= 0.5  # It stays with the same one unless another is clearly closer.
		if gap < seen_gap:
			seen = body
			seen_gap = gap
	if seen:
		_see(seen, step)
	elif mood == Mood.HUNT:
		_unseen += step
		if _unseen > FOLLOWS * me.nature.holds:
			_look_for(last_seen, true)
	else:
		_smell(open)
		if mood == Mood.IDLE:
			_go_along(step)
		if mood == Mood.IDLE:
			_eat(step)
	if mood != Mood.IDLE:
		leave_meal()
	if mood == Mood.SEARCH and me._lure_left <= 0.0:
		_next_lead()
	return quarry if mood == Mood.HUNT else nearest


## Somebody gave themselves away: they shot it, woke it, or another one screamed about them.
func told(by: Node3D) -> void:
	_doubts[by.get_instance_id()] = 1.0
	_see(by, 0.0)


## It heard this. A noise that people make is worth a look round once it is there.
func heard(what: WorldStimuli.Stimulus) -> void:
	if what.kind not in TELLING:
		return
	# A shot still turns one that is hunting somebody it cannot see, or who is far off.
	if mood == Mood.HUNT and what.kind != WorldStimuli.Kind.GUNSHOT:
		return
	if mood == Mood.HUNT and is_instance_valid(quarry) and me.global_position.distance_to(quarry.global_position) <= 7.0:
		return
	if mood == Mood.IDLE:
		_met = false
	mood = Mood.SEARCH
	second_hand = false
	last_seen = what.goal
	heading = Vector3.ZERO
	_planned = false
	_leads.clear()
	_back_to = Vector3.INF


## Whether this may turn it from what it is doing. While it looks for somebody, a lamp that burns
## there all night does not.
func minds(what: WorldStimuli.Stimulus) -> bool:
	if what.kind == WorldStimuli.Kind.FOOTSTEP:
		var by := instance_from_id(what.source) as Node3D
		if by and passes(by):
			return false
	if mood == Mood.SEARCH and WorldStimuli.now() - _struck_at < OWN_FOR and what.kind == WorldStimuli.Kind.CRASH and what.position.distance_to(me.global_position) < OWN_NOISE:
		return false
	return mood != Mood.SEARCH or what.kind not in AMBIENT


## Whether it walks along with its horde: nothing else is on its mind.
func marches() -> bool:
	return mood == Mood.IDLE and march_to.is_finite()


## Whether there is something to eat that it is on its way to, or kneels at.
func hungers() -> bool:
	return mood == Mood.IDLE and meal != null


func meal_place() -> Vector3:
	return Meals.seat_at(meal, _seat)


func meal_before() -> Vector3:
	return Meals.faces(meal, _seat)


## Close enough to go down on its knees.
func at_table() -> bool:
	return hungers() and (meal_place() - me.global_position).slide(me.up_direction).length() < FED_NEAR


func leave_meal() -> void:
	if meal:
		Meals.leave(me, meal)
	meal = null
	_seat = -1


# Fresh meat smells further than anything else, and one that has its mouth full wants no more.
func _eat(step: float) -> void:
	if meal and (meal.gone() or march_to.is_finite()):
		leave_meal()
	if me.kind > 1 or march_to.is_finite() or me._lure_left > 0.0:
		return
	if meal == null:
		meal = Meals.smelt(me)
		if meal == null:
			return
		_seat = Meals.sit(me, meal)
		_no_way = 0.0
		_least = INF
		if _seat < 0:
			meal = null
			return
	if me.feeding:
		meal.left -= step
		return
	var gap := me.global_position.distance_to(meal_place())
	_no_way += step
	if gap < _least - 0.1:
		_no_way = 0.0
		_least = gap
	if _no_way > 6.0:
		meal.left = 0.0 if meal.seats.count(0) >= meal.seats.size() - 1 else meal.left  # Nobody gets there.
		leave_meal()


## The way that others near it drift, or toward them when it has fallen behind.
func company() -> Vector3:
	var middle := Vector3.ZERO
	var way := Vector3.ZERO
	var many := 0
	for other: Node3D in me.get_tree().get_nodes_in_group(&"zombies"):
		if other == me or not "wits" in other or other.wits == null or other.asleep or other.wits.mood != Mood.IDLE:
			continue
		var out := other.global_position - me.global_position
		if out.length_squared() > COMPANY.y * COMPANY.y:
			continue
		many += 1
		middle += out
		way += other.velocity
	if many == 0:
		return Vector3.ZERO
	middle = (middle / many).slide(me.up_direction)
	way = (way / many).slide(me.up_direction).limit_length(1.0)
	return way + middle.normalized() * smoothstep(COMPANY.x, COMPANY.y, middle.length()) * 1.5


## Which way to wander, or zero for wherever it likes: back to a place where it found somebody.
func stroll() -> Vector3:
	if mood != Mood.IDLE:
		return Vector3.ZERO
	if not _back_to.is_finite():
		var known := places.filter(func(place: Dictionary) -> bool: return me.global_position.distance_to(place["at"]) < BACK_WITHIN)
		if known.is_empty():
			return Vector3.ZERO
		var place: Dictionary = known.pick_random()
		if randf() > BACK * float(place["worth"]):
			return Vector3.ZERO
		_back_to = place["at"]
		_back_left = 12.0 + me.global_position.distance_to(_back_to) * 1.6
	var out := (_back_to - me.global_position).slide(me.up_direction)
	if out.length() < THERE:
		# Nobody here means that it is worth less the next time.
		_doubt_place(_back_to)
		_met = false
		_look_for(_back_to, false)
		return Vector3.ZERO
	return out.normalized()


func strolled(seconds: float) -> void:
	if not _back_to.is_finite():
		return
	_back_left -= seconds
	if _back_left <= 0.0:
		_doubt_place(_back_to)  # It cannot get there.
		_back_to = Vector3.INF


## Which way to look while it stands where it lost them, a little further round each moment.
func peer_round(delta: float) -> Vector3:
	if _turn_from == Vector3.ZERO:
		_turn_from = -me.global_basis.z
		_turn = 0.0
	_turn += delta
	return _turn_from.rotated(me.up_direction, 1.7 * sin(_turn * 2.4))


## It has struck what stands between it and where they went, and does not give up on that yet.
func beats_at_it(seconds: float) -> void:
	_struck_at = WorldStimuli.now()
	if mood != Mood.SEARCH or not _met or _beaten > BEATS * me.nature.holds:
		return
	_beaten += seconds
	me._lure_left = maxf(me._lure_left, seconds + 1.5)


func walks_on() -> void:
	_turn_from = Vector3.ZERO


## What it knows goes with its pack while nobody is near, and one that turns up there later has it.
static func put_away(zombie: Node3D, pack: Dictionary, zone: Node3D) -> void:
	if zombie.wits == null or zombie.dead or zombie.wits.places.is_empty():
		return
	var minds_kept: Array = pack.get_or_add("minds", [])
	minds_kept.append(zombie.wits.places.map(func(place: Dictionary) -> Dictionary: return {"at": zone.to_local(place["at"]), "worth": place["worth"]}))
	if minds_kept.size() > MINDS:
		minds_kept.pop_front()


static func recall(zombie: Node3D, pack: Dictionary, zone: Node3D) -> void:
	var kept: Array = pack.get("minds", [])
	if zombie.wits == null or kept.is_empty():
		return
	for place: Dictionary in kept.pop_back():
		zombie.wits.places.append({"at": zone.to_global(place["at"]), "worth": place["worth"]})


# Senses

# Whether it is sure of this one by now.
func _makes_out(body: Node3D, step: float) -> bool:
	var id := body.get_instance_id()
	var sure: float = _doubts.get(id, 0.0)
	var share := _clear(body)
	if share > 0.0 and not _in_view(body):
		share = 0.0
	if share <= 0.0:
		if sure >= GLIMPSE and sure < 1.0 and mood == Mood.IDLE:
			_met = false
			_look_for(body.global_position, false)
		sure = maxf(0.0, sure - FADES * step)
		if sure <= 0.0:
			_doubts.erase(id)
		else:
			_doubts[id] = minf(sure, 0.9)
		return false
	if mood == Mood.HUNT and body == quarry or share >= 1.0:
		_doubts[id] = 1.0
		return true
	sure = minf(1.0, sure + lerpf(DAWNS.x, DAWNS.y, share) * step * (2.0 if mood == Mood.SEARCH else 1.0))
	_doubts[id] = sure
	return sure >= 1.0


# How plainly somebody shows from here, walls aside: 0 for not at all, 1 for beyond doubt.
func _clear(body: Node3D) -> float:
	var out := body.global_position - me.global_position
	var gap := out.length()
	if masked(body) and not (mood == Mood.HUNT and body == quarry):
		if gap < MASK_TOUCH:
			return MASK_BRUSH
		return 0.0 if passes(body) or gap > MASK_NEAR else 1.0 - gap / MASK_NEAR
	if gap < (FELT.y if _creeps(body) else FELT.x):
		return 1.0
	var after := mood == Mood.HUNT and body == quarry
	var reach: float = me.sight_range()
	if after:
		reach = maxf(reach, me.lose_range * WorldStimuli.sight * me._snow_sight * (maxf(me.nature.eyes, 1.0) if me.is_called() else me.nature.eyes))  # The howl tells it where.
	elif me._beam_left > 0.0:
		reach = minf(reach * me.BEAM_SIGHT, me.lose_range)
	reach *= _shows(body) * (FED_EYES if me.feeding else 1.0)
	if gap >= reach:
		return 0.0
	var angle := (-me.global_basis.z).angle_to(out.slide(me.up_direction))
	# Darkness and fog close the cone as well as the reach.
	var gloom := maxf(WorldStimuli.darkness, 1.0 - WorldStimuli.sight)
	var ahead := AHEAD * lerpf(1.0, 0.80, gloom)
	var aside := ASIDE * lerpf(1.0, 0.72, gloom)
	var hunting := HUNTING * lerpf(1.0, 0.88, gloom)
	if angle > (hunting if after else aside):
		return 0.0
	if not after and angle > ahead:
		reach *= ASIDE_SHARE
		if gap >= reach:
			return 0.0
	return 1.0 if gap < minf(SURE_WITHIN, reach * 0.4) else 1.0 - gap / reach


func _in_view(body: Node3D) -> bool:
	var up := me.up_direction
	var from := me.global_position + up * (EYES_LOW if me.crawling else EYES_FED if me.feeding else EYES)
	var low := _creeps(body)
	if me.global_position.distance_to(body.global_position) > FELT.x and WorldStimuli.in_smoke(from, body.global_position + up * (0.5 if low else 1.2)):
		return false
	return _open(from, body.global_position + up * (0.5 if low else 1.1), body) or not low and _open(from, body.global_position + up * 1.6, body)


# Glass hides nobody, and neither does the vehicle that they sit in.
func _open(from: Vector3, to: Vector3, body: Node3D) -> bool:
	var skip: Array[RID] = [me.get_rid()]
	if body is CollisionObject3D:
		skip.append((body as CollisionObject3D).get_rid())
	for i in 3:
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, skip)
		var hit := me.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return true
		var what := hit["collider"] as Node
		if what == null or not (what.is_in_group(&"glass_panes") or what.is_in_group(&"vehicles") and to.distance_to(hit["position"]) < 3.0):
			return false
		skip.append(hit["rid"])
	return false


# The share of its sight at which somebody can be made out. A player's own game works this out
# itself, see stealth_senses.gd. Of others only the stance and the lamp are known.
static func _shows(body: Node3D) -> float:
	if body.has_meta(&"exposure"):
		return float(body.get_meta(&"exposure"))
	var share := PRONE if body.get("net_prone") == true or body.get_meta("prone", false) == true else (CROUCHED if _creeps(body) else 1.0)
	share *= float(body.get_meta(&"unseen", 1.0))  # By what its own game says it has learned.
	if body.get_meta("lamp", false) == true or WorldStimuli.beam_on(body.global_position + Vector3.UP * 0.9) != null:
		return share * LIT
	return share * lerpf(1.0, DARK, WorldStimuli.darkness)


## The share of its sight that a player's skills leave, as their own game sends it.
static func heard_unseen(told: Variant) -> float:
	return clampf(float(told), 0.35, 1.0) if typeof(told) in [TYPE_INT, TYPE_FLOAT] and is_finite(told) else 1.0


static func masked(body: Node3D) -> bool:
	return body.get_meta(&"masked", false) == true


## Whether it goes for one of them, by its looks and its gait.
static func passes(body: Node3D) -> bool:
	return masked(body) and Variants.pace_of(body) < MASK_RUNS


static func _creeps(body: Node3D) -> bool:
	return Variants.creeping(body) or body.get_meta("prone", false) == true


# Blood on the air says about where, never exactly. Rain washes some of it away.
func _smell(open: Array[Node3D]) -> void:
	if me._lure_left > 0.0:
		return
	for body in open:
		var gap := me.global_position.distance_to(body.global_position)
		if gap > SCENT * WorldStimuli.step_scale() or not bleeds(body):
			continue
		if masked(body):
			continue
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * minf(SCENT_OFF, gap * 0.4)
		_met = false
		_look_for(body.global_position + off, false)
		return


static func bleeds(body: Node3D) -> bool:
	if body.has_meta(&"bleeding"):
		return body.get_meta(&"bleeding") == true
	if not body.has_method("health_now") and body.get("camera_rig") == null:
		return false  # A raider's health is on another scale.
	var kit: Variant = body.get("survival")
	if kit is Object and is_instance_valid(kit) and kit.get("bleeding") == true:
		return true  # An open wound, however strong they still are.
	var health: Variant = body.health_now() if body.has_method("health_now") else body.get("health")
	return health is float and health > 0.0 and health < BLEEDING


# What it makes of them

func _see(body: Node3D, step: float) -> void:
	var fresh := mood != Mood.HUNT or body != quarry
	if fresh:
		if mood == Mood.IDLE:
			me.taken_aback(body, step <= 0.0)
		second_hand = false
		heading = Vector3.ZERO
		me._lure_left = 0.0
		_leads.clear()
		_back_to = Vector3.INF
	elif step > 0.0 and _unseen <= 0.0:
		heading = (body.global_position - last_seen) / step
	mood = Mood.HUNT
	quarry = body
	last_seen = body.global_position
	_unseen = 0.0
	_beaten = 0.0
	_met = true


# When those around it set off after something, it goes the same way to see. It only takes that from
# one that has seen or heard for itself, so that not everybody ends up behind everybody.
func _go_along(step: float) -> void:
	if me.crawling or me._lure_left > 0.0:
		return
	for other: Node3D in me.get_tree().get_nodes_in_group(&"zombies"):
		if other == me or me.global_position.distance_squared_to(other.global_position) > ALONG * ALONG or not "wits" in other or other.wits == null or other.siege != null:
			continue
		if other.wits.mood == Mood.IDLE or other.wits.second_hand:
			if other.get_instance_id() == _went_with and other.wits.mood == Mood.IDLE:
				_went_with = 0  # That is over. The next time counts again.
			continue
		if other.get_instance_id() == _went_with or not other.wits.last_seen.is_finite() or randf() > ALONG_SOON * me.nature.follows * step:
			continue
		_went_with = other.get_instance_id()
		_met = false
		_look_for(other.wits.last_seen + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * ALONG_OFF, false)
		second_hand = true
		return


## Whether it half believes that somebody is there.
func suspects(body: Node3D) -> bool:
	return _doubts.get(body.get_instance_id(), 0.0) > SUSPECTS


# Go to this place first, and to a few near it after that.
func _look_for(where: Vector3, lost: bool) -> void:
	mood = Mood.SEARCH
	quarry = null
	last_seen = where
	if not lost:
		heading = Vector3.ZERO
	_back_to = Vector3.INF
	_leads.clear()
	_planned = false
	_go(where)


func _go(where: Vector3) -> void:
	var gap := me.global_position.distance_to(where)
	me._lure = where
	# Long enough to walk there and look round, and no longer when something is in the way.
	me._lure_left = me.LURE_LOITER + 1.5 + gap / maxf(0.8, me.chase_speed * me.LURE_PACE) * 1.3
	walks_on()


func _next_lead() -> void:
	if not _planned:
		_planned = true
		_plan()
	if _leads.is_empty():
		_give_up(_met)
	else:
		_go(_leads.pop_front())


# Where they may have gone: on the way they were going, or somewhere else that is open from there.
func _plan() -> void:
	var up := me.up_direction
	var many := maxi(1, roundi((LOOKS + posmod(me.arena_id, 3)) * me.nature.holds)) if _met else LOOKS_NOISE
	var way := heading.slide(up)
	if way.length() > 0.8:
		_try_lead(way.normalized() * AHEAD_OF * clampf(way.length() / 4.0, 0.8, 2.0), true)
	for attempt in TRIES:
		if _leads.size() >= many:
			return
		_try_lead(Vector3.FORWARD.rotated(up, randf() * TAU) * randf_range(NEARBY.x, NEARBY.y), false)


# Round the corner they went, even when that cannot be seen from here.
func _try_lead(out: Vector3, sure: bool) -> void:
	var from := last_seen + me.up_direction * 0.9
	var query := PhysicsRayQueryParameters3D.create(from, from + out, 1, [me.get_rid()])
	var hit := me.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_leads.append(last_seen + out)
	elif sure and from.distance_to(hit["position"]) > 1.5:
		_leads.append(last_seen + out.normalized() * (from.distance_to(hit["position"]) - 0.8))


func _give_up(remember: bool) -> void:
	if remember and last_seen.is_finite():
		_remember(last_seen)
	mood = Mood.IDLE
	second_hand = false
	quarry = null
	_met = false
	_leads.clear()
	_planned = false
	walks_on()


func _remember(where: Vector3) -> void:
	for place in places:
		if where.distance_to(place["at"]) < SAME_PLACE:
			place["at"] = where
			place["worth"] = minf(WORTH_MOST, float(place["worth"]) + 1.0)
			return
	if places.size() >= MOST_PLACES:
		places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["worth"] > b["worth"])
		places.resize(MOST_PLACES - 1)
	places.append({"at": where, "worth": 1.0})


func _doubt_place(where: Vector3) -> void:
	for place in places:
		if where.distance_to(place["at"]) < 1.0:
			place["worth"] = float(place["worth"]) * 0.5
	places.assign(places.filter(func(place: Dictionary) -> bool: return float(place["worth"]) >= WORTH_LEAST))
