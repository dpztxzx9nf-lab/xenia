class_name AmmoTypes
extends RefCounted
## The special rounds of the open world: which cartridge is made as what, what each does better and
## worse than the ordinary round, and what they are called in a pack.
##
## Ordinary rounds stay what they were, a number for each gun in player.gd. Special ones are things:
## an item of vehicle_trunk.gd for each cartridge and kind, such as "rounds_9mm_hp", shared by every
## gun that fires that cartridge. They are found, traded, stowed and lost like anything else.
## A gun holds one kind at a time, and a mode without a backpack has none.

const PREFIX := "rounds_"

## What goes over the wire, by its place here. "" is the ordinary round.
const CODES: Array[String] = ["", "hp", "ap", "sub", "slug"]
## damage: times the ordinary round, at the muzzle. flesh: on the bare skin of the infected, where a
## small round to the body goes straight through and counts for less. through: of what a vest or a
## helmet lets past, or all of it for armor-piercing. tears: how soon a limb gives. shoves: how hard it pushes.
## cover: how much it goes through. raider: on the plate that raiders wear, and bare: on their heads, arms and legs.
## rival and game: on other players and on animals.
## bodies: how many it can go on through, with `after` of its punch. noise and hushed: how far off it is
## heard, without a suppressor and with one.
const TYPES := {
	"hp": {"label": "Hollow Points", "short": "Hollow point", "damage": 1.0, "torso": 1.05, "flesh": 1.15, "through": 0.5, "tears": 1.35, "shoves": 1.2, "cover": 0.45,
		"raider": 0.70, "bare": 1.25, "rival": 0.80, "game": 1.20, "bodies": 0, "noise": 1.0, "hushed": 1.0, "worth": 2.2,
		"about": "They open up in flesh. Best on infected and bare legs, poor on vests"},
	"ap": {"label": "Armor-Piercing", "short": "Armor-piercing", "damage": 1.0, "torso": 0.68, "flesh": 0.85, "through": 1.0, "tears": 0.7, "shoves": 0.8, "cover": 1.8,
		"raider": 1.45, "bare": 0.9, "rival": 1.20, "game": 0.85, "bodies": 2, "noise": 1.0, "hushed": 1.0, "worth": 2.8,
		"about": "Through vests, helmets, cover and whoever stands behind. Best on a raider's chest"},
	"sub": {"label": "Subsonic", "short": "Subsonic", "damage": 0.85, "torso": 0.78, "flesh": 1.0, "through": 1.0, "tears": 1.0, "shoves": 1.0, "cover": 0.7,
		"raider": 1.0, "bare": 1.0, "rival": 1.0, "game": 1.0, "bodies": 0, "noise": 0.8, "hushed": 0.45, "worth": 2.2,
		"about": "Slow, with no crack. Hardly heard from a suppressed gun, but it drops early"},
	"slug": {"label": "Slugs", "short": "Slugs", "damage": 1.0, "torso": 1.0, "flesh": 1.0, "through": 1.0, "tears": 1.0, "shoves": 1.0, "cover": 3.0,
		"raider": 1.0, "bare": 1.0, "rival": 1.0, "game": 1.0, "bodies": 0, "noise": 1.0, "hushed": 1.0, "worth": 2.4,
		"about": "One heavy ball instead of buckshot. A shotgun that reaches across a street"},
}
## stack: how many go in one slot of a pack. box: how many lie together when found. each: what an
## ordinary one of them is worth in trade. look: the picture, and how large it is on the ground.
const CARTRIDGES := {
	"22lr": {"label": ".22 LR", "takes": ["hp", "sub"], "stack": 80, "box": 30, "each": 0.2, "look": "pistol"},
	"4.6x30": {"label": "4.6 mm", "takes": ["hp", "ap", "sub"], "stack": 60, "box": 24, "each": 0.25, "look": "pistol"},
	"9mm": {"label": "9 mm", "takes": ["hp", "ap", "sub"], "stack": 60, "box": 24, "each": 0.25, "look": "pistol"},
	"45acp": {"label": ".45 ACP", "takes": ["hp", "ap"], "stack": 50, "box": 16, "each": 0.4, "look": "pistol"},
	"357": {"label": ".357 Magnum", "takes": ["hp", "ap"], "stack": 36, "box": 12, "each": 0.6, "look": "pistol"},
	"50ae": {"label": ".50 AE", "takes": ["hp"], "stack": 36, "box": 10, "each": 0.7, "look": "pistol"},
	"5.56": {"label": "5.56", "takes": ["hp", "ap"], "stack": 60, "box": 24, "each": 0.3, "look": "rifle"},
	"300blk": {"label": ".300 Blackout", "takes": ["hp", "ap", "sub"], "stack": 60, "box": 24, "each": 0.3, "look": "rifle"},
	"7.62x39": {"label": "7.62 Soviet", "takes": ["hp", "ap", "sub"], "stack": 60, "box": 24, "each": 0.3, "look": "rifle"},
	"9x39": {"label": "9x39", "takes": ["ap"], "stack": 50, "box": 16, "each": 0.4, "look": "rifle"},
	"30-30": {"label": ".30-30", "takes": ["hp"], "stack": 36, "box": 12, "each": 0.6, "look": "rifle"},
	"7.62x51": {"label": "7.62 NATO", "takes": ["hp", "ap", "sub"], "stack": 50, "box": 16, "each": 0.4, "look": "rifle"},
	"277": {"label": ".277 Fury", "takes": ["hp"], "stack": 50, "box": 16, "each": 0.4, "look": "rifle"},
	"7.62x54": {"label": "7.62 Russian", "takes": ["hp", "ap"], "stack": 30, "box": 10, "each": 0.8, "look": "rifle"},
	"30-06": {"label": ".30-06", "takes": ["hp", "ap"], "stack": 30, "box": 8, "each": 1.0, "look": "rifle"},
	"50bmg": {"label": ".50 BMG", "takes": ["ap"], "stack": 20, "box": 5, "each": 1.6, "look": "rifle"},
	"12ga": {"label": "12 Gauge", "takes": ["slug"], "stack": 24, "box": 8, "each": 0.8, "look": "shell"},
}
## What is the same case as another by the name that rounds.gd has for its load.
const SAME := {"300sub": "300blk", "buck": "12ga"}
const SUB_SPEED := 310.0  # Metres a second. Sound does 343.
## A slug has about two thirds of what all the buckshot of a shell does when every ball of it lands.
const SLUG_SHARE := 0.675
const SLUG_AIM := 0.70
const SLUG_SPREAD := 0.24  # Of the buckshot's.

