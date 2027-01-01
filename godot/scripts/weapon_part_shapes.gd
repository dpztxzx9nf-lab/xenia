extends RefCounted

## The shapes of the newer Gunsmith parts. weapon_attachments.gd fits them. Each one is added to
## the PartMesh it is given, around its own mounting face like all the others: X forward, and the
## face it mounts on at Y = 0. Muzzle devices sit on the end of the barrel instead, at X = 0.

const PartMesh := preload("res://scripts/part_mesh.gd")


## A round rod between two points.
static func rod(m: PartMesh, a: Vector3, b: Vector3, radius: float, sides := 12) -> void:
	var before := m.place
	var x := (b - a).normalized()
	var side := Vector3.BACK if absf(x.z) < 0.9 else Vector3.UP
	var y := side.cross(x).normalized()
	m.place = before * Transform3D(Basis(x, y, x.cross(y)), a)
	var long := a.distance_to(b)
	m.lathe([Vector2(0.0, 0.0), Vector2(0.0, radius), Vector2(long, radius), Vector2(long, 0.0)], sides)
	m.place = before


## A bent rod through several points, with its bends filled by balls.
static func bent(m: PartMesh, line: Array, radius: float) -> void:
	for i in line.size() - 1:
		rod(m, line[i], line[i + 1], radius)
		if i > 0:
			ball(m, line[i], radius)


static func ball(m: PartMesh, at: Vector3, radius: float) -> void:
	var before := m.place
	m.place = before * Transform3D(Basis.IDENTITY, at)
	var line := []
	for i in 7:
		var turn := PI * i / 6.0
		line.append(Vector2(-cos(turn) * radius, sin(turn) * radius))
	m.lathe(line, 12)
	m.place = before


# --- Muzzles ----------------------------------------------------------------

static func _collar(m: PartMesh, barrel: float, wide: float) -> float:
	var collar := minf(barrel + 0.0040, wide - 0.0006)
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(-0.0110, barrel - 0.0004), Vector2(-0.0110, collar - 0.0014), Vector2(-0.0096, collar), Vector2(-0.0040, collar), Vector2(-0.0032, collar - 0.0010), Vector2(-0.0016, collar - 0.0010), Vector2(-0.0008, collar), Vector2(0.0020, collar)], 28)
	return collar


static func _bore(m: PartMesh, at: float, wide: float, bore: float, deep := 0.024) -> void:
	m.paint = PartMesh.COAT
	m.lathe([Vector2(at, wide), Vector2(at, bore + 0.0020), Vector2(at - 0.0020, bore)], 28)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(at - 0.0020, bore), Vector2(at - deep, bore), Vector2(at - deep, 0.0)], 20)


## A short plain can with flats milled along it.
static func short_can(m: PartMesh, barrel: float, wide: float, long: float) -> void:
	var collar := _collar(m, barrel, wide)
	m.paint = PartMesh.COAT
	m.lathe([Vector2(0.0, collar - 0.0010), Vector2(0.0, wide - 0.0026), Vector2(0.0026, wide), Vector2(long * 0.16, wide), Vector2(long * 0.18, wide - 0.0016), Vector2(long * 0.82, wide - 0.0016), Vector2(long * 0.84, wide), Vector2(long - 0.0026, wide), Vector2(long, wide - 0.0026)], 30)
	m.paint = PartMesh.SLATE
	for i in 8:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 8.0), Vector3.ZERO)
		m.box(Vector3(long * 0.50, wide - 0.0014, 0.0), Vector3(long * 0.56, 0.0030, wide * 0.42), 0.0008)
	m.place = Transform3D.IDENTITY
	_bore(m, long, wide - 0.0026, maxf(barrel * 0.55, 0.0055))


## A fat can: a stepped back end, a smooth sleeve with long flutes, and a heat band.
static func heavy_can(m: PartMesh, barrel: float, wide: float, long: float) -> void:
	_collar(m, barrel, wide)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(-0.0020, barrel), Vector2(-0.0020, wide * 0.74), Vector2(long * 0.09, wide * 0.74), Vector2(long * 0.12, wide * 0.97)], 32)
	m.paint = PartMesh.COAT
	m.lathe([Vector2(long * 0.12, wide * 0.97), Vector2(long * 0.13, wide), Vector2(long * 0.90, wide), Vector2(long * 0.91, wide * 0.93), Vector2(long * 0.94, wide * 0.93), Vector2(long * 0.95, wide), Vector2(long * 0.985, wide), Vector2(long, wide * 0.90)], 32)
	m.paint = PartMesh.STIPPLE
	for i in 12:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 12.0), Vector3.ZERO)
		m.box(Vector3(long * 0.48, wide, 0.0), Vector3(long * 0.58, 0.0016, wide * 0.20), 0.0005)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(long * 0.805, wide), Vector2(long * 0.808, wide + 0.0010), Vector2(long * 0.842, wide + 0.0010), Vector2(long * 0.845, wide)], 32)
	_bore(m, long, wide * 0.90, maxf(barrel * 0.60, 0.0060))


