extends Node3D
## Multi-stage co-op POI raids at three major sites.
##
## [E] at the Raid Breach Terminal starts Stage 1: clear the courtyard pack.
## Stage 2: power the lock, which hums and strobes while a timed hold runs.
## Stage 3: the vault opens a physical cache. Each survivor claims their own payout.
## In a shared world whoever runs its zombies also runs the raids: the world server, or on the relay
## the one player who does. The infected are then ordinary zombies of that world, see `host`, and
## every other game only follows the stages. Rewards stay with the player who takes them.

const Aim := preload("res://scripts/aim_use.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const MeshKit := preload("res://scripts/world_gen/coop_raids/raid_mesh.gd")
const Hud := preload("res://scripts/world_gen/coop_raids/raid_hud.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const REACH := 3.2
const ZONE := 16.0
const PACK := 6
const AFAR: Array[float] = [22.0, 18.0, 14.0]  # From where they come. The lock is only held for so long.
const LOST := 50.0  # Metres from the terminal. One that got there is of no use to anybody.
const LEFT := 90.0  # With nobody this near for so long the raid is off.
const LEFT_FOR := 8.0
const HEARD := 60.0
const TELL_EVERY := 1.0
const NOTICE := 34.0
const LOSE := 44.0
const FAR := 200.0  # Further off than this they are brought up to date in turns.
const HOLD := 28.0
const LINGER := 12.0
const COOLDOWN := 75.0
const HUM_RADIUS := 92.0
const GLOW_RADIUS := 70.0
const WAVE_GAP := 6.5
const WORTH_PAY := 260
const SCRAP_PAY := 34
const AMMO_PAY := 2
const MEDKIT_PAY := 2
const GUNS: Array[String] = ["m4", "ak", "scar", "aug", "tavor", "mpx", "mp7", "mossberg"]

## [id, display name, pad, x, z, yaw]
const SITES: Array[Array] = [
	[&"town", "Main Town Courtyard", &"main_street", 11.6, -28.4, 0.0],
	[&"airfield", "Red Mesa Airfield", &"airfield", 28.4, -46.2, 90.0],
	[&"harbor", "Kelp Bay Harbor", &"kelp_bay_port", -22.8, 18.6, 180.0],
]

enum Phase { IDLE, PERIMETER, LOCK, HOLD, VAULT, COOL }

var hold_seconds := HOLD
var linger_seconds := LINGER
var cooldown := COOLDOWN
var pack_size := PACK
var world: Node
var host: Node  # Has _zombies and _packs, raise_held() and hold_ready(). See held_infected.gd.
var spots_of: Callable  # Where everybody is, for a server that has no player of its own.
var tell: Callable  # How a server says pack() to everybody.
var zone: Node3D
var player: CharacterBody3D
var hud: Hud
var prompt: LootHud
var rows: Array[Dictionary] = []
var views: Array[Node3D] = []
var last_stimuli := 0
var last_reward: Dictionary = {}
var completed := 0
var claimed: Dictionary = {}  # site index -> true after this player takes the cache

var _shown := false
var _clock := 0.0
var _look_at := 0  # The far one whose turn it is to be brought up to date.
var _wave_wait := 0.0
var _dice := RandomNumberGenerator.new()
var _bound := false
var _next_zombie := 7000
var _tell_in := 0.0
var _raise_in := 0.0
var asks: Aim.Asker  # For the key.


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(host, live_zone, who)
	return made


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, with_view := true) -> void:
	name = "CoopRaids"
	world = host
	zone = live_zone
	player = who
	_shown = with_view
	_fill_sites()


func boot_rules() -> void:
	name = "CoopRaids"
	_shown = false
	_fill_sites()


func _ready() -> void:
	if rows.is_empty():
		_fill_sites()
	_dice.randomize()
	if _shown:
		prompt = LootHud.new()
		prompt.name = "RaidPrompt"
		add_child(prompt)
		asks = Aim.Asker.new(_tick_key, prompt.offered)
		hud = Hud.new()
		add_child(hud)
		if zone:
			for i in rows.size():
				views.append(_raise(i))
	_bind_net()
	present(0.0)


## For whoever runs the zombies of a shared world from now on, and has only followed until now.
## The pack is among the world's zombies already. Only those that had yet to come are raised.
func take_over() -> void:
	for i in rows.size():
		rows[i]["pack"] = []
		rows[i]["due"] = []
		if phase_of(i) != Phase.PERIMETER:
			continue
		for id: int in rows[i].get("ids", []):
			var zombie: Node3D = _host()._zombies.get(id) if _host() else null
			if zombie:
				_brief(zombie, i)
				rows[i]["pack"].append(zombie)
		_spawn_pack(i, remaining_of(i) - rows[i]["pack"].size())


func _exit_tree() -> void:
	if _bound and Net.message.is_connected(_hear):
		Net.message.disconnect(_hear)
		_bound = false
	WorldStimuli.silence(self)


func _process(delta: float) -> void:
	_clock += delta
	if _owns_sim():
		tick(delta, _bodies())
	present(delta)
	_maps()


func site_count() -> int:
	return SITES.size()


func site_at(i: int) -> Vector3:
	return rows[i]["at"] if i >= 0 and i < rows.size() else Vector3.ZERO


func lock_at(i: int) -> Vector3:
	return rows[i]["lock"] if i >= 0 and i < rows.size() else Vector3.ZERO


func vault_at(i: int) -> Vector3:
	return rows[i]["vault"] if i >= 0 and i < rows.size() else Vector3.ZERO


func phase_of(i: int) -> int:
	return int(rows[i]["phase"]) if i >= 0 and i < rows.size() else Phase.IDLE


func remaining_of(i: int) -> int:
	return int(rows[i]["left"]) if i >= 0 and i < rows.size() else 0


func hold_left(i: int) -> float:
	return float(rows[i]["hold"]) if i >= 0 and i < rows.size() else 0.0


func grounded(i: int) -> bool:
	if i < 0 or i >= rows.size():
		return false
	var at: Vector3 = rows[i]["at"]
	return absf(at.y - Places.height_at(at.x, at.z)) < 0.08


func led_energy(i: int) -> float:
	if i < 0 or i >= views.size():
		return MeshKit.LED_GLOW
	return MeshKit.led_energy(views[i].get_node_or_null(^"Breach") as Node3D)


func crate_energy(i: int) -> float:
	if i < 0 or i >= views.size():
		return MeshKit.CRATE_GLOW
	return MeshKit.crate_energy(views[i].get_node_or_null(^"Cache") as Node3D)


func live(i: int) -> bool:
	var phase := phase_of(i)
	return phase == Phase.PERIMETER or phase == Phase.LOCK or phase == Phase.HOLD or phase == Phase.VAULT


func near_site(spot: Vector3, reach := REACH) -> int:
	var best := -1
	var gap := reach
	for i in rows.size():
		for key in ["at", "lock", "vault"]:
			var d := _flat(spot, rows[i][key])
			if d <= gap and absf(spot.y - rows[i][key].y) < 3.4:
				gap = d
				best = i
	return best


func in_zone(i: int, spot: Vector3) -> bool:
	if i < 0 or i >= rows.size():
		return false
	return _flat(spot, rows[i]["at"]) <= ZONE and absf(spot.y - rows[i]["at"].y) < 5.0


func offer(spot: Vector3, key: String) -> Dictionary:
	var i := near_site(spot)
	if i < 0:
		return {}
	var phase := phase_of(i)
	if phase == Phase.COOL:
		return {"text": "RAID READY IN %d" % ceili(float(rows[i]["cool"])), "act": "", "i": i}
	if phase == Phase.IDLE and _near(spot, rows[i]["at"], REACH):
		return {"text": "%s  Breach Raid" % key, "act": "breach", "i": i}
	if phase == Phase.PERIMETER:
		return {"text": "CLEAR THE PERIMETER  %d LEFT" % remaining_of(i), "act": "", "i": i}
	if phase == Phase.LOCK and _near(spot, rows[i]["lock"], REACH):
		return {"text": "%s  Power the Lock" % key, "act": "lock", "i": i}
	if phase == Phase.HOLD:
		return {"text": "HOLD THE LOCK  %d" % ceili(hold_left(i)), "act": "", "i": i}
	if phase == Phase.VAULT and _near(spot, rows[i]["vault"], REACH + 0.4):
		if claimed.get(i, false):
			return {"text": "CACHE CLAIMED", "act": "", "i": i}
		return {"text": "%s  Claim Raid Cache" % key, "act": "claim", "i": i}
	if phase == Phase.LOCK:
		return {"text": "POWER THE LOCK TERMINAL", "act": "", "i": i}
	return {"text": String(rows[i]["name"]).to_upper(), "act": "", "i": i}


func start(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or phase_of(i) != Phase.IDLE:
		return false
	if not _near(spot, rows[i]["at"], reach):
		return false
	rows[i]["phase"] = Phase.PERIMETER
	rows[i]["left"] = pack_size
	rows[i]["hold"] = 0.0
	rows[i]["cool"] = 0.0
	claimed.erase(i)
	_spawn_pack(i, pack_size)
	_announce(i, "RAID STARTED", "Clear the perimeter", "gold")
	_sync()
	return true


func note_kill(i: int, n := 1) -> void:
	if phase_of(i) != Phase.PERIMETER and phase_of(i) != Phase.HOLD:
		return
	if phase_of(i) == Phase.PERIMETER:
		rows[i]["left"] = maxi(0, remaining_of(i) - n)
		if remaining_of(i) <= 0:
			rows[i]["phase"] = Phase.LOCK
			_announce(i, "PERIMETER CLEAR", "Power the lock terminal", "ok")
	_sync()


func power_lock(i: int, spot: Vector3, reach := REACH) -> bool:
	if phase_of(i) != Phase.LOCK:
		return false
	if not _near(spot, rows[i]["lock"], reach):
		return false
	rows[i]["phase"] = Phase.HOLD
	rows[i]["hold"] = hold_seconds
	_wave_wait = 0.35
	_pulse(i)
	_announce(i, "LOCK POWERED", "Hold the vault until it opens", "gold")
	_sync()
	return true


func tick(delta: float, bodies: Array) -> void:
	_clock += delta
	_tell_in -= delta
	if _tell_in <= 0.0:
		_tell_in = TELL_EVERY
		if rows.any(func(row: Dictionary) -> bool: return row["phase"] != Phase.IDLE):
			_sync()  # Also for somebody who has only just come.
	_raise_due(delta, bodies)
	for i in rows.size():
		var row: Dictionary = rows[i]
		if zone and live(i):
			var near := bodies.any(func(body: Variant) -> bool: return body is Vector3 and _flat(body, row["at"]) < LEFT)
			row["quiet"] = 0.0 if near else float(row.get("quiet", 0.0)) + delta
			if row["quiet"] > LEFT_FOR:
				_call_off(i)
				continue
		match int(row["phase"]):
			Phase.COOL:
				row["cool"] = maxf(0.0, float(row["cool"]) - delta)
				if float(row["cool"]) <= 0.0:
					row["phase"] = Phase.IDLE
					row["cool"] = 0.0
					row["left"] = 0
					_clear_pack(i)
					claimed.erase(i)
					_sync()  # Nobody else sees it ready again without that.
			Phase.PERIMETER:
				_watch_pack(i)
			Phase.HOLD:
				_tick_hold(i, delta, bodies)
			Phase.VAULT:
				if float(row["hold"]) > 0.0:
					row["hold"] = maxf(0.0, float(row["hold"]) - delta)
					if float(row["hold"]) <= 0.0:
						row["phase"] = Phase.COOL
						row["cool"] = cooldown
						_sync()
	_trim_dead()


func present(delta: float) -> void:
	if not _shown or zone == null:
		_refresh_hud()
		return
	if not _owns_sim():
		# Until the next word from whoever runs it.
		for row in rows:
			if row["phase"] == Phase.HOLD:
				row["hold"] = maxf(0.0, float(row["hold"]) - delta)
			elif row["phase"] == Phase.COOL:
				row["cool"] = maxf(0.0, float(row["cool"]) - delta)
	for i in rows.size():
		if not rows[i]["pack"].is_empty():
			rows[i]["ways"].lead(delta, _up(i), _bodies(), zone)
	_look_at = (_look_at + 1) % maxi(rows.size(), 1)
	for i in rows.size():
		if i >= views.size():
			break
		var view := views[i]
		if delta > 0.0 and player and i != _look_at and phase_of(i) != Phase.HOLD and view.global_position.distance_squared_to(player.global_position) > FAR * FAR:
			continue
		var stands: Vector3 = zone.to_global(rows[i]["at"])
		# Setting it again would move everything that hangs from it.
		if view.global_position.distance_squared_to(stands) > 0.0001:
			view.global_position = stands
		var look := "idle"
		match phase_of(i):
			Phase.PERIMETER, Phase.LOCK:
				look = "live"
			Phase.HOLD:
				look = "alert"
			Phase.COOL:
				look = "cool"
		# Only an alarm flashes. The rest stays as it was set, until the raid moves on.
		var stage := Vector2i(phase_of(i), int(claimed.get(i, false)))
		if delta > 0.0 and stage.x != Phase.HOLD and view.get_meta(&"stage", Vector2i(-1, -1)) == stage:
			continue
		view.set_meta(&"stage", stage)
		MeshKit.set_breach(view.get_node(^"Breach") as Node3D, look)
		MeshKit.strobe(view.get_node(^"Lock") as Node3D, phase_of(i) == Phase.HOLD, _clock)
		MeshKit.open_vault(view.get_node(^"Vault") as Node3D, phase_of(i) == Phase.VAULT or phase_of(i) == Phase.COOL and claimed.get(i, false))
		var cache := view.get_node(^"Cache") as Node3D
		cache.visible = phase_of(i) == Phase.VAULT  # Open and empty once it is claimed.
		MeshKit.open_cache(cache, claimed.get(i, false))
		if phase_of(i) == Phase.HOLD:
			_pulse(i)
	_refresh_hud()


func claim(i: int, spot: Vector3) -> bool:
	if phase_of(i) != Phase.VAULT:
		return false
	if claimed.get(i, false):
		return false
	if not _near(spot, rows[i]["vault"], REACH + 0.8):
		return false
	claimed[i] = true
	_pay(i)
	completed += 1
	if float(rows[i]["hold"]) <= 0.0:
		rows[i]["hold"] = linger_seconds
	WorldStimuli.silence(self)
	_announce(i, "RAID CACHE OPEN", "%s %s, goods and supplies" % [Rarity.tier_name(last_reward["tier"]).capitalize(), String(Weapons.spec(last_reward["weapon"])["label"])], "ok")
	_sync()
	return true


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for row in rows:
		var at: Vector3 = row["at"]
		spots.append(Vector2(at.x, at.z))
	return spots


func live_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for i in rows.size():
		if live(i):
			var at: Vector3 = rows[i]["at"]
			spots.append(Vector2(at.x, at.z))
	return spots


func pack() -> Array:
	var packed: Array = []
	for row in rows:
		packed.append([int(row["phase"]), int(row["left"]), snappedf(float(row["hold"]), 0.1), snappedf(float(row["cool"]), 0.1), ids_of(row)])
	return packed


# Which of the world's zombies they are, for whoever has to carry on.
func ids_of(row: Dictionary) -> Array:
	if _host() == null:
		return []
	return row["pack"].filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and zombie.get("dead") != true).map(func(zombie: Node3D) -> int: return zombie.arena_id)


static func unpack(payload: Variant) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if typeof(payload) != TYPE_ARRAY:
		return found
	for i in mini(payload.size(), SITES.size()):
		var row: Variant = payload[i]
		if typeof(row) != TYPE_ARRAY or row.size() < 3:
			continue
		found.append({
			"phase": clampi(int(row[0]), 0, Phase.COOL),
			"left": maxi(0, int(row[1])),
			"hold": maxf(0.0, float(row[2])),
			"cool": maxf(0.0, float(row[3]) if row.size() > 3 else 0.0),
			"ids": (row[4] as Array).slice(0, PACK * 2).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id)) if row.size() > 4 and row[4] is Array else [],
		})
	return found


