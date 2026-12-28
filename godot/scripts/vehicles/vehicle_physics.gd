extends RefCounted
## A sprung body on wheels. drivable_buggy.gd casts one ray for each wheel; this turns what the
## rays found into motion:
##
##   - every wheel has its own spring, damper and bump stop, pushing where it touches the ground
##   - every tyre has a grip limit from the load on it and the surface under it, shared between
##     driving, braking and cornering
##   - the body pitches, rolls, heaves and yaws from those pushes alone, and flies without them
##
## A two-wheeler is balanced by its rider. It stands against gravity and not against the slope it is
## on, it starts to turn the way it is steered at once, and it leans to the angle that holds the turn.
##
## There is no randomness and no clock, so the same inputs always give the same motion. Everything
## is worked out relative to where the body started the step, because the world is so far from the
## origin that whole positions are only good to about two millimetres.

const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")

const GRAVITY := 9.8 * 1.85  # The same fall as player.gd.
const SLOPE_PULL := 9.8  # On its wheels a slope pulls no harder than this.
const STEPS := 4  # Each physics step is worked out in this many parts.
const RAY_TOP := 0.80
const BUMP_STOP := 6.0  # How much stiffer the last of the travel is than the spring.
const KERB_RATE := 4.5  # Metres a second. A tyre rolls up a kerb; it does not jump onto it.
const CATCH := 1.22  # How hard a slide pulls the nose back into line.
const KICK_TIME := 0.34  # The handbrake throws the tail out if the wheel is turned this soon.
const SHIFT_TIME := 0.16
const MAX_SPIN := 9.0
const TURN_IN := 0.55  # How much of a bike's turn comes from the bars at once, before the lean is there.
const EDGE := 0.95  # The furthest a bike leans from the ground under it. Further, and it lies down.
const BACK_LEAN := 0.17  # On its side stand.
const LAND_SOON := 0.65  # Seconds before touching down that the rider starts to match the ground.

## Where one wheel's ray met the ground, relative to the body's own position.
class Contact:
	var hit := false
	var at := Vector3.ZERO
	var normal := Vector3.UP
	var surface := "asphalt"
	var height := 0.0  # Along the body's up, above where the wheel rests.

var profile: Dictionary
var count := 4
var two_wheeled := false
var contacts: Array[Contact] = []

## State.
var spin := Vector3.ZERO  # Radians a second, in world axes.
var squash: Array[float] = []  # Spring compression, from fully extended.
var load: Array[float] = []  # Newtons on each tyre.
var wheel_spin: Array[float] = []  # Radians a second.
var down := 0  # Wheels carrying weight.
var drift := 0.0
var gear := 1
var rpm := 0.0
var steer_angle := 0.0  # At the front wheels, to the right.
var surface := "asphalt"  # Under most of the wheels.
var skid := 0.0  # How far past their grip the tyres are, 0 to 1.

## What step() worked out: how far the body's origin moved, its new basis and its new velocity.
var moved := Vector3.ZERO
var basis := Basis.IDENTITY
var velocity := Vector3.ZERO

## Inputs for the next step.
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := false
var running := false
var boosting := false
var reversing := false
var held := false  # Nobody wants it to move, so the brakes hold it still.
var ridden := true
## Per-wheel grip left after a blow-out, from 0 to 1. Empty means every tyre is whole.
var tire_grip: Array[float] = []
var tire_speed := 1.0  # Share of top speed still available.
var pull := 0.0  # Extra steer toward a blown side, -1 to 1.
## Where a flying bike will come down: the slope there, and how many seconds away it is.
var landing := Vector3.UP
var landing_in := INF

## Set up from the profile.
var droop: Array[float] = []  # How far each wheel hangs below its resting place.
var travel: Array[float] = []
var _mass := 1.0
var _com := Vector3.ZERO
var _inertia := Vector3.ONE
var _base := 1.0
var _sink: Array[float] = []
var _shift_left := 0.0
var _grip: Array[float] = []
var _arms: Array[Vector3] = []  # From the centre of mass to where each tyre touches.
var _pulled := false  # The handbrake was on in the last step.
var _kick_left := 0.0