## A soda bottle with its neck pushed over the barrel and taped down, and a hole in its foot.
static func bottle(m: PartMesh, barrel: float, wide: float, long: float) -> void:
	var tape := Color(0.300, 0.310, 0.325, 5.5 / 16.0)
	var green := Color(0.085, 0.400, 0.170, 0.5 / 16.0)
	var neck := minf(barrel + 0.0030, wide * 0.62)
	# Torn tape, wound further back on one turn than on the next.
	m.paint = tape
	m.lathe([Vector2(-0.0260, barrel - 0.0004), Vector2(-0.0260, neck), Vector2(-0.0150, neck + 0.0006), Vector2(-0.0146, neck + 0.0014), Vector2(0.0060, neck + 0.0016), Vector2(0.0064, neck + 0.0024), Vector2(long * 0.14, neck + 0.0026), Vector2(long * 0.15, neck + 0.0010)], 26)
	# The shoulder, the waist with its grips pressed in, and the foot.
	m.paint = green
	m.lathe([Vector2(long * 0.10, neck), Vector2(long * 0.16, neck + 0.0012), Vector2(long * 0.22, lerpf(neck, wide, 0.45)), Vector2(long * 0.30, wide * 0.90), Vector2(long * 0.38, wide), Vector2(long * 0.42, wide)], 30)
	var line := [Vector2(long * 0.42, wide)]
	for i in 4:
		var x := long * (0.70 + 0.045 * i)
		line.append_array([Vector2(x, wide * 0.965), Vector2(x + long * 0.016, wide * 0.90), Vector2(x + long * 0.030, wide * 0.965)])
	line.append_array([Vector2(long * 0.90, wide), Vector2(long * 0.96, wide * 0.97), Vector2(long * 0.99, wide * 0.84)])
	m.lathe(line, 30)
	# What is left of the label, and a band of tape against bursting.
	m.paint = Color(0.515, 0.512, 0.500, 0.5 / 16.0)
	m.lathe([Vector2(long * 0.43, wide * 0.98), Vector2(long * 0.431, wide + 0.0006), Vector2(long * 0.560, wide + 0.0006), Vector2(long * 0.561, wide * 0.97)], 30)
	m.paint = PartMesh.RED
	m.lathe([Vector2(long * 0.47, wide + 0.0004), Vector2(long * 0.471, wide + 0.0009), Vector2(long * 0.520, wide + 0.0009), Vector2(long * 0.521, wide + 0.0004)], 30)
	m.paint = tape
	m.lathe([Vector2(long * 0.575, wide * 0.96), Vector2(long * 0.576, wide + 0.0010), Vector2(long * 0.630, wide + 0.0012), Vector2(long * 0.632, wide + 0.0018), Vector2(long * 0.685, wide + 0.0016), Vector2(long * 0.686, wide * 0.95)], 30)
	# Scorched round the hole.
	var bore := maxf(barrel * 0.62, 0.0062)
	m.paint = green.darkened(0.55)
	m.lathe([Vector2(long * 0.99, wide * 0.84), Vector2(long, wide * 0.66), Vector2(long * 0.985, bore * 1.5)], 30)
	_bore(m, long * 0.985, bore * 1.5, bore)


## Round baffles held apart by two ribs, with the gas going out to both sides.
static func brake(m: PartMesh, barrel: float, half: float, long: float) -> void:
	_collar(m, barrel, half)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(0.0, barrel), Vector2(0.0, half * 0.80), Vector2(long * 0.10, half), Vector2(long * 0.20, half), Vector2(long * 0.20, half * 0.40)], 28)
	for i in 4:
		var x := long * (0.36 + 0.17 * i)
		# Each one is cupped towards the shooter.
		m.lathe([Vector2(x - long * 0.018, half * 0.40), Vector2(x - long * 0.050, half), Vector2(x + long * 0.012, half), Vector2(x + long * 0.030, half * 0.40)], 28)
	m.lathe([Vector2(long * 0.94, half * 0.40), Vector2(long * 0.92, half * 0.94), Vector2(long * 0.985, half * 0.94), Vector2(long, half * 0.84)], 28)
	m.paint = PartMesh.STEEL
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(long * 0.55, half * 0.82 * way, 0.0), Vector3(long * 0.86, half * 0.24, half * 0.56), half * 0.07)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(long * 0.10, half * 0.42), Vector2(long * 0.93, half * 0.42)], 16)
	_bore(m, long, half * 0.84, maxf(barrel * 0.62, 0.0058))


