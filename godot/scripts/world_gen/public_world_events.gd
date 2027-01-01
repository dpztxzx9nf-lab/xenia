class_name PublicWorldEvents
extends Node3D
## What goes on in the world just now, one event after the other, and what the night is worth.
##
## Which event it is, where and when all follow from the world's clock alone, so every game that
## shares it has the same one: a heavy supply drop, a horde that walks through a town, a freighter
## that came down, or a flash sale at a Black Market stall. Each is announced as it begins, and the
## drop and the horde are two minutes away then, which is time to get there.
##
## What its crates hold comes out once, for everybody. What is open and what became of the horde is
## for whoever runs the world to say, see event_rules.gd. The dedicated server has this node too, for
## the infected that hang about a crash or a drop.
##
##   PublicWorldEvents.get_night_loot_bonus()  # 1.0 by day, 2.0 after sunset until dawn

const Aim := preload("res://scripts/aim_use.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const Rules := preload("res://scripts/world_gen/event_rules.gd")
const Sale := preload("res://scripts/black_market/flash_sale.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Wreck := preload("res://scripts/world_gen/supply_drops/crash_wreck.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

enum Kind { NONE, CRASH_SITE, NIGHT_DROP, BLACKOUT, MIGRATION, FLASH_SALE }  # Kept in this order for what counts on it. No blackout comes round any more.
enum Phase { IDLE, LIVE, DONE, OVER }  # DONE is for those who were there, OVER for everybody else.

const SLOT_SECONDS := 540.0
const LEAD := 120.0  # From the word on the radio until the crate is down, or the horde in the town.
const ROUND: Array[Kind] = [Kind.NIGHT_DROP, Kind.MIGRATION, Kind.CRASH_SITE, Kind.FLASH_SALE]
const DAY := 2880.0  # Seconds, as world_atmosphere.gd has it.
const EVENING := Vector2(18.5, 24.0)  # Then the hordes have bases to go to.
const FRESH := 25.0  # Whoever comes later than this into an event is not told that it is two minutes away.
const NEAR := 90.0  # Who is this near when it ends had a part in it,
const EARSHOT := 700.0  # and who is this near hears about it.
const PACK_SPREAD := 16.0
const PACK_WAKE := 150.0
const PACK_SLEEP := 210.0
const CRASH_PACK := 8
const DROP_PACK := 7
const NIGHT_MULT := 2.0
const NIGHT_SAID := 12.0  # Seconds that the screen says so, when night falls.
const ALERT_NIGHT := 1.22
const NEWS := &"event"
const PATIENCE := 4.0  # Seconds. A world from before this never answers.
const ASK_EVERY := 1.0
const GOLD := Color("F7B317")

const CRASH_SITES: Array[Array] = [
	[&"camp", 70.0, 48.0],
	[&"airfield", 88.0, 78.0],
	[&"lighthouse", -36.0, 68.0],
]
const DROP_SITES: Array[Array] = [
	[&"main_street", -30.0, 130.0],
	[&"timber_lodge", -52.0, -34.0],
	[&"desert_rose_motel", 10.0, -62.0],
	[&"kelp_bay_port", -40.0, -40.0],
	[&"kelp_bay_city", 0.0, 0.0],
	[&"maple_heights", 62.0, -4.0],
	[&"millbrook", 38.0, -18.0],
	[&"cinder_ridge", -84.0, 84.0],
	[&"silver_gulch", -60.0, 44.0],
	[&"gull_cove", -70.0, 8.0],
]
## Not the camp, as hordes go round it, nor the lookout, which has no more than a track.
const TOWNS: Array[StringName] = [
	&"main_street", &"timber_lodge", &"kelp_bay_port", &"desert_rose_motel", &"kelp_bay_city", &"millbrook",
	&"maple_heights", &"silver_gulch", &"airfield", &"gull_cove", &"cinder_ridge", &"lighthouse",
]
## The order in which the hosts of the radio stations know the places.
const BLACKOUT_POIS: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"fire_lookout",
	&"desert_rose_motel", &"airfield", &"kelp_bay_port", &"lighthouse", &"kelp_bay_city", &"maple_heights",
	&"millbrook",
	&"cinder_ridge",
	&"silver_gulch",
	&"gull_cove",
]
const TITLES := {
	Kind.CRASH_SITE: "Cargo plane down",
	Kind.NIGHT_DROP: "Heavy supply drop",
	Kind.MIGRATION: "Horde on the move",
	Kind.FLASH_SALE: "Black Market flash sale",
}
const TINTS := {Kind.CRASH_SITE: UiKit.AMBER, Kind.NIGHT_DROP: Color("FF8A2A"), Kind.MIGRATION: UiKit.BAD, Kind.FLASH_SALE: Color("FF5C86")}

## Last hour any live world reported. Other systems read the night bonus from this.
static var _hour := 9.0
static var _night := false

var zone: Node3D
var player: Node3D
var host: Node
var draws := true
var rules: Rules  # The say that this game has when it runs the world, or is by itself.
var hud: LootHud

var kind := Kind.NONE
var phase := Phase.IDLE
var slot := -1
var site := Vector3.ZERO
var poi := &""
var open := 0  # One bit for each crate.
var fate := Rules.Fate.NONE
var forced := false

var _drop: Drop
var _wreck: Wreck
var _down := false
var _band := -1
var _told: Array = []  # What whoever runs the world said last.
var _me := 0
var _teller := 0
var _knows := false
var _hush := PATIENCE
var _ask_wait := 0.0
var _track_wait := 0.0
var _layer: CanvasLayer
var _pill: Label
var _pulse := 0.0  # Seconds of this night that the player has seen.


static func is_night_hour(hour: float) -> bool:
	var phase := WorldAtmosphere.phase_at(hour)
	return phase == WorldAtmosphere.Phase.NIGHT or phase == WorldAtmosphere.Phase.DUSK


static func night_multiplier_at(hour: float) -> float:
	return NIGHT_MULT if is_night_hour(hour) else 1.0


static func refresh_night_from_hour(hour: float) -> void:
	_hour = hour
	_night = is_night_hour(hour)


## 1.0 by day, 2.0 after sunset until dawn. Loot rollers and score can query this.
static func get_night_loot_bonus() -> float:
	return NIGHT_MULT if _night else 1.0


static func night_multiplier() -> float:
	return get_night_loot_bonus()


static func score_for(base: int) -> int:
	return maxi(0, int(round(float(base) * night_multiplier())))


static func alertness_scale() -> float:
	return ALERT_NIGHT if _night else 1.0


static func slot_of(clock: float) -> int:
	return int(floor(maxf(clock, 0.0) / SLOT_SECONDS))


static func age_of(clock: float) -> float:
	return fposmod(maxf(clock, 0.0), SLOT_SECONDS)


static func kind_of_slot(which: int) -> Kind:
	var what := ROUND[posmod(which, ROUND.size())]
	return Kind.CRASH_SITE if what == Kind.MIGRATION and _in_evening(which) else what


static func _in_evening(which: int) -> bool:
	var from := fposmod(which * SLOT_SECONDS, DAY) / DAY * 24.0
	var to := from + SLOT_SECONDS / DAY * 24.0
	return from < EVENING.y and to > EVENING.x


static func site_of_slot(which: int, what: Kind) -> Vector3:
	match what:
		Kind.CRASH_SITE:
			return Places.stand(CRASH_SITES[posmod(which / 2 + 1, CRASH_SITES.size())])
		Kind.NIGHT_DROP:
			return Places.stand(DROP_SITES[posmod(which / 4 * 3 + 2, DROP_SITES.size())])
		Kind.MIGRATION:
			return Places.field_site(poi_of_slot(which, what))
		Kind.FLASH_SALE:
			return Sale.spot_of(Sale.of(which)["place"])
	return Vector3.ZERO


static func poi_of_slot(which: int, what: Kind) -> StringName:
	match what:
		Kind.CRASH_SITE:
			return CRASH_SITES[posmod(which / 2 + 1, CRASH_SITES.size())][0]
		Kind.NIGHT_DROP:
			return DROP_SITES[posmod(which / 4 * 3 + 2, DROP_SITES.size())][0]
		Kind.MIGRATION:
			return TOWNS[posmod(which / 8 * 5 + 3, TOWNS.size())]
	return &""


static func pack_count_for(what: Kind) -> int:
	return CRASH_PACK if what == Kind.CRASH_SITE else DROP_PACK if what == Kind.NIGHT_DROP else 0


static func crates_of(what: Kind) -> int:
	return Wreck.CRATES.size() if what == Kind.CRASH_SITE else 1 if what == Kind.NIGHT_DROP else 0


## In world metres, on the ground.
static func crate_spot(which: int, what: Kind, part: int) -> Vector3:
	return _crate_at(site_of_slot(which, what), what, part)


static func _crate_at(at: Vector3, what: Kind, part: int) -> Vector3:
	if what != Kind.CRASH_SITE:
		return at
	var off := Basis(Vector3.UP, _wreck_yaw(at)) * Wreck.CRATES[part]
	return Vector3(at.x + off.x, Places.height_at(at.x + off.x, at.z + off.z), at.z + off.z)


## Along the slope, so that neither half hangs in the air.
static func _wreck_yaw(at: Vector3) -> float:
	var best := 0.0
	var least := INF
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0)
		var most := -INF
		var low := INF
		for far: float in [-14.0, -7.0, 0.0, 7.0]:
			var high := Places.height_at(at.x + way.x * far, at.z + way.y * far)
			most = maxf(most, high)
			low = minf(low, high)
		if most - low < least - 0.05:
			least = most - low
			best = atan2(way.x, way.y)
	return best


