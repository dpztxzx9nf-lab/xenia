extends RefCounted

## The crossbow and the flamethrower, life size, in weapon space: X along the barrel, Y up, +Z the
## right side, and the origin in the grip. Their moving pieces are separate meshes.

const Kit := preload("res://scripts/forge_kit.gd")

# The revolver is modelled elsewhere, about these: its bore, its cylinder's axis, and the pin the
# cylinder swings out on.
const BORE := 0.0800
const DRUM := 0.0675
const CRANE := Vector2(0.0470, -0.0085)
const HAMMER_PIN := Vector2(-0.0030, 0.0600)
const TRIGGER_PIN := Vector2(0.0400, 0.0400)

# The crossbow's bolt lies along this height. The right limb turns about its root.
const GROOVE := 0.0950
const LIMB_ROOT := Vector3(0.4520, 0.0850, 0.0330)
const LIMB_TIP := Vector3(-0.0800, 0.0060, 0.2350)
const NOCK := 0.0620

const BRIGHT := Color(0.290, 0.300, 0.325, 1.5 / 16.0)
const FOREST := Color(0.165, 0.315, 0.070, 0.5 / 16.0)
# The flamethrower's bottle hangs from this valve, and leans forward.
const VALVE := Vector3(0.2350, 0.0480, 0.0)
const HANGS := Vector3(0.2588, -0.9659, 0.0)
const BOTTLE_GREEN := Color(0.020, 0.190, 0.060, 1.5 / 16.0)
const SHELL_WHITE := Color(0.515, 0.512, 0.500, 0.5 / 16.0)  # The shader takes anything paler for bare metal.
const BRASS := Color(0.470, 0.330, 0.100, 1.5 / 16.0)
const SWITCH := Color(0.475, 0.120, 0.010, 0.5 / 16.0)

const CARBON := Color(0.140, 0.144, 0.155, 1.5 / 16.0)


# --- Crossbow ---------------------------------------------------------------

