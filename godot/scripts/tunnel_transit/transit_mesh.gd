extends Node3D
## The public stations: a pod in its shaft under a sign, a terminal beside it and, at the Black
## Market, the chamber round it. Each station is one painted mesh, one lit one and the two doors.
## The game and the dedicated server make the same solids.
##
## Everything is in the space of transit_sites.gd's frame_of(): somebody stands at the middle to
## use the terminal, the pod is behind that and +z is the way out, which is left open for the camera.

const Kit := preload("res://scripts/map_kit.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const CONCRETE := Color("B0B1AB")
const STEEL := Color("66727C")
const STEEL_DARK := Color("333C44")
const SHELL := Color("E8ECEC")
const AMBER := Color("E2A92A")
const CYAN := Color("7FE0E6")
const WARM := Color("FFE2B0")
const LIT := 48.0
const DRAWN := 220.0

const DOOR_HALF := 0.72  # Half of the doorway, as an angle round the pod.
const DOOR_OPEN := 0.7
const SWING := 0.4  # Seconds.
const ROOF := 3.05
const KIOSK := Vector3(-1.42, 0.0, 0.3)
const KIOSK_TURN := 0.45
const WALL_SIDES := 16

var doors: Array[Node3D] = []
var lights: Array[OmniLight3D] = []

var _solids: StaticBody3D


func setup(draw: bool) -> void:
	name = "TransitStations"
	_solids = StaticBody3D.new()
	_solids.name = "TransitSolids"
	_solids.collision_layer = 1
	_solids.collision_mask = 0
	add_child(_solids)
	for i in Sites.STATIONS.size():
		_station(i, draw)


func present(here: Vector3) -> void:
	for lamp in lights:
		lamp.visible = lamp.global_position.distance_to(here) < LIT


func swing(i: int, open: bool) -> void:
	if i < 0 or i >= doors.size():
		return
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(doors[i].get_node(^"Left"), ^"rotation:y", -DOOR_OPEN if open else 0.0, SWING)
	tween.tween_property(doors[i].get_node(^"Right"), ^"rotation:y", DOOR_OPEN if open else 0.0, SWING)


func doors_open(i: int) -> bool:
	return i >= 0 and i < doors.size() and (doors[i].get_node(^"Right") as Node3D).rotation.y > DOOR_OPEN * 0.8


func _station(i: int, draw: bool) -> void:
	var root := Node3D.new()
	root.name = "Station_%s" % Sites.STATIONS[i]["id"]
	root.transform = Sites.frame_of(i)
	add_child(root)
	var kind := Sites.kind_of(i)
	_solidify(root.transform, kind)
	var pair := Node3D.new()
	pair.name = "Doors"
	pair.position = Sites.POD
	root.add_child(pair)
	doors.append(pair)
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "Left" if side < 0.0 else "Right"
		pair.add_child(leaf)
		if draw:
			_draw_leaf(leaf, side)
	if not draw:
		return
	var kit := Kit.new()
	kit.ground_shade = false
	_draw_pod(kit)
	_draw_kiosk(kit)
	match kind:
		"surface":
			_draw_shelter(kit)
		"market":
			_draw_header(kit)
			_draw_chamber(kit)
		_:
			_draw_header(kit)
	_commit(kit, root)
	_name_it(root, i)
	_lamp(root, Vector3(0, 2.7, 0.5), Color("D7F4F6"), 1.4, 9.0)
	if kind == "market":
		_lamp(root, Vector3(0, 2.8, 4.2), WARM, 1.6, 9.0)


func _lamp(root: Node3D, at: Vector3, tint: Color, strong: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = strong
	lamp.omni_range = reach
	lamp.shadow_enabled = false
	lamp.position = at
	root.add_child(lamp)
	lights.append(lamp)


func _commit(kit: Kit, root: Node3D) -> void:
	var made := kit.commit(root, Surface.painted(), ["lit"])
	for batch: String in made:
		(made[batch] as MeshInstance3D).visibility_range_end = DRAWN
	if made.has("lit"):
		(made["lit"] as MeshInstance3D).material_override = Kit.glowing(1.3)


# The name over the pod.
func _name_it(root: Node3D, i: int) -> void:
	var sign := Label3D.new()
	sign.text = Sites.name_of(i).to_upper()
	sign.font_size = 72
	sign.pixel_size = minf(0.0032, 2.5 / (sign.text.length() * 46.0))
	sign.outline_size = 0
	sign.modulate = CYAN
	sign.double_sided = false
	sign.position = Vector3(0, ROOF - 0.02, _front(i) + 0.07)
	sign.visibility_range_end = 70.0
	root.add_child(sign)


func _front(i: int) -> float:
	return 1.2 if Sites.kind_of(i) == "surface" else -0.36


static func _stone(tint := CONCRETE) -> Color:
	return Surface.marked(tint, Surface.Kind.AGED)


static func _steel(tint := STEEL) -> Color:
	return Surface.marked(tint, Surface.Kind.STEEL)


# A length of the pod's round wall between two angles. 0 looks out of the door.
func _arc(kit: Kit, from: float, to: float, low: float, high: float, radius: float, tint: Color, inside: Color, thick := 0.05) -> void:
	var steps := maxi(1, ceili(absf(to - from) / 0.24))
	for k in steps:
		var a := lerpf(from, to, float(k) / steps)
		var b := lerpf(from, to, float(k + 1) / steps)
		var one := Vector3(sin(a), 0, cos(a))
		var two := Vector3(sin(b), 0, cos(b))
		var out := (one + two).normalized()
		var foot := Vector3.UP * low
		var top := Vector3.UP * high
		var near := radius - thick
		kit.quad(one * radius + foot, two * radius + foot, two * radius + top, one * radius + top, out, tint)
		kit.quad(one * near + foot, two * near + foot, two * near + top, one * near + top, -out, inside)
		kit.quad(one * near + top, two * near + top, two * radius + top, one * radius + top, Vector3.UP, tint)
		kit.quad(one * near + foot, two * near + foot, two * radius + foot, one * radius + foot, Vector3.DOWN, tint)
	for end: float in [from, to]:
		var way := Vector3(sin(end), 0, cos(end))
		var out := Vector3(cos(end), 0, -sin(end)) * (1.0 if end == to else -1.0)
		kit.quad(way * (radius - thick) + Vector3.UP * low, way * radius + Vector3.UP * low, way * radius + Vector3.UP * high, way * (radius - thick) + Vector3.UP * high, out, tint)


func _draw_pod(kit: Kit) -> void:
	kit.frame = Transform3D(Basis.IDENTITY, Sites.POD)
	var radius := Sites.POD_RADIUS
	var tall := Sites.POD_TALL
	var inside := Color("C9D3D4")
	# The shaft it drops into: a collar in the floor with a warning band round it.
	kit.tube(Vector3(0, -0.4, 0), Vector3(0, 0.08, 0), radius + 0.2, _steel(STEEL_DARK), 24)
	for k in 24:
		var turn := Basis(Vector3.UP, TAU * (k + 0.5) / 24.0)
		kit.box(turn * Vector3(0, 0.086, radius + 0.12), Vector3(0.28, 0.012, 0.13), AMBER if k % 2 else STEEL_DARK, turn, 0.0)
	kit.tube(Vector3(0, 0.08, 0), Vector3(0, 0.12, 0), radius - 0.03, _steel(), 24)
	# The shell, open at the door.
	var far := TAU - DOOR_HALF
	_arc(kit, DOOR_HALF, far, 0.1, 0.62, radius, SHELL, inside)
	_arc(kit, DOOR_HALF, far, 0.62, 0.74, radius + 0.012, CYAN.darkened(0.25), inside, 0.06)
	_arc(kit, DOOR_HALF, far, 0.74, tall - 0.3, radius, SHELL, inside)
	_arc(kit, -DOOR_HALF, DOOR_HALF, tall - 0.3, tall, radius, SHELL, inside)
	_arc(kit, DOOR_HALF, far, tall - 0.3, tall, radius, SHELL, inside)
	for side: float in [-1.0, 1.0]:
		_arc(kit, side * DOOR_HALF - 0.05, side * DOOR_HALF + 0.05, 0.1, tall - 0.28, radius + 0.03, _steel(STEEL_DARK), _steel(STEEL_DARK), 0.1)
		# Dark windows let into the sides.
		_arc(kit, side * 1.3 - 0.32, side * 1.3 + 0.32, 1.2, 1.95, radius + 0.014, _steel(STEEL_DARK), inside, 0.02)
		_arc(kit, side * 1.3 - 0.27, side * 1.3 + 0.27, 1.26, 1.89, radius + 0.022, Color("24434D"), inside, 0.02)
	kit.tube(Vector3(0, tall, 0), Vector3(0, tall + 0.1, 0), radius + 0.03, _steel(), 24)
	kit.tube(Vector3(0, tall + 0.1, 0), Vector3(0, tall + 0.26, 0), radius, SHELL, 24, 0.5)
	kit.tube(Vector3(0, tall - 0.06, 0), Vector3(0, tall - 0.03, 0), radius - 0.05, inside, 24)
	# Seats round the back, and a rail to hold.
	for k in 3:
		var turn := Basis(Vector3.UP, PI + (k - 1) * 0.72)
		kit.box(turn * Vector3(0, 0.46, 0.62), Vector3(0.46, 0.1, 0.4), Color("2F6F78"), turn, 0.03)
		kit.box(turn * Vector3(0, 0.84, 0.82), Vector3(0.46, 0.6, 0.08), Color("2F6F78"), turn, 0.03)
		kit.box(turn * Vector3(0, 0.27, 0.66), Vector3(0.12, 0.3, 0.2), _steel(), turn, 0.0)
	kit.tube(Vector3(0, 0.12, -0.05), Vector3(0, tall - 0.04, -0.05), 0.024, AMBER, 8, -1.0, false)
	kit.batch = "lit"
	for k in 12:
		var turn := Basis(Vector3.UP, TAU * k / 12.0)
		kit.box(turn * Vector3(0, tall - 0.07, 0.62), Vector3(0.34, 0.02, 0.1), WARM, turn, 0.0)
	_arc(kit, PI - 0.9, PI + 0.9, 1.5, 1.56, radius - 0.06, CYAN, CYAN, 0.02)
	kit.batch = "main"
	kit.frame = Transform3D.IDENTITY


func _draw_leaf(leaf: Node3D, side: float) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	var radius := Sites.POD_RADIUS + 0.045
	var tint := SHELL.darkened(0.06)
	var near := 0.012 * side
	var far := (DOOR_HALF + 0.03) * side
	var top := Sites.POD_TALL - 0.28
	# A window to look through, round an open middle.
	_arc(kit, near, far, 0.12, 0.62, radius, tint, tint, 0.03)
	_arc(kit, near, far, 0.62, 0.74, radius + 0.008, CYAN.darkened(0.25), tint, 0.03)
	_arc(kit, near, far, 0.74, 1.05, radius, tint, tint, 0.03)
	_arc(kit, near, far, 1.95, top, radius, tint, tint, 0.03)
	_arc(kit, near, near + 0.16 * side, 1.05, 1.95, radius, tint, tint, 0.03)
	_arc(kit, far - 0.12 * side, far, 1.05, 1.95, radius, tint, tint, 0.03)
	_arc(kit, near, near + 0.05 * side, 0.12, top, radius + 0.012, _steel(STEEL_DARK), _steel(STEEL_DARK), 0.05)
	_commit(kit, leaf)


## The terminal somebody picks a stop at, turned towards the way in.
func _draw_kiosk(kit: Kit) -> void:
	kit.frame = Transform3D(Basis(Vector3.UP, KIOSK_TURN), KIOSK)
	kit.box(Vector3(0, 0.05, 0), Vector3(0.62, 0.1, 0.5), _steel(STEEL_DARK), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.56, -0.04), Vector3(0.34, 0.96, 0.22), SHELL, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 0.7, 0.075), Vector3(0.36, 0.05, 0.02), CYAN.darkened(0.25), Basis.IDENTITY, 0.0)
	var tip := Basis(Vector3.RIGHT, -0.3)
	kit.box(Vector3(0, 1.28, 0), Vector3(0.7, 0.52, 0.12), _steel(STEEL_DARK), tip, 0.03)
	kit.box(Vector3(0, 1.55, -0.08), Vector3(0.74, 0.05, 0.18), AMBER, tip, 0.0)
	kit.batch = "lit"
	var face := Vector3(0, 1.28, 0) + tip * Vector3(0, 0, 0.066)
	kit.box(face, Vector3(0.62, 0.43, 0.008), Color("123B44"), tip, 0.0)
	# The public line and its stops.
	var stops: Array[Vector2] = [Vector2(-0.22, -0.06), Vector2(-0.12, 0.09), Vector2(0.0, 0.02), Vector2(0.09, 0.12), Vector2(0.2, 0.05), Vector2(0.14, -0.12)]
	for k in stops.size():
		var at := face + tip * Vector3(stops[k].x, stops[k].y, 0.008)
		kit.box(at, Vector3(0.045, 0.045, 0.008), AMBER if k == 2 else CYAN, tip, 0.0)
		if k > 0:
			var gap := stops[k] - stops[k - 1]
			var middle := (stops[k] + stops[k - 1]) * 0.5
			kit.box(face + tip * Vector3(middle.x, middle.y, 0.005), Vector3(gap.length(), 0.012, 0.004), CYAN.darkened(0.3), tip * Basis(Vector3.BACK, gap.angle()), 0.0)
	kit.batch = "main"
	kit.frame = Transform3D.IDENTITY


