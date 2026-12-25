extends RefCounted
## The five cars of the freight, drawn as bold grounded shapes in the world's flat colours.
## Headlamps, cab gauges and marker lamps sit over white so AgX glow picks them up.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

enum Kind { LOCO, FLATBED, BOXCAR, CABOOSE }

const LENGTH := {
	Kind.LOCO: 16.4,
	Kind.FLATBED: 13.6,
	Kind.BOXCAR: 14.8,
	Kind.CABOOSE: 12.2,
}
const WIDTH := 2.95
const RAIL_HEAD := 0.17
const WHEEL := 0.46
const DECK := {
	Kind.LOCO: 1.62,
	Kind.FLATBED: 1.18,
	Kind.BOXCAR: 1.22,
	Kind.CABOOSE: 1.28,
}

const NAVY := Color("1e3a5f")
const NAVY_DARK := Color("15283f")
const ORANGE := Color("f07f2a")
const CREAM := Color("e8d7ae")
const STEEL := Color("aab4bc")
const STEEL_DARK := Color("6d7985")
const CHAR := Color("353c48")
const TIMBER := Color("a8713f")
const TIMBER_DARK := Color("714a2e")
const RED := Color("d93a2f")
const RED_DARK := Color("8f2a24")
const RUST := Color("a9502c")
const MUSTARD := Color("f2b632")
const BLACK := Color("2a2d33")
const WARM := Color("ffe3a3")
const GLOW := 1.55


static func length_of(kind: Kind) -> float:
	return LENGTH[kind]


static func deck_of(kind: Kind) -> float:
	return DECK[kind]


static func title_of(kind: Kind) -> String:
	match kind:
		Kind.LOCO:
			return "locomotive"
		Kind.FLATBED:
			return "flatbed"
		Kind.BOXCAR:
			return "boxcar"
		Kind.CABOOSE:
			return "caboose"
	return "car"


## Dress `car` with mesh, collision, lamps and cab fittings. Local -z is the way it runs.
static func dress(car: AnimatableBody3D, kind: Kind, field: WorldField) -> void:
	var b := PoiBuilder.new(field, {"x": 0.0, "z": 0.0, "height": 0.0})
	b.use(PoiBuilder.Tier.SHELL)
	match kind:
		Kind.LOCO:
			_loco(b)
		Kind.FLATBED:
			_flatbed(b)
		Kind.BOXCAR:
			_boxcar(b)
		Kind.CABOOSE:
			_caboose(b)
	_bogies(b, LENGTH[kind])
	var shown := MeshInstance3D.new()
	shown.name = "Hull"
	shown.mesh = _mesh_of(b)
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	car.add_child(shown)
	_solids(car, kind)
	_lamps(car, kind)


static func glow_paint(tint: Color, energy := GLOW) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = WorldGrade.hot(tint, energy)
	paint.emission_enabled = true
	paint.emission = tint
	paint.emission_energy_multiplier = energy
	return paint


static func dull_paint(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tint.darkened(0.55)
	paint.emission_enabled = true
	paint.emission = tint
	paint.emission_energy_multiplier = 0.08
	return paint


static func _mesh_of(b: PoiBuilder) -> Mesh:
	var mesh := ArrayMesh.new()
	var first := true
	for tier: int in [PoiBuilder.Tier.SHELL, PoiBuilder.Tier.DETAIL]:
		var key: int = tier * 4 + PoiMaterials.Coat.MATTE
		if not b.bins.has(key):
			continue
		var arrays: Array = b.bins[key].arrays()
		if arrays[Mesh.ARRAY_VERTEX] == null or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, PoiMaterials.coat(PoiMaterials.Coat.MATTE))
		first = false
	if first:
		var stub := BoxMesh.new()
		stub.size = Vector3(0.2, 0.2, 0.2)
		return stub
	return mesh


