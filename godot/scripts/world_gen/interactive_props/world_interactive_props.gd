extends Node3D
## The things in the open world that answer back: fuel barrels that blow up, pumps that fill
## up and mend a vehicle, and lamps whose glass can be shot out.
##
## Each player's own game keeps its own. That a drum went up or a lamp was shot out is told to
## the others through coop/shared_props.gd, and here such a drum only burns and booms.
## What a blast does to a zombie goes the same way as that player's shots, so whoever runs
## the zombies settles it.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Beat := preload("res://scripts/beat.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Station := preload("res://scripts/world_gen/interactive_props/gas_pump_station.gd")
const Desk := preload("res://scripts/coop/prop_desk.gd")
const Lamp := preload("res://scripts/world_gen/interactive_props/shootable_light.gd")
const Blast := preload("res://scripts/world_gen/interactive_props/prop_blast.gd")
const BlastWave := preload("res://scripts/blast_wave.gd")
const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const FX := preload("res://scripts/combat_fx.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const STREET := Meshes.Lamp.STREET
const FLOOD := Meshes.Lamp.FLOOD

## [pad, x, z, yaw]: metres from the pad's middle, and degrees with the front to +z at 0.
## Everything stands outdoors, on whatever ground or paving is there.
const BARRELS: Array[Array] = [
	# Beside the gas station, in the alley behind the hardware store, behind the diner.
	[&"main_street", -33.4, 53.8, 20.0], [&"main_street", -32.6, 54.2, 75.0], [&"main_street", -32.8, 53.3, 140.0],
	[&"main_street", -33.6, -44.6, 10.0], [&"main_street", -33.7, -45.5, 60.0],
	[&"main_street", 36.4, 34.6, -30.0],
	# Against the fuel depot's wall, between the hangars, behind the control tower.
	[&"airfield", 48.9, -63.6, 0.0], [&"airfield", 48.9, -64.6, 50.0], [&"airfield", 48.0, -64.1, 100.0],
	[&"airfield", -87.4, -46.0, 15.0], [&"airfield", -86.5, -46.3, 80.0],
	[&"airfield", 15.6, -62.0, 40.0],
	# On the quay by the crane, and in the upper yard among the containers.
	[&"kelp_bay_port", -27.0, 315.0, 0.0], [&"kelp_bay_port", -26.1, 315.3, 45.0], [&"kelp_bay_port", -26.7, 316.1, 90.0],
	[&"kelp_bay_port", 29.0, 88.0, 10.0], [&"kelp_bay_port", 29.8, 88.5, 65.0],
	# By the motel's fuel tank, and beside the trading post.
	[&"desert_rose_motel", -46.0, 36.2, 0.0], [&"desert_rose_motel", -45.2, 35.7, 70.0],
	[&"desert_rose_motel", 34.0, 33.0, 25.0],
	# Behind the camp store, close enough that one takes the others with it.
	[&"camp", 33.6, -20.4, 15.0], [&"camp", 34.4, -20.0, 70.0], [&"camp", 33.9, -21.2, 130.0],
]
## The plastic ones, written the same way: at the gas station, and in a corner of the farm's yard.
const PLASTIC_BARRELS: Array[Array] = [
	[&"main_street", -31.2, 55.6, 10.0], [&"main_street", -30.5, 55.0, 70.0],
	[&"main_street", 128.2, 97.4, 30.0], [&"main_street", 128.4, 96.7, 100.0],
]
## The same, then any pumps nearby that belong to the place itself: [x, z] of each.
const STATIONS: Array[Array] = [
	[&"main_street", -17.0, 54.3, 0.0, [[-16.0, 40.6], [-16.0, 45.4]]],
	[&"desert_rose_motel", -10.8, 27.0, 90.0, [[-19.6, 23.0], [-24.4, 23.0]]],
	[&"airfield", 40.0, -62.0, 90.0, [[71.4, -52.4]]],
	[&"kelp_bay_port", 27.0, 312.0, 0.0, []],
]
const LAMPS: Array[Array] = [
	[&"main_street", STREET, 14.6, -20.0, -90.0], [&"main_street", STREET, 13.4, -46.0, -90.0],
	[&"main_street", STREET, 15.6, 14.0, -90.0], [&"main_street", FLOOD, -34.6, 31.0, 45.0],
	[&"airfield", FLOOD, -123.0, -96.0, 90.0], [&"airfield", FLOOD, 83.0, -96.0, -90.0],
	[&"airfield", FLOOD, 30.0, -41.0, 180.0], [&"airfield", FLOOD, 4.0, -135.0, 0.0],
	[&"kelp_bay_port", FLOOD, 56.0, 92.0, 215.0], [&"kelp_bay_port", FLOOD, -32.0, 269.0, 0.0],
	[&"kelp_bay_port", FLOOD, -68.0, 326.0, 135.0],
	[&"desert_rose_motel", STREET, -34.0, -24.6, 180.0], [&"desert_rose_motel", FLOOD, -37.6, 14.0, 45.0],
	[&"desert_rose_motel", STREET, 14.0, 22.0, -90.0],
]

const BLAST_RADIUS := 6.0
const BLAST_DAMAGE := 8.0  # A walker has 3, a brute 13.
const BLAST_EDGE := 0.3  # What is left of that at the rim.
const BLAST_PUSH := 9.0
const BLAST_WEAR := 32.0  # Percent of the engine of a vehicle right beside it.
const BLAST_PLAYER := 42.0  # Of a player's 100, right beside it.
const BLAST_NOISE := 110.0  # Metres a boom carries, so a pack far off comes to look.
const BLAST_GLOW := 52.0
const BLAST_LIT := 7.0  # Seconds the fireball still draws them after the bang.
const CHAIN_DELAY := 0.15
const CHAIN_STEP := 0.05
const REAL_LIGHTS := 3
const REAL_REACH := 62.0
const LOOK_EVERY := 0.25
const LAMPS_EVERY := 0.25  # Repairs are counted down this often: they take minutes.
const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.1
const BLASTS := 4
const OFFER := "Refuel & Repair Vehicle"
const CAN_OFFER := "Fill Fuel Can"
const STOP := "Stop Pumping"
const DONE := "Vehicle Refueled & Repaired"
const CAN_DONE := "Fuel Can Filled"
const FILL_RATE := 28.0  # Percent of a tank a second.
const CAN_SECONDS := 1.15
const GLUG_EVERY := 0.36
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {"clank": [-6.0, 60.0, 8.0], "hiss": [-9.0, 30.0, 6.0], "boom": [2.0, 260.0, 22.0], "pump": [-4.0, 40.0, 8.0], "glug": [-7.0, 28.0, 6.0], "glass": [-3.0, 70.0, 9.0]}

var _beat := Beat.new(1.0 / 60.0)
var barrels: Array[Barrel] = []
var others: Array[Barrel] = []  # Whatever else goes up in a chain with them, kept by somebody else.
var stations: Array[Station] = []
var lamps: Array[Lamp] = []
var hud: LootHud
## Hurts a zombie as a shot of this player's would: hurt.call(zombie, amount, zone).
var hurt: Callable
## Both optional, and as in no_fake_props.gd: called with what broke, and with what is due to be whole.
var told: Callable
var held: Callable

var _zone: Node3D
var _player: CharacterBody3D
var _settle_wait := 0.0
var _solid_since: Dictionary[Node3D, int] = {}
var _look_wait := 0.0
var _lamp_wait := 0.0
var _loose := NearBy.new(SETTLE_RANGE, func(prop: Node3D) -> Vector3: return prop.spot)
var _puff_wait := 0.0
var _blasts: Array[Blast] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _clank_at := 0
## The pump and the vehicle that the key is for just now.
var _at_station: Station
var _at_vehicle: Node3D
var _took := -9  # The frame of the last press that was dealt with early.
## Vehicles already seen to on this visit. The key is theirs again until they drive off.
var _served: Dictionary[Node3D, bool] = {}
var _filling := false
var _fill_can := false
var _fill_left := 0.0
var _glug_wait := 0.0


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "InteractiveProps"
	_zone = zone
	_player = player


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "PropHud"
	for row in BARRELS + PLASTIC_BARRELS:
		var barrel := Barrel.new()
		barrel.setup(row[0], Places.stand([row[0], row[1], row[2]]), deg_to_rad(row[3]), row in PLASTIC_BARRELS)
		barrel.struck.connect(_on_barrel_struck)
		barrel.burst.connect(_on_barrel_burst)
		add_child(barrel)
		barrels.append(barrel)
	for row in STATIONS:
		var station := Station.new()
		var bays: Array[Vector3] = []
		for bay: Array in row[4]:
			bays.append(Places.stand([row[0], bay[0], bay[1]]))
		station.setup(row[0], Places.stand([row[0], row[1], row[2]]), deg_to_rad(row[3]), bays)
		add_child(station)
		stations.append(station)
	for row in LAMPS:
		var lamp := Lamp.new()
		lamp.setup(row[1], row[0], Places.stand([row[0], row[2], row[3]]), deg_to_rad(row[4]))
		lamp.shattered.connect(_on_lamp_shattered)
		add_child(lamp)
		lamps.append(lamp)
	for i in BLASTS:
		var blast := Blast.new()
		add_child(blast)
		_blasts.append(blast)
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for i in 8:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			add_child(voice)
			_voices.append(voice)
	_warm_up()


## Draw what only a blast or a broken lamp shows once, a few millimetres wide, so the first
## one does not wait for its shaders.
func _warm_up() -> void:
	var speck := QuadMesh.new()
	speck.size = Vector2(0.004, 0.004)
	for coat: Material in [Meshes.paint(), Meshes.scorch(), _blasts[0]._coats[0], Lamp._beam, Lamp._shine, Lamp._glass]:
		var shown := MeshInstance3D.new()
		shown.mesh = speck
		shown.material_override = coat
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.position = Places.camp() + Vector3.DOWN * 3.0
		shown.custom_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
		add_child(shown)


func _process(delta: float) -> void:
	delta = _beat.due(delta)
	if delta <= 0.0:
		return
	_puff_wait -= delta
	var puff := _puff_wait <= 0.0
	if puff:
		_puff_wait = 0.06
	for barrel in barrels:
		if barrel.dead:
			if puff and barrel.left > Barrel.RESPAWN_SECONDS - 9.0:
				_smoulder(barrel)
			barrel.left -= delta
			if barrel.left <= 0.0 and _is_clear(barrel) and not _is_held(barrel):
				barrel.respawn()
			continue
		if barrel.leaking <= 0.0 and barrel.fuse < 0.0:
			continue
		barrel.tick(delta)
		if puff and barrel.leaking > 0.0:
			_leak(barrel)
	_lamp_wait += delta
	if _lamp_wait >= LAMPS_EVERY:
		for lamp in lamps:
			if lamp.broken:
				lamp.left -= _lamp_wait
				if lamp.left <= 0.0 and not _is_held(lamp):
					lamp.mend()
					_look_wait = 0.0
		_lamp_wait = 0.0
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		refresh_lamps()


func _physics_process(delta: float) -> void:
	_settle_wait -= delta
	if _settle_wait <= 0.0:
		_settle_wait = SETTLE_EVERY
		_settle()
	if _filling:
		_pump(delta)


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for body: Node in find_children("*", "StaticBody3D", true, false):
		(body as Node3D).force_update_transform()


## A drum exactly here, in world metres. `others` hears its blast too: no_fake_props.gd.
func put_barrel(id: StringName, stand: Transform3D, plastic: bool, others: Node3D, into: Node3D = self) -> Barrel:
	var barrel := Barrel.new()
	barrel.setup(id, stand.origin, stand.basis.get_euler().y, plastic)
	barrel.struck.connect(_on_barrel_struck)
	barrel.burst.connect(_on_barrel_burst)
	barrel.burst.connect(func(gone: Node3D) -> void: others.blast(gone.aim_center(), BLAST_RADIUS))
	into.add_child(barrel)
	barrel.ground(stand.origin, stand.basis.y)
	barrels.append(barrel)
	return barrel


# Standing on the ground

## A prop is set down once the floor meant for it is there: the first time anyone is near.
func _settle() -> void:
	var here := to_local(_player.global_position)
	for prop: Node3D in _loose.of(barrels + stations + lamps, here):
		if prop.grounded or here.distance_to(prop.spot) > SETTLE_RANGE:
			continue
		if not _zone.is_solid(prop.spot.x, prop.spot.z):
			_solid_since.erase(prop)
			continue
		# The bodies of a place answer a ray only from the next step on.
		_solid_since[prop] = _solid_since.get(prop, 0) + 1
		if _solid_since[prop] < 2:
			continue
		var hit := floor_under(prop.spot)
		if not hit.is_empty():
			prop.ground(to_local(hit["position"]), hit["normal"])
			_solid_since.erase(prop)
			_look_wait = 0.0


## The fixed floor at a place in here. People, zombies, vehicles and `skip` do not count.
func floor_under(spot: Vector3, skip: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * 1.4), to_global(spot + Vector3.DOWN * 6.0), 1)
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		skip.append(hit["rid"])
	return {}


