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
const FORKED := 190.0  # and here they are side by side.
const APART := 4.5  # Each from the line between them.
const COVER := 13.0  # Earth over the middle of the bore, at the least.
const LEAST_COVER := 5.5  # Close to a station, where the land may fall away. The bore's top is at 3.65.

# How fast: every ride is short, so a far stop has a faster pod.
const BASE_TIME := 7.0
const TIME_PER_KM := 1.0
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
	var bend := _heading(points, share + 1.5) - _heading(points, share - 2.5)
	var side := Vector3.UP.cross(here).normalized()
	# The outside of a bend goes up.
	return Transform3D(Basis(side, here.cross(side), here).rotated(here, clampf(bend.dot(side) * -1.6, -0.45, 0.45)), spot)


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
	var flat := _bends(Vector2(from.x, from.z), Vector2(hub.basis.z.x, hub.basis.z.z).normalized(), Vector2(to.x, to.z), -Vector2(stop.basis.z.x, stop.basis.z.z).normalized())
	flat = _evenly(flat, STEP)
	flat = _evenly(_smoothed(flat, STRAIGHT * 0.5), STEP)
	var highs: PackedFloat64Array
	# As softly rounded as the land has room for.
	for soft: int in [3, 2, 1]:
		highs = _depths(flat, from.y, to.y, soft)
		if _cover(flat, highs) >= LEAST_COVER:
			break
	var way := {}
	for side: float in [1.0, -1.0]:
		var points := PackedVector3Array()
		for k in flat.size():
			var ahead := (flat[mini(k + 1, flat.size() - 1)] - flat[maxi(k - 1, 0)]).normalized()
			var near := minf(k, flat.size() - 1 - k) * STEP
			var off := side * APART * smoothstep(FORK, FORKED, near)
			points.append(Vector3(flat[k].x - ahead.y * off, highs[k], flat[k].y + ahead.x * off))
		way["out" if side > 0.0 else "back"] = points
	way["long"] = _length3(way["out"])
	return way


static func _length3(points: PackedVector3Array) -> float:
	var sum := 0.0
	for k in points.size() - 1:
		sum += points[k].distance_to(points[k + 1])
	return sum


# Straight out of the one bay, round a wide bend, across, round another and straight into the
# other: the shortest of the four ways to do that.
static func _bends(from: Vector2, out: Vector2, to: Vector2, into: Vector2) -> PackedVector2Array:
	var a := from + out * STRAIGHT
	var b := to - into * STRAIGHT
	var best := PackedVector2Array()
	var least := INF
	var radius := clampf(a.distance_to(b) * 0.14, 60.0, 420.0)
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


# Each point goes to the middle of those round it. Near an end there are fewer of them.
static func _smoothed(points: PackedVector2Array, reach: float) -> PackedVector2Array:
	var most := roundi(reach / STEP)
	var found := PackedVector2Array()
	for k in points.size():
		var wide := mini(most, mini(k, points.size() - 1 - k))
		var sum := Vector2.ZERO
		for n in range(-wide, wide + 1):
			sum += points[k + n]
		found.append(sum / (wide * 2 + 1))
	return found


static func _cover(flat: PackedVector2Array, highs: PackedFloat64Array) -> float:
	var least := INF
	for k in flat.size():
		least = minf(least, Places.height_at(flat[k].x, flat[k].y) - highs[k])
	return least


# How high it runs: as even a slope as the land over it allows, and level behind both bays. The ups
# and downs are rounded over `soft` steps to either side, twice.
static func _depths(flat: PackedVector2Array, from: float, to: float, soft: int) -> PackedFloat64Array:
	var last := flat.size() - 1
	var level := floori(Sites.TUNNEL / STEP) + soft * 2
	var most := PackedFloat64Array()
	for k in last + 1:
		most.append(INF if k <= level or k >= last - level else Places.height_at(flat[k].x, flat[k].y) - lerpf(LEAST_COVER, COVER, clampf((minf(k, last - k) - level) / 12.0, 0.0, 1.0)))
	# The gentlest slope that stays under the land from both ends.
	var steep := 0.1
	while steep < 1.5:
		var fits := true
		for k in range(level, last - level + 1):
			var low := maxf(from - (k - level) * STEP * steep, to - (last - level - k) * STEP * steep)
			if low > most[k]:
				fits = false
				break
		if fits:
			break
		steep += 0.05
	var highs := PackedFloat64Array()
	for k in last + 1:
		var part := clampf(float(k - level) / (last - level * 2), 0.0, 1.0)
		highs.append(minf(lerpf(from, to, part), most[k]))
	for k in range(level + 1, last - level):
		highs[k] = minf(highs[k], highs[k - 1] + STEP * steep)
	for k in range(last - level - 1, level, -1):
		highs[k] = minf(highs[k], highs[k + 1] + STEP * steep)
	# Rounded off, and still level where the bays are.
	for turn in 2:
		var found := PackedFloat64Array()
		for k in last + 1:
			var sum := 0.0
			for n in range(-soft, soft + 1):
				sum += highs[clampi(k + n, 0, last)]
			found.append(sum / (soft * 2 + 1))
		highs = found
	return highs
