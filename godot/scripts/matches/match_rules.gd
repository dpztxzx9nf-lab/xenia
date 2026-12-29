extends RefCounted
## The referee of every duel and of The Pit. It runs where the zombies do: on the dedicated
## server, or in the game of whoever keeps a relay world. It alone counts health, rounds and
## scores in a match, so everybody sees the same fight, and nothing in it touches the health,
## gear or money that a player has in the world.
##
## The host tells it who is where, and it says what has to be passed on:
##   where   id -> Vector3 in world metres, or Vector3.INF for somebody who cannot fight now
##   tell    (id, words) for one player
##   shout   (words) for everybody
##   moved   (id, spot) before somebody is sent to another place

const Site := preload("res://scripts/matches/pit_site.gd")
const Games := preload("res://scripts/matches/match_games.gd")
const Game := Games.Game
const Phase := Games.Phase

const ASK_TIME := 12.0
const ASK_AGAIN := 15.0
const COUNT_TIME := 3.0
const POINT_TIME := 2.6
const DONE_TIME := 6.0
const BACK_TIME := 2.5  # Until somebody is back on their feet, in the games that do that.
const SAFE_TIME := 1.2  # And how long nothing hurts them then.
const ROUND_TIME := 90.0
const FREE_TIME := 600.0
const OUT_TIME := 4.0
const SETTLE_TIME := 1.5  # After being sent somewhere, while old positions still come in.

const DUEL_GOAL := 3
const RADIUS := 16.0
const ASK_REACH := 6.0
const MARK_REACH := 24.0
const WALKED_OFF := 25.0
const DROP := 7.0  # Up or down from the middle of a ring.
const MOST_DUELS := 6

const PER_DAMAGE := 18.0  # Health for one point of weapon damage.
const HIT_MOST := 130.0
const SECOND_MOST := 420.0
const BEAT := 1.0  # Everybody hears how it stands at least this often.
const HEALTH_EVERY := 0.1

const UNIT := 64.0

var where: Callable
var tell: Callable
var shout: Callable
var moved: Callable

## Every match by its number: {id, pit, game, guns, goal, at, r, phase, left, round, who, hunter,
## won}. `who` is by player: {side, score, hp, up, mark, yaw, puts, step, turns} and the
## referee's own clocks.
var bouts: Dictionary[int, Dictionary] = {}
## The board: {game, guns, goal, who: {id: side}}. The first of them has the say.
var lobby := {"game": Game.DUEL, "guns": 1, "goal": 3, "who": {}}
var uids: Dictionary[int, String] = {}

var _next := _fresh_id()
var _dirty := false
var _since := 0.0
var _asked := {}  # When somebody may ask the same person again.
var _clock := 0.0


func forget() -> void:
	bouts.clear()
	lobby["who"] = {}
	_asked.clear()


## Somebody has left the world.
func gone(id: int) -> void:
	_leave(id)
	uids.erase(id)
	if lobby["who"].erase(id):
		_dirty = true


func bout_of(id: int) -> Dictionary:
	for bout: Dictionary in bouts.values():
		if bout["who"].has(id) and bout["phase"] != Phase.ASK:
			return bout
	return {}


func fighting(id: int) -> bool:
	return not bout_of(id).is_empty()


## Zombies leave these alone, and cannot hurt them: whoever fights, and everybody in The Pit, where
## friends wait for each other behind the board's screen or watch from the stands.
func spared(id: int) -> bool:
	return fighting(id) or Site.inside(where.call(id))


func pit_bout() -> Dictionary:
	for bout: Dictionary in bouts.values():
		if bout["pit"]:
			return bout
	return {}


# What players ask for

func handle(from: int, data: Dictionary) -> void:
	var uid := String(data["u"]) if ClanPass.is_uid(data.get("u")) else ""
	if uid != "" and uids.get(from, "") == "":
		uids[from] = uid
		_dirty = true
	match data.get("do"):
		"hello":
			tell.call(from, {"rows": pack()})
		"ask":
			_ask(from, data)
		"answer":
			_answer(from, data)
		"hit":
			_hit(from, data)
		"leave":
			_leave(from)
		"join":
			_join(from)
		"off":
			if lobby["who"].erase(from):
				_dirty = true
		"side":
			if Games.has_sides(lobby["game"]) and lobby["who"].has(from) and pit_bout().is_empty():
				lobby["who"][from] = 1 - int(lobby["who"][from])
				_dirty = true
		"set":
			_choose(from, data)
		"start":
			_start_pit(from)


