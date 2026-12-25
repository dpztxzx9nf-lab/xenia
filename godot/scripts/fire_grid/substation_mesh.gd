extends RefCounted
## Where the three town substations stand and how each is drawn: a fenced concrete yard with its
## gate to +z, three step-down transformers along the back under overhead busbars, the main
## breaker on the left and the control cabinet on the right. Everything that does not move is one
## mesh. Flat, saturated colour; only arcs and beacons are brighter than white.

const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Cell := preload("res://scripts/fire_grid/fire_cell.gd")

## [id, name, highway, road point, side of the road]. They stand on level ground on the side of
## the road away from the power line. density_plan.gd keeps trees and litter off it.
const SITES: Array[Array] = [
	[&"north_valley", "North Valley Substation", &"valley_highway", 139, 1.0],
	[&"harbor_basin", "Harbor Basin Substation", &"bay_highway", 400, 1.0],
	[&"red_mesa", "Red Mesa Junction Substation", &"red_mesa_highway", 17, 1.0],
]
const ASIDE := 26.0  # From the middle of the road to the middle of the yard.
const HALF := Vector2(7.6, 6.0)  # The fence.
const GATE := 1.8  # Half of the way in.
const FENCE_TALL := 2.4
const SKIRT := 1.4  # How far the slab reaches into the ground.
const BANKS: Array[float] = [-4.4, 0.0, 4.4]
const BANK_Z := -1.9
const COIL_AT := Vector3(0, 1.3, 0.98)  # From the foot of its transformer.
const COIL_SIZE := Vector3(1.35, 1.4, 0.55)
const LEVER_AT := Vector3(-6.3, 0, 2.6)
const CABINET_AT := Vector3(6.3, 0, 2.6)
const PIVOT := Vector3(0, 1.32, 0.36)
const LAMP_AT := Vector3(0, 2.5, 0)
const LEVER_UP := 0.3  # Radians: the handle stands up...
const LEVER_DOWN := 2.75  # ...or hangs down.
const BUS_Y := 4.5

const COPPER := Color("E07A2C")
const COPPER_DARK := Color("A84E1C")
const CERAMIC := Color("8C3B24")
const CERAMIC_LIGHT := Color("F0E2C4")
const HAZARD := Color("FFC21F")
const INK := Color("22252C")
const TANK := Color("3E8F86")
const TANK_DARK := Color("2B6A66")
const GRIP := Color("E8392B")
const ARC := Color("63E6FF")
const ONLINE := Color("2BFF6A")
const OFFLINE := Color("FF2A1E")
const WARNING := Color("FF9A1C")
const ARC_GLOW := 3.0
const BEACON_GLOW := 2.6
const ARC_SHAPES := 3

static var _meshes: Dictionary[String, Mesh] = {}
static var _paint: StandardMaterial3D
static var _arc_paint: StandardMaterial3D


## The yards as {id, title, x, z, y, turn, area}: y is the highest ground under the slab.
static func yards(field: WorldField) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for row in SITES:
		var roads := field.roads
		var i: int = int(roads.line(row[2])["first"]) + int(row[3])
		var out: Vector3 = roads.side(i) * float(row[4])
		var turn := Basis(Vector3.UP.cross(-out), Vector3.UP, -out)
		var x := roads.px[i] + out.x * ASIDE
		var z := roads.pz[i] + out.z * ASIDE
		var high := -INF
		for a in 7:
			for b in 6:
				var spot := turn * Vector3(lerpf(-HALF.x, HALF.x, a / 6.0), 0, lerpf(-HALF.y, HALF.y, b / 5.0))
				high = maxf(high, field.height_at(x + spot.x, z + spot.z))
		found.append({"id": row[0], "title": row[1], "x": x, "z": z, "y": high, "turn": turn, "area": Rect2(-HALF, HALF * 2.0).grow(2.0)})
	return found


# The yard

