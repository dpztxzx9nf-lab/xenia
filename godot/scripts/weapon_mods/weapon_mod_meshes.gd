extends RefCounted
## What the weapon mods look like, and how they bolt onto each weapon. Everything is modelled in
## the weapon's own space, as the weapons are: metres, X towards the head or the muzzle, Y up,
## and the striking side of a hand weapon down. The solid pieces wear the weapons' own material
## and the glowing ones mod_glow.gdshader, so both hold still in front of the first-person eye.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const Sockets := preload("res://scripts/weapon_sockets.gd")
const Kit := preload("res://scripts/forge_kit.gd")
const GLOW := preload("res://scripts/weapon_mods/mod_glow.gdshader")

const NODES := {
	Registry.COIL: "BatteryCoil", Registry.TORCH: "TorchEdge", Registry.BARBS: "BarbedRig",
	Registry.DRUM: "HeavyCompensator", Registry.OPTIC: "ThermalOptic", Registry.CAN: "SuppressorCanister",
	Registry.ACOG: "AcogHousing", Registry.RAIL: "RailLight", Registry.LONG_MAG: "LongMagazine",
}
const DRUM_NODE := "ExtendedDrum"

## Over 1.2, so the picture grade gives them a halo.
const ARC_GLOW := 1.6  # Much more and the grade turns the colour white.
const EMBER_GLOW := 1.55
const HOOD_GLOW := 1.5
const LED_GLOW := 1.7
const CYAN := Color("00BCFF")
const EMBER := Color("FF4A08")
const AMBER := Color("FF8A1C")
const RED := Color("FF2A18")

const YELLOW := Color(0.820, 0.430, 0.012, 1.5 / 16.0)
const BLUE := Color(0.018, 0.150, 0.480, 1.5 / 16.0)
const ORANGE := Color(0.800, 0.210, 0.015, 1.5 / 16.0)
const CABLE_RED := Color(0.560, 0.020, 0.018, 0.5 / 16.0)
const RUST := Color(0.330, 0.135, 0.060, 2.5 / 16.0)
const BRIGHT := Color(0.460, 0.480, 0.515, 2.5 / 16.0)
const MATTE := Color(0.200, 0.212, 0.232, 1.5 / 16.0)

## wrap   the piece of shaft or blade that things are strapped round: [from, to, half height, half width]
## edge   the line that strikes
## out    which way that line faces, or the middle it curves round
## thick  how wide the line is
## size   of the parts, against those on a bat
const MOUNTS := {
	"combat_knife": {"wrap": [0.066, 0.106, 0.0180, 0.0040], "size": 0.55, "thick": 0.0050,
		"edge": [Vector3(0.110, -0.0175, 0), Vector3(0.162, -0.0170, 0), Vector3(0.192, -0.0130, 0), Vector3(0.212, -0.0075, 0)]},
	"camp_hatchet": {"wrap": [0.105, 0.180, 0.0168, 0.0106], "size": 0.80, "thick": 0.0060,
		"edge": [Vector3(0.176, -0.0860, 0), Vector3(0.264, -0.0860, 0)]},
	"crowbar": {"wrap": [0.210, 0.296, 0.0120, 0.0120], "size": 0.85, "thick": 0.0200, "round": Vector3(0.350, -0.045, 0),
		"edge": [Vector3(0.366, 0.0085, 0), Vector3(0.390, -0.0060, 0), Vector3(0.4055, -0.0350, 0), Vector3(0.4020, -0.0660, 0), Vector3(0.3850, -0.0890, 0)]},
	"baseball_bat": {"wrap": [0.300, 0.400, 0.0260, 0.0260], "size": 1.0, "thick": 0.0220, "barrel": true,
		"edge": [Vector3(0.440, -0.0315, 0), Vector3(0.510, -0.0340, 0), Vector3(0.655, -0.0338, 0)]},
	"nail_bat": {"wrap": [0.300, 0.400, 0.0260, 0.0260], "size": 1.0, "thick": 0.0220, "barrel": true,  # The same bat under its nails.
		"edge": [Vector3(0.440, -0.0315, 0), Vector3(0.510, -0.0340, 0), Vector3(0.655, -0.0338, 0)]},
	"iron_club": {"wrap": [0.590, 0.676, 0.0066, 0.0066], "size": 0.75, "thick": 0.0080,
		"edge": [Vector3(0.784, -0.0150, 0.0040), Vector3(0.776, -0.0150, -0.0820)]},
	"machete": {"wrap": [0.078, 0.150, 0.0200, 0.0036], "size": 0.75, "thick": 0.0050,
		"edge": [Vector3(0.170, -0.0245, 0), Vector3(0.320, -0.0325, 0), Vector3(0.400, -0.0375, 0), Vector3(0.440, -0.0385, 0), Vector3(0.475, -0.0335, 0)]},
	"fire_axe": {"wrap": [0.265, 0.360, 0.0188, 0.0120], "size": 1.0, "thick": 0.0070,
		"edge": [Vector3(0.352, -0.1355, 0), Vector3(0.484, -0.1355, 0)]},
	"sledgehammer": {"wrap": [0.265, 0.360, 0.0205, 0.0150], "size": 1.0, "thick": 0.0220,
		"edge": [Vector3(0.438, -0.0950, 0), Vector3(0.494, -0.0950, 0)]},
	"katana": {"wrap": [0.096, 0.168, 0.0180, 0.0038], "size": 0.60, "thick": 0.0050,
		"edge": [Vector3(0.200, -0.0125, 0), Vector3(0.280, -0.0079, 0), Vector3(0.360, -0.0015, 0), Vector3(0.440, 0.0068, 0), Vector3(0.520, 0.0169, 0), Vector3(0.600, 0.0288, 0), Vector3(0.680, 0.0425, 0), Vector3(0.750, 0.0560, 0), Vector3(0.795, 0.0654, 0)]},
	"spear": {"wrap": [0.600, 0.684, 0.0134, 0.0134], "size": 0.75, "thick": 0.0050,
		"edge": [Vector3(0.800, -0.0195, 0), Vector3(0.840, -0.0225, 0), Vector3(0.880, -0.0210, 0), Vector3(0.920, -0.0165, 0), Vector3(0.955, -0.0095, 0), Vector3(0.980, -0.0020, 0)]},
	"shovel": {"wrap": [0.116, 0.196, 0.0174, 0.0174], "size": 0.85, "thick": 0.0060,
		"edge": [Vector3(0.322, -0.0770, 0.0135), Vector3(0.440, -0.0750, 0.0130), Vector3(0.474, -0.0735, 0.0132)]},
}

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _coats: Dictionary[String, ShaderMaterial] = {}


