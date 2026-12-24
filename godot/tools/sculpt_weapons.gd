extends SceneTree

## Sculpts the raised parts that sit on the weapon models: receiver plates, vented handguards,
## stock pads, magazine ribs, muzzle brakes and so on. Each group is baked to its own mesh,
## <weapon>_sculpt_<group>.res, with simpler versions for distance. The runtime side is
## _fit_sculpt in rifle_mockup.gd. Run it after changing a shape:
##
##   godot --headless --path godot --script res://tools/sculpt_weapons.gd [-- m4 glock ...]
##
## Groups: body always shows. muzzle, stock and mag only show with the part the weapon ships
## with. action, pump and handle ride on the moving piece of the same name.
## Points are in weapon space: X along the barrel, Y up, +Z the ejection-port side.
## Keep clear of the sockets in weapon_sockets.gd, then run check_gunsmith_fit.gd.

const FOLDER := "res://mockup_assets/weapons/"
const Kit := preload("res://scripts/forge_kit.gd")

const COAT := Kit.COAT
const SLATE := Kit.SLATE
const POLY := Kit.POLYMER
const STEEL := Kit.STEEL
const GRIP := Kit.STIPPLE
const RUBBER := Kit.RUBBER
const DARK := Kit.DARK
const PALE := Color(0.300, 0.310, 0.335, 1.5 / 16.0)
const TAN := Color(0.580, 0.460, 0.300, 1.5 / 16.0)
# The dark tan panels, repainted by every finish like the bright trim below.
const TAN_DEEP := Color(0.330, 0.245, 0.140, 0.9 / 16.0)
# Slate as moulded plastic, for parts on a plastic stock or magazine.
const SOFT := Color(0.225, 0.235, 0.250, 0.5 / 16.0)
const OAK := Color(0.560, 0.270, 0.090, 4.5 / 16.0)
const WALNUT := Color(0.300, 0.105, 0.036, 4.5 / 16.0)
const BRASS := Kit.BRASS
# Bright trim. This alpha is still a polymer to the shader, and tells a finish to paint over it.
const ORANGE := Color(0.900, 0.230, 0.015, 0.9 / 16.0)
const RED := Color(0.780, 0.035, 0.025, 0.9 / 16.0)
const TEAL := Color(0.010, 0.420, 0.430, 0.9 / 16.0)
const GOLD := Color(0.900, 0.480, 0.020, 0.9 / 16.0)
const BLUE := Color(0.020, 0.170, 0.700, 0.9 / 16.0)

var m: Kit


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var ok := true
	for method in get_method_list():
		var title := String(method["name"])
		if not title.begins_with("gun_"):
			continue
		var kind := title.trim_prefix("gun_")
		if not only.is_empty() and kind not in only:
			continue
		var groups: Dictionary = call(title)
		var total := 0
		for group: String in groups:
			m = Kit.new()
			(groups[group] as Callable).call()
			total += m.count() / 3
			ok = _bake("%s_sculpt_%s" % [kind, group]) and ok
		print(kind, ": ", total, " triangles in ", groups.size(), " groups")
	quit(0 if ok else 1)


func _bake(title: String) -> bool:
	var tool := SurfaceTool.new()
	tool.create_from(m.commit(), 0)
	tool.index()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
	importer.generate_lods(60.0, 25.0, [])
	return ResourceSaver.save(importer.get_mesh(), FOLDER + title + ".res", ResourceSaver.FLAG_COMPRESS) == OK


# --- Shapes -----------------------------------------------------------------

static func _line(flat: Array) -> PackedVector2Array:
	var made := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		made.append(Vector2(flat[i], flat[i + 1]))
	return made


## A plate right through the weapon, showing the same on both sides.
func slab(ink: Color, flat: Array, half: float, cut := 0.0015) -> void:
	m.paint = ink
	m.plate(_line(flat), half, cut)


## The same outline on each side only, from one depth out to another.
func cheeks(ink: Color, flat: Array, near: float, far: float, cut := 0.0012, sides: Array = [-1.0, 1.0]) -> void:
	m.paint = ink
	for way: float in sides:
		m.plate(_line(flat), (far - near) * 0.5, cut, way * (near + far) * 0.5)


func block(ink: Color, x: float, y: float, z: float, long: float, high: float, wide: float, cut := 0.0014) -> void:
	m.paint = ink
	m.box(Vector3(x, y, z), Vector3(long, high, wide), cut)


## A vented wall on each side: two long rails, leaning ribs between them, and dark behind.
func vents(ink: Color, from: float, to: float, low: float, high: float, near: float, far: float, count: int, lean := 0.0, edge := 0.0050) -> void:
	cheeks(DARK, [from, low, to, low, to, high, from, high], near - 0.0010, near + 0.0003, 0.0002)
	var pitch := (to - from) / count
	var rib := pitch * 0.17
	for y: float in [low + edge * 0.5, high - edge * 0.5]:
		cheeks(ink, [from, y - edge * 0.5, to, y - edge * 0.5, to, y + edge * 0.5, from, y + edge * 0.5], near - 0.0010, far, 0.0010)
	for i in count + 1:
		var x := clampf(from + pitch * i, from + rib + maxf(0.0, -lean), to - rib - maxf(0.0, lean))
		cheeks(ink, [x - rib, low + 0.001, x + rib, low + 0.001, x + rib + lean, high - 0.001, x - rib + lean, high - 0.001], near - 0.0010, far - 0.0004, 0.0008)


## Raised bars along a line, for serrations, finger ribs and rubber treads.
func ribs(ink: Color, from: Vector2, to: Vector2, count: int, size: Vector2, half: float, lean := 0.0, near := -1.0) -> void:
	m.paint = ink
	for i in count:
		var at := from.lerp(to, float(i) / maxi(1, count - 1))
		var along := Vector2.RIGHT.rotated(lean) * size.x * 0.5
		var up := Vector2.UP.rotated(lean) * size.y * 0.5
		var flat := PackedVector2Array([at - along - up, at + along - up, at + along + up, at - along + up])
		if near < 0.0:
			m.plate(flat, half, 0.0008)
		else:
			for way: float in [-1.0, 1.0]:
				m.plate(flat, (half - near) * 0.5, 0.0006, way * (near + half) * 0.5)


## A turned piece about the bore or a tube at this height.
func turned(ink: Color, y: float, profile: Array, sides := 20) -> void:
	m.paint = ink
	var line := []
	for i in range(0, profile.size(), 2):
		line.append(Vector2(profile[i], profile[i + 1]))
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0))
	m.lathe(line, sides)
	m.place = Transform3D.IDENTITY


