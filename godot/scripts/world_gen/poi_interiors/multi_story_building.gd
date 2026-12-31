extends Node3D
## One enterable two-storey town building: ground floor, interior stairwell, second
## floor, roof hatch and a flat tactical roof with a low parapet.
##
## Front is +z, floor at y = 0. Doors swing, glass shatters, and the roof ladder is climbed like
## the landmark ones. What is inside goes by `use`: see room_plans.gd for the clinic, the
## station and the lodgings, and poi_room.gd for how it is put up.

const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const Finish := preload("res://scripts/world_gen/poi_interiors/room_finish.gd")
const Front := preload("res://scripts/world_gen/poi_interiors/town_front.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Grade := preload("res://scripts/world_grade.gd")

const WIDE := 10.4
const DEEP := 8.8
const STOREY := 3.2
const WALL := 0.24
const FLOOR := 0.16
const PARAPET := 0.95
const DOOR := Vector2(1.35, 2.2)
const WINDOW := Vector2(1.45, 1.35)
const HATCH := 1.05
## The stairs climb from the front room towards the back wall, and end on a landing there.
const STAIR_X := -3.81
const STAIR_WIDE := 2.3
const STAIR_FOOT := 0.35
const STAIR_TOP := -3.3
const STAIR_HOLE := Rect2(-WIDE * 0.5 + WALL, -DEEP * 0.5 + WALL, 2.35, 3.5)
const HATCH_HOLE := Rect2(-WIDE * 0.5 + WALL, -4.27, HATCH, HATCH)
## A flanking hole on the +x wall, filled by a breachable masonry panel until it is blown.
const BREACH_SIDE := Rect2(1.7, 0.0, 1.3, 2.25)

var pad := &""
var title := ""
var tint := P.CREAM
var accent := P.BRICK

var doors: Array[Door] = []
var panes: Array[Pane] = []
var containers: Array[Room.Box] = []
var lights: Array[Room.Fixture] = []
var room: Room
var use := &"lodging"
var ladder: Ladder

var ground_floor: Node3D
var second_floor: Node3D
var stairwell: Node3D
var rooftop: Node3D
var parapet: Node3D
var boarded: StaticBody3D

var _detail: Node3D
var _shell: Node3D
var _paint: Dictionary[Color, StandardMaterial3D] = {}
var _glow: StandardMaterial3D


func setup(place: StringName, at: Vector3, yaw: float, name_on: String, wall: Color, trim: Color, what := &"lodging") -> void:
	name = "TownBuilding"
	pad = place
	title = name_on
	tint = wall
	accent = trim
	use = what
	position = at
	rotation.y = yaw
	_glow = Kit.glowing(1.55)
	_glow.emission_enabled = true
	_glow.emission = P.WARM
	_glow.emission_energy_multiplier = 1.55
	_build()


func set_detail_live(live: bool) -> void:
	if _detail:
		_detail.visible = live


func roof_height() -> float:
	return STOREY * 2.0 + FLOOR


func _build() -> void:
	_shell = Node3D.new()
	_shell.name = "Shell"
	add_child(_shell)
	_detail = Node3D.new()
	_detail.name = "Detail"
	add_child(_detail)
	ground_floor = Node3D.new()
	ground_floor.name = "GroundFloor"
	add_child(ground_floor)
	second_floor = Node3D.new()
	second_floor.name = "SecondFloor"
	add_child(second_floor)
	stairwell = Node3D.new()
	stairwell.name = "Stairwell"
	add_child(stairwell)
	rooftop = Node3D.new()
	rooftop.name = "Rooftop"
	add_child(rooftop)
	parapet = Node3D.new()
	parapet.name = "Parapet"
	add_child(parapet)

	_box(_shell, Vector3(0, -FLOOR * 0.5, 0), Vector3(WIDE + 0.8, FLOOR, DEEP + 0.8), P.CONCRETE, false)
	_box(ground_floor, Vector3(0, FLOOR * 0.5, 0), Vector3(WIDE - WALL, FLOOR, DEEP - WALL), P.TIMBER_LIGHT, false)
	_floors_and_roof()
	_outer_walls()
	_partitions()
	_stairs()
	_openings()
	_furniture()
	_roof_kit()
	_sign()


func _floors_and_roof() -> void:
	# Second floor leaves a stairwell hole on the -x side.
	var hole := STAIR_HOLE
	_slab_with_hole(second_floor, STOREY, hole, P.TIMBER)
	# The landing at the top of the stairs, against the back wall.
	# Its footing is part of the slope: two bodies would leave an edge to catch a foot on.
	var landing := _box(second_floor, Vector3(hole.get_center().x, STOREY + FLOOR * 0.5, (hole.position.y + STAIR_TOP) * 0.5), Vector3(hole.size.x, FLOOR, STAIR_TOP - hole.position.y), P.TIMBER, false)
	landing.collision_layer = 0
	# The roof hatch is over the ladder that stands on it.
	_slab_with_hole(rooftop, STOREY * 2.0, HATCH_HOLE, P.SLATE)


func _slab_with_hole(into: Node3D, y: float, hole: Rect2, color: Color) -> void:
	var full := Rect2(-WIDE * 0.5, -DEEP * 0.5, WIDE, DEEP)
	for piece: Rect2 in _cut(full, hole):
		var mid := piece.get_center()
		_box(into, Vector3(mid.x, y + FLOOR * 0.5, mid.y), Vector3(piece.size.x, FLOOR, piece.size.y), color, false)


func _outer_walls() -> void:
	var tall := STOREY * 2.0
	var front_holes: Array[Rect2] = [
		Rect2(-DOOR.x * 0.5, 0.0, DOOR.x, DOOR.y),
		Rect2(-3.55, 0.9, WINDOW.x, WINDOW.y),
		Rect2(2.1, 0.9, WINDOW.x, WINDOW.y),
		Rect2(-3.55, STOREY + 0.95, WINDOW.x, WINDOW.y),
		Rect2(2.1, STOREY + 0.95, WINDOW.x, WINDOW.y),
		Rect2(-0.55, STOREY + 0.9, 1.1, 1.4),
	]
	var back_holes: Array[Rect2] = [
		Rect2(-0.55, 0.0, 1.1, 2.15),
		Rect2(-3.4, 0.95, WINDOW.x, WINDOW.y),
		Rect2(1.95, 0.95, WINDOW.x, WINDOW.y),
		Rect2(-3.4, STOREY + 0.95, WINDOW.x, WINDOW.y),
		Rect2(1.95, STOREY + 0.95, WINDOW.x, WINDOW.y),
	]
	var side_holes: Array[Rect2] = [
		Rect2(-0.7, 0.95, WINDOW.x, WINDOW.y),
		Rect2(-0.7, STOREY + 0.95, WINDOW.x, WINDOW.y),
	]
	var breach_holes: Array[Rect2] = side_holes.duplicate()
	breach_holes.append(BREACH_SIDE)
	_facade(_shell, Vector3(0, 0, DEEP * 0.5), 0.0, WIDE, tall, front_holes, tint)
	_facade(_shell, Vector3(0, 0, -DEEP * 0.5), PI, WIDE, tall, back_holes, tint)
	_facade(_shell, Vector3(WIDE * 0.5, 0, 0), PI * 0.5, DEEP, tall, breach_holes, tint)
	_facade(_shell, Vector3(-WIDE * 0.5, 0, 0), -PI * 0.5, DEEP, tall, side_holes, tint)
	var walls: Array[Array] = [
		[Vector3(0, 0, DEEP * 0.5), 0.0, WIDE, front_holes], [Vector3(0, 0, -DEEP * 0.5), 180.0, WIDE, back_holes],
		[Vector3(WIDE * 0.5, 0, 0), 90.0, DEEP, breach_holes], [Vector3(-WIDE * 0.5, 0, 0), -90.0, DEEP, side_holes],
	]
	_detail.add_child(Finish.fit(use, walls))
	_shell.add_child(Front.fit(use, tint, accent, walls))
	var slab := Front.porch()
	_box(_shell, Vector3(0, 0, DEEP * 0.5) + slab.position, slab.size, P.WHITE, false)


func _facade(into: Node3D, origin: Vector3, yaw: float, wide: float, tall: float, holes: Array[Rect2], color: Color) -> void:
	var wall := Node3D.new()
	wall.position = origin
	wall.rotation.y = yaw
	into.add_child(wall)
	var full := Rect2(-wide * 0.5, 0.0, wide, tall)
	var solids: Array[Rect2] = [full]
	for hole in holes:
		var next: Array[Rect2] = []
		for solid in solids:
			next.append_array(_cut(solid, hole))
		solids = next
	for piece in solids:
		if piece.size.x < 0.04 or piece.size.y < 0.04:
			continue
		var mid := piece.get_center()
		_box(wall, Vector3(mid.x, mid.y, 0), Vector3(piece.size.x, piece.size.y, WALL), color, false)


func _partitions() -> void:
	# Ground: a cross wall with a framed doorway, ready for a later barricade.
	_inner_wall(ground_floor, 0.0, 0.15, WIDE - WALL * 2.0 - 2.4, STOREY - 0.05, 1.15, 2.15)
	# Second floor: the same plan.
	_inner_wall(second_floor, STOREY + FLOOR, 0.15, WIDE - WALL * 2.0 - 2.4, STOREY - 0.1, 1.15, 2.15)
	# Stairwell cheeks.
	var look := Finish.look(use)
	var cheek := Vector3(0.12, STOREY, 3.5)
	_panel(_box(stairwell, Vector3(-WIDE * 0.5 + WALL + 2.35, STOREY * 0.5, -DEEP * 0.5 + WALL + 1.75), cheek, look["wall"], true), cheek, look, FLOOR)
	# Upstairs it stops short of the back wall, which is the way off the landing.
	var from := STAIR_TOP + 0.1
	var to := -DEEP * 0.5 + WALL + 3.5
	cheek = Vector3(0.12, STOREY - FLOOR, to - from)
	_panel(_box(stairwell, Vector3(-WIDE * 0.5 + WALL + 2.35, STOREY * 1.5 + FLOOR * 0.5, (from + to) * 0.5), cheek, look["wall"], true), cheek, look)


func _inner_wall(into: Node3D, y: float, z: float, wide: float, tall: float, door_w: float, door_h: float) -> void:
	var holes: Array[Rect2] = [Rect2(-door_w * 0.5, 0.0, door_w, door_h)]
	var look := Finish.look(use)
	var wall := Node3D.new()
	wall.position = Vector3(1.15, y, z)
	into.add_child(wall)
	var solids: Array[Rect2] = [Rect2(-wide * 0.5, 0.0, wide, tall)]
	for hole in holes:
		var next: Array[Rect2] = []
		for solid in solids:
			next.append_array(_cut(solid, hole))
		solids = next
	for piece in solids:
		if piece.size.x < 0.04 or piece.size.y < 0.04:
			continue
		var mid := piece.get_center()
		var body := _box(wall, Vector3(mid.x, mid.y, 0), Vector3(piece.size.x, piece.size.y, 0.12), look["wall"], true)
		if piece.position.y < 0.01:
			_panel(body, Vector3(piece.size.x, piece.size.y, 0.12), look, FLOOR if into == ground_floor else 0.0)
	# Door frame, so a later wooden barricade has something to sit in.
	_box(_detail, Vector3(1.15 - door_w * 0.5, y + door_h * 0.5, z), Vector3(0.08, door_h, 0.16), accent, true)
	_box(_detail, Vector3(1.15 + door_w * 0.5, y + door_h * 0.5, z), Vector3(0.08, door_h, 0.16), accent, true)
	_box(_detail, Vector3(1.15, y + door_h, z), Vector3(door_w + 0.16, 0.08, 0.16), accent, true)


## The panelling of the outer walls carried on over a thin one. It hangs on the wall's own body, and
## so goes with it when that is blown away.
func _panel(wall: StaticBody3D, size: Vector3, look: Dictionary, sunk := 0.0) -> void:
	var foot := -size.y * 0.5 + sunk
	for part: Array in [[Finish.PANEL * 0.5, Finish.PANEL, 0.012, look["panel"]], [Finish.PANEL + 0.025, 0.05, 0.04, look["trim"]], [0.06, 0.12, 0.034, look["trim"]]]:
		var strip := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(size.x - 0.004, part[1], size.z + part[2]) if size.x > size.z else Vector3(size.x + part[2], part[1], size.z - 0.004)
		strip.mesh = cube
		strip.material_override = _coat(part[3])
		strip.position.y = foot + part[0]
		strip.set_meta(&"lod", &"detail")
		wall.add_child(strip)
		wall.move_child(strip, 0)  # A blown hole is mended with the paint of the last.


## Steps to look at, over one smooth slope: nobody's foot catches on a riser.
func _stairs() -> void:
	var steps := 13
	var rise := STOREY / float(steps)
	var run := (STAIR_FOOT - STAIR_TOP) / float(steps)
	for i in steps:
		var tread := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(STAIR_WIDE, rise * 2.0, run)
		tread.mesh = cube
		tread.material_override = _coat(Finish.look(use)["stair"])
		tread.position = Vector3(STAIR_X, FLOOR + rise * i, STAIR_FOOT - run * (i + 0.5))
		tread.set_meta(&"lod", &"detail")
		stairwell.add_child(tread)
	var slope := StaticBody3D.new()
	slope.name = "Slope"
	slope.set_meta(&"surface", "stone")
	var shape := CollisionShape3D.new()
	var wedge := ConvexPolygonShape3D.new()
	var half := STAIR_WIDE * 0.5
	var points := PackedVector3Array()
	for x: float in [STAIR_X - half, STAIR_X + half]:
		for foot: Vector2 in [Vector2(FLOOR, STAIR_FOOT), Vector2(STOREY + FLOOR, STAIR_TOP), Vector2(STOREY + FLOOR, -DEEP * 0.5 + WALL)]:
			points.append(Vector3(x, foot.x, foot.y))
			points.append(Vector3(x, foot.x - 0.3, foot.y))
	wedge.points = points
	shape.shape = wedge
	slope.add_child(shape)
	stairwell.add_child(slope)
	# A rail along the open edge of the floor above.
	var edge := -DEEP * 0.5 + WALL + 3.5
	for y: float in [0.5, 1.0]:
		_box(stairwell, Vector3(-WIDE * 0.5 + WALL + 1.175, STOREY + FLOOR + y - 0.03, edge + 0.05), Vector3(2.35, 0.07, 0.07), accent, true)
	for x: float in [0.05, 1.175, 2.3]:
		_box(stairwell, Vector3(-WIDE * 0.5 + WALL + x, STOREY + FLOOR + 0.5, edge + 0.05), Vector3(0.07, 1.0, 0.07), accent, true)


func _openings() -> void:
	_hang_door(Vector3(0, FLOOR, DEEP * 0.5), 0.0, Vector2(DOOR.x, DOOR.y - FLOOR), accent, false)
	_sill(Vector3(0, 0, DEEP * 0.5), 0.0, DOOR.x)
	_sill(Vector3(WIDE * 0.5, 0, -BREACH_SIDE.get_center().x), PI * 0.5, BREACH_SIDE.size.x)
	_board_back()
	_glaze(Vector3(-2.825, 0.9, DEEP * 0.5), 0.0, WINDOW)
	_glaze(Vector3(2.825, 0.9, DEEP * 0.5), 0.0, WINDOW)
	_glaze(Vector3(0.0, STOREY + 0.9, DEEP * 0.5), 0.0, Vector2(1.1, 1.4))
	_glaze(Vector3(-2.825, STOREY + 0.95, DEEP * 0.5), 0.0, WINDOW)
	_glaze(Vector3(2.825, STOREY + 0.95, DEEP * 0.5), 0.0, WINDOW)
	_glaze(Vector3(-2.675, 0.95, -DEEP * 0.5), PI, WINDOW)
	_glaze(Vector3(2.675, 0.95, -DEEP * 0.5), PI, WINDOW)
	_glaze(Vector3(-2.675, STOREY + 0.95, -DEEP * 0.5), PI, WINDOW)
	_glaze(Vector3(2.675, STOREY + 0.95, -DEEP * 0.5), PI, WINDOW)
	_glaze(Vector3(WIDE * 0.5, 0.95, -0.025), PI * 0.5, WINDOW)
	_glaze(Vector3(WIDE * 0.5, STOREY + 0.95, -0.025), PI * 0.5, WINDOW)
	_glaze(Vector3(-WIDE * 0.5, 0.95, 0.025), -PI * 0.5, WINDOW)
	_glaze(Vector3(-WIDE * 0.5, STOREY + 0.95, 0.025), -PI * 0.5, WINDOW)


func _hang_door(foot: Vector3, yaw: float, size: Vector2, color: Color, steel: bool) -> void:
	var door := Door.new()
	door.setup(pad, {"size": size, "tint": color}, steel)
	door.position = foot
	door.rotation.y = yaw
	add_child(door)
	doors.append(door)


## A short ramp up to the floor, which nobody could step onto from the street.
func _sill(foot: Vector3, yaw: float, wide: float) -> void:
	var points := PackedVector3Array()
	for x: float in [-wide * 0.5, wide * 0.5]:
		for edge: Vector2 in [Vector2(0.65, 0), Vector2(0.65, 0.01), Vector2(0.125, FLOOR), Vector2(-0.13, FLOOR), Vector2(-0.13, 0)]:
			points.append(Vector3(x, edge.y, edge.x))
	var solid := ConvexPolygonShape3D.new()
	solid.points = points
	var shape := CollisionShape3D.new()
	shape.shape = solid
	var body := StaticBody3D.new()
	body.name = "Sill"
	body.set_meta(&"surface", "stone")
	body.add_child(shape)
	# The wedge to look at, and the flat of the doorway behind it.
	var ramp := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.left_to_right = 0.0
	prism.size = Vector3(0.525, FLOOR, wide)
	ramp.mesh = prism
	ramp.rotation.y = -PI * 0.5
	ramp.position = Vector3(0, FLOOR * 0.5, 0.3875)
	ramp.material_override = _coat(P.CONCRETE)
	ramp.set_meta(&"lod", &"detail")
	body.add_child(ramp)
	_box(body, Vector3(0, FLOOR * 0.5, 0), Vector3(wide, FLOOR, 0.25), P.CONCRETE, true)
	body.position = foot
	body.rotation.y = yaw
	add_child(body)


func _board_back() -> void:
	boarded = StaticBody3D.new()
	boarded.name = "BoardedDoor"
	boarded.position = Vector3(0, 0, -DEEP * 0.5)
	boarded.rotation.y = PI
	boarded.set_meta(&"surface", "wood")
	boarded.collision_layer = 1
	add_child(boarded)
	_box(boarded, Vector3(0, 1.075, 0), Vector3(1.1, 2.15, 0.08), P.TIMBER_DARK, true)
	for i in 4:
		_box(boarded, Vector3(0, 0.35 + i * 0.48, 0.05), Vector3(1.16, 0.12, 0.05), P.TIMBER, true)
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.1, 2.15, 0.12)
	holder.shape = box
	holder.position.y = 1.075
	boarded.add_child(holder)