static func _solids(car: AnimatableBody3D, kind: Kind) -> void:
	var length: float = LENGTH[kind]
	var deck: float = DECK[kind]
	_box(car, "Deck", Vector3(0, deck - 0.08, 0), Vector3(WIDTH - 0.12, 0.16, length - 0.2))
	_box(car, "SillL", Vector3(-(WIDTH * 0.5 - 0.06), deck + 0.18, 0), Vector3(0.12, 0.36, length - 0.3))
	_box(car, "SillR", Vector3(WIDTH * 0.5 - 0.06, deck + 0.18, 0), Vector3(0.12, 0.36, length - 0.3))
	match kind:
		Kind.LOCO:
			_box(car, "Hood", Vector3(0, 2.35, -2.4), Vector3(2.5, 1.5, 9.2))
			_box(car, "CabFloor", Vector3(0, deck - 0.08, 5.15), Vector3(2.5, 0.16, 4.2))
			_box(car, "CabL", Vector3(-1.28, 2.85, 5.15), Vector3(0.14, 2.5, 4.3))
			_box(car, "CabR", Vector3(1.28, 2.85, 5.15), Vector3(0.14, 2.5, 4.3))
			_box(car, "CabFront", Vector3(0, 2.85, 3.05), Vector3(2.5, 2.5, 0.14))
			_box(car, "CabRoof", Vector3(0, 4.15, 5.15), Vector3(2.7, 0.14, 4.4))
			_box(car, "Nose", Vector3(0, 1.7, -7.5), Vector3(2.6, 1.8, 1.4))
		Kind.FLATBED:
			_box(car, "BulkL", Vector3(0, deck + 0.55, -(length * 0.5 - 0.18)), Vector3(WIDTH - 0.2, 1.1, 0.16))
			_box(car, "BulkR", Vector3(0, deck + 0.55, length * 0.5 - 0.18), Vector3(WIDTH - 0.2, 1.1, 0.16))
		Kind.BOXCAR:
			_box(car, "WallL", Vector3(-(WIDTH * 0.5 - 0.08), deck + 1.45, 0), Vector3(0.16, 2.9, length - 0.3))
			_box(car, "WallR", Vector3(WIDTH * 0.5 - 0.08, deck + 1.45, 0), Vector3(0.16, 2.9, length - 0.3))
			_box(car, "Roof", Vector3(0, deck + 2.95, 0), Vector3(WIDTH - 0.1, 0.16, length - 0.2))
			# Walk-through ends: posts, not a shut door.
			for z: float in [-(length * 0.5 - 0.12), length * 0.5 - 0.12]:
				_box(car, "PostL", Vector3(-1.15, deck + 1.4, z), Vector3(0.28, 2.8, 0.18))
				_box(car, "PostR", Vector3(1.15, deck + 1.4, z), Vector3(0.28, 2.8, 0.18))
				_box(car, "Lintel", Vector3(0, deck + 2.7, z), Vector3(2.5, 0.28, 0.18))
		Kind.CABOOSE:
			_box(car, "Tank", Vector3(0, 2.15, -1.6), Vector3(2.4, 1.9, 7.4))
			_box(car, "CabinFloor", Vector3(0, deck - 0.08, 4.15), Vector3(2.4, 0.16, 3.2))
			_box(car, "CabinL", Vector3(-1.22, 2.55, 4.15), Vector3(0.14, 2.3, 3.3))
			_box(car, "CabinR", Vector3(1.22, 2.55, 4.15), Vector3(0.14, 2.3, 3.3))
			_box(car, "CabinRear", Vector3(0, 2.55, 5.75), Vector3(2.5, 2.3, 0.14))
			_box(car, "CabinRoof", Vector3(0, 3.75, 4.15), Vector3(2.6, 0.14, 3.4))


static func _box(car: AnimatableBody3D, named: String, mid: Vector3, size: Vector3) -> void:
	var holder := CollisionShape3D.new()
	holder.name = named
	var shape := BoxShape3D.new()
	shape.size = size
	holder.shape = shape
	holder.position = mid
	car.add_child(holder)


