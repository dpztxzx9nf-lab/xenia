extends "res://scripts/team_site.gd"
## Courier Yard: a parcel sorting yard on a snowy morning. A spiral chute drops parcels into a round
## bin in the middle; red mail vans, belts and pallets give the cover. Two corners are cut off.
## Everything solid is the same after half a turn, so both ends play alike.

const SNOW := Color("DDE6EE")
const SNOW_DIM := Color("BFCEDD")
const ROAD := Color("66727F")
const ROAD_B := Color("5E6A77")
const PANEL := Color("43607C")
const PANEL_B := Color("4C6B88")
const NAVY := Color("26384B")
const RED := Color("C23B35")
const RED_DARK := Color("8E2A2B")
const YELLOW := Color("E3AC34")
const CARD := Color("B98A58")
const CARD_B := Color("A07448")
const CARD_C := Color("CBA270")
const TAPE := Color("E7D6AE")
const STEEL := Color("97A5B2")
const STEEL_DARK := Color("55636F")
const GLASS := Color("20303F")
const WARM := Color("FFC878")
const INK := Color("1D2731")
const X := 10.6
const Z := 13.6
const CUT := 4.6
const SUN := Vector3(0.52, 0.52, -0.68)

var _dice := RandomNumberGenerator.new()


func _init() -> void:
	map_id = "courier_yard"
	mode_id = ""
	_dice.seed = 41


func _light() -> void:
	_sky("res://shaders/snow_sky.gdshader", {"sun_way": SUN})
	_air(Color("D9E4EF"), Color("B9CBE6"), 0.60, Color("DCE6F0"), 0.006)
	_sun(SUN, Color("FFEFD8"), 0.62, 60.0)


func _half(h: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * h), Vector3.ZERO)


## Along a wall: x runs from a to b, z points into the yard.
func _along(h: int, a: Vector3, b: Vector3) -> float:
	var way := (b - a).normalized()
	_kit.frame = _half(h) * Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), a)
	return a.distance_to(b)


func _build() -> void:
	_block(Vector3(-16, -2, -18), Vector3(16, 0, 18))
	_ground()
	for h in 2:
		_docks(h)
		_corner(h)
		_office(h)
		_kit.frame = _half(h)
		_van(Vector3(5.3, 0, 2.6), 0.30)
		_belt(Vector3(-2.4, 0, 6.3), 5.6)
		_pallet(Vector3(-8.3, 0, 8.4), 1.85)
		_pallet(Vector3(7.7, 0, 7.6), 1.0)
		_cage(Vector3(-8.7, 0, -1.2), 0.15)
		_gallery()
	_kit.frame = Transform3D.IDENTITY
	_chute()
	_beyond()
	_snowfall()


func _ground() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for ix in 6:
		for iz in 7:
			var x := -X - 0.4 + ix * 3.68
			var z := -Z - 0.4 + iz * 4.0
			_flat(x, z, x + 3.68, z + 4.0, 0.0, ROAD if (ix + iz) % 2 else ROAD_B)
	for h in 2:
		_kit.frame = _half(h)
		# Snow left between the wheel tracks, thick near the walls.
		for spec: Array in [[8.9, 6.5, 1.9, 6.4], [9.4, -6.0, 1.3, 5.2], [-3.4, 12.6, 5.6, 1.2], [3.6, 11.6, 2.2, 1.3], [-0.2, 3.9, 1.6, 0.7], [3.1, -8.6, 1.5, 2.3], [-5.6, 3.6, 0.8, 1.9]]:
			_drift(Vector3(spec[0], 0.009, spec[1]), spec[2], spec[3])
		for t: float in [-0.75, 0.75]:
			for i in 9:
				var a := i / 9.0
				var b := (i + 1) / 9.0
				var p := Vector3(7.4 - a * 5.0 + t, 0.012, -11.8 + a * 11.0)
				var q := Vector3(7.4 - b * 5.0 + t, 0.012, -11.8 + b * 11.0)
				_kit.quad(p - Vector3(0.14, 0, 0), p + Vector3(0.14, 0, 0), q + Vector3(0.14, 0, 0), q - Vector3(0.14, 0, 0), Vector3.UP, SNOW_DIM if i % 2 else ROAD_B.darkened(0.12))
		_flat(-1.9, 10.9, 1.9, 11.08, 0.014, BLUE if h == 0 else ORANGE)
	_kit.frame = Transform3D.IDENTITY
	for i in 20:
		var a := TAU * i / 20.0
		var b := TAU * (i + 0.55) / 20.0
		_kit.quad(Vector3(cos(a), 0, sin(a)) * 2.35 + Vector3.UP * 0.014, Vector3(cos(b), 0, sin(b)) * 2.35 + Vector3.UP * 0.014, Vector3(cos(b), 0, sin(b)) * 2.75 + Vector3.UP * 0.014, Vector3(cos(a), 0, sin(a)) * 2.75 + Vector3.UP * 0.014, Vector3.UP, YELLOW)
	_kit.ground_shade = true