func setup(kind: String) -> void:
	profile = Profiles.of(kind)
	two_wheeled = profile["two_wheeled"]
	count = (profile["wheels"] as Array).size()
	_mass = profile["mass"]
	_com = profile["com"]
	_base = profile["wheelbase"]
	var bulk: Vector3 = profile["bulk"]
	_inertia = Vector3(bulk.y * bulk.y + bulk.z * bulk.z, bulk.x * bulk.x + bulk.z * bulk.z, bulk.x * bulk.x + bulk.y * bulk.y) * _mass / 12.0
	contacts.clear()
	for list: Array in [squash, load, wheel_spin, droop, travel, _sink, _grip]:
		list.resize(count)
		list.fill(0.0)
	_arms.resize(count)
	gear = 1
	var weight := _mass * GRAVITY
	var front_share := (_wheel(count - 1).z - _com.z) / _base
	for i in count:
		contacts.append(Contact.new())
		var end := _end(i)
		var share := front_share if end == 0 else 1.0 - front_share
		# The weight at rest decides how far the spring is already squashed.
		droop[i] = weight * share / (count * 0.5) / float(profile["spring"][end])
		travel[i] = profile["travel"][end]
	rest()


## Standing still on level ground.
func rest() -> void:
	spin = Vector3.ZERO
	drift = 0.0
	skid = 0.0
	_pulled = false
	_kick_left = 0.0
	for i in count:
		squash[i] = droop[i]
		load[i] = droop[i] * float(profile["spring"][_end(i)])
		wheel_spin[i] = 0.0


func _wheel(i: int) -> Vector3:
	return profile["wheels"][i]


func _end(i: int) -> int:
	return 0 if i < count / 2 else 1


## How high the ground under a wheel is, above its resting place. Never lower than it can hang.
func height(i: int) -> float:
	return squash[i] + _sink[i] - droop[i]


## The lean away from the ground's own slope: x is nose up, y is to the right.
func lean(of: Basis, up: Vector3) -> Vector2:
	var ground := ground_normal(up)
	return Vector2(asin(clampf((-of.z).dot(ground), -1.0, 1.0)), -asin(clampf(of.x.dot(ground), -1.0, 1.0)))


## The same for a two-wheeler, but its lean is from upright: a bike crossing a slope stands straight.
func balance_lean(of: Basis, up: Vector3) -> Vector2:
	return Vector2(lean(of, up).x, -asin(clampf(of.x.dot(up), -1.0, 1.0)))


func ground_normal(up: Vector3) -> Vector3:
	var sum := Vector3.ZERO
	for contact in contacts:
		if contact.hit:
			sum += contact.normal
	return sum.normalized() if sum.length() > 0.1 else up


# The engine

## Shifts, and returns the push at the driven wheels in newtons.
func _engine(along: float, delta: float) -> float:
	_shift_left = maxf(0.0, _shift_left - delta)
	var gears: Array = profile["gears"]
	var radius := _wheel(count - 1).y
	var pace := absf(along)
	var turning := pace / radius * float(profile["final"]) * 60.0 / TAU  # In a gear of one to one.
	if along > 0.0 and _shift_left <= 0.0:
		if gear < gears.size() and turning * float(gears[gear - 1]) > profile["upshift"]:
			gear += 1
			_shift_left = SHIFT_TIME
		elif gear > 1 and turning * float(gears[gear - 1]) < profile["downshift"] and turning * float(gears[gear - 2]) < float(profile["upshift"]) * 0.92:
			gear -= 1
	if pace < 0.6:
		gear = 1
	var redline: float = profile["redline"]
	var want := 0.0
	if running:
		var revs: float = turning * float(gears[gear - 1]) if along > -0.3 else lerpf(float(profile["idle"]), redline * 0.75, minf(1.0, pace / float(profile["reverse_speed"])))
		# The clutch slips while pulling away.
		want = clampf(revs, float(profile["idle"]) * (1.0 + throttle), redline)
	rpm = lerpf(rpm, want, 1.0 - exp(-delta * 9.0))
	if not running or throttle <= 0.0 or along < -0.5:
		return 0.0
	var push := Profiles.torque_at(profile, want) * float(gears[gear - 1]) * float(profile["final"]) / radius
	# The boost also lets the engine pull past its own top speed.
	var most: float = float(profile["boost_top" if boosting else "top_speed"]) * tire_speed
	return push * throttle * (0.25 if _shift_left > 0.0 else 1.0) * clampf((most + 1.0 - along) * 0.5, 0.0, 1.0)


