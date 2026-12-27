class_name WorldPropShapes
extends RefCounted
## The things that stand about by the roads, each one mesh in the landmarks' own colours and
## materials, to be drawn many times over. Fronts face +z and y = 0 is the ground.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Coat := PoiMaterials.Coat
const DRAWN := PoiBuilder.DRAW_SKYLINE | PoiBuilder.DRAW_SHELL | PoiBuilder.DRAW_DETAIL
const HAY := Color("d9ab45")
const STEEL_LAMP := Vector3(0, 6.55, 2.25)
const TIMBER_LAMP := Vector3(0, 3.95, 0.95)
## Where the light comes out of each kind of lamp.
const HEADS: Dictionary[StringName, Vector3] = {&"lamp": STEEL_LAMP, &"timber_lamp": TIMBER_LAMP}
## How a pile of crates and a few drums stand. Up close they are the real ones: roadside_live.gd.
const CRATES: Array[Transform3D] = [
	Transform3D(Basis(Vector3(0.995, 0, -0.0998), Vector3.UP, Vector3(0.0998, 0, 0.995)), Vector3(-0.62, 0, 0)),
	Transform3D(Basis(Vector3(0.9902, 0, 0.1395), Vector3.UP, Vector3(-0.1395, 0, 0.9902)), Vector3(0.62, 0, 0.1)),
	Transform3D(Basis(Vector3(0.9211, 0, -0.3894), Vector3.UP, Vector3(0.3894, 0, 0.9211)), Vector3(-0.35, 1.02, 0.02)),
]
const DRUMS: Array[Transform3D] = [
	Transform3D(Basis.IDENTITY, Vector3(-0.68, 0, 0)), Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.32)), Transform3D(Basis.IDENTITY, Vector3(0.62, 0, 0.1)),
]
const KINDS: Array[StringName] = [
	&"lamp", &"timber_lamp", &"lamp_bulb", &"timber_lamp_bulb", &"beacon", &"beacon_bulb",
	&"chevron", &"bend", &"bend_left", &"limit", &"route", &"log_rail",
	&"jersey", &"sawhorse", &"cone", &"crates", &"pallets", &"drums",
	&"hay", &"mailbox", &"logs", &"split_fence", &"field_fence", &"boulders", &"red_boulders", &"saguaros", &"buoys",
]


## The arrays of every mesh, by kind and then skin. Safe on a worker thread.
static func work_out(field: WorldField) -> Dictionary[StringName, PoiBuilder]:
	var made: Dictionary[StringName, PoiBuilder] = {}
	var nowhere := {"x": 0.0, "z": 0.0, "height": 0.0}
	for kind in KINDS:
		made[kind] = PoiBuilder.new(field, nowhere, DRAWN)
		_draw(made[kind], kind)
	for id in WorldPropSigns.HALF_WIDE:
		made[id] = PoiBuilder.new(field, nowhere, DRAWN)
		WorldPropSigns.draw(made[id], id)
	return made


## Main thread only.
static func mesh_of(b: PoiBuilder) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in b.bins:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.bins[key].arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, PoiMaterials.coat(key % 4 as PoiMaterials.Coat))
	return mesh


