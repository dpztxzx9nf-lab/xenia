extends RefCounted
## Standing turn-in-place footwork, weapon draw/holster arcs and extra third-person reload
## readability for the player body (mockup_human.gd). Kept apart from the body script so the
## body only asks it for a few numbers and applies them.
##
## Turn in place: the body node always faces the aim, so shots never wait for a turn. While
## standing still the legs are turned back by the yaw the body has turned through, so the
## feet stay planted in the world while the torso faces the aim. Past the twist limit the
## feet step around to catch up.

const STAND_SPEED := 0.2
const TWIST_LIMIT := deg_to_rad(56.0)
const STEP_TIME := 0.31
const STEP_LIFT := 0.065
const STEP_AGAIN := deg_to_rad(10.0)
const SETTLE_DELAY := 0.18
const RELEASE := 14.0  # How fast the twist lets go once the player moves.
const SNAP := deg_to_rad(150.0)  # A turn this big in one frame is a teleport or respawn.

var twist := 0.0  # Lower body yaw relative to the body, radians.
var stepping := false
var step_t := 0.0
var step_dir := 1.0
var stepped_once := false
var still_for := 0.0  # Seconds standing without the aim turning.
var weight := 0.0  # How much of the turn pose shows.
var _last_forward := Vector3.ZERO
var _last_up := Vector3.UP
var _has_last := false

## Equip / holster.
const SWAP_TIME := 0.34
const SWAP_AT := 0.42  # Share of the arc at which the old weapon gives way to the new one.
var swap_t := -1.0
var swap_from := ""
var swap_to := ""
var pending := false  # The new weapon is queued until the old one has dipped away.


func reset_turn() -> void:
	twist = 0.0
	stepping = false
	stepped_once = false
	weight = 0.0
	_has_last = false


## `forward` is the body's flat facing and `up` its up. Returns the lower-body twist to apply.
func update_turn(delta: float, forward: Vector3, up: Vector3, speed: float, grounded: bool, allowed: bool) -> float:
	if delta <= 0.0:
		return twist * weight
	var turned := 0.0
	if _has_last and forward.length_squared() > 0.5 and _last_forward.length_squared() > 0.5:
		turned = _last_forward.signed_angle_to(forward, up)
	_last_forward = forward
	_last_up = up
	_has_last = true
	var standing := allowed and grounded and speed < STAND_SPEED
	if absf(turned) > SNAP or not allowed:
		twist = 0.0
		stepping = false
	elif standing:
		# The feet stay where they were in the world, so they fall behind by the turn.
		twist = wrapf(twist - turned, -PI, PI)
	else:
		twist = lerpf(twist, 0.0, 1.0 - exp(-RELEASE * delta))
		if absf(twist) < 0.004:
			twist = 0.0
		stepping = false
	# Past the limit the feet step around; a step that ends with the feet still well behind
	# (the aim kept turning) is followed by another.
	if absf(turned) > deg_to_rad(0.2):
		still_for = 0.0
	else:
		still_for += delta
	# Once the aim stops turning, the feet step around to square up under the torso again.
	var square_up := still_for > SETTLE_DELAY and absf(twist) > STEP_AGAIN
	if standing and not stepping and (absf(twist) > TWIST_LIMIT or (stepped_once and absf(twist) > STEP_AGAIN) or square_up):
		stepping = true
		step_t = 0.0
		step_dir = signf(twist)
	if stepping:
		step_t += delta
		# Close whatever gap is left by the end of the step, even if the aim keeps turning.
		var left := maxf(STEP_TIME - step_t, delta)
		twist = move_toward(twist, 0.0, absf(twist) * minf(delta / left, 1.0))
		if step_t >= STEP_TIME:
			stepping = false
			stepped_once = true
			if absf(twist) < 0.01:
				twist = 0.0
	if standing and not stepping and absf(twist) < 0.01:
		stepped_once = false
	if standing or stepping:
		weight = move_toward(weight, 1.0, delta / 0.10)
	elif absf(twist) < 0.01:
		weight = 0.0
	else:
		weight = move_toward(weight, 1.0, delta / 0.10)
	return twist * weight


