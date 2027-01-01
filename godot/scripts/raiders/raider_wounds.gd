extends RefCounted
## Where a raider has been hit and what that does to them. The plate on the chest takes most of an
## ordinary or an expanding round and all it does is knock the wind out of them. Legs, arms and heads
## have nothing over them. Whoever is not killed outright lies there, wounded, until a friend has
## seen to them, they give up, or they have bled out.

const Zombie := preload("res://scripts/zombie.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")

enum Part { HEAD, CHEST, ARM, LEG, ALL }

const LAME_AT := 0.20  # Of their health, lost in the legs: from here on they limp...
const LEGLESS_AT := 0.46  # ...and from here on they cannot stand.
const LIMPS := 0.52  # Of their pace.
const ARM_FOR := 7.0  # Seconds that a hit arm shakes.
const DROPS_AIM := 0.9  # Seconds until the gun is up again after one.
const DAZED := 1.3
const WINDED := 0.35
const BLEEDS := {"": 0.10, "hp": 0.20, "ap": 0.14, "sub": 0.10, "slug": 0.22}  # Health a second, for each wound in the flesh.
const MOST_BLEED := 0.34
const BANDAGE := 3.2  # Seconds for a wound of their own.

const DOWN_HEALTH := 1.7  # What is left in somebody on the ground.
const BLED_OUT := 42.0
const OVERKILL := 0.42  # One blow of this share of their health leaves nobody to save.
const LIVES := 0.62  # The chance that somebody shot in the body is still alive.
const MENDED := 0.45  # Of their health, once a friend has seen to them.

var legs := 0.0  # Health lost there.
var bleed := 0.0
var arm_left := 0.0
var daze := 0.0
var fell := false  # Nobody gets up twice.
var seen_to := false  # A friend has done what can be done for them.
var down_for := 0.0
var bandage := 0.0
var last_by: Node3D  # Who gets the credit if they bleed out.
var last_zone := 0


## Which part a round met. `arm` is what the body itself knew of it.
static func part_of(zone: int, arm: bool) -> Part:
	match zone:
		Zombie.Zone.HEAD, Zombie.Zone.HELMET:
			return Part.HEAD
		Zombie.Zone.LEGS:
			return Part.LEG
		Zombie.Zone.BLAST:
			return Part.ALL
	return Part.ARM if arm else Part.CHEST


## How much more or less a round does to that part than an ordinary one.
static func worth(round: String, part: Part) -> float:
	return AmmoTypes.figure(round, "raider" if part == Part.CHEST else "bare")


## What a hit that did not put them down does to them.
func note(who: Node3D, amount: float, part: Part, round: String) -> void:
	var pierced := part != Part.CHEST or round in ["ap", "slug"]
	match part:
		Part.LEG:
			legs += amount * (1.25 if round == "hp" else 1.0)
		Part.ARM:
			arm_left = ARM_FOR
			daze = maxf(daze, DROPS_AIM)
		Part.HEAD:
			daze = maxf(daze, DAZED)
		Part.ALL:
			daze = maxf(daze, DAZED)
			legs += amount * 0.25
		_:
			daze = maxf(daze, WINDED)
	if pierced and part != Part.ALL:
		bleed = minf(bleed + float(BLEEDS.get(round, 0.10)), MOST_BLEED)
		bandage = 0.0
	who.wind(part)


func lame(whole: float) -> bool:
	return legs > whole * LAME_AT


func legless(whole: float) -> bool:
	return legs > whole * LEGLESS_AT


## Whether somebody who has nothing left is still alive on the ground.
func survives(amount: float, whole: float, part: Part, by_infected: bool, round: String) -> bool:
	if fell or by_infected or part in [Part.HEAD, Part.ALL] or amount > whole * OVERKILL:
		return false
	return part == Part.LEG or randf() < LIVES * (0.7 if round == "ap" else 1.0)


func tick(delta: float) -> void:
	arm_left = maxf(0.0, arm_left - delta)
	daze = maxf(0.0, daze - delta)


func go_down() -> void:
	fell = true
	down_for = 0.0
	bleed = 0.0
	bandage = 0.0


## A friend has seen to them. They walk, but not as they did.
func mend(whole: float) -> void:
	seen_to = true
	legs = minf(legs, whole * (LAME_AT + 0.05))
	bleed = 0.0
	daze = 0.0
