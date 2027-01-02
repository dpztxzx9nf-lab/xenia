extends Node3D
## What makes the open world's places answer back: doors that swing and can be broken down,
## boarded doors that have to be pried, windows that shatter, wooden fences that splinter, and
## lockers, crates, shipping containers and the like to search.
##
## Each player's own game keeps its own doors, glass and fences, and coop/shared_props.gd does to
## them what was done to them in another. What there is to search is everybody's, see
## stock/stock_keeper.gd.
##
## Whatever can be broken is in the group "breakable" while it stands. player.gd tells it of
## shots, swings and rockets, zombie.gd bashes it, and this node looks after vehicles, blasts,
## sound, noise and debris.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const BasePart := preload("res://scripts/player_bases/base_part.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Desk := preload("res://scripts/coop/prop_desk.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Boarded := preload("res://scripts/world_gen/no_fake_props/boarded_door.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const KitBox := preload("res://scripts/world_gen/no_fake_props/kit_container.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const SimBox := preload("res://scripts/world_gen/simready/simready_container.gd")
const Breakable := preload("res://scripts/world_gen/simready/simready_breakable.gd")
const Loose := preload("res://scripts/world_gen/simready/simready_loose.gd")
const Models := preload("res://scripts/world_gen/simready/simready_models.gd")
const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Sounds := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.1
const MEND_EVERY := 0.25  # Repairs are counted down this often: they take minutes.
const BUILD_EACH := 6  # Doors and panes made in one step, so a place never costs a slow frame.
const DOOR_WIDE := 25.0  # Metres, squared. Nobody further off than this is at that door.
const RAM_SPEED := 3.0
const RAM_KEEPS := {"fence": 0.93, "door": 0.86, "glass": 0.96, "furniture": 0.95}
## How fast the pieces of a pane or a fence leave, by what broke it. A vehicle's go at a share of
## its own speed instead.
const THROWN := {&"shot": 3.6, &"melee": 3.0, &"bite": 2.2, &"blast": 10.0}
const RAM_THROW := 0.62
const RAM_MOST := 13.0
const NOISE := {"glass": 38.0, "splinter": 32.0, "door_bash": 24.0, "door_burst": 38.0}
## Broken things are put back after this long, and only while nobody is near to see it.
const MEND_SECONDS := 300.0
const MEND_CLEAR := 60.0
const STEEL_PADS: Array[StringName] = [&"airfield", &"kelp_bay_port"]
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"door_open": [-9.0, 30.0, 6.0], "door_shut": [-6.0, 40.0, 7.0], "door_bash": [-3.0, 60.0, 9.0], "door_burst": [0.0, 90.0, 12.0],
	"glass": [-1.0, 90.0, 11.0], "splinter": [-1.0, 90.0, 11.0], "knock": [-6.0, 45.0, 7.0],
	"locker": [-6.0, 32.0, 7.0], "toolbox": [-8.0, 26.0, 6.0], "dumpster": [-4.0, 44.0, 8.0],
	"flap": [-9.0, 22.0, 5.0], "switch": [-9.0, 18.0, 5.0], "bulb": [-3.0, 60.0, 9.0],
}
## What comes out of each kind of container, as [pickup, weight].
const FINDS: Array[Array] = [
	[[Pickup.Kind.MEDKIT, 4], [Pickup.Kind.AMMO, 4], [Pickup.Kind.ARMOR, 2]],
	[[Pickup.Kind.AMMO, 6], [Pickup.Kind.ARMOR, 4]],
	[[Pickup.Kind.AMMO, 5], [Pickup.Kind.MEDKIT, 3], [Pickup.Kind.ARMOR, 2]],
]
## How often a weapon lies in there too, and the table of loot_rarity.gd it is rolled from.
const GUN_CHANCE: Array[float] = [0.3, 0.1, 0.22]
## What the kits leave about in heaps often has nothing in it, by the odds that it does.
const SPARE: Dictionary[StringName, float] = {&"crate": 0.45, &"shipping": 0.75, &"ice_chest": 0.6, &"tent": 0.8, &"mailbox": 0.4, &"toolbox": 1.0, &"wheelie_bin": 0.55, &"rain_barrel": 0.5}
const GUN_TABLE: Array[String] = ["poi_crate", "poi_crate", "wreck"]