func _ask(from: int, data: Dictionary) -> void:
	var to := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	var at := ClanPass.place(data.get("at"))
	var marks: Array[Vector3] = [ClanPass.place(data.get("a")), ClanPass.place(data.get("b"))]
	var mine: Vector3 = where.call(from)
	var theirs: Vector3 = where.call(to) if to != from else Vector3.INF
	var why := ""
	if not mine.is_finite() or not theirs.is_finite() or mine.distance_to(theirs) > ASK_REACH:
		why = "far"
	elif not at.is_finite() or at.distance_to(mine) > RADIUS or marks.any(func(mark: Vector3) -> bool: return not mark.is_finite() or mark.distance_to(at) > RADIUS or mark.distance_to(mine) > MARK_REACH):
		why = "ground"
	elif fighting(from) or fighting(to) or _asking(from) or _asking(to):
		why = "busy"
	elif float(_asked.get([from, to], -INF)) > _clock:
		why = "wait"
	elif bouts.values().filter(func(bout: Dictionary) -> bool: return not bout["pit"]).size() >= MOST_DUELS:
		why = "full"
	if why != "":
		tell.call(from, {"do": "no", "why": why})
		return
	_asked[[from, to]] = _clock + ASK_TIME + ASK_AGAIN
	var bout := _new(false, Game.DUEL, 0, DUEL_GOAL)
	bout["at"] = at
	bout["r"] = RADIUS
	bout["phase"] = Phase.ASK
	bout["left"] = ASK_TIME
	for i in 2:
		var who := _fighter(i)
		who["home"] = marks[i]
		bout["who"][[from, to][i]] = who
	_dirty = true


func _asking(id: int) -> bool:
	return bouts.values().any(func(bout: Dictionary) -> bool: return bout["phase"] == Phase.ASK and bout["who"].has(id))


func _answer(from: int, data: Dictionary) -> void:
	for bout: Dictionary in bouts.values():
		if bout["phase"] == Phase.ASK and bout["who"].has(from) and int(bout["who"][from]["side"]) == 1:
			var other: int = bout["who"].keys()[0]
			_dirty = true
			# One of them may have left in a pod since they asked, and nobody is taken out of that.
			if data.get("ok") == true and not (where.call(other).is_finite() and where.call(from).is_finite()):
				bouts.erase(bout["id"])
				for id: int in [other, from]:
					tell.call(id, {"do": "no", "why": "far"})
				return
			if data.get("ok") != true or fighting(other) or fighting(from):
				bouts.erase(bout["id"])
				tell.call(other, {"do": "no", "why": "declined"})
			else:
				_asked.erase([other, from])
				lobby["who"].erase(other)
				lobby["who"].erase(from)
				_begin_round(bout)
			return


func _join(from: int) -> void:
	var at: Vector3 = where.call(from)
	if not at.is_finite() or not Site.inside(at) or lobby["who"].has(from) or fighting(from) or _asking(from):
		return
	if lobby["who"].size() >= Games.MOST[Game.TEAMS]:
		tell.call(from, {"do": "no", "why": "full"})
		return
	var sides: Array = lobby["who"].values()
	lobby["who"][from] = 1 if sides.count(0) > sides.count(1) else 0
	_dirty = true


## Only whoever was at the board first picks the game.
func _choose(from: int, data: Dictionary) -> void:
	if not _has_say(from) or not pit_bout().is_empty():
		return
	if ClanPass.number(data.get("game")):
		var game := clampi(int(data["game"]), 0, Games.NAMES.size() - 1)
		if game != lobby["game"]:
			lobby["game"] = game
			lobby["goal"] = Games.GOALS[game][0]
	if ClanPass.number(data.get("guns")):
		lobby["guns"] = clampi(int(data["guns"]), 0, Games.SETS.size() - 1)
	if ClanPass.number(data.get("goal")) and int(data["goal"]) in Games.GOALS[lobby["game"]]:
		lobby["goal"] = int(data["goal"])
	_dirty = true