func _is_held(thing: Node3D) -> bool:
	return held.is_valid() and held.call(thing)


## Nobody is standing where a new barrel would go.
func _is_clear(barrel: Barrel) -> bool:
	var at := barrel.global_position
	var people: Array = [_player]
	var friends: Variant = get_parent().get("remotes")
	if friends is Dictionary:
		people.append_array(friends.values())
	for crowd: Array in [[people, 1.2], [get_tree().get_nodes_in_group("zombies"), 1.0], [get_tree().get_nodes_in_group("vehicles"), 3.4]]:
		for body: Variant in crowd[0]:
			if is_instance_valid(body) and body is Node3D and (body as Node3D).global_position.distance_to(at) < float(crowd[1]):
				return false
	return true


# Shots

## True for something of ours that the weapons can find.
func owns(node: Node) -> bool:
	return node is Barrel or node is Lamp


## A shot, bolt or blast of the player's landed on one of ours.
func strike(node: Node, amount: float, zone: int = 0) -> void:
	node.take_hit(amount, zone)


func _on_barrel_struck(barrel: Barrel, at: Vector3) -> void:
	var out := (at - barrel.aim_center()).slide(barrel.global_basis.y)
	out = out.normalized() if out.length() > 0.02 else Vector3.UP
	# A load of shot arrives all at once, and should ring once.
	var now := Time.get_ticks_msec()
	if now - _clank_at < 40:
		return
	_clank_at = now
	FX.burst(get_parent(), at + out * 0.03, out, "metal")
	_play("clank", at)
	if barrel.health > 0.0:
		_play("hiss", at)


