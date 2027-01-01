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


## The same bat with nails hammered through the fat end, out of a box that had been in the wet.
static func nail_bat(m: Kit) -> void:
	baseball_bat(m)
	var wood := 0.0330
	# Sunk into the wood round and round, more of them toward the side that strikes.
	var nails := [
		[0.446, -1.57, 0.10, 0.030], [0.470, -0.55, -0.06, 0.027], [0.474, -2.50, 0.12, 0.028], [0.500, -1.80, -0.10, 0.033], [0.512, 0.70, 0.08, 0.024],
		[0.524, -1.20, 0.05, 0.031], [0.536, 2.50, -0.12, 0.026], [0.548, -2.20, 0.14, 0.030], [0.560, -0.70, -0.08, 0.029], [0.574, -1.60, 0.16, 0.034],
		[0.590, 1.50, 0.05, 0.023], [0.598, -2.60, -0.05, 0.028], [0.606, -1.10, 0.10, 0.032], [0.622, 0.20, -0.10, 0.026], [0.632, -1.90, 0.06, 0.031], [0.644, -0.90, -0.04, 0.027]]
	for i in nails.size():
		var nail: Array = nails[i]
		var out := Vector3(0.0, sin(float(nail[1])), cos(float(nail[1])))
		var lean := (out + Vector3.RIGHT * float(nail[2]) * 2.2).normalized()
		var foot := Vector3(float(nail[0]), 0.0, 0.0) + out * wood
		m.paint = RUSTY if i % 3 == 0 else NAIL
		_spike(m, foot - lean * 0.006, foot + lean * float(nail[3]))
		# Its head on the far side, driven down flat.
		var head := Vector3(float(nail[0]), 0.0, 0.0) - out * (wood + 0.0002) - Vector3.RIGHT * float(nail[2]) * 0.10
		_disc(m, head, -out, 0.0042, 0.0018)
		# The wood has split a little where it came through.
		m.paint = Color(0.160, 0.070, 0.022, 4.5 / 16.0)
		_disc(m, foot, out, 0.0036, 0.0012)
	# Two turns of wire hold the split at the neck together.
	m.paint = NAIL
	for x: float in [0.410, 0.4145, 0.419]:
		m.lathe([Vector2(x, 0.0285), Vector2(x + 0.0008, 0.0313), Vector2(x + 0.0026, 0.0315), Vector2(x + 0.0034, 0.0290)], 26)


const NAIL := Color(0.330, 0.335, 0.345, 2.5 / 16.0)
const RUSTY := Color(0.300, 0.125, 0.055, 2.5 / 16.0)


static func _spike(m: Kit, from: Vector3, to: Vector3) -> void:
	var before := m.place
	var long := from.distance_to(to)
	m.place = before * Transform3D(_along(to - from), from)
	m.lathe([Vector2(0.0, 0.0019), Vector2(long - 0.0055, 0.0018), Vector2(long, 0.0)], 8)
	m.place = before


static func _disc(m: Kit, at: Vector3, out: Vector3, radius: float, high: float) -> void:
	var before := m.place
	m.place = before * Transform3D(_along(out), at)
	m.lathe([Vector2(-0.0015, radius), Vector2(high * 0.6, radius), Vector2(high, radius * 0.8), Vector2(high, 0.0)], 10)
	m.place = before


## X along `way`.
static func _along(way: Vector3) -> Basis:
	var x := way.normalized()
	var side := Vector3.BACK if absf(x.z) < 0.9 else Vector3.UP
	var y := side.cross(x).normalized()
	return Basis(x, y, x.cross(y))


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