## What comes out of it, as loot_spill.gd has it. More than out of any other crate, as everybody in the
## world has been told where it is.
static func loot_of(what: Kind, part: int, dice: RandomNumberGenerator, bonus: float) -> Array:
	var night := bonus > 1.0
	var gun := func(pool: Array[String]) -> Array:
		return ["gun", 1, pool[dice.randi() % pool.size()], Rarity.roll("night_bonus", dice, night)]
	var plan: Array = ["blueprint", 1, Registry.ORDER[dice.randi() % Registry.ORDER.size()]]
	match what:
		Kind.NIGHT_DROP:
			return [["cash", roundi(300 * bonus)], ["scrap", roundi(70 * bonus)], ["ammo", 2], ["medkit", 2], ["armor", 50], gun.call(Pickup.HEAVY), gun.call(Pickup.RARE), plan]
		Kind.CRASH_SITE:
			if part == 0:
				return [["cash", roundi(140 * bonus)], ["scrap", roundi(60 * bonus)], ["ammo", 1], gun.call(Pickup.RARE)]
			return [["cash", roundi(100 * bonus)], ["medkit", 2], ["armor", 50], plan]
		Kind.MIGRATION:
			return [["cash", roundi(280 * bonus)], ["scrap", roundi(40 * bonus)], ["ammo", 2], gun.call(Pickup.RARE), plan]
	return []


