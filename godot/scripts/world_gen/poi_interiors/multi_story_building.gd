extends Node3D
## One enterable two-storey town building: ground floor, interior stairwell, second
## floor, roof hatch and a flat tactical roof with a low parapet.
##
## Front is +z, floor at y = 0. Doors swing, glass shatters, lockers search, ceiling
## lights flip and shoot out, and the roof ladder is climbed like the landmark ones.

const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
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
## A flanking hole on the +x wall, filled by a breachable masonry panel until it is blown.
const BREACH_SIDE := Rect2(1.7, 0.0, 1.3, 2.25)

var pad := &""
var title := ""
var tint := P.CREAM
var accent := P.BRICK

var doors: Array[Door] = []
var panes: Array[Pane] = []
var containers: Array[Searchable] = []
var lights: Array[StaticBody3D] = []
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


func setup(place: StringName, at: Vector3, yaw: float, name_on: String, wall: Color, trim: Color) -> void:
	name = "TownBuilding"
	pad = place
	title = name_on
	tint = wall
	accent = trim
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
	for lamp in lights:
		if lamp.has_method("set_live"):
			lamp.set_live(live)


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
	var hole := Rect2(-WIDE * 0.5 + WALL, -DEEP * 0.5 + WALL, 2.35, 3.5)
	_slab_with_hole(second_floor, STOREY, hole, P.TIMBER)
	# Roof hatch sits over the stairwell.
	var hatch := Rect2(-WIDE * 0.5 + WALL + 0.55, -DEEP * 0.5 + WALL + 0.7, HATCH, HATCH)
	_slab_with_hole(rooftop, STOREY * 2.0, hatch, P.SLATE)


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
	_box(stairwell, Vector3(-WIDE * 0.5 + WALL + 2.35, STOREY * 0.5, -DEEP * 0.5 + WALL + 1.75), Vector3(0.12, STOREY, 3.5), P.CREAM, true)
	_box(stairwell, Vector3(-WIDE * 0.5 + WALL + 2.35, STOREY * 1.5 + FLOOR, -DEEP * 0.5 + WALL + 1.75), Vector3(0.12, STOREY, 3.5), P.CREAM, true)


func _inner_wall(into: Node3D, y: float, z: float, wide: float, tall: float, door_w: float, door_h: float) -> void:
	var holes: Array[Rect2] = [Rect2(-door_w * 0.5, 0.0, door_w, door_h)]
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
		_box(wall, Vector3(mid.x, mid.y, 0), Vector3(piece.size.x, piece.size.y, 0.12), P.CREAM, true)
	# Door frame, so a later wooden barricade has something to sit in.
	_box(_detail, Vector3(1.15 - door_w * 0.5, y + door_h * 0.5, z), Vector3(0.08, door_h, 0.16), accent, true)
	_box(_detail, Vector3(1.15 + door_w * 0.5, y + door_h * 0.5, z), Vector3(0.08, door_h, 0.16), accent, true)
	_box(_detail, Vector3(1.15, y + door_h, z), Vector3(door_w + 0.16, 0.08, 0.16), accent, true)


func _stairs() -> void:
	var steps := 12
	var rise := STOREY / float(steps)
	var run := 0.26
	var x := -WIDE * 0.5 + WALL + 1.15
	var z0 := -DEEP * 0.5 + WALL + 0.35
	for i in steps:
		var y := rise * (i + 0.5)
		var z := z0 + run * (i + 0.5)
		_box(stairwell, Vector3(x, y, z), Vector3(1.9, rise, run), P.CONCRETE, true)
	# Landing onto the second floor.
	_box(stairwell, Vector3(x, STOREY + FLOOR * 0.5, z0 + run * steps + 0.45), Vector3(1.9, FLOOR, 0.9), P.TIMBER, true)


func _openings() -> void:
	_hang_door(Vector3(0, 0, DEEP * 0.5), 0.0, DOOR, accent, false)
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
	_put_container(Searchable.Kind.LOCKER, Vector3(3.6, FLOOR, 2.6), PI, P.RED)
	_put_container(Searchable.Kind.TOOLBOX, Vector3(3.4, FLOOR, -2.8), 0.0, P.STEEL_DARK)
	_put_container(Searchable.Kind.LOCKER, Vector3(3.6, STOREY + FLOOR, -2.7), 0.0, P.NAVY)
	_put_container(Searchable.Kind.TOOLBOX, Vector3(-0.2, STOREY + FLOOR, 2.7), PI, P.RED)
	_put_light(Vector3(1.2, STOREY - 0.18, 1.4), 0)
	_put_light(Vector3(1.2, STOREY * 2.0 - 0.18, 1.4), 1)
	_exit_sign(Vector3(0, 2.45, DEEP * 0.5 - 0.2))
	_exit_sign(Vector3(0, STOREY + 2.45, DEEP * 0.5 - 0.2))


