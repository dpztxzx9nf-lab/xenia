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
			# A tapered pole bolted to its footing, and an arm that bows out over the road.
			b.turned([Vector2(0.3, -0.95), Vector2(0.3, 0.28), Vector2(0.26, 0.33), Vector2(0, 0.33)], 14, [P.CONCRETE])
			b.box(Vector3(0, 0.35, 0), Vector3(0.4, 0.04, 0.4), P.STEEL_DARK)
			for k in 4:
				b.turned([Vector2(0.025, 0), Vector2(0.025, 0.07), Vector2(0, 0.07)], 6, [P.STEEL], Vector3(0.15 if k % 2 else -0.15, 0.37, 0.15 if k > 1 else -0.15))
			b.turned([Vector2(0.15, 0.37), Vector2(0.15, 0.95), Vector2(0.11, 1.05), Vector2(0.07, 5.6), Vector2(0.06, 5.9)], 12, [P.STEEL_DARK])
			b.box(Vector3(0, 0.68, 0.145), Vector3(0.12, 0.3, 0.02), P.CHARCOAL)
			var arm: Array[Vector3] = [Vector3(0, 5.85, 0), Vector3(0, 6.3, 0.12), Vector3(0, 6.58, 0.45), Vector3(0, 6.7, 0.95), Vector3(0, 6.72, 1.75)]
			for k in arm.size() - 1:
				b.pipe(arm[k], arm[k + 1], 0.05, P.STEEL_DARK, 10)
			# The head is a flat shell that thins toward its tip.
			b.hull([Vector3(-0.2, 6.6, 1.65), Vector3(0.2, 6.6, 1.65), Vector3(0.24, 6.6, 2.75), Vector3(-0.24, 6.6, 2.75), Vector3(-0.1, 6.79, 1.65), Vector3(0.1, 6.79, 1.65), Vector3(0.12, 6.7, 2.72), Vector3(-0.12, 6.7, 2.72)], P.CHARCOAL, false)
		&"lamp_bulb":
			b.box(STEEL_LAMP, Vector3(0.36, 0.12, 0.84), Color.WHITE)
		&"timber_lamp":
			b.turned([Vector2(0.17, -0.8), Vector2(0.15, 1.0), Vector2(0.125, 4.42), Vector2(0.08, 4.52), Vector2(0, 4.54)], 10, [P.TIMBER_DARK])
			b.pipe(Vector3(0, 4.35, -0.2), Vector3(0, 4.35, 1.08), 0.07, P.TIMBER, 9)
			b.bar(Vector3(0, 3.6, 0.08), Vector3(0, 4.3, 0.7), 0.1, 0.1, P.TIMBER)
			b.turned([Vector2(0.145, 4.24), Vector2(0.155, 4.35), Vector2(0.145, 4.46)], 10, [P.STEEL_DARK])
			# A lantern in a cage under a tin hat, on a chain from the arm.
			b.pipe(TIMBER_LAMP + Vector3.UP * 0.4, TIMBER_LAMP + Vector3.UP * 0.33, 0.02, P.STEEL_DARK, 6)
			b.turned([Vector2(0.12, 0.15), Vector2(0.32, 0.13), Vector2(0.33, 0.16), Vector2(0.17, 0.27), Vector2(0.07, 0.3), Vector2(0.06, 0.36), Vector2(0, 0.37)], 14, [P.CHARCOAL], TIMBER_LAMP)
			b.turned([Vector2(0, -0.26), Vector2(0.16, -0.26), Vector2(0.18, -0.23), Vector2(0.18, -0.19), Vector2(0, -0.19)], 14, [P.CHARCOAL], TIMBER_LAMP)
			for k in 4:
				var out := Vector3(cos(TAU * (k + 0.5) / 4.0), 0, sin(TAU * (k + 0.5) / 4.0))
				b.bar(TIMBER_LAMP + out * 0.175 + Vector3.DOWN * 0.22, TIMBER_LAMP + out * 0.2 + Vector3.UP * 0.18, 0.02, 0.02, P.CHARCOAL)
		&"timber_lamp_bulb":
			b.turned([Vector2(0.15, 0), Vector2(0.18, 0.36)], 8, [Color.WHITE], TIMBER_LAMP + Vector3.DOWN * 0.19)
		&"beacon":
			b.turned([Vector2(0.26, -0.5), Vector2(0.26, 0.12), Vector2(0, 0.12)], 8, [P.CHARCOAL])
		&"beacon_bulb":
			b.turned([Vector2(0.22, 0.12), Vector2(0.22, 0.42), Vector2(0.12, 0.58), Vector2(0, 0.62)], 8, [Color.WHITE])
		&"chevron":
			_post(b, 0.0, 2.0)
			_sheet(b, _rounded(1.0, 1.25, 0.07), Vector2(0, 1.5), P.CHARCOAL, P.MUSTARD)
			for way: float in [-1.0, 1.0]:
				b.prism([Vector2(-0.3, 1.5 + way * 0.5), Vector2(-0.02, 1.5 + way * 0.5), Vector2(0.32, 1.5), Vector2(0.04, 1.5)], 0.06, 0.071, P.CHARCOAL, false)
		&"bend", &"bend_left":
			_post(b, 0.0, 2.95)
			var way := -1.0 if kind == &"bend_left" else 1.0
			_sheet(b, _rounded(1.24, 1.24, 0.12, PI * 0.25), Vector2(0, 2.4), P.CHARCOAL, P.MUSTARD)
			b.box(Vector3(way * -0.16, 2.2, 0.075), Vector3(0.14, 0.5, 0.012), P.CHARCOAL)
			b.bar(Vector3(way * -0.17, 2.4, 0.075), Vector3(way * 0.12, 2.66, 0.075), 0.012, 0.14, P.CHARCOAL)
			b.prism([Vector2(way * -0.04, 2.72), Vector2(way * 0.2, 2.48), Vector2(way * 0.28, 2.82)], 0.069, 0.082, P.CHARCOAL, false)
		&"limit":
			_post(b, 0.0, 2.9)
			_sheet(b, _rounded(1.16, 1.46, 0.1), Vector2(0, 2.25), P.CHARCOAL, P.WHITE)
			b.letter("SPEED", Vector3(0, 2.72, 0.07), 0.2, P.CHARCOAL)
			b.letter("55", Vector3(0, 2.13, 0.07), 0.62, P.CHARCOAL)
		&"route":
			_post(b, 0.0, 2.8)
			# The shield's shoulders dip, its sides belly out and draw in to a point.
			var shield: Array[Vector2] = [Vector2(0, 1.6), Vector2(0.24, 1.72), Vector2(0.46, 1.9), Vector2(0.6, 2.14), Vector2(0.65, 2.4), Vector2(0.62, 2.62), Vector2(0.5, 2.9), Vector2(0, 2.9)]
			for k in range(6, 0, -1):
				shield.append(shield[k] * Vector2(-1, 1))
			_sheet(b, shield, Vector2.ZERO, P.WHITE, P.NAVY, Vector2(0, 2.32))
			b.prism([Vector2(-0.5, 2.6), Vector2(0.5, 2.6), Vector2(0.43, 2.8), Vector2(-0.43, 2.8)], 0.06, 0.071, P.RED, false)
			b.letter("91", Vector3(0, 2.24, 0.07), 0.46, P.WHITE)
		&"log_rail":
			# One step of rail along z, stretched to fit like the steel one.
			b.turned([Vector2(0, -0.5), Vector2(0.13, -0.5), Vector2(0.13, 0.5), Vector2(0, 0.5)], 10, [P.TIMBER_LIGHT, P.TIMBER, P.TIMBER_LIGHT], Vector3(0, 0.62, 0), Basis(Vector3.RIGHT, PI * 0.5))
			b.box(Vector3(0.16, 0.0, 0), Vector3(0.22, 1.66, 0.03), P.TIMBER_DARK)
			b.box(Vector3(0.05, 0.62, 0), Vector3(0.02, 0.3, 0.012), P.STEEL_DARK)
		&"jersey":
			_jersey(b)
		&"sawhorse":
			for x: float in [-0.95, 0.95]:
				for way: float in [-1.0, 1.0]:
					b.bar(Vector3(x, -0.1, way * 0.38), Vector3(x, 1.12, way * 0.03), 0.09, 0.05, P.WHITE)
				b.box(Vector3(x, 0.24, 0), Vector3(0.05, 0.05, 0.6), P.STEEL_DARK)
				b.box(Vector3(x, 1.15, 0), Vector3(0.14, 0.08, 0.14), P.CHARCOAL)
				# A round lamp on its own battery box.
				b.box(Vector3(x, 1.23, 0), Vector3(0.18, 0.12, 0.1), P.MUSTARD)
				b.turned([Vector2(0.1, -0.05), Vector2(0.115, -0.03), Vector2(0.115, 0.03), Vector2(0.1, 0.05)], 14, [P.CHARCOAL], Vector3(x, 1.39, 0), Basis(Vector3.RIGHT, PI * 0.5))
				b.skin = Coat.GLOW
				for way: float in [0.0, PI]:
					b.turned([Vector2(0.095, 0.045), Vector2(0.07, 0.075), Vector2(0, 0.09)], 14, [P.ORANGE], Vector3(x, 1.39, 0), Basis(Vector3.UP, way) * Basis(Vector3.RIGHT, PI * 0.5))
				b.skin = Coat.MATTE
			# Slanting stripes, as they are painted on.
			for row: Array in [[0.55, 0.23], [0.95, 0.11]]:
				var y: float = row[0]
				var z: float = row[1]
				b.box(Vector3(0, y, z), Vector3(2.5, 0.25, 0.03), P.WHITE)
				for k in 6:
					var from := -1.25 + k * 0.42
					b.prism([Vector2(from, y - 0.125), Vector2(from + 0.2, y - 0.125), Vector2(from + 0.4, y + 0.125), Vector2(from + 0.2, y + 0.125)], z - 0.019, z + 0.019, P.ORANGE, false)
		&"cone":
			b.hull(PoiBuilder.corners_of(Rect2(-0.23, -0.23, 0.46, 0.46), -0.04, Rect2(-0.2, -0.2, 0.4, 0.4), 0.06), P.CHARCOAL, false)
			b.turned([Vector2(0.17, 0.06), Vector2(0.15, 0.09), Vector2(0.115, 0.3), Vector2(0.09, 0.46), Vector2(0.075, 0.55), Vector2(0.055, 0.68), Vector2(0.035, 0.77), Vector2(0.02, 0.78), Vector2(0, 0.76)], 14, [P.ORANGE, P.ORANGE, P.WHITE, P.ORANGE, P.WHITE, P.ORANGE, P.ORANGE, P.CHARCOAL])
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
			PoiProps.round_bale(b, -1.1, 0.0, rad_to_deg(0.2), 0.0)
			PoiProps.round_bale(b, 1.0, 0.4, rad_to_deg(-0.5), 0.0)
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
			var barrel := PlantShapes.new()
			barrel.barrel_cactus(0.55)
			b.add(barrel.arrays(), Transform3D(Basis.IDENTITY, Vector3(0.3, 0, 1.2)))
			for k in 5:
				var out := Vector2.from_angle(k * TAU / 5.0) * 0.13
				PoiParts.flower(b, Vector3(0.3 + out.x, 0.97, 1.2 + out.y), Color("ff5d7a"))
			b.boulder(Vector3(-0.2, 0.05, -1.1), Vector3(1.0, 0.75, 0.9), WorldShapes.RED_STONE, WorldShapes.RED_STONE.lightened(0.16), 5)
		&"buoys":
			PoiProps.lobster_pots(b, -0.65, -0.1, 4.0, 0.0)
			for spot: Array in [[Vector3(0.75, 0.13, 0.45), P.RED, 0.4], [Vector3(1.05, 0.13, -0.3), P.MUSTARD, 1.9], [Vector3(0.35, 0.13, 0.8), P.ORANGE, 2.8]]:
				var place: Vector3 = spot[0]
				b.push(place.x, place.y, place.z, rad_to_deg(spot[2]))
				b.at = b.at * Transform3D(Basis(Vector3.RIGHT, 1.5), Vector3.ZERO)
				PoiProps.buoy(b, spot[1])
				b.pop()
