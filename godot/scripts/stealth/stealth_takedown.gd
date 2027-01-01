extends Node
## A crouched or prone approach from behind, then [E] or a melee strike in the rear cone.
## The blow is heavy enough to drop a walker, and it stays quiet.

const Awareness := preload("res://scripts/stealth/stealth_awareness.gd")
const Sounds := preload("res://scripts/stealth/stealth_sounds.gd")
const Stance := preload("res://scripts/stealth/stealth_stance.gd")

const REACH := 1.85
const REAR := -0.28  # How far behind the enemy's facing the player must stand.
const DAMAGE := 4.2
const AGAIN := 0.85

var player: CharacterBody3D
var stance: Stance
var last_bonus := 0.0
var last_from_rear := false

var _wait := 0.0
var _e_was := false


func setup(body: CharacterBody3D, pose: Stance) -> void:
	player = body
	stance = pose
	name = "StealthTakedown"


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if player == null or player.dying or player.takedown != self:
		return
	var e_now := Input.is_action_pressed("interact")
	var tap := e_now and not _e_was
	_e_was = e_now
	if tap and ready_target() != null:
		try_takedown()


func ready_target() -> Node3D:
	if player == null or stance == null or not stance.is_low() or _wait > 0.0:
		return null
	var best: Node3D = null
	var best_gap := REACH
	for node in player.get_tree().get_nodes_in_group("zombies"):
		if not (node is Node3D) or not Awareness.unaware(node):
			continue
		var foe := node as Node3D
		var gap := foe.global_position.distance_to(player.global_position)
		if gap > best_gap or not from_rear(foe):
			continue
		best = foe
		best_gap = gap
	return best


func from_rear(foe: Node3D) -> bool:
	if player == null or foe == null:
		return false
	var up: Vector3 = player.up_direction
	var facing := (-foe.global_basis.z).slide(up)
	if facing.length() < 0.001:
		return false
	facing = facing.normalized()
	var to_player := (player.global_position - foe.global_position).slide(up)
	if to_player.length() < 0.05:
		return false
	return facing.dot(to_player.normalized()) <= REAR


## Extra damage for a melee strike that lands from behind. 1 means no bonus.
func strike_scale(foe: Node) -> float:
	last_from_rear = foe is Node3D and from_rear(foe as Node3D)
	if stance and stance.is_low() and last_from_rear and Awareness.unaware(foe):
		last_bonus = DAMAGE
		return DAMAGE
	last_bonus = 1.0
	return 1.0


func try_takedown() -> bool:
	var foe := ready_target()
	if foe == null or player == null:
		return false
	_wait = AGAIN
	last_from_rear = true
	last_bonus = DAMAGE
	Sounds.play("takedown", foe.global_position)
	WorldStimuli.sound(WorldStimuli.Kind.SWING, player.global_position, WorldStimuli.CREEP_RADIUS, player)
	if player.has_method("_hurt_combat_target"):
		player._hurt_combat_target(foe, DAMAGE, 3)  # Zone.MELEE
	elif foe.has_method("take_hit"):
		foe.take_hit(DAMAGE, 3)
	if player.humanoid and player.humanoid.has_method("swing"):
		player.humanoid.swing()
	if player.has_signal(&"net_swing"):
		player.net_swing.emit()
	return true
