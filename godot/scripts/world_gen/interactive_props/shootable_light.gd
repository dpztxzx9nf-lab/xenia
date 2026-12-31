extends StaticBody3D
## A streetlamp or a floodlight whose glass can be shot out. This body is the head alone; the
## pole is a body of its own, so a shot there only rings. Being in the group "barrels" is what
## makes every weapon look for it.
##
## Real lights are few: world_interactive_props.gd says which of the nearest may shine.

signal shattered(lamp: StaticBody3D, at: Vector3, down: Vector3)

const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")

const RESPAWN_SECONDS := 180.0
const SEEN_FROM := 320.0
const ENERGY := 5.0
const REACH := 17.0
const CONE_LONG: Array[float] = [4.6, 7.0]
const CONE_WIDE: Array[float] = [2.3, 3.4]
## The light on the ground is painted too, because a tile of land takes only a few real ones.
const POOL_AT: Array[float] = [1.42, 5.6]
const POOL_SIZE: Array[Vector2] = [Vector2(12, 12), Vector2(14, 17)]

var kind := Meshes.Lamp.STREET
var pad := &""
var spot := Vector3.ZERO
var yaw := 0.0
var grounded := false
var broken := false
## False while its substation is down: the glass is whole, but there is no light in it.
var powered := true
## For the weapons: a broken lamp is no longer a target.
var dead := false
## Seconds until a broken one is mended.
var left := 0.0
var light: SpotLight3D
var cone: MeshInstance3D

var _pole: StaticBody3D
var _head: CollisionShape3D
var _lens: MeshInstance3D
var _halo: MeshInstance3D
var _pool: MeshInstance3D

static var _glass: StandardMaterial3D
static var _dead_glass: StandardMaterial3D
static var _beam: ShaderMaterial
static var _shine: ShaderMaterial
static var _spill: ShaderMaterial


func setup(what: Meshes.Lamp, place: StringName, at: Vector3, facing: float) -> void:
	name = "ShootableLight"
	kind = what
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
	visible = false
	set_meta(&"surface", "metal")
	if _glass == null:
		_glass = Meshes.glow()
		_beam = ShaderMaterial.new()
		_beam.shader = preload("res://scripts/world_gen/light_beam.gdshader")
		_beam.set_shader_parameter("tint", Color(4.0, 3.3, 2.1))
		_shine = ShaderMaterial.new()
		_shine.shader = preload("res://scripts/world_gen/lamp_glow.gdshader")
		_shine.set_shader_parameter("facing", true)
		_spill = ShaderMaterial.new()
		_spill.shader = _shine.shader
	_piece(Meshes.lamp(kind), Meshes.paint())
	_lens = _piece(Meshes.lens(kind), _glass)
	_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head = _box(self, Meshes.HEAD_AT[kind], Meshes.HEAD_SIZE[kind])
	_head.disabled = true
	_pole = StaticBody3D.new()
	_pole.name = "LampPole"
	_pole.set_meta(&"surface", "metal")
	var tall := Meshes.POLE_HEIGHT[kind] - 0.4
	_box(_pole, Vector3(0, tall * 0.5, 0), Vector3(0.24, tall, 0.24)).disabled = true
	add_child(_pole)
	_make_light()


func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.visibility_range_end = SEEN_FROM
	add_child(piece)
	return piece


static func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	body.add_child(shape)
	return shape


