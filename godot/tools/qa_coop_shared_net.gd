extends Node
## A real world server with three guests on one machine: somebody with a base, a friend they let in
## and a stranger. Who sees and may use the base, who gets a dropped kit, and one holdout for all.
## godot --headless --path godot res://tools/qa_coop_shared_net.tscn -- --insecure --port=7798

const ServerDoors := preload("res://scripts/coop/server_doors.gd")
const Guest := preload("res://tools/net_guest.gd")
const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Drops := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Stock := preload("res://scripts/world_gen/stock/world_stock.gd")
const Pods := preload("res://scripts/tunnel_transit/transit_sites.gd")
const TeamJob := preload("res://scripts/poi_holdouts/team_job.gd")
const Raids := preload("res://scripts/world_gen/coop_raids/coop_raids.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")

var fails := 0
var _server: Node
var _only := ""  # One part of it, by its name.
var _owner := Guest.new("a")
var _friend := Guest.new("b")
var _stranger := Guest.new("c")


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest: Guest in [_owner, _friend, _stranger]:
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


func rec(guest: Guest) -> Dictionary:
	return _server._by_id[guest.id]


func put(guest: Guest, spot: Vector3) -> void:
	guest.at = _server.zone.to_global(spot)
	rec(guest)["body"].global_position = guest.at
	rec(guest)["last_pose"] = guest.at


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7798
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	add_child(_server)
	await ticks(8)
	for guest: Guest in [_owner, _friend, _stranger]:
		await _come_in(guest)
	await ticks(12)
	ok("the server says that it decides about kits", _owner.heard("ow_pack", "here").size() == 1)
	ok("all three are welcomed", _owner.id > 0 and _friend.id > 0 and _stranger.id > 0)
	var parts: Dictionary[String, Callable] = {"bases": _bases, "pods": _pods, "kits": _kits, "lift": _lift, "last": _last_stand, "guns": _guns, "holdout": _holdout, "drops": _drops, "boxes": _boxes, "raid": _raid, "lure": _lure, "air": _air, "sea": _sea, "props": _props, "solids": _solids, "roadside": _roadside, "grid": _grid, "fences": _fences, "siege": _siege, "parts": _parts, "tow": _tow, "heli": _heli, "builds": _builds}
	for part in parts:
		if _only == "" or _only == part:
			for guest: Guest in [_owner, _friend, _stranger]:
				if not _server._by_id.has(guest.id):
					await _come_in(guest)  # They left in the part before.
			await parts[part].call()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _come_in(guest: Guest) -> void:
	guest.id = 0
	guest.open(_server.port)
	for i in 240:
		await ticks(1)
		if guest.id > 0:
			break
	guest.say("ow_base", {"do": "hello", "k": guest.secret})
	guest.say("ow_pack", {"do": "hello"})


func _bases() -> void:
	var at := Places.stand([&"camp", 160.0, 120.0])
	var row := {"uid": _owner.uid(), "owner": "Ann", "clan": "WOLF", "shared": true, "banner": true, "gate_locked": true, "trim": 1, "accent": 1, "walls": 2,
		"at": WorldNet.pack_vec3(at), "yaw": 0.5, "bays": {"0": {"kind": "vault", "tier": 1}}, "crew": {_friend.uid(): "Bo"}, "stash_hardware": 50, "stash_scrap": 5}
	_stranger.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	ok("nobody can pass off a base as somebody else's", _friend.heard("ow_base", "row").is_empty())
	_owner.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	var seen := _stranger.heard("ow_base", "row")
	ok("everybody hears of a base", seen.size() == 1 and _friend.heard("ow_base", "row").size() == 1 and int(seen[0]["id"]) == _owner.id)
	var got: Dictionary = Rules.clean(seen[0]["row"]) if not seen.is_empty() else {}
	var want: Dictionary = Rules.clean(row)
	# Cleaning stamps the production clock with the current second, so the two cleans can land a second apart.
	if got.get("prod") is Dictionary and want.get("prod") is Dictionary:
		want["prod"]["at"] = got["prod"]["at"]
	ok("just as it is", not got.is_empty() and JSON.stringify(got) == JSON.stringify(want))
	_stranger.say("ow_base", {"do": "hello"})
	await ticks(12)
	ok("somebody new hears of it too", _stranger.heard("ow_base", "row").size() == 2)
	_friend.say("ow_base", {"do": "ask", "what": "gate", "n": 1, "to": _owner.id, "k": _friend.secret, "locked": false})
	await ticks(12)
	ok("nothing is done in it from far away", _owner.heard("ow_base", "ask").is_empty() and _friend.heard("ow_base", "answer").size() == 1)
	put(_friend, at + Vector3(4, 0, 0))
	_friend.say("ow_base", {"do": "ask", "what": "gate", "n": 2, "to": _owner.id, "k": _friend.secret, "locked": false})
	await ticks(12)
	var asked := _owner.heard("ow_base", "ask")
	ok("the owner is asked, and told who it is but never their secret", asked.size() == 1 and asked[0]["uid"] == _friend.uid() and not _friend.secret in JSON.stringify(asked[0]), asked)
	_owner.say("ow_base", {"do": "answer", "n": 2, "ok": true, "to": _friend.id, "hardware": 0, "scrap": 0})
	await ticks(12)
	ok("the answer comes back", _friend.heard("ow_base", "answer").size() == 2)
	_friend.say("ow_base", {"do": "ask", "what": "farm", "n": 3, "to": _owner.id, "k": _friend.secret, "farm": {"do": "pick", "bay": 12, "bed": 0}})
	await ticks(12)
	asked = _owner.heard("ow_base", "ask")
	ok("the owner hears what the friend does in the garden", asked.size() == 2 and asked[1].get("farm") == {"do": "pick", "bay": 12.0, "bed": 0.0}, asked.back())
	_owner.say("ow_base", {"do": "answer", "n": 3, "ok": true, "to": _friend.id, "got": 4, "crop": 1})
	await ticks(12)
	var reply: Dictionary = _friend.heard("ow_base", "answer").back()
	ok("and the friend gets the harvest", int(reply.get("got", 0)) == 4 and int(reply.get("crop", -1)) == 1, reply)
	_friend.say("ow_base", {"do": "ask", "what": "larder", "n": 6, "to": _owner.id, "k": _friend.secret, "food": {"potato": -3, "raw_meat": 2}})
	await ticks(12)
	asked = _owner.heard("ow_base", "ask")
	ok("the owner hears what the friend moves in the pantry", asked.back().get("food") == {"potato": -3.0, "raw_meat": 2.0}, asked.back())
	_owner.say("ow_base", {"do": "answer", "n": 6, "ok": true, "to": _friend.id, "food": {"potato": -2, "raw_meat": 2}})
	await ticks(12)
	ok("and the friend what really went", _friend.heard("ow_base", "answer").back().get("food") == {"potato": -2.0, "raw_meat": 2.0}, _friend.heard("ow_base", "answer").back())
	row["larder"] = {"potato": 7, "raw_meat": 2, "canteen": 4}
	row["bays"]["12"] = {"kind": "garden", "tier": 1}
	row["farm"] = {"12": {"at": 1000, "beds": [[0, 0.5, 300.0], [-1, 0.0, 0.0]], "nip": [0.25, 0.0], "cover": 900}}
	_owner.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	var grows := Rules.clean(_stranger.heard("ow_base", "row").back()["row"])
	ok("everybody hears what is in the pantry", grows["larder"] == {"potato": 7, "raw_meat": 2}, grows["larder"])
	ok("everybody sees what grows", grows["farm"] == Rules.clean(row)["farm"] and grows["farm"].has("12"), grows["farm"])
	_friend.say("ow_base", {"do": "ask", "what": "path", "n": 4, "to": _owner.id, "k": _friend.secret, "path": ["scavenger", 2]})
	_friend.say("ow_base", {"do": "ask", "what": "shelf", "n": 5, "to": _owner.id, "k": _friend.secret, "put": -1})
	await ticks(12)
	asked = _owner.heard("ow_base", "ask").slice(3)
	ok("the owner hears which skill path the friend brings, and what they take off the shelf", asked.size() == 2 and asked[0].get("path") == ["scavenger", 2.0] and asked[1].get("put") == -1.0, asked)
	_owner.say("ow_base", {"do": "answer", "n": 5, "ok": true, "to": _friend.id, "put": -1})
	row["paths"] = {"who": {_friend.uid(): ["fighter", 3], _owner.uid(): ["scavenger", 2], _stranger.uid(): ["gunsmith", 3]}, "shelf": 9}
	_owner.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	ok("the friend hears what they got", int(_friend.heard("ow_base", "answer").back().get("put", 0)) == -1)
	var paths: Dictionary = Rules.clean(_stranger.heard("ow_base", "row").back()["row"])["paths"]
	ok("everybody sees what the clan's paths bring, and nobody else's", paths == {"who": {_friend.uid(): ["fighter", 3], _owner.uid(): ["scavenger", 2]}, "shelf": 9}, paths)
	for ask: Array in [["flood", 6], ["ditch", 7]]:
		_friend.say("ow_base", {"do": "ask", "what": ask[0], "n": ask[1], "to": _owner.id, "k": _friend.secret, "bay": 1})
	await ticks(12)
	asked = _owner.heard("ow_base", "ask").slice(-2)
	ok("the owner hears which floodlight and which trench a friend sees to", asked.map(func(one: Dictionary) -> Array: return [one["what"], int(one.get("bay", -1))]) == [["flood", 1], ["ditch", 1]], asked)
	_friend.say("ow_base", {"do": "ask", "what": "aid", "n": 8, "to": _owner.id, "k": _friend.secret, "bay": 4711})
	await ticks(12)
	ok("and who a friend helps back up", _owner.heard("ow_base", "ask").back().get("bay") == 4711.0, _owner.heard("ow_base", "ask").back())
	row["folk"] = [[4711, 1000, 55.0, 0.0], [4712, 1000, 60.0]]
	row["works"] = {"walk": 1, "floods": 1, "trench": 1}
	row["flood"] = 1
	row["ditch"] = 1
	_owner.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	var lit := Rules.clean(_stranger.heard("ow_base", "row").back()["row"])
	ok("everybody sees who lives there and how they are", lit["folk"].size() == 2 and lit["folk"][0][3] == 0.0 and lit["folk"][1][3] == 100.0, lit["folk"])
	ok("everybody sees the light and the fire", lit["flood"] == 1 and lit["ditch"] == 1 and lit["works"].has("trench"), lit)
	var stands: Node3D = _server.shared.walls.standing.get(_owner.id)
	ok("the server's walls are as strong as that", stands != null and is_equal_approx(stands.part_hp("w1"), 320.0 * 1.3) and stands._root.get_node_or_null(^"TrainingPost") != null, stands.part_hp("w1") if stands else null)
	var bunk := Rules.bunk_of(Rules.clean(row))
	await _wake(_friend, func(spot: Vector3) -> bool: return spot.distance_to(bunk) < 1.0, "the friend wakes up in the base")
	await _wake(_stranger, func(spot: Vector3) -> bool: return spot.distance_to(bunk) > 20.0, "the stranger does not")
	row["bays"]["8"] = {"kind": "home", "tier": 1}
	_owner.say("ow_base", {"do": "row", "row": row})
	await ticks(12)
	var bed := Rules.bunk_of(Rules.clean(row))
	for guest: Guest in [_friend, _stranger]:
		put(guest, bed)
		rec(guest)["health"] = 40.0
		guest.say("ow_base", {"do": "rest", "of": _owner.id})
	await ticks(12)
	ok("a rest in the bed heals the friend on the server", float(rec(_friend)["health"]) == 100.0 and _friend.heard("ow_base", "rested").size() == 1, rec(_friend)["health"])
	ok("but not the stranger", float(rec(_stranger)["health"]) < 100.0, rec(_stranger)["health"])
	rec(_friend)["health"] = 40.0
	put(_friend, bed + Vector3(12, 0, 0))
	_friend.say("ow_base", {"do": "rest", "of": _owner.id})
	await ticks(12)
	ok("nor from across the yard", float(rec(_friend)["health"]) < 100.0, rec(_friend)["health"])