func _has_say(id: int) -> bool:
	return not lobby["who"].is_empty() and lobby["who"].keys()[0] == id


func _start_pit(from: int) -> void:
	if not _has_say(from) or not pit_bout().is_empty():
		return
	var game: int = lobby["game"]
	var here: Array = lobby["who"].keys().filter(func(id: int) -> bool: return (where.call(id) as Vector3).is_finite() and not fighting(id))
	here = here.slice(0, Games.MOST[game])
	var sides := here.map(func(id: int) -> int: return lobby["who"][id])
	if here.size() < Games.LEAST[game] or Games.has_sides(game) and (not sides.has(0) or not sides.has(1)):
		tell.call(from, {"do": "no", "why": "few" if here.size() < Games.LEAST[game] else "sides"})
		return
	var bout := _new(true, game, lobby["guns"], lobby["goal"])
	bout["at"] = Site.middle()
	bout["r"] = 0.0
	for i in here.size():
		bout["who"][here[i]] = _fighter(lobby["who"][here[i]] if Games.has_sides(game) else i)
	_begin_round(bout)
	_clear_floor(bout)
	_dirty = true


## Whoever only stands on the floor gets a seat instead.
func _clear_floor(bout: Dictionary) -> void:
	var seat := 0
	for id: int in uids:
		var at: Vector3 = where.call(id)
		if not bout["who"].has(id) and at.is_finite() and Site.on_floor(at):
			var spot := Site.spot(Site.SEATS[seat % Site.SEATS.size()], Site.STANDS + 0.05)
			seat += 1
			moved.call(id, spot)
			tell.call(id, {"do": "seat", "p": WorldNet.pack_vec3(spot)})


func _new(pit: bool, game: int, guns: int, goal: int) -> Dictionary:
	var bout := {"id": _next, "pit": pit, "game": game, "guns": guns, "goal": goal, "at": Vector3.ZERO, "r": 0.0,
		"phase": Phase.COUNT, "left": COUNT_TIME, "round": 0, "who": {}, "hunter": 0, "won": []}
	bouts[_next] = bout
	_next += 1
	return bout


static func _fighter(side: int) -> Dictionary:
	return {"side": side, "score": 0, "hp": Games.FULL, "up": true, "mark": Vector3.ZERO, "yaw": 0.0, "puts": 0, "step": 0, "turns": 0}


# A round

func _begin_round(bout: Dictionary) -> void:
	bout["phase"] = Phase.COUNT
	bout["left"] = COUNT_TIME
	bout["round"] += 1
	if bout["game"] == Game.HUNT:
		bout["hunter"] = _next_hunter(bout)
		bout["who"][bout["hunter"]]["turns"] += 1
	var taken := [0, 0]
	var nth := 0
	for id: int in bout["who"]:
		var who: Dictionary = bout["who"][id]
		who["hp"] = Games.full_of(bout["game"], id == bout["hunter"])
		if bout["pit"]:
			var at := Site.ALL[nth % Site.ALL.size()]
			var half := -1
			if bout["game"] in [Game.DUEL, Game.TEAMS]:
				# They change ends every round.
				half = posmod(int(who["side"]) + int(bout["round"]) - 1, 2)
			elif bout["game"] == Game.HUNT:
				half = 1 if id == bout["hunter"] else 0
			if half >= 0:
				var row := Site.AWAY if half == 1 else Site.HOME
				at = row[taken[half] % row.size()]
				taken[half] += 1
			_put(id, who, Site.spot(at, 0.05), Site.middle())
		else:
			_put(id, who, who["home"], bout["at"])
		nth += 1


## The one with the fewest turns, in the order they came.
func _next_hunter(bout: Dictionary) -> int:
	var next := 0
	for id: int in bout["who"]:
		if next == 0 or bout["who"][id]["turns"] < bout["who"][next]["turns"]:
			next = id
	return next


