extends RefCounted
## The concrete of the hub: the round bore in cast segments and the steel mouths of its pod bays.
## Every wall and floor is drawn and made solid by the same call, as in drain_build.gd, so what
## can be seen is what can be stood on. What is inside a mouth is tunnel_transit/transit_build.gd's.
##
## All of it is in the space of vault_sites.gd, from the middle of the hub's floor.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const LINING := Color("B9BAB4")
const PORTAL := Color("A3A6A2")
const FLOOR := Color("8B8E8B")
const DARK := Color("2A3036")
const STEEL := Color("77828B")
const STEEL_DARK := Color("414A52")
const HAZARD := Color("E2A92A")
const RUST := Color("9A5A34")
const FRAME := Color("7A8791")  # The posts of the gates, the racks and the hoops.
const COPPER := Color("A8683E")
const PANEL_GREEN := Color("8C9A88")
const LAMP := Color("FFF1D6")
const WARM := Color("FFCB82")

const KINDS: Dictionary[Color, int] = {
	LINING: Surface.Kind.AGED, PORTAL: Surface.Kind.FORMED, FLOOR: Surface.Kind.AGED,
	STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL, RUST: Surface.Kind.STEEL,
	FRAME: Surface.Kind.STEEL, COPPER: Surface.Kind.STEEL, PANEL_GREEN: Surface.Kind.STEEL,
}

const THICK := 0.4
const SUNK := 0.015  # As in drain_build.gd.
const LIP := 0.6  # As far as the concrete goes into a mouth.
const SEEN_FROM := 120.0
## Where the lining ends and a gate's flat wall begins, along the hub.
const BAYS: Array[float] = [-30.0, -27.0, -21.0, -15.0, -9.0, -3.0, 3.0, 9.0, 15.0, 21.0, 27.0, 30.0]
const POST := Vector3(0.34, 3.0, 0.22)  # Either side of a gate, standing out from its wall.
const POST_AT := 2.82

var kit: Kit
var solids: Array[PackedVector3Array] = []
var frame := Transform3D.IDENTITY
## What the lining and the smaller parts are painted with, for vault_lights.gd.
var coats: Array[ShaderMaterial] = []

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _marks := PackedVector2Array()


func _init(draw: bool) -> void:
	if draw:
		kit = Kit.new()
		kit.ground_shade = false
		kit.kinds = KINDS
		kit.batch = "parts"
	_hub()
	for i in Sites.STATIONS.size():
		_gate(i)
	_fittings()


func body() -> StaticBody3D:
	var made := StaticBody3D.new()
	made.name = "VaultConcrete"
	made.collision_layer = 1
	made.collision_mask = 0
	made.set_meta(&"surface", "stone")
	for points in solids:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		made.add_child(shape)
	return made


func commit(into: Node3D) -> void:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _colors
	data[Mesh.ARRAY_TEX_UV] = _marks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var lining := MeshInstance3D.new()
	lining.name = "Lining"
	lining.mesh = mesh
	coats = [_paint(1.0), _paint(0.0)]
	lining.material_override = coats[0]
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(lining)
	var parts := kit.commit(into, coats[1], ["parts", "lamps"])
	if parts.has("lamps"):
		(parts["lamps"] as MeshInstance3D).material_override = Kit.glowing(1.5)


static func _paint(joints: float) -> ShaderMaterial:
	var coat := ShaderMaterial.new()
	coat.shader = load("res://scripts/world_gen/tunnel_vaults/vault_concrete.gdshader")
	coat.set_shader_parameter(&"joints", joints)
	return Surface.dress(coat)


func _stand_in(where: Transform3D) -> void:
	frame = where
	if kit:
		kit.frame = where


# Pieces

# One panel, seen from the side that its normals point to and solid behind it. The corners go
# round it, and `marks` are metres along the bore and round it.
func _panel(corners: Array[Vector3], facing: Array[Vector3], marks: Array[Vector2], tint: Color, sunk := 0.0) -> void:
	if kit:
		var flat := (corners[1] - corners[0]).cross(corners[2] - corners[0])
		if flat.length_squared() < 1e-9:
			flat = (corners[2] - corners[0]).cross(corners[3] - corners[0])
		var order: Array = [0, 2, 1, 0, 3, 2] if flat.dot(facing[0]) > 0.0 else [0, 1, 2, 0, 2, 3]
		for k: int in order:
			_points.append(frame * corners[k])
			_normals.append((frame.basis * facing[k]).normalized())
			_colors.append(Surface.marked(tint, KINDS.get(tint, 0)))
			_marks.append(marks[k])
	var hull := PackedVector3Array()
	for k in 4:
		hull.append(frame * (corners[k] - facing[k] * sunk))
		hull.append(frame * (corners[k] - facing[k] * (THICK + sunk)))
	solids.append(hull)