static func _draw(b: PoiBuilder, kind: StringName) -> void:
	match kind:
		&"lamp":
			b.box(Vector3(0, -0.3, 0), Vector3(0.5, 1.3, 0.5), P.CONCRETE)
			b.turned([Vector2(0.17, 0.3), Vector2(0.1, 0.8), Vector2(0.08, 6.2), Vector2(0, 6.25)], 8, [P.STEEL_DARK])
			b.bar(Vector3(0, 6.1, 0), Vector3(0, 6.68, 1.7), 0.1, 0.1, P.STEEL_DARK)
			b.box(STEEL_LAMP + Vector3(0, 0.13, -0.05), Vector3(0.46, 0.18, 1.1), P.CHARCOAL)
		&"lamp_bulb":
			b.box(STEEL_LAMP, Vector3(0.36, 0.12, 0.84), Color.WHITE)
		&"timber_lamp":
			b.box(Vector3(0, 1.85, 0), Vector3(0.28, 5.3, 0.28), P.TIMBER_DARK)
			b.box(Vector3(0, 4.35, 0.42), Vector3(0.18, 0.18, 1.35), P.TIMBER)
			b.bar(Vector3(0, 3.65, 0.08), Vector3(0, 4.28, 0.68), 0.12, 0.12, P.TIMBER)
			b.turned([Vector2(0.34, 0), Vector2(0.06, 0.24), Vector2(0, 0.24)], 8, [P.CHARCOAL], TIMBER_LAMP + Vector3.UP * 0.16)
			b.turned([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.05), Vector2(0, 0.05)], 8, [P.CHARCOAL], TIMBER_LAMP + Vector3.DOWN * 0.24)
		&"timber_lamp_bulb":
			b.turned([Vector2(0.15, 0), Vector2(0.18, 0.36)], 8, [Color.WHITE], TIMBER_LAMP + Vector3.DOWN * 0.19)
		&"beacon":
			b.turned([Vector2(0.26, -0.5), Vector2(0.26, 0.12), Vector2(0, 0.12)], 8, [P.CHARCOAL])
		&"beacon_bulb":
			b.turned([Vector2(0.22, 0.12), Vector2(0.22, 0.42), Vector2(0.12, 0.58), Vector2(0, 0.62)], 8, [Color.WHITE])
		&"chevron":
			_post(b, 0.0, 1.0)
			b.box(Vector3(0, 1.5, 0), Vector3(1.0, 1.25, 0.12), P.CHARCOAL)
			b.box(Vector3(0, 1.5, 0), Vector3(0.88, 1.13, 0.16), P.MUSTARD)
			for way: float in [-1.0, 1.0]:
				b.bar(Vector3(-0.2, 1.5 + way * 0.44, 0), Vector3(0.24, 1.5 - way * 0.05, 0), 0.2, 0.26, P.CHARCOAL)
		&"bend", &"bend_left":
			_post(b, 0.0, 1.6)
			var way := -1.0 if kind == &"bend_left" else 1.0
			var turn := Basis(Vector3.BACK, PI * 0.25)
			b.box(Vector3(0, 2.4, 0.07), Vector3(1.24, 1.24, 0.06), P.CHARCOAL, turn)
			b.box(Vector3(0, 2.4, 0.09), Vector3(1.12, 1.12, 0.06), P.MUSTARD, turn)
			b.box(Vector3(way * -0.16, 2.2, 0.13), Vector3(0.14, 0.5, 0.04), P.CHARCOAL)
			b.bar(Vector3(way * -0.16, 2.4, 0.13), Vector3(way * 0.12, 2.66, 0.13), 0.04, 0.14, P.CHARCOAL)
			b.prism([Vector2(way * -0.04, 2.72), Vector2(way * 0.2, 2.48), Vector2(way * 0.28, 2.82)], 0.11, 0.15, P.CHARCOAL, false)
		&"limit":
			_post(b, 0.0, 1.6)
			b.box(Vector3(0, 2.25, 0.07), Vector3(1.16, 1.46, 0.06), P.CHARCOAL)
			b.box(Vector3(0, 2.25, 0.09), Vector3(1.06, 1.36, 0.06), P.WHITE)
			b.letter("SPEED", Vector3(0, 2.72, 0.12), 0.2, P.CHARCOAL)
			b.letter("55", Vector3(0, 2.13, 0.12), 0.62, P.CHARCOAL)
		&"route":
			_post(b, 0.0, 1.6)
			var shield: Array[Vector2] = [Vector2(0, 1.6), Vector2(0.56, 1.98), Vector2(0.64, 2.5), Vector2(0.5, 2.9), Vector2(-0.5, 2.9), Vector2(-0.64, 2.5), Vector2(-0.56, 1.98)]
			b.prism(shield, 0.04, 0.1, P.WHITE, false)
			var inner: Array[Vector2] = []
			for spot in shield:
				inner.append((spot - Vector2(0, 2.32)) * 0.87 + Vector2(0, 2.32))
			b.prism(inner, 0.04, 0.13, P.NAVY, false)
			b.box(Vector3(0, 2.68, 0.13), Vector3(0.88, 0.2, 0.03), P.RED)
			b.letter("91", Vector3(0, 2.26, 0.13), 0.44, P.WHITE)
		&"log_rail":
			# One step of rail along z, stretched to fit like the steel one.
			b.box(Vector3(0, 0.62, 0), Vector3(0.2, 0.24, 1.0), P.TIMBER)
			b.box(Vector3(0.12, 0.0, 0), Vector3(0.24, 1.7, 0.03), P.TIMBER_DARK)
		&"jersey":
			_jersey(b)
		&"sawhorse":
			for x: float in [-0.95, 0.95]:
				for way: float in [-1.0, 1.0]:
					b.bar(Vector3(x, -0.1, way * 0.38), Vector3(x, 1.15, 0), 0.1, 0.1, P.WHITE)
				b.box(Vector3(x, 1.2, 0), Vector3(0.16, 0.12, 0.16), P.CHARCOAL)
				b.skin = Coat.GLOW
				b.turned([Vector2(0.1, 0), Vector2(0.1, 0.16), Vector2(0, 0.22)], 8, [P.ORANGE], Vector3(x, 1.26, 0))
				b.skin = Coat.MATTE
			for y: float in [0.55, 0.95]:
				for k in 6:
					b.box(Vector3(-1.05 + k * 0.42, y, 0.16 if y < 0.8 else 0.08), Vector3(0.42, 0.26, 0.08), P.ORANGE if k % 2 else P.WHITE)
		&"cone":
			b.box(Vector3(0, 0.03, 0), Vector3(0.46, 0.14, 0.46), P.ORANGE.darkened(0.15))
			b.turned([Vector2(0.18, 0.1), Vector2(0.135, 0.3), Vector2(0.09, 0.52), Vector2(0.04, 0.78), Vector2(0, 0.78)], 8, [P.ORANGE, P.WHITE, P.ORANGE, P.ORANGE])
		&"crates":
			for stand in CRATES:
				_crate(b, stand, PoiParts.CRATE, P.TIMBER_LIGHT)
		&"pallets":
			for k in 4:
				var turn := Basis(Vector3.UP, 0.08 * (k % 3 - 1))
				for z: float in [-0.48, 0.0, 0.48]:
					b.box(Vector3(0, 0.05 + k * 0.17, 0) + turn * Vector3(0, 0, z), Vector3(1.2, 0.1, 0.12), P.TIMBER_DARK, turn)
				for x in 5:
					b.box(Vector3(0, 0.125 + k * 0.17, 0) + turn * Vector3(-0.5 + x * 0.25, 0, 0), Vector3(0.18, 0.045, 1.12), P.TIMBER_LIGHT, turn)
		&"drums":
			for stand in DRUMS:
				_drum(b, stand.origin, P.RED)
		&"hay":
			for bale: Array in [[Vector3(-1.1, 0.72, 0), 0.2], [Vector3(1.0, 0.72, 0.4), -0.5]]:
				var turn := Basis(Vector3.UP, bale[1]) * Basis(Vector3.BACK, PI * 0.5)
				b.turned([Vector2(0, -0.75), Vector2(0.5, -0.75), Vector2(0.8, -0.75), Vector2(0.8, 0.75), Vector2(0.5, 0.75), Vector2(0, 0.75)], 12, [HAY.darkened(0.25), HAY.darkened(0.1), HAY, HAY.darkened(0.1), HAY.darkened(0.25)], bale[0], turn)
		&"mailbox":
			draw_mailbox(b, true)
		&"logs":
			for row in 3:
				for k in 4 - row:
					var x := (k - (3 - row) * 0.5) * 0.56
					var y := 0.26 + row * 0.48
					b.turned([Vector2(0, -1.7), Vector2(0.28, -1.7), Vector2(0.28, 1.7), Vector2(0, 1.7)], 8, [P.TIMBER_LIGHT, P.TIMBER_DARK if (k + row) % 2 else P.TIMBER, P.TIMBER_LIGHT], Vector3(0, y, x), Basis(Vector3.BACK, PI * 0.5))
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.2, 1.2]:
					b.box(Vector3(x, 0.35, z), Vector3(0.14, 1.3, 0.14), P.TIMBER_DARK)
		&"split_fence":
			b.box(Vector3(-1.5, 0.3, 0), Vector3(0.2, 1.8, 0.2), P.TIMBER_DARK)
			b.box(Vector3(1.5, 0.3, 0), Vector3(0.2, 1.8, 0.2), P.TIMBER_DARK)
			for y: float in [0.45, 0.9]:
				b.bar(Vector3(-1.65, y, 0.03), Vector3(1.65, y + 0.07, -0.03), 0.12, 0.17, P.TIMBER_LIGHT)
		&"field_fence":
			# One step along z, stretched to meet its neighbours.
			b.box(Vector3(0, 0.45, 0), Vector3(0.14, 1.7, 0.018), P.TIMBER)
			b.box(Vector3(0, 0.45, -0.49), Vector3(0.14, 1.7, 0.018), P.TIMBER)
			for y: float in [0.5, 1.05]:
				b.box(Vector3(0, y, 0), Vector3(0.06, 0.13, 1.0), P.CREAM)
		&"boulders":
			_rocks(b, P.STONE, P.STONE_LIGHT)
		&"red_boulders":
			_rocks(b, WorldShapes.RED_STONE, P.RUST)
		&"saguaros":
			_saguaro(b, Vector3(-1.1, 0, 0), 6.4, 0.3)
			_saguaro(b, Vector3(1.6, 0, 0.7), 4.3, 2.0)
			b.turned([Vector2(0.4, -0.4), Vector2(0.62, 0.3), Vector2(0.5, 0.75), Vector2(0, 0.95)], 8, [WorldShapes.CACTUS.lightened(0.1)], Vector3(0.3, 0, 1.2))
			b.box(Vector3(0.3, 0.98, 1.2), Vector3(0.26, 0.14, 0.26), Color("ff5d7a"))
			b.turned([Vector2(0.7, -0.5), Vector2(0.75, 0.2), Vector2(0.4, 0.6), Vector2(0, 0.66)], 5, [WorldShapes.RED_STONE], Vector3(-0.2, 0, -1.1))
		&"buoys":
			for k in 3:
				b.box(Vector3(-0.8 + k * 0.05, 0.24 + k * 0.5, -0.1), Vector3(1.1, 0.42, 0.72), P.TIMBER_LIGHT if k % 2 else P.TIMBER, Basis(Vector3.UP, 0.1 * (k - 1)))
				b.box(Vector3(-0.8 + k * 0.05, 0.24 + k * 0.5, -0.1), Vector3(0.9, 0.3, 0.76), P.SOIL, Basis(Vector3.UP, 0.1 * (k - 1)))
			for spot: Array in [[Vector3(0.5, 0.26, 0.2), P.RED], [Vector3(0.95, 0.26, -0.35), P.MUSTARD], [Vector3(0.25, 0.26, 0.75), P.WHITE]]:
				b.turned([Vector2(0.0, -0.32), Vector2(0.24, -0.2), Vector2(0.3, 0.05), Vector2(0.22, 0.32), Vector2(0.06, 0.4), Vector2(0.06, 0.6), Vector2(0, 0.6)], 9, [spot[1], spot[1], P.WHITE if spot[1] != P.WHITE else P.NAVY, spot[1], P.CHARCOAL], spot[0])