func follow(payload: Variant) -> void:
	var next := unpack(payload)
	for i in mini(rows.size(), next.size()):
		var was := int(rows[i]["phase"])
		rows[i]["phase"] = next[i]["phase"]
		rows[i]["left"] = next[i]["left"]
		rows[i]["hold"] = next[i]["hold"]
		rows[i]["cool"] = next[i]["cool"]
		rows[i]["ids"] = next[i]["ids"]
		if was == phase_of(i):
			continue
		match phase_of(i):
			Phase.IDLE:
				_clear_pack(i)
				claimed.erase(i)
			Phase.PERIMETER:
				_announce(i, "RAID STARTED", "Clear the perimeter", "gold")
			Phase.LOCK:
				_announce(i, "PERIMETER CLEAR", "Power the lock terminal", "ok")
			Phase.HOLD:
				_announce(i, "LOCK POWERED", "Hold the vault until it opens", "gold")
			Phase.VAULT:
				_announce(i, "VAULT OPEN", "Claim the raid cache", "ok")


func stimuli_live() -> bool:
	return last_stimuli > 0 and WorldStimuli.count() > 0


func _fill_sites() -> void:
	if not rows.is_empty():
		return
	for site: Array in SITES:
		var at := Places.stand([site[2], site[3], site[4]])
		var yaw := deg_to_rad(float(site[5]))
		var lock := Places.stand([site[2], float(site[3]) + cos(yaw) * 4.4, float(site[4]) + sin(yaw) * 4.4])
		var vault := Places.stand([site[2], float(site[3]) + cos(yaw) * 7.2, float(site[4]) + sin(yaw) * 7.2])
		rows.append({
			"id": site[0],
			"name": site[1],
			"pad": site[2],
			"at": at,
			"lock": lock,
			"vault": vault,
			"yaw": float(site[5]),
			"phase": Phase.IDLE,
			"left": 0,
			"hold": 0.0,
			"cool": 0.0,
			"pack": [],
			"ways": Ways.new(),  # Its own, since one looks after a single pack at a time.
		})