static func crossbow(m: Kit) -> void:
	# The rail, with a groove for the bolt between two bright lips.
	m.paint = CARBON
	m.box(Vector3(0.2550, 0.0830, 0.0), Vector3(0.4300, 0.0150, 0.0280), 0.0016)
	m.paint = BRIGHT
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.2650, 0.0916, 0.0078 * side), Vector3(0.4080, 0.0044, 0.0080), 0.0008)
	m.ink("black")
	m.box(Vector3(0.2650, 0.0904, 0.0), Vector3(0.4060, 0.0012, 0.0080), 0.0002)
	# Fore-end with three vents a side.
	m.paint = FOREST
	m.bar([[0.1180, 0.0640, 0.0160, 0.0165], [0.1300, 0.0620, 0.0180, 0.0185], [0.3700, 0.0620, 0.0180, 0.0185], [0.4060, 0.0660, 0.0140, 0.0170], [0.4120, 0.0680, 0.0110, 0.0140]], 20, 5.0)
	# A palm shelf under it, and a band where it meets the riser.
	m.plate(PackedVector2Array([Vector2(0.1500, 0.0480), Vector2(0.3560, 0.0480), Vector2(0.3480, 0.0400), Vector2(0.3300, 0.0375), Vector2(0.1760, 0.0375), Vector2(0.1580, 0.0400)]), 0.0125, 0.0034)
	m.paint = CARBON
	m.bar([[0.3920, 0.0640, 0.0168, 0.0186], [0.3940, 0.0640, 0.0182, 0.0198], [0.4010, 0.0648, 0.0176, 0.0194], [0.4030, 0.0650, 0.0160, 0.0180]], 20, 5.0)
	m.ink("black")
	for i in 3:
		m.box(Vector3(0.1720 + 0.0420 * i, 0.0580, 0.0), Vector3(0.0280, 0.0070, 0.0374), 0.0014)
	# Receiver and trigger box.
	m.paint = CARBON
	m.plate(PackedVector2Array([Vector2(0.1400, 0.0900), Vector2(0.0520, 0.0900), Vector2(0.0480, 0.1010), Vector2(-0.0540, 0.1010), Vector2(-0.0700, 0.0920), Vector2(-0.0740, 0.0600), Vector2(-0.0500, 0.0470), Vector2(0.0800, 0.0430), Vector2(0.1220, 0.0460), Vector2(0.1400, 0.0560)]), 0.0190, 0.0030)
	m.plate(PackedVector2Array([Vector2(0.1220, 0.0830), Vector2(0.0500, 0.0830), Vector2(0.0400, 0.0730), Vector2(0.0460, 0.0590), Vector2(0.1120, 0.0560), Vector2(0.1260, 0.0640)]), 0.0202, 0.0012)
	for at: Vector2 in [Vector2(-0.0460, 0.0640), Vector2(0.0340, 0.0560), Vector2(0.1180, 0.0720)]:
		m.screw(Vector3(at.x, at.y, 0.0188), Vector3.BACK, 0.0034)
		m.screw(Vector3(at.x, at.y, -0.0188), Vector3.FORWARD, 0.0034)
	m.ink("steel")
	m.box(Vector3(0.0420, 0.0935, 0.0), Vector3(0.0220, 0.0100, 0.0220), 0.0020)  # the latch
	m.ink("red")
	m.box(Vector3(-0.0180, 0.0780, 0.0), Vector3(0.0120, 0.0060, 0.0410), 0.0014)  # the safety
	# A bridge that carries the sights over the string without getting in its way.
	m.paint = CARBON
	m.plate(PackedVector2Array([Vector2(-0.0560, 0.0980), Vector2(0.0440, 0.0980), Vector2(0.0560, 0.1140), Vector2(0.0920, 0.1260), Vector2(0.0920, 0.1345), Vector2(-0.0620, 0.1345)]), 0.0100, 0.0016)
	m.ink("black")
	m.plate(PackedVector2Array([Vector2(-0.0380, 0.1070), Vector2(0.0240, 0.1070), Vector2(0.0340, 0.1240), Vector2(-0.0440, 0.1240)]), 0.0103, 0.0006)
	m.paint = CARBON
	m.rail(-0.0640, 0.0960, 0.1400)
	m.ink("steel")
	m.bar([[0.0480, 0.1080, 0.0010, 0.0040], [0.0760, 0.1060, 0.0010, 0.0040], [0.1080, 0.0998, 0.0010, 0.0036], [0.1160, 0.1010, 0.0010, 0.0030]], 8, 3.0)
	# Peep and post.
	m.paint = CARBON
	m.box(Vector3(-0.0460, 0.1440, 0.0), Vector3(0.0170, 0.0100, 0.0220), 0.0014)
	m.box(Vector3(-0.0460, 0.1520, 0.0), Vector3(0.0070, 0.0090, 0.0120), 0.0012)
	m.place = Transform3D(Basis.IDENTITY, Vector3(-0.0460, 0.1640, 0.0))
	m.lathe([Vector2(-0.0030, 0.0036), Vector2(-0.0030, 0.0070), Vector2(-0.0016, 0.0082), Vector2(0.0016, 0.0082), Vector2(0.0030, 0.0070), Vector2(0.0030, 0.0036), Vector2(-0.0030, 0.0036)], 24)
	m.place = Transform3D.IDENTITY
	m.box(Vector3(0.4560, 0.1240, 0.0), Vector3(0.0100, 0.0440, 0.0100), 0.0014)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.4560, 0.1580, 0.0092 * side), Vector3(0.0080, 0.0260, 0.0026), 0.0009)
	m.box(Vector3(0.4560, 0.1460, 0.0), Vector3(0.0080, 0.0050, 0.0200), 0.0009)
	m.paint = Kit.GREEN
	m.box(Vector3(0.4560, 0.1555, 0.0), Vector3(0.0040, 0.0170, 0.0024), 0.0004)
	# The riser holds both limbs, and the stirrup hangs in front of it.
	m.paint = CARBON
	m.plate(PackedVector2Array([Vector2(0.4200, 0.0600), Vector2(0.4700, 0.0600), Vector2(0.4780, 0.0700), Vector2(0.4780, 0.0890), Vector2(0.4200, 0.0890)]), 0.0220, 0.0026)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.4520, 0.0850, 0.0300 * side), Vector3(0.0360, 0.0340, 0.0240), 0.0060)
		m.box(Vector3(0.4560, 0.1000, 0.0140 * side), Vector3(0.0180, 0.0080, 0.0120), 0.0014)
		m.ink("steel")
		for x: float in [0.4440, 0.4600]:
			m.screw(Vector3(x, 0.1018, 0.0310 * side), Vector3.UP, 0.0034)
		m.paint = CARBON
	m.box(Vector3(0.4560, 0.1060, 0.0), Vector3(0.0180, 0.0080, 0.0360), 0.0014)
	m.ink("dark_steel")
	m.place = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0.0, 0.0720, 0.0))
	m.bar(Kit.eased([[0.4700, -0.0240, 0.0046, 0.0046], [0.5000, -0.0460, 0.0046, 0.0046], [0.5480, -0.0500, 0.0046, 0.0046], [0.5800, -0.0380, 0.0046, 0.0052], [0.5880, 0.0000, 0.0046, 0.0058], [0.5800, 0.0380, 0.0046, 0.0052], [0.5480, 0.0500, 0.0046, 0.0046], [0.5000, 0.0460, 0.0046, 0.0046], [0.4700, 0.0240, 0.0046, 0.0046]], 5), 10)
	m.place = Transform3D.IDENTITY
	# Pistol grip and guard.
	m.paint = FOREST
	m.bar(Kit.eased([[0.0060, 0.0520, 0.0210, 0.0150], [0.0010, 0.0260, 0.0178, 0.0142], [-0.0060, 0.0000, 0.0172, 0.0150], [-0.0160, -0.0280, 0.0178, 0.0152], [-0.0270, -0.0520, 0.0196, 0.0150], [-0.0290, -0.0560, 0.0170, 0.0130]], 4), 20, 2.7)
	m.paint = CARBON
	m.bar(Kit.eased([[0.0820, 0.0450, 0.0026, 0.0054], [0.0820, 0.0280, 0.0022, 0.0056], [0.0700, 0.0140, 0.0022, 0.0058], [0.0420, 0.0100, 0.0022, 0.0058], [0.0120, 0.0110, 0.0022, 0.0056]], 4), 10, 3.0)
	m.ink("steel")
	m.bar(Kit.eased([[0.0490, 0.0460, 0.0044, 0.0036], [0.0460, 0.0360, 0.0034, 0.0038], [0.0455, 0.0270, 0.0025, 0.0040], [0.0490, 0.0200, 0.0016, 0.0036]], 4), 10, 3.0)
	# An open stock: cheek beam, lower strut and a tall butt.
	m.paint = FOREST
	m.bar(Kit.eased([[-0.0560, 0.0760, 0.0180, 0.0170], [-0.1100, 0.0780, 0.0170, 0.0165], [-0.1800, 0.0790, 0.0190, 0.0180], [-0.2500, 0.0740, 0.0200, 0.0175], [-0.2960, 0.0690, 0.0190, 0.0165]], 4), 20, 3.4)
	m.bar(Kit.eased([[-0.0560, 0.0580, 0.0130, 0.0140], [-0.1200, 0.0400, 0.0105, 0.0120], [-0.2000, 0.0060, 0.0110, 0.0120], [-0.2920, -0.0260, 0.0140, 0.0150]], 4), 20, 3.4)
	m.plate(PackedVector2Array([Vector2(-0.2620, 0.0880), Vector2(-0.3000, 0.0880), Vector2(-0.3040, 0.0820), Vector2(-0.3040, -0.0380), Vector2(-0.3000, -0.0440), Vector2(-0.2740, -0.0380), Vector2(-0.2680, 0.0000), Vector2(-0.2620, 0.0480)]), 0.0165, 0.0036)
	m.paint = Color(0.430, 0.095, 0.045, 5.5 / 16.0)
	m.plate(PackedVector2Array([Vector2(-0.3030, 0.0870), Vector2(-0.3140, 0.0840), Vector2(-0.3110, 0.0220), Vector2(-0.3160, -0.0420), Vector2(-0.3030, -0.0430)]), 0.0172, 0.0030)


