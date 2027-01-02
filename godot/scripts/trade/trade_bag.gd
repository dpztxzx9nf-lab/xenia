extends RefCounted
## Everything that the player can put on a table, wherever it is carried: what each of it is called
## and worth, how much there is, how much more would fit, and how it is taken and given.
##
## Ids: hardware, scrap, good:coffee, med:bandage, med:antibiotics, food:<food_catalog>, meat:raw,
## meat:cooked, hide:<hunt_goods>, fish:<place in the creel>, ammo:<gun>, gun:<gun>,
## gadget:<gadgets> and pack:<vehicle_trunk>.

const Goods := preload("res://scripts/trade/goods.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Hunt := preload("res://scripts/wildlife/hunt_goods.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Parts := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Prices := preload("res://scripts/black_market/market_catalog.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const PACK := {"fuel_can": 34, "repair_kit": 44, "medkit": 36, "armor": 40, "barricade": 34, "roadblock": 76, "road_flare": 15,
	"fishing_rod": 66, "handset": 88, "siege_kit": 190, "parachute": 220, "grapple": 480, "drone": 660, "drone_wreck": 60, "noisemaker": 12, "lockpick": 8,
	"painkillers": 18, "adrenaline": 32, "duct_tape": 12, "poncho": 16, "banknotes": 0, "nails": 6, "pipe": 8, "soda_bottle": 2,
	"salvage": 8, "steel": 14, "ingot": 40, "bundle": 24, "marine_part": 20}
const WHAT_FOR := {"fuel_can": "Fills the tank of any vehicle", "repair_kit": "Mends a damaged engine", "barricade": "Blocks a door or a path",
	"roadblock": "A steel barrier for a gate", "medkit": "Gives back health", "armor": "Adds armor", "road_flare": "Light to see by, and the infected go to it",
	"fishing_rod": "For anywhere there is water", "handset": "Music, weather, distress calls and your squad", "siege_kit": "For planks, steel, charges and cameras",
	"parachute": "Opens when you fall a long way", "grapple": "A hook on a cable that pulls you up", "drone": "Flies ahead and marks what it sees",
	"drone_wreck": "It could be mended", "noisemaker": "Draws the infected to where it lies", "lockpick": "Opens padlocks and safes without a sound",
	"painkillers": "No limp and a steady hand for three minutes", "adrenaline": "Runs you hard, and then you are worn out",
	"duct_tape": "Holds a tire, a tank or a cracked plate", "poncho": "Bloody enough, the infected walk past", "banknotes": "Nobody takes them any more. They still burn",
	"nails": "Through a bat, or for a shotgun made of pipe", "pipe": "Two of them are half a shotgun", "soda_bottle": "With tape, a silencer for a few shots",
	"bundle": "A magazine and a bandage"}
const GADGETS := {"molotov": 22, "frag": 34, "c4": 48, "tripwire": 14, "smoke": 26}
## What food fills is worth so much of it. Fresh from a kitchen it is worth more than raw.
const FOOD_RATE := 0.22
const HIDE := Color("E2B36F")
## The spare rounds that come with a gun are worth so much together.
const ROUNDS := 30.0
const ROCKETS := 5.0  # Times as much.
const GUN := 1900.0  # What one asks for a gun that no stall has a price for.
const SECOND_HAND := 0.06  # Of what a stall wants for a perfect one. The rest is the smuggler's.
const BLADE := 24.0
const WORN := 0.6
const PERFECT := 1.5
const DIRT := 0.1  # What the most dirt there is takes off how good it is.
const PART := 40.0  # Each part on it.
const LOOSE := 30.0  # A Gunsmith part, loose or bolted on.

const CATEGORIES := {"goods": "comforts", "metal": "hardware", "meds": "medicine", "food": "food", "hides": "hides",
	"fish": "fish", "ammo": "ammo", "guns": "guns", "pack": "supplies"}
const ORDER: Array[String] = ["goods", "metal", "ammo", "meds", "food", "fish", "hides", "pack", "guns"]
const ALWAYS := 1 << 20

var world: Node
var player: Node


func _init(host: Node, who: Node) -> void:
	world = host
	player = who


static func kind_of(id: String) -> String:
	return id.get_slice(":", 0)


static func what_of(id: String) -> String:
	return id.get_slice(":", 1)