func _raise(i: int) -> Node3D:
	var root := Node3D.new()
	root.name = "RaidSite%d" % i
	add_child(root)
	root.global_position = zone.to_global(rows[i]["at"])
	var yaw := deg_to_rad(float(rows[i]["yaw"]))
	var breach := MeshKit.breach()
	breach.rotation.y = yaw
	root.add_child(breach)
	var lock := MeshKit.lock()
	lock.position = Vector3(cos(yaw) * 4.4, 0.0, sin(yaw) * 4.4)
	lock.rotation.y = yaw
	root.add_child(lock)
	var vault := MeshKit.vault()
	vault.position = Vector3(cos(yaw) * 7.2, 0.0, sin(yaw) * 7.2)
	vault.rotation.y = yaw
	root.add_child(vault)
	var cache := MeshKit.cache()
	cache.position = Vector3(cos(yaw) * 7.2, 0.0, sin(yaw) * 8.6)
	root.add_child(cache)
	return root


func _tick_hold(i: int, delta: float, bodies: Array) -> void:
	if not _anyone_in(i, bodies):
		return
	rows[i]["hold"] = maxf(0.0, hold_left(i) - delta)
	_pulse(i)
	_wave_wait -= delta
	if _wave_wait <= 0.0:
		_wave_wait = WAVE_GAP
		_spawn_pack(i, 2)
	if hold_left(i) <= 0.0:
		rows[i]["phase"] = Phase.VAULT  # Whoever is still up fights on.
		rows[i]["due"] = []
		_announce(i, "VAULT OPEN", "Claim the raid cache", "ok")
		_sync()