## A flat patch of snow with a wavy edge.
func _drift(at: Vector3, wide: float, deep: float) -> void:
	var n := 18
	var edge := PackedVector3Array()
	for i in n:
		var a := TAU * i / n
		var r := 1.0 + 0.16 * sin(a * 3.0 + at.x) + 0.10 * sin(a * 5.0 + at.z)
		edge.append(at + Vector3(cos(a) * wide * r, 0, sin(a) * deep * r))
	for i in n:
		_kit._tri(at, edge[i], edge[(i + 1) % n], Vector3.UP, SNOW_DIM)
		_kit._tri(at + Vector3.UP * 0.006, at.lerp(edge[i], 0.8) + Vector3.UP * 0.006, at.lerp(edge[(i + 1) % n], 0.8) + Vector3.UP * 0.006, Vector3.UP, SNOW)


func _snow_cap(low: Vector3, high: Vector3, thick := 0.16) -> void:
	_brick(Vector3(low.x - 0.05, high.y - 0.02, low.z - 0.05), Vector3(high.x + 0.05, high.y + thick, high.z + 0.05), SNOW, 0.07)


# --- Walls ------------------------------------------------------------------------------

func _wall(long: float, tall: float) -> void:
	_block(Vector3(-0.2, 0, -1.0), Vector3(long + 0.2, 10, 0))
	_kit.batch = "main"
	_brick(Vector3(0, 0, -0.6), Vector3(long, tall, 0), PANEL, 0.0)
	var n := int(long / 0.62)
	for i in n:
		_kit.box(Vector3((i + 0.5) * long / n, tall * 0.5 + 0.3, 0.025), Vector3(0.16, tall - 0.6, 0.05), PANEL_B, Basis.IDENTITY, 0.0)
	_brick(Vector3(0, 0, 0), Vector3(long, 0.5, 0.10), NAVY, 0.0)


func _docks(h: int) -> void:
	var long := _along(h, Vector3(X, 0, -Z), Vector3(X, 0, Z - CUT))
	_wall(long, 5.0)
	_kit.ground_shade = false
	_brick(Vector3(0, 4.35, 0), Vector3(long, 4.75, 0.10), RED, 0.0)
	_snow_cap(Vector3(0, 0, -0.6), Vector3(long, 5.0, 0.12), 0.24)
	_kit.ground_shade = true
	for i in 4:
		var x := 2.6 + i * 5.55
		var open := i in [1, 3]
		_kit.batch = "main"
		_brick(Vector3(x - 1.75, 0, 0), Vector3(x - 1.45, 3.3, 0.22), YELLOW, 0.02)
		_brick(Vector3(x + 1.45, 0, 0), Vector3(x + 1.75, 3.3, 0.22), YELLOW, 0.02)
		_brick(Vector3(x - 1.75, 3.05, 0), Vector3(x + 1.75, 3.35, 0.24), YELLOW, 0.02)
		if open:
			# A lit bay: warm back wall with shelves of parcels standing against it.
			_kit.batch = "glow"
			_kit.quad(Vector3(x - 1.45, 0.02, 0.055), Vector3(x + 1.45, 0.02, 0.055), Vector3(x + 1.45, 3.05, 0.055), Vector3(x - 1.45, 3.05, 0.055), Vector3.BACK, WARM.darkened(0.12))
			_kit.batch = "main"
			for r in 3:
				_kit.box(Vector3(x, 0.55 + r * 0.95, 0.08), Vector3(2.8, 0.07, 0.07), STEEL_DARK, Basis.IDENTITY, 0.0)
				var px := x - 1.3
				while px < x + 1.15:
					var w := _dice.randf_range(0.3, 0.6)
					var t := _dice.randf_range(0.28, 0.66)
					_kit.box(Vector3(px + w * 0.5, 0.59 + r * 0.95 + t * 0.5, 0.09), Vector3(w - 0.05, t, 0.09), [CARD, CARD_B, CARD_C][_dice.randi() % 3], Basis.IDENTITY, 0.0)
					px += w
		else:
			for r in 11:
				_kit.box(Vector3(x, 0.16 + r * 0.265, 0.07), Vector3(2.9, 0.235, 0.09), STEEL if r % 2 else SNOW_DIM, Basis.IDENTITY, 0.0)
		for e: float in [-1.15, 1.15]:
			_kit.box(Vector3(x + e, 0.42, 0.16), Vector3(0.24, 0.55, 0.16), INK, Basis.IDENTITY, 0.03)
		# Door canopy with snow on it. High enough to stay out of play and off the camera.
		_kit.ground_shade = false
		_kit.box(Vector3(x, 3.68, 0.62), Vector3(4.0, 0.16, 1.25), RED_DARK, Basis(Vector3.RIGHT, 0.10), 0.02)
		_kit.box(Vector3(x, 3.82, 0.62), Vector3(3.9, 0.15, 1.2), SNOW, Basis(Vector3.RIGHT, 0.10), 0.06)
		_kit.ground_shade = true
		_words(str(i + 1 + h * 4), Vector3(x + 2.35, 2.5, 0.07), 0.0, 150, SNOW)
	_lamp(Vector3(2.6 + 5.55, 2.4, 1.3), WARM, 0.9, 6.0)
	_lamp(Vector3(2.6 + 3 * 5.55, 2.4, 1.3), WARM, 0.9, 6.0)