## Bolt what is fitted onto a hand weapon.
static func fit_melee(model: Node3D, kind: String, mods: Array) -> void:
	for id: String in mods:
		if MOUNTS.has(kind):
			_fit_head(model, kind, id)


static func _fit_head(model: Node3D, kind: String, id: String) -> void:
	var root := _solid(model, NODES[id], _made(id + kind, _heads(id).bind(MOUNTS[kind])))
	match id:
		Registry.COIL:
			for i in 2:
				_hot(root, "Arc%d" % i, _made("arc%d%s" % [i, kind], _edge_arc.bind(MOUNTS[kind], i)), CYAN, ARC_GLOW, 2, float(i + 1))
			_hot(root, "WrapArc", _made("wrap" + kind, _wrap_arc.bind(MOUNTS[kind])), CYAN, ARC_GLOW, 2, 3.0)
			_hot(root, "Charge", _made("charge" + kind, _charge_lamp.bind(MOUNTS[kind])), CYAN, LED_GLOW)
		Registry.TORCH:
			_hot(root, "HotEdge", _made("ember" + kind, _hot_edge.bind(MOUNTS[kind])), EMBER, EMBER_GLOW, 1)


static func _heads(id: String) -> Callable:
	return {Registry.COIL: _coil, Registry.TORCH: _torch, Registry.BARBS: _barbs}[id]


## Put the fitted mods onto a firearm that Attachments has just dressed. The Gunsmith parts that
## stood in for them, so that the model made room, come off again.
static func fit_gun(rifle: Node3D, model: Node3D, kind: String, build: Dictionary, parts: Dictionary) -> void:
	var gun := Sockets.of(kind)
	var root := model.get_node(^"Attachments") as Node3D
	for id: String in build.get("mods", []):
		match id:
			Registry.DRUM:
				_take_off(root, ^"Compensator")
				_fit_muzzle(rifle, root, kind, gun, id)
				_fit_drum(root, kind, gun, parts.get("mag"))
			Registry.CAN:
				_take_off(root, ^"Suppressor")
				_fit_muzzle(rifle, root, kind, gun, id)
			Registry.OPTIC:
				_fit_hood(parts["action"] if gun.get("slide", false) else root, kind, gun, String(build["optic"]))
			Registry.ACOG:
				_fit_acog(root, kind, gun)
			Registry.RAIL:
				_fit_rail_light(rifle, root, gun, int(build["side_slot"]))
			Registry.LONG_MAG:
				_fit_long_mag(root, kind, gun, build, parts.get("mag"))


static func _take_off(root: Node3D, what: NodePath) -> void:
	var piece := root.get_node_or_null(what)
	if piece:
		piece.free()


# --- Bits and pieces ----------------------------------------------------------

