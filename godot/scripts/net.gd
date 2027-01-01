extends Node

# Online play. PLAY first tries the dedicated encrypted UDP world server, then
# falls back to the existing WebSocket relay so live play keeps working.

signal entered(online: bool)
signal peer_joined
signal peer_left
signal message(from: int, data: Dictionary)
signal status_changed
signal snapshot(data: Dictionary)
signal world_event(data: Dictionary)

const DEFAULT_RELAY := "wss://xenia-relay.thinkcore.io/ws"
# Games that share zombies must agree on how, and on where the walls are. Change this name
# when either changes, so an older game never lands in a world it cannot follow.
const SHARED_WORLD := "FIELD1"
const CONNECT_TIMEOUT := 6.0
const DEDICATED_TIMEOUT := 2.8
## The link is kept by its own thread until this many frames in a row went by without a stall.
const CALM_FRAMES := 60
const CALM_FRAME := 0.2
const COMING_BACK := "Connection lost. Getting you back online..."
const ON_YOUR_OWN := "Connection lost. Press PLAY in the lobby to go back online."

var relay_url := DEFAULT_RELAY
var play_host := WorldNet.DEFAULT_HOST
var play_port := WorldNet.DEFAULT_PORT
var play_insecure := false
var world := ""
var connected := false
var using_dedicated := false
var _restart_told := false
var peers: Dictionary = {}  # peer id -> true
var peer_names: Dictionary = {}
var local_id := 0
var private_intent := ""
var party_launch_id := ""
var party_expected := 0
var party_launch_owner := ""
var mmo_spawn_dir := Vector3.ZERO
var party_attempts: Dictionary = {}
var slot := 0  # 0 for the first player in the world, 1 for the next, ...
var vaults := false  # The dedicated server has the tunnel vaults. Older ones do not say so.
var pods := false  # It runs pods that everybody shares.
var status := ""

var _ws := WebSocketPeer.new()
var _link := EnetLink.new()
var _entering := false
var _enter_wait := 0.0
var _offline_play := false  # relay unreachable: play the globe solo
var _try_dedicated := false
var _dedicated_failed := false
var _auth_sent := false
var _look_provider: Callable
var _only_dedicated := false  # Rather nowhere than on the relay.
var rejoin := preload("res://scripts/rejoin.gd").new()
var _world_open := false  # The world that was joined stands. Only its first frames are left to stall.
var _calm := 0

# Builder checks only.
var auto_action := ""  # play, lobby
var shot_dir := ""
var drive := false
var label := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(rejoin)
	_link.connected.connect(_on_dedicated_socket)
	_link.disconnected.connect(_on_dedicated_lost)
	_link.received.connect(_on_dedicated_packet)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			relay_url = arg.trim_prefix("--relay=")
		elif arg.begins_with("--play-host="):
			play_host = arg.trim_prefix("--play-host=")
		elif arg.begins_with("--play-port="):
			play_port = int(arg.trim_prefix("--play-port="))
		elif arg == "--play-insecure":
			play_insecure = true
		elif arg == "--online-play":
			auto_action = "play"
		elif arg == "--online-lobby":
			auto_action = "lobby"
		elif arg.begins_with("--shot-dir="):
			shot_dir = arg.trim_prefix("--shot-dir=")
		elif arg.begins_with("--label="):
			label = arg.trim_prefix("--label=")
		elif arg == "--drive":
			drive = true
	if OS.has_environment("XENIA_PLAY_HOST"):
		play_host = OS.get_environment("XENIA_PLAY_HOST")
	if OS.has_environment("XENIA_PLAY_PORT"):
		play_port = int(OS.get_environment("XENIA_PLAY_PORT"))
	if OS.get_environment("XENIA_PLAY_INSECURE") == "1":
		play_insecure = true
	var beside := OS.get_executable_path().get_base_dir().path_join("relay.txt")
	if relay_url == DEFAULT_RELAY and FileAccess.file_exists(beside):
		var line := FileAccess.get_file_as_string(beside).strip_edges()
		if line.begins_with("ws"):
			relay_url = line
	var play_beside := OS.get_executable_path().get_base_dir().path_join("play-server.txt")
	if play_host == WorldNet.DEFAULT_HOST and FileAccess.file_exists(play_beside):
		var host_line := FileAccess.get_file_as_string(play_beside).strip_edges()
		if host_line != "":
			var parts := host_line.split(":")
			play_host = parts[0]
			if parts.size() > 1:
				play_port = int(parts[1])