## One carries another who is down. The server says where both are.
# Last stand, from the skill tree: down, and still shooting with a pistol.
func _last_stand() -> void:
	var at := Places.stand([&"camp", 200.0, 60.0])
	put(_owner, at)
	put(_friend, at + Vector3(2.5, 0, 0))
	await ticks(6)
	var made: Array[CharacterBody3D] = []
	for i in 3:
		var id: int = 990001 + i
		var zombie: CharacterBody3D = _server._make_zombie(id, _server.zone.to_global(at + Vector3(0, 0.1, 9 + i)), 0, false, 0)
		zombie.set_physics_process(false)
		_server._zombies[id] = zombie
		made.append(zombie)
	var hit := func(which: int) -> bool:
		_friend.say("ow_hits", {"h": [[990001 + which, 30.0, 0]]})
		await ticks(8)
		return not is_instance_valid(made[which]) or made[which].dead
	_server._put_down(rec(_friend))
	_friend.state = {"w": "glock", "dn": true}
	await ticks(8)
	ok("who is down hits nobody", not await hit.call(0))
	_friend.state = {"w": "m4", "dn": true, "ls": true, "mt": "prone", "mw": 1.0}
	await ticks(8)
	ok("nor with a rifle", not await hit.call(0))
	_friend.state = {"w": "glock", "dn": true, "ls": true, "mt": "prone", "mw": 1.0}
	await ticks(8)
	ok("in a last stand their pistol does", await hit.call(1))
	var row: Dictionary = _owner.row_of(_friend.id)
	ok("and the others are shown it", row.get("dn", false) and row.get("ls", false) == true and row.get("mt", "") == "prone" and row.get("w", "") == "glock", row)
	_owner.say("reviving", {"id": _friend.id})
	await ticks(60 * 5)
	ok("they can be helped up all the same", not rec(_friend)["downed"], rec(_friend)["health"])
	put(_friend, at + Vector3(300, 0, 0))
	await ticks(6)
	_friend.state = {"w": "glock"}
	await ticks(8)
	_server._put_down(rec(_friend))
	await ticks(18)
	_friend.state = {"w": "glock", "dn": true, "ls": true, "mt": "prone", "mw": 1.0}
	await ticks(60)
	ok("with nobody near there are ten seconds", rec(_friend)["down_left"] > 8.0 and rec(_friend)["down_left"] <= 10.0, rec(_friend)["down_left"])
	_friend.say("ow_hits", {"h": [[990003, 30.0, 0]]})
	await ticks(8)
	ok("and a kill gets them up", not rec(_friend)["downed"] and not _owner.row_of(_friend.id).get("dn", true), rec(_friend)["down_left"])
	_server._put_down(rec(_friend))
	await ticks(56)
	ok("but not twice in a row", rec(_friend)["down_left"] <= 5.0, rec(_friend)["down_left"])
	put(_friend, at + Vector3(2.5, 0, 0))
	rec(_friend)["rise_ok"] = 0
	_friend.say("rise", {})
	await ticks(8)
	ok("nobody rises by themselves while a friend is near", rec(_friend)["downed"])
	put(_friend, at + Vector3(300, 0, 0))
	await ticks(8)
	_friend.say("rise", {})
	await ticks(8)
	ok("a holdout's kill, which the server does not see, counts too", not rec(_friend)["downed"])
	put(_friend, at + Vector3(2.5, 0, 0))
	await ticks(8)
	_friend.state = {"un": 0.5}
	await ticks(8)
	ok("the infected of the server know how well somebody hides", is_equal_approx(rec(_friend)["body"].get_meta(&"unseen", 1.0), 0.5))
	_friend.state = {}
	for i in 3:
		_server._zombies.erase(990001 + i)
		if is_instance_valid(made[i]):
			made[i].queue_free()
	await ticks(4)


func _lift() -> void:
	var at := Places.stand([&"camp", 200.0, 60.0])
	put(_owner, at)
	put(_friend, at + Vector3(1.5, 0, 0))
	put(_stranger, at + Vector3(20, 0, 0))
	await ticks(6)
	_owner.say("lift", {"id": _friend.id})
	await ticks(8)
	ok("nobody is picked up who stands", int(rec(_owner).get("lifting", 0)) == 0)
	_server._put_down(rec(_friend))
	_stranger.say("lift", {"id": _friend.id})
	await ticks(8)
	ok("nor from far away", int(rec(_stranger).get("lifting", 0)) == 0)
	_owner.say("lift", {"id": _friend.id})
	_stranger.say("lift", {"id": "x"})
	await ticks(10)
	ok("who is down can be, and everybody is told", int(_stranger.row_of(_owner.id).get("lf", 0)) == _friend.id and int(_owner.you.get("lf", 0)) == _friend.id, _stranger.row_of(_owner.id))
	var left: float = rec(_friend)["down_left"]
	for i in 60:
		_owner.at = _owner.at + _server.zone.global_basis * Vector3(0.05, 0, 0)
		await ticks(1)
	ok("they come along, wherever they say they are", rec(_friend)["body"].global_position.distance_to(rec(_owner)["body"].global_position) < 0.3 and WorldNet.vec3(_stranger.row_of(_friend.id)["p"]).distance_to(_owner.at) < 0.8, _stranger.row_of(_friend.id).get("p"))
	var bled: float = left - float(rec(_friend)["down_left"])
	ok("and bleed half as fast", bled > 0.3 and bled < 0.7, bled)
	_owner.say("lift", {"id": 0})
	await ticks(8)
	ok("set down, they lie there", int(rec(_friend).get("lifted_by", 0)) == 0 and rec(_friend)["body"].global_position.distance_to(_owner.at) < 0.3)
	_friend.at = rec(_friend)["body"].global_position
	_owner.say("reviving", {"id": _friend.id})
	await ticks(60 * 5)
	ok("and can be helped up", not rec(_friend)["downed"], rec(_friend)["health"])
	_server._put_down(rec(_friend))
	_owner.say("lift", {"id": _friend.id})
	await ticks(8)
	_server._put_down(rec(_owner))
	await ticks(8)
	ok("a carrier who goes down lets go", int(rec(_owner)["lifting"]) == 0 and int(rec(_friend)["lifted_by"]) == 0)
	_stand(_owner)
	_stand(_friend)


## The seats of a pickup, asked for by number, and the gun in its bed.
func _guns() -> void:
	const ID := "town_hub"
	var row: Dictionary = _server._buggies[ID]
	var at := WorldNet.vec3(row["state"]["p"])
	at = _server.zone.to_local(at)
	put(_owner, at + Vector3(2, 0.3, 0))
	put(_friend, at + Vector3(-2, 0.3, 0))
	put(_stranger, at + Vector3(20, 0, 0))
	await ticks(6)
	var seats := func() -> Array: return (_server._buggies[ID]["state"]["o"] as Array).map(func(who: Variant) -> int: return int(who))
	var ask := func(who: Guest, wish: String, words := {}) -> void: who.say("vehicle_ask", {"t": "vehicle_ask", "id": ID, "do": wish}.merged(words))
	ask.call(_owner, "sit", {"seat": 1})
	await ticks(8)
	ok("alone, one can sit down beside the wheel", seats.call() == [0, _owner.id], seats.call())
	ask.call(_stranger, "sit", {"seat": 0})
	await ticks(8)
	ok("nobody gets in from far away", seats.call() == [0, _owner.id], seats.call())
	ask.call(_owner, "sit", {"seat": 0})
	await ticks(8)
	ok("and go across to it", seats.call() == [_owner.id, 0], seats.call())
	ask.call(_friend, "sit", {"seat": 0})
	await ticks(8)
	ok("a taken seat stays theirs", seats.call() == [_owner.id, 0], seats.call())
	ask.call(_friend, "sit")
	await ticks(8)
	ok("an older game still gets the free one", seats.call() == [_owner.id, _friend.id], seats.call())
	ask.call(_friend, "sit", {"seat": "0"})
	ask.call(_friend, "sit", {"seat": -1})
	ask.call(_owner, "sit", {"seat": 1})
	await ticks(8)
	ok("nobody is pushed out", seats.call() == [_owner.id, _friend.id], seats.call())
	_friend.state = {"mg": [1.2, 0.1, 0.0]}
	await ticks(10)
	ok("everybody hears where the gun points", _stranger.row_of(_friend.id).get("mg") == [1.2, 0.1, 0.0], _stranger.row_of(_friend.id))
	ok("and its rounds count as a heavy gun's", _server._gun_of(rec(_friend)) == "cal50", _server._gun_of(rec(_friend)))
	ask.call(_friend, "leave")
	await ticks(8)
	ok("on foot that is worth nothing", _server._gun_of(rec(_friend)) == "", _server._gun_of(rec(_friend)))
	_friend.state = {}
	ask.call(_owner, "leave")
	await ticks(8)
	ok("both are out again", seats.call() == [0, 0], seats.call())
	# Duct tape, a strip at a time.
	const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
	var state: Dictionary = row["state"]
	var hurt := func() -> int: return (int(state.get("x", 0)) & Sync.DAMAGE) >> Sync.DAMAGE_SHIFT
	state["t"] = 5
	state["x"] = (int(state.get("x", 0)) & ~Sync.DAMAGE) | (6 << Sync.DAMAGE_SHIFT)
	ask.call(_stranger, "tape")
	await ticks(8)
	ok("nobody tapes from afar", int(state.get("t", 0)) == 5)
	ask.call(_owner, "tape")
	await ticks(8)
	ok("a strip for one tire, which is known to be taped", int(state.get("t", 0)) == 4 | 16 and hurt.call() == 6, [state.get("t"), hurt.call()])
	ask.call(_owner, "tape")
	await ticks(8)
	ok("the next for the other", int(state.get("t", 0)) == 80 and hurt.call() == 6, [state.get("t"), hurt.call()])
	ask.call(_owner, "tape")
	await ticks(8)
	ok("then it goes round the tank", hurt.call() < 6, hurt.call())
	for i in 4:
		ask.call(_owner, "tape")
		await ticks(8)
	ok("which stays far from mended", hurt.call() == 4, hurt.call())
	state["x"] = int(state["x"]) & ~Sync.DAMAGE


## Two who take the same pod at once are given different places to step out to.
func _pods() -> void:
	var riders: Array[Guest] = [_friend, _stranger]
	for rider in riders:
		put(rider, Pods.bay_of(2, true) * Vector3(0.6, 0.1, -0.4))
	await ticks(6)
	for rider in riders:
		rider.say("ow_transit", {"to": "town_center"})
	await ticks(12)
	var seats := riders.map(func(rider: Guest) -> int:
		var told := rider.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_transit")
		return int(told[0].get("seat", -1)) if not told.is_empty() else -1)
	ok("two riders step out side by side", seats[0] >= 0 and seats[1] >= 0 and seats[0] != seats[1], seats)


func _wake(guest: Guest, there: Callable, words: String) -> void:
	var who := rec(guest)
	who["health"] = 0.0
	who["downed"] = true
	who["down_left"] = 5.0
	guest.say("ow_home", {"kind": "bunk", "i": _owner.id, "of": 3})
	await ticks(12)
	who["down_left"] = 0.05
	await ticks(20)
	ok(words, not who["downed"] and there.call(_server.zone.to_local(who["body"].global_position)))


func _kits() -> void:
	var at := Places.stand([&"camp", 200.0, 60.0])
	var kit := {"weapons": [{"kind": "ak", "rarity": 2, "mag": 11, "reserve": 40}], "bandages": 3}
	var row := {"id": "kqa_1", "uid": _owner.uid(), "owner": "Ann", "mates": [_friend.uid()], "p": WorldNet.pack_vec3(at), "age": 30, "kit": kit}
	put(_owner, at)
	put(_friend, at + Vector3(60, 0, 0))
	put(_stranger, at + Vector3(1, 0, 0))
	_owner.say("ow_pack", {"do": "drop", "row": row})
	await ticks(12)
	var seen := _stranger.heard("ow_pack", "drop")
	ok("everybody hears of a dropped kit, but not what is in it", seen.size() == 1 and not seen[0]["row"].has("kit") and _friend.heard("ow_pack", "drop").size() == 1)
	_stranger.say("ow_pack", {"do": "take", "id": "kqa_1"})
	_friend.say("ow_pack", {"do": "take", "id": "kqa_1"})
	await ticks(12)
	ok("a stranger has to wait their ten minutes", _stranger.heard("ow_pack", "no").size() == 1 and _stranger.heard("ow_pack", "no")[0]["why"] == "locked")
	ok("and a friend has to be there", _friend.heard("ow_pack", "no").size() == 1 and _friend.heard("ow_pack", "no")[0]["why"] == "far")
	put(_friend, at + Vector3(0, 0, 1))
	_friend.say("ow_pack", {"do": "take", "id": "kqa_1"})
	await ticks(6)
	_owner.say("ow_pack", {"do": "take", "id": "kqa_1"})
	await ticks(12)
	var got := _friend.heard("ow_pack", "got")
	ok("then the friend gets it, all of it", got.size() == 1 and int(got[0]["kit"]["weapons"][0]["mag"]) == 11 and int(got[0]["kit"]["bandages"]) == 3)
	ok("and only the friend", _owner.heard("ow_pack", "got").is_empty() and _owner.heard("ow_pack", "no")[0]["why"] == "gone")
	ok("everybody hears that it is gone", _stranger.heard("ow_pack", "gone").size() == 1 and _owner.heard("ow_pack", "gone").size() == 1)
	_owner.say("ow_pack", {"do": "drop", "row": row})
	await ticks(12)
	ok("the same kit cannot come back", _owner.heard("ow_pack", "gone").size() == 2 and _stranger.heard("ow_pack", "drop").size() == 1)
	row["id"] = "kqa_2"
	row["age"] = 700
	_owner.say("ow_pack", {"do": "drop", "row": row})
	await ticks(12)
	_stranger.say("ow_pack", {"do": "take", "id": "kqa_2"})
	await ticks(12)
	ok("after ten minutes anybody may have it", _stranger.heard("ow_pack", "got").size() == 1)


