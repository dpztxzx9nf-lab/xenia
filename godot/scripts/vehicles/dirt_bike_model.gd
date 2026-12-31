extends "res://scripts/vehicles/vehicle_model.gd"
## The dirt bike: one seat, a slim tank, tall forks that steer, and a swingarm with a single shock.

const LOOKS := {
	"town_patrol": {
		"body": Color("F2C40F"), "deep": Color("2B2A33"), "stripe": Color("FFF4D6"), "seat": Color("2B2A33"), "seat_deep": Color("1D1C24"),
		"rim": Color("2B2A33"), "spoke": Color("D5DAE0"), "cap": Color("F2C40F"),
	},
	"mountain_trail": {
		"body": Color("F2601B"), "deep": Color("FFF4D6"), "stripe": Color("FFF4D6"), "seat": Color("2B2A33"), "seat_deep": Color("1D1C24"),
		"rim": Color("F2B51D"), "spoke": Color("E4E8EC"), "cap": Color("F2601B"),
	},
	"desert_baja": {
		"body": Color("1597A8"), "deep": Color("FF7A1F"), "stripe": Color("FFF0D2"), "seat": Color("8A3F22"), "seat_deep": Color("66301C"),
		"rim": Color("FFF0D2"), "spoke": Color("A7AFBA"), "cap": Color("FF7A1F"),
	},
	"harbor_utility": {
		"body": Color("D9202E"), "deep": Color("1E3F68"), "stripe": Color("FFF4D6"), "seat": Color("1E3F68"), "seat_deep": Color("162F4F"),
		"rim": Color("E8EEF2"), "spoke": Color("A7AFBA"), "cap": Color("1E3F68"),
	},
}
const RAKE := 0.45  # Radians the forks lie back from upright.
const HEAD := Vector3(0, 1.02, -0.43)  # Where they turn.
const PIVOT := Vector3(0, 0.46, 0.17)  # Of the swingarm.
const SHOCK := Vector3(0, 0.84, 0.26)
const GRIP := Vector3(0.33, 0.245, 0.155)  # From the head, along the forks.
const PEG := Vector3(0.20, 0.43, 0.16)
const RIM_SHARE := 0.80  # How much of a wheel's height is left on a flat.
const HIPS := Vector3(0, 1.13, 0.14)  # Of a seated rider.
const EYE_SHARE := 0.5  # Of the rider's moving about, for the view from the seat.

var rider := Transform3D.IDENTITY  # How far whoever rides it has moved from sitting still.
var _forks := Node3D.new()  # Turns with the bars.
var _slider: Node3D  # The lower legs, which ride up and down with the wheel.
var _swing: Node3D
var _shock: Node3D
var _stand: MeshInstance3D
var _straight := Transform3D(Basis(Vector3.RIGHT, RAKE), HEAD)


func _init() -> void:
	super()
	hub.add_child(_forks)


func looks() -> Dictionary:
	return LOOKS


func _lay_out() -> void:
	_seat_at(Vector2(0.575, -0.02), -0.14)
	cockpit = Transform3D(Basis.IDENTITY, Vector3(0.363, 0.135, -0.20))
	lamps = [Vector3(0, 1.05, -0.665)]
	tail_at = Vector3(0, 0.35, 1.6)
	_forks.transform = _straight


## On a bike the seat is over the middle.
func seat_place(_seat: int) -> Transform3D:
	return rider * Transform3D(seating.basis, seating * Vector3(0, SEATS[0].y, SEATS[0].z))


func eye(_seat: int) -> Vector3:
	var still := seating * (Vector3(0, SEATS[0].y, SEATS[0].z) + EYE + Vector3(0, -0.06, 0.02))
	return still.lerp(rider * still, EYE_SHARE)


func dash_point() -> Vector3:
	return _forks.transform * Vector3(0, 0.16, 0.06)


func rim_centre() -> Vector3:
	return _forks.transform * Vector3(0, GRIP.y, GRIP.z)


