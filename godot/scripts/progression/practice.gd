extends Node
## Watches what the player does that nobody else reports, and tells the skill tree of it: who they
## kill and how, whom they creep past, the ground they run over and what they climb. The rest comes
## from where it happens, such as a repair or a lock. See skill_trees.gd for what each is worth.

const ZombieScript := preload("res://scripts/zombie.gd")

const FAR := 40.0  # Metres that make a long shot,
const LONG_SHOT := 60.0  # and one that is a lesson.
const NEARLY_DEAD := 20.0  # Health.
const SURROUNDED := 5  # Kills by hand,
const SURROUNDED_IN := 30.0  # in so many seconds.
const LOOK_EVERY := 0.25
const PAST := 11.0  # Somebody who creeps has to get this close,
const AWAY := 17.0  # and then this far off, without being noticed.
const CELL := 25.0  # Ground to run over, in squares of so many metres,
const LEDGE := 4.0  # and what is climbed.
const HEAVY := 0.7  # Of what the player can lift, which makes a load,
const HAUL := 60.0  # and metres with it on foot that teach something.
const STALE := 15.0 * 60.0  # Seconds until the same one teaches something again.

var world: Node
var player: CharacterBody3D

var _wait := 0.0
var _near: Dictionary[int, bool] = {}  # Zombies the player creeps past just now -> whether one could have seen them.
var _done: Dictionary[int, bool] = {}  # Those that have been counted, or have noticed.
var _ground: Dictionary[Vector2i, float] = {}
var _ledges: Dictionary[Vector3i, float] = {}
var _by_hand: Array[float] = []
var _climbing := false
var _lame := false
var _clock := 0.0
var _hauled := 0.0
var _hauled_from := Vector3.INF


func _init(host: Node, who: CharacterBody3D) -> void:
	name = "Practice"
	world = host
	player = who


