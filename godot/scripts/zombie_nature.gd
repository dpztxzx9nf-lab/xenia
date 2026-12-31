extends RefCounted
## What sort of dead somebody became. It follows from how they died and how long ago, and shows
## in how they carry themselves, how well they see and hear, how soon they make up their mind and
## how long they stay after somebody. The shared number decides it, so every game sees the same.
##
## Over a crowd it evens out: for each one that is quicker or sharper there is one that is not.

const Variants := preload("res://scripts/zombie_variants.gd")

enum Sort {
	WORN,      ## Weeks dead, like most of them.
	RECENT,    ## Days dead: upright, loose, and quick to look round.
	RIGID,     ## The joints have set. It walks on straight legs and turns in one piece.
	LAME,      ## Died with a broken ankle, and drags that foot.
	SLACK,     ## Hardly anything left in it: hanging arms, lolling head, goes where others go.
	CLOUDED,   ## The eyes have gone. It listens, with its head on one side and its hands ahead.
	STARVED,   ## Thin and restless. It leans after whatever it smells and doesn't let go.
	GUTTED,    ## Opened at the belly, and still holding it shut.
	FRAIL,     ## Old when it died: bent, with small hurried steps.
}

## Out of a hundred who shamble.
const WALKERS := {
	Sort.RECENT: 13, Sort.RIGID: 13, Sort.LAME: 13, Sort.SLACK: 13,
	Sort.CLOUDED: 10, Sort.STARVED: 13, Sort.GUTTED: 8, Sort.FRAIL: 7,
}
## And of those who can still run.
const RUNNERS := {Sort.RECENT: 40, Sort.STARVED: 32, Sort.SLACK: 14}

## `pace` is of the usual one. `eyes` and `ears` scale how far it notices, `holds` how long it
## stays on somebody it no longer sees and how many places it searches. `doubts` is how many
## seconds it takes to believe what it sees, `turns` how fast it comes round, in radians a second,
## and `glances` how fast the head does. `rests` is the share of its idle time that it stands.
## `follows` is how readily it goes along when others set off.
const MIND := {
	Sort.WORN: {"pace": 1.0, "eyes": 1.0, "ears": 1.0, "holds": 1.0, "doubts": 0.45, "turns": 3.6, "glances": 3.0, "rests": 0.55, "follows": 0.6},
	Sort.RECENT: {"pace": 1.09, "eyes": 1.15, "ears": 1.0, "holds": 1.0, "doubts": 0.22, "turns": 5.2, "glances": 7.0, "rests": 0.35, "follows": 0.4},
	Sort.RIGID: {"pace": 0.97, "eyes": 1.0, "ears": 1.0, "holds": 1.2, "doubts": 0.70, "turns": 2.0, "glances": 1.5, "rests": 0.75, "follows": 0.5},
	Sort.LAME: {"pace": 0.90, "eyes": 1.0, "ears": 1.0, "holds": 1.5, "doubts": 0.40, "turns": 2.8, "glances": 3.4, "rests": 0.60, "follows": 0.6},
	Sort.SLACK: {"pace": 0.93, "eyes": 0.80, "ears": 0.85, "holds": 0.6, "doubts": 1.05, "turns": 2.6, "glances": 1.7, "rests": 0.65, "follows": 1.0},
	Sort.CLOUDED: {"pace": 0.95, "eyes": 0.45, "ears": 1.45, "holds": 0.9, "doubts": 0.60, "turns": 3.2, "glances": 4.0, "rests": 0.80, "follows": 0.7},
	Sort.STARVED: {"pace": 1.10, "eyes": 1.05, "ears": 1.1, "holds": 1.8, "doubts": 0.15, "turns": 4.6, "glances": 5.0, "rests": 0.15, "follows": 0.8},
	Sort.GUTTED: {"pace": 0.94, "eyes": 1.0, "ears": 0.95, "holds": 0.8, "doubts": 0.50, "turns": 3.0, "glances": 2.6, "rests": 0.60, "follows": 0.5},
	Sort.FRAIL: {"pace": 0.98, "eyes": 0.85, "ears": 0.9, "holds": 0.9, "doubts": 0.60, "turns": 2.8, "glances": 2.4, "rests": 0.60, "follows": 0.7},
}

