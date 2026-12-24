extends Node3D

# Headless 60 Hz dedicated server for the shared open world.
# Start with:
#   godot --headless --path godot -- --dedicated

const Zone := preload("res://scripts/zone_map.gd")
const Zombie := preload("res://scripts/zombie.gd")
const SupplyRun := preload("res://scripts/supply_run.gd")

const PROTOCOL := 1
const MAX_ACTIVE := 34
const ACTIVE_ALONE := 20
const ACTIVE_EACH := 5
const WAKE_RANGE := 125.0
const SLEEP_RANGE := 175.0
const CLEAR_TIME := 60.0
const CLEAR_RANGE := 55.0
const MAX_HIT := 40.0
const REVIVE_HEALTH := 50.0
const DEATH_SENDS := 6  # Snapshots can get lost, so each death goes out this many times.
const TOUGHNESS := {Zombie.Kind.WALKER: 3.0, Zombie.Kind.RUNNER: 2.4, Zombie.Kind.BRUTE: 13.0}
const PACE := {Zombie.Kind.WALKER: 2.3, Zombie.Kind.RUNNER: 4.9, Zombie.Kind.BRUTE: 2.0}
const COLLISION_MARGIN := 0.006

var bind_ip := "*"
var port := WorldNet.DEFAULT_PORT
var cert_path := ""
var key_path := ""
var auth_mode := "ticket"
var auth_url := WorldNet.AUTH_API
var insecure := false

var zone: Node3D
var _link := EnetLink.new()
var _tick := 0
var _next_id := 1
var _next_zombie := 1
var _players: Dictionary = {}
var _by_id: Dictionary = {}
var _zombies: Dictionary = {}
var _packs: Array[Dictionary] = []
var _pack_clock := 0.0
var _deaths: Array = []  # [what to send, how often still]
var _swings: Dictionary = {}
var _run := SupplyRun.new()
var _http := HTTPRequest.new()
var _auth_queue: Array = []
var _auth_busy := false
var _pending_auth: Dictionary = {}
var _restart_in := -1  # Seconds left in a restart countdown, or -1.


func _ready() -> void:
	_read_config()
	Engine.physics_ticks_per_second = WorldNet.TICK_HZ
	Engine.max_fps = WorldNet.TICK_HZ
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_auth_http)
	for spot in Zone.PACKS:
		_packs.append({"at": Vector3(spot[0], 0, spot[1]), "spread": spot[2], "count": spot[3], "left": 0, "rest": 0.0, "awake": false})
	_build_world()
	var tls := _server_tls()
	if tls == null and not insecure:
		push_error("Dedicated server needs --tls-cert/--tls-key, or --insecure for local tests.")
		get_tree().quit(1)
		return
	var err := _link.listen(bind_ip, port, WorldNet.MAX_PLAYERS, tls)
	if err != OK:
		push_error(_link.last_error)
		get_tree().quit(1)
		return
	_link.received.connect(_on_packet)
	_link.disconnected.connect(_on_peer_gone)
	print("Xenia world server listening on UDP %d (%s, auth %s)" % [port, "DTLS" if tls != null else "plain local", auth_mode])


func _exit_tree() -> void:
	_link.close()


func _read_config() -> void:
	_from_env()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--bind="):
			bind_ip = arg.trim_prefix("--bind=")
		elif arg.begins_with("--tls-cert="):
			cert_path = arg.trim_prefix("--tls-cert=")
		elif arg.begins_with("--tls-key="):
			key_path = arg.trim_prefix("--tls-key=")
		elif arg.begins_with("--auth="):
			auth_mode = arg.trim_prefix("--auth=")
		elif arg.begins_with("--auth-url="):
			auth_url = arg.trim_prefix("--auth-url=")
		elif arg == "--insecure":
			insecure = true
			if auth_mode == "ticket":
				auth_mode = "local"