## One composite limb about its own root, relaxed. `side` is which way it reaches.
static func limb(m: Kit, side: float) -> void:
	m.place = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK * side, Vector3.DOWN), Vector3.ZERO)
	m.paint = CARBON
	# Two layers, so the curve reads from the front as well as from above.
	m.bar(Kit.eased([[0.0060, -0.0060, 0.0050, 0.0125], [0.0060, 0.0300, 0.0050, 0.0125], [-0.0020, 0.0900, 0.0044, 0.0115], [-0.0200, 0.1500, 0.0038, 0.0100], [-0.0480, 0.2000, 0.0032, 0.0085], [-0.0800, 0.2350, 0.0026, 0.0070]], 4), 12, 5.0)
	m.ink("red")
	m.bar(Kit.eased([[0.0110, 0.0100, 0.0018, 0.0075], [0.0095, 0.0400, 0.0018, 0.0075], [0.0010, 0.0920, 0.0018, 0.0070], [-0.0150, 0.1460, 0.0016, 0.0060], [-0.0320, 0.1800, 0.0012, 0.0050]], 4), 10, 5.0)
	# The cam at the tip, turning about a pin.
	m.place = Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(LIMB_TIP.x, 0.0, LIMB_TIP.z * side))
	m.ink("dark_steel")
	m.lathe([Vector2(-0.0080, 0.0), Vector2(-0.0080, 0.0130), Vector2(-0.0066, 0.0150), Vector2(-0.0040, 0.0150), Vector2(-0.0020, 0.0120), Vector2(0.0020, 0.0120), Vector2(0.0040, 0.0150), Vector2(0.0066, 0.0150), Vector2(0.0080, 0.0130), Vector2(0.0080, 0.0)], 24)
	m.ink("edge")
	m.lathe([Vector2(-0.0100, 0.0), Vector2(-0.0100, 0.0038), Vector2(0.0100, 0.0038), Vector2(0.0100, 0.0)], 12)
	m.place = Transform3D.IDENTITY


