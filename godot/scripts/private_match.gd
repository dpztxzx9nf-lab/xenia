extends "res://scripts/play.gd"

# The owner of a code is the only peer that simulates zombies and runs rounds.
# The existing relay only routes room messages; it does not run this mode.
const ROTATION := preload("res://scripts/map_rotation.gd")
const Shop := preload("res://scripts/arena_shop.gd")
const Depot := preload("res://scripts/arena_depot.gd")
const Hud := preload("res://scripts/arena_hud.gd")
const Progress := preload("res://scripts/zombie_progress.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const FX := preload("res://scripts/combat_fx.gd")
## Raise when the messages below change, so mismatched versions stop cleanly.
const PROTOCOL := 3
const ARENA_Y := Boot.PLANET_RADIUS
# At this elevation the default margin is smaller than a float position step.
const ARENA_COLLISION_MARGIN := 0.006
const MAX_ACTIVE := 18
const SPAWN_INTERVAL := 0.55
const BREAK_TIME := 10.0
const BOSS_EVERY := 5
const START_GUN := "glock"
const MAX_HIT := 40.0
const REVIVE_TIME := 2.5
const REVIVE_RANGE := 2.2
const REVIVE_HEALTH := 50.0
const BLAST_RADIUS := 4.5
const PARTICIPANT_SPAWN: Array[Vector2] = [
	Vector2(-2.0, 3.0), Vector2(1.0, 4.0), Vector2(-4.6, 4.5), Vector2(4.6, 3.0),
	Vector2(-2.0, -2.0), Vector2(1.6, -3.0), Vector2(-3.6, 0.5), Vector2(4.6, -1.5),
]

var is_host := false
var round_number := 0
var zombies_left := 0
var match_kills := 0
var phase := "waiting"
var depot: Node3D
var map_id: String="depot"
var _friends_solo_run := false
var _host_id := 0
var _run := 0
var _next_zombie_id := 1
var _remaining_to_spawn := 0
var _boss_due := false
var _wave_timer := 0.0
var _spawn_timer := 0.0
var _snapshot_clock := 0.0
var _since_host_update := 0.0
var _received_snapshot := false
var _outdated := false
var _qa_start_delay := 2.0
var _stuck_clock := 0.0
var _zombies: Dictionary = {}
var _life: Dictionary = {}
var _crew: Dictionary = {}  # player id -> points, kills and upgrades
var _deaths: Array = []  # host: kills since the last snapshot
var _swings: Dictionary = {}
var _blasts: Array = []  # host: drums about to go off
var _hit_window: Dictionary = {}
var _pending_hits: Dictionary = {}  # guest: damage not sent yet, by target and zone
var _hit_clock := 0.0
var _revive_left := REVIVE_TIME
var _revive_sent := 0.0
var _progress_saved := true
var _unlocked := PackedStringArray()
var _pause_requested := false
var _hud: CanvasLayer
var _shop: PanelContainer
var _menu: PanelContainer
var _menu_title: Label
var _menu_detail: Label
var _start_button: Button
var _resume_button: Button
var _back_button: Button


func _ready() -> void:
	_friends_solo_run = not Net.is_online() and Net.private_intent.is_empty()
	is_host = not Net.is_online() or Net.private_intent == "host"
	if is_host:
		_host_id = Net.local_id
	elif not Net.peers.is_empty():
		var ids := Net.peers.keys()
		ids.sort()
		_host_id = int(ids[0])
	Progress.load_saved()
	super._ready()
	# The depot uses flat floors, not the open world's radial ground.
	player.flat_ground = true
	player.safe_margin = ARENA_COLLISION_MARGIN
	player.manual_respawn = true
	if map_id == "depot":
		player.collision_mask |= depot.PLAYER_ONLY
	player.match_hit = _local_hit
	_life[Net.local_id] = player.max_health
	add_child(preload("res://scripts/zombie_warmup.gd").new())
	_build_match_ui()
	_reset_loadout()
	_refresh_match_ui()


func _exit_tree() -> void:
	_save_progress()


func _initial_spawn() -> Vector3:
	var starts: Array = depot.mode_spots.get("players", PARTICIPANT_SPAWN)
	var chosen: Variant = starts[clampi(Net.slot, 0, starts.size() - 1)]
	# A map with raised ground gives full positions; the Depot only needs x and z.
	if chosen is Vector3:
		return Vector3.UP * (ARENA_Y + 0.05) + chosen
	var at: Vector2 = chosen
	return Vector3(at.x, ARENA_Y + 0.05, at.y)


func _spawn_zombies(_p: CharacterBody3D) -> void:
	pass # Private waves spawn their own enemies, never the open world population.


func _place_offset() -> void:
	pass # _initial_spawn already separates private players on the flat arena.


func _build_minimap() -> void:
	pass # This is a small arena, not the globe.


func _make_world() -> void:
	depot = Node3D.new()
	depot.name = "Depot"
	map_id="depot" if Net.is_online() or Net.private_intent!="" else ROTATION.selected("survival")
	if map_id=="depot":
		depot.set_script(load("res://scripts/depot_map.gd"))
	elif map_id=="substation":
		depot.set_script(load("res://scripts/substation_map.gd"))
	elif map_id=="drydock":
		depot.set_script(load("res://scripts/drydock_map.gd"))
	else:
		depot.set_script(load("res://scripts/survival_maps.gd"))
		depot.set("map_id",map_id)
	depot.position.y = ARENA_Y
	add_child(depot)
	_furnish_arena()
	depot.build(is_host)


## A mode adds what it needs to the map here, before the walking routes are baked.
func _furnish_arena() -> void:
	pass


func _me() -> Dictionary:
	return _member(Net.local_id)


func _member(id: int) -> Dictionary:
	if not _crew.has(id):
		_crew[id] = Shop.fresh_player()
		# Anyone joining late gets enough to catch up on a gun.
		_crew[id]["points"] += 250 * maxi(0, round_number - 1)
	return _crew[id]


## Everyone starts a run with a pistol and nothing else.
func _reset_loadout() -> void:
	_crew[Net.local_id] = Shop.fresh_player()
	player.owned_weapons.assign([START_GUN])
	player.equip_weapon(START_GUN)
	player.resupply_match_ammo()
	_apply_upgrades()
	player.kills = 0
	_unlocked.clear()
	_progress_saved = false
	_hud.restart()


func _max_health(who: Dictionary) -> float:
	return Shop.max_health(who)


func _apply_upgrades() -> void:
	var me := _me()
	player.max_health = _max_health(me)
	player.damage_scale = 1.0 + 0.2 * me["damage"]
	player.reload_scale = pow(0.8, me["reload"])


func _save_progress() -> void:
	if _progress_saved or round_number < 1:
		return
	_progress_saved = true
	_unlocked = Progress.record(round_number, _me()["kills"], _me()["heads"])
	if phase == "over" and _friends_solo_run and not Net.is_online():
		FriendsRecords.record(FriendsRecords.board("zombies", map_id), round_number)


func _process(delta: float) -> void:
	super._process(delta)
	if player == null:
		return
	if is_host:
		if Net.auto_start and phase == "waiting":
			_qa_start_delay -= delta
			if _qa_start_delay <= 0.0:
				_start_button.pressed.emit()
		_host_tick(delta)
	elif phase != "ended":
		_since_host_update += delta
		_flush_hits(delta)
		if not Net.is_online() or not Net.peers.has(_host_id) or _since_host_update > 9.0:
			_end_match()
	_tick_interact(delta)
	_refresh_match_ui()


func _end_match() -> void:
	phase = "ended"
	_clear_zombies()
	_save_progress()


func _host_tick(delta: float) -> void:
	if phase == "ended":
		return
	if Net.private_intent == "host" and not Net.is_online():
		# Continue offline if the host loses access; connected guests leave gracefully.
		_move_host_record()
	_life[Net.local_id] = player.health
	for id in Net.peers:
		if not _life.has(id):
			_life[id] = _max_health(_member(id))
	for id in _life.keys():
		if id != Net.local_id and not Net.peers.has(id):
			for table: Dictionary in [_life, _crew, _hit_window]:
				table.erase(id)
	_tick_blasts(delta)
	match phase:
		"active":
			if not _anyone_alive():
				phase = "over"
				_remaining_to_spawn = 0
				_clear_zombies()
				_save_progress()
			else:
				_spawn_timer -= delta
				if _remaining_to_spawn > 0 and _zombies.size() < MAX_ACTIVE and _spawn_timer <= 0.0:
					_spawn_timer = SPAWN_INTERVAL
					_spawn_next()
				for z in _zombies.values():
					z.player = _nearest_living(z.global_position)
				_free_stuck(delta)
				# The roster and spawn budget decide wave completion, not a
				# separately decremented HUD counter.
				_sync_wave_remaining()
				if _remaining_to_spawn == 0 and _zombies.is_empty():
					phase = "intermission"
					_wave_timer = BREAK_TIME
					for id in _life:
						if float(_life[id]) > 0.0:
							_member(id)["points"] += 100
		"intermission":
			_wave_timer -= delta
			if _wave_timer <= 0.0:
				_begin_round()
	_snapshot_clock -= delta
	if Net.is_online() and _snapshot_clock <= 0.0:
		_snapshot_clock = 0.1
		_broadcast_snapshot()


# Losing the connection resets our id, so carry our own record over to the new one.
func _move_host_record() -> void:
	if _host_id != Net.local_id:
		_crew[Net.local_id] = _member(_host_id)
		_life.erase(_host_id)
		_crew.erase(_host_id)
		_host_id = Net.local_id


func _begin_run() -> void:
	_save_progress()
	_run += 1
	round_number = 0
	match_kills = 0
	_clear_zombies()
	_crew.clear()
	depot.close_all()
	_reset_loadout()
	player.respawn()
	_begin_round()


func _begin_round() -> void:
	round_number += 1
	# Growth is in the total wave size; bound concurrent characters to keep
	# packets and simulation costs small even many rounds into a match.
	_remaining_to_spawn = roundi((4 + 2 * round_number) * (1.0 + 0.5 * (_life.size() - 1)))
	_sync_wave_remaining()
	_boss_due = round_number % BOSS_EVERY == 0
	phase = "active"
	_spawn_timer = 1.0
	depot.reset_barrels()
	for id in _life:
		_life[id] = _max_health(_member(id))
	_new_round_for_player()
	player.health = player.max_health


func _new_round_for_player() -> void:
	if player.dying:
		player.respawn()
	player.grant_round_ammo(START_GUN)
	player._audio.play_cue("round")


func _sync_wave_remaining() -> void:
	zombies_left = _remaining_to_spawn + _zombies.size()


func _spawn_next() -> void:
	# Guard where the budget is consumed, even if another caller asks to spawn.
	if not is_host or phase != "active" or _remaining_to_spawn <= 0 or _zombies.size() >= MAX_ACTIVE:
		return
	_remaining_to_spawn -= 1
	var id := _next_zombie_id
	_next_zombie_id += 1
	var kind := _pick_kind()
	var plan := _plan_arrival(kind)
	var z := _make_zombie(id, plan["at"], false, kind, plan["state"])
	var step := float(round_number - 1)
	var tough := 2.8 + 0.48 * step + 0.02 * step * step
	var pace := 1.7 + 2.6 * (1.0 - exp(-0.10 * step))
	match kind:
		Zombie.Kind.RUNNER:
			tough *= 0.8
			pace = minf(4.3 + 0.10 * step, 5.6)
		Zombie.Kind.BRUTE:
			tough *= 5.0
			pace = minf(1.7 + 0.05 * step, 2.6)
		Zombie.Kind.BOSS:
			var tier := round_number / BOSS_EVERY
			tough = (60.0 + 50.0 * (tier - 1)) * (1.0 + 0.6 * (_life.size() - 1))
			pace = minf(2.2 + 0.2 * tier, 3.4)
		_:
			pace *= randf_range(0.85, 1.12)
	z.health = tough
	z.full_health = tough
	z.arena_speed = pace
	z.player = _nearest_living(z.global_position)


## Where the next zombie appears and the state it starts in, packed as in zombie_variants.gd.
func _plan_arrival(kind: int) -> Dictionary:
	var crawls := kind == Zombie.Kind.WALKER and round_number >= 2 and randf() < 0.08
	return {"at": depot.pick_spawn(_living_spots()) + Vector3.UP * 0.05, "state": int(crawls)}


func _living_spots() -> Array[Vector3]:
	var living: Array[Vector3] = []
	if player.health > 0.0:
		living.append(player.global_position)
	for other in remotes:
		if float(_life.get(other, 0)) > 0.0:
			living.append(remotes[other].global_position)
	return living


func _pick_kind() -> int:
	if _boss_due:
		_boss_due = false
		return Zombie.Kind.BOSS
	var roll := randf()
	if round_number >= 4 and roll < 0.10:
		return Zombie.Kind.BRUTE
	if round_number >= 3 and roll > 1.0 - minf(0.12 + 0.03 * (round_number - 3), 0.45):
		return Zombie.Kind.RUNNER
	return Zombie.Kind.WALKER


func _make_zombie(id: int, at: Vector3, mirror: bool, kind: int, state: int) -> CharacterBody3D:
	var z := CharacterBody3D.new()
	z.name = "Zombie%d" % id
	z.set_script(_zombie_script())
	z.arena_id = id
	z.kind = kind
	z.crawling = state & Variants.CRAWLS != 0
	z.variant = Variants.of(state)
	z.start_state = state
	z.safe_margin = ARENA_COLLISION_MARGIN
	z.replica = mirror
	z.position = at
	z.target_position = at
	z.enter_from(depot.entrance_offset(at))
	if not mirror:
		z.nav_map = depot.nav_map
		z.arena_attack = _zombie_attack
		z.swung.connect(func() -> void: _swings[id] = true)
	add_child(z)
	_zombies[id] = z
	return z


func _zombie_script() -> Script:
	return Zombie


# A zombie that makes no progress walks in again somewhere else, so rounds always finish.
func _free_stuck(delta: float) -> void:
	_stuck_clock += delta
	if _stuck_clock < 8.0:
		return
	_stuck_clock = 0.0
	for z in _zombies.values():
		var last: Vector3 = z.get_meta("last_spot", Vector3.INF)
		z.set_meta("last_spot", z.global_position)
		if z.player and not z.asleep and last.distance_to(z.global_position) < 0.6 and z.player.global_position.distance_to(z.global_position) > 3.0:
			z.global_position = depot.pick_spawn([z.player.global_position] as Array[Vector3]) + Vector3.UP * 0.05
			z.enter_from(depot.entrance_offset(z.global_position))


func _nearest_living(at: Vector3) -> Node3D:
	var best: Node3D = player if player.health > 0.0 else null
	var best_dist := INF if best == null else best.global_position.distance_squared_to(at)
	for id in remotes:
		var r: Node3D = remotes[id]
		if not r.got_state or float(_life.get(id, 0)) <= 0.0:
			continue
		var d := r.global_position.distance_squared_to(at)
		if d < best_dist:
			best_dist = d
			best = r
	return best


func _anyone_alive() -> bool:
	if player.health > 0.0:
		return true
	for id in remotes:
		if remotes[id].got_state and float(_life.get(id, 0)) > 0.0:
			return true
	return false


func _player_node(id: int) -> Node3D:
	return player if id == Net.local_id else remotes.get(id)


func _is_down(id: int) -> bool:
	return float(_life.get(id, 1.0)) <= 0.0


func _hurt_player(id: int, damage: float) -> void:
	if id == Net.local_id:
		player.take_damage(damage)
		_life[id] = player.health
	else:
		_life[id] = maxf(0.0, float(_life.get(id, 0)) - damage)


func _zombie_attack(target: Node3D, damage: float) -> void:
	if not is_host or phase != "active":
		return
	for id in _life:
		if _player_node(id) == target:
			_hurt_player(id, damage)
			return


# Drums share the hit messages with zombies and use negative numbers there.
func _local_hit(node: Node, amount: float, zone: int) -> bool:
	if phase not in ["active", "intermission"] or player.dying or not is_instance_valid(node):
		return false
	var drum := node.is_in_group("barrels")
	var id: int = -1 - node.index if drum else node.arena_id
	if not drum and _zombies.get(id) != node:
		return false
	var how: int = 0 if drum else node.struck_how
	if is_host:
		return _host_hit(Net.local_id, id, amount, zone, how)
	var key := [id, zone, how]
	_pending_hits[key] = minf(float(_pending_hits.get(key, 0.0)) + amount, MAX_HIT)
	if not drum:
		node.hit_from = player.global_position
		node.hit_by = player.weapon
		node.struck_how = how
		node.hit_dir = Zombie.blow_dir(player) if zone == Zombie.Zone.MELEE or how > 0 or Weapons.is_melee(player.weapon) else Vector3.ZERO
		node.show_hit(zone)
	return true


func _flush_hits(delta: float) -> void:
	_hit_clock -= delta
	if _pending_hits.is_empty() or _hit_clock > 0.0:
		return
	_hit_clock = 0.05
	var rows: Array = []
	for key in _pending_hits:
		rows.append([key[0], snappedf(_pending_hits[key], 0.001), key[1]] + ([key[2]] if key[2] else []))
	_pending_hits.clear()
	Net.send_to(_host_id, {"t": "zr_hits", "run": _run, "h": rows.slice(0, 40)})


func _host_hit(by: int, id: int, amount: float, zone: int, how := 0) -> bool:
	if not is_host or not is_finite(amount) or amount <= 0.0:
		return false
	if id < 0:
		_light_barrel(-1 - id, by, 0.0)
		return true
	if phase != "active" or not _zombies.has(id):
		return false
	var z: CharacterBody3D = _zombies[id]
	if not is_instance_valid(z) or z.dead or z.is_queued_for_deletion():
		return false
	var attacker := _player_node(by)
	if zone != Zombie.Zone.BLAST and attacker:
		z.hit_from = attacker.global_position
	z.hit_by = _weapon_of(by)
	z.struck_how = clampi(how, 0, Zombie.Melee.How.SLAM)
	z.hit_dir = Zombie.blow_dir(attacker) if attacker and (zone == Zombie.Zone.MELEE or how > 0 or Weapons.is_melee(z.hit_by)) else Vector3.ZERO
	amount = minf(amount, MAX_HIT)
	var who := _member(by)
	who["points"] += ceili(minf(amount, z.health) * 10.0)
	if not z.take_hit(amount, zone):
		return true
	_zombies.erase(id)
	_sync_wave_remaining()
	match_kills += 1
	who["kills"] += 1
	who["points"] += 50
	if zone == Zombie.Zone.HEAD:
		who["heads"] += 1
		who["points"] += 50
	elif zone == Zombie.Zone.MELEE:
		who["points"] += 80
	if z.kind >= Zombie.Kind.BRUTE:
		who["points"] += 500 if z.kind == Zombie.Kind.BOSS else 100
	if by == Net.local_id:
		player.confirm_kill.call_deferred()
	if Net.is_online():
		_deaths.append([id, by, zone, int(z.died_hard)])
		_snapshot_clock = minf(_snapshot_clock, 0.03)
	return true


func _accept_guest_hits(from: int, data: Dictionary) -> void:
	var rows: Variant = data.get("h")
	if phase not in ["active", "intermission"] or int(data.get("run", -1)) != _run or typeof(rows) != TYPE_ARRAY:
		return
	if not _can_act(from):
		return
	var now := Time.get_ticks_msec()
	var hits: Array = _hit_window.get(from, [now, 0])
	if now - int(hits[0]) > 1000:
		hits = [now, 0]
	for row in rows:
		if hits[1] >= 90:
			break
		if not (_numbers(row, 3) or _numbers(row, 4)) or float(row[1]) <= 0.0:
			continue
		var zone := int(row[2])
		if zone < 0 or zone > Zombie.Zone.HELMET:
			continue
		hits[1] += 1
		_host_hit(from, int(row[0]), float(row[1]), zone, int(row[3]) if row.size() > 3 else 0)
	_hit_window[from] = hits


func _can_act(id: int) -> bool:
	return remotes.has(id) and remotes[id].got_state and float(_life.get(id, 0)) > 0.0


func _numbers(row: Variant, count: int) -> bool:
	if typeof(row) != TYPE_ARRAY or row.size() != count:
		return false
	for v in row:
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)):
			return false
	return true


