extends "res://scripts/team_site.gd"
## Shoot-house walls and cover around the Timed Challenge courses. Every piece is solid to bodies and shots, and
## stands clear of the racing line and of every shot the course asks for (tools/qa_timed_challenge.gd checks both).

const PLY := Color("E3A550")
const PLY_B := Color("D6963F")
const STUD := Color("A8692A")
const STEEL := Color("1F3563")
const YELLOW := Color("FFC928")
const CORAL := Color("EE4B36")
const TEAL := Color("0FA58C")
const WHITE := Color("F7F4EA")

var course := "steel"


func _init() -> void:
	mode_id = ""


func _build() -> void:
	if course == "steel":
		for s: float in [-1.0, 1.0]:
			_wall(Vector3(s * 5.4, 0, -2.4), s * -52.0, 2.4, 2.5, true)
			_wall(Vector3(s * 8.3, 0, -6.6), s * -68.0, 3.6, 2.9, false)
			_wall(Vector3(s * 8.7, 0, -12.6), s * -62.0, 3.6, 2.9, true)
			_barrier(Vector3(s * 3.9, 0, -3.5), s * -22.0, CORAL)
			_barrier(Vector3(s * 6.9, 0, -14.6), s * -14.0, TEAL)
			_drums(Vector3(s * 7.0, 0, -9.3))
		return
	# Left of the first leg, right of the second, the island between legs three and five, and the last bend.
	_wall(Vector3(-5.0, 0, -4.6), 0.0, 3.6, 2.7, true)
	_wall(Vector3(-6.8, 0, -6.5), 90.0, 3.6, 2.7, false)
	_wall(Vector3(8.6, 0, -11.3), -28.0, 3.6, 2.7, true)
	_wall(Vector3(5.2, 0, -14.9), 0.0, 3.6, 2.7, true)
	_wall(Vector3(1.3, 0, -14.1), 90.0, 2.4, 2.7, false)
	_wall(Vector3(-6.9, 0, -23.3), 0.0, 3.6, 2.7, true)
	_wall(Vector3(9.2, 0, -21.6), 90.0, 3.6, 2.7, false)
	_barrier(Vector3(-6.6, 0, -1.4), 0.0, TEAL)
	_barrier(Vector3(9.0, 0, -4.6), 78.0, CORAL)
	_barrier(Vector3(-9.2, 0, -9.7), 90.0, TEAL)
	_barrier(Vector3(-9.1, 0, -18.6), 90.0, CORAL)
	_barrier(Vector3(7.6, 0, -26.4), 0.0, TEAL)
	_drums(Vector3(7.6, 0, -13.6))
	_drums(Vector3(-4.0, 0, -25.4))


## A braced plywood wall in a steel frame, either whole or with a firing window.
func _wall(foot: Vector3, yaw: float, width: float, tall: float, window: bool) -> void:
	_kit.frame = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), foot)
	var edge := width * 0.5
	var sheets := roundi(width / 1.2)
	for i in sheets:
		var x := -edge + (i + 0.5) * width / sheets
		var wide := width / sheets
		var color := PLY if i % 2 else PLY_B
		if window and i == sheets / 2:
			_sheet(Vector3(x, 0.62, 0), Vector3(wide, 0.96, 0.12), color)
			_sheet(Vector3(x, (tall + 1.86) * 0.5, 0), Vector3(wide, tall - 1.86, 0.12), color)
			for y: float in [1.10, 1.86]:
				_kit.box(Vector3(x, y, 0), Vector3(wide, 0.09, 0.24), WHITE, Basis.IDENTITY, 0.0)
		else:
			_sheet(Vector3(x, (tall + 0.14) * 0.5, 0), Vector3(wide, tall - 0.14, 0.12), color)
	for i in sheets + 1:
		var x := -edge + i * width / sheets
		_kit.box(Vector3(x, tall * 0.5, 0), Vector3(0.12, tall, 0.20), STUD if i > 0 and i < sheets else STEEL, Basis.IDENTITY, 0.02)
	_kit.box(Vector3(0, 0.10, 0), Vector3(width + 0.16, 0.20, 0.32), STEEL, Basis.IDENTITY, 0.04)
	_kit.box(Vector3(0, tall, 0), Vector3(width + 0.16, 0.16, 0.26), STEEL, Basis.IDENTITY, 0.04)
	# A hazard band along the foot reads as "solid" from across the room.
	var n := roundi((width - 0.2) / 0.3)
	for face: float in [-1.0, 1.0]:
		for i in n:
			var x := -edge + 0.1 + i * (width - 0.2) / n
			var step := (width - 0.2) / n
			_kit.quad(Vector3(x, 0.24, face * 0.108), Vector3(x + step * 0.5, 0.24, face * 0.108), Vector3(x + step, 0.50, face * 0.108), Vector3(x + step * 0.5, 0.50, face * 0.108), Vector3(0, 0, face), YELLOW)
	_kit.frame = Transform3D.IDENTITY


func _sheet(at: Vector3, size: Vector3, color: Color) -> void:
	_kit.box(at, size, color, Basis.IDENTITY, 0.0)
	_solid(at, size + Vector3(0, 0, 0.08))


## Waist-high cover with a splayed foot.
func _barrier(foot: Vector3, yaw: float, color: Color) -> void:
	_kit.frame = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), foot)
	_kit.box(Vector3(0, 0.15, 0), Vector3(2.0, 0.30, 0.66), STEEL, Basis.IDENTITY, 0.07)
	_kit.box(Vector3(0, 0.62, 0), Vector3(1.9, 0.74, 0.36), color, Basis.IDENTITY, 0.08)
	_kit.box(Vector3(0, 0.66, 0), Vector3(1.94, 0.17, 0.40), WHITE, Basis.IDENTITY, 0.0)
	_solid(Vector3(0, 0.50, 0), Vector3(1.94, 1.0, 0.42))
	_solid(Vector3(0, 0.15, 0), Vector3(2.0, 0.30, 0.66))
	_kit.frame = Transform3D.IDENTITY


func _drums(foot: Vector3) -> void:
	for spec: Array in [[Vector3.ZERO, CORAL], [Vector3(0.68, 0, -0.22), TEAL]]:
		var at: Vector3 = foot + spec[0]
		_kit.tube(at, at + Vector3.UP * 0.94, 0.31, spec[1], 18)
		for y: float in [0.06, 0.90]:
			_kit.tube(at + Vector3.UP * (y - 0.04), at + Vector3.UP * (y + 0.05), 0.335, STEEL, 18)
		_kit.tube(at + Vector3.UP * 0.40, at + Vector3.UP * 0.58, 0.32, WHITE, 18)
		_pillar(at, 0.33, 0.95)