## A cone that opens towards the front, with cooling rings behind it.
static func flash_cone(m: PartMesh, barrel: float, half: float, long: float) -> void:
	_collar(m, barrel, half)
	m.paint = PartMesh.COAT
	var line := [Vector2(0.0, barrel), Vector2(0.0, half * 0.66)]
	for i in 4:
		var x := long * (0.05 + 0.075 * i)
		line.append_array([Vector2(x, half * 0.66), Vector2(x + long * 0.010, half * 0.80), Vector2(x + long * 0.045, half * 0.80), Vector2(x + long * 0.055, half * 0.66)])
	line.append_array([Vector2(long * 0.42, half * 0.60), Vector2(long * 0.97, half * 1.05), Vector2(long, half * 1.05), Vector2(long, half * 0.92)])
	m.lathe(line, 30)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(long, half * 0.92), Vector2(long * 0.52, half * 0.44)], 30)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(long * 0.52, half * 0.44), Vector2(long * 0.48, 0.0)], 20)


## A short sleeve that sends everything forward, open in front with a ring of holes round the bore.
static func linear(m: PartMesh, barrel: float, half: float, long: float) -> void:
	_collar(m, barrel, half)
	m.paint = PartMesh.COAT
	m.lathe([Vector2(0.0, barrel), Vector2(0.0, half * 0.92), Vector2(long * 0.06, half), Vector2(long * 0.94, half), Vector2(long, half * 0.94), Vector2(long, half * 0.80), Vector2(long * 0.90, half * 0.78)], 30)
	m.paint = PartMesh.STIPPLE
	m.lathe([Vector2(long * 0.14, half), Vector2(long * 0.15, half + 0.0006), Vector2(long * 0.52, half + 0.0006), Vector2(long * 0.53, half)], 30)
	m.paint = PartMesh.SLATE
	var bore := maxf(barrel * 0.60, 0.0056)
	m.lathe([Vector2(long * 0.90, half * 0.78), Vector2(long * 0.90, bore * 1.20), Vector2(long * 0.97, bore * 1.10), Vector2(long * 0.97, bore)], 24)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(long * 0.97, bore), Vector2(long * 0.80, bore), Vector2(long * 0.80, 0.0)], 18)
	for i in 8:
		var turn := TAU * i / 8.0
		var r := (half * 0.78 + bore * 1.2) * 0.5
		m.place = Transform3D(Basis.IDENTITY, Vector3(long * 0.902, cos(turn) * r, sin(turn) * r))
		m.lathe([Vector2(0.0, (half * 0.78 - bore * 1.2) * 0.34), Vector2(0.0, 0.0)], 12)
	m.place = Transform3D.IDENTITY


## A knurled extension that narrows towards its mouth.
static func choke(m: PartMesh, barrel: float, half: float, long: float) -> void:
	m.paint = PartMesh.STEEL
	var wide := minf(barrel + 0.0030, half)
	m.lathe([Vector2(-0.0080, barrel - 0.0004), Vector2(-0.0080, wide), Vector2(long * 0.18, wide)], 28)
	m.paint = PartMesh.STIPPLE
	m.lathe([Vector2(long * 0.18, wide), Vector2(long * 0.20, wide + 0.0014), Vector2(long * 0.48, wide + 0.0014), Vector2(long * 0.50, wide)], 28)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(long * 0.50, wide), Vector2(long * 0.92, wide * 0.93), Vector2(long, wide * 0.88)], 28)
	m.paint = PartMesh.STEEL
	for i in 6:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 6.0), Vector3.ZERO)
		m.box(Vector3(long * 0.72, wide * 0.95, 0.0), Vector3(long * 0.26, 0.0012, 0.0036), 0.0004)
	m.place = Transform3D.IDENTITY
	_bore(m, long, wide * 0.88, barrel * 0.66)


## A crown of teeth that bites into a lock, with slots for the gas behind it.
static func breacher(m: PartMesh, barrel: float, half: float, long: float) -> void:
	_collar(m, barrel, half)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(0.0, barrel), Vector2(0.0, half * 0.90), Vector2(long * 0.05, half), Vector2(long * 0.80, half), Vector2(long * 0.80, half * 0.70), Vector2(long * 0.60, half * 0.66)], 30)
	m.paint = PartMesh.STEEL
	for i in 8:
		var turn := Basis(Vector3.RIGHT, TAU * i / 8.0)
		m.place = Transform3D(turn, Vector3(0.0, 0.0, 0.0))
		# A tooth: a wedge with its point to the front.
		var y := half * 0.985
		var low := half * 0.70
		m.plate(PackedVector2Array([Vector2(long * 0.78, low), Vector2(long * 0.78, y), Vector2(long * 0.90, y), Vector2(long, (y + low) * 0.5), Vector2(long * 0.90, low)]), half * 0.22, 0.0006)
	m.paint = PartMesh.DARK
	for i in 4:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * (i + 0.5) / 4.0), Vector3.ZERO)
		for x: float in [0.26, 0.46, 0.66]:
			m.box(Vector3(long * x, half * 0.995, 0.0), Vector3(long * 0.10, half * 0.04, half * 0.56), 0.0002)
	m.place = Transform3D.IDENTITY
	m.lathe([Vector2(long * 0.60, half * 0.66), Vector2(long * 0.58, 0.0)], 20)


