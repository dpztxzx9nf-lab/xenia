extends RefCounted
## Fuel and engine wear, worked out the same way for everything with an engine. A vehicle keeps
## its own fuel and health, from 0 to 100; this says how fast they go and what they do to it.
##
## Low on fuel the engine misses a beat now and then, more often as the tank runs dry. There is
## no randomness, so the same drive always sputters in the same places.

const LOW := 15.0  # Percent. Below this it warns and sputters.
const FULL := 99.5
const STEAMS := 50.0  # Engine health in percent: light hood steam below this,
const SMOKES := 40.0  # light smoke below this,
const BURNS := 25.0  # and dark smoke with sparks below this.
const HEALTH_LEAST := 0.0  # A wrecked engine stops, and a wrench can still bring it back.
const HIT_MOST := 40.0  # No single knock takes more than this.
const DEAD := 0.5  # At or below this the engine is disabled.

## What one can or one kit is worth, in percent.
const CAN := 38.0
const KIT := 40.0
const TAPE := 20.0  # Duct tape over a cracked tank or hose,
const TAPE_MOST := 45.0  # which never makes an engine sound again.
const LEAKS := 0.12  # Percent of the tank that runs out each second with the engine on and below BURNS.

enum Smoke { CLEAR, LIGHT, HEAVY }

const MISS_TIME := 0.26
const MISS_POWER := 0.12
const LIMP_POWER := 0.38  # What is left in a wrecked engine, with Limp home.
const GAP_LOW := 3.6  # Seconds between misses with 15% left, and with nearly nothing.
const GAP_DRY := 1.1

var missing := 0.0  # Seconds left of a missed beat.
var _until := 0.8


## Percent of the tank burnt in a second. The plan is {"tank": litres, "burn": [idle, full, boost]},
## with the burn in litres a second and the boost on top of the rest.
static func burn(plan: Dictionary, work: float, boosting := false) -> float:
	var rate: Array = plan["burn"]
	var litres := lerpf(rate[0], rate[1], clampf(work, 0.0, 1.0)) + (float(rate[2]) if boosting else 0.0)
	return litres / float(plan["tank"]) * 100.0


static func smoke_of(health: float) -> Smoke:
	if health < BURNS:
		return Smoke.HEAVY
	return Smoke.LIGHT if health < SMOKES else Smoke.CLEAR


static func steaming(health: float) -> bool:
	return health < STEAMS and health >= SMOKES


static func dead(health: float) -> bool:
	return health <= DEAD


static func worn(health: float, amount: float) -> float:
	return maxf(HEALTH_LEAST, health - clampf(amount, 0.0, HIT_MOST))


## Once a physics step with the engine running. True when it has just missed a beat.
func tick(delta: float, fuel: float) -> bool:
	missing = maxf(0.0, missing - delta)
	if fuel >= LOW or fuel <= 0.0:
		_until = 0.8
		return false
	_until -= delta
	if _until > 0.0:
		return false
	_until = lerpf(GAP_DRY, GAP_LOW, fuel / LOW)
	missing = MISS_TIME
	return true


func rest() -> void:
	missing = 0.0
	_until = 0.8


## The share of its power that the engine gives just now.
func power() -> float:
	return MISS_POWER if missing > 0.0 else 1.0


## A short word for the dashboard, or "" when all is well. The worst comes first.
func status(fuel: float, health: float, limping := false) -> String:
	if fuel <= 0.0:
		return "OUT OF FUEL"
	if dead(health):
		return "LIMPING HOME" if limping else "ENGINE DEAD"
	if missing > 0.0:
		return "SPUTTERING"
	if health < BURNS:
		return "ENGINE FAILING"
	if fuel < LOW:
		return "LOW FUEL"
	if health < SMOKES:
		return "ENGINE DAMAGED"
	return "ENGINE STEAMING" if health < STEAMS else ""
