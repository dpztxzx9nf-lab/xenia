extends Node3D
## One frame or two of burning gas at the muzzle, and the light it throws.

const SHADER := preload("res://shaders/muzzle_flash.gdshader")
const SECONDS := 0.056
const POINTS := 7
# One light, made with the flash and used again for every shot. It stands just above the muzzle,
# so the barrel, the hands and the face catch it, and it reaches the walls and the street.
const LIGHT_SECONDS := 0.060
const LIGHT_FADE := 0.016  # It falls to a third in this time: gone in two or three frames.
const LIGHT_REACH := Vector2(3.4, 10.0)  # Metres, suppressed and not. A big gun adds up to 3 more.
# How it thins out with distance. Below 1 it is even: strong on a far wall without burning out
# the weapon beside it.
const LIGHT_THIN := 0.75
const LIGHT_AT := Vector3(-0.05, 0.0, -0.14)  # along the barrel, right and down
const LIGHT_PUNCH := 7.2

static var _star_mesh: ArrayMesh

var _burst: MeshInstance3D
var _tongues: Array[MeshInstance3D] = []
var _star: MeshInstance3D
var _light: OmniLight3D
var _left := 0.0
var _light_left := 0.0
var _bright := 1.0
var _star_size := 0.1
var _strength := 1.0
## How much of the light is let out. A small studio wants less than a street.
var glow_scale := 1.0


func _ready() -> void:
	top_level = true
	# It is moved every frame, to where the gun is drawn. Smoothing would only trail behind.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_burst = _sheet(true)
	for i in 2:
		_tongues.append(_sheet(false))
	_star = MeshInstance3D.new()
	_star.mesh = _star_shape()
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_star)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.27)
	_light.shadow_enabled = false
	_light.omni_attenuation = LIGHT_THIN
	_light.light_specular = 0.25
	_light.position = LIGHT_AT
	add_child(_light)
	hide()


## A solid star of flame, one metre across: long and short points round a hot spike that runs
## out along the barrel (+X). Its flat faces keep the shape crisp from any side.
static func _star_shape() -> ArrayMesh:
	if _star_mesh:
		return _star_mesh
	var hot := Color(1.0, 0.97, 0.80)
	var warm := Color(1.0, 0.72, 0.16)
	var tip := Color(1.0, 0.36, 0.05)
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in POINTS:
		var reach := 0.5 if i % 2 == 0 else 0.34
		var rim: Array[Vector3] = []
		for turn: float in [i - 0.5, i, i + 0.5]:
			var angle := TAU * turn / POINTS
			var far := reach if turn == i else 0.15
			rim.append(Vector3(0.10 if turn == i else 0.03, cos(angle) * far, sin(angle) * far))
		for middle: Vector3 in [Vector3(0.62, 0.0, 0.0), Vector3(-0.03, 0.0, 0.0)]:
			for side in 2:
				made.set_color(hot)
				made.add_vertex(middle)
				made.set_color(warm if side == 0 else tip)
				made.add_vertex(rim[side])
				made.set_color(tip if side == 0 else warm)
				made.add_vertex(rim[side + 1])
	_star_mesh = made.commit()
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.vertex_color_use_as_albedo = true
	flame.vertex_color_is_srgb = true
	flame.cull_mode = BaseMaterial3D.CULL_DISABLED
	flame.disable_fog = true
	_star_mesh.surface_set_material(0, flame)
	return _star_mesh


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
	# A suppressed shot only shows a puff of light.
	_star.visible = size > 0.05
	_star_size = (size + 0.038) * randf_range(1.00, 1.28)
	_star.rotation.x = randf() * TAU
	# Room-filling for a shotgun or a .50, a flicker for a pistol, and next to nothing suppressed.
	_strength = clampf(size / 0.13, 0.15, 1.7)
	_light.omni_range = lerpf(LIGHT_REACH.x, LIGHT_REACH.y, smoothstep(0.35, 0.70, _strength)) + 3.0 * smoothstep(0.8, 1.7, _strength)
	_left = SECONDS
	_light_left = LIGHT_SECONDS
	_fade()
	show()


func reanchor(at:Vector3,along:Vector3)->void:
	along=along.normalized()
	if along.length_squared()<0.001:
		return
	var side:=along.cross(Vector3.UP)
	side=along.cross(Vector3.RIGHT).normalized() if side.length()<0.01 else side.normalized()
	global_transform=Transform3D(Basis(along,side,along.cross(side)),at)


func douse() -> void:
	_left = 0.0
	_light_left = 0.0
	hide()


func _process(delta: float) -> void:
	if _light_left <= 0.0:
		return
	_left = maxf(0.0, _left - delta)
	_light_left -= delta
	if _light_left <= 0.0:
		douse()
	else:
		_fade()


func _fade() -> void:
	var open := clampf(_left / SECONDS, 0.0, 1.0)
	var now := _bright * open
	for piece: MeshInstance3D in [_burst, _tongues[0], _tongues[1]]:
		(piece.material_override as ShaderMaterial).set_shader_parameter("heat", now)
	# The star is full size at once and folds in fast.
	_star.scale = Vector3.ONE * maxf(0.001, _star_size * sqrt(open))
	_light.light_energy = LIGHT_PUNCH * _strength * _bright * glow_scale * glow_at(LIGHT_SECONDS - _light_left)


## How much of the light is left this long after the shot, from 1 down to 0. A hard punch that
## has mostly gone by the next frame or two, and ends exactly at nothing.
static func glow_at(age: float) -> float:
	var end := exp(-LIGHT_SECONDS / LIGHT_FADE)
	return clampf((exp(-maxf(age, 0.0) / LIGHT_FADE) - end) / (1.0 - end), 0.0, 1.0)