## Everything that stands still, and the bodies that make it solid.
static func raise_yard(into: Node3D, title: String) -> Array[StaticBody3D]:
	var shown := MeshInstance3D.new()
	shown.name = "Yard"
	shown.mesh = _made("yard", _draw_yard)
	shown.material_override = paint()
	shown.visibility_range_end = 700.0
	into.add_child(shown)
	var wire := MeshInstance3D.new()
	wire.name = "ChainLink"
	wire.mesh = _made("link", _draw_link)
	wire.material_override = paint()
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire.visibility_range_end = 130.0
	into.add_child(wire)
	var words := Label3D.new()
	words.text = title.to_upper()
	words.font_size = 72
	words.outline_size = 0
	# The longest name still fits between the gate posts.
	var long := ThemeDB.fallback_font.get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, words.font_size).x
	words.pixel_size = minf(0.0042, (GATE * 2.0 - 0.3) / maxf(long, 1.0))
	words.modulate = INK
	words.position = Vector3(0, 3.0, HALF.y + 0.09)
	words.visibility_range_end = 160.0
	into.add_child(words)
	var bodies: Array[StaticBody3D] = []
	var slab := solid(into, "Slab", Vector3(0, 0.06 - SKIRT * 0.5, 0), Vector3(HALF.x * 2.0 + 0.8, SKIRT + 0.12, HALF.y * 2.0 + 0.8), "concrete")
	slab.add_to_group(&"step_concrete")
	bodies.append(slab)
	# People, zombies and vehicles stop at the mesh. Shots go through it, as they do through glass.
	var fence := solid(into, "Fence", Vector3(0, FENCE_TALL * 0.5, -HALF.y), Vector3(HALF.x * 2.0, FENCE_TALL, 0.12), "metal")
	for way: float in [-1.0, 1.0]:
		_block(fence, Vector3(way * HALF.x, FENCE_TALL * 0.5, 0), Vector3(0.12, FENCE_TALL, HALF.y * 2.0))
		_block(fence, Vector3(way * (HALF.x + GATE) * 0.5, FENCE_TALL * 0.5, HALF.y), Vector3(HALF.x - GATE, FENCE_TALL, 0.12))
	fence.add_to_group(&"glass_panes")
	bodies.append(fence)
	var steel := solid(into, "Steel", LEVER_AT + Vector3(0, 0.95, 0), Vector3(0.6, 1.9, 0.95), "metal")
	_block(steel, CABINET_AT + Vector3(0, 0.95, 0), Vector3(0.6, 1.9, 1.35))
	for x in BANKS:
		_block(steel, Vector3(x, 1.25, BANK_Z), Vector3(2.5, 2.3, 1.35))
	for way: float in [-1.0, 1.0]:
		_block(steel, Vector3(way * 6.75, BUS_Y * 0.5, BANK_Z), Vector3(0.3, BUS_Y, 0.3))
	bodies.append(steel)
	return bodies


