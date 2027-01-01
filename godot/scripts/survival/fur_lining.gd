extends RefCounted
## Fur sewn into the player's clothes, by a fire, from the pelts of what they hunted. Each piece
## keeps out some of the cold for good. Those worth least at a stall are used first, a bear
## or a bison only for the coat, and nobody wears the skin of something infected.
##
## Hides of what has hooves make leather: soft boots that are hard to hear, and a pack that holds more.

const Goods := preload("res://scripts/wildlife/hunt_goods.gd")

const PIECES: Array[Dictionary] = [
	{"label": "fur gloves", "pelts": 2},
	{"label": "a fur vest", "pelts": 4},
	{"label": "a fur coat", "pelts": 6},
]
const LEATHER: Array[Dictionary] = [
	{"label": "hide boots", "pelts": 3},
	{"label": "a hide pack", "pelts": 5},
]
const HIDES: Array[String] = ["deer_hide", "pronghorn_hide", "boar_hide", "cowhide", "horse_hide", "elk_hide", "bighorn_hide", "moose_hide", "bison_robe"]
const BOOTS := 0.85  # Of the noise of a step.
const PACK := 2  # More slots in the backpack.
## What comes before what: [fur or leather, which piece].
const ORDER: Array[Array] = [[false, 0], [true, 0], [false, 1], [true, 1], [false, 2]]
const WORN: Array[String] = ["", "Fur gloves", "Fur gloves and vest", "Fur coat, vest and gloves"]
const BIG: Array[String] = ["bear_pelt", "grizzly_pelt", "bison_robe", "moose_hide"]  # Only for the coat.
const BIG_COUNTS := 4
const UNFIT: Array[String] = ["infected", "blighted", "feather"]


## What can be sewn now, the first in order that there is enough for:
## {"leather": whether it is that, "label", "uses": [[pelt, how many]]}, or nothing.
static func next(furs: int, leathers: int, pelts: Dictionary) -> Dictionary:
	for row in ORDER:
		if row[1] != (leathers if row[0] else furs):
			continue
		var uses := plan_leather(leathers, pelts) if row[0] else plan(furs, pelts)
		if not uses.is_empty():
			return {"leather": row[0], "label": (LEATHER if row[0] else PIECES)[row[1]]["label"], "uses": uses}
	return {}


static func plan_leather(have: int, pelts: Dictionary) -> Array[Array]:
	var made: Array[Array] = []
	if have >= LEATHER.size():
		return made
	var want: int = LEATHER[have]["pelts"]
	for id in HIDES:
		var count := mini(int(pelts.get(id, 0)), want)
		if count > 0:
			made.append([id, count])
			want -= count
		if want <= 0:
			return made
	made.clear()
	return made


## What they wear of it all, in a line for the backpack.
static func worn_words(furs: int, leathers: int) -> String:
	var words := PackedStringArray()
	if furs > 0:
		words.append(WORN[furs])
	if leathers > 0:
		words.append(["Hide boots", "Hide boots and pack"][leathers - 1])
	return ", ".join(words)


## [[pelt, how many]] for the next piece, or empty when there are too few or nothing left to sew.
static func plan(have: int, pelts: Dictionary) -> Array[Array]:
	var made: Array[Array] = []
	if have >= PIECES.size():
		return made
	var want: int = PIECES[have]["pelts"]
	var kinds: Array[String] = []
	for id: String in pelts:
		if int(pelts[id]) > 0 and not UNFIT.any(func(word: String) -> bool: return id.contains(word)) and (id not in BIG or have == PIECES.size() - 1):
			kinds.append(id)
	kinds.sort_custom(func(a: String, b: String) -> bool: return _worth(a) < _worth(b))
	for id in kinds:
		var each := BIG_COUNTS if id in BIG else 1
		var count := mini(int(pelts[id]), ceili(float(want) / each))
		made.append([id, count])
		want -= count * each
		if want <= 0:
			return made
	made.clear()
	return made


static func _worth(id: String) -> int:
	return int(Goods.PELTS[id]["worth"]) if Goods.PELTS.has(id) else 50
