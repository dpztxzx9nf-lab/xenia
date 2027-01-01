class_name BurningInfected
extends Node
## Infected on fire, for whatever set them alight: the flamethrower, a gas bottle, a burning field.
##
##   BurningInfected.set_alight(zombie, 5.0)
##   BurningInfected.is_alight(zombie)
##
## Whoever lights one pays for it from their own game: the fire bites as that player's hits do, so it
## goes to whoever runs the infected, and everybody sees it burn (Variants.BURNS). There it also
## panics, see panics() in zombie.gd, and in here it spreads to those it runs into.

const Melee := preload("res://scripts/melee.gd")

const BITE := 0.5  # Seconds between two.
const HURTS := 0.30  # Of the 3 that a walker has.
const MOST := 20
const CATCHES := 1.35  # Metres from one that burns.
const ODDS := 0.30  # That a neighbour catches, for every bite.
const FADES := 0.8  # Each one it jumps to burns this much shorter,
const JUMPS := 3  # and this many jumps from the first it stops.

static var _here: BurningInfected

var _player: CharacterBody3D
var _burning: Dictionary[int, Array] = {}  # zombie -> [seconds left, how many jumps from the first]
var _wait := BITE


static func boot(player: CharacterBody3D) -> BurningInfected:
	var made := BurningInfected.new()
	made.name = "BurningInfected"
	made._player = player
	return made


## The open world always has one. The gym and the local modes get theirs with the first flame.
static func ensure(player: CharacterBody3D) -> void:
	if not is_instance_valid(_here):
		player.add_child(boot(player))


func _enter_tree() -> void:
	_here = self


func _exit_tree() -> void:
	if _here == self:
		_here = null


## Set one on fire, or keep it burning for at least this long. False if it cannot burn.
static func set_alight(zombie: Node, seconds: float) -> bool:
	return is_instance_valid(_here) and _here._light(zombie, seconds, 0)


## Whether it burns, whoever lit it.
static func is_alight(zombie: Node) -> bool:
	return is_instance_valid(zombie) and zombie.has_method(&"on_fire") and zombie.on_fire()


func _light(zombie: Node, seconds: float, jumps: int) -> bool:
	if not is_instance_valid(zombie) or not zombie.has_method(&"catch_fire") or zombie.dead:
		return false
	var id := zombie.get_instance_id()
	if _burning.has(id):
		_burning[id][0] = maxf(_burning[id][0], seconds)
		return true
	if _burning.size() >= MOST:
		return false
	_burning[id] = [seconds, jumps]
	zombie.catch_fire(minf(seconds, 1.3))
	return true


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait += BITE
	if _burning.is_empty():
		return
	for id: int in _burning.keys():
		var zombie := instance_from_id(id) as CharacterBody3D
		if zombie == null or zombie.dead or zombie.is_queued_for_deletion():
			_burning.erase(id)
			continue
		_burning[id][0] -= BITE
		if _burning[id][0] <= 0.0:
			_burning.erase(id)
			continue
		if _burning[id][1] < JUMPS:
			_spread(zombie, _burning[id])
		sear(_player, zombie, HURTS)


func _spread(from: CharacterBody3D, row: Array) -> void:
	for other in get_tree().get_nodes_in_group(&"zombies"):
		if other != from and other is Node3D and not _burning.has(other.get_instance_id()) and other.global_position.distance_to(from.global_position) < CATCHES and randf() < ODDS and not _walled(from, other):
			_light(other, maxf(float(row[0]) * FADES, 2.0), int(row[1]) + 1)


## Whether a wall or a shut door stands between two of them.
func _walled(from: CharacterBody3D, other: Node3D) -> bool:
	var chest := Boot.surface_up(from.global_position) * 0.9
	var skip: Array[RID] = [from.get_rid()]
	if other is CollisionObject3D:
		skip.append((other as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(from.global_position + chest, other.global_position + chest, 1, skip)
	return not from.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## One bite of a fire that this player lit.
static func sear(player: CharacterBody3D, zombie: Node, amount: float) -> void:
	zombie.struck_how = Melee.How.BURN
	if player.match_hit.is_valid():
		player.match_hit.call(zombie, amount, 0)
	else:
		zombie.take_hit(amount, 0)
	if is_instance_valid(zombie):
		zombie.struck_how = Melee.How.SWING