static func _lamps(car: AnimatableBody3D, kind: Kind) -> void:
	if kind == Kind.LOCO:
		var beam := SpotLight3D.new()
		beam.name = "Headlamp"
		beam.light_color = Color("fff1c2")
		beam.light_energy = 0.0
		beam.spot_range = 72.0
		beam.spot_angle = 28.0
		beam.shadow_enabled = false
		beam.position = Vector3(0, 2.55, -8.05)
		car.add_child(beam)
		_lens(car, "HeadLens", Vector3(0, 2.55, -8.18), 0.22, WARM)
		_lens(car, "GaugeA", Vector3(-0.35, 2.55, 3.35), 0.07, Color("7CFFB2"))
		_lens(car, "GaugeB", Vector3(0.0, 2.55, 3.35), 0.07, MUSTARD)
		_lens(car, "GaugeC", Vector3(0.35, 2.55, 3.35), 0.07, Color("ff6a4a"))
		_lens(car, "DitchL", Vector3(-0.85, 1.55, -8.05), 0.1, WARM)
		_lens(car, "DitchR", Vector3(0.85, 1.55, -8.05), 0.1, WARM)
	elif kind == Kind.CABOOSE:
		_lens(car, "Marker", Vector3(0, 2.15, 6.05), 0.12, Color("ff3a28"))
		var tail := OmniLight3D.new()
		tail.name = "MarkerLight"
		tail.light_color = Color("ff3a28")
		tail.light_energy = 1.4
		tail.omni_range = 8.0
		tail.position = Vector3(0, 2.15, 6.05)
		car.add_child(tail)


static func _lens(car: Node3D, named: String, at: Vector3, radius: float, tint: Color) -> void:
	var lens := MeshInstance3D.new()
	lens.name = named
	var glass := SphereMesh.new()
	glass.radius = radius
	glass.height = radius * 1.15
	glass.radial_segments = 12
	glass.rings = 6
	lens.mesh = glass
	lens.position = at
	lens.material_override = dull_paint(tint)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(lens)


static func _loco(b: PoiBuilder) -> void:
	var length: float = LENGTH[Kind.LOCO]
	b.box(Vector3(0, 1.05, 0), Vector3(2.7, 0.55, length - 0.4), CHAR)
	b.box(Vector3(0, 1.55, 0), Vector3(WIDTH, 0.18, length - 0.15), STEEL_DARK)
	b.box(Vector3(0, 2.35, -2.35), Vector3(2.45, 1.55, 9.0), NAVY)
	b.box(Vector3(0, 3.18, -2.35), Vector3(2.15, 0.16, 8.6), NAVY_DARK)
	b.box(Vector3(0, 2.35, -2.35), Vector3(2.52, 0.22, 9.05), ORANGE)
	b.box(Vector3(0, 1.72, -7.55), Vector3(2.55, 1.7, 1.35), NAVY)
	b.box(Vector3(0, 2.55, -8.05), Vector3(0.7, 0.42, 0.18), CHAR)
	# Cab with glass openings, walk-in from the rear.
	b.box(Vector3(0, 2.9, 5.15), Vector3(2.72, 2.55, 4.35), CREAM)
	b.box(Vector3(0, 4.22, 5.15), Vector3(2.85, 0.16, 4.5), NAVY)
	b.box(Vector3(-1.28, 2.85, 5.15), Vector3(0.12, 1.15, 1.6), Color("3d7391"))
	b.box(Vector3(1.28, 2.85, 5.15), Vector3(0.12, 1.15, 1.6), Color("3d7391"))
	b.box(Vector3(0, 2.85, 3.05), Vector3(1.5, 1.15, 0.1), Color("3d7391"))
	b.box(Vector3(0, 1.7, 5.15), Vector3(2.5, 0.12, 4.1), TIMBER)
	# Cab desk and levers, solid enough to read as controls.
	b.use(PoiBuilder.Tier.DETAIL)
	b.box(Vector3(0, 2.15, 3.45), Vector3(2.1, 0.7, 0.55), CHAR)
	b.box(Vector3(-0.55, 2.62, 3.45), Vector3(0.12, 0.42, 0.12), ORANGE)  # throttle
	b.box(Vector3(0.0, 2.62, 3.45), Vector3(0.12, 0.42, 0.12), RED)  # brake
	b.box(Vector3(0.55, 2.62, 3.45), Vector3(0.12, 0.42, 0.12), MUSTARD)  # horn
	b.box(Vector3(0.85, 2.48, 3.55), Vector3(0.1, 0.28, 0.1), STEEL)  # lamp
	b.use(PoiBuilder.Tier.SHELL)
	for z: float in [-5.4, -1.6, 2.2]:
		b.box(Vector3(-1.28, 2.45, z), Vector3(0.08, 0.55, 1.1), STEEL_DARK)
		b.box(Vector3(1.28, 2.45, z), Vector3(0.08, 0.55, 1.1), STEEL_DARK)
	b.box(Vector3(0, 3.55, -6.6), Vector3(0.18, 0.7, 0.18), CHAR)  # stack
	b.turned([Vector2(0.16, 0), Vector2(0.2, 0.12), Vector2(0.12, 0.55), Vector2(0, 0.62)], 10, [CHAR], Vector3(0, 3.35, -6.6))