func _flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, tint: Color, sunk := 0.0) -> void:
	# Joints along whichever way the panel lies.
	var marks: Array[Vector2] = []
	for corner: Vector3 in [a, b, c, d]:
		marks.append(Vector2(corner.x, corner.z) if absf(facing.y) > 0.9 else Vector2(corner.x + corner.z, corner.y))
	_panel([a, b, c, d], [facing, facing, facing, facing], marks, tint, sunk)


func _block(low: Vector3, high: Vector3) -> void:
	var hull := PackedVector3Array()
	for x: float in [low.x, high.x]:
		for y: float in [low.y, high.y]:
			for z: float in [low.z, high.z]:
				hull.append(frame * Vector3(x, y, z))
	solids.append(hull)


# A length of round lining between two angles, seen from inside.
func _shell(radius: float, rise: float, from: float, to: float, facets: int, z0: float, z1: float, tint: Color) -> void:
	for k in facets:
		var a := lerpf(from, to, float(k) / facets)
		var b := lerpf(from, to, float(k + 1) / facets)
		_curve(radius, rise, a, b, z0, z1, tint)


func _curve(radius: float, rise: float, a: float, b: float, z0: float, z1: float, tint: Color) -> void:
	var one := Vector3(cos(a), sin(a), 0)
	var two := Vector3(cos(b), sin(b), 0)
	var up := Vector3(0, rise, 0)
	_panel([up + one * radius + Vector3(0, 0, z0), up + two * radius + Vector3(0, 0, z0), up + two * radius + Vector3(0, 0, z1), up + one * radius + Vector3(0, 0, z1)],
		[-one, -two, -two, -one], [Vector2(z0, a * radius), Vector2(z0, b * radius), Vector2(z1, b * radius), Vector2(z1, a * radius)], tint)