func _light_barrel(index: int, by: int, delay: float) -> void:
	if not depot.barrels.has(index):
		return
	for blast in _blasts:
		if blast["i"] == index:
			return
	_blasts.append({"i": index, "by": by, "left": delay})


func _tick_blasts(delta: float) -> void:
	for blast in _blasts.duplicate():
		blast["left"] -= delta
		if blast["left"] > 0.0:
			continue
		_blasts.erase(blast)
		if not depot.barrels.has(blast["i"]):
			continue
		var at: Vector3 = depot.barrels[blast["i"]].aim_center()
		_burst_barrel(blast["i"])
		_snapshot_clock = 0.0
		for id in _zombies.keys():
			var z: CharacterBody3D = _zombies[id]
			var gap := z.global_position.distance_to(at)
			if gap < BLAST_RADIUS:
				z.hit_from = at
				_host_hit(blast["by"], id, (10.0 + round_number) * (1.0 - 0.6 * gap / BLAST_RADIUS), Zombie.Zone.BLAST)
		for id in _life.keys():
			var body := _player_node(id)
			if body and not _is_down(id):
				var gap := body.global_position.distance_to(at)
				if gap < 3.5:
					_hurt_player(id, 45.0 * (1.0 - gap / 3.5))
		for i in depot.barrels.keys():
			if depot.barrels[i].global_position.distance_to(at) < BLAST_RADIUS:
				_light_barrel(i, blast["by"], 0.18)