## A whole raid for two: everybody hears how it stands, and its infected are the world's own.
## Thrown things, and boats. Neither is steered by the server, which passes them on.
func _air() -> void:
	const Air := preload("res://scripts/coop/shared_air.gd")
	const Throws := preload("res://scripts/coop/shared_throws.gd")
	var at: Vector3 = Vector3(40, 0, 600)
	at.y = _server.zone.height_at(at.x, at.z)
	put(_owner, at)
	put(_friend, at + Vector3(12, 0, 0))
	put(_stranger, at + Vector3(700, 0, 0))
	await ticks(40)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.log.clear()
	var here: Vector3 = _server.zone.to_global(at)
	_owner.say(Air.OP, {"c": [1.4, 0.2, 0.1], "d": [here.x + 20.0, here.y + 9.0, here.z, 1.0, -0.3]})
	await ticks(12)
	var heard := _friend.log.filter(func(word: Dictionary) -> bool: return word["op"] == Air.OP)
	ok("a friend near by is told of a parachute and a drone", heard.size() == 1 and heard[0]["id"] == _owner.id and heard[0]["c"] == [1.0, 0.2, 0.1] and heard[0]["d"].size() == 5, heard)
	ok("somebody far off is not", not _stranger.log.any(func(word: Dictionary) -> bool: return word["op"] == Air.OP))
	_friend.log.clear()
	_owner.say(Air.OP, {"d": [here.x + 900.0, here.y, here.z, 1.0, 0.0]})
	_owner.say(Air.OP, {"c": ["x", 1], "d": {}})
	_owner.say(Air.OP, {"sure": true})
	await ticks(12)
	heard = _friend.log.filter(func(word: Dictionary) -> bool: return word["op"] == Air.OP)
	ok("nothing is flown a kilometre off, and the end is told", heard.size() == 3 and heard.all(func(word: Dictionary) -> bool: return not word.has("c") and not word.has("d")), heard)
	_friend.log.clear()
	for i in 80:
		_owner.say(Air.OP, {"c": [1.0, 0.0, 0.0]})
	await ticks(12)
	ok("and nobody floods the others with it", _friend.log.size() <= 26, _friend.log.size())
	_friend.log.clear()
	_owner.say(Throws.OP, {"w": Throws.What.CAN, "n": 3, "p": WorldNet.pack_vec3(here + Vector3.UP), "v": [6.0, 2.0, 0.0]})
	await ticks(12)
	heard = _friend.log.filter(func(word: Dictionary) -> bool: return word["op"] == Throws.OP)
	ok("a thrown can is told too", heard.size() == 1 and int(heard[0]["w"]) == Throws.What.CAN, heard)


func _lure() -> void:
	var at: Vector3 = Vector3(40, 0, 600)
	at.y = _server.zone.height_at(at.x, at.z)
	put(_owner, at)
	put(_friend, at + Vector3(12, 0, 0))
	put(_stranger, at + Vector3(500, 0, 0))
	await ticks(40)
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	var there: Vector3 = at + Vector3(20, 0, 0)
	var place := [there.x, there.y, there.z]
	var ear: Vector3 = _server.zone.to_global(there + Vector3(15, 0, 0))
	_owner.say("ow_noise", {"k": WorldStimuli.Kind.DECOY, "p": place, "r": 40.0, "s": 5.0, "n": 0})
	await ticks(12)
	var heard := WorldStimuli.strongest(ear)
	ok("the infected of the world hear a thrown decoy", heard != null and heard.kind == WorldStimuli.Kind.DECOY and _server.zone.to_local(heard.position).distance_to(there) < 0.5)
	WorldStimuli._sounds.clear()
	_owner.say("ow_noise", {"k": WorldStimuli.Kind.FLARE, "p": place, "r": 900.0, "s": 900.0, "n": 77})
	await ticks(12)
	heard = WorldStimuli.strongest(ear)
	ok("and see a flare burn, no further than one shines", heard != null and heard.kind == WorldStimuli.Kind.FLARE and heard.radius <= 60.0 and heard.until - WorldStimuli.now() <= 45.0)
	WorldStimuli._lures.clear()
	_stranger.say("ow_noise", {"k": WorldStimuli.Kind.DECOY, "p": place, "r": 40.0, "s": 5.0, "n": 0})
	_owner.say("ow_noise", {"k": WorldStimuli.Kind.GUNSHOT, "p": place, "r": 200.0, "s": 5.0, "n": 0})
	_owner.say("ow_noise", {"k": "x", "p": [1], "r": {}, "s": null, "n": []})
	_owner.say("ow_noise", {"k": WorldStimuli.Kind.DECOY, "p": [there.x, "y", there.z], "r": 40.0, "s": 5.0, "n": 0})
	await ticks(12)
	ok("nobody makes noise far away, or shots by word alone, or nonsense", WorldStimuli._sounds.is_empty() and WorldStimuli._lures.is_empty(), [WorldStimuli._sounds.size(), WorldStimuli._lures.size()])
	for id in [6, 12, 6]:
		_owner.say("ow_noise", {"k": WorldStimuli.Kind.FLARE, "p": place, "r": 60.0, "s": 40.0, "n": id})
	await ticks(12)
	ok("two flares of one player are two", WorldStimuli._lures.size() == 2, WorldStimuli._lures.size())
	for i in 30:
		_owner.say("ow_noise", {"k": WorldStimuli.Kind.FLARE, "p": place, "r": 60.0, "s": 40.0, "n": i + 1})
	await ticks(20)
	ok("and nobody lights more than a few at once", WorldStimuli._lures.size() <= 6, WorldStimuli._lures.size())
	_server.noise.forget(_owner.id)
	ok("with whoever leaves their lights go too", WorldStimuli._lures.is_empty(), WorldStimuli._lures.size())
	WorldStimuli._lures.clear()
	# One that has nobody about goes for a flare that another machine says is burning.
	put(_friend, at + Vector3(500, 0, 60))
	put(_owner, there + Vector3(-34, 0, 0))
	await ticks(90)
	var one: CharacterBody3D = _server.raise_held(there + Vector3(16, 0.3, 0), _server.Zombie.Kind.WALKER, 0)
	await ticks(60)
	var before: float = _server.zone.to_local(one.global_position).distance_to(there)
	_owner.say("ow_noise", {"k": WorldStimuli.Kind.FLARE, "p": place, "r": 60.0, "s": 30.0, "n": 5})
	await ticks(420)
	var after: float = _server.zone.to_local(one.global_position).distance_to(there)
	ok("and an infected walks up to it", after < before - 5.0, [snappedf(before, 0.1), snappedf(after, 0.1)])
	_server._zombies.erase(one.arena_id)
	one.queue_free()
	WorldStimuli._lures.clear()
	put(_owner, at)
	put(_friend, at + Vector3(12, 0, 0))
	await ticks(30)
	var hand: Vector3 = _server.zone.to_global(at) + Vector3.UP * 1.5
	_owner.say("ow_flare", {"p": WorldNet.pack_vec3(hand), "v": [0, 3, 400]})
	_owner.say("ow_flare", {"p": WorldNet.pack_vec3(hand), "v": [0, 3, 9]})
	await ticks(12)
	var flares := _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_flare")
	ok("a friend sees one flare fly, at a speed an arm can throw", flares.size() == 1 and int(flares[0]["id"]) == _owner.id and WorldNet.vec3(flares[0]["v"]).length() < 25.1, flares)
	# Grenades, bottles, charges and wires, and the grass they set alight.
	_friend.log.clear()
	_owner.log.clear()
	put(_stranger, at + Vector3(700, 0, 0))
	await ticks(12)
	var throw := {"w": 0, "n": 7, "p": WorldNet.pack_vec3(hand), "v": [0, 3, 400]}
	_owner.say("ow_throw", throw)
	_owner.say("ow_throw", throw.merged({"p": WorldNet.pack_vec3(hand + Vector3(30, 0, 0))}, true))
	_owner.say("ow_throw", throw.merged({"w": 4, "p": WorldNet.pack_vec3(hand + Vector3(30, 0, 0))}, true))
	_owner.say("ow_throw", throw.merged({"w": 99}, true))
	_owner.say("ow_throw", throw.merged({"v": "far"}, true))
	_owner.say("ow_throw", {})
	var square := [roundi(at.x / _server.FireSquare.SIZE), roundi(at.z / _server.FireSquare.SIZE), at.y, 900.0, 1.0]
	_owner.say("ow_fires", {"c": [square, [9000, 0, 0.0, 5.0, 1.0], "x"]})
	_owner.say("ow_fires", {"c": "all"})
	await ticks(20)
	var throws := _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_throw")
	ok("they see a grenade leave the hand and where it went off, and nothing that no arm can do", throws.size() == 2 and int(throws[0]["w"]) == 0 and int(throws[1]["w"]) == 4 and int(throws[0]["id"]) == _owner.id and WorldNet.vec3(throws[0]["v"]).length() < 34.1, throws)
	var fires := _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_fires")
	ok("and the grass burn that is near, no longer than grass burns", fires.size() == 1 and fires[0]["c"].size() == 1 and float(fires[0]["c"][0][3]) <= 40.0, fires)
	ok("whoever threw it hears nothing back, and nobody far away does", (_owner.log + _stranger.log).all(func(data: Dictionary) -> bool: return data["op"] not in ["ow_throw", "ow_fires"]), _owner.log)
	# Smoke stands in the world of the server too, where its infected look for people.
	await ticks(60)
	WorldStimuli.reset()
	var can := throw.merged({"w": 12, "n": 8}, true)
	_owner.say("ow_throw", can)
	_owner.say("ow_throw", can.merged({"w": 13}, true))
	await ticks(20)
	WorldStimuli.skip(3.0)
	var side := Vector3(9, 0, 0)
	ok("a friend and the infected of the world get the smoke", _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_throw" and int(data["w"]) in [12, 13]).size() == 2 and WorldStimuli.in_smoke(hand - side, hand + side))
	WorldStimuli.reset()
	await ticks(60)
	_friend.log.clear()
	for i in 60:
		_owner.say("ow_throw", throw)
	await ticks(20)
	throws = _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_throw")
	ok("sixty at once do not come through", throws.size() < 24, throws.size())


func _boats_of(guest: Guest) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_boat")


func _sea() -> void:
	const Desk := preload("res://scripts/water/boat_desk.gd")
	var berth: Array = Desk.Waters.BERTHS[0]
	var id: String = berth[0]
	var spot: Vector2 = _server.boats.home_of(id)
	var at := Vector3(spot.x, 0.5, spot.y)
	var state := {"p": [at.x, at.z], "y": 0.5, "l": [3.0, 0.0], "r": 0.0, "th": 1.0, "st": 0.0, "e": 1, "f": 80.0, "lit": 0}
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at)
		guest.log.clear()
	await ticks(30)
	put(_stranger, at + Vector3(60, 0, 0))
	_stranger.say("ow_boat", {"b": id, "s": 0, "at": state.merged({"p": [at.x + 60, at.z]}, true)})
	await ticks(12)
	ok("nobody gets into a boat that lies somewhere else", _server.boats.rows.is_empty())
	put(_stranger, at)
	_owner.say("ow_boat", {"b": id, "s": 0, "at": state})
	await ticks(12)
	ok("everybody sees who steers a boat, and where", _boats_of(_friend).size() == 1 and int(_boats_of(_friend)[0]["id"]) == _owner.id and is_equal_approx(_boats_of(_friend)[0]["at"]["p"][0], at.x), _boats_of(_friend))
	ok("but not whoever steers it", _boats_of(_owner).is_empty())
	_friend.say("ow_boat", {"b": id, "s": 1})
	await ticks(12)
	ok("a friend sits in front", _server.boats.carries(_friend.id) and _server.boats.rows[id]["seats"] == [_owner.id, _friend.id], _server.boats.rows[id]["seats"])
	var later := maxi(_owner.id, _stranger.id)
	if later == _stranger.id:
		_stranger.say("ow_boat", {"b": id, "s": 0, "at": state})
		await ticks(12)
		ok("nobody takes the helm out of somebody's hand", _server.boats.rows[id]["seats"][0] == _owner.id)
	_owner.log.clear()
	for bad: Dictionary in [{"b": "no_such", "s": 0, "at": state}, {"b": id, "s": 7}, {"b": id, "s": 0, "at": state.merged({"p": [0, 0]}, true)}, {"b": id, "s": 0, "at": state.merged({"y": "north"}, true)}, {"b": 4, "s": []}]:
		_friend.say("ow_boat", bad)
		await ticks(6)
	ok("nonsense about boats goes nowhere", _boats_of(_owner).is_empty() and _server.boats.rows.size() == 1, _boats_of(_owner))
	_owner.say("ow_boat", {"b": id, "s": -2, "at": state})
	_friend.say("ow_boat", {"b": id, "s": -2})
	await ticks(12)
	ok("and left behind it lies still", _server.boats.rows[id]["seats"] == [0, 0] and _server.boats.rows[id]["at"]["l"] == [0.0, 0.0], _server.boats.rows[id])
	var told: Array = _server.boats.rows_for_newcomer()
	ok("whoever comes later is told where it lies", told.size() == 1 and told[0]["b"] == id and told[0]["s"] == -1)
	_server.boats.rows[id]["alone"] = 1e6
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(0, 0, -600))
	await ticks(90)
	ok("left for long, it is back at its mooring", _server.boats.rows.is_empty() and _boats_of(_friend).any(func(data: Dictionary) -> bool: return data["s"] == -3))