func setup(world: Node3D, who: Node3D = null, owner_play: Node = null, show := true) -> void:
	name = "PublicWorldEvents"
	zone = world
	player = who
	host = owner_play
	draws = show


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	if not draws:
		return
	hud = LootHud.new()
	hud.name = "EventHud"
	add_child(hud)
	_drop = Drop.new()
	_drop.setup(zone, Vector3.ZERO)
	add_child(_drop)
	if host:
		rules = Rules.new()
		rules.setup(host, zone, world_clock, _throw_out)
	if DisplayServer.get_name() != "headless":
		_build_hud()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func live() -> bool:
	return phase == Phase.LIVE and kind != Kind.NONE


## Infected hang about it, and they stay when it has been emptied.
func guarded() -> bool:
	return phase != Phase.IDLE and pack_count_for(kind) > 0


func map_spot() -> Vector2:
	return Vector2(site.x, site.z) if live() else Vector2.INF


## What the stalls sell for less now: {place, gun, deals, ...}, or nothing.
func sale() -> Dictionary:
	return Sale.of(slot) if live() and kind == Kind.FLASH_SALE else {}


func seconds_left() -> float:
	return SLOT_SECONDS - age_of(world_clock())


func pack_row() -> Dictionary:
	var row := {"at": site, "spread": PACK_SPREAD, "count": pack_count_for(kind), "left": 0, "rest": 0.0,
		"awake": false, "wake": PACK_WAKE, "sleep": PACK_SLEEP, "public_event": true}
	return row if guarded() else row.merged({"at": Vector3.ZERO, "count": 0, "rest": 99999.0, "due": 0}, true)