func _burst_barrel(index: int) -> void:
	var drum: Node3D = depot.barrels[index]
	depot.barrels.erase(index)
	FX.explosion(self, drum.aim_center(), BLAST_RADIUS)
	preload("res://scripts/blast_wave.gd").push(self, drum.aim_center(), BLAST_RADIUS)
	drum.remove()
	if drum.global_position.distance_to(player.global_position) < 45.0:
		player._audio.play_blast()


func _clear_zombies() -> void:
	for z in _zombies.values():
		z.remove_from_group("zombies")
		z.queue_free()
	_zombies.clear()
	_blasts.clear()
	_deaths.clear()
	_pending_hits.clear()


# Buying, doors and revives. The host decides; guests ask.

func _ask(item: String) -> void:
	if is_host:
		if _host_buy(Net.local_id, item):
			_bought(item)
		else:
			player._audio.play_cue("deny")
	else:
		Net.send_to(_host_id, {"t": "zr_buy", "run": _run, "item": item})


func _host_buy(id: int, item: String) -> bool:
	var body := _player_node(id)
	if phase not in ["active", "intermission"] or body == null or _is_down(id):
		return false
	var who := _member(id)
	if item.begins_with("door:"):
		var index := int(item.substr(5))
		if index < 0 or index >= depot.doors.size() or depot.doors_open[index] or depot.door_near(body.global_position) != index:
			return false
		var cost: int = depot.doors[index]["cost"]
		if who["points"] < cost:
			return false
		who["points"] -= cost
		depot.open_door(index)
		player._audio.play_cue("shutter")
		return true
	var price := Shop.price(item, who)
	if price < 0 or who["points"] < price or not _can_shop(body.global_position, item):
		return false
	who["points"] -= price
	Shop.grant(item, who)
	if item == "medkit":
		_life[id] = _max_health(who)
	elif item == "armor":
		_life[id] = float(_life[id]) + 30.0
	return true