static func solid(into: Node3D, named: String, at: Vector3, size: Vector3, surface: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = named
	body.set_meta(&"surface", surface)
	_block(body, at, size)
	into.add_child(body)
	return body


static func _block(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	holder.position = at
	body.add_child(holder)


static func _draw_yard(kit: Kit) -> void:
	kit.box(Vector3(0, 0.06 - SKIRT * 0.5, 0), Vector3(HALF.x * 2.0 + 0.8, SKIRT + 0.12, HALF.y * 2.0 + 0.8), P.CONCRETE)
	# A painted line round the live end of the yard.
	for k in 26:
		kit.box(Vector3(-6.25 + k * 0.5, 0.125, 0.35), Vector3(0.5, 0.012, 0.22), HAZARD if k % 2 else INK, Basis.IDENTITY, 0.0)
	for x in BANKS:
		_draw_bank(kit, x)
	_draw_gantry(kit)
	_draw_fence(kit)
	_draw_breaker_box(kit)
	_draw_cabinet(kit)


static func _draw_bank(kit: Kit, x: float) -> void:
	var foot := Vector3(x, 0.12, BANK_Z)
	kit.box(foot + Vector3(0, 0.12, 0), Vector3(2.3, 0.24, 1.6), P.CONCRETE_DARK)
	kit.box(foot + Vector3(0, 1.2, 0), Vector3(1.75, 1.95, 1.2), TANK)
	kit.box(foot + Vector3(0, 2.22, 0), Vector3(1.9, 0.14, 1.34), TANK_DARK)
	# Cooling fins down both sides.
	for way: float in [-1.0, 1.0]:
		for k in 6:
			kit.box(foot + Vector3(way * 1.06, 1.2, -0.5 + k * 0.2), Vector3(0.36, 1.6, 0.07), TANK_DARK, Basis.IDENTITY, 0.0)
		for y: float in [0.5, 1.9]:
			kit.tube(foot + Vector3(way * 1.06, y, -0.6), foot + Vector3(way * 1.06, y, 0.6), 0.07, P.STEEL_DARK, 8)
	# The frame that the coil sits in.
	for way: float in [-1.0, 1.0]:
		kit.box(foot + Vector3(way * 0.74, 1.2, 0.82), Vector3(0.12, 1.6, 0.5), INK)
	kit.box(foot + Vector3(0, 0.38, 0.82), Vector3(1.6, 0.12, 0.5), INK)
	kit.box(foot + Vector3(0, 2.02, 0.82), Vector3(1.6, 0.12, 0.5), HAZARD)
	# The oil drum over the back, and three bushings.
	kit.tube(foot + Vector3(-0.8, 2.62, -0.5), foot + Vector3(0.8, 2.62, -0.5), 0.24, TANK, 14)
	for way: float in [-0.6, 0.6]:
		kit.box(foot + Vector3(way, 2.36, -0.5), Vector3(0.1, 0.3, 0.3), P.STEEL_DARK)
	for way: float in [-0.6, 0.0, 0.6]:
		_draw_bushing(kit, foot + Vector3(way, 2.28, 0.15))
		kit.tube(foot + Vector3(way, 3.1, 0.15), Vector3(x + way, BUS_Y, BANK_Z + way), 0.025, P.STEEL, 6)


static func _draw_bushing(kit: Kit, at: Vector3) -> void:
	kit.tube(at, at + Vector3.UP * 0.8, 0.055, CERAMIC, 8)
	for k in 5:
		var wide := 0.15 - k * 0.012
		kit.tube(at + Vector3.UP * (0.08 + k * 0.14), at + Vector3.UP * (0.15 + k * 0.14), wide, CERAMIC if k % 2 else CERAMIC_LIGHT, 10, wide * 0.6)
	kit.tube(at + Vector3.UP * 0.76, at + Vector3.UP * 0.86, 0.07, P.STEEL, 8)


static func _draw_gantry(kit: Kit) -> void:
	for way: float in [-1.0, 1.0]:
		kit.lattice(Vector3(way * 6.75, 0.1, BANK_Z), Vector3(way * 6.75, BUS_Y + 0.5, BANK_Z), 0.42, 0.3, 0.04, P.STEEL_DARK)
		kit.box(Vector3(way * 6.75, BUS_Y - 0.28, BANK_Z), Vector3(0.24, 0.14, 1.7), P.STEEL_DARK)
		for z: float in [-0.6, 0.0, 0.6]:
			kit.tube(Vector3(way * 6.75, BUS_Y - 0.22, BANK_Z + z), Vector3(way * 6.75, BUS_Y - 0.04, BANK_Z + z), 0.09, CERAMIC, 10, 0.06)
	for z: float in [-0.6, 0.0, 0.6]:
		kit.tube(Vector3(-6.95, BUS_Y, BANK_Z + z), Vector3(6.95, BUS_Y, BANK_Z + z), 0.05, COPPER, 8)


static func _draw_fence(kit: Kit) -> void:
	for run in _runs():
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		var long := from.distance_to(to)
		var posts := maxi(roundi(long / 2.4), 1)
		for k in posts + 1:
			var at := from.lerp(to, float(k) / posts)
			kit.tube(Vector3(at.x, -0.3, at.y), Vector3(at.x, FENCE_TALL + 0.08, at.y), 0.055, P.STEEL_DARK, 8)
		for y: float in [0.22, FENCE_TALL]:
			kit.tube(Vector3(from.x, y, from.y), Vector3(to.x, y, to.y), 0.035, P.STEEL_DARK, 6)
		# The warning band, yellow and black.
		var stripes := maxi(roundi(long / 0.45), 1)
		var turn := Basis(Vector3.UP, -atan2(to.y - from.y, to.x - from.x))
		for k in stripes:
			var at := from.lerp(to, (k + 0.5) / stripes)
			kit.box(Vector3(at.x, 1.55, at.y), Vector3(long / stripes, 0.26, 0.05), HAZARD if k % 2 else INK, turn, 0.0)
	# The way in: tall posts, a name board across them, and the leaves of the gate folded back.
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * GATE, 1.6, HALF.y), Vector3(0.2, 3.7, 0.2), HAZARD)
		kit.box(Vector3(way * (GATE + 0.06), 1.15, HALF.y + 0.85), Vector3(0.05, 1.9, 1.5), P.STEEL_DARK)
		kit.box(Vector3(way * (GATE + 0.06), 1.45, HALF.y + 0.85), Vector3(0.09, 0.5, 0.9), HAZARD)
	kit.box(Vector3(0, 3.0, HALF.y), Vector3(GATE * 2.0 + 0.5, 0.62, 0.14), HAZARD)


