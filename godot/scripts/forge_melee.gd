extends RefCounted

## The hand weapons. Every one is life size with its long axis on X and its head at the far
## end, the side that strikes facing down (-Y), and the right hand's grip at the origin.

const Kit := preload("res://scripts/forge_kit.gd")


static func combat_knife(m: Kit) -> void:
	var steel := Color(0.420, 0.440, 0.475, 2.5 / 16.0)
	var groove := Color(0.130, 0.138, 0.155, steel.a)
	m.blade([
		[0.060, 0.0165, 0.0110, 0.0045, -0.0055, -0.0165, 0.0032, 0.0000],
		[0.068, 0.0165, 0.0110, 0.0045, -0.0055, -0.0175, 0.0032, 0.0016],
		[0.120, 0.0165, 0.0110, 0.0045, -0.0055, -0.0180, 0.0032, 0.0016],
		[0.162, 0.0165, 0.0108, 0.0050, -0.0050, -0.0175, 0.0032, 0.0016],
		[0.174, 0.0160, 0.0095, 0.0060, -0.0040, -0.0165, 0.0031, 0.0000],
		[0.192, 0.0115, 0.0078, 0.0052, -0.0020, -0.0135, 0.0028, 0.0000],
		[0.210, 0.0075, 0.0055, 0.0040, 0.0000, -0.0085, 0.0022, 0.0000],
		[0.226, 0.0045, 0.0036, 0.0028, 0.0012, -0.0020, 0.0014, 0.0000],
		[0.238, 0.0026, 0.0024, 0.0022, 0.0020, 0.0014, 0.0003, 0.0000]], steel, groove, Kit.INK["edge"])
	m.ink("steel")
	# The guard, swept toward the blade at both ends.
	m.plate(PackedVector2Array([Vector2(0.050, 0.026), Vector2(0.056, 0.031), Vector2(0.062, 0.031), Vector2(0.060, 0.022), Vector2(0.061, -0.020), Vector2(0.066, -0.032), Vector2(0.060, -0.036), Vector2(0.052, -0.030), Vector2(0.050, -0.018)]), 0.0085, 0.0022)
	m.ink("olive")
	m.wound([[-0.062, 0.0, 0.0135, 0.0105], [-0.030, 0.0, 0.0150, 0.0118], [0.010, 0.0, 0.0148, 0.0118], [0.050, 0.0, 0.0132, 0.0105]], 0.0064, 0.0014)
	m.ink("steel")
	m.bar([[-0.082, 0.0, 0.0090, 0.0072], [-0.080, 0.0, 0.0125, 0.0100], [-0.074, 0.0, 0.0158, 0.0125], [-0.064, 0.0, 0.0158, 0.0125], [-0.060, 0.0, 0.0140, 0.0110]], 12, 2.6, true)


static func camp_hatchet(m: Kit) -> void:
	var line := Kit.eased([
		[-0.118, -0.0230, 0.0170, 0.0110], [-0.108, -0.0170, 0.0200, 0.0125], [-0.088, -0.0080, 0.0185, 0.0125], [-0.055, 0.0010, 0.0155, 0.0118],
		[0.000, 0.0030, 0.0158, 0.0118], [0.060, -0.0010, 0.0165, 0.0112], [0.130, -0.0040, 0.0165, 0.0102], [0.200, -0.0020, 0.0170, 0.0098], [0.268, 0.0000, 0.0175, 0.0098]])
	m.ink("hickory")
	m.bar(line.slice(8), 18, 2.5)
	# The dipped foot of the handle.
	m.ink("red")
	m.bar(line.slice(0, 9), 18, 2.5)
	m.ink("ash")
	m.box(Vector3(0.2690, 0.0, 0.0), Vector3(0.0020, 0.0250, 0.0030), 0.0004)
	var forged := Color(0.250, 0.265, 0.295, 2.5 / 16.0)
	var bright: Color = Kit.INK["edge"]
	var brush := Color(0.460, 0.480, 0.515, 2.5 / 16.0)
	m.axe([
		[0.0440, 0.2130, 0.2480, 0.0120, 0.0010], [0.0400, 0.2110, 0.2500, 0.0140, 0.0010], [0.0260, 0.2110, 0.2500, 0.0140, 0.0], [0.0180, 0.2090, 0.2520, 0.0165, 0.0],
		[-0.0180, 0.2090, 0.2520, 0.0165, 0.0], [-0.0300, 0.2070, 0.2540, 0.0120, 0.0], [-0.0560, 0.1960, 0.2590, 0.0070, -0.0010],
		[-0.0720, 0.1840, 0.2630, 0.0052, -0.0040], [-0.0880, 0.1730, 0.2660, 0.0004, -0.0070]],
		[brush, brush, forged, forged, forged, forged, brush, bright])