## A metre of string along X, stretched to fit wherever it goes.
static func cord(m: Kit) -> void:
	m.ink("orange")
	m.lathe([Vector2(0.0, 0.0017), Vector2(1.0, 0.0017)], 8)


## A loaded bolt, lying in the groove with its nock on the cocked string.
static func bolt(m: Kit) -> void:
	m.place = Transform3D(Basis.IDENTITY, Vector3(NOCK, GROOVE, 0.0))
	m.ink("black")
	m.lathe([Vector2(0.0140, 0.0042), Vector2(0.3700, 0.0042)], 12)
	m.ink("orange")
	m.lathe([Vector2(0.0, 0.0), Vector2(0.0, 0.0036), Vector2(0.0020, 0.0046), Vector2(0.0140, 0.0046), Vector2(0.0140, 0.0042)], 12)
	m.lathe([Vector2(0.0920, 0.0043), Vector2(0.0920, 0.0046), Vector2(0.1000, 0.0046), Vector2(0.1000, 0.0043)], 12)
	var turned := m.place
	for i in 3:
		m.place = turned * Transform3D(Basis(Vector3.RIGHT, TAU * i / 3.0), Vector3.ZERO)
		m.ink("orange" if i == 0 else "white")
		m.plate(PackedVector2Array([Vector2(0.0200, 0.0030), Vector2(0.0230, 0.0155), Vector2(0.0360, 0.0150), Vector2(0.0820, 0.0050), Vector2(0.0860, 0.0030)]), 0.0007, 0.0002)
	m.place = turned
	m.ink("steel")
	m.lathe([Vector2(0.3680, 0.0042), Vector2(0.3690, 0.0050), Vector2(0.3860, 0.0050), Vector2(0.3900, 0.0040)], 12)
	m.ink("edge")
	for i in 3:
		m.place = turned * Transform3D(Basis(Vector3.RIGHT, TAU * i / 3.0 + PI), Vector3.ZERO)
		m.plate(PackedVector2Array([Vector2(0.3860, 0.0020), Vector2(0.3860, 0.0120), Vector2(0.3910, 0.0120), Vector2(0.4180, 0.0006), Vector2(0.4180, 0.0)]), 0.0009, 0.0005)
	m.place = Transform3D.IDENTITY


# --- Flamethrower -----------------------------------------------------------