## The end of the bars nearest that side. Its y runs along the grip, to the left.
func rim_point(angle: float) -> Transform3D:
	var side := 1.0 if cos(angle) > 0.0 else -1.0
	var turned := _forks.transform * Transform3D(Basis(Vector3.RIGHT, -RAKE), Vector3(GRIP.x * side, GRIP.y, GRIP.z))
	return turned * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)


func driver_limbs() -> Array:
	var limbs: Array = []
	for one: Array in [["r", 0.0, 1.0], ["l", PI, -1.0]]:
		var side: float = one[2]
		var grip := rim_point(one[1]).origin
		limbs.append(["upperarm_" + one[0], "lowerarm_" + one[0], "hand_" + one[0], grip + Vector3(0, 0.035, 0.07), Vector3(side * 0.75, 1.25, 0.25)])
		# Feet on the pegs, knees against the tank.
		limbs.append(["thigh_" + one[0], "calf_" + one[0], "foot_" + one[0], PEG * Vector3(side, 1, 1) + Vector3(0, 0.10, 0.03), Vector3(side * 0.42, 1.05, -0.75)])
	return limbs


# What moves

func pose_wheels(heights: Array[float], steer: float, spins: Array[float], flats: Array = []) -> void:
	_forks.transform = _straight * Transform3D(Basis(Vector3.UP, -steer), Vector3.ZERO)
	var flat: Array[float] = [1.0, 1.0]
	for i in mini(2, flats.size()):
		# Wire wheels do not fold: a flat lets the bike down onto the rim.
		flat[i] = maxf(float(flats[i]), RIM_SHARE)
	# The front wheel slides along the forks, so it moves back as it comes up.
	var front := heights[0] - wheels[0].y * (1.0 - flat[0])
	var axle := _straight.affine_inverse() * (wheels[0] + Vector3(0, front, front * tan(RAKE)))
	var upright := _forks.basis * Basis(Vector3.RIGHT, -RAKE)
	_wheels[0].transform = Transform3D(upright, _forks.transform * axle)
	_slider.position = axle
	var rear := wheels[1] + Vector3(0, heights[1] - wheels[1].y * (1.0 - flat[1]), 0)
	_wheels[1].position = rear
	for i in 2:
		var tyre := _wheels[i].get_child(0) as Node3D
		tyre.basis = _rolled(-spins[i], flat[i])
	_span(_swing, PIVOT, rear)
	_span(_shock, SHOCK, PIVOT.lerp(rear, 0.42) + Vector3(0, 0.05, 0))
	cabin.transform = _forks.transform * _straight.affine_inverse() * cockpit


## There is no steering wheel; the bars turn with the forks.
func pose_dash(_rim_turn: float, speed: float, fuel: float) -> void:
	super.pose_dash(0.0, speed, fuel)


func show_parked(on: bool) -> void:
	super.show_parked(on)
	_stand.visible = on


