extends Node3D
## Tactical pings and emotes: raycast, spawn, expiry, rate-limit, cancel-on-fire,
## and dedicated-server broadcast payloads.
## godot --headless --path godot res://tools/qa_live_pings_emotes.tscn -- --no-signin

const LivePings := preload("res://scripts/live_pings.gd")
const PlayerEmotes := preload("res://scripts/player_emotes.gd")

var fails := 0
var player: CharacterBody3D
var pings: LivePings
var emotes: PlayerEmotes
var _base := Vector3(0.0, 0.0, 0.0)


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	_floor()
	_camera()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = _base + Vector3(0.0, 0.05, 0.0)
	add_child(player)
	pings = LivePings.new()
	pings.setup(self, player)
	pings.frame_of = func() -> Vector3: return Vector3.ZERO
	pings.name_of = func() -> String: return "You"
	add_child(pings)
	emotes = PlayerEmotes.new()
	emotes.setup(self, player)
	add_child(emotes)
	await ticks(12)
	_check_classify()
	await _check_raycast_spawn()
	_check_replace_and_limit()
	await _check_expiry()
	await _check_emotes()
	_check_server_payloads()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _floor() -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	hit.shape = box
	body.add_child(hit)
	body.position = Vector3(0.0, -0.5, 0.0)
	add_child(body)


func _camera() -> void:
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.current = true
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.6, 4.0), Vector3(0.0, 0.2, -8.0))


func _check_classify() -> void:
	ok("open ground classifies as a move ping", pings.classify(Vector3(0.0, 0.0, -6.0)) == "move")
	var zombie := Node3D.new()
	zombie.add_to_group("zombies")
	zombie.position = Vector3(2.0, 0.0, -6.0)
	add_child(zombie)
	ok("a ping beside a zombie is hostile", pings.classify(Vector3(2.2, 0.0, -6.1)) == "hostile")
	ok("a collider in the zombie group is hostile", pings.classify(Vector3(8.0, 0.0, 0.0), zombie) == "hostile")
	zombie.queue_free()
	ok("unknown kinds fall back to move", LivePings.clean_kind("nope") == "move")
	ok("loot stays loot", LivePings.clean_kind("loot") == "loot")


func _check_raycast_spawn() -> void:
	var hit := pings.ray_between(Vector3(0.0, 4.0, 0.0), Vector3(0.0, -2.0, 0.0))
	ok("a downward ray hits the floor", not hit.is_empty(), hit.get("position"))
	var from_cam := pings.ray_from_camera()
	ok("the camera ray reaches world geometry", not from_cam.is_empty(), from_cam.get("position"))
	pings.force_ready()
	var placed := pings.try_place()
	ok("G/middle-click placement raycasts and spawns a marker", placed and pings.ping_count() == 1, pings.ping_count())
	var mark := pings.mark_of(0)
	ok("the marker has a ring, beam and label pill", mark != null and mark.get_node_or_null("Ring") != null and mark.get_node_or_null("Beam") != null and mark.get_node_or_null("Pill") != null)
	if mark:
		var pill := mark.get_node("Pill") as Label3D
		ok("the pill names the ping", pill != null and ("MOVE HERE" in pill.text or "HOSTILE" in pill.text or "LOOT" in pill.text), pill.text if pill else "")
	await ticks(2)


func _check_replace_and_limit() -> void:
	ok("a fresh ping starts the rate limit", pings.cooling_down())
	var blocked := pings.try_place()
	ok("spam clicks are refused while cooling down", not blocked and pings.ping_count() == 1)
	pings.place_at(Vector3(3.0, 0.0, -2.0), "loot", 0, "You", false)
	ok("a new ping replaces that player's previous marker", pings.ping_count() == 1 and String(pings.mark_of(0).get_meta("kind")) == "loot")
	pings.place_at(Vector3(-3.0, 0.0, -2.0), "hostile", 7, "Ridge", false)
	ok("another player's ping can stand beside it", pings.ping_count() == 2)


func _check_expiry() -> void:
	pings.expire_now(0)
	pings.expire_now(7)
	await ticks(1)
	ok("pings fade out and leave the world", pings.ping_count() == 0, pings.ping_count())
	var mark := pings.place_at(Vector3(1.0, 0.0, -4.0), "move", 3, "Vesper", false)
	mark.set_meta("life", 0.05)
	await ticks(8)
	ok("an aged ping expires on its own", pings.mark_of(3) == null, pings.ping_count())


