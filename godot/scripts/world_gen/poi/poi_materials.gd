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
const ASPHALT := Color("40434b")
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
const LEAF := Color("5fa838")
const SOIL := Color("6b4a33")
const RUBBER := Color("2a2d33")
const PANE := Color("3d7391")
const PANE_LIGHT := Color("8fcbe0")
const PANE_WARM := Color("ffd27a")
const WARM := Color("ffe3a3")
const BEACON := Color("fff0b8")

static var _made: Dictionary[Coat, StandardMaterial3D] = {}


static func skin(kind: Coat) -> StandardMaterial3D:
	if not _made.has(kind):
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = 1.0
		paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		match kind:
			Coat.GLOW:
				paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			Coat.GLASS:
				paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				paint.cull_mode = BaseMaterial3D.CULL_DISABLED
				paint.albedo_color = Color(1, 1, 1, 0.34)
			Coat.PANE:
				# Someone is home: whoever runs the night turns this up.
				paint.emission_enabled = true
				paint.emission = PANE_WARM
				paint.emission_energy_multiplier = 0.0
		_made[kind] = paint
	return _made[kind]


## Let go of everything shared, so nothing outlives the renderer at exit.
static func clear() -> void:
	_made.clear()
