extends RefCounted
class_name ReloadMotion
## Moves both hands, the gun and whatever is being loaded through a reload. Both views and the
## sounds read it, so a hand, the part it works and the noise that makes always agree.
##
## A plan (see reload_plans.gd) is a short list of places for each hand. A place is a fitted grip
## on a part of the gun, or a spot in front of the eye. The hand runs through them on one smooth
## curve, except where it must go dead straight, as a magazine does inside its well. What is being
## loaded is held by the hand, never the other way round.
##
## Everything here is in metres in the gun's own space, X along the barrel, Y up and Z to its right.

const Grips := preload("res://scripts/hand_grips.gd")

# A hand gets to a place on the curve, or straight ("line"), or straight and speeding up into a
# stop ("hit").
const LINE_IN := 1.0  # How fast a straight run starts, as a share of its average speed.
const HIT_IN := 0.30
const FALL := 9.8
## The trigger finger, laid along the frame while the gun is being loaded.
const OFF_TRIGGER: Array[float] = [0.47, -0.35, 0.0, 0.05, -0.15]
const FOLDED := 0.26  # The nearest a wrist comes to its shoulder.

## The fingers when they hold nothing, for a left hand. Mirrored for the right.
const FREE := {
	"open": [-0.05, 0.05, 0.0, 0.10, 0.05, 0.12, -0.05, 0.0, 0.20, 0.12, 0.10, 0.0, 0.0, 0.24, 0.14, 0.14, 0.03, 0.0, 0.28, 0.16, 0.20, 0.08, 0.0, 0.30, 0.18],
	"relaxed": [0.12, 0.10, 0.0, 0.22, 0.18, 0.34, -0.03, 0.0, 0.42, 0.26, 0.46, 0.0, 0.0, 0.52, 0.32, 0.56, 0.02, 0.0, 0.58, 0.36, 0.62, 0.06, 0.0, 0.60, 0.38],
}


## Where everything is at one moment.
class Moment:
	var eye := Transform3D.IDENTITY  # The gun as it is held up to the eye.
	var left := Transform3D.IDENTITY
	var left_fingers := PackedFloat32Array()
	var right := Transform3D.IDENTITY
	var right_fingers := PackedFloat32Array()
	var load := Transform3D.IDENTITY  # How far what is being loaded is from its seat.
	var load_shown := true
	var fresh := false  # It is the new one, and not the one that was in the gun.
	var spent := Transform3D.IDENTITY  # The old magazine, once it has been let go.
	var spent_shown := false
	var away := 0.0  # How far the left hand is down at the belt.
	var working := 0.0  # How far the right hand has left the grip.


class Grip:
	var at: Transform3D
	var fingers: PackedFloat32Array


static var _grips := {}


static func has_grip(kind: String, title: String) -> bool:
	return Grips.GRIPS.has(kind) and Grips.GRIPS[kind].has(title)


static func grip(kind: String, title: String) -> Grip:
	var key := kind + "/" + title
	if not _grips.has(key):
		var row: Array = Grips.GRIPS[kind][title]
		var made := Grip.new()
		made.at = Transform3D(Basis(Quaternion(row[0], row[1], row[2], row[3]).normalized()), Vector3(row[4], row[5], row[6]))
		made.fingers = PackedFloat32Array(row.slice(7))
		_grips[key] = made
	return _grips[key]


static func free_fingers(title: String, right := false) -> PackedFloat32Array:
	var made := PackedFloat32Array(FREE[title])
	if right:
		for f in 5:
			made[f * HandPose.PER + 1] *= -1.0
			made[f * HandPose.PER + 2] *= -1.0
	return made


