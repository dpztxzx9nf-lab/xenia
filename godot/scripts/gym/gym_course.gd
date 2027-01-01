extends Node3D
## The room of the motion gym: every kind of ground, wall, gap and drop at sizes that are written
## on it. One square of the floor is one metre, and the thick lines are five apart.

const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const Zipline := preload("res://scripts/world_gen/rooftop_zipline.gd")
const Track := preload("res://scripts/gym/gym_track.gd")
const Kit := preload("res://scripts/hud/ui_kit.gd")

const FLOOR := Color("8B949E")
const VAULT := Color("E58A45")
const CLIMB := Color("4F9DA6")
const SLOPE := Color("8E9FC4")
const STEP := Color("B99BC2")
const LEAP := Color("D9B24C")
const DROP := Color("C96F5C")
const LOW := Color("7FA36B")
const PLAIN := Color("B7BCC4")

const HEIGHTS: Array[float] = [0.3, 0.6, 0.9, 1.2, 1.5, 1.8, 2.1, 2.4]
const RAMPS: Array[int] = [10, 20, 30, 40, 50]
const STEPS: Array[float] = [0.15, 0.20, 0.30]
const GAPS: Array[float] = [2.0, 3.0, 4.0, 5.0, 6.0]
const DROPS: Array[float] = [1.0, 2.0, 3.0, 5.0, 8.0]
const GAP_TOP := 1.2
const RAMP_RISE := 3.0
const HILL_TOP := 6.0
const LOCKS := Vector3(21.5, 0, 13.0)

## Where each part is entered: [name, place, the way to face in degrees].
const STATIONS := [
	["Start", Vector3(0, 0, 0), 0.0],
	["Sprint lane", Vector3(0, 0, -5), 0.0],
	["Stairs", Vector3(12, 0, -3), 0.0],
	["Ramps", Vector3(28, 0, -3), 0.0],
	["Vault walls", Vector3(0, 0, 6), 180.0],
	["Climb blocks", Vector3(0, 0, 16), 180.0],
	["Gaps", Vector3(-26, 0, 44), -90.0],
	["Drops", Vector3(25, 0, 9), -90.0],
	["Top of the drops", Vector3(30, 8.0, 22), 90.0],
	["Low tunnels", Vector3(16, 0, 26), 180.0],
	["Slide hill", Vector3(46, HILL_TOP, 0), 0.0],
	["Target range", Vector3(-10, 0, -9), 90.0],
	["Recoil wall", Vector3(-10, 0, 3), 90.0],
	["Locks", LOCKS + Vector3(1.3, 0, -1.5), 180.0],
	["Car track", Vector3(150.5, 0, -172), 0.0],
	["Drift area", Vector3(107, 0, -322), 90.0],
]

var ladder: Node3D
var zipline: Node3D
var track := Track.new()
var _paints: Dictionary[Color, StandardMaterial3D] = {}
var _grid: ImageTexture


func _ready() -> void:
	_light()
	block(Vector3(0, -0.5, 0), Vector3(180, 1, 180), FLOOR)
	_lane()
	_stairs()
	_ramps()
	_walls()
	_gaps()
	_drops()
	_tunnels()
	_hill()
	_range()
	_lock_board()
	add_child(track)