## Whether this can be bought from where someone stands.
func _can_shop(at: Vector3, _item: String) -> bool:
	return depot.supply_near(at)


## The local player's side of a finished purchase.
func _bought(item: String) -> void:
	if item.begins_with("door:"):
		return
	player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	var me := _me()
	if not is_host and Shop.price(item, me) >= 0:
		Shop.grant(item, me)
	_apply_upgrades()
	if Shop.GUNS.has(item):
		player.owned_weapons.append(item)
		player.equip_weapon(item)
	elif item == "ammo":
		player.resupply_match_ammo()
	elif item == "medkit":
		player.health = player.max_health
		player.act("wrap")
	elif item == "armor":
		player.health = minf(player.health + 30.0, player.max_health)
	_life[Net.local_id] = player.health
	if _shop.visible:
		_shop.refresh(me)


func _downed_near() -> int:
	for id in remotes:
		if _is_down(id) and _life.has(id) and remotes[id].global_position.distance_to(player.global_position) < REVIVE_RANGE:
			return id
	return -1


func _host_revive(by: int, id: int) -> void:
	var helper := _player_node(by)
	var body := _player_node(id)
	if phase not in ["active", "intermission"] or by == id or helper == null or body == null or _is_down(by) or not _is_down(id):
		return
	if helper.global_position.distance_to(body.global_position) > REVIVE_RANGE + 1.0:
		return
	_life[id] = REVIVE_HEALTH
	_member(by)["points"] += 100
	if id == Net.local_id:
		player.revive(REVIVE_HEALTH)


