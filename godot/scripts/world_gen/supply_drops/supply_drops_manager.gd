extends Node3D
## Periodic airborne supply drops, highway convoy ambushes, and horizon distress flares
## for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.
## In a shared world there is one of each for everybody, with one lot of guards: whoever runs the
## zombies says what is out there and what of it is open, see drop_rules.gd. Each player's game draws
## it. What is opened throws its loot on the ground: one of each thing, for whoever picks it up.

const Aim := preload("res://scripts/aim_use.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_ambush.gd")
const Flare := preload("res://scripts/world_gen/supply_drops/horizon_flare.gd")
const Rules := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Supply := preload("res://scripts/world_gen/interactive_props/logistics_supplies.gd").Supply
const Gadget := preload("res://scripts/throwables/gadget_pickup.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const Kind := Schedule.Kind
const PARTS := {&"drop": [Kind.DROP, 0], &"truck": [Kind.CONVOY, 0], &"wreck": [Kind.CONVOY, 1], &"cargo": [Kind.CONVOY, 2], &"stash": [Kind.FLARE, 0]}
const DRAWN := 120.0  # Metres to loot on the ground that is shown,
const UNDRAWN := 170.0  # and to what is put away again.
const LOOK_EVERY := 0.25
const ASK_AGAIN := 0.7
const HEARD := 60.0  # Who is this near is told that something has been opened.
const MINE_FOR := 4.0  # Seconds after asking, on a world from before loot was shared.
const PATIENCE := 4.0  # Seconds. A world from before this never answers.
const ASK_EVERY := 1.0
const INK := Color("FFF4D6")
const ORANGE := Color("FF8A2A")
const GOLD := Color("F7B317")


var host: Node
var zone: Node3D
var player: Node3D
var loot: Node
var trading: Node
var hud: LootHud
var drop: Drop
var convoy: Convoy
var flare: Flare
var fast := false
var last_reward: Dictionary = {}
var announced := ""
var radio_line := ""

var rules := Rules.new()

var _drop_wait := 0.0
var _convoy_wait := 0.0
var _flare_wait := 0.0
var _seen_slot: Dictionary[int, int] = {}
var _heard: Array = []  # What there is in the shared world, as Rules.pack() tells it, and when that was.
var _heard_at := 0.0
var _shown: Array[Array] = [[-1, 0], [-1, 0], [-1, 0]]  # Of each kind: which one is up here, and what of it is open.
var _knows := false
var _hush := PATIENCE
var _me := 0
var _teller := 0
var _ask_wait := 0.0
var _things: Dictionary[int, Dictionary] = {}  # What lies on the ground for everybody, as drop_loot.gd has it, with its node.
var _takes := false  # It also takes what somebody lays down.
var _lays := false  # The world we are in throws out loot that is everybody's.
var _asked_at: Dictionary[StringName, float] = {}
var _look_wait := 0.0
var _rule_spots: Array = []
var _drop_n := 0
var _convoy_n := 0
var _flare_n := 0
var _drop_linger := -1.0  # Seconds left once it is open.
var _drop_life := 0.0
var _convoy_life := 0.0
var _convoy_spent := false
var _offer := ""
var _layer: CanvasLayer
var _banner: Control
var _big: Label
var _small: Label
var _toast_left := 0.0
var _radio_voice: AudioStreamPlayer
var dice := RandomNumberGenerator.new()


static func boot(owner_play: Node, world: Node3D, who: Node3D, crates: Node, trade: Node) -> Node3D:
	var made := new()
	made.setup(owner_play, world, who, crates, trade)
	return made


func setup(owner_play: Node, world: Node3D, who: Node3D, crates: Node, trade: Node) -> void:
	name = "SupplyDrops"
	host = owner_play
	zone = world
	player = who
	loot = crates
	trading = trade
	dice.randomize()
	rules.setup(owner_play, world, _world_seconds)


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	hud = LootHud.new()
	hud.name = "SupplyDropHud"
	add_child(hud)
	drop = Drop.new()
	drop.setup(zone, Places.field_site(&"main_street"))
	add_child(drop)
	convoy = Convoy.new()
	convoy.setup(zone, Schedule.convoy_site(0), 0.0)
	add_child(convoy)
	# Drawing the two wrecks takes a while. Better now than in the middle of a fight.
	for wreck: Node3D in [Convoy.Convoy.truck(), Convoy.Convoy.escort()]:
		wreck.free()
	flare = Flare.new()
	flare.setup(zone, Places.field_site(&"camp"))
	add_child(flare)
	_radio_voice = AudioStreamPlayer.new()
	_radio_voice.name = "DropRadio"
	_radio_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(_radio_voice)
	if DisplayServer.get_name() != "headless":
		_build_banner()


func _process(delta: float) -> void:
	if drop:
		drop.tick(delta)
		_ask_for_drop(delta)
		_maybe_spill_drop()
		_tick_drop_life(delta)
	if convoy:
		convoy.tick(delta)
		_tick_convoy_life(delta)
	if flare:
		flare.tick(delta)
	_drop_wait -= delta
	_convoy_wait -= delta
	_flare_wait -= delta
	_tick_shared(delta)
	_tick_things(delta)
	if _alone():
		if drop and drop.phase == Drop.Phase.IDLE and _due(Kind.DROP, _drop_wait):
			force_drop()
		if convoy and not convoy.live and _due(Kind.CONVOY, _convoy_wait):
			force_convoy()
		if flare and not flare.live and _due(Kind.FLARE, _flare_wait):
			force_flare()
	_tick_banner(delta)
	_paint_maps()


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	if not free or player == null:
		hud.offer("", "")
		hud.progress(-1.0)
		_offer = ""
		if drop and drop.phase == Drop.Phase.UNLOCKING:
			drop.cancel_unlock()
		return
	var what := _aimed()
	var words := _words_for(what)
	if words == "":
		hud.offer("", "")
		hud.progress(-1.0)
		_offer = ""
		if drop and drop.phase == Drop.Phase.UNLOCKING:
			drop.cancel_unlock()
		return
	var detail := ""
	if drop and drop.phase == Drop.Phase.UNLOCKING:
		detail = "Pry  %.1fs" % maxf(drop.unlock_seconds - drop.unlocking, 0.0)
	hud.offer(key, words, GOLD, detail)
	if drop and drop.phase == Drop.Phase.UNLOCKING:
		hud.progress(drop.unlock_share())
	else:
		hud.progress(-1.0)
	_offer = words
	if pressed:
		_use(what)
	_maybe_spill_drop()


func offered() -> String:
	return hud.offered() if hud else ""


func _maybe_spill_drop() -> void:
	if drop and drop.phase == Drop.Phase.OPENED and not last_reward.get("drop_out", false):
		last_reward["drop_out"] = true
		_spill(&"drop")
		_play_chime()
		_tell_open(&"drop")


func force_drop(at := Vector3.INF) -> void:
	var site := at if at.is_finite() else Schedule.drop_site(_slot(Kind.DROP, _drop_n))
	_drop_n += 1
	_drop_wait = 8.0
	drop.fly_seconds = 1.2 if fast else Schedule.FLY
	drop.fall_seconds = 2.0 if fast else Schedule.FALL
	drop.unlock_seconds = 0.45 if fast else 3.2
	drop.site = site
	if not is_finite(drop.site.y):
		drop.site.y = Places.height_at(drop.site.x, drop.site.z)
	drop.start()
	last_reward.erase("drop_out")
	_drop_linger = -1.0
	_drop_life = _life_of(Kind.DROP, 12.0)
	_announce("AIRBORNE SUPPLY DROP", "Flyover inbound near %s" % Places.title_at(site.x, site.z))
	radio_line = "AIRBORNE SUPPLY DROP near %s" % Places.title_at(site.x, site.z)
	_radio_chatter(radio_line)
	_paint_maps()


func force_convoy(at := Vector3.INF, facing := INF) -> void:
	var which := _slot(Kind.CONVOY, _convoy_n)
	var site := at if at.is_finite() else Schedule.convoy_site(which)
	var yaw := facing if is_finite(facing) else Schedule.convoy_yaw(which)
	_convoy_n += 1
	_convoy_wait = 10.0
	convoy.setup(zone, site, yaw)
	convoy.raise()
	_convoy_life = _life_of(Kind.CONVOY, 14.0)
	_convoy_spent = false
	_announce("HIGHWAY CONVOY AMBUSH", "Disabled supply truck near %s" % Places.title_at(site.x, site.z))
	radio_line = "CONVOY AMBUSH near %s" % Places.title_at(site.x, site.z)
	_radio_chatter(radio_line)
	_paint_maps()


func force_flare(at := Vector3.INF, pack := false) -> void:
	var which := _slot(Kind.FLARE, _flare_n)
	var site := at if at.is_finite() else Schedule.flare_site(which)
	var cluster := pack or not at.is_finite() and Schedule.is_cluster(which)
	_flare_n += 1
	_flare_wait = 9.0
	flare.setup(zone, site)
	flare.raise(_life_of(Kind.FLARE, 8.0), cluster)
	var where := Places.title_at(site.x, site.z)
	var title := "DISTRESS FLARE" if cluster else "SCAVENGER FLARE"
	_announce(title, "Sky flare over %s" % where)
	radio_line = "%s over %s" % [title, where]
	_radio_chatter(radio_line)
	_paint_maps()


func map_spot() -> Vector2:
	return drop.map_spot() if drop else Vector2.INF


func convoy_map_spot() -> Vector2:
	return convoy.map_spot() if convoy else Vector2.INF


func flare_map_spot() -> Vector2:
	return flare.map_spot() if flare else Vector2.INF


func live_count() -> int:
	var n := 0
	if drop and drop.phase != Drop.Phase.IDLE:
		n += 1
	if convoy and convoy.live:
		n += 1
	if flare and flare.live:
		n += 1
	return n


func expire_live() -> void:
	if drop:
		drop.clear()
	if convoy:
		convoy.clear()
	if flare:
		flare.clear()
	_drop_linger = -1.0
	_drop_life = 0.0
	_convoy_life = 0.0
	_paint_maps()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _tick_drop_life(delta: float) -> void:
	if not _alone() or drop.phase == Drop.Phase.IDLE:
		return
	if drop.phase == Drop.Phase.OPENED:
		if _drop_linger < 0.0:
			_drop_linger = _linger_of(Kind.DROP, 1.6)
		_drop_linger -= delta
		if _drop_linger <= 0.0:
			drop.clear()
		return
	if drop.phase >= Drop.Phase.LANDED:
		_drop_life -= delta
		if _drop_life <= 0.0:
			drop.clear()


func _tick_convoy_life(delta: float) -> void:
	if not _alone() or not convoy.live:
		return
	if not _convoy_spent and convoy.cargo_open and convoy.truck_searched and convoy.wreck_searched:
		_convoy_spent = true
		_convoy_life = _linger_of(Kind.CONVOY, 2.0)
	_convoy_life -= delta
	if _convoy_life <= 0.0:
		convoy.clear()


## How long it lies there. It is gone by the time the next one is due, or whoever leaves it would miss that.
func _life_of(kind: Kind, hurried: float) -> float:
	return hurried if fast else minf(Schedule.LIFE[kind], Schedule.until_next(kind, _world_seconds()) - Schedule.DOWN[kind])


func _linger_of(kind: Kind, hurried: float) -> float:
	return hurried if fast else maxf(minf(Rules.LINGER, Schedule.until_next(kind, _world_seconds())), Rules.AT_LEAST)


# In a shared world

## Nobody else has a say in what is out there.
func _alone() -> bool:
	return _me == 0 or not _knows and _hush <= 0.0


## On the relay one of the players does. The dedicated server has rules of its own.
func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and host != null and host.get("is_keeper") == true


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if not Net.is_online():
		return
	var gone := _now() - _heard_at
	var lying := _things.duplicate(true)
	rules.adopt(_heard.map(func(row: Array) -> Array: return [row[0], row[1], row[2] + gone] + row.slice(3)))
	rules.loot.adopt(lying)
	_spread()


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"lays": true, "takes": true, "rows": rules.pack()}, from)
				for words: Dictionary in rules.loot.whole():
					_send(words, from)
		"open":
			if not _runs_world() or not ClanPass.number(data.get("kind")) or not ClanPass.number(data.get("part")):
				return
			var body: Variant = host.remotes.get(from)
			if is_instance_valid(body) and not body.is_down() and rules.open(int(data["kind"]), int(data["part"]), zone.to_local(body.global_position), 1.4):
				_spread()
		"put":
			var body: Variant = host.remotes.get(from)
			if _runs_world() and is_instance_valid(body):
				rules.loot.lay(data.get("row"), data.get("at"), zone.to_local(body.global_position))
		"take":
			if _runs_world() and ClanPass.number(data.get("id")):
				var body: Variant = host.remotes.get(from)
				var id := int(data["id"])
				if is_instance_valid(body) and not body.is_down() and not rules.loot.take(id, from, zone.to_local(body.global_position), 1.4) and not rules.loot.things.has(id):
					_send({"do": "gone", "ids": [id], "by": 0}, from)
		_:
			if Net.using_dedicated or not _runs_world() and int(host._keeper) in [0, from]:
				if data.get("rows") is Array:
					_lays = data.get("lays") == true
					_takes = _takes or data.get("takes") == true
					_hear(data["rows"])
				else:
					_hear_loot(data)