# --- Grips ------------------------------------------------------------------
# The clamp is already there when these are called.

static func _oval(shape: Array) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	for s: Array in shape:
		rings.append(PartMesh.ring(s[0], -float(s[1]), s[1], s[2], float(s[2]) * 0.92, 5))
	return rings


static func stubby(m: PartMesh) -> void:
	m.paint = PartMesh.POLYMER
	m.loft(_oval([[-0.0050, 0.0200, 0.0130], [-0.0110, 0.0172, 0.0126], [-0.0160, 0.0152, 0.0126]]))
	m.paint = PartMesh.STIPPLE
	var body := []
	for i in 3:
		var y := -0.0160 - 0.0090 * i
		body.append_array([[y, 0.0148, 0.0128], [y - 0.0012, 0.0164, 0.0143], [y - 0.0060, 0.0164, 0.0143], [y - 0.0072, 0.0148, 0.0128]])
	m.loft(_oval(body))
	m.paint = PartMesh.POLYMER
	m.loft(_oval([[-0.0410, 0.0150, 0.0130], [-0.0450, 0.0170, 0.0150], [-0.0500, 0.0172, 0.0152], [-0.0530, 0.0150, 0.0130]]))
	m.paint = PartMesh.STEEL
	m.screw(Vector3(0.0, -0.0530, 0.0), Vector3.DOWN, 0.0050)


static func handstop(m: PartMesh) -> void:
	m.paint = PartMesh.POLYMER
	m.plate(PackedVector2Array([Vector2(-0.0300, -0.0040), Vector2(0.0300, -0.0040), Vector2(0.0300, -0.0090), Vector2(0.0140, -0.0120), Vector2(0.0040, -0.0190), Vector2(0.0000, -0.0300),
		Vector2(-0.0060, -0.0330), Vector2(-0.0130, -0.0310), Vector2(-0.0160, -0.0220), Vector2(-0.0220, -0.0120), Vector2(-0.0300, -0.0090)]), 0.0110, 0.0030)
	m.paint = PartMesh.STIPPLE
	m.plate(PackedVector2Array([Vector2(-0.0050, -0.0130), Vector2(0.0030, -0.0130), Vector2(-0.0030, -0.0270), Vector2(-0.0090, -0.0270), Vector2(-0.0120, -0.0190)]), 0.0117, 0.0006)


static func skeleton_grip(m: PartMesh) -> void:
	# A frame with two windows, so daylight shows through it.
	m.paint = PartMesh.COAT
	var half := 0.0090
	m.plate(PackedVector2Array([Vector2(-0.0330, -0.0040), Vector2(0.0360, -0.0040), Vector2(0.0360, -0.0110), Vector2(-0.0330, -0.0110)]), half, 0.0020)
	m.plate(PackedVector2Array([Vector2(0.0360, -0.0060), Vector2(0.0340, -0.0130), Vector2(-0.0040, -0.0640), Vector2(-0.0120, -0.0640), Vector2(-0.0100, -0.0580), Vector2(0.0240, -0.0090)]), half, 0.0020)
	m.plate(PackedVector2Array([Vector2(-0.0330, -0.0060), Vector2(-0.0240, -0.0060), Vector2(-0.0130, -0.0600), Vector2(-0.0060, -0.0660), Vector2(-0.0200, -0.0680), Vector2(-0.0220, -0.0640)]), half, 0.0020)
	m.plate(PackedVector2Array([Vector2(-0.0250, -0.0330), Vector2(0.0130, -0.0330), Vector2(0.0080, -0.0395), Vector2(-0.0230, -0.0395)]), half * 0.9, 0.0018)
	m.paint = PartMesh.STIPPLE
	for i in 4:
		var y := -0.0160 - i * 0.0125
		m.box(Vector3(-0.0305 + i * 0.0026, y, 0.0), Vector3(0.0040, 0.0070, half * 1.9), 0.0012)
	m.paint = PartMesh.STEEL
	for way: float in [-1.0, 1.0]:
		m.screw(Vector3(0.0255, -0.0105, half * way), Vector3(0.0, 0.0, way), 0.0026)
		m.screw(Vector3(-0.0135, -0.0630, half * way), Vector3(0.0, 0.0, way), 0.0026)


