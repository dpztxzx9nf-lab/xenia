extends Node
## Nametags, the live event feed and the Tab scoreboard, alone and on a local dedicated server.
## godot --headless --path godot res://tools/qa_live_social.tscn -- --no-signin --insecure --port=7796
## Add --capture=/opt/cursor/artifacts to save the two HUD screenshots from a windowed run.

const Remote := preload("res://scripts/remote_player.gd")
const Social := preload("res://scripts/live_social.gd")
const Events := preload("res://scripts/world_gen/world_events.gd")
const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var p
var _server: Node
var _a := Guest.new()
var _b := Guest.new()
var _capture := ""


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		_a.poll()
		_b.poll()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture = arg.trim_prefix("--capture=")
	_rules()
	await _solo()
	await _dedicated()
	if _capture != "":
		await _shots()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	ok("nametags stay solid through 65 m", is_equal_approx(Remote.tag_fade(12.0), 1.0) and is_equal_approx(Remote.tag_fade(65.0), 1.0))
	ok("nametags fade after 65 m", Remote.tag_fade(78.0) < 0.85 and Remote.tag_fade(78.0) > 0.15, Remote.tag_fade(78.0))
	ok("nametags are gone past the fade", Remote.tag_fade(90.0) <= 0.001 and Remote.tag_fade(120.0) <= 0.001)
	var feed := Social.new()
	add_child(feed)
	feed.push_kind("join", {"name": "Ridge"})
	feed.push_kind("drop", {"name": "Ridge", "poi": "Trail Camp"})
	feed.push_kind("hotspot", {"poi": "Desert Rose Motel"})
	feed.push_kind("kill", {"name": "Vesper"})
	feed.push_kind("leave", {"name": "Ridge"})
	feed.push_kind("down", {"name": "Vesper"})
	ok("the feed keeps five rows", feed.feed_count() == 5, feed.feed_texts())
	ok("the oldest row drops off", not ("joined" in " ".join(feed.feed_texts())), feed.feed_texts())
	feed.push_kind("kill", {"name": "Vesper"})
	feed.push_kind("kill", {"name": "Ridge"})
	feed.push_kind("kill", {"name": "Vesper"})
	ok("kills in a row are one line that counts", feed.feed_texts()[0] == "Vesper eliminated 3 zombies" and feed.feed_texts()[1] == "Ridge eliminated a zombie", feed.feed_texts())
	feed.set_board_held(true)
	feed.show_rows([
		{"name": "Ridge", "score": 4, "zombies": 4, "drops": 0, "ping": 32, "you": false},
		{"name": "You", "score": 11, "zombies": 6, "drops": 1, "ping": 28, "you": true},
	])
	ok("holding Tab opens the scoreboard", feed.board_open and feed.row_count() == 2)
	feed.set_board_held(false)
	ok("releasing Tab closes the scoreboard", not feed.board_open)
	feed.queue_free()


func _solo() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY builds the live social HUD", p.social != null)
	ok("solo PLAY lists the local survivor", p._board_rows().size() == 1 and p._board_rows()[0].get("you") == true, p._board_rows())
	p.social.set_board_held(true)
	p.social.show_rows(p._board_rows())
	ok("solo Tab scoreboard opens", p.social.board_open and p.social.row_count() == 1)
	p.social.set_board_held(false)
	var friend := Node3D.new()
	friend.set_script(load("res://scripts/remote_player.gd"))
	p.add_child(friend)
	friend.global_position = p.player.global_position + Vector3(0.0, 0.0, -8.0)
	friend.set_tag("RIDGE", Color("FFF4D6"))
	friend.set_health(58.0)
	friend.refresh_tag()
	ok("a nearby nametag stays readable", friend.tag_alpha() > 0.95, friend.tag_alpha())
	ok("a damaged nametag shows the health bar", friend.health_bar_shown())
	friend.set_health(100.0)
	friend.refresh_tag()
	ok("a full-health nametag hides the bar", not friend.health_bar_shown())
	friend.global_position = p.player.global_position + Vector3(0.0, 0.0, -120.0)
	friend.refresh_tag()
	ok("a far nametag fades out", friend.tag_alpha() <= 0.02, friend.tag_alpha())
	p._events.force_drop(0)
	p._events.skip_to_landed()
	p._tick_events(0.0)
	p.player.global_position = p.zone.to_global(p._events.drop_at + Vector3.UP * 0.12)
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	p._handle_claim(Net.local_id, p.zone.to_local(p.player.global_position), true)
	await ticks(2)
	ok("solo drop claims reach the feed", "supply drop" in " ".join(p.social.feed_texts()).to_lower(), p.social.feed_texts())
	ok("solo drop claims count on the board", int(p._board_rows()[0].get("drops", 0)) == 1, p._board_rows())
	remove_child(p)
	p.queue_free()
	await ticks(3)