## A ring with bevelled shoulders round a tube.
func collar(ink: Color, y: float, from: float, to: float, inner: float, outer: float) -> void:
	var cut := minf(0.0016, (outer - inner) * 0.6)
	turned(ink, y, [from, inner, from, outer - cut, from + cut, outer, to - cut, outer, to, outer - cut, to, inner])


## A muzzle brake: rings on a dark core, tied by four struts so the gaps are real ports.
func brake(ink: Color, y: float, from: float, to: float, radius: float, bore: float, ports: int, tip := Color.TRANSPARENT) -> void:
	turned(DARK, y, [from, radius * 0.62, to - 0.002, radius * 0.62])
	collar(ink, y, from, from + (to - from) * 0.20, bore * 0.5, radius * 0.94)
	var start := from + (to - from) * 0.20
	var pitch := (to - start) / ports
	for i in ports:
		var end := start + pitch * (i + 1)
		var paint := tip if i == ports - 1 and tip.a > 0.0 else ink
		collar(paint, y, end - pitch * 0.46, end, radius * 0.55, radius)
	turned(ink, y, [to - 0.0002, radius * 0.60, to - 0.0002, bore, to - 0.012, bore])
	turned(DARK, y, [to - 0.012, bore, to - 0.012, 0.0], 12)
	m.paint = ink
	for turn in 4:
		m.place = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * turn + PI * 0.25), Vector3(0.0, y, 0.0))
		m.box(Vector3((start + to) * 0.5 - 0.001, radius * 0.80, 0.0), Vector3(to - start - 0.002, radius * 0.30, radius * 0.34), 0.0008)
	m.place = Transform3D.IDENTITY


## A slotted rail hanging under the weapon, with its teeth ending at this height.
func under_rail(from: float, to: float, foot: float) -> void:
	m.paint = COAT
	m.place = Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO)
	m.rail(from, to, -foot, 0.0070)
	m.place = Transform3D.IDENTITY


func screws(z: float, flat: Array, radius := 0.0026) -> void:
	for i in range(0, flat.size(), 2):
		for way: float in [-1.0, 1.0]:
			m.screw(Vector3(flat[i], flat[i + 1], z * way), Vector3(0.0, 0.0, way), radius)


## A shotgun shell lying along the side, for a saddle.
func shell(x: float, y: float, z: float, radius: float, long: float) -> void:
	var stand := Basis(Vector3.BACK, PI * 0.5)
	m.place = Transform3D(stand, Vector3(x, y, z))
	m.paint = RED
	m.lathe([Vector2(-long * 0.28, radius), Vector2(long * 0.46, radius), Vector2(long * 0.50, radius * 0.78), Vector2(long * 0.50, 0.0)], 14)
	m.paint = BRASS
	m.lathe([Vector2(-long * 0.50, 0.0), Vector2(-long * 0.50, radius * 1.12), Vector2(-long * 0.46, radius * 1.12), Vector2(-long * 0.44, radius * 1.03), Vector2(-long * 0.26, radius * 1.03), Vector2(-long * 0.26, radius)], 14)
	m.place = Transform3D.IDENTITY


# --- Assault rifles ---------------------------------------------------------

func gun_m4() -> Dictionary:
	return {
		"body": func() -> void:
			vents(SLATE, 0.222, 0.541, 0.1570, 0.1890, 0.0196, 0.0226, 8, 0.012)
			under_rail(0.405, 0.535, 0.1425)
			# Lower receiver, magazine well and its flared mouth.
			cheeks(SLATE, [-0.030, 0.153, 0.092, 0.153, 0.096, 0.147, 0.096, 0.128, -0.012, 0.128, -0.030, 0.140], 0.0115, 0.0152)
			cheeks(SLATE, [0.101, 0.150, 0.184, 0.150, 0.188, 0.144, 0.188, 0.088, 0.101, 0.088], 0.0130, 0.0176, 0.0020)
			slab(PALE, [0.097, 0.090, 0.191, 0.090, 0.194, 0.079, 0.099, 0.079], 0.0190, 0.0022)
			screws(0.0152, [-0.018, 0.1440, 0.086, 0.1380])
			# Selector and its mark.
			cheeks(STEEL, [0.010, 0.1440, 0.034, 0.1420, 0.034, 0.1370, 0.010, 0.1350], 0.0150, 0.0182, 0.0010)
			cheeks(ORANGE, [0.041, 0.1430, 0.047, 0.1430, 0.047, 0.1370, 0.041, 0.1370], 0.0150, 0.0160, 0.0003)
			# Gas block on the bare barrel.
			collar(COAT, 0.172, 0.552, 0.580, 0.0070, 0.0125),
		"muzzle": func() -> void:
			brake(COAT, 0.172, 0.604, 0.669, 0.0150, 0.0050, 3, PALE),
		"stock": func() -> void:
			slab(RUBBER, [-0.279, 0.186, -0.262, 0.190, -0.258, 0.186, -0.258, 0.052, -0.264, 0.047, -0.277, 0.050], 0.0190, 0.0026)
			ribs(RUBBER, Vector2(-0.2786, 0.064), Vector2(-0.2786, 0.176), 8, Vector2(0.0040, 0.0070), 0.0165)
			slab(SOFT, [-0.236, 0.186, -0.228, 0.198, -0.112, 0.198, -0.098, 0.186], 0.0145, 0.0034)
			cheeks(ORANGE, [-0.200, 0.1660, -0.150, 0.1660, -0.146, 0.1620, -0.196, 0.1620], 0.0160, 0.0180, 0.0004),
		"mag": func() -> void:
			for i in 4:
				var y := 0.062 - 0.021 * i
				var x := 0.006 * i * i * 0.35
				cheeks(SOFT, [0.112 + x, y, 0.176 + x, y + 0.003, 0.177 + x, y - 0.007, 0.114 + x, y - 0.010], 0.0100, 0.0134, 0.0014)
			slab(ORANGE, [0.121, -0.027, 0.203, -0.013, 0.206, -0.027, 0.123, -0.041], 0.0148, 0.0022),
		"handle": func() -> void:
			for way: float in [-1.0, 1.0]:
				block(SLATE, -0.0240, 0.1915, 0.0215 * way, 0.0140, 0.0090, 0.0130, 0.0024),
	}