## The open end shows what is inside, unless the door is on.
static func draw_mailbox(b: PoiBuilder, shut: bool) -> void:
	b.box(Vector3(0, 0.25, 0), Vector3(0.12, 1.6, 0.12), P.TIMBER)
	b.box(Vector3(0, 1.065, 0.05), Vector3(0.22, 0.05, 0.6), P.TIMBER)
	b.bar(Vector3(0, 0.72, 0.05), Vector3(0, 1.05, 0.26), 0.07, 0.07, P.TIMBER)
	# One bent sheet: flat under, straight sided, round over the top.
	var arch: Array[Vector2] = [Vector2(-0.17, 1.09), Vector2(0.17, 1.09)]
	for k in 9:
		arch.append(Vector2(cos(PI * k / 8.0) * 0.17, 1.35 + sin(PI * k / 8.0) * 0.17))
	b.prism(arch, -0.28, 0.38, P.SKY, false)
	for rim: float in [-0.27, 0.36]:
		for k in 8:
			b.bar(Vector3(arch[k + 2].x * 1.03, arch[k + 2].y, rim), Vector3(arch[k + 3].x * 1.03, arch[k + 3].y, rim), 0.03, 0.02, P.SKY.darkened(0.15))
	b.box(Vector3(0.183, 1.42, -0.05), Vector3(0.02, 0.36, 0.03), P.RED)
	b.box(Vector3(0.183, 1.55, 0.0), Vector3(0.02, 0.1, 0.12), P.RED)
	b.box(Vector3(0, 1.25, 0.381), Vector3(0.28, 0.28, 0.01), P.CHARCOAL)
	if shut:
		draw_mail_door(b, Vector3(0, 1.1, 0.4))