static func category(id: String) -> String:
	if id.begins_with("pack:" + AmmoTypes.PREFIX):
		return "ammo"
	return {"hardware": "metal", "scrap": "metal", "mat": "metal", "good": "goods", "med": "meds", "food": "food", "meat": "food", "hide": "hides",
		"fish": "fish", "ammo": "ammo", "gun": "guns", "gadget": "pack", "pack": "pack"}.get(kind_of(id), "")


## For the words about what somebody wants: "medicine", or "fuel cans".
static func name_of(id: String) -> String:
	if CATEGORIES.has(id):
		return CATEGORIES[id]
	return {"pack:fuel_can": "fuel", "good:batteries": "batteries", "med:antibiotics": "antibiotics"}.get(id, String(describe(id).get("label", id)).to_lower())


## Winter makes hunger, cold and dry tanks dearer, for whoever buys and whoever sells.
static func season(id: String) -> float:
	if Climate.season() != Climate.Season.WINTER:
		return 1.0
	return 1.5 if id == "pack:fuel_can" else {"food": 1.4, "hides": 1.3}.get(category(id), 1.0)


## {label, worth, tint, picture, step} of one of these, before anybody likes or dislikes it. Nothing
## for what is not traded. `step` is how many people hand over at a time.
static func describe(id: String) -> Dictionary:
	var what := what_of(id)
	match kind_of(id):
		"hardware":
			return _row("Hardware", Goods.HARDWARE, Color("9DB7C9"), "hardware", 5)
		"scrap":
			return _row("Scrap", Goods.SCRAP, Color("D4A054"), "scrap", 10)
		"mat":
			return _row(Materials.label(what), Materials.WORTH, Materials.TINT[what], Materials.picture(what), 5) if Materials.is_one(what) else {}
		"good":
			return _row(Goods.SWAP[what]["label"], Goods.SWAP[what]["worth"], Goods.SWAP[what]["tint"], what) if Goods.is_swap(what) else {}
		"med":
			return _row(Goods.label(what), Goods.worth(what), Color("F2EFE6"), what) if what in ["bandage", "antibiotics"] else {}
		"food":
			if what not in Food.IDS or what == "canteen":
				return {}  # The water in it is free.
			var fills: Dictionary = Food.FOOD[what]
			return _row(fills["label"], maxf(2.0, roundf((float(fills["food"]) + float(fills["water"])) * FOOD_RATE)), fills["tint"], what)
		"meat":
			return _row("Raw Meat" if what == "raw" else "Cooked Meat", Hunt.RAW_MEAT_WORTH if what == "raw" else Hunt.COOKED_MEAT_WORTH, Food.FOOD["raw_meat" if what == "raw" else "cooked_meat"]["tint"], what + "_meat") if what in ["raw", "cooked"] else {}
		"hide":
			return _row(Hunt.PELTS[what]["label"], Hunt.PELTS[what]["worth"], HIDE, "hide") if Hunt.PELTS.has(what) else {}
		"ammo":
			var gun := Weapons.spec(what)
			if gun.is_empty() or int(gun["reserve"]) <= 0:
				return {}
			return _row("%s Ammo" % Glass.title(what), ROUNDS / float(gun["reserve"]) * (ROCKETS if gun["mode"] == "rocket" else 1.0), Color("E6C36A"), "ammo", maxi(1, int(gun.get("pack", mini(int(gun["mag"]), int(gun["reserve"]) / 2)))))
		"gun":
			# One off a rack, used, and with the rounds that come with it.
			return _row(Glass.title(what), gun_worth(what, 0.0) + (0.0 if Weapons.is_melee(what) else ROUNDS), Glass.INK, what) if what in Weapons.ORDER and what != "" else {}
		"gadget":
			return _row(Gadgets.label_of(what), GADGETS[what], Gadgets.tint_of(what), what) if GADGETS.has(what) and Gadgets.is_one(what) else {}
		"pack":
			if GunParts.is_item(what) and Trunk.ITEMS.has(what):
				var loose := _row(Trunk.ITEMS[what]["label"], Homemade.WORTH.get(what, LOOSE), Glass.INK, what)
				loose["detail"] = GunParts.effect_words(GunParts.part_of(what))
				return loose
			if AmmoTypes.is_item(what):
				var loose := _row(AmmoTypes.label_of(what), AmmoTypes.worth(what), Color("E6C36A"), what, mini(10, AmmoTypes.box_of(what)))
				loose["detail"] = AmmoTypes.about(what)
				return loose
			if PACK.has(what) and Trunk.ITEMS.has(what):
				var row := _row(Trunk.ITEMS[what]["label"], PACK[what], Glass.INK, what)
				row["detail"] = WHAT_FOR.get(what, "")
				return row
	return {}