func _exit_tree() -> void:
	_link.close()


## The world that was joined has been built.
func world_ready() -> void:
	_world_open = true
	_calm = 0


func _tick_hold(delta: float) -> void:
	if not _world_open or not _link.holding():
		return
	_calm = _calm + 1 if delta < CALM_FRAME else 0
	if _calm >= CALM_FRAMES:
		_link.release()
		_link.set_patience(_link.peer, false)


func is_online() -> bool:
	return connected


func peer_count() -> int:
	return peers.size()


func set_look_provider(provider: Callable) -> void:
	_look_provider = provider


# Connect to the shared globe world. entered(true) when in, entered(false) if the
# dedicated server and the relay cannot be reached (the game then plays solo).
func enter_shared(only_dedicated := false) -> void:
	leave()
	_only_dedicated = only_dedicated
	_offline_play = false
	_dedicated_failed = false
	world = SHARED_WORLD
	status = "Joining the online world..."
	status_changed.emit()
	_try_dedicated = true
	_connect_dedicated()


# Party credentials stay in a TLS WebSocket header, never a typed or copied code.
func enter_party(launch: Dictionary) -> void:
	leave()
	party_launch_id = str(launch.get("id", ""))
	party_expected = clampi(int(launch.get("expected", 2)), 2, 4)
	private_intent = "host" if launch.get("host", false) else "join"
	world = party_launch_id
	var ticket := str(launch.get("ticket", ""))
	if party_launch_id.length() != 32 or ticket.is_empty():
		_finish_offline()
		return
	_ws.handshake_headers = PackedStringArray(["Authorization: Bearer " + ticket])
	status = "Connecting to your party..."
	status_changed.emit()
	_connect_world(world, "party")


func remember_party_attempt(id: String) -> void:
	if party_attempts.size() >= 32:
		party_attempts.erase(party_attempts.keys()[0])
	party_attempts[id] = true


func _connect_dedicated() -> void:
	_link.close()
	_auth_sent = false
	using_dedicated = false
	var hostname := play_host
	var tls: TLSOptions = TLSOptions.client_unsafe() if play_insecure or play_host == "localhost" or play_host == "127.0.0.1" else TLSOptions.client()
	if play_insecure:
		hostname = play_host if play_host != "127.0.0.1" else "localhost"
	var err := _link.connect_to(play_host, play_port, hostname, tls)
	if err != OK:
		_fallback_from_dedicated()
		return
	_entering = true
	_enter_wait = 0.0


func _connect_world(code: String, role: String) -> void:
	_try_dedicated = false
	using_dedicated = false
	var sep := "&" if relay_url.contains("?") else "?"
	var err := _ws.connect_to_url(relay_url + sep + "role=" + role + "&code=" + code)
	if err != OK:
		_finish_offline()
		return
	_entering = true
	_enter_wait = 0.0


func leave() -> void:
	var owner := party_launch_owner
	var launch_id := party_launch_id
	party_launch_owner = ""
	if not owner.is_empty() and Account.signed_in and Account.account_id == owner and not launch_id.is_empty():
		Account.social_request("party/launch", {"op": "cancel", "id": launch_id})
	if _ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_ws.close()
	_ws = WebSocketPeer.new()
	_link.close()
	if _restart_told:
		Boot.show_server_notice("")
	_restart_told = false
	connected = false
	using_dedicated = false
	_entering = false
	_try_dedicated = false
	_auth_sent = false
	peers.clear()
	peer_names.clear()
	world = ""
	local_id = 0
	private_intent = ""
	party_launch_id = ""
	party_expected = 0
	mmo_spawn_dir = Vector3.ZERO
	slot = 0
	vaults = false
	pods = false


func prepare_mmo_spawn(launch_id: String = "") -> bool:
	# Only the signed-in account service chooses the anchor. Party membership
	# changes where NEW players begin, never where returning players return.
	if not is_online() or world != SHARED_WORLD or not Account.signed_in or Account.account_id.is_empty():
		return launch_id.is_empty()
	var owner := Account.account_id
	var response := await Account.social_request("world/spawn", {"launch": launch_id})
	if Account.account_id != owner or not is_online() or world != SHARED_WORLD:
		return false
	if not response.get("ok", false):
		# Old accounts Worker lacks this endpoint; preserve pre-feature solo MMO only.
		return launch_id.is_empty() and int(response.get("status", 0)) == 404
	var value: Variant = response.get("body", {}).get("dir")
	if value is Array and value.size() == 3:
		var direction := Vector3(float(value[0]), float(value[1]), float(value[2]))
		if direction.is_finite() and absf(direction.length() - 1.0) < 0.001 and absf(direction.y) < 0.99999:
			mmo_spawn_dir = direction.normalized()
			return true
	return false


