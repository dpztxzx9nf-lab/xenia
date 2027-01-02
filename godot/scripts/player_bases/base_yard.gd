extends RefCounted
## Player-placed yard pieces: defenses, lights, signs, flags and furniture. They snap to
## posts round the walls, to the open yard, and to a spot inside each bay. Layout matters:
## hordes walk into what stands in their way, traps cut and slow them, and lights draw them.
##
## A slot is a number. 0 to 23 are the posts outside the walls, six to a side. 24 to 31 are
## the yard round the core. 32 to 47 are inside the bays.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")

const PERIMETER := 24
const YARD := 8
const BAY := 16
const SLOTS := PERIMETER + YARD + BAY
const MOST := 36  # Pieces one base may hold.
const OUT := 2.55  # Metres from the middle of the wall to a perimeter post.
const YARD_R := 3.7

const KINDS: Array[String] = [
	"turret", "spikes", "wire", "propane", "flood", "wall", "corner",
	"sign", "flag", "lamp", "bench", "crate", "table", "cot",
]
const DEFENSE: Array[String] = ["turret", "spikes", "wire", "propane", "flood", "wall", "corner"]
const LOOKS: Array[String] = ["sign", "flag", "lamp", "bench", "crate", "table", "cot"]
const LIGHTS: Array[String] = ["flood", "lamp"]
const TRAPS: Array[String] = ["spikes", "wire", "propane"]
const SOLID: Array[String] = ["turret", "propane", "flood", "wall", "corner", "sign", "flag", "lamp", "bench", "crate", "table", "cot"]

const SPECS := {
	"turret": {"short": "Yard Turret", "title": "YARD TURRET", "blurb": "A gun on a post outside the wall. It needs the generator, and it shoots infected that come near.", "hardware": 12, "scrap": 28, "most": 4, "hp": 160.0, "range": 16.0, "damage": 1.2, "period": 0.5},
	"spikes": {"short": "Spike Strip", "title": "SPIKE STRIP", "blurb": "A strip of nails across a path. Infected who walk it are cut and slowed.", "hardware": 4, "scrap": 16, "most": 8, "hp": 80.0},
	"wire": {"short": "Barbed Wire", "title": "BARBED WIRE", "blurb": "A coil of wire on pickets. It slows infected and cuts them as they push through.", "hardware": 5, "scrap": 18, "most": 8, "hp": 90.0},
	"propane": {"short": "Propane Trap", "title": "PROPANE TANK TRAP", "blurb": "A tank on its side. Shoot it, or let a crowd stand on it, and it bursts.", "hardware": 8, "scrap": 22, "most": 4, "hp": 40.0},
	"flood": {"short": "Floodlight", "title": "YARD FLOODLIGHT", "blurb": "A light on a pole. Switch it, and those of a horde who hang back come to where it shines. A shot can put it out.", "hardware": 7, "scrap": 20, "most": 4, "hp": 70.0},
	"wall": {"short": "Wall Panel", "title": "WALL PANEL", "blurb": "A steel panel on posts. Infected have to go round it or break it.", "hardware": 6, "scrap": 20, "most": 10, "hp": 200.0},
	"corner": {"short": "Corner Brace", "title": "CORNER BRACE", "blurb": "Two short panels set at an angle. They close a corner that a square wall leaves open.", "hardware": 7, "scrap": 22, "most": 8, "hp": 200.0},
	"sign": {"short": "Sign", "title": "YARD SIGN", "blurb": "A board on a post. Write a short name on it.", "hardware": 2, "scrap": 8, "most": 4, "hp": 40.0},
	"flag": {"short": "Flag", "title": "YARD FLAG", "blurb": "A cloth flag in the paint of the base.", "hardware": 2, "scrap": 10, "most": 3, "hp": 40.0},
	"lamp": {"short": "Lamp", "title": "YARD LAMP", "blurb": "A lamp on a post. Switch it. A shot can put it out.", "hardware": 3, "scrap": 12, "most": 6, "hp": 50.0},
	"bench": {"short": "Bench", "title": "BENCH", "blurb": "A wooden bench for the yard or a bay.", "hardware": 2, "scrap": 10, "most": 4, "hp": 50.0},
	"crate": {"short": "Crate", "title": "CRATE", "blurb": "A wooden crate. It stands where you put it.", "hardware": 1, "scrap": 6, "most": 6, "hp": 40.0},
	"table": {"short": "Table", "title": "TABLE", "blurb": "A table for a bay or the yard.", "hardware": 2, "scrap": 10, "most": 3, "hp": 50.0},
	"cot": {"short": "Cot", "title": "COT", "blurb": "A canvas cot.", "hardware": 2, "scrap": 8, "most": 3, "hp": 40.0},
}