## Vapour and a lick of flame from the hole.
func _leak(barrel: Barrel) -> void:
	var pool := Pool.of(get_parent())
	if pool == null:
		return
	var at := barrel.to_global(barrel.leak_at)
	var out := (at - barrel.aim_center()).slide(barrel.global_basis.y).normalized() + Vector3.UP * 0.35
	pool.smoke(at, out * randf_range(2.2, 3.4), Color("F4F1EA"), 0.09, 0.4, 0.42)
	pool.piece(Pool.Kind.SPARK, at, out * randf_range(2.0, 4.0) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), Color("FFC04A"), 0.012, 0.22, 9.0, 1.5)


func _smoulder(barrel: Barrel) -> void:
	if randf() > 0.3 or barrel.global_position.distance_to(_player.global_position) > 90.0:
		return
	var pool := Pool.of(get_parent())
	if pool:
		var side := Vector3(randf_range(-0.12, 0.12), 0.42, randf_range(-0.12, 0.12))
		pool.piece(Pool.Kind.PUFF, barrel.to_global(side), Vector3(randf_range(-0.2, 0.2), randf_range(1.0, 1.7), randf_range(-0.2, 0.2)), Color("4A423E") if randf() < 0.7 else Color("E2501A"), randf_range(0.09, 0.17), randf_range(0.7, 1.2), -0.5, 0.8)