static func _made(key: String, build: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		var m := Kit.new()
		build.call(m)
		_meshes[key] = m.commit()
	return _meshes[key]


static func _solid(into: Node3D, title: String, mesh: Mesh, at := Vector3.ZERO, size := 1.0) -> MeshInstance3D:
	return Attachments._add(into, title, mesh, at, size)


static func _hot(into: Node3D, title: String, mesh: Mesh, tint: Color, power: float, beat := 0, phase := 0.0) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.material_override = glow(tint, power, beat, phase)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(piece)
	return piece


static func glow(tint: Color, power: float, beat := 0, phase := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%d|%s" % [tint.to_html(), power, beat, phase]
	if not _coats.has(key):
		var coat := ShaderMaterial.new()
		coat.shader = GLOW
		coat.set_shader_parameter("tint", tint)
		coat.set_shader_parameter("emission_energy_multiplier", power)
		coat.set_shader_parameter("beat", beat)
		coat.set_shader_parameter("phase", phase)
		_coats[key] = coat
	return _coats[key]


static func _rod(m: Kit, a: Vector3, b: Vector3, radius: float, end := -1.0, sides := 7) -> void:
	var along := b - a
	if along.length() < 0.0001:
		return
	var x := along.normalized()
	var y := (Vector3.UP if absf(x.y) < 0.9 else Vector3.BACK).slide(x).normalized()
	var before := m.place
	m.place = before * Transform3D(Basis(x, y, x.cross(y)), a)
	m.lathe([Vector2(0.0, 0.0), Vector2(0.0, radius), Vector2(along.length(), radius if end < 0.0 else end), Vector2(along.length(), 0.0)], sides)
	m.place = before


static func _cable(m: Kit, line: Array, radius: float) -> void:
	for i in line.size() - 1:
		_rod(m, line[i], line[i + 1], radius)


## Wire wound round a shaft.
static func _wind(m: Kit, wrap: Array, turns: int, radius: float) -> void:
	var steps := turns * 12
	var last := Vector3.ZERO
	for i in steps + 1:
		var turn := TAU * i / 12.0
		var at := Vector3(lerpf(wrap[0], wrap[1], float(i) / steps), cos(turn) * (float(wrap[2]) + radius), sin(turn) * (float(wrap[3]) + radius))
		if i > 0:
			_rod(m, last, at, radius, -1.0, 6)
		last = at


## A steel band with its bolt, round the shaft and whatever lies on its back up to `top`.
static func _band(m: Kit, x: float, wrap: Array, top: float, half: float, wide: float) -> void:
	var tall := float(wrap[2]) + 0.0026
	var deep := float(wrap[3]) + 0.0026
	m.paint = BRIGHT
	m.box(Vector3(x, 0.0, 0.0), Vector3(wide, tall * 2.0, deep * 2.0), 0.0012)
	if top > tall:
		m.box(Vector3(x, (top + tall) * 0.5 - 0.001, 0.0), Vector3(wide, top - tall + 0.004, half * 2.0 + 0.004), 0.0014)
	m.paint = Kit.DARK
	for way: float in [-1.0, 1.0]:
		m.screw(Vector3(x, 0.0, deep * way), Vector3(0.0, 0.0, way), wide * 0.30)


## Evenly spaced places along the striking line, each with the way it faces.
static func _along(mount: Dictionary, count: int) -> Array:
	var line: Array = mount["edge"]
	var whole := 0.0
	for i in line.size() - 1:
		whole += (line[i] as Vector3).distance_to(line[i + 1])
	var made := []
	for n in count:
		var left := whole * n / maxf(1.0, count - 1)
		for i in line.size() - 1:
			var long := (line[i] as Vector3).distance_to(line[i + 1])
			if left <= long + 0.0001 or i == line.size() - 2:
				var at: Vector3 = (line[i] as Vector3).lerp(line[i + 1], clampf(left / long, 0.0, 1.0))
				made.append([at, (at - (mount["round"] as Vector3)).normalized() if mount.has("round") else Vector3.DOWN])
				break
			left -= long
	return made


static func _middle(wrap: Array) -> float:
	return (float(wrap[0]) + float(wrap[1])) * 0.5


# --- High-Voltage Battery Coil ------------------------------------------------

static func _pack_size(mount: Dictionary) -> Vector3:
	return Vector3(0.084, 0.044, 0.038) * float(mount["size"])


static func _coil(m: Kit, mount: Dictionary) -> void:
	var s := float(mount["size"])
	var wrap: Array = mount["wrap"]
	var pack := _pack_size(mount)
	var low := float(wrap[2]) + 0.006 * s
	var x := _middle(wrap)
	var top := low + pack.y
	m.paint = YELLOW
	m.box(Vector3(x, low + pack.y * 0.42, 0.0), Vector3(pack.x, pack.y * 0.84, pack.z), 0.0030 * s)
	m.paint = Kit.POLYMER
	m.box(Vector3(x, low + pack.y * 0.90, 0.0), Vector3(pack.x * 1.03, pack.y * 0.20, pack.z * 1.06), 0.0020 * s)
	for end: float in [-0.36, 0.36]:
		_band(m, x + pack.x * end * 0.72, wrap, top, pack.z * 0.5, 0.0085 * s)
	# The terminals, and a lead from each to the head.
	var line: Array = mount["edge"]
	for way: float in [-1.0, 1.0]:
		var post := Vector3(x + pack.x * 0.30, top, pack.z * 0.26 * way)
		m.paint = BRIGHT
		_rod(m, post, post + Vector3(0.0, 0.009 * s, 0.0), 0.0050 * s, -1.0, 10)
		m.paint = CABLE_RED if way > 0.0 else Kit.RUBBER
		var goal: Vector3 = line[0] if way < 0.0 else line[-1]
		var side := maxf(float(wrap[3]), float(mount["thick"]) * 0.5) + 0.004 * s
		var knee := Vector3(float(wrap[1]) + 0.006, float(wrap[2]) * 0.4, side * way)
		_cable(m, [post + Vector3(0.0, 0.007 * s, 0.0), Vector3(x + pack.x * 0.56, top + 0.002, pack.z * 0.30 * way), knee,
			goal + Vector3(0.0, 0.0, side * way) - _facing(mount, goal) * 0.012 * s, goal + Vector3(0.0, 0.0, side * way * 0.6)], 0.0026 * s)
	m.paint = Kit.COPPER
	_wind(m, wrap, maxi(4, roundi((float(wrap[1]) - float(wrap[0])) / (0.0095 * s))), 0.0024 * s)
	# Copper prongs that the current jumps between.
	for spot: Array in _along(mount, 3 if s < 0.7 else 4):
		var out: Vector3 = spot[1]
		_rod(m, spot[0] - out * 0.004 * s, spot[0] + out * 0.013 * s, 0.0036 * s, 0.0014 * s, 8)


static func _facing(mount: Dictionary, at: Vector3) -> Vector3:
	return (at - (mount["round"] as Vector3)).normalized() if mount.has("round") else Vector3.DOWN


## A jagged spark from prong to prong.
static func _edge_arc(m: Kit, mount: Dictionary, strand: int) -> void:
	var s := float(mount["size"])
	var dice := RandomNumberGenerator.new()
	dice.seed = 11 + strand
	var last := Vector3.INF
	for spot: Array in _along(mount, 13):
		var out: Vector3 = spot[1]
		var at: Vector3 = spot[0] + out * (0.013 + dice.randf_range(-0.007, 0.007)) * s + Vector3(0.0, 0.0, dice.randf_range(-0.008, 0.008) * s)
		if last.is_finite():
			_rod(m, last, at, 0.0013 * s, -1.0, 4)
		last = at


static func _wrap_arc(m: Kit, mount: Dictionary) -> void:
	var s := float(mount["size"])
	var wrap: Array = mount["wrap"]
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var last := Vector3.INF
	for i in 15:
		var turn := TAU * i / 7.0
		var out := 0.0070 * s + dice.randf_range(0.0, 0.0050) * s
		var at := Vector3(lerpf(wrap[0], wrap[1], i / 14.0), cos(turn) * (float(wrap[2]) + out), sin(turn) * (float(wrap[3]) + out))
		if last.is_finite():
			_rod(m, last, at, 0.0011 * s, -1.0, 4)
		last = at


static func _charge_lamp(m: Kit, mount: Dictionary) -> void:
	var wrap: Array = mount["wrap"]
	var pack := _pack_size(mount)
	var s := float(mount["size"])
	for way: float in [-1.0, 1.0]:
		for i in 3:
			m.box(Vector3(_middle(wrap) + (i - 1) * 0.0120 * s, float(wrap[2]) + 0.006 * s + pack.y * 0.44, pack.z * 0.5 * way), Vector3(0.0070, 0.0130, 0.0020) * s, 0.0003)


# --- Torch-Edge Igniter -------------------------------------------------------

static func _torch(m: Kit, mount: Dictionary) -> void:
	var s := float(mount["size"])
	var wrap: Array = mount["wrap"]
	var wide := 0.0200 * s
	var high := float(wrap[2]) + wide + 0.003 * s
	var back := _middle(wrap) - 0.052 * s
	var before := m.place
	m.place = before * Transform3D(Basis.IDENTITY, Vector3(back, high, 0.0))
	m.paint = BLUE
	m.lathe([Vector2(0.0, 0.0), Vector2(0.0, wide * 0.60), Vector2(0.006 * s, wide * 0.92), Vector2(0.012 * s, wide), Vector2(0.074 * s, wide), Vector2(0.084 * s, wide * 0.80), Vector2(0.090 * s, wide * 0.42)], 24)
	m.paint = ORANGE
	m.lathe([Vector2(0.026 * s, wide), Vector2(0.026 * s, wide + 0.0008), Vector2(0.040 * s, wide + 0.0008), Vector2(0.040 * s, wide)], 24)
	m.paint = Kit.BRASS
	m.lathe([Vector2(0.088 * s, wide * 0.45), Vector2(0.102 * s, wide * 0.45), Vector2(0.104 * s, wide * 0.30), Vector2(0.114 * s, wide * 0.30), Vector2(0.114 * s, 0.0)], 12)
	m.paint = CABLE_RED
	# The tap's wheel.
	m.place = before * Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(back + 0.096 * s, high + wide * 0.45, 0.0))
	m.lathe([Vector2(0.0, 0.0030 * s), Vector2(0.007 * s, 0.0030 * s), Vector2(0.007 * s, 0.0095 * s), Vector2(0.011 * s, 0.0095 * s), Vector2(0.011 * s, 0.0)], 10)
	m.place = before
	for x: float in [0.018, 0.062]:
		_band(m, back + x * s, wrap, high + wide * 0.98, wide * 0.80, 0.0080 * s)
	# Copper gas line down to the edge, with a brass jet at each clamp.
	var side := maxf(float(wrap[3]), float(mount["thick"]) * 0.5) + 0.004 * s
	var line: Array = mount["edge"]
	var stops := _along(mount, 4 if s > 0.7 else 3)
	m.paint = Kit.COPPER
	var path := [Vector3(back + 0.112 * s, high, 0.0), Vector3(back + 0.126 * s, high * 0.8, side * 0.7), Vector3(maxf(back + 0.130 * s, float(wrap[1])), float(wrap[2]) * 0.3, side)]
	for spot: Array in stops:
		path.append(spot[0] - (spot[1] as Vector3) * 0.0135 * s + Vector3(0.0, 0.0, side))
	_cable(m, path, 0.0026 * s)
	for spot: Array in stops:
		var out: Vector3 = spot[1]
		m.paint = Kit.BRASS
		_rod(m, spot[0] - out * 0.0140 * s + Vector3(0.0, 0.0, side), spot[0] - out * 0.0020 * s + Vector3(0.0, 0.0, side * 0.75), 0.0042 * s, 0.0026 * s, 8)
		m.paint = BRIGHT
		_rod(m, spot[0] - out * 0.0080 * s - Vector3(0.0, 0.0, side), spot[0] - out * 0.0080 * s + Vector3(0.0, 0.0, side), 0.0034 * s, -1.0, 6)


static func _hot_edge(m: Kit, mount: Dictionary) -> void:
	var s := float(mount["size"])
	var line := _along(mount, 13)
	var thick := maxf(float(mount["thick"]), 0.004)
	for i in line.size() - 1:
		var a: Vector3 = line[i][0]
		var b: Vector3 = line[i + 1][0]
		var x := (b - a).normalized()
		var out: Vector3 = ((line[i][1] as Vector3) + (line[i + 1][1] as Vector3)).normalized()
		out = out.slide(x).normalized()
		m.place = Transform3D(Basis(x, -out, x.cross(-out)), (a + b) * 0.5 - out * 0.0015 * s)
		m.box(Vector3.ZERO, Vector3(a.distance_to(b) + 0.0012, 0.0110 * s, thick), 0.0010)
	m.place = Transform3D.IDENTITY


# --- Barbed Serrated Rig ------------------------------------------------------

static func _barbs(m: Kit, mount: Dictionary) -> void:
	var s := float(mount["size"])
	var wrap: Array = mount["wrap"]
	var line: Array = mount["edge"]
	var long := 0.0
	for i in line.size() - 1:
		long += (line[i] as Vector3).distance_to(line[i + 1])
	var spots := _along(mount, clampi(roundi(long / (0.024 * s)), 4, 9))
	for i in spots.size():
		var out: Vector3 = spots[i][1]
		# Round a barrel they stand all the way about, elsewhere to either side of the edge.
		var leans: Array = [-1.9, 0.0, 1.9] if mount.has("barrel") and i % 2 == 0 else ([-0.95, 0.95] if mount.has("barrel") else [0.30 if i % 2 else -0.30])
		for lean: float in leans:
			var way := out.rotated(Vector3.RIGHT, lean)
			var foot: Vector3 = spots[i][0]
			if mount.has("barrel"):
				foot = Vector3(foot.x, 0.0, 0.0) + way * absf(foot.y)
			_tooth(m, foot - way * 0.012 * s, foot + way * 0.026 * s, 0.0052 * s)
			m.paint = BRIGHT
			_rod(m, foot - way * 0.002 * s, foot + way * 0.004 * s, 0.0082 * s, -1.0, 6)
	# Barbed wire up the shaft, held by a band at both ends.
	for x: float in [float(wrap[0]) + 0.004, float(wrap[1]) - 0.004]:
		_band(m, x, wrap, 0.0, 0.0, 0.0100 * s)
	m.paint = BRIGHT
	_wind(m, wrap, 4, 0.0015 * s + 0.0004)
	for i in 9:
		var turn := TAU * (i * 4.0 / 9.0)
		var at := Vector3(lerpf(wrap[0], wrap[1], i / 9.0), cos(turn) * float(wrap[2]), sin(turn) * float(wrap[3]))
		var out := Vector3(0.0, cos(turn), sin(turn))
		for way: float in [-0.5, 0.5]:
			_rod(m, at, at + (out + Vector3(way, 0.0, 0.0)) * 0.012 * s, 0.0015 * s, 0.0002, 5)


## A cut piece of rebar: ribbed, and ground to a point.
static func _tooth(m: Kit, foot: Vector3, tip: Vector3, radius: float) -> void:
	var way := (tip - foot).normalized()
	var long := foot.distance_to(tip)
	m.paint = RUST
	_rod(m, foot, foot + way * long * 0.66, radius, -1.0, 8)
	for i in 3:
		var at := foot + way * long * (0.36 + 0.10 * i)
		_rod(m, at, at + way * long * 0.04, radius * 1.22, -1.0, 8)
	m.paint = BRIGHT
	_rod(m, foot + way * long * 0.66, tip, radius, radius * 0.08, 8)


# --- Muzzles ------------------------------------------------------------------

static func _is_long(gun: Dictionary) -> bool:
	return "underbarrel" in gun["slots"]


static func _fit_muzzle(rifle: Node3D, root: Node3D, kind: String, gun: Dictionary, id: String) -> void:
	var spot: Array = gun["muzzle"]
	var at := Vector3(spot[0], spot[1], 0.0)
	# On a pistol anything thicker would stand in front of the sights.
	var grow := 1.24 if _is_long(gun) else 1.0
	var wide := float(spot[3]) * grow
	var long := wide * 3.3 if id == Registry.DRUM else float(spot[4]) * (1.22 if _is_long(gun) else 1.05)
	var build := (_brake if id == Registry.DRUM else _can).bind(float(spot[2]), wide, long)
	_solid(root, NODES[id], _made(id + kind, build), at)
	rifle.set_meta("muzzle_local", at + Vector3.RIGHT * long)


## Three open chambers between heavy plates, with an orange collar.
static func _brake(m: Kit, barrel: float, half: float, long: float) -> void:
	m.paint = BRIGHT
	m.lathe([Vector2(-0.012, barrel - 0.0004), Vector2(-0.012, half * 0.72), Vector2(0.002, half * 0.72)], 24)
	m.paint = ORANGE
	m.lathe([Vector2(0.0, half * 0.70), Vector2(0.0, half * 0.94), Vector2(long * 0.10, half * 0.94), Vector2(long * 0.10, half * 0.70)], 24)
	m.paint = MATTE
	m.box(Vector3(long * 0.18, 0.0, 0.0), Vector3(long * 0.18, half * 2.0, half * 2.0), half * 0.24)
	for x: float in [0.42, 0.66, 0.92]:
		m.box(Vector3(long * x, 0.0, 0.0), Vector3(long * 0.10, half * 2.0, half * 2.0), half * 0.24)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(long * 0.55, half * 0.80 * way, 0.0), Vector3(long * 0.84, half * 0.36, half * 1.20), half * 0.10)
		m.paint = BRIGHT
		for x: float in [0.30, 0.54, 0.79]:
			m.screw(Vector3(long * x, half * 0.98 * way, 0.0), Vector3(0.0, way, 0.0), half * 0.20)
		m.paint = MATTE
	m.paint = Kit.DARK
	m.lathe([Vector2(0.0, half * 0.42), Vector2(long * 0.96, half * 0.42)], 16)
	m.lathe([Vector2(long * 0.971, half * 0.46), Vector2(long * 0.971, 0.0)], 16)