func _box(at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	if kit:
		kit.box(at, size, tint, turn, 0.0)


func _tube(a: Vector3, b: Vector3, radius: float, tint: Color, sides := 10) -> void:
	if kit:
		kit.tube(a, b, radius, tint, sides)


func _lamp(at: Vector3, size: Vector3, tint := LAMP) -> void:
	if kit:
		kit.batch = "lamps"
		kit.box(at, size, tint, Basis.IDENTITY, 0.0)
		kit.batch = "parts"


# The hub

func _hub() -> void:
	_stand_in(Transform3D.IDENTITY)
	var long := Sites.LONG
	for k in BAYS.size() - 1:
		_flat(Vector3(-Sites.HALF, 0, BAYS[k]), Vector3(Sites.HALF, 0, BAYS[k]), Vector3(Sites.HALF, 0, BAYS[k + 1]), Vector3(-Sites.HALF, 0, BAYS[k + 1]), Vector3.UP, FLOOR, SUNK)
	var foot := asin(-Sites.RISE / Sites.RADIUS)
	var brow := asin((Sites.PANEL_TALL - Sites.RISE) / Sites.RADIUS)
	for k in BAYS.size() - 1:
		var z0 := BAYS[k]
		var z1 := BAYS[k + 1]
		_shell(Sites.RADIUS, Sites.RISE, brow, PI - brow, 12, z0, z1, LINING)
		if k % 2 == 0:
			_shell(Sites.RADIUS, Sites.RISE, foot, brow, 5, z0, z1, LINING)
			_shell(Sites.RADIUS, Sites.RISE, PI - brow, PI - foot, 5, z0, z1, LINING)
			continue
		# The lining bulges out past the flat wall of a gate, so both ends of that wall are closed.
		for side: float in [-1.0, 1.0]:
			for n in 5:
				var a := lerpf(foot, brow, n / 5.0)
				var b := lerpf(foot, brow, (n + 1) / 5.0)
				var low := Vector3(side * cos(a) * Sites.RADIUS, Sites.RISE + sin(a) * Sites.RADIUS, 0)
				var high := Vector3(side * cos(b) * Sites.RADIUS, Sites.RISE + sin(b) * Sites.RADIUS, 0)
				var inner := side * (Sites.PANEL - 0.02)
				for end: Array in [[z0, Vector3.FORWARD], [z1, Vector3.BACK]]:
					var at := Vector3(0, 0, end[0])
					_flat(low + at, high + at, Vector3(inner, high.y, end[0]), Vector3(inner, low.y, end[0]), end[1], PORTAL)
	# Both ends.
	for way: float in [-1.0, 1.0]:
		_disc(Sites.RADIUS, Sites.RISE, foot, 20, way * long, Vector3(0, 0, -way), PORTAL)
	if kit == null:
		_block(Vector3(-4.4, 0, -long), Vector3(4.4, 6.9, -long + 1.7))
		return
	# A steel hoop at both ends and in the middle of every length of the lining, down to the floor.
	for k in range(0, BAYS.size() - 1, 2):
		for z: float in ([BAYS[k] + 0.16, (BAYS[k] + BAYS[k + 1]) * 0.5, BAYS[k + 1] - 0.16] if BAYS[k + 1] - BAYS[k] > 4.0 else [BAYS[k] + 0.16, BAYS[k + 1] - 0.16]):
			for n in 12:
				_rib(lerpf(brow, PI - brow, n / 12.0), lerpf(brow, PI - brow, (n + 1) / 12.0), z)
			for n in 5:
				_rib(lerpf(foot, brow, n / 5.0), lerpf(foot, brow, (n + 1) / 5.0), z)
				_rib(lerpf(PI - brow, PI - foot, n / 5.0), lerpf(PI - brow, PI - foot, (n + 1) / 5.0), z)
	_overhead(long)
	for k in range(0, BAYS.size() - 1, 2):
		_wall_pipes(BAYS[k], BAYS[k + 1])
	_cutter()


# What hangs under the crown: the lights in their cages, the trays that feed them and the air main.
func _overhead(long: float) -> void:
	for at in Sites.strips():
		_housing(at.origin, Basis.IDENTITY, 0.3)
	for side: float in [-1.0, 1.0]:
		var x := side * 3.25
		_box(Vector3(x, 5.36, 0), Vector3(0.4, 0.03, long * 2.0), STEEL_DARK)
		for edge: float in [-0.2, 0.2]:
			_box(Vector3(x + edge, 5.4, 0), Vector3(0.025, 0.12, long * 2.0), FRAME)
		for k in 4:
			var at := x + (k - 1.5) * 0.085
			_tube(Vector3(at, 5.415, -long), Vector3(at, 5.415, long), 0.032, [DARK, COPPER, DARK, HAZARD.darkened(0.35)][k], 6)
		for k in 20:
			var z := -long + 1.5 + k * 3.0
			_box(Vector3(x, 5.335, z), Vector3(0.46, 0.035, 0.07), FRAME)
			_tube(Vector3(x, 5.35, z), Vector3(x, 5.63, z), 0.014, FRAME, 5)
		# From the tray to the row of lights, under the lining.
		for at in Sites.strips().slice(0, Sites.STRIPS):
			_hoop(4.72, acos(3.2 / 4.72), acos(1.7 / 4.72), at.origin.z + 0.8, 0.02, DARK, side)
		_box(Vector3(side * (Sites.HALF - 0.13), 0.004, 0), Vector3(0.1, 0.008, long * 2.0), HAZARD)
	_tube(Vector3(0, 6.6, -long), Vector3(0, 6.6, long), 0.17, STEEL, 12)
	for k in 12:
		var z := -long + 2.5 + k * 5.0
		_tube(Vector3(0, 6.6, z - 0.05), Vector3(0, 6.6, z + 0.05), 0.22, FRAME, 12)


# A caged light: `at` is the middle of its glass.
func _housing(at: Vector3, turn: Basis, rods: float) -> void:
	_box(at + Vector3.UP * 0.06, Vector3(0.36, 0.12, 2.0), FRAME, turn)
	for side: float in [-1.0, 1.0]:
		_box(at + turn * Vector3(side * 0.165, -0.03, 0), Vector3(0.03, 0.1, 1.96), STEEL_DARK, turn)
		_box(at + turn * Vector3(0, -0.02, side * 0.95), Vector3(0.36, 0.14, 0.1), HAZARD.darkened(0.2), turn)
		_tube(at + turn * Vector3(0, 0.1, side * 0.7), at + turn * Vector3(0, 0.1 + rods, side * 0.7), 0.014, STEEL_DARK, 5)
	for k in 5:
		_box(at + turn * Vector3(0, -0.085, (k - 2) * 0.36), Vector3(0.34, 0.016, 0.02), STEEL_DARK, turn)


# Two pipes and a bundle of conduit along each side, high enough to walk under.
func _wall_pipes(z0: float, z1: float) -> void:
	for side: float in [-1.0, 1.0]:
		for row: Array in [[3.98, 0.085, RUST], [3.72, 0.055, STEEL], [3.56, 0.03, COPPER], [3.48, 0.03, DARK]]:
			var x := side * (_lining_at(row[0]) - 0.05 - 0.09)
			_tube(Vector3(x, row[0], z0), Vector3(x, row[0], z1), row[1], row[2], 10 if row[1] > 0.05 else 6)
		var count := roundi((z1 - z0) / 3.0)
		for k in count:
			var z := z0 + (k + 0.5) * (z1 - z0) / count
			var low := Vector3(side * (_lining_at(3.42) - 0.05), 3.42, z)
			var high := Vector3(side * (_lining_at(4.1) - 0.05), 4.1, z)
			_box((low + high) * 0.5, Vector3(0.05, low.distance_to(high), 0.1), FRAME, Basis(Vector3.BACK, -(high - low).signed_angle_to(Vector3.UP, Vector3.BACK)))


## How far from the middle the lining is at some height.
static func _lining_at(y: float) -> float:
	return sqrt(Sites.RADIUS * Sites.RADIUS - (y - Sites.RISE) * (y - Sites.RISE))


# A thin pipe round the lining between two angles, on one side or the other.
func _hoop(radius: float, from: float, to: float, z: float, thick: float, tint: Color, side: float) -> void:
	for k in 6:
		var a := lerpf(from, to, k / 6.0)
		var b := lerpf(from, to, (k + 1) / 6.0)
		_tube(Vector3(side * cos(a) * radius, Sites.RISE + sin(a) * radius, z), Vector3(side * cos(b) * radius, Sites.RISE + sin(b) * radius, z), thick, tint, 5)


func _rivet(at: Vector3, out: Vector3, tint := STEEL) -> void:
	_tube(at, at + out * 0.022, 0.026, tint, 6)


func _rib(a: float, b: float, z: float) -> void:
	var radius := Sites.RADIUS - 0.05
	var one := Vector3(cos(a) * radius, Sites.RISE + sin(a) * radius, z)
	var two := Vector3(cos(b) * radius, Sites.RISE + sin(b) * radius, z)
	_box((one + two) * 0.5, Vector3(one.distance_to(two) + 0.05, 0.12, 0.26), FRAME, Basis(Vector3.BACK, (two - one).angle_to(Vector3.RIGHT) * signf(two.y - one.y)))


# A round wall that stands on the floor.
func _disc(radius: float, rise: float, foot: float, facets: int, z: float, facing: Vector3, tint: Color) -> void:
	var middle := Vector3(0, rise, z)
	for k in facets:
		var a := lerpf(foot, PI - foot, float(k) / facets)
		var b := lerpf(foot, PI - foot, float(k + 1) / facets)
		var one := middle + Vector3(cos(a), sin(a), 0) * radius
		var two := middle + Vector3(cos(b), sin(b), 0) * radius
		_flat(middle, one, two, two.lerp(middle, 0.5), facing, tint)
	var low := cos(foot) * radius
	_flat(middle, Vector3(-low, 0, z), Vector3(low, 0, z), Vector3(low, 0, z).lerp(middle, 0.5), facing, tint)


# The machine that bored all this, parked for good at the north end with its face to the rock
# it never got to: only the back of the shield and the drive are to be seen.
func _cutter() -> void:
	var z := -Sites.LONG
	_block(Vector3(-4.4, 0, z), Vector3(4.4, 6.9, z + 1.7))
	var middle := Vector3(0, Sites.RISE, z)
	_tube(middle, middle + Vector3(0, 0, 1.1), 4.62, STEEL_DARK, 36)
	_tube(middle + Vector3(0, 0, 1.1), middle + Vector3(0, 0, 1.22), 4.3, HAZARD.darkened(0.12), 36)
	_tube(middle + Vector3(0, 0, 1.22), middle + Vector3(0, 0, 1.28), 4.05, DARK, 36)
	_tube(middle + Vector3(0, 0, 1.28), middle + Vector3(0, 0, 1.6), 1.35, STEEL, 24)
	_tube(middle + Vector3(0, 0, 1.6), middle + Vector3(0, 0, 1.7), 0.7, HAZARD, 20)
	for k in 8:
		var way := Vector3(cos(TAU * k / 8.0 + 0.2), sin(TAU * k / 8.0 + 0.2), 0)
		if way.y < -0.75:
			continue
		var turn := Basis(Vector3.BACK, atan2(way.y, way.x))
		_box(middle + way * 2.55 + Vector3(0, 0, 1.36), Vector3(2.5, 0.5, 0.2), STEEL_DARK.lightened(0.08), turn)
		for n in 3:
			var at := middle + way * (1.75 + n * 0.8) + Vector3(0, 0, 1.44)
			_tube(at, at + Vector3(0, 0, 0.12), 0.2, STEEL, 12)
			_tube(at + Vector3(0, 0, 0.12), at + Vector3(0, 0, 0.16), 0.08, DARK, 8)
	for side: float in [-1.0, 1.0]:
		_lamp(middle + Vector3(side * 3.1, 2.55, 1.3), Vector3(0.3, 0.3, 0.12), Color("FFA62E"))


# The gates

## The angles round a gate's bore. The two corners of the flat wall are among them, so that the
## pieces between the round hole and that wall leave no gaps.
static func rays() -> PackedFloat32Array:
	var foot := asin(-Sites.GATE_RISE / Sites.GATE_RADIUS)
	var low := atan2(-Sites.GATE_RISE, Sites.PANEL_HALF)
	var high := atan2(Sites.PANEL_TALL - Sites.GATE_RISE, Sites.PANEL_HALF)
	var half := [foot, low, -0.12, 0.16, 0.42, high * 0.86, high, 1.04, 1.3]
	var all := PackedFloat32Array()
	for a: float in half:
		all.append(a)
	all.append(PI * 0.5)
	for k in half.size():
		all.append(PI - float(half[half.size() - 1 - k]))
	return all


# How far the edge of the flat wall is along a ray from the middle of the hole.
static func _to_edge(a: float) -> float:
	var far := Sites.PANEL_HALF / maxf(absf(cos(a)), 1e-5)
	var tall := Sites.PANEL_TALL - Sites.GATE_RISE if sin(a) > 0.0 else Sites.GATE_RISE
	return minf(far, tall / maxf(absf(sin(a)), 1e-5))


func _gate(i: int) -> void:
	_stand_in(Sites.gate_of(i))
	var tint := Sites.tint_of(i)
	var long := LIP
	var up := Vector3(0, Sites.GATE_RISE, 0)
	var turns := rays()
	_flat(Vector3(-Sites.GATE_HALF, 0, -0.12), Vector3(Sites.GATE_HALF, 0, -0.12), Vector3(Sites.GATE_HALF, 0, long), Vector3(-Sites.GATE_HALF, 0, long), Vector3.UP, FLOOR, SUNK)
	for k in turns.size() - 1:
		var a := turns[k]
		var b := turns[k + 1]
		_curve(Sites.GATE_RADIUS, Sites.GATE_RISE, a, b, 0.0, long, LINING)
		var one := Vector3(cos(a), sin(a), 0)
		var two := Vector3(cos(b), sin(b), 0)
		# The wall round the mouth.
		if _to_edge(a) > Sites.GATE_RADIUS + 0.001 or _to_edge(b) > Sites.GATE_RADIUS + 0.001:
			_flat(up + one * Sites.GATE_RADIUS, up + two * Sites.GATE_RADIUS, up + two * _to_edge(b), up + one * _to_edge(a), Vector3.FORWARD, PORTAL)
	for side: float in [-1.0, 1.0]:
		_block(Vector3(side * POST_AT - POST.x * 0.5, 0, -POST.z), Vector3(side * POST_AT + POST.x * 0.5, POST.y, 0.1))
	if kit == null:
		return
	# A steel collar round the mouth in the colour of the place.
	for k in turns.size() - 1:
		_collar(turns[k], turns[k + 1], Sites.GATE_RADIUS + 0.1, 0.2, -0.05, 0.14, tint)
	_blast_frame(tint)
	_line(i, tint)


# The steel round a mouth: two posts, two shoulders and a lintel, riveted to the wall, with a
# band in the colour of the place and stripes at the foot. The hub is towards -z.
func _blast_frame(tint: Color) -> void:
	var face := -POST.z
	var out := Vector3.FORWARD
	for side: float in [-1.0, 1.0]:
		var x := side * POST_AT
		_box(Vector3(x, POST.y * 0.5, face * 0.5), Vector3(POST.x, POST.y, POST.z), FRAME)
		_box(Vector3(x, 0.07, face * 0.5 - 0.02), Vector3(POST.x + 0.02, 0.14, POST.z + 0.04), STEEL_DARK)
		_box(Vector3(x, 1.98, face - 0.012), Vector3(0.1, 1.5, 0.024), tint)
		# Warning stripes, from the foot to the hip.
		_box(Vector3(x, 0.62, face - 0.006), Vector3(POST.x - 0.06, 0.9, 0.012), HAZARD)
		for k in 4:
			var y := 0.2 + k * 0.22
			var half := POST.x * 0.5 - 0.03
			kit.quad(Vector3(x - half, y, face - 0.016), Vector3(x + half, y + 0.14, face - 0.016), Vector3(x + half, y + 0.25, face - 0.016), Vector3(x - half, y + 0.11, face - 0.016), out, DARK)
		for k in 7:
			for edge: float in [-0.12, 0.12]:
				_rivet(Vector3(x + edge, 1.2 + k * 0.27, face), out)
		var foot := Vector3(side * POST_AT, 2.9, face * 0.5)
		var top := Vector3(side * 1.72, 3.78, face * 0.5)
		var lean := Basis(Vector3.BACK, (top - foot).angle_to(Vector3.LEFT * side) * -side)
		_box((foot + top) * 0.5, Vector3(foot.distance_to(top) + 0.16, 0.28, POST.z - 0.02), FRAME, lean)
		for k in 5:
			var along := foot.lerp(top, 0.14 + k * 0.18)
			_rivet(Vector3(along.x, along.y, face + 0.01), out)
		# What the amber lamp sits on.
		_box(Vector3(side * Sites.BEACON_AT.x, Sites.BEACON_AT.y, face - 0.015), Vector3(0.26, 0.26, 0.05), STEEL_DARK)
	_box(Vector3(0, 3.79, face * 0.5), Vector3(3.6, 0.2, POST.z), FRAME)
	for k in 11:
		_rivet(Vector3((k - 5) * 0.32, 3.79, face), out)
	# The sill.
	_box(Vector3(0, 0.006, -0.12), Vector3(4.6, 0.012, 0.42), STEEL_DARK)
	for k in 12:
		_box(Vector3((k - 5.5) * 0.37, 0.0135, -0.12), Vector3(0.17, 0.003, 0.36), HAZARD)


# What stands and hangs along the walls. All of it is solid from the floor up, so nobody can
# wedge themselves in under it.
func _fittings() -> void:
	for row in Sites.BOARDS:
		_stand_in(Sites.stood(row[0], row[1]))
		_block(Vector3(-Sites.BOARD.x * 0.5 - 0.08, -row[0].y, -0.5), Vector3(Sites.BOARD.x * 0.5 + 0.08, Sites.BOARD.y * 0.5 + 0.08, 0.17))
		if kit:
			_bezel()
	_stand_in(Sites.stood(Sites.RACK, Sites.RACK_YAW))
	_block(Vector3(-Sites.RACK_WIDE * 0.5, 0, -0.5), Vector3(Sites.RACK_WIDE * 0.5, Sites.RACK_TOP + 0.37, 0.5))
	if kit:
		_rack()
	_stand_in(Sites.stood(Sites.BANK, Sites.BANK_YAW))
	_block(Vector3(-Sites.BANK_SIZE.x * 0.5, 0, -0.5), Vector3(Sites.BANK_SIZE.x * 0.5, Sites.BANK_SIZE.y, Sites.BANK_SIZE.z))
	if kit:
		_bank()
	for row in Sites.SWITCHES:
		_stand_in(Sites.stood(row[1], row[2]))
		var size := Sites.SWITCH_SIZE
		_block(Vector3(-size.x * 0.5, -row[1].y, -0.4), Vector3(size.x * 0.5, size.y * 0.5, size.z))
		if kit:
			_switch_box(row[0] != &"beacons")
	for row in Sites.CONTAINERS:
		_stand_in(Sites.stood(Vector3(row[1].x, 0, row[1].z), row[2]))
		if row[0]:
			_block(Vector3(-Sites.LEDGE.x * 0.5, 0, -0.7), Vector3(Sites.LEDGE.x * 0.5, Sites.LEDGE.y, Sites.LEDGE.z * 0.5 - 0.09))
			if kit:
				_ledge()
	_stand_in(Transform3D.IDENTITY)


# The steel edge of a map board and the two posts that carry it.
func _bezel() -> void:
	var half := Sites.BOARD * 0.5
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (half.x + 0.03), 0, 0.07), Vector3(0.1, Sites.BOARD.y + 0.16, 0.2), FRAME)
		_box(Vector3(0, side * (half.y + 0.03), 0.07), Vector3(Sites.BOARD.x, 0.1, 0.2), FRAME)
		_box(Vector3(side * half.x * 0.7, -half.y - 0.4, 0.0), Vector3(0.12, 0.76, 0.1), STEEL_DARK)
		for k in 6:
			_rivet(Vector3(side * (half.x + 0.03), (k - 2.5) * 0.46, 0.17), Vector3.BACK)
		for k in 10:
			_rivet(Vector3((k - 4.5) * 0.54, side * (half.y + 0.03), 0.17), Vector3.BACK)


