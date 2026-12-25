extends "res://scripts/private_match.gd"
## Zombie Rounds: waves built from all six zombie variants, stations to buy from around the
## arena, and plates that take hits before health does. The dead sometimes drop something
## useful, a bench upgrades guns, and every fifth round brings the Armored Riot Commander.
## The rounds themselves, the shop and the network messages are in private_match.gd, which
## Last Stand and Extraction share.

const Waves := preload("res://scripts/zombie_rounds_waves.gd")
const Stations := preload("res://scripts/zombie_rounds_stations.gd")
const RoundsHud := preload("res://scripts/zombie_rounds_hud.gd")
const Walker := preload("res://scripts/zombie_rounds_zombie.gd")
const Soldier := preload("res://scripts/zrounds_player.gd")
const Drops := preload("res://scripts/zrounds_drops.gd")
const Bench := preload("res://scripts/zrounds_bench.gd")
const Upgrades := preload("res://scripts/zrounds_upgrades.gd")
const Summary := preload("res://scripts/zrounds_summary.gd")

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
const DROP_CHANCE := 0.055
const DROP_SURELY := 22  # After this many kills without one, the next leaves something.
const BOUNTY := 1500  # To each player still standing when the Commander falls.
const COMMAND_INSTA := 5.0  # Insta-Kill only makes hits on the Commander this much harder.
const EXTRAS_EVERY := 0.2
const MENU_SIZE := Vector2(450, 334)
const SUMMARY_SIZE := Vector2(690, 470)

var stations: Stations
var _line: Array = []  # host: who is still to come this round
var _next_variant := Variants.PLAIN
var _pack_left := 0
var _wave_total := 1
var _rally_left := 0.0
var _my_hits: Dictionary = {}  # zombie id -> when this player last hit it
var _shown_round := 0
var _shown_phase := ""
var bench: Bench
var drops: Drops
var _summary: Summary
var _double_left := 0.0
var _insta_left := 0.0
var _drop_bag: Array = []
var _dry_kills := 0
var _extras_clock := 0.0
var _best_before := 0


func _ready() -> void:
	super._ready()
	player.net_shot.connect(func(_from: Vector3, _ends: Array) -> void: _hear_shot(player, WeaponBuild.suppressed(player.weapon)))


## Upgraded guns need a player of this mode's own. This is the last call before it enters the tree.
func _initial_spawn() -> Vector3:
	player.set_script(Soldier)
	return super._initial_spawn()


func _furnish_arena() -> void:
	stations = Stations.new()
	stations.name = "Stations"
	depot.add_child(stations)
	stations.build(map_id)
	bench = Bench.new()
	bench.name = "UpgradeBench"
	depot.add_child(bench)
	bench.build(map_id)
	drops = Drops.new()
	drops.name = "Drops"
	depot.add_child(drops)


# --- Waves ---------------------------------------------------------------------------------

func _begin_run() -> void:
	_rally_left = 0.0
	_shown_round = 0
	super._begin_run()
	_send_extras()


## Runs for the host and for guests, whenever a run starts over.
func _reset_loadout() -> void:
	super._reset_loadout()
	_best_before = Progress.best_round
	_double_left = 0.0
	_insta_left = 0.0
	_dry_kills = 0
	drops.clear()
	player.tiers = _tiers(Net.local_id)
	player.clear_count()
	player.resupply_match_ammo()


func _begin_round() -> void:
	super._begin_round()
	_line = Waves.roster(round_number, _remaining_to_spawn, _boss_due)
	_boss_due = false
	_pack_left = Waves.pack_size(round_number)
	for id in _life:
		_fill_plates(_member(id))


func _spawn_next() -> void:
	var before := _remaining_to_spawn
	var commander: bool = not _line.is_empty() and _line[0][0] == Zombie.Kind.BOSS
	# Gear and body follow from the shared number, so the Commander takes one in riot gear.
	while commander and Zombie.Gear.outfit_for(_next_zombie_id) != Zombie.Gear.Outfit.RIOT:
		_next_zombie_id += 1
	var id := _next_zombie_id
	super._spawn_next()
	if _remaining_to_spawn == before:
		return
	if commander:
		var z: Node3D = _zombies[id]
		z.fit_command(maxi(1, round_number / BOSS_EVERY))
		z.health *= Walker.COMMAND_HEALTH
		z.full_health = z.health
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
	_collect_drops()
	_extras_clock -= delta
	if _extras_clock <= 0.0:
		_send_extras()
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