## Keep a reserved pack at the end of the world's pack list in step with the live event.
func bind_pack(packs: Array) -> int:
	var index := pack_index(packs)
	if index < 0:
		packs.append(pack_row())
		index = packs.size() - 1
	var pack: Dictionary = packs[index]
	var row := pack_row()
	var moved: bool = pack.get("at", Vector3.ZERO) != row["at"] or int(pack.get("count", 0)) != int(row["count"])
	pack["at"] = row["at"]
	pack["spread"] = row["spread"]
	pack["count"] = row["count"]
	pack["wake"] = row["wake"]
	pack["sleep"] = row["sleep"]
	pack["public_event"] = true
	if not guarded():
		pack["rest"] = 99999.0
		pack["due"] = 0
	elif moved:
		pack["rest"] = 0.0
		pack["met"] = false
		pack["awake"] = false
		pack["left"] = 0
		pack["due"] = 0
	packs[index] = pack
	return index


static func pack_index(packs: Array) -> int:
	# Hardly anything is ever put behind it.
	for i in range(maxi(packs.size() - 3, 0), packs.size()):
		if packs[i].get("public_event", false):
			return i
	for i in packs.size():
		if packs[i].get("public_event", false):
			return i
	return -1


func world_clock() -> float:
	return float(zone.atmosphere._seconds) if zone and zone.get("atmosphere") else 0.0


func tick(delta: float) -> void:
	if zone and zone.get("atmosphere"):
		refresh_night_from_hour(zone.atmosphere.time_of_day)
	if not forced and slot_of(world_clock()) != slot:
		var now := slot_of(world_clock())
		_begin(kind_of_slot(now), now, site_of_slot(now, kind_of_slot(now)))
	if not draws:
		return
	_tick_shared(delta)
	_tick_stage(delta)
	_tick_hud(delta)
	if host and host.get("field_hud"):
		host.field_hud.news = News.rows()


## For the tests and the pictures: this one, here and now.
func force(what: Kind, at := Vector3.INF) -> void:
	forced = true
	var which := maxi(slot, 0)
	_begin(what, which, at if at.is_finite() else site_of_slot(which, what))


func expire() -> void:
	_clear_stage()
	News.forget(NEWS)
	phase = Phase.IDLE
	kind = Kind.NONE
	forced = false


# The event itself

func _begin(what: Kind, which: int, at: Vector3) -> void:
	expire()
	forced = what != kind_of_slot(which) or at != site_of_slot(which, what)
	kind = what
	slot = which
	site = at
	poi = poi_of_slot(which, what)
	phase = Phase.LIVE
	open = 0
	fate = Rules.Fate.NONE
	_band = -1
	_down = false
	if not draws:
		return
	match kind:
		Kind.CRASH_SITE:
			_wreck = Wreck.new()
			_wreck.position = site
			_wreck.rotation.y = _wreck_yaw(site)
			add_child(_wreck)
			var turn := Basis(Vector3.UP, _wreck.rotation.y)
			_wreck.build(func(spot: Vector3) -> float:
				var out := site + turn * spot
				return Places.height_at(out.x, out.z) - site.y, _wind())
		Kind.NIGHT_DROP:
			_drop.site = site
	_announce_start()
	# Word of it may have come before this game's own clock got here.
	if not _told.is_empty() and _told[0] == slot:
		_hear(_told)


func _wind() -> Vector3:
	var air: Variant = zone.get("atmosphere") if zone else null
	return air.weather.wind() if air and air.get("weather") else Vector3.ZERO


func _place() -> String:
	return Places.place_name(poi) if poi != &"" else Places.title_at(site.x, site.z)


func _announce_start() -> void:
	var age := age_of(world_clock())
	var fresh := age < FRESH
	var what := {"title": TITLES.get(kind, "World event"), "at": site, "tint": TINTS.get(kind, UiKit.AMBER)}
	match kind:
		Kind.NIGHT_DROP:
			what.merge({"line": "Coming down at %s" % _place(), "voice": "drop_%s" % poi if fresh else ""})
			if age < LEAD:
				what["ends"] = LEAD - age
		Kind.MIGRATION:
			what.merge({"line": "Heading for %s" % _place(), "voice": "horde_%s" % poi if fresh else ""})
			if age < LEAD:
				what["ends"] = LEAD - age
		Kind.CRASH_SITE:
			what.merge({"line": "Outside %s. The cargo is there for whoever comes first" % _place(), "voice": "crash_%s" % poi if fresh else "", "ends": SLOT_SECONDS - age})
		Kind.FLASH_SALE:
			var deal := Sale.of(slot)
			what.merge({"line": "%s for $%d at %s" % [Weapons.spec(deal["gun"])["label"], deal["deals"]["rare:" + deal["gun"]], deal["place"]], "voice": deal["voice"] if fresh else "", "ends": SLOT_SECONDS - age})
	News.tell(NEWS, what)


