extends RefCounted
## What floats, and what used to: the skiff and its outboard, the trawlers, the salvage crates and
## buoys, and the pontoon with its fuel pump. Each is merged into a few painted meshes, made once.
## Forward is -z and y = 0 is the waterline.

const Kit := preload("res://scripts/vehicles/vehicle_mesh.gd")

const SECTIONS := 14
const CREAM := Color("F4EFE0")
const NAVY := Color("1E3A5F")
const TEAL := Color("1AA6B8")
const RED := Color("D23B2E")
const ORANGE := Color("F07A24")
const YELLOW := Color("F7B317")
const STEEL := Color("9AA5B1")
const DARK := Color("2B3038")
const RUBBER := Color("1E2126")
const TIMBER := Color("A8743F")
const TIMBER_DARK := Color("6B4527")
const RUST := Color("A5502B")
const RUST_DARK := Color("6A3420")
const VOID := Color("17191D")
const GLASS := Color("5C7F92")
const PORT_LAMP := Color("FF2A24")
const STARBOARD_LAMP := Color("1FE05A")
const STERN_LAMP := Color("FFF2D0")
const BEACON := Color("FFA21F")

## How far the lamps are lifted over white, so they bloom. See world_grade.gd.
const LAMP_GLOW := 2.0

const SKIFF := {"length": 5.2, "beam": 1.96, "draft": 0.34, "high": 0.56, "floor": 0.20, "rim": 0.09}
const TRAWLER := {"length": 13.0, "beam": 4.4, "draft": 1.15, "high": 1.75, "floor": 1.05, "rim": 0.16}

static var _paint: StandardMaterial3D
static var _kept: Dictionary = {}


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
	return _paint


static func kit() -> Kit:
	return Kit.new()


static func lamp(tint: Color) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = WorldGrade.hot(tint, LAMP_GLOW)
	return glow


static func shut_off(glow: StandardMaterial3D, tint: Color, power: float) -> void:
	glow.albedo_color = WorldGrade.hot(tint, LAMP_GLOW) if power >= 1.0 else tint.darkened(0.72).lerp(WorldGrade.hot(tint, LAMP_GLOW), power)


## A mesh that is drawn once and shared by everything that looks the same.
static func shared(id: String, draw: Callable) -> Mesh:
	if not _kept.has(id):
		var made := kit()
		draw.call(made)
		_kept[id] = made.mesh()
	return _kept[id]


static func piece(into: Node3D, mesh: Mesh, title: String, seen := 420.0, coat: Material = null) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = title
	made.mesh = mesh
	made.material_override = coat if coat else paint()
	made.visibility_range_end = seen
	into.add_child(made)
	return made


# Hulls

## One side of a section through a hull at `t`, 0 at the stern and 1 at the stem: keel, chine, the
## boot stripe, the gunwale, its inner edge, the foot of the inside wall and the middle of the deck.
static func section(plan: Dictionary, t: float) -> PackedVector3Array:
	var half: float = plan["beam"] * 0.5
	var draft: float = plan["draft"]
	var high: float = plan["high"]
	var deck: float = plan["floor"]
	var rim: float = plan["rim"]
	var z := lerpf(plan["length"] * 0.5, -plan["length"] * 0.5, t)
	var sharp := clampf((t - 0.5) / 0.5, 0.0, 1.0)
	var wide := maxf(half * lerpf(0.9, 1.0, minf(t / 0.5, 1.0)) * sqrt(maxf(1.0 - pow(sharp, 2.3), 0.0)), rim * 0.55)
	var top := high * (1.0 + 0.42 * pow(t, 2.6))
	var lift := smoothstep(0.68, 1.0, t)
	var keel := lerpf(-draft, high * 0.25, lift * lift)
	var chine := maxf(lerpf(-draft * 0.30, high * 0.42, lift), keel + 0.01)
	var stripe := minf(chine + draft * 0.42 + 0.02, top - 0.02)
	var inner := maxf(wide - rim, 0.02)
	var foot := minf(deck + 0.02, top)
	return PackedVector3Array([Vector3(0, keel, z), Vector3(wide * 0.80, chine, z), Vector3(wide * 0.90, stripe, z),
		Vector3(wide, top, z), Vector3(inner, top, z), Vector3(inner * 0.90, foot, z), Vector3(0, foot, z)])


