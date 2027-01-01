extends MultiMeshInstance3D
## Blood on the ground and on walls, in one MultiMesh made once. The oldest makes way for the
## newest, so a long fight never adds a node.

const PAINT := preload("res://shaders/fx_blood.gdshader")
enum Form { SPATTER, DROP, SMEAR, POOL, TRAIL }
const ROOM := 112
const LIFE := 34.0
const REACH := 500.0
const LIFT := 0.006

## How many were ever laid. Tests read it.
var laid := 0
var _room := ROOM
var _paint := ShaderMaterial.new()
var _places: Array[Transform3D] = []
var _next := 0
var _now := 0.0
var _until := 0.0


func _init(room := ROOM) -> void:
	_room = room
	name = "BloodMarks"
	_paint.shader = PAINT
	_paint.set_shader_parameter("now", 0.0)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = sheet
	multimesh.instance_count = _room
	multimesh.visible_instance_count = 0
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_process(false)


## `way` is where it was thrown, `half` its size from the middle, along that and across it, and
## `wait` the seconds until it gets there.
func lay(at: Vector3, normal: Vector3, way: Vector3, half: Vector2, form: Form, wait := 0.0, life := LIFE) -> void:
	if normal.length_squared() < 0.5:
		return
	normal = normal.normalized()
	var along := way.slide(normal)
	along = along.normalized() if along.length() > 0.02 else normal.cross(Vector3(randf() - 0.5, randf() - 0.5, randf() + 0.1)).normalized()
	# The later one lies on top of the earlier.
	var lift := LIFT + 0.0002 * (laid % 24)
	# The pool sits near its start, so the place it struck is where that is.
	var middle := at + normal * lift + (along * half.x * 0.42 if form < Form.SMEAR else Vector3.ZERO)
	var place := Transform3D(Basis(along * half.x, normal.cross(along) * half.y, normal), middle)
	if _next >= _places.size():
		_places.append(place)
	else:
		_places[_next] = place
	multimesh.set_instance_transform(_next, place)
	multimesh.set_instance_custom_data(_next, Color(_now + wait, float(form), randf(), life))
	_next = (_next + 1) % _room
	multimesh.visible_instance_count = _places.size()
	laid += 1
	_until = maxf(_until, _now + wait + life)
	custom_aabb = AABB(at - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	show()
	set_process(true)


## The world was moved under everyone's feet, and the blood with it.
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
	_paint.set_shader_parameter("night", WorldStimuli.darkness)
	if _now > _until:
		clear()