func _rack() -> void:
	var half := Sites.RACK_WIDE * 0.5
	var shelf := Sites.RACK_SHELF
	var tall := Sites.RACK_TOP + 0.37
	var back := Sites.RACK_TOP - shelf + 0.06
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (half - 0.05), tall * 0.5, 0.1), Vector3(0.1, tall, 0.14), FRAME)
		_box(Vector3(side * (half - 0.05), 0.06, 0.24), Vector3(0.12, 0.12, 0.5), STEEL_DARK)
		for k in 5:
			_rivet(Vector3(side * (half - 0.05), 0.4 + k * 0.42, 0.17), Vector3.BACK)
	_box(Vector3(0, Sites.RACK_TOP - back * 0.5, 0.06), Vector3(Sites.RACK_WIDE - 0.2, back, 0.04), PANEL_GREEN)
	# The sheet is pressed into ridges.
	for k in 5:
		_box(Vector3((k - 2) * 0.34, Sites.RACK_TOP - back * 0.5, 0.085), Vector3(0.05, back - 0.06, 0.02), PANEL_GREEN.lightened(0.1))
	_box(Vector3(0, shelf - 0.03, 0.27), Vector3(Sites.RACK_WIDE - 0.1, 0.06, 0.42), FRAME)
	_box(Vector3(0, shelf - 0.02, 0.465), Vector3(Sites.RACK_WIDE - 0.1, 0.1, 0.03), HAZARD)
	_box(Vector3(0, shelf * 0.5 - 0.02, 0.12), Vector3(Sites.RACK_WIDE - 0.2, shelf - 0.08, 0.04), STEEL_DARK)
	for k in Sites.RACK_GUNS.size():
		# A padded fork for the barrel.
		var x := Sites.rack_x(k) + Sites.RACK_BORE
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 0.035, Sites.RACK_FORKS[k], 0.19), Vector3(0.018, 0.035, 0.22), DARK)