## Colours run from the keel up: bottom, stripe, topsides, gunwale, inside, deck.
static func hull(into: Kit, plan: Dictionary, coats: Array[Color], from := 0.0, to := 1.0) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in SECTIONS + 1:
		rows.append(section(plan, lerpf(from, to, float(i) / SECTIONS)))
	var facing: Array[Vector3] = [Vector3(0.4, -1, 0), Vector3(1, -0.2, 0), Vector3(1, 0.1, 0), Vector3.UP, Vector3(-1, 0.1, 0), Vector3.UP]
	for way: float in [-1.0, 1.0]:
		var flip := Vector3(way, 1, 1)
		for i in SECTIONS:
			for k in 6:
				into.quad(rows[i][k] * flip, rows[i][k + 1] * flip, rows[i + 1][k + 1] * flip, rows[i + 1][k] * flip, facing[k] * flip, coats[k])
		# The transom, seen from behind and from inside, and the same where a hull has broken off.
		for end: Array in [[rows[0], Vector3.BACK], [rows[-1], Vector3.FORWARD]]:
			var row: PackedVector3Array = end[0]
			var deck := row[6]
			into.quad(row[0], row[1] * flip, row[5] * flip, deck, end[1], coats[0])
			into.quad(row[1] * flip, row[3] * flip, row[4] * flip, row[5] * flip, end[1], coats[2])
	var stern := rows[0]
	if from <= 0.0:
		var across := stern[4].x
		into.box(Vector3(0, (stern[3].y + stern[5].y) * 0.5, stern[0].z - 0.06), Vector3(across * 2.0, stern[3].y - stern[5].y, 0.12), coats[2], Basis.IDENTITY, 0.02)
		into.box(Vector3(0, stern[3].y, stern[0].z - 0.06), Vector3(across * 2.0 + 0.1, 0.05, 0.16), coats[3], Basis.IDENTITY, 0.02)


