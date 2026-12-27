extends Node3D
## Weapon blueprints in the open world. This holds what the player knows, has built and has
## fitted, lays the blueprints out in the world, and settles what the mods on a hand weapon do to
## whoever they land on. What the mods on a gun do is asked for by weapon_build.gd and player.gd.
##
## Each player's own game keeps its own blueprints. What a mod does to a zombie goes the same way
## as that player's blows, so whoever runs the zombies settles it, also online: the fire and the
## bleeding are small hits, and a shock lands as the kind of blow that stops but does not shove.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Save := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const Sounds := preload("res://scripts/weapon_mods/weapon_mod_sounds.gd")
const Meshes := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Blueprint := preload("res://scripts/weapon_mods/blueprint_pickup.gd")
const Hud := preload("res://scripts/weapon_mods/weapon_mod_hud.gd")
const Spark := preload("res://scripts/weapon_mods/spark_arc.gd")
const RailSwitch := preload("res://scripts/weapon_mods/rail_switch.gd")
const CrateMeshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Melee := preload("res://scripts/melee.gd")

signal changed

## One place for each blueprint: by the lockers, at the supplies, and inside the Mesa Radio
## Bunker. [pad, x, z, blueprint], or [clan base, x, z in its yard, blueprint].
const FINDS: Array[Array] = [
	[&"main_street", -18.4, -13.2, Registry.CAN],
	[&"timber_lodge", -16.6, -5.2, Registry.BARBS],
	[&"desert_rose_motel", 15.8, 11.8, Registry.TORCH],
	[&"kelp_bay_port", 18.2, 16.4, Registry.DRUM],
	[&"fire_lookout", 11.9, -5.4, Registry.OPTIC],
	[&"mesa_bunker", 2.2, -4.0, Registry.COIL],
]
const LAID_WITHIN := 70.0
const LOOK_EVERY := 0.15
const TAKE_WITHIN := 1.25

## The chance of a blueprint nobody has yet, out of a container that is searched.
const ODDS := {"locker": 0.14, "toolbox": 0.08, "dumpster": 0.03, "supply": 0.10}

const BITE := 0.5  # Seconds between two bites of a fire or a wound.
const BURN := {"for": 3.0, "bite": 0.24}
const BLEED := {"for": 5.0, "bite": 0.13}
const SHOCK_HURT := 0.15
const SHOCK_AGAIN := 2.0  # Seconds before the same one can be shocked again.
const ZAP_NOISE := 16.0
const SNAG_AFTER := 0.75  # A barbed smash tears free this much later, and stops them again.
const SNAG_HURT := 0.10
const FX_WITHIN := 90.0
const RAIL_KEY := KEY_BRACKETLEFT  # O opens the skill tree.

var unlocked: Array[String] = []
var crafted: Dictionary = {}  # weapon -> [id]
var equipped: Dictionary = {}  # weapon -> [id]
var pickups: Array[Blueprint] = []
var hud: Hud
var dice := RandomNumberGenerator.new()

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _laid: Dictionary[String, bool] = {}
var _open_crates: Dictionary[Node3D, bool] = {}
var _look_wait := 0.0
var _burning: Dictionary[int, Array] = {}  # zombie -> [seconds left, seconds to the next bite]
var _bleeding: Dictionary[int, Array] = {}
var _shocked: Dictionary[int, float] = {}
var _snagged: Dictionary[int, float] = {}
var _sparks: Array[Spark] = []


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(world, zone, player)
	return made


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "WeaponMods"
	_world = world
	_zone = zone
	_player = player
	dice.randomize()


func _ready() -> void:
	add_to_group("weapon_mods")
	global_transform = _zone.global_transform
	for i in 3:
		var spark := Spark.new()
		add_child(spark)
		_sparks.append(spark)
	hud = Hud.new()
	hud.setup(_player)
	add_child(hud)
	_player.landed.connect(_on_landed)
	var fake: Variant = _world.get("no_fake")
	if is_instance_valid(fake):
		for box: Searchable in fake.containers:
			box.searched.connect(_on_searched)
	var rooms := _world.get_node_or_null(^"PoiInteriors")
	if rooms:
		for box: Searchable in rooms.boxes():
			box.searched.connect(_on_searched)
	restore()


func _exit_tree() -> void:
	RailSwitch.on = true
	# The mods stay in the open world.
	if is_same(Registry.fitted, equipped):
		Registry.fitted = {}
		WeaponBuild.mods_changed()


# What the player has

func knows(id: String) -> bool:
	return id in unlocked


func built(kind: String, id: String) -> bool:
	return id in crafted.get(kind, [])


func is_fitted(kind: String, id: String) -> bool:
	return id in equipped.get(kind, [])


## Learn a blueprint. False if it is known already.
func unlock(id: String) -> bool:
	if not Registry.is_one(id) or knows(id):
		return false
	unlocked.append(id)
	_settle()
	return true


