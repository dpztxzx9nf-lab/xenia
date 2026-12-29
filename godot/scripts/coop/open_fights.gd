extends Node
## Players against each other in the open world, as this player's own game has it: whom their shots,
## blades and blasts meet, and what they are told. The dedicated server decides what lands, see
## raid_desk.gd. On the relay there is no such judge, so there it is the game of whoever is hit.
##
## Duels and The Pit are not in here. They have rules of their own, see matches_manager.gd.

const Target := preload("res://scripts/matches/rival_target.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Zombie := preload("res://scripts/zombie.gd")

const PER_DAMAGE := 18.0  # Health for one point of weapon damage, as in a duel.
const HURTS := {"rate": 220.0, "most": 130.0}
const FURTHEST := 260.0
const LET_BE := 10.0  # Seconds after somebody arrives or wakes up, unless they fire first.
const SEND_EVERY := 0.05
const FOUGHT := 6.0

var host: Node  # open_world.gd
var player: CharacterBody3D

var _world_hit: Callable
var _targets: Dictionary[int, OpenTarget] = {}
var _hits: Dictionary[int, Array] = {}
var _wait := 0.0
var _clock := 0.0
var _let_be := LET_BE
var _was_down := false
var _purses: Dictionary[int, Dictionary] = {}
var _met: Dictionary[int, float] = {}  # Whom this player has hit, and when that last was.


## Not the same as in a duel, so that neither is ever taken for the other.
class OpenTarget:
	extends Target


static func boot(world: Node, who: CharacterBody3D) -> Node:
	var made := new()
	made.name = "OpenFights"
	made.host = world
	made.player = who
	return made


func _ready() -> void:
	process_priority = 96  # After matches_manager.gd has said who is in a match.
	_world_hit = player.match_hit
	player.match_hit = _on_player_hit
	player.net_shot.connect(_fired)
	player.net_swing.connect(_fired)


func _exit_tree() -> void:
	if is_instance_valid(player) and player.match_hit == _on_player_hit:
		player.match_hit = _world_hit


## How much of a hit counts. `purse` is the shooter's, and fills with time, so that no game can
## claim more than the hardest gun does.
static func allow(purse: Dictionary, amount: float, clock: float) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	var left := minf(float(purse.get("left", HURTS["most"])) + (clock - float(purse.get("at", clock))) * float(HURTS["rate"]), HURTS["most"])
	var given := minf(amount * PER_DAMAGE, maxf(left, 0.0))
	purse["left"] = left - given
	purse["at"] = clock
	return given


func _fired(_from: Variant = null, _ends: Variant = null) -> void:
	_let_be = 0.0


func _process(delta: float) -> void:
	_clock += delta
	_let_be = maxf(0.0, _let_be - delta)
	if _was_down and not player.dying:
		_let_be = LET_BE
	_was_down = player.dying
	for id: int in _targets.keys():
		if not is_instance_valid(_targets[id]) or not host.remotes.has(id):
			_targets.erase(id)
	for id: int in host.remotes:
		var other: Node3D = host.remotes[id]
		if not _targets.has(id) or _targets[id].get_parent() != other:
			var target := OpenTarget.new()
			target.id = id
			other.add_child(target)
			_targets[id] = target
		_targets[id].dead = not foe(id)
	_wait -= delta
	if _wait <= 0.0 and not _hits.is_empty():
		_wait = SEND_EVERY
		for id: int in _hits:
			var words := {"t": "ow_fight", "op": "ow_fight", "to": id, "d": snappedf(_hits[id][0], 0.001), "z": _hits[id][1]}
			Net.send_to(id, words)
		_hits.clear()


## Whether this player can hurt somebody now.
func foe(id: int) -> bool:
	var other: Node3D = host.remotes.get(id)
	if other == null or player.dying or player.in_match or host.tunnel_transit.under_way() or other.is_down() or other.match_health >= 0.0 or is_instance_valid(other.pod):
		return false
	return not host.player_bases.is_mate(id)


func _on_player_hit(node: Node, amount: float, part: int) -> bool:
	if node is not OpenTarget:
		return _world_hit.is_valid() and bool(_world_hit.call(node, amount, part))
	if node.dead:
		return false
	var row: Array = _hits.get(node.id, [0.0, 0])
	_hits[node.id] = [row[0] + amount, 1 if part == Zombie.Zone.HEAD else row[1]]
	_met[node.id] = _clock
	if part == Zombie.Zone.HEAD:
		WorldSfx.headshot_tick()
	return true


## Whether this player has just been shooting at somebody.
func fought(id: int) -> bool:
	return _clock - float(_met.get(id, -INF)) < FOUGHT


## On the relay: somebody says they hit this player.
func accept(from: int, data: Dictionary) -> void:
	if Net.using_dedicated or not ClanPass.number(data.get("d")) or not foe(from) or _let_be > 0.0:
		return
	var other: Node3D = host.remotes[from]
	if other.global_position.distance_to(player.global_position) > FURTHEST:
		return
	var dealt := allow(_purses.get_or_add(from, {}), float(data["d"]), _clock)
	if dealt > 0.0:
		player.hurt_from.emit(other.global_position, dealt)
		player.take_damage(dealt)
