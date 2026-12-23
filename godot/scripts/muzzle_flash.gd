extends Node3D
## One frame or two of burning gas at the muzzle, and the light it throws.

const SHADER := preload("res://shaders/muzzle_flash.gdshader")
const SECONDS := 0.042

var _burst: MeshInstance3D
var _tongues: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _left := 0.0
var _bright := 1.0


func _ready() -> void:
	top_level = true
	_burst = _sheet(true)
	for i in 2:
		_tongues.append(_sheet(false))
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.66, 0.34)
	_light.omni_range = 2.7
	_light.shadow_enabled = false
	add_child(_light)
	hide()


func _sheet(facing: bool) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	piece.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("facing", facing)
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The burst is turned to the camera in the shader, so its real bounds are a ball.
	piece.extra_cull_margin = 0.5
	add_child(piece)
	return piece


## size is about the width of the burst in metres.
func burst(from: Vector3, along: Vector3, size: float) -> void:
	if size <= 0.0 or bool(Settings.get_value("reduced_flashes")):
		return
	reanchor(from,along)
	_bright = randf_range(0.8, 1.0)
	_burst.scale = Vector3.ONE * size * randf_range(0.85, 1.15)
	_burst.position = Vector3(size * 0.10, 0.0, 0.0)
	var length := size * randf_range(1.1, 1.6)
	for i in 2:
		_tongues[i].transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * i) * Basis.from_scale(Vector3(length, size * 0.55, 1.0)), Vector3(length * 0.5, 0.0, 0.0))
	for piece: MeshInstance3D in [_burst, _tongues[0], _tongues[1]]:
		(piece.material_override as ShaderMaterial).set_shader_parameter("seed", randf() * 10.0)
	_left = SECONDS
	_fade()
	show()


func reanchor(at:Vector3,along:Vector3)->void:
	along=along.normalized()
	if along.length_squared()<0.001:
		return
	var side:=along.cross(Vector3.UP)
	side=along.cross(Vector3.RIGHT).normalized() if side.length()<0.01 else side.normalized()
	global_transform=Transform3D(Basis(along,side,along.cross(side)),at)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		hide()
	else:
		_fade()


func _fade() -> void:
	var now := _bright * clampf(_left / SECONDS, 0.0, 1.0)
	for piece: MeshInstance3D in [_burst, _tongues[0], _tongues[1]]:
		(piece.material_override as ShaderMaterial).set_shader_parameter("heat", now)
	_light.light_energy = 0.75 * now