# One physics step

## Moves the body, and leaves the outcome in moved, basis and velocity.
func step(delta: float, from: Basis, pace: Vector3, up: Vector3) -> void:
	basis = from
	velocity = pace
	moved = Vector3.ZERO
	var ground := ground_normal(up)
	_settle_kerbs(delta)
	var flat_nose := (-basis.z).slide(ground).normalized()
	var flat_right := flat_nose.cross(ground)
	var along := velocity.dot(flat_nose)
	var across := velocity.dot(flat_right)
	var on_ground := down * 2 >= count
	_read_surface()
	var push := _engine(along, delta)
	_loosen(along, across, on_ground, delta)
	_kick_out(along, on_ground, delta)
	var grip_share: float = _mean(_grip) / float(profile["grip"]["asphalt"])
	var lean_now := (balance_lean(basis, up) if two_wheeled else lean(basis, up)).y
	var held := steer
	steer = clampf(steer + pull, -1.0, 1.0)
	var turn := _want_yaw(along, across, lean_now, grip_share, on_ground)
	steer = held
	var tilt := _want_lean(along, grip_share) if two_wheeled else 0.0

	var h := delta / STEPS
	for part in STEPS:
		_part(h, up, ground, push, turn, tilt)
	down = 0
	for i in count:
		down += int(load[i] > 0.0)
	_turn_wheels(-basis.z, push, delta)
	basis = basis.orthonormalized()