var doors: Array[Door] = []
var boarded: Array[Boarded] = []
var panes: Array[Pane] = []
var fences: Array[Fence] = []
var containers: Array[Searchable] = []
## Pallets, tables, buckets and sofas: simready_breakable.gd and simready_loose.gd.
var furniture: Array[Node3D] = []
var debris: Debris
var hud: LootHud
## Where what comes out of a container goes, so it is picked up like anything else.
var loot: LootCrates
## The keeper of the fuel drums, world_interactive_props.gd.
var props: Node3D
## Its own dice, so a check can ask for the same find twice.
var dice := RandomNumberGenerator.new()
## Optional. Called with every door that opens or shuts and everything that breaks, what kind of
## thing it is and how it is now, both as in coop/prop_desk.gd.
var told: Callable
## Optional. Called with something broken whose time is up. True if it has to stay broken.
var held: Callable
var quiet := false  # It was so before anybody came: no sound, no splinters.

var _zone: Node3D
var _player: CharacterBody3D
var _settle_wait := 0.0
var _loose := [NearBy.new(SETTLE_RANGE, _spot_of), NearBy.new(SETTLE_RANGE, _spot_of), NearBy.new(SETTLE_RANGE, _spot_of)]
var _hand := [NearBy.new(8.0), NearBy.new(8.0), NearBy.new(8.0)]  # Doors, boarded doors, containers.
var _mend_wait := 0.0
var _crowd_doors := NearBy.new(SETTLE_RANGE)
var _rammed: Dictionary = {}  # Each fast vehicle -> what there is to run down around it.
var _solid_since: Dictionary[Node3D, int] = {}
var _built: Dictionary[StringName, int] = {}  # How many openings of each place are done.
var _hung: Dictionary[StringName, bool] = {}  # The places whose crates and drums stand.
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _offered: Node3D  # What the prompt was for on the last frame.


func setup(zone: Node3D, player: CharacterBody3D, crates: LootCrates) -> void:
	name = "NoFakeProps"
	add_to_group(&"lock_keepers")
	_zone = zone
	_player = player
	loot = crates
	dice.randomize()


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "NoFakeHud"
	debris = Debris.new()
	debris.name = "Debris"
	add_child(debris)
	for row in Spots.FENCES:
		var pad: Dictionary = _zone.field.poi(Spots.BUILDINGS[row[0]][0])
		for part in Spots.lengths(row):
			put_fence(pad["id"], row[1], row[2], _stand(pad, part[0]), _stand(pad, part[1]), part[2])
	for row in Spots.CONTAINERS:
		var pad: Dictionary = _zone.field.poi(Spots.BUILDINGS[row[0]][0])
		var container := Searchable.new()
		container.setup(row[1], pad["id"], _stand(pad, Spots.from_pad(row[0], row[2], row[3])) + Vector3.UP * (row[5] as float), Spots.yaw_of(row[0], row[4]), row[6])
		add_child(container)
		containers.append(container)
	for row in Spots.SIMREADY:
		var pad: Dictionary = _zone.field.poi(Spots.BUILDINGS[row[0]][0])
		put_simready(row[1], pad["id"], _stand(pad, Spots.from_pad(row[0], row[2], row[3])) + Vector3.UP * (row[5] as float), Spots.yaw_of(row[0], row[4]))
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for i in 8:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			add_child(voice)
			_voices.append(voice)
	_warm_up()
	_raise_openings(10000)
	_hang_near()


static func _stand(pad: Dictionary, spot: Vector2) -> Vector3:
	return Places.stand([pad["id"], spot.x, spot.y])


## Draw every coat once, a few millimetres wide, so the first break does not wait for shaders.
func _warm_up() -> void:
	var speck := QuadMesh.new()
	speck.size = Vector2(0.004, 0.004)
	var coats: Array[Material] = [Meshes.wood(), Meshes.metal(), Meshes.glass(), Debris._coat(P.TIMBER, false), Debris._coat(Color(P.PANE_LIGHT, 0.55), true)]
	for coat: Material in coats + Models.coats():
		var shown := MeshInstance3D.new()
		shown.mesh = speck
		shown.material_override = coat
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.position = Places.camp() + Vector3.DOWN * 3.0
		shown.custom_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
		add_child(shown)


func _process(delta: float) -> void:
	_mend_wait += delta
	if _mend_wait < MEND_EVERY:
		return
	delta = _mend_wait
	_mend_wait = 0.0
	for thing: Node3D in broken():
		thing.left -= delta
		if thing.left <= 0.0:
			if may_mend(thing):
				thing.mend()
			else:
				thing.left = 5.0


func broken() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for door in doors:
		if door.state == Door.State.BROKEN:
			found.append(door)
	for door in boarded:
		if not door.sealed:
			found.append(door)
	for pane in panes:
		if pane.broken:
			found.append(pane)
	for fence in fences:
		if fence.broken:
			found.append(fence)
	for thing in furniture:
		if thing.broken:
			found.append(thing)
	return found


