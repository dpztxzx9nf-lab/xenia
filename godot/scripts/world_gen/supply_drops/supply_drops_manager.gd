extends Node3D
## Periodic airborne supply drops and highway convoy ambushes for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_ambush.gd")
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
const DROP_CASH := 180
const DROP_SCRAP := 45
const SEARCH_CASH := 40
const SEARCH_SCRAP := 12
const CARGO_CASH := 260
const CARGO_SCRAP := 70
const INK := Color("FFF4D6")
const ORANGE := Color("FF8A2A")
const GOLD := Color("F7B317")

const DROP_SITES: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"desert_rose_motel", &"airfield", &"kelp_bay_port",
]
const HIGHWAYS: Array[StringName] = [
	&"valley_highway", &"scrubland_highway", &"bay_highway", &"coast_highway", &"red_mesa_highway",
]

var host: Node
var zone: Node3D
var player: Node3D
var loot: Node
var trading: Node
var hud: LootHud
var drop: Drop
var convoy: Convoy
var fast := false
var last_reward: Dictionary = {}
var announced := ""
var radio_line := ""

var _drop_wait := FIRST_DROP
var _convoy_wait := FIRST_CONVOY
var _drop_n := 0
var _convoy_n := 0
var _offer := ""
var _layer: CanvasLayer
var _banner: Control
var _big: Label
var _small: Label
var _toast_left := 0.0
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
	if DisplayServer.get_name() != "headless":
		_build_banner()


func _process(delta: float) -> void:
	if drop:
		drop.tick(delta)
		if drop.phase == Drop.Phase.OPENED and not last_reward.get("drop_paid", false):
			_pay_drop()
	if convoy:
		convoy.tick(delta)
	_drop_wait -= delta
	_convoy_wait -= delta
	if drop and drop.phase == Drop.Phase.IDLE and _drop_wait <= 0.0:
		force_drop()
	if convoy and not convoy.live and _convoy_wait <= 0.0:
		force_convoy()
	_tick_banner(delta)
	_paint_maps()


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	if not free or player == null:
		hud.offer("", "")
		_offer = ""
		if drop and drop.phase == Drop.Phase.UNLOCKING:
			drop.cancel_unlock()
		return
	var words := _offer_words()
	if words == "":
		hud.offer("", "")
		_offer = ""
		if drop and drop.phase == Drop.Phase.UNLOCKING:
			drop.cancel_unlock()
		return
	var detail := ""
	if drop and drop.phase == Drop.Phase.UNLOCKING:
		detail = "Latch  %.1fs" % maxf(drop.unlock_seconds - drop.unlocking, 0.0)
	hud.offer(key, words, GOLD, detail)
	_offer = words
	if pressed:
		_use()


func offered() -> String:
	return hud.offered() if hud else ""


func force_drop(at := Vector3.INF) -> void:
	var site := at if at.is_finite() else _drop_site(_drop_n)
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
	_announce("AIRBORNE SUPPLY DROP", "Flyover inbound near %s" % Places.title_at(site.x, site.z))
	radio_line = "AIRBORNE SUPPLY DROP near %s" % Places.title_at(site.x, site.z)


func force_convoy(at := Vector3.INF, facing := INF) -> void:
	var site := at if at.is_finite() else _convoy_site(_convoy_n)
	var yaw := facing if is_finite(facing) else _convoy_yaw(_convoy_n)
	_convoy_n += 1
	_convoy_wait = 10.0 if fast else CONVOY_EVERY * Weekly.event_wait_scale()
	convoy.setup(zone, site, yaw)
	convoy.raise()
	_announce("HIGHWAY CONVOY AMBUSH", "Disabled supply truck near %s" % Places.title_at(site.x, site.z))
	radio_line = "CONVOY AMBUSH near %s" % Places.title_at(site.x, site.z)


func map_spot() -> Vector2:
	return drop.map_spot() if drop else Vector2.INF