func _anyone_in(i: int, bodies: Array) -> bool:
	if bodies.is_empty():
		return player == null
	for body: Variant in bodies:
		if body is Vector3 and in_zone(i, body):
			return true
	return false


func _watch_pack(i: int) -> void:
	var pack_nodes: Array = rows[i]["pack"]
	var due: Array = rows[i].get("due", [])
	if pack_nodes.is_empty() and (_host() == null or not due.is_empty()):
		return
	var alive := due.size()
	for zombie: Variant in pack_nodes:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			alive += 1
			if player and zombie.get("player") == null:
				zombie.player = player
	if _host() == null and zone and player and in_zone(i, zone.to_local(player.global_position)):
		for zombie: Node3D in _up(i):
			# The ground goes when everybody leaves, and it fell through.
			if zone.to_local(zombie.global_position).distance_to(rows[i]["at"]) > LOST:
				pack_nodes.erase(zombie)
				zombie.queue_free()
				_spawn_pack(i, 1)
	if alive < remaining_of(i):
		note_kill(i, remaining_of(i) - alive)


func _spawn_pack(i: int, count: int) -> void:
	if _host() == null and not _shown or zone == null or count <= 0:
		return
	if _host():
		# One at a time, so that nobody sees a slow frame.
		for n in count:
			var kind: int = Zombie.Kind.RUNNER if n % 3 == 0 else Zombie.Kind.WALKER
			rows[i].get_or_add("due", []).append([kind, TAU * n / count + _dice.randf()])
		return
	var pack_nodes: Array = rows[i]["pack"]
	var stand: Vector3 = rows[i]["at"]
	var routes := Ways.lay_routes(stand, zone, AFAR)
	var people := _bodies().filter(func(body: Variant) -> bool: return body is Vector3)
	var from := _dice.randf() * TAU
	for n in count:
		var taken := _up(i).map(func(other: Node3D) -> Vector3: return zone.to_local(other.global_position))
		var way := Ways.pick(routes, stand, from + n * TAU / count, zone, taken, people)
		if way.is_empty():
			var out := Vector2.from_angle(_dice.randf() * TAU) * (4.0 + _dice.randf() * 7.0)
			way = [stand + Vector3(out.x, 0.05, out.y), Vector3.INF]
		var local: Vector3 = way[0]
		var zombie := CharacterBody3D.new()
		zombie.name = "RaidZombie%d" % _next_zombie
		zombie.set_script(Zombie)
		zombie.arena_id = _next_zombie
		_next_zombie += 1
		zombie.kind = Zombie.Kind.RUNNER if n % 3 == 0 else Zombie.Kind.WALKER
		zombie.health = 3.0 if zombie.kind == Zombie.Kind.WALKER else 2.4
		zombie.full_health = zombie.health
		zombie.home = zone.to_global(local)
		zombie.home_range = ZONE
		zombie.notice_range = NOTICE
		zombie.lose_range = LOSE
		if zone.get("nav_map") != null:
			zombie.nav_map = zone.nav_map
		if player:
			zombie.player = player
		add_child(zombie)
		# The world is moved to wherever the player is, and this with it.
		zombie.global_position = zone.to_global(local)
		Ways.set_out(zombie, way[1], zone)
		pack_nodes.append(zombie)
	rows[i]["pack"] = pack_nodes


