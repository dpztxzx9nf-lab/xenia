extends RefCounted
## The gadgets as they lie on the ground, each drawn into one mesh for logistics_meshes.gd. They rest
## on y = 0 with their broad front to +z, a little larger than life so they are seen in the grass.

const Kit := preload("res://scripts/map_kit.gd")

const IDS: Array[String] = ["grapple", "drone", "drone_wreck", "handset", "fishing_rod", "parachute", "siege_kit", "road_flare", "noisemaker", "lockpick", "painkillers", "adrenaline", "duct_tape", "poncho", "banknotes", "nails", "pipe", "soda_bottle"]

const INK := Color("23262D")
const IRON := Color("4A525C")
const STEEL := Color("9AA5B1")
const CREAM := Color("E8DCC0")
const CORK := Color("B98B5A")
const OLIVE := Color("5F6444")
const SAND := Color("9C8A62")
const ORANGE := Color("D06A24")
const RED := Color("B3261A")
const YELLOW := Color("D9A521")
const ROPE := Color("C9B588")


static func draw(kit: Kit, id: String) -> void:
	match id:
		"grapple": _grapple(kit)
		"drone": _drone(kit, true)
		"drone_wreck": _drone(kit, false)
		"handset": _handset(kit)
		"fishing_rod": _rod(kit)
		"parachute": _parachute(kit)
		"siege_kit": _siege(kit)
		"road_flare": _flares(kit)
		"noisemaker": _noisemaker(kit)
		"lockpick": _picks(kit)
		"painkillers": _pills(kit)
		"adrenaline": _injector(kit)
		"duct_tape": _tape(kit)
		"poncho": _poncho(kit)
		"banknotes": _banknotes(kit)
		"nails": _nails(kit)
		"pipe": _pipe(kit)
		"soda_bottle": _soda(kit)