func _corner(h: int) -> void:
	var long := _along(h, Vector3(X, 0, Z - CUT), Vector3(X - CUT, 0, Z))
	_wall(long, 6.2)
	_kit.ground_shade = false
	_snow_cap(Vector3(0, 0, -0.6), Vector3(long, 6.2, 0.12), 0.24)
	# The courier's mark: a winged parcel on a big round board.
	var mid := Vector3(long * 0.5, 3.7, 0.08)
	_kit.batch = "main"
	_kit.tube(mid, mid + Vector3.BACK * 0.12, 1.75, SNOW, 28)
	_kit.tube(mid + Vector3.BACK * 0.12, mid + Vector3.BACK * 0.18, 1.58, RED, 28)
	var front := mid + Vector3.BACK * 0.24
	_kit.box(front, Vector3(1.0, 0.86, 0.12), CARD_C, Basis.IDENTITY, 0.02)
	_kit.box(front + Vector3.BACK * 0.07, Vector3(0.2, 0.86, 0.03), RED_DARK, Basis.IDENTITY, 0.0)
	for e: float in [-1.0, 1.0]:
		for k in 3:
			_kit.box(front + Vector3(e * (0.80 - k * 0.07), 0.28 - k * 0.24, 0), Vector3(0.66 - k * 0.14, 0.15, 0.10), SNOW, Basis(Vector3.BACK, e * 0.30), 0.02)
	_kit.ground_shade = true
	_brick(Vector3(long * 0.5 - 1.5, 0, 0), Vector3(long * 0.5 + 1.5, 1.35, 0.5), CARD_B, 0.04)
	_block(Vector3(long * 0.5 - 1.5, 0, 0), Vector3(long * 0.5 + 1.5, 1.35, 0.5))
	_brick(Vector3(long * 0.5 - 0.1, 0.0, 0.5), Vector3(long * 0.5 + 0.1, 1.35, 0.515), TAPE, 0.0)
	_snow_cap(Vector3(long * 0.5 - 1.5, 0, 0), Vector3(long * 0.5 + 1.5, 1.35, 0.5), 0.10)