## Its foot, where it hinges, is here.
static func draw_mail_door(b: PoiBuilder, foot: Vector3) -> void:
	var arch: Array[Vector2] = [Vector2(foot.x - 0.175, foot.y), Vector2(foot.x + 0.175, foot.y)]
	for k in 9:
		arch.append(Vector2(foot.x + cos(PI * k / 8.0) * 0.175, foot.y + 0.25 + sin(PI * k / 8.0) * 0.175))
	b.prism(arch, foot.z - 0.015, foot.z + 0.015, P.SKY.darkened(0.12), false)
	b.box(foot + Vector3(0, 0.36, 0.03), Vector3(0.1, 0.03, 0.04), P.CHARCOAL)


## A folded steel post from under the ground to `top`, just behind the sheet.
static func _post(b: PoiBuilder, x: float, top: float) -> void:
	b.box(Vector3(x, top * 0.5 - 0.3, -0.035), Vector3(0.05, top + 0.6, 0.012), P.STEEL_DARK)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(x + way * 0.03, top * 0.5 - 0.3, -0.012), Vector3(0.012, top + 0.6, 0.05), P.STEEL_DARK)
		b.box(Vector3(x + way * 0.045, top * 0.5 - 0.3, 0.012), Vector3(0.03, top + 0.6, 0.01), P.STEEL_DARK)