## Paint that has been outdoors: deeper than new red, so sun and glow do not bleach it.
const WORN_RED := Color(0.460, 0.022, 0.018, 1.5 / 16.0)
const SATIN := Color(0.150, 0.158, 0.178, 2.5 / 16.0)


static func crowbar(m: Kit) -> void:
	m.paint = WORN_RED
	m.bar([[-0.118, 0.0, 0.0118, 0.0118], [0.318, 0.0, 0.0118, 0.0118]], 6, 2.0, true)
	# Rubbed through to bare steel where it is gripped and where it bites, with one long scrape.
	m.paint = Color(0.290, 0.300, 0.325, 2.5 / 16.0)
	m.bar([[-0.135, 0.0, 0.0113, 0.0113], [-0.117, 0.0, 0.0113, 0.0113]], 6, 2.0, true)
	m.bar([[0.317, 0.0, 0.0113, 0.0113], [0.335, 0.0, 0.0113, 0.0113]], 6, 2.0, true)
	m.box(Vector3(0.236, 0.0, 0.0), Vector3(0.052, 0.0060, 0.0211), 0.0004)
	m.paint = SATIN
	# The tail flattens into a chisel that is bent a little forward.
	m.bar([[-0.232, -0.0170, 0.0012, 0.0185], [-0.215, -0.0125, 0.0042, 0.0180], [-0.185, -0.0050, 0.0080, 0.0150], [-0.158, 0.0, 0.0112, 0.0122], [-0.134, 0.0, 0.0112, 0.0112]], 6, 2.0, true)
	var round_line := [[0.334, 0.0, 0.0112, 0.0112]]
	var bend := 0.045
	for i in 13:
		var turn := 2.75 * i / 12.0
		var thin := smoothstep(0.55, 1.0, i / 12.0)
		round_line.append([0.350 + sin(turn) * bend, -bend + cos(turn) * bend, lerpf(0.0112, 0.0066, thin), lerpf(0.0112, 0.0160, thin)])
	var tip: Array = round_line[-1]
	var way := Vector2(cos(2.75), -sin(2.75))
	round_line.append([float(tip[0]) + way.x * 0.012, float(tip[1]) + way.y * 0.012, 0.0056, 0.0185])
	m.bar(round_line, 6, 2.0, true)
	for side: float in [-1.0, 1.0]:
		m.bar([[float(tip[0]) + way.x * 0.010, float(tip[1]) + way.y * 0.010, 0.0056, 0.0090, 0.0094 * side], [float(tip[0]) + way.x * 0.030, float(tip[1]) + way.y * 0.030, 0.0036, 0.0076, 0.0118 * side],
			[float(tip[0]) + way.x * 0.050, float(tip[1]) + way.y * 0.050 + 0.002, 0.0008, 0.0062, 0.0132 * side]], 6, 2.0, true)