func gun_ak() -> Dictionary:
	return {
		"body": func() -> void:
			# Stamped receiver: a folded lower edge, a pressed magazine dimple, and rivets.
			cheeks(PALE, [-0.060, 0.034, 0.066, 0.034, 0.066, 0.027, -0.054, 0.027], 0.0140, 0.0172)
			cheeks(PALE, [0.082, 0.052, 0.150, 0.052, 0.156, 0.046, 0.156, 0.034, 0.076, 0.034, 0.076, 0.046], 0.0145, 0.0182, 0.0020)
			screws(0.0152, [-0.050, 0.0440, -0.034, 0.0600, 0.060, 0.0440, 0.168, 0.0400], 0.0032)
			# The long safety lever, on the right only.
			cheeks(STEEL, [-0.040, 0.066, 0.052, 0.0600, 0.064, 0.0540, 0.064, 0.0480, 0.048, 0.0520, -0.040, 0.0560], 0.0150, 0.0186, 0.0010, [1.0])
			cheeks(ORANGE, [0.0400, 0.0445, 0.0460, 0.0445, 0.0460, 0.0385, 0.0400, 0.0385], 0.0150, 0.0162, 0.0003, [1.0])
			# Pressed ribs over the top cover.
			for x: float in [-0.036, -0.012, 0.012, 0.036]:
				block(PALE, x, 0.0930, 0.0, 0.0070, 0.0100, 0.0250, 0.0030)
			# Wooden lower handguard: a palm swell and three finger grooves cut dark.
			cheeks(OAK, [0.206, 0.066, 0.344, 0.066, 0.350, 0.058, 0.346, 0.044, 0.212, 0.044, 0.204, 0.052], 0.0170, 0.0212, 0.0028)
			for i in 3:
				cheeks(DARK, [0.232 + 0.034 * i, 0.0575, 0.254 + 0.034 * i, 0.0575, 0.254 + 0.034 * i, 0.0525, 0.232 + 0.034 * i, 0.0525], 0.0205, 0.0214, 0.0002)
			# Barrel ring between the handguard and the front sight.
			collar(PALE, 0.066, 0.392, 0.408, 0.0060, 0.0110)
			collar(PALE, 0.066, 0.470, 0.482, 0.0060, 0.0105),
		"muzzle": func() -> void:
			# The slant brake.
			collar(STEEL, 0.066, 0.538, 0.552, 0.0060, 0.0118)
			slab(STEEL, [0.550, 0.0775, 0.566, 0.0775, 0.581, 0.0605, 0.581, 0.0545, 0.550, 0.0545], 0.0112, 0.0036),
		"stock": func() -> void:
			slab(STEEL, [-0.336, 0.034, -0.322, 0.036, -0.322, -0.082, -0.334, -0.080], 0.0200, 0.0024)
			slab(ORANGE, [-0.318, 0.033, -0.310, 0.034, -0.310, -0.078, -0.318, -0.080], 0.0198, 0.0010)
			cheeks(STEEL, [-0.108, 0.050, -0.074, 0.054, -0.074, 0.022, -0.100, 0.018], 0.0130, 0.0176, 0.0020)
			screws(0.0176, [-0.090, 0.0360], 0.0040),
		"mag": func() -> void:
			# Deep pressed ribs that follow the banana curve.
			var back := [[0.0790, 0.016], [0.0850, -0.008], [0.0930, -0.032], [0.1040, -0.056], [0.1180, -0.080], [0.1370, -0.104]]
			for r in 3:
				for i in 5:
					var a := Vector2(back[i][0], back[i][1]) + Vector2(0.018 + 0.017 * r, 0.004 + 0.0045 * r * (0.4 + 0.3 * i))
					var b := Vector2(back[i + 1][0], back[i + 1][1]) + Vector2(0.018 + 0.017 * r, 0.004 + 0.0045 * r * (0.7 + 0.3 * i))
					var across := (b - a).orthogonal().normalized() * 0.0036
					cheeks(PALE, [a.x - across.x, a.y - across.y, b.x - across.x, b.y - across.y, b.x + across.x, b.y + across.y, a.x + across.x, a.y + across.y], 0.0115, 0.0146, 0.0012)
			slab(PALE, [0.1830, -0.1370, 0.2185, -0.1035, 0.2300, -0.1140, 0.1935, -0.1490], 0.0152, 0.0020),
	}


func gun_scar() -> Dictionary:
	return {
		"body": func() -> void:
			under_rail(0.352, 0.424, 0.1420)
			# Lower, in the darker tan, with a deep flared well.
			cheeks(TAN_DEEP, [-0.020, 0.1440, 0.108, 0.1440, 0.108, 0.1220, -0.004, 0.1220, -0.020, 0.1320], 0.0120, 0.0158, 0.0018)
			cheeks(TAN_DEEP, [0.118, 0.1440, 0.200, 0.1440, 0.206, 0.1380, 0.206, 0.0900, 0.118, 0.0900], 0.0150, 0.0190, 0.0022)
			slab(COAT, [0.114, 0.0920, 0.209, 0.0920, 0.212, 0.0800, 0.115, 0.0800], 0.0200, 0.0024)
			screws(0.0190, [0.128, 0.1360, 0.196, 0.1360])
			cheeks(RED, [0.052, 0.1380, 0.058, 0.1380, 0.058, 0.1320, 0.052, 0.1320], 0.0150, 0.0166, 0.0003)
			collar(COAT, 0.188, 0.470, 0.500, 0.0070, 0.0135),
		"muzzle": func() -> void:
			brake(COAT, 0.188, 0.612, 0.677, 0.0162, 0.0055, 3, STEEL),
		"stock": func() -> void:
			slab(RUBBER, [-0.312, 0.186, -0.296, 0.192, -0.290, 0.188, -0.290, 0.012, -0.298, 0.006, -0.310, 0.012], 0.0215, 0.0030)
			ribs(RUBBER, Vector2(-0.3118, 0.030), Vector2(-0.3118, 0.170), 9, Vector2(0.0050, 0.0080), 0.0185)
			slab(COAT, [-0.250, 0.196, -0.240, 0.216, -0.130, 0.216, -0.112, 0.206, -0.112, 0.196], 0.0165, 0.0040)
			cheeks(TAN_DEEP, [-0.262, 0.172, -0.122, 0.172, -0.112, 0.160, -0.150, 0.140, -0.200, 0.140, -0.262, 0.124], 0.0170, 0.0205, 0.0024)
			cheeks(RED, [-0.236, 0.1640, -0.196, 0.1640, -0.196, 0.1600, -0.236, 0.1600], 0.0200, 0.0212, 0.0003),
		"mag": func() -> void:
			for i in 3:
				var x := 0.134 + 0.022 * i
				cheeks(TAN_DEEP, [x, 0.074, x + 0.012, 0.074, x + 0.012, 0.018, x, 0.018], 0.0120, 0.0156, 0.0016)
			slab(COAT, [0.118, 0.006, 0.207, 0.014, 0.208, 0.001, 0.119, -0.007], 0.0168, 0.0024),
	}


