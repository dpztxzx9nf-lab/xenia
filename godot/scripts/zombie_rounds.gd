extends "res://scripts/private_match.gd"
## Zombie Rounds: waves built from all six zombie variants, stations to buy from around the
## arena, and plates that take hits before health does. The rounds themselves, the shop and
## the network messages are in private_match.gd, which Last Stand and Extraction share.

const Waves := preload("res://scripts/zombie_rounds_waves.gd")
const Stations := preload("res://scripts/zombie_rounds_stations.gd")
const RoundsHud := preload("res://scripts/zombie_rounds_hud.gd")
const Walker := preload("res://scripts/zombie_rounds_zombie.gd")

const HEALTH := 100.0
const PLATE := 30.0
const BREAK_POINTS := 40
const RALLY_POINTS := 50
const HIDE_FROM := 8.0  # Lurkers hide at least this far from everyone.
const SHOT_WAKES := 9.0  # Closer than in the open world, or one shot would wake the whole arena.
const RECENT_HIT := 700  # Milliseconds in which broken gear counts as this player's work.
const PLATE_TINT := Color("4DB8F5")
const RALLY_TINT := Color("F0402E")
const GOOD_TINT := Color("7BD66B")

var stations: Stations
var _line: Array = []  # host: who is still to come this round
var _next_variant := Variants.PLAIN
var _pack_left := 0
var _wave_total := 1
var _rally_left := 0.0
var _my_hits: Dictionary = {}  # zombie id -> when this player last hit it
var _shown_round := 0
var _shown_phase := ""


func _ready() -> void:
	super._ready()
	player.net_shot.connect(func(_from: Vector3, _ends: Array) -> void: _hear_shot(player, WeaponBuild.suppressed(player.weapon)))


func _furnish_arena() -> void:
	stations = Stations.new()
	stations.name = "Stations"
	depot.add_child(stations)
	stations.build(map_id)


# --- Waves ---------------------------------------------------------------------------------

func _begin_run() -> void:
	_rally_left = 0.0
	_shown_round = 0
	super._begin_run()


func _begin_round() -> void:
	super._begin_round()
	_line = Waves.roster(round_number, _remaining_to_spawn, _boss_due)
	_boss_due = false
	_pack_left = Waves.pack_size(round_number)
	for id in _life:
		_fill_plates(_member(id))


func _spawn_next() -> void:
	var before := _remaining_to_spawn
	super._spawn_next()
	if _remaining_to_spawn == before:
		return
	_pack_left -= 1
	if _pack_left <= 0:
		_pack_left = Waves.pack_size(round_number)
		_spawn_timer = Waves.lull(round_number)


func _pick_kind() -> int:
	if _line.is_empty():
		_next_variant = Variants.PLAIN
		return super._pick_kind()
	var next: Array = _line.pop_front()
	_next_variant = next[1]
	return next[0]


func _plan_arrival(_kind: int) -> Dictionary:
	if _next_variant == Variants.LURKER:
		var bed := _find_hide()
		if not bed.is_empty():
			return {"at": bed["at"], "yaw": bed["yaw"], "state": Variants.first_state(Variants.LURKER)}
		# Nowhere out of sight. It comes in awake, by the door, like any other.
		return {"at": _entrance(), "state": Variants.LURKER << Variants.VARIANT_SHIFT}
	return {"at": _entrance(), "state": Variants.first_state(_next_variant)}


func _entrance() -> Vector3:
	return depot.pick_spawn(_living_spots()) + Vector3.UP * 0.05


func _make_zombie(id: int, at: Vector3, mirror: bool, kind: int, state: int) -> CharacterBody3D:
	var z := super._make_zombie(id, at, mirror, kind, state)
	z.set_meta("gear", z.armor_stage.duplicate())
	return z


func _zombie_script() -> Script:
	return Walker


