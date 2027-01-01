extends RefCounted
## What stays with somebody after a fight or a fall: an open wound, a broken leg, and the bite of the
## infected. survival_kit.gd says when each begins, and what is done about it.
##
## A wound bleeds until it is bandaged, or until somebody has pressed on it, low and still, for long
## enough. A broken leg will not run until it has a splint, and mends in its own time. A bite is
## nothing much at first. Then comes the fever, and in the end it kills, unless there are
## antibiotics. A bandage on the bite buys time.
##
## All of it counts only while somebody plays. Every number that sets the pace is here.

enum Stage { NONE, BITTEN, FEVER, BURNING, DYING }

const BLEEDS := 1.6  # Health a second.
const PRESSED := 6.0  # Seconds low and still until it stops.
const CLOTS := 50.0  # On its own, as long as they don't run.

## Falls end at this speed, as survival_kit.on_land() counts it: from about eight metres.
const BREAKS_AT := 17.0
const BREAK_HURTS := 18.0
const LEG_LASTS := 600.0  # Seconds until it has mended by itself,
const SPLINT_LASTS := 240.0  # and with a splint.
const LAME_WALK := 0.62
const SPLINT_RUN := 0.86
const LAME_JUMP := 0.62
const SPLINT_JUMP := 0.88
const SPLINT_SCRAP := 10  # And one bandage.

## One blow in so many of the infected, on bare flesh, is a bite. Armor keeps teeth out.
const BITE_CHANCE := 0.07
const SPARED := 420.0  # Seconds after a cure in which no other bite takes.
## Seconds until each stage begins. A dressed bite takes twice as long over them.
const FEVER_AT := 300.0
const BURNING_AT := 600.0
const DYING_AT := 900.0
const DRESSED := 0.5
const EBBS := 1.1  # Health a second, at the very end.
const FEVER_BREATH := 0.78
const BURNING_BREATH := 0.55
const FEVER_SWAY := 0.22
const BURNING_SWAY := 0.55
const BURNING_RUN := 0.90

## What others are told of it, in one number.
const BLEEDING := 1
const LAME := 2
const SPLINTED := 4
const BITTEN := 8
const MASKED := 16  # Covered in the blood of the infected, see quick_items.gd.
const NUMB := 32  # They feel nothing of their leg.
const ALL := 63
const SEEN := {"bleeding": "is bleeding", "leg": "has a broken leg", "bite": "was bitten"}

const WORDS: Array[String] = ["", "Bitten", "Fever", "Burning up", "Dying"]

var leg := 0.0  # 1 when it has just broken, 0 when it carries again.
var splint := false
var bite := 0.0  # Seconds of it so far, or 0.
var dressed := false
var spared := 0.0
var pressed := 0.0
var open_for := 0.0


func break_leg() -> void:
	leg = 1.0
	splint = false


func mend_leg() -> void:
	leg = 0.0
	splint = false


func infect() -> void:
	if bite <= 0.0:
		bite = 0.01
		dressed = false


func cure() -> void:
	if bite > 0.0:
		spared = SPARED
	bite = 0.0
	dressed = false


## Somebody who starts over has a whole body.
func clear() -> void:
	mend_leg()
	stop_bleeding()
	bite = 0.0
	dressed = false


func stop_bleeding() -> void:
	pressed = 0.0
	open_for = 0.0


## Whoever is helped up off the ground is not on their last breath again at once.
func helped_up() -> void:
	bite = minf(bite, BURNING_AT)


## Only the clock. survival_kit.gd takes the health that the end of it costs.
func tick(delta: float) -> void:
	spared = maxf(spared - delta, 0.0)
	if leg > 0.0:
		leg = maxf(leg - delta / (SPLINT_LASTS if splint else LEG_LASTS), 0.0)
		if leg <= 0.0:
			splint = false
	if bite > 0.0:
		bite += delta * (DRESSED if dressed else 1.0)


## Another moment of an open wound. True when it has closed.
func clot(delta: float, still: bool, running: bool) -> bool:
	pressed = pressed + delta if still else 0.0
	open_for = maxf(open_for - delta, 0.0) if running else open_for + delta
	return pressed >= PRESSED or open_for >= CLOTS


func stage() -> Stage:
	if bite <= 0.0:
		return Stage.NONE
	if bite < FEVER_AT:
		return Stage.BITTEN
	if bite < BURNING_AT:
		return Stage.FEVER
	return Stage.BURNING if bite < DYING_AT else Stage.DYING


func lame() -> bool:
	return leg > 0.0


func can_run() -> bool:
	return leg <= 0.0 or splint


func pace(sprinting: bool, calm := false) -> float:
	var scale := 1.0
	if leg > 0.0:
		scale = (SPLINT_RUN if sprinting else 1.0) if splint else LAME_WALK
	if sprinting and stage() >= Stage.BURNING and not calm:
		scale *= BURNING_RUN
	return scale


func jump() -> float:
	return 1.0 if leg <= 0.0 else (SPLINT_JUMP if splint else LAME_JUMP)


func breath(calm := false) -> float:
	if calm or stage() < Stage.FEVER:
		return 1.0
	return FEVER_BREATH if stage() == Stage.FEVER else BURNING_BREATH


## How much is added to an unsteady aim.
func shakes(calm := false) -> float:
	if calm or stage() < Stage.FEVER:
		return 0.0
	return FEVER_SWAY if stage() == Stage.FEVER else BURNING_SWAY


## How far they limp, for the pose.
func limp() -> float:
	return 0.0 if leg <= 0.0 else (0.4 if splint else 1.0)


func told(bleeding: bool) -> int:
	return int(bleeding) * BLEEDING | int(leg > 0.0) * LAME | int(splint) * SPLINTED | int(bite > 0.0) * BITTEN


## What another game sent, or 0 if that is nonsense.
static func heard(said: Variant) -> int:
	return int(said) & ALL if (said is int or said is float) and is_finite(float(said)) and absf(float(said)) < 1000.0 else 0


static func limp_of(seen: int) -> float:
	return 0.0 if not seen & LAME or seen & NUMB else (0.4 if seen & SPLINTED else 1.0)


## What somebody else can do something about, worst first.
static func open_injuries(seen: int) -> Array[String]:
	var found: Array[String] = []
	if seen & BLEEDING:
		found.append("bleeding")
	if seen & BITTEN:
		found.append("bite")
	if seen & LAME and not seen & SPLINTED:
		found.append("leg")
	return found


func pack_state() -> Dictionary:
	return {"leg": snappedf(leg, 0.001), "splint": splint, "bite": snappedf(bite, 0.1), "dressed": dressed, "spared": roundf(spared)}


func load_state(data: Variant) -> void:
	clear()
	spared = 0.0
	if data is not Dictionary:
		return
	leg = _read(data, "leg", 1.0)
	splint = leg > 0.0 and data.get("splint") == true
	bite = _read(data, "bite", DYING_AT)
	dressed = bite > 0.0 and data.get("dressed") == true
	spared = _read(data, "spared", SPARED)


static func _read(data: Dictionary, key: String, most: float) -> float:
	var kept: Variant = data.get(key)
	return clampf(float(kept), 0.0, most) if (kept is float or kept is int) and is_finite(kept) else 0.0