## Winds a line round an axis that lies along x or stands up.
static func _coil(kit: Kit, middle: Vector3, wide: float, thick: float, tint: Color, axis := Vector3.UP, turns := 1, apart := 0.0) -> void:
	var out := axis.cross(Vector3.BACK if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	for turn in turns:
		var at := middle + axis * apart * (turn - (turns - 1) * 0.5)
		for i in 16:
			kit.tube(at + out.rotated(axis, TAU * i / 16.0) * wide, at + out.rotated(axis, TAU * (i + 1) / 16.0) * wide, thick, tint.darkened(0.08 * (turn % 2)), 6, -1.0, false)


## A winch on a grip, its cable on the drum, and the folded hook at the muzzle.
static func _grapple(kit: Kit) -> void:
	kit.box(Vector3(-0.05, 0.14, 0), Vector3(0.3, 0.1, 0.1), IRON, Basis.IDENTITY, 0.016)
	kit.box(Vector3(-0.17, 0.07, 0), Vector3(0.06, 0.13, 0.055), INK, Basis(Vector3.BACK, -0.25), 0.014)
	kit.tube(Vector3(-0.04, 0.14, 0.05), Vector3(-0.04, 0.14, 0.105), 0.075, STEEL, 20)
	_coil(kit, Vector3(-0.04, 0.14, 0.078), 0.074, 0.011, INK, Vector3.BACK, 2, 0.02)
	kit.tube(Vector3(-0.04, 0.14, 0.105), Vector3(-0.04, 0.14, 0.114), 0.03, ORANGE, 14)
	kit.box(Vector3(-0.05, 0.196, 0), Vector3(0.2, 0.014, 0.05), ORANGE, Basis.IDENTITY, 0.004)
	kit.tube(Vector3(0.1, 0.14, 0), Vector3(0.2, 0.14, 0), 0.034, INK, 14)
	kit.tube(Vector3(0.2, 0.14, 0), Vector3(0.33, 0.14, 0), 0.013, STEEL, 10)
	for i in 4:
		var out := Vector3.UP.rotated(Vector3.RIGHT, TAU * i / 4.0 + PI * 0.25)
		var bend := Vector3(0.3, 0.14, 0) + out * 0.085
		kit.tube(Vector3(0.34, 0.14, 0), bend, 0.011, STEEL, 7)
		kit.tube(bend, bend + out * 0.012 + Vector3(-0.06, 0, 0), 0.011, STEEL, 7, 0.002)


## Four arms with their rotors, a battery on the back and the camera under the nose. The wreck
## leans, has lost a rotor and snapped an arm.
static func _drone(kit: Kit, whole: bool) -> void:
	var lean := Basis.IDENTITY if whole else Basis(Vector3.BACK, 0.16) * Basis(Vector3.RIGHT, -0.1)
	var up := Vector3(0, 0.11 if whole else 0.085, 0)
	var shell := Color("6C7478") if whole else Color("4C5052")
	kit.box(up, Vector3(0.14, 0.065, 0.26), shell, lean, 0.022)
	kit.box(up + lean * Vector3(0, 0.038, -0.03), Vector3(0.085, 0.03, 0.13), INK, lean, 0.01)
	kit.tube(up + lean * Vector3(0, -0.022, 0.13), up + lean * Vector3(0, -0.022, 0.165), 0.03, INK, 14)
	kit.tube(up + lean * Vector3(0, -0.022, 0.165), up + lean * Vector3(0, -0.022, 0.17), 0.018, Color("3D6C86"), 12)
	for i in 4:
		var side := Vector3(-1.0 if i % 2 else 1.0, 0, -1.0 if i < 2 else 1.0)
		var hip := up + lean * (side * Vector3(0.06, 0, 0.09))
		var tip := up + lean * (side * Vector3(0.24, 0, 0.2) + Vector3(0, 0.015, 0))
		if not whole and i == 3:
			var knee := hip.lerp(tip, 0.5)
			kit.tube(hip, knee, 0.014, shell, 8)
			tip = Vector3(knee.x + side.x * 0.1, 0.03, knee.z + 0.11)
			kit.tube(knee + Vector3(side.x * 0.02, -0.025, 0.01), tip, 0.014, shell, 8)
			kit.tube(knee, knee + Vector3(side.x * 0.03, 0.03, 0.02), 0.003, RED, 5)
			kit.tube(knee, knee + Vector3(side.x * 0.04, 0.012, -0.01), 0.003, YELLOW, 5)
		else:
			kit.tube(hip, tip, 0.014, shell, 8)
		kit.tube(tip - Vector3.UP * 0.014, tip + Vector3.UP * 0.034, 0.024, INK, 12)
		kit.tube(tip - Vector3.UP * 0.014, Vector3(tip.x, 0.0, tip.z), 0.007, INK, 6)
		if whole or i < 2:
			kit.box(tip + Vector3.UP * 0.04, Vector3(0.25, 0.004, 0.022), INK.lightened(0.12), Basis(Vector3.UP, 0.5 + i * 0.8), 0.0)
			kit.box(tip + Vector3.UP * 0.042, Vector3(0.03, 0.006, 0.024), ORANGE, Basis(Vector3.UP, 0.5 + i * 0.8), 0.0)
		elif i == 2:
			kit.box(tip + Vector3.UP * 0.04, Vector3(0.1, 0.004, 0.022), INK.lightened(0.12), Basis(Vector3.UP, 1.1), 0.0)


## A sturdy two way radio, lying back on its clip with the aerial up.
static func _handset(kit: Kit) -> void:
	var lean := Basis(Vector3.RIGHT, -0.16)
	var at := Vector3(0, 0.13, 0)
	kit.box(at, Vector3(0.13, 0.25, 0.065), OLIVE.darkened(0.25), lean, 0.014)
	kit.box(at + lean * Vector3(0, 0.07, 0.034), Vector3(0.09, 0.05, 0.006), Color("9DB08A"), lean, 0.0)
	for i in 5:
		kit.box(at + lean * Vector3(0, 0.012 - i * 0.017, 0.034), Vector3(0.085, 0.007, 0.006), INK, lean, 0.0)
	kit.box(at + lean * Vector3(0, -0.097, 0.034), Vector3(0.09, 0.02, 0.006), YELLOW, lean, 0.0)
	kit.box(at + lean * Vector3(-0.07, 0.03, 0), Vector3(0.012, 0.085, 0.035), INK, lean, 0.003)
	kit.tube(at + lean * Vector3(-0.038, 0.12, 0), at + lean * Vector3(-0.038, 0.17, 0), 0.015, INK, 10)
	kit.tube(at + lean * Vector3(-0.038, 0.17, 0), at + lean * Vector3(-0.038, 0.38, 0), 0.0095, INK, 8, 0.006)
	kit.tube(at + lean * Vector3(0.03, 0.12, 0), at + lean * Vector3(0.03, 0.15, 0), 0.016, STEEL, 12)


## Both halves of a travel rod side by side, the reel on the handle.
static func _rod(kit: Kit) -> void:
	var blank := Color("3A5148")
	kit.tube(Vector3(-0.46, 0.05, 0.02), Vector3(-0.2, 0.05, 0.02), 0.019, CORK, 12)
	kit.tube(Vector3(-0.48, 0.05, 0.02), Vector3(-0.46, 0.05, 0.02), 0.022, INK, 12)
	kit.tube(Vector3(-0.2, 0.05, 0.02), Vector3(0.48, 0.05, 0.02), 0.01, blank, 8, 0.006)
	kit.tube(Vector3(-0.4, 0.03, -0.03), Vector3(0.44, 0.03, -0.03), 0.008, blank, 8, 0.004)
	for x: float in [-0.02, 0.2, 0.42]:
		_coil(kit, Vector3(x, 0.078, 0.02), 0.018, 0.003, STEEL, Vector3.RIGHT)
	for x: float in [-0.14, 0.3]:
		kit.box(Vector3(x, 0.04, -0.005), Vector3(0.02, 0.042, 0.084), RED, Basis.IDENTITY, 0.006)
	kit.box(Vector3(-0.27, 0.085, 0.03), Vector3(0.02, 0.05, 0.016), IRON, Basis.IDENTITY, 0.004)
	kit.tube(Vector3(-0.31, 0.125, 0.03), Vector3(-0.25, 0.125, 0.03), 0.04, IRON, 16)
	kit.tube(Vector3(-0.25, 0.125, 0.03), Vector3(-0.2, 0.125, 0.03), 0.03, CREAM, 16)
	kit.tube(Vector3(-0.2, 0.125, 0.03), Vector3(-0.188, 0.125, 0.03), 0.038, STEEL, 16)
	kit.tube(Vector3(-0.28, 0.125, 0.03), Vector3(-0.28, 0.125, 0.11), 0.007, STEEL, 6)
	kit.tube(Vector3(-0.28, 0.12, 0.11), Vector3(-0.28, 0.17, 0.11), 0.012, INK, 8)


## A packed canopy in its container, with the harness straps and the red handle.
static func _parachute(kit: Kit) -> void:
	kit.box(Vector3(0, 0.24, 0), Vector3(0.36, 0.46, 0.17), OLIVE, Basis.IDENTITY, 0.055)
	kit.box(Vector3(0, 0.27, 0.085), Vector3(0.27, 0.3, 0.05), OLIVE.lightened(0.07), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.27, 0.112), Vector3(0.018, 0.3, 0.008), INK, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.105, 0.24, 0.004), Vector3(0.04, 0.475, 0.184), SAND, Basis.IDENTITY, 0.045)
		kit.box(Vector3(side * 0.105, 0.34, 0.116), Vector3(0.052, 0.034, 0.014), STEEL, Basis.IDENTITY, 0.004)
		# The leg straps, loose on the ground.
		kit.tube(Vector3(side * 0.13, 0.05, 0.08), Vector3(side * 0.2, 0.012, 0.2), 0.013, SAND, 6)
		kit.tube(Vector3(side * 0.2, 0.012, 0.2), Vector3(side * 0.1, 0.012, 0.25), 0.013, SAND, 6)
	_coil(kit, Vector3(0.198, 0.33, 0.07), 0.034, 0.009, RED, Vector3.RIGHT)