## Doors and glass. Each game has its own, and the server passes on what became of them.
func _props() -> void:
	const Desk := preload("res://scripts/coop/prop_desk.gd")
	var at := Vector3(60, _server.zone.height_at(60, 600), 600)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at)
		guest.log.clear()
	await ticks(20)
	var spot := [at.x + 3.0, at.y, at.z]
	var heard := func(guest: Guest) -> Array: return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == Desk.OP).map(func(data: Dictionary) -> int: return int(data["s"]))
	_owner.say(Desk.OP, {"k": Desk.Kind.DOOR, "p": spot, "s": Desk.State.OPEN_OUT})
	_friend.say(Desk.OP, {"k": Desk.Kind.DOOR, "p": spot, "s": Desk.State.OPEN_OUT})
	await ticks(12)
	ok("a door that one opens is open for the others, once", heard.call(_stranger) == [Desk.State.OPEN_OUT] and heard.call(_owner).size() + heard.call(_friend).size() == 1, [heard.call(_owner), heard.call(_friend), heard.call(_stranger)])
	_friend.say(Desk.OP, {"k": Desk.Kind.DOOR, "p": spot, "s": Desk.State.WHOLE})
	_friend.say(Desk.OP, {"k": Desk.Kind.PANE, "p": spot, "s": Desk.State.BROKEN})
	await ticks(12)
	ok("shut again, and the window beside it broken", heard.call(_stranger) == [Desk.State.OPEN_OUT, Desk.State.WHOLE, Desk.State.BROKEN] and _told_at(spot) == 1, heard.call(_stranger))
	var told: Array = _server.props.packets(Time.get_ticks_msec() * 0.001)
	var panes: Array = told[0]["rows"].filter(func(row: Array) -> bool: return Vector2(row[1] - at.x, row[3] - at.z).length() < 6.0) if told.size() == 1 else []
	ok("whoever comes later hears of the window", panes.size() == 1 and panes[0][0] == Desk.Kind.PANE, told)
	_stranger.log.clear()
	put(_owner, at + Vector3(300, 0, 0))
	await ticks(6)
	_owner.say(Desk.OP, {"k": Desk.Kind.WALL, "p": spot, "s": Desk.State.BROKEN})
	for bad: Dictionary in [{"k": 99, "p": spot, "s": 3}, {"k": 2, "p": [1, 2], "s": 3}, {"k": 2, "p": spot, "s": 1}, {"k": "a", "p": spot, "s": []}, {"p": {}}]:
		_friend.say(Desk.OP, bad)
	await ticks(12)
	ok("nobody breaks what is far away, or nonsense", heard.call(_stranger).is_empty() and _told_at(spot) == 1, heard.call(_stranger))
	put(_stranger, at + Vector3(20, 0, 0))
	_server.doors._mend(Time.get_ticks_msec() * 0.001 + 299.0)
	ok("while somebody is near it stays broken", _told_at(spot) == 1)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(300, 0, 0))
	_server.doors._mend(Time.get_ticks_msec() * 0.001 + 299.0)
	ok("after five minutes, with nobody about, it is as good as new", _told_at(spot) == 0)
	await _door()


## What the server remembers as broken or open around there. Elsewhere its own infected break things too.
func _told_at(spot: Variant, near := 6.0) -> int:
	return _server.props.rows.values().filter(func(row: Array) -> bool: return Vector2(row[1].x - spot[0], row[1].z - spot[2]).length() < near).size()


## A shut door holds an infected up until it has beaten it down, and everybody sees that.
func _door() -> void:
	const Desk := preload("res://scripts/coop/prop_desk.gd")
	var pad: Dictionary = _server.zone.field.poi(&"desert_rose_motel")
	put(_friend, Vector3(pad["x"], pad["height"] + 0.2, pad["z"]))
	put(_owner, Vector3(pad["x"], pad["height"] + 0.2, pad["z"]))
	var hung: Array = []
	for i in 40:
		await ticks(15)
		hung = _server.doors.things.values().filter(func(thing: Node3D) -> bool: return thing is ServerDoors.Door and thing.pad == &"desert_rose_motel")
		if hung.size() > 1:
			break
	ok("the server hangs the doors of a place that somebody is in", hung.size() > 1, hung.size())
	if hung.is_empty():
		return
	var door: Node3D = hung[0]
	var inside: Vector3 = _server.zone.to_local(door.global_transform * Vector3(0, 0.1, -1.6))
	var outside: Vector3 = _server.zone.to_local(door.global_transform * Vector3(0, 0.1, 2.2))
	for guest: Guest in [_owner, _friend]:
		put(guest, inside)
		guest.log.clear()
	await ticks(60)
	var one: CharacterBody3D = _server.raise_held(outside, _server.Zombie.Kind.WALKER, 0)
	one.wits = null
	one.nav_map = RID()  # Straight on, not round by another way in.
	var knocks := func() -> Array: return _friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == Desk.OP).map(func(data: Dictionary) -> int: return int(data["s"]))
	for i in 60:
		await ticks(10)
		_server._by_id[_friend.id]["health"] = 100.0
		_server._by_id[_owner.id]["health"] = 100.0
		if knocks.call().size() >= 2:
			break
	ok("an infected beats at it, and everybody hears", knocks.call().size() >= 2 and knocks.call()[0] == Desk.KNOCK, [knocks.call(), one.global_position.distance_to(door.global_position)])
	ok("while it holds nobody comes through", door.to_local(one.global_position).z > 0.0 and door.state == ServerDoors.Door.State.SHUT, door.to_local(one.global_position))
	door.health = 5.0
	for i in 60:
		await ticks(10)
		if door.state == ServerDoors.Door.State.BROKEN:
			break
	await ticks(12)
	ok("then it gives way, for everybody", knocks.call().has(Desk.State.BROKEN) and _told_at(Desk.spot_of(door, _server.zone), 0.3) == 1, knocks.call())
	_server._zombies.erase(one.arena_id)
	one.queue_free()
	if hung.size() > 1:
		var other: Vector3 = _server.zone.to_local(hung[1].global_position)
		put(_owner, other)
		await ticks(30)
		_owner.say(Desk.OP, {"k": Desk.Kind.DOOR, "p": [other.x + 0.004, other.y, other.z - 0.004], "s": Desk.State.OPEN_IN})
		await ticks(12)
		ok("a door that a player opens stands open here too", hung[1].state == ServerDoors.Door.State.OPEN)
		_owner.say(Desk.OP, {"k": Desk.Kind.DOOR, "p": [other.x - 0.004, other.y, other.z + 0.004], "s": Desk.State.WHOLE})
		await ticks(12)
		ok("and shut", hung[1].state == ServerDoors.Door.State.SHUT and _told_at(Desk.spot_of(hung[1], _server.zone), 0.3) == 0, _server.props.rows.values())


func _grid() -> void:
	const Desk := preload("res://scripts/coop/grid_desk.gd")
	const Grid := preload("res://scripts/fire_grid/substation_grid_manager.gd")
	var desk: Desk = _server.grid
	var id: String = desk.stations.keys()[0]
	var at: Vector3 = desk.stations[id]["at"]
	var rows := func(guest: Guest) -> Array: return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == Desk.OP).map(func(data: Dictionary) -> Dictionary: return data["row"])
	ok("the server knows every substation", desk.stations.size() == Grid.sites_for(_server.zone.field).size() and desk.stations.size() > 2, desk.stations.keys())
	ok("and has word of all of them for whoever comes", desk.packets().size() == desk.stations.size())
	put(_owner, at + Vector3(4, 0.2, 0))
	put(_friend, at + Vector3(90, 0.2, 0))
	put(_stranger, at + Vector3(900, 0.2, 0))
	await ticks(30)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.log.clear()
	var worn := Desk._whole()
	worn[0] = 20
	_owner.say(Desk.OP, {"row": {"id": id, "on": false, "why": "breaker", "hp": Desk._whole()}})
	await ticks(40)
	ok("a lever that one throws is thrown for all", not desk.stations[id]["on"] and rows.call(_friend).size() == 1 and rows.call(_friend)[0]["on"] == false and rows.call(_stranger).size() == 1, rows.call(_friend))
	ok("but not told back", rows.call(_owner).is_empty())
	_friend.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": Desk._whole()}})
	await ticks(40)
	# Two shoot at it from there while it is off.
	_friend.say(Desk.OP, {"row": {"id": id, "on": false, "why": "breaker", "hp": [70, 100, 100]}})
	await ticks(10)
	_owner.log.clear()
	_owner.say(Desk.OP, {"row": {"id": id, "on": false, "why": "breaker", "hp": [100, 60, 100]}})
	await ticks(10)
	ok("what two do to its coils adds up, and both hear", desk.stations[id]["hp"] == [70, 60, 100] and rows.call(_owner).size() == 1 and int(rows.call(_owner)[0]["hp"][0]) == 70, desk.stations[id]["hp"])
	ok("nobody throws it from ninety metres off, and hears how it is", not desk.stations[id]["on"] and rows.call(_friend).size() >= 2 and rows.call(_friend)[-1]["on"] == false, rows.call(_friend))
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": Desk._whole()}})
	await ticks(40)
	_friend.say(Desk.OP, {"row": {"id": id, "on": false, "why": "coils", "hp": worn}})
	await ticks(40)
	ok("coils are shot from there", not desk.stations[id]["on"] and int(desk.stations[id]["hp"][0]) == 20, desk.stations[id])
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": worn}})
	await ticks(40)
	ok("and that takes a repair", not desk.stations[id]["on"])
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": Desk._whole()}})
	await ticks(40)
	ok("which brings the light back", desk.stations[id]["on"])
	_owner.log.clear()
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": [20, 100, 100]}})
	await ticks(10)
	var ran: bool = desk.stations[id]["on"]
	_friend.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": [100, 20, 100]}})
	await ticks(10)
	ok("two who shoot at different coils bring it down together", ran and not desk.stations[id]["on"] and desk.stations[id]["why"] == "coils" and rows.call(_owner)[-1]["on"] == false and rows.call(_friend)[-1]["on"] == false, desk.stations[id])
	await ticks(40)
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": Desk._whole()}})
	await ticks(40)
	var bolt := {"id": id, "on": false, "why": "lightning", "hp": worn}
	_stranger.say(Desk.OP, {"row": bolt})
	await ticks(40)
	var struck: bool = not desk.stations[id]["on"]
	_owner.say(Desk.OP, {"row": {"id": id, "on": true, "why": "", "hp": Desk._whole()}})
	await ticks(40)
	_owner.say(Desk.OP, {"row": bolt})
	await ticks(40)
	ok("lightning strikes one, but not again at once", struck and desk.stations[id]["on"])
	_stranger.say(Desk.OP, {"row": {"id": "nowhere", "on": false, "hp": []}})
	_owner.say(Desk.OP, {"row": {"id": id, "on": false, "hp": ["x"]}})
	_owner.say(Desk.OP, {"row": 4})
	await ticks(20)
	ok("nonsense changes nothing", desk.stations[id]["on"])
	_owner.say(Desk.OP, {"row": {"id": id, "on": false, "why": "breaker", "hp": Desk._whole()}})
	await ticks(40)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(900, 0.2, 0))
	desk.stations[id]["alone"] = Desk.DARK_FOR
	_stranger.log.clear()
	await ticks(40)
	ok("long after everybody left it is on again, for all", desk.stations[id]["on"] and rows.call(_stranger).any(func(row: Dictionary) -> bool: return row["id"] == id and row["on"]), rows.call(_stranger))


