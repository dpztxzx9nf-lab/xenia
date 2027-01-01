extends RefCounted
class_name GunParts
## Gunsmith parts as real things out in the open world: what is bolted to each gun that is carried
## there, lies there or is put away, and the same parts loose in a pack. Which parts there are and
## what they do is in weapon_build.gd.
##
## A gun is told with a list of part ids, such as ["holo", "suppressor"]. An empty list is a bare
## gun. What a gun has by itself (its irons, its own stock and magazine) is never a thing. In a
## pack a part is an item of vehicle_trunk.gd, by its id with "part_" in front.
##
## Rows of guns that were saved before there were such lists have none. Those guns keep what the
## player had fitted to that kind in the menu's Gunsmith at the time, see `first`.

const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const PREFIX := "part_"

## The world that is being played, so that what comes off a gun has somewhere to go.
static var world: WeakRef
## Kind -> what was fitted to it when guns began to carry their own parts.
static var first: Dictionary = {}
static var _places: Dictionary[String, String] = {}


static func item_of(part: String) -> String:
	return PREFIX + part


static func is_item(item: String) -> bool:
	return item.begins_with(PREFIX) and place_of(item.trim_prefix(PREFIX)) != ""


static func part_of(item: String) -> String:
	return item.trim_prefix(PREFIX)


## The category of the Gunsmith it goes in, or "" when it is not a loose part.
static func place_of(part: String) -> String:
	if _places.is_empty():
		for category: String in WeaponBuild.PARTS:
			if category == "finish":
				continue
			for row: Dictionary in WeaponBuild.PARTS[category]:
				if String(row["id"]) not in ["factory", "iron", "flash_hider", "bare", "none", "standard"]:
					_places[row["id"]] = category
	return _places.get(part, "")


static func all() -> Array[String]:
	place_of("")
	var made: Array[String] = []
	made.assign(_places.keys())
	return made


static func row_of(part: String) -> Dictionary:
	for row: Dictionary in WeaponBuild.PARTS.get(place_of(part), []):
		if row["id"] == part:
			return row
	return {}


static func label_of(part: String) -> String:
	return String(Trunk.ITEMS.get(item_of(part), {"label": part})["label"])


## What it does, in words: "Kick -12%, sights up 6% slower".
static func effect_words(part: String) -> String:
	var said: Array[String] = []
	var does: Dictionary = WeaponBuild.EFFECTS.get(part, {})
	for row: Array in [["recoil", "kick"], ["spread", "spread"], ["aim", "raise time"], ["reload", "reload time"], ["size", "rounds"], ["noise", "noise"], ["flash", "flash"]]:
		if does.has(row[0]):
			said.append("%s %+d%%" % [row[1], roundi((float(does[row[0]]) - 1.0) * 100.0)])
	if WeaponBuild.OPTICS.has(part):
		said.push_front("%sx zoom" % String.num(WeaponBuild.OPTICS[part]["zoom"], 2).trim_suffix(".0"))
	var line := ", ".join(said)
	return line.left(1).to_upper() + line.substr(1)


## Whether it goes on this weapon, and is not what the weapon has anyway.
static func fits(kind: String, part: String) -> bool:
	var category := place_of(part)
	return category != "" and WeaponBuild.supports(kind) and category in WeaponBuild.slots(kind) \
			and WeaponBuild._takes(kind, category, part) and WeaponBuild.bare(kind)[category] != part


## Only what fits this weapon, and one for each place.
static func clean(kind: String, raw: Variant) -> Array:
	var made := []
	var taken := {}
	if raw is Array and WeaponBuild.supports(kind):
		for part: Variant in raw:
			if part is String and fits(kind, part) and not taken.has(place_of(part)):
				taken[place_of(part)] = true
				made.append(part)
	return made


## The real parts of a whole Gunsmith build.
static func of_build(kind: String, build: Dictionary) -> Array:
	return clean(kind, WeaponBuild.slots(kind).map(func(category: String) -> String: return String(build.get(category, ""))))