func _part(h: float, up: Vector3, ground: Vector3, push: float, turn: float, tilt: float) -> void:
	var top := basis.y
	var nose := -basis.z
	var right := basis.x
	var arm_com := basis * _com
	var force := Vector3.ZERO
	var torque := Vector3.ZERO
	var flying := true
	# A bike tips over the line where it touches, so tipping does not drag its tyres sideways.
	var turning := spin - nose * spin.dot(nose) if two_wheeled else spin

	# Springs and dampers.
	for i in count:
		var contact := contacts[i]
		var foot := Vector3(_wheel(i).x, 0, _wheel(i).z)
		var hang := basis * foot
		var facing := top.dot(contact.normal)
		load[i] = 0.0
		if not contact.hit or facing < 0.3:
			squash[i] = 0.0
			_arms[i] = Vector3.ZERO
			continue
		var rise := (contact.at - moved - hang).dot(contact.normal) / facing
		var squeeze := rise + droop[i]
		squash[i] = maxf(0.0, squeeze)
		var arm := hang + top * rise - arm_com
		_arms[i] = arm
		if squeeze <= 0.0:
			continue
		flying = false
		var end := _end(i)
		var closing := -(velocity + turning.cross(arm)).dot(contact.normal) / facing
		var stiff: float = profile["spring"][end]
		var hold := stiff * squeeze + closing * float(profile["damper_bump" if closing > 0.0 else "damper_rebound"][end])
		if squeeze > travel[i]:
			hold += stiff * BUMP_STOP * (squeeze - travel[i])
		load[i] = clampf(hold, 0.0, _mass * GRAVITY * 3.0)
	if not two_wheeled:
		# Anti-roll bars carry load from the higher wheel of a pair to the lower.
		for end in 2:
			var a := end * 2
			if load[a] > 0.0 and load[a + 1] > 0.0:
				var twist := float(profile["anti_roll"][end]) * (squash[a] - squash[a + 1])
				twist = clampf(twist, -load[a], load[a + 1])
				load[a] += twist
				load[a + 1] -= twist
	var carried := 0.0
	for i in count:
		if load[i] > 0.0:
			var hold := contacts[i].normal * load[i]
			carried += load[i]
			force += hold
			torque += _arms[i].cross(hold)

	force -= up * _mass * GRAVITY * (_fall(up) if flying else 1.0)
	if not flying:
		force += up.slide(ground) * _mass * (GRAVITY - SLOPE_PULL)
		if boosting:
			var gain := clampf((float(profile["boost_top"]) - velocity.dot(nose)) / 3.0, 0.0, 1.0)
			force += nose.slide(ground).normalized() * _mass * float(profile["boost_pull"]) * gain * _mean(_grip) / float(profile["grip"]["asphalt"])
	force -= velocity * velocity.length() * float(profile["drag"]) * _mass

	# Tyres. They work on the speed the other forces are about to give the body, so a parked
	# vehicle holds still on a slope.
	var soon := velocity + force / _mass * h
	var slipping := 0.0
	for i in count:
		if load[i] <= 0.0:
			continue
		var normal := contacts[i].normal
		var end := _end(i)
		var way := nose.rotated(top, -steer_angle) if end == 0 else nose
		way = way.slide(normal).normalized()
		var side := way.cross(normal)
		var here := soon + turning.cross(_arms[i])
		var forward := here.dot(way)
		var sideways := here.dot(side)
		var share := _mass * load[i] / carried
		var limit := _grip[i] * load[i]
		var pull := _pull(end, forward, share, push, h)
		var held_back := clampf(pull, -limit, limit)
		slipping = maxf(slipping, clampf(absf(pull) / maxf(limit, 1.0) - 1.0, 0.0, 1.0))
		# Cornering grip grows with the slip angle, peaks, then fades to a slide.
		var angle := atan2(absf(sideways), maxf(absf(forward), 2.5)) / float(profile["slip_peak"])
		var bite := angle * (2.0 - angle) if angle < 1.0 else lerpf(1.0, 0.80, clampf((angle - 1.0) / 2.5, 0.0, 1.0))
		var hold := limit * (lerpf(1.0, float(profile["drift_grip"]), drift) if end == 1 else 1.0)
		var left := sqrt(maxf(hold * hold - held_back * held_back * 0.55, hold * hold * 0.12))
		var corner := minf(minf(hold * bite, left), share * absf(sideways) / h * 0.6) * -signf(sideways)
		var push_way := way * held_back
		var push_side := side * corner
		force += push_way + push_side
		# Links in the suspension take part of these pushes, so the springs see less of them.
		torque += (_arms[i] + top * float(profile["anti_pitch"])).cross(push_way) + (_arms[i] + top * float(profile["roll_centre"])).cross(push_side)
	skid = lerpf(skid, slipping, minf(1.0, h * 12.0))

	# Steering help, balance and standing upright.
	var firm := clampf(carried / (_mass * GRAVITY), 0.0, 1.0)
	var yaw_in := _inertia.y
	# A leaning bike turns about the way up, which is no longer its own.
	var swing := -turn * (up.dot(top) if two_wheeled else 1.0)
	torque += top * yaw_in * (swing - spin.dot(top)) * float(profile["yaw_aid"]) * firm
	if two_wheeled:
		torque = _balance(torque, flying, up, ground, tilt, turn)
	else:
		var upright := up if flying else ground
		var tipped := top.angle_to(upright)
		var ease := tipped if flying else maxf(0.0, tipped - 0.40) * 6.0
		if ease > 0.001:
			var axis := top.cross(upright)
			axis = axis.normalized() if axis.length() > 0.001 else nose
			torque += basis * (_inertia * (basis.inverse() * (axis * ease * float(profile["air_level"]) - spin.slide(top) * 1.1)))

	velocity += force / _mass * h
	spin += basis * ((basis.inverse() * torque) / _inertia) * h
	spin = spin.limit_length(MAX_SPIN)
	spin *= 1.0 - h * 0.25

	# The body turns about its centre of mass; a bike rolls about the line where it touches.
	moved += velocity * h
	var rolling := nose * spin.dot(nose) if two_wheeled and not flying else Vector3.ZERO
	var about := _turned(basis, spin - rolling, h)
	moved -= about * _com - arm_com
	basis = _turned(about, rolling, h)


