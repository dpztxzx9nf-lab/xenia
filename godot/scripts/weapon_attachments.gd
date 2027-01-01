extends RefCounted

## Builds the Gunsmith parts and fits them to a weapon. Every place comes from the socket
## table, so a part is modelled once around its own mounting face: X forward, and the face
## it mounts on at Y = 0.

const PartMesh := preload("res://scripts/part_mesh.gd")
const Shapes := preload("res://scripts/weapon_part_shapes.gd")
const Sockets := preload("res://scripts/weapon_sockets.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const RailSwitch := preload("res://scripts/weapon_mods/rail_switch.gd")
const LASER := preload("res://scripts/weapon_laser.gd")
const WINDOW := preload("res://shaders/mag_window.gdshader")

# Sights that belong to the weapon itself, so nothing is fitted for them.
const BUILT_IN := ["iron", "factory"]
# How far in front of the magnifier the holographic sight stands.
const MAGNIFIER_AHEAD := 0.092
# How far from the back of the rail the magnifier stands.
const MAGNIFIER_BACK := 0.026
const HINGE := Vector3(0.0, 0.0095, 0.0150)

# How long and how wide each muzzle device is: shares of the can of this weapon's own table, or
# of its width for the short ones.
const CANS := {"short_can": Vector2(0.62, 0.94), "heavy_can": Vector2(1.16, 1.16), "bottle": Vector2(1.28, 1.62)}
const ENDS := {"brake": Vector2(3.3, 0.92), "flash_cone": Vector2(3.0, 0.86), "linear": Vector2(2.6, 1.0), "choke": Vector2(2.9, 0.94), "breacher": Vector2(2.4, 1.0)}
# Where the hand goes on a grip: round it, or resting against it.
const HOLDS := {"vertical": Vector2(-0.002, -0.050), "stubby": Vector2(0.000, -0.032), "skeleton_grip": Vector2(-0.006, -0.040), "grip_pod": Vector2(-0.002, -0.046)}
const RESTS := {"angled": Vector2(-0.014, -0.016), "handstop": Vector2(-0.016, -0.010)}
const LASERS := ["laser", "red_laser"]
const RED_BEAM := Color("FF3B2E")
# Brightness, reach and width of the beam.
const LAMPS := {"light": Vector3(5.0, 28.0, 26.0), "mini_light": Vector3(3.6, 19.0, 32.0), "search_light": Vector3(8.0, 46.0, 16.0)}

static var _meshes := {}
static var _mask: ImageTexture
static var _material: ShaderMaterial
static var _pad_mats := {}


## Boxes of the weapon's own model that this build takes away.
static func cuts(kind: String, build: Dictionary) -> Array:
	var made := []
	var gun := Sockets.of(kind)
	var table: Dictionary = gun.get("cuts", {})
	if table.has("optic") and String(build["optic"]) not in BUILT_IN:
		made.append_array(table["optic"])
	if table.has("muzzle") and String(build["muzzle"]) != "flash_hider":
		made.append_array(table["muzzle"])
	if table.has("stock") and String(build["stock"]) != "standard":
		made.append_array(table["stock"])
	if table.has("underbarrel") and String(build["underbarrel"]) != "bare":
		made.append_array(table["underbarrel"])
	return made


## The weapon's own model, painted and with any replaced pieces taken off.
static func body_mesh(file: String, kind: String, build: Dictionary) -> Mesh:
	var look := String(Sockets.of(kind)["look"])
	var gun := Sockets.of(kind)
	# A scope that is part of the model stays black, like the ones that can be fitted.
	var bare: Array = gun["cuts"].get("optic", []) if gun["optics"][0] == "factory" else []
	return Finish.dressed(file, look, String(build["finish"]), cuts(kind, build) if file == kind else [], bare if file == kind else [])


## Fit every part. `parts` holds the weapon's moving pieces by name.
static func fit(rifle: Node3D, model: Node3D, kind: String, build: Dictionary, parts: Dictionary) -> void:
	var gun := Sockets.of(kind)
	var root := Node3D.new()
	root.name = "Attachments"
	model.add_child(root)
	_fit_optic(root, kind, gun, String(build["optic"]), parts)
	_fit_muzzle(rifle, root, kind, gun, build)
	_fit_grip(rifle, root, kind, gun, String(build["underbarrel"]))
	_fit_side(rifle, root, gun, String(build["side"]), int(build["side_slot"]))
	_fit_mag(rifle, root, kind, gun, build, parts.get("mag"))
	var stock := String(build["stock"])
	if stock != "standard" and gun.has("stock"):
		_add(root, "Stock", _painted(_stock(kind, gun["stock"], stock), kind, build, true))


# --- Sights -----------------------------------------------------------------

static func _fit_optic(root: Node3D, kind: String, gun: Dictionary, optic: String, parts: Dictionary) -> void:
	var k := float(gun["scale"])
	if optic == "iron" and gun.has("flip"):
		var line := Sockets.rail(kind)
		for i in 2:
			var x := float(gun["flip"][i])
			var leaf := _add(root, ["RearSight", "FrontSight"][i], _made("flip%d" % i, _flip_sight.bind(i == 0)), Vector3(x, line[0], 0.0), k)
			leaf.set_meta("seat", [[Vector3(x, line[0], 0.0), Vector3.DOWN]])
	if optic in BUILT_IN:
		return
	if gun.has("deck"):
		var deck: Array = gun["deck"]
		var from := float(deck[1])
		var to := float(deck[2])
		var base := _add(root, "Deck", _made("deck%s" % kind, _deck.bind((to - from) / k)), Vector3((from + to) * 0.5, deck[0], 0.0), k)
		base.set_meta("seat", [[Vector3(lerpf(from, to, 0.15), deck[0], 0.0), Vector3.DOWN], [Vector3(lerpf(from, to, 0.85), deck[0], 0.0), Vector3.DOWN]])
	for x: float in gun.get("folded", []):
		_add(root, "Folded%d" % root.get_child_count(), _made("folded", _folded_sight), Vector3(x, Sockets.rail(kind)[0], 0.0), k)
	if gun.get("slide", false):
		# A cut slide takes a small plate, and the sight rides back and forth with the slide.
		var at := Sockets.seat(kind, optic)
		var plate := _add(parts["action"], "SightPlate", _made("plate", _sight_plate), Vector3(at.x, at.y, 0.0), k)
		plate.set_meta("seat", [[Vector3(at.x, at.y - 0.0035, 0.0), Vector3.DOWN]])
	if optic == "magnifier":
		var line := Sockets.rail(kind)
		var at := Vector3(float(line[1]) + MAGNIFIER_BACK * k, line[0], 0.0)
		var mount := _add(root, "MagnifierMount", _made("magnifier_mount", _magnifier_mount), at, k)
		mount.set_meta("seat", [[at, Vector3.DOWN]])
		_add(mount, "Magnifier", _made("magnifier", _magnifier), HINGE)


static func _deck(long: float) -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, 0.0010, 0.0), Vector3(long, 0.0060, 0.0265), 0.0014)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(0.0, -0.0026, 0.0126 * way), Vector3(long * 0.94, 0.0076, 0.0032), 0.0010)
		for end: float in [-0.40, 0.40]:
			m.screw(Vector3(long * end, -0.0022, 0.0142 * way), Vector3(0.0, 0.0, way), 0.0022)
	m.rail(-long * 0.5, long * 0.5, 0.0095, 0.0066)
	return m.commit()


static func _sight_plate() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, -0.0014, 0.0), Vector3(0.050, 0.0034, 0.0270), 0.0010)
	return m.commit()


static func _folded_sight() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, 0.0010, 0.0), Vector3(0.046, 0.0075, 0.0225), 0.0014)
	m.box(Vector3(0.004, 0.0068, 0.0), Vector3(0.034, 0.0060, 0.0165), 0.0018)
	m.paint = PartMesh.STEEL
	for way: float in [-1.0, 1.0]:
		m.screw(Vector3(-0.015, 0.0040, 0.0098 * way), Vector3(0.0, 0.0, way), 0.0028)
	return m.commit()