func _make_light() -> void:
	var tilt := Meshes.LENS_TILT[kind]
	# A holder whose -y is the way the glass faces.
	var out := Node3D.new()
	out.name = "Glow"
	out.position = Meshes.LENS_AT[kind]
	out.rotation.x = -tilt
	add_child(out)
	light = SpotLight3D.new()
	light.light_color = Color("FFDFA0")
	light.spot_range = REACH
	light.spot_angle = 52.0
	light.spot_angle_attenuation = 0.8
	light.spot_attenuation = 0.8
	light.rotation.x = -PI * 0.5
	light.visible = false
	out.add_child(light)
	var tube := CylinderMesh.new()
	# The beam is brightest at the tube's foot, so it hangs upside down from the glass.
	tube.bottom_radius = 0.24 if kind == Meshes.Lamp.STREET else 0.42
	tube.top_radius = CONE_WIDE[kind]
	tube.height = CONE_LONG[kind]
	tube.radial_segments = 24
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	cone = MeshInstance3D.new()
	cone.mesh = tube
	cone.material_override = _beam
	cone.rotation.x = PI
	cone.position.y = -CONE_LONG[kind] * 0.5
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * 3.0
	_halo = MeshInstance3D.new()
	_halo.mesh = disc
	_halo.material_override = _shine
	var sheet := PlaneMesh.new()
	sheet.size = POOL_SIZE[kind]
	_pool = MeshInstance3D.new()
	_pool.mesh = sheet
	_pool.material_override = _spill
	_pool.position = Vector3(0, 0.16, POOL_AT[kind])
	add_child(_pool)
	for part: MeshInstance3D in [cone, _halo, _pool]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = SEEN_FROM
		part.visible = false
		if part != _pool:
			out.add_child(part)


## How far the lamps are up, from 0 by day to 1 at night, for all of them at once.
static func power_up(power: float) -> void:
	if _glass == null:
		return
	var bright := lerpf(0.86, 1.0, power)
	_glass.albedo_color = Color(bright, bright, bright)
	_beam.set_shader_parameter("power", power)
	_shine.set_shader_parameter("power", power * 0.8)
	_spill.set_shader_parameter("power", power * 0.42)


## `real` lets it light its surroundings, for the few that are near enough.
func glow(power: float, real: bool, strength := 1.0) -> void:
	var up := power > 0.02 and powered and not broken and grounded
	cone.visible = up
	_halo.visible = up
	_pool.visible = up
	light.visible = up and real
	light.light_energy = ENERGY * power * strength


## The current comes and goes with the substation; see substation_grid_manager.gd.
func set_powered(on: bool) -> void:
	if on == powered:
		return
	powered = on
	if not broken:
		_lens.material_override = _glass_now()
	if not on:
		glow(0.0, false)


func _glass_now() -> StandardMaterial3D:
	if powered:
		return _lit_glass()
	if _dead_glass == null:
		_dead_glass = StandardMaterial3D.new()
		_dead_glass.albedo_color = Color("4A4E57")
		_dead_glass.roughness = 0.3
	return _dead_glass


func _lit_glass() -> StandardMaterial3D:
	return _glass


func ground(at: Vector3, _up: Vector3) -> void:
	# Poles stand straight up, whatever the ground does.
	position = at
	grounded = true
	visible = true
	_head.disabled = false
	(_pole.get_child(0) as CollisionShape3D).disabled = false
	add_to_group("barrels")


func pole() -> StaticBody3D:
	return _pole


func aim_center() -> Vector3:
	return global_transform * Meshes.HEAD_AT[kind]


func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
	var turn := global_transform.affine_inverse()
	var size := Meshes.HEAD_SIZE[kind] + Vector3.ONE * 0.06
	return 0 if AABB(Meshes.HEAD_AT[kind] - size * 0.5, size).intersects_ray(turn * from, turn.basis * dir) != null else -1


## Any hit at all breaks glass.
func take_hit(amount: float, _zone: int = 0) -> bool:
	if broken or not grounded or not is_finite(amount) or amount <= 0.0:
		return false
	go_dark()
	shattered.emit(self, global_transform * Meshes.LENS_AT[kind], -(cone.get_parent() as Node3D).global_basis.y)
	return true


## Its glass is gone, without a sound.
func go_dark() -> void:
	broken = true
	dead = true
	left = RESPAWN_SECONDS
	remove_from_group("barrels")
	glow(0.0, false)
	_lens.mesh = Meshes.broken_lens(kind)
	_lens.material_override = Meshes.paint()


func mend() -> void:
	broken = false
	dead = false
	left = 0.0
	_lens.mesh = Meshes.lens(kind)
	_lens.material_override = _glass_now()
	add_to_group("barrels")