func _physics_process(delta: float) -> void:
	_settle_wait -= delta
	if _settle_wait <= 0.0:
		_settle_wait = SETTLE_EVERY
		_raise_openings(BUILD_EACH)
		_hang_near()
		_settle()
		_mind_doors()
	_ram(delta)


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for list: Array in [doors, boarded, panes, fences, containers, furniture]:
		for body: Node3D in list:
			body.force_update_transform()


# Putting it all up

## One length of fence between two places in here. It is set down when anyone comes near.
func put_fence(id: StringName, style: StringName, paint: Color, from: Vector3, to: Vector3, last: bool, into: Node3D = self) -> Fence:
	var fence := Fence.new()
	fence.setup(id, style, paint, from, to, last)
	fence.knocked.connect(func(_fence: Fence, at: Vector3) -> void: _play("knock", at))
	fence.splintered.connect(_on_fence_splintered)
	into.add_child(fence)
	fences.append(fence)
	return fence


## One SimReady prop of the kinds that belong here, at a place in here. It is set down on the
## floor under that place when anyone comes near.
func put_simready(what: StringName, id: StringName, at: Vector3, facing: float) -> Node3D:
	if SimBox.STYLES.has(what):
		var box := SimBox.new()
		box.furnish(what, id, at, facing)
		add_child(box)
		containers.append(box)
		return box
	var thing: Node3D
	if Breakable.PLANS.has(what):
		var wood := Breakable.new()
		wood.setup(what, id, at, facing)
		wood.splintered.connect(_on_furniture_splintered)
		wood.knocked.connect(func(_wood: Node3D, where: Vector3) -> void: _play("knock", where))
		thing = wood
	else:
		var solid := Loose.new()
		solid.setup(what, id, at, facing)
		solid.knocked.connect(_on_furniture_knocked)
		solid.shed.connect(_on_cushion_shed)
		thing = solid
	add_child(thing)
	furniture.append(thing)
	return thing


## Hang a door in every doorway and glaze every window of the places that are near.
func _raise_openings(most: int) -> void:
	var here := to_local(_player.global_position)
	var ready: Dictionary = _zone.pois.openings
	for id: StringName in ready:
		var rows: Array = ready[id]
		var done: int = _built.get(id, 0)
		if done >= rows.size() or _zone.pois.distance_to(id, here.x, here.z) > SETTLE_RANGE:
			continue
		var pad: Dictionary = _zone.field.poi(id)
		var base := Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
		while done < rows.size() and most > 0:
			var row: Dictionary = rows[done]
			done += 1
			if row["kind"] == &"ajar" or row["kind"] == &"sealed" and not row.get("live", false):
				continue  # Motel rooms and the fog-signal hut keep their kit seals.
			most -= 1
			fit(id, row, base, done)
		_built[id] = done


## What a kit left to stand about in the places that are near, a place at a time.
func _hang_near() -> void:
	var here := to_local(_player.global_position)
	var ready: Dictionary = _zone.pois.live
	for id: StringName in ready:
		if _hung.has(id) or _zone.pois.distance_to(id, here.x, here.z) > SETTLE_RANGE:
			continue
		_hung[id] = true
		var pad: Dictionary = _zone.field.poi(id)
		for row: Dictionary in ready[id]:
			hang(id, row, Vector3(pad["x"], pad["height"], pad["z"]))


## Everything that one kit left to stand about. `at` is where its middle is in here.
func hang_all(id: StringName, b: PoiBuilder, at: Vector3) -> Array[Node3D]:
	var made: Array[Node3D] = []
	for row in b.live:
		made.append(hang(id, row, at))
	return made


## One of them, exactly where the kit wants it: one crate may stand on another.
func hang(id: StringName, row: Dictionary, at: Vector3) -> Node3D:
	return put_at(id, row["kind"], Transform3D(Basis.IDENTITY, at) * (row["xf"] as Transform3D), row.get("tint", P.RED))


func put_at(id: StringName, kind: StringName, stand: Transform3D, tint := P.RED, into: Node3D = self) -> Node3D:
	var facing := stand.basis.get_euler().y
	if kind == &"drum":
		return props.put_barrel(id, stand, false, self, into)
	var box: Searchable
	if KitBox.STYLES.has(kind):
		box = KitBox.new()
		box.furnish(kind, id, stand, tint)
	elif kind == &"toolbox":
		box = Searchable.new()
		box.setup(Searchable.Kind.TOOLBOX, id, stand.origin, facing, tint)
	else:
		box = SimBox.new()
		box.furnish(kind, id, stand.origin, facing)
	box.transform = stand
	box.spare = SPARE[kind]
	box.ground(stand.origin)
	into.add_child(box)
	containers.append(box)
	return box