func _spread() -> void:
	var told := rules.pack()
	_send({"lays": true, "rows": told})
	_hear(told)


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_air", "op": "ow_air"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller: int = int(host.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me:
		_me = me
		_teller = teller
		_knows = false
		_hush = PATIENCE
		_heard = []
		rules.forget()
		_put_down()
		_lays = false
		_takes = false
		if me != 0:
			_send({"do": "hello"})
	elif teller != _teller:
		# Somebody else runs the zombies now. What they say goes from here on.
		_teller = teller
		if teller != 0 and teller != me:
			_knows = false
			_hush = PATIENCE
			_send({"do": "hello"}, teller)
	if _runs_world():
		_knows = true
		_lays = true
		_takes = true
		if rules.due(delta):
			_rule_spots = host._bodies().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
		if rules.tick(delta, _rule_spots):
			_spread()
		rules.loot.flush(func(words: Dictionary) -> void:
			_send(words.duplicate())
			_hear_loot(words))
	elif me != 0 and not _knows and _hush > 0.0:
		_hush -= delta
		if _hush <= 0.0:
			# No answer. One that comes late still says what that world can do, and it counts.
			_put_down()
			_lays = false
			_takes = false


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _put_down() -> void:
	expire_live()
	convoy.guarded = true
	flare.guarded = true
	_shown = [[-1, 0], [-1, 0], [-1, 0]]
	for id: int in _things.keys():
		_forget_thing(id)