## A thick can, banded, with a stepped front cap.
static func _can(m: Kit, barrel: float, wide: float, long: float) -> void:
	m.paint = BRIGHT
	m.lathe([Vector2(-0.013, barrel - 0.0004), Vector2(-0.013, wide * 0.62), Vector2(-0.003, wide * 0.62), Vector2(-0.003, wide * 0.50), Vector2(0.001, wide * 0.50)], 28)
	m.paint = MATTE
	m.lathe([Vector2(0.0, wide * 0.50), Vector2(0.0, wide * 0.84), Vector2(long * 0.035, wide), Vector2(long * 0.30, wide), Vector2(long * 0.31, wide * 0.93), Vector2(long * 0.34, wide * 0.93),
		Vector2(long * 0.35, wide), Vector2(long * 0.62, wide), Vector2(long * 0.63, wide * 0.93), Vector2(long * 0.66, wide * 0.93), Vector2(long * 0.67, wide), Vector2(long * 0.90, wide),
		Vector2(long * 0.92, wide * 0.90), Vector2(long, wide * 0.86)], 32)
	m.paint = Kit.SLATE
	m.lathe([Vector2(long, wide * 0.86), Vector2(long, barrel * 0.80)], 28)
	m.paint = Kit.DARK
	m.lathe([Vector2(long + 0.0002, barrel * 0.80), Vector2(long - 0.022, barrel * 0.70), Vector2(long - 0.022, 0.0)], 20)
	# Welded ribs near the back, to turn it on by.
	m.paint = MATTE
	for i in 10:
		var turn := Basis(Vector3.RIGHT, TAU * i / 10.0)
		m.place = Transform3D(turn, Vector3.ZERO)
		m.box(Vector3(long * 0.165, wide, 0.0), Vector3(long * 0.20, wide * 0.10, wide * 0.16), 0.0006)
	m.place = Transform3D.IDENTITY


