extends "res://scripts/range_runner.gd"
## A paper silhouette on a timber frame. It never moves: rings on the head and chest show where
## a shot counts most, and the holes stay for a while so a group can be read.

const INK := Color("2C74C9")
const RING := Color("FFF6E0")
const HEART := Color("F0452F")
const WOOD := Color("B87440")
const CLIP := Color("37536B")
const HEAD_AT := Vector2(0.0, 0.65)
const CHEST_AT := Vector2(0.0, 0.12)
const HEART_SIZE := 0.10

## From the ground to the middle of the chest.
var height := 1.25


func _init() -> void:
	surface = "paper"
	mark_time = 6.0


func _build_face() -> void:
	var ground := height
	var kit := Kit.new()
	kit.shade_floor = -ground
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 0.30, (0.42 - ground) * 0.5, -0.075), Vector3(0.07, ground + 0.42, 0.05), WOOD, Basis.IDENTITY, 0.0)
		kit.box(Vector3(s * 0.30, 0.05 - ground, -0.075), Vector3(0.16, 0.10, 0.70), CLIP, Basis.IDENTITY, 0.02)
	for y: float in [-0.36, 0.30]:
		kit.box(Vector3(0, y, -0.055), Vector3(0.80, 0.07, 0.04), WOOD, Basis.IDENTITY, 0.0)
	kit.commit(self, Kit.painted())

	_plate = Node3D.new()
	add_child(_plate)
	_part(TORSO, INK, false)
	_part(SKULL, INK, false)
	kit = Kit.new()
	kit.ground_shade = false
	_ring(kit, CHEST_AT, 0.27, 0.23, RING)
	_ring(kit, CHEST_AT, 0.185, 0.145, RING)
	_ring(kit, CHEST_AT, HEART_SIZE, 0.0, HEART)
	_ring(kit, HEAD_AT, 0.135, 0.095, RING)
	_ring(kit, HEAD_AT, 0.055, 0.0, HEART)
	kit.commit(_plate, Kit.painted(), ["main"])


## A flat ring just clear of the paper. Rings never overlap, so they cannot flicker far away.
func _ring(kit: Kit, at: Vector2, outer: float, inner: float, color: Color) -> void:
	var z := HALF_DEPTH + 0.010
	var middle := Vector3(at.x, at.y, z)
	for i in 28:
		var a := Vector3(cos(TAU * i / 28.0), sin(TAU * i / 28.0), 0.0)
		var b := Vector3(cos(TAU * (i + 1) / 28.0), sin(TAU * (i + 1) / 28.0), 0.0)
		if inner <= 0.0:
			kit._tri(middle, middle + a * outer, middle + b * outer, Vector3.BACK, color)
		else:
			kit.quad(middle + a * inner, middle + a * outer, middle + b * outer, middle + b * inner, Vector3.BACK, color)


func zone_at(at: Vector3) -> String:
	var spot := to_local(at)
	if spot.y >= NECK:
		return "HEADSHOT"
	return "BULLSEYE" if Vector2(spot.x, spot.y).distance_to(CHEST_AT) <= HEART_SIZE else "BODY"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	_stick(mark, at, normal, 0.018)
	mark.scale = Vector3.ONE * 0.6


# Paper only shivers.
func _react() -> void:
	_light_up()
	if _motion and _motion.is_running():
		_motion.kill()
	_motion = create_tween()
	_motion.tween_property(_plate, "rotation:x", -0.035, 0.03)
	_motion.tween_property(_plate, "rotation:x", 0.0, 0.10).set_trans(Tween.TRANS_SINE)