# --- Submachine guns and the short rifle ------------------------------------

func gun_rattler() -> Dictionary:
	return {
		"body": func() -> void:
			vents(SLATE, 0.232, 0.392, 0.1090, 0.1560, 0.0235, 0.0262, 4, 0.016, 0.0070)
			cheeks(SLATE, [-0.040, 0.1580, 0.088, 0.1580, 0.092, 0.1520, 0.092, 0.1420, -0.040, 0.1420], 0.0150, 0.0202, 0.0022)
			cheeks(SLATE, [0.120, 0.0860, 0.204, 0.0860, 0.210, 0.0800, 0.210, 0.0380, 0.120, 0.0380], 0.0135, 0.0178, 0.0020)
			slab(PALE, [0.115, 0.0400, 0.213, 0.0400, 0.217, 0.0280, 0.116, 0.0280], 0.0192, 0.0024)
			cheeks(TEAL, [0.144, 0.0760, 0.186, 0.0760, 0.180, 0.0700, 0.138, 0.0700], 0.0170, 0.0186, 0.0004)
			screws(0.0178, [0.128, 0.0800, 0.200, 0.0480])
			cheeks(STEEL, [0.020, 0.0880, 0.044, 0.0860, 0.044, 0.0800, 0.020, 0.0780], 0.0130, 0.0176, 0.0010),
		"muzzle": func() -> void:
			brake(COAT, 0.127, 0.402, 0.457, 0.0165, 0.0055, 2, PALE),
		"stock": func() -> void:
			slab(RUBBER, [-0.369, 0.158, -0.354, 0.164, -0.348, 0.158, -0.340, 0.040, -0.348, 0.034, -0.358, 0.038], 0.0170, 0.0026)
			slab(SOFT, [-0.300, 0.152, -0.292, 0.164, -0.176, 0.164, -0.166, 0.152], 0.0125, 0.0034)
			cheeks(TEAL, [-0.280, 0.1610, -0.190, 0.1610, -0.190, 0.1570, -0.280, 0.1570], 0.0118, 0.0134, 0.0003),
		"mag": func() -> void:
			for i in 5:
				var y := 0.008 - 0.021 * i
				var x := 0.0012 * i * i
				cheeks(PALE, [0.126 + x, y, 0.196 + x, y + 0.003, 0.197 + x, y - 0.006, 0.127 + x, y - 0.009], 0.0105, 0.0136, 0.0013)
			slab(TEAL, [0.136, -0.102, 0.222, -0.088, 0.225, -0.101, 0.138, -0.116], 0.0148, 0.0022),
	}


func gun_mpx() -> Dictionary:
	return {
		"body": func() -> void:
			vents(SLATE, 0.244, 0.396, 0.1580, 0.2040, 0.0224, 0.0252, 5, 0.014, 0.0070)
			cheeks(SLATE, [-0.030, 0.2080, 0.140, 0.2080, 0.146, 0.2020, 0.146, 0.1880, -0.020, 0.1880, -0.030, 0.1960], 0.0170, 0.0228, 0.0024)
			cheeks(SLATE, [0.012, 0.1480, 0.120, 0.1480, 0.120, 0.1260, 0.040, 0.1260, 0.012, 0.1360], 0.0130, 0.0168, 0.0018)
			cheeks(SLATE, [0.156, 0.1480, 0.224, 0.1480, 0.236, 0.1360, 0.234, 0.0800, 0.172, 0.0800, 0.156, 0.1160], 0.0140, 0.0184, 0.0022)
			slab(PALE, [0.168, 0.0800, 0.240, 0.0720, 0.243, 0.0600, 0.172, 0.0680], 0.0192, 0.0024)
			cheeks(GOLD, [0.176, 0.1360, 0.212, 0.1360, 0.206, 0.1290, 0.170, 0.1290], 0.0178, 0.0194, 0.0004)
			cheeks(STEEL, [0.050, 0.1420, 0.074, 0.1400, 0.074, 0.1340, 0.050, 0.1320], 0.0160, 0.0194, 0.0010)
			screws(0.0168, [0.026, 0.1410, 0.110, 0.1320]),
		"muzzle": func() -> void:
			brake(COAT, 0.180, 0.392, 0.431, 0.0150, 0.0055, 2, PALE),
		"stock": func() -> void:
			slab(RUBBER, [-0.354, 0.210, -0.340, 0.218, -0.336, 0.214, -0.336, 0.068, -0.342, 0.062, -0.354, 0.068], 0.0200, 0.0028)
			ribs(RUBBER, Vector2(-0.3538, 0.084), Vector2(-0.3538, 0.196), 7, Vector2(0.0040, 0.0080), 0.0170)
			slab(SOFT, [-0.262, 0.210, -0.254, 0.222, -0.128, 0.222, -0.118, 0.210], 0.0120, 0.0034)
			cheeks(GOLD, [-0.330, 0.1980, -0.304, 0.1980, -0.304, 0.1930, -0.330, 0.1930], 0.0165, 0.0190, 0.0004),
		"mag": func() -> void:
			# A long stick: window slots down the side and a heavy extended foot.
			for i in 6:
				var y := 0.044 - 0.021 * i
				var x := 0.0076 * i
				cheeks(SOFT, [0.202 + x, y, 0.240 + x, y + 0.002, 0.243 + x, y - 0.009, 0.206 + x, y - 0.011], 0.0100, 0.0136, 0.0014)
			slab(GOLD, [0.232, -0.090, 0.292, -0.076, 0.299, -0.096, 0.239, -0.112], 0.0152, 0.0024),
		"handle": func() -> void:
			for way: float in [-1.0, 1.0]:
				block(SLATE, -0.0230, 0.2160, 0.0205 * way, 0.0150, 0.0090, 0.0140, 0.0024),
	}


