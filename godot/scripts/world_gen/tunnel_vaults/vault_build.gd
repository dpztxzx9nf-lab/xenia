extends RefCounted
## The concrete of the tunnel vaults: the round hub in cast segments, the bores of its gates and
## the bulkheads with the hatches. Every wall and floor is drawn and made solid by the same
## call, as in drain_build.gd, so what can be seen is what can be stood on.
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
const LAMP := Color("FFF1D6")
const WARM := Color("FFCB82")

const KINDS: Dictionary[Color, int] = {
	LINING: Surface.Kind.AGED, PORTAL: Surface.Kind.FORMED, FLOOR: Surface.Kind.AGED,
	STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL, RUST: Surface.Kind.STEEL,
}

const THICK := 0.4
const SUNK := 0.015  # As in drain_build.gd.
const DOOR := 0.95  # Radius of the hatch at the end of a bore.
const RECESS := 1.5
const SEEN_FROM := 120.0
## Where the lining ends and a gate's flat wall begins, along the hub.
const BAYS: Array[float] = [-30.0, -21.0, -15.0, -3.0, 3.0, 15.0, 21.0, 30.0]

var kit: Kit
var solids: Array[PackedVector3Array] = []
var frame := Transform3D.IDENTITY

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
	for z in Sites.TERMINALS:
		_stand_in(Transform3D.IDENTITY)
		_block(Vector3(-0.42, 0, z - 0.3), Vector3(0.42, 1.5, z + 0.3))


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
	lining.material_override = _paint(1.0)
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(lining)
	var parts := kit.commit(into, _paint(0.0), ["parts", "lamps"])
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
	# Ribs where one length of the lining meets the next, and either side of every gate.
	for z in BAYS:
		var at := clampf(z, -long + 0.2, long - 0.2)
		for k in 12:
			_rib(lerpf(brow, PI - brow, k / 12.0), lerpf(brow, PI - brow, (k + 1) / 12.0), at)
	# Fixtures in two rows, with the trays that feed them.
	for side: float in [-1.0, 1.0]:
		for k in 20:
			var z := -long + 1.5 + k * 3.0
			_box(Vector3(side * 1.7, 6.47, z), Vector3(0.34, 0.12, 2.5), STEEL_DARK)
			_lamp(Vector3(side * 1.7, 6.39, z), Vector3(0.2, 0.05, 2.3))
		_box(Vector3(side * 3.25, 5.36, 0), Vector3(0.36, 0.06, long * 2.0), STEEL_DARK)
		for k in 3:
			_tube(Vector3(side * (3.14 + k * 0.1), 5.43, -long), Vector3(side * (3.14 + k * 0.1), 5.43, long), 0.035, [HAZARD.darkened(0.35), DARK, RUST][k], 6)
		_box(Vector3(side * (Sites.HALF - 0.13), 0.004, 0), Vector3(0.1, 0.008, long * 2.0), HAZARD)
	_tube(Vector3(0, 6.68, -long), Vector3(0, 6.68, long), 0.17, STEEL, 12)
	_cutter()


func _rib(a: float, b: float, z: float) -> void:
	var radius := Sites.RADIUS - 0.05
	var one := Vector3(cos(a) * radius, Sites.RISE + sin(a) * radius, z)
	var two := Vector3(cos(b) * radius, Sites.RISE + sin(b) * radius, z)
	_box((one + two) * 0.5, Vector3(one.distance_to(two) + 0.05, 0.12, 0.3), STEEL_DARK, Basis(Vector3.BACK, (two - one).angle_to(Vector3.RIGHT) * signf(two.y - one.y)))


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
	var long := Sites.GATE_LONG
	var up := Vector3(0, Sites.GATE_RISE, 0)
	var turns := rays()
	_flat(Vector3(-Sites.GATE_HALF, 0, -0.12), Vector3(Sites.GATE_HALF, 0, -0.12), Vector3(Sites.GATE_HALF, 0, long), Vector3(-Sites.GATE_HALF, 0, long), Vector3.UP, FLOOR, SUNK)
	for k in turns.size() - 1:
		var a := turns[k]
		var b := turns[k + 1]
		_curve(Sites.GATE_RADIUS, Sites.GATE_RISE, a, b, 0.0, long, LINING)
		var one := Vector3(cos(a), sin(a), 0)
		var two := Vector3(cos(b), sin(b), 0)
		# The wall round the mouth, and the bulkhead round the hatch.
		if _to_edge(a) > Sites.GATE_RADIUS + 0.001 or _to_edge(b) > Sites.GATE_RADIUS + 0.001:
			_flat(up + one * Sites.GATE_RADIUS, up + two * Sites.GATE_RADIUS, up + two * _to_edge(b), up + one * _to_edge(a), Vector3.FORWARD, PORTAL)
		var bulk := Vector3(0, 0, long)
		_flat(up + one * DOOR + bulk, up + two * DOOR + bulk, up + two * Sites.GATE_RADIUS + bulk, up + one * Sites.GATE_RADIUS + bulk, Vector3.FORWARD, STEEL)
	# Under the hatch, down to the floor.
	var foot := turns[0]
	for k in 6:
		var a := lerpf(-PI - foot, foot, k / 6.0)
		var b := lerpf(-PI - foot, foot, (k + 1) / 6.0)
		var one := Vector3(cos(a), sin(a), 0)
		var two := Vector3(cos(b), sin(b), 0)
		var bulk := up + Vector3(0, 0, long)
		_flat(bulk + one * DOOR, bulk + two * DOOR, bulk + two * (Sites.GATE_RISE / -sin(b)), bulk + one * (Sites.GATE_RISE / -sin(a)), Vector3.FORWARD, STEEL)
	# Nobody walks through the hatch: the climb begins at it.
	_block(Vector3(-1.0, 0, long + 0.02), Vector3(1.0, 2.2, long + 0.4))
	if kit == null:
		return
	# A steel collar round the mouth in the colour of the place, and one round the hatch.
	for k in turns.size() - 1:
		_collar(turns[k], turns[k + 1], Sites.GATE_RADIUS + 0.1, 0.2, -0.05, 0.14, tint)
	for k in 20:
		_collar(TAU * k / 20.0, TAU * (k + 1) / 20.0, DOOR + 0.1, 0.18, long - 0.06, 0.12, HAZARD if k % 2 else DARK)
	for r in 3:
		for k in turns.size() - 1:
			_collar(turns[k], turns[k + 1], Sites.GATE_RADIUS - 0.04, 0.1, 3.0 + r * 3.0, 0.24, STEEL_DARK)
	for k in 5:
		var z := 1.3 + k * 2.35
		_box(Vector3(0, 3.57, z), Vector3(0.3, 0.1, 1.75), STEEL_DARK)
		_lamp(Vector3(0, 3.5, z), Vector3(0.18, 0.05, 1.55), WARM)
	_tube(Vector3(1.75, 2.86, 0), Vector3(1.75, 2.86, long), 0.06, RUST, 8)
	_tube(Vector3(-1.75, 2.86, 0), Vector3(-1.75, 2.86, long), 0.04, DARK, 6)
	_line(i, tint)
	_shaft(tint)


