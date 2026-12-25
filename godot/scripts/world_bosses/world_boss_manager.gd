extends Node3D
## Armored raider convoys and grounded regional world bosses for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Convoy := preload("res://scripts/world_bosses/armored_convoy.gd")
const Boss := preload("res://scripts/world_bosses/regional_boss.gd")
const Hud := preload("res://scripts/world_bosses/boss_hud.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Milestones := preload("res://scripts/world_gen/clan_base_props/milestone_cosmetics.gd")

const FIRST_CONVOY := 70.0
const CONVOY_EVERY := 240.0
const FIRST_BOSS := 95.0
const BOSS_EVERY := 280.0
const ENGAGE := 120.0
const GOLD := Color("F7B317")
const ORANGE := Color("FF8A2A")

const HIGHWAYS: Array[StringName] = [
	&"valley_highway", &"scrubland_highway", &"bay_highway", &"coast_highway", &"red_mesa_highway",
]
const BOSS_SITES: Array[Dictionary] = [
	{"kind": Boss.Kind.CAPTAIN, "pad": &"main_street", "x": 42.0, "z": 96.0},
	{"kind": Boss.Kind.BASTION, "pad": &"airfield", "x": 36.0, "z": -48.0},
	{"kind": Boss.Kind.VALKYRIE, "pad": &"kelp_bay_port", "x": -28.0, "z": 24.0},
]

var host: Node
var zone: Node3D
var player: Node3D
var trading: Node
var convoy: Convoy
var bosses: Array[Boss] = []
var hud: Hud
var prompt: LootHud
var fast := false
var last_reward: Dictionary = {}
var announced := ""
var radio_line := ""
var event_live := false

var _convoy_wait := FIRST_CONVOY
var _boss_wait := FIRST_BOSS
var _convoy_n := 0
var _boss_n := 0
var _offer := ""
var _wrapped := false
var _old_hit: Callable
var dice := RandomNumberGenerator.new()


static func boot(owner_play: Node, world: Node3D, who: Node3D, trade: Node = null) -> Node3D:
	var made := new()
	made.setup(owner_play, world, who, trade)
	return made


func setup(owner_play: Node, world: Node3D, who: Node3D, trade: Node = null) -> void:
	name = "WorldBosses"
	host = owner_play
	zone = world
	player = who
	trading = trade
	if trading == null and host:
		trading = host.get("trading")
	dice.randomize()


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	hud = Hud.new()
	add_child(hud)
	prompt = LootHud.new()
	prompt.name = "WorldBossPrompt"
	add_child(prompt)
	convoy = Convoy.new()
	add_child(convoy)
	for i in 3:
		var boss := Boss.new()
		bosses.append(boss)
		add_child(boss)
	_wrap_hits()


func _exit_tree() -> void:
	_unwrap_hits()
	if convoy:
		convoy.clear()
	for boss in bosses:
		boss.clear()


func _process(delta: float) -> void:
	if convoy:
		convoy.tick(delta)
	for boss in bosses:
		boss.tick(delta)
	_convoy_wait -= delta
	_boss_wait -= delta
	if convoy and not convoy.live and _convoy_wait <= 0.0:
		force_convoy()
	if _live_boss() == null and _boss_wait <= 0.0:
		force_boss()
	_paint_hud()
	_paint_maps()
	if hud:
		hud.tick(delta)
	_handle_input()


func tick(free: bool, key: String, pressed: bool) -> void:
	if prompt == null:
		return
	if not free or player == null:
		prompt.offer("", "")
		_offer = ""
		return
	var words := _offer_words()
	if words == "":
		prompt.offer("", "")
		_offer = ""
		return
	prompt.offer(key, words, GOLD)
	_offer = words
	if pressed:
		_use()


func offered() -> String:
	return prompt.offered() if prompt else ""


func force_convoy(route: Array[Vector3] = [], named: StringName = &"") -> void:
	var id: StringName = named if named != &"" else HIGHWAYS[posmod(_convoy_n, HIGHWAYS.size())]
	var path := route if route.size() >= 2 else highway_route(id)
	_convoy_n += 1
	_convoy_wait = 8.0 if fast else CONVOY_EVERY
	convoy.setup(zone, path, id)
	convoy.raise()
	event_live = true
	var at := convoy.rig_local()
	_announce("ARMORED RAIDER CONVOY", "Gun-truck rolling %s" % Places.title_at(at.x, at.z))
	radio_line = "ARMORED CONVOY on %s" % Places.title_at(at.x, at.z)


func force_boss(which := -1, at := Vector3.INF) -> Boss:
	var index := which if which >= 0 else posmod(_boss_n, 3)
	_boss_n += 1
	_boss_wait = 10.0 if fast else BOSS_EVERY
	var row: Dictionary = BOSS_SITES[index]
	var site := at if at.is_finite() else Places.stand([row["pad"], row["x"], row["z"]])
	var boss: Boss = bosses[index]
	boss.setup(zone, player, row["kind"], site, 0.0)
	boss.raise()
	event_live = true
	_announce(boss.title(), "Regional threat near %s" % Places.title_at(site.x, site.z))
	radio_line = "%s near %s" % [boss.title(), Places.title_at(site.x, site.z)]
	return boss


func highway_route(id: StringName) -> Array[Vector3]:
	var path: Array[Vector3] = []
	var field := Places.field()
	if field == null or field.roads == null:
		return _fallback_route()
	var line: Dictionary = field.roads.line(id)
	if line.is_empty():
		return _fallback_route()
	var first := int(line["first"])
	var count := int(line["count"])
	var step := maxi(1, int(count / 18.0))
	var i := first + 2
	while i < first + count - 2:
		var x: float = field.roads.px[i]
		var z: float = field.roads.pz[i]
		path.append(Vector3(x, Places.height_at(x, z), z))
		i += step
	if path.size() < 2:
		return _fallback_route()
	return path


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if convoy and convoy.live:
		var pin := convoy.map_spot()
		if pin.is_finite():
			spots.append(pin)
	for boss in bosses:
		if boss.live and not boss.dead:
			var pin := boss.map_spot()
			if pin.is_finite():
				spots.append(pin)
		elif boss.loot and not boss.loot.searched:
			var at: Vector3 = zone.to_local(boss.loot.global_position) if zone else boss.loot.position
			spots.append(Vector2(at.x, at.z))
	if convoy and convoy.loot and not convoy.loot.searched:
		var crate: Vector3 = zone.to_local(convoy.loot.global_position) if zone else convoy.loot.position
		spots.append(Vector2(crate.x, crate.z))
	return spots


func map_spot() -> Vector2:
	var spots := map_spots()
	return spots[0] if not spots.is_empty() else Vector2.INF


func event_state() -> Dictionary:
	var rows: Array[Dictionary] = []
	if convoy and convoy.live:
		rows.append({
			"kind": "convoy",
			"title": "ARMORED RAIDER CONVOY",
			"at": convoy.rig_local(),
			"phase": convoy.phase_name(),
			"health": convoy.health,
			"max_health": convoy.max_health,
			"live": true,
		})
	for boss in bosses:
		if boss.live:
			rows.append({
				"kind": "boss",
				"title": boss.title(),
				"at": boss.local_at(),
				"phase": boss.phase_name(),
				"health": boss.health,
				"max_health": boss.max_health,
				"live": not boss.dead,
			})
	return {"live": not rows.is_empty(), "radio": radio_line, "events": rows, "map": map_spots()}


func radio_alerts(here: Vector3) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if convoy and convoy.live:
		rows.append(RadioSystem.alert_row("ARMORED RAIDER CONVOY", here, convoy.rig_scene(), convoy.phase_name()))
	for boss in bosses:
		if boss.live and not boss.dead:
			rows.append(RadioSystem.alert_row(boss.title(), here, boss.scene_at(), boss.phase_name()))
	return rows


func owns(node: Node) -> bool:
	if node == null:
		return false
	if convoy and convoy.is_ancestor_of(node):
		return true
	for boss in bosses:
		if boss.is_ancestor_of(node):
			return true
	return node.get_parent() == convoy or bosses.has(node)


func strike(node: Node, amount: float, zone_hit: int = 0) -> bool:
	if node and node.has_method("take_hit"):
		node.take_hit(amount, zone_hit)
		_after_hit()
		return true
	return false


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _after_hit() -> void:
	if convoy and convoy.disabled and convoy.loot and not last_reward.get("convoy_down", false):
		last_reward["convoy_down"] = true
		_announce("CONVOY DISABLED", "Vault doors blown  ·  search the crate")
		radio_line = "CONVOY DISABLED  vault open"
	for boss in bosses:
		if boss.dead and boss.loot and not last_reward.get("boss_%d" % boss.kind, false):
			last_reward["boss_%d" % boss.kind] = true
			_announce("%s DOWN" % boss.title(), "Reward crate on the ground")
			radio_line = "%s DOWN" % boss.title()
			_unlock_trophy()


func _handle_input() -> void:
	if prompt == null or player == null:
		return
	var key := _key_name()
	var pressed := Input.is_action_just_pressed("interact")
	var hands_free: bool = player.get("dying") != true and not Boot.map_open and player.get("chat_controls_locked") != true
	tick(hands_free, key, pressed)


func _offer_words() -> String:
	if player == null:
		return ""
	var here := player.global_position
	if convoy and convoy.loot and convoy.loot.near(here):
		return convoy.loot.offer()
	for boss in bosses:
		if boss.loot and boss.loot.near(here):
			return boss.loot.offer()
	return ""


func _use() -> void:
	if player == null:
		return
	var here := player.global_position
	if convoy and convoy.loot and convoy.loot.near(here):
		_pay(convoy.search_loot())
		return
	for boss in bosses:
		if boss.loot and boss.loot.near(here):
			_pay(boss.search_loot())
			return


func search_near(here: Vector3) -> Dictionary:
	if convoy and convoy.loot and convoy.loot.near(here):
		var paid := convoy.search_loot()
		_pay(paid)
		return paid
	for boss in bosses:
		if boss.loot and boss.loot.near(here):
			var paid := boss.search_loot()
			_pay(paid)
			return paid
	return {}


func _pay(haul: Dictionary) -> void:
	if haul.is_empty():
		return
	var cash := int(haul.get("cash", 0))
	var scrap := int(haul.get("scrap", 0))
	if trading and trading.has_method("add_cash"):
		trading.add_cash(cash, "world_boss")
	if trading and trading.has_method("add_scrap"):
		trading.add_scrap(scrap, "world_boss")
	if player and player.has_method("add_ammo"):
		player.add_ammo()
	var gun := String(haul.get("gun", ""))
	if gun != "" and player and player.has_method("take_weapon"):
		player.take_weapon(gun, Rarity.roll("supply_drop", dice, false))
	var print_id := String(haul.get("blueprint", ""))
	_grant_blueprint(print_id)
	last_reward["cash"] = int(last_reward.get("cash", 0)) + cash
	last_reward["scrap"] = int(last_reward.get("scrap", 0)) + scrap
	last_reward["blueprint"] = print_id
	last_reward["gun"] = gun
	last_reward["haul"] = haul
	if prompt:
		prompt.toast("+$%d   +%d Scrap" % [cash, scrap], ORANGE)
	if Career:
		Career.note_event()
		Career.note_loot("crate")
	_unlock_trophy()


func _grant_blueprint(id: String) -> void:
	if id == "" or not Registry.is_one(id) or host == null:
		return
	var mods: Node = host.get_node_or_null("WeaponMods")
	if mods and mods.has_method("unlock"):
		mods.unlock(id)


func _unlock_trophy() -> void:
	Milestones.unlock("world_boss")
	if host == null:
		return
	var bases: Variant = host.get("clan_bases")
	if bases and bases.get("dressing") and bases.dressing.has_method("note_milestone"):
		bases.dressing.note_milestone("world_boss")


func _paint_hud() -> void:
	if hud == null or player == null:
		return
	var here := player.global_position
	if convoy and convoy.live and here.distance_to(convoy.rig_scene()) <= ENGAGE:
		hud.show_bar("ARMORED RAIDER CONVOY", convoy.phase_name(), convoy.health / convoy.max_health)
		return
	for boss in bosses:
		if boss.live and not boss.dead and here.distance_to(boss.scene_at()) <= ENGAGE:
			hud.show_bar(boss.title(), boss.phase_name(), boss.health / boss.max_health)
			return
	hud.show_bar("", "", 1.0)


func _paint_maps() -> void:
	if host == null:
		return
	var field_hud: Variant = host.get("field_hud")
	if field_hud and field_hud.get("boss_at") != null:
		field_hud.boss_at = map_spot()


func _announce(big: String, small: String) -> void:
	announced = big
	if hud:
		hud.announce(big, small)


func _live_boss() -> Boss:
	for boss in bosses:
		if boss.live and not boss.dead:
			return boss
	return null


func _wrap_hits() -> void:
	if player == null or _wrapped:
		return
	if not ("match_hit" in player):
		return
	_old_hit = player.match_hit
	player.match_hit = _on_hit
	_wrapped = true


func _unwrap_hits() -> void:
	if player and _wrapped and "match_hit" in player and player.match_hit == _on_hit:
		player.match_hit = _old_hit
	_wrapped = false


func _on_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if owns(node):
		return strike(node, amount, zone_hit)
	if _old_hit.is_valid():
		return bool(_old_hit.call(node, amount, zone_hit))
	return false


func _fallback_route() -> Array[Vector3]:
	var start := Places.field_site(&"main_street")
	return [start, start + Vector3(80, 0, -40), start + Vector3(160, 0, -90)]


func _key_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("interact", Settings.values)
	return Settings.binding_label("interact", Settings.values)