func gun_uzi() -> Dictionary:
	return {
		"body": func() -> void:
			# Pressed stiffening ribs in the box receiver, and a bolted end cap.
			for y: float in [0.1290, 0.1470]:
				cheeks(SLATE, [-0.140, y + 0.0050, -0.040, y + 0.0050, -0.034, y, -0.040, y - 0.0050, -0.140, y - 0.0050, -0.146, y], 0.0185, 0.0228, 0.0022)
			cheeks(SLATE, [0.056, 0.1780, 0.092, 0.1780, 0.092, 0.1120, 0.056, 0.1120], 0.0190, 0.0230, 0.0022)
			slab(PALE, [0.276, 0.1920, 0.288, 0.1890, 0.296, 0.1780, 0.296, 0.1080, 0.288, 0.1000, 0.276, 0.1000], 0.0226, 0.0030)
			slab(PALE, [-0.214, 0.1760, -0.202, 0.1860, -0.194, 0.1860, -0.194, 0.0980, -0.214, 0.0980], 0.0236, 0.0030)
			# Hand guard: heavy horizontal finger grooves.
			for i in 3:
				var y := 0.1130 + 0.0150 * i
				cheeks(POLY, [0.118, y + 0.0045, 0.268, y + 0.0045, 0.268, y - 0.0045, 0.118, y - 0.0045], 0.0215, 0.0272, 0.0022)
			# Grip safety, selector and the well at the foot of the grip.
			slab(ORANGE, [-0.034, 0.0760, -0.024, 0.0760, -0.024, 0.0300, -0.030, 0.0320], 0.0090, 0.0012)
			cheeks(STEEL, [-0.020, 0.1060, 0.004, 0.1040, 0.004, 0.0990, -0.020, 0.0970], 0.0190, 0.0232, 0.0010, [-1.0])
			slab(PALE, [-0.026, -0.0360, 0.036, -0.0360, 0.038, -0.0480, -0.027, -0.0480], 0.0204, 0.0024)
			# Barrel nut.
			collar(PALE, 0.144, 0.318, 0.340, 0.0120, 0.0222)
			for turn in 10:
				m.place = Transform3D(Basis(Vector3.RIGHT, TAU * turn / 10.0), Vector3(0.0, 0.144, 0.0))
				block(COAT, 0.329, 0.0222, 0.0, 0.0170, 0.0030, 0.0050, 0.0008)
			m.place = Transform3D.IDENTITY,
		"muzzle": func() -> void:
			brake(COAT, 0.144, 0.404, 0.4475, 0.0172, 0.0055, 3, PALE),
		"stock": func() -> void:
			slab(RUBBER, [-0.277, 0.0980, -0.258, 0.1080, -0.254, 0.0980, -0.258, -0.0380, -0.268, -0.0480, -0.274, -0.0360], 0.0150, 0.0026),
		"mag": func() -> void:
			for i in 3:
				cheeks(SOFT, [-0.013, -0.056 - 0.017 * i, 0.021, -0.056 - 0.017 * i, 0.021, -0.066 - 0.017 * i, -0.013, -0.066 - 0.017 * i], 0.0120, 0.0148, 0.0012)
			slab(ORANGE, [-0.024, -0.106, 0.033, -0.106, 0.035, -0.121, -0.025, -0.121], 0.0165, 0.0026),
		"handle": func() -> void:
			block(PALE, 0.160, 0.2120, 0.0, 0.0220, 0.0080, 0.0330, 0.0030),
	}


# --- Shotguns ---------------------------------------------------------------

func gun_mossberg() -> Dictionary:
	return {
		"body": func() -> void:
			# Receiver flats with a stepped lower edge.
			cheeks(PALE, [0.004, 0.0560, 0.084, 0.0560, 0.090, 0.0480, 0.090, 0.0120, 0.022, 0.0120, 0.004, 0.0260], 0.0180, 0.0222, 0.0026)
			cheeks(PALE, [0.006, 0.0090, 0.190, 0.0090, 0.186, 0.0020, 0.010, 0.0020], 0.0100, 0.0150, 0.0016)
			screws(0.0222, [0.016, 0.0480, 0.080, 0.0200], 0.0030)
			# Shell saddle on the left, clear of the loading port.
			cheeks(COAT, [0.086, 0.0580, 0.196, 0.0580, 0.196, 0.0040, 0.086, 0.0040], 0.0180, 0.0228, 0.0020, [-1.0])
			for i in 4:
				shell(0.1010 + 0.0265 * i, 0.0300, -0.0325, 0.0102, 0.0620)
			cheeks(RUBBER, [0.087, 0.0350, 0.195, 0.0350, 0.195, 0.0240, 0.087, 0.0240], 0.0225, 0.0438, 0.0020, [-1.0])
			# Vented rib along the barrel.
			block(PALE, 0.460, 0.0722, 0.0, 0.5060, 0.0030, 0.0090, 0.0008)
			for i in 14:
				block(PALE, 0.222 + 0.0366 * i, 0.0680, 0.0, 0.0110, 0.0080, 0.0070, 0.0008)
			# A ribbed cap on the tube.
			collar(PALE, 0.018, 0.716, 0.742, 0.0100, 0.0178)
			for i in 3:
				collar(COAT, 0.018, 0.7185 + 0.0075 * i, 0.7225 + 0.0075 * i, 0.0150, 0.0190)
			slab(RUBBER, [-0.430, -0.020, -0.417, -0.012, -0.408, -0.014, -0.396, -0.140, -0.404, -0.146, -0.418, -0.140], 0.0232, 0.0036)
			slab(SOFT, [-0.340, 0.0020, -0.332, 0.0140, -0.250, 0.0240, -0.226, 0.0200, -0.226, 0.0100], 0.0140, 0.0050)
			cheeks(RED, [-0.386, -0.0400, -0.380, -0.0390, -0.372, -0.1190, -0.378, -0.1200], 0.0180, 0.0222, 0.0006),
		"muzzle": func() -> void:
			brake(COAT, 0.053, 0.704, 0.739, 0.0165, 0.0090, 2, PALE),
		"pump": func() -> void:
			# Corn-cob fore-end: deep finger ribs between two end caps.
			ribs(COAT, Vector2(0.252, 0.0200), Vector2(0.480, 0.0200), 13, Vector2(0.0095, 0.0440), 0.0262, 0.0, 0.0195)
			cheeks(PALE, [0.210, 0.0440, 0.240, 0.0440, 0.240, -0.0010, 0.216, -0.0010], 0.0190, 0.0252, 0.0024)
			cheeks(PALE, [0.494, 0.0420, 0.524, 0.0380, 0.524, 0.0060, 0.494, 0.0010], 0.0170, 0.0248, 0.0024),
	}