## A tool roll strapped to a board: crowbar, hammer, and a charge with its wire.
static func _siege(kit: Kit) -> void:
	kit.box(Vector3(0, 0.08, 0), Vector3(0.52, 0.15, 0.27), SAND.darkened(0.2), Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 0.157, 0), Vector3(0.46, 0.014, 0.22), SAND, Basis.IDENTITY, 0.004)
	for x: float in [-0.17, 0.17]:
		kit.box(Vector3(x, 0.082, 0), Vector3(0.036, 0.166, 0.284), INK, Basis.IDENTITY, 0.02)
		kit.box(Vector3(x, 0.1, 0.144), Vector3(0.05, 0.036, 0.01), STEEL, Basis.IDENTITY, 0.003)
	kit.tube(Vector3(-0.27, 0.182, -0.065), Vector3(0.25, 0.182, -0.065), 0.013, RED, 8)
	kit.tube(Vector3(0.25, 0.182, -0.065), Vector3(0.3, 0.215, -0.065), 0.013, RED, 8, 0.006)
	kit.tube(Vector3(-0.22, 0.182, 0.0), Vector3(0.12, 0.182, 0.0), 0.013, CORK, 8)
	kit.box(Vector3(0.14, 0.184, 0.0), Vector3(0.045, 0.045, 0.13), IRON, Basis.IDENTITY, 0.008)
	kit.box(Vector3(-0.05, 0.182, 0.075), Vector3(0.16, 0.036, 0.07), OLIVE, Basis.IDENTITY, 0.006)
	kit.box(Vector3(-0.05, 0.204, 0.075), Vector3(0.05, 0.016, 0.04), INK, Basis.IDENTITY, 0.003)
	kit.tube(Vector3(-0.03, 0.21, 0.075), Vector3(0.06, 0.19, 0.1), 0.004, YELLOW, 5)


