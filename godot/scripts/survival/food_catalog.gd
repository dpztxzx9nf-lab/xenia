extends RefCounted
## Cooked and foraged food of the open world: what each is called, how long its buff lasts,
## and what it does while it lasts. Cooking turns found greens and berries into the longer meals.

const IDS: Array[String] = ["hearty_stew", "herbal_tea", "spiced_jerky", "fresh_berries", "greenhouse_greens"]

## `seconds` is how long the buff stays. `burst` is the short pep of berries and greens.
const FOOD := {
	"hearty_stew": {
		"label": "Hearty Stew",
		"seconds": 180.0,
		"max_hp": 25.0,
		"stamina_regen": 1.45,
		"tint": Color("E08A3C"),
	},
	"herbal_tea": {
		"label": "Herbal Tea",
		"seconds": 180.0,
		"chill_resist": 0.82,
		"aim_sway": 0.42,
		"tint": Color("8FCB7A"),
	},
	"spiced_jerky": {
		"label": "Spiced Jerky",
		"seconds": 180.0,
		"sprint_drain": 0.62,
		"tac_recover": 1.45,
		"tint": Color("C45A3A"),
	},
	"fresh_berries": {
		"label": "Fresh Berries",
		"seconds": 12.0,
		"burst": 8.0,
		"burst_seconds": 4.0,
		"move_pep": 1.12,
		"tint": Color("D24B6A"),
	},
	"greenhouse_greens": {
		"label": "Fresh Greens",
		"seconds": 12.0,
		"burst": 8.0,
		"burst_seconds": 4.0,
		"move_pep": 1.12,
		"tint": Color("6FBF62"),
	},
}

## Campfire recipes, best first: what each spends of the raw food in the satchel. Jerky takes
## days to dry, so that is only ever found.
const RECIPES := {
	"hearty_stew": {"fresh_berries": 1, "greenhouse_greens": 1},
	"herbal_tea": {"greenhouse_greens": 1},
}

const MOST := 99


static func label(id: String) -> String:
	return FOOD[id]["label"] if FOOD.has(id) else id


static func tint(id: String) -> Color:
	return FOOD[id]["tint"] if FOOD.has(id) else Color.WHITE


static func seconds(id: String) -> float:
	return float(FOOD[id]["seconds"]) if FOOD.has(id) else 0.0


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
