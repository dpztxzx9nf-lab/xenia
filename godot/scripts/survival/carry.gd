class_name Carry
extends RefCounted
## How much a player has on them. Weapons and armor plates go by weight alone, so anybody may take
## as many of them as they can lift. Everything else has a limit of its own.
##
## Playing raises the limit: every skill that is learned adds to it, and those with "carry_bonus"
## add more. Who is over the limit keeps everything and only cannot take more.

const BASE := 80.0  # Pounds.
const PER_SKILL := 2.0
const MOST_SKILLS := 30  # Skills that still add to it.
const PLATE := 6.0
const UNKNOWN := 8.0
## Loaded, as the real ones weigh.
const POUNDS: Dictionary[String, float] = {
	"m4": 7.5, "ak": 9.5, "scar": 9.0, "aug": 8.5, "rattler": 6.0, "mpx": 6.0, "mp5": 6.5, "uzi": 8.5,
	"glock": 2.0, "deagle": 4.5, "revolver": 3.0, "mossberg": 7.5, "mac1014": 8.5, "sawed_off": 5.5, "pipe_shotgun": 6.0,
	"svch": 10.0, "bolt": 13.0, "cal50": 30.0, "lmg_tan": 20.0, "crossbow": 7.5, "rpg": 18.0,
	"m79": 6.5, "mgl": 13.0, "chainsaw": 14.0, "flamethrower": 18.0,
	"combat_knife": 0.5, "camp_hatchet": 2.0, "crowbar": 4.0, "baseball_bat": 2.0, "nail_bat": 2.5, "iron_club": 2.0,
	"machete": 1.5, "fire_axe": 6.0, "sledgehammer": 12.0, "katana": 2.5, "spear": 4.0, "shovel": 4.5,
	"riot_shield": 14.0,
	# On their way into the game.
	"tavor": 8.5, "mp7": 5.0, "m18": 2.0, "spas12": 10.0, "ruger22": 5.5, "lever3030": 7.0, "mini14": 7.5,
	"m1911": 3.0, "bow": 4.0, "honeybadger": 6.5, "staccato": 2.5, "mp9": 4.0, "galil": 8.5,
	"mcx_spear": 9.5, "vss": 7.0, "ksg": 8.5,
}

var player: Node
var pack: RefCounted


func _init(who: Node, box: RefCounted) -> void:
	player = who
	pack = box


static func weight_of(kind: String) -> float:
	return POUNDS.get(kind, UNKNOWN)


static func limit_at(known: int) -> float:
	return BASE + PER_SKILL * clampi(known, 0, MOST_SKILLS)


static func limit() -> float:
	var skills := SkillTrees.live()
	return roundf((limit_at(skills.hauls() if skills else 0) + SkillTrees.modifier("carry_bonus")) * SkillTrees.modifier("carry_mult"))


## "7.5", but "80".
static func said(pounds: float) -> String:
	return String.num(pounds, 1).trim_suffix(".0")


func pounds() -> float:
	var sum := 0.0
	for kind: String in player.owned_weapons:
		sum += weight_of(kind)
	for slot: Dictionary in pack.slots:
		if slot["id"] == "armor":
			sum += PLATE * int(slot["n"])
		elif slot["id"] == "weapon":
			sum += weight_of(slot["weapon"])
	return sum


## Dev Mode carries every weapon there is, and a match hands out its own.
func _counts() -> bool:
	return player.get("collect_weapons") == true and not DevMode.enabled()


## How loaded the player is: 0 with nothing, 1 at the limit. More than 1 if they carry too much.
func filled() -> float:
	return pounds() / limit() if _counts() else 0.0


## A full pack is a little slower. Empty hands keep the usual pace. Never more than a tenth.
static func pace(filled: float) -> float:
	return lerpf(1.0, 0.92, clampf(filled, 0.0, 1.25) / 1.25)


func left() -> float:
	return limit() - pounds() if _counts() else INF


## A second one of the same kind only replaces the first, so it adds nothing.
func can_take(kind: String) -> bool:
	return kind in player.owned_weapons or weight_of(kind) <= left() + 0.001


func plates_fit() -> int:
	return maxi(0, floori(minf(left(), 9999.0) / PLATE + 0.001))


## Why it stays where it is.
func refusal(kind: String) -> String:
	return "Too heavy. It weighs %s lb, and you can lift %s more" % [said(weight_of(kind)), said(maxf(0.0, left()))]


## How dirty a gun is goes with it, or putting it down and taking it up again would clean it.
static func dirt_on(who: Object, kind: String) -> float:
	var wear: Variant = who.get("wear")
	return wear.of(kind) if wear else 0.0


static func put_dirt(who: Object, kind: String, dirt: float) -> void:
	var wear: Variant = who.get("wear")
	if wear and wear.fouls(kind):
		wear.clean(kind)
		if dirt > 0.0:
			wear.dirt[kind] = minf(dirt, 1.0)
		who._save_wear(kind)


## Takes a gun that has been used. The one in hand stays as it is if it is no worse.
static func take_used(who: Object, kind: String, tier: int, dirt: float, parts := []) -> void:
	var swapped: bool = kind not in who.owned_weapons or tier > who.loot_rarity_of(kind)
	who.take_weapon(kind, tier, parts)
	if swapped:
		put_dirt(who, kind, dirt)


func words() -> String:
	return "%s of %s lb" % [said(pounds()), said(limit())]