## Points of the hull for one convex collision shape.
static func hull_points(plan: Dictionary, from := 0.0, to := 1.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 7:
		var row := section(plan, lerpf(from, to, i / 6.0))
		for k in [0, 1, 3]:
			points.append(row[k])
			points.append(row[k] * Vector3(-1, 1, 1))
	return points


# The skiff

static func skiff(tint: Color) -> Mesh:
	return shared("skiff" + tint.to_html(), func(k: Kit) -> void:
		hull(k, SKIFF, [Color("8E2F28"), CREAM, tint, CREAM, Color("DADFE0"), Color("B9A27C")])
		# Slats on the floor, and a rubbing strake along the topsides.
		for z: float in [-1.35, -0.9, -0.45, 0.0, 0.45, 0.9, 1.35, 1.8]:
			k.box(Vector3(0, 0.235, z), Vector3(1.32, 0.03, 0.07), TIMBER, Basis.IDENTITY, 0.01)
		# The bow bench with its cushion, on two knees.
		k.box(Vector3(0, 0.52, -1.02), Vector3(1.46, 0.07, 0.46), TIMBER, Basis.IDENTITY, 0.02)
		k.box(Vector3(0, 0.59, -1.02), Vector3(1.30, 0.09, 0.42), tint, Basis.IDENTITY, 0.035)
		for x: float in [-0.5, 0.5]:
			k.box(Vector3(x, 0.36, -1.02), Vector3(0.07, 0.30, 0.34), TIMBER_DARK, Basis.IDENTITY, 0.01)
		# The console: a leaning panel with dials, a grab rail and a low screen.
		var lean := Basis(Vector3.RIGHT, 0.22)
		k.box(Vector3(0, 0.56, -0.06), Vector3(0.74, 0.70, 0.36), CREAM, Basis.IDENTITY, 0.05)
		k.box(Vector3(0, 0.95, 0.02), Vector3(0.70, 0.12, 0.34), DARK, lean, 0.03)
		for x: float in [-0.2, 0.0, 0.2]:
			k.disc(Vector3(x, 1.025, 0.06), Vector3(0, 1, 0.25).normalized(), 0.055, CREAM, 14)
		k.box(Vector3(0, 1.17, -0.17), Vector3(0.68, 0.34, 0.03), GLASS, Basis(Vector3.RIGHT, 0.30), 0.01)
		k.pipe([Vector3(-0.37, 0.95, -0.12), Vector3(-0.37, 1.36, -0.24), Vector3(0.37, 1.36, -0.24), Vector3(0.37, 0.95, -0.12)] as Array[Vector3], 0.018, STEEL)
		k.pipe([Vector3(0, 0.96, 0.12), Vector3(0, 1.02, 0.41)] as Array[Vector3], 0.025, STEEL)  # To the wheel.
		# The helm seat, and the portable tank behind it.
		k.box(Vector3(0, 0.38, 0.74), Vector3(0.50, 0.34, 0.40), CREAM, Basis.IDENTITY, 0.03)
		k.box(Vector3(0, 0.60, 0.74), Vector3(0.56, 0.10, 0.46), tint, Basis.IDENTITY, 0.04)
		k.box(Vector3(0, 0.86, 0.98), Vector3(0.54, 0.42, 0.08), tint, Basis(Vector3.RIGHT, -0.12), 0.03)
		k.box(Vector3(-0.42, 0.36, 1.88), Vector3(0.46, 0.24, 0.32), RED, Basis.IDENTITY, 0.05)
		k.tube(Vector3(-0.42, 0.47, 1.88), Vector3(-0.42, 0.53, 1.88), 0.05, DARK, 10)
		k.pipe([Vector3(-0.30, 0.48, 1.94), Vector3(-0.1, 0.42, 2.2), Vector3(0, 0.66, 2.46)] as Array[Vector3], 0.016, DARK)
		# Bow rail, cleats and a fender on each side.
		k.pipe([Vector3(-0.66, 0.66, -1.55), Vector3(-0.50, 0.96, -1.80), Vector3(0, 1.02, -2.36), Vector3(0.50, 0.96, -1.80), Vector3(0.66, 0.66, -1.55)] as Array[Vector3], 0.02, STEEL)
		for x: float in [-1.0, 1.0]:
			k.box(Vector3(x * 0.86, 0.63, 1.9), Vector3(0.05, 0.06, 0.22), STEEL, Basis.IDENTITY, 0.015)
			k.shell(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x * 1.06, 0.30, 0.5)), [[-0.24, 0.02, 0.02], [-0.2, 0.08, 0.08], [0.2, 0.08, 0.08], [0.24, 0.02, 0.02]], CREAM, 2.0, 12)
		# What the lamps stand on.
		k.box(Vector3(0, 0.80, -2.42), Vector3(0.16, 0.05, 0.14), DARK, Basis.IDENTITY, 0.01)
		k.tube(Vector3(0.62, 0.55, 2.42), Vector3(0.62, 1.42, 2.42), 0.018, STEEL, 8))


static func steering_wheel() -> Mesh:
	return shared("wheel", func(k: Kit) -> void:
		var ring: Array[Vector3] = []
		for i in 16:
			ring.append(Vector3(cos(TAU * i / 16.0), sin(TAU * i / 16.0), 0) * 0.17)
		k.pipe(ring, 0.016, DARK, true, 8)
		for i in 3:
			var out := Vector3(sin(TAU * i / 3.0), cos(TAU * i / 3.0), 0)
			k.tube(Vector3.ZERO, out * 0.165, 0.012, STEEL, 6)
		k.tube(Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), 0.035, STEEL, 10))