## A wooden fence that somebody breaks is down for all.
func _fences() -> void:
	const Props := preload("res://scripts/coop/prop_desk.gd")
	for k in 400:
		if _server.doors._grounding.is_empty() and _server.doors._wanted.is_empty():
			break
		await ticks(6)
	var fences: Array = _server.doors._fences
	ok("every wooden fence stands on the server", not fences.is_empty() and fences.all(func(fence: Node3D) -> bool: return fence.grounded), fences.size())
	var other: Node3D = fences.filter(func(each: Node3D) -> bool: return not each.broken and not each.name.begins_with("WoodBarrier"))[0]
	put(_owner, other.spot + Vector3(1, 0.3, 0))
	await ticks(12)
	_owner.say(Props.OP, {"k": Props.Kind.FENCE, "p": [other.spot.x + 0.1, other.spot.y + 0.4, other.spot.z], "s": Props.State.BROKEN})
	await ticks(12)
	ok("one that a player breaks is down here too, though theirs stands a little higher", other.broken)


## The buildings outside the towns, which the server builds for itself.
func _said(guest: Guest, op: String) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == op)


## Planks in a doorway: the infected have to beat them down, and everybody hears of each board.
func _siege() -> void:
	const Desk := preload("res://scripts/coop/siege_desk.gd")
	const Soft := preload("res://scripts/siege_tactics/soft_walls.gd")
	var siege: Node3D = _server.siege
	var house: Node3D = _server.solids.houses[0]
	var zone: Node3D = _server.zone
	# The doorway in the wall between its two rooms.
	var spot: Vector3 = zone.to_local(house.to_global(Vector3(1.15, house.FLOOR, 0.15)))
	for guest: Guest in [_owner, _friend]:
		put(guest, zone.to_local(house.to_global(Vector3(1.15, 0.3, -2.0))))
		guest.log.clear()
	await ticks(20)
	var words := {"w": Desk.What.PUT, "n": 1, "k": Desk.Piece.PLANKS, "p": [spot.x, spot.y, spot.z], "y": house.global_rotation.y, "s": [1.1, 2.1]}
	_owner.say(Desk.OP, words)
	await ticks(12)
	ok("planks that a player nails up stand on the server", siege.standing.size() == 1 and siege.desk.rows.size() == 1)
	ok("and the friend is told", _said(_friend, Desk.OP).size() == 1 and int(_said(_friend, Desk.OP)[0]["o"]) == _owner.id, _said(_friend, Desk.OP))
	if siege.standing.is_empty():
		return
	var wall: Node3D = siege.standing.values()[0]
	_friend.say(Desk.OP, {"w": Desk.What.GONE, "n": 1, "o": _owner.id, "i": Desk.Why.TAKEN})
	_owner.say(Desk.OP, words.merged({"n": 2, "p": [spot.x + 200.0, spot.y, spot.z]}, true))
	_owner.say(Desk.OP, words.merged({"n": 3, "p": "here"}, true))
	await ticks(12)
	ok("nobody takes down another's by hand, builds far off or talks nonsense", siege.standing.size() == 1)
	var one: CharacterBody3D = _server.raise_held(zone.to_local(house.to_global(Vector3(1.15, 0.3, 2.2))), _server.Zombie.Kind.WALKER, 0)
	one.wits = null
	one.nav_map = RID()
	var held := true
	for i in 220:
		await ticks(6)
		for guest: Guest in [_owner, _friend]:
			_server._by_id[guest.id]["health"] = 100.0
		if not is_instance_valid(wall) or wall.gone:
			break
		held = held and house.to_local(one.global_position).z > 0.0
	ok("an infected stays behind them until they give way", held and (not is_instance_valid(wall) or wall.gone), house.to_local(one.global_position))
	await ticks(12)
	var heard: Array = _said(_friend, Desk.OP).map(func(data: Dictionary) -> int: return int(data["w"]))
	ok("everybody hears of every board", heard.count(Desk.What.BOARD) == 3 and heard[-1] == Desk.What.GONE and siege.desk.rows.is_empty(), heard)
	_server._zombies.erase(one.arena_id)
	one.queue_free()
	# A charge on the wall beside it.
	var on: Vector3 = zone.to_local(house.to_global(Vector3(3.6, 1.2, 0.15)))
	var soft := Soft.find(siege, zone.to_global(on))
	var there := soft != null
	_owner.say(Desk.OP, {"w": Desk.What.PUT, "n": 4, "k": Desk.Piece.CHARGE, "p": [on.x, on.y, on.z], "y": 0.0, "s": [1, 1]})
	_owner.say(Desk.OP, {"w": Desk.What.BLAST, "n": 4, "p": [on.x, on.y, on.z], "v": [0, 0, 1], "r": 1, "h": true})
	_owner.say(Desk.OP, {"w": Desk.What.PUT, "n": 5, "k": Desk.Piece.STEEL, "p": [spot.x, spot.y, spot.z], "y": 0.0, "s": [2, 3]})
	await ticks(12)
	ok("a charge opens the same wall on the server", there and not is_instance_valid(soft) and siege.desk.holes.size() == 1)
	var late := Guest.new("late")
	late.open(_server.port)
	for i in 240:
		await ticks(1)
		late.link.poll()
		if late.id > 0:
			break
	late.at = zone.to_global(spot)
	for i in 30:
		await ticks(3)
		late.link.poll()
		late.pose()
	var all: Array = _said(late, Desk.ALL)
	ok("whoever comes later is told of both", all.size() == 2 and all[0]["rows"].size() == 1 and all[1]["holes"].size() == 1, all)
	_server._forget_player(rec(_owner))
	await ticks(12)
	ok("what a player put up goes when they leave", siege.desk.rows.is_empty() and siege.standing.is_empty())
	late.close()


func _solids() -> void:
	const Desk := preload("res://scripts/coop/prop_desk.gd")
	var made: Node3D = _server.solids
	ok("every stop along the roads stands on the server", made.stops.stops.size() == made.stops.plan.stops.size() and made.stops.stops.all(func(stop: Dictionary) -> bool: return not stop["bodies"].is_empty()), made.stops.stops.size())
	ok("the town houses and the wrecks too", made.houses.size() == 6 and made.wrecks.get_child_count() > 40, [made.houses.size(), made.wrecks.get_child_count()])
	ok("it draws nothing", made.stops.find_children("*", "MultiMeshInstance3D", true, false).is_empty())
	var house: Node3D = made.houses[0]
	var walls: Array = _server.doors.things.values().filter(func(thing: Node3D) -> bool: return thing.has_method(&"solid") and "breached" in thing)
	ok("three walls of each can be blown open", walls.size() == 18, walls.size())
	for guest: Guest in [_owner, _friend]:
		put(guest, _server.zone.to_local(house.to_global(Vector3(-2.6, 0.3, 0.8))))
		guest.log.clear()
	await ticks(30)
	# Straight on at somebody inside, from beyond a wall without a window that is low enough.
	var one: CharacterBody3D = _server.raise_held(_server.zone.to_local(house.to_global(Vector3(-9.0, 0.3, 2.0))), _server.Zombie.Kind.WALKER, 0)
	one.wits = null
	one.nav_map = RID()
	var deepest := -INF
	var in_wall := false
	for i in 80:
		await ticks(6)
		for guest: Guest in [_owner, _friend]:
			_server._by_id[guest.id]["health"] = 100.0
		var here := house.to_local(one.global_position)
		deepest = maxf(deepest, here.x)
		in_wall = in_wall or absf(here.x + house.WIDE * 0.5) < 0.2 and absf(here.z) < 3.0
	# It may come round by the door.
	ok("an infected does not walk through the wall of a house", deepest > -7.5 and not in_wall, [deepest, in_wall])
	_server._zombies.erase(one.arena_id)
	one.queue_free()
	var panel: Node3D = walls.filter(func(each: Node3D) -> bool: return each.global_position.distance_to(house.global_position) < 12.0)[0]
	var at: Vector3 = Desk.spot_of(panel, _server.zone)
	_owner.say(Desk.OP, {"k": Desk.Kind.WALL, "p": [at.x, at.y, at.z], "s": Desk.State.BROKEN})
	await ticks(12)
	ok("a wall that a player blows open is open here too", panel.breached)
	var rooms: Array = made.furnished
	ok("every place has its furniture", rooms.size() == made.houses.size() + load("res://scripts/world_gen/poi_interiors/room_plans.gd").shells().size() and rooms.all(func(body: Node3D) -> bool: return body.is_inside_tree()), rooms.size())
	ok("the crates of the towns too", made._heaped.size() == _server.zone.pois.live.size() and made.heaps.get_child_count() > 0, made.heaps.get_child_count())
	put(_stranger, Places.stand([&"kelp_bay_port", 0.0, 90.0]))
	for i in 200:
		if made._heaped.has(&"kelp_bay_port"):
			break
		await ticks(6)
	var end: int = made.ends.keys()[0] if made.ends else 0
	await ticks(40)
	var was: int = made.ends[end].collision_layer if end else 0
	made.stock._put(end, 0.0)
	await ticks(40)
	ok("shipping containers are shut until somebody has opened them", made.ends.size() > 3 and was == 1 and made.stock.is_empty(end) and end and made.ends[end].collision_layer == 0, made.ends.size())
	ok("and what is boarded up inside gives way", _server.doors._fences.any(func(each: Node3D) -> bool: return each.name.begins_with("WoodBarrier") and each.is_in_group(&"breakable")))
	# Across a family's house, with walls and furniture between them.
	var homes: Array = load("res://scripts/world_gen/poi_interiors/room_plans.gd").shells().filter(func(row: Array) -> bool: return String(row[5]) == "maple_colonial_armed:8")
	var home: Transform3D = load("res://scripts/world_gen/poi_interiors/poi_room.gd").stand_of(homes[0])
	put(_owner, home * Vector3(5.4, 0.3, 5.7))
	await ticks(150)
	var hunter: CharacterBody3D = _server.raise_held(home * Vector3(-4.5, 0.4, -3.5), _server.Zombie.Kind.WALKER, 0)
	hunter.wits = null
	hunter.notice_range = 200.0
	hunter.lose_range = 400.0
	var there := false
	for i in 220:
		await ticks(6)
		rec(_owner)["health"] = 100.0
		there = there or hunter.global_position.distance_to(_server.zone.to_global(home * Vector3(5.4, 0.1, 5.7))) < 1.8
	ok("one that is after somebody finds its way through a house", there, home.affine_inverse() * _server.zone.to_local(hunter.global_position))
	_server._zombies.erase(hunter.arena_id)
	hunter.queue_free()
	# From the dirt of Silver Gulch onto the boardwalk, which is too high for a step.
	var forge: Transform3D = load("res://scripts/world_gen/poi_interiors/poi_room.gd").stand_of(load("res://scripts/world_gen/poi_interiors/room_plans.gd").shells().filter(func(row: Array) -> bool: return row[5] == &"gulch_smithy")[0])
	put(_owner, forge * Vector3(0.4, 0.3, 1.0))
	await ticks(150)
	hunter = _server.raise_held(forge * Vector3(0.6, 0.3, 11.5), _server.Zombie.Kind.WALKER, 0)
	hunter.wits = null
	hunter.notice_range = 200.0
	hunter.lose_range = 400.0
	there = false
	for i in 150:
		await ticks(6)
		rec(_owner)["health"] = 100.0
		there = there or hunter.global_position.distance_to(_server.zone.to_global(forge * Vector3(0.4, 0.1, 1.0))) < 1.8
	ok("and gets up onto a boardwalk", there, forge.affine_inverse() * _server.zone.to_local(hunter.global_position))
	_server._zombies.erase(hunter.arena_id)
	hunter.queue_free()
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(300, 0, 0))
	for row: Array in _server.props.rows.values():
		row[3] = -1e5
	await ticks(150)
	ok("two hours later, with nobody about, it is walled up again", not panel.breached and panel.collision_layer == 1)


