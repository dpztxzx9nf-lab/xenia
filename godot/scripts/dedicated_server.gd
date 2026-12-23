extends Node3D

# Headless 60 Hz dedicated server for the shared online world.
# Start with:
#   godot --headless --path godot -- --dedicated

var bind_ip := "*"
var port := WorldNet.DEFAULT_PORT
var cert_path := ""
var key_path := ""
var auth_mode := "ticket"  # ticket | local
var auth_url := WorldNet.AUTH_API
var insecure := false

var _link := EnetLink.new()
var _tick := 0
var _next_id := 1
var _players: Dictionary = {}  # ENetPacketPeer -> Dictionary
var _by_id: Dictionary = {}
var _zombies: Array[ServerZombie] = []
var _http := HTTPRequest.new()
var _auth_queue: Array = []
var _auth_busy := false
var _pending_auth: Dictionary = {}


func _ready() -> void:
	_read_config()
	Engine.physics_ticks_per_second = WorldNet.TICK_HZ
	Engine.max_fps = WorldNet.TICK_HZ
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_auth_http)
	_build_world()
	_spawn_zombies()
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
	_add_camp_markers()


func _add_camp_markers() -> void:
	var supply := StaticBody3D.new()
	supply.name = "SupplyTable"
	supply.position = WorldNet.supply_point()
	add_child(supply)
	Boot.align_to_up(supply, Boot.surface_up(supply.position))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 0.9, 0.8)
	shape.shape = box
	shape.position = Vector3(0.0, 0.45, 0.0)
	supply.add_child(shape)


func _spawn_zombies() -> void:
	var spots: Array[Vector3] = []
	var camp := WorldNet.spawn_point(0)
	var up := WorldNet.surface_up(camp)
	var east := up.cross(Vector3.FORWARD)
	if east.length() < 0.001:
		east = up.cross(Vector3.RIGHT)
	east = east.normalized()
	var north := east.cross(up).normalized()
	for i in 10:
		var ang := TAU * float(i) / 10.0
		var at := camp + (east * cos(ang) + north * sin(ang)) * (WorldNet.CAMP_RADIUS + 10.0)
		spots.append(at.normalized())
	for i in WorldNet.ZOMBIE_COUNT:
		var y := 1.0 - (float(i) / float(WorldNet.ZOMBIE_COUNT - 1)) * 2.0
		var r := sqrt(maxf(0.0, 1.0 - y * y))
		var theta := PI * (3.0 - sqrt(5.0)) * float(i) + 0.6
		var dir := Vector3(cos(theta) * r, y, sin(theta) * r)
		if dir.y > 0.96:
			continue
		spots.append(dir)
	for i in spots.size():
		var at: Vector3 = spots[i].normalized() * (Boot.PLANET_RADIUS + 0.05)
		if WorldNet.in_safe_zone(at):
			continue
		var z := ServerZombie.new()
		add_child(z)
		z.setup(i, at)
		_zombies.append(z)


func _physics_process(delta: float) -> void:
	_link.poll()
	_tick_auth_timeouts(delta)
	_simulate(delta)
	_tick += 1
	if _tick % WorldNet.SNAPSHOT_EVERY == 0:
		_broadcast_snapshots()
	_flush_auth_queue()


func _simulate(delta: float) -> void:
	var bodies: Array[Node3D] = []
	for rec in _players.values():
		if rec.get("authed", false) and is_instance_valid(rec.get("body")):
			bodies.append(rec["body"])
			_tick_player(rec, delta)
	for z in _zombies:
		if not is_instance_valid(z):
			continue
		var near := false
		for body in bodies:
			if body.global_position.distance_to(z.global_position) <= WorldNet.INTEREST_RANGE + 12.0:
				near = true
				break
		if not near and not z.dead:
			z.respawn_if_ready(delta)
			continue
		var victim: Node3D = z.tick(delta, bodies)
		if victim != null:
			_hurt_player(victim, ServerZombie.DAMAGE)


func _tick_player(rec: Dictionary, delta: float) -> void:
	rec["revive_hold"] = maxf(float(rec.get("revive_hold", 0.0)), 0.0)
	if rec.get("downed", false):
		rec["down_left"] = float(rec.get("down_left", WorldNet.DOWNED_RESPAWN)) - delta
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
			_handle_shot(rec, data)
		"swing":
			_handle_swing(rec)
		"revive":
			_handle_revive(rec, data)
		"supply":
			_handle_supply(rec)
		"look":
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
	_players[from] = {
		"peer": from,
		"authed": false,
		"auth_wait": 0.0,
		"packets": 0,
		"packets_window": 0.0,
		"id": 0,
	}