func gun_mac1014() -> Dictionary:
	return {
		"body": func() -> void:
			cheeks(PALE, [0.062, 0.1100, 0.176, 0.1100, 0.176, 0.0900, 0.062, 0.0900], 0.0170, 0.0222, 0.0022)
			cheeks(RED, [0.074, 0.1035, 0.120, 0.1035, 0.114, 0.0975, 0.068, 0.0975], 0.0216, 0.0230, 0.0004)
			screws(0.0222, [0.168, 0.1040, 0.168, 0.0950], 0.0026)
			# Shell saddle on the left.
			cheeks(COAT, [0.066, 0.1420, 0.180, 0.1420, 0.180, 0.0880, 0.066, 0.0880], 0.0180, 0.0232, 0.0020, [-1.0])
			for i in 4:
				shell(0.0820 + 0.0275 * i, 0.1140, -0.0330, 0.0102, 0.0620)
			cheeks(RUBBER, [0.067, 0.1190, 0.179, 0.1190, 0.179, 0.1080, 0.067, 0.1080], 0.0228, 0.0442, 0.0020, [-1.0])
			# Fore-end: upright finger ribs.
			ribs(SLATE, Vector2(0.3200, 0.1020), Vector2(0.4920, 0.1020), 12, Vector2(0.0085, 0.0360), 0.0276, 0.0, 0.0215)
			# Tube clamp and cap.
			slab(COAT, [0.612, 0.1420, 0.632, 0.1420, 0.632, 0.0760, 0.612, 0.0760], 0.0164, 0.0030)
			screws(0.0164, [0.622, 0.1100], 0.0034)
			for i in 3:
				collar(COAT, 0.091, 0.7860 + 0.0100 * i, 0.7915 + 0.0100 * i, 0.0160, 0.0206)
			collar(PALE, 0.128, 0.530, 0.552, 0.0110, 0.0150)
			# Stock: rubber butt, raised comb and grip ribs.
			slab(RUBBER, [-0.349, 0.0800, -0.332, 0.0860, -0.326, 0.0820, -0.322, -0.0480, -0.332, -0.0560, -0.346, -0.0500], 0.0230, 0.0036)
			ribs(RUBBER, Vector2(-0.3485, -0.030), Vector2(-0.3500, 0.066), 7, Vector2(0.0040, 0.0080), 0.0195)
			slab(SOFT, [-0.268, 0.0860, -0.258, 0.1020, -0.150, 0.1140, -0.128, 0.1100, -0.128, 0.1000], 0.0135, 0.0046)
			ribs(SLATE, Vector2(0.0180, 0.0560), Vector2(0.0040, 0.0020), 4, Vector2(0.0090, 0.0080), 0.0165),
		"muzzle": func() -> void:
			brake(COAT, 0.128, 0.786, 0.8205, 0.0168, 0.0095, 2, STEEL),
	}


func gun_sawed_off() -> Dictionary:
	return {
		"body": func() -> void:
			cheeks(SLATE, [0.076, 0.0560, 0.186, 0.0580, 0.190, 0.0520, 0.190, 0.0100, 0.096, 0.0100, 0.076, 0.0260], 0.0165, 0.0212, 0.0026)
			cheeks(COAT, [0.100, 0.0460, 0.172, 0.0460, 0.172, 0.0220, 0.108, 0.0220], 0.0205, 0.0226, 0.0010)
			cheeks(ORANGE, [0.110, 0.0370, 0.160, 0.0370, 0.154, 0.0310, 0.114, 0.0310], 0.0220, 0.0234, 0.0004)
			screws(0.0212, [0.086, 0.0460, 0.182, 0.0160], 0.0030)
			# Heat shield: a slotted half pipe over the barrel.
			for i in 6:
				collar(PALE, 0.0655, 0.322 + 0.0560 * i, 0.336 + 0.0560 * i, 0.0110, 0.0158)
			for way: float in [-1.0, 1.0]:
				block(PALE, 0.470, 0.0690, 0.0138 * way, 0.2940, 0.0070, 0.0036, 0.0010)
			collar(STEEL, 0.0305, 0.640, 0.668, 0.0100, 0.0196)
			# Wooden bird's-head grip: a steel cap and a lanyard stud.
			ribs(OAK, Vector2(-0.0180, 0.0060), Vector2(0.0360, 0.0220), 4, Vector2(0.0060, 0.0200), 0.0188, -0.6, 0.0130),
		"pump": func() -> void:
			ribs(OAK, Vector2(0.3820, 0.0230), Vector2(0.5460, 0.0230), 10, Vector2(0.0090, 0.0420), 0.0272, 0.0, 0.0205)
			cheeks(STEEL, [0.3640, 0.0440, 0.3730, 0.0440, 0.3730, 0.0040, 0.3640, 0.0040], 0.0195, 0.0262, 0.0014)
			cheeks(STEEL, [0.5550, 0.0440, 0.5640, 0.0440, 0.5640, 0.0040, 0.5550, 0.0040], 0.0195, 0.0262, 0.0014),
	}


# --- Snipers and support ----------------------------------------------------

func gun_svch() -> Dictionary:
	return {
		"body": func() -> void:
			vents(SLATE, 0.176, 0.356, 0.0800, 0.1100, 0.0186, 0.0220, 5, 0.012, 0.0056)
			cheeks(SLATE, [-0.016, 0.1040, 0.066, 0.1040, 0.070, 0.0980, 0.070, 0.0780, -0.004, 0.0780, -0.016, 0.0880], 0.0180, 0.0222, 0.0024)
			cheeks(SLATE, [0.090, 0.0760, 0.158, 0.0760, 0.162, 0.0700, 0.162, 0.0560, 0.090, 0.0560], 0.0150, 0.0188, 0.0018)
			slab(PALE, [0.086, 0.0580, 0.166, 0.0580, 0.169, 0.0490, 0.087, 0.0490], 0.0196, 0.0022)
			cheeks(BLUE, [0.006, 0.0950, 0.046, 0.0950, 0.040, 0.0890, 0.000, 0.0890], 0.0216, 0.0230, 0.0004)
			screws(0.0222, [0.060, 0.0980, 0.060, 0.0840])
			# Fluted barrel: a gas block and two bands.
			slab(COAT, [0.420, 0.1200, 0.446, 0.1200, 0.452, 0.1120, 0.452, 0.0880, 0.420, 0.0880], 0.0130, 0.0030)
			for x: float in [0.520, 0.600, 0.680]:
				collar(COAT, 0.099, x, x + 0.016, 0.0080, 0.0118)
			slab(RUBBER, [-0.256, 0.1160, -0.242, 0.1230, -0.236, 0.1180, -0.236, 0.0140, -0.244, 0.0060, -0.256, 0.0120], 0.0186, 0.0030)
			ribs(RUBBER, Vector2(-0.2556, 0.026), Vector2(-0.2556, 0.104), 6, Vector2(0.0040, 0.0080), 0.0160)
			slab(SOFT, [-0.216, 0.1180, -0.208, 0.1320, -0.120, 0.1320, -0.108, 0.1180], 0.0140, 0.0040),
		"muzzle": func() -> void:
			brake(COAT, 0.099, 0.728, 0.7955, 0.0172, 0.0055, 4, PALE),
		"mag": func() -> void:
			for i in 3:
				var x := 0.102 + 0.0190 * i
				cheeks(SOFT, [x, 0.0460, x + 0.0110, 0.0460, x + 0.0130, 0.0140, x + 0.0020, 0.0140], 0.0120, 0.0152, 0.0014)
			slab(BLUE, [0.090, 0.0040, 0.166, 0.0140, 0.168, 0.0020, 0.091, -0.0080], 0.0166, 0.0022),
	}