## A roofer's gas torch in a white carbine shell.
static func flamethrower(m: Kit) -> void:
	# The shell: slab sided, cut on the slant, with a black core showing through.
	m.ink("black")
	m.plate(PackedVector2Array([Vector2(-0.0560, 0.0420), Vector2(-0.0560, 0.1220), Vector2(0.4040, 0.1220), Vector2(0.4040, 0.0560), Vector2(0.2900, 0.0420)]), 0.0190, 0.0030)
	m.paint = SHELL_WHITE
	m.plate(PackedVector2Array([Vector2(-0.0620, 0.0480), Vector2(-0.0620, 0.1180), Vector2(-0.0480, 0.1300), Vector2(0.1340, 0.1300), Vector2(0.1660, 0.0920), Vector2(0.1500, 0.0480), Vector2(0.1180, 0.0360), Vector2(-0.0300, 0.0360)]), 0.0265, 0.0050)
	m.plate(PackedVector2Array([Vector2(0.1480, 0.1300), Vector2(0.1800, 0.0920), Vector2(0.1900, 0.0920), Vector2(0.2100, 0.1080), Vector2(0.3960, 0.1080), Vector2(0.4120, 0.1160), Vector2(0.4120, 0.1240), Vector2(0.4040, 0.1300)]), 0.0250, 0.0040)
	m.plate(PackedVector2Array([Vector2(0.1660, 0.0500), Vector2(0.1820, 0.0800), Vector2(0.1960, 0.0800), Vector2(0.2120, 0.0720), Vector2(0.3940, 0.0720), Vector2(0.4120, 0.0640), Vector2(0.3980, 0.0500), Vector2(0.2900, 0.0380), Vector2(0.1780, 0.0380)]), 0.0250, 0.0040)
	# Ribs between the two halves of the fore-end, and the heat of the pipe behind them.
	m.ink("dark_steel")
	m.box(Vector3(0.3040, 0.0900, 0.0), Vector3(0.1900, 0.0200, 0.0410), 0.0020)
	m.paint = SHELL_WHITE
	for i in 5:
		m.plate(PackedVector2Array([Vector2(0.2280 + 0.0360 * i, 0.0700), Vector2(0.2360 + 0.0360 * i, 0.0700), Vector2(0.2460 + 0.0360 * i, 0.1100), Vector2(0.2380 + 0.0360 * i, 0.1100)]), 0.0240, 0.0012)
	# A dark panel with its screws, and the gas switch.
	m.ink("rubber")
	m.plate(PackedVector2Array([Vector2(-0.0420, 0.0620), Vector2(-0.0300, 0.0520), Vector2(0.0860, 0.0520), Vector2(0.1020, 0.0680), Vector2(0.0920, 0.0760), Vector2(-0.0420, 0.0760)]), 0.0275, 0.0010)
	for at: Vector2 in [Vector2(-0.0440, 0.1160), Vector2(0.1220, 0.1160), Vector2(0.1300, 0.0600), Vector2(0.3860, 0.1200), Vector2(0.3860, 0.0580)]:
		for side: float in [-1.0, 1.0]:
			m.screw(Vector3(at.x, at.y, (0.0265 if at.x < 0.2 else 0.0250) * side), Vector3(0, 0, side), 0.0034)
	m.paint = SWITCH
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.0560, 0.0960, 0.0278 * side), Vector3(0.0220, 0.0080, 0.0050), 0.0012)
	# The rail on top, with a plain notch and post.
	m.ink("black")
	m.rail(-0.0400, 0.3900, 0.1390)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(-0.0180, 0.1500, 0.0068 * side), Vector3(0.0120, 0.0190, 0.0070), 0.0010)
	m.box(Vector3(-0.0180, 0.1430, 0.0), Vector3(0.0160, 0.0080, 0.0220), 0.0010)
	m.box(Vector3(0.3700, 0.1430, 0.0), Vector3(0.0160, 0.0080, 0.0160), 0.0010)
	m.box(Vector3(0.3700, 0.1520, 0.0), Vector3(0.0050, 0.0160, 0.0030), 0.0006)
	# Grip, guard and trigger.
	m.ink("rubber")
	m.bar(Kit.eased([[0.0060, 0.0420, 0.0230, 0.0150], [-0.0020, 0.0100, 0.0200, 0.0160], [-0.0130, -0.0300, 0.0205, 0.0165], [-0.0250, -0.0680, 0.0215, 0.0165], [-0.0290, -0.0800, 0.0200, 0.0150]], 4), 20, 3.0)
	m.ink("black")
	m.bar(Kit.eased([[0.0880, 0.0390, 0.0030, 0.0070], [0.0860, 0.0100, 0.0028, 0.0070], [0.0700, -0.0040, 0.0026, 0.0070], [0.0420, -0.0060, 0.0026, 0.0070], [0.0140, -0.0030, 0.0030, 0.0070]], 4), 10, 3.0)
	m.paint = SWITCH
	m.bar(Kit.eased([[0.0520, 0.0400, 0.0050, 0.0040], [0.0480, 0.0240, 0.0040, 0.0040], [0.0530, 0.0060, 0.0030, 0.0040]], 4), 10, 3.0)
	# Buffer tube and a skeleton stock in the same white.
	m.ink("dark_steel")
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0900, 0.0))
	m.lathe([Vector2(-0.3000, 0.0), Vector2(-0.3000, 0.0145), Vector2(-0.0900, 0.0145), Vector2(-0.0900, 0.0190), Vector2(-0.0560, 0.0190), Vector2(-0.0560, 0.0)], 28)
	m.place = Transform3D.IDENTITY
	m.paint = SHELL_WHITE
	m.plate(PackedVector2Array([Vector2(-0.2960, 0.1120), Vector2(-0.1500, 0.1120), Vector2(-0.1380, 0.1000), Vector2(-0.1380, 0.0720), Vector2(-0.1600, 0.0700), Vector2(-0.2460, 0.0700), Vector2(-0.2720, 0.0420), Vector2(-0.2960, 0.0420)]), 0.0190, 0.0040)
	m.plate(PackedVector2Array([Vector2(-0.2960, 0.0480), Vector2(-0.2700, 0.0480), Vector2(-0.2560, 0.0040), Vector2(-0.2700, -0.0140), Vector2(-0.2960, -0.0140)]), 0.0170, 0.0040)
	m.ink("rubber")
	m.plate(PackedVector2Array([Vector2(-0.3120, 0.1080), Vector2(-0.3060, 0.1140), Vector2(-0.2950, 0.1140), Vector2(-0.2950, -0.0160), Vector2(-0.3060, -0.0160), Vector2(-0.3120, -0.0100)]), 0.0200, 0.0030)
	# The torch: a pipe, a flared head with air holes, and the pilot beside it.
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0900, 0.0))
	m.ink("steel")
	m.lathe([Vector2(0.4000, 0.0), Vector2(0.4000, 0.0170), Vector2(0.4120, 0.0170), Vector2(0.4160, 0.0110), Vector2(0.4560, 0.0110), Vector2(0.4600, 0.0160)], 28)
	m.ink("dark_steel")
	m.lathe([Vector2(0.4600, 0.0160), Vector2(0.4640, 0.0230), Vector2(0.4840, 0.0250), Vector2(0.5660, 0.0270), Vector2(0.5740, 0.0290), Vector2(0.5800, 0.0290), Vector2(0.5800, 0.0245), Vector2(0.4900, 0.0215), Vector2(0.4900, 0.0)], 32)
	m.ink("black")
	for i in 8:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * (i + 0.5) / 8.0), Vector3(0.0, 0.0900, 0.0))
		m.box(Vector3(0.4780, 0.0242, 0.0), Vector3(0.0120, 0.0024, 0.0080), 0.0010)
	m.place = Transform3D.IDENTITY
	m.paint = BRASS
	m.bar(Kit.eased([[0.4000, 0.0640, 0.0032, 0.0032], [0.4500, 0.0600, 0.0032, 0.0032], [0.5200, 0.0580, 0.0032, 0.0032], [0.5720, 0.0600, 0.0032, 0.0032]], 3), 10)
	m.ink("steel")
	m.bar([[0.5640, 0.0598, 0.0052, 0.0052], [0.5860, 0.0606, 0.0052, 0.0052]], 12)
	# What the bottle screws into, and the hose from there to the pipe.
	m.place = _hung()
	m.ink("black")
	m.lathe([Vector2(-0.0220, 0.0), Vector2(-0.0220, 0.0230), Vector2(0.0040, 0.0230), Vector2(0.0100, 0.0200), Vector2(0.0100, 0.0)], 8)
	m.paint = BRASS
	m.lathe([Vector2(0.0100, 0.0), Vector2(0.0100, 0.0155), Vector2(0.0220, 0.0155), Vector2(0.0220, 0.0)], 6)
	m.place = Transform3D.IDENTITY
	m.ink("rubber")
	m.bar(Kit.eased([[0.2480, 0.0330, 0.0050, 0.0050, 0.0180], [0.2800, 0.0220, 0.0050, 0.0050, 0.0200], [0.3300, 0.0250, 0.0050, 0.0050, 0.0160], [0.3700, 0.0440, 0.0050, 0.0050, 0.0060]], 5), 10)


