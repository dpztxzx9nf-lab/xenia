extends MultiMeshInstance3D
## What comes out of a smoke grenade, as everybody sees it. That the infected and raiders cannot see
## through it is in WorldStimuli, which has the same size and the same clock.

const SHADER := preload("res://shaders/smoke_cloud.gdshader")
const PUFFS := 110

## Whoever plays here. No smoke comes between them and their own camera.
var viewer: Node3D
var age := 0.0
var hides: WorldStimuli.Smoke  # What of it the infected look into.

var _paint := ShaderMaterial.new()
var _voice: AudioStreamPlayer3D
static var _many: MultiMesh


func _ready() -> void:
	name = "SmokeCloud"
	if _many == null:
		_many = MultiMesh.new()
		_many.transform_format = MultiMesh.TRANSFORM_3D
		_many.mesh = QuadMesh.new()
		_many.instance_count = PUFFS
		for i in PUFFS:
			_many.set_instance_transform(i, Transform3D.IDENTITY)
	multimesh = _many
	_paint.shader = SHADER
	_paint.set_shader_parameter(&"count", float(PUFFS))
	_paint.set_shader_parameter(&"wide", WorldStimuli.SMOKE_WIDE)
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var side := WorldStimuli.SMOKE_WIDE + 4.0
	custom_aabb = AABB(Vector3(-side, -1, -side), Vector3(side * 2.0, side, side * 2.0))
	_voice = preload("res://scripts/throwables/throwables_sounds.gd").burning("hiss", -9.0, 42.0)
	if _voice:
		add_child(_voice)
	hides = WorldStimuli.smoke(global_position)
	_show()


func _process(delta: float) -> void:
	age += delta
	if age >= WorldStimuli.SMOKE_FOR:
		queue_free()
		return
	_show()


func _show() -> void:
	var left := WorldStimuli.SMOKE_FOR - age
	_paint.set_shader_parameter(&"age", age)
	_paint.set_shader_parameter(&"share", sqrt(clampf(age / WorldStimuli.SMOKE_GROWS, 0.0, 1.0)))
	_paint.set_shader_parameter(&"thin", 1.0 - clampf(left / WorldStimuli.SMOKE_THINS, 0.0, 1.0))
	if is_instance_valid(viewer):
		_paint.set_shader_parameter(&"mine", viewer.global_position + Vector3.UP)
	if _voice:
		_voice.volume_db = lerpf(-40.0, -9.0, clampf((left - WorldStimuli.SMOKE_THINS) / 3.0, 0.0, 1.0))