## The open end shows what is inside, unless the door is on.
static func draw_mailbox(b: PoiBuilder, shut: bool) -> void:
	b.box(Vector3(0, 0.3, 0), Vector3(0.14, 1.7, 0.14), P.TIMBER)
	b.box(Vector3(0, 1.22, 0.05), Vector3(0.34, 0.26, 0.66), P.SKY)
	b.turned([Vector2(0.17, -0.33), Vector2(0.17, 0.33), Vector2(0, 0.33)], 10, [P.SKY], Vector3(0, 1.35, 0.05), Basis(Vector3.RIGHT, PI * 0.5))
	b.box(Vector3(0.2, 1.5, -0.05), Vector3(0.03, 0.34, 0.16), P.RED)
	b.box(Vector3(0, 1.25, 0.381), Vector3(0.28, 0.28, 0.01), P.CHARCOAL)
	if shut:
		draw_mail_door(b, Vector3(0, 1.1, 0.4))


## Its foot, where it hinges, is here.
static func draw_mail_door(b: PoiBuilder, foot: Vector3) -> void:
	b.box(foot + Vector3(0, 0.2, 0), Vector3(0.36, 0.4, 0.03), P.SKY.darkened(0.12))
	b.box(foot + Vector3(0, 0.34, 0.03), Vector3(0.1, 0.05, 0.04), P.CHARCOAL)