func _raise_due(delta: float, bodies: Array) -> void:
	_raise_in -= delta
	var runs := _host()
	if runs == null or zone == null or _raise_in > 0.0:
		return
	_raise_in = 0.2
	for i in rows.size():
		var pack: Array = rows[i]["pack"]
		if not pack.is_empty():
			rows[i]["ways"].lead(0.2, _up(i), bodies, zone)
		var due: Array = rows[i].get("due", [])
		var stand: Vector3 = rows[i]["at"]
		if due.is_empty() or not Held.has_room(runs, stand):
			continue
		if not rows[i].has("routes"):
			rows[i]["routes"] = Ways.lay_routes(stand, zone, AFAR)
		var taken := _up(i).map(func(other: Node3D) -> Vector3: return zone.to_local(other.global_position))
		var next: Array = due.pop_front()
		var way := Ways.pick(rows[i]["routes"], stand, next[1], zone, taken, bodies)
		if way.is_empty() or not runs.hold_ready(way[0]):
			way = [stand + Vector3(cos(next[1]), 0.0, sin(next[1])) * 9.0 + Vector3.UP * 0.05, Vector3.INF]
		var zombie: CharacterBody3D = Held.raise(runs, way[0], next[0], stand)
		_brief(zombie, i)
		Ways.set_out(zombie, way[1], zone)
		pack.append(zombie)
		_sync()
		return


