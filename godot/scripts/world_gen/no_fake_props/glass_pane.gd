extends StaticBody3D
## The glass of one window. Anything at all breaks it: a shot goes on through, and what is left
## stops nobody. Stands on y = 0 in its own space, with the street along +z.

signal shattered(pane: StaticBody3D, at: Vector3, way: Vector3)

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Still := preload("res://scripts/world_gen/still_batches.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const SEEN_FROM := 190.0
const HIGH_UP := 700.0  # For a control tower's cab, which is seen from across the field.

var pad := &""
var group := &""
var size := Vector2.ONE
var tint := P.PANE_LIGHT
var broken := false
var broken_by := &""  # What broke it, see no_fake_props.gd.
## Seconds until it may be replaced.
var left := 0.0

var _shown: MeshInstance3D
var _shape: CollisionShape3D
var _whole: Mesh
var _teeth: Mesh


func setup(place: StringName, row: Dictionary, number: int) -> void:
	name = "GlassPane"
	pad = place
	group = row["group"]
	size = row["size"]
	tint = row["tint"]
	set_meta(&"surface", "metal")
	_shape = CollisionShape3D.new()
	var shape := _shape
	_shown = MeshInstance3D.new()
	_shown.visibility_range_end = SEEN_FROM
	if row.has("corners"):
		var corners: PackedVector3Array = row["corners"]
		var hull := ConvexPolygonShape3D.new()
		hull.points = corners
		shape.shape = hull
		# The outer face: two corners at the foot, then the two over them.
		var face: Array[Vector3] = [corners[0], corners[1], corners[5], corners[4]]
		var key := "%s%d" % [place, number]
		_whole = Meshes.leaning_pane(key, face, tint, false)
		_teeth = Meshes.leaning_pane(key, face, tint, true)
		_shown.visibility_range_end = HIGH_UP
	else:
		var block := BoxShape3D.new()
		block.size = Vector3(size.x, size.y, 0.06)
		shape.shape = block
		shape.position.y = size.y * 0.5
		_whole = Meshes.pane(size, tint, row.get("trim", P.WHITE), row.has("trim"))
		_teeth = Meshes.broken_pane(size, tint)
	add_child(shape)
	_shown.mesh = _whole
	_shown.material_override = Meshes.glass()
	_shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shown)
	add_to_group(&"breakable")
	add_to_group(&"glass_panes")


func aim_center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)


func strike(at: Vector3, way: Vector3, amount: float, how: StringName) -> void:
	if broken or not is_finite(amount) or amount <= 0.0:
		return
	broken = true
	broken_by = how
	# At once, so that a shot can look past it in the same breath.
	collision_layer = 0
	collision_mask = 0
	_shape.disabled = true
	remove_from_group(&"breakable")
	remove_from_group(&"glass_panes")
	Still.let_go(_shown)
	_shown.mesh = _teeth
	shattered.emit(self, at, way)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at if at.is_finite() else aim_center(), way, amount, &"melee")


func mend() -> void:
	broken = false
	left = 0.0
	collision_layer = 1
	collision_mask = 1
	_shape.disabled = false
	add_to_group(&"breakable")
	add_to_group(&"glass_panes")
	_shown.mesh = _whole
