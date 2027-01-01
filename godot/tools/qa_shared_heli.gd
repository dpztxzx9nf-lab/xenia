extends "res://tools/qa_open_world.gd"
## One helicopter and two players: this game against the server's own desk, with a friend who is only
## made of messages.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_shared_heli.tscn -- --no-signin

const Helicopter := preload("res://scripts/aircraft/helicopter.gd")
const Desk := preload("res://scripts/aircraft/heli_desk.gd")
const Sync := preload("res://scripts/aircraft/heli_sync.gd")
const Vehicles := preload("res://scripts/vehicles/vehicle_sync.gd")
const Remote := preload("res://scripts/remote_player.gd")

const ME := 5
const FRIEND := 9
const LATE := 0.05  # Seconds that a message takes.

var craft: Helicopter
var desk: Desk
var friend: Node3D
var time := 100.0
var connected := true
var post: Array = []  # [when, message] to this game.
var for_friend: Array[Dictionary] = []
var said: Array[Dictionary] = []
var _on_spill := func(_rows: Array, _at: Vector3) -> void: pass
var start := Vector3.ZERO
var flight := -1.0  # Since when the friend's machine is in the air.


## The ground as the server has it, which never moves its origin.
class Ground extends Node3D:
	var field: Node3D

	func height_at(x: float, z: float) -> float:
		return field.height_at(x, z)