## A long hickory handle through the middle of a forged head with eight sides, struck bright at
## both faces.
static func sledgehammer(m: Kit) -> void:
	var line := Kit.eased([
		[-0.440, 0.0, 0.0140, 0.0120], [-0.436, 0.0, 0.0190, 0.0160], [-0.415, 0.0, 0.0205, 0.0170], [-0.360, 0.0, 0.0195, 0.0162], [-0.240, 0.0, 0.0178, 0.0146],
		[-0.060, 0.0, 0.0172, 0.0140], [0.120, 0.0, 0.0174, 0.0138], [0.280, 0.0, 0.0186, 0.0142], [0.380, 0.0, 0.0215, 0.0155], [0.425, 0.0, 0.0195, 0.0140], [0.508, 0.0, 0.0185, 0.0132]])
	m.paint = PALE
	m.bar(line, 20, 2.4)
	m.ink("steel")
	m.box(Vector3(0.5085, 0.0, 0.0), Vector3(0.0022, 0.0260, 0.0040), 0.0005)
	# The head lies across the handle.
	m.place = Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), Vector3(0.466, 0.0, 0.0))
	m.paint = FORGED
	m.bar([[-0.0880, 0.0, 0.0318, 0.0318], [-0.0800, 0.0, 0.0365, 0.0365], [-0.0380, 0.0, 0.0365, 0.0365], [-0.0300, 0.0, 0.0330, 0.0325],
		[0.0300, 0.0, 0.0330, 0.0325], [0.0380, 0.0, 0.0365, 0.0365], [0.0800, 0.0, 0.0365, 0.0365], [0.0880, 0.0, 0.0318, 0.0318]], 8, 2.0, true)
	m.ink("chrome")
	for side: float in [-1.0, 1.0]:
		m.bar([[0.0800 * side, 0.0, 0.0300, 0.0300], [0.0890 * side, 0.0, 0.0312, 0.0312], [0.0945 * side, 0.0, 0.0285, 0.0285], [0.0962 * side, 0.0, 0.0160, 0.0160]], 24)
	m.place = Transform3D.IDENTITY


const PALE := Color(0.760, 0.530, 0.270, 4.5 / 16.0)
const FORGED := Color(0.070, 0.078, 0.098, 2.5 / 16.0)


## How far a blade of this bend has risen at `x`.
static func _bend(x: float) -> float:
	var on := clampf((x - 0.06) / 0.74, -0.3, 1.0)
	return 0.078 * on * on * signf(on)


