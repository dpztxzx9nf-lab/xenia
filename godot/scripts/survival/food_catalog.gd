extends RefCounted
## Food and drink of the open world: what each is called, how far it fills, and for some a buff and
## how long it lasts. Cooking turns what was found, hunted or grown into the better meals.

## What is carried in the satchel. The first five were all there was once, and saves still name them.
const IDS: Array[String] = [
	"hearty_stew", "herbal_tea", "spiced_jerky", "fresh_berries", "greenhouse_greens",
	"meat_potatoes", "vegetable_soup", "roast_corn", "baked_potato", "canned_food", "bottled_water", "canteen",
	"potato", "corn", "tomato",
	"fish_potatoes", "fish_stew", "grilled_fish",
]
## Meat is carried by wildlife_manager.gd. It is eaten and cooked like all the rest.
const MEAT := "cooked_meat"
const RAW := "raw_meat"
const ANY_MEAT := "meat"  # In a recipe: raw or cooked.
## Fish are carried by fishing/fish_creel.gd, each as it was caught. One of these is a meal of it.
const FISH := "fish"

## `food` and `water` are how far one of them fills, of 100. `seconds` is how long the buff stays. `burst` is the short pep of berries and greens.
const FOOD := {
	"hearty_stew": {
		"food": 60.0, "water": 20.0,
		"label": "Hearty Stew",
		"seconds": 180.0,
		"max_hp": 25.0,
		"stamina_regen": 1.45,
		"tint": Color("E08A3C"),
	},
	"herbal_tea": {
		"food": 0.0, "water": 45.0,
		"label": "Herbal Tea",
		"seconds": 180.0,
		"chill_resist": 0.82,
		"aim_sway": 0.42,
		"tint": Color("8FCB7A"),
	},
	"spiced_jerky": {
		"food": 35.0, "water": 0.0,
		"label": "Spiced Jerky",
		"seconds": 180.0,
		"sprint_drain": 0.62,
		"tac_recover": 1.45,
		"tint": Color("C45A3A"),
	},
	"fresh_berries": {
		"food": 10.0, "water": 8.0,
		"label": "Fresh Berries",
		"seconds": 12.0,
		"burst": 8.0,
		"burst_seconds": 4.0,
		"move_pep": 1.12,
		"tint": Color("D24B6A"),
	},
	"greenhouse_greens": {
		"food": 10.0, "water": 5.0,
		"label": "Fresh Greens",
		"seconds": 12.0,
		"burst": 8.0,
		"burst_seconds": 4.0,
		"move_pep": 1.12,
		"tint": Color("6FBF62"),
	},
	"meat_potatoes": {"label": "Meat and Potatoes", "food": 85.0, "water": 5.0, "tint": Color("D98B4A")},
	"vegetable_soup": {"label": "Vegetable Soup", "food": 45.0, "water": 40.0, "tint": Color("E0673C")},
	"roast_corn": {"label": "Roast Corn", "food": 30.0, "water": 0.0, "tint": Color("F0C94B")},
	"baked_potato": {"label": "Baked Potato", "food": 30.0, "water": 0.0, "tint": Color("D9B26A")},
	"canned_food": {"label": "Canned Beans", "food": 40.0, "water": 5.0, "tint": Color("C9A06A")},
	"bottled_water": {"label": "Bottled Water", "food": 0.0, "water": 50.0, "tint": Color("8CCBEA")},
	"canteen": {"label": "Water", "food": 0.0, "water": 25.0, "most": 5, "tint": Color("8CCBEA")},
	"potato": {"label": "Potato", "food": 8.0, "water": 2.0, "tint": Color("CFA25C")},
	"corn": {"label": "Corn", "food": 12.0, "water": 2.0, "tint": Color("F0C94B")},
	"tomato": {"label": "Tomato", "food": 10.0, "water": 10.0, "tint": Color("E2503F")},
	"fish_potatoes": {"label": "Fish and Potatoes", "food": 80.0, "water": 5.0, "tint": Color("E3B26A")},
	"fish_stew": {"label": "Fish Stew", "food": 60.0, "water": 40.0, "tint": Color("E07F52")},
	"grilled_fish": {"label": "Grilled Fish", "food": 45.0, "water": 5.0, "tint": Color("D9A066")},
	"raw_meat": {"label": "Raw Meat", "food": 0.0, "water": 0.0, "tint": Color("C9564C")},
	"fish": {"label": "Raw Fish", "food": 0.0, "water": 0.0, "tint": Color("9FB8C4")},
	"cooked_meat": {"label": "Cooked Meat", "food": 45.0, "water": 0.0, "tint": Color("E2705A")},
}
## Raw meat and raw fish are only for dogs.
const RAW_FEEDS := 40.0
const FISH_FEEDS := 30.0
## A drink from the canteen, or from the water of a base, fills by this much.
const DRINK := 25.0