func _raid() -> void:
	var raids: Node = _server.raids
	raids.hold_seconds = 3.0
	for i in 3:
		var at: Vector3 = raids.site_at(i)
		var title: String = raids.rows[i]["name"]
		put(_stranger, at + Vector3(500, 0, 0))
		put(_owner, at + Vector3(40, 0, 0))
		put(_friend, at + Vector3(0.4, 0.1, 1.2))
		await ticks(40)
		_owner.say("coop_raid", {"act": "breach", "i": i})
		await ticks(12)
		ok("%s: nobody starts a raid from afar" % title, raids.phase_of(i) == Raids.Phase.IDLE)
		_friend.say("coop_raid", {"act": "breach", "i": i})
		await ticks(160)
		var up: Array = raids._up(i)
		ok("%s: a guest starts it, and the pack is the world's" % title, raids.phase_of(i) == Raids.Phase.PERIMETER and up.size() == Raids.PACK and up.all(func(each: Node3D) -> bool: return _server._zombies.get(each.arena_id) == each), [raids.phase_of(i), up.size()])
		ok("%s: they come from somewhere near" % title, up.all(func(each: Node3D) -> bool: return _server.zone.to_local(each.global_position).distance_to(at) < 45.0), up.map(func(each: Node3D) -> float: return snappedf(_server.zone.to_local(each.global_position).distance_to(at), 0.1)))
		ok("%s: everybody hears of it" % title, _owner.log.any(func(data: Dictionary) -> bool: return data["op"] == "coop_raid_state" and int(data["raid"][i][0]) == Raids.Phase.PERIMETER))
		put(_owner, at + Vector3(-0.4, 0.1, 1.4))
		for each: Node3D in up:
			_server._by_id[_owner.id]["health"] = 100.0
			_server._by_id[_friend.id]["health"] = 100.0
			each.take_hit(99.0, 0)
		await ticks(12)
		ok("%s: with the last of them down the lock is next" % title, raids.phase_of(i) == Raids.Phase.LOCK, [raids.phase_of(i), raids.remaining_of(i)])
		put(_owner, raids.rows[i]["lock"] + Vector3(0.6, 0.1, 0.8))
		await ticks(4)
		_owner.say("coop_raid", {"act": "lock", "i": i})
		for k in 30:
			_server._by_id[_owner.id]["health"] = 100.0
			_server._by_id[_friend.id]["health"] = 100.0
			await ticks(10)
			if raids.phase_of(i) == Raids.Phase.VAULT:
				break
		ok("%s: held, the vault opens for everybody" % title, raids.phase_of(i) == Raids.Phase.VAULT and _friend.log.any(func(data: Dictionary) -> bool: return data["op"] == "coop_raid_state" and int(data["raid"][i][0]) == Raids.Phase.VAULT), raids.phase_of(i))
		for guest: Guest in [_owner, _friend]:
			put(guest, at + Vector3(400, 0, 0))
		await ticks(60 * 9)
		ok("%s: once everybody has left it is off" % title, raids.phase_of(i) == Raids.Phase.IDLE and raids._up(i).is_empty(), raids.phase_of(i))


func _holdout() -> void:
	var rules: Holdouts = _server.shared.holdouts
	rules.between = 0.5
	var site := 0
	var at := Sites.stand_of(site)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(30, 0, 0))
	_owner.say("ow_hold", {"do": "start", "i": site})
	await ticks(12)
	ok("a generator does not start from afar", rules.rows.is_empty())
	put(_owner, at + Vector3(1.5, 0, 0))
	put(_friend, at + Vector3(0, 0, 2))
	put(_stranger, at + Vector3(400, 0, 0))
	await ticks(30)
	_owner.say("ow_hold", {"do": "start", "i": site})
	await ticks(12)
	ok("it does from right there, and everybody is told", _phase(_friend) == [Holdouts.Phase.LIVE, 1] and _phase(_stranger) == [Holdouts.Phase.LIVE, 1])
	_friend.say("ow_hold", {"do": "start", "i": site})
	var most := 0
	for number in range(1, Holdouts.WAVES + 1):
		var wanted := Holdouts.wave_of(site, number, 2).size()
		ok("wave %d comes for two people" % number, rules.rows[site]["wave"] == number and rules.left_of(site) == wanted, [rules.left_of(site), wanted])
		for i in 600:
			await ticks(1)
			most = maxi(most, _server._zombies.size())
			if rules.rows[site]["due"].is_empty() or number > 1:
				break
		var held: Array = rules.rows[site]["held"].keys()
		if number == 1:
			await ticks(30)
			ok("and all of them come in on open ground", held.all(func(id: int) -> bool: return Ways._ground(_server.zone.to_local(_server._zombies[id].global_position), _server.zone).is_finite()))
			ok("the zombies are in the world's own updates", held.all(func(id: int) -> bool: return _server._zombies.has(id)))
			ok("and everybody knows which they are", _friend.holdouts[0][5].size() == held.size(), _friend.holdouts[0])
			ok("and hunt whoever holds it", held.all(func(id: int) -> bool: return _server._zombies[id].player in [rec(_owner)["body"], rec(_friend)["body"]]))
		for i in 900:
			rec(_owner)["health"] = 100.0
			rec(_friend)["health"] = 100.0
			most = maxi(most, _server._zombies.size())
			for id: int in rules.rows[site]["held"].keys():
				_server._land_hit(rec(_owner if id % 2 == 0 else _friend), id, 99.0, 0)
			await ticks(1)
			if number in [2, 3] and rules.left_of(site) == 0 and _phase(_friend) == [Holdouts.Phase.LIVE, number]:
				if number == 2:
					await _cell(rules, site)
				else:
					await _breakers(rules, site)
			if _phase(_friend) != [Holdouts.Phase.LIVE, number]:
				break
		ok("and is over for both at once", _phase(_owner) == _phase(_friend) and _phase(_friend)[0] == (Holdouts.Phase.DONE if number == Holdouts.WAVES else Holdouts.Phase.BREAK), _phase(_friend))
		await ticks(40)
	await _store(rules, site)
	ok("never more zombies than an update can hold", most <= Holdouts.ROOM + 1, most)
	await ticks(220)
	ok("then the generator is quiet again", rules.rows.is_empty() and _friend.holdouts.is_empty(), _friend.holdouts)
	# Others of the town may have got them while nobody was looking after their health.
	for guest: Guest in [_owner, _friend]:
		rec(guest)["health"] = 100.0
		rec(guest)["downed"] = false
	put(_owner, at + Vector3(1.5, 0, 0))
	_owner.say("ow_hold", {"do": "start", "i": site})
	await ticks(90)
	var out: Array = rules.rows[site]["held"].keys()
	put(_owner, at + Vector3(300, 0, 0))
	put(_friend, at + Vector3(300, 0, 0))
	await ticks(130)
	ok("it ends when everybody has left, and its zombies with it", rules.rows.is_empty() and not out.is_empty() and not out.any(func(id: int) -> bool: return _server._zombies.has(id)))


## In the second wave: one of them carries, the other stays.
func _cell(rules: Holdouts, site: int) -> void:
	ok("the second wave is not over without a power cell", rules.rows[site]["job"].open() and int(_friend.jobs[0][1]) == TeamJob.Kind.CELL, _friend.jobs)
	_stand(_owner)
	_stand(_friend)
	_owner.say("ow_hold", {"do": "job", "i": site, "what": "take"})
	for junk: Variant in [null, "x", 99, [1], {}]:
		_stranger.say("ow_hold", {"do": "job", "i": junk, "what": junk})
		_stranger.say("ow_hold", {"do": "pry", "i": junk, "on": junk})
	await ticks(16)
	ok("nobody takes it from the generator", int(_friend.jobs[0][3]) == TeamJob.Cell.RACKED, _friend.jobs)
	put(_owner, Sites.rack_of(site) + Vector3(0, 0, 1))
	await ticks(6)
	_owner.say("ow_hold", {"do": "job", "i": site, "what": "take"})
	await ticks(16)
	ok("everybody sees who carries it", int(_friend.jobs[0][5]) == _owner.id and int(_stranger.jobs[0][5]) == _owner.id, _friend.jobs)
	rec(_owner)["down_left"] = 20.0
	rec(_owner)["downed"] = true
	await ticks(20)
	ok("it falls when they go down", int(_friend.jobs[0][3]) == TeamJob.Cell.LYING, _friend.jobs)
	_stand(_owner)
	put(_owner, _server.zone.to_local(rec(_owner)["body"].global_position))
	await ticks(6)
	_owner.say("ow_hold", {"do": "job", "i": site, "what": "take"})
	await ticks(12)
	ok("they pick it up again", int(_friend.jobs[0][5]) == _owner.id, _friend.jobs)
	put(_owner, Sites.stand_of(site) + Vector3(Holdouts.LEAVE_RANGE + 20.0, 0, 0))
	await ticks(20)
	ok("it stays behind when they leave", int(_friend.jobs[0][3]) == TeamJob.Cell.LYING and int(_friend.jobs[0][5]) == 0, _friend.jobs)
	put(_owner, Sites.stand_of(site) + Vector3(1.5, 0, 0))
	put(_friend, Sites.rack_of(site) + Vector3(0, 0, 1))
	await ticks(6)
	_friend.say("ow_hold", {"do": "job", "i": site, "what": "take"})
	await ticks(12)
	put(_friend, Sites.stand_of(site) + Vector3(0, 0, 2))
	await ticks(6)
	_friend.say("ow_hold", {"do": "job", "i": site, "what": "fit"})
	await ticks(30)
	ok("the other one brings it", _phase(_owner) == [Holdouts.Phase.BREAK, 2], [_phase(_owner), _owner.jobs])


## In the third: one at each breaker.
func _breakers(rules: Holdouts, site: int) -> void:
	_stand(_owner)
	_stand(_friend)
	put(_owner, Sites.rack_of(site) + Vector3(0, 0, 1))
	put(_friend, Sites.stand_of(site) + Vector3(0, 0, 2))
	await ticks(6)
	_owner.say("ow_hold", {"do": "job", "i": site, "what": "far"})
	await ticks(12)
	var up: float = float(_friend.jobs[0][6])
	ok("with two there, one breaker holds for a few seconds only", up > 0.0 and up <= TeamJob.STAYS_UP, _friend.jobs)
	ok("and is not enough", rules.rows[site]["job"].open())
	_friend.say("ow_hold", {"do": "job", "i": site, "what": "near"})
	await ticks(30)
	ok("both together are", _phase(_owner) == [Holdouts.Phase.BREAK, 3], [_phase(_owner), _owner.jobs])


## After the last wave: two at the doors, and one heap of loot for them both.
func _store(rules: Holdouts, site: int) -> void:
	var lot: Dictionary = _server.shared.drops.loot.things
	var before := lot.keys()
	ok("the store's lock lets go for the two who held it", _friend.doors.size() == 1 and int(_friend.doors[0][1]) == 2 and _stranger.doors == _friend.doors, _friend.doors)
	for guest: Guest in [_owner, _friend]:
		_stand(guest)
		put(guest, Sites.store_of(site) + Basis(Vector3.UP, Sites.store_yaw_of(site)) * Vector3(0.5 if guest == _owner else -0.5, 0, 1.4))
	await ticks(6)
	_stranger.say("ow_hold", {"do": "pry", "i": site, "on": true})
	_owner.say("ow_hold", {"do": "pry", "i": site, "on": true})
	_friend.say("ow_hold", {"do": "pry", "i": site, "on": true})
	await ticks(12)
	ok("everybody sees who is at it, and nobody pries from afar", _stranger.doors[0][3].size() == 2, _stranger.doors)
	await ticks(100)
	ok("it takes a moment", int(_friend.doors[0][5]) == 0)
	await ticks(130)
	ok("then it is open for all", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return guest.doors.size() == 1 and int(guest.doors[0][5]) == 1), _friend.doors)
	var fresh := lot.keys().filter(func(id: int) -> bool: return not id in before)
	ok("one heap of loot comes out, the same for all three", fresh.size() >= 5 and [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return fresh.all(func(id: int) -> bool: return guest.lying.has(id))), fresh.map(func(id: int) -> Array: return lot[id]["row"]))
	# Nobody wants it here, and the next part counts what lies about.
	lot.clear()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.lying.clear()


## Others of the town may have got them meanwhile.
func _stand(guest: Guest) -> void:
	rec(guest)["health"] = 100.0
	rec(guest)["downed"] = false