# --- The drum -----------------------------------------------------------------

## It takes the place of a rifle's magazine, and hangs under that of a pistol. Either way it
## leaves and comes back with it on a reload.
static func _fit_drum(root: Node3D, kind: String, gun: Dictionary, mag: MeshInstance3D) -> void:
	var swap := mag != null and _is_long(gun)
	if swap:
		mag.mesh = null
		for child in mag.get_children():
			child.free()
	_solid(mag if mag else root, DRUM_NODE, _made("drum" + kind, _drum.bind(gun["mag"], float(gun["scale"]), swap)))


static func _drum(m: Kit, shape: Dictionary, scale: float, neck: bool) -> void:
	var slices: Array = shape["slices"]
	var first: Array = slices[0]
	var last: Array = slices[-1]
	var half := (float(first[2]) - float(first[1])) * 0.5
	var radius := 0.050 * minf(scale, 1.12)
	var high := float(shape["well"]) if neck else float(last[0])
	var row: Array = first if neck else last
	var middle := Vector3((float(row[1]) + float(row[2])) * 0.5, high - radius * (1.02 if neck else 0.84), 0.0)
	if neck:
		m.paint = Kit.COAT
		var top := maxf(float(first[0]), high + 0.018)
		m.box(Vector3(middle.x, (top + middle.y) * 0.5, 0.0), Vector3(half * 2.0, top - middle.y, float(first[3]) * 2.0), 0.0020)
	var deep := maxf(half * 1.02, 0.030)
	m.place = Transform3D(Basis.IDENTITY, middle)
	m.paint = MATTE
	m.lathe([Vector2(-deep, radius * 0.66), Vector2(-deep, radius * 0.88), Vector2(-deep * 0.86, radius), Vector2(-deep * 0.30, radius), Vector2(-deep * 0.24, radius * 0.95),
		Vector2(deep * 0.24, radius * 0.95), Vector2(deep * 0.30, radius), Vector2(deep * 0.86, radius), Vector2(deep, radius * 0.88), Vector2(deep, radius * 0.66)], 36)
	for way: float in [-1.0, 1.0]:
		m.paint = ORANGE
		m.lathe(_faced([Vector2(deep * 0.985, radius * 0.68), Vector2(deep * 0.985, radius * 0.30)], way), 32)
		m.paint = BRIGHT
		m.lathe(_faced([Vector2(deep * 0.98, radius * 0.31), Vector2(deep * 1.10, radius * 0.24), Vector2(deep * 1.10, 0.0)], way), 20)
		m.paint = Kit.DARK
		for i in 6:
			var turn := TAU * (i + 0.5) / 6.0
			m.screw(Vector3(deep * way, cos(turn) * radius * 0.78, sin(turn) * radius * 0.78), Vector3(way, 0.0, 0.0), radius * 0.055)
	# Ribs across the rim.
	m.paint = Kit.SLATE
	for i in 12:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 12.0), middle)
		m.box(Vector3(0.0, radius * 0.985, 0.0), Vector3(deep * 1.62, radius * 0.07, radius * 0.10), 0.0008)
	m.place = Transform3D.IDENTITY