func _dedicated() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7796
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	_a.title = "Ridge"
	_b.title = "Vesper"
	_a.open(_server.port)
	for i in 240:
		await ticks(1)
		if _a.id > 0:
			break
	ok("the first guest is welcomed", _a.id > 0, _a.id)
	_b.open(_server.port)
	for i in 240:
		await ticks(1)
		if _b.id > 0:
			break
	ok("the second guest is welcomed", _b.id > 0, _b.id)
	await ticks(12)
	ok("the first guest sees the join feed", _heard(_a, "join", "Vesper"), _a.feeds)
	_server._events.force_drop(1)
	_server._events.skip_to_landed()
	await ticks(8)
	var rec: Dictionary = _server._by_id[_b.id]
	rec["body"].global_position = _server.zone.to_global(_server._events.drop_at + Vector3.UP * 0.12)
	rec["last_pose"] = rec["body"].global_position
	_b.at = rec["body"].global_position
	_b.pose()
	_b.link.send({"op": "ow_claim", "id": _server._events.drop_id}, true)
	await ticks(12)
	ok("the server grants the drop", _server._events.drop_phase == Events.DropPhase.CLAIMED and int(rec.get("drops", 0)) == 1, [rec.get("drops"), rec.get("kills")])
	ok("both guests see the drop claim", _heard(_a, "drop", "Vesper") and _heard(_b, "drop", "Vesper"), [_a.feeds, _b.feeds])
	var strip: Vector3 = Places.stand([&"airfield", -80.0, -170.0]) + Vector3.UP * 0.1
	_a.at = _server.zone.to_global(strip)
	_server._by_id[_a.id]["last_pose"] = _a.at
	_server._by_id[_a.id]["body"].global_position = _a.at
	var zombie: CharacterBody3D = _server._make_zombie(9001, _a.at + Vector3(2.0, 0.0, 0.0), 0, false, 0, 0, 0.0)
	zombie.health = 0.2
	_a.pose()
	_a.link.send({"op": "ow_hits", "h": [[zombie.arena_id, 8.0, 0]]}, true)
	await ticks(12)
	ok("a zombie kill is counted apart from score", int(_server._by_id[_a.id].get("zombie_kills", 0)) >= 1, _server._by_id[_a.id].get("zombie_kills"))
	ok("both guests see the elimination", _heard(_a, "kill", "Ridge") and _heard(_b, "kill", "Ridge"), [_a.feeds, _b.feeds])
	await ticks(8)
	ok("snapshots carry scoreboard fields", _a.board_ready and _b.board_ready, [_a.last_players, _b.last_players])
	_b.close()
	await ticks(30)
	ok("the remaining guest sees the leave feed", _heard(_a, "leave", "Vesper"), _a.feeds)
	_a.close()


