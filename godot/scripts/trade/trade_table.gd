extends RefCounted
## One trade: what the player has laid down, what the other one has, and whether that is fair.
## Nothing changes hands until both piles are settled, and then all of it does at once.

const Bag := preload("res://scripts/trade/trade_bag.gd")
const Trader := preload("res://scripts/trade/trader.gd")
const Goods := preload("res://scripts/trade/goods.gd")

## What fills up a pile by itself, first what is good for nothing else. Never what somebody may
## need later on: guns, rounds, medicine, food and gear only go when the player says so.
const FILLS: Array[String] = ["goods", "hides", "fish", "metal"]

const NO_GAIN := 1.05

signal changed

var trader: Trader
var bag: Bag
var mine: Dictionary[String, int] = {}
var theirs: Dictionary[String, int] = {}
var struck := 0


func _init(other: Trader, pockets: Bag) -> void:
	trader = other
	bag = pockets


## What they give for one of these.
func pays(id: String) -> float:
	var row := bag.about(id)
	return float(row.get("worth", 0.0)) * trader.want(id, Bag.category(id)) * Bag.season(id)


## What they ask for one of these.
func asks(id: String) -> float:
	return _price(id, trader.asks())


func given() -> float:
	var sum := 0.0
	for id in mine:
		sum += pays(id) * mine[id]
	return sum


func asked() -> float:
	var sum := 0.0
	for id in theirs:
		sum += asks(id) * theirs[id]
	return sum


## What a stranger would be asked for the same pile. What a friend saves is the difference.
func list_asked() -> float:
	var sum := 0.0
	for id in theirs:
		sum += _price(id, 1.0) * theirs[id]
	return sum


func saved() -> float:
	return maxf(0.0, list_asked() - asked())


func _price(id: String, deal: float) -> float:
	if trader.about.is_valid():
		var own: Dictionary = trader.about.call(id)
		if own.has("worth"):
			return float(own["worth"]) * deal
	var row := Bag.describe(id)
	var cheap := Trader.CHEAP if trader.want(id, Bag.category(id)) < 1.0 else 1.0
	var times := maxf(Trader.KEEP * cheap * deal, trader.want(id, Bag.category(id)) * NO_GAIN)
	return float(row.get("worth", 0.0)) * times * Bag.season(id)


## How full the pile is next to what it has to be, 1 when it is fair.
func balance() -> float:
	var due := asked()
	return 1.0 if due <= 0.0 else clampf(given() / due, 0.0, 9.0)


func is_fair() -> bool:
	return given() >= asked() - 0.01


## {id, n, label, detail, worth, tint, picture, page, step, why} of what they have and is not on the table yet.
func shelf() -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	for told: Dictionary in trader.shelf.call():
		var id: String = told["id"]
		var row: Dictionary = trader.about.call(id) if trader.about.is_valid() else {}
		if row.is_empty():
			row = Bag.describe(id)
		if row.is_empty():
			continue
		row = row.duplicate()
		row.merge(told, true)
		row["n"] = int(told["n"]) - int(theirs.get(id, 0))
		row["why"] = String(trader.hindrance.call(id)) if trader.hindrance.is_valid() else ""
		row["step"] = row.get("step", 1)
		made.append(row)
	return made


func put(id: String, n: int) -> void:
	var left := clampi(n, 0, bag.have(id) - int(mine.get(id, 0)))
	if left > 0:
		mine[id] = mine.get(id, 0) + left
		changed.emit()


func want(id: String, n: int) -> void:
	for row in shelf():
		if row["id"] == id and row["why"] == "" and row["n"] > 0:
			theirs[id] = theirs.get(id, 0) + clampi(n, 1, row["n"])
			changed.emit()
			return


func back(id: String, n: int, pile := mine) -> void:
	if not pile.has(id):
		return
	pile[id] -= n
	if pile[id] <= 0:
		pile.erase(id)
	changed.emit()


func clear() -> void:
	mine.clear()
	theirs.clear()
	changed.emit()


## Lays down comforts, hides, fish and metal until it is fair, and no more than that. False when all
## of it is not enough.
func make_fair() -> bool:
	# What was too much before goes back first.
	for id: String in mine.keys():
		while mine.get(id, 0) > 0 and given() - pays(id) >= asked() - 0.01:
			back(id, 1)
	for category in FILLS:
		for row in bag.rows():
			if Bag.category(row["id"]) == category:
				_fill(row["id"])
	# Of two halves of a pile the first may be more than it takes by now.
	for id: String in mine.keys():
		while mine.get(id, 0) > 0 and given() - pays(id) >= asked() - 0.01:
			back(id, 1)
	return is_fair()


func _fill(id: String) -> void:
	var gap := asked() - given()
	var each := pays(id)
	if gap > 0.01 and each > 0.0:
		put(id, ceili(gap / each - 0.001))


## Why it can't be struck just now, or "".
func hitch() -> String:
	if mine.is_empty() and theirs.is_empty():
		return "Pick what you want, and what you give for it"
	if theirs.is_empty():
		return "Pick what you want for that"
	if not is_fair():
		return "Not enough"
	for id in mine:
		if bag.have(id) < mine[id]:
			return "You don't have that any more"
	for id in theirs:
		if trader.hindrance.is_valid():
			var why: String = trader.hindrance.call(id)
			if why != "":
				return why
		if Bag.kind_of(id) in ["part", "skin"] and mine.has("gun:" + String(bag.player.weapon)):
			return "That is for the gun you are giving away"
	return bag.lacks_room(mine, theirs)


## When it is handed over: the rest first, then the fish from the last one down, then the guns.
static func _turn(id: String) -> float:
	match Bag.kind_of(id):
		"fish":
			return 1.0 / (2.0 + int(Bag.what_of(id)))
		"gun":
			return 1.0
	return 0.0


static func _place(id: String) -> int:
	return 0 if Bag.kind_of(id) in ["part", "skin"] else 2 if Bag.kind_of(id) in ["gun", "rare"] else 1


func strike() -> bool:
	if hitch() != "":
		return false
	var on_shelf: Dictionary[String, int] = {}
	for told: Dictionary in trader.shelf.call():
		on_shelf[told["id"]] = told["n"]
	for id in theirs:
		if on_shelf.get(id, 0) < theirs[id]:
			theirs.erase(id)  # Somebody else was faster.
			changed.emit()
			return false
	var gave := mine.duplicate()
	var got := theirs.duplicate()
	var worth := asked()
	# The last fish first, or the others move up. And the rounds before the gun they are for.
	var ids: Array = gave.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return _turn(a) < _turn(b))
	for id: String in ids:
		bag.take(id, gave[id])
	# What is for the gun in hand before any other gun comes to hand. And rounds before the gun they are
	# for, which fills up what is missing and no more.
	var things: Array = got.keys()
	things.sort_custom(func(a: String, b: String) -> bool: return _place(a) < _place(b))
	for id: String in things:
		if trader.hand.is_valid() and Bag.category(id) == "":
			trader.hand.call(id)
		else:
			bag.give(id, got[id])
		if trader.took.is_valid():
			trader.took.call(id, got[id])
	mine.clear()
	theirs.clear()
	struck += 1
	trader.struck.emit(gave, got, worth)
	changed.emit()
	return true