static func _row(label: String, each: float, tint: Color, picture: String, step := 1) -> Dictionary:
	return {"label": label, "worth": each, "tint": tint, "picture": picture, "step": step}


## What a gun fetches, by what it is, how good it still is from 0 to 1, and how many parts are on it.
static func gun_worth(kind: String, quality: float, parts := 0) -> float:
	if Homemade.WORTH.has(kind):
		return Homemade.WORTH[kind]
	if Weapons.is_melee(kind):
		return BLADE * lerpf(WORN, PERFECT, quality)
	var new_one := float(Prices.CONTRABAND[kind]["price"]) if Prices.CONTRABAND.has(kind) else GUN
	return roundf(new_one * SECOND_HAND * lerpf(WORN, PERFECT, quality) + PART * parts)


## How good the one that is carried still is, from beat up to match grade. Dirt takes a little off.
func quality(kind: String) -> float:
	var state := float(player.loot_rarity_of(kind)) / float(Rarity.Tier.CONTRABAND)
	return maxf(0.0, state - DIRT * player.wear.of(kind)) if player.get("wear") else state


## The same of what is really carried: a fish by its weight, a gun by its state.
func about(id: String) -> Dictionary:
	var what := what_of(id)
	match kind_of(id):
		"fish":
			var creel := _creel()
			var i := int(what)
			return _row(creel.label(i), creel.worth(i), Color("9FB8C4"), "fish") if creel and i < creel.fish.size() else {}
		"gun":
			var bolted := GunParts.on(what).filter(func(part: String) -> bool: return part != Homemade.BOTTLE).size()  # They go along with it.
			var on := Parts.on(what).size() + bolted
			var row := _row(Glass.title(what), gun_worth(what, quality(what), on - bolted) + LOOSE * bolted, Rarity.color_of(player.loot_rarity_of(what)), what)
			var state := Rarity.tier_name(player.loot_rarity_of(what)).capitalize()
			if Weapons.is_melee(what):
				state = ""
			elif player.get("wear") and player.wear.is_dirty(what):
				state += ", dirty"
			row["detail"] = state + (", %d %s on it" % [on, "part" if on == 1 else "parts"] if on > 0 else "")
			return row
	return describe(id)


## All of it, in the order of ORDER: {id, n, label, worth, tint, picture, step}.
func rows() -> Array[Dictionary]:
	var ids: Array[String] = ["hardware", "med:bandage", "med:antibiotics", "meat:raw", "meat:cooked"]
	ids.append_array(Materials.IDS.map(func(id: String) -> String: return "mat:" + id))
	ids.append_array(Goods.SWAP.keys().map(func(id: String) -> String: return "good:" + id))
	ids.append_array(Food.IDS.map(func(id: String) -> String: return "food:" + id))
	ids.append_array(Hunt.PELTS.keys().map(func(id: String) -> String: return "hide:" + id))
	ids.append_array(GADGETS.keys().map(func(id: String) -> String: return "gadget:" + id))
	ids.append_array(PACK.keys().map(func(id: String) -> String: return "pack:" + id))
	ids.append_array(GunParts.all().map(func(part: String) -> String: return "pack:" + GunParts.item_of(part)))
	ids.append_array(AmmoTypes.all().keys().map(func(item: String) -> String: return "pack:" + item))
	for i in _creel().fish.size() if _creel() else 0:
		ids.append("fish:%d" % i)
	var calibers: Array[String] = []
	for kind: String in player.owned_weapons:
		if kind == "":
			continue
		ids.append("gun:" + kind)
		# Guns that fire the same round share the spare ones, so those are offered once.
		var caliber := String(Weapons.spec(kind).get("caliber", ""))
		if caliber == "" or caliber not in calibers:
			ids.append("ammo:" + kind)
			calibers.append(caliber)
	var made: Array[Dictionary] = []
	for id in ids:
		var n := have(id)
		var row := about(id) if n > 0 else {}
		if not row.is_empty():
			row["id"] = id
			row["n"] = n
			made.append(row)
	made.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ids.find(a["id"]) + ORDER.find(category(a["id"])) * 1000 < ids.find(b["id"]) + ORDER.find(category(b["id"])) * 1000)
	return made