## Over a surface station: a slab, four posts and a roof with the name on it.
func _draw_shelter(kit: Kit) -> void:
	kit.box(Vector3(0, -0.72, -0.45), Vector3(3.9, 1.56, 3.9), _stone(), Basis.IDENTITY, 0.05)
	for side: float in [-1.0, 1.0]:
		for k in 6:
			kit.box(Vector3(side * (0.15 + k * 0.3), 0.064, 1.36), Vector3(0.18, 0.012, 0.1), AMBER, Basis.IDENTITY, 0.0)
		for z: float in [-2.2, 0.82]:
			kit.box(Vector3(side * 1.78, 1.55, z), Vector3(0.16, 3.0, 0.16), _steel(), Basis.IDENTITY, 0.03)
			kit.box(Vector3(side * 1.78, 0.14, z), Vector3(0.3, 0.16, 0.3), _steel(STEEL_DARK), Basis.IDENTITY, 0.02)
		kit.tube(Vector3(side * 1.78, 2.5, 0.78), Vector3(side * 1.78, 2.94, 0.3), 0.035, _steel(STEEL_DARK), 6)
		# A low side wall, which leaves the view through.
		kit.box(Vector3(side * 1.78, 0.55, -1.2), Vector3(0.1, 0.96, 1.9), _stone(), Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 1.78, 1.05, -1.2), Vector3(0.14, 0.06, 1.94), _steel(), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.55, -2.2), Vector3(3.5, 0.96, 0.1), _stone(), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.05, -2.2), Vector3(3.5, 0.06, 0.14), _steel(), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, ROOF + 0.06, -0.68), Vector3(4.2, 0.14, 3.7), _steel(STEEL_DARK), Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, ROOF + 0.17, -0.68), Vector3(4.0, 0.1, 3.5), SHELL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, ROOF - 0.02, 1.2), Vector3(3.0, 0.42, 0.12), _steel(STEEL_DARK), Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, ROOF - 0.26, 1.21), Vector3(3.0, 0.05, 0.14), AMBER, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.2, ROOF - 0.02, -0.5), Vector3(0.12, 0.03, 2.4), WARM, Basis.IDENTITY, 0.0)
	kit.batch = "main"