## `rest_left` and `rest_right` are the hands as they hold the gun ready, `parts` is how far each
## moving part is from where it was modelled, and `share` how far the reload has come, 0 to 1.
## Seen from outside, `stand` is where the body really has the gun and `belt` where its pouch is,
## both measured the way the eye is: X right, Y up, Z back. `shoulder` is the left one, which that
## hand goes around.
static func at(steps: Dictionary, share: float, rest_left: Grip, rest_right: Grip, parts: Dictionary, stand: Variant = null, belt := Transform3D.IDENTITY, shoulder := Vector3.INF) -> Moment:
	var made := Moment.new()
	var kind: String = steps["kind"]
	made.eye = eye_place(steps, share)
	if stand != null:
		parts = parts.duplicate()
		parts["eye"] = (stand as Transform3D) * made.eye.affine_inverse()
		parts["belt"] = belt
		made.eye = stand
	var back := made.eye.affine_inverse()
	var held := _follow(steps, steps["left"], share, made.eye, kind, rest_left, parts, false)
	made.left = back * (held[0] as Transform3D if stand == null else _around(held[0], shoulder))
	made.left_fingers = held[1]
	made.away = held[3]
	var other := _follow(steps, steps["right"], share, made.eye, kind, rest_right, parts, true)
	made.right = back * (other[0] as Transform3D)
	made.working = other[4]
	made.right_fingers = _press(steps, _off_trigger(other[1], share, made.working), share)
	var seat := Transform3D(Basis.IDENTITY, steps["seat"])
	for wait: Array in steps["stay"]:
		if share >= float(wait[0]) and share < float(wait[1]):
			var fallen := inverse_lerp(float(wait[0]), float(wait[1]), share)
			made.load.origin = (wait[2] as Vector3).lerp(wait[3], fallen * fallen)
	for hold: Array in steps["hold"]:
		if share >= float(hold[0]) and share < float(hold[1]):
			made.load = (parts.get(steps["load_on"], Transform3D.IDENTITY) as Transform3D * seat).affine_inverse() * (made.right if hold.size() > 3 else made.left) * ((other if hold.size() > 3 else held)[2] as Transform3D).affine_inverse()
	for gone: Array in steps["gone"]:
		if share >= float(gone[0]) and share < float(gone[1]):
			made.load_shown = false
		if share >= float(gone[0]):
			made.fresh = true
	var dropped := float(steps["drop"])
	if dropped >= 0.0 and share >= dropped:
		_fall(made, steps, share, dropped, stand)
	return made


## A hand on its way past its own shoulder swings out in front of it, as an arm cannot fold up there.
static func _around(hand: Transform3D, shoulder: Vector3) -> Transform3D:
	var from := hand.origin - shoulder
	var near := 1.0 - (from.x * from.x + from.y * from.y) / (FOLDED * FOLDED)
	if near > 0.0:
		var short := FOLDED * near + from.z
		# Without a corner where it begins to give way.
		hand.origin.z -= 0.5 * (short + sqrt(short * short + 0.0009)) * smoothstep(0.0, 0.5, near)
	return hand


## The old magazine leaves the gun with a push and then only falls, however the gun moves on.
static func _fall(made: Moment, steps: Dictionary, share: float, dropped: float, stand: Variant) -> void:
	var time := (share - dropped) * float(steps["seconds"])
	var slid := float(steps["drop_slide"])  # Seconds it needs to clear the well.
	made.spent_shown = time < 0.75
	var way: Vector3 = steps["drop_way"]
	if time < slid:
		var u := time / slid
		made.spent.origin = way * u * u
		return
	var free := time - slid
	var out: Transform3D = Transform3D(Basis.IDENTITY, way) * (steps["drop_from"] as Transform3D)
	var from: Transform3D = eye_place(steps, dropped + slid / float(steps["seconds"])) if stand == null else stand
	var speed := (from.basis * way * 1.5 / slid if slid > 0.0 else Vector3.ZERO) + (steps["drop_toss"] as Vector3)
	var middle: Vector3 = steps["middle"]
	var turn := Basis.from_euler((steps["drop_spin"] as Vector3) * free)
	var start := from * out * Transform3D(turn, middle - turn * middle)
	start.origin += speed * free + Vector3.DOWN * FALL * 0.5 * free * free
	made.spent = made.eye.affine_inverse() * start


static func eye_place(steps: Dictionary, share: float) -> Transform3D:
	var held := held_up(steps, share)
	return Transform3D(Basis.from_euler(Vector3(held[1].x, PI * 0.5 + held[1].y, held[1].z)), held[0])


## The gun in front of the eye: its place, then its roll, turn and pitch.
static func held_up(steps: Dictionary, share: float) -> Array[Vector3]:
	var keys: Array = steps["gun"]
	var i := _segment(keys, share)
	if i < 0:
		return [keys[0][1], keys[0][2]]
	if i >= keys.size() - 1:
		return [keys[-1][1], keys[-1][2]]
	var u := inverse_lerp(float(keys[i][0]), float(keys[i + 1][0]), share)
	var made: Array[Vector3] = []
	for part in [1, 2]:
		made.append(_hermite(keys[i][part], keys[i + 1][part], _slope(keys, i, part), _slope(keys, i + 1, part), float(keys[i + 1][0]) - float(keys[i][0]), u))
	return made


