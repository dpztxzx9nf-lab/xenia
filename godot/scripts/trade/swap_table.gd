extends "res://scripts/trade/trade_table.gd"
## The table between two players. `mine` is what this one has laid down and `theirs` what the other
## one has, which only they change. What a thing is worth is counted the same way for both, so both
## see the same bar. See swaps.gd for who says yes to what.

const Carry := preload("res://scripts/survival/carry.gd")
const Creel := preload("res://scripts/fishing/fish_creel.gd")
const Fish := preload("res://scripts/fishing/fish_catalog.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Rules := preload("res://scripts/trade/swap_rules.gd")
const Wear := preload("res://scripts/gun_wear.gd")
const Glass := preload("res://scripts/hud/glass.gd")

const CLOSE := 1.25  # As many times as much is still fair,
const LOOK := 1.2  # Seconds to see what has changed.
const SMALL := 12.0  # and so is a difference of a magazine.

var more: Dictionary[String, Dictionary] = {}  # What they say of theirs: how worn a gun is, how heavy a fish.
var yes := false
var they_yes := false
var name_of_them := ""
var strange := false  # Something lies there that this game does not know.
var unheard := false  # The last pile of mine has not been heard of yet by the one between us.
var wait := 0.0  # Nobody says yes to a pile in the moment it changes.


func _init(title: String, pockets: Bag) -> void:
	name_of_them = title
	var them := Trader.new()
	them.title = "Trade with %s" % title
	them.shelf = func() -> Array: return []
	them.about = func(id: String) -> Dictionary: return told(id, more.get(id, {}))
	them.standing = func() -> String: return "%s sees what you lay down. Nothing changes hands until you both agree." % title
	super(them, pockets)


func pays(id: String) -> float:
	return float(told(id, more_of(id)).get("worth", 0.0)) * Bag.season(id)


func asks(id: String) -> float:
	return float(told(id, more.get(id, {})).get("worth", 0.0)) * Bag.season(id)


## One of these as its owner tells of it. Nothing for what this game does not know.
static func told(id: String, of: Dictionary) -> Dictionary:
	var what := Bag.what_of(id)
	match Bag.kind_of(id):
		"gun":
			var row := Bag.describe(id)
			if row.is_empty():
				return {}
			var tier := Rarity.clamp_tier(int(of.get("tier", 0)))
			var dirt := clampf(float(of.get("dirt", 0.0)), 0.0, 1.0)
			var bolted := GunParts.clean(what, of.get("parts"))
			row["worth"] = Bag.gun_worth(what, maxf(0.0, float(tier) / float(Rarity.Tier.CONTRABAND) - Bag.DIRT * dirt)) + Bag.LOOSE * bolted.size()
			if not Weapons.is_melee(what):
				row["tint"] = Rarity.color_of(tier)
				var said := PackedStringArray([Rarity.tier_name(tier).capitalize()])
				if dirt >= Wear.DIRTY:
					said.append("dirty")
				for part: String in bolted:
					said.append(GunParts.label_of(part).to_lower())
				row["detail"] = ", ".join(said)
			return row
		"fish":
			var one := fish_of(of)
			if one.is_empty():
				return {}
			return {"label": "%s, %s" % [Fish.name_of(one["id"], one["sick"], one["legend"]), Fish.weight_words(one["kg"])],
				"worth": float(Fish.worth(one["id"], one["kg"], one["sick"], one["legend"])), "tint": Color("9FB8C4"), "picture": "fish", "step": 1}
	return Bag.describe(id)


static func fish_of(of: Dictionary) -> Dictionary:
	var id := String(of.get("fish", ""))
	if not Fish.known(id):
		return {}
	var legend := String(of.get("legend", ""))
	return {"id": id, "kg": Creel._weight(id, of.get("kg")), "sick": of.get("sick") == true,
		"legend": legend if Fish.LEGENDS.has(legend) and Fish.LEGENDS[legend]["fish"] == id else ""}


## What the other one has to know of one of mine.
func more_of(id: String) -> Dictionary:
	var what := Bag.what_of(id)
	var who := bag.player
	match Bag.kind_of(id):
		"gun":
			var made := {"tier": who.loot_rarity_of(what), "dirt": snappedf(Carry.dirt_on(who, what), 0.01), "parts": GunParts.on(what).duplicate()}
			if not Weapons.is_melee(what):
				who._ensure_ammo(what)
				made["mag"] = int(who._ammo[what]["mag"]) if who.loaded_round(what) == "" else 0  # They are taken out first.
				made["spare"] = _spare(what)
			return made
		"fish":
			var creel := bag._creel()
			if creel and int(what) < creel.fish.size():
				var one: Dictionary = creel.fish[int(what)]
				return {"fish": one["id"], "kg": one["kg"], "sick": one["sick"], "legend": one["legend"]}
	return {}


static func _caliber(kind: String) -> String:
	var made := String(Weapons.spec(kind).get("caliber", ""))
	return made if made != "" else kind


## The loose rounds that go along with a gun: all of them, unless another gun that stays fires the
## same, or goes before it, or they lie on the table by themselves.
func _spare(kind: String) -> int:
	for other: String in bag.player.owned_weapons:
		if other != kind and _caliber(other) == _caliber(kind) and not mine.has("gun:" + other):
			return 0
	var left := bag.have("ammo:" + kind)
	for id in mine:
		if Bag.kind_of(id) == "gun" and Bag.what_of(id) != kind and _caliber(Bag.what_of(id)) == _caliber(kind) and Bag.what_of(id) < kind:
			return 0
		if Bag.kind_of(id) == "ammo" and _caliber(Bag.what_of(id)) == _caliber(kind):
			left -= mine[id]
	return maxi(0, left)


## My pile, as it is sent.
func rows() -> Array:
	return mine.keys().map(func(id: String) -> Array: return [id, mine[id], more_of(id)])


## Theirs, as it came. What this game has never heard of can't be traded for.
func lie(told_rows: Array) -> void:
	var was := [theirs.duplicate(), more.duplicate()]
	theirs.clear()
	more.clear()
	strange = false
	for row: Array in told_rows:
		if told(row[0], row[2]).is_empty():
			strange = true
			continue
		theirs[row[0]] = row[1]
		more[row[0]] = row[2]
	if was != [theirs, more]:
		wait = LOOK
	changed.emit()


## Whether this is a moment in which to say yes.
func settled() -> bool:
	return wait <= 0.0 and not unheard


func cool(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		if wait <= 0.0:
			changed.emit()


func want(_id: String, _n: int) -> void:
	pass


func clear() -> void:
	mine.clear()
	changed.emit()


func hitch() -> String:
	if strange:
		return "Update Xenia to trade for what %s laid down" % name_of_them
	if mine.is_empty() and theirs.is_empty():
		return "Lay down what you would give"
	# What the one between us would not pass on must not leave my pack either.
	if mine.size() > Rules.MOST_ROWS or mine.values().any(func(n: int) -> bool: return n > Rules.MOST_OF_ONE):
		return "That is too much for one trade. Take some of it back"
	for id in mine:
		if bag.have(id) < mine[id]:
			return "You don't have that any more"
	var got := theirs.duplicate()
	for id: String in theirs:
		if Bag.kind_of(id) in ["fish", "ammo"]:
			got.erase(id)
	var creel := bag._creel()
	var fish := theirs.keys().filter(func(id: String) -> bool: return Bag.kind_of(id) == "fish").size()
	if fish > 0 and (creel == null or creel.fish.size() - mine.keys().filter(func(id: String) -> bool: return Bag.kind_of(id) == "fish").size() + fish > Creel.ROOM):
		return "You can't carry more fish"
	var rounds := _rounds_hitch()
	return rounds if rounds != "" else bag.lacks_room(mine, got)


## Loose rounds and those that come with a gun have to find a gun that fires them, and a place.
func _rounds_hitch() -> String:
	var coming: Dictionary[String, int] = {}
	for id in theirs:
		var what := Bag.what_of(id)
		if Bag.kind_of(id) == "ammo":
			coming[_caliber(what)] = coming.get(_caliber(what), 0) + theirs[id]
		elif Bag.kind_of(id) == "gun" and not Weapons.is_melee(what):
			coming[_caliber(what)] = coming.get(_caliber(what), 0) + int(more.get(id, {}).get("spare", 0)) + maxi(0, int(more.get(id, {}).get("mag", 0)) - int(Weapons.spec(what)["mag"]))
	for caliber in coming:
		var n := coming[caliber]
		if n <= 0:
			continue
		var fires := func(kind: String) -> bool: return kind != "" and _caliber(kind) == caliber
		var stays: Array = bag.player.owned_weapons.filter(func(kind: String) -> bool: return fires.call(kind) and not mine.has("gun:" + kind))
		var comes: Array = theirs.keys().filter(func(id: String) -> bool: return Bag.kind_of(id) == "gun" and fires.call(Bag.what_of(id))).map(Bag.what_of)
		if stays.is_empty() and comes.is_empty():
			return "You have no gun that fires those rounds"
		if not stays.is_empty():
			n += bag.have("ammo:" + String(stays[0]))
			for id in mine:
				if Bag.kind_of(id) == "ammo" and fires.call(Bag.what_of(id)):
					n -= mine[id]
		if n > SkillTrees.most_reserve((stays + comes)[0]):
			return "You can't carry more of those rounds"
	return ""


## How it stands, in words that fit both.
func verdict() -> String:
	var give := given()
	var get_back := asked()
	if theirs.is_empty():
		return "You give this away"
	if mine.is_empty():
		return "%s gives you this" % name_of_them
	if absf(give - get_back) <= SMALL or maxf(give, get_back) <= minf(give, get_back) * CLOSE:
		return "Fair"
	return "You give more" if give > get_back else "%s gives more" % name_of_them


## Both have said yes: out with what was mine, in with what was theirs, all at once.
static func settle(pockets: Bag, give: Dictionary, got: Dictionary, of: Dictionary) -> void:
	var out: Array = give.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return _turn(a) < _turn(b))
	for id: String in out:
		pockets.take(id, mini(give[id], pockets.have(id)))
	# Guns first here: they say how many rounds come with them, and the loose ones go on top.
	var into: Array = got.keys()
	into.sort_custom(func(a: String, b: String) -> bool: return Bag.kind_of(a) == "gun" and Bag.kind_of(b) != "gun")
	for id: String in into:
		match Bag.kind_of(id):
			"gun":
				_take_gun(pockets.player, Bag.what_of(id), of.get(id, {}))
			"fish":
				var creel := pockets._creel()
				var one := fish_of(of.get(id, {}))
				if creel and not one.is_empty():
					creel.fish.append(one)  # Somebody else caught it, so it is not for the log.
					creel.save()
					creel.changed.emit()
			"ammo":
				for kind: String in pockets.player.owned_weapons:
					if kind != "" and _caliber(kind) == _caliber(Bag.what_of(id)):
						_set_spare(pockets.player, kind, mini(pockets.have("ammo:" + kind) + got[id], SkillTrees.most_reserve(kind)))
						break
			_:
				pockets.give(id, got[id])


## As it was in their hands, with the rounds that were in it and no others.
static func _take_gun(who: Node, kind: String, of: Dictionary) -> void:
	var had := 0
	for other: String in who.owned_weapons:
		if other != kind and who._ammo.has(other) and _caliber(other) == _caliber(kind):
			had = int(who._ammo[other]["reserve"])
	Carry.take_used(who, kind, Rarity.clamp_tier(int(of.get("tier", 0))), clampf(float(of.get("dirt", 0.0)), 0.0, 1.0), GunParts.clean(kind, of.get("parts")))
	if Weapons.is_melee(kind) or not who._ammo.has(kind):
		return
	# Their magazine may have held more than this one does. The rest is loose.
	var loaded := mini(int(of.get("mag", 0)), who.mag_capacity(kind))
	var loose := int(of.get("spare", 0)) + int(of.get("mag", 0)) - loaded
	var spare := maxi(had, mini(had + loose, SkillTrees.most_reserve(kind)))
	who._ammo[kind]["mag"] = loaded
	_set_spare(who, kind, spare)


## Every gun that fires the same has the same rounds to spare.
static func _set_spare(who: Node, kind: String, spare: int) -> void:
	for other: String in who._ammo:
		if other == kind or String(Weapons.spec(other).get("caliber", "")) != "" and _caliber(other) == _caliber(kind):
			who._ammo[other]["reserve"] = spare
	if String(Weapons.spec(kind).get("caliber", "")) != "":
		who._shared[_caliber(kind)] = spare
		who._shared_by[kind] = true