func _office(h: int) -> void:
	var tint := BLUE if h == 0 else ORANGE
	var long := _along(h, Vector3(X - CUT, 0, Z), Vector3(-X, 0, Z))
	_wall(long, 4.2)
	_kit.ground_shade = false
	# A pitched, snowed-over roof with two dormers above the office wall.
	_kit.quad(Vector3(-0.3, 4.1, 0.35), Vector3(long + 0.3, 4.1, 0.35), Vector3(long + 0.3, 7.0, -3.6), Vector3(-0.3, 7.0, -3.6), Vector3(0, 0.8, 0.6), SNOW)
	_brick(Vector3(-0.3, 3.96, -0.1), Vector3(long + 0.3, 4.14, 0.40), RED_DARK, 0.0)
	for i in 14:
		_kit.tube(Vector3(0.6 + i * 1.18, 3.96, 0.34), Vector3(0.6 + i * 1.18, 3.96 - 0.18 - 0.34 * absf(sin(i * 2.3)), 0.34), 0.055, SNOW_DIM.lightened(0.3), 5, 0.0)
	for x: float in [3.2, 13.4]:
		_brick(Vector3(x - 0.9, 4.4, -2.6), Vector3(x + 0.9, 6.1, -0.55), PANEL_B, 0.0)
		_kit.batch = "glow"
		_kit.quad(Vector3(x - 0.55, 4.8, -0.54), Vector3(x + 0.55, 4.8, -0.54), Vector3(x + 0.55, 5.8, -0.54), Vector3(x - 0.55, 5.8, -0.54), Vector3.BACK, WARM)
		_kit.batch = "main"
		_kit.box(Vector3(x, 5.3, -0.52), Vector3(0.07, 1.0, 0.05), NAVY, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			_kit.box(Vector3(x + e * 0.55, 6.35, -1.5), Vector3(1.35, 0.18, 2.4), SNOW, Basis(Vector3.BACK, -e * 0.55), 0.05)
	_kit.ground_shade = true
	# Wide sign, windows either side, team colour round the door behind the start.
	var door := X - CUT
	_brick(Vector3(door - 1.3, 0, 0), Vector3(door + 1.3, 2.75, 0.14), tint.darkened(0.25), 0.02)
	_brick(Vector3(door - 1.05, 0, 0.1), Vector3(door + 1.05, 2.5, 0.18), NAVY, 0.0)
	for e: float in [-0.5, 0.5]:
		_brick(Vector3(door + e - 0.4, 0.25, 0.16), Vector3(door + e + 0.4, 2.3, 0.22), PANEL_B, 0.02)
	_brick(Vector3(door - 3.4, 2.98, 0), Vector3(door + 3.4, 3.78, 0.16), RED, 0.03)
	_words("COURIER YARD", Vector3(door, 3.38, 0.18), 0.0, 100, SNOW)
	for x: float in [door - 3.6, door + 3.6, door + 7.2]:
		_kit.batch = "main"
		_brick(Vector3(x - 1.2, 1.0, 0), Vector3(x + 1.2, 2.5, 0.10), SNOW_DIM, 0.02)
		_kit.batch = "glow"
		_kit.quad(Vector3(x - 1.05, 1.14, 0.11), Vector3(x + 1.05, 1.14, 0.11), Vector3(x + 1.05, 2.36, 0.11), Vector3(x - 1.05, 2.36, 0.11), Vector3.BACK, WARM.darkened(0.08))
		_kit.batch = "main"
		for k: float in [-0.35, 0.35]:
			_kit.box(Vector3(x + k, 1.75, 0.13), Vector3(0.06, 1.22, 0.05), NAVY, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, 1.02, 0.14), Vector3(2.5, 0.12, 0.24), SNOW, Basis.IDENTITY, 0.04)


# --- Cover --------------------------------------------------------------------------------

## A red mail van, nose along +z.
func _van(at: Vector3, turn: float) -> void:
	var back := _kit.frame
	_kit.frame = back * Transform3D(Basis(Vector3.UP, turn), at)
	_solid(Vector3(0, 1.25, -0.45), Vector3(2.16, 2.5, 3.9))
	_hull(PackedVector3Array([Vector3(-1.08, 0, 1.5), Vector3(1.08, 0, 1.5), Vector3(-1.08, 2.3, 1.5), Vector3(1.08, 2.3, 1.5), Vector3(-1.0, 1.25, 2.6), Vector3(1.0, 1.25, 2.6), Vector3(-1.0, 0, 2.65), Vector3(1.0, 0, 2.65)]))
	_kit.batch = "props"
	_brick(Vector3(-1.06, 0.42, -2.4), Vector3(1.06, 2.42, 1.0), RED, 0.09)
	_brick(Vector3(-1.075, 1.02, -2.41), Vector3(1.075, 1.20, 1.0), SNOW, 0.0)
	_brick(Vector3(-1.04, 0.42, 0.95), Vector3(1.04, 1.32, 2.62), RED, 0.12)
	# Cab: sloped glass between the bonnet and the roof.
	_kit.quad(Vector3(-0.98, 1.30, 2.15), Vector3(0.98, 1.30, 2.15), Vector3(0.90, 2.26, 1.38), Vector3(-0.90, 2.26, 1.38), Vector3(0, 0.6, 1), GLASS)
	_kit.quad(Vector3(-0.98, 2.42, 0.95), Vector3(0.98, 2.42, 0.95), Vector3(0.92, 2.27, 1.42), Vector3(-0.92, 2.27, 1.42), Vector3(0, 1, 0.3), RED)
	for e: float in [-1.0, 1.0]:
		_kit.quad(Vector3(e * 1.03, 1.30, 0.95), Vector3(e * 1.03, 1.30, 2.16), Vector3(e * 0.93, 2.28, 1.40), Vector3(e * 1.03, 2.40, 0.95), Vector3(e, 0.1, 0), RED_DARK)
		_kit.quad(Vector3(e * 1.045, 1.40, 1.05), Vector3(e * 1.045, 1.40, 1.92), Vector3(e * 0.96, 2.16, 1.38), Vector3(e * 1.04, 2.16, 1.05), Vector3(e, 0.1, 0), GLASS)
		_kit.box(Vector3(e * 0.72, 0.86, 2.63), Vector3(0.36, 0.24, 0.06), WARM.lightened(0.4), Basis.IDENTITY, 0.02)
		_kit.box(Vector3(e * 0.52, 1.30, -2.42), Vector3(0.96, 1.62, 0.05), RED_DARK, Basis.IDENTITY, 0.02)
		_kit.box(Vector3(e * 1.18, 1.52, 1.75), Vector3(0.14, 0.30, 0.10), INK, Basis.IDENTITY, 0.02)
		for z: float in [-1.55, 1.65]:
			_kit.tube(Vector3(e * 0.82, 0.40, z), Vector3(e * 1.09, 0.40, z), 0.40, INK, 16)
			_kit.tube(Vector3(e * 1.09, 0.40, z), Vector3(e * 1.11, 0.40, z), 0.20, STEEL, 10)
		var mark := Vector3(e * 1.07, 1.72, -0.7)
		_kit.box(mark, Vector3(0.03, 0.52, 0.62), CARD_C, Basis.IDENTITY, 0.0)
		_kit.box(mark, Vector3(0.05, 0.52, 0.12), SNOW, Basis.IDENTITY, 0.0)
		for k in 3:
			_kit.box(mark + Vector3(0, 0.15 - k * 0.15, -0.62 + k * 0.05), Vector3(0.03, 0.08, 0.5 - k * 0.1), SNOW, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(0, 0.46, 2.62), Vector3(2.0, 0.24, 0.16), STEEL_DARK, Basis.IDENTITY, 0.04)
	_kit.box(Vector3(0, 2.50, -0.72), Vector3(2.0, 0.18, 3.2), SNOW, Basis.IDENTITY, 0.08)
	_kit.box(Vector3(0, 1.36, 2.36), Vector3(1.7, 0.10, 0.42), SNOW, Basis.IDENTITY, 0.05)
	_kit.frame = back


