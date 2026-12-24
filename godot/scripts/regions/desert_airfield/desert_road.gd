extends RefCounted
## One road as straight and curved pieces laid end to end, with gentle hills along it.
## Places are Vector2(x, z) in the region, with north towards -z.

var label := ""
var half := 5.3  # Half the paved width.
var length := 0.0
var pieces: Array[Dictionary] = []
## Climbs as [from, to, metres]. Each one eases in and out, so there is never a kink.
var climbs: Array = []


func _init(named: String, corners: Array[Vector2], half_wide: float, bend: float, hills: Array = []) -> void:
	label = named
	half = half_wide
	climbs = hills
	var last := corners[0]
	for i in range(1, corners.size()):
		if i == corners.size() - 1:
			_line(last, corners[i])
			break
		var arc := _bend(corners[i - 1], corners[i], corners[i + 1], bend)
		_line(last, arc["from"])
		arc["start"] = length
		length += arc["length"]
		pieces.append(arc)
		last = arc["to"]


func _line(from: Vector2, to: Vector2) -> void:
	pieces.append({"from": from, "to": to, "along": (to - from).normalized(), "length": from.distance_to(to), "start": length})
	length += from.distance_to(to)


static func _bend(before: Vector2, corner: Vector2, after: Vector2, radius: float) -> Dictionary:
	var into := (corner - before).normalized()
	var out := (after - corner).normalized()
	var turn := into.angle_to(out)
	var back := radius * tan(absf(turn) * 0.5)
	var from := corner - into * back
	var middle := from + into.rotated(PI * 0.5 * signf(turn)) * radius
	return {"from": from, "to": corner + out * back, "middle": middle, "first": (from - middle).angle(), "turn": turn, "radius": radius, "length": radius * absf(turn)}


## Place and direction this far along: x is the way ahead, y points to the right.
func at(s: float) -> Transform2D:
	s = clampf(s, 0.0, length)
	var piece := pieces[-1]
	for one in pieces:
		if s <= one["start"] + one["length"]:
			piece = one
			break
	var on: float = s - piece["start"]
	if not piece.has("middle"):
		return Transform2D(piece["along"].angle(), piece["from"] + piece["along"] * on)
	var side := signf(piece["turn"])
	var angle: float = piece["first"] + on / piece["radius"] * side
	return Transform2D(angle + PI * 0.5 * side, piece["middle"] + Vector2.from_angle(angle) * piece["radius"])


func height(s: float) -> float:
	var y := 0.0
	for climb: Array in climbs:
		y += climb[2] * smoothstep(climb[0], climb[1], s)
	return y


## The steepest this road ever gets, as rise over run.
func steepest() -> float:
	var worst := 0.0
	var s := 0.0
	while s < length:
		worst = maxf(worst, absf(height(s + 1.0) - height(s)))
		s += 1.0
	return worst


## A frame standing on the road, facing the way ahead with -Z.
func frame(s: float, lift := 0.0) -> Transform3D:
	var flat := at(s)
	var ahead := Vector3(flat.x.x, height(s + 0.5) - height(s - 0.5), flat.x.y).normalized()
	return Transform3D(Basis.looking_at(ahead, Vector3.UP), Vector3(flat.origin.x, height(s) + lift, flat.origin.y))


## The nearest place on the road to a spot, as (distance, how far along).
func nearest(spot: Vector2) -> Vector2:
	var best := Vector2(INF, 0.0)
	for piece in pieces:
		var on := 0.0
		var gap := INF
		if piece.has("middle"):
			var out: Vector2 = spot - piece["middle"]
			var turned_by := angle_difference(piece["first"], out.angle()) * signf(piece["turn"])
			if turned_by < 0.0 or turned_by > absf(piece["turn"]):
				continue
			on = turned_by * piece["radius"]
			gap = absf(out.length() - piece["radius"])
		else:
			on = clampf((spot - piece["from"]).dot(piece["along"]), 0.0, piece["length"])
			gap = spot.distance_to(piece["from"] + piece["along"] * on)
		if gap < best.x:
			best = Vector2(gap, piece["start"] + on)
	return best
