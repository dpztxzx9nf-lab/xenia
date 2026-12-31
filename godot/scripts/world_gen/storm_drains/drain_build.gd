extends RefCounted
## One underground as it is built: vaulted storm mains with a trough of water between two walkways,
## service tunnels, timbered mine workings, rough smugglers' tunnels, cellars, the shafts of the
## ladders and the open cuts that lead up into daylight. What can be stood on is made solid from
## the same corners that are drawn.
##
## All of it is in the space of its area, see drain_sites.gd. Drawing can be done on a worker thread.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Dress := preload("res://scripts/world_gen/storm_drains/drain_dress.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const CONCRETE := Color("9A9A92")
const PLASTER := Color("B9B7AA")
const VAULT := Color("A0705A")  # Brick, over walls of cast concrete.
const RIB := Color("77787A")
const WALK := Color("85857F")
const SHAFT := Color("8C8D88")
const TRAY := Color("4F5B59")
const DAMP := Color("5D6864")
const RUST := Color("9A4E2C")
const RUST_DARK := Color("6E3A24")
const STEEL := Color("78838C")
const STEEL_DARK := Color("3A424A")
const HAZARD := Color("E2A92A")
const FIELDSTONE := Color("8D8272")
const EARTHEN := Color("6B5A48")
const TIMBER := Color("7E5F40")
const TIMBER_DARK := Color("5C442F")
## The rock that the workings go through: brown at Cinder Ridge, red in the desert, wet and grey
## by the sea.
const ROCK: Dictionary[StringName, Color] = {&"cinder_ridge": Color("6F655C"), &"silver_gulch": Color("9A6B4C"), &"gull_cove": Color("6B6F6C")}
const KINDS: Dictionary[Color, int] = {
	VAULT: Surface.Kind.BRICK, WALK: Surface.Kind.SLABS, TIMBER: Surface.Kind.WOOD, TIMBER_DARK: Surface.Kind.WOOD,
	RUST: Surface.Kind.STEEL, RUST_DARK: Surface.Kind.STEEL, STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL,
	CONCRETE: Surface.Kind.FORMED, PLASTER: Surface.Kind.AGED, FIELDSTONE: Surface.Kind.AGED,
}
const THICK := 0.4
const THIN := 0.06  # Two walls back to back.
## A solid floor lies this far under the one that is drawn, because the player walks on the
## exact plane from drain_sites.gd and would catch on a second one at the same height.
const SUNK := 0.015
const RIB_EVERY := 6.0
const TIMBERS := 2.6
const WATER_AT := -0.13
const SPAN := 34.0  # A mesh takes eight lamps at most, so a long tunnel is several of them.
const SEEN_FROM := 210.0  # To the end of the longest straight, or the land outside shows through.
const THINGS_SEEN := 45.0
const BLACK := Color("14181A")
const BAR_EVERY := 0.11  # The bars of the gratings.
const TALL: float = Plan.CHAMBERS[&"drain"]["tall"]
const VAULT_RISE: float = Plan.CHAMBERS[&"drain"]["dome"]
const DRAW := 1
const SOLID := 2

var kit: Kit
var solids: Array[PackedVector3Array] = []
var frame := Transform3D.IDENTITY
var area: StringName
var things: Dictionary[StringName, PoiBuilder] = {}

var _dice := RandomNumberGenerator.new()


## Draws into a kit if asked to, or else notes every solid.
func _init(which: StringName, draw: bool) -> void:
	area = which
	_dice.seed = hash(which)
	if draw:
		kit = Kit.new()
		kit.ground_shade = false
		kit.kinds = KINDS.duplicate()
		for tint: Color in [EARTHEN, rock().darkened(0.15)] + _shades():
			kit.kinds[tint] = Surface.Kind.AGED
	for run: Dictionary in Sites.areas()[area]["runs"]:
		_tunnel(run)
	for id: StringName in Sites.areas()[area]["rooms"]:
		_batch("room_%s" % id)
		_chamber(id)
	things = Dress.furnish(area, PoiBuilder.DRAW_DETAIL if draw else PoiBuilder.SOLID)


## The solids. A server also gets the lids, which are part of the street everywhere else.
func body(with_lids: bool) -> StaticBody3D:
	var made := StaticBody3D.new()
	made.name = "DrainConcrete"
	made.collision_layer = 1
	made.collision_mask = 0
	made.set_meta(&"surface", "stone")
	for points in solids:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		made.add_child(shape)
	for id: StringName in things:
		for piece in things[id].solids:
			var holder := CollisionShape3D.new()
			holder.shape = PoiStreamer.shape_of(piece)
			holder.transform = piece["xf"]
			made.add_child(holder)
	if with_lids:
		for i: int in Sites.areas()[area]["ways"]:
			var way := Sites.ways()[i]
			if way["kind"] == &"lid":
				var lid := CollisionShape3D.new()
				var block := BoxShape3D.new()
				block.size = Vector3(1.8, 0.28, 1.56)
				lid.shape = block
				lid.transform = Transform3D(way["street"].basis, way["street"].origin - Sites.areas()[area]["origin"])
				made.add_child(lid)
	return made


func commit(into: Node3D) -> void:
	var parts := kit.commit(into, Surface.painted())
	for part: String in parts:
		parts[part].visibility_range_end = SEEN_FROM
	for id: StringName in things:
		var shown := PoiStreamer._make_tier(things[id], PoiBuilder.DRAW_DETAIL)
		shown.name = "Things_%s" % id
		for piece: GeometryInstance3D in shown.get_children():
			piece.visibility_range_end = THINGS_SEEN
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(shown)


func rock() -> Color:
	return ROCK.get(area, EARTHEN)


func _batch(named: String) -> void:
	if kit:
		kit.batch = named


func _stand_in(where: Transform3D) -> void:
	frame = where
	if kit:
		kit.frame = where