## A one pound camping bottle: green, with a pressed shoulder and foot, and a label.
static func bottle(m: Kit) -> void:
	m.place = _hung()
	m.paint = BRASS
	m.lathe([Vector2(0.0120, 0.0), Vector2(0.0120, 0.0110), Vector2(0.0300, 0.0110), Vector2(0.0300, 0.0145), Vector2(0.0360, 0.0145)], 20)
	m.paint = BOTTLE_GREEN
	m.lathe([Vector2(0.0340, 0.0), Vector2(0.0340, 0.0170), Vector2(0.0400, 0.0200), Vector2(0.0430, 0.0290), Vector2(0.0500, 0.0390), Vector2(0.0600, 0.0445), Vector2(0.0700, 0.0465), Vector2(0.0860, 0.0465)], 40)
	m.paint = SHELL_WHITE
	m.lathe([Vector2(0.0860, 0.0465), Vector2(0.0862, 0.0468), Vector2(0.0920, 0.0468)], 40)
	m.paint = BOTTLE_GREEN
	m.lathe([Vector2(0.0920, 0.0466), Vector2(0.1320, 0.0466)], 40)
	m.paint = SHELL_WHITE
	m.lathe([Vector2(0.1320, 0.0468), Vector2(0.1560, 0.0468)], 40)
	m.paint = BOTTLE_GREEN
	m.lathe([Vector2(0.1560, 0.0465), Vector2(0.1960, 0.0465), Vector2(0.2020, 0.0440), Vector2(0.2050, 0.0400), Vector2(0.2050, 0.0360), Vector2(0.1990, 0.0330), Vector2(0.1990, 0.0)], 40)


## Along the bottle, from its valve down.
static func _hung() -> Transform3D:
	return Transform3D(Basis(HANGS, HANGS.cross(Vector3.BACK) * -1.0, Vector3.BACK), VALVE)


# --- Pipe shotgun -----------------------------------------------------------
# Sawn and filed by somebody with a hacksaw and an evening: a stock out of a beam, water pipe for a
# barrel, a gate hinge that it tips on, hose clamps and a lot of tape. It opens about the same
# point as the M79, so that it is loaded with the same hands.

const PIPE_BORE := 0.0516
const PIPE_HINGE := Vector2(0.2036, 0.0106)
const ZINC := Color(0.370, 0.385, 0.400, 2.5 / 16.0)
const PINE := Color(0.560, 0.350, 0.150, 4.5 / 16.0)
const DUCT := Color(0.300, 0.310, 0.325, 5.5 / 16.0)
const RUST := Color(0.290, 0.120, 0.050, 2.5 / 16.0)