## Somewhere to lie in wait: against a wall or cover, out of everyone's sight, and on ground
## that can be walked to. Returns {"at", "yaw"}, or nothing.
func _find_hide() -> Dictionary:
	if not depot.nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(depot.nav_map) == 0:
		return {}
	var living := _living_spots()
	if living.is_empty():
		return {}
	var space := get_world_3d().direct_space_state
	for attempt in 30:
		var spot := NavigationServer3D.map_get_random_point(depot.nav_map, 1, true)
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.6, spot + Vector3.DOWN, 1))
		if floor_hit.is_empty() or floor_hit["normal"].y < 0.98:
			continue
		var at: Vector3 = floor_hit["position"] + Vector3.UP * 0.03
		if not stations.nearest(at).is_empty() or depot.supply_near(at):
			continue
		var seen := false
		for eye in living:
			var open := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 1.5, at + Vector3.UP * 0.4, 1)).is_empty()
			seen = seen or open or eye.distance_to(at) < HIDE_FROM
		if seen:
			continue
		var chest := at + Vector3.UP * 0.4
		var nearest := 1.5
		var yaw := 0.0
		for n in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / 8.0)
			var side := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + way * 1.5, 1))
			if side.is_empty() or absf(side["normal"].y) > 0.5 or chest.distance_to(side["position"]) >= nearest:
				continue
			nearest = chest.distance_to(side["position"])
			var along: Vector3 = side["normal"].cross(Vector3.UP)
			yaw = atan2(-along.x, -along.z)
		if nearest >= 1.5 or not Variants._has_room(space, at, yaw):
			continue
		var path := NavigationServer3D.map_get_path(depot.nav_map, living[0], at, true)
		if not path.is_empty() and path[-1].distance_to(at) < 0.8:
			return {"at": at, "yaw": yaw}
	return {}


func _hear_shot(by: Node3D, quiet: bool) -> void:
	if not is_host or phase != "active":
		return
	for z in _zombies.values():
		if z.global_position.distance_to(by.global_position) <= (Variants.QUIET_SHOT if quiet else (SHOT_WAKES if z.asleep else Variants.LOUD_SHOT)):
			z.hear_shot(by)


func _host_tick(delta: float) -> void:
	super._host_tick(delta)
	if phase != "active" or _remaining_to_spawn > 0:
		return
	# Nobody has to search the arena for the last one.
	if _zombies.values().all(func(z: Node) -> bool: return z.asleep):
		for z in _zombies.values():
			z.wake(z.player)


# --- Points and armor ------------------------------------------------------------------------

func _max_health(_who: Dictionary) -> float:
	return HEALTH


func _fill_plates(who: Dictionary) -> void:
	who["plates"] = PLATE * who["armor"]


func _hurt_player(id: int, damage: float) -> void:
	var who := _member(id)
	var soaked := minf(who["plates"], damage)
	who["plates"] -= soaked
	if soaked > 0.0 and id == Net.local_id:
		_feel_plates()
	if damage > soaked:
		super._hurt_player(id, damage - soaked)


# The plates took it: a knock and a thud, without the red of a wound.
func _feel_plates() -> void:
	WorldSfx.play_impact("kevlar", player.global_position + Vector3.UP * 1.2)
	player.humanoid.react_hit()
	if _me()["plates"] <= 0.0:
		_hud.callout("ARMOR GONE", RALLY_TINT)


func _apply_crew(crew: Dictionary) -> void:
	var before: float = _me()["plates"]
	super._apply_crew(crew)
	if _me()["plates"] < before and phase == "active":
		_feel_plates()


func _host_hit(by: int, id: int, amount: float, zone: int) -> bool:
	var z: Node3D = _zombies.get(id)
	var gone: int = 0 if z == null else z.armor_stage.count(Zombie.Gear.Stage.GONE)
	var landed := super._host_hit(by, id, amount, zone)
	if landed and z:
		_member(by)["points"] += BREAK_POINTS * (z.armor_stage.count(Zombie.Gear.Stage.GONE) - gone)
	return landed


func _local_hit(node: Node, amount: float, zone: int) -> bool:
	if is_instance_valid(node) and not node.is_in_group("barrels"):
		_my_hits[node.arena_id] = Time.get_ticks_msec()
	return super._local_hit(node, amount, zone)


