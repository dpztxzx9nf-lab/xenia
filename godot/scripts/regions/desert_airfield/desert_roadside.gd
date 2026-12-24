extends "res://scripts/regions/desert_airfield/desert_props.gd"
## What stands beside the highway: signs, rails, poles and the pull-offs.

const Land := preload("res://scripts/regions/desert_airfield/desert_land.gd")

var land: Land


func build_roadside(ground: Land) -> void:
	land = ground
	_signs()
	_rails()
	_poles()
	_turnouts()


## Work in a frame beside the highway. `out` is metres from its middle, positive to the right
## of eastbound traffic, and `facing` is 1 to face drivers heading east, -1 for the others.
func _beside(s: float, out: float, facing: float, work: Callable, turn := 0.0) -> void:
	var where := land.highway.at(s)
	var spot := where.origin + where.y * out
	var back := -where.x * facing
	within(Vector3(spot.x, land.height_at(spot.x, spot.y), spot.y), rad_to_deg(atan2(back.x, back.y)) + turn, work)


func _signs() -> void:
	const NEAR_SIDE := 7.7
	var last := land.highway.length
	close_up(func() -> void:
		_beside(24.0, NEAR_SIDE, 1.0, func() -> void: shield("66", "ARIZONA"))
		_beside(58.0, NEAR_SIDE, 1.0, func() -> void: speed_sign("55"))
		_beside(98.0, NEAR_SIDE, 1.0, func() -> void: curve_sign(1.0))
		_beside(246.0, NEAR_SIDE, 1.0, func() -> void: curve_sign(-1.0))
		_beside(408.0, NEAR_SIDE, 1.0, func() -> void: speed_sign("35"))
		_beside(438.0, NEAR_SIDE, 1.0, func() -> void: shield("66", "ARIZONA"))
		_beside(330.0, -NEAR_SIDE, -1.0, func() -> void: curve_sign(1.0))
		_beside(398.0, -NEAR_SIDE, -1.0, func() -> void: shield("66", "ARIZONA"))
		_beside(640.0, -NEAR_SIDE, -1.0, func() -> void: speed_sign("35"))
		_beside(last - 24.0, -NEAR_SIDE, -1.0, func() -> void: shield("66", "ARIZONA"))
		_beside(last - 58.0, -NEAR_SIDE, -1.0, func() -> void: speed_sign("55")))
	_beside(424.0, -17.0, 1.0, func() -> void: billboard("AIR COOLED ROOMS", "DESERT ROSE", "MOTEL · DINER · GAS · 1/4 MILE", Color("7B8F86")), 16.0)
	_beside(672.0, 21.0, -1.0, func() -> void: billboard("LAST CHANCE", "PIE & COFFEE", "NEXT GAS 60 MILES", Color("A9583F")), 14.0)
	# The turn-off to the airfield.
	_beside(496.0, 8.0, 1.0, func() -> void:
		plate(Vector2(2.5, 0.8), 1.5, Color("4C6A50"), CREAM, 2)
		words("AIRFIELD  →", Vector3(0, 1.9, 0.03), 0.36, CREAM, 0.0, 120.0))


## A stretch of rail along one side of the highway, with its ends turned down and away.
func _rails() -> void:
	for run: Array in [[118.0, 168.0, -1.0], [226.0, 300.0, -1.0], [140.0, 178.0, 1.0], [214.0, 268.0, 1.0], [310.0, 372.0, 1.0], [700.0, 772.0, -1.0], [716.0, 790.0, 1.0]]:
		var spots: Array[Vector3] = []
		var count := roundi((run[1] - run[0]) / 3.6)
		for i in count + 1:
			var where := land.highway.at(lerpf(run[0], run[1], float(i) / count))
			var flare := 0.7 if i == 0 or i == count else 0.0
			var spot: Vector2 = where.origin + where.y * run[2] * (Land.HIGHWAY + 1.35 + flare)
			var s := lerpf(run[0], run[1], float(i) / count)
			spots.append(Vector3(spot.x, land.highway.height(s) - 0.22 - flare * 0.3, spot.y))
		guardrail(spots, run[2])
	close_up(func() -> void:
		var s := 12.0
		while s < land.highway.length:
			for side: float in [-1.0, 1.0]:
				var where := land.highway.at(s)
				var spot := where.origin + where.y * side * (Land.HIGHWAY + 1.0)
				if not _railed(s, side) and land.base_road.nearest(spot).x > 12.0 and not _drive(spot):
					delineator(Vector3(spot.x, land.highway.height(s) - 0.2, spot.y))
			s += 24.0)