func _from_env() -> void:
	if OS.has_environment("XENIA_PLAY_PORT"):
		port = int(OS.get_environment("XENIA_PLAY_PORT"))
	if OS.has_environment("XENIA_PLAY_BIND"):
		bind_ip = OS.get_environment("XENIA_PLAY_BIND")
	if OS.has_environment("XENIA_TLS_CERT"):
		cert_path = OS.get_environment("XENIA_TLS_CERT")
	if OS.has_environment("XENIA_TLS_KEY"):
		key_path = OS.get_environment("XENIA_TLS_KEY")
	if OS.has_environment("XENIA_AUTH_MODE"):
		auth_mode = OS.get_environment("XENIA_AUTH_MODE")
	if OS.has_environment("XENIA_AUTH_URL"):
		auth_url = OS.get_environment("XENIA_AUTH_URL")
	if OS.get_environment("XENIA_PLAY_INSECURE") == "1":
		insecure = true


func _server_tls() -> TLSOptions:
	if cert_path != "" and key_path != "":
		var cert := X509Certificate.new()
		var key := CryptoKey.new()
		if cert.load(cert_path) != OK or key.load(key_path) != OK:
			push_error("Could not load DTLS certificate or key.")
			return null
		return TLSOptions.server(key, cert)
	if not insecure:
		return null
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var cert := crypto.generate_self_signed_certificate(key, "CN=localhost,O=Xenia,C=US")
	return TLSOptions.server(key, cert)


func _build_world() -> void:
	var world := Node3D.new()
	world.set_script(load("res://scripts/globe.gd"))
	world.dedicated = true
	add_child(world)
	zone = Node3D.new()
	zone.set_script(Zone)
	zone.name = "Zone"
	zone.position.y = Boot.PLANET_RADIUS + Zone.LIFT
	add_child(zone)
	zone.build()


func _spawn_point(slot: int) -> Vector3:
	var step: Vector2 = Zone.ARRIVALS[posmod(slot, Zone.ARRIVALS.size())]
	return zone.to_global(Zone.CAMP + Vector3(step.x, 0.12, step.y))


func _physics_process(delta: float) -> void:
	_link.poll()
	_tick_auth_timeouts(delta)
	_simulate(delta)
	_tick += 1
	if _tick % WorldNet.SNAPSHOT_EVERY == 0:
		_broadcast_snapshots()
	if _tick % WorldNet.TICK_HZ == 0:
		_tick_restart()
	_flush_auth_queue()


## The update script leaves a file to ask for a restart, and stops the server once the file is gone.
## Sent every second, so somebody who joins during the countdown sees it too.
func _tick_restart() -> void:
	if _restart_in < 0:
		if not FileAccess.file_exists(ProjectSettings.globalize_path(WorldNet.RESTART_FILE)):
			return
		_restart_in = WorldNet.RESTART_NOTICE
		print("Restart requested with %d playing" % _by_id.size())
	else:
		_restart_in -= 1
	if _by_id.is_empty():
		_restart_in = 0
	else:
		_link.broadcast({"op": "restart", "in": _restart_in}, true)
	if _restart_in <= 0:
		_restart_in = -1
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldNet.RESTART_FILE))


func _simulate(delta: float) -> void:
	_tick_revives(delta)
	for rec in _players.values():
		if rec.get("authed", false):
			_tick_player(rec, delta)
	_tick_run(delta)
	_pack_clock -= delta
	if _pack_clock <= 0.0:
		_pack_clock = 0.2
		_tick_packs(0.2)
		_pick_targets()


func _tick_player(rec: Dictionary, delta: float) -> void:
	if rec.get("downed", false):
		if not _help_near(rec):
			rec["down_left"] = minf(float(rec["down_left"]), 2.0)
		if not rec.get("helped", false):
			rec["down_left"] = float(rec["down_left"]) - delta
		if float(rec["down_left"]) <= 0.0:
			_respawn_player(rec)
	rec["fire_cd"] = maxf(float(rec.get("fire_cd", 0.0)) - delta, 0.0)
	rec["packets_window"] = float(rec.get("packets_window", 0.0)) + delta
	if float(rec["packets_window"]) >= 1.0:
		if int(rec.get("packets", 0)) > WorldNet.MAX_PACKETS_PER_SEC:
			_drop_player(rec, "Too many packets.")
			return
		rec["packets"] = 0
		rec["packets_window"] = 0.0