## Whether there is a purse with this much Cash and Scrap in it.
func can_pay(price: Array) -> bool:
	var purse: Variant = _world.get("trading")
	return is_instance_valid(purse) and purse.cash >= int(price[0]) and purse.scrap >= int(price[1])


func wallet() -> Array[int]:
	var purse: Variant = _world.get("trading")
	return [int(purse.cash), int(purse.scrap)] if is_instance_valid(purse) else [0, 0]


## Both or neither.
func _pay(price: Array) -> bool:
	return can_pay(price) and _world.trading.spend_cash(int(price[0])) and _world.trading.spend_scrap(int(price[1]))


func buy(id: String) -> bool:
	if not Registry.is_one(id) or knows(id) or not _pay(Registry.SPECS[id]["price"]):
		return false
	Sounds.play("unroll", _player.global_position)
	return unlock(id)


## Build one for this weapon and bolt it on.
func craft(kind: String, id: String) -> bool:
	if not knows(id) or built(kind, id) or not Registry.fits(kind, id) or not _pay(Registry.SPECS[id]["craft"]):
		return false
	if not crafted.has(kind):
		crafted[kind] = [] as Array[String]
	crafted[kind].append(id)
	Sounds.play("build", _player.global_position)
	return fit(kind, id)


## A part that somebody else has built and been paid for, bolted straight on.
func grant_built(kind: String, id: String) -> bool:
	if built(kind, id) or not Registry.fits(kind, id):
		return false
	if not crafted.has(kind):
		crafted[kind] = [] as Array[String]
	crafted[kind].append(id)
	Sounds.play("build", _player.global_position)
	return fit(kind, id)


## Whether the weapon in hand carries a laser or a light.
func has_rail_device() -> bool:
	var side := WeaponBuild.worn_id(String(_player.weapon), "side")
	return side != "" and side != "none"


func switch_rail(state: bool) -> void:
	RailSwitch.throw(get_tree(), _player, state)


## [ on the keyboard. On a controller the D-pad button of the flashlight switches the lights on
## the weapon along with it.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not has_rail_device():
		return
	var kit := _player.get_node_or_null(^"TacticalFlashlight") as TacticalFlashlight
	if kit == null or not kit.can_use():
		return
	if event is InputEventKey and event.physical_keycode == RAIL_KEY and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		switch_rail(not RailSwitch.on)
		if not WorldSfx.silent:
			kit._voice.stream = kit._click_on if RailSwitch.on else kit._click_off
			kit._voice.play()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_DPAD_RIGHT and not Input.is_action_pressed("weapon_aim"):
		switch_rail(not kit.on)  # The flashlight itself is about to be turned.


## Bolt on something that has been built. Whatever is in its place comes off.
func fit(kind: String, id: String) -> bool:
	if not built(kind, id) or is_fitted(kind, id):
		return false
	var worn: Array[String] = []
	for other: String in equipped.get(kind, []):
		if not Registry.clash(id, other):
			worn.append(other)
	worn.append(id)
	_wear(kind, worn)
	return true


func take_off(kind: String, id: String) -> bool:
	if not is_fitted(kind, id):
		return false
	var worn: Array[String] = []
	for other: String in equipped[kind]:
		if other != id:
			worn.append(other)
	_wear(kind, worn)
	return true


func _wear(kind: String, worn: Array[String]) -> void:
	if worn.is_empty():
		equipped.erase(kind)
	else:
		equipped[kind] = worn
	var bag: Dictionary = _player._ammo.get(kind, {})
	var had: float = bag.get("mag", 0)
	_settle()
	# Rounds that a smaller magazine has no room for go back into the pocket.
	if not bag.is_empty() and had > float(_player._ammo[kind]["mag"]):
		_player._ammo[kind]["reserve"] += int(had - float(_player._ammo[kind]["mag"]))


func _settle() -> void:
	save()
	_show()


func _show() -> void:
	Registry.fitted = equipped
	WeaponBuild.mods_changed()
	changed.emit()


func save() -> bool:
	return Save.write(Save.owner_key(), unlocked, crafted, equipped)


func restore() -> void:
	var kept := Save.read(Save.owner_key())
	unlocked = kept["unlocked"]
	crafted = kept["crafted"]
	equipped = kept["equipped"]
	_show()


# Blueprints in the world

## Where one of them lies, in this node's space, before the floor under it is known.
func find_at(row: Array) -> Vector3:
	var clans: Variant = _world.get("clan_bases")
	if is_instance_valid(clans):
		for base: Dictionary in clans.bases:
			if base["id"] == row[0]:
				return base["frame"] * Vector3(row[1], 0.12, row[2])
	return Places.stand(row)