## A lathe runs from back to front, so a line for the front is turned round for the back.
static func _faced(line: Array, way: float) -> Array:
	if way > 0.0:
		return line
	var made := []
	for i in range(line.size() - 1, -1, -1):
		made.append(Vector2(-(line[i] as Vector2).x, (line[i] as Vector2).y))
	return made


# --- Thermal-Dot Tactical Optic -----------------------------------------------

## A hood round the glass of the sight that is fitted there. The line of sight stays clear.
static func _fit_hood(on: Node3D, kind: String, gun: Dictionary, sight: String) -> void:
	var k := float(gun["scale"])
	var seat := Sockets.seat(kind, sight)
	var at := Vector3(seat.x, seat.y, 0.0)
	var glass: Array = WeaponBuild.OPTICS[sight]["glass"]
	var hood := _solid(on, NODES[Registry.OPTIC], _made("hood" + sight, _hood.bind(glass)), at, k)
	_hot(hood, "Reticle", _made("ring" + sight, _hood_ring.bind(glass)), AMBER, HOOD_GLOW)
	_hot(hood, "Emitter", _made("emitter" + sight, _emitter.bind(glass)), RED, LED_GLOW)


static func _hood(m: Kit, glass: Array) -> void:
	var c: Vector2 = glass[0]
	var w := float(glass[1]) * 0.5 + 0.0050
	var h := float(glass[2]) * 0.5 + 0.0050
	m.paint = MATTE
	m.box(Vector3(c.x, c.y + h, 0.0), Vector3(0.044, 0.0042, w * 2.0 + 0.0050), 0.0012)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(c.x, c.y - 0.001, (w + 0.0010) * way), Vector3(0.044, h * 2.0, 0.0036), 0.0012)
		m.box(Vector3(c.x, 0.0050, (w - 0.0020) * way), Vector3(0.050, 0.0100, 0.0080), 0.0014)
		m.paint = BRIGHT
		for x: float in [-0.015, 0.015]:
			m.screw(Vector3(c.x + x, 0.0050, (w + 0.0022) * way), Vector3(0.0, 0.0, way), 0.0028)
		m.paint = MATTE
	# Cooling fins on the roof.
	m.paint = Kit.SLATE
	for i in 5:
		m.box(Vector3(c.x - 0.016 + 0.008 * i, c.y + h + 0.0042, 0.0), Vector3(0.0030, 0.0050, w * 1.5), 0.0006)
	# The sensor's battery on one side and its brightness knob on the other.
	m.paint = ORANGE
	m.box(Vector3(c.x, c.y * 0.62, w + 0.0072), Vector3(0.030, 0.0130, 0.0100), 0.0016)
	m.paint = Kit.STIPPLE
	_rod(m, Vector3(c.x, c.y * 0.70, -w - 0.0020), Vector3(c.x, c.y * 0.70, -w - 0.0110), 0.0066, 0.0060, 14)