func send(data: Dictionary) -> void:
	if using_dedicated and connected:
		var payload := data.duplicate()
		if not payload.has("op"):
			payload["op"] = String(payload.get("t", "msg"))
		var op := String(payload.get("op", ""))
		var reliable: bool = op not in ["pose", "state", "ow_dogs", "ow_wild", "ow_walk"] and (op not in ["vehicle", "vehicle_tow", "ow_fly", "ow_heli"] or payload.get("sure") == true)
		_link.send(payload, reliable)
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and connected:
		_ws.send_text(JSON.stringify({"to": 0, "data": data}))


func send_to(peer: int, data: Dictionary) -> void:
	if using_dedicated and connected:
		send(data)
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and connected:
		_ws.send_text(JSON.stringify({"to": peer, "data": data}))


func _finish_offline() -> void:
	connected = false
	using_dedicated = false
	_entering = false
	_try_dedicated = false
	status = "Relay unavailable. You can retry or play solo." if private_intent != "" else "Online server not reachable. Playing solo."
	status_changed.emit()
	entered.emit(false)


func _fallback_from_dedicated() -> void:
	_link.close()
	_try_dedicated = false
	_dedicated_failed = true
	using_dedicated = false
	if _only_dedicated:
		_finish_offline()
		return
	status = "Dedicated world unavailable. Trying the relay..."
	status_changed.emit()
	_connect_world(SHARED_WORLD, "shared")


func _process(delta: float) -> void:
	if _try_dedicated or using_dedicated or _link.connecting or _link.ready:
		_link.poll()
		_tick_hold(delta)
		if _entering and _try_dedicated:
			_enter_wait += delta
			if _link.ready and not _auth_sent:
				_send_auth()
			if _enter_wait > DEDICATED_TIMEOUT and not connected:
				_fallback_from_dedicated()
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	if _entering:
		_enter_wait += delta
		if _enter_wait > CONNECT_TIMEOUT:
			_ws.close()
			_ws = WebSocketPeer.new()
			_finish_offline()
			return
	if state == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			var text := _ws.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				_handle(parsed)
	elif state == WebSocketPeer.STATE_CLOSED:
		if _entering:
			_finish_offline()
		elif connected:
			connected = false
			peers.clear()
			status = "Disconnected from the online world."
			_say_lost(false)
			status_changed.emit()
			peer_left.emit()


func _send_auth() -> void:
	_auth_sent = true
	var look := {}
	if _look_provider.is_valid():
		var provided = _look_provider.call()
		if typeof(provided) == TYPE_DICTIONARY:
			look = provided
	_link.send({
		"op": "auth",
		"world": SHARED_WORLD,
		"ticket": Account.ticket,
		"name": Account.player_name,
		"look": look,
		"vaults": 1,  # This game knows the tunnel vaults, so it may wake up in them.
	}, true)


func _on_dedicated_socket(_who: ENetPacketPeer) -> void:
	if _try_dedicated and not _auth_sent:
		_send_auth()


func _on_dedicated_lost(_who: ENetPacketPeer) -> void:
	if _entering and _try_dedicated and not connected:
		_fallback_from_dedicated()
		return
	if using_dedicated and connected:
		_link.release()
		connected = false
		using_dedicated = false
		peers.clear()
		status = "Disconnected from the online world."
		_say_lost(true)
		status_changed.emit()
		peer_left.emit()


func _say_lost(dedicated: bool) -> void:
	var restarted := _restart_told
	_restart_told = false
	if world == SHARED_WORLD and rejoin.lost(dedicated):
		Boot.show_server_notice("The online world is restarting. You go back in by yourself." if restarted else COMING_BACK, 12.0)
	else:
		Boot.show_server_notice("The online world restarted. Press PLAY in the lobby to go back." if restarted else ON_YOUR_OWN, 8.0)