static func katana(m: Kit) -> void:
	var polished := Color(0.660, 0.685, 0.720, 2.5 / 16.0)
	var stops := []
	for i in 58:
		var x := 0.086 + 0.0125 * i
		var y := _bend(x)
		var thin := lerpf(1.0, 0.72, i / 57.0)
		# The temper line runs in waves along the edge.
		var wave := 0.0016 * sin(x * 92.0) + 0.0010 * sin(x * 211.0)
		stops.append([x, y + 0.0155 * thin, y + 0.0095 * thin, y + 0.0040 * thin, y - 0.0068 * thin + wave, y - 0.0160 * thin, 0.0035 * thin, 0.0009])
	var end: Array = stops[-1]
	var e := float(end[0])
	var y1 := _bend(e)
	stops.append([e + 0.006, y1 + 0.0118, y1 + 0.0080, y1 + 0.0034, y1 - 0.0040, y1 - 0.0108, 0.0024, 0.0])
	stops.append([e + 0.022, y1 + 0.0124, y1 + 0.0096, y1 + 0.0062, y1 + 0.0020, y1 - 0.0030, 0.0017, 0.0])
	stops.append([e + 0.038, y1 + 0.0132, y1 + 0.0122, y1 + 0.0108, y1 + 0.0092, y1 + 0.0072, 0.0004, 0.0])
	m.blade(stops, polished, Color(0.420, 0.440, 0.475, polished.a), Color(0.850, 0.800, 0.830, polished.a))
	# The brass collar, and the guard: a dark oval with a thicker rim.
	m.paint = BRASS
	m.bar([[0.060, -0.0002, 0.0170, 0.0052], [0.088, 0.0006, 0.0166, 0.0050]], 16, 4.0, true)
	m.paint = Color(0.060, 0.050, 0.046, 2.5 / 16.0)
	m.bar([[0.0535, 0.0, 0.0345, 0.0310], [0.0545, 0.0, 0.0370, 0.0335], [0.0590, 0.0, 0.0370, 0.0335], [0.0600, 0.0, 0.0345, 0.0310]], 32)
	m.paint = Color(0.130, 0.090, 0.050, 2.5 / 16.0)
	m.bar([[0.0510, 0.0, 0.0400, 0.0365], [0.0510, 0.0, 0.0350, 0.0315], [0.0625, 0.0, 0.0350, 0.0315], [0.0625, 0.0, 0.0400, 0.0365], [0.0600, 0.0, 0.0412, 0.0377], [0.0535, 0.0, 0.0412, 0.0377], [0.0510, 0.0, 0.0400, 0.0365]], 32, 2.0, false, false)
	# The hilt: pale ray skin that shows as diamonds between crossed turns of cord.
	m.paint = BRASS_DARK
	m.bar([[0.036, 0.0, 0.0172, 0.0128], [0.051, 0.0, 0.0176, 0.0132]], 20, 2.4)
	var grip := []
	for i in 13:
		var x := lerpf(-0.212, 0.036, i / 12.0)
		grip.append([x, _bend(x) * 0.6, 0.0164 - 0.0012 * sin(PI * i / 12.0), 0.0122 - 0.0008 * sin(PI * i / 12.0)])
	m.paint = Color(0.190, 0.072, 0.040, 5.5 / 16.0)
	m.wound(grip, 0.0098, 0.0011, 20)
	m.paint = Color(0.800, 0.690, 0.500, 5.5 / 16.0)
	for i in 12:
		var x := -0.198 + 0.0196 * i
		var y := _bend(x) * 0.6
		for side: float in [-1.0, 1.0]:
			m.plate(PackedVector2Array([Vector2(x - 0.0070, y), Vector2(x, y + 0.0052), Vector2(x + 0.0070, y), Vector2(x, y - 0.0052)]), 0.0014, 0.0004, 0.0121 * side)
	m.paint = BRASS_DARK
	var butt := _bend(-0.220) * 0.6
	m.bar([[-0.228, butt - 0.0004, 0.0110, 0.0080], [-0.225, butt, 0.0160, 0.0118], [-0.210, butt + 0.0006, 0.0176, 0.0132]], 20, 2.4)


const BRASS := Color(0.560, 0.360, 0.110, 2.5 / 16.0)
const BRASS_DARK := Color(0.170, 0.115, 0.055, 2.5 / 16.0)


