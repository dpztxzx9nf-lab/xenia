extends Node

# Online play. PLAY puts the player in the shared globe world. Every game connects
# OUT to a small WebSocket relay (services/godot-relay), so nobody opens a port.
# Each player runs their own character and sends its pose; other games draw it.

signal entered(online: bool)
signal peer_joined
signal peer_left
signal message(from: int, data: Dictionary)
signal status_changed

const DEFAULT_RELAY := "wss://xenia-relay.thinkcore.io/ws"
# Games that share zombies must agree on how. Change this name when that changes, so an
# older game never lands in a world it cannot follow.
const SHARED_WORLD := "ZONE1"
const CONNECT_TIMEOUT := 6.0

var relay_url := DEFAULT_RELAY
var world := ""
var connected := false
var peers: Dictionary = {}  # peer id -> true
var local_id := 0
var private_intent := ""
var slot := 0  # 0 for the first player in the world, 1 for the next, ...
var status := ""

var _ws := WebSocketPeer.new()
var _entering := false
var _enter_wait := 0.0
var _next_id := 1
var _offline_play := false  # relay unreachable: play the globe solo

# Builder checks only.
var auto_action := ""  # play, lobby, private_host, private_join, private_solo
var auto_room := ""
var auto_start := false
var shot_dir := ""
var drive := false
var label := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			relay_url = arg.trim_prefix("--relay=")
		elif arg == "--online-play":
			auto_action = "play"
		elif arg == "--online-lobby":
			auto_action = "lobby"
		elif arg.begins_with("--private-host="):
			auto_action = "private_host"
			auto_room = arg.trim_prefix("--private-host=").to_upper()
		elif arg.begins_with("--private-join="):
			auto_action = "private_join"
			auto_room = arg.trim_prefix("--private-join=").to_upper()
		elif arg == "--private-solo":
			auto_action = "private_solo"
		elif arg == "--private-start":
			auto_start = true
		elif arg.begins_with("--shot-dir="):
			shot_dir = arg.trim_prefix("--shot-dir=")
		elif arg.begins_with("--label="):
			label = arg.trim_prefix("--label=")
		elif arg == "--drive":
			drive = true
	var beside := OS.get_executable_path().get_base_dir().path_join("relay.txt")
	if relay_url == DEFAULT_RELAY and FileAccess.file_exists(beside):
		var line := FileAccess.get_file_as_string(beside).strip_edges()
		if line.begins_with("ws"):
			relay_url = line


func is_online() -> bool:
	return connected


func peer_count() -> int:
	return peers.size()


# Connect to the shared globe world. entered(true) when in, entered(false) if the
# relay cannot be reached (the game then plays solo).
func enter_shared() -> void:
	leave()
	_offline_play = false
	world = SHARED_WORLD
	status = "Joining the online world..."
	status_changed.emit()
	_connect_world(SHARED_WORLD, "shared")


func enter_private(code: String, host: bool) -> void:
	leave()
	private_intent = "host" if host else "join"
	world = code
	status = "Connecting to private match..."
	status_changed.emit()
	_connect_world(code, "private")


func _connect_world(code: String, role: String) -> void:
	var sep := "&" if relay_url.contains("?") else "?"
	var err := _ws.connect_to_url(relay_url + sep + "role=" + role + "&code=" + code)
	if err != OK:
		_finish_offline()
		return
	_entering = true
	_enter_wait = 0.0


func leave() -> void:
	if _ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_ws.close()
	_ws = WebSocketPeer.new()
	connected = false
	_entering = false
	peers.clear()
	world = ""
	local_id = 0
	private_intent = ""
	slot = 0


func send(data: Dictionary) -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and connected:
		_ws.send_text(JSON.stringify({"to": 0, "data": data}))


func send_to(peer: int, data: Dictionary) -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and connected:
		_ws.send_text(JSON.stringify({"to": peer, "data": data}))


func _finish_offline() -> void:
	connected = false
	_entering = false
	status = "Relay unavailable. You can retry or play solo." if private_intent != "" else "Online server not reachable. Playing solo."
	status_changed.emit()
	entered.emit(false)


func _process(delta: float) -> void:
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
			status_changed.emit()
			peer_left.emit()


func _handle(data: Dictionary) -> void:
	var op := String(data.get("op", ""))
	match op:
		"welcome":
			connected = true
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
			if typeof(inner) == TYPE_DICTIONARY:
				message.emit(int(data.get("from", 0)), inner)