func _tick_interact(delta: float) -> void:
	var prompt := ""
	var hold := -1.0
	_revive_sent = maxf(0.0, _revive_sent - delta)
	if phase in ["active", "intermission"] and not player.dying and not player.match_controls_locked:
		var key := _key_name()
		var pressed := Input.is_action_just_pressed("interact")
		var friend := _downed_near()
		var door: int = depot.door_near(player.global_position)
		if friend >= 0 and _revive_sent <= 0.0:
			prompt = "HOLD %s TO REVIVE" % key
			if Input.is_action_pressed("interact"):
				_revive_left -= delta
				hold = 1.0 - _revive_left / REVIVE_TIME
				if _revive_left <= 0.0:
					_revive_sent = 1.0
					if is_host:
						_host_revive(Net.local_id, friend)
					else:
						Net.send_to(_host_id, {"t": "zr_revive", "run": _run, "id": friend})
			else:
				_revive_left = REVIVE_TIME
		elif door >= 0:
			var cost: int = depot.doors[door]["cost"]
			prompt = "%s  OPEN %s  /  %d POINTS" % [key, depot.doors[door]["name"], cost]
			if pressed:
				_ask("door:%d" % door)
		elif _station_prompt(key) != "":
			prompt = _station_prompt(key)
			if pressed:
				_use_station()
		elif depot.supply_near(player.global_position):
			prompt = "%s  SUPPLIES" % key
			if pressed:
				_shop.open(_me())
	if hold < 0.0:
		_revive_left = REVIVE_TIME
	_hud.set_prompt(prompt)
	_hud.set_hold(hold)