## The outboard hangs on the transom and turns about its own y axis.
static func outboard() -> Mesh:
	return shared("outboard", func(k: Kit) -> void:
		k.shell(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.62, 0.16)), [
			[-0.24, 0.15, 0.20], [-0.18, 0.18, 0.25], [0.10, 0.19, 0.26], [0.22, 0.16, 0.22], [0.27, 0.08, 0.12]], DARK, 4.0, 22)
		k.box(Vector3(0, 0.55, 0.16), Vector3(0.39, 0.06, 0.53), YELLOW, Basis.IDENTITY, 0.02)
		k.box(Vector3(0, 0.36, -0.06), Vector3(0.24, 0.30, 0.10), STEEL, Basis.IDENTITY, 0.02)
		k.box(Vector3(0, 0.02, 0.14), Vector3(0.10, 0.80, 0.22), STEEL, Basis.IDENTITY, 0.03)
		k.box(Vector3(0, -0.30, 0.22), Vector3(0.26, 0.03, 0.44), STEEL, Basis.IDENTITY, 0.01)
		k.shell(Transform3D(Basis.IDENTITY, Vector3(0, -0.47, 0.12)), [[-0.24, 0.015, 0.015], [-0.12, 0.06, 0.06], [0.16, 0.065, 0.065], [0.20, 0.05, 0.05]], STEEL, 2.0, 14)
		k.box(Vector3(0, -0.62, 0.10), Vector3(0.03, 0.22, 0.18), STEEL, Basis(Vector3.RIGHT, 0.25), 0.01))


## Three pitched blades on a hub, turning about z.
static func propeller() -> Mesh:
	return shared("propeller", func(k: Kit) -> void:
		k.tube(Vector3(0, 0, -0.05), Vector3(0, 0, 0.09), 0.045, Color("C9A24A"), 12, 0.02)
		for i in 3:
			var turn := Basis(Vector3.BACK, TAU * i / 3.0)
			k.box(turn * Vector3(0, 0.12, 0), Vector3(0.11, 0.17, 0.018), Color("D9B45C"), turn * Basis(Vector3.UP, 0.55), 0.008))


# Wrecks