func _begin_auth(from: ENetPacketPeer, data: Dictionary) -> void:
	var rec: Dictionary = _players[from]
	if rec.get("authed", false) or rec.get("auth_pending", false):
		return
	rec["auth_pending"] = true
	rec["pending_name"] = String(data.get("name", "")).substr(0, 16)
	rec["look"] = data.get("look", {}) if typeof(data.get("look", {})) == TYPE_DICTIONARY else {}
	rec["ticket"] = String(data.get("ticket", ""))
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
	var body := JSON.stringify({"ticket": ticket})
	var err := _http.request(auth_url.rstrip("/") + "/v1/ticket", ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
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
		# The live accounts service does not expose ticket checks yet. Keep the
		# dedicated world closed so clients fall back to the existing relay.
		_finish_auth(from, false, "", "Online world sign-in is not available yet.")
		return
	if code != 200:
		_finish_auth(from, false, "", "Please sign in again.")
		return
	var acct = payload.get("account", payload)
	var name := ""
	var account_id := ""
	if typeof(acct) == TYPE_DICTIONARY:
		name = String(acct.get("name", payload.get("name", "")))
		account_id = String(acct.get("id", payload.get("id", "")))
	if name == "":
		name = String(_players[from].get("pending_name", "Wanderer"))
	_finish_auth(from, true, name, "", account_id)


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
	body.global_position = WorldNet.spawn_point(int(rec["slot"]))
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
		"id": id,
		"slot": rec["slot"],
		"tick": _tick,
		"name": player_name,
		"spawn": WorldNet.pack_vec3(body.global_position),
		"peers": others,
		"camp": WorldNet.pack_vec3(WorldNet.spawn_point(0)),
		"supply": WorldNet.pack_vec3(WorldNet.supply_point()),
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
	var step := pos.distance_to(last)
	var max_step := WorldNet.MAX_POSE_STEP
	if step > max_step:
		# Reject a teleport and keep the last accepted pose.
		_link.send_to(rec["peer"], {"op": "correct", "p": WorldNet.pack_vec3(last)}, true)
		return
	var radius := pos.length()
	if radius < Boot.PLANET_RADIUS - 2.0 or radius > Boot.PLANET_RADIUS + 8.0:
		_link.send_to(rec["peer"], {"op": "correct", "p": WorldNet.pack_vec3(last)}, true)
		return
	body.global_position = pos
	var q = data.get("q", [])
	if typeof(q) == TYPE_ARRAY and q.size() >= 4:
		var quat := Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
		if quat.length() > 0.001:
			body.global_transform.basis = Basis(quat.normalized())
	rec["last_pose"] = pos
	rec["pose"] = data
	body.set_meta("downed", rec.get("downed", false))


func _handle_shot(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) or float(rec.get("fire_cd", 0.0)) > 0.0:
		return
	var weapon := String(data.get("w", rec.get("pose", {}).get("w", "")))
	var gun: Dictionary = Weapons.spec(weapon)
	if weapon != "" and gun.is_empty():
		return
	var cycle := 0.16 if weapon == "" else Weapons.cycle_time(weapon)
	rec["fire_cd"] = cycle * 0.82
	var from := WorldNet.vec3(data.get("from"))
	var body: Node3D = rec["body"]
	if from.distance_to(body.global_position) > 3.4:
		from = body.global_position + Boot.surface_up(body.global_position) * 1.35
	var dir := WorldNet.vec3(data.get("dir"))
	if dir.length() < 0.001:
		var ends = data.get("ends", [])
		if typeof(ends) == TYPE_ARRAY and ends.size() > 0:
			dir = (WorldNet.vec3(ends[0]) - from).normalized()
	if dir.length() < 0.001:
		return
	dir = dir.normalized()
	_link.broadcast({"op": "shot", "id": rec["id"], "from": WorldNet.pack_vec3(from), "ends": data.get("ends", []), "w": weapon, "swing": false}, true, rec["peer"])
	if weapon == "":
		return
	var reach := float(gun.get("range", 48.0))
	var damage := float(gun.get("damage", 1.0))
	var pellets := int(gun.get("pellets", 1))
	var aim := float(gun.get("aim", 0.7))
	for i in pellets:
		_hitscan(rec, from, dir, reach, damage, aim, weapon)


func _handle_swing(rec: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var body: Node3D = rec["body"]
	_link.broadcast({"op": "shot", "id": rec["id"], "swing": true}, true, rec["peer"])
	var up := Boot.surface_up(body.global_position)
	var forward := -body.global_transform.basis.z
	forward = (forward - up * forward.dot(up)).normalized()
	for z in _zombies:
		if z.dead:
			continue
		var to_z: Vector3 = z.global_position - body.global_position
		if to_z.length() > 2.3:
			continue
		var flat := to_z.slide(up)
		if flat.length() < 0.001 or forward.dot(flat.normalized()) < 0.25:
			continue
		_apply_zombie_hit(rec, z, 1.0, 3)


func _hitscan(rec: Dictionary, from: Vector3, dir: Vector3, reach: float, damage: float, aim: float, weapon: String) -> void:
	var best = null
	var best_along := reach
	var zone := 0
	for z in _zombies:
		if z.dead:
			continue
		var along: float = (z.aim_center() - from).dot(dir)
		if along < 0.4 or along > reach or along >= best_along:
			continue
		var hit_zone: int = z.zone_on_ray(from, dir, aim)
		if hit_zone < 0:
			continue
		best = z
		best_along = along
		zone = hit_zone
	if best == null:
		return
	var amount := damage * (2.0 if zone == 1 else 1.0)
	if int(Weapons.spec(weapon).get("pellets", 1)) > 1:
		var falloff_start := float(Weapons.spec(weapon).get("falloff", 8.0))
		if best_along > falloff_start:
			var t := clampf((best_along - falloff_start) / maxf(reach - falloff_start, 0.01), 0.0, 1.0)
			amount *= lerpf(1.0, 0.18, t)
	_apply_zombie_hit(rec, best, amount, zone)


func _apply_zombie_hit(rec: Dictionary, z: ServerZombie, amount: float, zone: int) -> void:
	var killed: bool = z.take_hit(amount, zone)
	_link.broadcast({
		"op": "zhit",
		"id": z.zombie_id,
		"zone": zone,
		"killed": killed,
		"by": rec["id"],
		"h": z.health,
	}, true)
	if killed:
		rec["kills"] = int(rec.get("kills", 0)) + 1
		_link.send_to(rec["peer"], {"op": "kill", "kills": rec["kills"]}, true)


func _hurt_player(body: Node3D, amount: float) -> void:
	var rec := _record_for_body(body)
	if rec.is_empty() or rec.get("downed", false):
		return
	if WorldNet.in_safe_zone(body.global_position):
		return
	rec["health"] = maxf(float(rec["health"]) - amount, 0.0)
	_link.send_to(rec["peer"], {"op": "hurt", "health": rec["health"]}, true)
	if float(rec["health"]) <= 0.0:
		rec["downed"] = true
		rec["down_left"] = WorldNet.DOWNED_RESPAWN
		body.set_meta("downed", true)
		_link.broadcast({"op": "downed", "id": rec["id"]}, true)


func _handle_revive(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var target_id := int(data.get("id", 0))
	if not _by_id.has(target_id):
		return
	var other: Dictionary = _by_id[target_id]
	if not other.get("downed", false):
		return
	var a: Node3D = rec["body"]
	var b: Node3D = other["body"]
	if WorldNet.surface_gap(a.global_position, b.global_position) > WorldNet.REVIVE_RANGE:
		return
	other["downed"] = false
	other["health"] = 40.0
	other["down_left"] = 0.0
	b.set_meta("downed", false)
	_link.broadcast({"op": "revived", "id": target_id, "health": other["health"], "by": rec["id"]}, true)
	_link.send_to(other["peer"], {"op": "health", "health": other["health"], "downed": false}, true)


func _handle_supply(rec: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var body: Node3D = rec["body"]
	if WorldNet.surface_gap(body.global_position, WorldNet.supply_point()) > WorldNet.SUPPLY_RANGE:
		return
	rec["health"] = 100.0
	_link.send_to(rec["peer"], {"op": "supply", "health": 100.0}, true)


func _respawn_player(rec: Dictionary) -> void:
	rec["downed"] = false
	rec["health"] = 100.0
	rec["down_left"] = 0.0
	var body: Node3D = rec["body"]
	body.global_position = WorldNet.spawn_point(int(rec.get("slot", 0)))
	rec["last_pose"] = body.global_position
	body.set_meta("downed", false)
	_link.send_to(rec["peer"], {"op": "respawn", "p": WorldNet.pack_vec3(body.global_position), "health": 100.0}, true)
	_link.broadcast({"op": "revived", "id": rec["id"], "health": 100.0}, true, rec["peer"])


func _broadcast_snapshots() -> void:
	for rec in _players.values():
		if not rec.get("authed", false):
			continue
		var origin: Vector3 = rec["body"].global_position
		var players: Array = []
		for other in _by_id.values():
			var pose: Dictionary = other.get("pose", {})
			players.append({
				"id": other["id"],
				"name": other["name"],
				"p": pose.get("p", WorldNet.pack_vec3(other["body"].global_position)),
				"q": pose.get("q", [0, 0, 0, 1]),
				"s": pose.get("s", 0.0),
				"spr": pose.get("spr", false),
				"tac": pose.get("tac", false),
				"cr": pose.get("cr", false),
				"fl": pose.get("fl", true),
				"raise": pose.get("raise", false),
				"rl": pose.get("rl", -1.0),
				"pitch": pose.get("pitch", 0.0),
				"w": pose.get("w", ""),
				"dn": other.get("downed", false),
				"hp": other.get("health", 100.0),
			})
		var zombies: Array = []
		for z in _zombies:
			if origin.distance_to(z.global_position) > WorldNet.INTEREST_RANGE and not z.dead:
				continue
			if z.dead and origin.distance_to(z.home) > WorldNet.INTEREST_RANGE:
				continue
			zombies.append(z.snapshot())
		_link.send_to(rec["peer"], {
			"op": "snap",
			"tick": _tick,
			"you": {"hp": rec.get("health", 100.0), "dn": rec.get("downed", false), "kills": rec.get("kills", 0)},
			"players": players,
			"zombies": zombies,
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
		print("Player left: %d" % id)


func _process(_delta: float) -> void:
	# Keep servicing the socket even if physics hitch.
	_link.poll()
