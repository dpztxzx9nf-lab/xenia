extends RefCounted
## What a breed was bred for: how it is by nature, how well it hears and smells, how it runs and
## how it fights. dog_body.gd says what it looks like. No two dogs of a breed are quite the same:
## `nature` moves each of these a little, by a number that the dog keeps for life.
##
## Traits go from 0 to 1. `bold` stands its ground, `lively` plays and wanders, `vocal` barks,
## `clever` reads a situation and learns from it, `close` stays by its person, `prey` chases game.

const TRAITS: Array[String] = ["bold", "lively", "vocal", "clever", "close", "prey"]
const VARIES := 0.16

## `ears` and `nose` are metres, `fast` metres a second and `wind` the seconds it can run flat out.
## `voice` is how high it barks, `eats` how much against a middling dog, `coat` how it bears cold.
## `place` is where it goes beside its person: to the right, and ahead.
const BREEDS := {
	"shepherd": {"title": "German Shepherd", "job": "Guard", "does": "Keeps itself between you and trouble", "bold": 0.80, "lively": 0.55, "vocal": 0.55, "clever": 0.90, "close": 0.75, "prey": 0.35,
		"ears": 30.0, "nose": 26.0, "fast": 11.0, "wind": 80.0, "bite": 0.60, "every": 1.15, "health": 105.0, "fights": &"guard", "voice": 0.92, "eats": 1.15, "coat": 0.8, "place": Vector2(1.7, 0.6)},
	"lab": {"title": "Labrador", "job": "Retriever", "does": "Fetches the small game you shoot", "bold": 0.60, "lively": 0.70, "vocal": 0.40, "clever": 0.70, "close": 0.85, "prey": 0.40,
		"ears": 26.0, "nose": 38.0, "fast": 10.5, "wind": 75.0, "bite": 0.55, "every": 1.15, "health": 100.0, "fights": &"plain", "voice": 0.96, "eats": 1.15, "coat": 0.7, "place": Vector2(-1.7, 0.2)},
	"husky": {"title": "Husky", "job": "Endurance", "does": "Hardly tires, hears far, answers wolves", "bold": 0.65, "lively": 0.85, "vocal": 0.60, "clever": 0.60, "close": 0.35, "prey": 0.65,
		"ears": 34.0, "nose": 28.0, "fast": 11.5, "wind": 240.0, "bite": 0.55, "every": 1.10, "health": 100.0, "fights": &"plain", "voice": 1.02, "eats": 1.0, "coat": 1.0, "place": Vector2(-3.0, 3.2)},
	"collie": {"title": "Border Collie", "job": "Herder", "does": "Circles the infected and turns them from you", "bold": 0.55, "lively": 0.90, "vocal": 0.45, "clever": 1.00, "close": 0.70, "prey": 0.30,
		"ears": 31.0, "nose": 22.0, "fast": 12.5, "wind": 150.0, "bite": 0.34, "every": 1.05, "health": 85.0, "fights": &"herd", "voice": 1.12, "eats": 0.9, "coat": 0.9, "place": Vector2(3.4, 4.2)},
	"rottweiler": {"title": "Rottweiler", "job": "Fighter", "does": "Bites hard enough to stop one dead", "bold": 0.95, "lively": 0.35, "vocal": 0.30, "clever": 0.60, "close": 0.75, "prey": 0.25,
		"ears": 23.0, "nose": 22.0, "fast": 9.6, "wind": 45.0, "bite": 1.00, "every": 1.55, "health": 145.0, "fights": &"maul", "voice": 0.78, "eats": 1.5, "coat": 0.6, "place": Vector2(1.9, -0.6)},
	"bloodhound": {"title": "Bloodhound", "job": "Tracker", "does": "Leads you along a scent to game", "bold": 0.40, "lively": 0.40, "vocal": 0.65, "clever": 0.55, "close": 0.55, "prey": 0.60,
		"ears": 20.0, "nose": 150.0, "fast": 9.0, "wind": 130.0, "bite": 0.45, "every": 1.40, "health": 110.0, "fights": &"bay", "voice": 0.78, "eats": 1.4, "coat": 0.4, "place": Vector2(1.8, 3.0)},
	"pointer": {"title": "Pointer", "job": "Bird dog", "does": "Freezes and points at game without a sound", "bold": 0.45, "lively": 0.80, "vocal": 0.20, "clever": 0.75, "close": 0.60, "prey": 0.55,
		"ears": 25.0, "nose": 75.0, "fast": 12.0, "wind": 160.0, "bite": 0.42, "every": 1.20, "health": 90.0, "fights": &"bay", "voice": 0.98, "eats": 1.05, "coat": 0.2, "place": Vector2(-3.6, 5.0)},
	"greyhound": {"title": "Greyhound", "job": "Courser", "does": "Runs down rabbits, then sleeps it off", "bold": 0.35, "lively": 0.30, "vocal": 0.10, "clever": 0.45, "close": 0.65, "prey": 0.95,
		"ears": 24.0, "nose": 14.0, "fast": 17.0, "wind": 28.0, "bite": 0.40, "every": 0.95, "health": 80.0, "fights": &"dart", "voice": 0.98, "eats": 1.1, "coat": 0.0, "place": Vector2(-1.8, -0.8)},
	"terrier": {"title": "Jack Russell", "job": "Lookout", "does": "Hears trouble long before you do", "bold": 0.85, "lively": 0.95, "vocal": 0.90, "clever": 0.70, "close": 0.55, "prey": 0.80,
		"ears": 46.0, "nose": 24.0, "fast": 9.8, "wind": 120.0, "bite": 0.26, "every": 0.80, "health": 65.0, "fights": &"dart", "voice": 1.35, "eats": 0.5, "coat": 0.3, "place": Vector2(1.2, 2.2)},
	"mutt": {"title": "Mutt", "job": "Survivor", "does": "Eats little, heals fast, fears nothing for long", "bold": 0.65, "lively": 0.60, "vocal": 0.50, "clever": 0.80, "close": 0.80, "prey": 0.45,
		"ears": 28.0, "nose": 30.0, "fast": 10.8, "wind": 110.0, "bite": 0.50, "every": 1.10, "health": 100.0, "fights": &"plain", "voice": 1.06, "eats": 0.75, "coat": 0.6, "place": Vector2(-1.9, -0.2)},
}

