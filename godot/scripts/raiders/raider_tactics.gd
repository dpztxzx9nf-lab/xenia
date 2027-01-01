extends RefCounted
## How a squad fights a person: some keep the place where they saw them last under fire while one goes
## round the side, a breacher closes in once they keep their head down, and somebody fetches whoever
## has been hit. It only says who does what; raider_npc.gd does it.

const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Sounds := preload("res://scripts/raiders/raider_sounds.gd")

const EVERY := 0.4
const FLANK_FOR := 12.0
const FLANK_AGAIN := Vector2(7.0, 13.0)
const PUSH_FOR := 8.0
const PUSH_AGAIN := Vector2(8.0, 14.0)
const HELP_WITHIN := 34.0
const HELP_FOR := 32.0
const HELP_AGAIN := 9.0
const PRESS_FOR := 7.0  # Seconds that they fire at where somebody went out of sight.

var flanker: Node3D
var pusher: Node3D
var helper: Node3D
var patient: Node3D
var side := 1.0
var whole := 0  # How many there were at most.

var _next := 0.0
var _flank_left := 0.0
var _push_left := 0.0
var _help_left := 0.0
var _flank_wait := 2.0
var _push_wait := 4.0
var _help_wait := 1.5


## The fight is over. Whoever sees to a friend goes on with that.
func clear() -> void:
	flanker = null
	pusher = null
	_flank_wait = 2.0
	_push_wait = 4.0


## Whoever was helped lies where they are.
func let_go() -> void:
	if is_instance_valid(patient):
		patient.put_down()
	helper = null
	patient = null


static func fit(one: Variant) -> bool:
	return is_instance_valid(one) and one.is_up() and not one.routed


func tick(delta: float, squad: RefCounted) -> void:
	whole = maxi(whole, squad.members.size() + squad.fallen.size())
	_flank_left -= delta
	_push_left -= delta
	_help_left -= delta
	_flank_wait -= delta
	_push_wait -= delta
	_help_wait -= delta
	_next -= delta
	if _next > 0.0:
		return
	_next = EVERY
	squad.fallen = squad.fallen.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.dead)
	_mind_wounded(squad)
	_mind_fight(squad)


func _mind_wounded(squad: RefCounted) -> void:
	if patient != null and (not fit(helper) or helper.nerve.broken() or not is_instance_valid(patient) or not patient.can_be_helped() or _help_left <= 0.0):
		if _help_left <= 0.0:
			_help_wait = HELP_AGAIN
		let_go()
	if patient != null or squad.fallen.is_empty() or _help_wait > 0.0:
		return
	var best := HELP_WITHIN
	for hurt: Node3D in squad.fallen:
		if not hurt.can_be_helped():
			continue
		for one: Node3D in squad.members:
			if not fit(one) or one.nerve.shaken() and one.target_seen or one.held_up():
				continue
			var gap: float = one.global_position.distance_to(hurt.global_position) + (8.0 if one == flanker else 0.0)
			if gap < best:
				best = gap
				helper = one
				patient = hurt
	if patient == null:
		return
	_help_left = HELP_FOR
	if helper == flanker:
		flanker = null
	if helper == pusher:
		pusher = null
	squad.say(Sounds.Bark.HELPING, helper)


func _mind_fight(squad: RefCounted) -> void:
	var foe: Variant = squad.foe
	var person: bool = squad.mood == squad.Mood.FIGHT and is_instance_valid(foe) and not squad.fights_infected()
	if not fit(flanker) or not person or _flank_left <= 0.0 or flanker.nerve.shaken():
		if flanker != null:
			_flank_wait = randf_range(FLANK_AGAIN.x, FLANK_AGAIN.y)
		flanker = null
	if not fit(pusher) or not person or _push_left <= 0.0 or pusher.nerve.shaken() or pusher.nerve.pinned():
		if pusher != null:
			_push_wait = randf_range(PUSH_AGAIN.x, PUSH_AGAIN.y)
		pusher = null
	if not person:
		return
	var free: Array = squad.members.filter(func(one: Node3D) -> bool: return fit(one) and one != helper and not one.nerve.shaken() and not one.held_up())
	# One goes while another shoots. Nobody does it on their own.
	if free.size() < 2:
		return
	var covered: bool = free.any(func(one: Node3D) -> bool: return one != flanker and one != pusher and one.fires_lately())
	if flanker == null and _flank_wait <= 0.0 and covered:
		flanker = _pick(free, [Meshes.Role.SCOUT, Meshes.Role.RIFLEMAN], pusher)
		if flanker:
			_flank_left = FLANK_FOR
			side = -side if randf() < 0.4 else side
			squad.say(Sounds.Bark.FLANK, flanker)
	if pusher == null and _push_wait <= 0.0 and covered:
		pusher = _pick(free, [Meshes.Role.BREACHER], flanker)
		if pusher:
			_push_left = PUSH_FOR
			squad.say(Sounds.Bark.PUSH, pusher)


func _pick(free: Array, kinds: Array, but: Node3D) -> Node3D:
	for role: int in kinds:
		for one: Node3D in free:
			if one.role == role and one != but and not one.limps():
				return one
	return null