static func _flip_sight(rear: bool) -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, -0.0010, 0.0), Vector3(0.036, 0.0110, 0.0245), 0.0014)
	m.box(Vector3(0.0, 0.0070, 0.0), Vector3(0.022, 0.0070, 0.0190), 0.0014)
	m.screw(Vector3(0.0, 0.0010, 0.0122), Vector3.BACK, 0.0030)
	m.screw(Vector3(0.0, 0.0070, 0.0094), Vector3.BACK, 0.0026)
	if rear:
		m.box(Vector3(0.0, 0.0160, 0.0), Vector3(0.0055, 0.0140, 0.0150), 0.0014)
		m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0330, 0.0))
		m.lathe([Vector2(-0.0028, 0.0034), Vector2(-0.0028, 0.0082), Vector2(-0.0016, 0.0095), Vector2(0.0016, 0.0095), Vector2(0.0028, 0.0082), Vector2(0.0028, 0.0034), Vector2(-0.0028, 0.0034)], 24)
	else:
		m.box(Vector3(0.0, 0.0150, 0.0), Vector3(0.0070, 0.0120, 0.0190), 0.0014)
		for way: float in [-1.0, 1.0]:
			m.box(Vector3(0.0, 0.0300, 0.0085 * way), Vector3(0.0070, 0.0220, 0.0028), 0.0010)
		m.paint = PartMesh.STEEL
		m.box(Vector3(0.0, 0.0262, 0.0), Vector3(0.0030, 0.0136, 0.0022), 0.0004)
		m.paint = PartMesh.GREEN
		m.box(Vector3(-0.0015, 0.0318, 0.0), Vector3(0.0008, 0.0022, 0.0016), 0.0002)
	return m.commit()


static func _magnifier_mount() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, 0.0016, 0.0), Vector3(0.040, 0.0052, 0.0270), 0.0012)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(0.0, -0.0030, 0.0120 * way), Vector3(0.036, 0.0080, 0.0032), 0.0010)
	# The hinge stands on the right, with its pin showing at both ends.
	for x: float in [-0.0150, 0.0150]:
		m.box(Vector3(x, 0.0080, HINGE.z), Vector3(0.0080, 0.0120, 0.0084), 0.0018)
	m.paint = PartMesh.STEEL
	m.place = Transform3D(Basis.IDENTITY, HINGE)
	m.lathe([Vector2(-0.0215, 0.0), Vector2(-0.0215, 0.0020), Vector2(-0.0205, 0.0030), Vector2(0.0205, 0.0030), Vector2(0.0215, 0.0020), Vector2(0.0215, 0.0)], 14)
	m.place = Transform3D.IDENTITY
	m.box(Vector3(0.0, -0.0010, -0.0150), Vector3(0.0220, 0.0060, 0.0036), 0.0012)
	return m.commit()


## Modelled around the hinge, so turning the node swings it off to the side.
static func _magnifier() -> ArrayMesh:
	var m := PartMesh.new()
	var axis := Vector3(0.0, 0.0325, 0.0) - HINGE
	m.box(Vector3(0.0, 0.0008, -0.0010), Vector3(0.0200, 0.0076, 0.0090), 0.0016)
	m.box(Vector3(0.0, 0.0062, axis.z * 0.55), Vector3(0.0200, 0.0062, 0.0180), 0.0016)
	m.box(axis + Vector3(0.0, -0.0140, 0.0), Vector3(0.0220, 0.0080, 0.0170), 0.0018)
	m.place = Transform3D(Basis.IDENTITY, axis)
	# Clamp rings, then the tube with a stepped front bell.
	for x: float in [-0.0070, 0.0070]:
		m.lathe([Vector2(x - 0.0042, 0.0150), Vector2(x - 0.0042, 0.0172), Vector2(x - 0.0032, 0.0182), Vector2(x + 0.0032, 0.0182), Vector2(x + 0.0042, 0.0172), Vector2(x + 0.0042, 0.0150)], 28)
	m.lathe([Vector2(-0.0270, 0.0122), Vector2(-0.0270, 0.0150), Vector2(-0.0140, 0.0152), Vector2(0.0140, 0.0152), Vector2(0.0170, 0.0168), Vector2(0.0275, 0.0168), Vector2(0.0290, 0.0155), Vector2(0.0290, 0.0136), Vector2(0.0200, 0.0126), Vector2(-0.0270, 0.0122)], 28)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0350, 0.0126), Vector2(-0.0350, 0.0150), Vector2(-0.0335, 0.0166), Vector2(-0.0290, 0.0166), Vector2(-0.0280, 0.0156), Vector2(-0.0268, 0.0156), Vector2(-0.0258, 0.0166), Vector2(-0.0200, 0.0166), Vector2(-0.0185, 0.0150)], 28)
	m.lathe([Vector2(-0.0270, 0.0122), Vector2(-0.0350, 0.0126)], 28)
	return m.commit()


# --- Muzzle -----------------------------------------------------------------

static func _fit_muzzle(rifle: Node3D, root: Node3D, kind: String, gun: Dictionary, build: Dictionary) -> void:
	var device := String(build["muzzle"])
	if device == "flash_hider":
		return
	var spot: Array = gun["muzzle"]
	var at := Vector3(spot[0], spot[1], 0.0)
	var mesh: ArrayMesh
	var long := float(spot[4])
	if device == "suppressor":
		mesh = _made("suppressor" + kind, _suppressor.bind(float(spot[2]), float(spot[3]), long))
	elif CANS.has(device):
		var size: Vector2 = CANS[device]
		long *= size.x
		mesh = _made(device + kind, _shaped.bind(Callable(Shapes, device).bind(float(spot[2]), float(spot[3]) * size.y, long)))
	elif ENDS.has(device):
		var size: Vector2 = ENDS[device]
		long = float(spot[3]) * size.x
		mesh = _made(device + kind, _shaped.bind(Callable(Shapes, device).bind(float(spot[2]), float(spot[3]) * size.y, long)))
	else:
		long = float(spot[3]) * 2.7
		mesh = _made("compensator" + kind, _compensator.bind(float(spot[2]), float(spot[3]) * 0.92, long))
	var piece := _add(root, device.capitalize(), _painted(mesh, kind, build), at)
	piece.set_meta("barrel", [Vector3(at.x - 0.004, at.y, 0.0), float(spot[2])])
	rifle.set_meta("muzzle_local", at + Vector3.RIGHT * long)


## Modelled around the end of the barrel, with the collar reaching back over it.
static func _suppressor(barrel: float, wide: float, long: float) -> ArrayMesh:
	var m := PartMesh.new()
	var collar := minf(barrel + 0.0040, wide - 0.0010)
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(-0.0110, barrel - 0.0004), Vector2(-0.0110, collar - 0.0014), Vector2(-0.0096, collar), Vector2(-0.0040, collar), Vector2(-0.0032, collar - 0.0010), Vector2(-0.0016, collar - 0.0010), Vector2(-0.0008, collar), Vector2(0.0020, collar)], 28)
	m.paint = PartMesh.SLATE
	var line := [Vector2(0.0, collar - 0.0010), Vector2(0.0, wide - 0.0034), Vector2(0.0034, wide)]
	# Ribs along the back two thirds, then a smooth front with one step at the cap.
	var from := long * 0.10
	var pitch := long * 0.62 / 7.0
	var deep := wide * 0.13
	for i in 7:
		var x := from + pitch * i
		line.append_array([Vector2(x, wide), Vector2(x + deep * 0.6, wide - deep), Vector2(x + pitch * 0.36, wide - deep), Vector2(x + pitch * 0.36 + deep * 0.6, wide)])
	line.append_array([Vector2(long * 0.80, wide), Vector2(long * 0.80 + 0.0012, wide - 0.0014), Vector2(long * 0.80 + 0.0036, wide - 0.0014), Vector2(long * 0.80 + 0.0048, wide),
		Vector2(long - 0.0050, wide), Vector2(long, wide - 0.0050)])
	m.lathe(line, 32)
	m.paint = PartMesh.COAT
	var bore := maxf(barrel * 0.55, 0.0055)
	m.lathe([Vector2(long, wide - 0.0050), Vector2(long, bore + 0.0035), Vector2(long - 0.0030, bore)], 32)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(long - 0.0030, bore), Vector2(long - 0.0240, bore), Vector2(long - 0.0240, 0.0)], 20)
	# Flats for a wrench on the front cap.
	m.paint = PartMesh.STEEL
	for turn in 6:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * turn / 6.0), Vector3.ZERO)
		m.box(Vector3(long - 0.0006, (bore + wide) * 0.5, 0.0), Vector3(0.0022, 0.0034, 0.0050), 0.0006)
	return m.commit()