func _hear(told: Array) -> void:
	if not _knows:
		_knows = true
		if _hush <= 0.0:
			_put_down()  # What was up was this game's own.
	_heard = Rules.checked(told)
	_heard_at = _now()
	for kind: int in Kind.values():
		var found := _heard.filter(func(each: Array) -> bool: return each[0] == kind)
		var row: Array = found[0] if not found.is_empty() else []
		var was := _shown[kind]
		if was[0] >= 0 and (row.is_empty() or row[1] != was[0]):
			[drop, convoy, flare][kind].clear()
			was[0] = -1
		if row.is_empty():
			continue
		if was[0] < 0:
			_raise_shared(kind, row)
			continue
		var fresh: int = row[3] & ~int(was[1])
		was[1] = row[3]
		for what: StringName in PARTS:
			if PARTS[what][0] == kind and fresh & 1 << int(PARTS[what][1]):
				_open(what, true)
	_paint_maps()


## One that has been there for a while is shown as it is by now, and what is open pays nobody.
func _raise_shared(kind: Kind, row: Array) -> void:
	var at := Schedule.site(kind, row[1])
	_shown[kind] = [row[1], row[3]]
	match kind:
		Kind.DROP:
			drop.guarded = false
			drop.asks = true
			force_drop(at)
			drop.skip_to(row[2])
		Kind.CONVOY:
			convoy.guarded = false
			force_convoy(at, Schedule.convoy_yaw(row[1]))
		Kind.FLARE:
			flare.guarded = false
			force_flare(at, Schedule.is_cluster(row[1]))
			flare.life_left = maxf(row[6] - row[2], 0.5)
	for what: StringName in PARTS:
		if PARTS[what][0] == kind and row[3] & 1 << int(PARTS[what][1]):
			_open(what, false)