# The strongroom's front: a riveted steel wall with a round door in it, eight bolts and a wheel,
# and next to it the counter where money goes in and out.
func _bank() -> void:
	var size := Sites.BANK_SIZE
	var half := size.x * 0.5
	var face := 0.16
	_box(Vector3(0, size.y * 0.5, 0.0), Vector3(size.x, size.y, face * 2.0), FRAME)
	_box(Vector3(0, 0.08, 0.06), Vector3(size.x + 0.06, 0.16, face * 2.0), STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (half - 0.07), size.y * 0.5, face + 0.03), Vector3(0.14, size.y, 0.06), STEEL_DARK)
		for k in 9:
			_rivet(Vector3(side * (half - 0.07), 0.3 + k * 0.25, face + 0.06), Vector3.BACK)
	_box(Vector3(0.28, size.y * 0.5 - 0.1, face + 0.02), Vector3(0.08, size.y - 0.3, 0.04), STEEL_DARK)
	# The door.
	var at := Sites.BANK_DOOR + Vector3(0, 0, face)
	_tube(at, at + Vector3(0, 0, 0.07), 0.9, STEEL_DARK, 40)
	_tube(at + Vector3(0, 0, 0.07), at + Vector3(0, 0, 0.15), 0.78, STEEL, 40)
	_tube(at + Vector3(0, 0, 0.15), at + Vector3(0, 0, 0.19), 0.56, FRAME, 40)
	for k in 8:
		var turn := Basis(Vector3.BACK, k * TAU / 8.0)
		_box(at + turn * Vector3(0.67, 0, 0.17), Vector3(0.26, 0.09, 0.07), STEEL_DARK, turn)
		_rivet(at + turn * Vector3(0.84, 0, 0.07), Vector3.BACK)
		_rivet(at + Basis(Vector3.BACK, (k + 0.5) * TAU / 8.0) * Vector3(0.49, 0, 0.19), Vector3.BACK)
	# Its hinges, on the side away from the counter.
	for y: float in [-0.48, 0.48]:
		_tube(at + Vector3(-0.86, y - 0.14, 0.12), at + Vector3(-0.86, y + 0.14, 0.12), 0.06, STEEL_DARK, 12)
	# The wheel.
	var hub := at + Vector3(0, 0, 0.27)
	_tube(at + Vector3(0, 0, 0.19), hub + Vector3(0, 0, 0.03), 0.055, STEEL_DARK, 14)
	for k in 20:
		var one := Vector3(cos(k * TAU / 20.0), sin(k * TAU / 20.0), 0) * 0.27
		var two := Vector3(cos((k + 1) * TAU / 20.0), sin((k + 1) * TAU / 20.0), 0) * 0.27
		_tube(hub + one, hub + two, 0.02, HAZARD, 8)
	for k in 5:
		_tube(hub, hub + Basis(Vector3.BACK, k * TAU / 5.0 + PI * 0.5) * Vector3(0.27, 0, 0), 0.016, HAZARD, 8)
	# The counter: a cabinet, a shelf to lean on, the slot for the notes and the hood of the screen.
	var desk := Sites.BANK_DESK
	_box(Vector3(desk.x, desk.y * 0.5, 0.24), Vector3(1.14, desk.y, 0.3), PANEL_GREEN)
	for k in 5:
		_box(Vector3(desk.x + (k - 2) * 0.2, desk.y * 0.5 - 0.04, 0.393), Vector3(0.04, desk.y - 0.24, 0.016), PANEL_GREEN.lightened(0.1))
	_box(Vector3(desk.x, desk.y + 0.02, 0.3), Vector3(1.22, 0.05, 0.36), STEEL_DARK)
	_box(Vector3(desk.x, desk.y - 0.02, 0.475), Vector3(1.22, 0.05, 0.02), HAZARD)
	_box(Vector3(desk.x, desk.y + 0.16, face + 0.03), Vector3(0.5, 0.1, 0.06), FRAME.darkened(0.2))
	_box(Vector3(desk.x, desk.y + 0.16, face + 0.055), Vector3(0.38, 0.026, 0.02), DARK)
	var screen := Sites.BANK_SCREEN
	var mid := Vector3(desk.x, desk.y + 0.56, face)
	_box(mid + Vector3(0, 0, 0.03), Vector3(screen.x + 0.14, screen.y + 0.14, 0.08), STEEL_DARK)
	_box(mid + Vector3(0, screen.y * 0.5 + 0.09, 0.12), Vector3(screen.x + 0.18, 0.04, 0.22), STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			_rivet(mid + Vector3(side * (screen.x * 0.5 + 0.045), y * (screen.y * 0.5 + 0.045), 0.07), Vector3.BACK)


func _switch_box(mains: bool) -> void:
	var size := Sites.SWITCH_SIZE
	_box(Vector3(0, 0, size.z * 0.5 - 0.1), Vector3(size.x, size.y, size.z), PANEL_GREEN if mains else HAZARD.darkened(0.12))
	_box(Vector3(0, -0.02, size.z - 0.09), Vector3(size.x - 0.1, size.y - 0.22, 0.02), STEEL_DARK)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			_rivet(Vector3(x * (size.x * 0.5 - 0.035), y * (size.y * 0.5 - 0.035), size.z - 0.1), Vector3.BACK)
	# Its cable goes up into the pipes along the wall.
	_tube(Vector3(0, size.y * 0.5, 0.0), Vector3(0, 2.14, 0.0), 0.028, COPPER, 6)
	_box(Vector3(0, size.y * 0.5 + 0.7, 0.0), Vector3(0.12, 0.06, 0.07), FRAME)


func _ledge() -> void:
	var size := Sites.LEDGE
	_box(Vector3(0, size.y - 0.03, -0.06), Vector3(size.x, 0.06, size.z), FRAME)
	_box(Vector3(0, size.y - 0.1, size.z * 0.5 - 0.07), Vector3(size.x, 0.1, 0.03), HAZARD)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (size.x * 0.5 - 0.06), size.y * 0.5 - 0.03, 0.12), Vector3(0.08, size.y - 0.06, 0.08), STEEL_DARK)
	_box(Vector3(0, 0.24, 0.12), Vector3(size.x - 0.1, 0.05, 0.06), STEEL_DARK)