static func _segment(keys: Array, share: float) -> int:
	if share <= float(keys[0][0]):
		return -1
	for i in range(1, keys.size()):
		if share < float(keys[i][0]):
			return i - 1
	return keys.size()


static func _slope(keys: Array, i: int, part: int) -> Vector3:
	if i == 0 or i == keys.size() - 1:
		return Vector3.ZERO
	return _through(keys[i][part] - keys[i - 1][part], keys[i + 1][part] - keys[i][part], float(keys[i][0]) - float(keys[i - 1][0]), float(keys[i + 1][0]) - float(keys[i][0]))


## The speed through a place, from the way there and the way on. Where it turns back it stops, so
## it never swings past a place that it was given.
static func _through(before: Vector3, after: Vector3, time_before: float, time_after: float) -> Vector3:
	var a := before / maxf(time_before, 0.0001)
	var b := after / maxf(time_after, 0.0001)
	var made := (a * time_after + b * time_before) / maxf(time_before + time_after, 0.0001)
	for k in 3:
		if a[k] * b[k] <= 0.0:
			made[k] = 0.0
		else:
			made[k] = signf(made[k]) * minf(absf(made[k]), 3.0 * minf(absf(a[k]), absf(b[k])))
	return made


static func _hermite(from: Vector3, to: Vector3, out: Vector3, into: Vector3, time: float, u: float) -> Vector3:
	var uu := u * u
	var uuu := uu * u
	return from * (2.0 * uuu - 3.0 * uu + 1.0) + to * (3.0 * uu - 2.0 * uuu) + out * time * (uuu - 2.0 * uu + u) + into * time * (uuu - uu)


## One place in front of the eye: where the wrist is, how the fingers are, how the hand lies on
## what it holds, whether that is at the belt, and whether it is off the gun.
static func _resolve(steps: Dictionary, key: Dictionary, eye: Transform3D, kind: String, rest: Grip, parts: Dictionary, right: bool) -> Array:
	var on: String = key["on"]
	if on == "rest":
		return [eye * rest.at, rest.fingers, Transform3D.IDENTITY, 0.0, 0.0]
	if on == "eye":
		var pose: String = key.get("pose", "")
		var spot: Transform3D = key["at"]
		if parts.has("eye"):
			spot = parts["belt"] if key.has("belt") else (parts["eye"] as Transform3D) * spot
		return [spot, grip(kind, pose).fingers if pose != "" else free_fingers(key.get("free", "relaxed"), right), Transform3D.IDENTITY, float(key.get("belt", 0.0)), 1.0]
	var taken := grip(kind, on)
	var fingers := taken.fingers
	var loose := float(key.get("open", 0.0))
	if loose > 0.0:
		fingers = HandPose.mix(fingers, free_fingers("open", right), loose)
	var place := Transform3D.IDENTITY
	if key.has("part"):
		place = parts.get(key["part"], Transform3D.IDENTITY)
	if key.get("load", false):
		var turn := Basis.from_euler(key.get("turn", Vector3.ZERO))
		var pin: Vector3 = steps["pin"]
		place = (parts.get(steps["load_on"], Transform3D.IDENTITY) as Transform3D) * Transform3D(turn, (steps["seat"] as Vector3) + (key.get("off", Vector3.ZERO) as Vector3) + pin - turn * pin)
	var wrist := place * taken.at
	wrist.origin += key.get("clear", Vector3.ZERO) as Vector3
	return [eye * wrist, fingers, taken.at, 0.0, 1.0]


