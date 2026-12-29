extends Node3D
## Periodic airborne supply drops, highway convoy ambushes, and horizon distress flares
## for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.
## In a shared world there is one of each for everybody, with one lot of guards: whoever runs the
## zombies says what is out there and what of it is open, see drop_rules.gd. Each player's game draws
## it and gives that player what they get out of it, if they were near when it was opened.

const Aim := preload("res://scripts/aim_use.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_ambush.gd")
const Flare := preload("res://scripts/world_gen/supply_drops/horizon_flare.gd")
const Rules := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const Display := preload("res://scripts/weapon_display.gd")
const Glow := preload("res://scripts/world_gen/rarity_glow.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const Kind := Schedule.Kind
const PARTS := {&"drop": [Kind.DROP, 0], &"truck": [Kind.CONVOY, 0], &"wreck": [Kind.CONVOY, 1], &"cargo": [Kind.CONVOY, 2], &"stash": [Kind.FLARE, 0]}
const SHARE := 30.0  # Metres. Who is this near when a part is opened gets what is in it.
const PATIENCE := 4.0  # Seconds. A world from before this never answers.
const ASK_EVERY := 1.0
const DROP_CASH := 180
const DROP_SCRAP := 45
const SEARCH_CASH := 40
const SEARCH_SCRAP := 12
const CARGO_CASH := 260
const CARGO_SCRAP := 70
const FLARE_CASH := 70
const FLARE_SCRAP := 18
const INK := Color("FFF4D6")
const ORANGE := Color("FF8A2A")
const GOLD := Color("F7B317")
const DROP_SKINS: Array[String] = ["ember_pulse", "cobalt_arc", "verdant_volt"]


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
var _guns: Dictionary[StringName, Dictionary] = {}  # What lies in the open: {node, gun, tier}.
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
		_maybe_pay_drop()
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
	_maybe_pay_drop()


func offered() -> String:
	return hud.offered() if hud else ""


func _maybe_pay_drop() -> void:
	if drop and drop.phase == Drop.Phase.OPENED and not last_reward.get("drop_paid", false):
		_pay_drop()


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
	last_reward.erase("drop_paid")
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
	rules.adopt(_heard.map(func(row: Array) -> Array: return [row[0], row[1], row[2] + gone] + row.slice(3)))
	_spread()


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"rows": rules.pack()}, from)
		"open":
			if not _runs_world() or not ClanPass.number(data.get("kind")) or not ClanPass.number(data.get("part")):
				return
			var body: Variant = host.remotes.get(from)
			if is_instance_valid(body) and not body.is_down() and rules.open(int(data["kind"]), int(data["part"]), zone.to_local(body.global_position), 1.4):
				_spread()
		_:
			if data.get("rows") is Array and (Net.using_dedicated or not _runs_world() and int(host._keeper) in [0, from]):
				_hear(data["rows"])


func _spread() -> void:
	var told := rules.pack()
	_send({"rows": told})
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
		if rules.tick(delta, host._bodies().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))):
			_spread()
	elif me != 0 and not _knows and _hush > 0.0:
		_hush -= delta
		if _hush <= 0.0:
			_put_down()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _put_down() -> void:
	expire_live()
	convoy.guarded = true
	flare.guarded = true
	_shown = [[-1, 0], [-1, 0], [-1, 0]]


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
				_open(what, _is_near(kind))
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
			# Never past the next one, which force_flare has seen to, nor longer than one burns in all.
			flare.life_left = maxf(minf(flare.life_left, Schedule.LIFE[kind] - row[2]), 0.5)
	for what: StringName in PARTS:
		if PARTS[what][0] == kind and row[3] & 1 << int(PARTS[what][1]):
			_open(what, false)


func _is_near(kind: Kind) -> bool:
	var here := zone.to_local(player.global_position)
	return not player.dying and Rules.Held.flat(here, Schedule.site(kind, _shown[kind][0])) < SHARE


