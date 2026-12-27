extends Node3D
## Station shells, terminals and sliding doors. GL Compatibility: painted or unshaded
## StandardMaterial3D, no custom shaders, one OmniLight per nearby station.

const Kit := preload("res://scripts/map_kit.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const CONCRETE := Color("8E918C")
const STEEL := Color("5A656E")
const STEEL_DARK := Color("2C343A")
const AMBER := Color("E2A92A")
const CYAN := Color("7FE0E6")
const LIT := 48.0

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
	var pair := doors[i]
	var left := pair.get_node("Left") as Node3D
	var right := pair.get_node("Right") as Node3D
	var slide := 1.15 if open else 0.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(left, "position:x", -0.62 - slide, 0.28)
	tween.tween_property(right, "position:x", 0.62 + slide, 0.28)


func doors_open(i: int) -> bool:
	if i < 0 or i >= doors.size():
		return false
	return (doors[i].get_node("Left") as Node3D).position.x < -1.2


func _station(i: int, draw: bool) -> void:
	var root := Node3D.new()
	root.name = "Station_%s" % Sites.STATIONS[i]["id"]
	root.transform = Sites.frame_of(i)
	add_child(root)
	var frame := root.transform
	_block(frame, Vector3(0, 0.7, 0), Vector3(0.7, 1.4, 0.5))
	if Sites.kind_of(i) == "market":
		_chamber(root, frame, draw)
	elif Sites.kind_of(i) == "surface":
		_hatch(root, frame, draw)
	if draw:
		_kiosk(root)
	_door_pair(root, i, draw)
	if draw:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("D7F4F6")
		lamp.light_energy = 1.4
		lamp.omni_range = 9.0
		lamp.shadow_enabled = false
		lamp.position = Vector3(0, 2.4, 0)
		root.add_child(lamp)
		lights.append(lamp)


func _kiosk(root: Node3D) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "stand"
	kit.box(Vector3(0, 0.05, 0), Vector3(0.92, 0.1, 0.68), STEEL_DARK)
	kit.box(Vector3(0, 0.62, 0), Vector3(0.48, 1.08, 0.28), STEEL)
	kit.box(Vector3(0, 1.34, 0), Vector3(0.86, 0.58, 0.18), STEEL_DARK)
	kit.box(Vector3(0, 1.66, 0), Vector3(0.86, 0.06, 0.22), AMBER)
	kit.commit(root, Kit.painted(), ["stand"])
	var pane := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.74, 0.46)
	pane.mesh = sheet
	pane.material_override = Boot.unshaded(Color("123B44"))
	pane.position = Vector3(0, 1.34, 0.1)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane)
	var sign := Label3D.new()
	sign.text = Sites.name_of(_index_of(root)).to_upper()
	sign.font_size = 28
	sign.pixel_size = 0.004
	sign.modulate = CYAN
	sign.position = Vector3(0, 1.38, 0.12)
	root.add_child(sign)


func _index_of(root: Node3D) -> int:
	return Sites.by_id(root.name.trim_prefix("Station_"))


func _hatch(root: Node3D, frame: Transform3D, draw: bool) -> void:
	# Elevator collar: four walls, a roof and a floor, so the hatch is a real room.
	var walls: Array[Array] = [
		[Vector3(0, 1.5, -1.55), Vector3(3.3, 3.0, 0.22)],
		[Vector3(-1.55, 1.5, 0), Vector3(0.22, 3.0, 3.3)],
		[Vector3(1.55, 1.5, 0), Vector3(0.22, 3.0, 3.3)],
		[Vector3(0, 3.05, 0), Vector3(3.3, 0.18, 3.3)],
		[Vector3(0, 0.04, 0), Vector3(3.3, 0.08, 3.3)],
	]
	for wall: Array in walls:
		_block(frame, wall[0], wall[1])
		if draw:
			_box_mesh(root, wall[0], wall[1], CONCRETE)


func _chamber(root: Node3D, frame: Transform3D, draw: bool) -> void:
	_block(frame, Vector3(0, -0.08, 0), Vector3(Sites.MARKET_RADIUS * 2.0, 0.16, Sites.MARKET_RADIUS * 2.0))
	_block(frame, Vector3(0, Sites.MARKET_RISE + 0.1, 0), Vector3(Sites.MARKET_RADIUS * 2.0, 0.2, Sites.MARKET_RADIUS * 2.0))
	if draw:
		_box_mesh(root, Vector3(0, 0.02, 0), Vector3(Sites.MARKET_RADIUS * 1.8, 0.06, Sites.MARKET_RADIUS * 1.8), STEEL_DARK)
		_box_mesh(root, Vector3(0, Sites.MARKET_RISE, 0), Vector3(Sites.MARKET_RADIUS * 1.8, 0.1, Sites.MARKET_RADIUS * 1.8), CONCRETE)
	for k in 10:
		var a := TAU * k / 10.0
		var at := Vector3(cos(a), Sites.MARKET_RISE * 0.5, sin(a)) * (Sites.MARKET_RADIUS - 0.2)
		at.y = Sites.MARKET_RISE * 0.5
		_block(frame, at, Vector3(1.5, Sites.MARKET_RISE, 1.5))
		if draw:
			_box_mesh(root, at, Vector3(1.5, Sites.MARKET_RISE, 1.5), CONCRETE)
	if draw:
		for k in 6:
			var z := -3.6 + k * 1.4
			_box_mesh(root, Vector3(0, Sites.MARKET_RISE - 0.18, z), Vector3(2.4, 0.06, 0.12), CYAN, true)


func _door_pair(root: Node3D, i: int, draw: bool) -> void:
	var pair := Node3D.new()
	pair.name = "Doors"
	pair.position = Vector3(0, 0, 1.55 if Sites.kind_of(i) != "hub" else 0.9)
	root.add_child(pair)
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "Left" if side < 0.0 else "Right"
		leaf.position = Vector3(side * 0.62, 1.15, 0)
		pair.add_child(leaf)
		if draw:
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.15, 2.3, 0.12)
			mesh.mesh = box
			mesh.material_override = Boot.unshaded(STEEL)
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leaf.add_child(mesh)
	doors.append(pair)


func _box_mesh(root: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = Boot.unshaded(tint)
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 220.0
	root.add_child(mesh)


func _block(frame: Transform3D, at: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = frame * Transform3D(Basis.IDENTITY, at)
	_solids.add_child(shape)