## What a station in reach offers, or nothing. A mode with its own stations fills these in.
func _station_prompt(_key: String) -> String:
	return ""


func _use_station() -> void:
	pass


func _key_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("interact", Settings.values)
	return Settings.binding_label("interact", Settings.values)


func _broadcast_snapshot() -> void:
	var packed: Array = []
	for id in _zombies:
		var z: CharacterBody3D = _zombies[id]
		var p := z.global_position
		var pace := z.get_real_velocity().slide(Vector3.UP).length()
		var flags: int = z.pack_state() | (Variants.SWINGS if _swings.has(id) else 0)
		packed.append([id, snappedf(p.x, 0.01), snappedf(p.y - ARENA_Y, 0.01), snappedf(p.z, 0.01), snappedf(z.rotation.y, 0.01), snappedf(pace, 0.1), snappedf(z.health / z.full_health, 0.01), z.kind, flags])
	_swings.clear()
	var crew := {}
	for id in _life:
		var who := _member(id)
		crew[str(id)] = [snappedf(_life[id], 0.1), who["points"], who["kills"], who["heads"], who["damage"], who["armor"], who["reload"], snappedf(who["plates"], 0.1)]
	var st := {
		"t": "zr_state", "v": PROTOCOL, "run": _run, "round": round_number, "left": zombies_left, "kills": match_kills,
		"phase": phase, "wait": ceili(_wave_timer), "crew": crew, "doors": depot.door_mask(), "drums": depot.barrel_mask(),
		"z": packed, "dead": _deaths,
	}
	Net.send(st)
	_deaths = []


func _apply_snapshot(data: Dictionary) -> void:
	if int(data.get("v", 0)) != PROTOCOL:
		_outdated = true
		_end_match()
		return
	var rows: Variant = data.get("z")
	var crew: Variant = data.get("crew")
	var deaths: Variant = data.get("dead")
	var next_phase := String(data.get("phase", ""))
	if typeof(rows) != TYPE_ARRAY or rows.size() > MAX_ACTIVE or typeof(crew) != TYPE_DICTIONARY or typeof(deaths) != TYPE_ARRAY:
		return
	if next_phase not in ["waiting", "active", "intermission", "over"]:
		return
	var incoming_run := int(data.get("run", -1))
	var incoming_round := int(data.get("round", -1))
	if incoming_run < _run or incoming_round < 0 or (incoming_run == _run and incoming_round < round_number):
		return
	_since_host_update = 0.0
	var first := not _received_snapshot
	_received_snapshot = true
	var new_run := incoming_run != _run
	var new_round := new_run or incoming_round != round_number
	if new_run:
		_save_progress()
		_clear_zombies()
		_reset_loadout()
		player.respawn()
	_run = incoming_run
	round_number = incoming_round
	phase = next_phase
	zombies_left = maxi(0, int(data.get("left", 0)))
	match_kills = maxi(0, int(data.get("kills", 0)))
	_wave_timer = float(data.get("wait", 0))
	_apply_crew(crew)
	if new_round and round_number > 0:
		_new_round_for_player()
	_apply_local_health()
	_apply_arena(int(data.get("doors", 0)), int(data.get("drums", 0)), first or new_round)
	for row in deaths:
		if _numbers(row, 4) and _zombies.has(int(row[0])):
			_guest_death(int(row[0]), int(row[1]), int(row[2]), int(row[3]) == 1)
	_apply_zombies(rows)
	if phase == "over":
		_save_progress()


func _apply_crew(crew: Dictionary) -> void:
	var present := {}
	for key in crew:
		var row: Variant = crew[key]
		if not _numbers(row, 8):
			continue
		var id := int(key)
		present[id] = true
		if not _crew.has(id):
			_crew[id] = Shop.fresh_player()
		var who: Dictionary = _crew[id]
		_life[id] = maxf(0.0, float(row[0]))
		who["points"] = maxi(0, int(row[1]))
		who["kills"] = maxi(0, int(row[2]))
		who["heads"] = maxi(0, int(row[3]))
		who["damage"] = clampi(int(row[4]), 0, 3)
		who["armor"] = clampi(int(row[5]), 0, 3)
		who["reload"] = clampi(int(row[6]), 0, 2)
		who["plates"] = maxf(0.0, float(row[7]))
	for id in _life.keys():
		if not present.has(id) and id != Net.local_id:
			_life.erase(id)
			_crew.erase(id)
	_apply_upgrades()
	if _shop.visible:
		_shop.refresh(_me())


func _apply_local_health() -> void:
	var health := clampf(float(_life.get(Net.local_id, player.health)), 0.0, player.max_health)
	if player.dying and health > 0.0:
		player.revive(health)
	elif health < player.health:
		player.take_damage(player.health - health)
	else:
		player.health = health