static func grip_pod(m: PartMesh) -> void:
	m.paint = PartMesh.POLYMER
	m.loft(_oval([[-0.0050, 0.0190, 0.0135], [-0.0130, 0.0165, 0.0135], [-0.0200, 0.0155, 0.0138]]))
	m.paint = PartMesh.STIPPLE
	m.loft(_oval([[-0.0200, 0.0155, 0.0138], [-0.0240, 0.0165, 0.0148], [-0.0620, 0.0165, 0.0148], [-0.0660, 0.0155, 0.0138]]))
	m.paint = PartMesh.POLYMER
	for i in 3:
		m.loft(_oval([[-0.0290 - i * 0.0120, 0.0172, 0.0155], [-0.0320 - i * 0.0120, 0.0172, 0.0155]]))
	m.loft(_oval([[-0.0650, 0.0165, 0.0150], [-0.0780, 0.0170, 0.0156], [-0.0800, 0.0150, 0.0136]]))
	# The feet are out a little at the bottom, as they stand when it is carried.
	for way: float in [-1.0, 1.0]:
		m.paint = PartMesh.STEEL
		rod(m, Vector3(0.0, -0.0760, 0.0060 * way), Vector3(0.0, -0.1020, 0.0210 * way), 0.0036)
		m.paint = PartMesh.RUBBER
		m.box(Vector3(0.0, -0.1040, 0.0220 * way), Vector3(0.0180, 0.0060, 0.0100), 0.0018)


# --- Lasers and lights ------------------------------------------------------

static func red_laser(m: PartMesh) -> void:
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(0.0320, 0.0070, 0.0220), 0.0012)
	m.screw(Vector3(0.0, -0.0030, -0.0109), Vector3.FORWARD, 0.0030)
	m.paint = PartMesh.SLATE
	m.box(Vector3(0.0, -0.0120, 0.0), Vector3(0.0480, 0.0140, 0.0200), 0.0026)
	m.paint = PartMesh.COAT
	m.box(Vector3(-0.0060, -0.0198, 0.0), Vector3(0.0260, 0.0032, 0.0130), 0.0010)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0125, 0.0))
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(0.0230, 0.0054), Vector2(0.0268, 0.0054), Vector2(0.0276, 0.0046), Vector2(0.0276, 0.0034), Vector2(0.0254, 0.0030)], 18)
	m.paint = PartMesh.RED
	m.lathe([Vector2(0.0254, 0.0030), Vector2(0.0254, 0.0)], 14)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0262, 0.0), Vector2(-0.0262, 0.0044), Vector2(-0.0238, 0.0052)], 14)
	m.place = Transform3D.IDENTITY


static func mini_light(m: PartMesh) -> void:
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(0.0280, 0.0070, 0.0220), 0.0012)
	m.screw(Vector3(0.0, -0.0030, -0.0109), Vector3.FORWARD, 0.0028)
	m.paint = PartMesh.POLYMER
	m.box(Vector3(-0.0030, -0.0130, 0.0), Vector3(0.0340, 0.0160, 0.0230), 0.0036)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0135, 0.0))
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(0.0120, 0.0080), Vector2(0.0130, 0.0108), Vector2(0.0250, 0.0116), Vector2(0.0262, 0.0104), Vector2(0.0262, 0.0092)], 24)
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(0.0262, 0.0092), Vector2(0.0210, 0.0060)], 20)
	m.paint = PartMesh.LAMP
	m.lathe([Vector2(0.0210, 0.0060), Vector2(0.0216, 0.0)], 16)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.RUBBER
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(-0.0215, -0.0130, 0.0062 * way), Vector3(0.0050, 0.0090, 0.0080), 0.0014)


static func search_light(m: PartMesh) -> void:
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(0.0480, 0.0070, 0.0240), 0.0012)
	m.box(Vector3(0.0, -0.0095, 0.0), Vector3(0.0340, 0.0100, 0.0150), 0.0018)
	for x: float in [-0.0150, 0.0150]:
		m.screw(Vector3(x, -0.0030, -0.0119), Vector3.FORWARD, 0.0028)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0270, 0.0))
	m.paint = PartMesh.STIPPLE
	m.lathe([Vector2(-0.0520, 0.0138), Vector2(0.0230, 0.0138)], 26)
	m.paint = PartMesh.SLATE
	for x: float in [-0.0120, 0.0120]:
		m.lathe([Vector2(x - 0.0045, 0.0136), Vector2(x - 0.0045, 0.0158), Vector2(x - 0.0034, 0.0168), Vector2(x + 0.0034, 0.0168), Vector2(x + 0.0045, 0.0158), Vector2(x + 0.0045, 0.0136)], 26)
	# A deep finned head.
	var line := [Vector2(0.0220, 0.0138)]
	for i in 5:
		var x := 0.0240 + i * 0.0050
		line.append_array([Vector2(x, 0.0150), Vector2(x + 0.0006, 0.0184), Vector2(x + 0.0024, 0.0184), Vector2(x + 0.0030, 0.0150)])
	line.append_array([Vector2(0.0500, 0.0170), Vector2(0.0580, 0.0220), Vector2(0.0740, 0.0220), Vector2(0.0756, 0.0206), Vector2(0.0756, 0.0190)])
	m.lathe(line, 30)
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(0.0756, 0.0190), Vector2(0.0600, 0.0110)], 26)
	m.paint = PartMesh.LAMP
	m.lathe([Vector2(0.0600, 0.0110), Vector2(0.0610, 0.0)], 20)
	m.paint = PartMesh.COAT
	m.lathe([Vector2(-0.0620, 0.0110), Vector2(-0.0600, 0.0150), Vector2(-0.0520, 0.0150), Vector2(-0.0510, 0.0138)], 26)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0660, 0.0), Vector2(-0.0660, 0.0072), Vector2(-0.0640, 0.0096), Vector2(-0.0620, 0.0110)], 20)
	m.place = Transform3D.IDENTITY


