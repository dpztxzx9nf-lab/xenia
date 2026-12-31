extends Node
## Downed-but-not-out for the open world: crawl, lowered camera, distress markers,
## how far a revive is, and a local-test toggle that keeps a solo player downed.

const WorldNet := preload("res://scripts/world_net.gd")
const BLEED := WorldNet.DOWNED_RESPAWN
const REVIVE := WorldNet.REVIVE_TIME
const REVIVE_HP := 40.0

## Local test: stay in the 25 s downed window even with nobody nearby.
var force_squad := false

var world: Node
var player: Node3D
var bleed_left := BLEED
var revive_progress := 0.0
var last_revived_hp := 0.0

var _marks: Dictionary = {}  # id -> Node3D
var _was_down := false


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "SquadDbno"


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_sync_self(delta)
	_sync_allies()
	_sync_revive()


## QA / local test: put this player into the downed crawl.
func enter_downed() -> void:
	if player == null:
		return
	player.set("downed_crawl", true)
	player.set("manual_respawn", true)
	if player.has_method("go_down"):
		player.go_down()
	bleed_left = BLEED
	_was_down = true
	_ensure_mark(0, player)


func tick_bleed(delta: float) -> bool:
	if player == null or player.get("dying") != true:
		return false
	bleed_left = maxf(0.0, bleed_left - delta)
	return bleed_left <= 0.0


func finish_revive(amount: float = REVIVE_HP) -> void:
	if player and player.has_method("revive"):
		player.revive(amount)
	last_revived_hp = amount
	bleed_left = BLEED
	revive_progress = 0.0
	_was_down = false
	_drop_mark(0)


func hud_state() -> Dictionary:
	var downed: bool = player != null and player.get("dying") == true
	return {
		"downed": downed,
		"bleed": bleed_left,
		"crawl": player != null and player.get("downed_crawl") == true,
		"revive": revive_progress,
		"force_squad": force_squad,
		"marks": _marks.size(),
	}


func _sync_self(delta: float) -> void:
	var downed: bool = player.get("dying") == true
	if downed and not _was_down:
		bleed_left = BLEED
		_ensure_mark(0, player)
	elif downed:
		bleed_left = maxf(0.0, bleed_left - delta)
		_pulse_mark(0)
	elif _was_down:
		_drop_mark(0)
		bleed_left = BLEED
	_was_down = downed


func _sync_allies() -> void:
	if world == null:
		return
	var friends: Variant = world.get("remotes")
	if not (friends is Dictionary):
		return
	var seen: Dictionary = {}
	for id: int in friends:
		var body: Node3D = friends[id]
		if not is_instance_valid(body):
			continue
		var held: bool = is_instance_valid(body.get("humanoid")) and body.humanoid.get("lifted") == true
		if body.has_method("is_down") and body.is_down() and not held:
			seen[id] = true
			_ensure_mark(id, body)
			_pulse_mark(id)
	for id: int in _marks.keys():
		if id != 0 and not seen.has(id):
			_drop_mark(id)


func _sync_revive() -> void:
	revive_progress = 0.0
	if world == null:
		return
	var left := float(world.get("_revive_left")) if world.get("_revive_left") != null else REVIVE
	var helping := int(world.get("_reviving")) if world.get("_reviving") != null else 0
	if helping != 0 and left < REVIVE:
		revive_progress = clampf(1.0 - left / REVIVE, 0.0, 1.0)


func _ensure_mark(id: int, body: Node3D) -> void:
	if _marks.has(id) and is_instance_valid(_marks[id]):
		(_marks[id] as Node3D).global_position = body.global_position
		return
	var mark := Node3D.new()
	mark.name = "Distress_%d" % id
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.78
	ring.mesh = torus
	ring.material_override = _glow(Color(1.0, 0.28, 0.22, 0.9))
	ring.position = Vector3(0.0, 0.08, 0.0)
	mark.add_child(ring)
	mark.visible = id != 0  # The one who is down has that in large words already.
	add_child(mark)
	mark.global_position = body.global_position
	_marks[id] = mark


func _pulse_mark(id: int) -> void:
	if not _marks.has(id):
		return
	var mark: Node3D = _marks[id]
	if not is_instance_valid(mark):
		return
	var beat := 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.01)
	mark.scale = Vector3.ONE * beat
	if id == 0 and player:
		mark.global_position = player.global_position
	elif world:
		var friends: Variant = world.get("remotes")
		if friends is Dictionary and friends.has(id) and is_instance_valid(friends[id]):
			mark.global_position = friends[id].global_position


func _drop_mark(id: int) -> void:
	if not _marks.has(id):
		return
	var mark: Node3D = _marks[id]
	_marks.erase(id)
	if is_instance_valid(mark):
		mark.queue_free()


func _glow(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = Color(tint.r, tint.g, tint.b)
	paint.emission_energy_multiplier = 1.6
	paint.disable_receive_shadows = true
	return paint
