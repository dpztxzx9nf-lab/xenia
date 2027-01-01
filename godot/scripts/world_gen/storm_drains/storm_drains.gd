extends Node3D
## What lies under the places of the island: storm mains, service tunnels, cellars, old workings.
## Every bit of it is walked. A ladder under each lid and the mouths that open into daylight are
## the only ways in and out, and they come up right over where they are below. See drain_plan.gd.
##
## Everything a player finds, searches or shoots out down here belongs to their own game, as
## crates and lamps do elsewhere. The infected belong to whoever runs the world. This node lies
## over the zone.

const Beat := preload("res://scripts/beat.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const View := preload("res://scripts/world_gen/storm_drains/drain_view.gd")
const Area := preload("res://scripts/world_gen/storm_drains/drain_area.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")
const Infected := preload("res://scripts/world_gen/storm_drains/drain_infected.gd")
const Hud := preload("res://scripts/world_gen/storm_drains/drain_hud.gd")
const Sounds := preload("res://scripts/world_gen/storm_drains/drain_sounds.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Ladder := preload("res://scripts/world_gen/storm_drains/drain_ladder.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const TINT := Color("5FC7C0")
const ALARM := Color("F2B84B")
const TRICKLES := -22.0
const ROARS := -5.0
const FOUND_AT := 14.0
const WORTH := Vector2i(35, 90)
const SCRAP := Vector2i(8, 22)

var _lids := Beat.new(1.0 / 30.0)
var view: View
var infected := Infected.new()
var hud: Hud
## Ids of the entrances this player has found, in the order they found them.
var found: Array[String] = []
var pins_shown := true
## What the last search paid: {swap, scrap, ammo, medkit}.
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
var _flood_wait := 0.0
var _told := 0  # How many warnings of this flood they have had.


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
	Flood.host(_zone)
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
		_trickle.volume_db = TRICKLES
		add_child(_trickle)


func _exit_tree() -> void:
	infected.clear()
	if not _serves:
		Lamp.clear()
		Cache.clear()
		Area.Wreck.forget()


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
	_mind_water(delta, area, wet)
	if _lids.due(delta) > 0.0:
		_mind_lids()
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.4
		for i in Sites.ways().size():
			var street: Vector3 = Sites.ways()[i]["street"].origin
			if _flat(street, spot) < (FOUND_AT if not inside else 6.0) and absf(street.y - spot.y) < (6.0 if not inside else 14.0):
				discover(i)


## The flood as somebody down here hears it, and a word when it is time to go.
func _mind_water(delta: float, area: StringName, wet: bool) -> void:
	var over := Flood.deep(area) if wet else Flood.LOW
	if _trickle:
		if _trickle.playing != wet:
			_trickle.playing = wet
		var loud := smoothstep(Flood.LOW, 1.2, over)
		_trickle.volume_db = move_toward(_trickle.volume_db, lerpf(TRICKLES, ROARS, loud), delta * 12.0)
		_trickle.pitch_scale = lerpf(1.0, 0.72, loud)
	_flood_wait -= delta
	if _flood_wait > 0.0:
		return
	_flood_wait = 1.0
	for each: StringName in view.areas:
		for wreck in view.areas[each].wrecks:
			wreck.settle(Flood.last_over(each))
	if not wet or over < Flood.LOW + 0.02:
		_told = 0
	elif _told < 1 and Flood.rising(area):
		_told = 1
		hud.toast("The water is rising. Find a way up", ALARM)
	elif _told < 2 and over > 0.7 and Flood.rising(area):
		_told = 2
		hud.toast("The drain is flooding", ALARM)


## The rungs that a swimmer down here can take hold of, or null.
func ladder_in_reach() -> Ladder:
	for each: Ladder in view.areas[_under].ladders if _under != &"" else []:
		if each.gap_to(_player) < INF:
			return each
	return null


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
		_play("grate" if now else "shut", Sites.ways()[i]["street"].origin, -2.0 if now else -4.0)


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
	var look := Aim.new(_player)
	for each in view.caches:
		if each.there and not each.looted:
			look.thing(each, each)
	if _under != &"":
		for each in view.areas[_under].ladders:
			each.weigh(look, _player)
	var aimed: Variant = look.take()
	if aimed is Cache:
		var cache: Cache = aimed
		hud.offer(key, "Search " + cache.title(), Pickup.Rarity.color_of(1))
		if pressed:
			hud.offer("", "")
			search(cache)
		return
	var ladder: Ladder = aimed
	for each: Ladder in view.areas[_under].ladders if _under != &"" else []:
		if each.try_walk_up(_player):
			ladder = each
			pressed = true
	if ladder == null:
		hud.offer("", "")
		return
	hud.offer(key, "Climb to " + String(Sites.ways()[ladder.number]["name"]), TINT)
	if pressed:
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
	var worth := dice.randi_range(WORTH.x, WORTH.y)
	var scrap := dice.randi_range(SCRAP.x, SCRAP.y)
	last_haul = {"swap": worth, "scrap": scrap, "ammo": 1, "medkit": 1}
	Career.note_loot("crate")
	var loot: Node = _host.loot
	if loot == null:
		return
	var at := (cache.get_parent() as Node3D).position
	loot._play("open", at + cache.mouth())
	var found := [["swap", worth], ["scrap", scrap], ["ammo", 1], ["medkit", 1]]
	_host.stock.open(cache, loot.to_global(at + cache.mouth()), found, "smugglers")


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