# --- Stocks -----------------------------------------------------------------
# Each takes the row of the socket table: front, axis, back, top, low, half, block.

## What closes the back of the receiver where the stock came off.
static func block(m: PartMesh, spot: Array) -> void:
	if spot.size() <= 6:
		return
	var front := float(spot[0])
	var axis := float(spot[1])
	var half := float(spot[5])
	var high := float(spot[6])
	m.paint = PartMesh.COAT
	m.box(Vector3(front - 0.0170, axis, 0.0), Vector3(0.0340, high * 2.0, half * 2.0 + 0.0030), 0.0030)
	for way: float in [-1.0, 1.0]:
		for up: float in [-0.45, 0.45]:
			m.screw(Vector3(front - 0.0170, axis + high * up, (half + 0.0015) * way), Vector3(0.0, 0.0, way), 0.0040)


static func _butt(m: PartMesh, spot: Array, half: float) -> void:
	var back := float(spot[2])
	var top := float(spot[3])
	var low := float(spot[4])
	m.paint = PartMesh.RUBBER
	m.plate(PackedVector2Array([Vector2(back + 0.0125, top + 0.0040), Vector2(back + 0.0030, top + 0.0030), Vector2(back, top - 0.0060), Vector2(back + 0.0022, (top + low) * 0.5), Vector2(back, low + 0.0080), Vector2(back + 0.0040, low - 0.0030), Vector2(back + 0.0125, low - 0.0040)]), half, 0.0028)


static func light_stock(m: PartMesh, spot: Array) -> void:
	block(m, spot)
	var front := float(spot[0])
	var axis := float(spot[1])
	var back := float(spot[2])
	var top := float(spot[3])
	var low := float(spot[4])
	var half := float(spot[5]) * 0.72
	m.paint = PartMesh.STEEL
	rod(m, Vector3(front, axis, 0.0), Vector3(back + 0.0500, axis, 0.0), 0.0126, 22)
	m.paint = PartMesh.COAT
	# A sleeve on the tube, a straight back, and one thin strut with daylight above it.
	var nose := back + (front - back) * 0.55
	m.plate(PackedVector2Array([Vector2(back + 0.0110, top), Vector2(nose, axis + 0.0165), Vector2(nose + 0.0060, axis + 0.0100), Vector2(nose + 0.0060, axis - 0.0120), Vector2(nose, axis - 0.0170), Vector2(back + 0.0110, axis - 0.0190)]), half + 0.0030, 0.0030)
	m.plate(PackedVector2Array([Vector2(back + 0.0110, axis), Vector2(back + 0.0250, axis), Vector2(back + 0.0230, low + 0.0040), Vector2(back + 0.0110, low)]), half, 0.0024)
	m.plate(PackedVector2Array([Vector2(back + 0.0180, low + 0.0020), Vector2(back + 0.0300, low + 0.0040), Vector2(nose, axis - 0.0230), Vector2(nose, axis - 0.0130), Vector2(nose - 0.0120, axis - 0.0150), Vector2(back + 0.0210, low + 0.0160)]), half * 0.80, 0.0018)
	_butt(m, spot, half + 0.0016)