func gun_bolt() -> Dictionary:
	return {
		"body": func() -> void:
			# Chassis bedding rails along the wooden stock, and a chequered fore-end panel.
			cheeks(COAT, [0.040, 0.0140, 0.216, 0.0160, 0.222, 0.0100, 0.216, 0.0020, 0.050, 0.0000, 0.040, 0.0060], 0.0165, 0.0212, 0.0020)
			screws(0.0212, [0.056, 0.0080, 0.204, 0.0095], 0.0032)
			cheeks(GRIP, [0.244, 0.0330, 0.378, 0.0340, 0.388, 0.0270, 0.374, 0.0200, 0.250, 0.0160], 0.0180, 0.0224, 0.0024)
			# Steel fore-end cap and rings.
			slab(STEEL, [0.418, 0.0440, 0.430, 0.0440, 0.436, 0.0340, 0.434, 0.0200, 0.418, 0.0160], 0.0184, 0.0034)
			for x: float in [0.500, 0.590]:
				collar(COAT, 0.053, x, x + 0.022, 0.0080, 0.0126)
			# Box magazine well under the receiver, ahead of the trigger.
			slab(COAT, [0.078, 0.0060, 0.168, 0.0100, 0.168, -0.0080, 0.078, -0.0080], 0.0160, 0.0030)
			# Raised cheek piece, steel spacer and rubber butt.
			slab(WALNUT, [-0.292, 0.0240, -0.280, 0.0420, -0.150, 0.0440, -0.124, 0.0330, -0.124, 0.0220], 0.0148, 0.0060)
			slab(RUBBER, [-0.366, 0.0300, -0.352, 0.0370, -0.344, 0.0340, -0.342, -0.0900, -0.350, -0.0970, -0.362, -0.0900], 0.0216, 0.0036)
			ribs(RUBBER, Vector2(-0.3650, -0.076), Vector2(-0.3680, 0.016), 7, Vector2(0.0040, 0.0080), 0.0185)
			slab(ORANGE, [-0.340, 0.0325, -0.334, 0.0325, -0.332, -0.0870, -0.338, -0.0880], 0.0212, 0.0010),
		"mag": func() -> void:
			slab(SOFT, [0.084, -0.0060, 0.162, -0.0060, 0.164, -0.0340, 0.088, -0.0380], 0.0135, 0.0026)
			for i in 3:
				cheeks(COAT, [0.096 + 0.022 * i, -0.0110, 0.108 + 0.022 * i, -0.0110, 0.108 + 0.022 * i, -0.0290, 0.096 + 0.022 * i, -0.0300], 0.0130, 0.0150, 0.0010)
			slab(ORANGE, [0.084, -0.0350, 0.168, -0.0310, 0.169, -0.0390, 0.085, -0.0430], 0.0152, 0.0018),
		"muzzle": func() -> void:
			brake(COAT, 0.053, 0.702, 0.767, 0.0178, 0.0055, 3, STEEL),
	}


func gun_cal50() -> Dictionary:
	return {
		"body": func() -> void:
			# Bolted receiver halves.
			cheeks(SLATE, [-0.232, 0.1130, 0.060, 0.1130, 0.066, 0.1060, 0.066, 0.0850, -0.220, 0.0850, -0.232, 0.0940], 0.0220, 0.0266, 0.0026)
			screws(0.0266, [-0.218, 0.1050, -0.140, 0.1050, -0.060, 0.1050, 0.020, 0.1050, 0.056, 0.0920], 0.0036)
			vents(SLATE, 0.288, 0.516, 0.0810, 0.1140, 0.0226, 0.0264, 6, 0.014, 0.0060)
			cheeks(GOLD, [-0.190, 0.0960, -0.110, 0.0960, -0.116, 0.0900, -0.196, 0.0900], 0.0260, 0.0276, 0.0004)
			cheeks(SLATE, [0.084, 0.0760, 0.208, 0.0760, 0.214, 0.0700, 0.214, 0.0420, 0.084, 0.0420], 0.0190, 0.0236, 0.0024)
			slab(PALE, [0.080, 0.0400, 0.218, 0.0400, 0.221, 0.0260, 0.081, 0.0260], 0.0246, 0.0030)
			# Bands along the fluted barrel.
			for x: float in [0.540, 0.640, 0.740]:
				collar(COAT, 0.101, x, x + 0.024, 0.0100, 0.0152)
			slab(RUBBER, [-0.292, 0.1060, -0.274, 0.1140, -0.266, 0.1080, -0.246, 0.0200, -0.254, 0.0100, -0.266, 0.0160], 0.0256, 0.0036)
			slab(SLATE, [-0.236, 0.1200, -0.226, 0.1330, -0.110, 0.1330, -0.096, 0.1200], 0.0200, 0.0044),
		"muzzle": func() -> void:
			# An arrowhead brake with two open chambers.
			for x: float in [0.852, 0.888, 0.922]:
				cheeks(SLATE, [x, 0.1230, x + 0.0120, 0.1190, x + 0.0120, 0.0830, x, 0.0790], 0.0100, 0.0350, 0.0030)
			for y: float in [0.1250, 0.0770]:
				block(COAT, 0.892, y, 0.0, 0.0860, 0.0070, 0.0560, 0.0026)
			collar(GOLD, 0.101, 0.834, 0.840, 0.0100, 0.0190),
		"mag": func() -> void:
			for i in 4:
				var x := 0.098 + 0.0270 * i
				cheeks(SOFT, [x, 0.0220, x + 0.0170, 0.0220, x + 0.0170, -0.0200, x, -0.0220], 0.0155, 0.0194, 0.0018)
			slab(GOLD, [0.086, -0.0270, 0.211, -0.0200, 0.213, -0.0330, 0.087, -0.0420], 0.0210, 0.0028),
	}


