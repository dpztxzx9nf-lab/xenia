extends StaticBody3D
## A ceiling light: a strip for rooms and shops, a green bell for a warehouse. A shot, a blow
## or a blast breaks it for good, with sparks and a pop that carries, and its light is gone.
##
## Whether it is on is for its circuit to say, see light_circuit.gd. Real lights are few and
## cast no shadows: poi_interiors_manager.gd lets only the nearest few shine, and the rest of
## the lit ones are bright to look at.

signal burst(fixture: StaticBody3D, at: Vector3)

const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")
const Break := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const WARM := Color("ffe3a3")
const COLD := Color("e4f1ff")
const GLOW := 1.65  # Over where world_grade.gd starts to bloom.
const LENS_FROM := 0.35  # Its glass looks lit from this much on.
const HEARD := 22.0
const FAR := 86.0
const ROOMY := {&"lantern": Vector3(0.48, 0.32, 0.48), &"strip": Vector3(1.3, 0.16, 0.34), &"bay": Vector3(1.0, 0.42, 1.0)}

var style := &"strip"
var tint := WARM
var size := Vector3(1.3, 0.16, 0.34)
var broken := false
var lit := false
## Seconds until a broken one may be replaced.
var left := 0.0
var energy := 1.35
## How much of the current reaches it while its place strikes up or goes dark, from 0 to 1.
var fed := 1.0

var _rod := 0.0
var _lens: MeshInstance3D
var _lamp: OmniLight3D

static var _coats: Dictionary[Color, StandardMaterial3D] = {}


## `at` is the spot on the ceiling, in the parent's space.
func setup(what: StringName, at: Vector3, rod: float, colour: Color, reach: float, power: float, turned := 0.0) -> void:
	name = "CeilingLight"
	style = what
	tint = colour
	energy = power
	_rod = rod
	size = ROOMY[what]
	position = at
	rotation.y = turned
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", "metal")
	add_to_group(&"breakable")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position.y = -rod - size.y * 0.5
	add_child(shape)
	var pan := _piece(Shapes.fixture(style, rod), Break.metal())
	pan.set_meta(&"lod", &"detail")
	_lens = _piece(Shapes.lens(style, rod, false), _coat(Shapes.OPAL))
	_lens.set_meta(&"lod", &"light")
	_lamp = OmniLight3D.new()
	_lamp.light_color = colour
	_lamp.omni_range = reach
	_lamp.omni_attenuation = 0.9
	_lamp.light_specular = 0.2
	_lamp.shadow_enabled = false
	_lamp.position.y = -rod - size.y - 0.25
	_lamp.visible = false
	add_child(_lamp)


func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = coat
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.visibility_range_end = FAR
	add_child(shown)
	return shown


## Shared by every light of this colour: one that shines, or the dull glass of one that does not.
static func _coat(colour: Color) -> StandardMaterial3D:
	if not _coats.has(colour):
		var made := StandardMaterial3D.new()
		made.albedo_color = colour
		made.roughness = 0.7
		if colour != Shapes.OPAL and colour != Shapes.SOOT:
			made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			made.albedo_color = Color(colour.r * GLOW, colour.g * GLOW, colour.b * GLOW)
			made.emission_enabled = true
			made.emission = colour
			made.emission_energy_multiplier = GLOW
		_coats[colour] = made
	return _coats[colour]


func set_lit(on: bool) -> void:
	lit = on and not broken
	_lens.material_override = _coat(Shapes.SOOT if broken else (tint if lit and fed > LENS_FROM else Shapes.OPAL))
	if not lit:
		shine(0.0)


## Called while its place strikes up or goes dark. It takes effect with the next shine().
func feed(level: float) -> void:
	if level == fed:
		return
	var glows := fed > LENS_FROM
	fed = level
	if lit and glows != (fed > LENS_FROM):
		_lens.material_override = _coat(tint if fed > LENS_FROM else Shapes.OPAL)


## How much of its real light it may give, from 0 to 1.
func shine(share: float) -> void:
	var gives := share * fed if lit else 0.0
	_lamp.visible = gives > 0.01
	_lamp.light_energy = energy * gives


func shining() -> float:
	return _lamp.light_energy if _lamp.visible else 0.0


func aim_center() -> Vector3:
	return global_transform * Vector3(0, -_rod - size.y * 0.5, 0)


## It is broken already, for whoever comes later: no glass flies and nobody hears it.
func go_dark() -> void:
	broken = true
	remove_from_group(&"breakable")
	_lens.mesh = Shapes.lens(style, _rod, true)
	set_lit(false)


func strike(at: Vector3, way: Vector3, amount: float, _blow: StringName) -> void:
	if broken or not is_finite(amount) or amount <= 0.0:
		return
	var was_lit := lit
	go_dark()
	WorldStimuli.crash(aim_center(), HEARD, self)
	_scatter(way, was_lit)
	burst.emit(self, at)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at if at.is_finite() else aim_center(), way, amount, &"melee")


func mend() -> void:
	broken = false
	left = 0.0
	add_to_group(&"breakable")
	_lens.mesh = Shapes.lens(style, _rod, false)
	set_lit(false)


## Glass always. Sparks only when there was power in it.
func _scatter(way: Vector3, live: bool) -> void:
	var pool := Pool.of(self)
	if pool == null:
		return
	var from := aim_center()
	var push := way.normalized() * 1.2 + Vector3.DOWN * 0.6
	for i in 20:
		var off := global_basis * Vector3(randf_range(-0.5, 0.5) * size.x, 0, randf_range(-0.4, 0.4) * size.z)
		pool.piece(Pool.Kind.CHIP, from + off, push + _any() * 1.6, Color("dfe9ea") if i % 3 else Color("9fb4ba"), randf_range(0.015, 0.04), randf_range(0.6, 1.0), 10.0, 0.4, 1.8)
	for i in 26 if live else 0:
		pool.piece(Pool.Kind.SPARK, from, push * 0.5 + _any() * randf_range(1.5, 4.6), Color("ffd98a") if i % 3 else Color("bfe4ff"), randf_range(0.012, 0.024), randf_range(0.35, 0.8), 8.0, 1.0, 2.0)
	if live:
		pool.smoke(from, Vector3.DOWN * 0.2, Color("7d7a74"), 0.35, 0.9, 0.35)


static func _any() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
