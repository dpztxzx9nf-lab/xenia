extends RefCounted
## Fur sewn into the player's clothes, by a fire, from the pelts of what they hunted. Each piece
## keeps out some of the cold for good. Those worth least at a stall are used first, a bear
## or a bison only for the coat, and nobody wears the skin of something infected.

const Goods := preload("res://scripts/wildlife/hunt_goods.gd")

const PIECES: Array[Dictionary] = [
	{"label": "fur gloves", "pelts": 2},
	{"label": "a fur vest", "pelts": 4},
	{"label": "a fur coat", "pelts": 6},
]
const WORN: Array[String] = ["", "Fur gloves", "Fur gloves and vest", "Fur coat, vest and gloves"]
const BIG: Array[String] = ["bear_pelt", "grizzly_pelt", "bison_robe", "moose_hide"]  # Only for the coat.
const BIG_COUNTS := 4
const UNFIT: Array[String] = ["infected", "blighted", "feather"]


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
