extends RefCounted
## The games that can be played against each other, and the guns for them.

enum Game { DUEL, TEAMS, FREE, GUNS, HUNT }
enum Phase { ASK, COUNT, LIVE, POINT, DONE }

## What the board offers. DUEL is also what a challenge in the open is.
const NAMES: Array[String] = ["1V1", "TEAMS", "FREE FOR ALL", "GUN GAME", "THE HUNT"]
const WORDS: Array[String] = [
	"One against one. Last one standing takes the round.",
	"Two sides. A round is over when one side is down.",
	"Everybody for themselves, back on your feet after every fall.",
	"Every takedown hands you the next gun. Finish the last one to win.",
	"One hunts with a blade, the rest have the guns. Everybody gets a turn.",
]
const LEAST: Array[int] = [2, 2, 2, 2, 2]
const MOST: Array[int] = [2, 8, 8, 8, 8]

## What it takes to win: rounds, takedowns or turns as the hunter. The gun game has its ladder.
const GOALS: Array[Array] = [[3, 5, 7, 1], [3, 5, 7, 1], [10, 15, 20, 5], [0], [1, 2]]
const GOAL_WORDS: Array[String] = ["FIRST TO %d", "FIRST TO %d", "FIRST TO %d", "EVERY GUN ONCE", "%d TURN EACH"]

## The guns: [what the board says, what everybody gets]. An empty list is whatever they carry.
const SETS: Array[Array] = [
	["YOUR OWN GUNS", []],
	["RIFLES", ["m4", "glock"]],
	["SMGS", ["mpx", "glock"]],
	["SHOTGUNS", ["mossberg", "glock"]],
	["SNIPERS", ["bolt", "deagle"]],
	["HAND CANNONS", ["deagle", "revolver"]],
	["BLADES", ["machete"]],
]
const LADDER: Array[String] = ["glock", "revolver", "uzi", "mpx", "mossberg", "ak", "m4", "svch", "bolt", "combat_knife"]
const HUNTER_GUNS: Array[String] = ["machete"]

const FULL := 100.0
const HUNTER_FULL := 320.0
const HUNTER_PACE := 1.16


static func full_of(game: int, hunter: bool) -> float:
	return HUNTER_FULL if game == Game.HUNT and hunter else FULL


## Whether somebody who falls is back a moment later, and not only in the next round.
static func returns(game: int) -> bool:
	return game in [Game.FREE, Game.GUNS]


static func has_sides(game: int) -> bool:
	return game == Game.TEAMS


## Whether the guns can be chosen for this game.
static func picks_guns(game: int) -> bool:
	return game not in [Game.GUNS]


static func goal_words(game: int, goal: int) -> String:
	var words := GOAL_WORDS[game]
	if game == Game.HUNT and goal > 1:
		words = "%d TURNS EACH"
	return words % goal if "%d" in words else words