## Put the live door or pane into one opening that a building kit left. `base` is where the kit's
## own middle is in here.
func fit(id: StringName, row: Dictionary, base: Transform3D, number: int) -> Node3D:
	var at: Transform3D = base * (row["xf"] as Transform3D)
	if row["kind"] == &"door":
		var door := Door.new()
		door.setup(id, row, id in STEEL_PADS)
		door.transform = at
		door.opened.connect(_on_door_swung.bind("door_open"))
		door.shut.connect(_on_door_swung.bind("door_shut"))
		door.bashed.connect(_on_door_bashed)
		door.burst.connect(_on_door_burst)
		add_child(door)
		doors.append(door)
		return door
	if row["kind"] == &"sealed":
		var shut := Boarded.new()
		shut.setup(id, row)
		shut.transform = at
		shut.bashed.connect(_on_boarded_bashed)
		shut.burst.connect(_on_boarded_burst)
		add_child(shut)
		boarded.append(shut)
		return shut
	var pane := Pane.new()
	pane.setup(id, row, number)
	pane.transform = at
	pane.shattered.connect(_on_pane_shattered)
	add_child(pane)
	panes.append(pane)
	return pane


## A fence or a container is set down once the floor meant for it is there: the first time
## anyone is near.
func _settle() -> void:
	var here := to_local(_player.global_position)
	var lists := [fences, containers, furniture]
	for i in lists.size():
		for prop: Node3D in _loose[i].of(lists[i], here):
			if prop.grounded or here.distance_to(prop.spot) > SETTLE_RANGE:
				continue
			if not _zone.is_solid(prop.spot.x, prop.spot.z):
				_solid_since.erase(prop)
				continue
			# The bodies of a place answer a ray only from the next step on.
			_solid_since[prop] = _solid_since.get(prop, 0) + 1
			if _solid_since[prop] < 2:
				continue
			if prop is Fence:
				var from := floor_under(prop.ends[0])
				var to := floor_under(prop.ends[1])
				if from.is_empty() or to.is_empty():
					continue
				prop.ground(to_local(from["position"]), to_local(to["position"]))
			else:
				var hit := floor_under(prop.spot)
				if hit.is_empty():
					continue
				prop.ground(to_local(hit["position"]))
			_solid_since.erase(prop)


static func _spot_of(prop: Node3D) -> Vector3:
	return prop.spot


## The fixed floor at a place in here. People, zombies, vehicles and our own do not count.
func floor_under(spot: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * 1.4), to_global(spot + Vector3.DOWN * 6.0), 1)
	var skip: Array[RID] = []
	for attempt in 8:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D and (hit["collider"] as Node).get_parent() != self:
			return hit
		skip.append(hit["rid"])
	return {}


# The key

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if busy():
		var box := _offered
		if get_parent().locks.tick(self, hud, key, pressed, box, get_process_delta_time(), _play):
			use(box)
		return
	var target := _in_reach() if free else null
	if target == null:
		_rest_lock()
		hud.offer("", "")
		_offered = null
		return
	if target is Searchable and target.locked():
		if get_parent().locks.tick(self, hud, key, pressed and target == _offered, target, get_process_delta_time(), _play):
			use(target)
			hud.offer("", "")
			target = null
		_offered = target
		return
	_rest_lock()
	hud.offer(key, words_for(target))
	# Only what was already on offer: a press that has just opened a crate, and so taken its
	# prompt away, is not for the door behind it as well.
	if pressed and target == _offered:
		use(target)
		hud.offer("", "")
		_offered = null
		return
	_offered = target


func offered() -> String:
	return hud.offered() if hud else ""


func words_for(target: Node3D) -> String:
	if target is Door:
		return "Close Door" if target.state == Door.State.OPEN else "Open Door"
	if target is Boarded:
		return (target as Boarded).words()
	return "Search " + (target as Searchable).title()


## The player has a pick in one of the locks here, so the key is for that.
func busy() -> bool:
	var locks: Variant = get_parent().get("locks")
	return is_instance_valid(locks) and locks.busy(self)


func _rest_lock() -> void:
	var locks: Variant = get_parent().get("locks")
	if is_instance_valid(locks):
		locks.rest(self)


## Its padlock has been knocked off.
func force_open(target: Node3D) -> void:
	if target in containers:
		search(target)


func use(target: Node3D) -> void:
	if target is Searchable:
		search(target)
	elif target is Boarded:
		(target as Boarded).pry()
	elif target.state == Door.State.OPEN:
		if not _someone_under(target):
			target.close()
	else:
		target.open(_player.global_position)