func _host_hit(by: int, id: int, amount: float, zone: int, how := 0) -> bool:
	var z: Node3D = _zombies.get(id)
	if z == null or phase != "active":
		return super._host_hit(by, id, amount, zone, how)
	var gone: int = z.armor_stage.count(Zombie.Gear.Stage.GONE)
	var who := _member(by)
	var before: int = who["points"]
	var owed := 0
	if _insta_left > 0.0 and is_finite(amount) and amount > 0.0 and not z.dead:
		if z.is_commander():
			amount *= COMMAND_INSTA
		else:
			# Nothing left to wear down, and enough behind the shot to go through any gear.
			# It still pays what the shot itself was worth.
			owed = ceili(minf(amount, z.health) * 10.0) - 1
			z.health = minf(z.health, 0.01)
			amount = MAX_HIT
			if zone == Zombie.Zone.LEGS:
				zone = Zombie.Zone.BODY
	if not super._host_hit(by, id, amount, zone, how):
		return false
	who["points"] += maxi(0, owed) + BREAK_POINTS * (z.armor_stage.count(Zombie.Gear.Stage.GONE) - gone)
	if _double_left > 0.0:
		who["points"] += who["points"] - before
	if not _zombies.has(id):
		_leave_something(z)
	return true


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


# --- Drops -----------------------------------------------------------------------------------

func _leave_something(z: Node3D) -> void:
	if z.is_commander():
		drops.drop(Drops.Kind.AMMO, _floor_by(z.global_position))
		for id in _life:
			if not _is_down(id):
				_member(id)["points"] += BOUNTY
		_tell_all("bounty", 0)
		_send_extras()
		return
	_dry_kills += 1
	if drops.count() >= Drops.MOST or (randf() > DROP_CHANCE and _dry_kills < DROP_SURELY):
		return
	_dry_kills = 0
	if _drop_bag.is_empty():
		# Each sort once, in any order, before one comes again.
		_drop_bag = range(Drops.TITLES.size())
		_drop_bag.shuffle()
	drops.drop(_drop_bag.pop_back(), _floor_by(z.global_position))
	_send_extras()


# The nearest floor a player can walk to. Some die in the entrances.
func _floor_by(at: Vector3) -> Vector3:
	if depot.nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(depot.nav_map) > 0:
		at = NavigationServer3D.map_get_closest_point(depot.nav_map, at)
	var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 2.0, 1)
	return get_world_3d().direct_space_state.intersect_ray(down).get("position", at)


func _collect_drops() -> void:
	if phase not in ["active", "intermission"]:
		return
	for id in _life:
		var body := _player_node(id)
		if body == null or _is_down(id):
			continue
		var kind := drops.take(body.global_position)
		if kind < 0:
			continue
		match kind:
			Drops.Kind.DOUBLE: _double_left = Drops.DOUBLE_TIME
			Drops.Kind.INSTA: _insta_left = Drops.INSTA_TIME
			Drops.Kind.PLATE:
				for other in _life:
					if not _is_down(other):
						var who := _member(other)
						who["armor"] = maxi(1, who["armor"])
						_fill_plates(who)
		_tell_all("drop", kind)
		_send_extras()


# Everyone shares what is found, and each game does its own player's part.
func _tell_all(what: String, kind: int) -> void:
	_hear_news(what, kind)
	if Net.is_online():
		Net.send({"t": "zr_news", "run": _run, "what": what, "kind": kind})


func _hear_news(what: String, kind: int) -> void:
	if what == "bounty":
		_hud.callout("COMMANDER DOWN   +%d" % BOUNTY, GOOD_TINT)
		player._audio.play_cue("round")
		return
	_hud.callout(Drops.TITLES[kind], Drops.TINTS[kind])
	player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if kind == Drops.Kind.AMMO and not player.dying:
		player.resupply_match_ammo()


# --- What guests are told besides the snapshots ------------------------------------------------

func _send_extras() -> void:
	_extras_clock = EXTRAS_EVERY
	if not is_host or not Net.is_online():
		return
	var crew := {}
	for id in _life:
		crew[str(id)] = [_earned(id), _tiers(id)]
	var boss := _commander()
	Net.send({
		"t": "zr_extras", "run": _run, "double": snappedf(_double_left, 0.1), "insta": snappedf(_insta_left, 0.1),
		"drops": drops.pack(), "crew": crew, "boss": snappedf(boss.armor_share(), 0.01) if boss else 0.0,
	})