func _put(id: int, who: Dictionary, spot: Vector3, facing: Vector3) -> void:
	who["up"] = true
	who["mark"] = spot
	who["yaw"] = atan2(spot.x - facing.x, spot.z - facing.z)
	who["puts"] += 1
	who["out"] = 0.0
	who["settle"] = SETTLE_TIME
	moved.call(id, spot)


## True when somebody has to hear about it.
func tick(delta: float) -> bool:
	_clock += delta
	_since += delta
	for bout: Dictionary in bouts.values():
		_tick_bout(bout, delta)
	_tick_board()
	var due := _dirty and _since >= HEALTH_EVERY or not bouts.is_empty() and _since >= BEAT
	if due:
		_since = 0.0
		_dirty = false
	return due


func _tick_board() -> void:
	for id: int in lobby["who"].keys():
		var at: Vector3 = where.call(id)
		if not at.is_finite() or not Site.near(at):
			lobby["who"].erase(id)
			_dirty = true


func _tick_bout(bout: Dictionary, delta: float) -> void:
	bout["left"] -= delta
	if bout["phase"] == Phase.ASK:
		var spots: Array = bout["who"].keys().map(func(id: int) -> Vector3: return where.call(id))
		var lost := spots.any(func(at: Vector3) -> bool: return not at.is_finite())
		if lost or bout["left"] <= 0.0 or spots[0].distance_to(spots[1]) > WALKED_OFF:
			bouts.erase(bout["id"])
			tell.call(bout["who"].keys()[0], {"do": "no", "why": "declined"})
			_dirty = true
		return
	for id: int in bout["who"].keys():
		if not (where.call(id) as Vector3).is_finite() and bout["phase"] != Phase.DONE:
			_leave(id)
	if not bouts.has(bout["id"]):
		return
	match bout["phase"]:
		Phase.COUNT:
			for who: Dictionary in bout["who"].values():
				who["settle"] = maxf(0.0, float(who.get("settle", 0.0)) - delta)
			if bout["left"] <= 0.0:
				bout["phase"] = Phase.LIVE
				bout["left"] = FREE_TIME if Games.returns(bout["game"]) else ROUND_TIME
				_dirty = true
		Phase.LIVE:
			_tick_live(bout, delta)
		Phase.POINT:
			if bout["left"] <= 0.0:
				_begin_round(bout)
				_dirty = true
		Phase.DONE:
			if bout["left"] <= 0.0:
				bouts.erase(bout["id"])
				_dirty = true


func _tick_live(bout: Dictionary, delta: float) -> void:
	for id: int in bout["who"]:
		var who: Dictionary = bout["who"][id]
		who["settle"] = maxf(0.0, float(who.get("settle", 0.0)) - delta)
		who["dealt"] = maxf(0.0, float(who.get("dealt", 0.0)) - SECOND_MOST * delta)
		who["safe"] = maxf(0.0, float(who.get("safe", 0.0)) - delta)
		if not who["up"]:
			who["back"] = float(who.get("back", 0.0)) - delta
			if Games.returns(bout["game"]) and who["back"] <= 0.0:
				who["hp"] = Games.FULL
				who["safe"] = SAFE_TIME
				_put(id, who, _way_back(bout, id), Site.middle())
				_dirty = true
			continue
		if who["settle"] > 0.0 or _in_bounds(bout, where.call(id)):
			if float(who.get("out", 0.0)) > 0.0:
				who["out"] = 0.0
				_dirty = true
			continue
		if float(who.get("out", 0.0)) == 0.0:
			_dirty = true
		who["out"] = float(who.get("out", 0.0)) + delta
		if who["out"] >= OUT_TIME:
			_fall(bout, id, 0, 0)
			if bout["phase"] != Phase.LIVE:
				return
	if bout["left"] <= 0.0:
		_time_up(bout)


func _in_bounds(bout: Dictionary, at: Vector3) -> bool:
	if bout["pit"]:
		return Site.on_floor(at, 0.6)
	var from: Vector3 = at - bout["at"]
	return Vector2(from.x, from.z).length() <= float(bout["r"]) + 0.5 and absf(from.y) < DROP