## A revive takes time here too, with both players staying close throughout.
func _tick_revives(delta: float) -> void:
	for rec in _by_id.values():
		rec["helped"] = false
	for rec in _by_id.values():
		var target := int(rec.get("reviving", 0))
		if target == 0:
			continue
		var other: Dictionary = _by_id.get(target, {})
		if rec["downed"] or other.is_empty() or not other["downed"] or rec["body"].global_position.distance_to(other["body"].global_position) > WorldNet.REVIVE_RANGE:
			rec["reviving"] = 0
			continue
		other["helped"] = true
		rec["revive_time"] += delta
		if rec["revive_time"] < WorldNet.REVIVE_TIME:
			continue
		rec["reviving"] = 0
		other["downed"] = false
		other["health"] = REVIVE_HEALTH
		other["body"].set_meta("downed", false)
		_link.broadcast({"op": "revived", "id": target, "health": REVIVE_HEALTH, "by": rec["id"], "tick": _tick}, true)


func _help_near(rec: Dictionary) -> bool:
	for other in _by_id.values():
		if not other["downed"] and other["body"].global_position.distance_to(rec["body"].global_position) < WorldNet.HELP_RANGE:
			return true
	return false


func _tick_run(delta: float) -> void:
	var people := {}
	for id: int in _by_id:
		people[id] = [zone.to_local(_by_id[id]["body"].global_position), not _by_id[id]["downed"]]
	if not _run.tick(delta, people):
		return
	for id: int in _run.crew:
		if not _by_id[id]["downed"]:
			_by_id[id]["health"] = 100.0


func _handle_run(rec: Dictionary, data: Dictionary) -> void:
	if rec["downed"]:
		return
	match String(data.get("do", "")):
		"take":
			# Poses arrive a moment late, so allow a step more than the game itself does.
			_run.take(rec["id"], zone.to_local(rec["body"].global_position), SupplyRun.TAKE_RANGE + 1.5)
		"drop":
			_run.drop(rec["id"])


func _bodies() -> Array[Node3D]:
	var all: Array[Node3D] = []
	for rec in _by_id.values():
		if is_instance_valid(rec.get("body")):
			all.append(rec["body"])
	return all


func _tick_packs(step: float) -> void:
	var bodies := _bodies()
	var born := false
	var room := mini(MAX_ACTIVE, ACTIVE_ALONE + ACTIVE_EACH * maxi(bodies.size() - 1, 0))
	for index in _packs.size():
		var pack := _packs[index]
		var gap := INF
		for body in bodies:
			gap = minf(gap, body.global_position.distance_to(zone.to_global(pack["at"])))
		if pack["awake"]:
			if gap > SLEEP_RANGE:
				_send_to_sleep(index)
			elif pack["left"] <= 0 and pack.get("due", 0) <= 0:
				pack["awake"] = false
				pack["rest"] = CLEAR_TIME
			elif pack.get("due", 0) > 0 and not born and _zombies.size() < room:
				born = true
				pack["due"] -= 1
				_spawn_from(index)
			continue
		pack["rest"] = maxf(0.0, pack["rest"] - step)
		if gap < WAKE_RANGE and pack["rest"] <= 0.0 and (not pack.get("met", false) or gap > CLEAR_RANGE):
			pack["awake"] = true
			pack["met"] = true
			pack["due"] = roundi(pack["count"] * (1.0 + 0.25 * maxi(bodies.size() - 1, 0)))


func _send_to_sleep(index: int) -> void:
	for id: int in _zombies.keys():
		if int(_zombies[id].get_meta("pack")) == index:
			_zombies[id].queue_free()
			_zombies.erase(id)
	_packs[index]["left"] = 0
	_packs[index]["due"] = 0
	_packs[index]["awake"] = false
	_packs[index]["met"] = false


