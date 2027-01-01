extends RefCounted
## Hunger and thirst, for the player and for dogs: 100 is full and 0 is empty. Both only drop while
## somebody plays, never while they are away, and empty makes slower and weaker but never hurts.
## Every number that sets the pace is here.

const FULL := 100.0
## Below this it shows, and begins to be felt.
const LOW := 30.0
## With less than this missing there is nothing to eat or drink for.
const SATED := 5.0
## Minutes of play from full to empty.
const FOOD_LASTS := 60.0
const WATER_LASTS := 40.0
const RUNNING := 1.6  # So much faster while running.
const DOG_LASTS := 1.25  # A dog of average appetite holds out this much longer than a person.
## What is left with nothing in the stomach: of the top speed when running, and of how fast breath
## comes back. Thirst counts as much as hunger, and the worse of the two is what is felt.
const WEAK_RUN := 0.88
const WEAK_BREATH := 0.5

var food := FULL
var water := FULL


## How much to take off, as food and then water. `appetite` is 1.0 for an average dog.
static func dog_drain(delta: float, appetite: float, running: bool) -> Vector2:
	return _drain(delta, running) * maxf(appetite, 0.0) / DOG_LASTS


static func _drain(delta: float, running: bool) -> Vector2:
	return Vector2(FULL / FOOD_LASTS, FULL / WATER_LASTS) * delta / 60.0 * (RUNNING if running else 1.0)


## Cold makes hungrier and heat thirstier, by `hunger` and `thirst`.
func tick(delta: float, running: bool, hunger := 1.0, thirst := 1.0) -> void:
	var less := _drain(delta, running) * Vector2(hunger, thirst)
	food = maxf(food - less.x, 0.0)
	water = maxf(water - less.y, 0.0)


func add(more_food: float, more_water: float) -> void:
	food = clampf(food + more_food, 0.0, FULL)
	water = clampf(water + more_water, 0.0, FULL)


func hungry() -> bool:
	return FULL - food >= SATED


func thirsty() -> bool:
	return FULL - water >= SATED


## 1 while neither is low, down to 0 when one of them is empty.
func strength() -> float:
	return clampf(minf(food, water) / LOW, 0.0, 1.0)


func pack_state() -> Dictionary:
	return {"food": snappedf(food, 0.01), "water": snappedf(water, 0.01)}


## A save from before there were needs is one of somebody who has eaten.
func load_state(data: Variant) -> void:
	food = _read(data, "food")
	water = _read(data, "water")


static func _read(data: Variant, key: String) -> float:
	var kept: Variant = data.get(key) if data is Dictionary else null
	return clampf(float(kept), 0.0, FULL) if (kept is float or kept is int) and is_finite(kept) else FULL
