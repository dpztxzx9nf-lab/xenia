extends Node3D
## What lies under the places of the island: storm mains, service tunnels, cellars, old workings.
## Every bit of it is walked. A ladder under each lid and the mouths that open into daylight are
## the only ways in and out, and they come up right over where they are below. See drain_plan.gd.
##
## Everything a player finds, searches or shoots out down here belongs to their own game, as
## crates and lamps do elsewhere. The infected belong to whoever runs the world. This node lies
## over the zone.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const View := preload("res://scripts/world_gen/storm_drains/drain_view.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")
const Infected := preload("res://scripts/world_gen/storm_drains/drain_infected.gd")
const Hud := preload("res://scripts/world_gen/storm_drains/drain_hud.gd")
const Sounds := preload("res://scripts/world_gen/storm_drains/drain_sounds.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Ladder := preload("res://scripts/world_gen/storm_drains/drain_ladder.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const TINT := Color("5FC7C0")
const SEARCH_REACH := 1.9
const FOUND_AT := 14.0
const CASH := Vector2i(35, 90)
const SCRAP := Vector2i(8, 22)

var view: View
var infected := Infected.new()
var hud: Hud
## Ids of the entrances this player has found, in the order they found them.
var found: Array[String] = []
var pins_shown := true
## What the last search paid: {cash, scrap, ammo, medkit}.
var last_haul: Dictionary = {}
var dice := RandomNumberGenerator.new()

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _grates: Node3D  # storm_drain_grates.gd
var _serves := false
var _was_keeper := false
var _look_wait := 0.0
var _under := &""  # The area that the player is in.
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _trickle: AudioStreamPlayer


## In a game that is played. The street grates are there already.
static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var drains := new()
	drains._host = world
	drains._zone = zone
	drains._player = player
	drains._grates = world.get_node("PoiInteriors").drains
	drains.infected.setup(world, zone, func(spot: Vector3, kind: int, state: int, yaw: float, pack: int) -> CharacterBody3D:
		var id: int = world._next_id
		world._next_id += 1
		return world._make_zombie(id, spot, false, kind, false, pack, state, yaw))
	return drains


## On the dedicated server.
static func serve(server: Node, zone: Node3D) -> Node3D:
	var drains := new()
	drains._host = server
	drains._zone = zone
	drains._serves = true
	drains.infected.setup(server, zone, func(spot: Vector3, kind: int, state: int, yaw: float, pack: int) -> CharacterBody3D:
		var id: int = server._next_zombie
		server._next_zombie += 1
		return server._make_zombie(id, spot, kind, false, pack, state, yaw))
	return drains


func _init() -> void:
	name = "StormDrains"


func _ready() -> void:
	global_transform = _zone.global_transform
	view = View.new()
	view.setup(not _serves)
	add_child(view)
	if _serves:
		return
	dice.randomize()
	hud = Hud.new()
	add_child(hud)
	view.lamp_broke.connect(func(at: Vector3) -> void: _play("glass", at, -3.0))
	_grates.entered.connect(func(body: Node3D) -> void: use(int(body.get_meta(&"way"))))
	var kept := Save.read()
	pins_shown = bool(kept.get("pins", true))
	var ids := Sites.ways().map(func(row: Dictionary) -> String: return row["id"])
	var before: Variant = kept.get("found")
	if before is Array:
		for id: Variant in before:
			if id is String and id in ids and id not in found:
				found.append(id)
	if not WorldSfx.silent:
		Sounds.cue("grate")
		Sounds.cue("glass")
		for k in 3:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.max_distance = 45.0
			voice.unit_size = 7.0
			add_child(voice)
			_voices.append(voice)
		_trickle = AudioStreamPlayer.new()
		_trickle.bus = WorldSfx.effects_bus()
		_trickle.stream = Sounds.cue("trickle")
		_trickle.volume_db = -22.0
		add_child(_trickle)


func _exit_tree() -> void:
	infected.clear()
	if not _serves:
		Lamp.clear()
		Cache.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	infected.moved()


func _physics_process(delta: float) -> void:
	if not (_serves or not Net.using_dedicated and bool(_host.is_keeper)):
		if _was_keeper:
			infected.forget()
		_was_keeper = false
		return
	if not _was_keeper:
		_was_keeper = true
		infected.adopt()
	infected.tick(delta, _host._bodies())


func _process(delta: float) -> void:
	if _serves:
		return
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var here := Sites.where(spot)
	var inside := not here.is_empty()
	var area: StringName = here["area"] if inside else &""
	view.present(delta, spot, area, 1.0 - _zone.atmosphere.get_light_trigger_factor())
	# bunker_vaults.gd has already set this for the bunkers.
	if inside:
		_zone.atmosphere.shade = maxf(_zone.atmosphere.shade, Sites.depth_at(spot))
	if area != _under:
		_under = area
		if inside and not Sites.ways().is_empty():
			var end: StringName = here.get("room", here["run"]["from"] if here.has("run") else &"")
			var culvert := end != &"" and Sites.made_of(end) == &"culvert"
			hud.toast(String(Plan.ROOMS[end]["name"]).capitalize() if culvert else String(Sites.areas()[area]["name"]), TINT)
	var wet: bool = inside and Sites.areas()[area]["wet"]
	if _trickle and _trickle.playing != wet:
		_trickle.playing = wet
	_mind_lids()
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.4
		for i in Sites.ways().size():
			var street: Vector3 = Sites.ways()[i]["street"].origin
			if _flat(street, spot) < (FOUND_AT if not inside else 6.0) and absf(street.y - spot.y) < (6.0 if not inside else 14.0):
				discover(i)


# A lid stands open while somebody comes or goes through it, whoever it is.
func _mind_lids() -> void:
	var open: Dictionary[int, bool] = {}
	for body: Node3D in _host._bodies():
		if not is_instance_valid(body):
			continue
		var here := Sites.where(_zone.to_local(body.global_position))
		if here.has("lid") and here["at"].y > float(Sites.ways()[here["lid"]]["tall"]) - Ladder.LID_AT - 0.6:
			open[here["lid"]] = true
	if _player.traversal is Ladder and _player.traversal.opens():
		open[_player.traversal.number] = true
	for body: StaticBody3D in _grates.grates:
		var i: int = body.get_meta(&"way")
		var now := open.has(i)
		if body.get_meta(&"open", false) == now:
			continue
		_grates.swing(body, now)
		view.areas[Sites.ways()[i]["area"]].show_open(i, now)
		_play("grate", Sites.ways()[i]["street"].origin, -2.0 if now else -6.0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# What a player does

## Every frame, after everything else that wants the key. The lids in the street are offered by
## poi_interiors_manager.gd; this is for what is down here.
func tick(free: bool, key: String, pressed: bool) -> void:
	var spot: Vector3 = _zone.to_local(_player.global_position)
	if not free or _player.traversal != null or not Sites.inside(spot):
		hud.offer("", "")
		return
	var cache := _cache_near(spot)
	if cache:
		hud.offer(key, "Search " + cache.title(), Pickup.Rarity.color_of(1))
		if pressed:
			hud.offer("", "")
			search(cache)
		return
	var ladder := _ladder_near()
	if ladder == null:
		hud.offer("", "")
		return
	hud.offer(key, "Climb to " + String(Sites.ways()[ladder.number]["name"]), TINT)
	if pressed or ladder.try_walk_up(_player):
		hud.offer("", "")
		use(ladder.number)


func offered() -> String:
	return hud.offered() if hud else ""


## The ladder with this number in drain_sites.gd.
func ladder_of(i: int) -> Ladder:
	for ladder in view.areas[Sites.ways()[i]["area"]].ladders:
		if ladder.number == i:
			return ladder
	return null


func _ladder_near() -> Ladder:
	var best: Ladder = null
	var best_gap := INF
	if _under == &"":
		return null
	for ladder in view.areas[_under].ladders:
		var gap := ladder.gap_to(_player)
		if gap < best_gap:
			best_gap = gap
			best = ladder
	return best


func _cache_near(spot: Vector3) -> Cache:
	for cache in view.caches:
		if not cache.looted and _flat(view.spot_of(cache), spot) < SEARCH_REACH and absf(view.spot_of(cache).y - spot.y) < 2.0:
			return cache
	return null


## Take hold of a ladder, from its foot or from beside its lid. The rest is climbing.
func use(i: int) -> void:
	if i < 0 or _player.dying or _player.traversal != null or _host._riding():
		return
	if _host._carrying():
		hud.toast("Set the crate down first", Color("F2776B"))
		return
	discover(i)
	ladder_of(i).attach(_player)


# Searching

func search(cache: Cache) -> void:
	if not cache.search():
		return
	if _player and _player.has_method("act"):
		_player.act("loot")
	var cash := dice.randi_range(CASH.x, CASH.y)
	var scrap := dice.randi_range(SCRAP.x, SCRAP.y)
	last_haul = {"cash": cash, "scrap": scrap, "ammo": 1, "medkit": 0}
	if _host.trading:
		_host.trading.add_cash(cash, "smugglers")
		_host.trading.add_scrap(scrap, "smugglers")
		_host.trading.note_loot()
	hud.toast("+$%d   +%d Scrap" % [cash, scrap], Color("F7B317"))
	Career.note_loot("crate")
	var loot: Node = _host.loot
	if loot == null:
		return
	var at := (cache.get_parent() as Node3D).position
	loot._play("open", at + cache.mouth())
	var goods: Array[int] = [Pickup.Kind.AMMO, Pickup.Kind.MEDKIT]
	last_haul["medkit"] = 1
	last_haul["ammo"] = 1
	for k in goods.size():
		var lands := cache.transform * Vector3((k - 0.5) * 0.8, 0.0, 1.0)
		var pickup := Pickup.new()
		loot.add_child(pickup)
		pickup.setup(goods[k], "", at + cache.mouth(), at + lands + Vector3.UP * Pickup.HOVER, Pickup.HOVER, cache.rotation.y, -1)
		loot.loose.append(pickup)


# For the maps

func discover(i: int) -> void:
	var entrance := Sites.ways()[i]
	if entrance["id"] in found:
		return
	found.append(entrance["id"])
	Save.write(found, pins_shown)
	hud.toast("Way underground marked on your map", TINT)


func total() -> int:
	return Sites.ways().size()


func toggle_pins() -> void:
	pins_shown = not pins_shown
	Save.write(found, pins_shown)


## The ways in that this player has found: {at: world x and z, name, id, tint}. Nothing while the
## pins are put away.
func map_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not pins_shown:
		return rows
	for entrance in Sites.ways():
		if entrance["id"] in found:
			var at: Vector3 = entrance["street"].origin
			rows.append({"at": Vector2(at.x, at.z), "name": entrance["name"], "id": entrance["id"], "tint": TINT})
	return rows


func _play(cue: String, place: Vector3, level: float) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Sounds.cue(cue)
	voice.position = place
	voice.volume_db = level
	voice.pitch_scale = randf_range(0.95, 1.05)
	voice.play()