func convoy_map_spot() -> Vector2:
	return convoy.map_spot() if convoy else Vector2.INF


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _offer_words() -> String:
	if player == null:
		return ""
	var here := player.global_position
	if drop and drop.near(here):
		if drop.opened:
			return ""
		if drop.phase == Drop.Phase.UNLOCKING:
			return "Unlocking Supply Crate"
		if drop.phase == Drop.Phase.LANDED:
			return "Unlock Supply Crate"
	if convoy and convoy.live:
		if convoy.near_cargo(here) and not convoy.cargo_open:
			return "Open Cargo Doors"
		if convoy.near_truck(here) and not convoy.truck_searched:
			return "Search Armored Truck"
		if convoy.near_wreck(here) and not convoy.wreck_searched:
			return "Search Escort Wreck"
		if convoy.near_truck(here) and convoy.truck_searched:
			return "Empty Truck Cab"
		if convoy.near_wreck(here) and convoy.wreck_searched:
			return "Empty Escort Wreck"
	return ""


func _use() -> void:
	if player == null:
		return
	var here := player.global_position
	if drop and drop.near(here) and not drop.opened:
		if drop.phase == Drop.Phase.LANDED:
			drop.begin_unlock()
			_reach_in()
		return
	if convoy and convoy.live:
		if convoy.near_cargo(here) and not convoy.cargo_open:
			if convoy.open_cargo():
				_pay_cargo()
				_reach_in()
			return
		if convoy.near_truck(here) and not convoy.truck_searched:
			if convoy.search_truck():
				_pay_search("truck")
				_reach_in()
			return
		if convoy.near_wreck(here) and not convoy.wreck_searched:
			if convoy.search_wreck():
				_pay_search("wreck")
				_reach_in()
			return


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
	last_reward["drop"] = {"cash": cash, "scrap": scrap, "gun": gun, "tier": tier}
	if hud:
		hud.toast("+$%d   +%d Scrap   %s" % [cash, scrap, Rarity.tier_name(tier)], ORANGE)
	_announce("SUPPLY DROP OPENED", "+$%d  +%d Scrap  high-tier kit" % [cash, scrap])


func _pay_search(which: String) -> void:
	var bonus := Events.get_night_loot_bonus()
	var cash := int(round(SEARCH_CASH * bonus * Weekly.cash_scale("convoy")))
	var scrap := int(round(SEARCH_SCRAP * bonus))
	_grant_cash(cash)
	_grant_scrap(scrap)
	if player and player.has_method("add_ammo"):
		player.add_ammo()
	last_reward[which] = {"cash": cash, "scrap": scrap}
	if hud:
		hud.toast("+$%d   +%d Scrap" % [cash, scrap], GOLD)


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
	if hud:
		hud.toast("+$%d   +%d Scrap   cargo haul" % [cash, scrap], ORANGE)
	_announce("CONVOY CARGO OPEN", "+$%d  +%d Scrap  weapon haul" % [cash, scrap])


func _grant_kit(bonus: float) -> void:
	if player == null:
		return
	if player.has_method("add_ammo"):
		player.add_ammo()
	if player.has_method("heal"):
		player.heal(35.0 * bonus)
	if player.has_method("add_armor"):
		player.add_armor(20.0 * bonus)


func _grant_gun(gun: String, tier: int) -> void:
	if player and player.has_method("take_weapon"):
		player.take_weapon(gun, tier)


func _grant_cash(amount: int) -> void:
	if trading and trading.has_method("add_cash"):
		trading.add_cash(amount, "supply")
	last_reward["cash"] = int(last_reward.get("cash", 0)) + amount


func _grant_scrap(amount: int) -> void:
	if trading and trading.has_method("add_scrap"):
		trading.add_scrap(amount, "supply")
	last_reward["scrap"] = int(last_reward.get("scrap", 0)) + amount


func _drop_site(which: int) -> Vector3:
	var id: StringName = DROP_SITES[posmod(which, DROP_SITES.size())]
	var at := Places.field_site(id)
	at.x += 8.0 if which % 2 == 0 else -6.0
	at.z += -5.0 if which % 3 == 0 else 7.0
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


func _announce(big: String, small: String) -> void:
	announced = big
	if _big:
		_big.text = big
		_small.text = small
		_banner.modulate.a = 1.0
		_toast_left = 4.0
	if player and player.get("_audio"):
		player._audio.play_cue("run_start")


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