static func marksman_stock(m: PartMesh, spot: Array) -> void:
	block(m, spot)
	var front := float(spot[0])
	var axis := float(spot[1])
	var back := float(spot[2])
	var top := float(spot[3])
	var low := float(spot[4])
	var half := float(spot[5])
	m.paint = PartMesh.STEEL
	rod(m, Vector3(front, axis, 0.0), Vector3(back + 0.0500, axis, 0.0), 0.0132, 22)
	m.paint = PartMesh.POLYMER
	# One solid body, cut away underneath for the other hand.
	m.plate(PackedVector2Array([Vector2(back + 0.0180, top - 0.0040), Vector2(front - 0.0480, axis + 0.0180), Vector2(front - 0.0400, axis + 0.0100), Vector2(front - 0.0400, axis - 0.0140), Vector2(front - 0.0560, axis - 0.0240),
		Vector2(back + 0.0950, axis - 0.0300), Vector2(back + 0.0740, low + 0.0180), Vector2(back + 0.0560, low + 0.0020), Vector2(back + 0.0180, low)]), half + 0.0010, 0.0040)
	# The cheek piece stands on two posts, and a wheel sets its height.
	var mid := (back + front) * 0.5 - 0.0040
	var along := minf(0.0520, (front - back) * 0.24)
	var roof := lerpf(top, axis + 0.018, 0.45)
	m.paint = PartMesh.STEEL
	for x: float in [-along * 0.6, along * 0.6]:
		rod(m, Vector3(mid + x, roof - 0.0100, 0.0), Vector3(mid + x, roof + 0.0120, 0.0), 0.0036)
	m.paint = PartMesh.STIPPLE
	m.plate(PackedVector2Array([Vector2(mid - along, roof + 0.0070), Vector2(mid - along * 0.94, roof + 0.0170), Vector2(mid + along * 0.90, roof + 0.0150), Vector2(mid + along, roof + 0.0060)]), half + 0.0030, 0.0040)
	m.paint = PartMesh.SLATE
	m.box(Vector3(back + 0.0160, (top + low) * 0.5, 0.0), Vector3(0.0060, (top - low) * 0.86, half * 1.7), 0.0014)
	for way: float in [-1.0, 1.0]:
		m.screw(Vector3(mid, roof - 0.0120, (half + 0.0010) * way), Vector3(0.0, 0.0, way), 0.0070)
		m.screw(Vector3(back + 0.0400, lerpf(low, axis, 0.35), (half + 0.0010) * way), Vector3(0.0, 0.0, way), 0.0050)
	_butt(m, spot, half + 0.0026)


static func wire_stock(m: PartMesh, spot: Array) -> void:
	block(m, spot)
	var front := float(spot[0])
	var axis := float(spot[1])
	var back := float(spot[2])
	var top := minf(float(spot[3]), axis + 0.0240)
	var low := float(spot[4])
	var half := float(spot[5]) * 0.80
	m.paint = PartMesh.COAT
	m.box(Vector3(front - 0.0100, axis, 0.0), Vector3(0.0220, 0.0300, half * 2.0 + 0.0060), 0.0030)
	m.paint = PartMesh.STEEL
	for way: float in [-1.0, 1.0]:
		var z := half * way
		bent(m, [Vector3(front - 0.0120, axis, z), Vector3(back + 0.0300, axis + 0.0020, z), Vector3(back + 0.0080, top, z), Vector3(back + 0.0060, low, z)], 0.0034)
	rod(m, Vector3(back + 0.0060, low, -half), Vector3(back + 0.0060, low, half), 0.0034)
	rod(m, Vector3(back + 0.0080, top, -half), Vector3(back + 0.0080, top, half), 0.0034)
	m.paint = PartMesh.RUBBER
	m.box(Vector3(back + 0.0050, (top + low) * 0.5, 0.0), Vector3(0.0100, (top - low) * 0.66, half * 2.0 + 0.0090), 0.0030)


static func end_cap(m: PartMesh, spot: Array) -> void:
	block(m, spot)
	var front := float(spot[0])
	var axis := float(spot[1])
	m.paint = PartMesh.STEEL
	m.place = Transform3D(Basis.IDENTITY, Vector3(front, axis, 0.0))
	m.lathe([Vector2(-0.0420, 0.0), Vector2(-0.0420, 0.0110), Vector2(-0.0400, 0.0132), Vector2(0.0, 0.0132)], 24)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0460, 0.0), Vector2(-0.0460, 0.0100), Vector2(-0.0440, 0.0140), Vector2(-0.0340, 0.0146), Vector2(-0.0330, 0.0132)], 24)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.STEEL
	var ring := []
	for i in 9:
		var turn := PI * i / 8.0
		ring.append(Vector3(front - 0.0240 + cos(turn) * 0.0080, axis - 0.0120 - sin(turn) * 0.0140, 0.0))
	bent(m, ring, 0.0016)


# --- Sights -----------------------------------------------------------------

## The smallest dot: a low frame round its glass, on a plate.
static func micro(m: PartMesh) -> void:
	m.paint = PartMesh.COAT
	m.box(Vector3(0.0, 0.0024, 0.0), Vector3(0.0400, 0.0060, 0.0250), 0.0014)
	m.box(Vector3(-0.0030, 0.0095, 0.0), Vector3(0.0330, 0.0095, 0.0230), 0.0020)
	# The frame leans back from the glass on both sides, and is thin on top.
	for way: float in [-1.0, 1.0]:
		m.plate(PackedVector2Array([Vector2(-0.0080, 0.0120), Vector2(0.0110, 0.0120), Vector2(0.0110, 0.0350), Vector2(0.0030, 0.0350)]), 0.0011, 0.0005, 0.0112 * way)
	m.box(Vector3(0.0070, 0.0350, 0.0), Vector3(0.0080, 0.0022, 0.0246), 0.0008)
	m.paint = PartMesh.SLATE
	m.screw(Vector3(0.0040, 0.0090, 0.0115), Vector3.BACK, 0.0044)
	m.box(Vector3(-0.0100, 0.0150, 0.0), Vector3(0.0130, 0.0020, 0.0160), 0.0006)
	m.paint = PartMesh.RUBBER
	m.box(Vector3(-0.0030, 0.0095, -0.0120), Vector3(0.0120, 0.0050, 0.0020), 0.0006)


