extends Node3D
## The fire on somebody who burns: tongues of flame that stand on the limbs, the chest and the head
## and trail behind whoever runs in them. What burns turns black with soot.

const Cell := preload("res://scripts/fire_grid/fire_cell.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const BONES: Array[String] = ["spine_03", "Head", "pelvis", "hand_l", "hand_r", "calf_l", "calf_r", "lowerarm_l", "lowerarm_r"]
const SIZES: Array[float] = [0.95, 0.62, 0.78, 0.42, 0.42, 0.52, 0.52, 0.46, 0.46]
const HEART := 0.56  # The bright core, as a share of the flame round it.
const LEAN := 0.13  # For every metre a second that it runs.
const GROWS := 0.35
const SHRINKS := 0.5
const AFTER := 3.2  # Seconds that a body burns on where it fell.
const SOOT := 0.24  # What is left of its colours,
const SOOT_TIME := 3.0  # after this long.
const SEEN_FROM := 140.0
const SMOKE_EVERY := 0.22

var _skeleton: Skeleton3D
var _at := PackedInt32Array()
var _outer := MultiMeshInstance3D.new()
var _inner := MultiMeshInstance3D.new()
var _high := 0.0
var _age := randf() * 9.0
var _burned := 0.0
var _left := INF
var _smoke := 0.0
var _was := Vector3.INF
var _drift := Vector3.ZERO
var _clean := {}


func _ready() -> void:
	name = "Flames"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body: Node = get_parent().humanoid
	_skeleton = body._dst
	_clean = body.tints.duplicate()
	for bone in BONES:
		_at.append(_skeleton.find_bone(bone))
	for row: Array in [[_outer, "flame"], [_inner, "core"]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Cell.tongue()
		many.instance_count = BONES.size()
		many.custom_aabb = AABB(Vector3(-2, -1.5, -2), Vector3(4, 5, 4))
		var shown: MultiMeshInstance3D = row[0]
		shown.multimesh = many
		shown.material_override = Cell.coat(row[1])
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = SEEN_FROM
		add_child(shown)
	_pose(0.0)


## It is dead. The fire goes on for a little while.
func dies_down() -> void:
	_left = AFTER if _high > 0.05 else 0.0


func _process(delta: float) -> void:
	var who := get_parent()
	_left -= delta
	var burns: bool = _left > 0.0 if who.dead else who.on_fire()
	_high = move_toward(_high, 1.0 if burns else 0.0, delta / (GROWS if burns else SHRINKS))
	visible = _high > 0.001
	if not visible:
		_was = Vector3.INF
		return
	_age += delta
	_blacken(delta)
	_pose(delta)


func _pose(delta: float) -> void:
	var middle: Vector3 = get_parent().global_position
	if delta > 0.0 and _was.is_finite() and _was.distance_to(middle) < 3.0:
		_drift = _drift.lerp((_was - middle) / delta, 1.0 - exp(-8.0 * delta))
	_was = middle
	global_transform = Transform3D(Basis.IDENTITY, middle)
	var to_here := Transform3D(Basis.IDENTITY, -middle) * _skeleton.global_transform
	var lean := _drift.limit_length(6.0) * LEAN
	for i in _at.size():
		if _at[i] < 0:
			continue
		var spot: Vector3 = to_here * _skeleton.get_bone_global_pose(_at[i]).origin
		var lick := 1.0 + 0.22 * sin(_age * (8.0 + i % 4) + i * 1.9) + 0.12 * sin(_age * 21.0 + i * 3.1)
		var size := maxf(SIZES[i] * _high, 0.001)
		# Its foot is under the limb, so that the limb stands in it.
		spot.y -= size * 0.24
		_outer.multimesh.set_instance_transform(i, Cell._lick(spot, size, lick, lean, 1.0))
		_inner.multimesh.set_instance_transform(i, Cell._lick(spot + lean * 0.04, size, lick, lean, HEART))
	_smoke -= delta
	if _smoke <= 0.0:
		_smoke = SMOKE_EVERY
		var pool := Pool.of(get_parent().get_parent())
		if pool and _high > 0.5:
			pool.smoke(middle + Vector3.UP * (0.9 if get_parent().dead else 1.9), Vector3.UP * 1.5 + _drift * 0.2, Color("2B2624"), 0.34, 1.0, 0.34)


func _blacken(delta: float) -> void:
	var before := int(_burned / SOOT_TIME * 8.0)
	_burned = minf(_burned + delta, SOOT_TIME)
	var now := int(_burned / SOOT_TIME * 8.0)
	if now == before:
		return
	var body: Node = get_parent().humanoid
	for part: String in _clean:
		if _clean[part] is Color:
			body.tint(part, (_clean[part] as Color) * lerpf(1.0, SOOT, now / 8.0))
		elif _clean[part] is Vector3 and part.ends_with("tint"):
			body.tint(part, (_clean[part] as Vector3) * lerpf(1.0, SOOT, now / 8.0))