static func _draw_link(kit: Kit) -> void:
	for run in _runs():
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		var long := from.distance_to(to)
		var count := roundi(long / 0.55)
		var tall := FENCE_TALL - 0.22
		for k in count:
			for way: float in [0.0, 1.0]:
				var a := from.lerp(to, (k + way) / count)
				var b := from.lerp(to, (k + 1.0 - way) / count)
				# Four diamonds, one over another.
				for row in 4:
					var low := 0.22 + tall * row / 4.0
					kit.tube(Vector3(a.x, low, a.y), Vector3(b.x, low + tall / 4.0, b.y), 0.011, P.STEEL, 3, -1.0, false)


static func _runs() -> Array[Array]:
	return [
		[Vector2(-HALF.x, -HALF.y), Vector2(HALF.x, -HALF.y)],
		[Vector2(-HALF.x, HALF.y), Vector2(-HALF.x, -HALF.y)], [Vector2(HALF.x, HALF.y), Vector2(HALF.x, -HALF.y)],
		[Vector2(-HALF.x, HALF.y), Vector2(-GATE, HALF.y)], [Vector2(GATE, HALF.y), Vector2(HALF.x, HALF.y)],
	]


## Both boxes look across the yard at each other. In the space of a box its front is +z.
static func box_frame(at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -signf(at.x) * PI * 0.5), at)


static func _draw_breaker_box(kit: Kit) -> void:
	kit.frame = box_frame(LEVER_AT)
	kit.box(Vector3(0, 0.95, 0), Vector3(0.95, 1.8, 0.55), P.SLATE)
	kit.box(Vector3(0, 1.88, 0), Vector3(1.05, 0.1, 0.66), INK)
	kit.box(Vector3(0, 1.32, 0.29), Vector3(0.5, 0.86, 0.04), HAZARD)
	kit.box(Vector3(0, 1.32, 0.32), Vector3(0.14, 0.72, 0.03), INK)
	kit.box(Vector3(0.36, 1.68, 0.29), Vector3(0.12, 0.12, 0.03), P.GREEN)
	kit.box(Vector3(0.36, 0.96, 0.29), Vector3(0.12, 0.12, 0.03), P.RED)
	for x: float in [-0.28, 0.0, 0.28]:
		kit.tube(Vector3(x, 1.9, -0.1), Vector3(x, 2.25, -0.1), 0.05, CERAMIC, 8, 0.03)
	kit.frame = Transform3D.IDENTITY