## A square brake: three baffles held apart by a top and a bottom plate, open at the sides.
static func _compensator(barrel: float, half: float, long: float) -> ArrayMesh:
	var m := PartMesh.new()
	var collar := minf(barrel + 0.0040, half)
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(-0.0110, barrel - 0.0004), Vector2(-0.0110, collar - 0.0014), Vector2(-0.0096, collar), Vector2(0.0010, collar)], 28)
	m.paint = PartMesh.SLATE
	var wall := long * 0.13
	var cut := half * 0.26
	m.box(Vector3(long * 0.11, 0.0, 0.0), Vector3(long * 0.22, half * 2.0, half * 1.86), cut)
	for x: float in [0.44, 0.69]:
		m.box(Vector3(long * x, 0.0, 0.0), Vector3(wall * 0.80, half * 1.96, half * 1.82), cut)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(long * 0.55, half * 0.80 * way, 0.0), Vector3(long * 0.88, half * 0.38, half * 1.30), half * 0.12)
	# The front face has the bore cut through it.
	m.paint = PartMesh.COAT
	var bore := maxf(barrel * 0.62, 0.0060)
	for way: float in [-1.0, 1.0]:
		m.box(Vector3(long * 0.94, (half + bore) * 0.5 * way, 0.0), Vector3(wall, half - bore, half * 1.82), half * 0.12)
		m.box(Vector3(long * 0.94, 0.0, (half * 0.91 + bore) * 0.5 * way), Vector3(wall * 0.98, bore * 2.2, half * 0.91 - bore), half * 0.10)
	m.lathe([Vector2(long * 0.99, bore * 1.35), Vector2(long * 0.99, bore), Vector2(long * 0.89, bore), Vector2(long * 0.89, bore * 1.35)], 20)
	m.paint = PartMesh.DARK
	m.lathe([Vector2(0.0, half * 0.42), Vector2(long * 0.90, half * 0.42)], 16)
	m.lathe([Vector2(long * 0.90, half * 0.42), Vector2(long * 0.90, 0.0)], 16)
	# Ports through the top plate.
	for x: float in [0.32, 0.565, 0.81]:
		m.box(Vector3(long * x, half * 0.985, 0.0), Vector3(wall * 0.62, half * 0.04, half * 0.80), 0.0002)
	return m.commit()


# --- Underbarrel ------------------------------------------------------------

static func _fit_grip(rifle: Node3D, root: Node3D, kind: String, gun: Dictionary, grip: String) -> void:
	if grip == "bare" or not gun.has("under"):
		return
	var spot: Array = gun["under"]
	var k := float(gun["scale"])
	var at := Vector3(spot[0], spot[1], 0.0)
	var shape := {"vertical": _vertical_grip, "angled": _angled_grip, "bipod": _bipod}
	var claw := Vector2(float(spot[2]), float(spot[3])) / k
	var mesh := _made(grip + kind, (shape[grip] as Callable).bind(claw) if shape.has(grip) else _hung.bind(grip, claw))
	var piece := _add(root, grip.to_pascal_case() + "Grip" if grip != "bipod" else "Bipod", mesh, at, k)
	piece.rotation.z = float(spot[4])
	piece.set_meta("seat", [[at, Vector3.UP], [at + Vector3(0.012 * k, 0.012 * k * float(spot[4]), 0.0), Vector3.UP]])
	if HOLDS.has(grip):
		rifle.set_meta("grip_hold", at + Vector3(HOLDS[grip].x, HOLDS[grip].y, 0.0) * k)
	elif RESTS.has(grip):
		rifle.set_meta("grip_rest", at + Vector3(RESTS[grip].x, RESTS[grip].y, 0.0) * k)


static func _hung(grip: String, claw: Vector2) -> ArrayMesh:
	var m := PartMesh.new()
	_clamp(m, 0.060 if grip == "skeleton_grip" else 0.044, claw)
	Callable(Shapes, grip).call(m)
	return m.commit()


## The clamp that every underbarrel part hangs from, and its cross bolts.
static func _clamp(m: PartMesh, long: float, claw: Vector2) -> void:
	m.paint = PartMesh.COAT
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(long, 0.0076, maxf(0.0260, claw.x * 2.0 + 0.0006)), 0.0014)
	if claw.y > 0.0:
		for way: float in [-1.0, 1.0]:
			m.box(Vector3(0.0, claw.y * 0.5 - 0.0010, (claw.x + 0.0018) * way), Vector3(long, claw.y + 0.0040, 0.0036), 0.0012)
	for way: float in [-1.0, 1.0]:
		for x: float in [-long * 0.28, long * 0.28]:
			var face := maxf(0.0130, claw.x + (0.0036 if claw.y > 0.0 else 0.0003))
			m.screw(Vector3(x, -0.0022 if claw.y <= 0.0 else claw.y * 0.35, face * way), Vector3(0.0, 0.0, way), 0.0024)


static func _vertical_grip(claw: Vector2) -> ArrayMesh:
	var m := PartMesh.new()
	_clamp(m, 0.044, claw)
	m.paint = PartMesh.POLYMER
	# Height, half length, half width. A finger swell in the middle and a flare at the foot.
	var shape := [[-0.0050, 0.0190, 0.0130], [-0.0110, 0.0165, 0.0125], [-0.0170, 0.0142, 0.0122], [-0.0220, 0.0138, 0.0125]]
	m.loft(_oval(shape))
	m.paint = PartMesh.STIPPLE
	var body := []
	for i in 6:
		# Raised bands the fingers sit between.
		var y := -0.0220 - 0.0088 * i
		var swell := sin(PI * (i + 0.5) / 6.0) * 0.0016
		body.append_array([[y, 0.0136 + swell, 0.0124 + swell], [y - 0.0012, 0.0151 + swell, 0.0138 + swell], [y - 0.0058, 0.0151 + swell, 0.0138 + swell], [y - 0.0070, 0.0136 + swell, 0.0124 + swell]])
	m.loft(_oval(body))
	m.paint = PartMesh.POLYMER
	m.loft(_oval([[-0.0740, 0.0138, 0.0126], [-0.0790, 0.0158, 0.0146], [-0.0860, 0.0166, 0.0152]]))
	m.paint = PartMesh.STEEL
	m.loft(_oval([[-0.0800, 0.0166, 0.0152], [-0.0825, 0.0166, 0.0152]]))
	m.paint = PartMesh.RUBBER
	m.loft(_oval([[-0.0855, 0.0162, 0.0148], [-0.0885, 0.0156, 0.0142], [-0.0900, 0.0136, 0.0122]]))
	return m.commit()


static func _oval(shape: Array) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	for s: Array in shape:
		rings.append(PartMesh.ring(s[0], -float(s[1]), s[1], s[2], float(s[2]) * 0.92, 5))
	return rings


static func _angled_grip(claw: Vector2) -> ArrayMesh:
	var m := PartMesh.new()
	_clamp(m, 0.074, claw)
	m.paint = PartMesh.POLYMER
	var side := PackedVector2Array([Vector2(-0.0460, -0.0040), Vector2(0.0500, -0.0040), Vector2(0.0530, -0.0075), Vector2(0.0500, -0.0125), Vector2(0.0360, -0.0165),
		Vector2(0.0180, -0.0265), Vector2(0.0020, -0.0375), Vector2(-0.0120, -0.0450), Vector2(-0.0260, -0.0480), Vector2(-0.0370, -0.0465), Vector2(-0.0430, -0.0400), Vector2(-0.0465, -0.0280)])
	m.plate(side, 0.0135, 0.0036)
	m.paint = PartMesh.STIPPLE
	m.plate(PackedVector2Array([Vector2(-0.0370, -0.0140), Vector2(0.0210, -0.0140), Vector2(0.0080, -0.0245), Vector2(-0.0120, -0.0365), Vector2(-0.0270, -0.0400), Vector2(-0.0350, -0.0370), Vector2(-0.0385, -0.0260)]), 0.0144, 0.0008)
	m.paint = PartMesh.SLATE
	m.plate(PackedVector2Array([Vector2(0.0320, -0.0060), Vector2(0.0480, -0.0060), Vector2(0.0480, -0.0110), Vector2(0.0340, -0.0145)]), 0.0142, 0.0008)
	return m.commit()