## All black. A slim shaft that swells at its foot, and a two-edged head with lugs and slots.
static func spear(m: Kit) -> void:
	var shaft := Color(0.050, 0.052, 0.060, 5.5 / 16.0)
	m.paint = shaft
	m.bar(Kit.eased([[-0.560, 0.0, 0.0130, 0.0130], [-0.555, 0.0, 0.0172, 0.0172], [-0.520, 0.0, 0.0176, 0.0176], [-0.440, 0.0, 0.0156, 0.0156], [-0.200, 0.0, 0.0140, 0.0140],
		[0.300, 0.0, 0.0128, 0.0128], [0.640, 0.0, 0.0124, 0.0124], [0.700, 0.0, 0.0150, 0.0140], [0.722, 0.0, 0.0160, 0.0130]], 3), 18)
	var black := Color(0.066, 0.070, 0.082, 2.5 / 16.0)
	m.paint = black
	# The lugs sweep forward on both sides of the socket.
	m.plate(PackedVector2Array([Vector2(0.700, 0.015), Vector2(0.712, 0.034), Vector2(0.744, 0.030), Vector2(0.734, 0.017), Vector2(0.760, 0.012), Vector2(0.760, -0.012), Vector2(0.734, -0.017), Vector2(0.744, -0.030), Vector2(0.712, -0.034), Vector2(0.700, -0.015)]), 0.0048, 0.0014)
	# Ground from the middle down to an edge above and below.
	var rings: Array[PackedVector3Array] = []
	for stop: Array in [[0.740, 0.0130, 0.0040], [0.772, 0.0140, 0.0040], [0.800, 0.0195, 0.0040], [0.840, 0.0225, 0.0039], [0.880, 0.0210, 0.0036], [0.920, 0.0165, 0.0031], [0.955, 0.0095, 0.0024], [0.985, 0.0010, 0.0006]]:
		var x := float(stop[0])
		var wide := float(stop[1])
		var thick := float(stop[2])
		rings.append(PackedVector3Array([Vector3(x, wide, 0.0), Vector3(x, wide * 0.45, thick), Vector3(x, -wide * 0.45, thick), Vector3(x, -wide, 0.0), Vector3(x, -wide * 0.45, -thick), Vector3(x, wide * 0.45, -thick)]))
	m.skin(rings, true)
	m.paint = Color(0.330, 0.345, 0.375, 2.5 / 16.0)
	for up: float in [-1.0, 1.0]:
		var line: Array[PackedVector3Array] = []
		for stop: Array in [[0.795, 0.0184], [0.840, 0.0222], [0.880, 0.0207], [0.920, 0.0162], [0.955, 0.0092], [0.984, 0.0012]]:
			var y := float(stop[1]) * up
			line.append(PackedVector3Array([Vector3(stop[0], y - 0.0016 * up, 0.0009), Vector3(stop[0], y + 0.0004 * up, 0.0), Vector3(stop[0], y - 0.0016 * up, -0.0009)]))
		m.skin(line, true)
	m.ink("black")
	for slot: Vector2 in [Vector2(0.782, 0.020), Vector2(0.812, 0.024), Vector2(0.845, 0.024), Vector2(0.876, 0.018)]:
		m.box(Vector3(slot.x, 0.0, 0.0), Vector3(slot.y, 0.0056, 0.0084), 0.0003)


## A short spade: a black blade with a shallow dish and a blunt point, on a pale handle with a ball
## at its foot. It strikes with the long side of the blade.
static func shovel(m: Kit) -> void:
	m.paint = PALE
	m.bar(Kit.eased([[-0.268, 0.0, 0.0060, 0.0060], [-0.262, 0.0, 0.0150, 0.0150], [-0.246, 0.0, 0.0205, 0.0205], [-0.226, 0.0, 0.0200, 0.0200], [-0.200, 0.0, 0.0160, 0.0160], [-0.160, 0.0, 0.0150, 0.0150],
		[0.000, 0.0, 0.0160, 0.0160], [0.140, 0.0, 0.0172, 0.0172], [0.216, 0.0, 0.0166, 0.0166], [0.240, 0.0, 0.0140, 0.0140]]), 18)
	var black := Color(0.040, 0.043, 0.052, 1.5 / 16.0)
	m.paint = black
	# The socket runs out into a rib along the middle of the blade.
	m.bar([[0.206, 0.0, 0.0178, 0.0178], [0.212, 0.0, 0.0184, 0.0184], [0.290, 0.0, 0.0160, 0.0160], [0.320, 0.0, 0.0150, 0.0132, 0.002], [0.370, 0.0, 0.0120, 0.0088, 0.003], [0.415, 0.0, 0.0060, 0.0050, 0.003], [0.425, 0.0, 0.0012, 0.0012, 0.003]], 18)
	m.rivet(0.226, 0.0, 0.0190, 0.0034)
	var rows := []
	for stop: Array in [[0.309, 0.0600], [0.311, 0.0720], [0.318, 0.0770], [0.350, 0.0765], [0.440, 0.0750], [0.472, 0.0735], [0.482, 0.0690], [0.516, 0.0440], [0.530, 0.0350], [0.534, 0.0300]]:
		var x := float(stop[0])
		var wide := float(stop[1])
		var front := PackedVector3Array()
		var rear := PackedVector3Array()
		for i in 13:
			var on := lerpf(-1.0, 1.0, i / 12.0)
			var dish := 0.0135 * pow(absf(on * wide / 0.077), 2.0) + 0.0060 * smoothstep(0.42, 0.53, x)
			# The shoulders are folded over, to step on.
			var fold := 0.010 * (1.0 - smoothstep(0.309, 0.322, x)) * smoothstep(0.35, 0.5, absf(on))
			front.append(Vector3(x, on * wide, dish + 0.0013 - fold))
			rear.append(Vector3(x, on * wide, dish - 0.0013 - fold))
		rows.append([front, rear])
	_sheet_of(m, rows, Vector3.BACK)
	# Bare metal where it has been digging.
	m.paint = Color(0.300, 0.312, 0.340, 2.5 / 16.0)
	m.skin([
		PackedVector3Array([Vector3(0.5285, -0.0352, 0.0106), Vector3(0.5350, -0.0300, 0.0094), Vector3(0.5285, -0.0352, 0.0064)]),
		PackedVector3Array([Vector3(0.5300, 0.0, 0.0080), Vector3(0.5362, 0.0, 0.0062), Vector3(0.5300, 0.0, 0.0044)]),
		PackedVector3Array([Vector3(0.5285, 0.0352, 0.0106), Vector3(0.5350, 0.0300, 0.0094), Vector3(0.5285, 0.0352, 0.0064)])] as Array[PackedVector3Array], true)