## Three sticks in a band.
static func _flares(kit: Kit) -> void:
	for row: Array in [[-0.03, 0.03], [0.03, 0.03], [0.0, 0.082]]:
		kit.tube(Vector3(-0.17, row[1], row[0]), Vector3(0.13, row[1], row[0]), 0.028, RED, 12)
		kit.tube(Vector3(0.13, row[1], row[0]), Vector3(0.175, row[1], row[0]), 0.031, INK, 12)
		kit.tube(Vector3(-0.1, row[1], row[0]), Vector3(-0.03, row[1], row[0]), 0.029, CREAM, 12)
	kit.box(Vector3(0.06, 0.053, 0), Vector3(0.022, 0.108, 0.116), INK, Basis.IDENTITY, 0.02)


## A kitchen timer taped to a tin with a bell on it.
static func _noisemaker(kit: Kit) -> void:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.16, 0), 0.062, STEEL, 18)
	kit.tube(Vector3(0, 0.035, 0), Vector3(0, 0.1, 0), 0.0635, CREAM, 18)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0, 0.167, 0), 0.066, IRON, 18)
	kit.tube(Vector3(0, 0.1, 0.05), Vector3(0, 0.1, 0.095), 0.05, INK, 18)
	kit.tube(Vector3(0, 0.1, 0.095), Vector3(0, 0.1, 0.099), 0.041, CREAM, 18)
	kit.box(Vector3(0.008, 0.112, 0.101), Vector3(0.006, 0.032, 0.003), RED, Basis(Vector3.BACK, -0.5), 0.0)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.032, 0.167, 0), Vector3(side * 0.032, 0.2, 0), 0.028, YELLOW, 14, 0.012)
	kit.box(Vector3(0, 0.1, 0.012), Vector3(0.136, 0.022, 0.136), IRON, Basis.IDENTITY, 0.03)


## A leather roll laid open, with picks and a bent wrench in its loops.
static func _picks(kit: Kit) -> void:
	kit.box(Vector3(0, 0.012, 0), Vector3(0.36, 0.024, 0.24), CORK.darkened(0.35), Basis.IDENTITY, 0.01)
	kit.tube(Vector3(-0.19, 0.03, -0.12), Vector3(-0.19, 0.03, 0.12), 0.034, CORK.darkened(0.25), 14)
	kit.box(Vector3(0, 0.032, 0.045), Vector3(0.35, 0.02, 0.04), CORK, Basis.IDENTITY, 0.006)
	for i in 4:
		var x := -0.11 + i * 0.07
		var end := Vector3(x, 0.036, -0.085)
		kit.box(Vector3(x, 0.036, 0.06), Vector3(0.026, 0.016, 0.1), INK, Basis.IDENTITY, 0.005)
		kit.tube(Vector3(x, 0.036, 0.02), end, 0.0075, STEEL, 7)
		kit.tube(end, end + Vector3([0.014, -0.012, 0.018, 0.034][i], 0, -0.014), 0.0075, STEEL, 7)