## The door or container that the crosshair is on.
func _in_reach() -> Node3D:
	var at := _player.global_position
	var look := Aim.new(_player)
	for door: Door in _hand[0].of(doors, at):
		if door.state != Door.State.BROKEN and not door.is_moving():
			door.weigh(look)
	for door: Boarded in _hand[1].of(boarded, at):
		if door.sealed:
			look.thing(door, door)
	for container: Searchable in _hand[2].of(containers, at):
		if not container.looted and container.grounded:
			look.thing(container, container)
	return look.take()


func _tell(thing: Node3D, kind: Desk.Kind, state := Desk.State.BROKEN) -> void:
	if told.is_valid():
		told.call(thing, kind, state)


# Doors

func _on_door_swung(door: Door, cue: String) -> void:
	_tell(door, Desk.Kind.DOOR, Desk.State.WHOLE if door.state == Door.State.SHUT else Desk.State.OPEN_OUT if door.went > 0.0 else Desk.State.OPEN_IN)
	if not quiet:
		_play(cue, door.aim_center())


func _on_door_bashed(door: Door, at: Vector3) -> void:
	_play("door_bash", at)
	WorldStimuli.crash(at, NOISE["door_bash"], door)
	var pool := Pool.of(get_parent())
	if pool:
		for i in 7:
			pool.piece(Pool.Kind.CHIP, at, _any_way() * randf_range(1.0, 2.8), door.tint.darkened(randf() * 0.3), randf_range(0.015, 0.035), 0.5, 10.0, 0.6, 1.6)


func _on_door_burst(door: Door, way: Vector3) -> void:
	door.left = MEND_SECONDS
	_tell(door, Desk.Kind.DOOR)
	if quiet:
		return
	var at := door.aim_center()
	_play("door_burst", at)
	WorldStimuli.crash(at, NOISE["door_burst"], door)
	var push := _push(way, door.global_basis.z)
	for i in 9:
		var spot := door.global_transform * Vector3(randf_range(-0.4, 0.4) * door.size.x, door.size.y * (i + 0.5) / 9.0, 0)
		debris.toss(Transform3D(_any_turn(), spot), [Vector3(0.62, 0.17, 0.05), Vector3(0.4, 0.24, 0.05), Vector3(0.8, 0.1, 0.05)][i % 3], door.tint.darkened(0.08 * (i % 3)), push * randf_range(2.0, 4.6) + _any_way() * 1.2 + Vector3.UP * randf_range(0.6, 2.4))
	_dust(at, push, 6)


func _on_boarded_bashed(door: Boarded, at: Vector3) -> void:
	_play("door_bash", at)
	WorldStimuli.crash(at, NOISE["door_bash"], door)


func _on_boarded_burst(door: Boarded, way: Vector3) -> void:
	door.left = MEND_SECONDS
	_tell(door, Desk.Kind.BOARDED)
	if quiet:
		return
	var at := door.aim_center()
	_play("splinter" if not door.steel else "door_burst", at)
	WorldStimuli.crash(at, NOISE["door_burst"], door)
	var push := _push(way, door.global_basis.z)
	for i in 8:
		var spot := door.global_transform * Vector3(randf_range(-0.4, 0.4) * door.size.x, door.size.y * (i + 0.5) / 8.0, 0.08)
		debris.toss(Transform3D(_any_turn(), spot), [Vector3(0.7, 0.16, 0.05), Vector3(0.5, 0.12, 0.05)][i % 2], (P.STEEL if door.steel else door.tint).darkened(0.08 * (i % 3)), push * randf_range(2.0, 4.4) + _any_way() * 1.1 + Vector3.UP * randf_range(0.6, 2.2))
	_dust(at, push, 5)


## Doors that somebody whom this game does not steer is coming through.
func _mind_doors() -> void:
	var friends: Variant = get_parent().get("remotes")
	var bodies: Array = friends.values() if friends is Dictionary else []
	var crowd := get_tree().get_nodes_in_group("zombies").filter(func(zombie: Node) -> bool: return zombie.get("replica") == true and zombie.get("dead") != true)
	if bodies.is_empty() and crowd.is_empty():
		return
	for friend: Variant in bodies:
		if not is_instance_valid(friend):
			continue
		for door in doors:
			# Only if word of it was lost: they stand in the doorway already.
			if door.state == Door.State.SHUT and door.global_position.distance_squared_to(friend.global_position) < DOOR_WIDE and door.gap_to(friend.global_position) < 0.2:
				door.open(friend.global_position)
	if crowd.is_empty():
		return
	for door: Door in _crowd_doors.of(doors, _player.global_position):
		for zombie: Node3D in crowd:
			# Whoever runs the zombies has let this one through, and word of that was lost.
			if door.state == Door.State.SHUT and door.global_position.distance_squared_to(zombie.global_position) < DOOR_WIDE and door.gap_to(zombie.global_position) < 0.12:
				door.hurt(Door.HEALTH, door.global_position - zombie.global_position)