## Whoever runs the world is asked, and tells everybody.
func _ask(what: StringName) -> void:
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
	for what: StringName in _guns.keys():
		if is_instance_valid(_guns[what]["node"]):
			# What it lies in may be in front of it.
			var shape := Aim.outline(_guns[what]["node"])
			look.area(what, shape[0], shape[1], Aim.REACH, drop._body if what == &"drop_gun" else convoy.truck)
		else:
			_guns.erase(what)  # Gone with what it lay in.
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
		&"drop_gun", &"cargo_gun": return "Pick Up %s [%s]" % [Glass.title(_guns[what]["gun"]), Rarity.tier_name(_guns[what]["tier"])]
		&"cargo": return "Open Cargo Doors"
		&"truck": return "Empty Truck Cab" if convoy.truck_searched else "Search Armored Truck"
		&"wreck": return "Empty Escort Wreck" if convoy.wreck_searched else "Search Escort Wreck"
	return ""


func _use(what: StringName) -> void:
	match what:
		&"drop":
			if drop.begin_unlock():
				_reach_in()
		&"drop_gun", &"cargo_gun":
			_take_gun(what)
		_:
			if convoy.truck_searched and what == &"truck" or convoy.wreck_searched and what == &"wreck":
				return
			_reach_in()
			if _alone():
				_open(what, true)
			else:
				_ask(what)


## A part of it opens, for whoever did it. `mine` if this player gets what is in it.
func _open(what: StringName, mine: bool) -> void:
	match what:
		&"drop":
			last_reward["drop_paid"] = not mine
			if drop.phase < Drop.Phase.LANDED:
				drop.skip_to_landed()
			drop.finish_unlock()
			_maybe_pay_drop()
		&"stash":
			if flare.open_stash() and mine:
				_pay_flare()
		&"cargo":
			if convoy.open_cargo() and mine:
				_pay_cargo()
		&"truck":
			if convoy.search_truck() and mine:
				_pay_search("truck")
		&"wreck":
			if convoy.search_wreck() and mine:
				_pay_search("wreck")


func _reach_in() -> void:
	if player and player.has_method("act"):
		player.act("loot")


func _pay_drop() -> void:
	last_reward["drop_paid"] = true
	var bonus := Events.get_night_loot_bonus()
	var cash := int(round(DROP_CASH * bonus))
	var scrap := int(round(DROP_SCRAP * bonus))
	_grant_cash(cash)
	_grant_scrap(scrap)
	_grant_kit(bonus)
	var gun: String = Pickup.RARE[dice.randi() % Pickup.RARE.size()]
	var tier := Rarity.roll("supply_drop", dice, bonus > 1.0)
	_lay_gun(&"drop_gun", drop._crate, gun, tier, Vector3(0, 0.77, 0), false)
	var skin := _grant_drop_skin(gun)
	last_reward["drop"] = {"cash": cash, "scrap": scrap, "gun": gun, "tier": tier, "skin": skin}
	_play_chime()
	_announce("SUPPLY DROP OPENED", _gun_words(gun, tier))


func _pay_flare() -> void:
	var bonus := Events.get_night_loot_bonus()
	var cash := int(round(FLARE_CASH * bonus))
	var scrap := int(round(FLARE_SCRAP * bonus))
	_grant_cash(cash)
	_grant_scrap(scrap)
	_grant_kit(bonus)
	last_reward["flare"] = {"cash": cash, "scrap": scrap}
	_announce("DISTRESS STASH OPEN", "+$%d  +%d Scrap" % [cash, scrap])


func _pay_search(which: String) -> void:
	var bonus := Events.get_night_loot_bonus()
	var cash := int(round(SEARCH_CASH * bonus * Weekly.cash_scale("convoy")))
	var scrap := int(round(SEARCH_SCRAP * bonus))
	_grant_cash(cash)
	_grant_scrap(scrap)
	if player and player.has_method("add_ammo"):
		player.add_ammo()
	last_reward[which] = {"cash": cash, "scrap": scrap}