static func pipe_shotgun(m: Kit) -> void:
	# The stock: one piece of a two by four, sawn to a wrist and left square at the butt.
	m.paint = PINE
	m.bar([[-0.2700, 0.0330, 0.0530, 0.0185], [-0.2660, 0.0332, 0.0550, 0.0200], [-0.1700, 0.0330, 0.0410, 0.0200], [-0.0950, 0.0250, 0.0275, 0.0195], [-0.0500, 0.0140, 0.0225, 0.0180],
		[-0.0100, 0.0150, 0.0225, 0.0185], [0.0200, 0.0220, 0.0270, 0.0205], [0.0950, 0.0240, 0.0280, 0.0210]], 20, 6.0)
	# A piece of old tyre nailed on behind, for the shoulder.
	m.ink("rubber")
	m.bar([[-0.2770, 0.0330, 0.0520, 0.0180], [-0.2755, 0.0330, 0.0545, 0.0195], [-0.2695, 0.0332, 0.0545, 0.0200]], 20, 6.0)
	for y: float in [0.0000, 0.0660]:
		m.screw(Vector3(-0.2772, y, 0.0), Vector3.LEFT, 0.0036)
	# Tape round the wrist, where the hand goes and where the wood would split.
	m.paint = DUCT
	m.wound([[-0.0880, 0.0240, 0.0285, 0.0206], [-0.0500, 0.0140, 0.0236, 0.0191], [-0.0120, 0.0150, 0.0236, 0.0196]], 0.0210, 0.0009, 20)
	# Two straps of flat iron hold the breech to the wood and run forward to the hinge.
	m.paint = ZINC
	for side: float in [-1.0, 1.0]:
		m.plate(PackedVector2Array([Vector2(0.0120, 0.0340), Vector2(0.0120, 0.0140), Vector2(0.1100, -0.0010), Vector2(0.2040, -0.0010), Vector2(0.2140, 0.0050), Vector2(0.2150, 0.0130), Vector2(0.2060, 0.0200), Vector2(0.1180, 0.0215), Vector2(0.0980, 0.0340)]), 0.0014, 0.0005, 0.0222 * side)
		for at: Vector2 in [Vector2(0.0240, 0.0240), Vector2(0.0560, 0.0200), Vector2(0.0860, 0.0240)]:
			m.screw(Vector3(at.x, at.y, 0.0236 * side), Vector3.BACK * side, 0.0040)
	m.paint = RUST
	m.rivet(PIPE_HINGE.x, PIPE_HINGE.y, 0.0262, 0.0062)
	# The breech: a pipe cap held by a clamp, with a bolt for a firing pin.
	m.paint = ZINC
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, PIPE_BORE, 0.0))
	m.lathe([Vector2(0.0480, 0.0), Vector2(0.0480, 0.0170), Vector2(0.0510, 0.0205), Vector2(0.0980, 0.0205), Vector2(0.1010, 0.0190), Vector2(0.1010, 0.0)], 8)
	m.ink("dark_steel")
	m.lathe([Vector2(0.0120, 0.0), Vector2(0.0120, 0.0058), Vector2(0.0150, 0.0072), Vector2(0.0260, 0.0072), Vector2(0.0290, 0.0044), Vector2(0.0490, 0.0044)], 12)
	m.paint = ZINC
	for i in 5:  # the spring behind it
		m.lathe([Vector2(0.0300 + 0.0037 * i, 0.0046), Vector2(0.0308 + 0.0037 * i, 0.0066), Vector2(0.0320 + 0.0037 * i, 0.0066), Vector2(0.0328 + 0.0037 * i, 0.0046)], 12)
	m.place = Transform3D.IDENTITY
	_clamp(m, 0.0620, 0.0340, 0.0392, 0.0232)
	_clamp(m, 0.0860, 0.0335, 0.0396, 0.0240)
	# A bent nail for a trigger, in a guard of strap iron.
	m.paint = RUST
	m.bar(Kit.eased([[0.0420, 0.0000, 0.0026, 0.0026], [0.0400, -0.0140, 0.0026, 0.0026], [0.0450, -0.0270, 0.0024, 0.0024]], 4), 10)
	m.paint = ZINC
	m.bar(Kit.eased([[0.0820, -0.0030, 0.0012, 0.0060], [0.0800, -0.0240, 0.0012, 0.0060], [0.0600, -0.0370, 0.0012, 0.0060], [0.0300, -0.0370, 0.0012, 0.0060], [0.0120, -0.0220, 0.0012, 0.0060], [0.0080, -0.0060, 0.0012, 0.0060]], 4), 10, 4.0)


