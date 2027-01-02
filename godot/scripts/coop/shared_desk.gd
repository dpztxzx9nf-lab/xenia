extends Node
## What the dedicated server does about the things that players share: the bases, the kits they
## dropped, the holdouts, the matches, and how they hurt each other. It keeps most of it in memory,
## because each player's own game has what is theirs on disk and says so again whenever it joins. Only
## the bases are kept here too, so that they stand while their owners are away.

const Mends := preload("res://scripts/coop/mends.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Ledger := preload("res://scripts/survival/kit_ledger.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Drops := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Events := preload("res://scripts/world_gen/event_rules.gd")
const Jobs := preload("res://scripts/bounties/job_rules.gd")
const Rescues := preload("res://scripts/survivors/rescue_rules.gd")
const Stories := preload("res://scripts/missions/story_rules.gd")
const Settled := preload("res://scripts/settlements/settlement_rules.gd")
const Stock := preload("res://scripts/world_gen/stock/world_stock.gd")
const Swaps := preload("res://scripts/trade/swap_rules.gd")
const Matches := preload("res://scripts/matches/match_rules.gd")
const Walls := preload("res://scripts/coop/base_walls.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Book := preload("res://scripts/coop/base_book.gd")
const Raids := preload("res://scripts/coop/raid_desk.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const ClanDesk := preload("res://scripts/clans/clan_desk.gd")

const SLACK := 1.4  # Poses arrive a moment late.
const ROWS_AT_ONCE := 4  # Bases that somebody new is told of in one tick.
const TELL_WAIT := 4.0  # Seconds that an owner's game has to say it has heard what happened.
const TELLS := 4  # A game that never answers is taken at its word after that.

var host: Node  # dedicated_server.gd
var zone: Node3D
var kits := Ledger.new()
var holdouts := Holdouts.new()
var drops := Drops.new()
var events := Events.new()
var jobs := Jobs.new()
var rescues := Rescues.new()
var stories := Stories.new()
var settled := Settled.new()
var stock := Stock.new()
var walls := Walls.new()
var attacks := Attacks.new()
var matches := Matches.new()
var swaps := Swaps.new()
var book := Book.new()
var raids := Raids.new()
var clans := ClanDesk.new()
var _owed: Dictionary[int, Array] = {}  # Who -> the bases they have not been told of yet.


static func serve(server: Node, ground: Node3D) -> Node:
	var made := new()
	made.name = "SharedDesk"
	made.host = server
	made.zone = ground
	made.holdouts.setup(server, ground)
	made.drops.setup(server, ground, server.world_clock)
	made.holdouts.spill = func(rows: Array, from: Vector3, spot: Vector3) -> void: made.drops.loot.spill(rows, from, spot)
	made.events.setup(server, ground, server.world_clock, func(rows: Array, from: Vector3, spot: Vector3) -> void: made.drops.loot.spill(rows, from, spot))
	made.jobs.setup(server, ground, made.events.spill, func(site: int) -> bool: return made.holdouts.rows.get(site, {}).get("phase", 0) == Holdouts.Phase.DONE)
	made.rescues.setup(server, ground)
	made.stories.setup(server, ground, made.events.spill, func(at: Vector3, reach: float) -> void: WorldStimuli.crash(ground.to_global(at), reach), func(who: int, amount: float) -> void:
		if server._by_id.has(who):
			server.hurt_player(server._by_id[who], amount))
	made.rescues.wanted = made.stories.wanted
	made.settled.setup(server, ground, server.world_time_hours, server.wound)
	made.walls.setup(server, ground)
	made.attacks.setup(server, ground)
	made.attacks.bases = func() -> Dictionary: return made.walls.standing
	made.attacks.owner_spot = made._fighter_spot
	made.attacks.tell_bites = func(whose: int, rows: Array) -> void:
		made.damage(whose, rows, "")
	made.attacks.wound = server.wound
	made.attacks.siege.clock = server.world_clock
	made.attacks.siege.day = func() -> float: return ground.atmosphere.day_length_seconds
	made.attacks.siege.hands = made._hands
	made.attacks.siege.spill = func(what: Array, from: Vector3, spot: Vector3) -> void: made.drops.loot.spill(what, from, spot)
	made.attacks.absent = func(whose: int) -> bool: return whose < 0
	made.raids.setup(made)
	if server.insecure:
		made.book.path = ""  # A test starts with an empty world and leaves nothing behind.
		made.stock.path = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bases="):
			made.book.path = arg.trim_prefix("--bases=")
		elif arg.begins_with("--stock="):
			made.stock.path = arg.trim_prefix("--stock=")
	made.book.on_evicted = made._evicted
	made.book.load_all(now())
	made.stock.load_all(now())
	made.matches.where = made._fighter_spot
	made.matches.moved = made._send_fighter
	made.matches.tell = func(id: int, words: Dictionary) -> void:
		if server._by_id.has(id):
			made._tell(server._by_id[id], {"op": "ow_duel"}.merged(words))
	made.matches.shout = func(words: Dictionary) -> void: made._tell_all({"op": "ow_duel"}.merged(words))
	made.swaps.where = made._fighter_spot
	made.swaps.busy = made.matches.fighting
	made.swaps.tell = func(id: int, words: Dictionary) -> void: made.tell_id(id, {"op": "ow_swap"}.merged(words))
	made.clans.tell = func(id: int, words: Dictionary) -> void: made.tell_id(id, {"op": "ow_clan"}.merged(words))
	made.clans.name_of = func(id: int) -> String: return String(server._by_id[id].get("name", "Survivor")) if server._by_id.has(id) else "Survivor"
	made.clans.uid_of = func(id: int) -> String: return String(server._by_id[id].get("uid", "")) if server._by_id.has(id) else ""
	made.add_child(made.walls)
	return made


func tick(delta: float) -> void:
	walls.tick(delta)
	raids.tick(delta)
	book.tick(delta)
	_tell_owed()
	var spots: Array = host._by_id.values().map(func(rec: Dictionary) -> Vector3: return _spot(rec))
	if holdouts.tick(delta, spots, _people()):
		_tell_all(_holdout_words())
	if drops.tick(delta, spots):
		_tell_all({"op": "ow_air", "lays": true, "rows": drops.pack()})
	if events.tick(delta):
		_tell_all({"op": "ow_job", "event": events.pack()})
	var standing := {}
	for rec: Dictionary in host._by_id.values():
		if not rec["downed"]:
			standing[int(rec["id"])] = _spot(rec)
	_tell_jobs(jobs.tick(delta, standing))
	_tell_rescues(rescues.tick(delta, spots))
	_tell_stories(stories.tick(delta, _people()))
	if settled.tick(delta, spots):
		_tell_all({"op": "ow_town", "rows": settled.pack()})
	drops.loot.flush(func(words: Dictionary) -> void: _tell_all({"op": "ow_air"}.merged(words)))
	stock.tick(delta, spots)
	for words in Stock.told_of(stock.news()):
		_tell_all({"op": "ow_box"}.merged(words))
	if attacks.tick(delta, spots):
		_tell_all({"op": "ow_base", "do": "attacks", "rows": attacks.pack()})
	if attacks.siege.news:
		attacks.siege.news = false
		_tell_all(_night())
	swaps.tick(delta)
	if matches.tick(delta):
		_tell_all({"op": "ow_duel", "rows": matches.pack()})


## The hordes that were sent for bases, and the crates after them.
func _night() -> Dictionary:
	return {"op": "ow_base", "do": "siege"}.merged(attacks.siege.pack())


## How many of those who live at a base are in the world.
func _hands(whose: int) -> int:
	var row: Dictionary = known().get(whose, {})
	return host._by_id.values().filter(func(rec: Dictionary) -> bool: return Rules.lets_in(row, rec.get("uid", ""))).size()


## Everybody: id -> [where, whether they stand].
func _people() -> Dictionary:
	var found := {}
	for id: int in host._by_id:
		found[id] = [_spot(host._by_id[id]), not host._by_id[id].get("downed", false)]
	return found


func _holdout_words() -> Dictionary:
	return {"op": "ow_hold", "rows": holdouts.pack(), "jobs": holdouts.pack_jobs(), "doors": holdouts.doors.pack()}


static func now() -> int:
	return int(Time.get_unix_time_from_system())


## Every base there is: number -> row. Those whose owners are away have numbers below zero.
func known() -> Dictionary[int, Dictionary]:
	var found := book.absent()
	for id: int in host._by_id:
		if host._by_id[id].has("base"):
			found[id] = host._by_id[id]["base"]
	return found


func known_rows() -> Array:
	return known().values()


func tell_id(id: int, words: Dictionary) -> void:
	if host._by_id.has(id):
		_tell(host._by_id[id], words)


## A base was hit by infected or by a player: [part, how hard]. The game of its owner has the say
## while it is here, and the book while it is not.
func damage(whose: int, rows: Array, by: String) -> void:
	if whose > 0:
		tell_id(whose, {"op": "ow_base", "do": "bites", "rows": rows, "by": by})
		return
	var base: Node3D = walls.standing.get(whose)
	if base == null:
		return
	var was := book.row_of(whose)
	for row: Array in rows:
		var whole: float = base.part_hp(row[0])
		if whole > 0.0:
			book.wear(whose, row[0], float(row[1]) * Catalog.BITE / whole * 100.0, by, now())
	_spread_absent(whose, was)


func _spread_absent(whose: int, was: Dictionary) -> void:
	var row := book.row_of(whose)
	if row != was:
		_tell_all({"op": "ow_base", "do": "row", "id": whose, "row": row})


## A few at a time, so that a world full of bases does not choke anybody's line.
func _tell_owed() -> void:
	for id: int in _owed.keys():
		if not host._by_id.has(id) or _owed[id].is_empty():
			_owed.erase(id)
			continue
		var all := known()
		for i in mini(ROWS_AT_ONCE, _owed[id].size()):
			var whose: int = _owed[id].pop_back()
			if all.has(whose) and whose != id:
				_tell(host._by_id[id], {"op": "ow_base", "do": "row", "id": whose, "row": all[whose]})


## Somebody has left the world. Their base stays.
func left(rec: Dictionary) -> void:
	var id := int(rec["id"])
	jobs.leave(id)
	stories.leave(id)
	swaps.gone(id)
	raids.gone(id)
	_owed.erase(id)
	if not rec.has("base") or book.number_of(rec["uid"]) != id:
		return
	var number := book.leave(rec["uid"], now())
	_renamed(id, number)
	_tell_all({"op": "ow_base", "do": "row", "id": number, "row": book.row_of(number)})


func _renamed(from: int, to: int) -> void:
	walls.renamed(from, to)
	attacks.renamed(from, to)
	raids.renamed(from, to)


## Where somebody is who could fight, or Vector3.INF.
func _fighter_spot(id: int) -> Vector3:
	var rec: Dictionary = host._by_id.get(id, {})
	return Vector3.INF if rec.is_empty() or rec.get("downed", false) or rec.get("in_pod", false) or not is_instance_valid(rec.get("body")) else _spot(rec)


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
		"ow_air":
			_handle_drops(rec, data)
		"ow_box":
			_handle_stock(rec, data)
		"ow_job":
			_handle_event(rec, data)
		"ow_folk":
			_handle_rescue(rec, data)
		"ow_story":
			_handle_story(rec, data)
		"ow_town":
			_handle_settled(rec, data)
		"ow_fight":
			raids.hit(rec, data)
		"ow_swap":
			swaps.handle(int(rec["id"]), data)
		"ow_clan":
			if rec.get("uid", "") == "" and data.has("k"):
				rec["uid"] = ClanPass.uid_of(data["k"])
			if rec.get("uid", "") != "":
				clans.hear(int(rec["id"]), rec["uid"], String(rec.get("name", "Survivor")), data)
		"ow_duel":
			# Who they are to the others is known from their secret. Without one it is only a claim.
			matches.handle(int(rec["id"]), data.merged({"u": rec["uid"]}, true) if rec.get("uid", "") != "" else data)


## Where to wake up at somebody's bunk, or Vector3.INF if they may not.
func bunk_for(rec: Dictionary, peer: int) -> Vector3:
	var row: Dictionary = known().get(peer, {})
	return Rules.bunk_of(row) if not row.is_empty() and Rules.lets_in(row, rec.get("uid", "")) else Vector3.INF


func _handle_base(rec: Dictionary, data: Dictionary) -> void:
	var id := int(rec["id"])
	match data.get("do"):
		"hello":
			rec["tells"] = 0
			_tell_news(rec)
			var here := _spot(rec)
			var all := known()
			var order: Array = all.keys()
			order.sort_custom(func(a: int, b: int) -> bool: return here.distance_squared_to(WorldNet.vec3(all[a]["at"])) > here.distance_squared_to(WorldNet.vec3(all[b]["at"])))
			_owed[id] = order
			_tell(rec, {"op": "ow_base", "do": "attacks", "rows": attacks.pack()})
			_tell(rec, _night())
		"row":
			var row := Rules.clean(data.get("row"))
			if row.is_empty() or row["uid"] != rec.get("uid", "") or zone.in_camp(zone.to_global(WorldNet.vec3(row["at"]))):
				return
			# Their game does not know yet what happened while they were away.
			if not book.news_for(row["uid"]).is_empty():
				if Time.get_ticks_msec() - int(rec.get("news_at", -1000000)) < TELL_WAIT * 1000.0:
					return
				if int(rec.get("tells", 0)) < TELLS:
					_tell_news(rec)
					return
			var before := book.number_of(row["uid"])
			if not book.hear(row, id, now()):
				return
			rec["base"] = row
			if before < 0:
				_renamed(before, id)
				_tell_all({"op": "ow_base", "do": "gone", "id": before})
			_tell_all({"op": "ow_base", "do": "row", "id": id, "row": row}, rec)
		"gone":
			if rec.get("uid", "") != "" and book.number_of(rec["uid"]) < 0 and book.news_for(rec["uid"]).is_empty():
				# They have taken it down while they were not in this world.
				_tell_all({"op": "ow_base", "do": "gone", "id": book.number_of(rec["uid"])})
				raids.forget_base(book.number_of(rec["uid"]))
				book.drop(rec["uid"])
			if rec.erase("base"):
				raids.forget_base(id)
				book.drop(rec["uid"])
				_tell_all({"op": "ow_base", "do": "gone", "id": id}, rec)
		"heard":
			if ClanPass.number(data.get("n")) and ClanPass.number(data.get("rev")) and rec.get("uid", "") != "":
				book.told(rec["uid"], int(data["n"]), int(data["rev"]))
				if not book.news_for(rec["uid"]).is_empty() and int(rec.get("tells", 0)) < TELLS:
					_tell_news(rec)  # More has happened since.
		"rest":
			if _at_home(rec, int(data["of"]) if ClanPass.number(data.get("of")) else 0):
				rec["health"] = Mends.full(rec)
				_tell(rec, {"op": "ow_base", "do": "rested"})
		"strike":
			raids.strike(rec, data)
		"meddle":
			if ClanPass.number(data.get("id")) and data.get("what") is String and not rec["downed"]:
				attacks.siege.meddle(int(data["id"]), data["what"], _spot(rec), SLACK)
		"relief":
			if ClanPass.number(data.get("id")) and not rec["downed"]:
				attacks.siege.open(int(data["id"]), _spot(rec), SLACK)
		"rank_raid":
			if rec.has("base") and not rec["downed"]:
				var held: Dictionary = rec["base"]
				if int(held.get("rank", Tiers.LAST)) < Tiers.LAST and held.get("raid_held") != true:
					attacks.siege.call_rank_raid(id)
		"ask":
			if ClanPass.number(data.get("to")) and int(data["to"]) < 0:
				_answer_for(int(data["to"]), rec, data)
				return
			var other := _other(rec, data)
			if other.is_empty() or not other.has("base") or rec.get("uid", "") == "" or rec["downed"] or not data.get("what") in Rules.ASKS:
				return
			if _spot(rec).distance_to(WorldNet.vec3(other["base"]["at"])) > Rules.REACH + SLACK:
				_tell(rec, {"op": "ow_base", "do": "answer", "id": other["id"], "n": data.get("n"), "ok": false, "why": "Too far from the base"})
				return
			var words := {"op": "ow_base", "do": "ask", "id": id, "uid": rec["uid"]}
			for part: String in ["what", "n", "kind", "bay", "tier", "locked", "hardware", "scrap", "part", "farm", "off", "path", "put", "food", "from", "to", "branch", "prod", "slot", "on", "text", "gate_side", "wall_shape", "paint", "yard_flag", "sign", "lift"]:
				if data.has(part):
					words[part] = data[part]
			_tell(other, words)
		"answer":
			var other := _other(rec, data)
			if other.is_empty():
				return
			var words := {"op": "ow_base", "do": "answer", "id": id}
			for part: String in ["n", "ok", "why", "hardware", "scrap", "got", "crop", "put", "food", "wood"]:
				if data.has(part):
					words[part] = data[part]
			_tell(other, words)


## What happened to somebody's base while they were away. From here on it stays as it is until their
## game has the say.
func _tell_news(rec: Dictionary) -> void:
	var uid: String = rec.get("uid", "")
	if uid == "" or book.number_of(uid) >= 0:
		return
	book.hold(uid, TELL_WAIT)
	var news := book.news_for(uid)
	if not news.is_empty():
		rec["news_at"] = Time.get_ticks_msec()
		rec["tells"] = int(rec.get("tells", 0)) + 1
		_tell(rec, {"op": "ow_base", "do": "away"}.merged(news))


func _evicted(number: int) -> void:
	raids.forget_base(number)
	_tell_all({"op": "ow_base", "do": "gone", "id": number})


## The owner is away, so there is nobody to ask but the book.
func _answer_for(whose: int, rec: Dictionary, data: Dictionary) -> void:
	var row := book.row_of(whose)
	var reply := {"op": "ow_base", "do": "answer", "id": whose, "n": data.get("n"), "ok": false, "why": "", "hardware": 0, "scrap": 0}
	if row.is_empty() or rec.get("uid", "") == "" or rec["downed"] or not data.get("what") in Rules.ASKS:
		return
	var mate := Rules.lets_in(row, rec["uid"])
	if _spot(rec).distance_to(WorldNet.vec3(row["at"])) > Rules.REACH + SLACK:
		reply["why"] = "Too far from the base"
	elif data["what"] == "loot":
		var got := book.take(whose, rec["name"], now()) if _at_vault(whose, rec) else Vector2i.ZERO
		reply.merge({"ok": got != Vector2i.ZERO, "hardware": got.x, "scrap": got.y, "why": "" if got != Vector2i.ZERO else "Nothing left here"}, true)
	elif not mate:
		reply["why"] = "%s is away" % row["owner"]
	elif data["what"] == "gate":
		book.lock_gate(whose, data.get("locked") == true)
		reply["ok"] = true
	elif data["what"] == "mend" and (data.get("part") is String and (data["part"] == "" or Catalog.is_part(data["part"]))):
		reply["ok"] = book.mend(whose, data["part"], rec["name"], now())
		reply["why"] = "" if reply["ok"] else "Already repaired"
	elif data["what"] == "brace" and data.get("part") is String and Catalog.is_part(data["part"]):
		reply["ok"] = book.brace(whose, data["part"])
		reply["why"] = "" if reply["ok"] else "Nothing left to do there"
	else:
		reply["why"] = "That has to wait until %s is back" % row["owner"]
	_tell(rec, reply)
	_spread_absent(whose, row)


## Health is the server's, so it checks who rests: in a home where they may, in peace.
func _at_home(rec: Dictionary, whose: int) -> bool:
	var base: Node3D = walls.standing.get(whose)
	var row: Dictionary = known().get(whose, {})
	if base == null or row.is_empty() or rec.get("downed", false) or not Rules.lets_in(row, rec.get("uid", "")):
		return false
	var home := Catalog.home_of(row["bays"])
	if home < 0 or base.stage_of("b%d" % home) == 2 or _spot(rec).distance_to(Rules.bunk_of(row)) > Catalog.STATION_REACH + 1.6 + SLACK:
		return false
	for zombie: Variant in host._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and zone.to_local(zombie.global_position).distance_to(_spot(rec)) < Catalog.CROWD:
			return false
	return true


## Whoever takes what fell out of a vault has to stand in front of it.
func _at_vault(whose: int, rec: Dictionary) -> bool:
	var base: Node3D = walls.standing.get(whose)
	if base == null or base._bay_with("vault") < 0:
		return false
	return _spot(rec).distance_to(base.bay_spot(base._bay_with("vault"))) < Catalog.STATION_REACH + 2.0 + SLACK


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
			_tell(rec, _holdout_words())
		"start":
			if not rec["downed"] and ClanPass.number(data.get("i")) and holdouts.start(int(data["i"]), _spot(rec), SLACK):
				_tell_all(_holdout_words())
		"job":
			if not rec["downed"] and ClanPass.number(data.get("i")) and data.get("what") is String and holdouts.work(int(data["i"]), data["what"], int(rec["id"]), _spot(rec), _people(), SLACK):
				_tell_all(_holdout_words())
		"pry":
			if not rec["downed"] and ClanPass.number(data.get("i")) and holdouts.doors.pry(int(data["i"]), int(rec["id"]), data.get("on") is bool and data["on"], _spot(rec), SLACK):
				_tell_all(_holdout_words())


func _handle_drops(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_air", "lays": true, "takes": true, "rows": drops.pack()})
			for words: Dictionary in drops.loot.whole():
				_tell(rec, {"op": "ow_air"}.merged(words))
		"put":
			# Also from somebody who has just gone down with it in their hands.
			if Time.get_ticks_msec() - int(rec.get("put_at", -1000)) >= 400 and drops.loot.lay(data.get("row"), data.get("at"), _spot(rec)):
				rec["put_at"] = Time.get_ticks_msec()
		"take":
			if ClanPass.number(data.get("id")) and not rec["downed"]:
				var id := int(data["id"])
				if not drops.loot.take(id, int(rec["id"]), _spot(rec), SLACK) and not drops.loot.things.has(id):
					_tell(rec, {"op": "ow_air", "do": "gone", "ids": [id], "by": 0})
		"open":
			if not rec["downed"] and ClanPass.number(data.get("kind")) and ClanPass.number(data.get("part")) and drops.open(int(data["kind"]), int(data["part"]), _spot(rec), SLACK):
				_tell_all({"op": "ow_air", "lays": true, "rows": drops.pack()})


## The crates of the world event, see event_rules.gd.
func _handle_event(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_job", "event": events.pack()})
		"open":
			if not rec["downed"] and ClanPass.number(data.get("part")) and events.ask(int(data["part"]), _spot(rec), SLACK):
				_tell_all({"op": "ow_job", "event": events.pack()})
		"jobs":
			jobs.hold(int(rec["id"]), data.get("held"))
			_tell(rec, {"op": "ow_job", "jobs": jobs.pack(), "did": []})
		"job":
			if not rec["downed"] and ClanPass.number(data.get("id")) and jobs.report(int(rec["id"]), int(data["id"]), _spot(rec), SLACK):
				_tell_jobs(false)


## The contracts that are taken, and those that have just been done, see job_rules.gd.
func _tell_jobs(news: bool) -> void:
	var done := jobs.take_done()
	if news or not done.is_empty():
		_tell_all({"op": "ow_job", "jobs": jobs.pack(), "did": done})


## The people who are trapped somewhere, see rescue_rules.gd.
func _handle_rescue(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_folk", "rows": rescues.pack(), "freed": []})
		"free":
			if not rec["downed"] and ClanPass.number(data.get("id")) and rescues.get_out(int(rec["id"]), int(data["id"]), _spot(rec), SLACK):
				_tell_rescues(false)


func _tell_rescues(news: bool) -> void:
	var freed := rescues.take_freed()
	for row: Array in freed:
		stories.got_out(row[0])
	if news or not freed.is_empty():
		_tell_all({"op": "ow_folk", "rows": rescues.pack(), "freed": freed})


## Where everybody is in the missions with a story, and what is done of them, see story_rules.gd.
func _handle_story(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"legs":
			stories.hold(int(rec["id"]), data.get("held"))
			_tell(rec, {"op": "ow_story", "legs": stories.pack(), "did": []})
		"leg":
			if not rec["downed"] and ClanPass.number(data.get("leg")) and ClanPass.number(data.get("part")) and stories.report(int(rec["id"]), int(data["leg"]), int(data["part"]), _spot(rec), SLACK):
				_tell_stories(true)


func _tell_stories(news: bool) -> void:
	var done := stories.take_done()
	if news or not done.is_empty():
		_tell_all({"op": "ow_story", "legs": stories.pack(), "did": done})


## The groups of people who live somewhere, see settlement_rules.gd.
func _handle_settled(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			_tell(rec, {"op": "ow_town", "rows": settled.pack()})
		"give", "hurt", "stock":
			var done: bool = not rec["downed"] and settled.asked(data, _spot(rec), SLACK)
			if done:
				_tell_all({"op": "ow_town", "rows": settled.pack()})
			if data["do"] == "give":
				_tell(rec, {"op": "ow_town", "do": "took" if done else "no", "n": int(data["n"]) if ClanPass.number(data.get("n")) else 0})


func _handle_stock(rec: Dictionary, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			for words in stock.whole():
				_tell(rec, {"op": "ow_box"}.merged(words))
		"open":
			if rec["downed"] or not stock.asked(data, _spot(rec), SLACK, drops.loot):
				_tell(rec, {"op": "ow_box", "do": "no", "key": data.get("key")})


func _other(rec: Dictionary, data: Dictionary) -> Dictionary:
	var to := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	return host._by_id.get(to, {}) if to != int(rec["id"]) else {}


func _spot(rec: Dictionary) -> Vector3:
	return zone.to_local(rec["body"].global_position)


func _tell(rec: Dictionary, words: Dictionary) -> void:
	host._link.send_to(rec["peer"], words, true)


func _tell_all(words: Dictionary, but: Dictionary = {}) -> void:
	host._link.broadcast(words, true, but.get("peer"))