## Back in as far from everybody else as can be.
func _way_back(bout: Dictionary, id: int) -> Vector3:
	var best := Site.spot(Site.ALL[0], 0.05)
	var best_gap := -1.0
	for at in Site.ALL:
		var spot := Site.spot(at, 0.05)
		var gap := INF
		for other: int in bout["who"]:
			if other != id and bout["who"][other]["up"]:
				gap = minf(gap, spot.distance_to(where.call(other)))
		if gap > best_gap:
			best_gap = gap
			best = spot
	return best


# Hits

func _hit(from: int, data: Dictionary) -> void:
	var to := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	var amount := float(data["d"]) * PER_DAMAGE if ClanPass.number(data.get("d")) else 0.0
	var bout := bout_of(from)
	if bout.is_empty() or bout["phase"] != Phase.LIVE or not bout["who"].has(to) or amount <= 0.0:
		return
	var by: Dictionary = bout["who"][from]
	var hurt: Dictionary = bout["who"][to]
	if not by["up"] or not hurt["up"] or not foes(bout, from, to) or float(hurt.get("safe", 0.0)) > 0.0:
		return
	amount = minf(amount, minf(HIT_MOST, SECOND_MOST - float(by.get("dealt", 0.0))))
	if amount <= 0.0:
		return
	by["dealt"] = float(by.get("dealt", 0.0)) + amount
	hurt["hp"] = maxf(0.0, hurt["hp"] - amount)
	_dirty = true
	tell.call(to, {"do": "hurt", "by": from, "d": snappedf(amount, 0.1), "hp": snappedf(hurt["hp"], 0.1), "b": bout["id"]})
	if hurt["hp"] <= 0.0:
		_fall(bout, to, from, int(data["z"]) if ClanPass.number(data.get("z")) else 0)


static func foes(bout: Dictionary, one: int, other: int) -> bool:
	if one == other or not bout["who"].has(one) or not bout["who"].has(other):
		return false
	if bout["game"] == Game.HUNT:
		return one == bout["hunter"] or other == bout["hunter"]
	return bout["who"][one]["side"] != bout["who"][other]["side"]


## `by` is 0 for somebody who ran off.
func _fall(bout: Dictionary, id: int, by: int, part: int) -> void:
	var who: Dictionary = bout["who"][id]
	who["up"] = false
	who["hp"] = 0.0
	who["out"] = 0.0
	who["back"] = BACK_TIME
	_dirty = true
	shout.call({"do": "fell", "b": bout["id"], "id": id, "by": by, "z": part})
	match bout["game"]:
		Game.FREE:
			if by != 0:
				_score(bout, [by])
			else:
				who["score"] = maxi(0, who["score"] - 1)
			if by != 0 and bout["who"][by]["score"] >= bout["goal"]:
				_end(bout, [by])
		Game.GUNS:
			if by != 0:
				_score(bout, [by])
				bout["who"][by]["step"] = bout["who"][by]["score"]
				if bout["who"][by]["step"] >= Games.LADDER.size():
					_end(bout, [by])
		Game.HUNT:
			if id != bout["hunter"]:
				_score(bout, [bout["hunter"]])
			_check_hunt(bout)
		_:
			_check_sides(bout)


func _score(bout: Dictionary, ids: Array) -> void:
	for id: int in ids:
		bout["who"][id]["score"] += 1


func _standing(bout: Dictionary) -> Array:
	return bout["who"].keys().filter(func(id: int) -> bool: return bout["who"][id]["up"])


func _check_sides(bout: Dictionary) -> void:
	var sides := {}
	for id: int in _standing(bout):
		sides[bout["who"][id]["side"]] = true
	if sides.size() < 2:
		_win_round(bout, sides.keys()[0] if not sides.is_empty() else -1)


func _win_round(bout: Dictionary, side: int) -> void:
	var ids: Array = bout["who"].keys().filter(func(id: int) -> bool: return bout["who"][id]["side"] == side)
	_score(bout, ids)
	bout["won"] = ids
	if not ids.is_empty() and bout["who"][ids[0]]["score"] >= bout["goal"]:
		_end(bout, ids)
	else:
		bout["phase"] = Phase.POINT
		bout["left"] = POINT_TIME
	_dirty = true


