extends Node
## This player's flamethrower at work: what the jet reaches, what that costs in gas, and the jet
## itself. player.gd runs it while the trigger is held.

const Stream := preload("res://scripts/flamethrower/flame_stream.gd")
const Fires := preload("res://scripts/fire_grid/fire_spread_manager.gd")
const Melee := preload("res://scripts/melee.gd")

const GAS := 22.0  # Percent of a bottle a second.
const BITE := 0.2  # Seconds between two.
const BURNS := 5.0  # Seconds that whoever it touched keeps burning.
const NARROW := 0.40  # Metres to each side at the nozzle,
const SPREADS := 0.17  # and so much more for every metre out.
const LIGHTS := 0.45  # Seconds between two fires on the ground or a wall.
const WOOD := 0.6  # What a bite does to something wooden,
const BARRICADE := 0.5  # and to a barricade, which has about 15 of these.
const CHEST := 1.25

var on := false

var _player: CharacterBody3D
var _stream := Stream.new(true)
var _bite := 0.0
var _light := 0.0
var _dry := false
var _fed := 0.0  # Seconds until it goes out by itself when nobody runs it.


func setup(player: CharacterBody3D) -> void:
	name = "Flamer"
	_player = player
	process_priority = 121  # After the gun has its place.
	add_child(_stream)


## One physics tick with the flamethrower in hand. `held` is the trigger.
func tick(delta: float, gun: Dictionary, bag: Dictionary, held: bool) -> void:
	_fed = 0.15
	if not held:
		on = false
		_dry = false
		return
	if float(bag["mag"]) <= 0.0:
		on = false
		if not _dry and _player._audio:
			_player._audio.play_dry()
		_dry = true
		return
	if not on:
		_bite = 0.06  # It takes a moment to get there.
		_light = 0.25
	on = true
	bag["mag"] = maxf(float(bag["mag"]) - GAS * delta, 0.0)
	WorldStimuli.gunshot(_player.weapon, _player.global_position, false, _player)
	if _player.humanoid and _player.humanoid.has_method("kick"):
		_player.humanoid.kick(0.012)
	if _player.camera_rig and _player.camera_rig.has_method("add_shake"):
		_player.camera_rig.add_shake(0.003, randf_range(-0.004, 0.004), 12.0)
	_bite -= delta
	_light -= delta
	if _bite <= 0.0:
		_bite += BITE
		_burn(gun)


## From the chest to what the crosshair is on, no further than the jet goes: [from, way].
func _line(reach: float) -> Array[Vector3]:
	var from: Vector3 = _player.global_position + _player._movement_up() * (CHEST if not _player.net_prone else 0.35)
	var aim: Dictionary = _player._aim()
	if aim.is_empty():
		return [from, -_player.global_basis.z]
	var ahead := maxf((from - aim["from"]).dot(aim["dir"]), 0.0)
	return [from, (aim["from"] + aim["dir"] * (ahead + reach) - from).normalized()]


func _burn(gun: Dictionary) -> void:
	var reach := float(gun["range"])
	var line := _line(reach)
	var from := line[0]
	var way := line[1]
	var wall: Dictionary = _player._world_hit(from, way, reach)
	var landed := false
	_player._how = Melee.How.BURN
	BurningInfected.ensure(_player)
	for node: Node in _player.combat_targets():
		if not is_instance_valid(node) or node.get("dead") == true or node is not Node3D:
			continue
		if node.is_in_group("barrels") and not _player._live_fuel(node):
			continue
		var middle: Vector3 = _player.combat_target_center(node) if node.has_method("aim_center") else node.global_position + Vector3.UP * 0.6
		var to := middle - from
		var out := to.dot(way)
		if out < -0.2 or to.length() > reach + 0.3 or (to - way * out).length() > NARROW + maxf(out, 0.0) * SPREADS:
			continue
		if not _player._world_hit(from, to.normalized(), maxf(to.length() - 0.35, 0.05)).is_empty():
			continue
		landed = true
		_player._contact = middle
		_player._hurt_combat_target(node, float(gun["damage"]))
		if is_instance_valid(node):
			BurningInfected.set_alight(node, BURNS)
	if landed:
		_player.hit_marker = 0.08
		_player.hit_marker_tint = Color.WHITE
		_player._tell_felt()
	if not wall.is_empty():
		_player._strike_breakable(wall, way, WOOD, &"fire")
		var forts: Variant = _player.get_parent().get("forts")
		if forts is Node and wall["collider"].is_in_group("barricades") and Fires._is_wood(wall["collider"]):
			forts.note_shot(wall["collider"], BARRICADE)
	_player._how = Melee.How.SWING
	if _light <= 0.0:
		_light = LIGHTS
		_set_fire(from, way, wall, reach)


## Whatever it plays on catches: the ground, brush, and barricades, planks and fences of wood, the
## player's own too.
func _set_fire(from: Vector3, way: Vector3, wall: Dictionary, reach: float) -> void:
	var world := _player.get_parent()
	var grid := world.get_node_or_null(^"FireGrid") if world else null
	if grid == null:
		return
	var at: Vector3 = wall["position"] - way * 0.25 if not wall.is_empty() else from + way * reach * 0.8
	var under: Dictionary = _player._world_hit(at + Vector3.UP * 0.2, Vector3.DOWN, 3.2)
	if under.is_empty() or world.zone.in_camp(under["position"]):
		return
	grid.fires.ignite_at(under["position"], 0.0, 0.8, "flamethrower")


func stop() -> void:
	on = false


func _process(delta: float) -> void:
	var anchor: Dictionary = _player._gun_anchor() if on or _stream.is_live() else {}
	_fed -= delta
	on = on and _fed > 0.0 and not _player.dying and _player.weapon == "flamethrower" and not anchor.is_empty()
	if not on:
		_stream.feed(delta, false, _stream.global_position, Vector3.FORWARD)
		return
	var line := _line(Stream.REACH)
	var from: Vector3 = anchor["position"]
	var way := (line[0] + line[1] * Stream.REACH - from).normalized()
	_stream.feed(delta, true, from, way, blocked(_player, from, way))


## How far the jet gets from here before it meets something solid.
static func blocked(player: Node3D, from: Vector3, way: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + way * Stream.REACH, 1)
	if player is CollisionObject3D:
		query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return from.distance_to(hit["position"]) if not hit.is_empty() else INF