# One face, drawn from the side that `facing` points to and solid behind it.
func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, tint: Color, sunk := 0.0, thick := THICK, what := DRAW | SOLID) -> void:
	if kit:
		if what & DRAW:
			if ROCK.has(area) and tint in [rock(), rock().darkened(0.12)]:
				_hewn(a, b, c, d, facing, tint != rock())
			else:
				kit.quad(a, b, c, d, facing, tint)
	elif what & SOLID:
		var hull := PackedVector3Array()
		for corner: Vector3 in [a, b, c, d]:
			hull.append(frame * (corner - facing * sunk))
			hull.append(frame * (corner - facing * (thick + sunk)))
		solids.append(hull)


# The shades of the rock, from its light edges to its wet hollows.
func _shades() -> Array[Color]:
	var shades: Array[Color] = [rock().lightened(0.07)]
	for k in 5:
		shades.append(rock().darkened(k * 0.07))
	return shades


# A face as the picks left it: broken into facets that stand out a little or lie deeper. Its
# edges stay where they are, so it meets whatever is next to it.
func _hewn(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, high: bool) -> void:
	const FACET := 0.62
	const DEEP := 0.3
	const PROUD := 0.12
	var across := maxi(roundi(a.distance_to(b) / FACET), 1)
	var along := maxi(roundi(a.distance_to(d) / FACET), 1)
	var shades := _shades()
	var spots: Array[Vector3] = []
	for j in along + 1:
		for i in across + 1:
			var u := float(i) / across
			var v := float(j) / along
			if i > 0 and i < across:
				u += _dice.randf_range(-0.3, 0.3) / across
			if j > 0 and j < along:
				v += _dice.randf_range(-0.3, 0.3) / along
			var spot := a.lerp(b, u).lerp(d.lerp(c, u), v)
			if i > 0 and i < across and j > 0 and j < along:
				spot += facing * _dice.randf_range(-DEEP, PROUD)
			spots.append(spot)
	for j in along:
		for i in across:
			var k := j * (across + 1) + i
			var corners := [spots[k], spots[k + 1], spots[k + across + 2], spots[k + across + 1]]
			var turn := _dice.randi() % 2
			for half: Array in [[0, 1, 2], [0, 2, 3]]:
				var one: Vector3 = corners[(half[0] + turn) % 4]
				var two: Vector3 = corners[(half[1] + turn) % 4]
				var three: Vector3 = corners[(half[2] + turn) % 4]
				var normal := (two - one).cross(three - one).normalized()
				# Much less steep to the light than it is, or every facet turned from a lamp is a black hole.
				var lit := (facing + (normal if normal.dot(facing) > 0.0 else -normal) * 0.5).normalized()
				kit._tri(one, two, three, lit, shades[mini(_dice.randi() % 4 + int(high) * 2, 5)])


func _floor(x0: float, x1: float, z0: float, z1: float, tint: Color, y := 0.0, what := DRAW | SOLID) -> void:
	_face(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, tint, SUNK, THICK, what)


# Something to look at that nobody can walk into.
func _box(at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	if kit:
		kit.box(at, size, tint, turn, 0.0)


# Something that is both.
func _post(at: Vector3, size: Vector3, tint: Color) -> void:
	_box(at, size, tint)
	if kit == null:
		var hull := PackedVector3Array()
		for k in 8:
			hull.append(frame * (at + size * 0.5 * Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)))
		solids.append(hull)


func _tube(a: Vector3, b: Vector3, radius: float, tint: Color, sides := 10) -> void:
	if kit:
		kit.tube(a, b, radius, tint, sides)


# A wall in the plane z = 0 of the frame, seen from +z. Holes are [from, to, top], in order.
func _wall(from: float, to: float, tall: float, holes: Array, tint: Color, foot := DAMP, thin := 0.0, what := DRAW | SOLID) -> void:
	var at := from
	for hole: Array in holes + [[to, to, 0.0]]:
		if hole[0] - at > 0.01:
			_face(Vector3(at, 0, 0), Vector3(hole[0], 0, 0), Vector3(hole[0], tall, 0), Vector3(at, tall, 0), Vector3.BACK, tint, 0.0, THICK, what)
			if what & DRAW:
				_box(Vector3((at + hole[0]) * 0.5, 0.2, 0.012), Vector3(hole[0] - at, 0.4, 0.024), foot)
		if hole[2] > 0.0 and tall - hole[2] > 0.01:
			_face(Vector3(hole[0], hole[2], 0), Vector3(hole[1], hole[2], 0), Vector3(hole[1], tall, 0), Vector3(hole[0], tall, 0), Vector3.BACK, tint, 0.0, thin if thin > 0.0 else THICK, what)
		at = hole[1]


# A recess behind such a wall: its floor, back and sides, and a roof unless it is a shaft.
func _recess(middle: float, size: Vector3, tint: Color, roof := true) -> void:
	var x0 := middle - size.x * 0.5
	var x1 := middle + size.x * 0.5
	var z := -size.z
	_floor(x0, x1, z, 0.0, WALK)
	_face(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, size.y, z), Vector3(x0, size.y, z), Vector3.BACK, tint)
	_face(Vector3(x0, 0, z), Vector3(x0, 0, 0), Vector3(x0, size.y, 0), Vector3(x0, size.y, z), Vector3.RIGHT, tint)
	_face(Vector3(x1, 0, z), Vector3(x1, 0, 0), Vector3(x1, size.y, 0), Vector3(x1, size.y, z), Vector3.LEFT, tint)
	if roof:
		_face(Vector3(x0, size.y, z), Vector3(x1, size.y, z), Vector3(x1, size.y, 0), Vector3(x0, size.y, 0), Vector3.DOWN, tint)


