extends Node
## What the dedicated server does about the things that players share: the bases, the kits they
## dropped, the holdouts and the matches. It keeps all of it in memory, because each player's own game has
## what is theirs on disk and says so again whenever it joins.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Ledger := preload("res://scripts/survival/kit_ledger.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Matches := preload("res://scripts/matches/match_rules.gd")
const Walls := preload("res://scripts/coop/base_walls.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")

const SLACK := 1.4  # Poses arrive a moment late.

var host: Node  # dedicated_server.gd
var zone: Node3D
var kits := Ledger.new()
var holdouts := Holdouts.new()
var walls := Walls.new()
var attacks := Attacks.new()
var matches := Matches.new()


static func serve(server: Node, ground: Node3D) -> Node:
	var made := new()
	made.name = "SharedDesk"
	made.host = server
	made.zone = ground
	made.holdouts.setup(server, ground)
	made.walls.setup(server, ground)
	made.attacks.setup(server, ground)
	made.attacks.bases = func() -> Dictionary: return made.walls.standing
	made.attacks.tell_bites = func(whose: int, rows: Array) -> void:
		if server._by_id.has(whose):
			made._tell(server._by_id[whose], {"op": "ow_base", "do": "bites", "rows": rows})
	made.matches.where = made._fighter_spot
	made.matches.moved = made._send_fighter
	made.matches.tell = func(id: int, words: Dictionary) -> void:
		if server._by_id.has(id):
			made._tell(server._by_id[id], {"op": "ow_duel"}.merged(words))
	made.matches.shout = func(words: Dictionary) -> void: made._tell_all({"op": "ow_duel"}.merged(words))
	made.add_child(made.walls)
	return made


func tick(delta: float) -> void:
	walls.tick(delta)
	var spots: Array = host._by_id.values().map(func(rec: Dictionary) -> Vector3: return _spot(rec))
	if holdouts.tick(delta, spots):
		_tell_all({"op": "ow_hold", "rows": holdouts.pack()})
	if attacks.tick(delta, spots):
		_tell_all({"op": "ow_base", "do": "attacks", "rows": attacks.pack()})
	if matches.tick(delta):
		_tell_all({"op": "ow_duel", "rows": matches.pack()})


## Where somebody is who could fight, or Vector3.INF.
func _fighter_spot(id: int) -> Vector3:
	var rec: Dictionary = host._by_id.get(id, {})
	return Vector3.INF if rec.is_empty() or rec.get("downed", false) or not is_instance_valid(rec.get("body")) else _spot(rec)


## Their own game takes them there too. Until it has, what it still says of the old place is let be.
func _send_fighter(id: int, spot: Vector3) -> void:
	var rec: Dictionary = host._by_id[id]
	host._leave_buggy(id)
	rec["body"].global_position = zone.to_global(spot)
	rec["last_pose"] = rec["body"].global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS


func handle(rec: Dictionary, data: Dictionary) -> void:
	# Who somebody is stays the same for as long as they are here.
	if rec.get("uid", "") == "" and data.has("k"):
		rec["uid"] = ClanPass.uid_of(data["k"])
	match data.get("op"):
		"ow_base":
			_handle_base(rec, data)
		"ow_pack":
			_handle_kit(rec, data)
		"ow_hold":
			_handle_holdout(rec, data)
		"ow_duel":
			# Who they are to the others is known from their secret. Without one it is only a claim.
			matches.handle(int(rec["id"]), data.merged({"u": rec["uid"]}, true) if rec.get("uid", "") != "" else data)


## Where to wake up at somebody's bunk, or Vector3.INF if they may not.
func bunk_for(rec: Dictionary, peer: int) -> Vector3:
	var row: Dictionary = host._by_id.get(peer, {}).get("base", {})
	return Rules.bunk_of(row) if not row.is_empty() and Rules.lets_in(row, rec.get("uid", "")) else Vector3.INF