static func _post(b: PoiBuilder, x: float, foot: float) -> void:
	b.box(Vector3(x, foot + 0.1, 0), Vector3(0.1, foot * 2.0 + 0.8, 0.08), P.STEEL_DARK)


static func _jersey(b: PoiBuilder) -> void:
	# The road-works profile, three metres long, with hazard blocks let into its faces.
	var low := 1.5
	var steps: Array[Array] = [[-0.3, 0.34, 0.12, 0.34], [0.12, 0.34, 0.38, 0.17], [0.38, 0.17, 0.95, 0.11]]
	for step in steps:
		b.hull(PoiBuilder.corners_of(Rect2(-low, -step[1], low * 2.0, step[1] * 2.0), step[0], Rect2(-low, -step[3], low * 2.0, step[3] * 2.0), step[2]), P.CONCRETE, false, P.CONCRETE.lightened(0.15))
	for k in 5:
		b.box(Vector3(-1.2 + k * 0.6, 0.78, 0), Vector3(0.32, 0.2, 0.31), P.RED if k % 2 else P.WHITE)


static func _crate(b: PoiBuilder, stand: Transform3D, size: float, tint: Color) -> void:
	var turn := stand.basis
	var mid := stand.origin + Vector3.UP * size * 0.5
	b.box(mid, Vector3.ONE * size * 0.94, tint, turn)
	for y: float in [-0.44, 0.44]:
		b.box(mid + Vector3.UP * y * size, Vector3(size, size * 0.13, size), P.TIMBER_DARK, turn)
	for x: float in [-0.44, 0.44]:
		for z: float in [-0.44, 0.44]:
			b.box(mid + turn * Vector3(x, 0, z) * size, Vector3(size * 0.13, size * 0.76, size * 0.13), P.TIMBER_DARK, turn)


