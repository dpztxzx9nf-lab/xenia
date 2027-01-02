extends RefCounted
## The building goods that used to be counted as scrap: nails, sheet metal, pipe, wire,
## electronics, planks and duct tape. One table for the wallet, the vault, trade and every cost.
## A cost that was so much scrap asks for this mix of the same count, so old prices still add up.

const IDS: Array[String] = ["nails", "sheet_metal", "pipe", "wire", "electronics", "planks", "duct_tape"]
const LABEL := {
	"nails": "Nails",
	"sheet_metal": "Sheet Metal",
	"pipe": "Pipe",
	"wire": "Wire",
	"electronics": "Electronics",
	"planks": "Planks",
	"duct_tape": "Duct Tape",
}
const TINT := {
	"nails": Color("C9B48A"),
	"sheet_metal": Color("B7C2C8"),
	"pipe": Color("9AA3A8"),
	"wire": Color("D08A3A"),
	"electronics": Color("6FBF8A"),
	"planks": Color("C4A06A"),
	"duct_tape": Color("D9D3C4"),
}
const PICTURE := {
	"nails": "nails",
	"sheet_metal": "steel",
	"pipe": "pipe",
	"wire": "wire",
	"electronics": "electronics",
	"planks": "planks",
	"duct_tape": "duct_tape",
}
## How a heap of the old scrap splits. The shares add to 18.
const SHARE := {
	"nails": 4,
	"sheet_metal": 3,
	"pipe": 2,
	"wire": 3,
	"electronics": 1,
	"planks": 3,
	"duct_tape": 2,
}
const PARTS := 18
const WORTH := 2  # What one of any of these is worth next to the others, as one scrap was.


static func is_one(id: String) -> bool:
	return id in IDS


static func label(id: String) -> String:
	return String(LABEL.get(id, id.capitalize()))


static func picture(id: String) -> String:
	return String(PICTURE.get(id, id))


static func total(heap: Dictionary) -> int:
	var n := 0
	for id: String in IDS:
		n += maxi(0, int(heap.get(id, 0)))
	return n


## Split `amount` across the shares, largest remainder first, so the pieces add back to `amount`.
static func from_scrap(amount: int) -> Dictionary[String, int]:
	var made: Dictionary[String, int] = {}
	amount = maxi(0, amount)
	if amount == 0:
		return made
	var left := amount
	var rest: Array = []
	for id: String in IDS:
		var raw := amount * int(SHARE[id])
		var some := raw / PARTS
		made[id] = some
		left -= some
		rest.append([raw % PARTS, id])
	rest.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]) or int(a[0]) == int(b[0]) and String(a[1]) < String(b[1]))
	var i := 0
	while left > 0 and i < rest.size():
		var id: String = rest[i][1]
		made[id] = int(made.get(id, 0)) + 1
		left -= 1
		i += 1
	for id: String in made.keys():
		if int(made[id]) <= 0:
			made.erase(id)
	return made


static func recipe(scrap_cost: int) -> Dictionary[String, int]:
	return from_scrap(scrap_cost)


static func clean(told: Variant, most := 99999) -> Dictionary[String, int]:
	var made: Dictionary[String, int] = {}
	if told is Dictionary:
		for id: Variant in told:
			if is_one(str(id)) and int(told[id]) > 0:
				made[str(id)] = mini(int(told[id]), most)
	return made


## An old save that only has scrap, or a new one that already has the mix.
static func from_save(data: Dictionary, key: String, scrap_key: String) -> Dictionary[String, int]:
	if data.get(key) is Dictionary:
		return clean(data[key])
	return from_scrap(maxi(0, int(data.get(scrap_key, 0))))


static func add(heap: Dictionary, more: Dictionary) -> void:
	for id: String in more:
		if not is_one(id):
			continue
		var n := int(more[id])
		if n <= 0:
			continue
		heap[id] = int(heap.get(id, 0)) + n


static func can_pay(heap: Dictionary, need: Dictionary) -> bool:
	for id: String in need:
		if int(heap.get(id, 0)) < int(need[id]):
			return false
	return true


static func take(heap: Dictionary, need: Dictionary) -> bool:
	if not can_pay(heap, need):
		return false
	for id: String in need:
		var n := int(need[id])
		if n <= 0:
			continue
		heap[id] = int(heap.get(id, 0)) - n
		if int(heap[id]) <= 0:
			heap.erase(id)
	return true


## Take as many as `amount` from the heap, largest piles first. Returns what was taken.
static func take_total(heap: Dictionary, amount: int) -> Dictionary[String, int]:
	var got: Dictionary[String, int] = {}
	amount = mini(maxi(0, amount), total(heap))
	var order: Array[String] = IDS.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return int(heap.get(a, 0)) > int(heap.get(b, 0)))
	for id: String in order:
		if amount <= 0:
			break
		var some := mini(amount, int(heap.get(id, 0)))
		if some <= 0:
			continue
		got[id] = some
		heap[id] = int(heap[id]) - some
		amount -= some
		if int(heap[id]) <= 0:
			heap.erase(id)
	return got


static func merge_into(into: Dictionary, from: Dictionary) -> void:
	add(into, from)


static func words(heap: Dictionary) -> String:
	var bits := PackedStringArray()
	for id: String in IDS:
		var n := int(heap.get(id, 0))
		if n > 0:
			bits.append("%d %s" % [n, label(id).to_lower()])
	if bits.is_empty():
		return ""
	if bits.size() == 1:
		return bits[0]
	return "%s and %s" % [", ".join(bits.slice(0, -1)), bits[-1]]


static func cost_words(scrap_cost: int) -> String:
	return words(recipe(scrap_cost))


static func short_words(heap: Dictionary) -> String:
	var bits := PackedStringArray()
	for id: String in IDS:
		var n := int(heap.get(id, 0))
		if n > 0:
			bits.append("%d %s" % [n, label(id)])
	return "  ·  ".join(bits)
