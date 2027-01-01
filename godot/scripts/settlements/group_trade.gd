extends RefCounted
## What a small group of settlement_plan.gd trades, as trade/trader.gd wants it told. What they are
## short of just now is worth more to them, and what they have plenty of less, so the same fish is
## worth more on a day without any. A friend is asked less and shown more.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Trader := preload("res://scripts/trade/trader.gd")
const Stalls := preload("res://scripts/trade/stalls.gd")
const Regulars := preload("res://scripts/trade/regulars.gd")
const Standing := preload("res://scripts/settlements/standing.gd")
const Level := Standing.Level

const SHORT_OF := 1.4
const ENOUGH := 0.6
const FRIENDS := "For Friends"
const WHEN := {Level.KNOWN: "When they know you", Level.TRUSTED: "When they trust you", Level.FAMILY: "When you are family"}
## How they put a thing on their table in settlement_plan.gd -> what the trade calls it.
const CALLED := {"bandage": "med:bandage", "antibiotics": "med:antibiotics", "scrap": "scrap", "cooked_meat": "meat:cooked", "raw_meat": "meat:raw", "batteries": "good:batteries", "soap": "good:soap", "fish": "fish"}  # Fish with a name, out of the creel.
const PER_TRADE := 150.0  # So much worth is a point of trust, as at a stall,
const NEEDED := 1.0 / 12.0  # and what fills a store counts on top. A gift counts three times that.
const MOST := 5.0


static func id_of(what: String) -> String:
	return CALLED.get(what, "food:" + what)


static func shelf_name(i: int) -> String:
	return "town_%s" % Town.GROUPS[i]["id"]


## `stores` is how much they have of each, 0 to 100.
static func trader(i: int, stores: Array, line: String, guns: Array, trading: Node) -> Trader:
	var group := Town.GROUPS[i]
	var who: StringName = group["id"]
	var made := Trader.new()
	made.title = group["name"]
	made.line = line
	made.wants = wants(i, stores)
	made.shelf = func() -> Array[Dictionary]: return shelf(i, guns, trading.sold)
	made.hindrance = func(id: String) -> String: return kept_back(i, id)
	made.deal = func() -> float: return Regulars.ASKS[Standing.level(who)]
	made.standing = func() -> String: return words(Standing.level(who))
	made.took = func(id: String, n: int) -> void:
		Stalls.note_sold(shelf_name(i), id, n, trading.sold)
		trading.save()
	return made


static func wants(i: int, stores: Array) -> Dictionary:
	var made := {}  # What matters today is named first.
	for k in mini(stores.size(), Town.GROUPS[i]["stores"].size()):
		var much := float(stores[k])
		if much >= Town.SHORT and much < Town.FULL:
			continue
		for what: String in Town.GROUPS[i]["stores"][k]["takes"]:
			made[id_of(what)] = SHORT_OF if much < Town.SHORT else ENOUGH
	return made.merged(Town.GROUPS[i]["trade"]["wants"])


static func shelf(i: int, guns: Array, sold: Dictionary) -> Array[Dictionary]:
	var trade: Dictionary = Town.GROUPS[i]["trade"]
	var all: Dictionary = (trade["shelf"] as Dictionary).duplicate()
	for level: int in trade["friends"]:
		all.merge(trade["friends"][level])
	var made := Stalls.stock(shelf_name(i), all, guns, sold)
	for row in made:
		if level_for(i, row["id"]) > Level.STRANGER:
			row["page"] = FRIENDS
	return made


## Who may have it.
static func level_for(i: int, id: String) -> Level:
	var friends: Dictionary = Town.GROUPS[i]["trade"]["friends"]
	var named := "ammo" if id.begins_with("ammo:") else id
	if AmmoTypes.is_item(id.get_slice(":", 1)):
		named = Stalls.SPECIAL + AmmoTypes.kind_in(id.get_slice(":", 1))
	for level: int in friends:
		if friends[level].has(named):
			return level as Level
	return Level.STRANGER


static func kept_back(i: int, id: String) -> String:
	var level := level_for(i, id)
	return WHEN[level] if level > Standing.level(Town.GROUPS[i]["id"]) else ""


static func words(level: Level) -> String:
	var less := roundi((1.0 - Regulars.ASKS[level]) * 100.0)
	match level:
		Level.SHUT, Level.STRANGER:
			return "They don't know you yet. Bring what they need, and that changes."
		Level.KNOWN:
			return "They know you, and ask %d%% less." % less
		Level.TRUSTED:
			return "They trust you, and ask %d%% less." % less
	return "You are family, and they ask %d%% less." % less


## [[store, what, how many], ...] of what was traded that goes into their stores.
static func for_stores(i: int, gave: Dictionary) -> Array[Array]:
	var made: Array[Array] = []
	for id: String in gave:
		var called := "fish" if id.begins_with("fish:") else id
		for k in Town.GROUPS[i]["stores"].size():
			for what: String in Town.GROUPS[i]["stores"][k]["takes"]:
				var n := int(gave[id]) / int(Town.LOT.get(what, 1))
				if id_of(what) == called and n > 0:
					made.append([k, what, n])
	return made


static func trust_for(i: int, filled: Array[Array], worth: float) -> float:
	var sum := maxf(0.0, worth) / PER_TRADE
	for row in filled:
		sum += float(Town.GROUPS[i]["stores"][row[0]]["takes"][row[1]]) * row[2] * NEEDED
	return minf(sum, MOST)