func _check_hunt(bout: Dictionary) -> void:
	var hunter: int = bout["hunter"]
	var alive := _standing(bout).filter(func(id: int) -> bool: return id != hunter)
	var caught_all := alive.is_empty()
	var hunter_up: bool = bout["who"].has(hunter) and bout["who"][hunter]["up"]
	if hunter_up and not caught_all and bout["left"] > 0.0:
		return
	_score(bout, alive)
	bout["won"] = [hunter] if caught_all else alive
	if bout["who"].values().all(func(who: Dictionary) -> bool: return who["turns"] >= bout["goal"]):
		_end(bout, _best(bout))
	else:
		bout["phase"] = Phase.POINT
		bout["left"] = POINT_TIME
	_dirty = true


## Everybody with the highest score.
func _best(bout: Dictionary) -> Array:
	var most := 0
	for who: Dictionary in bout["who"].values():
		most = maxi(most, who["score"])
	return bout["who"].keys().filter(func(id: int) -> bool: return bout["who"][id]["score"] == most)


func _time_up(bout: Dictionary) -> void:
	match bout["game"]:
		Game.HUNT:
			_check_hunt(bout)
		Game.FREE, Game.GUNS:
			_end(bout, _best(bout))
		_:
			# Whichever side has more left in it takes the round. Even is nobody's.
			var sums := {}
			for id: int in bout["who"]:
				var who: Dictionary = bout["who"][id]
				sums[who["side"]] = float(sums.get(who["side"], 0.0)) + who["hp"]
			var best := -1
			for side: int in sums:
				if best < 0 or sums[side] > sums[best]:
					best = side
			var even: bool = sums.values().filter(func(sum: float) -> bool: return absf(sum - sums[best]) < 0.5).size() > 1
			_win_round(bout, -1 if even else best)


func _end(bout: Dictionary, winners: Array) -> void:
	bout["won"] = winners
	bout["phase"] = Phase.DONE
	bout["left"] = DONE_TIME
	_dirty = true


func _leave(id: int) -> void:
	for bout: Dictionary in bouts.values():
		if not bout["who"].has(id) or bout["phase"] == Phase.DONE:
			continue
		_dirty = true
		if bout["phase"] == Phase.ASK:
			bouts.erase(bout["id"])
			continue
		shout.call({"do": "quit", "b": bout["id"], "id": id})
		bout["who"].erase(id)
		var sides := {}
		for who: Dictionary in bout["who"].values():
			sides[who["side"]] = true
		if sides.size() < 2:
			_end(bout, bout["who"].keys())
		elif bout["phase"] == Phase.LIVE:
			if bout["game"] == Game.HUNT:
				_check_hunt(bout)
			elif not Games.returns(bout["game"]):
				_check_sides(bout)
		elif id == bout["hunter"] and bout["phase"] == Phase.COUNT:
			_begin_round(bout)


# Between games

## Everything, small enough for one message.
func pack() -> Array:
	var rows: Array = []
	for bout: Dictionary in bouts.values():
		var people: Array = []
		for id: int in bout["who"]:
			var who: Dictionary = bout["who"][id]
			people.append([id, who["side"], who["score"], snappedf(who["hp"], 0.1), int(who["up"]), WorldNet.pack_vec3(who.get("home", Vector3.ZERO) if bout["phase"] == Phase.ASK else who["mark"]),
				snappedf(who["yaw"], 0.01), who["puts"], who["step"], who["turns"], snappedf(who.get("out", 0.0), 0.1)])
		rows.append([bout["id"], int(bout["pit"]), bout["game"], bout["guns"], bout["goal"], WorldNet.pack_vec3(bout["at"]), bout["r"], bout["phase"], snappedf(bout["left"], 0.1), bout["round"], bout["hunter"], bout["won"], people])
	var board: Array = []
	for id: int in lobby["who"]:
		board.append([id, lobby["who"][id]])
	return [rows, [lobby["game"], lobby["guns"], lobby["goal"], board], uids.keys().map(func(id: int) -> Array: return [id, uids[id]])]