func _spawn_from(index: int) -> void:
	var pack := _packs[index]
	var space := get_world_3d().direct_space_state
	for _attempt in 12:
		var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(pack["spread"])
		var spot: Vector3 = zone.to_global(pack["at"] + Vector3(out.x, 0, out.y))
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 30.0, spot - Vector3.UP * 20.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty() or hit["position"].y - zone.global_position.y > zone.height_at(pack["at"].x + out.x, pack["at"].z + out.y) + 0.3:
			continue
		var roll := randf()
		var kind := Zombie.Kind.WALKER
		if roll < 0.12:
			kind = Zombie.Kind.RUNNER
		elif roll > 0.95:
			kind = Zombie.Kind.BRUTE
		var id := _next_zombie
		_next_zombie += 1
		_make_zombie(id, hit["position"] + Vector3.UP * 0.05, kind, kind == Zombie.Kind.WALKER and randf() < 0.08, index)
		pack["left"] += 1
		return


func _make_zombie(id: int, spot: Vector3, kind: int, crawls: bool, pack: int) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.name = "Zombie%d" % id
	zombie.set_script(Zombie)
	zombie.arena_id = id
	zombie.kind = kind
	zombie.crawling = crawls
	zombie.position = spot
	zombie.health = TOUGHNESS[kind]
	zombie.full_health = TOUGHNESS[kind]
	zombie.set_meta("pack", pack)
	zombie.safe_margin = COLLISION_MARGIN
	zombie.chase_speed = PACE[kind] * randf_range(0.88, 1.1)
	zombie.notice_range = 26.0
	zombie.lose_range = 48.0
	zombie.home = zone.to_global(_packs[pack]["at"])
	zombie.home_range = float(_packs[pack]["spread"]) + 5.0
	zombie.nav_map = zone.nav_map
	zombie.nav_area = Rect2(Zone.NAV_AREA)
	zombie.arena_attack = _on_zombie_attack
	zombie.swung.connect(func() -> void: _swings[id] = true)
	add_child(zombie)
	_zombies[id] = zombie
	return zombie


func _pick_targets() -> void:
	var open: Array[Node3D] = []
	for rec in _by_id.values():
		if rec.get("downed", false):
			continue
		var body: Node3D = rec["body"]
		if zone.in_camp(body.global_position):
			continue
		open.append(body)
	for zombie: CharacterBody3D in _zombies.values():
		var best: Node3D = null
		var best_gap := INF
		for body in open:
			var gap := body.global_position.distance_squared_to(zombie.global_position)
			if body == zombie.player:
				gap *= 0.7
			if gap < best_gap:
				best_gap = gap
				best = body
		zombie.player = best


func _on_zombie_attack(target: Node3D, damage: float) -> void:
	var rec := _record_for_body(target)
	if rec.is_empty() or rec.get("downed", false):
		return
	if zone.in_camp(target.global_position):
		return
	rec["health"] = maxf(float(rec["health"]) - damage, 0.0)
	_link.send_to(rec["peer"], {"op": "hurt", "health": rec["health"], "tick": _tick}, true)
	if float(rec["health"]) <= 0.0:
		rec["downed"] = true
		rec["down_left"] = WorldNet.DOWNED_RESPAWN
		target.set_meta("downed", true)
		_link.broadcast({"op": "downed", "id": rec["id"], "tick": _tick}, true)


