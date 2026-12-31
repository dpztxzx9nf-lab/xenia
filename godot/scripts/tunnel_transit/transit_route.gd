extends RefCounted
## The real way that a pod goes, from its bay in the Vault Hub to its bay at the stop: a bored
## tunnel under the land with nothing left out. Every stop has two of them side by side, one for
## each direction, which part a little way behind either bay. The game, the server and the tests
## work it out from the same numbers, so a pod is in the same place for everybody.
##
## A way is a row of points every STEP metres in world metres. `at` gives the pod's place on it by
## how many metres it has come, and `gone` how many that is after so many seconds.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const STEP := 8.0
const STRAIGHT := 104.0  # Behind either bay, before the first bend. More than the part that is always there.
const FORK := 72.0  # From here the two tunnels part,
const FORKED := 300.0  # and here they are side by side.
const APART := 4.5  # Each from the line between them.
const COVER := 13.0  # Earth over the middle of the bore, at the least.
const EASE_IN := 0.05  # The share of the way over which it turns into a bend, to either side.
const LEAN := 6.4  # Radians for each radian that the way turns in one step,
const LEAN_MOST := 0.42
const LEAN_OVER := 6  # and over how many steps to either side that is evened out.
const MOMENTS := 300  # In so many steps of a ride its height is worked out.
const ROOM := 0.6  # Rounding the line off may bring it this much closer to the land.
const LEAST_COVER := 5.5  # Close to a station, where the land may fall away. The bore's top is at 3.65.

# How fast: every ride is short, so a far stop has a faster pod.
const BASE_TIME := 7.0
const TIME_PER_KM := 0.9
const SPEED_UP := 0.42  # The share of a ride for gathering speed, and again for losing it.

static var _ways: Dictionary[int, Dictionary] = {}
static var _lock := Mutex.new()


## Metres from bay to bay.
static func length_of(i: int) -> float:
	return way_of(i)["long"]


## Seconds from bay to bay.
static func time_of(i: int) -> float:
	return BASE_TIME + TIME_PER_KM * length_of(i) / 1000.0


## The most that its pod does, in metres a second.
static func top_speed(i: int) -> float:
	return length_of(i) / (time_of(i) * (1.0 - SPEED_UP))


## How many metres a pod has come after so many seconds.
static func gone(i: int, age: float) -> float:
	var long := length_of(i)
	var part := clampf(age / time_of(i), 0.0, 1.0)
	return long * (_ease(part) if part <= 0.5 else 1.0 - _ease(1.0 - part))


# The share of the way after a share of the time, up to the middle. The speed rises along a
# smooth curve, so nobody is thrown about at either end.
static func _ease(part: float) -> float:
	var u := minf(part / SPEED_UP, 1.0)
	return (SPEED_UP * (u * u * u - u * u * u * u * 0.5) + maxf(part - SPEED_UP, 0.0)) / (1.0 - SPEED_UP)


## How hard it speeds up just then, from -1 at its hardest braking to 1.
static func pull_at(i: int, age: float) -> float:
	var part := clampf(age / time_of(i), 0.0, 1.0)
	var u := minf(minf(part, 1.0 - part) / SPEED_UP, 1.0)
	return 4.0 * u * (1.0 - u) * (1.0 if part < 0.5 else -1.0)


static func speed_at(i: int, age: float) -> float:
	return (gone(i, age + 0.02) - gone(i, age - 0.02)) / 0.04


## Where a pod is that has come this far, in world metres: the middle of its floor, leaning into the
## bends. `out` is the way that leads away from the hub, and +z does so on both of them.
static func at(i: int, out: bool, metres: float) -> Transform3D:
	var way := way_of(i)
	# Both are kept from the hub on, so that they lie side by side.
	var points: PackedVector3Array = way["out" if out else "back"]
	var last := points.size() - 1
	var share: float = clampf(metres / float(way["long"]), 0.0, 1.0) * last
	if not out:
		share = last - share
	var k := clampi(floori(share), 0, last - 1)
	# It goes on straight beyond either end.
	var behind := points[k - 1] if k > 0 else points[0] * 2.0 - points[1]
	var beyond := points[k + 2] if k + 2 <= last else points[last] * 2.0 - points[last - 1]
	var spot := points[k].cubic_interpolate(points[k + 1], behind, beyond, share - k)
	var here := _heading(points, share - 0.5)
	var side := Vector3.UP.cross(here).normalized()
	var leans: PackedFloat32Array = way["leans"]
	return Transform3D(Basis(side, here.cross(side), here).rotated(here, lerpf(leans[k], leans[k + 1], share - k)), spot)


# The way at the middle of a piece, and between two of them.
static func _heading(points: PackedVector3Array, share: float) -> Vector3:
	var last := points.size() - 2
	var k := clampi(floori(share), 0, last)
	var n := mini(k + 1, last)
	return (points[k + 1] - points[k]).lerp(points[n + 1] - points[n], clampf(share - k, 0.0, 1.0)).normalized()