func _blast_radius() -> float:
	return BLAST_RADIUS * SkillTrees.modifier("blast_radius_mult")


func _blast_damage() -> float:
	return BLAST_DAMAGE * SkillTrees.modifier("blast_damage_mult")


func _on_barrel_burst(barrel: Barrel) -> void:
	if told.is_valid():
		told.call(barrel, Desk.Kind.TANK if barrel.gas else Desk.Kind.DRUM, Desk.State.BROKEN)
	var at := barrel.aim_center()
	show_blast(at)
	WorldStimuli.crash(at, BLAST_NOISE, barrel)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 0.6, BLAST_GLOW, barrel)
	WorldStimuli.lure(barrel.get_instance_id(), at + Vector3.UP * 0.5, BLAST_GLOW, BLAST_LIT)
	_light_others(barrel, at)
	BlastWave.push(self, at, _blast_radius())
	_hurt_near(at)


## What everybody near sees and hears of it. What it does is settled by whoever set it off.
func show_blast(at: Vector3) -> void:
	var free: Blast = _blasts[0]
	for blast in _blasts:
		if not blast.busy:
			free = blast
			break
	_blasts.erase(free)
	_blasts.append(free)
	free.fire(at + Vector3.UP * 0.35, _blast_radius())
	_play("boom", at)
	_shake(at)