## The corners of a sheet with rounded ones, about its middle.
static func _rounded(wide: float, tall: float, bend: float, turn := 0.0) -> Array[Vector2]:
	var outline: Array[Vector2] = []
	for corner in 4:
		var core := Vector2((wide * 0.5 - bend) * (1.0 if corner in [0, 3] else -1.0), (tall * 0.5 - bend) * (1.0 if corner < 2 else -1.0))
		for k in 4:
			outline.append((core + Vector2.from_angle(PI * 0.5 * (corner + k / 3.0)) * bend).rotated(turn))
	return outline


## A thin sign: its bare steel back, a painted border and a field inside it, held on by two bolts.
static func _sheet(b: PoiBuilder, outline: Array[Vector2], mid: Vector2, border: Color, field: Color, core := Vector2.ZERO) -> void:
	var outer: Array[Vector2] = []
	var inner: Array[Vector2] = []
	var low := INF
	var high := -INF
	for spot in outline:
		outer.append(spot + mid)
		inner.append((spot - core) * 0.92 + core + mid)
		low = minf(low, spot.y + mid.y)
		high = maxf(high, spot.y + mid.y)
	b.prism(outer, 0.018, 0.03, P.STEEL, false)
	b.prism(outer, 0.03, 0.055, border, false)
	b.prism(inner, 0.03, 0.063, field, false)
	for up: float in [0.17, 0.83]:
		b.turned([Vector2(0.022, 0), Vector2(0.018, 0.012), Vector2(0, 0.014)], 8, [P.STEEL], Vector3(0, lerpf(low, high, up), 0.063), Basis(Vector3.RIGHT, PI * 0.5))