static func _drum(b: PoiBuilder, foot: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	b.turned([Vector2(0.29, 0), Vector2(0.29, 0.28), Vector2(0.32, 0.31), Vector2(0.29, 0.34), Vector2(0.29, 0.6), Vector2(0.32, 0.63), Vector2(0.29, 0.66), Vector2(0.29, 0.92), Vector2(0, 0.92)], 12,
		[tint, tint, tint, P.WHITE, tint, tint, tint, tint.darkened(0.2)], foot, turn)


static func _rocks(b: PoiBuilder, tint: Color, other: Color) -> void:
	for rock: Array in [[Vector3(-0.7, 0, 0), 1.5, 0.3, tint], [Vector3(1.3, 0, 0.5), 1.0, 1.4, other], [Vector3(0.6, 0, -1.0), 0.75, 2.2, tint], [Vector3(0.3, 0, 1.3), 0.5, 0.9, tint]]:
		var size: float = rock[1]
		var turn := Basis(Vector3.UP, rock[2]) * Basis.from_scale(Vector3(1.15, 1.0, 0.85))
		b.turned([Vector2(0.95, -0.7) * size, Vector2(1.05, 0.2) * size, Vector2(0.78, 0.72) * size, Vector2(0.3, 0.98) * size, Vector2(0, 1.0) * size], 6, [rock[3]], rock[0], turn)


static func _saguaro(b: PoiBuilder, foot: Vector3, tall: float, yaw: float) -> void:
	var tint := WorldShapes.CACTUS
	b.push(foot.x, 0, foot.z, rad_to_deg(yaw))
	b.turned([Vector2(0.36, -0.8), Vector2(0.44, tall * 0.5), Vector2(0.38, tall * 0.92), Vector2(0.2, tall * 0.985), Vector2(0, tall)], 8, [tint])
	for arm: Array in [[1.0, 0.36, 0.42], [-1.0, 0.5, 0.3]]:
		var y: float = tall * arm[1]
		var up: float = tall * arm[2]
		b.pipe(Vector3(0, y, 0), Vector3(arm[0] * 1.15, y + 0.12, 0), 0.25, tint)
		b.turned([Vector2(0.2, -0.2), Vector2(0.29, 0.1), Vector2(0.27, up * 0.9), Vector2(0, up)], 8, [tint], Vector3(arm[0] * 1.15, y, 0))
	b.pop()