## A waist-high roller belt with parcels riding on it.
func _belt(at: Vector3, long: float) -> void:
	# Bevelled ends: a square corner nudged fighters into the floor as they slid round it.
	var shape := PackedVector3Array()
	for e: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			for y: float in [0.0, 1.02]:
				shape.append(at + Vector3(e * (long * 0.5 - 0.22), y, s * 0.5))
				shape.append(at + Vector3(e * long * 0.5, y, s * 0.28))
	_hull(shape)
	_kit.batch = "props"
	_brick(at + Vector3(-long * 0.5, 0.74, -0.5), at + Vector3(long * 0.5, 0.96, -0.40), YELLOW, 0.02)
	_brick(at + Vector3(-long * 0.5, 0.74, 0.40), at + Vector3(long * 0.5, 0.96, 0.5), YELLOW, 0.02)
	_brick(at + Vector3(-long * 0.5, 0.80, -0.40), at + Vector3(long * 0.5, 0.92, 0.40), INK, 0.0)
	var n := int(long / 0.28)
	for i in n:
		_kit.tube(at + Vector3((i + 0.5) * long / n - long * 0.5, 0.93, -0.40), at + Vector3((i + 0.5) * long / n - long * 0.5, 0.93, 0.40), 0.05, STEEL, 6)
	for i in 4:
		var x := (i - 1.5) * (long - 0.7) / 3.0
		_kit.box(at + Vector3(x, 0.37, 0), Vector3(0.12, 0.74, 0.86), STEEL_DARK, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3(x, 0.05, 0), Vector3(0.34, 0.10, 1.0), STEEL_DARK, Basis.IDENTITY, 0.0)
	# Side skirts, so what stops a shot also looks solid.
	_brick(at + Vector3(-long * 0.5 + 0.05, 0.14, -0.44), at + Vector3(long * 0.5 - 0.05, 0.76, 0.44), PANEL, 0.0)
	for x: float in [-2.0, 0.35, 1.7]:
		_parcel(at + Vector3(x, 0.98, 0.02), Vector3(0.62, 0.42, 0.5) * (1.0 if x < 1.0 else 0.8), 0.12 * x)
		_solid(at + Vector3(x, 1.19, 0.02), Vector3(0.62, 0.42, 0.5) * (1.0 if x < 1.0 else 0.8))


func _parcel(foot: Vector3, size: Vector3, turn: float, snow := false) -> void:
	var spin := Basis(Vector3.UP, turn)
	var tint: Color = [CARD, CARD_B, CARD_C][_dice.randi() % 3]
	var mid := foot + Vector3.UP * size.y * 0.5
	_kit.box(mid, size, tint, spin, 0.025)
	_kit.box(mid, Vector3(size.x * 0.16, size.y + 0.012, size.z + 0.012), TAPE, spin, 0.0)
	_kit.box(mid + spin * Vector3(size.x * 0.28, size.y * 0.1, size.z * 0.5 + 0.006), Vector3(size.x * 0.24, size.y * 0.28, 0.01), SNOW, spin, 0.0)
	_kit.box(mid + spin * Vector3(-size.x * 0.28, size.y * 0.1, -size.z * 0.5 - 0.006), Vector3(size.x * 0.24, size.y * 0.28, 0.01), SNOW, spin, 0.0)
	if snow:
		_kit.box(foot + Vector3.UP * (size.y + 0.05), Vector3(size.x * 1.02, 0.13, size.z * 1.02), SNOW, spin, 0.05)