## The same back from the wire: {bouts, lobby, uids}, or {} for anything that is not that.
static func checked(told: Variant) -> Dictionary:
	if told is not Array or told.size() != 3 or not told.all(func(part: Variant) -> bool: return part is Array) or told[2].size() > 64 or told[0].size() > MOST_DUELS + 1:
		return {}
	var found := {"bouts": {}, "lobby": {}, "uids": {}}
	for row: Variant in told[0]:
		if row is not Array or row.size() != 13 or row[11] is not Array or row[12] is not Array or row[12].size() > 8:
			return {}
		if not _numbers([row[0], row[1], row[2], row[3], row[4], row[6], row[7], row[8], row[9], row[10]] + row[11]) or not ClanPass.place(row[5]).is_finite():
			return {}
		var bout := {"id": int(row[0]), "pit": int(row[1]) == 1, "game": clampi(int(row[2]), 0, Games.NAMES.size() - 1), "guns": clampi(int(row[3]), 0, Games.SETS.size() - 1), "goal": int(row[4]), "at": ClanPass.place(row[5]),
			"r": clampf(float(row[6]), 0.0, UNIT), "phase": clampi(int(row[7]), 0, Phase.DONE), "left": float(row[8]), "round": int(row[9]), "hunter": int(row[10]), "won": row[11].map(func(id: Variant) -> int: return int(id)), "who": {}}
		for person: Variant in row[12]:
			if person is not Array or person.size() != 11 or not _numbers(person.slice(0, 5) + person.slice(6)) or not ClanPass.place(person[5]).is_finite():
				return {}
			bout["who"][int(person[0])] = {"side": int(person[1]), "score": int(person[2]), "hp": clampf(float(person[3]), 0.0, Games.HUNTER_FULL), "up": int(person[4]) == 1, "mark": ClanPass.place(person[5]), "home": ClanPass.place(person[5]),
				"yaw": float(person[6]), "puts": int(person[7]), "step": int(person[8]), "turns": int(person[9]), "out": float(person[10])}
		found["bouts"][bout["id"]] = bout
	var board: Array = told[1]
	if board.size() != 4 or not _numbers(board.slice(0, 3)) or board[3] is not Array or board[3].size() > 8:
		return {}
	var here := {}
	for one: Variant in board[3]:
		if one is not Array or one.size() != 2 or not _numbers(one):
			return {}
		here[int(one[0])] = clampi(int(one[1]), 0, 1)
	found["lobby"] = {"game": clampi(int(board[0]), 0, Games.NAMES.size() - 1), "guns": clampi(int(board[1]), 0, Games.SETS.size() - 1), "goal": int(board[2]), "who": here}
	for one: Variant in told[2]:
		if one is Array and one.size() == 2 and ClanPass.number(one[0]) and ClanPass.is_uid(one[1]):
			found["uids"][int(one[0])] = one[1]
	return found


static func _numbers(told: Array) -> bool:
	return told.all(func(value: Variant) -> bool: return ClanPass.number(value))


## Matches are numbered from the clock, so that whoever keeps the world after somebody else never
## gives out a number again that the players have seen the end of.
static func _fresh_id() -> int:
	return int(Time.get_unix_time_from_system())


## Carry on from where the last keeper of this world left it.
func adopt(state: Dictionary) -> void:
	_next = maxi(_next, _fresh_id())
	if state.is_empty():
		return
	bouts.clear()
	for id: int in state["bouts"]:
		var bout: Dictionary = state["bouts"][id].duplicate(true)
		bouts[id] = bout
		_next = maxi(_next, id + 1)
		for one: int in bout["who"]:
			bout["who"][one]["settle"] = SETTLE_TIME
	lobby = {"game": state["lobby"]["game"], "guns": state["lobby"]["guns"], "goal": state["lobby"]["goal"], "who": state["lobby"]["who"].duplicate()}
	uids.assign(state["uids"])
	_dirty = true
