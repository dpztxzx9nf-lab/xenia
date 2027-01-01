extends Node3D
## The bounty boards: one beside every Black Market stall, with a few short contracts that change
## every half hour. A player takes up to three, does them in any order and is paid at any board.
##
## What hangs where follows from the clock, see job_plan.gd. Whether a contract is done is for
## whoever runs the world to say, see job_rules.gd, and then it is done for everybody who holds it.
## Each of them is paid. This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Plan := preload("res://scripts/bounties/job_plan.gd")
const Rules := preload("res://scripts/bounties/job_rules.gd")
const Board := preload("res://scripts/bounties/bounty_board.gd")
const Ui := preload("res://scripts/bounties/board_ui.gd")
const Lost := preload("res://scripts/bounties/lost_crate.gd")
const Save := preload("res://scripts/bounties/bounties_save.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Registry := Plan.Registry
const Kind := Plan.Kind

const LET_GO := 3.0
const ASK_AGAIN := 2.0
const AHEAD := 60.0
const OWED_MOST := 12
const TINT := Color("8FE3C8")
const GOLD := Color("F7B317")
const TAG_FROM := 30.0

signal changed()

var world: Node
var zone: Node3D
var player: CharacterBody3D
var rules := Rules.new()
var boards: Array[Board] = []
var prompt := LootHud.new()
var ui := Ui.new()

var held: Dictionary[int, bool] = {}  # contract -> whether it is done and only has to be paid.
var parts: Array[String] = []  # Attachments that were earned and are not on a gun yet.
var foes: Array = []  # As the rules have them.
var on: Dictionary[int, Array] = {}  # contract -> everybody who has it.

var _window := -1
var _seen: Array[int] = []  # What this player has had of the papers that hang now.
var _crates: Dictionary[int, Lost] = {}
var _told: Array = []
var _me := -1
var _teller := -1
var _handing := -1  # What is being handed over just now.
var _ask_wait := 0.0
var _slow := 0.0
var _at: Board
var _health := 0.0


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Bounties"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	rules.setup(world, zone, _throw_out, _is_held)
	add_child(prompt)
	ui.setup(self)
	add_child(ui)
	var rows := Plan.boards()
	for i in rows.size():
		var board := Board.new()
		add_child(board)
		board.setup(i, rows[i]["at"], rows[i]["covered"])
		boards.append(board)
	_load()


func _exit_tree() -> void:
	ui.close()
	for id in held:
		News.forget(_news_id(id))
	Board.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _clock() -> float:
	return float(zone.atmosphere._seconds) if zone.get("atmosphere") else 0.0


func seconds_left() -> float:
	return Plan.left_of(_clock())


func _process(delta: float) -> void:
	var now := Plan.window_of(_clock())
	if now != _window:
		_turn_over(now)
	_tick_shared(delta)
	for id: int in _crates.keys():
		if not _crates[id].tick(delta):
			_crates[id].queue_free()
			_crates.erase(id)
	_ask_wait -= delta
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		_mind_foes()
		_think_ahead()
	if not ui.is_open():
		return
	if player.health < _health - 0.5 or player.dying or player.in_match or Boot.map_open or not is_instance_valid(_at) or _gap(_at) > LET_GO:
		ui.close()
	_health = player.health


## New papers go up, and what somebody has taken they keep.
func _turn_over(now: int) -> void:
	var first := _window < 0
	_window = now
	_seen = _seen.filter(func(id: int) -> bool: return id / 64 == now)
	_pin()
	if not first:
		News.over(&"boards", "New bounties", "Fresh papers at every Black Market stall", "bounties")
		_keep()
	ui.refresh()


## The next papers are written one at a time, so that nobody sees a slow frame when they all go up.
func _think_ahead() -> void:
	if seconds_left() > AHEAD:
		return
	for board in boards:
		for i in Plan.count_of(board.number):
			var id := Plan.number(_window + 1, board.number, i)
			if not Plan.is_drawn(id):
				Plan.of(id)
				return


func _pin() -> void:
	for board in boards:
		board.pin(Plan.on_board(board.number, _window), func(id: int) -> bool: return id in _seen)


# The key

func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return "Bounties" if ui.is_open() else prompt.offered()


func tick_key(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(player)
	if free and not ui.is_open():
		for board in boards:
			if _gap(board) < LET_GO - 0.2:
				look.thing(board, board)
		for id: int in _crates:
			if not _crates[id].open:
				look.thing(id, _crates[id].crate)
	var found: Variant = look.take()
	if found == null:
		prompt.offer("", "")
	elif found is Board:
		var paid := held.values().count(true)
		prompt.offer(key, "Read the bounty board", TINT, "%d to collect" % paid if paid > 0 else "%d contracts" % _left_on(found))
		if pressed:
			prompt.offer("", "")
			open_at(found)
	else:
		prompt.offer(key, "Open Lost Supply Crate", GOLD)
		if pressed and _ask_wait <= 0.0:
			player.act("loot")
			_report(found)


func _left_on(board: Board) -> int:
	return Plan.on_board(board.number, _window).filter(func(job: Dictionary) -> bool: return job["id"] not in _seen).size()


func _gap(board: Board) -> float:
	var out := board.front() - player.global_position
	return Vector2(out.x, out.z).length() if absf(out.y) < 2.2 else INF


func open_at(board: Board) -> bool:
	if _gap(board) > LET_GO or player.dying:
		return false
	_at = board
	_health = player.health
	ui.open(Plan.boards()[board.number]["name"])
	return true


# What the board says

func hint() -> String:
	return "You hold %d of %d. Paid at any board. When others hold the same one, it counts for all of you" % [_open_ones().size(), Rules.MOST]


func _open_ones() -> Array:
	return held.keys().filter(func(id: int) -> bool: return not held[id])


## {id, label, detail, pays, tint, button, can, main}, what can be settled here and now first.
func board_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: int in held:
		if held[id]:
			rows.append(_row(id, "pay", "Collect", true, true, GOLD, "Done"))
	for i in parts.size():
		var gun := String(player.weapon)
		var fits := _fits(parts[i])
		rows.append({"id": "part:%d" % i, "label": Registry.label_of(parts[i]), "detail": "Yours. " + ("It goes on the %s in your hands" % Weapons.spec(gun)["label"] if fits else "Draw a gun that it fits and that has none"),
			"pays": Registry.SPECS[parts[i]]["effect"], "tint": GOLD, "button": "Fit it", "can": fits, "main": true})
	var later: Array[Dictionary] = []
	for id: int in held:
		if held[id]:
			continue
		var why := _hand_words(id)
		if why == "ready":
			rows.append(_row(id, "hand", "Hand over", true, true, TINT))
		else:
			later.append(_row(id, "drop", "Give up", true, false, TINT, "Taken" + why))
	if _at:
		for job in Plan.on_board(_at.number, _window):
			if job["id"] not in _seen:
				var full := _open_ones().size() >= Rules.MOST
				var room: bool = job["kind"] != Kind.DELIVERY or world.logistics.pack.room_for({"id": Plan.PARCEL, "n": 1}) > 0
				rows.append(_row(job["id"], "take", "Hands full" if full else "Take it" if room else "Pack full", not full and room, true, Glass.INK))
	rows.append_array(later)
	return rows


func _row(id: int, deed: String, button: String, can: bool, main: bool, tint: Color, state := "") -> Dictionary:
	var job := Plan.of(id)
	var detail: String = job["line"]
	var away := _away(job["at"])
	if deed != "pay" and job["kind"] != Kind.HUNT or deed == "take":
		detail += ". %s away" % away
	var with := others_on(id)
	if not with.is_empty() and deed != "pay":
		detail += "\nAlso on it: %s" % ", ".join(with)
	return {"id": "%s:%d" % [deed, id], "label": job["title"] if state == "" else "%s  ·  %s" % [job["title"], state], "detail": detail, "pays": "Pays " + Plan.pay_words(job),
		"tint": tint, "button": button, "can": can, "main": main}


func _away(at: Vector3) -> String:
	var here := zone.to_local(player.global_position)
	var gap := Vector2(at.x - here.x, at.z - here.z).length()
	return "%d m" % snappedi(roundi(gap), 10) if gap < 995.0 else "%.1f km" % (gap / 1000.0)


## The names of the others who hold it.
func others_on(id: int) -> PackedStringArray:
	var names := PackedStringArray()
	for who: int in on.get(id, []):
		if who != _me and world.remotes.has(who):
			names.append(world._survivor_name(who))
	return names


## "ready" when it can be handed over at this board, or else how far it has come.
func _hand_words(id: int) -> String:
	var job := Plan.of(id)
	match job["kind"]:
		Kind.HUNT:
			var got := int(world.wildlife.pelts.get(job["what"], 0)) if world.get("wildlife") else 0
			return "ready" if got >= job["many"] else ", %d of %d" % [got, job["many"]]
		Kind.DELIVERY:
			if world.logistics.pack.count(Plan.PARCEL) < 1:
				return ", but the parcel is gone"
			return "ready" if _at and _at.number == job["to"] else ""
	return ""


# Settling it

## Whatever a row stands for. Only at a board.
func settle(row: String) -> bool:
	if _at == null or _gap(_at) > LET_GO:
		return false
	var what := row.get_slice(":", 0)
	var id := int(row.get_slice(":", 1))
	var done := false
	match what:
		"take":
			done = take(id)
		"drop":
			done = drop(id)
		"hand":
			done = held.has(id) and _hand_words(id) == "ready"
			if done and _ask_wait <= 0.0:
				_handing = id
				_report(id)
		"pay":
			done = collect(id)
		"part":
			done = id < parts.size() and _fit(id)
	player._audio.play_cue("buy" if done else "deny")
	return done


func take(id: int) -> bool:
	if _open_ones().size() >= Rules.MOST or held.has(id) or id in _seen or not Plan.is_number(id) or id / 64 != _window:
		return false
	var job := Plan.of(id)
	if job["kind"] == Kind.DELIVERY and world.logistics.pack.add(Plan.PARCEL) < 1:
		return false
	held[id] = false
	_seen.append(id)
	_mark(id)
	_changed()
	return true


func drop(id: int) -> bool:
	if not held.has(id) or held[id]:
		return false
	_take_parcel(id)
	_forget(id)
	_changed()
	return true


func _take_parcel(id: int) -> void:
	if Plan.of(id)["kind"] == Kind.DELIVERY:
		var pack: RefCounted = world.logistics.pack
		pack.take(pack.find(Plan.PARCEL))


func _forget(id: int) -> void:
	held.erase(id)
	News.forget(_news_id(id))
	if _crates.has(id) and not _crates[id].open:
		_crates[id].queue_free()
		_crates.erase(id)


## Thrown onto the ground in front of the board, for this player alone. An attachment is fitted here.
func collect(id: int) -> bool:
	if not held.get(id, false):
		return false
	var job := Plan.of(id)
	held.erase(id)
	var rows: Array = (job["pays"] as Array).duplicate(true)
	if job["plan"]:
		rows.append(["blueprint", 1])
	Spill.burst(world, _at.to_global(Vector3(0, 1.0, 0.3)), rows, "Bounty")
	if job["part"] != "" and parts.size() < OWED_MOST:
		parts.append(job["part"])
		_fit(parts.size() - 1)
	if is_instance_valid(world.trading) and is_instance_valid(world.trading.market):
		world.trading.market.note_job(_at.number)
	_changed()
	return true


func _mods() -> Node3D:
	return get_tree().get_first_node_in_group("weapon_mods") as Node3D


func _fits(part: String) -> bool:
	var gun := String(player.weapon)
	return gun != "" and _mods() != null and Registry.fits(gun, part) and not _mods().built(gun, part)


func _fit(i: int) -> bool:
	if not _fits(parts[i]) or not _mods().grant_built(String(player.weapon), parts[i]):
		return false
	prompt.toast("%s fitted to the %s" % [Registry.label_of(parts[i]), Weapons.spec(String(player.weapon))["label"]], GOLD)
	parts.remove_at(i)
	_keep()
	return true


func _changed() -> void:
	_pin()
	_say_held()
	_keep()
	ui.refresh()
	changed.emit()


# Out in the world

static func _news_id(id: int) -> StringName:
	return StringName("job:%d" % id)


## On the map, and whatever has to be there.
func _mark(id: int) -> void:
	var job := Plan.of(id)
	News.tell(_news_id(id), {"title": job["title"], "line": job["line"], "at": job["at"], "tint": TINT, "say": false, "waits": false})
	if job["kind"] == Kind.CRATE and not _crates.has(id):
		var crate := Lost.new()
		add_child(crate)
		crate.setup(id, job["at"])
		_crates[id] = crate


## The named ones wear their name, for everybody, and the mark on the map goes with them.
func _mind_foes() -> void:
	for row: Array in foes:
		var body: Node3D = world._zombies.get(row[1])
		if not is_instance_valid(body):
			continue
		var job := Plan.of(row[0])
		if job["kind"] == Kind.TARGET and not body.has_node(^"Named"):
			var tag := Tag.over(body, job["who"], Vector3(0, 2.05, 0), Color("FFB38A"))
			tag.name = "Named"
			tag.visibility_range_end = TAG_FROM
		if held.has(row[0]) and not held[row[0]]:
			News.tell(_news_id(row[0]), {"at": zone.to_local(body.global_position)})


func _is_held(site: int) -> bool:
	var there: Node = world.get("holdouts")
	if there == null:
		return false
	if _runs_world():
		return there.rules.rows.get(site, {}).get("phase", 0) == there.rules.Phase.DONE
	return there.active == site and there.phase == there.Phase.DONE


func _throw_out(rows: Array, from: Vector3, spot: Vector3) -> void:
	if _runs_world():
		world.supply_drops.spill(rows, from, spot)
	else:
		world.supply_drops.spill_here(rows, from)


# With everybody else in the world

func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		foes = []
		on.clear()
		if not _runs_world():
			rules.forget()
		_say_held()
	if me != 0 and not _runs_world():
		return
	var here := {_me: zone.to_local(player.global_position)} if not player.dying else {}
	for who: int in world.remotes:
		here[who] = zone.to_local(world.remotes[who].global_position)
	for who: int in rules.everyone():
		if who != _me and not world.remotes.has(who):
			rules.leave(who)
	var news := rules.tick(delta, here)
	_flush(news)


func _flush(news: bool) -> void:
	var done := rules.take_done()
	if news:
		_hear(rules.pack())
	if not done.is_empty():
		_hear_done(done)
	if _runs_world() and (news or not done.is_empty()):
		_send({"jobs": rules.pack(), "did": done})


func _say_held() -> void:
	if _me == 0 or _runs_world():
		rules.hold(_me, _open_ones())
	else:
		_send({"do": "jobs", "held": _open_ones()}, _teller)


func _report(id: int) -> void:
	_ask_wait = ASK_AGAIN
	if _me == 0 or _runs_world():
		rules.report(_me, id, zone.to_local(player.global_position), 1.4)
		_flush(false)
	else:
		_send({"do": "job", "id": id}, _teller)


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"jobs":
			if _runs_world():
				rules.hold(from, data.get("held"))
				_send({"jobs": rules.pack(), "did": []}, from)
		"job":
			var body: Variant = world.remotes.get(from)
			if _runs_world() and ClanPass.number(data.get("id")) and is_instance_valid(body) and not body.is_down():
				rules.report(from, int(data["id"]), zone.to_local(body.global_position), 1.4)
				_flush(false)
		_:
			if data.has("jobs") and (Net.using_dedicated or not _runs_world() and int(world._keeper) in [0, from]):
				var told := Rules.checked(data["jobs"])
				if not told.is_empty():
					_hear(told)
				_hear_done(Rules.checked_done(data.get("did")))


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_job", "op": "ow_job"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _hear(told: Array) -> void:
	_told = told
	foes = told[0]
	on.clear()
	for row: Array in told[1]:
		on[row[0]] = row[1]
	ui.refresh()


func _hear_done(rows: Array) -> void:
	for row: Array in rows:
		var id: int = row[0]
		if _me not in row[1] or held.get(id, true):
			continue
		var job := Plan.of(id)
		_take_parcel(id)
		held[id] = true
		if _crates.has(id):
			_crates[id].break_open()
		if id == _handing:
			_handing = -1
			if job["kind"] == Kind.HUNT:
				world.wildlife.hand_over(job["what"], job["many"])
			News.forget(_news_id(id))
			if _at and _gap(_at) < LET_GO:
				collect(id)
				continue
		else:
			News.over(_news_id(id), "Contract done", "%s. Collect %s at any board" % [job["title"], Plan.Trade.row_words(job["pays"])], "target_down" if job["kind"] == Kind.TARGET else "")
		_changed()


## This game has just become the one that runs the zombies.
func take_over() -> void:
	rules.adopt(_told[0] if not _told.is_empty() else [])
	rules.hold(Net.local_id, _open_ones())


# On disk

func _keep() -> void:
	Save.write({"held": held.keys().map(func(id: int) -> Array: return [id, held[id]]), "seen": _seen, "parts": parts})


func _load() -> void:
	var kept := Save.read()
	var rows: Variant = kept.get("held")
	if rows is Array:
		for row: Variant in rows:
			if row is Array and (row as Array).size() == 2 and ClanPass.number(row[0]) and Plan.is_number(int(row[0])) and row[1] is bool:
				held[int(row[0])] = row[1]
				if not row[1]:
					_mark(int(row[0]))
	var seen: Variant = kept.get("seen")
	if seen is Array:
		for id: Variant in seen:
			if ClanPass.number(id):
				_seen.append(int(id))
	var owed: Variant = kept.get("parts")
	if owed is Array:
		for part: Variant in (owed as Array).slice(0, OWED_MOST):
			if part is String and Registry.SPECS.has(part):
				parts.append(part)