static func _draw_cabinet(kit: Kit) -> void:
	kit.frame = box_frame(CABINET_AT)
	kit.box(Vector3(0, 0.95, 0), Vector3(1.35, 1.8, 0.55), P.CREAM)
	kit.box(Vector3(0, 1.88, 0), Vector3(1.45, 0.1, 0.66), P.NAVY)
	kit.box(Vector3(0, 0.2, 0), Vector3(1.4, 0.24, 0.6), P.NAVY)
	kit.box(Vector3(-0.32, 1.38, 0.29), Vector3(0.5, 0.42, 0.04), INK)
	for k in 3:
		kit.tube(Vector3(0.14 + k * 0.18, 1.48, 0.27), Vector3(0.14 + k * 0.18, 1.48, 0.33), 0.06, P.WHITE, 12)
	for k in 4:
		kit.box(Vector3(0.1 + k * 0.14, 1.2, 0.29), Vector3(0.07, 0.12, 0.05), [P.RED, P.MUSTARD, P.GREEN, P.SKY][k])
	kit.box(Vector3(0, 0.72, 0.285), Vector3(1.1, 0.6, 0.03), P.WHITE)
	kit.box(Vector3(0.42, 0.72, 0.31), Vector3(0.05, 0.22, 0.05), P.STEEL_DARK)
	kit.tube(Vector3(0, 1.9, 0), Vector3(0, 2.36, 0), 0.05, P.STEEL_DARK, 8)
	kit.frame = Transform3D.IDENTITY


# What moves or shines

static func lever() -> Mesh:
	return _made("lever", func(kit: Kit) -> void:
		kit.tube(Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), 0.075, P.STEEL_DARK, 12)
		kit.box(Vector3(0, 0.24, 0.0), Vector3(0.07, 0.5, 0.06), P.STEEL)
		kit.tube(Vector3(-0.19, 0.5, 0), Vector3(0.19, 0.5, 0), 0.055, GRIP, 12))


## Three windings in a row, or what is left of them.
static func coil(burnt: bool) -> Mesh:
	return _made("burnt" if burnt else "coil", func(kit: Kit) -> void:
		var bright := Color("3A2C28") if burnt else COPPER
		var dull := Color("241D1C") if burnt else COPPER_DARK
		for k in 3:
			var x := -0.42 + k * 0.42
			kit.tube(Vector3(x, -0.66, 0), Vector3(x, 0.66, 0), 0.07, INK, 8)
			for ring in 7:
				if burnt and (ring + k) % 4 == 1:
					continue
				var y := -0.6 + ring * 0.18
				var slip := 0.05 * sin(ring * 2.3 + k) if burnt else 0.0
				kit.tube(Vector3(x + slip, y, slip), Vector3(x + slip, y + 0.13, slip), 0.19, bright if ring % 2 else dull, 12))


## A jagged spark from one bushing to the next, in one of ARC_SHAPES.
static func arc(shape: int) -> Mesh:
	return _made("arc%d" % shape, func(kit: Kit) -> void:
		var dice := RandomNumberGenerator.new()
		dice.seed = 90 + shape
		for span: float in [-0.6, 0.0]:
			var last := Vector3(span, 0, 0)
			for k in range(1, 8):
				var part := k / 7.0
				var at := Vector3(span + 0.6 * part, sin(part * PI) * 0.24, 0)
				if k < 7:
					at += Vector3(dice.randf_range(-0.03, 0.03), dice.randf_range(-0.09, 0.09), dice.randf_range(-0.09, 0.09))
				kit.tube(last, at, 0.013, Color.WHITE, 4, -1.0, false)
				last = at)


static func beacon() -> Mesh:
	return _made("beacon", func(kit: Kit) -> void:
		kit.tube(Vector3(0, -0.14, 0), Vector3(0, 0.1, 0), 0.15, Color.WHITE, 14, 0.13)
		kit.tube(Vector3(0, 0.1, 0), Vector3(0, 0.17, 0), 0.13, Color.WHITE, 14, 0.05))


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
	return _paint


static func arc_paint() -> StandardMaterial3D:
	if _arc_paint == null:
		_arc_paint = glow(ARC, ARC_GLOW)
	return _arc_paint


static func glow(tint: Color, energy: float) -> StandardMaterial3D:
	return Cell.hot(tint, energy)


static func _made(key: String, draw: Callable) -> Mesh:
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		draw.call(kit)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]