## What is on the gun of this kind that the player carries.
static func on(kind: String) -> Array:
	return WeaponBuild.field.get(kind, [])


## What was on a gun that has been put away, out of its saved row.
static func in_row(kind: String, row: Dictionary) -> Array:
	if row.has("parts"):
		return clean(kind, row["parts"])
	# Lockers and trunks are read before anything has asked for the guns that are carried.
	DevMode.load_saved()
	return clean(kind, first.get(kind, []))


## The first time: every gun takes along what it had in the menu's Gunsmith.
static func begin() -> void:
	first.clear()
	for kind in WeaponBuild.weapons():
		var had := of_build(kind, WeaponBuild.saved(kind))
		if not had.is_empty():
			first[kind] = had


# On and off

static func at(kind: String, category: String) -> String:
	for part: String in on(kind):
		if place_of(part) == category:
			return part
	return ""


## Bolt one on that is in the pack. What was in its place goes back in there.
static func fit(kind: String, part: String, pack: RefCounted) -> bool:
	if not fits(kind, part) or at(kind, place_of(part)) == part or not pack.spend(item_of(part)):
		return false
	var left := on(kind).filter(func(other: String) -> bool: return place_of(other) != place_of(part))
	var old := at(kind, place_of(part))
	if part == Homemade.BOTTLE:
		Homemade.fresh(kind)  # Before the save, or the old one's wear comes back with the next start.
	_settle(kind, left + [part])
	if old != "":
		pocket([old])
	return true


static func take_off(kind: String, category: String) -> bool:
	var old := at(kind, category)
	if old == "":
		return false
	_settle(kind, on(kind).filter(func(other: String) -> bool: return other != old))
	pocket([old])
	return true


## It is gone for good, as a soda bottle that has burst.
static func lose(kind: String, part: String) -> void:
	_settle(kind, on(kind).filter(func(other: String) -> bool: return other != part))


## Rounds that a smaller magazine has no room for go back into the pocket.
static func _settle(kind: String, parts: Array) -> void:
	var here: Node = world.get_ref() if world else null
	var player: Variant = here.get("player") if here else null
	var bag: Dictionary = player._ammo.get(kind, {}) if is_instance_valid(player) else {}
	var had := int(bag.get("mag", 0))
	WeaponBuild.set_field(kind, parts)
	if not bag.is_empty():
		var room: int = player.mag_capacity(kind)
		if had > room:
			player._ammo[kind]["mag"] = room
			if player.loaded_round(kind) == "":
				player._ammo[kind]["reserve"] += had - room
			else:
				DevMode.note_special(kind, player.loaded_round(kind), room)
				DevMode.save_special()
				AmmoTypes.pocket(AmmoTypes.item_of(kind, player.loaded_round(kind)), had - room)
	DevMode.save()


## Into the pack, or at the player's feet when that is full.
static func pocket(parts: Array) -> void:
	parts = parts.filter(func(part: String) -> bool: return part != Homemade.BOTTLE)  # It is torn getting the tape off.
	if parts.is_empty():
		return
	var here: Node = world.get_ref() if world else null
	var logistics: Variant = here.get("logistics") if here else null
	if not is_instance_valid(logistics):
		return
	for part: String in parts:
		if logistics.pack.add(item_of(part)) < 1:
			logistics.supplies.leave(item_of(part), 1, here.player.global_position + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5)))
	logistics.save()
	var hud: Variant = here.get("hud")
	var kit: Variant = hud.get("kit") if is_instance_valid(hud) else null
	if is_instance_valid(kit) and kit.get("bag"):
		kit.bag.sync()


## The gun they came on was one that is carried already.
static func stripped(kind: String, parts: Array) -> void:
	var real := clean(kind, parts).filter(func(part: String) -> bool: return part != Homemade.BOTTLE)
	if real.is_empty():
		return
	pocket(real)
	var here: Node = world.get_ref() if world else null
	if here and is_instance_valid(here.get("loot")):
		here.loot.hud.toast("Took off: %s" % ", ".join(real.map(label_of)), Color("9AA7B8"))