## Two legs folded forward under the barrel.
static func _bipod(claw: Vector2) -> ArrayMesh:
	var m := PartMesh.new()
	_clamp(m, 0.040, claw)
	m.paint = PartMesh.SLATE
	m.box(Vector3(0.004, -0.0125, 0.0), Vector3(0.026, 0.0150, 0.0200), 0.0022)
	m.box(Vector3(0.014, -0.0185, 0.0), Vector3(0.018, 0.0140, 0.0500), 0.0030)
	for way: float in [-1.0, 1.0]:
		m.paint = PartMesh.STEEL
		m.place = Transform3D(Basis.IDENTITY, Vector3(0.014, -0.0185, 0.0250 * way))
		m.screw(Vector3.ZERO, Vector3(0.0, 0.0, way), 0.0042)
		# Splayed a little, so both legs show from the side and from below.
		m.place = Transform3D(Basis(Vector3.UP, -0.045 * way) * Basis(Vector3.BACK, -0.030), Vector3(0.020, -0.0200, 0.0190 * way))
		m.paint = PartMesh.COAT
		m.lathe([Vector2(-0.006, 0.0), Vector2(-0.006, 0.0058), Vector2(-0.004, 0.0072), Vector2(0.088, 0.0072), Vector2(0.091, 0.0060)], 16)
		m.paint = PartMesh.SLATE
		m.lathe([Vector2(0.076, 0.0074), Vector2(0.077, 0.0090), Vector2(0.092, 0.0090), Vector2(0.094, 0.0074), Vector2(0.094, 0.0)], 16)
		m.paint = PartMesh.STEEL
		m.lathe([Vector2(0.090, 0.0048), Vector2(0.150, 0.0048)], 14)
		for i in 4:
			m.lathe([Vector2(0.102 + i * 0.010, 0.0048), Vector2(0.1028 + i * 0.010, 0.0056), Vector2(0.1052 + i * 0.010, 0.0056), Vector2(0.106 + i * 0.010, 0.0048)], 14)
		m.paint = PartMesh.RUBBER
		m.lathe([Vector2(0.146, 0.0), Vector2(0.146, 0.0070), Vector2(0.149, 0.0086), Vector2(0.163, 0.0086), Vector2(0.169, 0.0060), Vector2(0.170, 0.0)], 16)
		m.place = Transform3D.IDENTITY
	return m.commit()


# --- Laser and light --------------------------------------------------------

## Where a laser or light mounts, and which way its own "down" points.
static func side_place(gun: Dictionary, slot: int) -> Transform3D:
	var side: Dictionary = gun["side"]
	var spots: Array = side["at"]
	var x := float(spots[clampi(slot, 0, spots.size() - 1)])
	if side.has("below"):
		return Transform3D(Basis.IDENTITY, Vector3(x, side["below"][0], 0.0))
	var out := Basis(Vector3.RIGHT, -PI * 0.5)
	if side.has("tube"):
		return Transform3D(out, Vector3(x, side["tube"][0], side["tube"][1]))
	return Transform3D(out, Vector3(x, side["face"][0], side["face"][1]))


static func _fit_side(rifle: Node3D, root: Node3D, gun: Dictionary, side: String, slot: int) -> void:
	if side == "none" or not gun.has("side"):
		return
	var k := float(gun["scale"])
	var where := side_place(gun, slot)
	if (gun["side"] as Dictionary).has("tube"):
		var tube: Array = gun["side"]["tube"]
		var band := _add(root, "SideBand", _made("band%.4f" % float(tube[1]), _tube_band.bind(float(tube[1]))), Vector3(where.origin.x, tube[0], 0.0))
		band.set_meta("barrel", [band.position, float(tube[1])])
	var laser := side in LASERS
	var shape := _shaped.bind(Callable(Shapes, side))
	if side in ["laser", "light"]:
		shape = _laser_module if laser else _light_module
	var piece := _add(root, "LaserModule" if laser else "LightModule", _made(side, shape), where.origin, k)
	piece.basis = where.basis.scaled(Vector3.ONE * k)
	if not (gun["side"] as Dictionary).has("tube"):
		piece.set_meta("seat", [[where.origin, where.basis.y]])
	if laser:
		var beam := Node3D.new()
		beam.name = "Laser"
		beam.set_script(LASER)
		beam.position = Vector3(0.0375, -0.0165, -0.0085)
		if side == "red_laser":
			beam.position = Vector3(0.0280, -0.0125, 0.0)
			beam.tint = RED_BEAM
		RailSwitch.join(beam)
		piece.add_child(beam)
		return
	add_lamp(rifle, root, where, k, LAMPS[side])


## The light itself. Bright enough to search a dark room or a night road by.
static func add_lamp(rifle: Node3D, root: Node3D, where: Transform3D, k: float, beam: Vector3 = LAMPS["light"]) -> void:
	var lamp := SpotLight3D.new()
	lamp.name = "Flashlight"
	lamp.light_color = Color("FFF4D2")
	lamp.light_energy = beam.x
	lamp.spot_range = beam.y
	lamp.spot_angle = beam.z
	lamp.spot_attenuation = 0.7
	lamp.shadow_enabled = false
	# The beam starts level with the muzzle, so it does not light the weapon's own barrel.
	var muzzle: Vector3 = rifle.get_meta("muzzle_local")
	lamp.position = Vector3(maxf(where.origin.x + 0.056 * k, muzzle.x + 0.010), where.origin.y, where.origin.z)
	lamp.rotation.y = -PI * 0.5
	RailSwitch.join(lamp)
	root.add_child(lamp)


static func _tube_band(radius: float) -> ArrayMesh:
	var m := PartMesh.new()
	m.lathe([Vector2(-0.0130, radius - 0.0004), Vector2(-0.0130, radius + 0.0020), Vector2(-0.0118, radius + 0.0032), Vector2(0.0118, radius + 0.0032), Vector2(0.0130, radius + 0.0020), Vector2(0.0130, radius - 0.0004)], 32)
	return m.commit()


## An aiming box: a low housing with two windows in front, and a raised battery deck.
static func _laser_module() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(0.0440, 0.0070, 0.0230), 0.0012)
	for x: float in [-0.0130, 0.0130]:
		m.screw(Vector3(x, -0.0030, -0.0114), Vector3.FORWARD, 0.0026)
	m.paint = PartMesh.POLYMER
	m.box(Vector3(0.0, -0.0155, 0.0), Vector3(0.0680, 0.0200, 0.0350), 0.0030)
	m.paint = PartMesh.COAT
	m.box(Vector3(-0.0080, -0.0270, 0.0045), Vector3(0.0420, 0.0080, 0.0220), 0.0022)
	m.box(Vector3(0.0220, -0.0262, -0.0085), Vector3(0.0180, 0.0050, 0.0120), 0.0014)
	# Front windows, each in its own turned bezel.
	for i in 2:
		var z := -0.0085 if i == 0 else 0.0085
		m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0165, z))
		m.paint = PartMesh.STEEL if i == 0 else PartMesh.COAT
		m.lathe([Vector2(0.0320, 0.0070), Vector2(0.0360, 0.0070), Vector2(0.0372, 0.0058), Vector2(0.0372, 0.0046), Vector2(0.0348, 0.0042)], 20)
		m.paint = PartMesh.GREEN if i == 0 else PartMesh.LENS
		m.lathe([Vector2(0.0348, 0.0042), Vector2(0.0348, 0.0)], 16)
	m.place = Transform3D.IDENTITY
	# Mode dial, fire pad and battery cap.
	m.place = Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.0200, -0.0300, 0.0045))
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(0.0, 0.0072), Vector2(0.0026, 0.0072), Vector2(0.0034, 0.0062), Vector2(0.0034, 0.0)], 12)
	m.place = Transform3D.IDENTITY
	m.box(Vector3(-0.0200, -0.0338, 0.0045), Vector3(0.0100, 0.0012, 0.0022), 0.0003)
	m.paint = PartMesh.RED
	m.box(Vector3(0.0040, -0.0312, 0.0045), Vector3(0.0080, 0.0014, 0.0080), 0.0005)
	m.place = Transform3D(Basis.IDENTITY, Vector3(-0.0340, -0.0165, 0.0070))
	m.paint = PartMesh.COAT
	m.lathe([Vector2(-0.0050, 0.0), Vector2(-0.0050, 0.0060), Vector2(-0.0038, 0.0072), Vector2(0.0010, 0.0072)], 14)
	return m.commit()


