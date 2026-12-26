extends "res://tools/qa_open_world.gd"
## The tunnel vaults, played alone with real input where a player gives it: everybody arrives in
## the hub, every gate can be walked to and leads up to its own hatch and down again, the map
## travels from the tunnels alone, a campfire is a camp, and whoever dies wakes up at their main
## home, their camp or the hub. The server's side is asked with made-up messages.
## godot --headless --path godot res://tools/qa_tunnel_vaults.tscn -- --no-signin
## Add --part=shape, arrive, walk, climb, travel, camp, wake, compass or server to run one part.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/tunnel_vaults.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const PARTS: Array[String] = ["shape", "arrive", "walk", "climb", "travel", "camp", "wake", "compass", "server"]

var v: Vaults


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	# Never the player's own.
	Save.path = "user://qa_tunnel_vaults_%d.json" % OS.get_process_id()
	Bases.save_path = "user://qa_tunnel_vaults_bases_%d.json" % OS.get_process_id()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	await ticks(30)
	v = p.get_node_or_null("TunnelVaults")
	ok("the world has its tunnel vaults", v != null)
	if v:
		for part in PARTS:
			if _part(part):
				await call("_check_" + part)
	for path: String in [Save.path, Bases.save_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


## By the clock and not by steps, for what waits on a long jump that loads its ground.
func settled(what: Callable, seconds := 20.0) -> bool:
	var began := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - began < seconds * 1000.0:
		await get_tree().physics_frame
	return what.call()


func tap(action: String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(2)


func to_hub(at := Vector3(0, 0.1, 4)) -> void:
	put(Sites.HUB + at)
	await ticks(6)


func _check_shape() -> void:
	for i in Sites.STATIONS.size():
		var row := Sites.STATIONS[i]
		var titled: String = row["name"]
		var point: Dictionary = p.Regions.waypoint_by_id(row["way"])
		var out := Sites.exit_of(i)
		ok("%s: the map's point is its doorstep" % titled, not point.is_empty() and (point["at"] as Vector2).distance_to(Vector2(out.x, out.z)) < 0.1)
		var look := Vector3(-sin(point["yaw"]), 0, -cos(point["yaw"]))
		ok("%s: and looks away from the doors" % titled, look.dot(Sites.hatch_of(i).basis.z) > 0.99)
		var low := INF
		var high := -INF
		for x: float in [-3.0, 0.0, 3.0]:
			for z: float in [-3.0, 0.0, 4.0]:
				var at := Sites.hatch_of(i) * Vector3(x, 0, z)
				low = minf(low, Places.height_at(at.x, at.z))
				high = maxf(high, Places.height_at(at.x, at.z))
		ok("%s: stands on level ground" % titled, high - low < 0.12, high - low)
		ok("%s: off the road" % titled, Places.field().roads.gap_at(out.x, out.z) > 4.0)
		ok("%s: no pack at the door" % titled, Places.packs().all(func(pack: Array) -> bool: return Vector2(pack[0] - out.x, pack[2] - out.z).length() > 20.0))
		ok("%s: outside every clan yard" % titled, p.clan_bases.base_at(out) < 0)
	for z in range(-30, 31, 5):
		for x in range(-16, 17, 4):
			var at := Sites.HUB + Vector3(x, 1, z)
			if Drains.inside(at) or Bunkers.inside(at) >= 0 or Places.height_at(at.x, at.z) - Sites.HUB.y < 20.0:
				ok("the hub keeps clear of the other tunnels and the grass", false, at)
				return
	ok("the hub keeps clear of the other tunnels and the grass", true)


func _check_arrive() -> void:
	ok("starts in the vault hub, on its floor", v.inside() and p.player.is_on_floor(), here())
	ok("it is a safe place", p.zone.in_camp(p.player.global_position))
	ok("no zombie is anywhere near", p._zombies.values().all(func(z: Node3D) -> bool: return z.global_position.distance_to(p.player.global_position) > 100.0))
	ok("the tunnels are drawn", v.view.visible)
	for slot in 8:
		var at := Sites.arrival(slot)
		put(at)
		await ticks(12)
		ok("place %d has room to stand" % slot, here().distance_to(at) < 0.4, here() - at)


func _check_walk() -> void:
	for i in Sites.STATIONS.size():
		await to_hub(Vector3(1.6, 0.1, 6.0))
		var mouth := Sites.HUB + Vector3(1.6, 0, Sites.STATIONS[i]["gate"])
		ok("walks up to the gate of %s" % Sites.STATIONS[i]["name"], await _walk_to(mouth) and await _walk_to(Sites.landing_of(i)), here() - Sites.HUB)
		await _walk_to(Sites.ladder_of(i), 1.2)
		ok("its hatch asks for the key", v.offered().contains(Sites.STATIONS[i]["name"]), v.offered())
	await to_hub()
	face(Vector3.RIGHT)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(120)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	ok("the lining stops a sprint", v.inside() and absf(here().x - Sites.HUB.x) < 4.6 and here().y > Sites.HUB.y - 0.2, here() - Sites.HUB)


func _walk_to(goal: Vector3, near := 0.6) -> bool:
	Input.action_press("move_forward")
	for i in 720:
		var gap := goal - here()
		gap.y = 0.0
		if gap.length() < near:
			break
		face(gap)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await ticks(8)
	return Vector2(goal.x - here().x, goal.z - here().z).length() < near + 0.8


func _check_climb() -> void:
	for i in Sites.STATIONS.size():
		var titled: String = Sites.STATIONS[i]["name"]
		put(Sites.ladder_of(i) - Sites.gate_of(i).basis.z * 1.4 + Vector3.UP * 0.1)
		await ticks(6)
		await tap("interact")
		ok("%s: the hatch swings" % titled, await settled(func() -> bool: return v.view.swung(i) > 0.2, 3.0))
		ok("%s: up into the open" % titled, await settled(func() -> bool: return not v.busy and not v.inside()) and here().distance_to(Sites.exit_of(i)) < 1.0, here() - Sites.exit_of(i))
		await ticks(20)
		ok("%s: on solid ground with room to stand" % titled, p.player.is_on_floor() and here().distance_to(Sites.exit_of(i)) < 1.0, here() - Sites.exit_of(i))
		clear_all()
		put(Sites.doorstep_of(i) + Vector3.UP * 0.1)
		await ticks(6)
		ok("%s: its doors ask for the key" % titled, v.offered().contains("Down"), v.offered())
		await tap("interact")
		ok("%s: the doors swing" % titled, await settled(func() -> bool: return v.hatches[i].swung() > 0.2, 3.0))
		ok("%s: and down again" % titled, await settled(func() -> bool: return not v.busy and v.inside()) and here().distance_to(Sites.landing_of(i)) < 1.0, here() - Sites.landing_of(i))


func _check_travel() -> void:
	put(town(40, 0))
	await ticks(6)
	var from := here()
	ok("the map cannot travel from the street", not p.can_travel("desert_pad"))
	p.fast_travel("desert_pad")
	await ticks(60)
	ok("and asking for it does nothing", here().distance_to(from) < 1.0 and not v.busy, here())
	await to_hub(Vector3(0, 0.1, Sites.TERMINALS[1] - 1.2))
	ok("a terminal asks for the key", v.offered().contains("Map"), v.offered())
	await tap("interact")
	ok("and opens the map", Boot.map_open)
	ok("from where every station is open", Sites.STATIONS.all(func(row: Dictionary) -> bool: return p.can_travel(row["way"])))
	p.fast_travel("desert_pad")
	ok("which leads up to Red Mesa", await settled(func() -> bool: return not v.busy and not v.inside()) and here().distance_to(Sites.exit_of(3)) < 1.0, here())
	ok("with the map put away", not Boot.map_open)


## Turns until the ghost has room, as a player would.
func _light_fire() -> bool:
	p.forts.mode = p.forts.Mode.FIRE
	for k in 8:
		face(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0))
		await ticks(6)
		if p.forts._ghost_ok:
			break
	var room: bool = p.forts._ghost_ok
	if room:
		p.forts._place_here()
	p.forts._leave()
	return room


func _check_camp() -> void:
	var at := Places.stand([&"camp", 24.0, 0.0])
	put(at + Vector3.UP * 0.1)
	clear_all()
	await ticks(10)
	ok("there is room for a fire", await _light_fire(), p.forts.validate_at(p.forts._ghost_at, 0.0))
	ok("a campfire is a camp", v.camp.is_finite() and v.camp.distance_to(here()) < 7.0, v.camp)
	ok("and is kept", WorldNet.vec3(Save.read().get("camp")).distance_to(v.camp) < 0.1)
	var first := v.camp
	put(at + Vector3(12, 0.1, 6))
	await ticks(6)
	await _light_fire()
	ok("a second one moves it", v.camp.distance_to(first) > 5.0)
	for node: Node3D in p.forts._placed.values():
		if node.is_in_group("campfires"):
			p.forts._pack(int(node.get("fort_id")))
	put(v.camp + Vector3(2.0, 0.1, 0))
	ok("its fire is lit again by whoever comes back", await settled(func() -> bool: return p.forts.has_own_fire(p.zone.to_global(v.camp), 1.0), 4.0))
	await to_hub()
	p.forts.fire_placed.emit(p.player.global_position)
	ok("no camp under the ground", not Sites.inside(v.camp))


func _die_and_wake() -> void:
	p.player.take_damage(500)
	await settled(func() -> bool: return not p.player.dying, 12.0)
	await ticks(20)


func _check_wake() -> void:
	v.camp = Vector3.INF
	put(town(40, 0))
	clear_all()
	await ticks(6)
	await _die_and_wake()
	ok("with nothing of their own they wake up in the hub", v.inside() and p.player.is_on_floor(), here())
	v.camp = Places.stand([&"camp", 24.0, 0.0])
	put(town(40, 0))
	await ticks(6)
	await _die_and_wake()
	ok("with a camp, beside its fire", here().distance_to(v.camp) < 2.5 and p.player.is_on_floor(), here() - v.camp)
	ok("a base can be claimed", p.clan_bases.claim(1, "WOLF") and p.clan_bases.claim(3, "WOLF"))
	put(town(40, 0))
	await ticks(6)
	p.player.take_damage(500)
	await ticks(10)
	ok("the choice begins with the main home", v._choices.map(func(row: Dictionary) -> String: return row["kind"]) == ["base", "camp", "base", "hub"], v.choice_words())
	ok("and says so in the prompt", p._prompt.text.contains("WATCHTOWER"), p._prompt.text)
	await settled(func() -> bool: return not p.player.dying, 12.0)
	await ticks(20)
	ok("they wake up in its yard", p.clan_bases.base_at(here()) == 1 and p.player.is_on_floor(), here())
	p.clan_bases.terminal.homed.emit(3)
	ok("another base can be made the main home", v.main_home() == 3 and Save.read()["home"] == "harbor_warehouse")
	put(town(40, 0))
	await ticks(6)
	p.player.take_damage(500)
	await ticks(10)
	await tap("move_left")
	ok("left goes round to the hub", v.choice_words().contains("VAULT HUB"), v.choice_words())
	await settled(func() -> bool: return not p.player.dying, 12.0)
	await ticks(20)
	ok("and that is where they wake up", v.inside(), here())
	p.clan_bases.wipe()
	v.camp = Vector3.INF


func _check_compass() -> void:
	var hud: Node = p.field_hud
	put(Sites.exit_of(0) + Vector3(10, 0.2, 0))
	clear_all()
	await ticks(40)
	var signs := func() -> Array: return hud._marks.slice(0, hud._used).map(func(mark: RefCounted) -> int: return mark.sign)
	ok("the compass shows the hatch near by", hud.Sign.HATCH in signs.call(), signs.call())
	WorldStimuli.sound(WorldStimuli.Kind.GUNSHOT, p.player.global_position + Vector3(40, 0, 0), 75.0, p)
	await ticks(20)
	ok("and a shot that somebody else fired", hud.Sign.BLIP in signs.call())
	WorldStimuli.skip(8.0)
	await ticks(20)
	ok("which is soon forgotten", hud.Sign.BLIP not in signs.call())
	await to_hub()
	await ticks(20)
	ok("down in the tunnels it is bare", hud._used == 0)


# As the dedicated server uses it, with a stand-in for its link.
class FakeLink:
	var sent: Array[Dictionary] = []
	func send_to(_peer: Variant, data: Dictionary, _reliable: bool) -> void:
		sent.append(data)


class FakeServer extends Node:
	var _link := FakeLink.new()
	func _rider_seat(_id: int) -> int:
		return -1


func _check_server() -> void:
	var server := FakeServer.new()
	add_child(server)
	var theirs := Vaults.serve(server, p.zone)
	server.add_child(theirs)
	var body := Node3D.new()
	server.add_child(body)
	var rec := {"id": 5, "body": body, "peer": null, "slot": 2, "downed": false}
	ok("an older game still arrives in the plaza", Vaults.spawn_for(rec).distance_to(Places.arrival(2)) < 0.1)
	rec["vaults"] = true
	ok("a new one arrives in the hub", Sites.inside(Vaults.spawn_for(rec)))
	body.global_position = p.zone.to_global(town(0, 0))
	theirs.handle(rec, {"i": 0, "down": true})
	theirs.handle(rec, {"i": 0, "down": false})
	ok("nobody climbs from the middle of the street", server._link.sent.is_empty())
	body.global_position = p.zone.to_global(Sites.doorstep_of(0))
	theirs.handle(rec, {"i": 0, "down": true})
	ok("a hatch leads down", server._link.sent.size() == 1 and Sites.inside(p.zone.to_local(body.global_position)))
	theirs.handle(rec, {"i": 4.0, "down": false})
	ok("and up at any other", server._link.sent.size() == 2 and p.zone.to_local(body.global_position).distance_to(Sites.exit_of(4)) < 0.1)
	for bad: Dictionary in [{}, {"i": "x", "down": true}, {"i": 99, "down": true}, {"i": NAN, "down": true}, {"i": -1, "down": false}, {"i": 0, "down": 1}]:
		theirs.handle(rec, bad)
	ok("nonsense is ignored", server._link.sent.size() == 2)
	theirs.handle_home(rec, {"kind": "base", "i": 2})
	ok("they wake up in the base they name", Vaults.spawn_for(rec).distance_to(Sites.yard_of(2, 2)) < 0.1)
	var spot := Places.stand([&"camp", 24.0, 0.0])
	theirs.handle_home(rec, {"kind": "camp", "p": WorldNet.pack_vec3(spot + Vector3.UP * 900.0)})
	ok("or at their camp, but not in the sky", Vaults.spawn_for(rec).y < spot.y + 45.0)
	for bad: Dictionary in [{"kind": "camp", "p": [INF, 0, 0]}, {"kind": "camp", "p": "x"}, {"kind": "camp", "p": [99999, 0, 0]}, {"kind": "base", "i": 9}, {"kind": 4}, {}]:
		theirs.handle_home(rec, bad)
	ok("and nonsense changes nothing", rec["home"]["kind"] == "camp" and absf(rec["home"]["at"].x - spot.x) < 0.1)
	theirs.handle_home(rec, {"kind": "hub"})
	ok("or in the hub again", Sites.inside(Vaults.spawn_for(rec)))
	server.queue_free()