const SHIELD_HIGH := 0.46  # Half of it.
const SHIELD_WIDE := 0.265
const SHIELD_ROUND := 0.62  # Metres that it is curved around.
const SHIELD_ASIDE := -0.105  # Its middle, from the right handle. The left one is as far again.


## A place on the shield, `up` and `across` from its middle and `off` in front of its face. It is held
## upright: X is up, and its front faces -Y.
static func _on_shield(up: float, across: float, off := 0.0) -> Vector3:
	var turn := across / SHIELD_ROUND
	return Vector3(up, -0.075 + SHIELD_ROUND - (SHIELD_ROUND + off) * cos(turn), (SHIELD_ROUND + off) * sin(turn) + SHIELD_ASIDE)


## A thin sheet that may be bent either way. Each row is [its points in front, those behind them],
## and `ahead` is roughly where its front faces.
static func _sheet_of(m: Kit, rows: Array, ahead: Vector3) -> void:
	var last: int = rows[0][0].size() - 1
	for face in 2:
		var bent := []
		for r in rows.size():
			var line := PackedVector3Array()
			for i in last + 1:
				var along: Vector3 = rows[mini(r + 1, rows.size() - 1)][face][i] - rows[maxi(r - 1, 0)][face][i]
				var over: Vector3 = rows[r][face][mini(i + 1, last)] - rows[r][face][maxi(i - 1, 0)]
				var out := along.cross(over).normalized()
				line.append(out if (out.dot(ahead) > 0.0) == (face == 0) else -out)
			bent.append(line)
		for r in rows.size() - 1:
			for i in last:
				var at := [[r, i], [r + 1, i], [r + 1, i + 1], [r, i + 1]].map(func(k: Array) -> Array: return [rows[k[0]][face][k[1]], bent[k[0]][k[1]]])
				m.tri(at[0][0], at[1][0], at[2][0], at[0][1], at[1][1], at[2][1])
				m.tri(at[0][0], at[2][0], at[3][0], at[0][1], at[2][1], at[3][1])
	for r in rows.size() - 1:
		for i: int in [0, last]:
			var out: Vector3 = (rows[r][0][i] - rows[r][0][last - i]).normalized()
			m.quad(rows[r][0][i], rows[r + 1][0][i], rows[r + 1][1][i], rows[r][1][i], out)
	for r: int in [0, rows.size() - 1]:
		var out: Vector3 = (rows[r][0][last / 2] - rows[rows.size() - 1 - r][0][last / 2]).normalized()
		for i in last:
			m.quad(rows[r][0][i], rows[r][0][i + 1], rows[r][1][i + 1], rows[r][1][i], out)