## Barrels close by go too, the nearest first.
func _light_others(from: Barrel, at: Vector3) -> void:
	var near: Array[Barrel] = []
	for barrel: Barrel in barrels + others:
		if barrel != from and barrel.grounded and not barrel.dead and barrel.fuse < 0.0 and barrel.aim_center().distance_to(at) <= _blast_radius():
			near.append(barrel)
	near.sort_custom(func(a: Barrel, b: Barrel) -> bool: return a.aim_center().distance_squared_to(at) < b.aim_center().distance_squared_to(at))
	for i in near.size():
		near[i].light(CHAIN_DELAY + CHAIN_STEP * i)


func _hurt_near(at: Vector3) -> void:
	for vehicle: Node in get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("aircraft"):
		var away: float = (vehicle as Node3D).global_position.distance_to(at)
		if away < _blast_radius() and vehicle.has_method("blast_hit"):
			vehicle.blast_hit(BLAST_WEAR * (1.0 - 0.7 * away / _blast_radius()), at)
		elif away < _blast_radius() and vehicle.has_method("apply_vehicle_damage"):
			vehicle.apply_vehicle_damage(BLAST_WEAR * (1.0 - 0.7 * away / _blast_radius()))
	var total := 0.0
	for zombie: Node in get_tree().get_nodes_in_group("zombies"):
		if zombie is not CharacterBody3D or zombie.get("dead") == true:
			continue
		var body := zombie as CharacterBody3D
		var gap := body.global_position + Vector3.UP * 0.6 - at
		if gap.length() > _blast_radius():
			continue
		var amount := _blast_damage() * lerpf(1.0, BLAST_EDGE, gap.length() / _blast_radius())
		zombie.set("hit_from", at)
		if zombie.get("replica") != true:
			var away := gap.slide(Vector3.UP)
			away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT
			body.velocity += (away + Vector3.UP * 0.35) * BLAST_PUSH * (1.0 - 0.6 * gap.length() / _blast_radius())
		if hurt.is_valid():
			if hurt.call(zombie, amount, Zombie.Zone.BLAST):
				total += amount
		elif zombie.has_method("take_hit"):
			zombie.take_hit(amount, Zombie.Zone.BLAST)
			total += amount
	if total > 0.0 and _player.has_method("_mark_hit"):
		_player._mark_hit(Zombie.Zone.BLAST, total, at)
	_hurt_player(at)