func _is_near(kind: Kind) -> bool:
	return Rules.Held.flat(zone.to_local(player.global_position), Schedule.site(kind, _shown[kind][0])) < HEARD


# What lies on the ground for everybody

func _hear_loot(data: Dictionary) -> void:
	match data.get("do"):
		"spill":
			var found := Loot.checked(data.get("things"))
			for id: int in found:
				if not _things.has(id):
					_things[id] = found[id].merged({"node": null, "asked": -INF, "tries": 0})
			_draw_things(data.get("fresh") == true)
		"gone":
			if data.get("but") is Array:
				var left: Array = (data["but"] as Array).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))
				for id: int in _things.keys():
					if not id in left:
						_forget_thing(id)
			elif data.get("ids") is Array:
				for id: Variant in data["ids"]:
					if ClanPass.number(id) and _things.has(int(id)):
						_end_thing(int(id), ClanPass.number(data.get("by")) and int(data["by"]) == Net.local_id)


## Somebody has it now. `mine` if that is this player.
func _end_thing(id: int, mine: bool) -> void:
	var node: Variant = _things[id]["node"]
	_things.erase(id)
	if not is_instance_valid(node):
		return
	node.ask = Callable()
	if node is not Pickup:
		if not mine or not _hand_over(node):
			_put_out(node)
		return
	if mine:
		loot.take(node, true)
		return
	loot.loose.erase(node)
	node.leave()