static func _span(part: Node3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	part.transform = Transform3D(Basis(Vector3.RIGHT, along, Vector3.RIGHT.cross(along.normalized())), from)


# Shapes

func _draw_body(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	var accent: Color = _look["deep"]
	# Frame: a backbone, a cradle under the engine, and a tail to carry the seat.
	kit.tube(_straight * Vector3(0, -0.10, 0), _straight * Vector3(0, 0.08, 0), 0.042, FRAME, 14)
	kit.pipe([Vector3(0, 1.00, -0.42), Vector3(0, 0.90, 0.0), Vector3(0, 0.80, 0.22), Vector3(0, 0.44, 0.19)], 0.034, FRAME)
	for side: float in [-1.0, 1.0]:
		kit.pipe([Vector3(side * 0.02, 0.94, -0.42), Vector3(side * 0.09, 0.42, -0.24), Vector3(side * 0.10, 0.33, -0.10), Vector3(side * 0.10, 0.34, 0.14), Vector3(side * 0.08, 0.48, 0.20)], 0.022, FRAME)
		kit.pipe([Vector3(side * 0.05, 0.84, 0.18), Vector3(side * 0.08, 0.91, 0.55), Vector3(side * 0.06, 0.95, 0.82)], 0.018, FRAME)
		kit.pipe([Vector3(side * 0.08, 0.52, 0.20), Vector3(side * 0.085, 0.88, 0.50)], 0.016, FRAME)
		# Pegs.
		kit.tube(Vector3(side * 0.08, 0.41, 0.16), Vector3(side * 0.27, 0.42, 0.16), 0.018, METAL, 10)
		kit.box(Vector3(side * 0.22, 0.437, 0.16), Vector3(0.10, 0.016, 0.055), FRAME, Basis.IDENTITY, 0.0)
		# Shrouds sweep forward from the tank past the radiators.
		var low := func(z: float) -> float: return _along([[-0.50, 0.84], [-0.36, 0.70], [-0.12, 0.76], [0.06, 0.87]], z)
		var high := func(z: float) -> float: return _along([[-0.50, 0.93], [-0.36, 1.01], [-0.12, 1.02], [0.06, 0.99]], z)
		var out := func(z: float, y: float) -> float: return 0.165 - 0.05 * smoothstep(-0.20, 0.08, z) + 0.022 * smoothstep(-0.30, -0.50, z) - 0.5 * pow(y - 0.90, 2.0)
		kit.side(side, Shapes.stops(-0.50, 0.06, [], 0.05), low, high, out, 0.016, paint)
		var flash := func(z: float, y: float) -> float: return float(out.call(z, y)) + 0.004
		kit.side(side, Shapes.stops(-0.40, 0.0, [], 0.05), func(z: float) -> float: return lerpf(low.call(z), high.call(z), 0.30), func(z: float) -> float: return lerpf(low.call(z), high.call(z), 0.52), flash, 0.008, accent)
		kit.box(Vector3(side * 0.115, 0.82, -0.37), Vector3(0.09, 0.24, 0.05), TRIM, Basis(Vector3.RIGHT, 0.15), 0.01)
		# Side plates under the seat.
		var tall := func(z: float) -> float: return _along([[0.20, 0.92], [0.45, 0.93], [0.72, 0.945]], z)
		var foot := func(z: float) -> float: return _along([[0.20, 0.72], [0.40, 0.66], [0.72, 0.85]], z)
		kit.side(side, Shapes.stops(0.20, 0.72, [], 0.06), foot, tall, func(_z: float, y: float) -> float: return 0.128 - 0.6 * pow(y - 0.82, 2.0), 0.014, _look["stripe"])
	# Tank and seat run together in one slim line.
	kit.shell(Transform3D.IDENTITY, [[-0.35, 0.045, 0.040, 1.010], [-0.31, 0.095, 0.085, 1.000], [-0.16, 0.135, 0.125, 0.990], [-0.02, 0.125, 0.110, 0.965], [0.10, 0.085, 0.080, 0.945]], paint, 2.8)
	kit.turned(Vector3(0, 1.115, -0.17), [[-0.012, 0.02], [0.0, 0.034], [0.012, 0.02]], METAL, 14)
	kit.tube(Vector3(0, 1.09, -0.17), Vector3(0, 1.128, -0.17), 0.036, FRAME, 16)
	kit.shell(Transform3D.IDENTITY, [[-0.05, 0.05, 0.015, 1.055], [0.02, 0.085, 0.035, 1.025], [0.16, 0.110, 0.045, 0.985], [0.44, 0.125, 0.045, 0.970], [0.70, 0.105, 0.040, 0.985], [0.80, 0.06, 0.020, 1.000]], _look["seat"], 3.4)
	# The tail kicks up behind it.
	kit.deck([[0.56, 0.105, 0.930, 0.010, 0.020], [0.78, 0.110, 0.950, 0.016, 0.022], [0.98, 0.095, 0.995, 0.018, 0.020], [1.14, 0.055, 1.045, 0.010, 0.014]], paint)
	kit.box(Vector3(0, 0.86, 0.93), Vector3(0.15, 0.09, 0.014), CREAM, Basis(Vector3.RIGHT, 0.35), 0.0)
	# Engine: a round case, a finned barrel leaning forward, and a guard underneath.
	kit.turned(Vector3(0, 0.46, 0.04), [[-0.135, 0.06], [-0.125, 0.115], [-0.06, 0.135], [0.06, 0.135], [0.125, 0.115], [0.135, 0.06]], METAL, 22)
	kit.box(Vector3(0, 0.46, -0.10), Vector3(0.20, 0.20, 0.18), METAL.darkened(0.15), Basis.IDENTITY, 0.03)
	var barrel := Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, 0.56, -0.08))
	for i in 6:
		kit.box(barrel * Vector3(0, i * 0.036, 0), Vector3(0.20, 0.019, 0.20), METAL, barrel.basis, 0.0)
	kit.box(barrel * Vector3(0, 0.10, 0), Vector3(0.15, 0.24, 0.15), TRIM, barrel.basis, 0.02)
	kit.box(barrel * Vector3(0, 0.24, 0), Vector3(0.17, 0.07, 0.18), accent if accent != FRAME else RED, barrel.basis, 0.02)
	kit.box(Vector3(0, 0.305, -0.02), Vector3(0.24, 0.025, 0.36), METAL, Basis.IDENTITY, 0.008)
	# The exhaust loops round the front and ends in a fat silencer.
	kit.pipe([Vector3(0.03, 0.70, -0.20), Vector3(0.06, 0.66, -0.33), Vector3(0.13, 0.50, -0.30), Vector3(0.155, 0.55, 0.05), Vector3(0.150, 0.74, 0.36), Vector3(0.150, 0.77, 0.46)], 0.025, METAL)
	kit.shell(Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.155, 0.765, 0.44)), [[0.0, 0.028, 0.030], [0.04, 0.050, 0.060], [0.36, 0.050, 0.060], [0.42, 0.032, 0.036], [0.421, 0.018, 0.020]], METAL.lightened(0.2), 2.6)
	if variant in ["mountain_trail", "harbor_utility"]:
		# A roll strapped to the tail.
		kit.turned(Vector3(0, 1.085, 0.86), [[-0.20, 0.03], [-0.19, 0.075], [0.19, 0.075], [0.20, 0.03]], Color("8A5A32") if variant == "mountain_trail" else Color("F2B51D"), 16)
		for x: float in [-0.10, 0.10]:
			kit.turned(Vector3(x, 1.085, 0.86), [[-0.014, 0.079], [0.014, 0.079]], FRAME, 16)