# What happened to the zombies since the last frame, told by what every game can see. So the
# callouts work the same for a guest.
func _watch_zombies(delta: float) -> void:
	for id in _zombies:
		var z: Node3D = _zombies[id]
		var gear: Array = z.get_meta("gear")
		for part in 2:
			if z.armor_stage[part] == gear[part]:
				continue
			gear[part] = z.armor_stage[part]
			if Time.get_ticks_msec() - int(_my_hits.get(id, -RECENT_HIT)) >= RECENT_HIT:
				continue
			var piece := "HELMET" if part == Zombie.Gear.Part.HELMET else "VEST"
			if gear[part] == Zombie.Gear.Stage.GONE:
				_hud.callout("%s BROKEN   +%d" % [piece, BREAK_POINTS], PLATE_TINT)
			else:
				_hud.callout("%s CRACKED" % piece, PLATE_TINT)
		if z.variant == Variants.HOWLER:
			var heard: bool = z._howl_left > 0.0 and z._howl_heard
			if heard and not z.get_meta("heard", false):
				_rally_left = Walker.RALLY_TIME
				_hud.callout("HOWLER RALLY   /   THE DEAD SPEED UP", RALLY_TINT)
			z.set_meta("heard", heard)
	if _rally_left <= 0.0:
		return
	_rally_left = maxf(0.0, _rally_left - delta) if phase == "active" else 0.0
	if _rally_left > 0.0 or phase not in ["active", "intermission"]:
		return
	if is_host:
		for id in _life:
			if not _is_down(id):
				_member(id)["points"] += RALLY_POINTS
	if not player.dying:
		_hud.callout("RALLY SURVIVED   +%d" % RALLY_POINTS, GOOD_TINT)


# --- Stations -------------------------------------------------------------------------------

func _can_shop(at: Vector3, item: String) -> bool:
	return super._can_shop(at, item) or stations.sells(at, item)


## The price now, or -1 when it cannot be bought.
func _price(item: String, who: Dictionary) -> int:
	if item == "plates":
		return Stations.PLATE_REFILL if who["plates"] < PLATE * who["armor"] else -1
	if item.begins_with("refill:"):
		var gun := item.trim_prefix("refill:")
		return Stations.refill_price(gun) if gun in who["guns"] else -1
	return Shop.price(item, who)


func _host_buy(id: int, item: String) -> bool:
	if item not in ["plates", "armor"] and not item.begins_with("refill:"):
		return super._host_buy(id, item)
	var body := _player_node(id)
	if phase not in ["active", "intermission"] or body == null or _is_down(id):
		return false
	var who := _member(id)
	var cost := _price(item, who)
	if cost < 0 or who["points"] < cost or not _can_shop(body.global_position, item):
		return false
	who["points"] -= cost
	if item == "plates":
		_fill_plates(who)
	elif item == "armor":
		# Each vest comes with its own fresh plate.
		Shop.grant(item, who)
		who["plates"] += PLATE
	return true


func _bought(item: String) -> void:
	if item not in ["plates", "armor"] and not item.begins_with("refill:"):
		super._bought(item)
		return
	player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if item.begins_with("refill:"):
		_fill_gun(item.trim_prefix("refill:"))
	if _shop.visible:
		_shop.refresh(_me())


func _fill_gun(gun: String) -> void:
	if player.weapon == gun:
		player._reloading = false
		player._reload_left = 0.0
	player._ammo.erase(gun)
	player._ensure_ammo(gun)


func _gun_full(gun: String) -> bool:
	if not player._ammo.has(gun):
		return true
	var spec: Dictionary = Weapons.spec(gun)
	var bag: Dictionary = player._ammo[gun]
	return int(bag["reserve"]) >= int(spec["reserve"]) and int(bag["mag"]) >= WeaponBuild.mag_size(gun, int(spec["mag"]))