## The arch of a tunnel from one wall over to the other, x and y.
static func arch(run: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in int(run["sides"]) + 1:
		var turn: float = PI * k / int(run["sides"])
		points.append(Vector2(-cos(turn) * run["half"], run["spring"] + sin(turn) * (run["crown"] - run["spring"])))
	return points


## The colour of the stripe along a storm main: by the part of the network that it belongs to.
static func tint_of(run: Dictionary) -> Color:
	var id: StringName = run["area"]
	if id == &"kelp_bay_city" and run["from"] != &"":
		id = {"h": &"maple_heights", "p": &"kelp_bay_port"}.get(String(run["from"])[1], &"kelp_bay_city")
	return Places.PLACES[id]["tint"] if Places.PLACES.has(id) else HAZARD


# Tunnels

# A long tunnel in lengths of its own: [from, to, name of the batch].
func _spans(run: Dictionary) -> Array[Array]:
	var long: float = run["long"]
	var count := maxi(ceili(long / SPAN), 1)
	var found: Array[Array] = []
	var from := 0.0
	for k in count:
		var to := long * (k + 1) / count
		for niche: Array in run["niches"]:
			if k < count - 1 and absf(to - niche[0]) < 1.4:
				to = niche[0] + 1.4
		found.append([from, to, "run_%d_%d" % [run["i"], k]])
		from = to
	return found


func _tunnel(run: Dictionary) -> void:
	var long: float = run["long"]
	var here := Sites.frame_in(run)
	_batch("run_%d_0" % run["i"])
	if run["roof"] != INF:
		_climb(run, here)
		return
	if kit == null:
		_shell(run, here, 0.0, long, SOLID)
	else:
		for span in _spans(run):
			_batch(span[2])
			_shell(run, here, span[0], span[1], DRAW)
			match run["made"]:
				&"drain": _drain_things(run, here, span[0], span[1])
				&"service": _service_things(run, here, span[0], span[1])
				&"mine": _mine_things(run, here, span[0], span[1])
				&"rock": _rock_things(run, here, span[0], span[1])
	# Its niches, whole.
	for side: float in [-1.0, 1.0]:
		_stand_in(_wall_of(here, run, side))
		for niche: Array in run["niches"]:
			if niche[1] == side:
				for span in _spans(run):
					if niche[0] >= span[0] and niche[0] < span[1]:
						_batch(span[2])
				_recess(niche[0] if side > 0.0 else long - niche[0], Sites.NICHE, SHAFT)


# A wall of a tunnel seen from inside, along +x of its own frame.
static func _wall_of(here: Transform3D, run: Dictionary, side: float) -> Transform3D:
	return here * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * run["half"], 0, 0 if side > 0.0 else run["long"]))


func _tints(made: StringName) -> Array[Color]:  # Floor, walls, roof, the foot of the walls.
	match made:
		&"service": return [WALK, PLASTER, CONCRETE, DAMP]
		&"culvert": return [WALK, CONCRETE, CONCRETE, DAMP]
		&"mine": return [EARTHEN, rock(), rock().darkened(0.12), EARTHEN]
		&"rock": return [rock().darkened(0.15), rock(), rock().darkened(0.12), DAMP]
		&"steps": return [FIELDSTONE.darkened(0.1), FIELDSTONE, TIMBER_DARK, DAMP]
	return [WALK, CONCRETE, VAULT, DAMP]


# Floor, walls and roof from one place along it to another.
func _shell(run: Dictionary, here: Transform3D, from: float, to: float, what: int) -> void:
	var long: float = run["long"]
	var half: float = run["half"]
	var tints := _tints(run["made"])
	_stand_in(here)
	if run["trough"]:
		_trough(long, half, from, to, what)
	else:
		_floor(-half, half, from, to, tints[0], 0.0, what)
	for side: float in [-1.0, 1.0]:
		_stand_in(_wall_of(here, run, side))
		var holes := []
		for niche: Array in run["niches"]:
			if niche[1] == side and niche[0] >= from and niche[0] <= to:
				var middle: float = niche[0] if side > 0.0 else long - niche[0]
				holes.append([middle - Sites.NICHE.x * 0.5, middle + Sites.NICHE.x * 0.5, Sites.NICHE.y])
		var x0 := from if side > 0.0 else long - to
		_wall(x0, x0 + to - from, run["spring"], holes, tints[1], tints[3], 0.0, what)
		if run["made"] == &"drain" and what & DRAW:
			# A stripe in the colour of the place that it leads to.
			var at := x0
			for hole: Array in holes + [[x0 + to - from, x0 + to - from, 0.0]]:
				_box(Vector3((at + hole[0]) * 0.5, 1.28, 0.012), Vector3(hole[0] - at, 0.13, 0.024), tint_of(run))
				at = hole[1]
	_stand_in(here)
	_roof(run, from, to, tints[2], what)


func _roof(run: Dictionary, from: float, to: float, tint: Color, what: int) -> void:
	var points := arch(run)
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		var inward := (b - a).orthogonal().normalized()
		if inward.dot(Vector2(0, 1.2) - a) < 0.0:
			inward = -inward
		# Each runs a little into the next, so nothing slips through where they meet.
		var over := (b - a).normalized() * 0.01
		a -= over
		b += over
		_face(Vector3(a.x, a.y, from), Vector3(b.x, b.y, from), Vector3(b.x, b.y, to), Vector3(a.x, a.y, to), Vector3(inward.x, inward.y, 0), tint, 0.0, THICK, what)


# The floor of a storm main: two walkways and the bed between them.
func _trough(long: float, half: float, from: float, to: float, what: int) -> void:
	var rim := Sites.RIM
	var bed := Sites.TROUGH
	var low := -Sites.DEEP
	var z0 := Sites.TRAY_FROM
	var z1 := z0 + Sites.TRAY_RAMP
	var z2 := long - z1
	var z3 := long - z0
	var slope := Vector3(0, Sites.TRAY_RAMP, Sites.DEEP).normalized()
	if from < 0.01:
		_floor(-rim, rim, 0.0, z0, WALK, 0.0, what)
		_face(Vector3(-rim, 0, z0), Vector3(rim, 0, z0), Vector3(bed, low, z1), Vector3(-bed, low, z1), slope, TRAY, SUNK, THICK, what)
	if to > long - 0.01:
		_floor(-rim, rim, z3, long, WALK, 0.0, what)
		_face(Vector3(-rim, 0, z3), Vector3(rim, 0, z3), Vector3(bed, low, z2), Vector3(-bed, low, z2), slope * Vector3(1, 1, -1), TRAY, SUNK, THICK, what)
	var a := maxf(from, z1)
	var b := minf(to, z2)
	_floor(-bed, bed, a, b, TRAY, low, what)
	for side: float in [-1.0, 1.0]:
		_floor(minf(side * rim, side * half), maxf(side * rim, side * half), from, to, WALK, 0.0, what)
		_face(Vector3(side * rim, 0, z0 if from < 0.01 else from), Vector3(side * rim, 0, z3 if to > long - 0.01 else to), Vector3(side * bed, low, b), Vector3(side * bed, low, a), Vector3(-side * Sites.DEEP, Sites.LIP, 0).normalized(), TRAY, SUNK, THICK, what)
		if what & DRAW:
			var c := maxf(from, z0)
			var d := minf(to, z3)
			_box(Vector3(side * (rim + 0.05), 0.004, (c + d) * 0.5), Vector3(0.08, 0.008, d - c), HAZARD.darkened(0.25))