## A sheet of it with rounded corners.
static func _sheet(m: Kit, from: float, to: float, wide: float, corner: float, near: float, far: float) -> void:
	var rows := []
	var ups := PackedFloat32Array()
	for i in 6:
		ups.append(from + corner * (1.0 - cos(PI * 0.5 * i / 5.0)))
	ups.append((from + to) * 0.5)
	for i in 6:
		ups.append(to - corner * (1.0 - cos(PI * 0.5 * (5 - i) / 5.0)))
	for up in ups:
		var short := maxf(0.0, corner - minf(up - from, to - up))
		var half := wide - (corner - sqrt(maxf(0.0, corner * corner - short * short)))
		var front := PackedVector3Array()
		var rear := PackedVector3Array()
		for k in 17:
			var across := lerpf(-half, half, k / 16.0)
			front.append(_on_shield(up, across, far))
			rear.append(_on_shield(up, across, near))
		rows.append([front, rear])
	_sheet_of(m, rows, Vector3.DOWN)


## What is not clear of a riot shield: the band, its bolts, and the two handles behind it.
static func riot_shield(m: Kit) -> void:
	m.paint = Color(0.018, 0.019, 0.024, 1.5 / 16.0)
	_sheet(m, -0.090, 0.105, SHIELD_WIDE - 0.001, 0.004, 0.0024, 0.0050)
	m.ink("rubber")
	_sheet(m, -0.090, 0.105, SHIELD_WIDE - 0.004, 0.004, -0.0036, -0.0020)
	m.paint = Color(0.075, 0.080, 0.092, 2.5 / 16.0)
	for up: float in [-0.055, 0.070]:
		for across: float in [-0.200, 0.200]:
			var at := _on_shield(up, across, 0.0050)
			var out := (at - _on_shield(up, across, -0.02)).normalized()
			m.place = Transform3D(Basis(out, Vector3.RIGHT, out.cross(Vector3.RIGHT)), at)
			m.bar([[0.0, 0.0, 0.0115, 0.0115], [0.0025, 0.0, 0.0115, 0.0115], [0.0055, 0.0, 0.0080, 0.0080], [0.0066, 0.0, 0.0030, 0.0030]], 14)
	m.place = Transform3D.IDENTITY
	# A handle for each fist stands off from the band, with a swelling for every finger.
	for across: float in [0.0, SHIELD_ASIDE * 2.0]:
		m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, across))
		m.ink("rubber")
		var grip := []
		for i in 25:
			var x := lerpf(-0.052, 0.052, i / 24.0)
			grip.append([x, 0.0, 0.0132 + 0.0012 * cos(i * TAU / 6.0), 0.0132 + 0.0012 * cos(i * TAU / 6.0)])
		m.bar(grip, 16)
		m.ink("black")
		for up: float in [-1.0, 1.0]:
			m.bar([[0.048 * up, 0.0, 0.0120, 0.0110], [0.062 * up, -0.006, 0.0110, 0.0100], [0.070 * up, -0.024, 0.0100, 0.0100], [0.072 * up, -0.070, 0.0120, 0.0120]], 12)
	m.place = Transform3D.IDENTITY


## The clear sheet itself. rifle_mockup.gd gives it glass to be made of.
static func riot_shield_pane(m: Kit) -> void:
	m.ink("white")
	_sheet(m, -SHIELD_HIGH, SHIELD_HIGH, SHIELD_WIDE, 0.055, -0.0020, 0.0020)