static func trawler() -> Mesh:
	return shared("trawler", func(k: Kit) -> void:
		hull(k, TRAWLER, [RUST_DARK, CREAM.darkened(0.25), Color("2F6E7D"), RUST, Color("6E7A7C"), Color("7C6448")])
		# The wheelhouse, with its glass gone, over a rusted roof.
		k.box(Vector3(0, 1.95, -1.9), Vector3(2.5, 1.8, 2.5), Color("D8D0BC"), Basis.IDENTITY, 0.05)
		k.box(Vector3(0, 1.25, -1.9), Vector3(2.56, 0.30, 2.56), RUST, Basis.IDENTITY, 0.03)
		for x: float in [-0.76, 0.0, 0.76]:
			k.box(Vector3(x, 2.30, -3.16), Vector3(0.58, 0.60, 0.06), VOID, Basis.IDENTITY, 0.01)
		for way: float in [-1.0, 1.0]:
			for z: float in [-2.55, -1.55]:
				k.box(Vector3(way * 1.26, 2.30, z), Vector3(0.06, 0.60, 0.72), VOID, Basis.IDENTITY, 0.01)
		k.box(Vector3(0.62, 1.90, -0.64), Vector3(0.70, 1.55, 0.06), VOID, Basis.IDENTITY, 0.01)
		k.box(Vector3(0, 2.92, -1.9), Vector3(2.9, 0.14, 2.9), RUST, Basis(Vector3.BACK, 0.04), 0.03)
		k.tube(Vector3(-0.8, 2.9, -1.3), Vector3(-0.8, 3.9, -1.3), 0.17, RUST_DARK, 12, 0.2)
		# A broken mast with its boom hanging, and the frame over the stern that hauled the nets.
		k.tube(Vector3(0, 1.0, 0.0), Vector3(0.15, 5.2, 0.1), 0.11, TIMBER, 10, 0.07)
		k.tube(Vector3(0.1, 3.6, 0.1), Vector3(1.4, 1.5, 3.6), 0.07, TIMBER_DARK, 8)
		k.tube(Vector3(0.14, 5.0, 0.1), Vector3(1.4, 1.6, 3.6), 0.018, DARK, 5)
		k.pipe([Vector3(-1.5, 1.0, 5.4), Vector3(-1.4, 3.4, 5.6), Vector3(1.4, 3.4, 5.6), Vector3(1.5, 1.0, 5.4)] as Array[Vector3], 0.10, RUST)
		k.tube(Vector3(-0.95, 1.5, 4.5), Vector3(0.95, 1.5, 4.5), 0.34, Color("4C7A63"), 14)
		for x: float in [-1.0, 1.0]:
			k.tube(Vector3(x, 1.5, 4.5), Vector3(x * 1.08, 1.5, 4.5), 0.46, RUST, 14)
		# Holes stove in below the rail, with the plating bent round them, and long runs of rust.
		for hole: Array in [[1.0, 1.6, 0.85, 1.5, 0.8], [-1.0, -0.6, 0.7, 1.1, 0.65], [1.0, 4.2, 0.8, 0.8, 0.5]]:
			var spot := Vector3(hole[0] * 2.12, hole[2], hole[1])
			k.box(spot, Vector3(0.16, hole[4], hole[3]), VOID, Basis(Vector3.RIGHT, 0.2), 0.02)
			k.box(spot + Vector3(hole[0] * 0.07, hole[4] * 0.5, 0.2), Vector3(0.10, 0.16, hole[3] * 0.8), RUST, Basis(Vector3.BACK, hole[0] * -0.7), 0.02)
			k.box(spot + Vector3(hole[0] * 0.05, -hole[4] * 0.5, -0.1), Vector3(0.10, 0.14, hole[3] * 0.7), RUST_DARK, Basis(Vector3.BACK, hole[0] * 0.6), 0.02)
		for i in 9:
			var way := -1.0 if i % 2 else 1.0
			k.box(Vector3(way * 2.13, 1.25 - (i % 3) * 0.12, -1.4 + i * 0.75), Vector3(0.10, 0.5 + (i % 4) * 0.12, 0.14 + (i % 3) * 0.1), RUST if i % 3 else RUST_DARK, Basis.IDENTITY, 0.01)
		# The coaming round the fish hold. Its lid is a piece of its own.
		for bar: Array in [[Vector3(0, 1.22, 1.35), Vector3(1.7, 0.34, 0.12)], [Vector3(0, 1.22, 2.95), Vector3(1.7, 0.34, 0.12)], [Vector3(-0.8, 1.22, 2.15), Vector3(0.12, 0.34, 1.6)], [Vector3(0.8, 1.22, 2.15), Vector3(0.12, 0.34, 1.6)]]:
			k.box(bar[0], bar[1], YELLOW.darkened(0.15), Basis.IDENTITY, 0.02)
		k.box(Vector3(0, 1.10, 2.15), Vector3(1.5, 0.05, 1.5), VOID, Basis.IDENTITY, 0.01))


static func hatch_lid() -> Mesh:
	return shared("hatch", func(k: Kit) -> void:
		k.box(Vector3(0, 0.05, 0.84), Vector3(1.78, 0.10, 1.72), RUST, Basis.IDENTITY, 0.03)
		for z: float in [0.35, 0.84, 1.33]:
			k.box(Vector3(0, 0.12, z), Vector3(1.6, 0.05, 0.12), RUST_DARK, Basis.IDENTITY, 0.01)
		k.box(Vector3(0, 0.15, 1.52), Vector3(0.4, 0.06, 0.06), STEEL, Basis.IDENTITY, 0.01))