static func _turned(from: Basis, rate: Vector3, h: float) -> Basis:
	var angle := rate.length() * h
	return from if angle < 0.0000001 else Basis(rate.normalized(), angle) * from


## Drive and brakes at one wheel, in newtons along the way it rolls.
func _pull(end: int, forward: float, share: float, push: float, h: float) -> float:
	var each := count * 0.5
	var rear: float = profile["drive_rear"]
	var drive := push * (rear if end == 1 else 1.0 - rear) / each
	# Traction control: the driver feathers it rather than spinning the wheels for ever.
	if reversing:
		drive = -4.5 * share * clampf((float(profile["reverse_speed"]) + forward) * 2.0, 0.0, 1.0) * brake
	var stop := 0.0
	if held:
		stop = _mass * GRAVITY
	elif not reversing:
		var ahead: float = profile["brake_front"]
		stop = maxf(brake, throttle if forward < -0.5 else 0.0) * float(profile["brake"]) * (ahead if end == 0 else 1.0 - ahead) / each
	if handbrake and end == 1:
		# On the throttle a slide keeps most of its speed; off it, the locked wheels drag.
		stop = maxf(stop, _mass * lerpf(4.2, 2.4, throttle * absf(steer)) / each)
	var soft: float = float(profile["soft_drag"]) * _soft()
	stop += share * (float(profile["rolling"]) + soft * absf(forward) + (0.7 + 0.03 * absf(forward) if throttle < 0.05 and not reversing else 0.0))
	return drive - clampf(share * forward / h * 0.9, -stop, stop)


func _soft() -> float:
	return Profiles.DRAG_OF[surface]


## The handbrake breaks the back loose. Grip comes back over a second or so. Enough torque does
## the same to a car built for it.
func _loosen(along: float, across: float, on_ground: bool, delta: float) -> void:
	if not on_ground:
		return
	var want := 1.0 if handbrake and absf(along) > 4.0 else 0.0
	var power: float = profile["power_slide"]
	if power > 0.0 and throttle > 0.8 and along > 6.0:
		want = maxf(want, power * smoothstep(0.75, 1.0, absf(steer)) * (1.0 - smoothstep(17.0, 24.0, along)))
	# Slowly while it still slides, so the grip does not come back with a snap, then quickly.
	var out: Array = profile["drift_out"]
	var back := lerpf(out[1], out[0], smoothstep(1.0, 4.5, absf(across)))
	drift = move_toward(drift, want, delta * (float(profile["drift_in"]) if want > drift else back))


## Pulling the handbrake with the wheel turned throws the tail out at once.
func _kick_out(along: float, on_ground: bool, delta: float) -> void:
	_kick_left = maxf(0.0, _kick_left - delta)
	if handbrake and not _pulled:
		_kick_left = KICK_TIME
	_pulled = handbrake
	if handbrake and _kick_left > 0.0 and absf(steer) > 0.35 and on_ground and along > 7.0:
		_kick_left = 0.0
		spin -= basis.y * signf(steer) * float(profile["drift_kick"])


# Steering