func _lay_out() -> void:
	var here := to_local(_player.global_position)
	for row in FINDS:
		var id: String = row[3]
		if _laid.has(id) or knows(id):
			continue
		var at := find_at(row)
		if here.distance_to(at) > LAID_WITHIN or not _zone.is_solid(at.x, at.z):
			continue
		var ground := _floor(at)
		if ground.is_finite():
			_laid[id] = true
			_put(id, ground, ground)


## Both places are in this node's space, and `to` is on the floor.
func _put(id: String, from: Vector3, to: Vector3) -> Blueprint:
	var pickup := Blueprint.new()
	add_child(pickup)
	pickup.setup(id, from, to)
	pickups.append(pickup)
	return pickup


## The floor under a place, or INF. Whatever can walk or drive off is not floor.
func _floor(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(to_global(at + Vector3.UP * 1.4), to_global(at + Vector3.DOWN * 5.0), 1)
	var skip: Array[RID] = [_player.get_rid()]
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		if hit["collider"] is StaticBody3D:
			return to_local(hit["position"])
		skip.append(hit["rid"])
	return Vector3.INF


## A blueprint that is neither known nor lying about, or "" when the dice say no.
func roll(source: String) -> String:
	var left := Registry.ORDER.filter(func(id: String) -> bool:
		return not knows(id) and not pickups.any(func(lying: Variant) -> bool: return is_instance_valid(lying) and lying.id == id))
	if left.is_empty() or dice.randf() >= float(ODDS.get(source, 0.0)):
		return ""
	return left[dice.randi() % left.size()]


func _on_searched(box: Searchable) -> void:
	var id := roll(["locker", "toolbox", "dumpster"][box.kind])
	if id != "":
		var out := Searchable.SIZES[box.kind].z * 0.5 + 0.8
		_drop(id, box.to_global(Searchable.MOUTHS[box.kind]), box.global_transform * Vector3(-0.7, 0.3, out))


func _watch_crates() -> void:
	var loot: Variant = _world.get("loot")
	if not is_instance_valid(loot):
		return
	for crate: Node3D in loot.crates:
		if not crate.is_open:
			_open_crates.erase(crate)
		elif not _open_crates.has(crate):
			_open_crates[crate] = true
			var id := roll("supply") if crate.kind == CrateMeshes.Kind.SUPPLY else ""
			if id != "":
				_drop(id, loot.to_global(crate.mouth()), crate.global_transform * Vector3(-0.8, 0.3, 1.2))


## Both places are the scene's.
func _drop(id: String, from: Vector3, to: Vector3) -> Blueprint:
	var ground := _floor(to_local(to))
	return _put(id, to_local(from), ground if ground.is_finite() else to_local(to))


func _collect() -> void:
	pickups = pickups.filter(func(old: Variant) -> bool: return is_instance_valid(old) and not old.is_queued_for_deletion())
	for pickup in pickups:
		if knows(pickup.id):
			pickup.queue_free()
			continue
		var gap := pickup.global_position - _player.global_position
		if _player.dying or not _player.is_physics_processing() or not pickup.is_ready() or Vector2(gap.x, gap.z).length() > TAKE_WITHIN or absf(gap.y) > 1.8:
			continue
		unlock(pickup.id)
		hud.found(pickup.id)
		Sounds.play("unroll", _player.global_position)
		pickup.queue_free()


# What the mods on a hand weapon do

func _on_landed(node: Node, _zone_hit: int, how: int, with: String) -> void:
	var kind := String(_player.weapon)
	if with != "" or not Weapons.is_melee(kind) or node is not Zombie:
		return
	for id: String in equipped.get(kind, []):
		match id:
			Registry.COIL:
				_shock(node)
			Registry.TORCH:
				_ignite(node)
			Registry.BARBS:
				_tear(node, how)


func _shock(zombie: Node3D) -> void:
	var id := zombie.get_instance_id()
	if _shocked.has(id):
		return
	_shocked[id] = SHOCK_AGAIN
	var at: Vector3 = zombie.aim_center()
	_spark_at(zombie.global_position, at)
	Sounds.play("zap", at)
	WorldStimuli.crash(at, ZAP_NOISE, self)
	_stop(zombie, SHOCK_HURT)


func _ignite(zombie: Node3D) -> void:
	var id := zombie.get_instance_id()
	if not _burning.has(id):
		Sounds.play("ignite", zombie.aim_center())
	_lick(zombie, 12)
	if not zombie.dead:
		_burning[id] = [BURN["for"], BITE]


func _tear(zombie: Node3D, how: int) -> void:
	var id := zombie.get_instance_id()
	Sounds.play("tear", zombie.aim_center())
	_drip(zombie, 8)
	if zombie.dead:
		return
	# Hitting an open wound keeps it open. It does not bleed any faster.
	_bleeding[id] = [BLEED["for"], float(_bleeding[id][1]) if _bleeding.has(id) else BITE]
	if how == Melee.How.SMASH:
		_snagged[id] = SNAG_AFTER


## Stop someone in their tracks without shoving them.
func _stop(zombie: Node3D, amount: float) -> void:
	if not zombie.dead:
		_hurt(zombie, amount, Zombie.Zone.MELEE, Melee.How.SLAM)


## The same road as this player's blows.
func _hurt(zombie: Node, amount: float, zone: int, how := Melee.How.SWING) -> void:
	zombie.hit_by = _player.weapon
	zombie.struck_how = how  # Naming the weapon starts this over, so it comes second.
	if _player.match_hit.is_valid():
		_player.match_hit.call(zombie, amount, zone)
	else:
		zombie.take_hit(amount, zone)


func is_burning(zombie: Node) -> bool:
	return _burning.has(zombie.get_instance_id())


func is_bleeding(zombie: Node) -> bool:
	return _bleeding.has(zombie.get_instance_id())


## Whoever this is, if they are still on their feet.
func _alive(id: int) -> CharacterBody3D:
	var zombie := instance_from_id(id) as CharacterBody3D
	return zombie if zombie and zombie.get("dead") != true and not zombie.is_queued_for_deletion() else null


func _tick_wounds(rows: Dictionary[int, Array], plan: Dictionary, delta: float, show: Callable) -> void:
	for id: int in rows.keys():
		var zombie := _alive(id)
		if zombie == null:
			rows.erase(id)
			continue
		var row: Array = rows[id]
		row[0] -= delta
		row[1] -= delta
		if row[1] <= 0.0:
			row[1] += BITE
			show.call(zombie, 6)
			# This is no blow: it does not push, whatever is in hand.
			var pace := zombie.velocity
			_hurt(zombie, plan["bite"], Zombie.Zone.BODY)
			if _alive(id):
				zombie.velocity = pace
		if row[0] <= 0.0:
			rows.erase(id)


func _tick_stops(delta: float) -> void:
	for id: int in _shocked.keys():
		_shocked[id] -= delta
		if _shocked[id] <= 0.0:
			_shocked.erase(id)
	for id: int in _snagged.keys():
		_snagged[id] -= delta
		if _snagged[id] <= 0.0:
			_snagged.erase(id)
			var zombie := _alive(id)
			if zombie:
				_drip(zombie, 8)
				_stop(zombie, SNAG_HURT)


# What it looks like

func _pool_near(zombie: Node3D) -> Node3D:
	return Pool.of(_world) if zombie.global_position.distance_to(_player.global_position) < FX_WITHIN else null


func _spark_at(feet: Vector3, middle: Vector3) -> void:
	var spark: Spark = _sparks.pop_front()
	_sparks.append(spark)
	spark.fire(feet)
	var pool: Node3D = Pool.of(_world)
	if pool:
		for i in 18:
			var way := Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized()
			pool.piece(Pool.Kind.SPARK, middle + way * 0.2, way * randf_range(2.0, 6.0), WorldGrade.hot(Meshes.CYAN, 1.35), randf_range(0.010, 0.020), randf_range(0.15, 0.4), 9.0, 1.0, 3.0)


func _lick(zombie: Node3D, count: int) -> void:
	var pool := _pool_near(zombie)
	if pool == null:
		return
	for i in count:
		var at := zombie.global_position + Vector3(randf_range(-0.25, 0.25), randf_range(0.4, 1.6), randf_range(-0.25, 0.25))
		pool.piece(Pool.Kind.PUFF, at, Vector3(randf_range(-0.3, 0.3), randf_range(0.8, 1.7), randf_range(-0.3, 0.3)), WorldGrade.hot([Color("FFC23D"), Color("FF8A22"), Color("E2501A")][i % 3]), randf_range(0.08, 0.17), randf_range(0.3, 0.55), -1.8, 1.5)


func _drip(zombie: Node3D, count: int) -> void:
	var pool := _pool_near(zombie)
	if pool == null:
		return
	for i in count:
		var at: Vector3 = zombie.aim_center() + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.25), randf_range(-0.2, 0.2))
		pool.piece(Pool.Kind.CHIP, at, Vector3(randf_range(-0.7, 0.7), randf_range(-0.2, 1.0), randf_range(-0.7, 0.7)), Color("8E1414"), randf_range(0.012, 0.026), randf_range(0.4, 0.8), 10.0, 0.5, 1.6)


func _process(delta: float) -> void:
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_watch_crates()
		_collect()


func _physics_process(delta: float) -> void:
	_tick_wounds(_burning, BURN, delta, _lick)
	_tick_wounds(_bleeding, BLEED, delta, _drip)
	_tick_stops(delta)
	# The floor can only be asked for here.
	if Engine.get_physics_frames() % 15 == 0:
		_lay_out()