static var _guns := {}
static var _loads := {}
static var _items := {}
static var _fit := {}


# What there is

## The cartridge that a gun fires, or "" when there is nothing but the ordinary one for it.
static func cartridge(weapon: String) -> String:
	if not Rounds.shoots(weapon) or Weapons.has_slugs(weapon):  # That one has slugs of its own.
		return ""
	var load := String(Rounds.of(weapon)[0])
	return String(SAME.get(load, load))


## The kinds made for a gun, without the ordinary one.
static func kinds(weapon: String) -> Array:
	return _made_for(weapon).keys()


static func item_of(weapon: String, kind: String) -> String:
	return _made_for(weapon).get(kind, "")


# Kind -> item, for a gun. The screen asks for this all the time.
static func _made_for(weapon: String) -> Dictionary:
	if not _fit.has(weapon):
		var made := {}
		for kind: String in CARTRIDGES.get(cartridge(weapon), {"takes": []})["takes"]:
			# What is slow as it comes gains nothing from it.
			if kind != "sub" or float(Rounds.of(weapon)[1]) > SUB_SPEED:
				made[kind] = _item(cartridge(weapon), kind)
		_fit[weapon] = made
	return _fit[weapon]


static func _item(of: String, kind: String) -> String:
	return PREFIX + of.replace(".", "").replace("-", "") + "_" + kind


## Item -> [cartridge, kind]. Worked out once.
static func all() -> Dictionary:
	if _items.is_empty():
		for of: String in CARTRIDGES:
			for kind: String in CARTRIDGES[of]["takes"]:
				_items[_item(of, kind)] = [of, kind]
	return _items


static func is_item(item: String) -> bool:
	return item.begins_with(PREFIX) and all().has(item)


static func kind_in(item: String) -> String:
	return all()[item][1] if all().has(item) else ""


static func box_of(item: String) -> int:
	return CARTRIDGES[all()[item][0]]["box"]


static func worth(item: String) -> float:
	return float(CARTRIDGES[all()[item][0]]["each"]) * float(TYPES[kind_in(item)]["worth"])


static func label_of(item: String) -> String:
	return "%s %s" % [CARTRIDGES[all()[item][0]]["label"], TYPES[kind_in(item)]["label"]]


## One picture and one shape for all the pistol rounds of a kind, and so on.
static func look_of(item: String) -> String:
	return PREFIX + String(CARTRIDGES[all()[item][0]]["look"]) + "_" + kind_in(item)


## For the corner of the screen and next to a key.
static func short(kind: String) -> String:
	return TYPES[kind]["short"] if kind != "" else "Ordinary"


static func about(item: String) -> String:
	return TYPES[kind_in(item)]["about"]


## The rows for vehicle_trunk.gd.
static func goods() -> Dictionary:
	var made := {}
	for item: String in all():
		made[item] = {"label": label_of(item), "stack": CARTRIDGES[all()[item][0]]["stack"]}
	return made


static func fits(weapon: String, item: String) -> bool:
	return is_item(item) and all()[item][0] == cartridge(weapon) and kind_in(item) in kinds(weapon)