## What goes into the field pack, on the belt or among the blueprints.
func _hand_over(node: Node3D) -> bool:
	if node is Supply:
		if host.logistics.collect(node):
			return true
		if CarParts.is_item(node.item):  # Their hands were full by then.
			lay_down([node.item, 1], node.global_position + Vector3.UP * 0.5, node.global_position)
		return false
	if node is Gadget:
		return host.throwables.take(node)
	return host.get_node(^"WeaponMods").take(node)


func _put_out(node: Node3D) -> void:
	if node is Supply:
		host.logistics.supplies.supplies.erase(node)
	loot.loose.erase(node)
	node.queue_free()


func _forget_thing(id: int) -> void:
	_put_thing_away(id)
	_things.erase(id)


func _put_thing_away(id: int) -> void:
	var node: Variant = _things[id]["node"]
	_things[id]["node"] = null
	if is_instance_valid(node):
		_put_out(node)


func _tick_things(delta: float) -> void:
	for id: int in _things:
		_things[id]["age"] += delta
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_draw_things(false)


## Only what is near is there to be seen, and only once there is ground for it to lie on.
func _draw_things(fresh: bool) -> void:
	if _things.is_empty() or loot == null or player == null:
		return
	var here := zone.to_local(player.global_position)
	for id: int in _things:
		var thing := _things[id]
		var gap := Rules.Held.flat(here, thing["at"])
		if is_instance_valid(thing["node"]):
			if gap > UNDRAWN:
				_put_thing_away(id)
			continue
		if gap > DRAWN:
			continue
		var from := zone.to_global(thing["from"])
		var at := Spill.settle(loot, from, zone.to_global(thing["at"]), zone.to_global(Vector3.UP * float(thing["water"])).y if is_finite(thing["water"]) else -INF)
		if not at.is_finite():
			thing["tries"] += 1
			if thing["tries"] < 20:
				continue
			at = zone.to_global(Vector3(thing["at"].x, Places.height_at(thing["at"].x, thing["at"].z), thing["at"].z))
		var node := Spill.put(host, thing["row"], from if fresh else at + Vector3.UP * 0.1, at, "Supply")
		if node:
			thing["node"] = node
			node.ask = _want.bind(id)


## This player reaches for it. Whoever runs the world says if it is still there.
func _want(id: int) -> void:
	if not _things.has(id) or _now() - float(_things[id]["asked"]) < ASK_AGAIN:
		return
	_things[id]["asked"] = _now()
	if _runs_world():
		rules.loot.take(id, Net.local_id, zone.to_local(player.global_position), 1.4)
	else:
		_send({"do": "take", "id": id}, _teller)