## One crate and one lot of guards for everybody.
func _drops() -> void:
	var rules: Drops = _server.shared.drops
	for kind: int in rules.rows.keys():
		rules.rows[kind]["ends"] = 0.0
	await ticks(20)
	var kind := Drops.Kind.DROP
	rules.start(kind, 14)  # Over the lodge.
	var at: Vector3 = rules.rows[kind]["at"]
	put(_owner, at + Vector3(20, 0, 0))
	put(_friend, at + Vector3(0, 0, 3))
	put(_stranger, at + Vector3(600, 0, 0))
	await ticks(30)
	ok("everybody hears of the same drop", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return _row(guest, kind).slice(0, 2) == [kind, 14]), _owner.drops)
	ok("nobody stands guard while it still falls", rules.rows[kind]["held"].is_empty())
	_friend.say("ow_air", {"do": "open", "kind": kind, "part": 0})
	await ticks(12)
	ok("and nobody opens it in the air", rules.rows[kind]["open"] == 0)
	rules.rows[kind]["age"] = 20.0
	for i in 400:
		await ticks(1)
		rec(_owner)["health"] = 100.0
		rec(_friend)["health"] = 100.0
		if rules.rows[kind]["due"].is_empty():
			break
	await ticks(16)
	var held: Array = rules.rows[kind]["held"].keys()
	ok("its guards are zombies of the world", held.size() >= 4 and held.all(func(id: int) -> bool: return _server._zombies.has(id)), held)
	ok("and everybody knows which they are", _row(_owner, kind)[5].size() == held.size() and _row(_stranger, kind)[5].size() == held.size(), _row(_owner, kind))
	_server._send_to_sleep(int(_server._zombies[held[0]].get_meta("pack")))
	await ticks(16)
	ok("they stay when the pack they are counted in is put to sleep", rules.rows[kind]["held"].keys() == held, rules.pack())
	_server._land_hit(rec(_owner), held[0], 99.0, 0)
	await ticks(20)
	ok("one that is shot is gone for all", not rules.rows[kind]["held"].has(held[0]) and rules.rows[kind]["due"].is_empty() and _row(_friend, kind)[5].size() == held.size() - 1, _row(_friend, kind))
	_owner.say("ow_air", {"do": "open", "kind": kind, "part": 0})
	_stranger.say("ow_air", {"do": "open", "kind": kind, "part": 0})
	await ticks(12)
	ok("nobody opens it from afar", rules.rows[kind]["open"] == 0)
	put(_friend, at + Vector3(0, 0, 2))
	rec(_friend)["health"] = 100.0
	rec(_friend)["downed"] = false
	_friend.say("ow_air", {"do": "open", "kind": kind, "part": 0})
	await ticks(12)
	ok("whoever stands at it opens it for all", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return _row(guest, kind)[3] == 1), _stranger.drops)
	var lot: Dictionary = rules.loot.things
	var cash := 0
	for id: int in lot:
		cash += lot[id]["row"][1] * preload("res://scripts/trade/goods.gd").worth(lot[id]["row"][0])
	ok("one lot of loot comes out, the same for all three", lot.size() >= 7 and cash > 90 and [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return guest.lying.keys() == lot.keys()), [lot.size(), cash, _owner.lying.keys()])
	var guns: Array = lot.keys().filter(func(id: int) -> bool: return lot[id]["row"][0] == "gun")
	ok("with one gun for the three of them", guns.size() == 1, guns)
	_owner.say("ow_air", {"do": "take", "id": guns[0]})
	await ticks(12)
	ok("nobody takes it from afar", lot.has(guns[0]) and _owner.mine.is_empty())
	put(_stranger, at + Vector3(0, 0, 2.2))
	rec(_stranger)["downed"] = false
	await ticks(4)
	_friend.say("ow_air", {"do": "take", "id": guns[0]})
	_stranger.say("ow_air", {"do": "take", "id": guns[0]})
	await ticks(12)
	ok("when two reach for it, one has it", _friend.mine.size() + _stranger.mine.size() == 1 and not lot.has(guns[0]), [_friend.mine, _stranger.mine])
	ok("and it is gone for everybody", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return not guest.lying.has(guns[0])))
	for junk: Variant in [null, "x", 99999, -1, 2.5, [1], {}]:
		_friend.say("ow_air", {"do": "take", "id": junk})
	for junk: Variant in [null, "x", 99, -1, 2.5, [1], {}]:
		_friend.say("ow_air", {"do": "open", "kind": junk, "part": junk})
	_stranger.drops = []
	_stranger.lying.clear()
	_stranger.say("ow_air", {"do": "hello"})
	await ticks(12)
	ok("and of what still lies there", _stranger.lying.keys() == lot.keys() and not lot.is_empty(), [_stranger.lying.keys(), lot.keys()])
	ok("who comes in later is told how it stands", _row(_stranger, kind)[3] == 1, _stranger.drops)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, at + Vector3(500, 0, 0))
	await ticks(30)
	ok("with nobody near, its guards are put away but not forgotten", rules.rows[kind]["held"].is_empty() and rules.rows[kind]["due"].size() == held.size() - 1, rules.pack())
	rules.rows[kind]["ends"] = 0.0
	await ticks(24)
	ok("and then it is gone for everybody", (not rules.rows.has(kind) or rules.rows[kind]["slot"] != 14) and _row(_owner, kind).slice(1, 2) != [14], _owner.drops)  # The next one may be on its way already.


## An empty car on somebody's winch.
func _tow() -> void:
	var wheels: GDScript = preload("res://scripts/vehicles/vehicle_sync.gd")
	var car := "town_hub"
	var row: Dictionary = _server._buggies[car]
	var at: Vector3 = wheels._vector(row["state"]["p"])
	var stand := func(who: Guest, spot: Vector3) -> void:
		who.at = spot
		rec(who)["body"].global_position = spot
		rec(who)["last_pose"] = spot
	stand.call(_owner, at + Vector3(8, 0.5, 0))
	stand.call(_friend, at + Vector3(-8, 0.5, 0))
	stand.call(_stranger, at + Vector3(60, 0.5, 0))
	await ticks(10)
	var count := [0]
	var pull := func(who: Guest, spot: Vector3, sure := false, words := {}) -> void:
		count[0] += 1
		who.say("vehicle_tow", {"id": car, "n": count[0], "p": wheels.pack(spot, 0.001), "q": [0, 0, 0, 1], "l": [1, 0, 0], "sure": sure}.merged(words, true))
	var gone := func() -> float: return wheels._vector(row["state"]["p"]).distance_to(at)
	pull.call(_stranger, at + Vector3(1, 0, 0))
	await ticks(8)
	ok("nobody tows from far away", gone.call() < 0.01, gone.call())
	pull.call(_owner, at + Vector3(200, 0, 0))
	pull.call(_owner, at + Vector3(1, 0, 0), false, {"p": "x"})
	pull.call(_owner, at + Vector3(1, 0, 0), false, {"l": [70, 0, 0]})
	_owner.say("vehicle_tow", {"id": 4})
	await ticks(8)
	ok("nor in one leap, nor with nonsense", gone.call() < 0.01, gone.call())
	pull.call(_owner, at + Vector3(1, 0, 0))
	await ticks(8)
	ok("whoever is near moves an empty one", absf(gone.call() - 1.0) < 0.01, gone.call())
	pull.call(_friend, at + Vector3(-0.5, 0, 0))
	await ticks(8)
	ok("one at a time", absf(gone.call() - 1.0) < 0.01, gone.call())
	pull.call(_owner, at + Vector3(1.5, 0, 0), true)
	await ticks(8)
	pull.call(_owner, at + Vector3(1, 0, 0), false, {"n": count[0] - 1})
	await ticks(8)
	ok("a word that was overtaken changes nothing", absf(gone.call() - 1.5) < 0.01, gone.call())
	pull.call(_friend, at + Vector3(0.5, 0, 0), true)
	await ticks(8)
	ok("and when they are done, the next", absf(gone.call() - 0.5) < 0.01, gone.call())
	row["state"]["b"] = int(row["state"]["b"]) | 2
	row["state"]["k"] = _friend.id
	pull.call(_owner, at + Vector3(1, 0, 0))
	await ticks(8)
	ok("a locked one is its owner's", absf(gone.call() - 0.5) < 0.01, gone.call())
	pull.call(_friend, at, true)
	await ticks(8)
	ok("who may", gone.call() < 0.01, gone.call())
	row["state"]["b"] = int(row["state"]["b"]) & ~2
	row["state"]["k"] = 0
	row["state"]["o"] = [_friend.id, 0]
	pull.call(_owner, at + Vector3(1, 0, 0))
	await ticks(8)
	ok("and one that is driven is not moved", gone.call() < 0.01, gone.call())
	row["state"]["o"] = [0, 0]


## A helicopter with two in it: who gets in, who is told where it is, and how fast they may go.
func _heli() -> void:
	const Heli := preload("res://scripts/aircraft/heli_sync.gd")
	var id := "airfield"
	var row: Dictionary = _server.helis.rows[id]
	var at: Vector3 = Sync._vector(row["p"])
	var words := func(guest: Guest) -> Array: return _said(guest, Heli.OP)
	ok("whoever comes is told where both of them stand", words.call(_owner).size() >= 2 and words.call(_owner)[0].get("new") == true, words.call(_owner).size())
	put(_owner, _server.zone.to_local(at + Vector3(2, 0.2, 0)))
	put(_friend, _server.zone.to_local(at + Vector3(-2, 0.2, 0)))
	put(_stranger, _server.zone.to_local(at + Vector3(2600, 0.2, 0)))
	await ticks(12)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.log.clear()
	_stranger.say(Heli.OP, {"id": id, "do": "sit", "s": 1})
	_owner.say(Heli.OP, {"id": id, "do": "sit", "s": 0})
	await ticks(8)
	_friend.say(Heli.OP, {"id": id, "do": "sit", "s": 1})
	await ticks(8)
	ok("two who stand there get in, one who is far off does not", row["o"] == [_owner.id, _friend.id, 0, 0] and words.call(_stranger).any(func(word: Dictionary) -> bool: return word.get("no") == true), row["o"])
	ok("and everybody hears of it", words.call(_stranger).back()["o"].map(func(who: float) -> int: return int(who)) == row["o"])
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.log.clear()
	_friend.state = {}
	# 55 m/s, in fifteen messages a second, with both of them inside.
	var out := at
	for i in 45:
		out += Vector3(55.0 * 4.0 / 60.0, 0.2, 0)
		_owner.say(Heli.OP, {"id": id, "do": "fly", "p": Sync.pack(out, 0.001), "q": [0, 0, 0, 1], "l": [55, 3, 0], "r": 1.0, "c": 0.7, "f": 90.0, "h": 100.0, "e": 1})
		_owner.at = out
		_friend.at = out
		await ticks(4)
	ok("they fly off with it", Sync._vector(row["p"]).distance_to(out) < 0.01 and rec(_friend)["body"].global_position.distance_to(out) < 12.0 and rec(_owner)["body"].global_position.distance_to(out) < 12.0, [Sync._vector(row["p"]).distance_to(out), rec(_friend)["body"].global_position.distance_to(out)])
	ok("the one beside is told all the way, one far off is not", words.call(_friend).size() >= 40 and words.call(_stranger).is_empty(), [words.call(_friend).size(), words.call(_stranger).size()])
	_friend.say(Heli.OP, {"id": id, "do": "fly", "p": Sync.pack(at, 0.001), "q": [0, 0, 0, 1], "l": [0, 0, 0], "r": 1.0, "c": 0.7, "f": 90.0, "h": 100.0, "e": 1})
	await ticks(8)
	ok("only the pilot says where it is", Sync._vector(row["p"]).distance_to(out) < 0.01)
	_owner.say(Heli.OP, {"id": id, "do": "fly", "p": Sync.pack(at + Vector3(0, 0, 3000), 0.001), "q": [0, 0, 0, 1], "l": [0, 0, 0], "r": 1.0, "c": 0.7, "f": 90.0, "h": 100.0, "e": 1})
	await ticks(8)
	ok("and not three kilometres at once", Sync._vector(row["p"]).distance_to(out) < 0.01 and words.call(_owner).any(func(word: Dictionary) -> bool: return word.get("back") == true))
	_friend.log.clear()
	_friend.lying.clear()
	_friend.say(Heli.OP, {"id": id, "do": "drop", "p": Sync.pack(out, 0.01), "rows": [["medkit", 1], ["gun", 1, "m4", 1]]})
	await ticks(10)
	var crate: Array = words.call(_owner).filter(func(word: Dictionary) -> bool: return word.has("crate"))
	ok("a crate that one drops falls for the other", crate.size() == 1 and crate[0].has("p"), crate)
	var down := out - Vector3(0, 9, 0)
	_friend.say(Heli.OP, {"id": id, "do": "landed", "crate": crate[0]["crate"], "p": Sync.pack(down, 0.01)})
	await ticks(20)
	var around := func(guest: Guest) -> Array: return guest.lying.values().filter(func(thing: Dictionary) -> bool: return _server.zone.to_global(thing["at"]).distance_to(down) < 5.0).map(func(thing: Dictionary) -> String: return thing["row"][0])
	var found: Array = around.call(_owner)
	ok("and what was in it lies there for both", found.size() >= 2 and "gun" in found and found == around.call(_friend), found)
	_owner.say(Heli.OP, {"id": id, "do": "leave"})
	await ticks(8)
	ok("when the pilot jumps, whoever is left flies it", row["by"] == _friend.id and row["o"] == [0, _friend.id, 0, 0], [row["by"], row["o"]])
	_friend.say(Heli.OP, {"id": id, "do": "leave"})
	await ticks(8)
	_friend.say(Heli.OP, {"id": id, "do": "fly", "p": Sync.pack(out - Vector3(0, 9, 0), 0.001), "q": [0, 0, 0, 1], "l": [0, 0, 0], "r": 0.0, "c": 0.0, "f": 90.0, "h": 100.0, "e": Heli.DOWN | Heli.REST, "sure": true})
	await ticks(8)
	ok("the last one's game says where it came down", row["by"] == 0 and absf(Sync._vector(row["p"]).y - out.y + 9.0) < 0.01, row["by"])
	ok("for somebody far off too", not words.call(_stranger).is_empty() and int(words.call(_stranger).back()["e"]) & Heli.REST != 0)


