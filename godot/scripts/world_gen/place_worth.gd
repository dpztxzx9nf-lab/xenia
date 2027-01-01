extends RefCounted
## How far out and how dangerous a place is, from 0 round Main Town to 3 at the ends of the world,
## and what that means: tougher infected, and better finds for whoever goes that far. The game and
## the dedicated server both ask here. Every new place gets a level by its distance; one that
## should be more or less than that has a row in NAMED.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## From how many metres from Main Town each level begins.
const FROM: Array[float] = [0.0, 900.0, 2600.0, 4600.0]
const NAMED: Dictionary[StringName, int] = {&"kelp_bay_city": 3}
const WORDS: Array[String] = ["Quiet", "Risky", "Dangerous", "Deadly"]
const FINDS: Array[String] = ["everyday finds", "fair finds", "good finds", "the best finds"]
const TINTS: Array[Color] = [Color("8FD98B"), Color("FFD27A"), Color("FF9A5A"), Color("FF6B57")]

## What goods and Scrap found there are multiplied by.
const PAY: Array[float] = [1.0, 1.25, 1.6, 2.0]
## How often a gun is one tier better than the tables of loot_rarity.gd say.
const BETTER: Array[float] = [0.0, 0.2, 0.45, 0.75]
## The part of a pack that runs, and the part that is a brute.
const RUNNERS: Array[float] = [0.09, 0.12, 0.17, 0.22]
const BRUTES: Array[float] = [0.03, 0.05, 0.07, 0.1]


## For a place in world metres.
static func level(at: Vector3) -> int:
	var place := Places.place_at(at.x, at.z)
	if NAMED.has(place):
		return NAMED[place]
	var town := Places.field().poi(&"main_street")
	var far := Vector2(at.x - float(town["x"]), at.z - float(town["z"])).length()
	var found := 0
	for i in FROM.size():
		if far >= FROM[i]:
			found = i
	return found


static func words(of: int) -> String:
	return "%s: %s" % [WORDS[of], FINDS[of]]


static func pay(at: Vector3, amount: int) -> int:
	return roundi(amount * PAY[level(at)])


## How good a gun is that is found there.
static func tier(source: String, dice: RandomNumberGenerator, at: Vector3, night: bool) -> int:
	var found := Rarity.roll(source, dice, night)
	return mini(found + 1, Rarity.Tier.LEGENDARY) if dice.randf() < BETTER[level(at)] else found


## 0 a walker, 1 a runner, 2 a brute, as zombie.gd counts them, for a roll from 0 to 1.
static func kind(at: Vector3, roll: float) -> int:
	var here := level(at)
	if roll < RUNNERS[here]:
		return 1
	return 2 if roll > 1.0 - BRUTES[here] else 0