## A short square scope on one wide mount.
static func prism(m: PartMesh) -> void:
	const AXIS := 0.0300
	m.paint = PartMesh.COAT
	m.box(Vector3(0.0, 0.0024, 0.0), Vector3(0.0560, 0.0070, 0.0280), 0.0014)
	m.box(Vector3(0.0, 0.0110, 0.0), Vector3(0.0400, 0.0140, 0.0170), 0.0020)
	m.box(Vector3(0.0010, AXIS, 0.0), Vector3(0.0620, 0.0310, 0.0310), 0.0060)
	m.paint = PartMesh.SLATE
	m.box(Vector3(-0.0020, AXIS + 0.0170, 0.0), Vector3(0.0220, 0.0060, 0.0200), 0.0016)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, AXIS, 0.0))
	m.lathe([Vector2(0.0300, 0.0140), Vector2(0.0330, 0.0170), Vector2(0.0450, 0.0170), Vector2(0.0462, 0.0158), Vector2(0.0462, 0.0140), Vector2(0.0400, 0.0134)], 28)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0430, 0.0120), Vector2(-0.0462, 0.0126)], 28)
	m.lathe([Vector2(-0.0462, 0.0126), Vector2(-0.0462, 0.0150), Vector2(-0.0440, 0.0160), Vector2(-0.0290, 0.0150)], 28)
	m.paint = PartMesh.LENS
	m.lathe([Vector2(0.0400, 0.0134), Vector2(0.0408, 0.0)], 24)
	m.lathe([Vector2(-0.0434, 0.0), Vector2(-0.0430, 0.0120)], 24)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.STEEL
	rod(m, Vector3(-0.0020, AXIS, 0.0150), Vector3(-0.0020, AXIS, 0.0215), 0.0078, 18)
	rod(m, Vector3(0.0, 0.0030, 0.0130), Vector3(0.0, 0.0030, 0.0200), 0.0056, 14)


## A long plain tube in two rings, with a lever that turns its zoom.
static func lpvo(m: PartMesh) -> void:
	const AXIS := 0.0330
	m.paint = PartMesh.COAT
	m.box(Vector3(0.0, 0.0024, 0.0), Vector3(0.0880, 0.0070, 0.0270), 0.0014)
	for x: float in [-0.0320, 0.0320]:
		m.box(Vector3(x, 0.0130, 0.0), Vector3(0.0170, 0.0190, 0.0180), 0.0020)
		m.box(Vector3(x, AXIS, 0.0), Vector3(0.0150, 0.0350, 0.0350), 0.0070)
		for way: float in [-1.0, 1.0]:
			m.screw(Vector3(x, AXIS + 0.0080, 0.0175 * way), Vector3(0.0, 0.0, way), 0.0022)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, AXIS, 0.0))
	m.lathe([Vector2(-0.0560, 0.0140), Vector2(0.0780, 0.0140), Vector2(0.0860, 0.0156), Vector2(0.1080, 0.0156), Vector2(0.1100, 0.0144), Vector2(0.1100, 0.0128), Vector2(0.1000, 0.0124)], 30)
	m.lathe([Vector2(-0.1000, 0.0140), Vector2(-0.1050, 0.0150), Vector2(-0.1050, 0.0182), Vector2(-0.1030, 0.0192), Vector2(-0.0800, 0.0192), Vector2(-0.0760, 0.0180), Vector2(-0.0620, 0.0172), Vector2(-0.0560, 0.0140)], 30)
	m.paint = PartMesh.STIPPLE
	m.lathe([Vector2(-0.0760, 0.0182), Vector2(-0.0750, 0.0198), Vector2(-0.0650, 0.0198), Vector2(-0.0640, 0.0174)], 30)
	m.paint = PartMesh.LENS
	m.lathe([Vector2(0.1000, 0.0124), Vector2(0.1010, 0.0)], 24)
	m.lathe([Vector2(-0.1006, 0.0), Vector2(-0.1000, 0.0140)], 24)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.SLATE
	m.box(Vector3(0.0, AXIS, 0.0), Vector3(0.0260, 0.0310, 0.0310), 0.0060)
	rod(m, Vector3(0.0, AXIS + 0.0140, 0.0), Vector3(0.0, AXIS + 0.0270, 0.0), 0.0098, 20)
	rod(m, Vector3(0.0, AXIS, 0.0140), Vector3(0.0, AXIS, 0.0260), 0.0098, 20)
	m.paint = PartMesh.STEEL
	rod(m, Vector3(-0.0700, AXIS + 0.0130, 0.0130), Vector3(-0.0700, AXIS + 0.0230, 0.0230), 0.0030, 10)
