extends Node3D
## Periodic airborne supply drops, highway convoy ambushes, and horizon distress flares
## for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.
## Dedicated and peer games share the atmosphere clock, so the same slot lands in the
## same clearing. Each player's game draws the crate and keeps that player's salvage.

const Aim := preload("res://scripts/aim_use.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_ambush.gd")
const Flare := preload("res://scripts/world_gen/supply_drops/horizon_flare.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const FIRST_DROP := 80.0
const DROP_EVERY := 220.0
const FIRST_CONVOY := 120.0
const CONVOY_EVERY := 280.0
const FIRST_FLARE := 55.0
const FLARE_EVERY := 150.0
const FRESH := 60.0  # Seconds. Whoever comes in later than this waits for the next.
const DROP_LINGER := 42.0
const DROP_LIFE := 170.0
const CONVOY_LIFE := 210.0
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

const DROP_SITES: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"desert_rose_motel", &"airfield", &"kelp_bay_port", &"kelp_bay_city", &"maple_heights", &"millbrook", &"cinder_ridge", &"silver_gulch", &"gull_cove",
]
const HIGHWAYS: Array[StringName] = [
	&"valley_highway", &"scrubland_highway", &"bay_highway", &"coast_highway", &"red_mesa_highway",
]
const FLARE_SITES: Array[StringName] = [
	&"camp", &"timber_lodge", &"fire_lookout", &"desert_rose_motel", &"airfield", &"lighthouse",
]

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

var _drop_wait := FIRST_DROP
var _convoy_wait := FIRST_CONVOY
var _flare_wait := FIRST_FLARE
var _seen_slot: Dictionary[StringName, int] = {}
var _drop_n := 0
var _convoy_n := 0
var _flare_n := 0
var _drop_linger := 0.0
var _drop_life := 0.0
var _convoy_life := 0.0
var _convoy_whole := 0.0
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
	_drop_wait = FIRST_DROP * Weekly.event_wait_scale()
	_convoy_wait = FIRST_CONVOY * Weekly.event_wait_scale()
	_flare_wait = FIRST_FLARE * Weekly.event_wait_scale()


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
	convoy.setup(zone, _convoy_site(0), 0.0)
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
	if drop and drop.phase == Drop.Phase.IDLE and _due(&"drop", _drop_wait, DROP_EVERY, FIRST_DROP):
		force_drop()
	if convoy and not convoy.live and _due(&"convoy", _convoy_wait, CONVOY_EVERY, FIRST_CONVOY):
		force_convoy()
	if flare and not flare.live and _due(&"flare", _flare_wait, FLARE_EVERY, FIRST_FLARE):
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
	var site := at if at.is_finite() else _drop_site(_slot(_drop_n, DROP_EVERY, FIRST_DROP))
	_drop_n += 1
	_drop_wait = 8.0 if fast else DROP_EVERY * Weekly.event_wait_scale()
	drop.fly_seconds = 1.2 if fast else 7.5
	drop.fall_seconds = 2.0 if fast else 12.0
	drop.unlock_seconds = 0.45 if fast else 3.2
	drop.site = site
	if not is_finite(drop.site.y):
		drop.site.y = Places.height_at(drop.site.x, drop.site.z)
	drop.start()
	last_reward.erase("drop_paid")
	_drop_linger = 0.0
	_drop_life = 12.0 if fast else minf(DROP_LIFE, _until_next(DROP_EVERY, FIRST_DROP) - drop.fly_seconds - drop.fall_seconds)
	_announce("AIRBORNE SUPPLY DROP", "Flyover inbound near %s" % Places.title_at(site.x, site.z))
	radio_line = "AIRBORNE SUPPLY DROP near %s" % Places.title_at(site.x, site.z)
	_radio_chatter(radio_line)
	_paint_maps()


func force_convoy(at := Vector3.INF, facing := INF) -> void:
	var which := _slot(_convoy_n, CONVOY_EVERY, FIRST_CONVOY)
	var site := at if at.is_finite() else _convoy_site(which)
	var yaw := facing if is_finite(facing) else _convoy_yaw(which)
	_convoy_n += 1
	_convoy_wait = 10.0 if fast else CONVOY_EVERY * Weekly.event_wait_scale()
	convoy.setup(zone, site, yaw)
	convoy.raise()
	_convoy_life = 14.0 if fast else minf(CONVOY_LIFE, _until_next(CONVOY_EVERY, FIRST_CONVOY))
	_convoy_whole = _convoy_life
	_announce("HIGHWAY CONVOY AMBUSH", "Disabled supply truck near %s" % Places.title_at(site.x, site.z))
	radio_line = "CONVOY AMBUSH near %s" % Places.title_at(site.x, site.z)
	_radio_chatter(radio_line)
	_paint_maps()


func force_flare(at := Vector3.INF, pack := false) -> void:
	var which := _slot(_flare_n, FLARE_EVERY, FIRST_FLARE)
	var site := at if at.is_finite() else _flare_site(which)
	var cluster := pack or not at.is_finite() and which % 2 == 1
	_flare_n += 1
	_flare_wait = 9.0 if fast else FLARE_EVERY * Weekly.event_wait_scale()
	flare.setup(zone, site)
	flare.raise(8.0 if fast else minf(Flare.LIFE, _until_next(FLARE_EVERY, FIRST_FLARE)), cluster)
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
	_drop_linger = 0.0
	_drop_life = 0.0
	_convoy_life = 0.0
	_paint_maps()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _tick_drop_life(delta: float) -> void:
	if drop.phase == Drop.Phase.IDLE:
		return
	if drop.phase == Drop.Phase.OPENED:
		_drop_linger += delta
		var wait := 1.6 if fast else DROP_LINGER
		if _drop_linger >= wait:
			drop.clear()
		return
	if drop.phase >= Drop.Phase.LANDED:
		_drop_life -= delta
		if _drop_life <= 0.0:
			drop.clear()