## Broken off short at the bow, with the ribs showing. Nothing about it could float.
static func broken_skiff() -> Mesh:
	return shared("broken_skiff", func(k: Kit) -> void:
		hull(k, SKIFF, [RUST_DARK, Color("B8AF9A"), Color("7E8F8C"), TIMBER_DARK, Color("8E8468"), Color("6F5C41")], 0.0, 0.72)
		for i in 5:
			var way := -1.0 if i % 2 else 1.0
			k.box(Vector3(way * (0.78 - i * 0.08), 0.16 + i * 0.07, -1.25 - i * 0.12), Vector3(0.07, 0.10, 0.9), TIMBER if i % 2 else TIMBER_DARK, Basis(Vector3.UP, way * 0.3) * Basis(Vector3.RIGHT, 0.2 - i * 0.12), 0.01)
		for z: float in [-0.7, 0.0, 0.7]:
			k.box(Vector3(0, 0.27, z), Vector3(1.35, 0.06, 0.08), TIMBER_DARK, Basis.IDENTITY, 0.01)
		k.box(Vector3(0.93, 0.22, 0.4), Vector3(0.12, 0.34, 0.75), VOID, Basis(Vector3.RIGHT, 0.15), 0.02)
		k.box(Vector3(-0.92, 0.18, -0.5), Vector3(0.12, 0.28, 0.55), VOID, Basis(Vector3.RIGHT, -0.2), 0.02)
		# The bracket the motor was torn from, and an oar.
		k.box(Vector3(0, 0.62, 2.60), Vector3(0.34, 0.26, 0.08), RUST, Basis(Vector3.BACK, 0.2), 0.02)
		k.tube(Vector3(-0.5, 0.62, -1.0), Vector3(0.4, 0.66, 1.7), 0.03, TIMBER, 8))


## The box that salvage is kept in, and its lid, which hinges along the back edge.
static func chest(tint: Color) -> Mesh:
	return shared("chest" + tint.to_html(), func(k: Kit) -> void:
		for side: Array in [[Vector3(0, 0.28, -0.36), Vector3(1.1, 0.5, 0.06)], [Vector3(0, 0.28, 0.36), Vector3(1.1, 0.5, 0.06)], [Vector3(-0.52, 0.28, 0), Vector3(0.06, 0.5, 0.7)], [Vector3(0.52, 0.28, 0), Vector3(0.06, 0.5, 0.7)]]:
			k.box(side[0], side[1], tint, Basis.IDENTITY, 0.02)
		k.box(Vector3(0, 0.05, 0), Vector3(1.08, 0.06, 0.76), DARK, Basis.IDENTITY, 0.01)
		for x: float in [-0.34, 0.34]:
			k.box(Vector3(x, 0.28, 0.40), Vector3(0.09, 0.52, 0.03), STEEL, Basis.IDENTITY, 0.01))


static func chest_lid(tint: Color) -> Mesh:
	return shared("lid" + tint.to_html(), func(k: Kit) -> void:
		k.box(Vector3(0, 0.05, 0.39), Vector3(1.16, 0.11, 0.84), tint.lightened(0.12), Basis.IDENTITY, 0.03)
		for x: float in [-0.34, 0.34]:
			k.box(Vector3(x, 0.05, 0.39), Vector3(0.10, 0.13, 0.86), STEEL, Basis.IDENTITY, 0.01))


## Two drums and a deck of planks keep a chest afloat.
static func raft() -> Mesh:
	return shared("raft", func(k: Kit) -> void:
		for z: float in [-0.52, 0.52]:
			k.turned(Vector3(0, -0.04, z), [[-0.82, 0.05], [-0.80, 0.25], [-0.28, 0.25], [-0.26, 0.27], [-0.22, 0.25], [0.22, 0.25], [0.26, 0.27], [0.28, 0.25], [0.80, 0.25], [0.82, 0.05]], Color("2F7FC1"), 18)
		for x: float in [-0.62, -0.31, 0.0, 0.31, 0.62]:
			k.box(Vector3(x, 0.24, 0), Vector3(0.27, 0.06, 1.5), TIMBER, Basis.IDENTITY, 0.015)
		k.tube(Vector3(-0.68, 0.26, -0.62), Vector3(-0.68, 1.42, -0.62), 0.03, STEEL, 8))