func _apply_arena(doors: int, drums: int, quiet: bool) -> void:
	if doors & 3 == 0 and depot.door_mask() != 0:
		depot.close_all()
	for i in depot.doors.size():
		if doors & (1 << i) and not depot.doors_open[i]:
			depot.open_door(i)
			player._audio.play_cue("shutter")
	if drums & ~depot.barrel_mask():
		depot.reset_barrels()
	for i in depot.barrels.keys():
		if drums & (1 << i) == 0:
			if quiet:
				depot.barrels[i].remove()
				depot.barrels.erase(i)
			else:
				_burst_barrel(i)


func _guest_death(id: int, by: int, zone: int, hard: bool) -> void:
	var z: CharacterBody3D = _zombies[id]
	var killer := _player_node(by)
	if killer and zone != Zombie.Zone.BLAST:
		z.hit_from = killer.global_position
	z.hit_by = _weapon_of(by)
	z.hit_dir = Zombie.blow_dir(killer) if killer and (zone == Zombie.Zone.MELEE or Weapons.is_melee(z.hit_by)) else Vector3.ZERO
	z._die(zone, hard)
	_zombies.erase(id)
	if by == Net.local_id:
		player.confirm_kill()


func _apply_zombies(rows: Array) -> void:
	var seen := {}
	for row in rows:
		if not _numbers(row, 9):
			continue
		var id := int(row[0])
		var at := Vector3(clampf(float(row[1]), -20, 20), ARENA_Y + clampf(float(row[2]), -1, 7), clampf(float(row[3]), -18, 18))
		var flags := int(row[8])
		var z: CharacterBody3D = _zombies.get(id)
		if not is_instance_valid(z):
			z = _make_zombie(id, at, true, clampi(int(row[7]), 0, Zombie.Kind.BOSS), flags & ~Variants.SWINGS)
		z.target_position = at
		z.target_yaw = float(row[4])
		z.target_speed = clampf(float(row[5]), 0, 12)
		z.health = float(row[6]) * z.full_health
		z.show_state(flags)
		if flags & Variants.SWINGS:
			z.humanoid.attack()
		seen[id] = true
	for id in _zombies.keys():
		if not seen.has(id):
			var z: CharacterBody3D = _zombies[id]
			z.remove_from_group("zombies")
			z.queue_free()
			_zombies.erase(id)


func _on_net_message(from: int, data: Dictionary) -> void:
	if not Net.peers.has(from) or phase == "ended":
		return
	var this_run := int(data.get("run", -1)) == _run
	match String(data.get("t", "")):
		"zr_state":
			if not is_host and from == _host_id:
				_apply_snapshot(data)
		"zr_hits":
			if is_host:
				_accept_guest_hits(from, data)
		"zr_buy":
			if is_host and this_run and _can_act(from):
				var item := String(data.get("item", "")).left(24)
				var ok := _host_buy(from, item)
				Net.send_to(from, {"t": "zr_bought", "run": _run, "item": item, "ok": ok})
		"zr_bought":
			if not is_host and from == _host_id and this_run:
				if data.get("ok") == true:
					_bought(String(data.get("item", "")))
				else:
					player._audio.play_cue("deny")
		"zr_revive":
			if is_host and this_run and _can_act(from):
				_host_revive(from, int(data.get("id", -1)))
		"zr_retry":
			if is_host and phase == "over":
				_begin_run()
		_:
			super._on_net_message(from, data)


func _update_net_label() -> void:
	if _net_label == null:
		return
	if Net.is_online():
		_net_label.text = "PARTY ZOMBIES    /    %d FRIEND(S)    /    ESC MENU" % Net.peer_count()
	else:
		_net_label.text = "PRIVATE ZOMBIES  /  %s  /  ESC MENU" % ROTATION.map_title(map_id).to_upper()


func _request_retry() -> void:
	if is_host and phase in ["waiting", "over"]:
		if phase == "waiting" and Net.party_expected > 0 and Net.peer_count() + 1 < Net.party_expected:
			return
		_pause_requested = false
		_begin_run()
		_refresh_match_ui()
	elif not is_host and phase == "over":
		Net.send_to(_host_id, {"t": "zr_retry"})


func _leave_match() -> void:
	Net.leave()
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _input(event: InputEvent) -> void:
	if _menu and _menu.visible:
		Controller.consume_gameplay_button(event)
	if _shop and _shop.visible:
		Controller.consume_gameplay_button(event)
		# The controller's use button also moves through the list, so only a key closes here.
		var again := event is InputEventKey and event.is_action_pressed("interact")
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back") or again:
			_shop.hide()
			_refresh_match_ui()
			get_viewport().set_input_as_handled()
		return
	var modal_back := _menu and _menu.visible and event.is_action_pressed("pad_back")
	if event.is_action_pressed("ui_cancel") or modal_back:
		if phase == "active" or phase == "intermission":
			if not modal_back or _pause_requested:
				_pause_requested = not _pause_requested
				_refresh_match_ui()
		else:
			_leave_match()
		get_viewport().set_input_as_handled()


func _unhandled_input(_event: InputEvent) -> void:
	pass # No globe map toggle in a private arena.


