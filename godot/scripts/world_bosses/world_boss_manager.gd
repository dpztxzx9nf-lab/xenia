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
const SEND_EVERY := 0.1
const RETIRE_AFTER := 6.0
const SHOT_MASK := 1
const CONVOY_SHOT := 8.0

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
var crates: Array = []
var replica := false
var _leads := true
var _send_clock := 0.0
var _heard_from := 0.0
var _retire := 0.0
var _hits: Array = []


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
	if not Net.message.is_connected(_on_net_message):
		Net.message.connect(_on_net_message)


func _exit_tree() -> void:
	_unwrap_hits()
	if Net.message.is_connected(_on_net_message):
		Net.message.disconnect(_on_net_message)
	if convoy:
		convoy.clear()
	for boss in bosses:
		boss.clear()


func _process(delta: float) -> void:
	if Net.using_dedicated:
		_hush_all()
		return
	_sync_lead()
	if convoy:
		convoy.tick(delta)
	for boss in bosses:
		boss.tick(delta)
	if _leads:
		_resolve_shots()
		_convoy_wait -= delta
		_boss_wait -= delta
		_retire_spent(delta)
		if convoy and not convoy.live and _convoy_wait <= 0.0:
			force_convoy()
		if _live_boss() == null and _boss_wait <= 0.0:
			force_boss()
		_send_clock -= delta
		if _send_clock <= 0.0 and not Net.peers.is_empty():
			_send_clock = SEND_EVERY
			Net.send(pack_state())
	else:
		_send_hits(delta)
		_heard_from += delta
	_after_hit()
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
			spots.append(_crate_spot(boss.loot))
	if convoy and convoy.loot and not convoy.loot.searched:
		spots.append(_crate_spot(convoy.loot))
	crates = crates.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	for crate in crates:
		if crate.get("searched") == true:
			continue
		var pin := _crate_spot(crate)
		if pin.is_finite() and not spots.has(pin):
			spots.append(pin)
	return spots


func _crate_spot(crate: Node) -> Vector2:
	if crate == null or not is_instance_valid(crate):
		return Vector2.INF
	var at: Vector3 = zone.to_local(crate.global_position) if zone and crate.is_inside_tree() else crate.position
	return Vector2(at.x, at.z)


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
	if convoy != null and node.get_parent() == convoy:
		return true
	for boss in bosses:
		if boss == node:
			return true
	return false


func strike(node: Node, amount: float, zone_hit: int = 0) -> bool:
	if node == null or not node.has_method("take_hit"):
		return false
	if replica:
		_hits.append([_hit_key(node), snappedf(amount, 0.01), zone_hit])
		return true
	node.take_hit(amount, zone_hit)
	_after_hit()
	return true


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _after_hit() -> void:
	if convoy and convoy.disabled and convoy.loot:
		_keep_crate(convoy.loot)
		if not last_reward.get("convoy_down", false):
			last_reward["convoy_down"] = true
			_announce("CONVOY DISABLED", "Vault doors blown  ·  search the crate")
			radio_line = "CONVOY DISABLED  vault open"
	for boss in bosses:
		if boss.dead and boss.loot:
			_keep_crate(boss.loot)
			if not last_reward.get("boss_%d" % boss.kind, false):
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
	var crate = _near_crate(here)
	return crate.offer() if crate else ""


func _use() -> void:
	if player == null:
		return
	var here := player.global_position
	var crate = _near_crate(here)
	if crate:
		_pay(crate.search())


func search_near(here: Vector3) -> Dictionary:
	var crate = _near_crate(here)
	if crate == null:
		return {}
	var paid: Dictionary = crate.search()
	_pay(paid)
	return paid


func _pay(haul: Dictionary) -> void:
	if haul.is_empty():
		return
	if player and player.has_method("act"):
		player.act("loot")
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


func _keep_crate(crate: Node) -> void:
	if crate == null or not is_instance_valid(crate):
		return
	if crate.get_parent() != self:
		crate.reparent(self)
	if not crates.has(crate):
		crates.append(crate)


func _near_crate(here: Vector3) -> Node:
	crates = crates.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	if convoy and convoy.loot and convoy.loot.near(here):
		return convoy.loot
	for boss in bosses:
		if boss.loot and boss.loot.near(here):
			return boss.loot
	for crate in crates:
		if crate.has_method("near") and crate.near(here):
			return crate
	return null