## Parcels stacked tight on a pallet, up to a given height.
func _pallet(at: Vector3, tall: float) -> void:
	const W := 1.7
	_block(at - Vector3(W, 0, W) * 0.5, at + Vector3(W * 0.5, tall, W * 0.5))
	_kit.batch = "props"
	for k in 3:
		_kit.box(at + Vector3((k - 1) * 0.72, 0.07, 0), Vector3(0.18, 0.14, W + 0.1), CARD_B.darkened(0.25), Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * 0.17, Vector3(W + 0.1, 0.06, W + 0.1), CARD_B.darkened(0.1), Basis.IDENTITY, 0.0)
	var rows := maxi(1, roundi((tall - 0.2) / 0.82))
	var each := (tall - 0.2) / rows
	for r in rows:
		var split := r % 2 == 0
		for i in 2:
			for j in 2:
				var w := (1.0 if i == 0 else 0.68) if split else (0.68 if i == 0 else 1.0)
				var x := (-0.84 + w * 0.5) if i == 0 else (0.84 - w * 0.5)
				_parcel(at + Vector3(x, 0.2 + r * each, (j - 0.5) * 0.84), Vector3(w - 0.02, each - 0.015, 0.82), 0.0, r == rows - 1)


## A tall roller cage full of post bags.
func _cage(at: Vector3, turn: float) -> void:
	var spin := Basis(Vector3.UP, turn)
	_solid(at + Vector3.UP * 0.95, Vector3(1.5, 1.9, 1.1), spin)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.22, Vector3(1.5, 0.10, 1.1), STEEL_DARK, spin, 0.0)
	for ex: float in [-0.7, 0.7]:
		for ez: float in [-0.5, 0.5]:
			var p := at + spin * Vector3(ex, 0, ez)
			_kit.tube(p + Vector3.UP * 0.1, p + Vector3.UP * 1.9, 0.035, STEEL, 6)
			_kit.tube(p + spin * Vector3(-0.05, 0.09, 0), p + spin * Vector3(0.05, 0.09, 0), 0.09, INK, 8)
	for y: float in [0.75, 1.3, 1.88]:
		for ez: float in [-0.5, 0.5]:
			_kit.box(at + spin * Vector3(0, y, ez), Vector3(1.44, 0.045, 0.045), STEEL, spin, 0.0)
		for ex: float in [-0.7, 0.7]:
			_kit.box(at + spin * Vector3(ex, y, 0), Vector3(0.045, 0.045, 1.0), STEEL, spin, 0.0)
	for r in 3:
		for i in 2:
			_kit.box(at + spin * Vector3((i - 0.5) * 0.66, 0.52 + r * 0.50, 0), Vector3(0.68, 0.54, 0.92), [PANEL_B, SNOW_DIM, RED_DARK][(r + i) % 3], spin * Basis(Vector3.BACK, 0.06 * (i * 2 - 1)), 0.14)


# --- The chute ------------------------------------------------------------------------------

