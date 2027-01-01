extends Node3D
## Spreading fire and the town substations, put into the open world. open_world.gd adds this once
## everything it listens to is there, and passes it the key.
##
## Molotovs, fuel barrels, road flares and campfires are only watched from here, so none of them
## has to know about any of this.

const Fires := preload("res://scripts/fire_grid/fire_spread_manager.gd")
const Grid := preload("res://scripts/fire_grid/substation_grid_manager.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Throws := preload("res://scripts/coop/shared_throws.gd")

const LOOK_EVERY := 0.5
const BURNS_ENOUGH := 0.1  # Less fuel than this in the ground, and nothing spreads on it.
const BARREL_FIRE := 3.0
const MOLOTOV_FIRE := 2.6
const FLARE_CATCHES := 5.0  # Seconds that a flare lies in dry brush before the brush burns too.
const DRY_ENOUGH := 0.25
const EMBER_WIND := 8.0  # A campfire throws embers only in a wind like this...
const EMBER_EVERY := 14.0  # ...and then about this often.
const EMBER_REACH := 3.4
const SNOW_FROM := 120.0
const SNOW_FULL := 220.0

var fires: Fires
var theirs: Fires  # What friends have set alight.
var grid: Grid

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _look_wait := 0.0
var _news: Array = []  # Squares that caught fire and friends do not know of yet.
var _limits := Throws.new()
var _seen: Dictionary[int, float] = {}  # Fires and flares, by instance id: how long they have burned.


static func install(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "FireGrid"
	made._world = world
	made._zone = zone
	made._player = player
	world.add_child(made)
	return made


func _ready() -> void:
	fires = Fires.new()
	fires.player = _player
	fires.fuel_at = _fuel_at
	fires.ground_at = func(at: Vector3) -> float: return _zone.floor_at(at)
	fires.hurt = func(zombie: Node, amount: float, zone: int) -> bool: return _player.match_hit.is_valid() and bool(_player.match_hit.call(zombie, amount, zone))
	fires.alight = func(zombie: Node3D) -> bool: return BurningInfected.is_alight(zombie) or _world.throwables != null and _world.throwables.is_alight(zombie)
	# A barricade takes a shot sixteen times as hard as the shot is strong; see placeable_barricade.gd.
	fires.burn_wall = func(wall: Node, amount: float) -> void: _world.forts.note_shot(wall, amount / 16.0)
	add_child(fires)
	fires.global_transform = _zone.global_transform
	fires.bind_weather(_zone.atmosphere.weather)
	theirs = Fires.new()
	theirs.only_shown = true
	theirs.mine = fires
	theirs.player = _player
	theirs.fuel_at = _fuel_at
	theirs.ground_at = fires.ground_at
	add_child(theirs)
	theirs.name = "FriendsFires"
	theirs.global_transform = _zone.global_transform
	theirs.bind_weather(_zone.atmosphere.weather)
	fires.kindled.connect(func(row: Array) -> void:
		_news.append(row)
		theirs.give_up(Vector2i(row[0], row[1])))
	grid = Grid.new()
	add_child(grid)
	grid.global_transform = _zone.global_transform
	grid.setup(_player, Grid.sites_for(_zone.field))
	grid.scrap = func() -> int: return _world.trading.within_reach().y if _world.trading else 0
	grid.spend_scrap = func(amount: int) -> bool: return _world.trading != null and _world.trading.spend_scrap(amount)
	grid.tell = _tell_friends
	grid.bind_world(_world, _zone)
	Net.message.connect(_on_net_message)
	Net.peer_joined.connect(_on_peer_joined)


func _exit_tree() -> void:
	if Net.message.is_connected(_on_net_message):
		Net.message.disconnect(_on_net_message)
	if Net.peer_joined.is_connected(_on_peer_joined):
		Net.peer_joined.disconnect(_on_peer_joined)


## open_world.gd's line for the key. `free` says that nothing before this wants it.
func tick(free: bool, key: String, pressed: bool) -> void:
	grid.tick(free, key, pressed)


func offered() -> String:
	return grid.offered()


func shift_world(by: Vector3) -> void:
	fires.shift_origin(by)
	theirs.shift_origin(by)
	grid.shift_origin(by)


# What the ground has to burn

## At a place in world metres: 0 is paving, rock or the camp, 1 dry brush, below 0 water.
func _fuel_at(at: Vector3) -> float:
	var field: WorldField = _zone.field
	var height: float = _zone.height_at(at.x, at.z)
	if height < 0.3:
		return -1.0
	if WorldField.has_river(at.z) and absf(at.x - field.river_x(at.z)) < 90.0 and height < field.river_level(at.z) + 0.1:
		return -1.0
	var spot := _zone.to_global(Vector3(at.x, height, at.z))
	# Not in a bunker or on a floor over the ground, and not in the camp.
	if absf(at.y - height) > 3.0 or _zone.in_camp(spot) or _zone.is_paved(spot) or field.roads.gap_at(at.x, at.z) < 1.0 or Plan.clears(field, at.x, at.z):
		return 0.0
	if field.slope_at(at.x, at.z) > 0.9:
		return 0.0
	var share := field.biome_weights(at.x, at.z)
	var brush := share.x * 0.95 + share.y * 0.7 * (1.0 - smoothstep(SNOW_FROM, SNOW_FULL, height)) + share.z * 0.65 + share.w * 0.7
	return clampf(brush * (1.1 - 0.35 * field.moisture_at(at.x, at.z)), 0.0, 1.0)


# What sets it alight

func _physics_process(delta: float) -> void:
	_look_wait -= delta
	if _look_wait > 0.0:
		return
	_look_wait += LOOK_EVERY
	_tell_of_fires()
	_watch_barrels()
	_watch_molotovs()
	_watch_flares()
	_watch_campfires()
	for id: int in _seen.keys():
		if not is_instance_id_valid(id):
			_seen.erase(id)


func _burns(at: Vector3) -> bool:
	return fires.fuel_at.call(fires.to_local(at)) >= BURNS_ENOUGH


func _dry() -> bool:
	return fires.rain_intensity() < DRY_ENOUGH


## Barrels come and go with the convoys, so new ones are looked for all the time.
func _watch_barrels() -> void:
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if barrel.has_signal("burst") and not barrel.is_connected("burst", _on_barrel_burst):
			barrel.connect("burst", _on_barrel_burst)
			barrel.connect("struck", _on_barrel_struck)


func _on_barrel_burst(barrel: Node3D) -> void:
	fires.ignite_at(barrel.global_position, BARREL_FIRE, 1.0, "barrel")


## What runs out of the hole is petrol.
func _on_barrel_struck(barrel: Node3D, _at: Vector3) -> void:
	if barrel.health > 0.0:
		fires.spill_fuel(barrel.global_position, 1.0)


## A broken bottle burns by itself already. It lights the brush round it, or on paving only what
## it lies on.
func _watch_molotovs() -> void:
	if _world.throwables == null:
		return
	for patch: Variant in _world.throwables.fires:
		if not is_instance_valid(patch) or not patch.is_burning() or _seen.has(patch.get_instance_id()):
			continue
		_seen[patch.get_instance_id()] = 0.0
		if not _zone.in_camp(patch.global_position):
			fires.ignite_at(patch.global_position, MOLOTOV_FIRE if _burns(patch.global_position) else 0.0, 0.9, "molotov")


func _watch_flares() -> void:
	for flare in RoadFlare.burning():
		var id := flare.get_instance_id()
		if not flare.settled or flare.burn_left <= 0.0 or not _dry():
			_seen.erase(id)
			continue
		var before: float = _seen.get(id, 0.0)
		_seen[id] = before + LOOK_EVERY
		if before < FLARE_CATCHES and _seen[id] >= FLARE_CATCHES and _burns(flare.global_position):
			fires.ignite_at(flare.global_position, 0.0, 0.6, "flare")


## A campfire is safe in its ring of stones, until a hard dry wind blows embers out of it.
func _watch_campfires() -> void:
	var blow := fires.wind()
	if blow.length() < EMBER_WIND or not _dry():
		return
	for fire in get_tree().get_nodes_in_group("campfires"):
		if fire is Node3D and fire.get("lit") == true and randf() < LOOK_EVERY / EMBER_EVERY:
			var at := (fire as Node3D).global_position + blow.normalized() * EMBER_REACH
			if _burns(at) and fires.fire_on(at) == null:
				fires.ignite_at(at, 0.0, 0.5, "campfire")


# Friends. A world server keeps how every substation is, see coop/grid_desk.gd.

func _shared() -> bool:
	return Net.is_online() and not Net.using_dedicated


func _tell_friends(row: Dictionary) -> void:
	if Net.is_online():
		Net.send({"t": "ow_grid", "row": row})


## What has caught fire here since the last look.
func _tell_of_fires() -> void:
	while not _news.is_empty():
		var rows := _news.slice(0, Throws.MOST_CELLS)
		_news = _news.slice(Throws.MOST_CELLS)
		if Net.is_online():
			Net.send({"t": Throws.FIRES, "c": rows})


## A friend's fire, but for the squares that burn here already.
func _follow_fires(from: int, rows: Variant) -> void:
	var friend: Variant = _world.remotes.get(from)
	if not is_instance_valid(friend) or not friend.got_state or not Net.using_dedicated and not _limits.may(from):
		return
	var good := Throws.checked_fires(rows, fires.to_local(friend.global_position), Fires.Cell.SIZE)
	theirs.follow(good.filter(func(row: Array) -> bool: return not fires.burns_at(Vector2i(row[0], row[1]))))


func _on_net_message(from: int, data: Dictionary) -> void:
	if String(data.get("t", "")) == Throws.FIRES:
		_follow_fires(from, data.get("c"))
		return
	if String(data.get("t", "")) == "ow_grid" and (from == 0 if Net.using_dedicated else _shared() and _world.remotes.has(from)):
		grid.follow(from, data.get("row"))


## Whoever runs the zombies tells a newcomer which substations are down.
func _on_peer_joined() -> void:
	if not _shared() or not _world.is_keeper:
		return
	for id: String in grid.stations:
		if grid.needs_repair(id):
			Net.send({"t": "ow_grid", "row": grid.row_of(id)})