func _tick_stage(delta: float) -> void:
	if _wreck:
		_wreck.tick(delta)
	if kind == Kind.NIGHT_DROP and phase != Phase.IDLE:
		_tick_drop(delta)
	_track_wait -= delta
	if kind == Kind.MIGRATION and live() and _track_wait <= 0.0:
		_track_wait = 0.5
		_track_horde()


func _tick_drop(delta: float) -> void:
	var age := age_of(world_clock()) if not forced else LEAD + 1.0
	var flown := age - (LEAD - _drop.fly_seconds - _drop.fall_seconds)
	if _drop.phase == Drop.Phase.IDLE and flown >= 0.0:
		_drop.guarded = false
		_drop.asks = true
		_drop.start()
		_drop.skip_to(flown)
		if open:
			_drop.skip_to_landed()
			_drop.finish_unlock()
	_drop.tick(delta)
	if not _down and _drop.phase >= Drop.Phase.LANDED:
		_down = true
		if live():
			News.tell(NEWS, {"title": "Supply drop is down", "line": "At %s, and the infected heard it land" % _place(), "ends": SLOT_SECONDS - age, "say": age < LEAD + FRESH})
	_ask_wait -= delta
	if _drop.pried and _ask_wait <= 0.0 and live():
		_ask_wait = ASK_EVERY
		_ask(0)


## The marker goes with them.
func _track_horde() -> void:
	if host == null or _band < 0 or host.get("hordes") == null:
		return
	for row: Array in host.horde_view._rows.call() if host.horde_view else []:
		if int(row[0]) == _band:
			site = Vector3(row[1], Places.height_at(row[1], row[2]), row[2])
			News.tell(NEWS, {"at": site, "line": "%d infected, near %s" % [int(row[4]), Places.title_at(site.x, site.z)]})


func _clear_stage() -> void:
	if _wreck:
		_wreck.queue_free()
		_wreck = null
	if _drop:
		_drop.clear()


## All there was to it is done. `words` are for those near enough to care.
func _finish(title: String, line: String, voice: String) -> void:
	var gap := _gap()
	phase = Phase.DONE if gap < NEAR else Phase.OVER
	if gap < EARSHOT:
		News.over(NEWS, title, line, voice)
	else:
		News.forget(NEWS)


func _gap() -> float:
	if player == null or not is_instance_valid(player):
		return INF
	var here := zone.to_local(player.global_position)
	return Vector2(here.x - site.x, here.z - site.z).length()


# With everybody else in the world

func _alone() -> bool:
	return _me == 0 or not _knows and _hush <= 0.0


## On the relay one of the players does. The dedicated server has rules of its own.
func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and host != null and host.get("is_keeper") == true


func _tick_shared(delta: float) -> void:
	if rules == null:
		return
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(host.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		_knows = false
		_hush = PATIENCE
		if not _runs_world():
			rules.forget()
			if me != 0:
				_send({"do": "hello"}, teller)
	if _me != 0 and not _runs_world() and not _knows:
		_hush -= delta
	if (_alone() or _runs_world()) and not forced:
		if rules.tick(delta):
			_spread()


func _spread() -> void:
	var told := rules.pack()
	if _runs_world():
		_send({"event": told})
	_hear(told)


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if rules:
		rules.adopt(_told)


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"event": rules.pack()}, from)
		"open":
			var body: Variant = host.remotes.get(from)
			if _runs_world() and ClanPass.number(data.get("part")) and is_instance_valid(body) and not body.is_down() and rules.ask(int(data["part"]), zone.to_local(body.global_position), 1.4):
				_spread()
		_:
			if data.has("event") and (Net.using_dedicated or not _runs_world() and int(host._keeper) in [0, from]):
				var told := Rules.checked(data["event"])
				if not told.is_empty():
					_knows = true
					_hear(told)


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_job", "op": "ow_job"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _hear(told: Array) -> void:
	_told = told
	if forced or told[0] != slot or phase == Phase.IDLE:
		return
	_band = told[2]
	var fresh: int = told[1] & ~open
	open = told[1]
	for part in crates_of(kind):
		if fresh & 1 << part:
			_show_open(part)
	if live() and crates_of(kind) > 0 and open == (1 << crates_of(kind)) - 1:
		_finish("Supply drop emptied" if kind == Kind.NIGHT_DROP else "Wreck picked clean", "It is all on the ground now", "drop_over")
	if told[3] != fate:
		fate = told[3]
		if live() and fate == Rules.Fate.FELL:
			_finish("Horde put down", "The last of them dropped what they carried", "horde_over")
		elif live() and fate == Rules.Fate.GONE:
			_finish("Horde has moved on", "It went its own way", "horde_gone")