## A weapon light: finned head, gripped body, and a rubber tail switch.
static func _light_module() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, -0.0026, 0.0), Vector3(0.0360, 0.0070, 0.0220), 0.0012)
	m.box(Vector3(0.0, -0.0085, 0.0), Vector3(0.0260, 0.0080, 0.0130), 0.0016)
	for x: float in [-0.0110, 0.0110]:
		m.screw(Vector3(x, -0.0030, -0.0109), Vector3.FORWARD, 0.0026)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0205, 0.0))
	for x: float in [-0.0085, 0.0085]:
		m.lathe([Vector2(x - 0.0036, 0.0110), Vector2(x - 0.0036, 0.0128), Vector2(x - 0.0026, 0.0137), Vector2(x + 0.0026, 0.0137), Vector2(x + 0.0036, 0.0128), Vector2(x + 0.0036, 0.0110)], 24)
	m.paint = PartMesh.STIPPLE
	m.lathe([Vector2(-0.0300, 0.0112), Vector2(0.0200, 0.0112)], 24)
	m.paint = PartMesh.SLATE
	m.lathe([Vector2(0.0190, 0.0112), Vector2(0.0200, 0.0126), Vector2(0.0225, 0.0126), Vector2(0.0232, 0.0116), Vector2(0.0252, 0.0116), Vector2(0.0260, 0.0134), Vector2(0.0285, 0.0134), Vector2(0.0292, 0.0122), Vector2(0.0312, 0.0122),
		Vector2(0.0400, 0.0160), Vector2(0.0510, 0.0160), Vector2(0.0524, 0.0148), Vector2(0.0524, 0.0134)], 28)
	for i in 6:
		var turn := Basis(Vector3.RIGHT, TAU * i / 6.0)
		m.place = Transform3D(turn, Vector3(0.0, -0.0205, 0.0))
		m.box(Vector3(0.0530, 0.0146, 0.0), Vector3(0.0044, 0.0030, 0.0062), 0.0008)
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, -0.0205, 0.0))
	m.paint = PartMesh.STEEL
	m.lathe([Vector2(0.0524, 0.0134), Vector2(0.0440, 0.0090)], 24)
	m.paint = PartMesh.LAMP
	m.lathe([Vector2(0.0440, 0.0090), Vector2(0.0450, 0.0)], 20)
	m.paint = PartMesh.COAT
	m.lathe([Vector2(-0.0400, 0.0090), Vector2(-0.0400, 0.0112), Vector2(-0.0386, 0.0126), Vector2(-0.0310, 0.0126), Vector2(-0.0298, 0.0112)], 24)
	m.paint = PartMesh.RUBBER
	m.lathe([Vector2(-0.0436, 0.0), Vector2(-0.0436, 0.0060), Vector2(-0.0424, 0.0076), Vector2(-0.0400, 0.0090)], 20)
	return m.commit()


# --- Magazine ---------------------------------------------------------------

static func _fit_mag(rifle: Node3D, root: Node3D, kind: String, gun: Dictionary, build: Dictionary, mag: MeshInstance3D) -> void:
	var choice := String(build["magazine"])
	if choice == "standard" or not gun.has("mag"):
		return
	var shape: Dictionary = gun["mag"]
	var holder: Node3D = mag if mag else root
	if choice == "extended":
		# It is part of the magazine, so it leaves and comes back with it on a reload.
		_add(holder, "Extension", _painted(_made("extended" + kind, _extension.bind(shape, float(gun["scale"]))), kind, build))
		return
	if choice == "quick":
		_add(holder, "PullLoop", _made("quick" + kind, _pull_loop.bind(shape, float(gun["scale"]))))
		return
	if choice == "coupled":
		# The second one hangs beside the first, low enough to clear the well.
		var slices: Array = shape["slices"]
		var half := float(slices[0][3])
		var down := float(slices[0][0]) - float(shape["well"]) + 0.0080
		var lean := (float(slices[-1][1]) - float(slices[0][1])) / (float(slices[0][0]) - float(slices[-1][0]))
		var twin := _add(holder, "SecondMag", mag.mesh, Vector3(down * lean, -down, -half * 2.0 - 0.0050))
		twin.material_override = mag.material_override
		_add(holder, "MagClamp", _made("coupled" + kind, _mag_clamp.bind(shape)))
		return
	if choice in ["drum", "short_mag"]:
		mag.mesh = _painted(_made(choice + kind, (_drum if choice == "drum" else _short_mag).bind(shape)), kind, build)
		mag.material_override = material()
		return
	mag.mesh = _painted(_made("window" + kind, _window_frame.bind(shape)), kind, build)
	mag.material_override = material()
	var rounds := _add(mag, "Rounds", _made("rounds" + kind, _rounds.bind(shape)))
	rounds.set_meta("each", rounds.mesh.surface_get_array_len(0) / _round_places(shape).size())
	rounds.set_meta("full", rounds.mesh)
	var shell := _add(mag, "Shell", _made("shell" + kind, _window_shell.bind(shape)))
	var smoke := ShaderMaterial.new()
	smoke.shader = WINDOW
	shell.material_override = smoke
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The magazine's outline at any height: [back, front, half width]. Below its foot it carries
## on along the same curve.
static func _slice(slices: Array, y: float) -> Vector3:
	var i := 1
	while i < slices.size() - 1 and float(slices[i][0]) > y:
		i += 1
	var above: Array = slices[i - 1]
	var below: Array = slices[i]
	var t := (y - float(above[0])) / (float(below[0]) - float(above[0]))
	return Vector3(lerpf(above[1], below[1], t), lerpf(above[2], below[2], t), lerpf(above[3], below[3], minf(t, 1.0)))


## How far the magazine leans forward at its foot, in radians.
static func _lean(slices: Array) -> float:
	var a: Array = slices[-2]
	var b: Array = slices[-1]
	return atan2(float(b[1]) + float(b[2]) - float(a[1]) - float(a[2]), 2.0 * (float(a[0]) - float(b[0])))


## One ring of a magazine, grown by `more` and square to the way it leans.
static func _mag_ring(slices: Array, y: float, more: float, lean: float) -> PackedVector3Array:
	var s := _slice(slices, y)
	var made := PartMesh.ring(y, s.x - more, s.y + more, s.z + more, 0.0040, 3)
	var mid := (s.x + s.y) * 0.5
	for i in made.size():
		var off := made[i].x - mid
		made[i] = Vector3(mid + off * cos(lean) * cos(lean), y + off * cos(lean) * sin(lean), made[i].z)
	return made


static func _extension(shape: Dictionary, k: float) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	var foot := float(slices[-1][0])
	var top := foot + 0.0160 * k
	if shape.get("box", false):
		top = 0.004
	var bottom := foot - float(shape["reach"])
	var lean := _lean(slices)
	var grow := 0.0014 * k
	m.paint = PartMesh.COAT
	var rings: Array[PackedVector3Array] = []
	var steps := 9
	for i in steps + 1:
		var t := float(i) / steps
		# Two shallow waists give the fingers something to pull on.
		var waist := 0.0011 * k * float(i in [4, 6])
		rings.append(_mag_ring(slices, lerpf(top, bottom, t), grow - waist, lean * smoothstep(0.0, 0.8, t)))
	m.loft(rings)
	m.paint = PartMesh.STEEL
	m.loft([_mag_ring(slices, top - 0.0008 * k, grow + 0.0007 * k, 0.0), _mag_ring(slices, top - 0.0056 * k, grow + 0.0007 * k, lean * 0.03)] as Array[PackedVector3Array])
	m.paint = PartMesh.RUBBER
	_foot_pad(m, slices, bottom, grow, lean, k)
	return m.commit()