## Lit rails round both ends of the glass, seen from behind it as well.
static func _hood_ring(m: Kit, glass: Array) -> void:
	var c: Vector2 = glass[0]
	var w := float(glass[1]) * 0.5 + 0.0034
	var h := float(glass[2]) * 0.5 + 0.0034
	for x: float in [c.x - 0.0225, c.x + 0.0225]:
		m.box(Vector3(x, c.y + h, 0.0), Vector3(0.0016, 0.0020, w * 2.0), 0.0004)
		for way: float in [-1.0, 1.0]:
			m.box(Vector3(x, c.y, w * way), Vector3(0.0016, h * 2.0, 0.0020), 0.0004)


static func _emitter(m: Kit, glass: Array) -> void:
	var c: Vector2 = glass[0]
	var w := float(glass[1]) * 0.5 + 0.0050
	m.box(Vector3(c.x + 0.0152, c.y * 0.62, w + 0.0072), Vector3(0.0012, 0.0070, 0.0050), 0.0003)
	m.box(Vector3(c.x - 0.0152, c.y * 0.62, w + 0.0090), Vector3(0.0012, 0.0036, 0.0036), 0.0003)


# --- What the Black Market sells ----------------------------------------------

## A short prism scope in place of the long one whose seat it takes. Its axis is where that one's
## was, so the eye still looks straight down it.
static func _fit_acog(root: Node3D, kind: String, gun: Dictionary) -> void:
	_take_off(root.get_parent() as Node3D, ^"Optic")
	var seat := Sockets.seat(kind, "acog")
	var shell := _solid(root, NODES[Registry.ACOG], _made("acog", _acog), Vector3(seat.x, seat.y, 0.0), float(gun["scale"]))
	_hot(shell, "Fibre", _made("fibre", _fibre), RED, HOOD_GLOW)