func _apply_extras(data: Dictionary) -> void:
	var rows: Variant = data.get("drops")
	var crew: Variant = data.get("crew")
	if not _numbers([data.get("double"), data.get("insta"), data.get("boss")], 3) or typeof(rows) != TYPE_ARRAY or typeof(crew) != TYPE_DICTIONARY:
		return
	_double_left = clampf(data["double"], 0.0, Drops.DOUBLE_TIME)
	_insta_left = clampf(data["insta"], 0.0, Drops.INSTA_TIME)
	drops.apply(rows.filter(func(row: Variant) -> bool: return _numbers(row, 6)))
	var boss := _commander()
	if boss:
		boss.show_armor_share(data["boss"])
	for key in crew:
		var row: Variant = crew[key]
		if typeof(row) != TYPE_ARRAY or row.size() != 2 or not _numbers([row[0]], 1) or typeof(row[1]) != TYPE_DICTIONARY or not _crew.has(int(key)):
			continue
		_crew[int(key)]["earned"] = maxi(0, int(row[0]))
		var tiers := _tiers(int(key))
		for gun in row[1]:
			if _numbers([row[1][gun]], 1) and (Shop.GUNS.has(gun) or gun == START_GUN):
				tiers[gun] = clampi(int(row[1][gun]), Upgrades.FIRST, Upgrades.TOP)


func _commander() -> Node3D:
	for z in _zombies.values():
		if z.is_commander():
			return z
	return null


# --- Upgrade bench ---------------------------------------------------------------------------

## The tiers of someone's guns. Missing means as bought.
func _tiers(id: int) -> Dictionary:
	return _member(id).get_or_add("tiers", {})


func _member(id: int) -> Dictionary:
	var known := _crew.has(id)
	var who := super._member(id)
	if not known:
		who["start"] = who["points"]
	return who


## Every point ever made in this run, spent or not. The host keeps count.
func _earned(id: int) -> int:
	var who := _member(id)
	if not is_host:
		return who.get("earned", 0)
	return who["points"] + who.get("spent", 0) - who.get("start", 500)


func _bench_offer() -> Dictionary:
	var gun: String = player.weapon
	if gun == "":
		return {"words": "FIELD UPGRADE BENCH  /  HOLD A WEAPON", "item": ""}
	var title: String = Weapons.spec(gun)["label"]
	var tier: int = player.tier_of(gun)
	if tier >= Upgrades.TOP:
		return {"words": "FIELD UPGRADE BENCH  /  %s IS %s" % [title, Upgrades.MARKS[tier]], "item": ""}
	return {"words": "FIELD UPGRADE BENCH  /  %s %s" % [title, Upgrades.MARKS[tier + 1]], "item": "upgrade:" + gun}


# --- Stations -------------------------------------------------------------------------------

func _can_shop(at: Vector3, item: String) -> bool:
	if item.begins_with("upgrade:"):
		return bench.in_reach(at)
	return super._can_shop(at, item) or stations.sells(at, item)


## The price now, or -1 when it cannot be bought.
func _price(item: String, who: Dictionary) -> int:
	if item == "plates":
		return Stations.PLATE_REFILL if who["plates"] < PLATE * who["armor"] else -1
	if item.begins_with("refill:"):
		var gun := item.trim_prefix("refill:")
		return Stations.refill_price(gun) if gun in who["guns"] else -1
	if item.begins_with("upgrade:"):
		var gun := item.trim_prefix("upgrade:")
		return Upgrades.price(int(who.get("tiers", {}).get(gun, Upgrades.FIRST))) if gun in who["guns"] else -1
	return Shop.price(item, who)


func _host_buy(id: int, item: String) -> bool:
	var who := _member(id)
	var before: int = who["points"]
	if not _host_sale(id, item):
		return false
	who["spent"] = who.get("spent", 0) + before - who["points"]
	return true


# What only this mode sells. Everything else goes over the shared counter.
func _own_goods(item: String) -> bool:
	return item in ["plates", "armor"] or item.begins_with("refill:") or item.begins_with("upgrade:")


func _host_sale(id: int, item: String) -> bool:
	if not _own_goods(item):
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
	elif item.begins_with("upgrade:"):
		var gun := item.trim_prefix("upgrade:")
		_tiers(id)[gun] = int(_tiers(id).get(gun, Upgrades.FIRST)) + 1
		_send_extras()
	return true


func _bought(item: String) -> void:
	if not _own_goods(item):
		super._bought(item)
		return
	player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if item.begins_with("refill:"):
		_fill_gun(item.trim_prefix("refill:"))
	elif item.begins_with("upgrade:"):
		# The host sends a guest the new tier just ahead of this.
		_finish_upgrade(item.trim_prefix("upgrade:"))
	if _shop.visible:
		_shop.refresh(_me())