func _build_match_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_hud = _make_hud()
	add_child(_hud)
	_shop = Shop.new()
	layer.add_child(_shop)
	_shop.buy.connect(_ask)
	_shop.closed.connect(_shop.hide)
	_menu = PanelContainer.new()
	_menu.set_anchors_preset(Control.PRESET_CENTER)
	_menu.offset_left = -225
	_menu.offset_right = 225
	_menu.offset_top = -167
	_menu.offset_bottom = 167
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(12)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	_menu.add_theme_stylebox_override("panel", style)
	layer.add_child(_menu)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 11)
	_menu.add_child(rows)
	_menu_title = Label.new()
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_title.add_theme_font_size_override("font_size", 29)
	rows.add_child(_menu_title)
	_menu_detail = Label.new()
	_menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_menu_detail)
	_start_button = _button(rows, "START ROUND 1", _request_retry)
	_resume_button = _button(rows, "RESUME", func() -> void:
		_pause_requested = false
		_refresh_match_ui())
	Settings.add_pause_button(_resume_button)
	_back_button = _button(rows, "BACK TO LOBBY", _leave_match)
	Settings.changed.connect(_apply_private_hud_settings)
	_apply_private_hud_settings()


func _make_hud() -> CanvasLayer:
	return Hud.new()


func _apply_private_hud_settings() -> void:
	for label: Label in [_menu_title, _menu_detail]:
		HUD_PREFS.contrast_label(label)


func _button(rows: VBoxContainer, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	rows.add_child(b)
	return b


func _refresh_match_ui() -> void:
	if _menu == null:
		return
	_update_net_label()
	var me := _me()
	_hud.set_round("ROUND %d" % round_number if round_number > 0 else ROTATION.map_title(map_id).to_upper())
	_hud.set_points(me["points"])
	_hud.set_team(_team_text())
	_hud.set_boss(_boss_health())
	_hud.set_phase(_phase_text())
	player.kills = me["kills"]
	_count_label.text = "ZOMBIES LEFT  %d    KILLS  %d" % [zombies_left, me["kills"]]
	_weapon_label.text = Weapons.spec(player.weapon)["label"] if player.weapon != "" else "FISTS"
	_label_friends()
	_died_label.hide()
	var playing := phase == "active" or phase == "intermission"
	var show_menu: bool = not playing or _pause_requested
	if _shop.visible and (show_menu or player.dying or not depot.supply_near(player.global_position)):
		_shop.hide()
	var show_cursor := show_menu or _shop.visible
	if player.match_controls_locked != show_cursor or (show_cursor and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if show_cursor else Boot.gameplay_mouse_mode()
	_menu.visible = show_menu
	player.match_controls_locked = show_cursor
	_crosshair.visible = not show_cursor and not player.dying
	if not show_menu:
		return
	_resume_button.visible = playing and _pause_requested
	_start_button.visible = (phase == "waiting" and is_host) or phase == "over"
	_start_button.text = "PLAY AGAIN" if phase == "over" else "START ROUND 1"
	_start_button.disabled = phase == "waiting" and Net.party_expected > 0 and Net.peer_count() + 1 < Net.party_expected
	var focus := get_viewport().gui_get_focus_owner()
	if not Settings.menu_open() and (not is_instance_valid(focus) or not _menu.is_ancestor_of(focus)):
		var first := _resume_button if _resume_button.visible else (_start_button if _start_button.visible else _back_button)
		first.grab_focus()
	if phase == "ended":
		_menu_title.text = "MATCH ENDED"
		_menu_detail.text = "You and the host have different game versions. Update to play together." if _outdated else "The host disconnected or did not respond."
	elif phase == "over":
		_menu_title.text = "GAME OVER"
		_menu_detail.text = "Round %d  /  %d kills  /  %d headshots\nBest round %d" % [round_number, _me()["kills"], _me()["heads"], Progress.best_round]
		if not _unlocked.is_empty():
			_menu_detail.text += "\nUnlocked %s" % ", ".join(_unlocked)
	elif phase == "waiting":
		_menu_title.text = "%s  /  ZOMBIE ROUNDS" % ROTATION.map_title(map_id).to_upper()
		if Net.is_online():
			if is_host:
				_menu_detail.text = "Party %d / %d connected. Start when everyone arrives." % [Net.peer_count() + 1, Net.party_expected] if Net.party_expected > 0 else "Waiting for your party."
			else:
				_menu_detail.text = "Waiting for your party leader to start." if _received_snapshot else "Connecting to party leader..."
		else:
			_menu_detail.text = "Earn points from hits and kills. Spend them on guns, upgrades and doors."
	else:
		_menu_title.text = "MATCH MENU"
		_menu_detail.text = "This match continues while the menu is open."


func _phase_text() -> String:
	if player.dying and phase in ["active", "intermission"]:
		return "YOU ARE DOWN  /  A FRIEND CAN REVIVE YOU"
	if phase == "intermission":
		return "ROUND CLEAR  /  NEXT IN %d" % maxi(0, ceili(_wave_timer))
	return ""


func _team_text() -> String:
	var lines := PackedStringArray()
	var number := 2
	for id in remotes:
		var state := "DOWN" if _is_down(id) else "%d" % _member(id)["points"]
		lines.append("FRIEND %d    %s" % [number, state] if remotes.size() > 1 else "FRIEND    %s" % state)
		number += 1
	return "\n".join(lines)


func _label_friends() -> void:
	for id in remotes:
		if _is_down(id):
			remotes[id].set_tag("REVIVE", Color("FF5A4A"))
		else:
			remotes[id].set_tag("Friend", Color.WHITE)


## Share of the boss's health left, or -1 when there is no boss.
func _boss_health() -> float:
	for z in _zombies.values():
		if z.kind == Zombie.Kind.BOSS:
			return z.health / z.full_health
	return -1.0