## The first three of the first three breeds are in saves from before there were packs.
const NAMES := {
	"shepherd": ["Ranger", "Bramble", "Scout", "Asta", "Kaiser", "Sable"], "lab": ["Biscuit", "Maple", "Barley", "Otis", "Hazel", "Murphy"], "husky": ["Frost", "Juniper", "Echo", "Koda", "Sitka", "Nanuk"],
	"collie": ["Fern", "Moss", "Skye", "Tweed", "Wren", "Bryn"], "rottweiler": ["Bruno", "Hilda", "Magnus", "Greta", "Tank", "Opal"], "bloodhound": ["Copper", "Hattie", "Boone", "Delia", "Virgil", "Etta"],
	"pointer": ["Quill", "Sadie", "Birch", "Remy", "Tansy", "Gunnar"], "greyhound": ["Swift", "Willow", "Comet", "Ada", "Slate", "Pearl"], "terrier": ["Pip", "Nettle", "Button", "Tilly", "Jasper", "Moxie"],
	"mutt": ["Rusty", "Patches", "Lucky", "Rosie", "Digger", "Penny"],
}

const WORDS := {
	"bold": ["Fearless", "Shy"], "lively": ["Playful", "Easygoing"], "vocal": ["Talkative", "Quiet"], "clever": ["Clever", "Stubborn"], "close": ["Devoted", "Independent"], "prey": ["Born hunter", "Gentle"],
}


static func known(breed: Variant) -> bool:
	return breed is String and BREEDS.has(breed)


static func title(breed: String) -> String:
	return BREEDS[breed]["title"]


## The traits of one dog.
static func nature(breed: String, soul: int) -> Dictionary[String, float]:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([breed, soul])
	var found: Dictionary[String, float] = {}
	for trait_name in TRAITS:
		found[trait_name] = clampf(float(BREEDS[breed][trait_name]) + dice.randf_range(-VARIES, VARIES), 0.02, 1.0)
	return found


## What stands out about it, in two words.
static func character(traits: Dictionary[String, float]) -> String:
	var order := TRAITS.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return absf(traits[a] - 0.52) > absf(traits[b] - 0.52))
	return "%s, %s" % [WORDS[order[0]][0 if traits[order[0]] > 0.52 else 1], String(WORDS[order[1]][0 if traits[order[1]] > 0.52 else 1]).to_lower()]


const LONGEST := 14


## A name that somebody gave their dog: letters, digits, spaces, - and \', or "" for none.
static func clean_name(what: Variant) -> String:
	if what is not String:
		return ""
	var out := ""
	for letter: String in (what as String).left(60):
		if letter.to_upper() != letter.to_lower() or letter in "0123456789-' ":
			out += letter
	while "  " in out:
		out = out.replace("  ", " ")
	return out.strip_edges().left(LONGEST).strip_edges()


## A name that nobody in the pack has yet, always the same for the same dog.
static func name_for(breed: String, soul: int, taken: Array) -> String:
	var names: Array = NAMES[breed]
	for i in names.size():
		var name: String = names[posmod(soul + i, names.size())]
		if name not in taken:
			return name
	return names[posmod(soul, names.size())]