func _drain_things(run: Dictionary, here: Transform3D, from: float, to: float) -> void:
	_stand_in(here)
	var half: float = run["half"]
	var spring: float = run["spring"]
	var long: float = run["long"]
	var points := arch(run)
	var ribs := maxi(roundi(long / RIB_EVERY), 1)
	for r in ribs + 1:
		var z := clampf(r * long / ribs, 0.18, long - 0.18)
		if z < from or z >= to:
			continue
		for k in points.size() - 1:
			var a := points[k]
			var b := points[k + 1]
			_box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z) * Vector3(0.985, 0.99, 1), Vector3(a.distance_to(b) + 0.05, 0.16, 0.34), RIB, Basis(Vector3.BACK, (b - a).angle()))
		for side: float in [-1.0, 1.0]:
			if not _by_niche(run, z, side):
				_box(Vector3(side * (half - 0.04), spring * 0.5, z), Vector3(0.12, spring, 0.34), RIB)
	# Service pipes: an old main and a thinner one over the left walkway, a conduit on the right.
	_tube(Vector3(-2.3, 2.34, from), Vector3(-2.3, 2.34, to), 0.13, RUST, 12)
	_tube(Vector3(-2.12, 2.62, from), Vector3(-2.12, 2.62, to), 0.075, STEEL)
	_tube(Vector3(2.38, 2.45, from), Vector3(2.38, 2.45, to), 0.045, STEEL_DARK, 8)
	for r in ribs:
		var z := (r + 0.5) * long / ribs
		if z < from or z >= to:
			continue
		_tube(Vector3(-2.3, 2.34, z - 0.09), Vector3(-2.3, 2.34, z + 0.09), 0.175, RUST_DARK, 12)
		_box(Vector3(-2.4, 2.46, z + 0.3), Vector3(0.36, 0.05, 0.07), STEEL_DARK)
		# Every so often a street drain empties here, and has left the wall and the walkway wet.
		var side := 1.0 if r % 2 else -1.0
		if r % 3 == 0 and long > Sites.TROUGH_FROM and not _by_niche(run, z, side):
			_outfall(side, z, half)
		# Rust has run down the wall under some of the joints.
		if r % 3 == 1 and not _by_niche(run, z, -1.0):
			_box(Vector3(-half + 0.008, 1.72, z), Vector3(0.016, 0.72, 0.16), RUST_DARK.lerp(CONCRETE, 0.35))


func _outfall(side: float, z: float, half: float) -> void:
	var mouth := Vector3(side * (half - 0.16), 0.62, z)
	_tube(mouth + Vector3(side * 0.16, 0, 0), mouth, 0.2, RIB, 12)
	_tube(mouth + Vector3(side * 0.02, 0, 0), mouth - Vector3(side * 0.006, 0, 0), 0.155, BLACK, 12)
	_box(Vector3(side * (half - 0.014), 0.22, z), Vector3(0.028, 0.44, 0.2), DAMP)
	_box(Vector3(side * (half + Sites.RIM) * 0.5, 0.003, z), Vector3(half - Sites.RIM, 0.006, 0.26), DAMP)


static func _by_niche(run: Dictionary, z: float, side: float) -> bool:
	return run["niches"].any(func(niche: Array) -> bool: return niche[1] == side and absf(z - niche[0]) < Sites.NICHE.x * 0.5 + 0.4)


# Cables in trays on one side, steam and water pipes on the other.
func _service_things(run: Dictionary, here: Transform3D, from: float, to: float) -> void:
	_stand_in(here)
	var half: float = run["half"]
	for k in 3:
		var y := 1.25 + k * 0.42
		_box(Vector3(-half + 0.17, y, (from + to) * 0.5), Vector3(0.3, 0.03, to - from), STEEL)
		_box(Vector3(-half + 0.31, y + 0.03, (from + to) * 0.5), Vector3(0.02, 0.08, to - from), STEEL)
		for c in 3:
			_tube(Vector3(-half + 0.08 + c * 0.08, y + 0.045, from), Vector3(-half + 0.08 + c * 0.08, y + 0.045, to), 0.03, [BLACK, RUST_DARK, STEEL_DARK][(c + k) % 3], 6)
	for row: Array in [[2.42, 0.13, PLASTER], [2.08, 0.09, RUST], [1.86, 0.05, STEEL]]:
		_tube(Vector3(half - 0.2, row[0], from), Vector3(half - 0.2, row[0], to), row[1], row[2], 10)
	var count := maxi(roundi((to - from) / 2.4), 1)
	for k in count:
		var z := from + (k + 0.5) * (to - from) / count
		_box(Vector3(-half + 0.03, 1.7, z), Vector3(0.06, 1.3, 0.06), STEEL_DARK)
		_box(Vector3(half - 0.2, 2.2, z), Vector3(0.4, 0.05, 0.05), STEEL_DARK)
		_box(Vector3(half - 0.03, 2.2, z), Vector3(0.06, 0.9, 0.06), STEEL_DARK)
		_tube(Vector3(half - 0.2, 2.42, z + 0.5), Vector3(half - 0.2, 2.42, z + 0.62), 0.16, STEEL_DARK, 10)
	_box(Vector3(0, 0.003, (from + to) * 0.5), Vector3(0.9, 0.006, to - from), DAMP)