func _collar(a: float, b: float, radius: float, wide: float, z: float, deep: float, tint: Color) -> void:
	var one := Vector3(cos(a), sin(a), 0) * radius
	var two := Vector3(cos(b), sin(b), 0) * radius
	_box((one + two) * 0.5 + Vector3(0, Sites.GATE_RISE, z), Vector3(one.distance_to(two) + wide * 0.2, wide, deep), tint, Basis(Vector3.BACK, (a + b) * 0.5 + PI * 0.5))


# A painted line from the middle of the hub to the pod, one for each place.
func _line(i: int, tint: Color) -> void:
	var gate: float = Sites.STATIONS[i]["gate"]
	var side: float = Sites.STATIONS[i]["side"]
	# Those that go further keep nearer to the middle.
	var lane := side * (1.2 - 0.4 * absf(gate) / Sites.GATE_EVERY)
	_stand_in(Transform3D.IDENTITY)
	if gate != 0.0:
		var from := signf(gate) * 1.2
		_box(Vector3(lane, 0.005, (gate + from) * 0.5), Vector3(0.14, 0.01, absf(gate - from) + 0.14), tint)
	var to := side * (Sites.PANEL - 0.45)
	_box(Vector3((lane + to) * 0.5, 0.006, gate), Vector3(absf(to - lane), 0.01, 0.14), tint)
	for turn: float in [-1.0, 1.0]:
		_box(Vector3(to - side * 0.17, 0.006, gate + turn * 0.17), Vector3(0.52, 0.01, 0.14), tint, Basis(Vector3.UP, side * turn * PI * 0.25))
