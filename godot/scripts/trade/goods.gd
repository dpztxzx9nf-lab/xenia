extends RefCounted
## What people trade now that money is paper: what each thing is called and what it is worth next to
## the others. Nobody is ever shown that number. It only says how many of one thing make up for
## another, and every trader makes more or less of it, see traders.gd.
##
## The comforts in SWAP are good for nothing but trading. Hardware is what a base, a bench and a
## Gunsmith are built with. Both are kept by wallet.gd. Everything else in a trade is a thing that
## the player uses, and trade_bag.gd knows where it is carried.

const SWAP := {
	"coffee": {"label": "Coffee", "worth": 14, "tint": Color("B98254")},
	"smokes": {"label": "Cigarettes", "worth": 12, "tint": Color("E7DCC2")},
	"whiskey": {"label": "Whiskey", "worth": 30, "tint": Color("D98B35")},
	"batteries": {"label": "Batteries", "worth": 8, "tint": Color("E0B93C")},
	"soap": {"label": "Soap", "worth": 6, "tint": Color("BFD8CF")},
}
const HARDWARE := 10  # Hinges, bolts, wire and motors. One of these is worth so much,
const SCRAP := 2  # and one scrap so much.
const MAGAZINE := 10.0  # People count in magazines: everybody knows what one is good for.

## What turns up where: how likely each is. "pay" is what somebody gives for work, and that always
## has hardware in it.
const FOUND := {
	"": {"hardware": 5, "batteries": 3, "soap": 2, "coffee": 2, "smokes": 2},
	"till": {"smokes": 4, "batteries": 4, "coffee": 2, "soap": 2, "whiskey": 1},
	"safe": {"whiskey": 3, "smokes": 3, "antibiotics": 3, "coffee": 1, "batteries": 1},
	"kitchen": {"coffee": 4, "soap": 2, "whiskey": 2},
	"clinic": {"antibiotics": 3, "soap": 3, "bandage": 3},
	"workshop": {"hardware": 6, "batteries": 3},
	"army": {"hardware": 3, "batteries": 3, "smokes": 4, "antibiotics": 1},
	"sea": {"hardware": 4, "whiskey": 2, "smokes": 2, "batteries": 1},
	"pay": {"coffee": 3, "smokes": 3, "batteries": 3, "antibiotics": 2, "whiskey": 2},
}
const WORTH := {"hardware": HARDWARE, "scrap": SCRAP, "antibiotics": 45, "bandage": 12}
const MOST_KINDS := 4
const PER_KIND := 110.0  # For about so much there is one kind more.


static func is_swap(told: Variant) -> bool:
	return told is String and SWAP.has(told)


static func worth(id: String) -> int:
	return SWAP[id]["worth"] if SWAP.has(id) else int(WORTH.get(id, 0))


## All of what is in a find or a purse together.
static func worth_of(goods: Dictionary) -> int:
	var sum := 0
	for id: String in goods:
		sum += worth(id) * int(goods[id])
	return sum


## So much worth as things: rows as loot_spill.gd has them, of what turns up in such a place.
## On average it comes to what was asked, and there is always something.
static func draw(amount: float, from := "", dice: RandomNumberGenerator = null) -> Array[Array]:
	var made: Array[Array] = []
	if amount <= 0.0:
		return made
	if dice == null:
		dice = RandomNumberGenerator.new()
		dice.randomize()
	var odds: Dictionary = (FOUND.get(from, FOUND[""]) as Dictionary).duplicate()
	if from == "pay":
		var half := roundi(amount * 0.5 / HARDWARE)
		if half > 0:
			made.append(["hardware", half])
			amount -= half * HARDWARE
	var kinds := clampi(1 + int(amount / PER_KIND), 1, MOST_KINDS)
	while kinds > 0 and not odds.is_empty() and amount > 0.0:
		var id := _pick(odds, dice)
		odds.erase(id)
		var each := float(worth(id))
		if each > amount * 1.6 and not odds.is_empty():
			continue  # Too good for a find like this.
		var share := amount / kinds / each
		var count := int(share) + (1 if dice.randf() < share - int(share) else 0)
		if count == 0 and made.is_empty() and kinds == 1:
			count = 1
		amount -= count * each
		kinds -= 1
		if count > 0:
			made.append([id, count])
	return made


static func _pick(odds: Dictionary, dice: RandomNumberGenerator) -> String:
	var total := 0
	for id: String in odds:
		total += int(odds[id])
	var roll := dice.randi_range(1, total)
	for id: String in odds:
		roll -= int(odds[id])
		if roll <= 0:
			return id
	return ""


## Old money, as goods of the same worth or a little more. Half of it is hardware, so a base can
## still be built with it, and the rest is the comforts.
static func for_money(money: int) -> Dictionary:
	var made := {"hardware": 0, "goods": {}}
	if money <= 0:
		return made
	made["hardware"] = ceili(money * 0.5 / HARDWARE)
	var left: int = money - made["hardware"] * HARDWARE
	var order: Array = SWAP.keys()
	for i in order.size():
		if left <= 0:
			break
		var each := worth(order[i])
		var count := ceili(float(left) / (order.size() - i) / each)
		made["goods"][order[i]] = count
		left -= count * each
	return made


## Only what there is, in whole numbers.
static func clean(told: Variant, most := 99999) -> Dictionary[String, int]:
	var made: Dictionary[String, int] = {}
	if told is Dictionary:
		for id: Variant in told:
			if is_swap(id) and ClanPass.number(told[id]) and int(told[id]) > 0:
				made[id] = mini(int(told[id]), most)
	return made


static func label(id: String) -> String:
	if SWAP.has(id):
		return SWAP[id]["label"]
	return {"hardware": "Hardware", "scrap": "Scrap", "antibiotics": "Antibiotics", "bandage": "Bandages"}.get(id, id.capitalize())


## "6 coffee and 2 batteries".
static func words(goods: Dictionary) -> String:
	return joined(goods.keys().filter(func(id: String) -> bool: return int(goods[id]) > 0).map(func(id: String) -> String: return "%d %s" % [goods[id], label(id).to_lower()]))


static func row_words(rows: Array) -> String:
	return joined(rows.map(func(row: Array) -> String: return "%d %s" % [row[1], label(row[0]).to_lower()]))


static func joined(parts: Array) -> String:
	if parts.size() < 2:
		return parts[0] if parts.size() == 1 else ""
	return "%s and %s" % [", ".join(parts.slice(0, -1)), parts[-1]]


## How people say what something is worth: "about 12 magazines".
static func in_magazines(amount: float) -> String:
	var count := roundi(amount / MAGAZINE)
	return "less than a magazine" if count < 1 else "about a magazine" if count == 1 else "about %s magazines" % _grouped(count)


static func _grouped(amount: int) -> String:
	return str(amount) if amount < 1000 else "%d,%03d" % [amount / 1000, amount % 1000]