static func _foot_pad(m: PartMesh, slices: Array, bottom: float, grow: float, lean: float, k: float) -> void:
	m.loft([_mag_ring(slices, bottom + 0.0030 * k, grow + 0.0012 * k, lean), _mag_ring(slices, bottom + 0.0016 * k, grow + 0.0028 * k, lean),
		_mag_ring(slices, bottom - 0.0060 * k, grow + 0.0028 * k, lean), _mag_ring(slices, bottom - 0.0080 * k, grow + 0.0008 * k, lean)] as Array[PackedVector3Array])


## A loop of webbing under the foot, to pull it out by.
static func _pull_loop(shape: Dictionary, k: float) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	var foot := float(slices[-1][0])
	var lean := _lean(slices)
	var s := _slice(slices, foot)
	m.paint = PartMesh.RUBBER
	m.loft([_mag_ring(slices, foot + 0.0110 * k, 0.0012, lean * 0.8), _mag_ring(slices, foot + 0.0090 * k, 0.0026, lean * 0.9), _mag_ring(slices, foot - 0.0040 * k, 0.0026, lean), _mag_ring(slices, foot - 0.0060 * k, 0.0010, lean)] as Array[PackedVector3Array])
	m.place = Transform3D(Basis(Vector3.BACK, lean), Vector3((s.x + s.y) * 0.5, foot - 0.0050 * k, 0.0))
	var half := (s.y - s.x) * 0.36
	var line := []
	for i in 11:
		var turn := PI * i / 10.0
		line.append(Vector2(cos(turn) * half, -sin(turn) * 0.0240 * k))
	for i in 10:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var out := (a + b).normalized()
		var thick := out * 0.0034 * k
		m.plate(PackedVector2Array([a, b, b - thick, a - thick]), s.z * 0.62, 0.0006)
	return m.commit()