func _put_container(kind: Searchable.Kind, at: Vector3, yaw: float, color: Color) -> void:
	var box := Searchable.new()
	box.setup(kind, pad, at, yaw, color)
	add_child(box)
	box.ground(at)
	containers.append(box)


func _put_light(at: Vector3, floor_at: int) -> void:
	var lamp := CeilingLight.new()
	lamp.setup(at, floor_at)
	add_child(lamp)
	lights.append(lamp)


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
	var foot := Transform3D(Basis.IDENTITY, Vector3(-WIDE * 0.5 + WALL + 1.15, STOREY + FLOOR, -DEEP * 0.5 + WALL + 1.2))
	ladder.setup(foot, STOREY - FLOOR + 0.15, Vector3(0, STOREY - FLOOR + 0.15, 0.85))
	add_child(ladder)


func _sign() -> void:
	_box(_detail, Vector3(0, STOREY * 2.0 + 0.35, DEEP * 0.5 + 0.08), Vector3(minf(title.length() * 0.38 + 0.8, WIDE - 0.6), 0.42, 0.1), accent, true)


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


## A ceiling lamp that [E] flips and a shot can knock out. Lit, it reports glow.
class CeilingLight:
	extends StaticBody3D

	const REACH := 1.7
	const GLOW := 11.0

	var on := true
	var broken := false
	var dead := false
	var floor_at := 0
	var live := true

	var _bulb: MeshInstance3D
	var _lamp: OmniLight3D
	var _glow_mat: StandardMaterial3D

	func setup(at: Vector3, which: int) -> void:
		name = "CeilingLight"
		floor_at = which
		position = at
		collision_layer = 1
		set_meta(&"surface", "metal")
		add_to_group("barrels")
		add_to_group("breakable")
		var holder := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.42, 0.16, 0.42)
		holder.shape = box
		add_child(holder)
		var pan := MeshInstance3D.new()
		var disc := BoxMesh.new()
		disc.size = Vector3(0.42, 0.06, 0.42)
		pan.mesh = disc
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color("6d7985")
		pan.material_override = iron
		pan.set_meta(&"lod", &"detail")
		add_child(pan)
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.albedo_color = Color("ffe3a3")
		_glow_mat.emission_enabled = true
		_glow_mat.emission = Color("ffe3a3")
		_glow_mat.emission_energy_multiplier = 1.65
		_bulb = MeshInstance3D.new()
		var bulb := BoxMesh.new()
		bulb.size = Vector3(0.28, 0.08, 0.28)
		_bulb.mesh = bulb
		_bulb.material_override = _glow_mat
		_bulb.position.y = -0.06
		_bulb.set_meta(&"lod", &"light")
		_bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bulb)
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color("ffe3a3")
		_lamp.omni_range = 7.5
		_lamp.light_energy = 1.35
		_lamp.position.y = -0.2
		add_child(_lamp)
		_show()

	func set_live(value: bool) -> void:
		live = value
		_show()

	func gap_to(at: Vector3) -> float:
		var gap := global_position.distance_to(at)
		return gap if gap < REACH + 1.1 else INF

	func flip() -> void:
		if broken:
			return
		on = not on
		_show()
		WorldStimuli.sound(WorldStimuli.Kind.TOOLS, global_position, 8.0, self)

	func strike(_at: Vector3, _way: Vector3, amount: float, _blow: StringName) -> void:
		hurt(amount)

	func hurt(amount: float, _way := Vector3.ZERO, _at := Vector3.INF) -> void:
		if broken or amount <= 0.0:
			return
		broken = true
		dead = true
		on = false
		remove_from_group("barrels")
		remove_from_group("breakable")
		WorldStimuli.crash(global_position, 22.0, self)
		WorldStimuli.silence(self)
		_show()

	func aim_center() -> Vector3:
		return global_position

	func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
		var to := aim_center() - from
		var miss := to - dir * to.dot(dir)
		return 0 if miss.length() < 0.28 else -1

	func _process(_delta: float) -> void:
		if on and live and not broken:
			WorldStimuli.sound(WorldStimuli.Kind.GLOW, global_position, GLOW, self)

	func _show() -> void:
		var lit := on and live and not broken
		if _bulb:
			_bulb.visible = lit
		if _lamp:
			_lamp.visible = lit
			_lamp.light_energy = 1.35 if lit else 0.0
		if not lit:
			WorldStimuli.silence(self)