## Parts for vehicles: laid down for everybody, one has it, and a car wears what was bolted on.
func _parts() -> void:
	var id := "town_hub"
	var truck: Dictionary = _server._buggies[id]
	var at: Vector3 = Places.stand([&"camp", 160.0, 120.0])
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.say("ow_air", {"do": "hello"})
	put(_owner, at)
	put(_friend, at + Vector3(1.5, 0, 0))
	put(_stranger, at + Vector3(300, 0, 0))
	await ticks(12)
	var there := [at.x + 0.5, at.y, at.z]
	_owner.say("ow_air", {"do": "put", "row": ["car_ram_plow", 1], "at": there})
	_owner.say("ow_air", {"do": "put", "row": ["car_ram_plow", 1], "at": there})
	_stranger.say("ow_air", {"do": "put", "row": ["car_ram_plow", 1], "at": there})
	_friend.say("ow_air", {"do": "put", "row": ["cash", 9999], "at": there})
	for junk: Variant in [null, 4, "x", ["car_x", 1], [["car_chains"], 1], {}]:
		_friend.say("ow_air", {"do": "put", "row": junk, "at": junk})
	await ticks(16)
	var lies: Array = _friend.lying.keys().filter(func(one: int) -> bool: return _friend.lying[one]["row"][0] == "car_ram_plow")
	ok("a part that is put down lies there once, for everybody", lies.size() == 1 and _owner.lying.has(lies[0]), [_friend.lying, _owner.lying.size()])
	ok("and nothing else can be put down", not _friend.lying.values().any(func(one: Dictionary) -> bool: return one["row"][0] == "cash" and one["row"][1] == 9999))
	_owner.say("ow_air", {"do": "take", "id": lies[0]})
	_friend.say("ow_air", {"do": "take", "id": lies[0]})
	await ticks(12)
	ok("one of two has it", int(_owner.mine.has(lies[0])) + int(_friend.mine.has(lies[0])) == 1 and not _stranger.lying.has(lies[0]))
	_owner.state = {"pt": Parts.word_of("ram_plow")}
	await ticks(20)
	ok("the other sees it in their hands", int(_friend.row_of(_owner.id).get("pt", 0)) == Parts.word_of("ram_plow"), _friend.row_of(_owner.id))
	_owner.state = {}
	var build := Parts.build_of(["ram_plow", "heavy_plates"])
	_stranger.say("vehicle_ask", {"id": id, "do": "parts%d" % build})
	await ticks(12)
	ok("nobody fits a vehicle from afar", int(truck["state"].get("m", 0)) == 0)
	var car := Sync._vector(truck["state"]["p"])
	_owner.at = car + Vector3(2, 0.5, 0)
	rec(_owner)["body"].global_position = _owner.at
	rec(_owner)["last_pose"] = _owner.at
	await ticks(6)
	_owner.say("vehicle_ask", {"id": id, "do": "parts%d" % build})
	for junk: String in ["parts", "partsx", "parts-1", "parts99999999999", "parts2097152"]:
		_owner.say("vehicle_ask", {"id": id, "do": junk})
	await ticks(12)
	ok("whoever stands beside it does", int(truck["state"].get("m", 0)) == build, truck["state"].get("m"))
	ok("and everybody is told", int(_server._buggy_packet(id, true)["state"].get("m", 0)) == build)


func _row(guest: Guest, kind: int) -> Array:
	var found := guest.drops.filter(func(row: Array) -> bool: return row[0] == kind)
	return found[0] if not found.is_empty() else []


func _phase(guest: Guest) -> Array:
	return [int(guest.holdouts[0][1]), int(guest.holdouts[0][2])] if not guest.holdouts.is_empty() else []


## Two who open the same container: one lot of loot, and all three know that it is empty.
func _boxes() -> void:
	var spot := Places.stand([&"camp", 20.0, 40.0])
	var key := Stock.key_of(spot)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.say("ow_box", {"do": "hello"})
		put(guest, spot + Vector3(1.5, 0, 0) if guest != _owner else spot + Vector3(40, 0, 0))
		rec(guest)["downed"] = false
	await ticks(12)
	ok("everybody is told what is empty, even if that is nothing", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return guest.heard("ow_box", "empty").size() == 1))
	var before: int = _server.shared.drops.loot.things.size()
	var ask := {"do": "open", "key": key, "rows": [["swap", 40], ["ammo", 1]], "from": WorldNet.pack_vec3(spot)}
	_owner.say("ow_box", ask.duplicate())
	await ticks(12)
	ok("nobody opens anything from afar", not _server.shared.stock.is_empty(key) and _owner.heard("ow_box", "no").size() == 1)
	_friend.say("ow_box", ask.duplicate())
	_stranger.say("ow_box", ask.duplicate())
	await ticks(12)
	ok("of two who open it at once, one is told that it was empty", _friend.heard("ow_box", "no").size() + _stranger.heard("ow_box", "no").size() == 1)
	ok("and one lot comes out", _server.shared.drops.loot.things.size() == before + 2, _server.shared.drops.loot.things.size() - before)
	ok("all three know that it is empty now", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return guest.heard("ow_box", "empty").any(func(data: Dictionary) -> bool: return data["keys"].map(func(told: Variant) -> int: return int(told)) == [key])))
	for junk: Variant in [null, "x", -4, 1e300, [1], {}, key + 1]:
		_friend.say("ow_box", {"do": "open", "key": junk, "rows": junk, "from": junk})
	await ticks(12)
	ok("nonsense opens nothing", _server.shared.stock.parts.size() == 1, _server.shared.stock.parts)
	_server.shared.stock.advance(60.0, [])
	for i in 24 * 60:
		_server.shared.stock.advance(60.0, [spot])
	await ticks(12)
	ok("it stays empty while somebody is near", _server.shared.stock.is_empty(key))
	for i in 48 * 60:
		_server.shared.stock.advance(60.0, [])
	await ticks(12)
	ok("later all three hear that there is something in it again", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return guest.heard("ow_box", "full").size() == 1))


## The fences and crates beside the open road, which are only put up where somebody is.
func _roadside() -> void:
	const Desk := preload("res://scripts/coop/prop_desk.gd")
	var made: Node3D = _server.roadside
	for i in 600:
		if not made._cells.is_empty():
			break
		await ticks(6)
	var rows := {}
	for cell: Array in made._cells.values():
		for row: Array in cell:
			rows.get_or_add(row[0], []).append(row[2])
	ok("the server knows where they are", rows.has(&"field_fence") and rows.has(&"split_fence") and rows.has(&"crates"), rows.keys().map(func(kind: StringName) -> Array: return [kind, rows[kind].size()]))
	var fences: Array = rows[&"field_fence"]
	var place: Transform3D = fences[fences.size() / 2]
	var across := place.basis.x.normalized()
	for guest: Guest in [_friend, _stranger]:
		put(guest, place.origin + Vector3(700, 40, 0))
	put(_owner, place.origin + across * 3.0 + Vector3.UP * 0.3)
	_stranger.log.clear()
	await ticks(150)
	var near := func(thing: Node3D) -> bool: return is_instance_valid(thing) and thing.position.distance_to(place.origin) < place.basis.z.length() * 0.4
	var standing: Array = _server.doors._fences.filter(near)
	ok("a fence stands where somebody is", standing.size() == 2 and standing.all(func(thing: Node3D) -> bool: return thing.collision_layer == 1), standing.size())
	ok("and none that nobody is near", made.up.values().all(func(things: Array) -> bool: return things.all(func(thing: Node3D) -> bool: return thing.position.distance_to(_server.zone.to_local(_owner.at)) < made.FAR + 2.0)), made.up.size())
	# Straight at the player from the other side.
	var one: CharacterBody3D = _server.raise_held(place.origin - across * 3.0 + Vector3.UP * 0.4, _server.Zombie.Kind.WALKER, 0)
	one.wits = null
	one.nav_map = RID()
	one.notice_range = 200.0
	one.lose_range = 400.0
	var held := false
	var over := false
	for i in 300:
		await ticks(6)
		rec(_owner)["health"] = 100.0
		var side: float = (_server.zone.to_local(one.global_position) - place.origin).dot(across)
		var whole: bool = _server.doors._fences.all(func(thing: Node3D) -> bool: return not thing.broken)
		held = held or whole and side < -0.2 and side > -1.0
		over = over or whole and side > 0.3
		if side > 1.0:
			break
	ok("an infected is held up by it", held and not over, [held, over])
	_server._zombies.erase(one.arena_id)
	one.queue_free()
	var broken: Array = _server.props.rows.values().filter(func(row: Array) -> bool: return row[0] == Desk.Kind.FENCE)
	ok("and beats it down, which everybody hears of", broken.size() > 0 and _stranger.log.any(func(data: Dictionary) -> bool: return data["op"] == Desk.OP and int(data["k"]) == Desk.Kind.FENCE and int(data["s"]) == Desk.State.BROKEN), broken.size())
	if broken.is_empty():
		return
	var gap: Vector3 = broken[0][1]
	put(_owner, place.origin + Vector3(700, 40, 0))
	await ticks(120)
	ok("with nobody there it is put away", made.up.is_empty() or not _server.doors._fences.any(near), made.up.size())
	put(_owner, place.origin + across * 3.0 + Vector3.UP * 0.3)
	await ticks(150)
	var again: Node3D = _server.doors._thing_of(Desk.Kind.FENCE, gap)
	ok("and is still broken when somebody comes back", again != null and again.broken)
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, place.origin + Vector3(700, 40, 0))
	_server.doors._mend(Time.get_ticks_msec() * 0.001 + 299.0)
	ok("until it has been left alone for five minutes", not _server.props.rows.values().any(func(row: Array) -> bool: return row[0] == Desk.Kind.FENCE))
	var crates: Transform3D = rows[&"crates"][0]
	put(_owner, crates.origin + Vector3(3.0, 0.4, 0.0))
	await ticks(150)
	var heaps: Array = made.up.keys().filter(func(key: Array) -> bool: return key[0] == &"crates")
	ok("crates stand there as well", heaps.any(func(key: Array) -> bool: return made.up[key][0].position.distance_to(crates.origin) < 0.1), heaps.size())


## What is on somebody's gun goes round with their pose, and nothing longer than it can be.
func _builds() -> void:
	_owner.state = {"w": "m4", "gb": "EBAAGAABA", "lamp": true, "lz": true, "gh": [1.5, 2, 3, 1], "wu": 0.5, "sw": 3, "wc": [1, 2, 3, 4, 5, 6], "ln": -0.5}
	_friend.state = {"w": "m4", "gb": "A".repeat(200), "lamp": "yes", "lz": [1]}
	await ticks(20)
	var row := func(who: Guest) -> Dictionary: return _stranger.others.filter(func(one: Dictionary) -> bool: return int(one["id"]) == who.id)[0]
	ok("what is on a gun reaches the others", row.call(_owner).get("gb") == "EBAAGAABA", row.call(_owner))
	ok("but nothing that is too long", not row.call(_friend).has("gb"))
	ok("a light and a laser that are on reach them too", row.call(_owner).get("lamp") == true and row.call(_owner).get("lz") == true)
	ok("and so does the cable of a grapple", row.call(_owner).get("gh") == [1.5, 2.0, 3.0, 1.0])
	ok("and a blow held back and a chainsaw", row.call(_owner).get("wu") == 0.5 and row.call(_owner).get("sw") == 3.0)
	ok("and how far they lean out", row.call(_owner).get("ln") == -0.5)
	ok("and the cable of a winch", row.call(_owner).get("wc") == [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
	ok("but only a plain yes", not row.call(_friend).has("lamp") and not row.call(_friend).has("lz"))
	_owner.state = {}
	_friend.state = {}