func have(id: String) -> int:
	var what := what_of(id)
	match kind_of(id):
		"hardware":
			return _purse().within_reach().x
		"scrap":
			return _purse().within_reach().y
		"mat":
			return _purse().material_in_reach(what) if Materials.is_one(what) else 0
		"good":
			return _purse().goods_in_reach(what)
		"med":
			return _satchel().bandages if what == "bandage" else _satchel().antibiotics if what == "antibiotics" else 0
		"food":
			return _satchel().food.get(what, 0)
		"meat":
			return (_life().raw_meat if what == "raw" else _life().cooked_meat) if _life() else 0
		"hide":
			return int(_life().pelts.get(what, 0)) if _life() else 0
		"fish":
			return 1 if _creel() and int(what) < _creel().fish.size() else 0
		"ammo":
			if Weapons.is_melee(what):
				return 0
			if what in player.owned_weapons:
				player._ensure_ammo(what)  # One that was not drawn since the game started has not been counted yet.
			return int(player._ammo.get(what, {}).get("reserve", 0))
		"gun":
			return 1 if what in player.owned_weapons and what != DevMode.STARTER else 0  # Nobody takes the last thing you defend yourself with.
		"gadget":
			return world.throwables.counts.get(what, 0) if world.get("throwables") else 0
		"pack":
			return world.logistics.pack.count(what)
	return 0


## How many more of it the player can take along.
func room(id: String) -> int:
	var what := what_of(id)
	match kind_of(id):
		"scrap", "mat":
			return _purse().scrap_fits()
		"med":
			return Food.MOST - have(id)
		"food":
			return _satchel().fits(what)
		"meat":
			return _satchel().fits("raw_meat" if what == "raw" else "cooked_meat")
		"hide":
			return Hunt.MOST_PELTS - have(id)
		"ammo":
			return maxi(0, SkillTrees.most_reserve(what) - have(id))
		"gun":
			return 0 if what in player.owned_weapons else 1
		"gadget":
			return Gadgets.most_of(what) - have(id)
		"pack":
			return world.logistics.pack.room_for({"id": what, "n": 1})
		"fish":
			return 0
	return ALWAYS


func take(id: String, n: int) -> bool:
	if n <= 0 or have(id) < n:
		return false
	var what := what_of(id)
	match kind_of(id):
		"hardware":
			return _purse().spend_hardware(n)
		"scrap":
			return _purse().spend_scrap(n)
		"mat":
			return _purse().spend_material(what, n)
		"good":
			return _purse().spend_goods(what, n)
		"med":
			if what == "bandage":
				_satchel().add_bandages(-n)
			else:
				_satchel().add_antibiotics(-n)
			world.survival.save()
		"food":
			for i in n:
				_satchel().take(what)
			world.survival.save()
		"meat", "hide":
			return _life().hand_over(what, n) == n
		"fish":
			return not _creel().give(int(what)).is_empty()
		"ammo":
			player._ammo[what]["reserve"] = int(player._ammo[what]["reserve"]) - n
			player._share_rounds()
		"gun":
			player.drop_weapon(what)
			DevMode.forget(what)
		"gadget":
			world.throwables.counts[what] -= n
			world.throwables.save()
		"pack":
			for i in n:
				world.logistics.pack.spend(what)
			world.logistics._changed()
	return true


## Whoever trades has asked what fits.
func give(id: String, n: int) -> void:
	if n <= 0:
		return
	var what := what_of(id)
	match kind_of(id):
		"hardware":
			_purse().add_hardware(n, "Trade", true)
		"scrap":
			_purse().add_scrap(n, "Trade", true)
		"mat":
			_purse().add_material(what, n, "Trade", true)
		"good":
			_purse().add_goods(what, n, "Trade", true)
		"med":
			if what == "bandage":
				_satchel().add_bandages(n)
			else:
				_satchel().add_antibiotics(n)
			world.survival.save()
		"food":
			_satchel().add(what, n)
			world.survival.save()
		"meat":
			_life().set(what + "_meat", int(_life().get(what + "_meat")) + n)
			_life()._mind_label()
			_life().save()
		"hide":
			_life().pelts[what] = int(_life().pelts.get(what, 0)) + n
			_life()._mind_label()
			_life().save()
		"ammo":
			player.add_rounds(what, n)
			player._share_rounds()
		"gun":
			player.take_weapon(what, Rarity.Tier.COMMON)
		"gadget":
			world.throwables.add(what, n)
		"pack":
			world.logistics.pack.add(what, n)
			world.logistics._changed()