## Indoors the name hangs on a beam in front of the pod.
func _draw_header(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.36, 1.6, -0.5), Vector3(0.18, 3.2, 0.24), _steel(), Basis.IDENTITY, 0.03)
		kit.box(Vector3(side * 1.36, 0.1, -0.5), Vector3(0.32, 0.2, 0.36), _steel(STEEL_DARK), Basis.IDENTITY, 0.02)
		for k in 3:
			kit.box(Vector3(side * 1.36, 0.42 + k * 0.24, -0.5), Vector3(0.2, 0.11, 0.26), AMBER, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, ROOF - 0.02, -0.42), Vector3(2.9, 0.4, 0.14), _steel(STEEL_DARK), Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, ROOF - 0.26, -0.41), Vector3(2.9, 0.05, 0.16), AMBER, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0, ROOF - 0.31, -0.46), Vector3(2.4, 0.03, 0.1), WARM, Basis.IDENTITY, 0.0)
	kit.batch = "main"


## The Black Market's round room. Its middle is in front of the pod.
func _draw_chamber(kit: Kit) -> void:
	var middle := Sites.MARKET - Sites.terminal_of(Sites.by_id("black_market"))
	var radius := Sites.MARKET_RADIUS
	var rise := Sites.MARKET_RISE
	var face := radius - 0.1
	kit.frame = Transform3D(Basis.IDENTITY, middle)
	var outline := PackedVector2Array()
	for k in WALL_SIDES:
		outline.append(Vector2(sin(TAU * k / WALL_SIDES), cos(TAU * k / WALL_SIDES)) * (radius + 0.6))
	kit.plate(outline, -0.2, 0.0, _stone(Color("8B8E8B")), false)
	for k in WALL_SIDES:
		var turn := Basis(Vector3.UP, TAU * (k + 0.5) / WALL_SIDES)
		var wide := 2.0 * face * tan(PI / WALL_SIDES)
		kit.quad(turn * Vector3(-wide * 0.5, 0, face), turn * Vector3(wide * 0.5, 0, face), turn * Vector3(wide * 0.5, rise - 0.5, face), turn * Vector3(-wide * 0.5, rise - 0.5, face), turn * Vector3.FORWARD, _stone().darkened(0.05 * (k % 2)))
		# The roof leans in from the walls to a flat middle.
		var inner := face - 1.0
		var slim := 2.0 * inner * tan(PI / WALL_SIDES)
		kit.quad(turn * Vector3(-wide * 0.5, rise - 0.5, face), turn * Vector3(wide * 0.5, rise - 0.5, face), turn * Vector3(slim * 0.5, rise, inner), turn * Vector3(-slim * 0.5, rise, inner), Vector3.DOWN, _stone().darkened(0.12))
		kit.quad(turn * Vector3(-slim * 0.5, rise, inner), turn * Vector3(slim * 0.5, rise, inner), Vector3(0, rise, 0), Vector3(0, rise, 0) + turn * Vector3(-0.001, 0, 0.001), Vector3.DOWN, _stone().darkened(0.18))
		var post := Basis(Vector3.UP, TAU * k / WALL_SIDES)
		kit.box(post * Vector3(0, (rise - 0.4) * 0.5, face / cos(PI / WALL_SIDES) - 0.06), Vector3(0.2, rise - 0.4, 0.2), _steel(), post, 0.0)
		for row: Array in [[2.62, 0.06, Color("9A5A34")], [2.46, 0.04, STEEL_DARK]]:
			kit.tube(turn * Vector3(-wide * 0.5, row[0], face - 0.16), turn * Vector3(wide * 0.5, row[0], face - 0.16), row[1], row[2], 6, -1.0, false)
		kit.box(turn * Vector3(0, 0.12, face - 0.03), Vector3(wide, 0.24, 0.08), _steel(STEEL_DARK), turn, 0.0)
	kit.batch = "lit"
	for k in 8:
		var turn := Basis(Vector3.UP, TAU * k / 8.0)
		kit.box(turn * Vector3(0, rise - 0.06, 2.6), Vector3(1.3, 0.04, 0.14), WARM, turn, 0.0)
	kit.batch = "main"
	for k in 8:
		var turn := Basis(Vector3.UP, TAU * k / 8.0)
		kit.box(turn * Vector3(0, rise - 0.02, 2.6), Vector3(1.44, 0.06, 0.26), _steel(STEEL_DARK), turn, 0.0)
	kit.frame = Transform3D.IDENTITY