func _collar(a: float, b: float, radius: float, wide: float, z: float, deep: float, tint: Color) -> void:
	var one := Vector3(cos(a), sin(a), 0) * radius
	var two := Vector3(cos(b), sin(b), 0) * radius
	_box((one + two) * 0.5 + Vector3(0, Sites.GATE_RISE, z), Vector3(one.distance_to(two) + wide * 0.2, wide, deep), tint, Basis(Vector3.BACK, (a + b) * 0.5 + PI * 0.5))


# A painted line from the middle of the hub to the hatch, one for each place.
func _line(i: int, tint: Color) -> void:
	var gate: float = Sites.STATIONS[i]["gate"]
	var side: float = Sites.STATIONS[i]["side"]
	var home := Sites.gate_of(i)
	# Those that go further keep nearer to the middle.
	var lane := side * (1.0 if gate == 0.0 else (0.7 if gate > 0.0 else 0.4))
	_stand_in(Transform3D.IDENTITY)
	if gate != 0.0:
		_box(Vector3(lane, 0.005, gate * 0.5), Vector3(0.14, 0.01, absf(gate) + 0.14), tint)
	_box(Vector3((lane + side * Sites.PANEL) * 0.5, 0.006, gate), Vector3(Sites.PANEL - absf(lane), 0.01, 0.14), tint)
	_stand_in(home)
	_box(Vector3(0, 0.006, (Sites.GATE_LONG - 1.3) * 0.5), Vector3(0.14, 0.01, Sites.GATE_LONG - 1.3), tint)
	for turn: float in [-1.0, 1.0]:
		_box(Vector3(turn * 0.17, 0.006, Sites.GATE_LONG - 1.5), Vector3(0.52, 0.01, 0.14), tint, Basis(Vector3.UP, turn * PI * 0.25))


# What is behind the hatch: the foot of a ladder in a lit shaft.
func _shaft(tint: Color) -> void:
	var z := Sites.GATE_LONG + 0.01
	var back := z + RECESS
	var wide := 1.05
	var tall := 3.4
	kit.quad(Vector3(-wide, 0, back), Vector3(wide, 0, back), Vector3(wide, tall, back), Vector3(-wide, tall, back), Vector3.FORWARD, PORTAL)
	kit.quad(Vector3(-wide, 0, z), Vector3(-wide, 0, back), Vector3(-wide, tall, back), Vector3(-wide, tall, z), Vector3.RIGHT, PORTAL)
	kit.quad(Vector3(wide, 0, z), Vector3(wide, 0, back), Vector3(wide, tall, back), Vector3(wide, tall, z), Vector3.LEFT, PORTAL)
	kit.quad(Vector3(-wide, 0.06, z), Vector3(wide, 0.06, z), Vector3(wide, 0.06, back), Vector3(-wide, 0.06, back), Vector3.UP, STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 0.28, tall * 0.5, back - 0.22), Vector3(0.07, tall, 0.09), HAZARD)
		_lamp(Vector3(side * 0.85, 1.5, back - 0.06), Vector3(0.1, 1.6, 0.05), WARM)
	for k in 11:
		_tube(Vector3(-0.28, 0.3 + k * 0.3, back - 0.22), Vector3(0.28, 0.3 + k * 0.3, back - 0.22), 0.028, STEEL, 6)
	_box(Vector3(0, 2.3, back - 0.03), Vector3(1.0, 0.12, 0.04), tint)