func _on_dedicated_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	var op := String(data.get("op", ""))
	match op:
		"welcome":
			if String(data.get("world", "")) != SHARED_WORLD:
				# The server has not been updated yet, or this game has not.
				_fallback_from_dedicated()
				return
			connected = true
			using_dedicated = true
			_entering = false
			_try_dedicated = false
			# Building the world keeps the main thread for many seconds.
			_world_open = false
			_link.hold()
			peers.clear()
			peer_names.clear()
			local_id = int(data.get("id", 0))
			slot = int(data.get("slot", 0))
			vaults = data.has("vaults")
			pods = data.has("pods")
			var list = data.get("peers", [])
			if typeof(list) == TYPE_ARRAY:
				for row in list:
					if typeof(row) != TYPE_DICTIONARY:
						continue
					var id := int(row.get("id", 0))
					peers[id] = true
					peer_names[id] = String(row.get("name", "FRIEND"))
					if typeof(row.get("look", {})) == TYPE_DICTIONARY and not rejoin.going:
						message.emit(id, {"t": "look", "look": row.get("look", {})})
			status = "Online."
			status_changed.emit()
			# While going back in, the world on the screen is still the solo one. It must not move its
			# player to where the server says, as it may have to go on.
			if not rejoin.going:
				world_event.emit(data)
			entered.emit(true)
		"peer":
			var id := int(data.get("id", 0))
			peers[id] = true
			peer_names[id] = String(data.get("name", "FRIEND"))
			peer_joined.emit()
			world_event.emit(data)
			if typeof(data.get("look", {})) == TYPE_DICTIONARY:
				message.emit(id, {"t": "look", "look": data.get("look", {})})
		"left":
			var gone := int(data.get("id", 0))
			var gone_name := String(data.get("name", peer_names.get(gone, "")))
			peers.erase(gone)
			peer_names.erase(gone)
			peer_left.emit()
			world_event.emit({"op": "left", "id": gone, "name": gone_name})
		"reject":
			if _entering:
				_fallback_from_dedicated()
			else:
				status = String(data.get("msg", "Online play failed."))
				status_changed.emit()
		"restart":
			_restart_told = true
			var left := int(data.get("in", 0))
			if left > 0:
				Boot.show_server_notice("Online world restarting in %d" % left)
			else:
				Boot.show_server_notice("Online world restarting", 20.0)
		"snap":
			snapshot.emit(data)
		"look":
			message.emit(int(data.get("id", 0)), {"t": "look", "look": data.get("look", {})})
		"shot":
			message.emit(int(data.get("id", 0)), {
				"t": "shot",
				"from": data.get("from", []),
				"ends": data.get("ends", []),
				"swing": data.get("swing", false),
				"kick": data.get("kick", false),
				"q": data.get("q", 0),
				"sb": data.get("sb", 0),
			})
		"vehicle", "vehicle_ask", "vehicles":
			if not data.has("t"):
				data["t"] = op
			message.emit(int(data.get("from", 0)), data)
			world_event.emit(data)
		"ow_mark", "ow_emote", "ow_treat", "ow_callout", "ow_jobs", "ow_dogs", "ow_walk", "ow_wild", "ow_wild_do", "coop_raid_state", "ow_flare", "ow_fly", "ow_throw", "ow_fires", "ow_boat", "ow_prop", "ow_props", "ow_siege", "ow_sieges", "ow_grid", "ow_raid":
			if not data.has("t"):
				data["t"] = op
			message.emit(int(data.get("id", 0)), data)
			world_event.emit(data)
		"poi_gen", "poi_resupply":
			world_event.emit(data)
		_:
			world_event.emit(data)


func _handle(data: Dictionary) -> void:
	var op := String(data.get("op", ""))
	match op:
		"welcome":
			connected = true
			using_dedicated = false
			_entering = false
			peers.clear()
			var list = data.get("peers", [])
			if typeof(list) == TYPE_ARRAY:
				for id in list:
					peers[int(id)] = true
			local_id = int(data.get("id", 0))
			slot = peers.size()
			status = "Online."
			status_changed.emit()
			entered.emit(true)
		"peer":
			peers[int(data.get("id", 0))] = true
			peer_joined.emit()
		"left":
			peers.erase(int(data.get("id", 0)))
			peer_left.emit()
		"error":
			var was_private := private_intent != ""
			leave()
			status = String(data.get("msg", "Online play failed."))
			if not was_private:
				status += " Playing solo."
			status_changed.emit()
			entered.emit(false)
		"msg":
			var inner = data.get("data", {})
			if typeof(inner) == TYPE_DICTIONARY and not rejoin.going:
				message.emit(int(data.get("from", 0)), inner)