# A set of timbers every few steps, planks behind them and the rails of the ore carts.
func _mine_things(run: Dictionary, here: Transform3D, from: float, to: float) -> void:
	_stand_in(here)
	var half: float = run["half"]
	var long: float = run["long"]
	var sets := maxi(roundi(long / TIMBERS), 1)
	for k in sets + 1:
		var z := clampf(k * long / sets, 0.16, long - 0.16)
		if z >= from and z < to:
			_timber_set(half, float(run["spring"]) + 0.28, z, k)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 0.38, 0.075, (from + to) * 0.5), Vector3(0.05, 0.05, to - from), RUST_DARK)
		_box(Vector3(side * 0.38, 0.052, (from + to) * 0.5), Vector3(0.1, 0.012, to - from), RUST_DARK)
	var ties := roundi((to - from) / 0.8)
	for k in ties:
		_box(Vector3(0.02 * sin(k * 2.1), 0.022, from + (k + 0.5) * (to - from) / ties), Vector3(1.15, 0.045, 0.16), TIMBER_DARK)
	_rubble(run, from, to, 1.3)


func _timber_set(half: float, top: float, z: float, k: int) -> void:
	for side: float in [-1.0, 1.0]:
		_tube(Vector3(side * (half - 0.13), 0, z), Vector3(side * (half - 0.17), top - 0.1, z), 0.11, TIMBER if (k + int(side)) % 3 else TIMBER_DARK, 8)
	_tube(Vector3(-half - 0.02, top, z), Vector3(half + 0.02, top + 0.03 * sin(k * 1.9), z), 0.12, TIMBER, 8)


# What has come down lies along the foot of the walls.
func _rubble(run: Dictionary, from: float, to: float, every: float) -> void:
	var half: float = run["half"]
	var count := roundi((to - from) / every)
	for k in count:
		for side: float in [-1.0, 1.0]:
			var z := from + (k + _dice.randf()) * (to - from) / count
			if not _by_niche(run, z, side):
				_stone(Vector3(side * (half - 0.06), 0.03, z), Vector3(_dice.randf_range(0.2, 0.36), _dice.randf_range(0.14, 0.34), _dice.randf_range(0.2, 0.5)), _shades()[_dice.randi() % 4])


# A rough block with a few flat sides.
func _stone(at: Vector3, size: Vector3, tint: Color) -> void:
	kit.pillow(at, size, tint, Basis(Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1), _dice.randf_range(-1, 1)).normalized(), _dice.randf_range(-0.5, 0.5)), 6, 3)


# A smugglers' tunnel: hacked rock, a prop where it once came down, boards over the wet.
func _rock_things(run: Dictionary, here: Transform3D, from: float, to: float) -> void:
	_stand_in(here)
	_rubble(run, from, to, 1.0)
	var half: float = run["half"]
	var sets := maxi(roundi((to - from) / 7.0), 1)
	for k in sets:
		_timber_set(half, float(run["spring"]) + 0.35, from + (k + 0.5) * (to - from) / sets, k)
	var boards := roundi((to - from) / 2.2)
	for k in boards:
		for side: float in [-1.0, 1.0]:
			_box(Vector3(side * 0.17 + 0.03 * sin(k * 2.7), 0.012, from + (k + 0.5) * (to - from) / boards), Vector3(0.28, 0.024, (to - from) / boards - 0.05), TIMBER if (k + int(side)) % 2 else TIMBER_DARK, Basis(Vector3.UP, 0.02 * sin(k * 1.3 + side)))


# Up into the open: roofed as far as the earth covers it, then a cut between two walls.
func _climb(run: Dictionary, here: Transform3D) -> void:
	var roof: float = run["roof"]
	var long: float = run["long"]
	var half: float = run["half"]
	var made: StringName = run["made"]
	var tints := _tints(made)
	_stand_in(here)
	_floor(-half, half, 0.0, long, tints[0])
	# A sill that goes down into the ground again, which is never quite level.
	var sill := Vector3(0, -float(run["slope"]) * 0.7 - 0.12, long + 0.7)
	_face(Vector3(-half, 0, long), Vector3(half, 0, long), sill + Vector3(half, 0, 0), sill - Vector3(half, 0, 0), Vector3.UP, tints[0], SUNK)
	for side: float in [-1.0, 1.0]:
		_face(Vector3(side * half, 0, 0), Vector3(side * half, 0, roof), Vector3(side * half, run["spring"], roof), Vector3(side * half, run["spring"], 0), Vector3(-side, 0, 0), tints[1])
		_box(Vector3(side * (half - 0.012), 0.2, roof * 0.5), Vector3(0.024, 0.4, roof), tints[3])
	_roof(run, 0.0, roof, tints[2], DRAW | SOLID)
	# The headwall over the opening.
	var cap := Sites.top_at(run, roof) + Sites.COPING
	var points := arch(run)
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		_face(Vector3(a.x, a.y, roof), Vector3(b.x, b.y, roof), Vector3(b.x, cap, roof), Vector3(a.x, cap, roof), Vector3.BACK, tints[1])
	var stone := TIMBER if made == &"mine" else (FIELDSTONE.lightened(0.1) if made in [&"steps", &"rock"] else RIB)
	_post(Vector3(0, cap + 0.02, roof - 0.14), Vector3(half * 2.0 + 0.7, 0.26, 0.5), stone)
	# The walls of the cut, as high as the ground beside them and a little more.
	var steps := maxi(ceili((long - roof) / Sites.STEP), 1)
	for side: float in [-1.0, 1.0]:
		var last := Vector3.ZERO
		for k in steps + 1:
			var z := roof + (long + 0.25 - roof) * k / steps
			var tops := Sites.tops_at(run, minf(z, long))
			var spot := Vector3(side * half, maxf(tops.x if side < 0.0 else tops.y, 0.0) + Sites.COPING, z)
			if k > 0:
				_face(Vector3(spot.x, 0, last.z), Vector3(spot.x, 0, spot.z), spot, last, Vector3(-side, 0, 0), tints[1])
				# Its top and the side that looks out over the ground.
				var over := Vector3(side * 0.32, 0, 0)
				_face(last, spot, spot + over, last + over, Vector3.UP, stone, 0.0, 0.3, DRAW)
				_face(last + over, spot + over, spot + over + Vector3.DOWN * 0.7, last + over + Vector3.DOWN * 0.7, Vector3(side, 0, 0), stone, 0.0, 0.3, DRAW)
				if k == steps:
					_face(spot, spot + over, Vector3(spot.x + over.x, -0.5, spot.z), Vector3(spot.x, -0.5, spot.z), Vector3.BACK, stone, 0.0, 0.1, DRAW)
			last = spot
	if kit == null:
		return
	match made:
		&"drain", &"culvert":
			for k in points.size() - 1:
				var a := points[k]
				var b := points[k + 1]
				_box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, roof + 0.04) * Vector3(1.03, 1.02, 1), Vector3(a.distance_to(b) + 0.08, 0.24, 0.1), RIB, Basis(Vector3.BACK, (b - a).angle()))
			_box(Vector3(0, 0.004, long * 0.5), Vector3(minf(half, 1.0), 0.008, long), DAMP)
			for k in 7:
				var side := -1.0 if k % 2 else 1.0
				_grit(Vector3(side * (half - 0.25), 0.03, roof + 0.5 + k * (long - roof - 1.0) / 7.0))
		&"mine":
			for k in 3:
				_timber_set(half, float(run["spring"]) + 0.28, roof * k * 0.5 + (0.12 if k < 2 else -0.1), k)
			for side: float in [-1.0, 1.0]:
				_box(Vector3(side * 0.38, 0.075, long * 0.5), Vector3(0.05, 0.05, long), RUST_DARK)
			for k in roundi(long / 0.8):
				_box(Vector3(0, 0.022, 0.4 + k * 0.8), Vector3(1.15, 0.045, 0.16), TIMBER_DARK)
			_rubble(run, 0.4, roof, 1.5)
		&"rock":
			if roof > 1.5:
				_rubble(run, 0.4, roof, 1.1)
			for k in 9:
				var side := -1.0 if k % 2 else 1.0
				_stone(Vector3(side * (half + 0.1), 0.5, roof + k * (long - roof) / 9.0), Vector3(0.5, 1.0, 1.0), rock().darkened(0.12 * (k % 3)))
		&"steps":
			_treads(run)