func _physics_process(delta: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	_clock += delta
	_wait -= delta
	_look_at_climb()
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	_look_at_leg()
	if player.dying or player.in_match or is_instance_valid(player.ride_vehicle):
		_near.clear()
		_hauled_from = Vector3.INF
		return
	_look_at_ground()
	_look_at_load()
	_look_round()


## The player has killed one of the infected. `zone` is where they hit it, see zombie.gd.
func killed(zombie: Node3D, zone: int) -> void:
	var at: Vector3 = zombie.global_position if is_instance_valid(zombie) else player.global_position
	var gap := at.distance_to(player.global_position)
	if player.health > 0.0 and player.health < NEARLY_DEAD:
		SkillTrees.went_through("nearly_dead")
	if zone == ZombieScript.Zone.BLAST:
		SkillTrees.practise("blast_kill")
		return
	# What the blow was struck with. A bolt or the word of a server may land after they have drawn
	# something else.
	var by_hand: bool = player.weapon == "" or Weapons.is_melee(player.weapon)
	if is_instance_valid(zombie):
		by_hand = zombie.get_meta(&"by_hand", by_hand)
	if zone == ZombieScript.Zone.MELEE or by_hand:
		# What a dog or a car did somewhere else is no blow of theirs.
		if gap > 5.0:
			return
		SkillTrees.practise("hand_kill")
		if Time.get_ticks_msec() - int(zombie.get_meta(&"unaware_at", -10000) if is_instance_valid(zombie) else -10000) < 600:
			SkillTrees.practise("quiet_kill")
		_by_hand.append(_clock)
		_by_hand = _by_hand.filter(func(when: float) -> bool: return _clock - when <= SURROUNDED_IN)
		if _by_hand.size() >= SURROUNDED:
			SkillTrees.went_through("surrounded")
		return
	SkillTrees.practise("gun_kill")
	if zone == ZombieScript.Zone.HEAD:
		SkillTrees.practise("head_kill")
		if gap >= LONG_SHOT:
			SkillTrees.went_through("long_shot")
	if gap >= FAR:
		SkillTrees.practise("far_kill")


## Whether one of the infected has made out the player, or is beginning to.
static func noticed(zombie: Node3D, by: Node3D) -> bool:
	if zombie.replica:
		return zombie._watches  # Another game runs it, and that is what it says.
	return zombie._chasing and zombie.player == by or zombie._watched == by


## Somebody the player has come up behind, who knows of nothing.
static func unaware(zombie: Node3D, by: Node3D) -> bool:
	if zombie.dead or zombie.get("siege") != null or zombie.get("arena_speed") > 0.0 or not zombie.replica and zombie.wits == null and not zombie.asleep:
		return false
	return zombie.asleep or not noticed(zombie, by)


func _look_round() -> void:
	var low: bool = player.net_crouching or player.net_prone
	var here := player.global_position
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is not ZombieScript or zombie.dead:
			continue
		var id: int = zombie.get_instance_id()
		if _done.has(id):
			continue
		var gap: float = here.distance_to(zombie.global_position)
		if gap > AWAY:
			if _near.has(id):
				if _near[id]:
					_done[id] = true
					if unaware(zombie, player):
						SkillTrees.practise("slip")
						SkillTrees.went_through("ten_past")
					elif low:
						SkillTrees.start_over("ten_past")
				_near.erase(id)
			continue
		if not unaware(zombie, player):
			if _near.erase(id) and low:
				SkillTrees.start_over("ten_past")
			_done[id] = true
			continue
		if zombie.asleep or gap > PAST:
			continue
		if not low:
			_near.erase(id)  # To walk past upright is luck.
		elif not _near.get(id, false):
			_near[id] = _in_sight(zombie)
	if _done.size() > 400:
		_forget_gone()


# Nothing but air between them. Nobody learns to creep from a zombie behind a wall.
func _in_sight(zombie: Node3D) -> bool:
	var up: Vector3 = player.up_direction
	var query := PhysicsRayQueryParameters3D.create(zombie.global_position + up * 1.5, player.global_position + up * 0.6, 1, [player.get_rid(), zombie.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _forget_gone() -> void:
	for id: int in _done.keys():
		if not is_instance_id_valid(id):
			_done.erase(id)


func _place() -> Vector3:
	var zone: Variant = world.get("zone") if world else null
	return zone.to_local(player.global_position) if zone is Node3D else player.global_position


func _look_at_ground() -> void:
	if not player.net_sprinting or not player.is_on_floor():
		return
	var here := _place()
	var cell := Vector2i(floori(here.x / CELL), floori(here.z / CELL))
	if _clock - _ground.get(cell, -INF) > STALE:
		SkillTrees.practise("ground")
	_ground[cell] = _clock


## Far on foot with much on their back.
func _look_at_load() -> void:
	var here := _place()
	var went := here.distance_to(_hauled_from) if _hauled_from.is_finite() else 0.0
	_hauled_from = here
	# Nobody walks further than this between two looks.
	if went > 4.0 or not player.is_on_floor() or player.carry == null or player.carry.filled() < HEAVY:
		return
	_hauled += went
	if _hauled >= HAUL:
		_hauled -= HAUL
		SkillTrees.practise("haul")


func _look_at_climb() -> void:
	var tech: Variant = player.movement_tech
	var climbing: bool = tech != null and String(tech.pose_kind) in ["vault", "mantle"]
	if climbing and not _climbing and not player.in_match:
		var ledge := Vector3i((_place() / LEDGE).floor())
		if _clock - _ledges.get(ledge, -INF) > STALE:
			SkillTrees.practise("climb")
		_ledges[ledge] = _clock
	_climbing = climbing


func _look_at_leg() -> void:
	var kit: Variant = player.survival
	if kit == null or player.dying or player.health <= 0.0:
		_lame = false
		return
	var lame: bool = kit.wounds.lame()
	if _lame and not lame:
		SkillTrees.went_through("leg")
	_lame = lame