# It comes for whoever is at the raid, seen or not.
func _brief(zombie: Node3D, i: int) -> void:
	zombie.wits = null
	zombie.home = zone.to_global(rows[i]["at"])
	zombie.home_range = LOSE
	zombie.notice_range = NOTICE
	zombie.lose_range = LOSE


# Everybody has left. Whoever comes back may start it again.
func _call_off(i: int) -> void:
	_clear_pack(i)
	rows[i]["phase"] = Phase.IDLE
	rows[i]["left"] = 0
	rows[i]["hold"] = 0.0
	rows[i]["quiet"] = 0.0
	claimed.erase(i)
	_sync()


## Whoever runs the zombies that this has to share, or null for a game that plays by itself.
func _host() -> Node:
	if host:
		return host
	return world if world and Net.is_online() and _owns_sim() else null


func _up(i: int) -> Array:
	return rows[i]["pack"].filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and zombie.get("dead") != true)


func _clear_pack(i: int) -> void:
	if _host():
		Held.put_away(_host(), _up(i).map(func(zombie: Node3D) -> int: return zombie.arena_id))
	else:
		for zombie: Node3D in _up(i):
			zombie.queue_free()
	rows[i]["pack"] = []
	rows[i]["due"] = []


func _trim_dead() -> void:
	for i in rows.size():
		var kept: Array = []
		for zombie: Variant in rows[i]["pack"]:
			if is_instance_valid(zombie) and zombie.get("dead") != true:
				kept.append(zombie)
			elif is_instance_valid(zombie) and zombie.get("dead") == true:
				pass
		rows[i]["pack"] = kept