func _show_open(part: int) -> void:
	if kind == Kind.CRASH_SITE and _wreck:
		_wreck.open(part)
	elif kind == Kind.NIGHT_DROP and _drop.phase != Drop.Phase.IDLE:
		if _drop.phase < Drop.Phase.LANDED:
			_drop.skip_to_landed()
		_drop.finish_unlock()


func _ask(part: int) -> void:
	var here := zone.to_local(player.global_position)
	if forced:
		# Nobody else has this one.
		if open & 1 << part == 0:
			_throw_out(loot_of(kind, part, RandomNumberGenerator.new(), get_night_loot_bonus()), _crate_at(site, kind, part) + Vector3.UP * 0.85, here)
			open |= 1 << part
			_show_open(part)
	elif _alone() or _runs_world():
		if rules.ask(part, here, 1.4):
			_spread()
	else:
		_send({"do": "open", "part": part}, _teller)


func _throw_out(rows: Array, from: Vector3, spot: Vector3) -> void:
	if host == null or host.get("supply_drops") == null:
		return
	if _runs_world():
		host.supply_drops.spill(rows, from, spot)
	else:
		host.supply_drops.spill_here(rows, from)


# The key

func offered() -> String:
	return hud.offered() if hud else ""


func tick_key(free: bool, key: String, pressed: bool) -> void:
	var what := _aimed() if free and player and phase != Phase.IDLE else -1
	if what < 0:
		hud.offer("", "")
		hud.progress(-1.0)
		if _drop.phase == Drop.Phase.UNLOCKING:
			_drop.cancel_unlock()
		return
	if kind == Kind.CRASH_SITE:
		hud.offer(key, "Open Cargo Crate", GOLD, "")
		if pressed:
			_reach_in()
			_ask(what)
		return
	var prying: bool = _drop.phase == Drop.Phase.UNLOCKING
	hud.offer(key, "Unlocking Supply Crate" if prying else "Unlock Supply Crate", GOLD, "Pry  %.1fs" % maxf(_drop.unlock_seconds - _drop.unlocking, 0.0) if prying else "")
	hud.progress(_drop.unlock_share() if prying else -1.0)
	if pressed and _drop.begin_unlock():
		_reach_in()


func _reach_in() -> void:
	if player.has_method("act"):
		player.act("loot")


## The number of the closed crate that they look at, or -1.
func _aimed() -> int:
	var look := Aim.new(player)
	if kind == Kind.CRASH_SITE and _wreck:
		for part in _wreck.crates.size():
			if open & 1 << part == 0:
				look.thing(part, _wreck.crates[part])
	elif kind == Kind.NIGHT_DROP and _drop.waits():
		look.thing(0, _drop._crate)
	var found: Variant = look.take()
	return found if found != null else -1


# On the screen

func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	_layer.name = "PublicEventHud"
	add_child(_layer)
	_pill = Label.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pill.offset_top = 108.0
	_pill.offset_bottom = 130.0
	_pill.offset_left = -92.0
	_pill.offset_right = 92.0
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_font_size_override("font_size", 15)
	_pill.add_theme_color_override("font_color", Color("FFD4A8"))
	_pill.text = "Night bonus  ×2"
	_pill.visible = false
	_layer.add_child(_pill)
	TopBanners.join(_pill, TopBanners.Row.NIGHT)


func _tick_hud(delta: float) -> void:
	if _layer == null:
		return
	_pulse = _pulse + delta if _night else 0.0
	_layer.visible = not Boot.map_open
	_pill.visible = _night and _pulse < NIGHT_SAID
	_pill.modulate.a = clampf(NIGHT_SAID - _pulse, 0.0, 1.0)
