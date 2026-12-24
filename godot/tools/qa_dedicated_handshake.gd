extends SceneTree

# Headless handshake against a local dedicated world server.

var _link := EnetLink.new()
var _wait := 0.0
var _authed := false
var _got_welcome := false
var _got_snap := false
var _zombies := 0
var host := "127.0.0.1"
var world := ""  # Empty means the name this version uses.
var port := 7777


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play-host="):
			host = arg.trim_prefix("--play-host=")
		elif arg.begins_with("--play-port="):
			port = int(arg.trim_prefix("--play-port="))
		elif arg.begins_with("--world="):
			world = arg.trim_prefix("--world=")
	if world == "":
		world = root.get_node("Net").SHARED_WORLD
	_link.connected.connect(_on_connected)
	_link.received.connect(_on_packet)
	_link.disconnected.connect(_on_lost)
	var hostname := "localhost" if host == "127.0.0.1" else host
	var err := _link.connect_to(host, port, hostname, TLSOptions.client_unsafe())
	if err != OK:
		push_error("handshake connect failed: %s" % _link.last_error)
		quit(1)


func _on_connected(_who: ENetPacketPeer) -> void:
	_link.send({"op": "auth", "world": world, "name": "QaWalker", "ticket": "", "look": {}}, true)
	_authed = true


func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	var op := String(data.get("op", ""))
	if op == "welcome":
		_got_welcome = true
		print("welcome id=%s slot=%s" % [str(data.get("id")), str(data.get("slot"))])
		_link.send({"op": "pose", "p": data.get("spawn", [0, 18000, 0]), "q": [0, 0, 0, 1], "s": 0.0, "w": ""}, false)
	elif op == "snap":
		_got_snap = true
		var ow = data.get("ow", {})
		var zombies = ow.get("z", []) if typeof(ow) == TYPE_DICTIONARY else data.get("zombies", [])
		_zombies = (zombies as Array).size()
		print("snap tick=%s players=%s zombies=%s" % [str(data.get("tick")), str((data.get("players", []) as Array).size()), str(_zombies)])
	elif op == "reject":
		push_error("handshake rejected: %s" % String(data.get("msg", "")))
		quit(1)


func _on_lost(_who: ENetPacketPeer) -> void:
	if not _got_welcome:
		push_error("handshake disconnected before welcome")
		quit(1)


func _process(delta: float) -> bool:
	_wait += delta
	_link.poll()
	if _got_welcome and _got_snap and _zombies > 0:
		print("dedicated handshake ok")
		quit(0)
		return true
	if _wait > 8.0:
		push_error("handshake timed out welcome=%s snap=%s authed=%s" % [_got_welcome, _got_snap, _authed])
		quit(1)
		return true
	return false
