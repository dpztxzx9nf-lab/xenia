extends MultiMeshInstance3D
## Bullet holes: flat marks laid on whatever was shot, in one MultiMesh made once. The oldest
## makes way for the newest, so holding a trigger down never adds a node.

const PAINT := preload("res://shaders/fx_mark.gdshader")
const ROOM := 128
const LIFE := 16.0
const REACH := 500.0
const LIFT := 0.004  # Off the wall. The shader adds a little more with distance.
## How far a mark reaches from its middle, and its look in the shader.
const LOOKS := {
	"metal": [0.050, 0.0], "wood": [0.066, 1.0], "concrete": [0.090, 2.0], "dirt": [0.105, 3.0], "grass": [0.105, 4.0],
}

## How many were ever laid. Tests read it.
var laid := 0
var _paint := ShaderMaterial.new()
var _places: Array[Transform3D] = []
var _next := 0
var _now := 0.0
var _until := 0.0


func _init() -> void:
	name = "ImpactMarks"
	_paint.shader = PAINT
	_paint.set_shader_parameter("life", LIFE)
	_paint.set_shader_parameter("now", 0.0)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = sheet
	multimesh.instance_count = ROOM
	multimesh.visible_instance_count = 0
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_process(false)


func lay(at: Vector3, normal: Vector3, surface: String, size: float = 1.0) -> void:
	if not LOOKS.has(surface) or normal.length_squared() < 0.5:
		return
	normal = normal.normalized()
	var look: Array = LOOKS[surface]
	var wide := float(look[0]) * size * randf_range(0.85, 1.15)
	# Upright on a wall, so the grain of split wood runs the way planks usually do.
	var side := Vector3.UP.cross(normal)
	side = side.normalized() if side.length() > 0.05 else normal.cross(Vector3.FORWARD).normalized()
	var place := Transform3D(Basis(side * wide, normal.cross(side) * wide, normal * wide), at + normal * LIFT)
	if _next >= _places.size():
		_places.append(place)
	else:
		_places[_next] = place
	multimesh.set_instance_transform(_next, place)
	multimesh.set_instance_custom_data(_next, Color(_now, float(look[1]), randf(), 0.0))
	_next = (_next + 1) % ROOM
	multimesh.visible_instance_count = _places.size()
	laid += 1
	_until = _now + LIFE
	custom_aabb = AABB(at - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	show()
	set_process(true)


## The world was moved under everyone's feet. The marks go with the walls they are on.
func shift(by: Vector3) -> void:
	for i in _places.size():
		_places[i].origin += by
		multimesh.set_instance_transform(i, _places[i])
	custom_aabb.position += by


func clear() -> void:
	_places.clear()
	_next = 0
	_now = 0.0
	_until = 0.0
	multimesh.visible_instance_count = 0
	hide()
	set_process(false)


func _process(delta: float) -> void:
	_now += delta
	_paint.set_shader_parameter("now", _now)
	if _now > _until:
		clear()