## A spiral slide round a post, fed from both sides, emptying into a round bin.
func _chute() -> void:
	_pillar(Vector3.ZERO, 1.62, 1.22)
	_pillar(Vector3.ZERO, 0.46, 9.0)
	_kit.batch = "main"
	_kit.tube(Vector3.ZERO, Vector3(0, 0.20, 0), 1.64, STEEL_DARK, 24)
	_kit.tube(Vector3(0, 0.20, 0), Vector3(0, 1.10, 0), 1.55, YELLOW, 24)
	_kit.tube(Vector3(0, 1.06, 0), Vector3(0, 1.22, 0), 1.64, STEEL_DARK, 24)
	for i in 12:
		var a := TAU * i / 12.0
		_kit.box(Vector3(cos(a), 0, sin(a)) * 1.56 + Vector3.UP * 0.63, Vector3(0.06, 0.84, 0.36), INK, Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, 0.5), 0.0)
	_kit.batch = "props"
	for i in 9:
		var a := TAU * i / 9.0
		_parcel(Vector3(cos(a), 0, sin(a)) * 1.02 + Vector3.UP * 1.10, Vector3(0.5, 0.26 + 0.12 * (i % 3), 0.42), a)
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.tube(Vector3(0, 1.1, 0), Vector3(0, 9.0, 0), 0.34, STEEL, 14)
	for y: float in [2.6, 5.0, 7.4]:
		_kit.tube(Vector3(0, y, 0), Vector3(0, y + 0.18, 0), 0.44, STEEL_DARK, 14)
	const TURNS := 2.5
	const N := 60
	const IN := 0.42
	const OUT := 1.75
	for i in N:
		var a := TAU * TURNS * i / N
		var b := TAU * TURNS * (i + 1) / N
		var ya := lerpf(2.55, 8.1, float(i) / N)
		var yb := lerpf(2.55, 8.1, float(i + 1) / N)
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var p := [da * IN + Vector3.UP * ya, db * IN + Vector3.UP * yb, db * OUT + Vector3.UP * (yb + 0.10), da * OUT + Vector3.UP * (ya + 0.10)]
		_kit.quad(p[0], p[1], p[2], p[3], Vector3.UP, STEEL if i % 2 else SNOW_DIM)
		_kit.quad(p[0], p[1], p[2], p[3], Vector3.DOWN, RED_DARK)
		var lip := Vector3.UP * 0.42
		_kit.quad(p[3], p[2], p[2] + lip, p[3] + lip, da, RED)
		_kit.quad(p[3], p[2], p[2] + lip, p[3] + lip, -da, RED_DARK)
		_kit.quad(p[3] + lip, p[2] + lip, p[2] + lip - db * 0.09, p[3] + lip - da * 0.09, Vector3.UP, SNOW)
		if i % 7 == 3:
			_kit.batch = "props"
			_parcel(da * 1.12 + Vector3.UP * (ya + 0.15), Vector3(0.5, 0.34, 0.40), -a)
			_kit.batch = "main"
	# Round head house with a snow cone on top.
	_kit.tube(Vector3(0, 8.3, 0), Vector3(0, 10.3, 0), 2.1, RED, 20)
	_kit.tube(Vector3(0, 8.9, 0), Vector3(0, 9.3, 0), 2.13, SNOW, 20)
	_kit.tube(Vector3(0, 10.3, 0), Vector3(0, 11.7, 0), 2.45, SNOW, 20, 0.12)
	_kit.tube(Vector3(0, 10.2, 0), Vector3(0, 10.32, 0), 2.45, RED_DARK, 20)
	_kit.tube(Vector3(0, 11.6, 0), Vector3(0, 12.7, 0), 0.05, STEEL_DARK, 6)
	_kit.batch = "glow"
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var way := Vector3(cos(a), 0, sin(a))
		_kit.box(way * 2.08 + Vector3.UP * 9.75, Vector3(0.06, 0.5, 0.6), WARM, Basis(Vector3.UP, -a), 0.0)
	_kit.batch = "main"
	_kit.ground_shade = true


## A covered belt climbing from the dock roof to the head of the chute.
func _gallery() -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	var a := Vector3(12.0, 5.7, -3.2)
	var b := Vector3(1.6, 9.0, -0.3)
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var turn := Basis(way, side.cross(way).normalized(), side)
	var mid := (a + b) * 0.5
	var long := a.distance_to(b)
	_kit.box(mid, Vector3(long, 1.25, 1.4), PANEL, turn, 0.0)
	_kit.box(mid + turn.y * -0.66, Vector3(long, 0.14, 1.56), YELLOW, turn, 0.0)
	_kit.box(mid + turn.y * 0.74, Vector3(long, 0.24, 1.62), SNOW, turn, 0.06)
	_kit.batch = "glow"
	for i in 6:
		for e: float in [-1.0, 1.0]:
			_kit.box(mid + way * (i - 2.5) * 1.7 + turn.z * e * 0.71 + turn.y * 0.1, Vector3(0.9, 0.42, 0.03), WARM.darkened(0.1), turn, 0.0)
	_kit.batch = "main"
	# One trestle, standing outside the wall line so it blocks nothing.
	for e: float in [-0.6, 0.6]:
		_kit.tube(Vector3(11.2, 4.9, -3.0 + e * 1.4), Vector3(11.2, 5.6, -3.0 + e), 0.09, STEEL_DARK, 6)
	_kit.ground_shade = true


# --- Around ------------------------------------------------------------------------------------