func _check_emotes() -> void:
	ok("the wheel starts closed", not emotes.wheel_open)
	emotes.open_wheel()
	ok("pressing B opens the 4-way wheel", emotes.wheel_open and player.overlay_locked)
	emotes.close_wheel()
	ok("Esc or close shuts the wheel", not emotes.wheel_open and not player.overlay_locked)
	ok("wave is a known emote", PlayerEmotes.clean_kind("wave") == "wave")
	ok("unknown emotes are dropped", PlayerEmotes.clean_kind("dance") == "")
	var started := emotes.play("wave", false)
	ok("selecting Wave starts the gesture", started and emotes.current == "wave")
	await ticks(4)
	ok("the gesture stays up while the player is idle", emotes.current == "wave", emotes.elapsed)
	player.shots_fired += 1
	await ticks(2)
	ok("firing cancels the emote", emotes.current == "", emotes.current)
	emotes.play("salute", false)
	player.net_sprinting = true
	await ticks(2)
	ok("sprinting cancels the emote", emotes.current == "")
	player.net_sprinting = false
	ok("a cancelled player can emote again", emotes.play("point", false) and emotes.current == "point")
	emotes.stop(false)
	ok("cheer is on the wheel", PlayerEmotes.TITLES["cheer"] == "CHEER")
	ok("the four wheel slots stay Wave, Salute, Point, Cheer", PlayerEmotes.KINDS == ["wave", "salute", "point", "cheer"])


func _check_server_payloads() -> void:
	var rec := {"id": 4, "name": "Ridge", "downed": false, "mark_ok": 0, "emote_ok": 0}
	var body := Vector3(10.0, 2.0, 10.0)
	var now := 10_000
	var mark := LivePings.server_accept(rec, {"p": [12.0, 2.0, 11.0], "k": "hostile"}, now, body)
	ok("the server broadcasts a clean ping payload", not mark.is_empty() and mark.get("op") == "ow_mark" and mark.get("k") == "hostile" and int(mark.get("id")) == 4, mark)
	ok("the ping pill carries the player name", String(mark.get("name")) == "Ridge")
	var again := LivePings.server_accept(rec, {"p": [12.0, 2.0, 11.0], "k": "move"}, now + 10, body)
	ok("the server rate-limits ping spam", again.is_empty())
	var far := LivePings.server_accept({"id": 4, "name": "Ridge", "downed": false, "mark_ok": 0}, {"p": [400.0, 2.0, 10.0], "k": "move"}, now, body)
	ok("the server rejects a ping past ray range", far.is_empty())
	var downed := LivePings.server_accept({"id": 4, "name": "Ridge", "downed": true, "mark_ok": 0}, {"p": [12.0, 2.0, 11.0], "k": "move"}, now, body)
	ok("a downed player cannot ping", downed.is_empty())
	var wave := PlayerEmotes.server_accept(rec, {"k": "wave"}, now)
	ok("the server broadcasts a clean emote payload", not wave.is_empty() and wave.get("op") == "ow_emote" and wave.get("k") == "wave" and int(wave.get("id")) == 4, wave)
	var spam := PlayerEmotes.server_accept(rec, {"k": "cheer"}, now + 10)
	ok("the server rate-limits emote spam", spam.is_empty())
	var cancel := PlayerEmotes.server_accept(rec, {"k": ""}, now + 10)
	ok("the server accepts an emote cancel", not cancel.is_empty() and String(cancel.get("k")) == "")
	var junk := PlayerEmotes.server_accept({"id": 4, "downed": false, "emote_ok": 0}, {"k": "dance"}, now)
	ok("the server drops an unknown emote", junk.is_empty())
	var accepted := pings.accept({"id": 9, "p": [1.0, 0.0, -3.0], "k": "loot", "name": "Vesper"})
	ok("a remote ping payload spawns a named marker", accepted and pings.mark_of(9) != null)
	if pings.mark_of(9):
		var pill := pings.mark_of(9).get_node("Pill") as Label3D
		ok("the remote pill shows the sender name", pill != null and "VESPER" in pill.text, pill.text if pill else "")