func block(at: Vector3, size: Vector3, tint: Color, turn := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	var shown := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	shown.mesh = mesh
	shown.material_override = _paint(tint)
	body.add_child(shown)
	body.position = at
	body.rotation = turn
	add_child(body)
	return body


# A box that stands on the floor, by the middle of its foot.
func _stand(foot: Vector3, size: Vector3, tint: Color) -> StaticBody3D:
	return block(foot + Vector3.UP * size.y * 0.5, size, tint)


func _paint(tint: Color) -> StandardMaterial3D:
	if _paints.has(tint):
		return _paints[tint]
	if _grid == null:
		# Five metres across, so that every fifth line can be a thick one.
		var picture := Image.create(640, 640, false, Image.FORMAT_RGB8)
		picture.fill(Color.WHITE)
		for i in 5:
			var wide := 6 if i == 0 else 3
			var shade := Color(0.45, 0.45, 0.45) if i == 0 else Color(0.72, 0.72, 0.72)
			picture.fill_rect(Rect2i(0, i * 128, 640, wide), shade)
			picture.fill_rect(Rect2i(i * 128, 0, wide, 640), shade)
		picture.generate_mipmaps()
		_grid = ImageTexture.create_from_image(picture)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.albedo_texture = _grid
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paint.roughness = 0.95
	paint.uv1_triplanar = true
	paint.uv1_world_triplanar = true
	paint.uv1_scale = Vector3.ONE * 0.2
	_paints[tint] = paint
	return paint


## Words lying on the ground or standing on a face. `yaw` is where the reader looks from, in degrees.
func _sign(words: String, at: Vector3, yaw := 0.0, flat := false, size := 0.32) -> void:
	var label := Label3D.new()
	label.text = words
	label.font = Kit.font(700)
	label.font_size = 96
	label.pixel_size = size / 96.0
	label.modulate = Color("FFF3E0")
	label.outline_size = 18
	label.outline_modulate = Color("2B2430")
	label.rotation_degrees = Vector3(-90.0 if flat else 0.0, yaw, 0.0)
	label.position = at
	add_child(label)


func _light() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	var sky := Sky.new()
	var look := ProceduralSkyMaterial.new()
	look.sky_top_color = Color("6FA3D2")
	look.sky_horizon_color = Color("D6E3EA")
	look.ground_horizon_color = Color("D6E3EA")
	look.ground_bottom_color = Color("AEB6BF")
	look.sun_angle_max = 6.0
	sky.sky_material = look
	air.sky = sky
	air.background_mode = Environment.BG_SKY
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("DDE6F0")
	air.ambient_light_energy = 0.5
	world.environment = air
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color("FFF3DF")
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


func _lane() -> void:
	for metres in range(0, 55, 5):
		var z := -5.0 - metres
		var line := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(6.0, 0.01, 0.08)
		line.mesh = mesh
		line.material_override = _paint(DROP)
		line.position = Vector3(0, 0.004, z)
		add_child(line)
		_sign("%d m" % metres, Vector3(2.4, 0.02, z - 0.3), 0.0, true, 0.45)
	# Posts to weave through.
	for i in 7:
		_stand(Vector3(-6.0, 0, -8.0 - i * 4.0), Vector3(0.3, 2.2, 0.3), PLAIN)


func _stairs() -> void:
	for i in STEPS.size():
		var x := 8.5 + i * 3.5
		var tall := STEPS[i]
		var many := roundi(2.4 / tall)
		for k in many:
			_stand(Vector3(x, 0, -6.0 - k * 0.32 - 0.16), Vector3(3.0, tall * (k + 1), 0.32), STEP)
		_stand(Vector3(x, 0, -6.0 - many * 0.32 - 1.5), Vector3(3.0, tall * many, 3.0), STEP)
		_sign("%d cm steps" % roundi(tall * 100.0), Vector3(x, 0.02, -5.5), 0.0, true)


func _ramps() -> void:
	for i in RAMPS.size():
		var x := 20.0 + i * 4.0
		var tilt := deg_to_rad(RAMPS[i])
		var long := RAMP_RISE / sin(tilt)
		var middle := Vector3(x, RAMP_RISE * 0.5, -6.0 - cos(tilt) * long * 0.5)
		block(middle - Basis(Vector3.RIGHT, tilt).y * 0.2, Vector3(3.2, 0.4, long), SLOPE, Vector3(tilt, 0, 0))
		_stand(Vector3(x, 0, -6.0 - cos(tilt) * long - 1.5), Vector3(3.2, RAMP_RISE, 3.0), SLOPE)
		_sign("%d°" % RAMPS[i], Vector3(x, 0.02, -5.4), 0.0, true, 0.5)


# Thin ones to go over, and behind them deep ones to get on top of.
func _walls() -> void:
	for i in HEIGHTS.size():
		var x := 14.0 - i * 4.0
		var tall := HEIGHTS[i]
		_stand(Vector3(x, 0, 10.0), Vector3(3.0, tall, 0.4), VAULT)
		_stand(Vector3(x, 0, 21.5), Vector3(3.0, tall, 3.0), CLIMB)
		for z: float in [9.2, 19.2]:
			_sign("%.1f m" % tall, Vector3(x, 0.02, z), 180.0, true, 0.45)


func _gaps() -> void:
	var x := -20.0
	block(Vector3(x - 2.4, GAP_TOP * 0.5 - 0.2, 44), Vector3(5.2, 0.4, 3.0), LEAP, Vector3(0, 0, asin(GAP_TOP / 5.0)))
	for i in GAPS.size() + 1:
		_stand(Vector3(x + 2.5, 0, 44), Vector3(5.0, GAP_TOP, 3.0), LEAP)
		x += 5.0
		if i < GAPS.size():
			_sign("%d m" % roundi(GAPS[i]), Vector3(x + GAPS[i] * 0.5, 0.02, 44), -90.0, true, 0.6)
			x += GAPS[i]


# A stair of blocks. Each one is climbed from the last and has a clear edge to step off.
func _drops() -> void:
	for i in DROPS.size():
		var z := 10.0 + i * 3.0
		_stand(Vector3(30, 0, z), Vector3(4.0, DROPS[i], 3.0), DROP)
		_sign("%d m" % roundi(DROPS[i]), Vector3(27.4, 0.02, z), -90.0, true, 0.6)
	var top := DROPS[-1]
	ladder = Ladder.new()
	ladder.setup(Transform3D(Basis(), Vector3(30, 0, 23.5 + 0.06)), top, Vector3(0, top, -0.9))
	add_child(ladder)
	zipline = Zipline.new()
	zipline.setup(Vector3(29.0, top, 22), Vector3(-6, 0, 38), "")
	add_child(zipline)


func _tunnels() -> void:
	for row: Array in [[14.0, 1.3, "crouch"], [18.0, 0.9, "crawl"]]:
		var x: float = row[0]
		var clear: float = row[1]
		for side: float in [-1.2, 1.2]:
			_stand(Vector3(x + side, 0, 32), Vector3(0.4, clear, 6.0), LOW)
		block(Vector3(x, clear + 0.15, 32), Vector3(2.8, 0.3, 6.0), LOW)
		_sign("%.1f m, %s" % [clear, row[2]], Vector3(x, 0.02, 28.4), 180.0, true)


func _hill() -> void:
	var x := 46.0
	for way: Array in [[25.0, 1.0], [15.0, -1.0]]:
		var tilt := deg_to_rad(way[0])
		var side: float = way[1]
		var long := HILL_TOP / sin(tilt)
		var middle := Vector3(x, HILL_TOP * 0.5, side * (2.0 + cos(tilt) * long * 0.5))
		var turn := Vector3(tilt * side, 0, 0)
		block(middle - Basis(Vector3.RIGHT, turn.x).y * 0.2, Vector3(8.0, 0.4, long), SLOPE, turn)
	_stand(Vector3(x, 0, 0), Vector3(8.0, HILL_TOP, 4.0), SLOPE)
	_sign("25° up", Vector3(x, 0.02, 15.6), 0.0, true, 0.6)
	_sign("15° down: slide", Vector3(x, HILL_TOP + 0.02, -1.2), 0.0, true, 0.6)


## What hangs on it is gym_locks.gd.
func _lock_board() -> void:
	_stand(LOCKS + Vector3(0, 0, 0.15), Vector3(4.2, 2.3, 0.3), PLAIN)
	var names: Array[String] = ["Simple", "Good", "Safe"]
	for i in 3:
		_sign(names[i], LOCKS + Vector3((1 - i) * 1.3, 1.95, -0.02), 180.0, false, 0.24)


func _range() -> void:
	# Shots leave their marks on this one.
	_stand(Vector3(-20.2, 0, 3), Vector3(0.4, 4.0, 6.0), PLAIN)
	_sign("10 m", Vector3(-19.98, 3.6, 3), 90.0, false, 0.4)
	_stand(Vector3(-64, 0, -12), Vector3(0.5, 5.0, 26.0), PLAIN)