## A pharmacy bottle of orange plastic with a white cap and label.
static func _pills(kit: Kit) -> void:
	var amber := Color("C9661C")
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.15, 0), 0.062, amber, 18)
	kit.tube(Vector3(0, 0.15, 0), Vector3(0, 0.165, 0), 0.062, amber, 18, 0.05)
	kit.tube(Vector3(0, 0.03, 0), Vector3(0, 0.122, 0), 0.0635, Color("ECE7DB"), 18)
	kit.tube(Vector3(0, 0.103, 0), Vector3(0, 0.117, 0), 0.0642, Color("3F6FA0"), 18)
	kit.tube(Vector3(0, 0.165, 0), Vector3(0, 0.21, 0), 0.066, Color("F1EFE8"), 22)
	for i in 3:
		kit.box(Vector3(0, 0.050 + i * 0.016, 0.0636), Vector3(0.055 - i * 0.012, 0.004, 0.003), INK, Basis.IDENTITY, 0.0)


## An auto-injector: a yellow barrel lying down, its cap blue, the needle end orange.
static func _injector(kit: Kit) -> void:
	var low := 0.036
	kit.tube(Vector3(-0.13, low, 0), Vector3(0.11, low, 0), 0.034, Color("E0B32C"), 16)
	kit.tube(Vector3(-0.07, low, 0), Vector3(0.05, low, 0), 0.0348, Color("EFEADC"), 16)
	kit.box(Vector3(-0.01, low, 0.0345), Vector3(0.085, 0.016, 0.003), RED, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.19, low, 0), Vector3(-0.13, low, 0), 0.028, Color("2E5FA3"), 14)
	kit.tube(Vector3(0.11, low, 0), Vector3(0.165, low, 0), 0.029, ORANGE, 14, 0.016)


## A roll that leans on nothing: flat on its side, with the end of the tape lifted.
static func _tape(kit: Kit) -> void:
	var silver := Color("8C949A")
	for i in 24:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 24.0)
		kit.quad(a * 0.115, b * 0.115, b * 0.115 + Vector3.UP * 0.085, a * 0.115 + Vector3.UP * 0.085, (a + b).normalized(), silver)
		kit.quad(a * 0.066, b * 0.066, b * 0.066 + Vector3.UP * 0.085, a * 0.066 + Vector3.UP * 0.085, -(a + b).normalized(), CORK)
		for ring: Array in [[0.066, 0.074, CORK], [0.074, 0.115, silver.darkened(0.22)]]:
			kit.quad(a * ring[0] + Vector3.UP * 0.085, b * ring[0] + Vector3.UP * 0.085, b * ring[1] + Vector3.UP * 0.085, a * ring[1] + Vector3.UP * 0.085, Vector3.UP, ring[2])
	kit.box(Vector3(0.05, 0.043, 0.122), Vector3(0.10, 0.083, 0.003), silver.lightened(0.08), Basis(Vector3.UP, 0.12), 0.0)


## Three wads with their paper bands, thrown down on each other.
static func _banknotes(kit: Kit) -> void:
	var paper := Color("8FA27C")
	for row: Array in [[Vector3(-0.05, 0.03, 0.02), 0.25], [Vector3(0.06, 0.03, -0.03), -0.5], [Vector3(0.0, 0.088, 0.0), 0.08]]:
		var turn := Basis(Vector3.UP, row[1])
		kit.box(row[0], Vector3(0.25, 0.056, 0.115), paper, turn, 0.004)
		kit.box(row[0] + Vector3.UP * 0.0285, Vector3(0.21, 0.002, 0.082), paper.darkened(0.28), turn, 0.0)
		kit.box(row[0] + Vector3.UP * 0.0298, Vector3(0.07, 0.002, 0.056), paper.lightened(0.3), turn, 0.0)
		kit.box(row[0], Vector3(0.042, 0.061, 0.119), Color("E6DFCB"), turn, 0.0)


## Folded to a packet and tied with its own cord, the hood on top.
static func _poncho(kit: Kit) -> void:
	kit.pillow(Vector3(0, 0.045, 0), Vector3(0.36, 0.09, 0.27), OLIVE.darkened(0.12))
	kit.pillow(Vector3(0.005, 0.10, 0.004), Vector3(0.34, 0.075, 0.25), OLIVE)
	kit.pillow(Vector3(-0.01, 0.145, -0.01), Vector3(0.22, 0.06, 0.18), OLIVE.lightened(0.07))
	for x: float in [-0.085, 0.085]:
		kit.tube(Vector3(x, 0.02, 0.135), Vector3(x, 0.155, 0.085), 0.006, ROPE, 6)
		kit.tube(Vector3(x, 0.155, 0.085), Vector3(x, 0.165, -0.085), 0.006, ROPE, 6)
		kit.tube(Vector3(x, 0.165, -0.085), Vector3(x, 0.02, -0.135), 0.006, ROPE, 6)


