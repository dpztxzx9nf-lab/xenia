extends RefCounted
## The trophy wall of a base. It fills itself: named infected, bear pelts, rare finds, and
## the nights and tiers the base has come through. Visitors and clanmates can read it.

const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const MOST := 16
const FIRST: Array[String] = ["Ash", "Red", "Hollow", "Pale", "Bent", "Scar", "Mute", "Rook", "Nell", "Hobb", "Wren", "Pike"]
const LAST: Array[String] = ["Walker", "Howler", "Brute", "Lurker", "Runner", "Crawler"]
const BEARS: Array[String] = ["bear_pelt", "grizzly_pelt", "blighted_bear_pelt", "cougar_pelt"]
## Every hide and bundle a hunt can bring home. The wall takes them all, not only the bears.
const HUNTS: Array[String] = [
	"deer_hide", "wolf_pelt", "infected_pelt", "bear_pelt", "boar_hide", "rabbit_pelt",
	"elk_hide", "moose_hide", "bison_robe", "pronghorn_hide", "bighorn_hide", "horse_hide",
	"cowhide", "coyote_pelt", "fox_pelt", "cougar_pelt", "grizzly_pelt", "raccoon_pelt",
	"feathers", "blighted_bear_pelt",
]
const HUNT_TITLES := {
	"deer_hide": "Deer Hide", "wolf_pelt": "Wolf Pelt", "infected_pelt": "Infected Pelt",
	"bear_pelt": "Black Bear Pelt", "boar_hide": "Boar Hide", "rabbit_pelt": "Rabbit Pelt",
	"elk_hide": "Elk Hide", "moose_hide": "Moose Hide", "bison_robe": "Bison Robe",
	"pronghorn_hide": "Pronghorn Hide", "bighorn_hide": "Bighorn Hide", "horse_hide": "Horse Hide",
	"cowhide": "Cowhide", "coyote_pelt": "Coyote Pelt", "fox_pelt": "Fox Pelt",
	"cougar_pelt": "Cougar Pelt", "grizzly_pelt": "Grizzly Pelt", "raccoon_pelt": "Raccoon Pelt",
	"feathers": "Bundle of Feathers", "blighted_bear_pelt": "Blighted Bear Pelt",
}

static func named_kill(zombie: Node) -> String:
	if zombie == null:
		return ""
	var kind_told: Variant = zombie.get("kind") if zombie.get("kind") != null else zombie.get_meta("kind", null)
	var variant_told: Variant = zombie.get("variant") if zombie.get("variant") != null else zombie.get_meta("variant", null)
	var id_told: Variant = zombie.get("arena_id") if zombie.get("arena_id") != null else zombie.get_meta("arena_id", null)
	if kind_told == null or variant_told == null:
		return ""
	var kind := int(kind_told)
	var variant := int(variant_told)
	var id := int(id_told) if id_told != null else -1
	if id < 0:
		id = int(zombie.get_instance_id() % 9973)
	if kind < 2 and variant not in [Variants.ARMORED, Variants.HOWLER, Variants.LURKER, Variants.FLANKER]:
		return ""
	var first: String = FIRST[posmod(id, FIRST.size())]
	var last: String = "Brute" if kind >= 2 else LAST[clampi(variant, 0, LAST.size() - 1)]
	if variant == Variants.HOWLER:
		last = "Howler"
	elif variant == Variants.ARMORED:
		last = "Plate"
	return "%s the %s" % [first, last]


static func add(trophies: Array, kind: String, title: String) -> Array:
	title = title.strip_edges().left(28)
	if title == "" or trophies.any(func(row: Dictionary) -> bool: return String(row.get("title", "")) == title):
		return trophies
	var next := trophies.duplicate()
	next.append({"kind": kind, "title": title, "when": int(Time.get_unix_time_from_system())})
	while next.size() > MOST:
		next.pop_front()
	return next


static func clean(raw: Variant) -> Array:
	var found: Array = []
	if raw is not Array:
		return found
	for each: Variant in raw:
		if found.size() >= MOST or each is not Dictionary:
			continue
		var kind := String(each.get("kind", ""))
		var title := String(each.get("title", "")).strip_edges().left(28)
		if kind not in ["kill", "pelt", "find", "tier", "night"] or title == "":
			continue
		if found.any(func(row: Dictionary) -> bool: return String(row["title"]) == title):
			continue
		found.append({"kind": kind, "title": title, "when": int(each["when"]) if ClanPass.number(each.get("when")) else 0})
	return found


static func raise(trim: Color, accent: Color, trophies: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "TrophyWall"
	Look._stand(root, "trophy|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw(kit, trim, accent))
	if Look.solids_only:
		return root
	var n := 0
	for row: Dictionary in trophies:
		var letters := Label3D.new()
		letters.text = String(row["title"])
		letters.font_size = 28
		letters.pixel_size = 0.0034
		letters.modulate = Color("F3E6C8")
		letters.outline_size = 4
		letters.outline_modulate = Color("1A1C1E")
		letters.position = Vector3(0.0, 1.88 - n * 0.11, 0.08)
		letters.visibility_range_end = 28.0
		root.add_child(letters)
		n += 1
		if n >= MOST:
			break
	if trophies.is_empty():
		var empty := Label3D.new()
		empty.text = "No trophies yet"
		empty.font_size = 36
		empty.pixel_size = 0.004
		empty.modulate = Color("C4B49A")
		empty.position = Vector3(0, 1.35, 0.08)
		empty.visibility_range_end = 22.0
		root.add_child(empty)
	return root


static func _draw(kit: Kit, trim: Color, accent: Color) -> void:
	var wood := Look._paint(Look.WOOD, Surface.Kind.WOOD)
	var dark := Look._paint(Look.STEEL_DARK)
	kit.box(Vector3(0, 1.15, 0), Vector3(1.85, 2.2, 0.08), wood, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 2.22, 0.02), Vector3(1.9, 0.08, 0.1), Look._paint(trim), Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 0.12, 0.02), Vector3(1.9, 0.08, 0.1), dark, Basis.IDENTITY, 0.01)
	for x: float in [-0.88, 0.88]:
		kit.box(Vector3(x, 1.15, 0.02), Vector3(0.08, 2.2, 0.1), dark, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 2.05, 0.06), Vector3(0.55, 0.08, 0.04), Look._paint(accent), Basis.IDENTITY, 0.0)