## The player, if they stand inside the blast.
func _hurt_player(at: Vector3) -> void:
	if not is_instance_valid(_player) or _player.get("dying") == true or float(_player.get("health")) <= 0.0:
		return
	var gap: Vector3 = _player.global_position + Vector3.UP * 0.6 - at
	if gap.length() > _blast_radius():
		return
	var share := lerpf(1.0, BLAST_EDGE, gap.length() / _blast_radius())
	if _player.has_method("note_attacker"):
		_player.note_attacker(at)
	if _player.has_method("take_damage"):
		_player.take_damage(BLAST_PLAYER * SkillTrees.modifier("blast_damage_mult") * share)
	if is_instance_valid(_player.get("ride_vehicle")):
		return
	if _player.has_method("shove"):
		var away := gap.slide(Vector3.UP)
		away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT
		_player.shove((away + Vector3.UP * 0.35) * BLAST_PUSH * (1.0 - 0.6 * gap.length() / _blast_radius()))


func _shake(at: Vector3) -> void:
	var gap := _player.global_position.distance_to(at)
	var rig: Variant = _player.get("camera_rig")
	if gap < 45.0 and is_instance_valid(rig) and rig.has_method("add_shake"):
		var kick := clampf(0.4 / maxf(gap, 8.0), 0.0, 0.045)
		rig.add_shake(kick, randf_range(-kick, kick) * 0.45, 7.0)


# Lamps

func _on_lamp_shattered(lamp: Lamp, at: Vector3, down: Vector3) -> void:
	if told.is_valid() and lamp in lamps:  # Those on the power poles go with their poles.
		told.call(lamp, Desk.Kind.LAMP, Desk.State.BROKEN)
	_look_wait = 0.0  # Another lamp may have the light this one had.
	_play("glass", at)
	var pool := Pool.of(get_parent())
	if pool == null:
		return
	if not HUD_PREFS.reduced_flashes():
		pool.piece(Pool.Kind.STAR, at, Vector3.ZERO, Color("FFF6D0"), 0.85, 0.14, 0.0, 1.0)
	for i in 34:
		pool.piece(Pool.Kind.SPARK, at, (down * 0.6 + _any_way()) * randf_range(2.5, 8.0), Color("FFF0B0") if i % 3 else Color("FFB62E"), 0.017, randf_range(0.35, 0.9), 10.5, 0.9, 1.6)
	for i in 26:
		pool.piece(Pool.Kind.CHIP, at + _any_way() * 0.18, (down * 0.5 + _any_way()) * randf_range(1.0, 3.4), Color("BFE6EE") if i % 2 else Color("FFF3CF"), randf_range(0.018, 0.045), randf_range(0.6, 1.0), 10.0, 0.5, 1.8)


static func _any_way() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)


## Bring every lamp up to the hour, and give real light to the few nearest.
func refresh_lamps() -> void:
	var power: float = _zone.atmosphere.get_light_trigger_factor()
	Lamp.power_up(power)
	Station.shine(power)
	var here := to_local(_player.global_position)
	var near: Array[Lamp] = []
	for lamp in lamps:
		if not lamp.broken and lamp.grounded and lamp.position.distance_to(here) < REAL_REACH:
			near.append(lamp)
	near.sort_custom(func(a: Lamp, b: Lamp) -> bool: return a.position.distance_squared_to(here) < b.position.distance_squared_to(here))
	near.resize(mini(near.size(), REAL_LIGHTS))
	for lamp in lamps:
		lamp.glow(power, lamp in near, 1.0 - smoothstep(REAL_REACH * 0.7, REAL_REACH, lamp.position.distance_to(here)))


