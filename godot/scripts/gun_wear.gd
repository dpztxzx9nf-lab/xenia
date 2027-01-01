extends RefCounted
## How dirty the guns of this player are. Shooting fouls them. A dirty one jams now and then, and one
## that is never cleaned goes down a step of condition (loot_rarity.gd). Cleaning is free: hold Reload.
## A gun that is not dirty never jams. Matches, practice and the gym know nothing of this.

const Condition := preload("res://scripts/world_gen/loot_rarity.gd")

static var DIRTY := 0.6  # From this much dirt on a gun asks to be cleaned, and may jam.
static var HOLD := 0.45  # Seconds that Reload is held until the cleaning begins,
static var CLEANING := 3.2  # how long it then takes,
static var CLEARING := 0.85  # and how long it takes to clear a jam.
const WORTH_IT := 0.1  # Less dirt than this is not worth the time.
const SAVE_EVERY := 0.1
## Magazines through a gun from spotless to as dirty as it gets, by condition. A better one stays clean longer.
const MAGAZINES: Array[float] = [18.0, 22.0, 26.0, 30.0, 34.0, 40.0]
const ROUGH := 4.0  # Times as fast: a length of pipe with a shell in it.
const LEAST_MAGAZINE := 8.0  # So that a bolt gun is not dirty after a box of rounds.
## One shot in this many jams when the gun is as dirty as it gets, by condition.
const JAMS: Array[float] = [70.0, 90.0, 120.0, 160.0, 220.0, 300.0]
## How worn it looks, by condition, and how much of that is dirt.
const LOOKS: Array[float] = [0.85, 0.55, 0.28, 0.10, 0.0, 0.0]
const DIRT_SHOWS := 0.3

var dirt: Dictionary[String, float] = {}
var jams: Dictionary[String, bool] = {}
var dice := RandomNumberGenerator.new()
var _saved: Dictionary[String, float] = {}


## Only what burns powder gets dirty: no launcher, saw, bow or blade.
static func fouls(kind: String) -> bool:
	return String(Weapons.spec(kind).get("mode", "")) in ["auto", "semi", "bolt", "pump"]


## Those that are worked by hand, and a revolver, always go on.
static func can_jam(kind: String) -> bool:
	return kind != "revolver" and String(Weapons.spec(kind).get("mode", "")) in ["auto", "semi"]


static func per_shot(kind: String, tier: int) -> float:
	return (ROUGH if kind == Homemade.PIPE_GUN else 1.0) / (maxf(float(Weapons.spec(kind).get("mag", 1)), LEAST_MAGAZINE) * MAGAZINES[Condition.clamp_tier(tier)])


static func jam_chance(kind: String, tier: int, dirty: float) -> float:
	if not can_jam(kind) or dirty < DIRTY:
		return 0.0
	return remap(dirty, DIRTY, 1.0, 0.25, 1.0) / JAMS[Condition.clamp_tier(tier)]


static func look(tier: int, dirty: float) -> float:
	return clampf(LOOKS[Condition.clamp_tier(tier)] + DIRT_SHOWS * dirty, 0.0, 1.0)


func of(kind: String) -> float:
	return dirt.get(kind, 0.0)


func jammed(kind: String) -> bool:
	return jams.has(kind)


func is_dirty(kind: String) -> bool:
	return of(kind) >= DIRTY


func wants_cleaning(kind: String) -> bool:
	return fouls(kind) and of(kind) >= WORTH_IT


## A round went through it. True when it has now gone down a step for want of cleaning.
func shot(kind: String, tier: int, rounds_left: int) -> bool:
	if not fouls(kind):
		return false
	var now := minf(of(kind) + per_shot(kind, tier) * SkillTrees.modifier("dirt_mult"), 1.0)
	dirt[kind] = now
	if rounds_left > 0 and dice.randf() < jam_chance(kind, tier, now):
		jams[kind] = true
	# What the Black Market sells is made to take it, since no bench could bring it back.
	if now >= 1.0 and tier > Condition.Tier.COMMON and tier < Condition.Tier.CONTRABAND:
		dirt[kind] = DIRTY
		return true
	return false


func clear_jam(kind: String) -> void:
	jams.erase(kind)


func clean(kind: String) -> void:
	dirt.erase(kind)
	jams.erase(kind)


# Saving, with the guns themselves

func restore(kind: String, amount: float) -> void:
	if amount > 0.0 and not dirt.has(kind):
		dirt[kind] = clampf(amount, 0.0, 1.0)
		_saved[kind] = dirt[kind]


## Whether enough has changed since the last time to write it down again.
func is_news(kind: String) -> bool:
	if absf(of(kind) - float(_saved.get(kind, 0.0))) < SAVE_EVERY and (of(kind) > 0.0 or not _saved.has(kind)):
		return false
	if of(kind) > 0.0:
		_saved[kind] = of(kind)
	else:
		_saved.erase(kind)
	return true