static func baseball_bat(m: Kit) -> void:
	m.ink("ash")
	m.lathe([Vector2(-0.150, 0.0), Vector2(-0.150, 0.0170), Vector2(-0.147, 0.0225), Vector2(-0.142, 0.0245), Vector2(-0.136, 0.0235), Vector2(-0.130, 0.0165)], 28)
	# Sports tape, greyed by hands, with a dark band to finish it.
	m.paint = Color(0.440, 0.430, 0.400, 5.5 / 16.0)
	m.wound([[-0.131, 0.0, 0.0140, 0.0140], [-0.060, 0.0, 0.0132, 0.0132], [0.060, 0.0, 0.0134, 0.0134], [0.125, 0.0, 0.0142, 0.0142]], 0.0105, 0.0011, 20)
	m.ink("rubber")
	m.lathe([Vector2(0.112, 0.0140), Vector2(0.112, 0.0156), Vector2(0.128, 0.0158), Vector2(0.128, 0.0138)], 24)
	m.ink("ash")
	var body := Kit.eased([[0.124, 0.0, 0.0138, 0.0138], [0.190, 0.0, 0.0152, 0.0152], [0.270, 0.0, 0.0190, 0.0190], [0.350, 0.0, 0.0250, 0.0250], [0.430, 0.0, 0.0310, 0.0310],
		[0.510, 0.0, 0.0340, 0.0340], [0.600, 0.0, 0.0345, 0.0345], [0.655, 0.0, 0.0335, 0.0335], [0.674, 0.0, 0.0290, 0.0290], [0.683, 0.0, 0.0200, 0.0200], [0.686, 0.0, 0.0060, 0.0060]], 3)
	m.bar(body, 28)
	# Two burned rings, and the maker's mark between them.
	m.paint = Color(0.110, 0.034, 0.012, 4.5 / 16.0)
	for x: float in [0.372, 0.384]:
		var wide := 0.0268 + (x - 0.372) * 0.075
		m.lathe([Vector2(x, wide), Vector2(x, wide + 0.0007), Vector2(x + 0.0045, wide + 0.0010), Vector2(x + 0.0045, wide)], 28)
	m.ink("red")
	for side: float in [-1.0, 1.0]:
		m.plate(PackedVector2Array([Vector2(0.480, 0.0), Vector2(0.500, 0.0105), Vector2(0.545, 0.0105), Vector2(0.565, 0.0), Vector2(0.545, -0.0105), Vector2(0.500, -0.0105)]), 0.0022, 0.0006, 0.0326 * side)