## {out, back: its points from the hub on, long: metres in all}.
static func way_of(i: int) -> Dictionary:
	_lock.lock()
	var way: Dictionary = _ways.get(i, {})
	_lock.unlock()
	if way.is_empty():
		way = _survey(i)
		_lock.lock()
		_ways[i] = way
		_lock.unlock()
	return way


static func _survey(i: int) -> Dictionary:
	# From the middle of the one pod to the middle of the other, both at rest.
	var hub := Sites.bay_of(i, true)
	var stop := Sites.bay_of(i, false)
	var from := hub * Vector3(0, 0, Sites.POD)
	var to := stop * Vector3(0, 0, Sites.POD)
	var straight := maxf(STRAIGHT, _lead(from, to) + Sites.TUNNEL)
	var flat := _bends(straight, Vector2(from.x, from.z), Vector2(hub.basis.z.x, hub.basis.z.z).normalized(), Vector2(to.x, to.z), -Vector2(stop.basis.z.x, stop.basis.z.z).normalized())
	flat = _evenly(flat, STEP)
	for turn in 2:
		flat = _evenly(_smoothed(flat, _lead(from, to) * 0.5), STEP)
	var highs := _depths(flat, from.y, to.y)
	var way := {"leans": _leans(flat)}
	var forked := minf(FORKED, flat.size() * STEP * 0.4)
	for side: float in [1.0, -1.0]:
		var points := PackedVector3Array()
		for k in flat.size():
			var ahead := (flat[mini(k + 1, flat.size() - 1)] - flat[maxi(k - 1, 0)]).normalized()
			var near := minf(k, flat.size() - 1 - k) * STEP
			var off := side * APART * smoothstep(FORK, forked, near)
			points.append(Vector3(flat[k].x - ahead.y * off, highs[k], flat[k].y + ahead.x * off))
		way["out" if side > 0.0 else "back"] = points
	way["long"] = _length3(way["out"])
	return way


# How far it leans over at each point, in radians: the outside of a bend goes up. It leans into a bend
# as slowly as into a turn on a bicycle, and takes no notice of where the two tunnels part.
static func _leans(flat: PackedVector2Array) -> PackedFloat32Array:
	var last := flat.size() - 1
	var leans := PackedFloat32Array()
	for k in last + 1:
		var turn := (flat[k] - flat[maxi(k - 1, 0)]).angle_to(flat[mini(k + 1, last)] - flat[k]) if k > 0 and k < last else 0.0
		leans.append(tanh(turn * LEAN / LEAN_MOST) * LEAN_MOST)
	for time in 2:
		var evened := PackedFloat32Array()
		for k in last + 1:
			var wide := mini(LEAN_OVER, mini(k, last - k))
			var sum := 0.0
			for n in range(k - wide, k + wide + 1):
				sum += leans[n]
			evened.append(sum / (wide * 2 + 1))
		leans = evened
	return leans


static func _length3(points: PackedVector3Array) -> float:
	var sum := 0.0
	for k in points.size() - 1:
		sum += points[k].distance_to(points[k + 1])
	return sum


# Over so many metres it turns into a bend and out of it. The longer the way the faster the pod.
static func _lead(from: Vector3, to: Vector3) -> float:
	return clampf(from.distance_to(to) * EASE_IN, 48.0, 280.0)


# Straight out of the one bay, round a wide bend, across, round another and straight into the
# other: the shortest of the four ways to do that.
static func _bends(straight: float, from: Vector2, out: Vector2, to: Vector2, into: Vector2) -> PackedVector2Array:
	var a := from + out * straight
	var b := to - into * straight
	var best := PackedVector2Array()
	var least := INF
	var radius := clampf(a.distance_to(b) * 0.2, 60.0, 760.0)
	for one: float in [-1.0, 1.0]:
		for two: float in [-1.0, 1.0]:
			var c := a + Vector2(-out.y, out.x) * one * radius
			var d := b + Vector2(-into.y, into.x) * two * radius
			var gap := d - c
			var turn := gap.angle()
			if one != two:
				if gap.length() < radius * 2.02:
					continue
				turn += one * asin(2.0 * radius / gap.length())
			var line := Vector2.from_angle(turn)
			var first := fposmod(one * out.angle_to(line), TAU)
			var second := fposmod(two * line.angle_to(into), TAU)
			var sum := (first + second) * radius + gap.length()
			if sum >= least:
				continue
			least = sum
			best = PackedVector2Array([from])
			for k in 65:
				best.append(c + (a - c).rotated(one * first * k / 64.0))
			var start := d - Vector2(-line.y, line.x) * two * radius
			for k in 65:
				best.append(d + (start - d).rotated(two * second * k / 64.0))
			best.append(to)
	return best


