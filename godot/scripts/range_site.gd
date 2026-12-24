extends "res://scripts/team_site.gd"
## Base for what the practice drills look like. gun_range.gd owns every wall, target and line of
## play; a site only draws over them, so its faces sit exactly on the range's solid ones.
## The walkable yard is the exception: it draws its furniture and berms solid in one go.

const SIDE := 10.75
const BACK := 6.75

var mode := "standard"
## Where the solid end wall's face is.
var stop := -28.75
var _dice := RandomNumberGenerator.new()


static func for_mode(drill: String, length: float) -> Node3D:
	var file := "range_farm"
	match drill:
		"free": file = "range_yard"
		"flick": file = "range_tent"
		"track": file = "range_reef"
		"steel": file = "range_orbit"
		"sprint", "runshot": file = "range_velodrome"
	var site: Node3D = load("res://scripts/%s.gd" % file).new()
	site.mode = drill
	site.stop = 7.25 - length
	return site


func _init() -> void:
	mode_id = ""
	_dice.seed = 77


## Lines the shooter reads distance from: the firing line and four lanes.
func _lines(tint: Color, y := 0.012) -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-10.65, -0.86, 10.65, -0.74, y, tint)
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		_flat(x - 0.035, stop + 1.35, x + 0.035, -0.86, y, tint)
	_kit.ground_shade = true


func _ball(at: Vector3, r: float, color: Color, squash := 1.0, sides := 10) -> void:
	var rows := maxi(4, sides / 2)
	for i in rows:
		var a := PI * i / rows
		var b := PI * (i + 1) / rows
		for k in sides:
			var u := TAU * k / sides
			var v := TAU * (k + 1) / sides
			var p := Vector3(cos(u) * sin(a), cos(a) * squash, sin(u) * sin(a))
			var q := Vector3(cos(v) * sin(a), cos(a) * squash, sin(v) * sin(a))
			var s := Vector3(cos(v) * sin(b), cos(b) * squash, sin(v) * sin(b))
			var t := Vector3(cos(u) * sin(b), cos(b) * squash, sin(u) * sin(b))
			if i > 0:
				_kit._tri(at + p * r, at + q * r, at + s * r, p + s, color)
			if i < rows - 1:
				_kit._tri(at + p * r, at + s * r, at + t * r, p + s, color)


func _star(at: Vector3, big: float, facing: Vector3, up: Vector3, color: Color) -> void:
	var side := up.cross(facing).normalized()
	for k in 10:
		var a := TAU * k / 10.0
		var b := TAU * (k + 1) / 10.0
		var ra := big if k % 2 == 0 else big * 0.45
		var rb := big if k % 2 == 1 else big * 0.45
		_kit._tri(at, at + (up * cos(a) + side * sin(a)) * ra, at + (up * cos(b) + side * sin(b)) * rb, facing, color)