func _someone_under(door: Door) -> bool:
	for body: Node3D in _people():
		if door.is_under(body.global_position):
			return true
	return false


## The player, friends, zombies and vehicles.
func _people() -> Array[Node3D]:
	var all: Array[Node3D] = [_player]
	var friends: Variant = get_parent().get("remotes")
	if friends is Dictionary:
		for friend: Variant in friends.values():
			if is_instance_valid(friend):
				all.append(friend)
	for group: StringName in [&"zombies", &"vehicles"]:
		for body in get_tree().get_nodes_in_group(group):
			if body is Node3D:
				all.append(body)
	return all


## For everything that breaks and is whole again later, here and in poi_interiors_manager.gd.
func may_mend(thing: Node3D) -> bool:
	return _nobody_near(thing.global_position) and not (held.is_valid() and held.call(thing))


func _nobody_near(at: Vector3) -> bool:
	for body: Node3D in _people():
		if body.global_position.distance_to(at) < (MEND_CLEAR if body == _player else 6.0):
			return false
	return true


# Glass

func _on_pane_shattered(pane: Pane, at: Vector3, way: Vector3) -> void:
	pane.left = MEND_SECONDS
	_tell(pane, Desk.Kind.PANE)
	if quiet:
		return
	_play("glass", at)
	WorldStimuli.crash(at, NOISE["glass"], pane)
	var push := _push(way, pane.global_basis.z)
	var force := _force(way, pane.global_basis.z, pane.broken_by)
	var half := pane.size * 0.5
	var pool := Pool.of(get_parent())
	if pool:
		for i in clampi(int(pane.size.x * pane.size.y * 14.0), 18, 60):
			var spot := pane.global_transform * Vector3(randf_range(-half.x, half.x), randf_range(0.0, pane.size.y), 0)
			var near := 1.0 / (1.0 + spot.distance_to(at))
			pool.piece(Pool.Kind.CHIP, spot, push * randf_range(1.0, 6.0) * near + _any_way() * 1.4, Color("9CCBD6") if i % 3 else Color("CFE6EA"), randf_range(0.02, 0.06), randf_range(0.6, 1.1), 10.0, 0.4, 1.8)
	for i in clampi(int(pane.size.x * pane.size.y * 2.5), 5, 12):
		var spot := pane.global_transform * Vector3(randf_range(-half.x, half.x) * 0.9, randf_range(0.1, 0.95) * pane.size.y, 0)
		debris.toss(Transform3D(_any_turn(), spot), [Vector3(0.2, 0.26, 0.012), Vector3(0.12, 0.17, 0.012), Vector3(0.28, 0.12, 0.012)][i % 3], Color(P.PANE_LIGHT, 0.55), _piece_speed(force, spot, at) + _any_way() * 0.8, true)


# Fences

func _on_fence_splintered(fence: Fence, at: Vector3, way: Vector3) -> void:
	fence.left = MEND_SECONDS
	_tell(fence, Desk.Kind.FENCE)
	if quiet:
		return
	_play("splinter", at)
	WorldStimuli.crash(at, NOISE["splinter"], fence)
	var push := _push(way, fence.global_basis.z)
	var force := _force(way, fence.global_basis.z, fence.broken_by)
	var tall := fence.tall()
	var planks := 7
	for i in planks:
		var spot := fence.global_transform * Vector3(((i + 0.5) / planks - 0.5) * fence.long, tall * randf_range(0.4, 0.75), 0)
		debris.toss(Transform3D(fence.global_basis * Basis(Vector3.BACK, randf_range(-0.4, 0.4)), spot), [Vector3(0.14, 0.8, 0.04), Vector3(0.14, 0.5, 0.04)][i % 2], fence.tint.darkened(0.06 * (i % 3)), _piece_speed(force, spot, at) + _any_way() * 1.4 + Vector3.UP * randf_range(0.6, 2.4))
	for part: float in [-0.25, 0.25]:
		debris.toss(fence.global_transform * Transform3D(Basis.IDENTITY, Vector3(fence.long * part, tall * 0.7, -0.05)), Vector3(1.05, 0.1, 0.05), fence.tint.darkened(0.14), _piece_speed(force, at, at) * 0.8 + Vector3.UP * randf_range(0.6, 2.0))
	_dust(at, push, 5)
	var pool := Pool.of(get_parent())
	if pool:
		for i in 18:
			pool.piece(Pool.Kind.CHIP, at + _any_way() * 0.3, push * randf_range(1.0, 4.0) + _any_way() * 2.2, P.TIMBER_LIGHT.lightened(0.1 * (i % 3)), randf_range(0.015, 0.04), randf_range(0.5, 0.9), 10.0, 0.6, 2.4)