## 0..1 lift for each foot during a step: [left, right]. The foot on the side turned toward
## steps first, then the other follows.
func step_lifts() -> Array:
	if not stepping:
		return [0.0, 0.0]
	var u := clampf(step_t / STEP_TIME, 0.0, 1.0)
	var first := sin(clampf(u / 0.58, 0.0, 1.0) * PI)
	var second := sin(clampf((u - 0.40) / 0.58, 0.0, 1.0) * PI)
	# Turning to the left (positive twist about up) leads with the left foot.
	return [first, second] if step_dir > 0.0 else [second, first]


## Pelvis drop while stepping, so the knees bend as the feet move around.
func step_dip() -> float:
	if not stepping:
		return 0.0
	return 0.025 * sin(clampf(step_t / STEP_TIME, 0.0, 1.0) * PI)


# --- Equip / holster -------------------------------------------------------------------

## Returns true when the old weapon should stay in hand until it has dipped away.
func begin_swap(from: String, to: String) -> bool:
	swap_from = from
	swap_to = to
	swap_t = 0.0
	pending = from != ""
	return pending


func cancel_swap() -> void:
	pending = false
	swap_t = -1.0


## Advances the arc. Returns true when the queued weapon should be put in hand now.
func update_swap(delta: float, interrupt: bool) -> bool:
	if swap_t < 0.0:
		return false
	swap_t += delta
	var u := swap_t / SWAP_TIME
	var commit := false
	if pending and (interrupt or u >= (0.9 if swap_to == "" else SWAP_AT)):
		pending = false
		commit = true
	if interrupt:
		swap_t = -1.0
		pending = false
	elif u >= 1.0:
		swap_t = -1.0
	return commit


## 0 = ready pose, 1 = fully dipped toward the hip.
func dip() -> float:
	if swap_t < 0.0:
		return 0.0
	var u := clampf(swap_t / SWAP_TIME, 0.0, 1.0)
	if pending:
		return smoothstep(0.0, SWAP_AT, u)
	if swap_to == "":
		return 0.0
	if swap_from == "":
		return 1.0 - smoothstep(0.0, 0.85, u)
	return 1.0 - smoothstep(SWAP_AT, 1.0, u)


## Small upward overshoot as the new weapon arrives, for shoulder follow-through.
func settle() -> float:
	if swap_t < 0.0 or pending or swap_to == "":
		return 0.0
	var u := clampf(swap_t / SWAP_TIME, 0.0, 1.0)
	return sin(clampf((u - 0.72) / 0.28, 0.0, 1.0) * PI)


# --- Reload readability ----------------------------------------------------------------

## Extra roll of a long gun while reloading, in radians, on top of the gun's own cant.
static func reload_roll(phase: float) -> float:
	return 0.16 * WeaponHandling.reload_weight(phase)


## Extra nose-down tilt of a long gun while reloading, in radians.
static func reload_drop(phase: float) -> float:
	return 0.10 * WeaponHandling.reload_weight(phase)


## How far the support hand goes toward the belt pouch on a shotgun shell reload, where the
## hand otherwise stays at the loading port the whole time.
static func shell_belt(phase: float, kind: String) -> float:
	if phase < 0.0 or String(WeaponHandling.DEFS.get(kind, {}).get("style", "")) != "shells":
		return 0.0
	var loads: Array = WeaponHandling.plan(kind, false).get("loads", [])
	if loads.size() < 3:
		return 0.0
	var from := float(loads[0])
	var step := float(loads[1])
	var count := int(loads[2])
	if phase < from:
		return smoothstep(0.0, 0.05, phase) * (1.0 - smoothstep(from - 0.05, from, phase))
	if phase > from + step * float(count):
		return 0.0
	var within := fposmod(phase - from, step) / maxf(step, 0.001)
	return 0.85 * smoothstep(0.55, 0.75, within) * (1.0 - smoothstep(0.8, 0.98, within))


## A short pulse near the end of the reload for the hand that works the bolt, slide or pump.
static func rack_pulse(phase: float) -> float:
	if phase < 0.0:
		return 0.0
	return smoothstep(0.80, 0.88, phase) * (1.0 - smoothstep(0.90, 0.98, phase))
