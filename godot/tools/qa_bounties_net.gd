extends Node
## The bounty boards on a real world server with three guests: two who hold the same contracts, so
## that what one does counts for both, and one who holds none.
## godot --headless --path godot res://tools/qa_bounties_net.tscn -- --insecure --port=7812

const Enet := preload("res://scripts/enet_link.gd")
const Plan := preload("res://scripts/bounties/job_plan.gd")
const Rules := preload("res://scripts/bounties/job_rules.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Kind := Plan.Kind
const Holdouts := preload("res://scripts/poi_holdouts/holdout_rules.gd")

var fails := 0
var _server: Node
var _one := Guest.new()
var _two := Guest.new()
var _other := Guest.new()


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func all() -> Array[Guest]:
	return [_one, _two, _other]


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest in all():
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


func put(guest: Guest, spot: Vector3) -> void:
	var rec: Dictionary = _server._by_id[guest.id]
	guest.at = _server.zone.to_global(spot)
	rec["body"].global_position = guest.at
	rec["last_pose"] = guest.at
	rec["health"] = 100.0
	rec["downed"] = false


func job_of(kind: Kind) -> Dictionary:
	for board in Plan.boards().size():
		for job in Plan.on_board(board, 7):
			if job["kind"] == kind:
				return job
	return {}


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7812
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest in all():
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	await ticks(12)
	ok("all three are welcomed", all().all(func(guest: Guest) -> bool: return guest.id > 0))
	await _hold()
	await _crate()
	await _hand_over()
	await _holdout()
	await _target()
	await _leave()
	for guest in all():
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func hold(guest: Guest, jobs: Array) -> void:
	guest.say({"do": "jobs", "held": jobs})


func _hold() -> void:
	var job := job_of(Kind.CRATE)
	hold(_one, [job["id"]])
	hold(_two, [job["id"]])
	hold(_other, [-4, "x", 99999999999, null])
	await ticks(30)
	var on: Array = _other.jobs[1] if not _other.jobs.is_empty() else []
	ok("everybody hears who is on what, and nonsense is left out", on.size() == 1 and on[0][0] == job["id"] and on[0][1].has(_one.id) and on[0][1].has(_two.id), on)


func _crate() -> void:
	var job := job_of(Kind.CRATE)
	put(_two, job["at"] + Vector3(30, 0, 0))
	await ticks(4)
	_two.say({"do": "job", "id": job["id"]})
	put(_other, job["at"] + Vector3(2, 0, 0))
	await ticks(4)
	_other.say({"do": "job", "id": job["id"]})
	await ticks(20)
	ok("not from afar, nor by somebody who does not hold it", _one.did.is_empty() and _other.did.is_empty(), _one.did)
	put(_one, job["at"] + Vector3(2, 0, 0))
	await ticks(4)
	_one.say({"do": "job", "id": job["id"]})
	_one.say({"do": "job", "id": job["id"]})
	await ticks(20)
	ok("one opens it, and it is done for both", _one.did == [job["id"]] and _two.did == [job["id"]] and _other.did.is_empty(), [_one.did, _two.did, _other.did])
	ok("one lot of loot for all", _other.lying.values().filter(func(thing: Dictionary) -> bool: return thing["row"][0] == "gun").size() == 1, _other.lying.size())


func _hand_over() -> void:
	for kind: Kind in [Kind.DELIVERY, Kind.HUNT]:
		var job := job_of(kind)
		for guest in all():
			guest.did.clear()
		hold(_one, [job["id"]])
		hold(_two, [job["id"]])
		put(_one, job["at"] + Vector3(90, 0, 0))
		await ticks(12)
		_one.say({"do": "job", "id": job["id"]})
		await ticks(12)
		var early := _one.did.size()
		var board: Transform3D = Plan.boards()[job["to"] if kind == Kind.DELIVERY else 3]["at"]
		put(_one, board * Vector3(2.2, 0.1, 1.3))
		await ticks(4)
		_one.say({"do": "job", "id": job["id"]})
		await ticks(20)
		ok("%s: handed over at the board, for both" % job["title"], early == 0 and _one.did == [job["id"]] and _two.did == [job["id"]], [early, _one.did, _two.did])


func _holdout() -> void:
	var job := job_of(Kind.HOLDOUT)
	for guest in all():
		guest.did.clear()
	hold(_two, [job["id"]])
	await ticks(40)
	_server.shared.holdouts.rows[job["site"]] = {"phase": 3, "wave": 4, "secs": 1.0e6, "due": [], "held": {}, "away": 0.0, "ways": null, "job": Holdouts.TeamJob.for_wave(job["site"], 4)}
	await ticks(60)
	_server.shared.holdouts.rows.erase(job["site"])
	ok("a holdout that is held is done", _two.did == [job["id"]] and _one.did.is_empty(), [_two.did, _one.did])


func _target() -> void:
	var job := job_of(Kind.TARGET)
	var jobs: Rules = _server.shared.jobs
	for guest in all():
		guest.did.clear()
	hold(_one, [job["id"]])
	hold(_two, [job["id"]])
	put(_two, job["at"] + Vector3(2000, 0, 0))
	put(_other, job["at"] + Vector3(60, 0, 0))
	await ticks(60)
	ok("only comes for somebody who is after them", _other.jobs[0].is_empty())
	put(_one, job["at"] + Vector3(60, 0, 0))
	for i in 400:
		await ticks(1)
		put(_one, job["at"] + Vector3(60, 0, 0))
		if not _other.jobs[0].is_empty() and _other.jobs[0][0][2].size() == 3:
			break
	ok("everybody hears who of the infected it is", not _other.jobs[0].is_empty() and _server._zombies.has(_other.jobs[0][0][1]) and _other.jobs[0][0][2].size() == 3, _other.jobs[0])
	if _other.jobs[0].is_empty():
		return
	for i in 60:
		_server._land_hit(_server._by_id[_other.id], jobs.foes[job["id"]]["id"] if jobs.foes.has(job["id"]) else -1, 99.0, 0)
		await ticks(8)
		if not _one.did.is_empty():
			break
	await ticks(10)
	ok("whoever puts them down, it is done for both who hold it", _one.did == [job["id"]] and _two.did == [job["id"]] and _other.did.is_empty(), [_one.did, _two.did])


func _leave() -> void:
	hold(_one, [job_of(Kind.TARGET)["id"]])
	await ticks(20)
	var before: int = _server.shared.jobs.holders.size()
	_one.close()
	await ticks(60)
	ok("who leaves holds nothing any more", before == 1 and _server.shared.jobs.holders.is_empty(), [before, _server.shared.jobs.holders])


class Guest:
	var link := Enet.new()
	var id := 0
	var at := Vector3.ZERO
	var jobs: Array = [[], []]
	var did: Array = []
	var lying: Dictionary[int, Dictionary] = {}

	func say(words: Dictionary) -> void:
		link.send(words.merged({"op": "ow_job"}), true)

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}, "vaults": 1}, true))
		link.received.connect(_on_packet)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func pose() -> void:
		link.send({"op": "pose", "p": [at.x, at.y, at.z], "q": [0, 0, 0, 1], "s": 0.0}, false)

	func close() -> void:
		if link.peer:
			link.peer.peer_disconnect_now()
		for i in 6:
			link.poll()
		link.close()
		id = 0

	func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		match data.get("op"):
			"welcome":
				id = int(data["id"])
				at = WorldNet.vec3(data["spawn"])
			"respawn", "correct":
				at = WorldNet.vec3(data["p"])
			"ow_air":
				lying.merge(Loot.checked(data.get("things")))
			"ow_job":
				if data.has("jobs"):
					jobs = Rules.checked(data["jobs"])
					for row: Array in Rules.checked_done(data.get("did")):
						if id in row[1]:
							did.append(row[0])