## Of these guns, the ones that fire it.
static func guns_for(item: String, guns: Array) -> Array:
	return guns.filter(func(gun: String) -> bool: return fits(gun, item))


static func code(kind: String) -> int:
	return maxi(0, CODES.find(kind))


static func in_code(said: Variant) -> String:
	return CODES[clampi(int(said), 0, CODES.size() - 1)] if (said is int or said is float) and is_finite(said) else ""


## How far off a shot is heard that somebody else tells of.
static func hush_said(shot: Dictionary) -> float:
	return figure("sub", "hushed" if shot.get("q", 0) == 1 else "noise") if shot.get("sb", 0) == 1 else 1.0


# What they do

## One of the figures of a round. For the ordinary one that is `plain`.
static func figure(kind: String, what: String, plain := 1.0) -> float:
	return float(TYPES[kind][what]) if kind != "" else plain


## A gun as it is with this round in it. The same dictionary every time.
static func gun(weapon: String, kind: String) -> Dictionary:
	if kind == "":
		return Weapons.spec(weapon)
	var key := weapon + kind
	if not _guns.has(key):
		var plain := Weapons.spec(weapon)
		var made := plain.merged({"round": kind, "damage": float(plain["damage"]) * figure(kind, "damage")}, true)
		if kind == "slug":
			made.merge({"pellets": 1, "damage": float(plain["damage"]) * int(plain["pellets"]) * SLUG_SHARE, "aim": SLUG_AIM, "spread": float(plain["spread"]) * SLUG_SPREAD}, true)
		_guns[key] = made
	return _guns[key]


## How it flies, see rounds.gd.
static func load_of(weapon: String, kind: String) -> Array:
	match kind:
		"slug":
			return Rounds.SLUG
		"sub":
			if not _loads.has(weapon):
				var plain := Rounds.of(weapon)
				_loads[weapon] = ["300sub" if plain[0] == "300blk" else plain[0], SUB_SPEED, minf(plain[2], 50.0)]
			return _loads[weapon]
	return Rounds.of(weapon)


# The player's own

static func _world() -> Node:
	return GunParts.world.get_ref() if GunParts.world else null


## The backpack they are kept in, or null where there is none.
static func pack() -> RefCounted:
	var here := _world()
	var logistics: Variant = here.get("logistics") if here else null
	return logistics.pack if is_instance_valid(logistics) else null


## Into the pack, or at the player's feet when that is full.
static func pocket(item: String, n: int) -> void:
	var here := _world()
	var logistics: Variant = here.get("logistics") if here else null
	if n < 1 or not is_instance_valid(logistics):
		return
	var left: int = n - logistics.pack.add(item, n)
	if left > 0:
		logistics.supplies.leave(item, left, here.player.global_position + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5)))
	changed()


static func spend(item: String, n: int) -> int:
	var from := pack()
	var got := 0
	while from and got < n and from.find(item) >= 0:
		got += int(from.take(from.find(item), n - got)["n"])
	if got > 0:
		changed()
	return got


static func changed() -> void:
	var here := _world()
	var logistics: Variant = here.get("logistics") if here else null
	if not is_instance_valid(logistics):
		return
	logistics._changed()
	var hud: Variant = here.get("hud")
	var kit: Variant = hud.get("kit") if is_instance_valid(hud) else null
	if is_instance_valid(kit) and kit.get("bag"):
		kit.bag.sync()


# What is found

## The guns of whoever plays here.
static func carried() -> Array:
	var here := _world()
	var player: Variant = here.get("player") if here else null
	return player.owned_weapons if is_instance_valid(player) else []


## Most finds are for a gun that is carried: [item, how many]. `like` are the kinds of round that are
## likely there, every kind when it is empty.
static func found(guns: Array, like: Array = [], dice: RandomNumberGenerator = null) -> Array:
	var luck := dice if dice else _own()
	var some: Array = all().keys().filter(func(item: String) -> bool: return like.is_empty() or kind_in(item) in like)
	var ours := some.filter(func(item: String) -> bool: return not guns_for(item, guns).is_empty())
	var from := ours if not ours.is_empty() and luck.randf() < OURS else some
	var item: String = from[luck.randi() % from.size()]
	return [item, maxi(1, roundi(box_of(item) * luck.randf_range(0.6, 1.25)))]


const OURS := 0.7
## The chance of some in whatever is opened, by what it is. See stock_keeper.gd.
const IN_CRATE: Array[float] = [0.22, 0.0, 0.60]  # Supply, medical, ammo.
const IN_BOX: Array[float] = [0.18, 0.06, 0.0]  # Locker, toolbox, dumpster.
const INDOORS := {&"gear_locker": 0.35, &"armory_case": 0.80, &"supply_crate": 0.14}
const IN_WRECK := 0.06

static var _dice: RandomNumberGenerator


static func _own() -> RandomNumberGenerator:
	if _dice == null:
		_dice = RandomNumberGenerator.new()
		_dice.randomize()
	return _dice