func _pulse(i: int) -> void:
	var at := _scene_at(rows[i]["lock"] if phase_of(i) == Phase.HOLD else rows[i]["at"])
	WorldStimuli.sound(WorldStimuli.Kind.HUM, at, HUM_RADIUS, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, GLOW_RADIUS, self)
	last_stimuli = WorldStimuli.count()


func _pay(i: int) -> void:
	var gun := GUNS[_dice.randi_range(0, GUNS.size() - 1)]
	var tier := Rarity.roll("hotspot", _dice, false)
	tier = maxi(tier, Rarity.Tier.RARE)
	var worth := Weekly.scaled_int(WORTH_PAY, Weekly.goods_scale("raid"))
	last_reward = {
		"swap": worth,
		"scrap": SCRAP_PAY,
		"ammo": AMMO_PAY,
		"medkit": MEDKIT_PAY,
		"weapon": gun,
		"tier": tier,
		"site": rows[i]["name"],
	}
	if zone == null:
		return
	var cache: Vector3 = (views[i].get_node(^"Cache") as Node3D).global_position if i < views.size() else zone.to_global(rows[i]["vault"])
	Spill.burst(world, cache + Vector3.UP * 0.6,
		[["swap", worth, "army"], ["scrap", SCRAP_PAY], ["ammo", 1 + AMMO_PAY], ["medkit", MEDKIT_PAY], ["gun", 1, gun, tier]], "Raid")


func _refresh_hud() -> void:
	if hud == null:
		return
	var shown := -1
	var here := Vector3.ZERO
	if player and zone:
		here = zone.to_local(player.global_position)
	for i in rows.size():
		if live(i) and (player == null or in_zone(i, here) or _flat(here, rows[i]["at"]) < 42.0):
			shown = i
			break
	if shown < 0:
		hud.hide_run()
		return
	var stage := "Clear the perimeter"
	var note := "%d left" % remaining_of(shown)
	var alert := false
	match phase_of(shown):
		Phase.LOCK:
			stage = "Power the lock"
			note = "stage 2 of 3"
		Phase.HOLD:
			stage = "Hold the lock"
			note = "vault opens in %d" % ceili(hold_left(shown))
			alert = true
		Phase.VAULT:
			var done: bool = claimed.get(shown, false)
			stage = "Cache claimed" if done else "Claim the cache"
			note = "vault closing" if done else "vault open"
	hud.show_run("Raid  ·  %s" % rows[shown]["name"], stage, note, alert)


func _announce(i: int, big: String, small: String, kind: String) -> void:
	if hud and (player == null or zone == null or _flat(zone.to_local(player.global_position), rows[i]["at"]) < HEARD):
		hud.announce(big, "%s  ·  %s" % [rows[i]["name"], small], kind)