## The bars and everything that turns with them, along the forks: -Y runs down to the axle.
func _draw_rim(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	for y: float in [0.115, -0.115]:
		kit.box(Vector3(0, y, -0.035), Vector3(0.25, 0.035, 0.11), METAL, Basis.IDENTITY, 0.012)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.095, 0.14, -0.045), Vector3(side * 0.095, -0.46, -0.045), 0.023, METAL.lightened(0.15), 14)
		# Bars, grips, levers and hand guards.
		kit.pipe([Vector3(0, 0.155, 0.02), Vector3(side * 0.11, 0.155, 0.02), Vector3(side * 0.19, 0.225, 0.075), Vector3(side * 0.42, 0.245, 0.170)], 0.0135, METAL)
		kit.tube(Vector3(side * 0.27, 0.235, 0.108), Vector3(side * 0.425, 0.246, 0.172), 0.0195, RUBBER, 12)
		kit.pipe([Vector3(side * 0.24, 0.235, 0.075), Vector3(side * 0.30, 0.225, 0.045), Vector3(side * 0.40, 0.230, 0.085)], 0.007, METAL, false, 6)
		kit.pipe([Vector3(side * 0.22, 0.225, 0.06), Vector3(side * 0.33, 0.225, -0.015), Vector3(side * 0.435, 0.245, 0.06), Vector3(side * 0.435, 0.246, 0.165)], 0.012, FRAME, false, 8)
		kit.box(Vector3(side * 0.345, 0.235, 0.005), Vector3(0.17, 0.10, 0.018), paint, Basis(Vector3.UP, side * -0.28), 0.006)
	kit.tube(Vector3(-0.17, 0.215, 0.062), Vector3(0.17, 0.215, 0.062), 0.024, _look["stripe"], 12)
	# The rest is easier to place in the bike's own space.
	kit.frame = _straight.affine_inverse()
	var face := Basis(Vector3.RIGHT, -DIAL_LEAN)
	kit.shell(Transform3D(face, cockpit * Vector3(-0.363, 1.082, -0.276)), [[-0.055, 0.165, 0.080], [-0.010, 0.180, 0.095], [-0.003, 0.175, 0.090]], FRAME, 5.0)
	# Number plate with the lamp set in it.
	var plate := Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(0, 1.08, -0.60))
	kit.shell(Transform3D(plate.basis * Basis(Vector3.RIGHT, PI * 0.5), plate.origin), [[-0.15, 0.10, 0.018], [-0.12, 0.135, 0.028], [0.06, 0.150, 0.030], [0.13, 0.085, 0.022]], _look["stripe"], 4.0)
	kit.shell(Transform3D(Basis.IDENTITY, lamps[0]), [[0.05, 0.05, 0.05], [0.02, 0.078, 0.078], [-0.012, 0.078, 0.078], [-0.013, 0.064, 0.064]], FRAME, 2.0)
	# A high beak of a mudguard.
	kit.deck([[-0.36, 0.055, 0.800, 0.012, 0.016], [-0.52, 0.085, 0.840, 0.018, 0.018], [-0.78, 0.100, 0.850, 0.022, 0.018], [-1.00, 0.085, 0.810, 0.020, 0.016], [-1.15, 0.045, 0.765, 0.010, 0.012]], paint)
	kit.frame = Transform3D.IDENTITY