## A hose clamp round barrel and wood: [x, middle, half height, half width], and its screw.
static func _clamp(m: Kit, x: float, y: float, high: float, wide: float) -> void:
	m.ink("chrome")
	m.bar([[x - 0.0055, y, high - 0.0008, wide - 0.0008], [x - 0.0050, y, high, wide], [x + 0.0050, y, high, wide], [x + 0.0055, y, high - 0.0008, wide - 0.0008]], 24, 2.6)
	m.box(Vector3(x, y, wide + 0.0030), Vector3(0.0120, 0.0160, 0.0070), 0.0012)
	m.ink("dark_steel")
	m.screw(Vector3(x, y + 0.0080, wide + 0.0030), Vector3.UP, 0.0034)


## All that tips: the pipe with its wider breech, the piece of wood under it, and the bead.
static func pipe_barrel(m: Kit) -> void:
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, PIPE_BORE, 0.0))
	m.paint = ZINC
	# A coupling over the back end, then plain pipe with a thread cut at the muzzle.
	m.lathe([Vector2(0.1035, 0.0112), Vector2(0.1035, 0.0188), Vector2(0.1050, 0.0202), Vector2(0.1560, 0.0202), Vector2(0.1580, 0.0186), Vector2(0.1580, 0.0158)], 28)
	m.lathe([Vector2(0.1560, 0.0158), Vector2(0.4250, 0.0158)], 28)
	var thread := []
	for i in 9:
		thread.append_array([Vector2(0.4250 + 0.0032 * i, 0.0158), Vector2(0.4266 + 0.0032 * i, 0.0147)])
	thread.append_array([Vector2(0.4545, 0.0152), Vector2(0.4550, 0.0146), Vector2(0.4550, 0.0112)])
	m.lathe(thread, 28)
	m.paint = Kit.DARK
	m.lathe([Vector2(0.1036, 0.0112), Vector2(0.1720, 0.0108), Vector2(0.1720, 0.0)], 24)
	m.lathe([Vector2(0.4550, 0.0112), Vector2(0.4000, 0.0108), Vector2(0.4000, 0.0)], 24)
	# Rust has started where the zinc was filed off.
	m.paint = RUST
	m.lathe([Vector2(0.1580, 0.0159), Vector2(0.1582, 0.0164), Vector2(0.1640, 0.0162), Vector2(0.1660, 0.0158)], 28)
	m.place = Transform3D.IDENTITY
	# The fore-end, a cut of the same beam, and tape over both.
	m.paint = PINE
	m.bar([[0.2180, 0.0150, 0.0170, 0.0170], [0.2220, 0.0140, 0.0200, 0.0200], [0.3520, 0.0150, 0.0190, 0.0195], [0.3600, 0.0170, 0.0150, 0.0165]], 20, 5.0)
	m.paint = DUCT
	for at: float in [0.2380, 0.3240]:
		m.bar([[at - 0.0140, 0.0310, 0.0384, 0.0206], [at - 0.0135, 0.0310, 0.0390, 0.0212], [at + 0.0020, 0.0310, 0.0392, 0.0214], [at + 0.0025, 0.0310, 0.0398, 0.0220], [at + 0.0150, 0.0310, 0.0396, 0.0218], [at + 0.0155, 0.0310, 0.0388, 0.0210]], 24, 2.8)
	# The knuckle of the gate hinge, between the two straps.
	m.paint = RUST
	m.rivet(PIPE_HINGE.x, PIPE_HINGE.y, 0.0200, 0.0092)
	m.plate(PackedVector2Array([Vector2(0.1960, 0.0100), Vector2(0.2100, 0.0060), Vector2(0.2240, 0.0100), Vector2(0.2240, 0.0360), Vector2(0.1960, 0.0370)]), 0.0120, 0.0010)
	# A nut with a slot filed in it to look through, and the head of a brass screw for a bead.
	m.ink("dark_steel")
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.1180, 0.0800, 0.0048 * side), Vector3(0.0080, 0.0200, 0.0050), 0.0006)
	m.box(Vector3(0.1180, 0.0770, 0.0), Vector3(0.0076, 0.0130, 0.0140), 0.0006)
	m.paint = BRASS
	m.box(Vector3(0.4440, 0.0760, 0.0), Vector3(0.0034, 0.0190, 0.0030), 0.0004)
	m.box(Vector3(0.4440, 0.0862, 0.0), Vector3(0.0044, 0.0044, 0.0044), 0.0012)


## One red shell, its rim against the breech.
static func pipe_shell(m: Kit) -> void:
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, PIPE_BORE, 0.0))
	m.paint = BRASS
	m.lathe([Vector2(0.1020, 0.0), Vector2(0.1020, 0.0114), Vector2(0.1036, 0.0114), Vector2(0.1036, 0.0104), Vector2(0.1160, 0.0104)], 20)
	m.ink("red")
	m.lathe([Vector2(0.1160, 0.0104), Vector2(0.1162, 0.0101), Vector2(0.1640, 0.0101), Vector2(0.1670, 0.0086), Vector2(0.1660, 0.0)], 20)
	m.place = Transform3D.IDENTITY