func _pay_cargo() -> void:
	var bonus := Events.get_night_loot_bonus()
	var cash := int(round(CARGO_CASH * bonus * Weekly.cash_scale("convoy")))
	var scrap := int(round(CARGO_SCRAP * bonus))
	_grant_cash(cash)
	_grant_scrap(scrap)
	_grant_kit(bonus)
	if player and player.has_method("add_ammo"):
		player.add_ammo()
	var pool: Array[String] = Pickup.HEAVY if bonus > 1.0 else Pickup.RARE
	var gun: String = pool[dice.randi() % pool.size()]
	var tier := Rarity.roll("supply_drop", dice, bonus > 1.0)
	_lay_gun(&"cargo_gun", convoy.truck, gun, tier, Vector3(0, 0.63, -2.84), true)
	last_reward["cargo"] = {"cash": cash, "scrap": scrap, "gun": gun, "tier": tier}
	_announce("CONVOY CARGO OPEN", _gun_words(gun, tier))


func _grant_kit(bonus: float) -> void:
	if player == null:
		return
	if player.has_method("add_ammo"):
		player.add_ammo()
	if player.has_method("heal"):
		player.heal(35.0 * bonus)
	if player.has_method("add_armor"):
		player.add_armor(20.0 * bonus)


## It lies there in the colours of its rarity until it is taken: flat on the foam of the crate, or
## on the step of the truck, leaning against the load.
func _lay_gun(what: StringName, on: Node3D, gun: String, tier: int, at: Vector3, leans: bool) -> void:
	var lies := Node3D.new()
	lies.name = "LaidGun"
	var shown := Display.model(gun)
	lies.add_child(shown)
	Glow.dress(shown, tier)
	var size := shown.scale.x
	var turn := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 0.3) if leans else Basis(Vector3.RIGHT, PI * 0.5)
	shown.basis = turn.scaled(Vector3.ONE * size)
	var room := Display.bounds(shown, shown.transform)
	shown.position = -Vector3(room.get_center().x, room.position.y, room.get_center().z)
	if not leans and room.size.x > 1.2:
		at.y = 0.88  # A long one lies across the rim.
	lies.position = at
	on.add_child(lies)
	var light := Glow.light(tier, room.size.x)
	light.position = at + Vector3.UP * room.size.y * 0.5
	on.add_child(light)
	_guns[what] = {"node": lies, "gun": gun, "tier": tier, "lights": [light]}
	if not leans:  # The roof of the truck is over the other.
		var beam := Beam.new()
		beam.setup(tier, at.y + 0.3)
		on.add_child(beam)
		_guns[what]["lights"].append(beam)


func _take_gun(what: StringName) -> void:
	var row := _guns[what]
	_guns.erase(what)
	for one: Node in [row["node"]] + row["lights"]:
		one.queue_free()
	_reach_in()
	if player and player.has_method("take_weapon"):
		player.take_weapon(row["gun"], row["tier"])
	if hud:
		hud.toast(_gun_words(row["gun"], row["tier"]), Rarity.color_of(row["tier"]))


static func _gun_words(gun: String, tier: int) -> String:
	return "%s %s" % [Rarity.tier_name(tier).capitalize(), Glass.title(gun)]


func _grant_drop_skin(kind: String) -> String:
	if not WeaponBuild.can_finish(kind):
		kind = "m4"
	for skin in DROP_SKINS:
		if Career.finish_unlocked(kind, skin):
			continue
		if Career.grant_finish(kind, skin):
			return skin
	for other: String in Weapons.ORDER:
		if other == "" or other == kind or not WeaponBuild.can_finish(other):
			continue
		for skin in DROP_SKINS:
			if Career.finish_unlocked(other, skin):
				continue
			if Career.grant_finish(other, skin):
				return skin
	return ""


func _grant_cash(amount: int) -> void:
	if trading and trading.has_method("add_cash"):
		trading.add_cash(amount, "supply")
	last_reward["cash"] = int(last_reward.get("cash", 0)) + amount


func _grant_scrap(amount: int) -> void:
	if trading and trading.has_method("add_scrap"):
		trading.add_scrap(amount, "supply")
	last_reward["scrap"] = int(last_reward.get("scrap", 0)) + amount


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