# Furniture

func _on_furniture_splintered(thing: Breakable, at: Vector3, way: Vector3) -> void:
	thing.left = MEND_SECONDS
	_tell(thing, Desk.Kind.FURNITURE)
	if quiet:
		return
	_play("splinter", at)
	WorldStimuli.crash(at, NOISE["splinter"], thing)
	var push := _push(way, thing.global_basis.z)
	var force := _force(way, thing.global_basis.z, thing.broken_by)
	var kinds := thing.planks()
	for i in 7:
		var spot := thing.aim_center() + thing.global_basis * (Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.4), randf_range(-0.2, 0.4)) * thing.size)
		debris.toss(Transform3D(_any_turn(), spot), kinds[i % kinds.size()], thing.tint.darkened(0.08 * (i % 3)), _piece_speed(force, spot, at) + _any_way() * 1.2 + Vector3.UP * randf_range(0.6, 2.2))
	_dust(at, push, 4)
	_crumbs(at, push, 14, thing.tint.lightened(0.15))


## A bucket or a sofa was hit.
func _on_furniture_knocked(thing: Loose, at: Vector3) -> void:
	thing.left = MEND_SECONDS
	_play("knock", at)
	WorldStimuli.crash(at, NOISE["door_bash"], thing)
	if thing.id == &"sofa":
		_crumbs(at, thing.global_basis.z, 8, Loose.FOAM)


func _on_cushion_shed(thing: Loose, at: Vector3, way: Vector3) -> void:
	debris.toss(Transform3D(thing.global_basis, at), Vector3(0.62, 0.14, 0.5), Loose.LEATHER, _push(way, thing.global_basis.z) * 1.6 + Vector3.UP * 2.6)
	_crumbs(at, Vector3.UP, 16, Loose.FOAM)


func _crumbs(at: Vector3, push: Vector3, amount: int, tint: Color) -> void:
	var pool := Pool.of(get_parent())
	if pool:
		for i in amount:
			pool.piece(Pool.Kind.CHIP, at + _any_way() * 0.12, push * randf_range(0.5, 2.6) + _any_way() * 1.8, tint, randf_range(0.015, 0.04), randf_range(0.5, 0.9), 8.0, 0.6, 2.4)


# Vehicles and blasts

## A vehicle at speed goes through all of these. They have to give way just before it touches
## them, or it would have hit a wall.
func _ram(delta: float) -> void:
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		var body := vehicle as CharacterBody3D
		if body == null or not body.can_process() or body.velocity.length() < RAM_SPEED:
			continue
		var shape: Variant = body.get("profile")
		var sizes: Dictionary = shape if shape is Dictionary else {}
		var ahead := body.velocity.length() * delta * 2.0 + 0.25
		var nose := float(sizes.get("nose", 2.2)) + ahead
		var tail := float(sizes.get("tail", 2.2)) + ahead
		var half := float(sizes.get("half_width", 1.0)) + 0.2
		var into := body.global_transform.affine_inverse()
		var around: NearBy = _rammed.get_or_add(body.get_instance_id(), NearBy.new(14.0))
		if around.due(body.global_position):
			around.of(get_tree().get_nodes_in_group(&"breakable"), body.global_position)
		for thing: Node3D in around.found():
			if thing is BasePart or not (thing is Fence or "size" in thing) or not thing.is_in_group(&"breakable") or thing.global_position.distance_squared_to(body.global_position) > 64.0:
				continue
			var wide: float = thing.long if thing is Fence else thing.size.x
			for k in 7:
				var spot := thing.global_transform * Vector3((k / 6.0 - 0.5) * wide, 0.7 if thing is not Pane else thing.size.y * 0.3, 0)
				if thing is Loose:
					# It may lie on its side by now.
					spot = thing.aim_center() + thing.global_basis.x * (k / 6.0 - 0.5) * wide
				var at := into * spot
				if absf(at.x) < half and at.z > -nose and at.z < tail and at.y > -0.4 and at.y < 2.0 and (spot - body.global_position).dot(body.velocity) > 0.0:
					_run_down(thing, spot, body)
					break


func _run_down(thing: Node3D, at: Vector3, body: CharacterBody3D) -> void:
	var way := body.velocity
	if thing is Door:
		thing.hurt(Door.HEALTH, way, at)
	elif thing is Boarded:
		thing.hurt(Boarded.HEALTH_STEEL, way, at)
	else:
		thing.strike(at, way, 10.0, &"ram")
	body.velocity *= float(RAM_KEEPS["fence" if thing is Fence else ("door" if thing is Door else ("furniture" if thing in furniture else "glass"))])