## How it walks. All angles are in radians. `stoop` is of the usual one, `reach` is how far the
## leading and the other arm are held out, from 0 for hanging down, `swing` how far a hanging arm
## swings, `stiff` how little the knees bend, for the leading and the lame leg, `drag` how far the
## lame foot is turned out, `limp` how uneven the stride is, `step` the longest stride, `loll` how
## far the head hangs forward and `lift` how far it is held up, `lean` tips the whole body ahead,
## `roll` rocks it from foot to foot and `narrow` keeps the feet together.
const GAIT := {
	Sort.WORN: {},
	Sort.RECENT: {"stoop": 0.22, "reach": Vector2(0.10, 0.04), "swing": 0.34, "drag": 0.10, "limp": 0.07, "roll": 0.5, "tilt": 0.45},
	Sort.RIGID: {"stoop": 0.10, "reach": Vector2(0.30, 0.18), "swing": 0.05, "stiff": Vector2(0.80, 0.80), "drag": 0.16, "limp": 0.10, "roll": 1.5, "tilt": 0.35, "step": 1.1, "set": 1.0},
	Sort.LAME: {"stoop": 0.80, "reach": Vector2(0.62, 0.05), "swing": 0.14, "stiff": Vector2(0.0, 0.72), "drag": 0.80, "limp": 0.46, "roll": 2.0},
	Sort.SLACK: {"stoop": 0.92, "reach": Vector2(0.0, 0.0), "swing": 0.30, "drag": 0.22, "limp": 0.22, "loll": 0.40, "roll": 1.5, "tilt": 1.35, "slow": 1.0},
	Sort.CLOUDED: {"stoop": 0.42, "reach": Vector2(0.92, 0.66), "swing": 0.10, "drag": 0.14, "limp": 0.12, "lift": 0.16, "step": 1.05, "tilt": 1.5, "feels": 1.0},
	Sort.STARVED: {"stoop": 0.72, "reach": Vector2(1.0, 0.86), "swing": 0.12, "drag": 0.12, "limp": 0.10, "lean": 0.15, "lift": 0.10, "roll": 0.6, "tilt": 0.6},
	Sort.GUTTED: {"stoop": 1.42, "reach": Vector2(0.48, 0.0), "swing": 0.10, "drag": 0.26, "limp": 0.24, "holds": 1.0, "lift": 0.10},
	Sort.FRAIL: {"stoop": 1.62, "reach": Vector2(0.34, 0.26), "swing": 0.06, "stiff": Vector2(0.25, 0.25), "drag": 0.10, "limp": 0.08, "step": 0.78, "lift": 0.24, "roll": 0.7, "tilt": 0.5},
}

var sort := Sort.WORN
var pace := 1.0
var eyes := 1.0
var ears := 1.0
var holds := 1.0
var doubts := 0.45
var turns := 3.6
var glances := 3.0
var rests := 0.55
var follows := 0.6


func _init(which: int) -> void:
	sort = which as Sort
	var mind: Dictionary = MIND[which]
	for part: String in mind:
		set(part, mind[part])


## Heavy bodies and those that already have habits of their own stay as they are.
static func of(number: int, kind: int, variant: int) -> int:
	if kind > 1 or variant != Variants.PLAIN and variant != Variants.ARMORED:
		return Sort.RECENT if variant == Variants.FRESH else Sort.WORN
	var roll := float(posmod(hash(number * 9176 + 41), 10000)) * 0.01
	var shares: Dictionary = RUNNERS if kind == 1 else WALKERS
	for which: int in shares:
		roll -= float(shares[which])
		if roll < 0.0:
			# A vest and plates hold a body up too well for these.
			return Sort.WORN if variant == Variants.ARMORED and which in [Sort.GUTTED, Sort.FRAIL] else which
	return Sort.WORN


## How much quicker or slower than the rest of its kind it is. Variants have a pace of their own.
static func pace_of(number: int, kind: int, variant: int) -> float:
	return float(MIND[of(number, kind, variant)]["pace"]) if variant == Variants.PLAIN or variant == Variants.ARMORED else 1.0