func _ready() -> void:
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	clear_all()
	await ticks(20)
	craft = p.aircraft.helicopters["airfield"]
	var ground := Ground.new()
	ground.field = p.zone
	add_child(ground)
	ground.global_transform = p.zone.global_transform.translated(p.zone.frame)
	desk = Desk.new(ground)
	friend = Remote.new()
	p.add_child(friend)
	friend.apply_look({"skin": "drift", "female": true})
	friend.push_state({"p": WorldNet.pack_vec3(p.player.global_position + Vector3(3, 0, 0)), "q": [0, 0, 0, 1], "w": "", "s": 0.0, "fl": true})
	await ticks(60)
	ok("a friend stands", legs(friend) > 0.75, legs(friend))
	craft.sync.clock = func() -> float: return time
	craft.sync.my_id = func() -> int: return ME
	craft.sync.online = func() -> bool: return connected
	craft.sync.body_of = func(id: int) -> Node3D: return friend if id == FRIEND else null
	craft.sync.tell = func(words: Dictionary) -> void:
		said.append(words)
		relay(ME, p.player.global_position + p.zone.frame, words)
	get_tree().physics_frame.connect(_beat)
	await _check_alone()
	await _check_friend_flies()
	await _check_ride_along()
	await _check_handing_over()
	await _check_both_at_once()
	await _check_care()
	await _check_cars()
	await _check_crates()
	await _check_lost()
	print("DONE %s  qa_shared_heli fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _beat() -> void:
	time += 1.0 / 60.0
	if flight >= 0.0 and Engine.get_physics_frames() % 4 == 0:
		say(FRIEND, flying())
	while post and post[0][0] <= time:
		craft.sync.hear(JSON.parse_string(JSON.stringify(post.pop_front()[1])))


func relay(from: int, here: Vector3, words: Dictionary) -> void:
	for news: Array in desk.hear(from, here, true, JSON.parse_string(JSON.stringify(words)), time):
		deliver(news, from)


func deliver(news: Array, from := 0) -> void:
	if news[0] == "spill":
		_on_spill.call(news[1], news[2])
		return
	var word: Dictionary = (news[1] as Dictionary).duplicate(true)
	if word.has("at"):
		word["at"] = roundi(time * 1000.0)
	if news[0] == "all" or news[0] == "one" and news[2] == ME or news[0] == "near" and from != ME:
		post.append([time + LATE, word])
	if news[0] == "all" or news[0] == "one" and news[2] == FRIEND:
		for_friend.append(word)


func say(from: int, words: Dictionary, far := Vector3.ZERO) -> void:
	relay(from, Vehicles._vector(desk.rows["airfield"]["p"]) + far, {"id": "airfield"}.merged(words))


## Up in two seconds, and then away in a wide curve. In world metres.
func path(t: float) -> Transform3D:
	var up := 20.0 * smoothstep(0.0, 4.0, t)
	var on := 25.0 * pow(maxf(0.0, t - 2.0), 2.0) / (maxf(0.0, t - 2.0) + 3.0)
	var turn := on / 120.0
	var at := start + Vector3(0, up, 0) + Vector3(1.0 - cos(turn), 0, -sin(turn)) * 120.0
	return Transform3D(Basis(Vector3.UP, -turn) * Basis(Vector3.RIGHT, -0.15), at)


func flying() -> Dictionary:
	var t := time - flight
	var at := path(t)
	return {"do": "fly", "p": Vehicles.pack(at.origin, 0.001), "q": Vehicles.pack_turn(at.basis), "l": Vehicles.pack((path(t + 0.01).origin - path(t - 0.01).origin) / 0.02, 0.01), "r": 1.0, "c": 0.6, "f": 80.0, "h": 90.0, "e": Sync.ENGINE | Sync.LIGHT}


func seated(who: Node3D, seat: int) -> float:
	return who.global_position.distance_to(craft.model.global_transform * craft.model.hub.transform * craft.cabin.SEATS[seat])


func beside() -> void:
	put(p.zone.to_local(craft.global_transform * Vector3(2.0, 0.3, -0.6)))
	await ticks(20)


func _check_alone() -> void:
	await beside()
	craft.board(p.player)
	await ticks(5)
	ok("with no word from a server it is the player's own", craft.pilot == p.player and not craft.sync.shared and said.is_empty())
	craft.leave()
	craft.engine_on = false
	craft.rpm = 0.0
	await ticks(5)
	for word in desk.packets():
		if word["id"] == "airfield":
			deliver(["one", word, ME])
	await ticks(10)
	ok("a server's word makes it everybody's", craft.sync.shared and craft.sync.following and craft.speed_limit == craft.TOP_SPEED)
	ok("where it stood, on its skids", craft.parked() and craft.global_position.distance_to(Vehicles._vector(desk.rows["airfield"]["p"]) - p.zone.frame) < 0.1, craft.global_position + p.zone.frame - Vehicles._vector(desk.rows["airfield"]["p"]))


func _check_friend_flies() -> void:
	say(FRIEND, {"do": "sit", "s": 0}, Vector3(200, 0, 0))
	await ticks(8)
	ok("nobody gets in from far away", craft.cabin.occupant(0) == null and for_friend.back().get("no") == true)
	say(FRIEND, {"do": "sit", "s": 0}, Vector3(2, 0, 0))
	await ticks(10)
	ok("a friend at the stick is seen there", craft.cabin.occupant(0) == friend and seated(friend, 0) < 0.05 and craft.pilot == null, seated(friend, 0))
	ok("and sits, with the feet inside", legs(friend) < 0.65, legs(friend))
	ok("and poses as a pilot", friend.humanoid.pose_clip == "Driving_Loop" and not friend.is_processing())
	start = Vehicles._vector(desk.rows["airfield"]["p"])
	flight = time
	var worst := 0.0
	var jerk := 0.0
	var before := Vector3.ZERO
	var step := Vector3.ZERO
	var loose := 0.0
	for i in 420:
		await get_tree().physics_frame
		await get_tree().process_frame
		if i < 30:
			continue
		var shown: Vector3 = craft.global_position + p.zone.frame
		worst = maxf(worst, shown.distance_to(path(time - flight - Sync.DELAY - LATE).origin))
		loose = maxf(loose, seated(friend, 0))
		if before != Vector3.ZERO:
			if step != Vector3.ZERO:
				jerk = maxf(jerk, (shown - before - step).length())
			step = shown - before
		before = shown
	ok("it flies here where it flew there a moment ago", worst < 0.6, worst)
	ok("smoothly", jerk < 0.08, jerk)
	ok("with the friend in it", loose < 0.1, loose)
	ok("the rotor turns, the light is on and the fuel is theirs", craft.rpm > 0.95 and craft.model.searchlight.visible and is_equal_approx(craft.fuel, 80.0) and is_equal_approx(craft.health, 90.0), [craft.rpm, craft.fuel, craft.health])
	craft.shot_hit(100.0)
	ok("its damage is reckoned where it is flown", is_equal_approx(craft.health, 90.0))
	# The floating origin moves while it is up.
	var there: Vector3 = craft.global_position + p.zone.frame
	var by := Vector3(-512, 0, 256)
	p.zone.frame -= by
	craft.shift_world(by)
	await ticks(1)
	ok("the floating origin takes it along", (craft.global_position + p.zone.frame).distance_to(there) < 2.0, (craft.global_position + p.zone.frame).distance_to(there))
	p.zone.frame += by
	craft.shift_world(-by)
	# Down again, and off.
	flight = -1.0
	var rest := flying()
	rest.merge({"p": Vehicles.pack(start + Vector3(0, 0.3, 0), 0.001), "q": [0, 0, 0, 1], "l": [0, 0, 0], "r": 0.0, "c": 0.0, "e": Sync.DOWN | Sync.REST, "sure": true}, true)
	time += 10.0
	say(FRIEND, {"do": "leave"})
	say(FRIEND, rest)
	await ticks(60)
	ok("it is put down on the ground, and the friend is out", craft.parked() and craft.cabin.occupant(0) == null and friend.is_processing() and absf((craft.global_position + p.zone.frame).y - start.y) < 0.1, [craft.parked(), (craft.global_position + p.zone.frame).y - start.y])
	ok("then nobody's game flies it", desk.rows["airfield"]["by"] == 0 and craft.sync.following)


func _check_ride_along() -> void:
	say(FRIEND, {"do": "sit", "s": 0}, Vector3(2, 0, 0))
	await ticks(10)
	await beside()
	await look_for("[E] Ride Along")
	ok("with a pilot in it the key says so", p.aircraft.hud.offered() == "[E] Ride Along", p.aircraft.hud.offered())
	p.player.equip_weapon("m4")
	craft.board(p.player)
	await ticks(12)
	ok("the player sits beside them, for the server too", craft.cabin.local_place() == 1 and desk.rows["airfield"]["o"] == [FRIEND, ME, 0, 0], desk.rows["airfield"]["o"])
	ok("the strip tells a passenger their own keys", "Seat" in p.aircraft.hud.hint(), p.aircraft.hud.hint())
	flight = time
	await ticks(150)
	ok("and is flown along", seated(p.player, 1) < 0.1 and p.zone.to_local(p.player.global_position).distance_to(p.zone.to_local(start - p.zone.frame)) > 10.0 and craft.sync.following, seated(p.player, 1))
	ok("nobody steps out at that height", not craft.can_leave(), craft.altitude)
	ok("the seat beside is taken, the stick too", not craft.cabin.swap_seat(p.player, 0) and craft.cabin.local_place() == 1)


func _check_handing_over() -> void:
	flight = -1.0
	var hover := flying()
	hover.merge({"p": Vehicles.pack(start + Vector3(0, 15, 0), 0.001), "q": [0, 0, 0, 1], "l": [0, 0, 0]}, true)
	time += 10.0
	for i in 20:
		say(FRIEND, hover)
		await ticks(4)
	ok("it hovers where the friend holds it", craft.altitude > 12.0 and craft.altitude < 18.0 and craft.velocity.length() < 0.5, [craft.altitude, craft.velocity])
	for_friend.clear()
	craft.rope.deploy()
	await ticks(3)
	ok("a passenger's rope is asked for at the pilot's game", for_friend.any(func(word: Dictionary) -> bool: return word.get("ask") == "rope"), for_friend.size())
	for i in 24:
		say(FRIEND, hover)
		await ticks(4)
	ok("without the pilot's word it is pulled in again", not craft.rope.deployed)
	craft.rope.deploy()
	hover["e"] |= Sync.ROPE
	for i in 20:
		say(FRIEND, hover)
		await ticks(4)
	ok("and hangs there", craft.rope.deployed)
	say(FRIEND, {"do": "leave"})
	await ticks(12)
	ok("when the pilot jumps out the passenger's game holds it up", not craft.sync.following and desk.rows["airfield"]["by"] == ME and craft.cabin.occupant(0) == null)
	await ticks(120)
	ok("so it does not fall", craft.altitude > 11.0 and craft.altitude < 19.0, craft.altitude)
	ok("and its flight goes out to the others", said.back()["do"] == "fly" and Vehicles._vector(desk.rows["airfield"]["p"]).distance_to(craft.global_position + p.zone.frame) < 1.0)
	ok("the passenger takes the stick", craft.cabin.swap_seat(p.player, 0) and craft.pilot == p.player)
	craft.autopilot = [0.0, 1.0, 0.0, 0.0]
	await ticks(600)
	ok("and flies it, faster than they once could online", craft.velocity.length() > 32.0 and desk.rows["airfield"]["o"] == [ME, 0, 0, 0] and Vehicles._vector(desk.rows["airfield"]["p"]).distance_to(craft.global_position + p.zone.frame) < 6.0, [craft.velocity.length(), desk.rows["airfield"]["o"]])
	said.clear()
	await ticks(60)
	ok("in some fifteen messages a second", said.size() >= 13 and said.size() <= 20, said.size())
	craft.autopilot = [-1.0, 0.0, 0.0, 0.0]
	var waited := 0
	while not craft.grounded and waited < 2400:
		await ticks(1)
		waited += 1
	craft.autopilot = []
	ok("it lands", craft.grounded, [waited, craft.altitude])
	craft.leave()
	ok("getting out gives back the legs, the gun and a solid body", not p.player.match_controls_locked and p.player.collision_layer != 0 and p.player.collision_mask != 0 and p.player.weapon == "m4", [p.player.collision_layer, p.player.weapon])
	waited = 0
	while not craft.parked() and waited < 900:
		await ticks(1)
		waited += 1
	await ticks(20)
	ok("switched off it belongs to nobody, where it was left", desk.rows["airfield"]["by"] == 0 and craft.sync.following and craft.parked() and int(desk.rows["airfield"]["e"]) & Sync.REST != 0, [desk.rows["airfield"]["by"], craft.sync.following, desk.rows["airfield"]["e"]])


func _check_both_at_once() -> void:
	await beside()
	say(FRIEND, {"do": "sit", "s": 0}, Vector3(2, 0, 0))
	craft.board(p.player)
	ok("both reach for the stick", craft.pilot == p.player)
	await ticks(20)
	ok("who was second stands beside it again", craft.pilot == null and craft.cabin.local_place() == -1 and not p.player.match_controls_locked and p.player.is_physics_processing(), craft.cabin.local_place())
	ok("and sees the other in it", craft.cabin.occupant(0) == friend)
	ok("the server knows the same", desk.rows["airfield"]["o"] == [FRIEND, 0, 0, 0], desk.rows["airfield"]["o"])
	for news: Array in desk.gone(FRIEND, time):
		deliver(news)
	await ticks(10)
	ok("whoever loses the connection is gone from the seat", craft.cabin.occupant(0) == null and craft.parked())


func _check_care() -> void:
	desk.rows["airfield"]["f"] = 20.0
	desk.rows["airfield"]["h"] = 50.0
	deliver(desk._news("airfield"))
	await beside()
	ok("what the last flight used is gone for everybody", is_equal_approx(craft.fuel, 20.0))
	craft.add_fuel(30.0)
	craft.repair_vehicle(25.0)
	await ticks(40)
	ok("filling and mending count for everybody too", is_equal_approx(desk.rows["airfield"]["f"], 50.0) and is_equal_approx(desk.rows["airfield"]["h"], 75.0) and is_equal_approx(craft.fuel, 50.0), [desk.rows["airfield"]["f"], desk.rows["airfield"]["h"]])
	# A word of it that comes before this was sent takes nothing away.
	craft.add_fuel(10.0)
	craft.repair_vehicle(5.0)
	deliver(desk._news("airfield"))
	await ticks(40)
	ok("nor is a can wasted when news of it comes at that moment", is_equal_approx(desk.rows["airfield"]["f"], 60.0) and is_equal_approx(desk.rows["airfield"]["h"], 80.0), [desk.rows["airfield"]["f"], desk.rows["airfield"]["h"]])
	craft.shot_hit(25.0)
	await ticks(40)
	ok("shots at one that stands there hurt it for everybody", is_equal_approx(desk.rows["airfield"]["h"], 60.0) and is_equal_approx(craft.health, 60.0), [desk.rows["airfield"]["h"], craft.health])
	desk.rows["airfield"]["by"] = FRIEND
	var struck: Array = desk.hear(ME, Vehicles._vector(desk.rows["airfield"]["p"]), true, {"id": "airfield", "do": "hit", "h": 12.0}, time)
	ok("and shots at one that somebody flies go to their game", struck.size() == 1 and struck[0][0] == "one" and struck[0][2] == FRIEND and struck[0][1]["ask"] == "hit", [struck])
	desk.rows["airfield"]["by"] = 0
	var far: Array = desk.hear(FRIEND, Vehicles._vector(desk.rows["airfield"]["p"]) + Vector3(60, 0, 0), true, {"id": "airfield", "do": "care", "f": 50.0, "h": 0.0}, time)
	ok("but not from far away", far.is_empty())
	for junk: Dictionary in [{}, {"id": 4, "do": "sit"}, {"id": "airfield", "do": "sit", "s": "x"}, {"id": "airfield", "do": "sit", "s": 9}, {"id": "airfield", "do": "fly", "p": [1]}, {"id": "airfield", "do": "care", "f": -5.0, "h": 0.0}, {"id": "airfield", "do": 7}]:
		ok("nonsense changes nothing %s" % junk, desk.hear(FRIEND, Vehicles._vector(desk.rows["airfield"]["p"]), true, junk, time).is_empty())
	# Left somewhere with nobody near, it is home again after a while.
	desk.rows["airfield"]["alone"] = 0.0
	desk.rows["airfield"]["home"] = false
	var moved := Vehicles._vector(desk.rows["airfield"]["p"])
	desk.rows["airfield"]["p"] = Vehicles.pack(moved + Vector3(400, 0, 0), 0.001)
	for i in int(Desk.LEFT_ALONE) + 5:
		for news: Array in desk.tick(1.1, [] as Array, time):
			deliver(news)
	await ticks(20)
	ok("one that was left somewhere comes home", desk.rows["airfield"]["home"] == true and craft.global_position.distance_to(Vehicles._vector(desk.rows["airfield"]["p"]) - p.zone.frame) < 0.1)


## Metres from their hips down to their feet: some 0.9 on foot.
func legs(who: Node3D) -> float:
	return (who.humanoid._bone_pos("pelvis") as Vector3).y - (who.humanoid._bone_pos("foot_l") as Vector3).y


func _check_cars() -> void:
	var car: Node3D = p.buggies.values()[0]
	await ticks(40)
	ok("out of it the friend stands", legs(friend) > 0.75, legs(friend))
	for seat in 2:
		car._take(friend, seat, FRIEND)
		await ticks(30)
		ok("a friend in a car sits too, in seat %d" % seat, legs(friend) < 0.5 and friend.humanoid.is_processing(), legs(friend))
		car._release(seat, car.global_position + Vector3(3, 0, 0))
		await ticks(5)


func _check_crates() -> void:
	var air: Node = p.aircraft
	var spilled: Array = []
	_on_spill = func(rows: Array, at: Vector3) -> void: spilled.append([rows, at])
	await beside()
	craft.board(p.player)
	await ticks(12)
	craft.rpm = 1.0
	craft.autopilot = [1.0, 0.0, 0.0, 0.0]
	await ticks(200)
	craft.autopilot = [0.0, 0.0, 0.0, 0.0]
	craft.trunk.add("medkit", 2)
	var lying: int = p.loot.loose.size()
	var crate: Node3D = craft.cargo.drop()
	await ticks(10)
	ok("the server numbers a dropped crate", crate.number > 0 and desk.crates.size() == 1, crate.number)
	var waited := 0
	while not crate.landed and waited < 900:
		await ticks(1)
		waited += 1
	await ticks(4)
	ok("and once it lies there gives out what was in it, once", spilled.size() == 1 and spilled[0][0] == [["medkit", 2]] and spilled[0][1].distance_to(crate.global_position + p.zone.frame) < 0.1 and p.loot.loose.size() == lying and desk.crates.is_empty(), spilled)
	var had: int = craft.cargo.drops.size()
	# The fullest loads there are get through whole.
	var full: Array = crate.finds([{"id": "ammo", "n": 530, "weapon": "m4"}] as Array[Dictionary])
	for i in 10:
		full.append_array(crate.finds([{"id": "armor", "n": 10}] as Array[Dictionary]))
	desk.crates.clear()
	desk.rows["airfield"]["e"] &= ~Sync.DOWN
	desk.rows["airfield"]["dropped"] = -INF
	desk.hear(ME, p.player.global_position, true, {"id": "airfield", "do": "drop", "p": desk.rows["airfield"]["p"], "rows": full.slice(3)}, time)
	desk.rows["airfield"]["dropped"] = -INF
	desk.hear(ME, p.player.global_position, true, {"id": "airfield", "do": "drop", "p": desk.rows["airfield"]["p"], "rows": full.slice(0, 3)}, time)
	var got: Array = desk.crates.values().map(func(one: Dictionary) -> Array: return one["rows"])
	ok("a bay full of plates or belts of rounds arrives whole", got.size() == 2 and got[0].size() == 100 and got[1].reduce(func(sum: int, row: Array) -> int: return sum + int(row[1]), 0) == 530, got.size())
	desk.crates.clear()
	# The word of the server may come after it has landed.
	var slow: Node3D = craft.cargo._let_go([{"id": "medkit", "n": 1}] as Array[Dictionary], craft.global_position + Vector3(0, -1, 0))
	var tell_before: Callable = craft.sync.tell
	var reported: Array = []
	craft.sync.tell = func(words: Dictionary) -> void:
		if words["do"] in ["drop", "landed"]:
			reported.append(words)
		else:
			tell_before.call(words)
	craft.sync.crate_dropped(slow)
	waited = 0
	while not slow.landed and waited < 900:
		await get_tree().physics_frame
		waited += 1
	await ticks(60)
	ok("one that lands before it has a number waits for that", slow.landed and p.loot.loose.size() == lying)
	craft.sync.hear({"op": Sync.OP, "id": "airfield", "crate": 55, "own": true})
	await ticks(4)
	ok("then the server gives out what was in it, and nobody else", reported.filter(func(word: Dictionary) -> bool: return word["do"] == "landed" and word["crate"] == 55).size() == 1 and p.loot.loose.size() == lying, reported.size())
	craft.sync.tell = tell_before
	had = craft.cargo.drops.size()
	craft.sync.hear({"op": Sync.OP, "id": "airfield", "crate": 77, "p": Vehicles.pack(craft.global_position + p.zone.frame, 0.01)})
	var theirs: Node3D = craft.cargo.last_drop()
	ok("a friend's crate falls here too", craft.cargo.drops.size() == had + 1 and not theirs.own)
	waited = 0
	while not theirs.landed and waited < 900:
		await ticks(1)
		waited += 1
	ok("with its smoke, and nothing of its own", theirs.landed and theirs.flare_lit and p.loot.loose.size() == lying and spilled.size() == 1)
	desk.hear(ME, p.player.global_position + p.zone.frame, true, {"id": "airfield", "do": "drop", "p": Vehicles.pack(craft.global_position + p.zone.frame, 0.01), "rows": [["medkit", 1], ["gold", 5], 7]}, time)
	ok("made up things are not in it", desk.crates.size() == 1 and desk.crates.values()[0]["rows"] == [["medkit", 1]], desk.crates)
	desk._wait = 0.0
	for news: Array in desk.tick(1.1, [] as Array, time + Desk.CRATE_WAIT + 1.0):
		deliver(news)
	ok("one that nobody speaks of again lies there all the same", spilled.size() == 2 and desk.crates.is_empty())
	craft.leave()
	craft.autopilot = []
	waited = 0
	while not craft.parked() and waited < 1500:
		await ticks(1)
		waited += 1
	await ticks(10)
	air.put_down()


func _check_lost() -> void:
	await beside()
	craft.board(p.player)
	await ticks(12)
	craft.rpm = 1.0
	craft.autopilot = [1.0, 0.0, 0.0, 0.0]
	await ticks(180)
	craft.autopilot = [0.0, 0.0, 0.0, 0.0]
	connected = false
	desk.gone(ME, time)
	await ticks(60)
	ok("without a connection the flight goes on", craft.pilot == p.player and not craft.sync.shared and craft.altitude > 3.0, craft.altitude)
	connected = true
	for word in desk.packets():
		if word["id"] == "airfield":
			deliver(["one", word, ME])
	await ticks(30)
	ok("and with it back the pilot still has it", craft.pilot == p.player and craft.sync.shared and not craft.sync.following and desk.rows["airfield"]["o"] == [ME, 0, 0, 0] and craft.altitude > 3.0, [desk.rows["airfield"]["o"], craft.altitude])
	craft.autopilot = []
