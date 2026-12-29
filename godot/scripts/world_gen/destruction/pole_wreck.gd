extends Node3D
## Gameplay on the highway power poles: a fast vehicle, C4 or a frag can snap one, the live
## wire shocks whoever walks into it, and [E] with Scrap stands it up and puts the lights back.

const Network := preload("res://scripts/world_gen/density/power_pole_network.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const RAM_SPEED := 11.0
const BLAST_REACH := 2.4
const MEND_SCRAP := 6
const MEND_REACH := 2.8
const SHOCK_REACH := 2.7
const SHOCK_TIME := 9.0
const SHOCK_BITE := 7.0
const SHOCK_EVERY := 0.45
const CRACK_NOISE := 72.0
const SPARK_NOISE := 48.0

var line: Network
var hud: LootHud

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _shock: Dictionary[int, float] = {}  # pole index -> seconds of live wire left
var _shock_wait := 0.0
var _arcs: Dictionary[int, Node3D] = {}
var _offer := ""


func setup(world: Node, zone: Node3D, player: CharacterBody3D, poles: Network) -> void:
	name = "PoleWreck"
	_world = world
	_zone = zone
	_player = player
	line = poles


func _ready() -> void:
	hud = LootHud.new()
	hud.name = "PoleHud"
	add_child(hud)
	if line and not line.pole_changed.is_connected(_on_pole_changed):
		line.pole_changed.connect(_on_pole_changed)


func _physics_process(delta: float) -> void:
	_ram(delta)
	_shock_tick(delta)
	_arc_tick(delta)


func hit_by_blast(at: Vector3, radius: float, damage: float) -> bool:
	if line == null or not at.is_finite():
		return false
	var hit := false
	var local := line.to_local(at)
	for pole in line.poles:
		if pole["state"] != Network.State.STANDING:
			continue
		var gap: float = (pole["at"] as Vector3).distance_to(local)
		if gap > radius + BLAST_REACH:
			continue
		var wear := damage * 15.0 * (1.0 - 0.45 * gap / maxf(radius + BLAST_REACH, 0.1))
		var way: Vector3 = (pole["at"] as Vector3) - local
		hit = line.damage_pole(pole["index"], wear, way) or hit
	return hit


func mend_near(at: Vector3) -> bool:
	var i := _downed_near(at)
	if i < 0:
		return false
	if not _pay():
		return false
	line.mend_pole(i)
	_shock.erase(i)
	_clear_arc(i)
	WorldSfx.play_3d("gunsmith_snap", line.to_global(line.poles[i]["at"]), -6.0, 28.0, 7.0)
	return true


func offered() -> String:
	return _offer


func tick(free: bool, key: String, pressed: bool) -> void:
	_offer = ""
	if hud == null:
		return
	if not free or _player == null or line == null:
		hud.offer("", "")
		return
	var i := _downed_near(_player.global_position)
	if i < 0:
		hud.offer("", "")
		return
	var scrap := _scrap()
	if scrap < MEND_SCRAP:
		hud.offer(key, "NEED %d SCRAP TO MEND POLE" % MEND_SCRAP)
		_offer = hud.offered()
		return
	hud.offer(key, "MEND POLE  %d SCRAP" % MEND_SCRAP)
	_offer = hud.offered()
	if pressed:
		mend_near(_player.global_position)
		hud.offer("", "")
		_offer = ""


func shock_left(i: int) -> float:
	return float(_shock.get(i, 0.0))


func _on_pole_changed(i: int, state: int) -> void:
	if line == null or i < 0 or i >= line.poles.size():
		return
	var at: Vector3 = line.to_global(line.poles[i]["at"] + Vector3.UP * 6.4)
	if state == Network.State.LEANING:
		_shock[i] = SHOCK_TIME
		_spark(i, at)
		WorldStimuli.crash(at, CRACK_NOISE, line)
		WorldStimuli.sound(WorldStimuli.Kind.CRASH, at, SPARK_NOISE, line)
		WorldSfx.play_3d("impact_steel", at, -1.5, 90.0, 14.0)
	else:
		_shock.erase(i)
		_clear_arc(i)


func _spark(i: int, at: Vector3) -> void:
	_clear_arc(i)
	var arc := Node3D.new()
	arc.name = "Arc%d" % i
	add_child(arc)
	arc.global_position = at
	var light := OmniLight3D.new()
	light.light_color = Color("9BE7FF")
	light.light_energy = 4.2
	light.omni_range = 8.0
	light.shadow_enabled = false
	arc.add_child(light)
	for n in 5:
		var strand := MeshInstance3D.new()
		var rod := BoxMesh.new()
		rod.size = Vector3(0.03, randf_range(0.7, 1.6), 0.03)
		strand.mesh = rod
		var coat := StandardMaterial3D.new()
		coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		coat.albedo_color = Color("B8F4FF")
		coat.emission_enabled = true
		coat.emission = Color("7AD7FF")
		coat.emission_energy_multiplier = 3.4
		strand.material_override = coat
		strand.position = Vector3(randf_range(-0.25, 0.25), randf_range(-0.4, 0.5), randf_range(-0.25, 0.25))
		strand.rotation = Vector3(randf_range(-0.8, 0.8), randf() * TAU, randf_range(-0.8, 0.8))
		arc.add_child(strand)
	_arcs[i] = arc
	var pool := Pool.of(self)
	if pool:
		for k in 14:
			pool.piece(Pool.Kind.SPARK, at, Vector3(randf_range(-4, 4), randf_range(-1, 5), randf_range(-4, 4)), Color("9BE7FF"), randf_range(0.04, 0.09), randf_range(0.2, 0.45), 6.0, 0.3, 2.2)


func _arc_tick(delta: float) -> void:
	for i: int in _arcs.keys():
		var arc: Node3D = _arcs[i]
		if not is_instance_valid(arc):
			_arcs.erase(i)
			continue
		if not _shock.has(i):
			_clear_arc(i)
			continue
		arc.rotate_y(delta * 7.0)
		var lamp := arc.get_child(0) as OmniLight3D
		if lamp:
			lamp.light_energy = 2.4 + 2.2 * absf(sin(Time.get_ticks_msec() * 0.02))


func _clear_arc(i: int) -> void:
	if _arcs.has(i) and is_instance_valid(_arcs[i]):
		_arcs[i].queue_free()
	_arcs.erase(i)


func _shock_tick(delta: float) -> void:
	var gone: Array[int] = []
	for i: int in _shock.keys():
		_shock[i] = float(_shock[i]) - delta
		if float(_shock[i]) <= 0.0:
			gone.append(i)
	for i in gone:
		_shock.erase(i)
		_clear_arc(i)
	_shock_wait -= delta
	if _shock_wait > 0.0 or _player == null or line == null:
		return
	_shock_wait = SHOCK_EVERY
	for i: int in _shock.keys():
		if i < 0 or i >= line.poles.size():
			continue
		var pole: Dictionary = line.poles[i]
		var fallen: Vector3 = pole["fallen"]
		var live: Vector3 = line.to_global((pole["at"] as Vector3) + fallen * 3.2 + Vector3.UP * 0.4)
		if _player.global_position.distance_to(live) <= SHOCK_REACH and _player.has_method("take_damage"):
			_player.take_damage(SHOCK_BITE)
			WorldSfx.play_3d("impact_steel", live, -8.0, 22.0, 5.0)


func _ram(_delta: float) -> void:
	if line == null:
		return
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		var body := vehicle as CharacterBody3D
		if body == null or not body.is_inside_tree() or body.velocity.length() < RAM_SPEED:
			continue
		var ram: float = float(body.get("ram_power")) if body.get("ram_power") != null else 1.0
		var look := body.global_position + body.velocity * 0.08
		var local := line.to_local(look)
		var vel := line.to_local(body.global_position + body.velocity) - line.to_local(body.global_position)
		var i := line.pole_near(local, 2.8)
		if i < 0 or line.poles[i]["state"] != Network.State.STANDING:
			continue
		var toward: Vector3 = (line.poles[i]["at"] as Vector3) - local
		if toward.slide(Vector3.UP).dot(vel.slide(Vector3.UP)) <= 0.0:
			continue
		var wear := 55.0 + body.velocity.length() * 4.0 * ram
		line.damage_pole(i, wear, vel)
		body.velocity *= 0.7


func _downed_near(at: Vector3) -> int:
	if line == null or line.leaning == 0:
		return -1
	var local := line.to_local(at)
	var best := -1
	var reach := MEND_REACH
	for pole in line.poles:
		if pole["state"] != Network.State.LEANING:
			continue
		var gap := Vector2(pole["at"].x - local.x, pole["at"].z - local.z).length()
		if gap < reach:
			reach = gap
			best = pole["index"]
	return best


func _scrap() -> int:
	var trade: Variant = _world.get("trading") if _world else null
	return trade.within_reach().y if trade != null else 0


func _pay() -> bool:
	var trade: Variant = _world.get("trading") if _world else null
	return trade != null and trade.has_method("spend_scrap") and bool(trade.spend_scrap(MEND_SCRAP))
