class_name CoastalFogBank
extends Node3D
## A physical fog front that rolls inland from the coast. Density falls off smoothly
## from the core, so headlights and beacons stay useful without a hard wall of white.

const CORE := 0.38  # Share of the radius that is fully inside the bank.
const INLAND := Vector3(0.0, 0.0, -1.0)

var radius := 220.0
var density := 1.0
var drift := 11.0
var heading := INLAND
var draws := true

var _sheets: Array[MeshInstance3D] = []
var _age := 0.0


func setup(at: Vector3, reach: float, thick: float, speed: float, show: bool) -> void:
	name = "CoastalFogBank"
	position = at
	radius = reach
	density = thick
	drift = speed
	draws = show
	if draws:
		_build()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_age += delta
	var sway := Vector3(sin(_age * 0.17) * 0.18, 0.0, 0.0)
	global_position += (heading.normalized() + sway).normalized() * drift * delta
	if draws:
		_paint()


## 1 in the core, 0 outside the bank. Height is ignored: the bank is a ground fog front.
func fog_factor_at(at: Vector3) -> float:
	var here := Vector2(at.x - global_position.x, at.z - global_position.z)
	var dist := here.length()
	if dist >= radius:
		return 0.0
	var inner := radius * CORE
	var share := 1.0 if dist <= inner else 1.0 - smoothstep(inner, radius, dist)
	return clampf(share * density, 0.0, 1.0)


func covers(at: Vector3) -> bool:
	return fog_factor_at(at) > 0.02


func spent(inland_limit: float) -> bool:
	return global_position.z < inland_limit


func _build() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(0.78, 0.84, 0.88, 0.22)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.disable_receive_shadows = true
	for i in 4:
		var sheet := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(radius * 1.6, 18.0 + float(i) * 4.0)
		sheet.mesh = quad
		sheet.material_override = paint
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.position = Vector3(0.0, 4.0 + float(i) * 3.2, 0.0)
		sheet.rotation_degrees = Vector3(0.0, float(i) * 35.0, 0.0)
		add_child(sheet)
		_sheets.append(sheet)


func _paint() -> void:
	var pulse := 0.18 + 0.06 * sin(_age * 0.7)
	for sheet in _sheets:
		var coat := sheet.material_override as StandardMaterial3D
		if coat:
			coat.albedo_color.a = pulse * density
