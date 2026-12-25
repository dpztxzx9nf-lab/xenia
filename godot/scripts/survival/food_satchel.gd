extends RefCounted
## What the player carries to eat and to wrap a wound: cooked meals, foraged berries,
## greenhouse greens and field bandages.

signal changed

const Catalog := preload("res://scripts/survival/food_catalog.gd")

var food: Dictionary[String, int] = {}
var bandages := 0
## The meal [F] eats next.
var chosen := ""


func _init() -> void:
	clear()


func clear() -> void:
	for id in Catalog.IDS:
		food[id] = 0
	bandages = 0
	chosen = ""
	changed.emit()


func add(id: String, n: int) -> void:
	if not Catalog.is_food(id) or n == 0:
		return
	food[id] = clampi(food[id] + n, 0, Catalog.MOST)
	_mind_choice()
	changed.emit()


func add_bandages(n: int) -> void:
	bandages = clampi(bandages + n, 0, Catalog.MOST)
	changed.emit()


func take(id: String) -> bool:
	if food.get(id, 0) < 1:
		return false
	food[id] -= 1
	_mind_choice()
	changed.emit()
	return true


func take_bandage() -> bool:
	if bandages < 1:
		return false
	bandages -= 1
	changed.emit()
	return true


func have() -> Array[String]:
	return Catalog.IDS.filter(func(id: String) -> bool: return food[id] > 0)


func choose_next() -> String:
	var held := have()
	if not held.is_empty():
		chosen = held[(held.find(chosen) + 1) % held.size()]
		changed.emit()
	return chosen


func _mind_choice() -> void:
	if chosen == "" or food.get(chosen, 0) < 1:
		var held := have()
		chosen = "" if held.is_empty() else held[0]


func words() -> String:
	var parts := PackedStringArray()
	for id in Catalog.IDS:
		if food[id] > 0:
			parts.append("%s %d" % [Catalog.label(id), food[id]])
	if bandages > 0:
		parts.append("Field Bandage %d" % bandages)
	return "none" if parts.is_empty() else "   ".join(parts)


func pack_state() -> Dictionary:
	return {"food": food.duplicate(), "bandages": bandages, "chosen": chosen}


func load_state(data: Variant) -> void:
	clear()
	if data is not Dictionary:
		return
	var kept: Variant = data.get("food")
	if kept is Dictionary:
		for id in Catalog.IDS:
			food[id] = clampi(int(kept.get(id, 0)), 0, Catalog.MOST)
	bandages = clampi(int(data.get("bandages", 0)), 0, Catalog.MOST)
	var pick: Variant = data.get("chosen")
	chosen = pick if pick is String and pick in Catalog.IDS else ""
	_mind_choice()
	changed.emit()