static func iron_club(m: Kit) -> void:
	m.ink("rubber")
	m.bar([[-0.172, 0.0, 0.0080, 0.0080], [-0.170, 0.0, 0.0138, 0.0138], [-0.160, 0.0, 0.0142, 0.0142]], 18)
	m.wound([[-0.160, 0.0, 0.0126, 0.0126], [0.095, 0.0, 0.0096, 0.0096]], 0.0090, 0.0010, 18)
	m.ink("red")
	m.bar([[0.094, 0.0, 0.0106, 0.0106], [0.106, 0.0, 0.0092, 0.0092], [0.112, 0.0, 0.0070, 0.0070]], 18)
	m.ink("chrome")
	# A stepped steel shaft.
	var shaft := []
	for i in 9:
		var x := 0.110 + 0.066 * i
		var wide := 0.0070 - 0.00026 * i
		shaft.append_array([Vector2(x, wide), Vector2(x + 0.064, wide)])
	m.lathe(shaft, 16)
	m.ink("black")
	m.lathe([Vector2(0.690, 0.0060), Vector2(0.690, 0.0078), Vector2(0.706, 0.0084), Vector2(0.706, 0.0060)], 16)
	m.ink("chrome")
	m.bar([[0.705, 0.0, 0.0080, 0.0080], [0.740, 0.0, 0.0084, 0.0084], [0.762, 0.0, 0.0078, 0.0082], [0.780, 0.0010, 0.0066, 0.0080]], 16)
	# The head reaches away from the player (-Z) with its face leading, laid back a little.
	var lie := Basis(Vector3.FORWARD, Vector3.LEFT, Vector3.UP) * Basis(Vector3.RIGHT, 0.42) * Basis(Vector3.BACK, 0.10)
	m.place = Transform3D(lie, Vector3(0.798, -0.0010, 0.0060))
	var face := PackedVector2Array([Vector2(-0.004, 0.006), Vector2(0.004, 0.000), Vector2(0.040, -0.004), Vector2(0.074, 0.000), Vector2(0.090, 0.010), Vector2(0.097, 0.028), Vector2(0.095, 0.050), Vector2(0.086, 0.064), Vector2(0.074, 0.064), Vector2(0.044, 0.050), Vector2(0.014, 0.036), Vector2(-0.004, 0.032)])
	m.ink("edge")
	m.plate(face, 0.0026, 0.0010)
	# The rim behind it leaves a cavity, heavy along the sole.
	m.ink("chrome")
	m.plate(PackedVector2Array([Vector2(-0.003, 0.007), Vector2(0.005, 0.001), Vector2(0.040, -0.003), Vector2(0.073, 0.001), Vector2(0.088, 0.010), Vector2(0.084, 0.020), Vector2(0.040, 0.013), Vector2(-0.003, 0.018)]), 0.0056, 0.0016, 0.0072)
	m.plate(PackedVector2Array([Vector2(0.082, 0.016), Vector2(0.089, 0.012), Vector2(0.095, 0.029), Vector2(0.093, 0.049), Vector2(0.085, 0.062), Vector2(0.076, 0.062), Vector2(0.084, 0.046)]), 0.0036, 0.0012, 0.0052)
	m.plate(PackedVector2Array([Vector2(0.078, 0.062), Vector2(0.044, 0.049), Vector2(0.012, 0.034), Vector2(0.012, 0.027), Vector2(0.046, 0.042), Vector2(0.082, 0.054)]), 0.0032, 0.0010, 0.0048)
	m.ink("red")
	m.plate(PackedVector2Array([Vector2(0.026, 0.018), Vector2(0.066, 0.020), Vector2(0.066, 0.027), Vector2(0.026, 0.025)]), 0.0010, 0.0003, 0.0032)
	m.ink("black")
	for i in 7:
		var y := 0.008 + 0.0052 * i
		m.box(Vector3(0.046 + 0.0020 * i, y, -0.0026), Vector3(0.050, 0.0011, 0.0006), 0.0001)
	m.place = Transform3D.IDENTITY


static func machete(m: Kit) -> void:
	var brushed := Color(0.620, 0.645, 0.690, 2.5 / 16.0)
	m.blade([
		[0.066, 0.0170, 0.0120, 0.0060, -0.0060, -0.0160, 0.0024, 0.0],
		[0.082, 0.0185, 0.0130, 0.0060, -0.0080, -0.0200, 0.0024, 0.0],
		[0.100, 0.0190, 0.0135, 0.0080, -0.0120, -0.0225, 0.0024, 0.0010],
		[0.200, 0.0195, 0.0140, 0.0085, -0.0150, -0.0265, 0.0023, 0.0010],
		[0.320, 0.0200, 0.0145, 0.0090, -0.0200, -0.0330, 0.0022, 0.0010],
		[0.400, 0.0205, 0.0150, 0.0095, -0.0240, -0.0380, 0.0021, 0.0010],
		[0.440, 0.0210, 0.0150, 0.0100, -0.0240, -0.0390, 0.0020, 0.0],
		[0.475, 0.0215, 0.0160, 0.0110, -0.0180, -0.0340, 0.0019, 0.0],
		[0.500, 0.0210, 0.0170, 0.0130, -0.0080, -0.0220, 0.0017, 0.0],
		[0.516, 0.0195, 0.0170, 0.0145, 0.0030, -0.0070, 0.0013, 0.0],
		[0.524, 0.0160, 0.0150, 0.0140, 0.0110, 0.0070, 0.0004, 0.0]], brushed, Color(0.320, 0.335, 0.365, brushed.a), Kit.INK["edge"])
	# The tang shows as a bright line between the two scales.
	var grip := PackedVector2Array([Vector2(0.072, 0.0170), Vector2(0.040, 0.0150), Vector2(0.000, 0.0165), Vector2(-0.040, 0.0140), Vector2(-0.064, 0.0125), Vector2(-0.078, 0.0060), Vector2(-0.086, -0.0100), Vector2(-0.084, -0.0270), Vector2(-0.072, -0.0300),
		Vector2(-0.060, -0.0200), Vector2(-0.040, -0.0155), Vector2(-0.018, -0.0170), Vector2(0.004, -0.0150), Vector2(0.026, -0.0165), Vector2(0.046, -0.0140), Vector2(0.060, -0.0215), Vector2(0.072, -0.0200)])
	m.paint = brushed
	m.plate(grip, 0.0026, 0.0004)
	m.ink("orange")
	for side: float in [-1.0, 1.0]:
		var scale_line := PackedVector2Array()
		for p in grip:
			scale_line.append(Vector2(p.x * 0.985 - 0.0005, p.y * 0.97))
		m.plate(scale_line, 0.0046, 0.0032, 0.0070 * side)
	m.ink("edge")
	for x: float in [-0.054, -0.006, 0.044]:
		m.rivet(x, -0.0005, 0.0122, 0.0046)