static func buoy() -> Mesh:
	return shared("buoy", func(k: Kit) -> void:
		k.tube(Vector3(0, -0.5, 0), Vector3(0, 0.26, 0), 0.92, RED, 20)
		k.tube(Vector3(0, 0.02, 0), Vector3(0, 0.12, 0), 0.95, CREAM, 20)
		k.lattice(Vector3(0, 0.26, -0.46), Vector3(0, 2.0, -0.46), 0.5, 0.26, 0.03, YELLOW, 3)
		k.box(Vector3(0, 2.02, -0.46), Vector3(0.36, 0.06, 0.36), DARK, Basis.IDENTITY, 0.02))


# The pontoon

static func fuel_pump() -> Mesh:
	return shared("pump", func(k: Kit) -> void:
		k.box(Vector3(0, 0.06, 0), Vector3(0.70, 0.12, 0.56), STEEL, Basis.IDENTITY, 0.03)
		k.box(Vector3(0, 0.72, 0), Vector3(0.56, 1.24, 0.42), RED, Basis.IDENTITY, 0.06)
		k.box(Vector3(0, 1.44, 0), Vector3(0.62, 0.24, 0.46), CREAM, Basis.IDENTITY, 0.05)
		for way: float in [-1.0, 1.0]:
			k.box(Vector3(0, 1.05, way * 0.215), Vector3(0.40, 0.26, 0.02), DARK, Basis.IDENTITY, 0.01)
			k.box(Vector3(0, 1.05, way * 0.228), Vector3(0.30, 0.07, 0.01), CREAM, Basis.IDENTITY, 0.004)
		k.box(Vector3(0.32, 0.92, 0.05), Vector3(0.10, 0.24, 0.10), DARK, Basis.IDENTITY, 0.02)
		k.pipe([Vector3(0.32, 0.80, 0.05), Vector3(0.50, 0.30, 0.10), Vector3(0.42, 0.16, 0.22), Vector3(0.28, 0.40, 0.12)] as Array[Vector3], 0.022, RUBBER))


static func wake_paint() -> StandardMaterial3D:
	var foam := StandardMaterial3D.new()
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.vertex_color_use_as_albedo = true
	foam.vertex_color_is_srgb = true
	foam.cull_mode = BaseMaterial3D.CULL_DISABLED
	return foam


static func droplet() -> Mesh:
	if not _kept.has("droplet"):
		var ball := SphereMesh.new()
		ball.radius = 0.05
		ball.height = 0.1
		ball.radial_segments = 6
		ball.rings = 3
		var white := Boot.matte(Color("EAF8F8"))
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ball.material = white
		_kept["droplet"] = ball
	return _kept["droplet"]


## Spray thrown up from a place on the water. The caller switches it on and aims it.
static func spray(amount: int, seconds: float) -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.emitting = false
	made.mesh = droplet()
	made.amount = amount
	made.lifetime = seconds
	made.spread = 34.0
	made.gravity = Vector3(0, -9.8, 0)
	made.scale_amount_min = 0.5
	made.scale_amount_max = 1.6
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	made.emission_sphere_radius = 0.18
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## A flat ring to lay on the water, one metre across.
static func ripple() -> Mesh:
	if not _kept.has("ripple"):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 28:
			var a := Vector3(cos(TAU * i / 28.0), 0, sin(TAU * i / 28.0)) * 0.5
			var b := Vector3(cos(TAU * (i + 1) / 28.0), 0, sin(TAU * (i + 1) / 28.0)) * 0.5
			for spot: Vector3 in [a * 0.86, a, b, a * 0.86, b, b * 0.86]:
				tool.set_normal(Vector3.UP)
				tool.set_color(Color.WHITE)
				tool.add_vertex(spot)
		_kept["ripple"] = tool.commit()
	return _kept["ripple"]