func _grit(at: Vector3) -> void:
	kit.pillow(at, Vector3(0.34, 0.16, 0.28) * _dice.randf_range(0.7, 1.4), FIELDSTONE.darkened(0.15 * _dice.randf()), Basis(Vector3.UP, _dice.randf() * TAU), 7, 3)


# Stone steps laid on the slope, and two doors that lie open beside them.
func _treads(run: Dictionary) -> void:
	var long: float = run["long"]
	var half: float = run["half"]
	var slope: float = run["slope"]
	var count := roundi(long / 0.32)
	for k in count:
		var z := (k + 0.5) * long / count
		var deep := long / count
		# Level on top, which the frame of a slope is not.
		var lean := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0, -slope, 1))
		_box(Vector3(0, 0.02, z), Vector3(half * 2.0, 0.09, deep), FIELDSTONE if k % 2 else FIELDSTONE.lightened(0.05), lean)
	var roof: float = run["roof"]
	for side: float in [-1.0, 1.0]:
		var z := (roof + long) * 0.5 + 0.2
		var top := Sites.tops_at(run, z)
		var spot := Vector3(side * (half + 1.0), (top.x if side < 0.0 else top.y) + Sites.COPING + 0.12, z)
		var lie := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0, -slope, 1)) * Basis(Vector3.BACK, -side * 0.26)
		for k in 5:
			_box(spot + lie * Vector3(-0.72 + k * 0.36, 0, 0), Vector3(0.34, 0.05, long - roof - 0.5), TIMBER if k % 2 else TIMBER_DARK, lie)
		for end: float in [-1.0, 1.0]:
			_box(spot + lie * Vector3(0, 0.05, end * (long - roof) * 0.3), Vector3(1.8, 0.05, 0.14), TIMBER_DARK, lie)
			_box(spot + lie * Vector3(-side * 0.7, 0.085, end * (long - roof) * 0.3), Vector3(0.5, 0.02, 0.06), STEEL_DARK, lie)


# Rooms