static func _flatbed(b: PoiBuilder) -> void:
	var length: float = LENGTH[Kind.FLATBED]
	b.box(Vector3(0, 0.95, 0), Vector3(2.55, 0.28, length - 0.3), CHAR)
	b.box(Vector3(0, DECK[Kind.FLATBED] - 0.06, 0), Vector3(WIDTH, 0.14, length - 0.1), TIMBER)
	for k in 9:
		var z := lerpf(-(length * 0.5 - 0.6), length * 0.5 - 0.6, float(k) / 8.0)
		b.box(Vector3(0, DECK[Kind.FLATBED] + 0.02, z), Vector3(WIDTH - 0.08, 0.04, 0.18), TIMBER_DARK)
	b.box(Vector3(0, DECK[Kind.FLATBED] + 0.55, -(length * 0.5 - 0.12)), Vector3(WIDTH - 0.15, 1.05, 0.14), STEEL_DARK)
	b.box(Vector3(0, DECK[Kind.FLATBED] + 0.55, length * 0.5 - 0.12), Vector3(WIDTH - 0.15, 1.05, 0.14), STEEL_DARK)
	for z: float in [-4.2, 0.0, 4.2]:
		b.box(Vector3(-(WIDTH * 0.5 - 0.08), DECK[Kind.FLATBED] + 0.45, z), Vector3(0.1, 0.9, 0.1), STEEL)
		b.box(Vector3(WIDTH * 0.5 - 0.08, DECK[Kind.FLATBED] + 0.45, z), Vector3(0.1, 0.9, 0.1), STEEL)
	b.box(Vector3(0, 0.72, 0), Vector3(0.28, 0.22, length - 1.2), STEEL_DARK)


static func _boxcar(b: PoiBuilder) -> void:
	var length: float = LENGTH[Kind.BOXCAR]
	var deck: float = DECK[Kind.BOXCAR]
	b.box(Vector3(0, 0.95, 0), Vector3(2.55, 0.28, length - 0.3), CHAR)
	b.box(Vector3(0, deck - 0.06, 0), Vector3(WIDTH, 0.14, length - 0.08), TIMBER)
	b.box(Vector3(-(WIDTH * 0.5 - 0.06), deck + 1.45, 0), Vector3(0.14, 2.9, length - 0.2), RED)
	b.box(Vector3(WIDTH * 0.5 - 0.06, deck + 1.45, 0), Vector3(0.14, 2.9, length - 0.2), RED)
	b.box(Vector3(0, deck + 2.95, 0), Vector3(WIDTH + 0.08, 0.16, length), RED_DARK)
	b.box(Vector3(0, deck + 1.45, 0), Vector3(WIDTH - 0.3, 2.7, length - 0.5), Color("c45a48"))
	# Sliding doors parked open so the car is a walk-through.
	b.box(Vector3(-(WIDTH * 0.5 + 0.02), deck + 1.4, -2.4), Vector3(0.1, 2.5, 2.3), RED_DARK)
	b.box(Vector3(WIDTH * 0.5 + 0.02, deck + 1.4, 2.4), Vector3(0.1, 2.5, 2.3), RED_DARK)
	for z: float in [-(length * 0.5 - 0.1), length * 0.5 - 0.1]:
		b.box(Vector3(-1.2, deck + 1.4, z), Vector3(0.28, 2.8, 0.16), RED_DARK)
		b.box(Vector3(1.2, deck + 1.4, z), Vector3(0.28, 2.8, 0.16), RED_DARK)
		b.box(Vector3(0, deck + 2.72, z), Vector3(2.55, 0.28, 0.16), RED_DARK)
	b.use(PoiBuilder.Tier.DETAIL)
	for k in 6:
		var z := lerpf(-5.5, 5.5, float(k) / 5.0)
		b.box(Vector3(-(WIDTH * 0.5 + 0.02), deck + 1.45, z), Vector3(0.04, 2.6, 0.08), RED_DARK)
		b.box(Vector3(WIDTH * 0.5 + 0.02, deck + 1.45, z), Vector3(0.04, 2.6, 0.08), RED_DARK)
	b.use(PoiBuilder.Tier.SHELL)