func _tick_convoy_life(delta: float) -> void:
	if not convoy.live:
		return
	_convoy_life -= delta
	var spent := convoy.cargo_open and convoy.truck_searched and convoy.wreck_searched
	if _convoy_life <= 0.0 or (spent and _convoy_life <= (_convoy_whole - (2.0 if fast else 36.0))):
		convoy.clear()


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
			if drop.phase == Drop.Phase.LANDED:
				drop.begin_unlock()
				_reach_in()
		&"stash":
			if flare.open_stash():
				_pay_flare()
				_reach_in()
		&"cargo":
			if convoy.open_cargo():
				_pay_cargo()
				_reach_in()
		&"truck":
			if convoy.search_truck():
				_pay_search("truck")
				_reach_in()
		&"wreck":
			if convoy.search_wreck():
				_pay_search("wreck")
				_reach_in()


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
	_grant_gun(gun, tier)
	var skin := _grant_drop_skin()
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
	_grant_gun(gun, tier)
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


## Money and scrap say so themselves, and a new skin does too. What is left to tell is the gun.
func _grant_gun(gun: String, tier: int) -> void:
	if player and player.has_method("take_weapon"):
		player.take_weapon(gun, tier)
	if hud:
		hud.toast(_gun_words(gun, tier), Rarity.color_of(tier))


static func _gun_words(gun: String, tier: int) -> String:
	return "%s %s" % [Rarity.tier_name(tier).capitalize(), Glass.title(gun)]


func _grant_drop_skin() -> String:
	var kind := "m4"
	if player and String(player.get("weapon")) != "":
		kind = String(player.weapon)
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


## Each of these belongs to its owner's game, but they come by the clock that everybody here shares.
## So friends who are out together see the same crate fall in the same place.
func _due(what: StringName, wait: float, every: float, first: float) -> bool:
	if fast:
		return wait <= 0.0
	var which := _slot(0, every, first)
	if _seen_slot.get(what, -1) == which:
		return false
	_seen_slot[what] = which
	return _world_seconds() - first - which * every * Weekly.event_wait_scale() < FRESH


func _slot(fallback: int, every: float, first: float) -> int:
	if fast:
		return fallback
	return int(floor((_world_seconds() - first) / maxf(every * Weekly.event_wait_scale(), 1.0)))


## Seconds until the next one is due. This one is gone by then, or whoever leaves it lying would miss that.
func _until_next(every: float, first: float) -> float:
	var pace := every * Weekly.event_wait_scale()
	return pace - fposmod(_world_seconds() - first, pace)


func _world_seconds() -> float:
	if zone and zone.get("atmosphere"):
		return float(zone.atmosphere._seconds)
	return float(_drop_n + _convoy_n + _flare_n)


func _drop_site(which: int) -> Vector3:
	var id: StringName = DROP_SITES[posmod(which, DROP_SITES.size())]
	var at := Places.field_site(id)
	at.x += 8.0 if which % 2 == 0 else -6.0
	at.z += -5.0 if which % 3 == 0 else 7.0
	at.y = Places.height_at(at.x, at.z)
	return at


func _flare_site(which: int) -> Vector3:
	if which % 2 == 0:
		return _convoy_site(which)
	var id: StringName = FLARE_SITES[posmod(which, FLARE_SITES.size())]
	var at := Places.field_site(id)
	at.x += 14.0 if which % 3 == 0 else -11.0
	at.z += 9.0 if which % 2 == 0 else -13.0
	at.y = Places.height_at(at.x, at.z)
	return at


func _convoy_site(which: int) -> Vector3:
	var field := Places.field()
	if field == null or field.roads == null:
		return Places.field_site(&"main_street")
	var id: StringName = HIGHWAYS[posmod(which, HIGHWAYS.size())]
	var line: Dictionary = field.roads.line(id)
	if line.is_empty():
		return Places.field_site(&"main_street")
	var first := int(line["first"])
	var count := int(line["count"])
	var i := first + clampi(int(count * (0.38 + 0.08 * float(which % 3))), 2, maxi(count - 3, 2))
	var way: Vector3 = field.roads.side(i)
	var x: float = field.roads.px[i] + way.x * 8.8
	var z: float = field.roads.pz[i] + way.z * 8.8
	return Vector3(x, Places.height_at(x, z), z)


func _convoy_yaw(which: int) -> float:
	var field := Places.field()
	if field == null or field.roads == null:
		return 0.0
	var id: StringName = HIGHWAYS[posmod(which, HIGHWAYS.size())]
	var line: Dictionary = field.roads.line(id)
	if line.is_empty():
		return 0.0
	var i := int(line["first"]) + int(int(line["count"]) * 0.4)
	var way: Vector3 = field.roads.side(i)
	return atan2(way.z, way.x)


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