## How fast the driver means the nose to swing, to the right. Slow, the wheels set the turn; fast,
## grip does, so full lock is always just about usable. Also points the front wheels.
func _want_yaw(along: float, across: float, lean_now: float, grip_share: float, on_ground: bool) -> float:
	var pace := absf(along)
	var lock := tan(float(profile["lock"]))
	if two_wheeled:
		# Near a standstill the bars set the turn. Faster, it turns as hard as its lean holds, and
		# starts on the turn that is asked for before the lean is all there.
		var ahead := signf(along) if pace > 0.5 else 1.0
		var by_lean := GRAVITY * tan(lerpf(lean_now, _want_lean(along, grip_share), TURN_IN)) / maxf(pace, 2.0)
		var by_bars := steer * pace / _base * lock * 0.55 * ahead
		var turn := lerpf(by_bars, by_lean, smoothstep(2.5, 6.5, pace) if along > 0.0 else 0.0)
		# The bars always point the way it is steered, in reverse too.
		var path := atan(_base * turn / maxf(pace, 2.0)) * ahead if pace > 1.5 else steer * float(profile["lock"]) * 0.6
		steer_angle = clampf(path + drift * atan2(across, maxf(pace, 3.0)) * 0.7, -float(profile["lock"]), float(profile["lock"]))
		if drift > 0.0 and along > 3.0:
			turn *= 1.0 + 0.4 * drift
			# It has no second front wheel to save it, so the rider catches it sooner.
			turn += _catch(turn, across, along) + atan2(across, along) * drift * 2.2
		return turn
	var by_wheels := pace / _base * lock
	var by_grip := float(profile["turn"]) * grip_share / maxf(pace, 1.0)
	var want := steer * minf(by_wheels, by_grip) * signf(along)
	var slide := atan2(across, maxf(pace, 3.0)) if along > 0.0 else 0.0
	var bend := atan(steer * minf(lock, _base * by_grip / maxf(pace, 1.0)))
	# Past walking pace the tyres need a slip angle to bite, and a slide needs opposite lock.
	bend += steer * float(profile["slip_peak"]) * 0.55 * smoothstep(5.0, 14.0, pace) + slide * drift * 0.8
	steer_angle = clampf(bend, -float(profile["lock"]), float(profile["lock"]))
	if drift > 0.0 and along > 3.0 and on_ground:
		want *= 1.0 + 1.1 * drift
		want += _catch(want, across, along)
	return want


## The body slides at an angle to its nose. The front wheels pull the nose back towards the way it
## is really going, more so when steered into the slide, so it can be held and caught.
func _catch(want: float, across: float, along: float) -> float:
	var angle := atan2(across, along)
	var ease := 0.0
	if want * angle < 0.0:
		var most: float = profile["drift_angle"]
		ease = -want * smoothstep(most * 0.55, most, absf(angle))
	return ease + angle * drift * (CATCH + (float(profile["counter"]) * absf(steer) if steer * angle > 0.0 else 0.0))


## The lean from upright that a two-wheeler's rider goes for, to the right.
func _want_lean(along: float, grip_share: float) -> float:
	if not ridden and absf(along) < 1.0:
		return -BACK_LEAN
	if along <= 0.0:
		return 0.0  # Walked backwards, it stays upright.
	var most := minf(float(profile["lean"]), atan(float(profile["turn"]) * grip_share / GRAVITY * 1.12))
	var by_bars := atan(along * along / _base * tan(float(profile["lock"])) * 0.55 / GRAVITY)
	return steer * minf(most, by_bars) * (1.0 - 0.35 * drift)


## The pull on a flying vehicle, as a share of gravity. A bike hangs a little at the top of a jump
## and then comes down with its whole weight.
func _fall(up: Vector3) -> float:
	var light: float = profile["air_gravity"]
	return lerpf(light, float(profile.get("air_drop", light)), smoothstep(1.0, -3.0, velocity.dot(up)))