## The two halves of the clamp round a pair of magazines, with a bolt through them.
static func _mag_clamp(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	var half := float(slices[0][3])
	var y := lerpf(float(shape["well"]), float(slices[-1][0]), 0.52)
	var s := _slice(slices, y)
	var mid := -half - 0.0025
	m.place = Transform3D(Basis(Vector3.BACK, _lean(slices) * 0.6), Vector3((s.x + s.y) * 0.5, y, mid))
	m.paint = PartMesh.COAT
	var wide := s.y - s.x + 0.0060
	m.box(Vector3.ZERO, Vector3(wide, 0.0170, half * 4.0 + 0.0100), 0.0022)
	m.paint = PartMesh.SLATE
	m.box(Vector3.ZERO, Vector3(wide + 0.0016, 0.0060, half * 4.0 + 0.0116), 0.0010)
	for way: float in [-1.0, 1.0]:
		m.screw(Vector3(0.0, 0.0, (half * 2.0 + 0.0058) * way), Vector3(0.0, 0.0, way), 0.0038)
	return m.commit()


## The same magazine cut short below the well.
static func _short_mag(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	# On the MP5 the slices begin below the mouth of the well.
	var top := maxf(float(slices[0][0]), float(shape["well"]) + 0.0060)
	var foot := lerpf(float(shape["well"]), float(slices[-1][0]), 0.46)
	var lean := _lean(slices) * 0.5
	m.paint = PartMesh.COAT
	var rings: Array[PackedVector3Array] = []
	for i in 7:
		var t := i / 6.0
		rings.append(_mag_ring(slices, lerpf(top, foot, t), 0.0, lean * t * t))
	m.loft(rings)
	m.paint = PartMesh.STIPPLE
	for i in 3:
		var y := foot + 0.0070 + i * 0.0062
		m.loft([_mag_ring(slices, y + 0.0015, 0.0008, lean), _mag_ring(slices, y - 0.0015, 0.0008, lean)] as Array[PackedVector3Array])
	m.paint = PartMesh.RUBBER
	_foot_pad(m, slices, foot, 0.0004, lean, 1.0)
	return m.commit()


## A neck that goes into the well, and the drum the rounds wind round in.
static func _drum(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	var first: Array = slices[0]
	var well := float(shape["well"])
	var half := (float(first[2]) - float(first[1])) * 0.5
	var at := _slice(slices, well - 0.030)
	var radius := 0.0480
	var middle := Vector3((at.x + at.y) * 0.5, well - radius - 0.0120, 0.0)
	m.paint = PartMesh.COAT
	var rings: Array[PackedVector3Array] = []
	for i in 5:
		rings.append(_mag_ring(slices, lerpf(maxf(float(first[0]), well + 0.0060), well - 0.030, i / 4.0), 0.0004, 0.0))
	m.loft(rings)
	m.paint = PartMesh.SLATE
	m.loft([_mag_ring(slices, well - 0.0060, 0.0022, 0.0), _mag_ring(slices, well - 0.0200, 0.0040, 0.0)] as Array[PackedVector3Array])
	var deep := maxf(half * 1.04, 0.0300)
	m.place = Transform3D(Basis.IDENTITY, middle)
	m.paint = PartMesh.POLYMER
	m.lathe([Vector2(-deep, 0.0), Vector2(-deep, radius * 0.90), Vector2(-deep * 0.88, radius), Vector2(-deep * 0.10, radius), Vector2(-deep * 0.06, radius * 0.97), Vector2(deep * 0.06, radius * 0.97), Vector2(deep * 0.10, radius), Vector2(deep * 0.88, radius), Vector2(deep, radius * 0.90), Vector2(deep, 0.0)], 36)
	for way: float in [-1.0, 1.0]:
		# Spokes and a hub on both faces, and a wind-up key at the back.
		m.paint = PartMesh.STIPPLE
		for i in 6:
			m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 6.0), middle)
			m.box(Vector3(deep * way, radius * 0.52, 0.0), Vector3(0.0036, radius * 0.56, 0.0075), 0.0010)
		m.place = Transform3D(Basis.IDENTITY, middle)
		m.paint = PartMesh.STEEL
		m.screw(Vector3(deep * way, 0.0, 0.0), Vector3(way, 0.0, 0.0), radius * 0.22)
	m.paint = PartMesh.STEEL
	m.box(Vector3(-deep - 0.0050, 0.0, 0.0), Vector3(0.0050, 0.0055, radius * 0.66), 0.0012)
	m.paint = PartMesh.SLATE
	for i in 14:
		m.place = Transform3D(Basis(Vector3.RIGHT, TAU * i / 14.0), middle)
		m.box(Vector3(0.0, radius * 0.99, 0.0), Vector3(deep * 1.64, radius * 0.05, radius * 0.08), 0.0006)
	m.place = Transform3D.IDENTITY
	return m.commit()


## A window magazine runs from inside the well down to its foot.
static func _window_span(shape: Dictionary) -> Vector2:
	return Vector2(float(shape["well"]) + 0.018, float(shape["slices"][-1][0]))


static func _window_rings(shape: Dictionary, from: float, to: float, more: float, steps := 8) -> Array[PackedVector3Array]:
	var slices: Array = shape["slices"]
	var span := _window_span(shape)
	var lean := _lean(slices)
	var rings: Array[PackedVector3Array] = []
	for i in steps + 1:
		var y := lerpf(from, to, float(i) / steps)
		rings.append(_mag_ring(slices, y, more, lean * clampf((span.x - y) / (span.x - span.y), 0.0, 1.0)))
	return rings


static func _window_shell(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var span := _window_span(shape)
	m.loft(_window_rings(shape, span.x, span.y, 0.0002), false)
	return m.commit()


## The solid parts of a window magazine: a collar at the well, ribs, a spine and a foot.
static func _window_frame(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	var span := _window_span(shape)
	var lean := _lean(slices)
	var tall := span.x - span.y
	m.paint = PartMesh.POLYMER
	m.loft(_window_rings(shape, span.x, float(shape["well"]) - 0.0060, 0.0010, 2))
	for t: float in [0.50, 0.76]:
		var y := span.x - tall * t
		m.loft(_window_rings(shape, y + 0.0022, y - 0.0022, 0.0009, 1), false)
	# Front and back edges, wrapped round the clear body.
	for front in [false, true]:
		var rings: Array[PackedVector3Array] = []
		for i in 9:
			var y := lerpf(span.x, span.y, i / 8.0)
			var tilt := lean * i / 8.0
			var s := _slice(slices, y)
			var mid := (s.x + s.y) * 0.5
			var edge := (s.y if front else s.x) - mid
			var way := 1.0 if front else -1.0
			var ring := PartMesh.ring(0.0, minf(edge + 0.0012 * way, edge - 0.0070 * way), maxf(edge + 0.0012 * way, edge - 0.0070 * way), s.z + 0.0009, 0.0030, 3)
			for p in ring.size():
				var off := ring[p].x
				ring[p] = Vector3(mid + off * cos(tilt) * cos(tilt), y + off * cos(tilt) * sin(tilt), ring[p].z)
			rings.append(ring)
		m.loft(rings)
	m.paint = PartMesh.RUBBER
	_foot_pad(m, slices, span.y, 0.0010, lean, 1.0)
	return m.commit()


## Cartridges from the top of the stack down, each [place, tilt, side].
static func _round_places(shape: Dictionary) -> Array:
	var slices: Array = shape["slices"]
	var span := _window_span(shape)
	var made := []
	var wide := _slice(slices, 0.0).z
	var pitch := wide * 0.62
	var y := span.x - 0.004
	while y > span.y + 0.008:
		var tilt := _lean(slices) * (span.x - y) / (span.x - span.y)
		made.append([y, tilt, wide * (0.30 if made.size() % 2 == 0 else -0.30)])
		y -= pitch
	return made


static func _rounds(shape: Dictionary) -> ArrayMesh:
	var m := PartMesh.new()
	var slices: Array = shape["slices"]
	for spot: Array in _round_places(shape):
		var s := _slice(slices, spot[0])
		var long := (s.y - s.x) * cos(spot[1]) - 0.0150
		var r := s.z * 0.44
		m.place = Transform3D(Basis(Vector3.BACK, spot[1]), Vector3((s.x + s.y) * 0.5, spot[0], spot[2]))
		m.paint = PartMesh.BRASS
		m.lathe([Vector2(-long * 0.5, 0.0), Vector2(-long * 0.5, r), Vector2(long * 0.12, r * 0.96), Vector2(long * 0.20, r * 0.66), Vector2(long * 0.27, r * 0.66)], 10)
		m.paint = PartMesh.COPPER
		m.lathe([Vector2(long * 0.27, r * 0.60), Vector2(long * 0.40, r * 0.42), Vector2(long * 0.50, 0.0)], 10)
	return m.commit()


## Leave only this share of the cartridges in a window magazine.
static func show_rounds(rounds: MeshInstance3D, share: float) -> void:
	var full: ArrayMesh = rounds.get_meta("full")
	var each := int(rounds.get_meta("each"))
	var arrays := full.surface_get_arrays(0)
	var total := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / each
	var left := ceili(clampf(share, 0.0, 1.0) * total)
	if int(rounds.get_meta("left", total)) == left:
		return
	rounds.set_meta("left", left)
	rounds.visible = left > 0
	if left == 0:
		return
	for i in arrays.size():
		if arrays[i] != null:
			# Some channels hold several numbers for each point.
			arrays[i] = arrays[i].slice(0, left * each * (arrays[i].size() / (total * each)))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	rounds.mesh = mesh


# --- Stock ------------------------------------------------------------------

static func _stock(kind: String, spot: Array, stock: String) -> ArrayMesh:
	if stock == "tactical":
		return _made("stock" + kind, _tactical_stock.bind(spot))
	return _made(stock + kind, _shaped.bind(Callable(Shapes, stock).bind(spot)))


static func _shaped(shape: Callable) -> ArrayMesh:
	var m := PartMesh.new()
	shape.call(m)
	return m.commit()


## A sight that is built here instead of loaded, by the name it has in WeaponBuild.OPTICS.
static func sight_mesh(model: String) -> ArrayMesh:
	return _made(model, _shaped.bind(Callable(Shapes, model.trim_prefix("made_"))))


## A skeleton stock: a tube, a comb with a cheek pad, a swept lower strut and a ribbed butt.
static func _tactical_stock(spot: Array) -> ArrayMesh:
	var m := PartMesh.new()
	var front := float(spot[0])
	var axis := float(spot[1])
	var back := float(spot[2])
	var top := float(spot[3])
	var low := float(spot[4])
	var half := float(spot[5])
	var block := float(spot[6]) if spot.size() > 6 else 0.0
	m.paint = PartMesh.COAT
	if block > 0.0:
		m.box(Vector3(front - 0.0170, axis, 0.0), Vector3(0.0340, block * 2.0, half * 2.0 + 0.0030), 0.0030)
		for way: float in [-1.0, 1.0]:
			m.screw(Vector3(front - 0.0170, axis + block * 0.45, (half + 0.0015) * way), Vector3(0.0, 0.0, way), 0.0040)
			m.screw(Vector3(front - 0.0170, axis - block * 0.45, (half + 0.0015) * way), Vector3(0.0, 0.0, way), 0.0040)
	m.paint = PartMesh.STEEL
	m.place = Transform3D(Basis.IDENTITY, Vector3(0.0, axis, 0.0))
	m.lathe([Vector2(back + 0.050, 0.0132), Vector2(front, 0.0132), Vector2(front, 0.0)], 24)
	m.place = Transform3D.IDENTITY
	var comb := Vector2(back + 0.0120, top)
	var nose := Vector2(front - 0.0520, axis + 0.0200)
	m.paint = PartMesh.POLYMER
	m.plate(PackedVector2Array([comb, nose, Vector2(front - 0.0400, axis + 0.0110), Vector2(front - 0.0400, axis - 0.0120), Vector2(front - 0.0540, axis - 0.0200), Vector2(back + 0.0120, axis - 0.0240)]), half, 0.0034)
	m.plate(PackedVector2Array([comb, Vector2(back + 0.0380, top - 0.0010), Vector2(back + 0.0320, low + 0.0060), Vector2(back + 0.0250, low), Vector2(back + 0.0120, low)]), half * 0.98, 0.0030)
	m.plate(PackedVector2Array([Vector2(back + 0.0200, low + 0.0010), Vector2(back + 0.0480, low + 0.0060), Vector2(back + 0.0700, low + 0.0220), Vector2(front - 0.0760, axis - 0.0320), Vector2(front - 0.0660, axis - 0.0180),
		Vector2(front - 0.0980, axis - 0.0180), Vector2(back + 0.0560, low + 0.0400), Vector2(back + 0.0300, low + 0.0260)]), half * 0.72, 0.0024)
	# The cheek pad follows the comb.
	var along := (nose - comb).normalized()
	var up := Vector2(-along.y, along.x)
	var long := comb.distance_to(nose)
	m.paint = PartMesh.STIPPLE
	m.plate(PackedVector2Array([comb + along * 0.022 - up * 0.0110, comb + along * 0.020 + up * 0.0040, comb + along * 0.028 + up * 0.0075, comb + along * (long - 0.030) + up * 0.0075, comb + along * (long - 0.012) + up * 0.0010, comb + along * (long - 0.010) - up * 0.0110]), half + 0.0022, 0.0040)
	m.paint = PartMesh.SLATE
	m.box(Vector3(front - 0.0700, axis - 0.0235, 0.0), Vector3(0.0300, 0.0070, half * 1.2), 0.0018)
	for way: float in [-1.0, 1.0]:
		m.place = Transform3D(Basis(Vector3.UP, -PI * 0.5 * way), Vector3(back + 0.0245, lerpf(low, axis, 0.62), half * 0.98 * way))
		m.paint = PartMesh.STEEL
		m.lathe([Vector2(-0.0010, 0.0080), Vector2(0.0012, 0.0080), Vector2(0.0020, 0.0070), Vector2(0.0020, 0.0050), Vector2(-0.0004, 0.0046)], 18)
		m.paint = PartMesh.DARK
		m.lathe([Vector2(-0.0004, 0.0046), Vector2(-0.0004, 0.0)], 14)
	m.place = Transform3D.IDENTITY
	m.paint = PartMesh.RUBBER
	m.plate(PackedVector2Array([Vector2(back + 0.0125, top + 0.0040), Vector2(back + 0.0030, top + 0.0030), Vector2(back, top - 0.0060), Vector2(back + 0.0022, (top + low) * 0.5), Vector2(back, low + 0.0080), Vector2(back + 0.0040, low - 0.0030), Vector2(back + 0.0125, low - 0.0040)]), half + 0.0012, 0.0028)
	var ribs := maxi(5, roundi((top - low) / 0.0130))
	for i in ribs:
		m.box(Vector3(back + 0.0014, lerpf(low + 0.0110, top - 0.0110, float(i) / (ribs - 1)), 0.0), Vector3(0.0052, 0.0056, half * 2.0 - 0.0010), 0.0014)
	return m.commit()


# --- Gunsmith markers -------------------------------------------------------

## Thin lit pads lying on the free sockets of the category being changed.
static func mark(model: Node3D, kind: String, build: Dictionary, active: String) -> void:
	var gun := Sockets.of(kind)
	if active != "side" or not gun.has("side"):
		return
	var root := model.get_node("Attachments") as Node3D
	var spots: Array = gun["side"]["at"]
	var chosen := clampi(int(build["side_slot"]), 0, spots.size() - 1)
	for i in spots.size():
		if i == chosen and String(build["side"]) != "none":
			continue
		var where := side_place(gun, i)
		var pad := _add(root, "Slot%d" % i, _made("pad", _pad), where.origin)
		pad.basis = where.basis
		pad.material_override = _pad_mat(i == chosen)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _pad() -> ArrayMesh:
	var m := PartMesh.new()
	m.box(Vector3(0.0, -0.0004, 0.0), Vector3(0.0260, 0.0016, 0.0080), 0.0006)
	return m.commit()


static func _pad_mat(hot: bool) -> Material:
	if not _pad_mats.has(hot):
		_pad_mats[hot] = Boot.unshaded(Color("FFE08A") if hot else Color("39FF6A"))
	return _pad_mats[hot]


# --- Shared -----------------------------------------------------------------

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/weapon.gdshader")
		_material.set_shader_parameter("mask", mask())
		for detail: String in ["grain", "stipple", "wood"]:
			_material.set_shader_parameter(detail, load(Finish.FOLDER + "detail_%s.webp" % detail))
	return _material


## Weapon models read shading and wear from a baked picture. Parts made here put the wear
## and shade they want straight into their texture coordinates, and this picture passes it on.
static func mask() -> Texture2D:
	if _mask == null:
		var picture := Image.create(32, 32, false, Image.FORMAT_RGB8)
		for x in 32:
			for y in 32:
				picture.set_pixel(x, y, Color((y + 0.5) / 32.0, (x + 0.5) / 32.0, 0.86))
		_mask = ImageTexture.create_from_image(picture)
	return _mask


static func _made(key: String, build: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = build.call()
	return _meshes[key]


## Parts that match the weapon take its finish. Sights, lasers and grips stay black. So do
## muzzles and magazines on a weapon whose metal is left bare by a tan or green finish.
static func _painted(mesh: ArrayMesh, kind: String, build: Dictionary, furniture := false) -> ArrayMesh:
	var finish := String(build["finish"])
	if not furniture and String(Sockets.of(kind)["look"]) in ["wood", "frame"] and finish in ["fde", "od"]:
		return mesh
	if finish == "standard":
		finish = String(Sockets.of(kind).get("own", ""))
	if not Finish.PAINT.has(finish):
		return mesh
	var key := "%d|%s" % [mesh.get_instance_id(), finish]
	if not _meshes.has(key):
		var arrays := mesh.surface_get_arrays(0)
		arrays[Mesh.ARRAY_COLOR] = Finish.painted(arrays[Mesh.ARRAY_COLOR], "metal", finish)
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[key] = made
	return _meshes[key]


static func _add(parent: Node3D, title: String, mesh: Mesh, at := Vector3.ZERO, size := 1.0) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.position = at
	piece.scale = Vector3.ONE * size
	piece.material_override = material()
	parent.add_child(piece)
	return piece


# --- On their own -----------------------------------------------------------

const CLOTH := Color(0.62, 0.50, 0.32, 3.5 / 16.0)
# Small things are easy to miss, so what lies about is drawn larger than life.
const LOOSE_SIZE := 1.7


## One part by itself as it looks on a rifle, or on a weapon that takes it.
static func alone(part: String) -> Node3D:
	var category := GunParts.place_of(part)
	var kind := "m4"
	if not GunParts.fits(kind, part):
		for other: String in ["mossberg", "svch", "scar"] + WeaponBuild.weapons():
			if GunParts.fits(other, part):
				kind = other
				break
	if part == "holo":
		kind = "scar"
	var rifle := Node3D.new()
	var model := Node3D.new()
	rifle.add_child(model)
	rifle.set_meta("muzzle_local", Vector3.ZERO)
	var gun := Sockets.of(kind)
	var root := Node3D.new()
	model.add_child(root)
	var build := WeaponBuild.bare(kind)
	build[category] = part
	match category:
		"optic":
			var look: Dictionary = WeaponBuild.OPTICS[part]
			var file := String(look["model"])
			var made := file.begins_with("made_")
			var sight := _add(root, "Optic", sight_mesh(file) if made else load(Finish.FOLDER + file + ".res") as Mesh)
			if not made:
				sight.material_override = load("res://scripts/rifle_mockup.gd").material_for(file)
			if part == "magnifier":
				var mount := _add(root, "Mount", _made("magnifier_mount", _magnifier_mount), Vector3(-MAGNIFIER_AHEAD, 0.0, 0.0))
				_add(mount, "Magnifier", _made("magnifier", _magnifier), HINGE)
		"muzzle":
			_fit_muzzle(rifle, root, kind, gun, build)
		"underbarrel":
			_fit_grip(rifle, root, kind, gun, part)
		"side":
			_fit_side(rifle, root, gun, part, 0)
		"magazine":
			var mag := MeshInstance3D.new()
			mag.mesh = body_mesh(kind + "_mag", kind, build)
			mag.material_override = load("res://scripts/rifle_mockup.gd").material_for(kind)
			model.add_child(mag)
			_fit_mag(rifle, root, kind, gun, build, mag)
		"stock":
			_add(root, "Stock", _stock(kind, gun["stock"], part))
	for what: String in ["Laser", "Flashlight", "SideBand"]:
		for extra in rifle.find_children(what, "Node3D", true, false):
			extra.free()
	return rifle


## The same as one mesh that lies on a folded cloth with its middle over the ground at (0, 0).
static func loose(part: String) -> ArrayMesh:
	var key := "loose " + part
	if not _meshes.has(key):
		var whole := alone(part)
		var turn := Basis.IDENTITY if GunParts.place_of(part) in ["optic", "side"] else Basis(Vector3.RIGHT, -PI * 0.5)
		if GunParts.place_of(part) == "side":
			turn = Basis(Vector3.RIGHT, PI * 0.5)
		var pieces := []
		var box := AABB()
		for piece: MeshInstance3D in whole.find_children("*", "MeshInstance3D", true, false):
			if piece.mesh == null:
				continue
			var at := piece.transform
			var over := piece.get_parent()
			while over != whole:
				at = (over as Node3D).transform * at
				over = over.get_parent()
			at = Transform3D(turn.scaled(Vector3.ONE * LOOSE_SIZE)) * at
			pieces.append([piece.mesh, at, piece.material_override])
			var size := at * piece.mesh.get_aabb()
			box = box.merge(size) if box.has_surface() else size
		var made := ArrayMesh.new()
		var away := Transform3D(Basis.IDENTITY, Vector3(-box.get_center().x, 0.012 - box.position.y, -box.get_center().z))
		for row: Array in pieces:
			for i in (row[0] as Mesh).get_surface_count():
				var tool := SurfaceTool.new()
				tool.append_from(row[0], i, away * (row[1] as Transform3D))
				tool.commit(made)
				made.surface_set_material(made.get_surface_count() - 1, row[2])
		var m := PartMesh.new()
		m.paint = CLOTH
		m.box(Vector3(0.0, 0.005, 0.0), Vector3(box.size.x + 0.09, 0.010, box.size.z + 0.09), 0.003)
		m.box(Vector3(0.0, 0.009, (box.size.z + 0.03) * 0.5), Vector3(box.size.x + 0.086, 0.010, 0.030), 0.003)
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.commit().surface_get_arrays(0))
		made.surface_set_material(made.get_surface_count() - 1, material())
		whole.free()
		_meshes[key] = made
	return _meshes[key]
