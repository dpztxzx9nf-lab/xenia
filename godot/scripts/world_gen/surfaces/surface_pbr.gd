extends RefCounted
## Which vertex colours are real concrete, asphalt, metal or wood. The answer goes into the alpha
## of the colour, which nothing solid uses, and surface_pbr.gdshaderinc draws it.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

## Layers of the texture arrays, from 1. Wood takes three numbers, for grain along x, y and z.
## What a face is made of, as its vertex alpha tells the shaders. Wood takes three numbers, one
## for each axis its grain can run along. From BRICK on nothing is guessed from a colour: whoever
## builds the wall or the roof says so, see PoiBuilder.clad().
enum Kind { PLAIN, AGED, FORMED, ASPHALT, STEEL, WOOD, BRICK = 8, SIDING, SHINGLE, METAL_ROOF, SLABS, STUCCO, CANVAS, LEAVES, BARK, EARTH, LAWN,
	PAVED, STREET }  # Slabs and asphalt under the open sky, where snow comes to lie.

const WEATHERED := Color("93704c")  # The boards of roadside_stops.gd.
## The landmarks' own colours. Lighter and darker shades of them count too.
const LANDMARKS: Dictionary[Color, Kind] = {
	P.CONCRETE: Kind.AGED, P.CONCRETE_DARK: Kind.AGED, P.PAVING: Kind.SLABS, P.STONE: Kind.AGED, P.STONE_LIGHT: Kind.AGED,
	P.ASPHALT: Kind.ASPHALT, P.STEEL: Kind.STEEL, P.STEEL_DARK: Kind.STEEL,
	P.TIMBER: Kind.WOOD, P.TIMBER_LIGHT: Kind.WOOD, P.TIMBER_DARK: Kind.WOOD, WEATHERED: Kind.WOOD,
}
const NEAR_ENOUGH := 0.02

static var _painted: ShaderMaterial


static func marked(tint: Color, kind: int) -> Color:
	return Color(tint, 1.0 - kind / 32.0)


static func of_landmark(tint: Color) -> Kind:
	var found := Kind.PLAIN
	var least := NEAR_ENOUGH
	for base in LANDMARKS:
		var shade := tint.v / base.v
		if shade < 0.6 or shade > 1.2:
			continue
		var gap := maxf(absf(base.r * shade - tint.r), maxf(absf(base.g * shade - tint.g), absf(base.b * shade - tint.b)))
		if gap < least:
			least = gap
			found = LANDMARKS[base]
	return found


## The axis, 0 to 2, that the longest side of a turned box lies along the most.
static func grain_of(size: Vector3, turn: Basis) -> int:
	return (turn[size.max_axis_index()] as Vector3).abs().max_axis_index()


## Hand the shared textures to a material whose shader includes surface_pbr.gdshaderinc.
static func dress(coat: ShaderMaterial) -> ShaderMaterial:
	coat.set_shader_parameter(&"surface_paint", load("res://assets/surfaces/surface_albedo_rough.webp"))
	coat.set_shader_parameter(&"surface_bump", load("res://assets/surfaces/surface_normal.webp"))
	return coat


## The one material of everything a Map Kit builds with `kinds`.
static func painted() -> ShaderMaterial:
	if _painted == null:
		_painted = ShaderMaterial.new()
		_painted.shader = load("res://scripts/world_gen/surfaces/surface_painted.gdshader")
		dress(_painted)
	return _painted


## Let go of it, so nothing outlives the renderer at exit.
static func clear() -> void:
	_painted = null