## Loot out of something else that is everybody's, such as the crate of a supply run. Places are in
## world metres. Only the game that runs the world has a say; one that is by itself does it all.
func spill(rows: Array, from: Vector3, spot: Vector3) -> void:
	if _runs_world():
		rules.loot.spill(rows, from, spot)
	elif not Net.is_online():
		spill_here(rows, from)


## Lays something big on the ground, at a place in the scene, for everybody if there is anybody.
func lay_down(row: Array, from: Vector3, at: Vector3) -> void:
	var spot := zone.to_local(at)
	if _runs_world():
		rules.loot.lay(row, WorldNet.pack_vec3(spot), zone.to_local(player.global_position))
	elif Net.is_online() and _takes:
		_send({"do": "put", "row": row, "at": WorldNet.pack_vec3(spot)}, _teller)
	else:
		Spill.put(host, row, from, at)


## True if the world we are in throws out loot for everybody. An older one does not.
func throws_out() -> bool:
	return _lays


## For this player only, because the world they are in does not know about loot on the ground.
func spill_here(rows: Array, from: Vector3) -> void:
	Spill.burst(host, zone.to_global(from), rows, "Supply", -INF, Loot.NEAR)


## Whoever runs the world is asked, and tells everybody.
func _ask(what: StringName) -> void:
	_asked_at[what] = _now()
	var part: Array = PARTS[what]
	if _runs_world():
		if rules.open(part[0], part[1], zone.to_local(player.global_position), 1.4):
			_spread()
	else:
		_send({"do": "open", "kind": part[0], "part": part[1]}, _teller)


## The latch has given way here, so now it can be opened for all.
func _ask_for_drop(delta: float) -> void:
	_ask_wait -= delta
	if drop.pried and _ask_wait <= 0.0:
		_ask_wait = ASK_EVERY
		_ask(&"drop")


func _aimed() -> StringName:
	var look := Aim.new(player)
	if drop and drop.waits():
		look.thing(&"drop", drop._crate)
	if flare and flare.waits():
		look.thing(&"stash", flare._stash)
	if convoy and convoy.live:
		if not convoy.cargo_open:
			look.area(&"cargo", convoy.truck.global_transform, AABB(Vector3(-1.25, 0.0, -2.95), Vector3(2.5, 2.3, 1.1)), Aim.REACH, convoy.truck)
		look.area(&"truck", convoy.truck.global_transform, AABB(Vector3(-1.25, 0.0, 0.7), Vector3(2.5, 2.3, 2.25)), Aim.REACH, convoy.truck)
		look.thing(&"wreck", convoy.wreck)
	var found: Variant = look.take()
	return found if found != null else &""


func _words_for(what: StringName) -> String:
	match what:
		&"drop": return "Unlocking Supply Crate" if drop.phase == Drop.Phase.UNLOCKING else "Unlock Supply Crate"
		&"stash": return "Search Distress Stash"
		&"cargo": return "Open Cargo Doors"
		&"truck": return "Empty Truck Cab" if convoy.truck_searched else "Search Armored Truck"
		&"wreck": return "Empty Escort Wreck" if convoy.wreck_searched else "Search Escort Wreck"
	return ""


func _use(what: StringName) -> void:
	match what:
		&"drop":
			if drop.begin_unlock():
				_reach_in()
		_:
			if convoy.truck_searched and what == &"truck" or convoy.wreck_searched and what == &"wreck":
				return
			_reach_in()
			if _alone():
				_open(what, true)
			else:
				_ask(what)


## A part of it opens, for whoever did it. `now` unless it has been open for a while already.
func _open(what: StringName, now: bool) -> void:
	var done := false
	match what:
		&"drop":
			last_reward["drop_out"] = not now
			if drop.phase < Drop.Phase.LANDED:
				drop.skip_to_landed()
			drop.finish_unlock()
			_maybe_spill_drop()
		&"stash":
			done = flare.open_stash()
		&"cargo":
			done = convoy.open_cargo()
		&"truck":
			done = convoy.search_truck()
		&"wreck":
			done = convoy.search_wreck()
	if done and now:
		_spill(what)
		_tell_open(what)