func _handle_base(rec: Dictionary, data: Dictionary) -> void:
	var id := int(rec["id"])
	match data.get("do"):
		"hello":
			for other: Dictionary in host._by_id.values():
				if other != rec and other.has("base"):
					_tell(rec, {"op": "ow_base", "do": "row", "id": other["id"], "row": other["base"]})
			_tell(rec, {"op": "ow_base", "do": "attacks", "rows": attacks.pack()})
		"row":
			var row := Rules.clean(data.get("row"))
			if row.is_empty() or row["uid"] != rec.get("uid", "") or zone.in_camp(zone.to_global(WorldNet.vec3(row["at"]))):
				return
			rec["base"] = row
			_tell_all({"op": "ow_base", "do": "row", "id": id, "row": row}, rec)
		"gone":
			if rec.erase("base"):
				_tell_all({"op": "ow_base", "do": "gone", "id": id}, rec)
		"due":
			# Their own game says that infected are due at their base.
			if not rec["downed"]:
				attacks.start(id, [_spot(rec)])
		"ask":
			var other := _other(rec, data)
			if other.is_empty() or not other.has("base") or rec.get("uid", "") == "" or rec["downed"] or not data.get("what") in Rules.ASKS:
				return
			if _spot(rec).distance_to(WorldNet.vec3(other["base"]["at"])) > Rules.REACH + SLACK:
				_tell(rec, {"op": "ow_base", "do": "answer", "id": other["id"], "n": data.get("n"), "ok": false, "why": "Too far from the base"})
				return
			var words := {"op": "ow_base", "do": "ask", "id": id, "uid": rec["uid"]}
			for part: String in ["what", "n", "kind", "bay", "tier", "locked", "cash", "scrap", "part"]:
				if data.has(part):
					words[part] = data[part]
			_tell(other, words)
		"answer":
			var other := _other(rec, data)
			if other.is_empty():
				return
			var words := {"op": "ow_base", "do": "answer", "id": id}
			for part: String in ["n", "ok", "why", "cash", "scrap"]:
				if data.has(part):
					words[part] = data[part]
			_tell(other, words)


func _handle_kit(rec: Dictionary, data: Dictionary) -> void:
	var now := int(Time.get_unix_time_from_system())
	var uid: String = rec.get("uid", "")
	var id := String(data["id"]) if data.get("id") is String else ""
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_pack", "do": "here"})
			kits.sweep(now)
			for row: Dictionary in kits.rows.values():
				_tell(rec, {"op": "ow_pack", "do": "drop", "row": Ledger.told(row, now, false)})
		"drop":
			match kits.drop(data.get("row"), uid, now):
				&"new":
					var row: Dictionary = kits.rows[data["row"]["id"]]
					_tell_all({"op": "ow_pack", "do": "drop", "row": Ledger.told(row, now, false)}, rec)
				&"gone":
					_tell(rec, {"op": "ow_pack", "do": "gone", "id": data["row"]["id"]})
		"take":
			var said := {"why": "far"}
			var row := {} if rec["downed"] else kits.take(id, uid, _spot(rec), now, said)
			if row.is_empty():
				_tell(rec, {"op": "ow_pack", "do": "no", "id": id, "why": said["why"]})
				return
			_tell(rec, {"op": "ow_pack", "do": "got", "id": id, "kit": row["kit"]})
			_tell_all({"op": "ow_pack", "do": "gone", "id": id, "by": rec["name"]}, rec)
		"gone":
			# They took their own before this server knew of it.
			if kits.rows.has(id) and kits.rows[id]["uid"] == uid and uid != "":
				kits.rows.erase(id)
				kits.taken[id] = now + Ledger.LIFE_SEC
				_tell_all({"op": "ow_pack", "do": "gone", "id": id}, rec)


func _handle_holdout(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_hold", "rows": holdouts.pack()})
		"start":
			if not rec["downed"] and ClanPass.number(data.get("i")) and holdouts.start(int(data["i"]), _spot(rec), SLACK):
				_tell_all({"op": "ow_hold", "rows": holdouts.pack()})


func _other(rec: Dictionary, data: Dictionary) -> Dictionary:
	var to := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	return host._by_id.get(to, {}) if to != int(rec["id"]) else {}


func _spot(rec: Dictionary) -> Vector3:
	return zone.to_local(rec["body"].global_position)


func _tell(rec: Dictionary, words: Dictionary) -> void:
	host._link.send_to(rec["peer"], words, true)


func _tell_all(words: Dictionary, but: Dictionary = {}) -> void:
	host._link.broadcast(words, true, but.get("peer"))