func _build_rim() -> void:
	column.transform = Transform3D.IDENTITY
	column.reparent(_forks, false)
	rim = _hold_piece(_piece(column, "Handlebars"))


func _build_dials() -> void:
	super._build_dials()
	for part: MeshInstance3D in [_key, _wires]:
		part.position = Vector3(-0.245, 0.02, 0.05)


func _build_lamps() -> void:
	super._build_lamps()
	_screen.visible = false
	# The lamp points where the bars do.
	_lenses.reparent(_forks)
	for beam in _beams:
		beam.reparent(_forks)


func _draw_lenses(kit: Shapes) -> void:
	kit.shell(Transform3D(Basis.IDENTITY, lamps[0]), [[-0.010, 0.066, 0.066], [-0.026, 0.056, 0.056], [-0.034, 0.02, 0.02]], Color.WHITE, 2.0)


func _draw_tail(kit: Shapes) -> void:
	kit.box(Vector3(0, 0.955, 1.02), Vector3(0.11, 0.045, 0.06), Color.WHITE, Basis(Vector3.RIGHT, -0.2), 0.012)


func _build_wheels() -> void:
	for i in 2:
		var wheel := Node3D.new()
		add_child(wheel)
		_wheels.append(wheel)
		var turning := _piece(wheel, "Tyre")
		turning.material_override = _paint
		_tyres.append(turning)
	var kit := Shapes.new()
	# The lower legs start at the axle and reach up over the tubes.
	for side: float in [-1.0, 1.0]:
		kit.shell(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(side * 0.095, 0, 0)), [[-0.05, 0.022, 0.022], [-0.03, 0.036, 0.040], [0.04, 0.036, 0.040], [0.08, 0.032, 0.032], [0.36, 0.032, 0.032], [0.38, 0.026, 0.026]], FRAME, 2.4)
	kit.tube(Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), 0.016, METAL, 10)
	_slider = Node3D.new()
	_forks.add_child(_slider)
	kit.single(_slider, _paint, "ForkLegs")
	# Parts that stretch between two points are one metre tall.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.105, 0.50, 0), Vector3(0.034, 1.04, 0.062), METAL, Basis.IDENTITY, 0.010)
	kit.box(Vector3(0, 0.10, 0), Vector3(0.20, 0.12, 0.06), METAL, Basis.IDENTITY, 0.01)
	kit.box(Vector3(-0.075, 0.55, 0.055), Vector3(0.014, 0.90, 0.010), TRIM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.075, 0.55, -0.055), Vector3(0.014, 0.90, 0.010), TRIM, Basis.IDENTITY, 0.0)
	_swing = Node3D.new()
	hub.add_child(_swing)
	kit.single(_swing, _paint, "Swingarm")
	for i in 8:
		var y := 0.22 + i * 0.085
		var ring: Array[Vector3] = []
		for k in 12:
			ring.append(Vector3(cos(TAU * k / 12) * 0.042, y + 0.007 * k, sin(TAU * k / 12) * 0.042))
		kit.pipe(ring, 0.010, RED, true, 6)
	kit.tube(Vector3.ZERO, Vector3(0, 1, 0), 0.020, METAL, 10)
	_shock = Node3D.new()
	hub.add_child(_shock)
	kit.single(_shock, _paint, "Shock")
	kit.pipe([Vector3(-0.10, 0.36, 0.10), Vector3(-0.22, 0.08, 0.17), Vector3(-0.27, 0.015, 0.18)], 0.013, FRAME, false, 8)
	_stand = kit.single(hub, _paint, "Stand")