## An explosion at a place in the scene, such as a fuel barrel's.
func blast(at: Vector3, radius: float) -> void:
	for thing: Node3D in get_tree().get_nodes_in_group(&"breakable"):
		var middle: Vector3 = thing.aim_center()
		if middle.distance_to(at) <= radius and thing is not BasePart:  # It goes up in every game, and nobody would know whose doing it was.
			thing.strike(middle, middle - at, 8.0, &"blast")


# Containers

## Swing it open for good and drop what is in it on the floor in front.
func search(container: Searchable) -> bool:
	if not container.search():
		return false
	_play(container.cue(), to_global(container.mouth()))
	var mouth := container.get_parent_node_3d().to_global(container.mouth())
	if container.spare < 1.0 and dice.randf() > container.spare:
		get_parent().stock.open(container, mouth, [], "Loot", -INF, false)  # Not even small change.
		hud.toast("%s: Empty" % container.title(), Color("9AA7B8"))
		return true
	hud.toast("Searched %s" % container.title(), Color("9AA7B8"))
	if loot == null:
		return true
	var found := roll(container.kind, to_local(container.global_position))
	var names: Array[String] = ["gun", "ammo", "armor", "medkit"]
	var rows: Array = found.map(func(row: Array) -> Array: return [names[row[0]], int(LootCrates.PLATE) if row[0] == Pickup.Kind.ARMOR else 1, row[1], row[2]])
	if container.lock:
		rows.append_array(Searchable.Padlock.extra(_player, dice, to_local(container.global_position), _zone.atmosphere.is_night()))
	get_parent().stock.open(container, mouth, rows)
	return true


## What is in a container this time: one or two of [pickup kind, weapon or "", rarity].
func roll(kind: Searchable.Kind, at := Vector3.ZERO) -> Array[Array]:
	var found: Array[Array] = []
	var choices := FINDS[kind]
	var total := 0
	for row: Array in choices:
		total += int(row[1])
	var pick := dice.randi_range(1, total)
	for row: Array in choices:
		pick -= int(row[1])
		if pick <= 0:
			found.append([row[0], "", -1])
			break
	if dice.randf() < GUN_CHANCE[kind] + Weekly.rare_salvage_chance():
		var guns := LootCrates.GUNS.filter(func(gun: String) -> bool: return gun != _player.weapon)
		found.append([Pickup.Kind.WEAPON, guns[dice.randi() % guns.size()], Worth.tier(GUN_TABLE[kind], dice, at, _zone.atmosphere.is_night())])
	if Weekly.salvage_scale() > 1.0 and dice.randf() < Weekly.salvage_scale() - 1.0 and not choices.is_empty():
		found.append([choices[0][0], "", -1])
	return found


# Small things

## The way pieces fly: along the blow, or out of the frame if it had no way of its own.
static func _push(way: Vector3, out: Vector3) -> Vector3:
	var flat := way.slide(Vector3.UP)
	return flat.normalized() if flat.length() > 0.05 else out


## The speed the blow gives the pieces right where it lands. A blast's way is as long as it was
## far off, a vehicle's is its velocity.
static func _force(way: Vector3, out: Vector3, how: StringName) -> Vector3:
	var push := _push(way, out)
	match how:
		&"ram":
			return push * clampf(way.length() * RAM_THROW, 2.5, RAM_MOST) + Vector3.UP * clampf(way.length() * 0.1, 0.4, 2.5)
		&"blast":
			return (push + Vector3.UP * 0.35) * float(THROWN[how]) * clampf(1.15 - way.length() / 8.0, 0.3, 1.0)
	return push * float(THROWN.get(how, 3.0))


## A bullet or a fist throws what is near it and the rest only falls. A vehicle or a blast takes
## all of it along.
static func _piece_speed(force: Vector3, spot: Vector3, at: Vector3) -> Vector3:
	var wide := force.length() > 5.0
	return force * randf_range(0.65, 1.15) * (1.0 if wide else 1.0 / (1.0 + spot.distance_to(at)))


static func _any_way() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)


static func _any_turn() -> Basis:
	return Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))


func _dust(at: Vector3, push: Vector3, amount: int) -> void:
	var pool := Pool.of(get_parent())
	if pool:
		for i in amount:
			pool.piece(Pool.Kind.PUFF, at + _any_way() * 0.4, push * randf_range(0.4, 1.4) + _any_way() * 0.5, Color("B79A74"), randf_range(0.08, 0.16), randf_range(0.35, 0.6), -0.3, 2.5)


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
	voice.pitch_scale = randf_range(0.94, 1.07)
	voice.play()