## What the station in reach would do now: {"words", "item"}. No item means nothing to do.
func _station_offer() -> Dictionary:
	var spot := stations.nearest(player.global_position)
	if spot.is_empty():
		return {}
	var me := _me()
	match spot["sort"]:
		Stations.Sort.AMMO:
			if player.owned_weapons.all(_gun_full):
				return {"words": "AMMO FULL", "item": ""}
			return {"words": "REFILL ALL AMMO", "item": "ammo"}
		Stations.Sort.ARMOR:
			if _price("plates", me) >= 0:
				return {"words": "REFILL ARMOR", "item": "plates"}
			if _price("armor", me) >= 0:
				return {"words": "ARMOR VEST" if me["armor"] == 0 else "ADD ARMOR PLATE", "item": "armor"}
			return {"words": "ARMOR FULL", "item": ""}
	var gun: String = spot["gun"]
	var title: String = Weapons.spec(gun)["label"]
	if gun not in player.owned_weapons:
		return {"words": "BUY %s" % title, "item": gun}
	if player.weapon != gun:
		return {"words": "SWAP TO %s" % title, "item": "swap:" + gun}
	if _gun_full(gun):
		return {"words": "%s AMMO FULL" % title, "item": ""}
	return {"words": "REFILL %s" % title, "item": "refill:" + gun}


func _station_prompt(key: String) -> String:
	var offer := _station_offer()
	if offer.is_empty():
		return ""
	if offer["item"] == "":
		return offer["words"]
	if (offer["item"] as String).begins_with("swap:"):
		return "%s  %s" % [key, offer["words"]]
	var cost := _price(offer["item"], _me())
	var short: int = cost - int(_me()["points"])
	return "%s  %s  /  %d POINTS%s" % [key, offer["words"], cost, "  /  NEED %d MORE" % short if short > 0 else ""]


func _use_station() -> void:
	var item: String = _station_offer().get("item", "")
	if item.begins_with("swap:"):
		player.equip_weapon(item.trim_prefix("swap:"))
	elif item != "":
		_ask(item)


func _key_name() -> String:
	return "[%s]" % super._key_name()


# --- Display -------------------------------------------------------------------------------

func _make_hud() -> CanvasLayer:
	return RoundsHud.new()


func _build_match_ui() -> void:
	super._build_match_ui()
	_shop.notes = {"armor": "+30 armor, takes hits first"}
	# The new display has its own health, and the badge stands where the mode's name was.
	for item: Control in _hud_left.get_children():
		if item != _weapon_label:
			item.hide()
	_net_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_net_label.offset_left = -524
	_net_label.offset_right = -24
	_net_label.offset_top = 22
	_net_label.pivot_offset = Vector2(500, 0)
	_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_net_label.add_theme_font_size_override("font_size", 15)


func _process(delta: float) -> void:
	super._process(delta)
	if player != null and _hud != null:
		_watch_zombies(delta)


func _on_net_message(from: int, data: Dictionary) -> void:
	super._on_net_message(from, data)
	if is_host and String(data.get("t", "")) == "shot" and not data.has("swing") and _can_act(from):
		_hear_shot(remotes[from], data.get("q", 0) == 1)


func _refresh_match_ui() -> void:
	super._refresh_match_ui()
	if _menu == null:
		return
	var me := _me()
	if round_number != _shown_round:
		_shown_round = round_number
		_wave_total = maxi(1, zombies_left)
		_my_hits.clear()
		if round_number > 0:
			_hud.show_banner("ROUND %d" % round_number, Waves.brief(round_number, round_number % BOSS_EVERY == 0))
	elif phase == "intermission" and _shown_phase == "active":
		_hud.show_banner("ROUND %d CLEAR" % round_number, "+100 points. Restock before the next wave.", GOOD_TINT)
	_shown_phase = phase
	_wave_total = maxi(_wave_total, zombies_left)
	_hud.set_wave(round_number, zombies_left, _wave_total, me["kills"])
	_hud.set_vitals(player.health, player.max_health, me["plates"], me["armor"])


func _phase_text() -> String:
	if phase == "intermission" and not player.dying:
		return "NEXT ROUND IN %d" % maxi(0, ceili(_wave_timer))
	return super._phase_text()