static func _railed(s: float, side: float) -> bool:
	for run: Array in [[118.0, 168.0, -1.0], [226.0, 300.0, -1.0], [140.0, 178.0, 1.0], [214.0, 268.0, 1.0], [310.0, 372.0, 1.0], [700.0, 772.0, -1.0], [716.0, 790.0, 1.0]]:
		if run[2] == side and s > run[0] - 3.0 and s < run[1] + 3.0:
			return true
	for pull: Array in Land.TURNOUTS:
		if pull[1] == side and absf(s - pull[0]) < 17.0:
			return true
	return false


static func _drive(spot: Vector2) -> bool:
	return Land.outside(Land.LOTS["motel_west_drive"], spot) < 3.0 or Land.outside(Land.LOTS["motel_east_drive"], spot) < 3.0


func _poles() -> void:
	var last := Transform3D()
	var first := true
	var s := 8.0
	while s < land.highway.length - 4.0:
		var where := land.highway.at(s)
		var spot := where.origin + where.y * 12.5
		if land.base_road.nearest(spot).x < 9.0:
			s += 10.0
			continue
		var yaw := atan2(where.x.y, where.x.x) * -1.0 + PI * 0.5
		var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, land.height_at(spot.x, spot.y), spot.y))
		telephone_pole(frame.origin, rad_to_deg(yaw))
		if not first:
			wires(last, frame)
		last = frame
		first = false
		s += 38.0


func _turnouts() -> void:
	for i in Land.TURNOUTS.size():
		var pull: Array = Land.TURNOUTS[i]
		# Stones along the outside, so nobody rolls on into the sand.
		for k in 9:
			var along: float = pull[0] - 11.0 + k * 2.75
			var out: float = pull[1] * (Land.HIGHWAY + 11.5 - absf(k - 4.0) * 0.45)
			_beside(along, out, 1.0, func() -> void:
				var size := 0.42 + 0.12 * sin(k * 5.0 + i)
				lathe("concrete", Vector3(0, -0.12, 0), [Vector2(size * 0.95, 0), Vector2(size * 1.05, size * 0.5), Vector2(size * 0.7, size * 1.0), Vector2(0.0, size * 1.12)], Color("A85E3C"), 7)
				column(Vector3(0, -0.12, 0), size, size))
	_beside(Land.TURNOUTS[1][0] + 5.0, -(Land.HIGHWAY + 9.0), 1.0, func() -> void:
		plate(Vector2(1.9, 1.0), 0.8, Color("6B4A34"), TIMBER, 2)
		words("WINDOW ARCH", Vector3(0, 1.5, 0.03), 0.24, CREAM, 0.0, 70.0)
		words("SCENIC VIEW", Vector3(0, 1.12, 0.03), 0.17, CREAM, 0.0, 70.0), -90.0)
	_beside(Land.TURNOUTS[1][0] - 5.0, -(Land.HIGHWAY + 8.0), 1.0, func() -> void: picnic_table(Vector3.ZERO, 20.0))
	_beside(Land.TURNOUTS[2][0] - 2.0, Land.HIGHWAY + 7.5, 1.0, func() -> void: sedan(Color("A7A08C"), 0.8), 98.0)
	_beside(Land.TURNOUTS[0][0] - 9.0, Land.HIGHWAY + 9.0, 1.0, func() -> void: barrel(Vector3.ZERO, RUST))
