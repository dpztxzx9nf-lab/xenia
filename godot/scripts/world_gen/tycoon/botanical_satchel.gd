extends RefCounted
## What the player has gathered: seeds, crops and brewed tonics. Medkits are not in here. They go
## into the field pack like any other.

signal changed

const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")

const MOST := 999

var seeds: Dictionary[String, int] = {}
var crops: Dictionary[String, int] = {}
var tonics := 0
## The seed that goes into the next empty bed.
var chosen := ""


func _init() -> void:
	clear()


func clear() -> void:
	for id in Crops.IDS:
		seeds[id] = 0
		crops[id] = 0
	tonics = 0
	chosen = ""
	changed.emit()


func add_seeds(id: String, n: int) -> void:
	seeds[id] = mini(seeds[id] + n, MOST)
	_mind_choice()
	changed.emit()


func add_crops(id: String, n: int) -> void:
	crops[id] = mini(crops[id] + n, MOST)
	changed.emit()


func add_tonics(n: int) -> void:
	tonics = clampi(tonics + n, 0, MOST)
	changed.emit()


func take_seed(id: String) -> bool:
	if seeds.get(id, 0) < 1:
		return false
	seeds[id] -= 1
	_mind_choice()
	changed.emit()
	return true


func take_crops(id: String, n: int) -> bool:
	if n < 1 or crops.get(id, 0) < n:
		return false
	crops[id] -= n
	changed.emit()
	return true


## The kinds of seed there are any of.
func varieties() -> Array[String]:
	return Crops.IDS.filter(func(id: String) -> bool: return seeds[id] > 0)


## On to the next kind of seed in the satchel.
func choose_next() -> String:
	var have := varieties()
	if not have.is_empty():
		chosen = have[(have.find(chosen) + 1) % have.size()]
		changed.emit()
	return chosen


# Never a kind that has run out.
func _mind_choice() -> void:
	if chosen == "" or seeds[chosen] < 1:
		var have := varieties()
		chosen = "" if have.is_empty() else have[0]


func words(of: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in Crops.IDS:
		if of[id] > 0:
			parts.append("%s %d" % [Crops.label(id), of[id]])
	return "none" if parts.is_empty() else "   ".join(parts)


func pack_state() -> Dictionary:
	return {"seeds": seeds.duplicate(), "crops": crops.duplicate(), "tonics": tonics, "chosen": chosen}


func load_state(data: Variant) -> void:
	clear()
	if data is not Dictionary:
		return
	for part: Array in [[seeds, data.get("seeds")], [crops, data.get("crops")]]:
		if part[1] is Dictionary:
			for id in Crops.IDS:
				part[0][id] = int(Crops.number(part[1].get(id), 0, 0, MOST))
	tonics = int(Crops.number(data.get("tonics"), 0, 0, MOST))
	var kept: Variant = data.get("chosen")
	chosen = kept if kept is String and kept in Crops.IDS else ""
	_mind_choice()
	changed.emit()