func _finish_upgrade(gun: String) -> void:
	_fill_gun(gun)
	var tier: int = player.tier_of(gun)
	_hud.callout("%s   %s %s" % [Weapons.spec(gun)["label"], Upgrades.TITLES[tier], Upgrades.MARKS[tier]], Upgrades.TINTS[tier])
	player._audio.play_cue("round")


func _fill_gun(gun: String) -> void:
	if player.weapon == gun:
		player._reloading = false
		player._reload_left = 0.0
	player._ammo.erase(gun)
	player._ensure_ammo(gun)


func _gun_full(gun: String) -> bool:
	if not player._ammo.has(gun):
		return true
	var bag: Dictionary = player._ammo[gun]
	return int(bag["reserve"]) >= player.reserve_size(gun) and int(bag["mag"]) >= player.mag_size(gun)


## What the station in reach would do now: {"words", "item"}. No item means nothing to do.
func _station_offer() -> Dictionary:
	if bench.in_reach(player.global_position):
		return _bench_offer()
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
	_summary = Summary.new()
	_menu_detail.add_sibling(_summary)


func _process(delta: float) -> void:
	if phase in ["active", "intermission"]:
		_double_left = maxf(0.0, _double_left - delta)
		_insta_left = maxf(0.0, _insta_left - delta)
	super._process(delta)
	if player != null and _hud != null:
		_watch_zombies(delta)
		_show_tiers()


# The metal of every upgraded gun in sight: in both views of this player, and with friends.
func _show_tiers() -> void:
	player.tiers = _tiers(Net.local_id)
	var tier: int = player.tier_of(player.weapon)
	Upgrades.dress(player.humanoid._rifle, tier)
	if is_instance_valid(player.camera_rig._view_preview):
		Upgrades.dress(player.camera_rig._view_preview._model, tier)
	for id in remotes:
		var body: Node3D = remotes[id].humanoid
		if is_instance_valid(body) and _crew.has(id):
			Upgrades.dress(body._rifle, int(_tiers(id).get(_weapon_of(id), Upgrades.FIRST)))
	var title: String = _weapon_label.text
	if tier > Upgrades.FIRST:
		_weapon_label.text = "%s  %s" % [title, Upgrades.TITLES[tier]]
	_hud.set_tier(_weapon_label, tier)


func _on_net_message(from: int, data: Dictionary) -> void:
	super._on_net_message(from, data)
	if not is_host and from == _host_id and phase != "ended" and int(data.get("run", -1)) == _run:
		match String(data.get("t", "")):
			"zr_extras": _apply_extras(data)
			"zr_news":
				var kind := int(data.get("kind", -1))
				if kind >= 0 and kind < Drops.TITLES.size():
					_hear_news(String(data.get("what", "")), kind)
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
	_hud.set_boosts(_double_left if phase != "over" else 0.0, _insta_left if phase != "over" else 0.0)
	var boss := _commander()
	if boss:
		_hud.set_boss_armor(boss.armor_share())
	_show_summary(phase == "over")


# The match menu doubles as the card at the end of a run, so its buttons, focus and
# controller handling stay the same.
func _show_summary(over: bool) -> void:
	if over != _summary.visible:
		var box := SUMMARY_SIZE if over else MENU_SIZE
		_menu.offset_left = -box.x * 0.5
		_menu.offset_right = box.x * 0.5
		_menu.offset_top = -box.y * 0.5
		_menu.offset_bottom = box.y * 0.5
		_summary.visible = over
		_menu_detail.visible = not over
		_back_button.text = "BACK TO LOBBY" if not over or Net.is_online() else "[ESC]   BACK TO LOCAL GAMES"
	if not over:
		return
	_menu_title.text = "RUN SUMMARY"
	_start_button.text = "[R]   PLAY AGAIN"
	var me := _me()
	var note := "NEW BEST WAVE" if round_number > _best_before else ""
	if not _unlocked.is_empty():
		note += "%sUNLOCKED %s" % ["   /   " if note != "" else "", ", ".join(_unlocked)]
	_summary.fill({
		"wave": round_number, "kills": me["kills"], "heads": me["heads"], "accuracy": player.accuracy(),
		"points": _earned(Net.local_id), "best": maxi(Progress.best_round, round_number),
	}, note)


func _input(event: InputEvent) -> void:
	if phase == "over" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_request_retry()
		return
	super._input(event)


func _leave_match() -> void:
	if phase != "over" or Net.is_online():
		super._leave_match()
		return
	Net.leave()
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _phase_text() -> String:
	if phase == "intermission" and not player.dying:
		return "NEXT ROUND IN %d" % maxi(0, ceili(_wave_timer))
	return super._phase_text()