func _glaze(foot: Vector3, yaw: float, size: Vector2) -> void:
	var pane := Pane.new()
	pane.setup(pad, {"size": size, "tint": P.PANE_LIGHT, "group": &"TownBuilding", "trim": accent}, panes.size())
	pane.position = foot
	pane.rotation.y = yaw
	add_child(pane)
	panes.append(pane)


func _furniture() -> void:
	room = Room.new()
	room.setup(use, pad)
	_detail.add_child(room)
	containers = room.boxes
	lights = room.fixtures()
	for circuit in room.circuits:
		circuit.watch([panes, doors])
	_exit_sign(Vector3(0, 2.75, DEEP * 0.5 - 0.15))


func _exit_sign(at: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(0.72, 0.22, 0.06)
	mesh.mesh = cube
	mesh.material_override = _glow
	mesh.position = at
	mesh.set_meta(&"lod", &"light")
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_detail.add_child(mesh)


func _roof_kit() -> void:
	var y := STOREY * 2.0 + FLOOR
	var half_w := WIDE * 0.5
	var half_d := DEEP * 0.5
	_box(parapet, Vector3(0, y + PARAPET * 0.5, half_d), Vector3(WIDE + WALL, PARAPET, WALL), tint, false)
	_box(parapet, Vector3(0, y + PARAPET * 0.5, -half_d), Vector3(WIDE + WALL, PARAPET, WALL), tint, false)
	_box(parapet, Vector3(half_w, y + PARAPET * 0.5, 0), Vector3(WALL, PARAPET, DEEP), tint, false)
	_box(parapet, Vector3(-half_w, y + PARAPET * 0.5, 0), Vector3(WALL, PARAPET, DEEP), tint, false)
	# Steel rings on the parapet: something solid for a winch hook, and later a rappel.
	for spot: Vector3 in [Vector3(-3.2, y + PARAPET + 0.08, half_d), Vector3(3.2, y + PARAPET + 0.08, half_d), Vector3(-3.2, y + PARAPET + 0.08, -half_d), Vector3(3.2, y + PARAPET + 0.08, -half_d)]:
		_box(parapet, spot, Vector3(0.18, 0.16, 0.18), P.STEEL, true)
	ladder = Ladder.new()
	ladder.name = "RoofLadder"
	# On the landing, with its back to the west wall.
	var foot := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-WIDE * 0.5 + WALL + 0.18, STOREY + FLOOR, -3.74))
	# Off to the side of the hatch: straight on is the parapet, straight back is the hole.
	ladder.setup(foot, STOREY, Vector3(-1.04, STOREY, 0.4))
	add_child(ladder)


