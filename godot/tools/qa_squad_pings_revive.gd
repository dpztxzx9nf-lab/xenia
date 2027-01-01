extends Node3D
## Squad pings, DBNO crawl / bleed-out / revive, and squad HUD plates.
## godot --headless --path godot res://tools/qa_squad_pings_revive.tscn -- --no-signin

const LivePings := preload("res://scripts/live_pings.gd")
const SquadDbno := preload("res://scripts/squad_dbno.gd")
const SquadHud := preload("res://scripts/squad_hud.gd")
const WorldNet := preload("res://scripts/world_net.gd")

var fails := 0
var player: CharacterBody3D
var pings: LivePings
var dbno: SquadDbno
var hud: SquadHud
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
	player.manual_respawn = true
	player.downed_crawl = true
	player.position = _base + Vector3(0.0, 0.05, 0.0)
	add_child(player)
	pings = LivePings.new()
	pings.setup(self, player)
	pings.frame_of = func() -> Vector3: return Vector3.ZERO
	pings.name_of = func() -> String: return "You"
	add_child(pings)
	dbno = SquadDbno.new()
	dbno.setup(self, player)
	add_child(dbno)
	hud = SquadHud.new()
	hud.setup(self, player)
	add_child(hud)
	await ticks(12)
	_check_classify()
	await _check_place_and_danger()
	await _check_expiry()
	_check_maps()
	await _check_dbno()
	_check_hud()
	_check_server()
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


func _dummy(named: String, at: Vector3, group: String) -> Node3D:
	var node := Node3D.new()
	node.name = named
	node.position = at
	if group != "":
		node.add_to_group(group)
	add_child(node)
	return node


func _check_classify() -> void:
	ok("open ground classifies as a move ping", pings.classify(Vector3(0.0, 0.0, -6.0)) == "move")
	var zombie := _dummy("Zombie", Vector3(2.0, 0.0, -6.0), "zombies")
	ok("a ping beside a zombie is hostile", pings.classify(Vector3(2.2, 0.0, -6.1)) == "hostile")
	ok("a collider in the zombie group is hostile", pings.classify(Vector3(8.0, 0.0, 0.0), zombie) == "hostile")
	zombie.free()
	var crate := _dummy("LootCrate", Vector3(-3.0, 0.0, -5.0), "loot")
	ok("a ping beside loot is loot", pings.classify(Vector3(-3.1, 0.0, -5.0)) == "loot")
	ok("a loot collider classifies as loot", pings.classify(Vector3(8.0, 0.0, 2.0), crate) == "loot")
	crate.free()
	var locker := _dummy("Locker", Vector3(6.0, 0.0, -2.0), "")
	ok("a locker container classifies as loot", pings.classify(Vector3(6.1, 0.0, -2.0), locker) == "loot")
	locker.free()
	var rare := _dummy("RarePickup", Vector3(-2.0, 0.0, -4.0), "loot")
	rare.set_meta("rarity", 3)
	var rare_mark := pings.place_at(Vector3(-2.0, 0.0, -4.0), "loot", 0, "You", false)
	var rare_tint: Color = rare_mark.get_meta("tint", Color.BLACK)
	ok("a loot ping takes the nearby rarity colour", rare_tint.is_equal_approx(LivePings.Rarity.color_of(3)), rare_tint)
	pings.expire_now(0)
	rare.free()
	var car := _dummy("Buggy", Vector3(4.0, 0.0, -4.0), "vehicles")
	ok("a ping beside a vehicle is vehicle", pings.classify(Vector3(4.1, 0.0, -4.0)) == "vehicle")
	car.free()
	var heli := _dummy("Heli", Vector3(-5.0, 0.0, -3.0), "aircraft")
	ok("a ping beside a heli is vehicle", pings.classify(Vector3(-5.0, 0.0, -3.2)) == "vehicle")
	heli.free()
	var lift := _dummy("ExtractBeacon", Vector3(0.0, 0.0, -9.0), "extract")
	ok("a ping beside an extract beacon is objective", pings.classify(Vector3(0.2, 0.0, -9.0)) == "objective")
	lift.free()
	ok("unknown kinds fall back to move", LivePings.clean_kind("nope") == "move")
	ok("danger stays danger", LivePings.clean_kind("danger") == "danger")
	ok("vehicle stays vehicle", LivePings.clean_kind("vehicle") == "vehicle")
	ok("objective stays objective", LivePings.clean_kind("objective") == "objective")


func _check_place_and_danger() -> void:
	pings.force_ready()
	var placed := pings.try_place()
	ok("Z/middle-click placement raycasts and spawns a marker", placed and pings.ping_count() == 1, pings.ping_count())
	var mark := pings.mark_of(0)
	ok("the marker has a ring, beam, glyph and label pill", mark != null and mark.get_node_or_null("Ring") != null and mark.get_node_or_null("Beam") != null and mark.get_node_or_null("Glyph") != null and mark.get_node_or_null("Pill") != null)
	if mark:
		var pill := mark.get_node("Pill") as Label3D
		ok("the pill names the ping and a distance", pill != null and "m" in pill.text, pill.text if pill else "")
	ok("a fresh ping starts the rate limit", pings.cooling_down())
	var blocked := pings.try_place()
	ok("spam clicks are refused while cooling down", not blocked and pings.ping_count() == 1)
	var danger := pings.try_danger()
	ok("a double-tap upgrades the ping to danger", danger and String(pings.mark_of(0).get_meta("kind")) == "danger")
	if pings.mark_of(0):
		var pill := pings.mark_of(0).get_node("Pill") as Label3D
		ok("the danger pill reads DANGER", pill != null and "DANGER" in pill.text, pill.text if pill else "")
	await ticks(2)


