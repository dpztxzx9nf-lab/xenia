extends RefCounted
## The steel stores at the holdouts. The generator's current holds each one shut, and when its
## holdout has been held the lock lets go, but the doors have rusted into their frame. Two people
## with a bar each have them open in seconds. One gets there too, slowly.
##
## What is in there is for everybody who was at it, in one heap, and there is more of it for those who
## held out together. Whoever runs the holdouts keeps one of these; the others copy it with read().

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")

const REACH := 3.0
const TOGETHER := 3.5  # Seconds that it takes two,
const ALONE := 14.0  # and one.
const GIVES_BACK := 0.5  # How fast it falls shut again with nobody at it, as a share of one person's work.
const STAYS := 300.0
const OPEN_FOR := 90.0  # Seconds that it stands open.

var rows: Dictionary[int, Dictionary] = {}  # Site -> {many, work, at, left, open}


## The lock of a store lets go. `many` is how many held the place.
func release(i: int, many: int) -> void:
	rows[i] = {"many": maxi(many, 1), "work": 0.0, "at": {}, "left": STAYS, "open": false}


## Somebody puts their bar to it, or takes it away.
func pry(i: int, who: int, on: bool, spot: Vector3, slack := 0.0) -> bool:
	if not rows.has(i) or rows[i]["open"]:
		return false
	var at: Dictionary = rows[i]["at"]
	if not on:
		return at.erase(who)
	if at.has(who) or not near(i, spot, slack):
		return false
	at[who] = true
	return true


static func near(i: int, spot: Vector3, slack := 0.0) -> bool:
	var at := Sites.store_of(i)
	return Vector2(spot.x - at.x, spot.z - at.z).length() <= REACH + slack and absf(spot.y - at.y) < 4.0


static func pace(people: int) -> float:
	return 0.0 if people <= 0 else 1.0 / (ALONE if people == 1 else TOGETHER)


## People are id -> [where, whether they stand]. Gives [whether there is news, the sites that came open].
func tick(delta: float, people: Dictionary, slack := 0.0) -> Array:
	var news := false
	var opened: Array[int] = []
	for i: int in rows.keys():
		var row := rows[i]
		row["left"] -= delta
		if row["left"] <= 0.0:
			rows.erase(i)
			news = true
			continue
		if row["open"]:
			continue
		for who: int in row["at"].keys():
			var body: Array = people.get(who, [])
			if body.is_empty() or not body[1] or not near(i, body[0], slack):
				row["at"].erase(who)
				news = true
		work(row, delta)
		if row["work"] >= 1.0:
			row["open"] = true
			row["left"] = OPEN_FOR
			row["at"] = {}
			opened.append(i)
			news = true
	return [news, opened]


static func work(row: Dictionary, delta: float) -> void:
	var hands: int = row["at"].size()
	row["work"] = clampf(row["work"] + delta * (pace(hands) if hands > 0 else -GIVES_BACK * pace(1)), 0.0, 1.0)


func forget() -> void:
	rows.clear()


func pack() -> Array:
	return rows.keys().map(func(i: int) -> Array: return [i, rows[i]["many"], snappedf(rows[i]["work"], 0.01), rows[i]["at"].keys(), roundi(rows[i]["left"]), int(rows[i]["open"])])


func read(told: Variant) -> void:
	rows.clear()
	if told is not Array:
		return
	for each: Variant in (told as Array).slice(0, Sites.count()):
		if each is not Array or (each as Array).size() != 6 or each[3] is not Array or not (each[3] as Array).all(ClanPass.number):
			continue
		if not [each[0], each[1], each[2], each[4], each[5]].all(ClanPass.number) or int(each[0]) < 0 or int(each[0]) >= Sites.count():
			continue
		var at := {}
		for who: Variant in (each[3] as Array).slice(0, 16):
			at[int(who)] = true
		rows[int(each[0])] = {"many": clampi(int(each[1]), 1, 16), "work": clampf(float(each[2]), 0.0, 1.0), "at": at, "left": clampf(float(each[4]), 1.0, STAYS), "open": int(each[5]) == 1}