# Pumps

## Every frame. `free` says that nothing else wants the key just now. True if the pump does.
func tick(free: bool, key: String, pressed: bool) -> bool:
	if Engine.get_process_frames() - _took < 2:
		# The press was already dealt with, before the vehicle could hear it.
		pressed = false
	if _filling:
		if pressed:
			_stop_fill()
		if _filling:
			hud.offer(key, STOP)
			hud.progress(_fill_share())
			return true
		hud.progress(-1.0)
		hud.offer("", "")
		return true
	_forget_served()
	_at_station = null
	_at_vehicle = null
	_fill_can = false
	if free:
		_find_work()
	var words := CAN_OFFER if _fill_can else OFFER
	hud.offer(key if _at_station else "", words)
	hud.progress(-1.0)
	if _at_station == null:
		return false
	if pressed:
		_begin_fill()
	return true


## A driver's own key gets them out. Beside a pump it fills up first, so this has to hear the
## key before the vehicle does; the world keeps this node last among its children for that.
func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_action_pressed("interact"):
		return
	if _filling:
		_stop_fill()
		_took = Engine.get_process_frames()
		get_viewport().set_input_as_handled()
		return
	if _at_station == null:
		return
	if not _fill_can and not is_instance_valid(_at_vehicle):
		return
	_begin_fill()
	_took = Engine.get_process_frames()
	get_viewport().set_input_as_handled()


func offered() -> String:
	return hud.offered()


## The hose is in hand.
func busy() -> bool:
	return _filling


func _find_work() -> void:
	var craft: Array[Node] = get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("aircraft")
	craft = craft.filter(func(each: Node) -> bool: return each.has_method("refuel") and each.has_method("seat_of"))
	for vehicle in craft:
		if vehicle.seat_of(_player) >= 0:
			# From the seat it is enough to stand at a pump.
			if not _served.has(vehicle) and Station.needs(vehicle):
				var at := to_local((vehicle as Node3D).global_position)
				var best := INF
				for station in stations:
					if station.serves(vehicle, at) and station.gap_to(at) < best:
						best = station.gap_to(at)
						_at_station = station
						_at_vehicle = vehicle
			return
	var look := Aim.new(_player)
	for station in stations:
		if station.gap_to(to_local(_player.global_position)) <= Station.WALK_REACH:
			for bay: Vector3 in [station.position] + station.bays:
				look.area(station, global_transform * Transform3D(station.basis, bay), Station.PUMP, Aim.REACH, station)
	if look.best == null:
		return
	var least := INF
	for vehicle in craft:
		var at := to_local((vehicle as Node3D).global_position)
		if not _served.has(vehicle) and Station.needs(vehicle) and look.best.serves(vehicle, at) and look.best.gap_to(at) < least:
			least = look.best.gap_to(at)
			_at_vehicle = vehicle
	if _at_vehicle == null:
		var pack: Variant = _pack()
		if pack == null or pack.room_for({"id": "fuel_can", "n": 1}) < 1:
			return
		_fill_can = true
	_at_station = look.take()


func _logistics() -> Variant:
	var world := get_parent()
	return world.get("logistics") if world else null


func _pack() -> Variant:
	var logistics: Variant = _logistics()
	return logistics.pack if logistics else null