# What stops somebody, in the game and on the server.
func _solidify(frame: Transform3D, kind: String) -> void:
	var pod := CollisionShape3D.new()
	var drum := CylinderShape3D.new()
	drum.radius = Sites.POD_RADIUS + 0.05
	drum.height = Sites.POD_TALL + 0.2
	pod.shape = drum
	pod.transform = frame * Transform3D(Basis.IDENTITY, Sites.POD + Vector3.UP * drum.height * 0.5)
	_solids.add_child(pod)
	_block(frame, KIOSK + Vector3.UP * 0.78, Vector3(0.6, 1.56, 0.4), KIOSK_TURN)
	match kind:
		"surface":
			_block(frame, Vector3(0, -0.72, -0.45), Vector3(3.9, 1.56, 3.9))
			_block(frame, Vector3(0, ROOF + 0.1, -0.68), Vector3(4.2, 0.24, 3.7))
			_block(frame, Vector3(0, 0.55, -2.2), Vector3(3.5, 1.06, 0.12))
			for side: float in [-1.0, 1.0]:
				_block(frame, Vector3(side * 1.78, 0.55, -1.2), Vector3(0.12, 1.06, 1.9))
				for z: float in [-2.2, 0.82]:
					_block(frame, Vector3(side * 1.78, 1.55, z), Vector3(0.18, 3.0, 0.18))
		"market":
			_solid_header(frame)
			var middle := Transform3D(Basis.IDENTITY, Sites.MARKET)
			var radius := Sites.MARKET_RADIUS
			_block(middle, Vector3(0, -0.08, 0), Vector3(radius * 2.2, 0.16, radius * 2.2))
			_block(middle, Vector3(0, Sites.MARKET_RISE + 0.1, 0), Vector3(radius * 2.2, 0.2, radius * 2.2))
			for k in WALL_SIDES:
				var turn := TAU * (k + 0.5) / WALL_SIDES
				_block(middle, Vector3(0, Sites.MARKET_RISE * 0.5, radius + 0.15).rotated(Vector3.UP, turn), Vector3(2.4, Sites.MARKET_RISE, 0.5), turn)
		_:
			_solid_header(frame)


func _solid_header(frame: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		_block(frame, Vector3(side * 1.36, 1.6, -0.5), Vector3(0.2, 3.2, 0.26))


func _block(frame: Transform3D, at: Vector3, size: Vector3, turn := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = frame * Transform3D(Basis(Vector3.UP, turn), at)
	_solids.add_child(shape)