func _reach_in() -> void:
	if player and player.has_method("act"):
		player.act("loot")


## In a world of our own it comes out here. Otherwise whoever runs the world throws it out, for all.
func _spill(what: StringName) -> void:
	if not _alone() and (_lays or _now() - _asked_at.get(what, -INF) > MINE_FOR):
		return
	var kind: int = PARTS[what][0]
	var part: int = PARTS[what][1]
	var at: Vector3 = [drop.site, convoy.site, flare.site][kind]
	var rows := Loot.rows_of(kind, part, dice, Loot.bonus_now())
	var from := Loot.mouth(kind, part, at, convoy.yaw, zone.to_local(player.global_position))
	Spill.burst(host, zone.to_global(from), rows, "Supply", -INF, Loot.near_of(kind))
	last_reward[String(what)] = rows


func _tell_open(what: StringName) -> void:
	if not _alone() and not _is_near(PARTS[what][0]):
		return
	match what:
		&"drop": _announce("SUPPLY DROP OPENED", "Grab what it held")
		&"stash": _announce("DISTRESS STASH OPEN", "Grab what it held")
		&"cargo": _announce("CONVOY CARGO OPEN", "Grab what it held")


func _due(kind: Kind, wait: float) -> bool:
	if fast:
		return wait <= 0.0
	var now := _world_seconds()
	var which := Schedule.slot(kind, now)
	if _seen_slot.get(kind, -1) == which:
		return false
	_seen_slot[kind] = which
	return Schedule.age(kind, now) < Rules.FRESH


func _slot(kind: Kind, fallback: int) -> int:
	return fallback if fast else Schedule.slot(kind, _world_seconds())


func _world_seconds() -> float:
	if zone and zone.get("atmosphere"):
		return float(zone.atmosphere._seconds)
	return float(_drop_n + _convoy_n + _flare_n)


func _paint_maps() -> void:
	if host == null:
		return
	var field_hud: Variant = host.get("field_hud")
	if field_hud:
		field_hud.air_drop_at = map_spot()
		field_hud.convoy_at = convoy_map_spot()
		field_hud.flare_at = flare_map_spot()


func _announce(big: String, small: String) -> void:
	announced = big
	if _big:
		_big.text = big
		_small.text = small
		_banner.modulate.a = 1.0
		_toast_left = 4.0
	if player and player.get("_audio"):
		player._audio.play_cue("run_start")


func _radio_chatter(line: String) -> void:
	if _radio_voice and not WorldSfx.silent:
		_radio_voice.stream = Sounds.cue("radio")
		_radio_voice.volume_db = -8.0
		_radio_voice.play()
	var radio: Variant = host.get("radio") if host else null
	if radio and radio.has_method("hear_world"):
		radio.hear_world(line)


func _play_chime() -> void:
	if _radio_voice == null or WorldSfx.silent:
		return
	_radio_voice.stream = Sounds.cue("chime")
	_radio_voice.volume_db = -7.0
	_radio_voice.play()


func _build_banner() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 8
	_layer.name = "SupplyDropBanner"
	add_child(_layer)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 128.0
	_layer.add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.SUPPLY_DROP)
	_big = Label.new()
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.add_theme_font_size_override("font_size", 28)
	_big.add_theme_color_override("font_color", ORANGE)
	_big.position = Vector2(-220, 0)
	_big.size = Vector2(440, 34)
	HUD_PREFS.contrast_label(_big)
	_banner.add_child(_big)
	_small = Label.new()
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.add_theme_font_size_override("font_size", 16)
	_small.add_theme_color_override("font_color", INK)
	_small.position = Vector2(-220, 34)
	_small.size = Vector2(440, 24)
	_banner.add_child(_small)
	_banner.modulate.a = 0.0


func _tick_banner(delta: float) -> void:
	if _banner == null:
		return
	_toast_left = maxf(0.0, _toast_left - delta)
	_banner.modulate.a = 1.0 if _toast_left > 0.4 else _toast_left / 0.4
	_layer.visible = not Boot.map_open