## Campfire recipes, best first: what each spends of the raw food in the satchel. Jerky is
## raw meat smoked over a fire by itself, see smoke() in survival_kit.gd.
const RECIPES := {
	"meat_potatoes": {"meat": 1, "potato": 1},
	"fish_potatoes": {"fish": 1, "potato": 1},
	"fish_stew": {"fish": 1, "tomato": 1},
	"hearty_stew": {"fresh_berries": 1, "greenhouse_greens": 1},
	"grilled_fish": {"fish": 1},
	"vegetable_soup": {"potato": 1, "tomato": 1},
	"roast_corn": {"corn": 1},
	"baked_potato": {"potato": 1},
	"herbal_tea": {"greenhouse_greens": 1},
}

const MOST := 99  # Bandages.
const MOST_FOOD := 999  # Of one kind. It only keeps saves sane, CARRY is the real limit.

## What somebody carries on them, in pounds: about a day of meals. The rest has to go home, into the
## pantry and the fridge (player_bases/base_larder.gd). Whoever is over it keeps all they have, they
## only cannot take more. The canteen and the whole fish in the creel do not count, they have room of their own.
const CARRY := 25.0
const POUNDS := {
	"potato": 0.5, "corn": 0.5, "tomato": 0.4, "fresh_berries": 0.3, "greenhouse_greens": 0.3,
	"canned_food": 1.0, "bottled_water": 1.1, "spiced_jerky": 0.3, "herbal_tea": 0.7, "canteen": 0.0,
	"roast_corn": 0.5, "baked_potato": 0.5, "raw_meat": 0.8, "cooked_meat": 0.7, "fish": 0.6,
}
const A_MEAL := 1.2


static func pounds(id: String) -> float:
	return POUNDS.get(id, A_MEAL)


static func pounds_of(food: Dictionary) -> float:
	var sum := 0.0
	for id: String in food:
		sum += pounds(id) * int(food[id])
	return sum


static func label(id: String) -> String:
	return FOOD[id]["label"] if FOOD.has(id) else id


static func tint(id: String) -> Color:
	return FOOD[id]["tint"] if FOOD.has(id) else Color.WHITE


static func seconds(id: String) -> float:
	return float(FOOD[id].get("seconds", 0.0)) if FOOD.has(id) else 0.0


## How far one of them fills, as food and then water.
static func fills(id: String) -> Vector2:
	return Vector2(FOOD[id]["food"], FOOD[id]["water"]) if FOOD.has(id) else Vector2.ZERO


## Whether it is food, or a drink, for somebody who needs just that. A little water in a can of beans does not count.
static func feeds(id: String) -> bool:
	return fills(id).x > 0.0 and fills(id).x * 3.0 >= fills(id).y


static func quenches(id: String) -> bool:
	return fills(id).y > 0.0 and fills(id).y * 3.0 >= fills(id).x


static func is_drink(id: String) -> bool:
	return fills(id).y > fills(id).x


static func most(id: String) -> int:
	return int(FOOD[id].get("most", MOST_FOOD)) if FOOD.has(id) else 0


static func is_food(id: String) -> bool:
	return FOOD.has(id)


static func recipe_ready(id: String, food: Dictionary) -> bool:
	if not RECIPES.has(id):
		return false
	var needs: Dictionary = RECIPES[id]
	for raw: String in needs:
		if int(food.get(raw, 0)) < int(needs[raw]):
			return false
	return true