func _chamber(id: StringName) -> void:
	var room := Plan.ROOMS[id]
	var half: float = room["half"]
	var made := Sites.made_of(id)
	var tall: float = Plan.CHAMBERS[made]["tall"]
	var middle := Transform3D(Basis.IDENTITY, Sites.middle_of(id))
	var walls: Array[Color] = [WALK, CONCRETE, CONCRETE, DAMP]
	match made:
		&"basement": walls = [WALK, PLASTER, CONCRETE, STEEL_DARK]
		&"cellar": walls = [FIELDSTONE.darkened(0.2), FIELDSTONE, TIMBER_DARK, DAMP]
		&"mine": walls = [EARTHEN, rock(), rock().darkened(0.12), EARTHEN]
		&"rock": walls = [rock().darkened(0.15), rock(), rock().darkened(0.12), DAMP]
	_stand_in(middle)
	_floor(-half, half, -half, half, walls[0])
	if made == &"drain":
		# The channels go on under steel gratings: flat bars on edge in a frame, over the dark.
		_box(Vector3(0, 0.003, 0), Vector3(2.0, 0.006, 2.0), BLACK)
		_grate(Vector2(1.0, 1.0), Transform3D.IDENTITY)
		for way in Sites.WAYS:
			var run := Sites.run_at(id, way)
			if run.is_empty() or not run["trough"]:
				continue
			var turn := Basis(Vector3.UP, atan2(way.x, way.y))
			var long := half - 1.0
			_box(turn * Vector3(0, 0.003, 1.0 + long * 0.5), Vector3(1.7, 0.006, long), BLACK, turn)
			var panels := roundi(long / 1.4)
			for k in panels:
				_grate(Vector2(0.85, long / panels * 0.5), Transform3D(turn, turn * Vector3(0, 0, 1.0 + (k + 0.5) * long / panels)))
	for way in Sites.WAYS:
		# From inside, with +x along the wall and +z into the room.
		var wall := middle * Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(way.x, 0, way.y) * half)
		_stand_in(wall)
		var holes := []
		var run := Sites.run_at(id, way)
		if not run.is_empty():
			holes.append([-run["half"], run["half"], 0.0])
			_opening(run, tall, walls[1])
		var shafts: Array[Dictionary] = []
		for i in Sites.lids_of(id):
			var lid := Sites.ways()[i]
			if lid["wall"] == way:
				var shift: float = lid.get("shift", 0.0)
				holes.append([shift - Sites.SHAFT.x * 0.5, shift + Sites.SHAFT.x * 0.5, Sites.SHAFT.y])
				shafts.append(lid)
		holes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_wall(-half, half, tall, holes, walls[1], walls[3], THIN)
		for lid in shafts:
			_stand_in(lid["frame"])
			_shaft(lid["tall"], walls[1] if made != &"drain" else SHAFT)
	_stand_in(middle)
	if made == &"drain":
		_dome(half)
		return
	_face(Vector3(-half, tall, -half), Vector3(half, tall, -half), Vector3(half, tall, half), Vector3(-half, tall, half), Vector3.DOWN, walls[2])
	if kit == null:
		return
	match made:
		&"basement":
			for k in 3:
				_box(Vector3(0, tall - 0.12, (k - 1) * half * 0.62), Vector3(half * 2.0, 0.24, 0.3), CONCRETE)
			_tube(Vector3(-half, tall - 0.42, half * 0.3), Vector3(half, tall - 0.42, half * 0.3), 0.12, PLASTER, 12)
			_tube(Vector3(-half * 0.4, tall - 0.36, -half), Vector3(-half * 0.4, tall - 0.36, half), 0.07, RUST, 10)
			_box(Vector3(half * 0.45, tall - 0.42, 0), Vector3(0.5, 0.34, half * 2.0), STEEL)
			for k in 3:
				_box(Vector3(half * 0.45, tall - 0.42, (k - 1) * half * 0.6), Vector3(0.56, 0.4, 0.06), STEEL_DARK)
		&"cellar":
			for k in 6:
				_box(Vector3(0, tall - 0.1, -half + (k + 0.5) * half / 3.0), Vector3(half * 2.0, 0.2, 0.14), TIMBER)
			_box(Vector3(0, tall - 0.3, 0), Vector3(0.22, 0.24, half * 2.0), TIMBER_DARK)
		&"mine", &"rock":
			var posts := 3 if half > 5.0 else 2
			for side: float in [-1.0, 1.0]:
				for k in posts:
					var z := (float(k) / (posts - 1) * 2.0 - 1.0) * (half - 0.7)
					_tube(Vector3(side * (half - 0.35), 0, z), Vector3(side * (half - 0.35), tall - 0.2, z), 0.14, TIMBER, 9)
			for k in posts:
				var z := (float(k) / (posts - 1) * 2.0 - 1.0) * (half - 0.7)
				_tube(Vector3(-half, tall - 0.18, z), Vector3(half, tall - 0.18, z), 0.16, TIMBER_DARK, 9)
			for k in roundi(half * 7.0):
				var turn := _dice.randf() * TAU
				var out := Vector2(cos(turn), sin(turn))
				out /= maxf(absf(out.x), absf(out.y))
				if minf(absf(out.x), absf(out.y)) < 0.5:
					continue  # Kept clear of the ways out.
				_stone(Vector3(out.x * (half - 0.1), 0.04, out.y * (half - 0.1)), Vector3(_dice.randf_range(0.25, 0.6), _dice.randf_range(0.2, 0.45), _dice.randf_range(0.25, 0.6)), _shades()[_dice.randi() % 4])


# One panel of grating, `half` its width and length.
func _grate(half: Vector2, where: Transform3D) -> void:
	if kit == null:
		return
	for side: float in [-1.0, 1.0]:
		_box(where * Vector3(side * (half.x - 0.03), 0.009, 0), Vector3(0.06, 0.018, half.y * 2.0 - 0.02), STEEL, where.basis)
		_box(where * Vector3(0, 0.009, side * (half.y - 0.035)), Vector3(half.x * 2.0, 0.018, 0.05), STEEL, where.basis)
	var bars := floori((half.y * 2.0 - 0.12) / BAR_EVERY)
	for k in bars:
		_box(where * Vector3(0, 0.007, -half.y + 0.06 + (k + 0.5) * (half.y * 2.0 - 0.12) / bars), Vector3(half.x * 2.0 - 0.1, 0.014, 0.03), STEEL, where.basis)
	_box(where * Vector3(0, 0.008, 0), Vector3(0.03, 0.016, half.y * 2.0 - 0.1), STEEL, where.basis)


# What the wall over the end of a tunnel is, down to its arch.
func _opening(run: Dictionary, tall: float, tint: Color) -> void:
	var points := arch(run)
	var half: float = run["half"]
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		_face(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, tall, 0), Vector3(a.x, tall, 0), Vector3.BACK, tint)
		if run["made"] in [&"drain", &"service", &"culvert"]:
			_box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0.05) * Vector3(1.03, 1.02, 1), Vector3(a.distance_to(b) + 0.08, 0.26, 0.12), RIB, Basis(Vector3.BACK, (b - a).angle()))
	for side: float in [-1.0, 1.0]:
		if run["made"] in [&"drain", &"service", &"culvert"]:
			_box(Vector3(side * (half + 0.12), float(run["spring"]) * 0.5, 0.05), Vector3(0.26, run["spring"], 0.12), RIB)
		else:
			_box(Vector3(side * (half + 0.08), float(run["spring"]) * 0.5 + 0.15, 0.06), Vector3(0.22, float(run["spring"]) + 0.3, 0.2), TIMBER)
	if run["made"] in [&"mine", &"rock", &"steps"]:
		_box(Vector3(0, minf(float(run["crown"]) + 0.1, tall - 0.12), 0.07), Vector3(half * 2.0 + 0.5, 0.24, 0.24), TIMBER_DARK)