func gun_lmg_tan() -> Dictionary:
	return {
		"body": func() -> void:
			cheeks(TAN, [-0.050, 0.1780, 0.112, 0.1780, 0.118, 0.1720, 0.118, 0.1560, -0.050, 0.1560], 0.0250, 0.0304, 0.0028)
			cheeks(TAN_DEEP, [-0.050, 0.1240, 0.118, 0.1240, 0.118, 0.0860, -0.036, 0.0860, -0.050, 0.0960], 0.0250, 0.0304, 0.0028)
			screws(0.0304, [-0.040, 0.1670, 0.108, 0.1670, -0.038, 0.1140, 0.108, 0.0950], 0.0036)
			cheeks(RED, [0.010, 0.1100, 0.070, 0.1100, 0.064, 0.1030, 0.004, 0.1030], 0.0298, 0.0314, 0.0004)
			vents(TAN_DEEP, 0.402, 0.552, 0.1270, 0.1500, 0.0232, 0.0270, 5, 0.0, 0.0050)
			for x: float in [0.624, 0.660]:
				collar(COAT, 0.143, x, x + 0.018, 0.0090, 0.0150)
			slab(RUBBER, [-0.362, 0.1700, -0.346, 0.1780, -0.340, 0.1720, -0.330, 0.0100, -0.338, 0.0020, -0.350, 0.0080], 0.0230, 0.0036)
			slab(SOFT, [-0.290, 0.1660, -0.278, 0.1840, -0.150, 0.1960, -0.128, 0.1900, -0.128, 0.1800], 0.0165, 0.0050),
		"muzzle": func() -> void:
			brake(COAT, 0.143, 0.776, 0.8485, 0.0172, 0.0055, 4, STEEL),
		"mag": func() -> void:
			cheeks(TAN_DEEP, [0.176, 0.0180, 0.248, 0.0180, 0.248, 0.0080, 0.176, 0.0080], 0.0240, 0.0300, 0.0022)
			cheeks(TAN_DEEP, [0.176, -0.0620, 0.248, -0.0620, 0.248, -0.0720, 0.176, -0.0720], 0.0240, 0.0300, 0.0022)
			for i in 3:
				cheeks(TAN_DEEP, [0.180 + 0.027 * i, 0.0100, 0.190 + 0.027 * i, 0.0100, 0.190 + 0.027 * i, -0.0640, 0.180 + 0.027 * i, -0.0640], 0.0240, 0.0288, 0.0018),
	}


# --- Sidearms ---------------------------------------------------------------

func gun_glock() -> Dictionary:
	return {
		"body": func() -> void:
			# Frame: a raised dust cover, thumb shelf, and three finger swells down the front strap.
			cheeks(SLATE, [0.216, 0.1520, 0.334, 0.1520, 0.334, 0.1330, 0.226, 0.1330], 0.0220, 0.0268, 0.0024)
			cheeks(SLATE, [0.020, 0.1520, 0.180, 0.1520, 0.186, 0.1440, 0.170, 0.1330, 0.036, 0.1330], 0.0225, 0.0280, 0.0026)
			cheeks(ORANGE, [0.232, 0.1455, 0.262, 0.1455, 0.256, 0.1395, 0.226, 0.1395], 0.0262, 0.0276, 0.0004)
			for i in 4:
				var x := 0.0420 - 0.0110 * i
				var y := 0.0760 - 0.0300 * i
				cheeks(GRIP, [x - 0.070, y + 0.0110, x - 0.006, y + 0.0110, x - 0.012, y - 0.0110, x - 0.078, y - 0.0110], 0.0270, 0.0325, 0.0030)
			slab(SLATE, [-0.104, -0.0640, 0.022, -0.0640, 0.026, -0.0800, -0.106, -0.0800], 0.0318, 0.0034),
		"action": func() -> void:
			# Slide: a flat raised rib along the top edge and deep angled serrations at both ends.
			cheeks(COAT, [-0.0640, 0.1965, 0.0200, 0.1965, 0.0120, 0.1625, -0.0640, 0.1625], 0.0225, 0.0258, 0.0008)
			cheeks(COAT, [0.2700, 0.1965, 0.3420, 0.1965, 0.3420, 0.1625, 0.2620, 0.1625], 0.0225, 0.0258, 0.0008)
			ribs(SLATE, Vector2(-0.0540, 0.1795), Vector2(0.0060, 0.1795), 6, Vector2(0.0060, 0.0300), 0.0286, -0.22, 0.0250)
			ribs(SLATE, Vector2(0.2780, 0.1795), Vector2(0.3300, 0.1795), 5, Vector2(0.0060, 0.0300), 0.0286, -0.22, 0.0250)
			cheeks(SLATE, [0.024, 0.1700, 0.256, 0.1700, 0.252, 0.1630, 0.028, 0.1630], 0.0225, 0.0272, 0.0018),
		"muzzle": func() -> void:
			# A short ported compensator block at the front of the barrel.
			turned(STEEL, 0.183, [0.340, 0.0120, 0.340, 0.0158, 0.356, 0.0158, 0.359, 0.0135, 0.359, 0.0080, 0.350, 0.0080], 22)
			turned(DARK, 0.183, [0.350, 0.0080, 0.350, 0.0], 14),
		"mag": func() -> void:
			slab(ORANGE, [-0.084, -0.0830, 0.022, -0.0830, 0.027, -0.0960, -0.086, -0.0960], 0.0300, 0.0036),
	}


func gun_deagle() -> Dictionary:
	return {
		"body": func() -> void:
			cheeks(PALE, [0.150, 0.1950, 0.386, 0.1950, 0.394, 0.1880, 0.388, 0.1680, 0.150, 0.1680], 0.0290, 0.0342, 0.0030)
			cheeks(SLATE, [0.070, 0.1960, 0.140, 0.1960, 0.140, 0.1660, 0.080, 0.1660], 0.0280, 0.0334, 0.0028)
			cheeks(GOLD, [0.180, 0.1840, 0.300, 0.1840, 0.294, 0.1780, 0.174, 0.1780], 0.0336, 0.0350, 0.0004)
			screws(0.0334, [0.084, 0.1880, 0.132, 0.1740], 0.0038)
			for i in 5:
				var y := 0.1000 - 0.0270 * i
				cheeks(GRIP, [-0.022 - 0.0050 * i, y + 0.0095, 0.038, y + 0.0095, 0.036, y - 0.0095, -0.025 - 0.0050 * i, y - 0.0095], 0.0330, 0.0388, 0.0032)
			slab(PALE, [-0.080, -0.0620, 0.066, -0.0620, 0.070, -0.0790, -0.082, -0.0790], 0.0345, 0.0036),
		"action": func() -> void:
			cheeks(COAT, [-0.0660, 0.2050, 0.0030, 0.2050, -0.0010, 0.1660, -0.0660, 0.1660], 0.0280, 0.0312, 0.0008)
			ribs(PALE, Vector2(-0.0580, 0.1855), Vector2(-0.0080, 0.1855), 5, Vector2(0.0064, 0.0340), 0.0342, -0.22, 0.0304),
		"mag": func() -> void:
			slab(GOLD, [-0.050, -0.0850, 0.064, -0.0850, 0.070, -0.0980, -0.052, -0.0980], 0.0292, 0.0034),
	}