## What the site is waiting for is said to whoever is near. Its terminals and its vault are for whoever
## aims at them.
func _tick_key(free: bool, key: String, pressed: bool) -> void:
	var here: Vector3 = zone.to_local(player.global_position)
	var i := near_site(here) if free else -1
	if i < 0:
		prompt.offer("", "")
		return
	var look := Aim.new(player)
	if i < views.size():
		var view := views[i]
		look.area("at", (view.get_node(^"Breach") as Node3D).global_transform, AABB(Vector3(-0.45, 0.0, -0.25), Vector3(0.9, 1.4, 0.65)), Aim.REACH, view)
		look.area("lock", (view.get_node(^"Lock") as Node3D).global_transform, AABB(Vector3(-0.5, 0.0, -0.3), Vector3(1.0, 1.6, 0.6)), Aim.REACH, view)
		look.area("vault", (view.get_node(^"Vault") as Node3D).global_transform, AABB(Vector3(-1.2, 0.0, -0.8), Vector3(2.4, 2.3, 1.8)), Aim.REACH, view)
		var cache: Node3D = view.get_node(^"Cache")
		if cache.visible and not claimed.get(i, false):
			look.area("vault", cache.global_transform, AABB(Vector3(-0.6, 0.0, -0.42), Vector3(1.2, 0.65, 0.86)), Aim.REACH, view)
	var row := offer(rows[i][look.best] if look.best else rows[i]["at"], key)
	var act := String(row.get("act", ""))
	if act != "" and look.best == null:
		# Nothing is aimed at, so this is no more than the name of the place.
		row = {"text": String(rows[i]["name"]).to_upper()}
		act = ""
	if act != "":
		look.take()
	var words := String(row.get("text", ""))
	if act != "":
		prompt.offer(key, words.trim_prefix(key).strip_edges())
	else:
		prompt.say(words)
	if pressed and act != "":
		_act(act, i, here)


func _act(act: String, i: int, spot: Vector3) -> void:
	if not _owns_sim() and Net.is_online():
		if act == "claim" and not claim(i, spot):
			return
		Net.send({"t": "coop_raid", "act": act, "i": i})
		return
	match act:
		"breach":
			start(i, spot, REACH + 1.6)
		"lock":
			power_lock(i, spot, REACH + 1.6)
		"claim":
			claim(i, spot)


func _maps() -> void:
	if world == null:
		return
	var field = world.get("field_hud")
	if field:
		var spots := live_spots()
		if field.get("raids") == spots:
			return
		field.set("raids", spots)
		if field.get("_strip"):
			field._strip.queue_redraw()


func _bodies() -> Array:
	if spots_of.is_valid():
		return spots_of.call()
	var spots: Array = []
	if player and zone:
		spots.append(zone.to_local(player.global_position))
	if world:
		var remotes: Variant = world.get("remotes")
		if typeof(remotes) == TYPE_DICTIONARY:
			for id: Variant in remotes:
				var body: Node3D = remotes[id]
				if is_instance_valid(body) and zone:
					spots.append(zone.to_local(body.global_position))
	return spots


func _owns_sim() -> bool:
	if world == null:
		return true
	if world.get("is_keeper") == true:
		return true
	if not Net.is_online():
		return true
	return false


func _bind_net() -> void:
	if _bound:
		return
	if not Net.message.is_connected(_hear):
		Net.message.connect(_hear)
		_bound = true


func _hear(from: int, data: Dictionary) -> void:
	var t := String(data.get("t", ""))
	if t == "coop_raid_state" and not _owns_sim():
		follow(data.get("raid"))
	elif t == "coop_raid" and _owns_sim():
		var i := int(data.get("i", -1))
		var spot := site_at(i)
		if world and world.get("remotes") is Dictionary and world.remotes.has(from) and zone:
			spot = zone.to_local(world.remotes[from].global_position)
		_act_remote(String(data.get("act", "")), i, spot)


## Somebody at `spot` wants something of a raid.
func handle(data: Dictionary, spot: Vector3) -> void:
	var i := int(data["i"]) if data.get("i") is float or data.get("i") is int else -1
	if i >= 0 and i < rows.size():
		_act_remote(str(data.get("act", "")), i, spot)


func _act_remote(act: String, i: int, spot: Vector3) -> void:
	match act:
		"breach":
			start(i, spot, REACH + 1.6)
		"lock":
			power_lock(i, spot, REACH + 1.6)
		"claim":
			# Each game pays its own player. The vault stays open for the linger.
			if phase_of(i) == Phase.VAULT and float(rows[i]["hold"]) <= 0.0:
				rows[i]["hold"] = linger_seconds
				_sync()


func _sync() -> void:
	if tell.is_valid():
		tell.call(pack())
	elif Net.is_online() and _owns_sim():
		Net.send({"t": "coop_raid_state", "raid": pack()})


func _scene_at(at: Vector3) -> Vector3:
	return zone.to_global(at) if zone else at


func _near(spot: Vector3, at: Vector3, reach: float) -> bool:
	return _flat(spot, at) <= reach and absf(spot.y - at.y) < 3.4


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
