extends MultiMeshInstance3D
## Seeds and dust that drift past somebody who crouches with game ahead, so that they see which way
## the wind goes. They hang in the world, and the player moves through them.

const PAINT := preload("res://shaders/wind_seeds.gdshader")
const COUNT := 46
const BOX := 9.0  # Metres. The shader wraps them round in this.

var _paint := ShaderMaterial.new()
var _shown := 0.0
var _wanted := 0.0
var _drift := Vector3.ZERO


func _init() -> void:
	name = "WindSeeds"
	_paint.shader = PAINT
	_paint.set_shader_parameter("box", BOX)
	var speck := QuadMesh.new()
	speck.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = speck
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3.ONE * -BOX, Vector3.ONE * BOX * 2.0)
	hide()
	set_process(false)


## `here` is the player, in the space of the wildlife.
func blow(on: bool, here: Vector3) -> void:
	_wanted = 1.0 if on else 0.0
	if on and not visible:
		position = here
		show()
		set_process(true)


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _wanted, delta * 1.2)
	if _shown <= 0.0:
		hide()
		set_process(false)
		return
	var hunt: Node3D = get_parent()
	position = hunt.life.here
	_drift += hunt.WIND * 1.5 * delta
	_paint.set_shader_parameter("shown", _shown)
	_paint.set_shader_parameter("drift", (_drift - position).posmod(BOX))
