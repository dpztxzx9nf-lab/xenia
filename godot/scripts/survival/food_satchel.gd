extends RefCounted
## What the player carries to eat, to drink and to wrap a wound. Cooked meat counts too, but the
## one who carries that is wildlife_manager.gd.

signal changed

const Catalog := preload("res://scripts/survival/food_catalog.gd")

var food: Dictionary[String, int] = {}
var bandages := 0
var antibiotics := 0
## The meal [F] eats next.
var chosen := ""
## Whether the player chose it. If not, [F] is for whatever is needed most.
var picked := false
var larder: Node  # Has raw_meat and cooked_meat, or null.
var creel: RefCounted  # Has the fish, or null.


func _init() -> void:
	clear()


func clear() -> void:
	for id in Catalog.IDS:
		food[id] = 0
	bandages = 0
	antibiotics = 0
	chosen = ""
	picked = false
	changed.emit()


## How many of something there are, meat included.
func count(id: String) -> int:
	if id == Catalog.ANY_MEAT:
		return count(Catalog.RAW) + count(Catalog.MEAT)
	if id == Catalog.MEAT or id == Catalog.RAW:
		return int(larder.get(id)) if is_instance_valid(larder) else 0
	if id == Catalog.FISH:
		return creel.meals() if creel else 0
	return food.get(id, 0)


## Everything there is to cook with.
func stock() -> Dictionary:
	var all: Dictionary = food.duplicate()
	all[Catalog.ANY_MEAT] = count(Catalog.ANY_MEAT)
	all[Catalog.FISH] = count(Catalog.FISH)
	return all


## What all the food weighs, in pounds. Whole fish have the creel to themselves.
func pounds() -> float:
	var all: Dictionary = food.duplicate()
	for id: String in [Catalog.RAW, Catalog.MEAT]:
		all[id] = count(id)
	all[Catalog.FISH] = creel.fillets if creel else 0
	return Catalog.pounds_of(all)


## Whether no more is taken along. What is picked up last may go a little over, so nothing has to be split.
func full() -> bool:
	return pounds() >= Catalog.CARRY - 0.001


## How many more of something are taken along.
func fits(id: String) -> int:
	return 0 if full() else ceili((Catalog.CARRY - pounds()) / maxf(Catalog.pounds(id), 0.01) - 0.001)


func add(id: String, n: int) -> void:
	if id not in Catalog.IDS or n == 0:
		return
	food[id] = clampi(food[id] + n, 0, Catalog.most(id))
	_mind_choice()
	changed.emit()


## Says how many more there are now.
func add_bandages(n: int) -> int:
	var had := bandages
	bandages = clampi(bandages + n, 0, Catalog.MOST)
	changed.emit()
	return bandages - had


func take(id: String) -> bool:
	if count(id) < 1:
		return false
	if id == Catalog.ANY_MEAT:
		id = Catalog.RAW if count(Catalog.RAW) > 0 else Catalog.MEAT
	if id == Catalog.MEAT or id == Catalog.RAW:
		larder.hand_over("cooked" if id == Catalog.MEAT else "raw", 1)
	elif id == Catalog.FISH:
		creel.take_meal()
	else:
		food[id] -= 1
	picked = picked and count(chosen) > 0
	_mind_choice()
	changed.emit()
	return true


func take_bandage() -> bool:
	if bandages < 1:
		return false
	bandages -= 1
	changed.emit()
	return true


func add_antibiotics(n: int) -> int:
	var had := antibiotics
	antibiotics = clampi(antibiotics + n, 0, Catalog.MOST)
	changed.emit()
	return antibiotics - had


func take_antibiotics() -> bool:
	if antibiotics < 1:
		return false
	antibiotics -= 1
	changed.emit()
	return true


func have() -> Array[String]:
	var held := Catalog.IDS.filter(func(id: String) -> bool: return food[id] > 0)
	if count(Catalog.MEAT) > 0:
		held.append(Catalog.MEAT)
	return held


func choose_next() -> String:
	var held := have()
	if not held.is_empty():
		chosen = held[(held.find(chosen) + 1) % held.size()]
		picked = true
		changed.emit()
	return chosen


func _mind_choice() -> void:
	if chosen == "" or count(chosen) < 1:
		var held := have()
		chosen = "" if held.is_empty() else held[0]


## What to eat or drink now: what the player picked, or else what does most about the greater need
## without wasting it. Meals with a buff are kept for when they are picked or when nothing else is left.
func suggest(hunger: float, thirst: float) -> String:
	_mind_choice()
	if picked or maxf(hunger, thirst) < 5.0:
		return chosen
	var best := ""
	var top := -INF
	for id in have():
		var fills := Catalog.fills(id)
		var helps := minf(fills.y, thirst) if thirst > hunger else minf(fills.x, hunger)
		if helps < 2.0:
			continue
		var spilt := maxf(fills.x - hunger, 0.0) + maxf(fills.y - thirst, 0.0)
		var worth := helps - spilt * 0.8 - (25.0 if Catalog.seconds(id) > 60.0 else 0.0)
		if worth > top:
			top = worth
			best = id
	return best if best != "" else chosen


func words() -> String:
	var parts := PackedStringArray()
	for id in have():
		parts.append("%s %d" % [Catalog.label(id), count(id)])
	if bandages > 0:
		parts.append("Field Bandage %d" % bandages)
	if antibiotics > 0:
		parts.append("Antibiotics %d" % antibiotics)
	return "none" if parts.is_empty() else "   ".join(parts)


func pack_state() -> Dictionary:
	return {"food": food.duplicate(), "bandages": bandages, "antibiotics": antibiotics, "chosen": chosen, "picked": picked}


func load_state(data: Variant) -> void:
	clear()
	if data is not Dictionary:
		return
	var kept: Variant = data.get("food")
	if kept is Dictionary:
		for id in Catalog.IDS:
			food[id] = clampi(int(kept.get(id, 0)), 0, Catalog.most(id))
	bandages = clampi(int(data.get("bandages", 0)), 0, Catalog.MOST)
	antibiotics = clampi(int(data.get("antibiotics", 0)), 0, Catalog.MOST)
	var pick: Variant = data.get("chosen")
	chosen = pick if pick is String and pick in Catalog.IDS else ""
	picked = data.get("picked") == true and chosen != ""
	_mind_choice()
	changed.emit()