## A carton of nails with its lid torn open, and some that fell out.
static func _nails(kit: Kit) -> void:
	var card := Color("9A7448")
	var iron := Color("7E858B")
	kit.box(Vector3(0, 0.06, 0), Vector3(0.22, 0.12, 0.15), card, Basis.IDENTITY, 0.004)
	kit.box(Vector3(0, 0.06, 0.0765), Vector3(0.15, 0.06, 0.002), CREAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.07, 0.078), Vector3(0.12, 0.012, 0.002), RED, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.122, 0), Vector3(0.2, 0.004, 0.13), card.darkened(0.6), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.15, -0.085), Vector3(0.21, 0.07, 0.004), card.lightened(0.08), Basis(Vector3.RIGHT, -0.5), 0.0)
	for i in 17:
		var at := Vector3(-0.08 + 0.01 * i, 0.125 + 0.008 * (i % 3), 0.045 * sin(i * 2.4))
		var way := Vector3(cos(i * 1.9), 0.12 * sin(i * 3.1), sin(i * 1.9)) * 0.04
		_nail(kit, at - way, at + way, iron.lightened(0.12 * (i % 3)))
	for i in 4:
		var at := Vector3(0.13 + 0.025 * (i % 2), 0.006, 0.05 - 0.05 * i)
		var way := Vector3(cos(i * 2.1 + 0.5), 0, sin(i * 2.1 + 0.5)) * 0.045
		_nail(kit, at - way, at + way, iron)


static func _nail(kit: Kit, head: Vector3, tip: Vector3, tint: Color) -> void:
	kit.tube(head, tip, 0.0042, tint, 6, 0.001)
	kit.tube(head, head + (tip - head).normalized() * 0.003, 0.010, tint, 8)


## Two lengths of galvanized pipe, threaded at the ends, with a coupling on one.
static func _pipe(kit: Kit) -> void:
	var zinc := Color("8E979C")
	for i in 2:
		var turn := Basis(Vector3.UP, 0.16 - 0.34 * i)
		var at := Vector3(0, 0.03 + 0.058 * i, 0.02 - 0.04 * i)
		var way := turn.x
		kit.tube(at - way * 0.3, at + way * 0.3, 0.028, zinc.darkened(0.1 * i), 18)
		for side: float in [-1.0, 1.0]:
			for ring in 5:
				kit.tube(at + way * side * (0.262 + ring * 0.008), at + way * side * (0.266 + ring * 0.008), 0.0296, zinc.darkened(0.35), 18)
			kit.tube(at + way * side * 0.3, at + way * side * 0.301, 0.021, INK, 16)
		if i == 1:
			kit.tube(at + way * 0.25, at + way * 0.33, 0.037, zinc.lightened(0.12), 18)
			kit.tube(at + way * 0.33, at + way * 0.331, 0.026, INK, 16)


## An empty green soda bottle lying on its side, its label half torn off.
static func _soda(kit: Kit) -> void:
	var green := Color("3F8F5B")
	var y := 0.052
	var line := [[-0.17, 0.040], [-0.155, 0.050], [-0.10, 0.051], [-0.085, 0.046], [0.02, 0.046], [0.035, 0.051], [0.07, 0.049], [0.12, 0.030], [0.15, 0.016], [0.175, 0.015]]
	for i in line.size() - 1:
		kit.tube(Vector3(line[i][0], y, 0), Vector3(line[i + 1][0], y, 0), line[i][1], green.lightened(0.10 * (i % 2)), 18, line[i + 1][1], i == 0)
	kit.tube(Vector3(-0.07, y, 0), Vector3(0.005, y, 0), 0.0475, CREAM, 18, -1.0, false)
	kit.tube(Vector3(-0.045, y, 0), Vector3(-0.02, y, 0), 0.0480, RED, 18, -1.0, false)
	kit.tube(Vector3(0.158, y, 0), Vector3(0.162, y, 0), 0.020, green.lightened(0.2), 14)
	kit.tube(Vector3(0.175, y, 0), Vector3(0.176, y, 0), 0.012, INK, 12)