## The rider and the turning wheels hold it up. Tyres and springs only pitch and yaw it.
func _balance(torque: Vector3, flying: bool, up: Vector3, ground: Vector3, tilt: float, turn: float) -> Vector3:
	var nose := -basis.z
	var right := basis.x
	torque = torque.slide(nose)
	var now := -asin(clampf(right.dot(up), -1.0, 1.0))
	var goal := tilt * (0.45 if flying else 1.0)
	if not flying:
		# How far the ground itself tips to the right, across the bike.
		var bank := asin(clampf(ground.dot(nose.cross(up).normalized()), -1.0, 1.0))
		goal = clampf(goal, bank - EDGE, bank + EDGE)
	torque += nose * _inertia.z * ((goal - now) * 150.0 - spin.dot(nose) * 21.0)
	if flying:
		# In the air the nose follows the jump over, then meets the slope it will land on. The rider
		# shifts back and forth: throttle lifts the nose, the brake drops it.
		var way := nose.slide(up).normalized()
		var arc := clampf(atan2(velocity.dot(up), maxf(velocity.dot(way), 4.0)) * 0.6, -0.45, 0.45)
		var slope := asin(clampf(-way.dot(landing), -0.6, 0.6)) + 0.05
		var aim := lerpf(slope, arc, smoothstep(LAND_SOON * 0.35, LAND_SOON, landing_in))
		aim += 0.14 * throttle - 0.26 * brake
		var pitch := asin(clampf(nose.dot(up), -1.0, 1.0))
		torque += right * _inertia.x * ((aim - pitch) * float(profile["air_level"]) * 7.0 - spin.dot(right) * 9.0)
	else:
		# A wheelie is held short of going over, and so is the opposite.
		var pitch := asin(clampf(nose.dot(ground), -1.0, 1.0))
		var over := pitch - clampf(pitch, -0.22, 0.36)
		var rate := spin.dot(right) + turn * up.dot(right)
		torque += right * _inertia.x * (-over * 90.0 - rate * (9.0 if over != 0.0 else float(profile.get("pitch_calm", 0.6))))
	return torque


# Ground

func _settle_kerbs(delta: float) -> void:
	for i in count:
		var contact := contacts[i]
		_sink[i] = 0.0
		if contact.hit:
			var over := contact.height + droop[i] - squash[i] - KERB_RATE * delta
			if over > 0.0:
				_sink[i] = over
				contact.at -= contact.normal * over


func _read_surface() -> void:
	var most := 0
	for kind in Profiles.SURFACES:
		var seen := 0
		for i in count:
			if contacts[i].hit and contacts[i].surface == kind:
				seen += 1
				_grip[i] = float(profile["grip"][kind]) * _tire(i)
		if seen > most:
			most = seen
			surface = kind
	for i in count:
		if not contacts[i].hit:
			_grip[i] = float(profile["grip"][surface]) * _tire(i)


func _tire(i: int) -> float:
	return tire_grip[i] if i < tire_grip.size() else 1.0


## How much a rough surface lifts a wheel here. The same place always gives the same bump.
static func bump_at(kind: String, x: float, z: float) -> float:
	var rough: float = Profiles.ROUGH_OF[kind]
	if rough == 0.0:
		return 0.0
	return rough * (sin(x * 1.31 + z * 0.47) + 0.7 * sin(z * 2.17 - x * 0.83) + 0.45 * sin(x * 3.9 + z * 3.1))


func _turn_wheels(nose: Vector3, push: float, delta: float) -> void:
	var forward := velocity.dot(nose)
	for i in count:
		var end := _end(i)
		var want := forward / _wheel(i).y
		if end == 1 and handbrake:
			want = 0.0
		elif push > 0.0 and (end == 1 or float(profile["drive_rear"]) < 1.0):
			# Lit up under power, or free in the air.
			want *= 1.0 + skid * 1.2 + (0.35 if load[i] <= 0.0 else 0.0)
			want += skid * 9.0 + drift * throttle * 14.0 * float(end)
		wheel_spin[i] = lerpf(wheel_spin[i], want, 1.0 - exp(-delta * (18.0 if load[i] > 0.0 else 3.0)))


static func _mean(list: Array[float]) -> float:
	var sum := 0.0
	for value in list:
		sum += value
	return sum / list.size()