static func fire_axe(m: Kit) -> void:
	var line := Kit.eased([
		[-0.372, -0.0360, 0.0150, 0.0105], [-0.362, -0.0290, 0.0215, 0.0130], [-0.335, -0.0150, 0.0200, 0.0135], [-0.290, -0.0020, 0.0165, 0.0125], [-0.200, 0.0060, 0.0165, 0.0125],
		[-0.080, 0.0070, 0.0170, 0.0125], [0.060, 0.0030, 0.0175, 0.0125], [0.220, -0.0020, 0.0180, 0.0120], [0.360, -0.0010, 0.0190, 0.0115], [0.470, 0.0, 0.0190, 0.0110]])
	m.ink("ash")
	m.bar(line, 20, 2.6)
	m.ink("rubber")
	m.wound([[-0.300, 0.0000, 0.0172, 0.0132], [-0.200, 0.0060, 0.0172, 0.0132]], 0.0110, 0.0011, 20)
	m.ink("steel")
	m.box(Vector3(0.4710, 0.0, 0.0), Vector3(0.0022, 0.0270, 0.0036), 0.0005)
	var red := WORN_RED
	var bright := Color(0.500, 0.515, 0.550, 2.5 / 16.0)
	var steel: Color = Kit.INK["steel"]
	# The bit: a red cheek that flares through bare steel to a wide ground edge.
	m.axe([
		[0.0240, 0.4000, 0.4540, 0.0180, 0.0], [-0.0220, 0.4000, 0.4540, 0.0180, 0.0], [-0.0360, 0.3980, 0.4560, 0.0130, 0.0], [-0.0720, 0.3880, 0.4640, 0.0085, -0.0010],
		[-0.1000, 0.3720, 0.4740, 0.0062, -0.0040], [-0.1190, 0.3580, 0.4820, 0.0046, -0.0080], [-0.1380, 0.3460, 0.4880, 0.0004, -0.0120]],
		[red, red, red, red, steel, bright])
	# The pick, drooping toward the hand.
	m.axe([
		[0.0230, 0.4020, 0.4520, 0.0180, 0.0], [0.0340, 0.4040, 0.4480, 0.0150, 0.0], [0.0700, 0.4030, 0.4330, 0.0105, 0.0], [0.0980, 0.3980, 0.4190, 0.0078, 0.0],
		[0.1200, 0.3930, 0.4060, 0.0050, 0.0], [0.1440, 0.3860, 0.3880, 0.0006, 0.0]],
		[red, red, red, steel, bright])