static func _follow(steps: Dictionary, keys: Array, share: float, eye: Transform3D, kind: String, rest: Grip, parts: Dictionary, right: bool) -> Array:
	var i := -1
	for k in keys.size():
		if share >= float(keys[k]["t"]):
			i = k
	if i < 0 or keys.size() == 1:
		return _resolve(steps, keys[0], eye, kind, rest, parts, right)
	if i >= keys.size() - 1:
		return _resolve(steps, keys[-1], eye, kind, rest, parts, right)
	var from: Dictionary = keys[i]
	var to: Dictionary = keys[i + 1]
	var a := _resolve(steps, from, eye, kind, rest, parts, right)
	var b := _resolve(steps, to, eye, kind, rest, parts, right)
	var time := float(to["t"]) - float(from["t"])
	var u := clampf((share - float(from["t"])) / maxf(time, 0.0001), 0.0, 1.0)
	var soft := smoothstep(0.0, 1.0, u)
	var start: Transform3D = a[0]
	var end: Transform3D = b[0]
	var way: String = to.get("go", "")
	var place: Transform3D
	if way != "":
		var along := HIT_IN * u + (1.0 - HIT_IN) * u * u if way == "hit" else soft + LINE_IN * u * (1.0 - u) * (1.0 - u)
		place = start.interpolate_with(end, along)
	else:
		# Turns are followed as arrows from the start, so they run on smoothly through each place.
		var before := _resolve(steps, keys[i - 1], eye, kind, rest, parts, right)[0] as Transform3D if i > 0 else start
		var after := _resolve(steps, keys[i + 2], eye, kind, rest, parts, right)[0] as Transform3D if i + 2 < keys.size() else end
		var time_before := float(from["t"]) - float(keys[i - 1]["t"]) if i > 0 else time
		var time_after := float(keys[i + 2]["t"]) - float(to["t"]) if i + 2 < keys.size() else time
		var turned := _arrow(start, end)
		var out := Vector3.ZERO
		var out_turn := Vector3.ZERO
		var into := Vector3.ZERO
		var into_turn := Vector3.ZERO
		# It leaves at rest from wherever it was stopped dead.
		if i > 0 and not from.has("go") and not from.get("stop", false):
			out = _through(start.origin - before.origin, end.origin - start.origin, time_before, time)
			out_turn = _through(-_arrow(start, before), turned, time_before, time)
		if i + 2 < keys.size() and not to.get("stop", false):
			var next: String = keys[i + 2].get("go", "")
			if next == "":
				into = _through(end.origin - start.origin, after.origin - end.origin, time, time_after)
				into_turn = _through(turned, _arrow(start, after) - turned, time, time_after)
			else:
				into = (after.origin - end.origin) / maxf(time_after, 0.0001) * (HIT_IN if next == "hit" else LINE_IN)
		var at_place := _hermite(start.origin, end.origin, out, into, time, u)
		var lean := _hermite(Vector3.ZERO, turned, out_turn, into_turn, time, u)
		var angle := lean.length()
		var turn := Quaternion(lean / angle, angle) if angle > 0.00001 else Quaternion.IDENTITY
		place = Transform3D(Basis((turn * start.basis.get_rotation_quaternion()).normalized()), at_place)
	# Fingers open early on the way to something, and close late.
	var close := soft
	if from["on"] != "eye" and to["on"] != "eye" and float(to.get("open", 0.0)) < float(from.get("open", 0.0)):
		close = smoothstep(0.25, 1.0, u)
	elif float(to.get("open", 0.0)) > float(from.get("open", 0.0)):
		close = smoothstep(0.0, 0.6, u)
	var holds := (a[2] as Transform3D).interpolate_with(b[2], soft if way == "" else u)
	if from.get("load", false) and not to.get("load", false):
		holds = a[2]
	elif to.get("load", false) and not from.get("load", false):
		holds = b[2]
	return [place, HandPose.mix(a[1], b[1], close), holds, lerpf(a[3], b[3], soft), lerpf(a[4], b[4], soft)]


## The turn from one place to another, as an arrow along its axis as long as its angle.
static func _arrow(from: Transform3D, to: Transform3D) -> Vector3:
	var turn := to.basis.get_rotation_quaternion() * from.basis.get_rotation_quaternion().inverse()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	return turn.get_axis() * angle if angle > 0.0001 else Vector3.ZERO


static func _off_trigger(fingers: PackedFloat32Array, share: float, working: float) -> PackedFloat32Array:
	var weight := smoothstep(0.0, 0.07, share) * (1.0 - smoothstep(0.90, 0.99, share)) * (1.0 - working)
	if weight <= 0.0:
		return fingers
	var made := fingers.duplicate()
	for k in HandPose.PER:
		made[HandPose.PER + k] = lerpf(made[HandPose.PER + k], OFF_TRIGGER[k], weight)
	return made


## The firing hand works its own buttons: the thumb on a release, or the finger on a catch.
static func _press(steps: Dictionary, fingers: PackedFloat32Array, share: float) -> PackedFloat32Array:
	var made := fingers
	for press: Array in steps["press"]:
		# When, for how long, which finger, and how far each of its joints bends.
		var weight := smoothstep(float(press[0]) - float(press[1]), float(press[0]), share) * (1.0 - smoothstep(float(press[0]) + float(press[1]) * 0.6, float(press[0]) + float(press[1]) * 2.0, share))
		if weight <= 0.0:
			continue
		made = made.duplicate()
		for k in HandPose.PER:
			made[int(press[2]) * HandPose.PER + k] += float(press[3][k]) * weight
	return made