## The weapons and plates among these, in pounds. A better one of what is carried only replaces it,
## unless the one that is carried goes the other way.
func _lift(of: Dictionary, leaving := {}) -> float:
	var sum := 0.0
	for id: String in of:
		var what := what_of(id)
		if kind_of(id) == "gun" or (kind_of(id) == "rare" and (what not in player.owned_weapons or leaving.has("gun:" + what))):
			sum += Carry.weight_of(what)
		elif id == "pack:armor":
			sum += Carry.PLATE * of[id]
	return sum


## Whether all of it finds a place once the other side has what it gets, or what does not fit.
func lacks_room(given: Dictionary, got: Dictionary) -> String:
	var box := Trunk.new(world.logistics.pack.capacity)
	box.slots.assign(world.logistics.pack.pack_rows())
	for id: String in given:
		if kind_of(id) == "pack":
			for i in given[id]:
				box.spend(what_of(id))
	# Special rounds come out of a gun that goes, or is replaced, and into the pack before the rest.
	var guns := (given.keys() + got.keys()).filter(func(id: String) -> bool: return kind_of(id) in ["gun", "rare"]).map(what_of)
	for row: Dictionary in player.special_rows(guns) if player.has_method("special_rows") else []:
		box.put(row)
	var heavy := 0.0
	var light := 0.0
	var lift := _lift(got, given) - _lift(given)
	if lift > 0.0 and player.get("carry") and lift > player.carry.left() + 0.001:
		return "Too heavy. That is %s lb more, and you can lift %s" % [Carry.said(lift), Carry.said(maxf(0.0, player.carry.left()))]
	for id: String in given:
		if category(id) == "food":
			light += Food.pounds(_food_of(id)) * given[id]
	for id: String in got:
		var n: int = got[id]
		match category(id):
			"food":
				# What is taken last may go a little over, as everywhere.
				if Food.pounds(_food_of(id)) > 0.0:
					heavy += Food.pounds(_food_of(id)) * n
			"pack", "ammo" when category(id) == "pack" or kind_of(id) == "pack":
				if kind_of(id) == "pack":
					if box.add(what_of(id), n) < n:
						return "Your backpack is full"
				elif room(id) + int(given.get(id, 0)) < n:
					return "You can't carry more of those"
			"metal":
				if (id == "scrap" or kind_of(id) == "mat") and _purse().scrap - _given_metal(given) + _got_metal(got) > _purse().CARRY + 20:
					return _purse().FULL_WORDS
			"":
				pass
			_:
				var space := room(id) + int(given.get(id, 0))
				if kind_of(id) == "ammo" and given.has("gun:" + what_of(id)):
					# The spare ones go with the gun, and its next owner starts with the usual lot.
					space = SkillTrees.most_reserve(what_of(id)) - int(Weapons.spec(what_of(id))["reserve"])
				if space < n:
					return "You can't carry more %s" % name_of(id)
	if heavy > 0.0 and _satchel().pounds() - light + heavy > Food.CARRY + Food.A_MEAL:
		return "That is more food than you can carry"
	return ""


static func _given_metal(given: Dictionary) -> int:
	var n := 0
	for id: String in given:
		if id == "scrap" or kind_of(id) == "mat":
			n += int(given[id])
	return n


static func _got_metal(got: Dictionary) -> int:
	return _given_metal(got)


static func _food_of(id: String) -> String:
	return what_of(id) + "_meat" if kind_of(id) == "meat" else what_of(id)


func _purse() -> Node:
	return world.trading


func _satchel() -> RefCounted:
	return world.survival.satchel


func _life() -> Node:
	return world.get_node_or_null(^"Wildlife")


func _creel() -> RefCounted:
	return world.fishing.creel if world.get("fishing") else null