func _check_expiry() -> void:
	pings.expire_now(0)
	await ticks(1)
	ok("pings fade out and leave the world", pings.ping_count() == 0, pings.ping_count())
	var mark := pings.place_at(Vector3(1.0, 0.0, -4.0), "move", 3, "Vesper", false)
	mark.set_meta("life", 0.05)
	await ticks(8)
	ok("an aged ping expires on its own", pings.mark_of(3) == null, pings.ping_count())


func _check_maps() -> void:
	pings.place_at(Vector3(2.0, 0.0, -3.0), "loot", 0, "You", false)
	var rows := pings.listed_marks()
	ok("listed marks feed the compass, minimap and globe", rows.size() == 1 and String(rows[0]["kind"]) == "loot", rows.size())
	pings.expire_now(0)


func _check_dbno() -> void:
	ok("revive takes four seconds", is_equal_approx(WorldNet.REVIVE_TIME, 4.0), WorldNet.REVIVE_TIME)
	ok("bleed-out lasts twenty-five seconds", is_equal_approx(WorldNet.DOWNED_RESPAWN, 25.0), WorldNet.DOWNED_RESPAWN)
	dbno.force_squad = true
	dbno.enter_downed()
	ok("hitting downed starts the crawl state", player.dying and player.downed_crawl and is_equal_approx(player.health, 0.0))
	ok("the downed camera flag is on", player.downed_crawl)
	var start := player.global_position
	Input.action_press("move_forward")
	await ticks(18)
	Input.action_release("move_forward")
	var crawled := player.global_position.distance_to(start)
	ok("a downed player can crawl", crawled > 0.12, crawled)
	ok("crawl stays slower than a walk", crawled < 2.4, crawled)
	var state := dbno.hud_state()
	ok("DBNO HUD reports downed crawl", state["downed"] == true and state["crawl"] == true, state)
	ok("a distress marker is up while downed", int(state["marks"]) >= 1, state["marks"])
	var bled := dbno.tick_bleed(25.1)
	ok("bleed-out finishes after the downed window", bled and dbno.bleed_left <= 0.0, dbno.bleed_left)
	dbno.finish_revive(40.0)
	ok("revive restores forty percent health", not player.dying and is_equal_approx(player.health, 40.0), player.health)
	ok("revive clears the downed state", dbno.hud_state()["downed"] == false)
	await ticks(2)


func _check_hud() -> void:
	player.health = 72.0
	hud.refresh()
	var rows := hud.plates()
	ok("squad HUD lists the local plate", rows.size() >= 1 and String(rows[0]["name"]) != "", rows.size())
	ok("squad HUD shows health", rows.size() >= 1 and is_equal_approx(float(rows[0]["hp"]), 72.0), rows[0]["hp"] if rows.size() else -1)
	ok("squad HUD is not downed after revive", rows.size() >= 1 and rows[0]["downed"] == false)
	player.go_down()
	hud.refresh()
	rows = hud.plates()
	ok("squad HUD marks the downed warning", rows.size() >= 1 and rows[0]["downed"] == true)
	player.revive(40.0)


func _check_server() -> void:
	var rec := {"id": 4, "name": "Ridge", "downed": false, "mark_ok": 0, "mark_at": 0}
	var body := Vector3(10.0, 2.0, 10.0)
	var now := 10_000
	var mark := LivePings.server_accept(rec, {"p": [12.0, 2.0, 11.0], "k": "vehicle"}, now, body)
	ok("the server broadcasts a vehicle ping", not mark.is_empty() and mark.get("k") == "vehicle", mark)
	var danger := LivePings.server_accept(rec, {"p": [12.0, 2.0, 11.0], "k": "danger"}, now + 80, body)
	ok("the server accepts a double-tap danger upgrade", not danger.is_empty() and danger.get("k") == "danger", danger)
	var spam := LivePings.server_accept(rec, {"p": [12.0, 2.0, 11.0], "k": "move"}, now + 90, body)
	ok("the server still rate-limits ping spam", spam.is_empty())
	var downed := LivePings.server_accept({"id": 4, "name": "Ridge", "downed": true, "mark_ok": 0}, {"p": [12.0, 2.0, 11.0], "k": "move"}, now, body)
	ok("a downed player cannot ping", downed.is_empty())
	var remote := pings.accept({"id": 9, "p": [1.0, 0.0, -3.0], "k": "objective", "name": "Vesper"})
	ok("a remote objective ping spawns a named marker", remote and pings.mark_of(9) != null)