const PAINT: Array[Color] = [
	Color("C4B49A"), Color("6B5A45"), Color("4A5340"), Color("3D4A55"), Color("8B3A32"), Color("2F3338"),
	Color("5A3A28"), Color("1F3A4A"),
]
const SHAPES: Array[String] = ["Square ring", "Chamfered corners", "Gatehouse"]
const SIGN_MOST := 16


static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, {})


static func known(kind: String) -> bool:
	return kind in KINDS


static func is_part(told: Variant) -> bool:
	if told is not String or not (told as String).begins_with("y") or not (told as String).substr(1).is_valid_int():
		return false
	var i := int((told as String).substr(1))
	return told == "y%d" % i and i >= 0 and i < MOST


static func part_of(i: int) -> String:
	return "y%d" % i


static func slot_ok(slot: int) -> bool:
	return slot >= 0 and slot < SLOTS


static func fits(kind: String, slot: int) -> bool:
	if not known(kind) or not slot_ok(slot):
		return false
	if kind in DEFENSE:
		return slot < PERIMETER
	if kind in ["bench", "crate", "table", "cot"]:
		return slot >= PERIMETER
	return true


## Where a slot stands, in the base's own space, and which way it looks: out for a perimeter post.
static func slot_at(slot: int) -> Array:
	if slot < PERIMETER:
		var side := slot / 6
		var k := slot % 6
		var x := -10.0 + k * 4.0
		var turn := side * PI * 0.5
		var at := Vector3(x, 0.0, Catalog.COMPOUND + OUT).rotated(Vector3.UP, turn)
		return [at, turn]
	if slot < PERIMETER + YARD:
		var i := slot - PERIMETER
		var turn := i * TAU / float(YARD)
		return [Vector3(sin(turn) * YARD_R, 0.0, cos(turn) * YARD_R), turn]
	var bay := slot - PERIMETER - YARD
	var at := Catalog.bay_offset(bay) + Vector3(0.0, 0.0, 1.15).rotated(Vector3.UP, Catalog.bay_turn(bay))
	return [at, Catalog.bay_turn(bay)]


static func nearest(off: Vector3, kind: String, taken: Dictionary) -> int:
	var best := -1
	var least := 3.4
	for slot in SLOTS:
		if taken.has(slot) or not fits(kind, slot):
			continue
		var gap := off.distance_to(slot_at(slot)[0])
		if gap < least:
			least = gap
			best = slot
	return best


static func count_of(yard: Array, kind: String) -> int:
	return yard.filter(func(row: Dictionary) -> bool: return String(row.get("kind", "")) == kind).size()


static func taken_slots(yard: Array) -> Dictionary:
	var found := {}
	for row: Dictionary in yard:
		found[int(row["slot"])] = true
	return found


static func clean_sign(told: Variant) -> String:
	var kept := ""
	if told is String:
		for letter: String in (told as String).left(40):
			if letter in " _-'" or letter.to_lower() != letter.to_upper() or letter.is_valid_int():
				kept += letter
	return kept.strip_edges().left(SIGN_MOST)


static func clean(raw: Variant) -> Array:
	var found: Array = []
	var used := {}
	if raw is not Array:
		return found
	for each: Variant in raw:
		if found.size() >= MOST or each is not Dictionary:
			continue
		var kind := String(each.get("kind", ""))
		var slot := int(each["slot"]) if ClanPass.number(each.get("slot")) else -1
		if not fits(kind, slot) or used.has(slot) or count_of(found, kind) >= int(spec(kind).get("most", 1)):
			continue
		used[slot] = true
		var row := {
			"kind": kind,
			"slot": slot,
			"on": each.get("on") != false,
			"worn": clampi(int(each["worn"]) if ClanPass.number(each.get("worn")) else 0, 0, 100),
		}
		if kind == "sign":
			row["text"] = clean_sign(each.get("text", ""))
		found.append(row)
	return found


static func hp_of(kind: String) -> float:
	return float(spec(kind).get("hp", 40.0))


static func cost(kind: String) -> Vector2i:
	var row: Dictionary = spec(kind)
	return Vector2i(int(row.get("hardware", 0)), int(row.get("scrap", 0)))
