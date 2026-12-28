extends Node3D
## The storm drains under the island: every street grate and culvert leads down a ladder into
## one network of tunnels, and every ladder leads up to its own street. See drain_sites.gd.
##
## Everything a player finds, searches or shoots out down here belongs to their own game, as
## crates and lamps do elsewhere. The infected belong to whoever runs the world. In the shared
## world the server decides whether somebody may climb, because it also checks how far people
## can have walked. This node lies over the zone.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const View := preload("res://scripts/world_gen/storm_drains/drain_view.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")
const Infected := preload("res://scripts/world_gen/storm_drains/drain_infected.gd")
const Hud := preload("res://scripts/world_gen/storm_drains/drain_hud.gd")
const Sounds := preload("res://scripts/world_gen/storm_drains/drain_sounds.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const TINT := Color("5FC7C0")
const REACH := 2.3  # From a grate or the foot of a ladder.
const SEARCH_REACH := 1.9
const SLACK := 2.5  # Someone else's place arrives a little late.
const FOUND_AT := 14.0
const ANSWER := 2.5  # Seconds the server has to let someone climb.
const CASH := Vector2i(35, 90)
const SCRAP := Vector2i(8, 22)

signal arrived(entrance: int, down: bool)

var view: View
var infected := Infected.new()
var hud: Hud
## Ids of the entrances this player has found, in the order they found them.
var found: Array[String] = []
var pins_shown := true
var busy := false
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
var _answer: Dictionary = {}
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
	for lamp in view.lamps:
		lamp.broke.connect(func(which: Lamp) -> void: _play("glass", which.position + Sites.HUB, -3.0))
	_grates.entered.connect(func(body: Node3D) -> void: use(_grates.all().find(body), true))
	var kept := Save.read()
	pins_shown = bool(kept.get("pins", true))
	var ids := Sites.entrances().map(func(row: Dictionary) -> String: return row["id"])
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
	Net.world_event.connect(_on_world_event)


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
	var inside := Sites.inside(spot)
	view.present(delta, Sites.into(spot), inside, 1.0 - _zone.atmosphere.get_light_trigger_factor())
	# bunker_vaults.gd has already set this for the bunkers.
	if inside:
		_zone.atmosphere.shade = 1.0
	if _trickle and _trickle.playing != inside:
		_trickle.playing = inside
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.4
		if not inside:
			for i in Sites.entrances().size():
				if _flat(Sites.street_of(i).origin, spot) < FOUND_AT and absf(Sites.street_of(i).origin.y - spot.y) < 6.0:
					discover(i)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# What a player does

## Every frame, after everything else that wants the key. The grates in the street are offered
## by poi_interiors_manager.gd; this is for what is down here.
func tick(free: bool, key: String, pressed: bool) -> void:
	var spot: Vector3 = _zone.to_local(_player.global_position)
	if not free or busy or not Sites.inside(spot):
		hud.offer("", "")
		return
	var here := Sites.into(spot)
	var cache := _cache_near(here)
	if cache:
		hud.offer(key, "Search " + cache.title(), Pickup.Rarity.color_of(1))
		if pressed:
			hud.offer("", "")
			search(cache)
		return
	var i := _ladder_near(here)
	if i < 0:
		hud.offer("", "")
		return
	hud.offer(key, "Climb to " + Sites.title_of(i), TINT)
	if pressed:
		hud.offer("", "")
		use(i, false)


func offered() -> String:
	return hud.offered() if hud else ""


func _ladder_near(here: Vector3) -> int:
	var best := -1
	var best_gap := REACH
	for i in Sites.entrances().size():
		var gap := _flat(Sites.ladder_of(i) * Vector3(0, 0, Sites.SHAFT.z), here)
		if gap < best_gap:
			best_gap = gap
			best = i
	return best


func _cache_near(here: Vector3) -> Cache:
	for cache in view.caches:
		if not cache.looted and _flat(cache.position, here) < SEARCH_REACH:
			return cache
	return null


## Go down through an entrance or up its ladder. Ends once the player stands at the other end.
func use(i: int, down: bool) -> void:
	if i < 0 or busy or _player.dying or _player.traversal != null or _host._riding():
		return
	if _host._carrying():
		hud.toast("Set the crate down first", Color("F2776B"))
		return
	busy = true
	discover(i)
	_play("grate", Sites.street_of(i).origin if down else Sites.HUB + Sites.ladder_of(i).origin + Vector3.UP * 2.0, -2.0)
	await hud.cover(true)
	if Net.using_dedicated:
		_answer = {}
		Net.send({"op": "ow_drain", "i": i, "down": down})
		var asked := Time.get_ticks_msec()
		while _answer.is_empty() and Time.get_ticks_msec() - asked < ANSWER * 1000.0:
			await get_tree().process_frame
		if _answer.is_empty() or _player.dying or _player.in_match:
			hud.toast("The grate will not move", Color("F2776B"))
			hud.cover(false)
			busy = false
			return
	if not _player.dying and not _player.in_match:
		await _land(i, down)
	hud.cover(false)
	busy = false


func _land(i: int, down: bool) -> void:
	var foot := Sites.landing_of(i) if down else Transform3D(Sites.street_of(i).basis, Sites.exits_of(i)[0])
	_stand(foot.origin, foot.basis.z if down else foot.origin - Sites.street_of(i).origin)
	if not down:
		# What stands there answers a ray only from the next step on.
		await get_tree().physics_frame
		await get_tree().physics_frame
		var clear := _clear_exit(i)
		if clear != foot.origin:
			_stand(clear, clear - Sites.street_of(i).origin)
	_play("grate", foot.origin + Vector3.UP * 2.0, -7.0)
	hud.toast("Storm Drain  ·  " + String(Sites.ROOMS[Sites.entrances()[i]["pad"]]["name"]).capitalize() if down else Sites.title_of(i), TINT)
	arrived.emit(i, down)


# As every long jump in open_world.gd: the ground first, then whoever stands on it.
func _stand(spot: Vector3, look: Vector3) -> void:
	_player.global_position = _host._open_ground(spot)
	_player.velocity = Vector3.ZERO
	var yaw := atan2(-look.x, -look.z)
	_player.rotation.y = yaw
	_player.look_yaw = yaw
	if _player.camera_rig:
		_player.camera_rig.yaw = yaw
	_host._snap_footing()
	_player.force_update_transform()
	_player.reset_physics_interpolation()
	if _player.camera_rig:
		_player.camera_rig.reset_physics_interpolation()


## The best place beside a grate that has room for a person, in world metres.
func _clear_exit(i: int) -> Vector3:
	var space := get_world_3d().direct_space_state
	var room := CapsuleShape3D.new()
	room.radius = 0.36
	room.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var spots := Sites.exits_of(i)
	for spot in spots:
		query.transform = Transform3D(Basis.IDENTITY, _zone.to_global(spot + Vector3.UP * 1.15))
		if space.intersect_shape(query, 1).is_empty():
			return spot
	return spots[0]


# In the shared world

## Somebody asks the server to let them climb, from where it knows them to be.
func handle(rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	var asked: Variant = data.get("i")
	if body == null or typeof(asked) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(asked) or typeof(data.get("down")) != TYPE_BOOL:
		return
	var i := int(asked)
	if i < 0 or i >= Sites.entrances().size() or rec.get("downed", false) or _host._rider_seat(int(rec["id"])) >= 0:
		return
	var down: bool = data["down"]
	if not may_climb(i, down, _zone.to_local(body.global_position)):
		return
	var spot := Sites.landing_of(i).origin if down else Sites.exits_of(i)[0]
	body.global_position = _zone.to_global(spot)
	rec["last_pose"] = body.global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS
	_host._link.send_to(rec["peer"], {"op": "ow_drain", "i": i, "down": down}, true)


## Whether a place in world metres is near enough to the end of a ladder.
static func may_climb(i: int, down: bool, spot: Vector3) -> bool:
	var from := Sites.street_of(i).origin if down else Sites.HUB + Sites.ladder_of(i) * Vector3(0, 0, Sites.SHAFT.z)
	return _flat(from, spot) <= REACH + SLACK and absf(from.y - spot.y) < 3.5


func _on_world_event(data: Dictionary) -> void:
	if Net.using_dedicated and data.get("op") == "ow_drain":
		_answer = data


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
	loot._play("open", Sites.HUB + cache.mouth())
	# The shared world keeps everybody's health itself, so there it is more ammunition.
	var goods: Array[int] = [Pickup.Kind.AMMO, Pickup.Kind.MEDKIT if loot.own_health else Pickup.Kind.AMMO]
	last_haul["medkit"] = int(loot.own_health)
	last_haul["ammo"] = 1 + int(not loot.own_health)
	for k in goods.size():
		var lands := cache.transform * Vector3((k - 0.5) * 0.8, 0.0, 1.0)
		var pickup := Pickup.new()
		loot.add_child(pickup)
		pickup.setup(goods[k], "", Sites.HUB + cache.mouth(), Sites.HUB + lands + Vector3.UP * Pickup.HOVER, Pickup.HOVER, cache.rotation.y, -1)
		loot.loose.append(pickup)


# For the maps

func discover(i: int) -> void:
	var entrance := Sites.entrances()[i]
	if entrance["id"] in found:
		return
	found.append(entrance["id"])
	Save.write(found, pins_shown)
	hud.toast("Storm drain marked on your map", TINT)


func total() -> int:
	return Sites.entrances().size()


func toggle_pins() -> void:
	pins_shown = not pins_shown
	Save.write(found, pins_shown)


## The entrances this player has found: {at: world x and z, name, id, tint}. Nothing while the
## pins are put away.
func map_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not pins_shown:
		return rows
	for i in Sites.entrances().size():
		var entrance := Sites.entrances()[i]
		if entrance["id"] in found:
			var at := Sites.street_of(i).origin
			rows.append({"at": Vector2(at.x, at.z), "name": Sites.title_of(i), "id": entrance["id"], "tint": TINT})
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