func _shots() -> void:
	if DisplayServer.get_name() == "headless":
		print("skip shots: headless")
		return
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(50)
	var camera: Camera3D = p.player.camera_rig.get_node("Camera3D")
	var ahead: Vector3 = -p.player.global_transform.basis.z
	ahead.y = 0.0
	if ahead.length() < 0.1:
		ahead = Vector3.FORWARD
	ahead = ahead.normalized()
	var friend := Node3D.new()
	friend.set_script(load("res://scripts/remote_player.gd"))
	p.add_child(friend)
	friend.global_position = p.player.global_position + ahead * 7.5
	friend.set_tag("RIDGE", Color("FFF4D6"))
	friend.set_health(54.0)
	friend.push_state({"p": [friend.global_position.x, friend.global_position.y, friend.global_position.z], "q": [0, 0, 0, 1], "hp": 54.0, "kills": 8, "zk": 8, "drops": 0, "ping": 41})
	friend.refresh_tag()
	p.remotes[2] = friend
	p._names[2] = "RIDGE"
	p.player.kills = 11
	p._zombie_kills = 6
	p._drops_claimed = 1
	p.social.push_kind("join", {"name": "Vesper"})
	p.social.push_kind("drop", {"name": "RIDGE", "poi": "Trail Camp"})
	p.social.push_kind("kill", {"name": "You"})
	p.social.push_kind("hotspot", {"poi": "Desert Rose Motel"})
	if camera:
		camera.current = true
	await ticks(8)
	await RenderingServer.frame_post_draw
	var shot_a := _capture.path_join("live_nametag_event_feed.png")
	ok("saved nametag and feed shot", get_viewport().get_texture().get_image().save_png(shot_a) == OK, shot_a)
	p.social.set_board_held(true)
	p.social.show_rows(p._board_rows())
	await ticks(4)
	await RenderingServer.frame_post_draw
	var shot_b := _capture.path_join("live_tab_scoreboard.png")
	ok("saved Tab scoreboard shot", get_viewport().get_texture().get_image().save_png(shot_b) == OK, shot_b)
	p.social.set_board_held(false)


func _heard(guest: Guest, kind: String, who: String) -> bool:
	for row in guest.feeds:
		if String(row.get("kind", "")) == kind and String(row.get("name", row.get("poi", ""))) == who:
			return true
		if String(row.get("kind", "")) == kind and String(row.get("poi", "")) == who:
			return true
	return false


class Guest:
	var title := "QA"
	var link := Enet.new()
	var id := 0
	var at := Vector3.ZERO
	var feeds: Array = []
	var last_players: Array = []
	var board_ready := false

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": title, "ticket": "", "look": {"name": title}}, true))
		link.received.connect(_on_packet)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func poll() -> void:
		link.poll()
		if id > 0:
			pose()

	func pose() -> void:
		if id <= 0:
			return
		if at == Vector3.ZERO:
			return
		link.send({"op": "pose", "p": [at.x, at.y, at.z], "q": [0, 0, 0, 1], "s": 0.0}, false)

	func close() -> void:
		if link.peer:
			link.peer.peer_disconnect_now()
		for i in 6:
			link.poll()
		link.close()

	func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		var op := String(data.get("op", ""))
		if op == "welcome":
			id = int(data.get("id", 0))
			var spawn = data.get("spawn", [0, 0, 0])
			if typeof(spawn) == TYPE_ARRAY and spawn.size() >= 3:
				at = Vector3(float(spawn[0]), float(spawn[1]), float(spawn[2]))
			link.send({"op": "hello", "look": {"name": title}}, true)
		elif op == "feed":
			feeds.append(data)
		elif op == "snap":
			var rows = data.get("players", [])
			if typeof(rows) == TYPE_ARRAY:
				last_players = rows
				board_ready = rows.size() >= 1
				for row in rows:
					if typeof(row) != TYPE_DICTIONARY:
						board_ready = false
						continue
					if not row.has("kills") or not row.has("zk") or not row.has("drops") or not row.has("ping") or not row.has("hp"):
						board_ready = false
			if id > 0 and at != Vector3.ZERO:
				pose()