func _beyond() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.quad(Vector3(-400, -0.6, -400), Vector3(400, -0.6, -400), Vector3(400, -0.6, 400), Vector3(-400, -0.6, 400), Vector3.UP, SNOW)
	for h in 2:
		_kit.frame = _half(h)
		# Warehouse bodies behind the docks with saw-tooth roofs.
		_brick(Vector3(X + 0.6, -0.6, -Z - 6), Vector3(X + 13, 5.0, Z - CUT - 1), PANEL, 0.0)
		for i in 5:
			var z := -Z - 6 + i * 5.3
			_kit.quad(Vector3(X + 0.8, 5.0, z), Vector3(X + 13, 5.0, z), Vector3(X + 13, 7.4, z + 5.0), Vector3(X + 0.8, 7.4, z + 5.0), Vector3(0, 1, -0.5), SNOW)
			_kit.quad(Vector3(X + 0.8, 5.0, z + 5.05), Vector3(X + 13, 5.0, z + 5.05), Vector3(X + 13, 7.4, z + 5.05), Vector3(X + 0.8, 7.4, z + 5.05), Vector3.BACK, GLASS.lightened(0.2))
			_kit._tri(Vector3(X + 0.8, 5.0, z), Vector3(X + 0.8, 5.0, z + 5.0), Vector3(X + 0.8, 7.4, z + 5.0), Vector3.LEFT, PANEL_B)
		# Town roofs, pines and white mountains.
		for i in 9:
			var at := Vector3(-34 + i * 8.6, -0.6, 30 + 7 * (i % 3))
			_cottage(at, 5.5 + (i * 7) % 4, [CARD_C, PANEL_B, RED_DARK, SNOW_DIM][i % 4])
		for i in 16:
			var a := PI * i / 16.0 + 0.1
			_pine(Vector3(cos(a) * (38 + 9 * (i % 3)), -0.6, sin(a) * (46 + 7 * (i % 2))), 7.0 + (i * 5) % 5)
		for i in 7:
			var a := PI * i / 7.0 + 0.2
			_peak(Vector3(cos(a), 0, sin(a)) * 210.0, 60.0 + 16.0 * (i % 3), 54.0 + 21.0 * ((i * 2) % 3))
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = true


func _cottage(at: Vector3, tall: float, tint: Color) -> void:
	_brick(at - Vector3(3, 0, 3), at + Vector3(3, tall, 3), tint, 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.quad(at + Vector3(-3.5, tall - 0.2, e * 3.6), at + Vector3(3.5, tall - 0.2, e * 3.6), at + Vector3(3.5, tall + 3.0, 0), at + Vector3(-3.5, tall + 3.0, 0), Vector3(0, 1, e), SNOW)
		_kit._tri(at + Vector3(e * 3.0, tall, -3), at + Vector3(e * 3.0, tall, 3), at + Vector3(e * 3.0, tall + 2.7, 0), Vector3(e, 0, 0), tint)
		for x: float in [-1.5, 1.5]:
			_kit.box(at + Vector3(x, tall - 1.7, e * 3.02), Vector3(1.0, 1.2, 0.05), WARM if x * e > 0.0 else GLASS, Basis.IDENTITY, 0.0)
	_brick(at + Vector3(1.2, tall + 1, 0.6), at + Vector3(2.0, tall + 3.8, 1.4), RED_DARK, 0.0)


func _pine(at: Vector3, tall: float) -> void:
	for k in 3:
		var y := tall * (0.12 + k * 0.27)
		_kit.tube(at + Vector3.UP * y, at + Vector3.UP * (y + tall * 0.42), tall * (0.25 - k * 0.06), Color("3E6468"), 8, 0.0, false)
		_kit.tube(at + Vector3.UP * (y + tall * 0.15), at + Vector3.UP * (y + tall * 0.44), tall * (0.17 - k * 0.04), SNOW, 8, 0.0, false)


func _peak(at: Vector3, wide: float, tall: float) -> void:
	_kit.tube(at - Vector3.UP * 5, at + Vector3.UP * tall * 0.55, wide, Color("9DB4CC"), 7, wide * 0.42, false)
	_kit.tube(at + Vector3.UP * tall * 0.55, at + Vector3.UP * tall, wide * 0.42, SNOW, 7, 0.0, false)


func _snowfall() -> void:
	var fall := GPUParticles3D.new()
	fall.amount = 520
	fall.lifetime = 7.0
	fall.preprocess = 7.0
	fall.position = Vector3(0, 9, 0)
	fall.visibility_aabb = AABB(Vector3(-16, -11, -18), Vector3(32, 14, 36))
	var rule := ParticleProcessMaterial.new()
	rule.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rule.emission_box_extents = Vector3(13, 1.5, 16)
	rule.direction = Vector3(0.25, -1, 0.1)
	rule.spread = 14.0
	rule.initial_velocity_min = 0.9
	rule.initial_velocity_max = 1.6
	rule.gravity = Vector3(0.05, -0.05, 0)
	rule.scale_min = 0.6
	rule.scale_max = 1.4
	fall.process_material = rule
	var flake := QuadMesh.new()
	flake.size = Vector2(0.045, 0.045)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_color = Color("F6FAFF")
	flake.material = look
	fall.draw_pass_1 = flake
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)
