class_name PoiMaterials
extends RefCounted
## The colours and the few shared materials every landmark is painted with. Flat and
## saturated; colour lives on the vertices, so a whole place is only a handful of draws.
## Ask for materials on the main thread only.

enum Coat { MATTE, GLOW, GLASS, PANE }

const CREAM := Color("e8d7ae")
const WHITE := Color("e9e4d6")
const RED := Color("d93a2f")
const BRICK := Color("b9563c")
const BRICK_DARK := Color("8f3f2e")
const ORANGE := Color("f07f2a")
const MUSTARD := Color("f2b632")
const SAGE := Color("86ad7c")
const GREEN := Color("2f7f5b")
const TEAL := Color("1c9a9c")
const SKY := Color("4fa3d8")
const NAVY := Color("28466e")
const CHARCOAL := Color("353c48")
const ASPHALT := Color("3d3f47")  # As the roads, see world_road.gdshader.
const PAVING := Color("b5ab97")
const CONCRETE := Color("a5a49b")
const CONCRETE_DARK := Color("7f7e79")
const STONE := Color("85878e")
const STONE_LIGHT := Color("a3a49f")
const TIMBER := Color("a8713f")
const TIMBER_LIGHT := Color("bd8450")
const TIMBER_DARK := Color("714a2e")
const STEEL := Color("aab4bc")
const STEEL_DARK := Color("6d7985")
const RUST := Color("a9502c")
const SAND := Color("e2a468")
const ADOBE := Color("d9a377")
const SLATE := Color("4b5868")
const SLATE_LIGHT := Color("7a858b")
const SHAKE := Color("86694f")
const LEAF := Color("5fa838")
const SOIL := Color("6b4a33")
const RUBBER := Color("2a2d33")
const PANE := Color("3d7391")
const PANE_LIGHT := Color("8fcbe0")
const PANE_WARM := Color("ffd27a")
const WARM := Color("ffe3a3")
const BEACON := Color("fff0b8")

static var _made: Dictionary[Coat, StandardMaterial3D] = {}
static var _matte: ShaderMaterial
static var _leaves: ShaderMaterial


static func skin(kind: Coat) -> StandardMaterial3D:
	if not _made.has(kind):
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = 0.88
		paint.metallic_specular = 0.2
		match kind:
			Coat.GLOW:
				paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			Coat.GLASS:
				paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				paint.cull_mode = BaseMaterial3D.CULL_DISABLED
				paint.albedo_color = Color(1, 1, 1, 0.34)
				paint.roughness = 0.1
				paint.metallic_specular = 0.6
			Coat.PANE:
				# Someone is home: whoever runs the night turns this up.
				paint.roughness = 0.14
				paint.metallic_specular = 0.5
				# There is no sky here for glass to mirror by day, so it is given some.
				paint.albedo_color = Color(2.0, 1.7, 1.6)
				paint.emission_enabled = true
				paint.emission = PANE_WARM
				paint.emission_energy_multiplier = 0.0
		_made[kind] = paint
	return _made[kind]


## What a mesh of this coat is drawn with. Matte is a shader that also picks out bare steel.
static func coat(kind: Coat) -> Material:
	if kind != Coat.MATTE:
		return skin(kind)
	if _matte == null:
		_matte = _painted("res://scripts/world_gen/poi/poi_matte.gdshader")
	return _matte


static func leaves() -> Material:
	if _leaves == null:
		_leaves = _painted("res://scripts/world_gen/poi/poi_leaves.gdshader")
	return _leaves


## What everything in a bin of PoiBuilder is drawn with.
static func of_bin(key: int) -> Material:
	return leaves() if key == PoiBuilder.LEAVES else coat(key % 4 as Coat)


static func _painted(shader: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load(shader)
	paint.set_shader_parameter(&"surface_paint", load("res://assets/surfaces/surface_albedo_rough.webp"))
	paint.set_shader_parameter(&"surface_bump", load("res://assets/surfaces/surface_normal.webp"))
	return paint


## Let go of everything shared, so nothing outlives the renderer at exit.
static func clear() -> void:
	_made.clear()
	_matte = null
	_leaves = null