func _begin_fill() -> void:
	if _at_station == null:
		return
	_filling = true
	_glug_wait = 0.0
	_play("pump", _pump_at() + Vector3.UP * 1.3)
	if _fill_can:
		_fill_left = CAN_SECONDS
		return
	if not is_instance_valid(_at_vehicle):
		_stop_fill()
		return
	_at_vehicle.repair_vehicle(100.0)
	if _at_vehicle.get("boost") != null:
		_at_vehicle.boost = 1.0
		_at_vehicle.boost_wait = 0.0
	if Station.is_tipped(_at_vehicle):
		var up: Vector3 = _at_vehicle.up_way()
		_at_vehicle.global_position += up * 0.6
		Boot.align_to_up(_at_vehicle, up)
		_at_vehicle.settle()
	if float(_at_vehicle.fuel) >= 99.0:
		_finish_fill()


func _pump(delta: float) -> void:
	if _at_station == null or not _at_station.grounded:
		_stop_fill()
		return
	if _fill_can:
		if _at_station.gap_to(to_local(_player.global_position)) > Station.WALK_REACH + 0.6:
			_stop_fill()
			return
		_fill_left -= delta
		_glug(delta)
		if _fill_left <= 0.0:
			_finish_fill()
		return
	if not is_instance_valid(_at_vehicle):
		_stop_fill()
		return
	var at := to_local((_at_vehicle as Node3D).global_position)
	if _at_station.gap_to(at) > Station.reach_for(_at_vehicle) + 2.5 or (_at_vehicle.velocity as Vector3).length() > Station.MOST_SPEED + 2.0:
		_stop_fill()
		return
	_at_vehicle.add_fuel(FILL_RATE * delta)
	_glug(delta)
	if float(_at_vehicle.fuel) >= 99.0:
		_finish_fill()


func _glug(delta: float) -> void:
	_glug_wait -= delta
	if _glug_wait > 0.0 or _at_station == null:
		return
	_glug_wait = GLUG_EVERY
	_play("glug", _pump_at() + Vector3.UP * 1.1)


## The pump of the station that is in use, in the scene.
func _pump_at() -> Vector3:
	return to_global(_at_station.nearest(to_local(_player.global_position)))


func _fill_share() -> float:
	if _fill_can:
		return 1.0 - clampf(_fill_left / CAN_SECONDS, 0.0, 1.0)
	if is_instance_valid(_at_vehicle):
		return clampf(float(_at_vehicle.fuel) / 100.0, 0.0, 1.0)
	return 0.0


func _finish_fill() -> void:
	if _fill_can:
		var logistics: Variant = _logistics()
		var pack: Variant = logistics.pack if logistics else null
		if pack and int(pack.add("fuel_can")) > 0:
			logistics._changed()
			hud.toast(CAN_DONE, Color("4ED8C8"))
	elif is_instance_valid(_at_vehicle):
		_at_vehicle.add_fuel(100.0)
		_served[_at_vehicle] = true
		hud.toast(DONE, Color("4ED8C8"))
	_filling = false
	_fill_can = false
	_at_station = null
	_at_vehicle = null
	hud.progress(-1.0)
	hud.offer("", "")


func _stop_fill() -> void:
	_filling = false
	_fill_can = false
	hud.progress(-1.0)
	hud.offer("", "")


func _forget_served() -> void:
	for vehicle: Variant in _served.keys():
		if not is_instance_valid(vehicle):
			_served.erase(vehicle)
			continue
		var at := to_local((vehicle as Node3D).global_position)
		var gone := stations.all(func(station: Station) -> bool: return station.gap_to(at) > Station.reach_for(vehicle) + 1.0)
		if gone or float(vehicle.fuel) < 92.0 or float(vehicle.health) < 99.0 or Station.is_tipped(vehicle):
			_served.erase(vehicle)


# Sound

func _play(cue: String, at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	var plan: Array = VOLUMES[cue]
	voice.stream = Sounds.cue(cue)
	voice.global_position = at
	voice.volume_db = plan[0]
	voice.max_distance = plan[1]
	voice.unit_size = plan[2]
	voice.pitch_scale = 1.0 if cue in ["pump", "glug"] else randf_range(0.93, 1.06)
	voice.play()