static func _acog(m: Kit) -> void:
	const AXIS := 0.0285
	# The clamp on the rail, then the forged body that everything sits in.
	m.paint = MATTE
	m.box(Vector3(0.0, 0.0030, 0.0), Vector3(0.0620, 0.0100, 0.0300), 0.0014)
	m.box(Vector3(0.0, 0.0130, 0.0), Vector3(0.0460, 0.0120, 0.0150), 0.0016)
	m.box(Vector3(-0.0060, AXIS, 0.0), Vector3(0.0560, 0.0320, 0.0300), 0.0050)
	m.paint = BRIGHT
	for x: float in [-0.0190, 0.0190]:
		_rod(m, Vector3(x, 0.0030, 0.0140), Vector3(x, 0.0030, 0.0225), 0.0052, 0.0048, 12)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, AXIS, 0.0))
	m.paint = MATTE
	m.lathe([Vector2(0.0180, 0.0130), Vector2(0.0300, 0.0178), Vector2(0.0700, 0.0194), Vector2(0.0760, 0.0194), Vector2(0.0780, 0.0180), Vector2(0.0780, 0.0164)], 28)
	m.lathe([Vector2(0.0780, 0.0164), Vector2(0.0650, 0.0160)], 28)
	m.lathe([Vector2(-0.0570, 0.0130), Vector2(-0.0560, 0.0150), Vector2(-0.0420, 0.0150), Vector2(-0.0320, 0.0138)], 28)
	m.lathe([Vector2(-0.0500, 0.0118), Vector2(-0.0570, 0.0130)], 28)
	m.paint = Kit.LENS
	m.lathe([Vector2(0.0650, 0.0160), Vector2(0.0660, 0.0)], 24)
	m.lathe([Vector2(-0.0510, 0.0), Vector2(-0.0500, 0.0118)], 24)
	m.place = Transform3D.IDENTITY
	# Caps over the two adjusting screws.
	m.paint = Kit.SLATE
	_rod(m, Vector3(-0.0130, AXIS + 0.0150, 0.0), Vector3(-0.0130, AXIS + 0.0230, 0.0), 0.0074, 0.0068, 14)
	_rod(m, Vector3(-0.0130, AXIS, 0.0145), Vector3(-0.0130, AXIS, 0.0220), 0.0070, 0.0064, 14)


## The strip along the top that lights the reticle.
static func _fibre(m: Kit) -> void:
	m.box(Vector3(0.0210, 0.0466, 0.0), Vector3(0.0380, 0.0030, 0.0040), 0.0008)


## A small light under the laser that stands in for the pair, on the same mount.
static func _fit_rail_light(rifle: Node3D, root: Node3D, gun: Dictionary, slot: int) -> void:
	var laser := root.get_node_or_null(^"LaserModule") as Node3D
	if laser == null:
		return
	_solid(laser, NODES[Registry.RAIL], _made("rail_light", _rail_light), Vector3.ZERO)
	Attachments.add_lamp(rifle, root, Attachments.side_place(gun, slot), float(gun["scale"]))


static func _rail_light(m: Kit) -> void:
	m.paint = MATTE
	m.box(Vector3(-0.004, -0.0325, 0.0), Vector3(0.0300, 0.0090, 0.0150), 0.0014)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0425, 0.0))
	m.paint = Kit.SLATE
	m.lathe([Vector2(-0.0340, 0.0), Vector2(-0.0340, 0.0090), Vector2(-0.0320, 0.0104), Vector2(0.0140, 0.0104), Vector2(0.0230, 0.0138), Vector2(0.0350, 0.0138), Vector2(0.0364, 0.0126), Vector2(0.0364, 0.0112)], 24)
	m.paint = BRIGHT
	m.lathe([Vector2(0.0364, 0.0112), Vector2(0.0300, 0.0080)], 20)
	m.paint = Kit.LAMP
	m.lathe([Vector2(0.0300, 0.0080), Vector2(0.0306, 0.0)], 16)
	m.place = Transform3D.IDENTITY


## The extension that stood in for it, but nearly twice as long. It leaves and comes back with
## the magazine on a reload.
static func _fit_long_mag(root: Node3D, kind: String, gun: Dictionary, build: Dictionary, mag: MeshInstance3D) -> void:
	var holder: Node3D = mag if mag else root
	_take_off(holder, ^"Extension")
	var shape: Dictionary = (gun["mag"] as Dictionary).duplicate()
	shape["reach"] = float(shape["reach"]) * Registry.LONG_MAG_REACH
	var key := "long_mag" + kind
	if not _meshes.has(key):
		_meshes[key] = Attachments._extension(shape, float(gun["scale"]))
	Attachments._add(holder, NODES[Registry.LONG_MAG], Attachments._painted(_meshes[key], kind, build))