## The name over the door, in the letters of the rest of the town.
func _sign() -> void:
	var at := Vector3(0, STOREY * 2.0 + 0.55, DEEP * 0.5 + 0.17)
	_box(_detail, at, Vector3(minf(title.length() * 0.43 + 0.7, WIDE - 0.4), 0.76, 0.1), accent, true)
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	b.letter(title, at + Vector3(0, 0, 0.055), 0.52, P.WHITE)
	var letters := PoiStreamer._make_tier(b, PoiBuilder.DRAW_SHELL)
	for piece: MeshInstance3D in letters.get_children():
		piece.set_meta(&"lod", &"detail")
	_detail.add_child(letters)


func _box(into: Node3D, at: Vector3, size: Vector3, color: Color, detail: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	body.set_meta(&"surface", "stone")
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	mesh.material_override = _coat(color)
	mesh.set_meta(&"lod", &"detail" if detail else &"shell")
	body.add_child(mesh)
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	body.add_child(holder)
	into.add_child(body)
	return body


func _coat(color: Color) -> StandardMaterial3D:
	if not _paint.has(color):
		var coat := Kit.painted()
		coat.albedo_color = color
		coat.vertex_color_use_as_albedo = false
		_paint[color] = coat
	return _paint[color]


static func _cut(solid: Rect2, hole: Rect2) -> Array[Rect2]:
	if not solid.intersects(hole, true):
		return [solid]
	var out: Array[Rect2] = []
	if hole.position.x > solid.position.x + 0.001:
		out.append(Rect2(solid.position.x, solid.position.y, hole.position.x - solid.position.x, solid.size.y))
	if hole.end.x < solid.end.x - 0.001:
		out.append(Rect2(hole.end.x, solid.position.y, solid.end.x - hole.end.x, solid.size.y))
	var x0 := maxf(solid.position.x, hole.position.x)
	var x1 := minf(solid.end.x, hole.end.x)
	if x1 - x0 > 0.001:
		if hole.position.y > solid.position.y + 0.001:
			out.append(Rect2(x0, solid.position.y, x1 - x0, hole.position.y - solid.position.y))
		if hole.end.y < solid.end.y - 0.001:
			out.append(Rect2(x0, hole.end.y, x1 - x0, solid.end.y - hole.end.y))
	return out