func _retire_spent(delta: float) -> void:
	var spent := false
	if convoy and convoy.live and convoy.disabled:
		spent = true
	for boss in bosses:
		if boss.live and boss.dead:
			spent = true
	if not spent:
		_retire = 0.0
		return
	_retire += delta
	if _retire < RETIRE_AFTER:
		return
	if convoy and convoy.disabled:
		if convoy.loot:
			_keep_crate(convoy.loot)
		convoy.clear()
		_convoy_wait = 8.0 if fast else CONVOY_EVERY
	var retired_boss := false
	for boss in bosses:
		if boss.dead:
			if boss.loot:
				_keep_crate(boss.loot)
			boss.clear()
			retired_boss = true
	_retire = 0.0
	if retired_boss and _live_boss() == null:
		_boss_wait = 10.0 if fast else BOSS_EVERY


func _sync_lead() -> void:
	var leads := true
	if host != null and host.get("is_keeper") != null:
		leads = bool(host.is_keeper)
	if leads == _leads and replica == (not leads):
		return
	_leads = leads
	replica = not leads
	if convoy:
		convoy.replica = replica
	for boss in bosses:
		boss.replica = replica
	if _leads:
		_hits.clear()
	else:
		_heard_from = 0.0


func _hush_all() -> void:
	if convoy and convoy.live:
		convoy.clear()
	for boss in bosses:
		if boss.live:
			boss.clear()


func _resolve_shots() -> void:
	if convoy and convoy.just_shot:
		convoy.just_shot = false
		_shot_at(convoy.muzzle(), ENGAGE, CONVOY_SHOT, convoy)
	for boss in bosses:
		if boss.just_shot:
			boss.just_shot = false
			_shot_at(boss.muzzle(), boss.shot_reach(), boss.shot_damage(), boss)


func _shot_at(from: Vector3, reach: float, amount: float, by: Node3D) -> void:
	var prey := _nearest_prey(from, reach)
	if prey == null:
		return
	var chest := prey.global_position + Vector3.UP * 1.2
	if not _clear_shot(from, chest, by):
		return
	_hurt_person(prey, amount, from)


## The camp plaza is safe ground, as it is from zombies, raiders and wildlife.
func _in_safe_camp(who: Node3D) -> bool:
	return zone != null and zone.has_method("in_camp") and zone.in_camp(who.global_position)