func _on_packet(from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	if from == null:
		return
	if not _players.has(from):
		_accept_peer(from)
	var rec: Dictionary = _players[from]
	rec["packets"] = int(rec.get("packets", 0)) + 1
	var op := String(data.get("op", data.get("t", "")))
	if not rec.get("authed", false):
		if op == "auth":
			_begin_auth(from, data)
		return
	match op:
		"pose", "state":
			_apply_pose(rec, data)
		"shot":
			_link.broadcast({"op": "shot", "id": rec["id"], "from": data.get("from", []), "ends": data.get("ends", []), "w": data.get("w", ""), "swing": data.get("swing", false)}, true, from)
		"swing":
			_link.broadcast({"op": "shot", "id": rec["id"], "swing": true}, true, from)
		"ow_hits", "hits":
			_accept_hits(rec, data)
		"reviving", "revive", "ow_revive":
			_handle_revive(rec, data)
		"giveup":
			if rec["downed"] and float(rec["down_left"]) < WorldNet.DOWNED_RESPAWN - 1.0:
				_respawn_player(rec)
		"ow_run":
			_handle_run(rec, data)
		"supply", "refill":
			_handle_supply(rec)
		"look", "hello":
			if op == "hello":
				# A new arrival also needs to know how everyone already here looks.
				for other in _by_id.values():
					if other != rec:
						_link.send_to(from, {"op": "look", "id": other["id"], "look": other.get("look", {}), "name": other["name"]}, true)
			var look = data.get("look", {})
			if typeof(look) == TYPE_DICTIONARY:
				rec["look"] = look
				_link.broadcast({"op": "look", "id": rec["id"], "look": look, "name": rec["name"]}, true, from)
		"ping":
			_link.send_to(from, {"op": "pong", "tick": _tick}, false)


func _accept_peer(from: ENetPacketPeer) -> void:
	if _players.size() >= WorldNet.MAX_PLAYERS:
		_link.send_to(from, {"op": "reject", "msg": "That world is full."}, true)
		_link.drop(from)
		return
	_players[from] = {"peer": from, "authed": false, "auth_wait": 0.0, "packets": 0, "packets_window": 0.0, "id": 0}


func _begin_auth(from: ENetPacketPeer, data: Dictionary) -> void:
	var rec: Dictionary = _players[from]
	if rec.get("authed", false) or rec.get("auth_pending", false):
		return
	rec["auth_pending"] = true
	rec["pending_name"] = String(data.get("name", "")).substr(0, 16)
	rec["look"] = data.get("look", {}) if typeof(data.get("look", {})) == TYPE_DICTIONARY else {}
	rec["ticket"] = String(data.get("ticket", ""))
	if String(data.get("world", "")) != Net.SHARED_WORLD:
		# Its map is not this one. The game tries the relay next, where it finds its own kind.
		_finish_auth(from, false, "", "Update Xenia to join this world.")
		return
	if auth_mode == "local":
		_finish_auth(from, true, rec["pending_name"] if rec["pending_name"] != "" else "Wanderer", "")
		return
	if String(rec["ticket"]) == "":
		_finish_auth(from, false, "", "Please sign in again.")
		return
	_auth_queue.append(from)


func _flush_auth_queue() -> void:
	if _auth_busy or _auth_queue.is_empty():
		return
	var from: ENetPacketPeer = _auth_queue.pop_front()
	if not _players.has(from):
		return
	_auth_busy = true
	_pending_auth = {"peer": from}
	var ticket := String(_players[from].get("ticket", ""))
	var err := _http.request(auth_url.rstrip("/") + "/v1/ticket", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"ticket": ticket}))
	if err != OK:
		_auth_busy = false
		_finish_auth(from, false, "", "Could not reach the sign-in server.")