## Knobbly tyres on wire wheels, the front one taller and thinner.
func _draw_tyre(kit: Shapes, wheel: int) -> void:
	var r: float = wheels[wheel].y
	var half := 0.044 if wheel == 0 else 0.056
	kit.turned(Vector3.ZERO, [[-half * 0.55, r * 0.76], [-half, r * 0.84], [-half * 0.9, r * 0.91], [-half * 0.45, r * 0.955], [half * 0.45, r * 0.955], [half * 0.9, r * 0.91], [half, r * 0.84], [half * 0.55, r * 0.76]], RUBBER, 32)
	var knobs := 26 if wheel == 0 else 22
	for i in knobs:
		var turn := Basis(Vector3.RIGHT, TAU * i / knobs)
		kit.box(turn * Vector3(0, r - 0.014, 0), Vector3(half * 0.75, 0.028, 0.030), RUBBER.lightened(0.06), turn, 0.0)
		var next := Basis(Vector3.RIGHT, TAU * (i + 0.5) / knobs)
		for side: float in [-1.0, 1.0]:
			kit.box(next * Vector3(side * half * 0.78, r * 0.955, 0), Vector3(half * 0.55, 0.034, 0.030), RUBBER.lightened(0.06), next * Basis(Vector3.BACK, side * -0.55), 0.0)
	var rows: Array[PackedVector3Array] = []
	for i in 32:
		var out := Vector3(0, cos(TAU * i / 32), sin(TAU * i / 32))
		rows.append(Shapes.outline(out * r * 0.745, Vector3.RIGHT, out, Vector2(half * 0.72, 0.012), 4.0, 10))
	kit.loft(rows, _look["rim"], false, true)
	for i in 16:
		var side := 1.0 if i % 2 == 0 else -1.0
		var out := Vector3(0, cos(TAU * i / 16), sin(TAU * i / 16))
		var foot := Vector3(side * half * 0.8, cos(TAU * (i + 1.6) / 16) * 0.035, sin(TAU * (i + 1.6) / 16) * 0.035)
		kit.tube(foot, out * r * 0.735, 0.0042, _look["spoke"], 5)
	kit.turned(Vector3.ZERO, [[-half * 1.15, 0.018], [-half * 1.1, 0.045], [-half * 0.5, 0.034], [half * 0.5, 0.034], [half * 1.1, 0.045], [half * 1.15, 0.018]], _look["cap"], 16)
	# Brake disc.
	kit.turned(Vector3(-half * 1.05, 0, 0), [[-0.003, 0.05], [-0.003, 0.112], [0.003, 0.112], [0.003, 0.05]], METAL, 24)