func _nearest_prey(from: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var gap := reach
	if player and player.get("dying") != true and player.get("health") != null and float(player.health) > 0.0 and not _in_safe_camp(player):
		var here := from.distance_to(player.global_position)
		if here < gap:
			gap = here
			best = player
	var remotes: Variant = host.get("remotes") if host else null
	if remotes is Dictionary:
		for id: Variant in remotes:
			var body: Node3D = remotes[id]
			if body == null or (body.has_method("is_down") and body.is_down()) or _in_safe_camp(body):
				continue
			var here := from.distance_to(body.global_position)
			if here < gap:
				gap = here
				best = body
	return best


func _clear_shot(from: Vector3, to: Vector3, by: Node3D) -> bool:
	if not is_inside_tree() or get_world_3d() == null:
		return true
	var skip: Array[RID] = []
	if by is CollisionObject3D:
		skip.append((by as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, SHOT_MASK, skip)
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	if wall.is_empty():
		return true
	return from.distance_to(wall["position"]) + 0.45 >= from.distance_to(to)


func _hurt_person(body: Node3D, amount: float, from: Vector3) -> void:
	if body == player:
		if player.has_method("note_attacker"):
			player.note_attacker(from)
		if player.has_method("take_damage"):
			player.take_damage(amount)
		return
	var remotes: Variant = host.get("remotes") if host else null
	if remotes is Dictionary:
		for id: Variant in remotes:
			if remotes[id] == body:
				Net.send_to(int(id), {"t": "ow_boss_bite", "d": snappedf(amount, 0.1), "x": snappedf(from.x, 0.01), "y": snappedf(from.y, 0.01), "z": snappedf(from.z, 0.01)})
				return


func pack_state() -> Dictionary:
	var boss_rows: Array = []
	for boss in bosses:
		boss_rows.append(boss.pack() if boss.live else {"live": false, "kind": boss.kind})
	return {
		"t": "ow_boss",
		"c": convoy.pack() if convoy else {"live": false},
		"b": boss_rows,
		"route": String(convoy.route_id) if convoy else "valley_highway",
	}


func _send_hits(delta: float) -> void:
	_send_clock -= delta
	if _send_clock > 0.0 or _hits.is_empty() or host == null:
		return
	_send_clock = SEND_EVERY
	var keeper := int(host.get("_keeper")) if host.get("_keeper") != null else 0
	Net.send_to(keeper, {"t": "ow_boss_hit", "h": _hits.duplicate()})
	_hits.clear()


func _hit_key(node: Node) -> String:
	if convoy and convoy.is_ancestor_of(node):
		return "c:%s" % String(node.get("part") if node.get("part") != null else node.name)
	for boss in bosses:
		if boss.is_ancestor_of(node):
			return "b:%d:%s" % [boss.kind, String(node.get("part") if node.get("part") != null else node.name)]
	return ""


func _on_net_message(from: int, data: Dictionary) -> void:
	if Net.using_dedicated:
		return
	match String(data.get("t", "")):
		"ow_boss":
			if replica and host != null and from == int(host.get("_keeper")):
				_accept(data)
				_heard_from = 0.0
		"ow_boss_hit":
			if _leads:
				_accept_hits(from, data.get("h"))
		"ow_boss_bite":
			if replica and host != null and from == int(host.get("_keeper")):
				var amount: Variant = data.get("d")
				if typeof(amount) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(amount)):
					var at := Vector3(float(data.get("x", 0.0)), float(data.get("y", 0.0)), float(data.get("z", 0.0)))
					if player and player.has_method("note_attacker"):
						player.note_attacker(at)
					if player and player.has_method("take_damage"):
						player.take_damage(clampf(float(amount), 0.0, 20.0))


func _accept(data: Dictionary) -> void:
	var row: Variant = data.get("c", {})
	if row is Dictionary and convoy:
		if bool(row.get("live", false)):
			if not convoy.live:
				var named := StringName(String(data.get("route", "valley_highway")))
				convoy.setup(zone, highway_route(named), named)
			convoy.follow(row)
		elif convoy.live:
			if convoy.loot:
				_keep_crate(convoy.loot)
			convoy.clear()
	var rows: Variant = data.get("b", [])
	if rows is Array:
		for i in mini(rows.size(), bosses.size()):
			var one: Variant = rows[i]
			if not (one is Dictionary):
				continue
			var boss: Boss = bosses[i]
			if bool(one.get("live", false)):
				if not boss.live:
					var site := Vector3(float(one.get("x", 0.0)), float(one.get("y", 0.0)), float(one.get("z", 0.0)))
					boss.setup(zone, player, int(one.get("kind", i)), site, float(one.get("yaw", 0.0)))
				boss.follow(one)
			elif boss.live:
				if boss.loot:
					_keep_crate(boss.loot)
				boss.clear()
	_after_hit()


func _accept_hits(from: int, rows: Variant) -> void:
	if typeof(rows) != TYPE_ARRAY or host == null:
		return
	var remotes: Variant = host.get("remotes")
	if remotes is Dictionary and (not remotes.has(from) or (remotes[from].has_method("is_down") and remotes[from].is_down())):
		return
	for row: Variant in rows:
		if typeof(row) != TYPE_ARRAY or row.size() < 2:
			continue
		var key := String(row[0])
		var amount := float(row[1])
		var zone_hit := int(row[2]) if row.size() > 2 else 0
		if not is_finite(amount) or amount <= 0.0:
			continue
		_apply_key(key, minf(amount, 40.0), zone_hit)
	_after_hit()


func _apply_key(key: String, amount: float, zone_hit: int) -> void:
	if key.begins_with("c:") and convoy:
		convoy.hit_part(key.substr(2), amount, zone_hit)
		return
	if key.begins_with("b:"):
		var bits := key.split(":")
		if bits.size() < 3:
			return
		var which := int(bits[1])
		for boss in bosses:
			if boss.kind == which:
				boss.hit_part(bits[2], amount, zone_hit)
				return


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