static func _caboose(b: PoiBuilder) -> void:
	var length: float = LENGTH[Kind.CABOOSE]
	var deck: float = DECK[Kind.CABOOSE]
	b.box(Vector3(0, 0.95, 0), Vector3(2.55, 0.28, length - 0.3), CHAR)
	b.box(Vector3(0, deck - 0.06, 0), Vector3(WIDTH, 0.14, length - 0.1), STEEL_DARK)
	# Tank barrel.
	b.turned([Vector2(0.0, -3.5), Vector2(1.15, -3.5), Vector2(1.22, -3.2), Vector2(1.22, 0.4), Vector2(1.15, 0.7), Vector2(0.0, 0.7)], 14,
		[RUST, RUST, MUSTARD, RUST, RUST], Vector3(0, 2.15, -1.5), Basis(Vector3.RIGHT, PI * 0.5))
	b.box(Vector3(0, 2.15, -1.5), Vector3(0.18, 0.18, 4.4), STEEL)
	b.box(Vector3(0, 3.4, -1.5), Vector3(0.55, 0.22, 0.55), STEEL_DARK)
	# Cupola caboose at the rear.
	b.box(Vector3(0, 2.55, 4.15), Vector3(2.6, 2.35, 3.35), RED)
	b.box(Vector3(0, 3.85, 4.15), Vector3(1.5, 0.7, 1.5), RED_DARK)
	b.box(Vector3(0, 4.25, 4.15), Vector3(1.65, 0.12, 1.65), CHAR)
	b.box(Vector3(-1.22, 2.7, 4.15), Vector3(0.1, 0.9, 1.1), Color("3d7391"))
	b.box(Vector3(1.22, 2.7, 4.15), Vector3(0.1, 0.9, 1.1), Color("3d7391"))
	b.box(Vector3(0, 2.15, 5.85), Vector3(0.28, 0.28, 0.12), CHAR)


static func _bogies(b: PoiBuilder, length: float) -> void:
	b.use(PoiBuilder.Tier.DETAIL)
	var span := length * 0.5 - 1.7
	for z: float in [-span, span]:
		b.box(Vector3(0, 0.62, z), Vector3(2.15, 0.22, 2.3), CHAR)
		for x: float in [-0.82, 0.82]:
			for dz: float in [-0.7, 0.7]:
				b.turned([Vector2(0, -0.09), Vector2(WHEEL, -0.09), Vector2(WHEEL, 0.09), Vector2(0, 0.09)], 12,
					[BLACK], Vector3(x, RAIL_HEAD + WHEEL, z + dz), Basis(Vector3.BACK, PI * 0.5))
	b.box(Vector3(0, 0.85, -(length * 0.5 + 0.15)), Vector3(0.28, 0.22, 0.55), STEEL_DARK)
	b.box(Vector3(0, 0.85, length * 0.5 + 0.15), Vector3(0.28, 0.22, 0.55), STEEL_DARK)
	b.use(PoiBuilder.Tier.SHELL)