static func _jersey(b: PoiBuilder) -> void:
	# A kerb, a slope and a steep face, with reflectors, and slots for the forks that set it down.
	var outline: Array[Vector2] = [Vector2(0.34, 0.09), Vector2(0.18, 0.34), Vector2(0.12, 0.9), Vector2(0.09, 0.95)]
	b.box(Vector3(0, -0.105, 0), Vector3(3.0, 0.39, 0.68), P.CONCRETE)
	for k in 3:
		b.hull(PoiBuilder.corners_of(Rect2(-1.5, -outline[k].x, 3.0, outline[k].x * 2.0), outline[k].y, Rect2(-1.5, -outline[k + 1].x, 3.0, outline[k + 1].x * 2.0), outline[k + 1].y), P.CONCRETE, false)
	for slot: float in [-0.8, 0.8]:
		b.box(Vector3(slot, 0.03, 0), Vector3(0.36, 0.1, 0.7), P.CHARCOAL)
	for mark: float in [-1.1, 0.0, 1.1]:
		b.box(Vector3(mark, 0.72, 0), Vector3(0.2, 0.08, 0.3), P.ORANGE)
	for end: float in [-1.5, 1.5]:
		b.box(Vector3(end, 0.5, 0), Vector3(0.05, 0.5, 0.06), P.STEEL_DARK)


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
	b.turned([Vector2(0.295, 0), Vector2(0.31, 0.012), Vector2(0.31, 0.03), Vector2(0.29, 0.045), Vector2(0.29, 0.28), Vector2(0.315, 0.3), Vector2(0.315, 0.32), Vector2(0.29, 0.34), Vector2(0.29, 0.6), Vector2(0.315, 0.62), Vector2(0.315, 0.64), Vector2(0.29, 0.66),
		Vector2(0.29, 0.88), Vector2(0.31, 0.895), Vector2(0.31, 0.92), Vector2(0.285, 0.92), Vector2(0.28, 0.895), Vector2(0, 0.895)], 16,
		[tint, tint, tint, tint, tint, tint, tint, P.WHITE, tint, tint, tint, tint, tint, tint, tint, tint.darkened(0.2)], foot, turn)
	for bung: Array in [[Vector3(0.18, 0.895, 0.05), 0.045], [Vector3(-0.16, 0.895, -0.09), 0.028]]:
		b.turned([Vector2(bung[1], 0), Vector2(bung[1], 0.02), Vector2(0, 0.02)], 8, [P.STEEL_DARK], foot + turn * (bung[0] as Vector3), turn)


static func _rocks(b: PoiBuilder, tint: Color, other: Color) -> void:
	for rock: Array in [[Vector3(-0.7, 0, 0), 1.5, 0.3, tint], [Vector3(1.3, 0, 0.5), 1.0, 1.4, other], [Vector3(0.6, 0, -1.0), 0.75, 2.2, tint], [Vector3(0.3, 0, 1.3), 0.5, 0.9, tint]]:
		var size: float = rock[1]
		b.boulder(rock[0] + Vector3(0, 0.12 * size, 0), Vector3(1.55, 1.3, 1.3) * size, rock[3], (rock[3] as Color).lightened(0.16), roundi(size * 100.0) + roundi(rock[2] * 10.0), 2 if size > 0.9 else 1)


static func _saguaro(b: PoiBuilder, foot: Vector3, tall: float, yaw: float) -> void:
	var variant := 2 if tall > 5.0 else 0
	b.grown(&"cactus", variant, foot, yaw, tall / PlantShapes.CACTI[variant])