static func _evenly(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var sum := 0.0
	for k in points.size() - 1:
		sum += points[k].distance_to(points[k + 1])
	var count := roundi(sum / step)
	var each := sum / count
	var found := PackedVector2Array([points[0]])
	var k := 0
	var before := 0.0
	for n in range(1, count):
		var goal := n * each
		while k < points.size() - 2 and before + points[k].distance_to(points[k + 1]) < goal:
			before += points[k].distance_to(points[k + 1])
			k += 1
		found.append(points[k].move_toward(points[k + 1], goal - before))
	found.append(points[-1])
	return found


# Each point goes to the middle of those round it. Both ends lie on a straight that goes on beyond them.
static func _smoothed(points: PackedVector2Array, reach: float) -> PackedVector2Array:
	var wide := maxi(roundi(reach / STEP), 1)
	var last := points.size() - 1
	var found := PackedVector2Array()
	for k in last + 1:
		var sum := Vector2.ZERO
		for n in range(k - wide, k + wide + 1):
			sum += points[0] * 2.0 - points[-n] if n < 0 else points[last] * 2.0 - points[last * 2 - n] if n > last else points[n]
		found.append(sum / (wide * 2 + 1))
	return found


# How high it runs: along an even slope where the land over it allows that, and level behind both bays.
# A hollow that is nothing on foot would throw everybody about at full speed, so it goes under it in a
# long curve that begins well before. For that it is worked out in steps which are the longer the
# faster the pod is there, so that it tips up and down at the same pace everywhere.
static func _depths(flat: PackedVector2Array, from: float, to: float) -> PackedFloat64Array:
	var last := flat.size() - 1
	var share := _strides()
	var most := PackedFloat64Array()
	var level := Sites.TUNNEL / STEP / last  # The share of the way behind either bay.
	for n in MOMENTS + 1:
		var k := share[n] * last
		var near := minf(k, last - k) * STEP
		if near <= Sites.TUNNEL:
			most.append(from if n < MOMENTS / 2 else to)
			continue
		# The lowest of all that lies between the steps before and after.
		var low := INF
		for spot in range(floori(share[n - 1] * last), ceili(share[n + 1] * last) + 1):
			low = minf(low, Places.height_at(flat[spot].x, flat[spot].y))
		low -= lerpf(LEAST_COVER, COVER, smoothstep(Sites.TUNNEL, 160.0, near))
		most.append(minf(low - ROOM, lerpf(from, to, clampf((share[n] - level) / (1.0 - level * 2.0), 0.0, 1.0))))
	# The softest curve that is under the land and still level behind both bays.
	var highs: PackedFloat64Array
	var soft := 0.00002
	while soft < 0.2:
		var bend := soft * (absf(from - to) + 40.0)
		highs = _over(_under(most, bend), bend * 2.0)
		var early := true
		for n in MOMENTS + 1:
			if minf(share[n], 1.0 - share[n]) * last * STEP <= Sites.TUNNEL and highs[n] < (from if n < MOMENTS / 2 else to) - 0.02:
				early = false
				break
		if early:
			break
		soft *= 1.25
	for turn in 2:
		var sums := PackedFloat64Array([0.0])
		for high in highs:
			sums.append(sums[-1] + high)
		for n in MOMENTS + 1:
			var half := mini(MOMENTS / 100, mini(n, MOMENTS - n))
			highs[n] = (sums[n + half + 1] - sums[n - half]) / (half * 2 + 1)
	var found := PackedFloat64Array()
	var n := 0
	for k in last + 1:
		while n < MOMENTS - 1 and share[n + 1] * last < k:
			n += 1
		found.append(lerpf(highs[n], highs[n + 1], clampf((float(k) / last - share[n]) / (share[n + 1] - share[n]), 0.0, 1.0)))
	return found


# The share of the way at each of those steps.
static func _strides() -> PackedFloat64Array:
	var sums := PackedFloat64Array([0.0])
	var shares := PackedFloat64Array([0.0])
	for n in range(1, 1001):
		var part := n / 1000.0
		var gone_to := _ease(part) if part <= 0.5 else 1.0 - _ease(1.0 - part)
		var pace := (gone_to - shares[-1]) * 1000.0
		sums.append(sums[-1] + (gone_to - shares[-1]) / sqrt(maxf(pace, 0.02)))
		shares.append(gone_to)
	var found := PackedFloat64Array()
	var k := 0
	for n in MOMENTS + 1:
		var goal := sums[-1] * n / MOMENTS
		while k < 999 and sums[k + 1] < goal:
			k += 1
		found.append(lerpf(shares[k], shares[k + 1], clampf((goal - sums[k]) / (sums[k + 1] - sums[k]), 0.0, 1.0)))
	return found


# The highest line that is nowhere over `most` and never turns upward faster than `bend`.
static func _under(most: PackedFloat64Array, bend: float) -> PackedFloat64Array:
	var found := PackedFloat64Array()
	for n in most.size():
		var low := most[n]
		for k in most.size():
			low = minf(low, most[k] + bend * (n - k) * (n - k))
		found.append(low)
	return found


# The lowest line that is nowhere under `least` and never turns downward faster than `bend`. After
# `_under` with half as much it stays under what that was given, and has no corners at all.
static func _over(least: PackedFloat64Array, bend: float) -> PackedFloat64Array:
	var found := PackedFloat64Array()
	for n in least.size():
		var high := least[n]
		for k in least.size():
			high = maxf(high, least[k] - bend * (n - k) * (n - k))
		found.append(high)
	return found