func _on_auth_http(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_auth_busy = false
	var from: ENetPacketPeer = _pending_auth.get("peer")
	_pending_auth = {}
	if from == null or not _players.has(from):
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	var payload: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if code == 404:
		_finish_auth(from, false, "", "Online world sign-in is not available yet.")
		return
	if code != 200:
		_finish_auth(from, false, "", "Please sign in again.")
		return
	var acct = payload.get("account", payload)
	var player_name := ""
	var account_id := ""
	if typeof(acct) == TYPE_DICTIONARY:
		player_name = String(acct.get("name", payload.get("name", "")))
		account_id = String(acct.get("id", payload.get("id", "")))
	if player_name == "":
		player_name = String(_players[from].get("pending_name", "Wanderer"))
	_finish_auth(from, true, player_name, "", account_id)


func _finish_auth(from: ENetPacketPeer, ok: bool, player_name: String, message: String, account_id: String = "") -> void:
	if not _players.has(from):
		return
	var rec: Dictionary = _players[from]
	rec["auth_pending"] = false
	if not ok:
		_link.send_to(from, {"op": "reject", "msg": message}, true)
		_drop_player(rec, message)
		return
	var id := _next_id
	_next_id += 1
	rec["authed"] = true
	rec["id"] = id
	rec["name"] = player_name
	rec["account_id"] = account_id
	rec["health"] = 100.0
	rec["downed"] = false
	rec["kills"] = 0
	rec["slot"] = _by_id.size()
	var body := Node3D.new()
	body.name = "Player%d" % id
	add_child(body)
	body.global_position = _spawn_point(int(rec["slot"]))
	body.set_meta("downed", false)
	rec["body"] = body
	rec["last_pose"] = body.global_position
	_by_id[id] = rec
	var others: Array = []
	for other in _by_id.values():
		if int(other["id"]) == id:
			continue
		others.append({"id": other["id"], "name": other["name"], "look": other.get("look", {})})
	_link.send_to(from, {
		"op": "welcome",
		"world": Net.SHARED_WORLD,
		"id": id,
		"slot": rec["slot"],
		"tick": _tick,
		"name": player_name,
		"spawn": WorldNet.pack_vec3(body.global_position),
		"peers": others,
	}, true)
	_link.broadcast({"op": "peer", "id": id, "name": player_name, "look": rec.get("look", {})}, true, from)
	print("Player joined: %s (%d)" % [player_name, id])


func _tick_auth_timeouts(delta: float) -> void:
	var stale: Array = []
	for from in _players.keys():
		var rec: Dictionary = _players[from]
		if rec.get("authed", false):
			continue
		rec["auth_wait"] = float(rec.get("auth_wait", 0.0)) + delta
		if float(rec["auth_wait"]) > WorldNet.AUTH_TIMEOUT:
			stale.append(rec)
	for rec in stale:
		_drop_player(rec, "Sign-in timed out.")


func _on_peer_gone(who: ENetPacketPeer) -> void:
	if _players.has(who):
		_forget_player(_players[who])


func _apply_pose(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var body: Node3D = rec.get("body")
	if body == null:
		return
	var pos := WorldNet.vec3(data.get("p"))
	if pos.length() < Boot.PLANET_RADIUS * 0.5:
		return
	var last: Vector3 = rec.get("last_pose", pos)
	if pos.distance_to(last) > WorldNet.MAX_POSE_STEP:
		_link.send_to(rec["peer"], {"op": "correct", "p": WorldNet.pack_vec3(last)}, true)
		return
	body.global_position = pos
	rec["last_pose"] = pos
	rec["pose"] = data
	body.set_meta("downed", rec.get("downed", false))


func _accept_hits(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var rows = data.get("h", [])
	if typeof(rows) != TYPE_ARRAY:
		return
	for row in rows.slice(0, 40):
		if typeof(row) != TYPE_ARRAY or row.size() < 3:
			continue
		_land_hit(rec, int(row[0]), float(row[1]), int(row[2]))


func _land_hit(rec: Dictionary, id: int, amount: float, zone_hit: int) -> void:
	if not _zombies.has(id) or not is_finite(amount) or amount <= 0.0:
		return
	var zombie: CharacterBody3D = _zombies[id]
	zombie.hit_from = rec["body"].global_position
	zombie.hit_by = String(rec.get("pose", {}).get("w", ""))
	if not zone.in_camp(rec["body"].global_position) and zombie.has_method("provoke"):
		zombie.provoke(rec["body"])
	if not zombie.take_hit(minf(amount, MAX_HIT), zone_hit):
		return
	_zombies.erase(id)
	_packs[int(zombie.get_meta("pack"))]["left"] -= 1
	rec["kills"] = int(rec.get("kills", 0)) + 1
	_deaths.append([[id, rec["id"], zone_hit, int(zombie.died_hard)], DEATH_SENDS])
	_link.send_to(rec["peer"], {"op": "kill", "kills": rec["kills"]}, true)


func _handle_revive(rec: Dictionary, data: Dictionary) -> void:
	# A game from before "reviving" only sends this at the end of its own countdown.
	var target := int(data.get("id", 0))
	if rec["downed"] or target == int(rec.get("reviving", 0)):
		return
	rec["reviving"] = target if target != rec["id"] and _by_id.has(target) else 0
	rec["revive_time"] = 0.0


func _handle_supply(rec: Dictionary) -> void:
	if rec.get("downed", false):
		return
	if zone.to_local(rec["body"].global_position).distance_to(Zone.SUPPLIES) > 3.4:
		return
	rec["health"] = 100.0
	_link.send_to(rec["peer"], {"op": "supply", "health": 100.0, "tick": _tick}, true)


func _respawn_player(rec: Dictionary) -> void:
	rec["downed"] = false
	rec["health"] = 100.0
	var body: Node3D = rec["body"]
	body.global_position = _spawn_point(int(rec.get("slot", 0)))
	rec["last_pose"] = body.global_position
	body.set_meta("downed", false)
	_link.send_to(rec["peer"], {"op": "respawn", "p": WorldNet.pack_vec3(body.global_position), "health": 100.0, "tick": _tick}, true)


func _broadcast_snapshots() -> void:
	var rows: Array = []
	for id: int in _zombies:
		var zombie: CharacterBody3D = _zombies[id]
		var spot: Vector3 = zone.to_local(zombie.global_position)
		var pace := zombie.get_real_velocity().slide(Vector3.UP).length()
		var flags := int(zombie.crawling) | int(_swings.has(id)) << 1
		rows.append([id, snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(spot.z, 0.01), snappedf(zombie.rotation.y, 0.01), snappedf(pace, 0.1), snappedf(zombie.health / maxf(zombie.full_health, 0.01), 0.01), zombie.kind, flags, zombie.get_meta("pack")])
	_swings.clear()
	var run := _run.pack()
	var packs: Array = []
	for pack in _packs:
		packs.append([ceili(pack["rest"]), int(pack.get("due", 0)), int(pack["awake"]) | int(pack.get("met", false)) << 1])
	var dead: Array = []
	for row: Array in _deaths.slice(0, 20):
		dead.append(row[0])
		row[1] -= 1
	_deaths = _deaths.filter(func(row: Array) -> bool: return row[1] > 0)
	for rec in _players.values():
		if not rec.get("authed", false):
			continue
		var players: Array = []
		for other in _by_id.values():
			var pose: Dictionary = other.get("pose", {})
			players.append({
				"id": other["id"], "name": other["name"],
				"p": pose.get("p", WorldNet.pack_vec3(other["body"].global_position)),
				"q": pose.get("q", [0, 0, 0, 1]),
				"s": pose.get("s", 0.0), "spr": pose.get("spr", false), "tac": pose.get("tac", false),
				"cr": pose.get("cr", false), "fl": pose.get("fl", true), "raise": pose.get("raise", false),
				"rl": pose.get("rl", -1.0), "pitch": pose.get("pitch", 0.0), "w": pose.get("w", ""),
				"dn": other.get("downed", false), "hp": other.get("health", 100.0), "rv": other.get("reviving", 0),
			})
		_link.send_to(rec["peer"], {
			"op": "snap",
			"tick": _tick,
			"you": {"hp": rec.get("health", 100.0), "dn": rec.get("downed", false), "kills": rec.get("kills", 0), "left": snappedf(rec.get("down_left", 0.0), 0.1)},
			"players": players,
			"ow": {"t": "ow_state", "v": PROTOCOL, "term": 1, "z": rows, "next": _next_zombie, "packs": packs, "dead": dead, "run": run},
		}, false)


func _record_for_body(body: Node3D) -> Dictionary:
	for rec in _players.values():
		if rec.get("body") == body:
			return rec
	return {}


func _drop_player(rec: Dictionary, _reason: String) -> void:
	var peer: ENetPacketPeer = rec.get("peer")
	_forget_player(rec)
	if peer != null:
		_link.drop(peer)


func _forget_player(rec: Dictionary) -> void:
	var peer = rec.get("peer")
	var id := int(rec.get("id", 0))
	if rec.get("body") != null and is_instance_valid(rec["body"]):
		rec["body"].queue_free()
	if peer != null:
		_players.erase(peer)
	if id > 0:
		_by_id.erase(id)
		_link.broadcast({"op": "left", "id": id}, true)


func _process(_delta: float) -> void:
	_link.poll()