func _dome(half: float) -> void:
	var steps := 4
	var rings: Array[Vector2] = []
	for k in steps + 1:
		var turn := deg_to_rad(76.0) * k / steps
		rings.append(Vector2(half * cos(turn), TALL + VAULT_RISE * sin(turn)))
	for k in steps:
		var a := rings[k]
		var b := rings[k + 1]
		for side in 4:
			var turn := Basis(Vector3.UP, side * PI * 0.5)
			var inward := Vector3(0, -(a.x - b.x), -(b.y - a.y)).normalized()
			_face(turn * Vector3(-a.x, a.y, a.x), turn * Vector3(a.x, a.y, a.x), turn * Vector3(b.x, b.y, b.x), turn * Vector3(-b.x, b.y, b.x), turn * inward, VAULT)
			# Ribs up the four edges.
			_tube(turn * Vector3(a.x - 0.05, a.y - 0.05, a.x - 0.05), turn * Vector3(b.x - 0.05, b.y - 0.05, b.x - 0.05), 0.2, RIB, 8)
	var top := rings[steps]
	_face(Vector3(-top.x, top.y, -top.x), Vector3(top.x, top.y, -top.x), Vector3(top.x, top.y, top.x), Vector3(-top.x, top.y, top.x), Vector3.DOWN, VAULT)
	# The ribs meet in a square of beams round an iron vent.
	_tube(Vector3(0, top.y - 0.06, 0), Vector3(0, top.y, 0), 0.62, STEEL_DARK, 16)
	_tube(Vector3(0, top.y - 0.07, 0), Vector3(0, top.y, 0), 0.5, BLACK, 16)
	for k in 5:
		_box(Vector3(-0.36 + k * 0.18, top.y - 0.08, 0), Vector3(0.04, 0.04, 0.98), STEEL)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		_box(turn * Vector3(0, top.y - 0.05, top.x - 0.03), Vector3(top.x * 2.0 + 0.3, 0.38, 0.34), RIB, turn)
		_box(turn * Vector3(0, TALL, half - 0.09), Vector3(half * 2.0, 0.22, 0.18), RIB, turn)


# A ladder's way up to the street, in the frame of the wall that it is let into. The ladder itself
# is drain_ladder.gd.
func _shaft(top: float, tint: Color) -> void:
	var size := Sites.SHAFT
	_recess(0.0, Vector3(size.x, top - 0.02, size.z), tint, false)
	# The near side of it, over its doorway, back to back with the wall of the room.
	var x := size.x * 0.5
	_face(Vector3(-x, size.y, 0), Vector3(x, size.y, 0), Vector3(x, top - 0.02, 0), Vector3(-x, top - 0.02, 0), Vector3.FORWARD, tint, 0.0, THIN)
	if kit == null:
		return
	# The underside of the casting that the lid lies in.
	var mid := -size.z * 0.5
	var hole := Vector2(0.6, 0.48)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (x + hole.x) * 0.5, top - 0.05, mid), Vector3(x - hole.x, 0.06, size.z), RIB)
		_box(Vector3(0, top - 0.05, mid + side * (size.z * 0.5 + hole.y) * 0.5), Vector3(hole.x * 2.0, 0.06, size.z * 0.5 - hole.y), RIB)
		_box(Vector3(side * (size.x * 0.5 + 0.09), size.y * 0.5, 0.03), Vector3(0.18, size.y, 0.06), HAZARD)
	_box(Vector3(0, size.y + 0.09, 0.03), Vector3(size.x + 0.36, 0.18, 0.06), HAZARD)
	# A cast ring for every two metres of it.
	for k in range(1, floori((top - size.y) / 2.0) + 1):
		var y := size.y + k * 2.0 - 0.6
		_box(Vector3(0, y, -size.z + 0.02), Vector3(size.x, 0.1, 0.04), RIB)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(side * (x - 0.02), y, mid), Vector3(0.04, 0.1, size.z), RIB)


# Water

## The surface in every trough of an area, as one mesh. Its u runs along the way it flows.
static func water(which: StringName) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var part: float = -WATER_AT / Sites.DEEP
	var wide := Sites.RIM - Sites.LIP * part
	var ends := Sites.TRAY_FROM + Sites.TRAY_RAMP * part
	for run: Dictionary in Sites.areas()[which]["runs"]:
		if not run["trough"]:
			continue
		var place := Sites.frame_in(run)
		var long: float = run["long"]
		var flow := Flood.way_of(run)
		var corners := [Vector3(-wide, WATER_AT, ends), Vector3(wide, WATER_AT, ends), Vector3(wide, WATER_AT, long - ends), Vector3(-wide, WATER_AT, long - ends)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var at: Vector3 = corners[k]
			tool.set_uv(Vector2(at.z * flow, at.x))
			tool.add_vertex(place * at)
	return tool.commit()


## The surface of a flood over all of an area, as one mesh that is lifted to where the water stands.
static func flood(which: StringName) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for run: Dictionary in Sites.areas()[which]["runs"]:
		var place := Sites.frame_in(run)
		var long: float = run["long"]
		if Flood.is_climb(run):
			place = Transform3D(Basis(place.basis.x, Vector3.UP, Vector3(run["way"].x, 0, run["way"].y)), place.origin)
			long = minf(Flood.MOST / float(run["slope"]), long)
		_sheet(tool, place, Vector2(-float(run["half"]), 0), Vector2(run["half"], long), Flood.way_of(run))
	for room: StringName in Sites.areas()[which]["rooms"]:
		var half: float = Plan.ROOMS[room]["half"]
		var turn := Flood.flow_in(room)
		_sheet(tool, Transform3D(Basis(Vector3.UP, atan2(turn.x, turn.z)) if turn.length() > 0.1 and absf(turn.x * turn.z) < 0.01 else Basis.IDENTITY, Sites.middle_of(room)), Vector2(-half, -half), Vector2(half, half), 1.0)
	for i: int in Sites.areas()[which]["ways"]:
		var way := Sites.ways()[i]
		if way["kind"] == &"lid":
			_sheet(tool, way["frame"], Vector2(-Sites.SHAFT.x * 0.5, -Sites.SHAFT.z), Vector2(Sites.SHAFT.x * 0.5, 0), 1.0)
	return tool.commit()


static func _sheet(tool: SurfaceTool, place: Transform3D, a: Vector2, b: Vector2, flow: float) -> void:
	var corners := [Vector3(a.x, 0, a.y), Vector3(b.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(a.x, 0, b.y)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		var at: Vector3 = corners[k]
		tool.set_uv(Vector2(at.z * flow, at.x))
		tool.add_vertex(place * at)
