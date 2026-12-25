extends Node3D

# The Depot: a loading dock with a locked bay and a locked upper deck.
# The floor is at y = 0 here. Openings in the outer walls are where zombies enter.

const Barrel := preload("res://scripts/barrel.gd")
const WALL := Color("4A5260")
const TRIM := Color("353C48")
const STEEL := Color("69737E")
const WOOD := Color("8C6A45")
const CONCRETE := Color("9A9C98")
const DARK := Color("0B0C0F")

enum Area { DOCK, BAY, DECK }
## One purchase opens every shutter that leads into an area.
const DOORS := [
	{"name": "LOADING BAY", "cost": 1000, "area": Area.BAY, "at": [Vector3(7.0, 0.0, 3.5), Vector3(7.0, 0.0, -10.5)]},
	{"name": "UPPER DECK", "cost": 1500, "area": Area.DECK, "at": [Vector3(-6.6, 0.0, -1.7)]},
]
const SPAWNS := [
	[Area.DOCK, Vector3(-18.3, 0, 13), 90.0], [Area.DOCK, Vector3(-18.3, 0, 4), 90.0],
	[Area.DOCK, Vector3(-18.3, 0, -7), 90.0], [Area.DOCK, Vector3(3.5, 0, 16.3), 180.0],
	[Area.DOCK, Vector3(3.8, 0, -16.3), 0.0],
	[Area.BAY, Vector3(18.3, 0, -13), -90.0], [Area.BAY, Vector3(18.3, 0, 11), -90.0],
	[Area.BAY, Vector3(11.5, 0, -16.3), 0.0],
	[Area.DECK, Vector3(-18.3, 3, -13.8), 90.0], [Area.DECK, Vector3(-11, 3, -16.3), 0.0],
]
const BARRELS := [
	Vector3(5.6, 0, -13.5), Vector3(-16.6, 0, -2.0), Vector3(-9.4, 0, 15.6), Vector3(5.9, 0, 9.2),
	Vector3(12.6, 0, 0.6), Vector3(16.9, 0, -7.5), Vector3(-14.2, 3, -12.0),
]
const SUPPLY := Vector3(-3.5, 0, 16.0)
const USE_RANGE := 2.6

## Layout data. A map with its own floor plan replaces these before build().
var doors: Array = DOORS
var spawns: Array = SPAWNS
var drum_spots: Array = BARRELS
var supply_at := SUPPLY
## Where modes place players and objectives; a missing key keeps the mode's Depot position.
var mode_spots: Dictionary = {}

var doors_open := [false, false]
var barrels: Dictionary = {}  # index -> barrel still standing
var nav_map := RID()
var _region: NavigationRegion3D
var _shutters: Dictionary = {}


func build(with_navigation: bool) -> void:
	_lights()
	_shell()
	_dock()
	_bay()
	_deck()
	_supply()
	for spawn in spawns:
		_opening(spawn[1], spawn[2])
	for i in doors.size():
		_shutters[i] = []
		for at: Vector3 in doors[i]["at"]:
			_shutters[i].append(_shutter(at, i))
	reset_barrels()
	if with_navigation:
		_region = NavigationRegion3D.new()
		var mesh := NavigationMesh.new()
		mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		mesh.geometry_collision_mask = 1
		mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
		mesh.geometry_source_group_name = &"depot_solid"
		mesh.agent_radius = 0.5
		mesh.agent_height = 2.0
		mesh.agent_max_climb = 0.25
		mesh.agent_max_slope = 35.0
		_region.navigation_mesh = mesh
		add_child(_region)
		add_to_group("depot_solid")
		nav_map = get_world_3d().navigation_map
		rebake()


func rebake() -> void:
	if _region:
		_region.bake_navigation_mesh(false)


func area_open(area: int) -> bool:
	return area == Area.DOCK or doors_open[area - 1]


## An entrance away from everyone still standing.
func pick_spawn(living: Array[Vector3]) -> Vector3:
	var far: Array[Vector3] = []
	var best := Vector3.ZERO
	var best_gap := -1.0
	for spawn in spawns:
		if not area_open(spawn[0]):
			continue
		var at := to_global(spawn[1])
		var gap := INF
		for spot in living:
			gap = minf(gap, spot.distance_to(at))
		if gap > 8.0:
			far.append(at)
		if gap > best_gap:
			best_gap = gap
			best = at
	return far.pick_random() if not far.is_empty() else best


## How far back into the wall a zombie arriving here should be drawn.
func entrance_offset(at: Vector3) -> Vector3:
	for spawn in spawns:
		if to_local(at).distance_to(spawn[1]) < 1.2:
			return Basis(Vector3.UP, deg_to_rad(spawn[2])) * Vector3(0, 0, -1.4)
	return Vector3.ZERO


func open_door(index: int) -> void:
	if doors_open[index]:
		return
	doors_open[index] = true
	for shutter: Node3D in _shutters[index]:
		for part in shutter.get_children():
			if part is StaticBody3D:
				part.free()
		var roll := shutter.create_tween()
		roll.tween_property(shutter, "scale:y", 0.04, 0.7).set_trans(Tween.TRANS_SINE)
		roll.parallel().tween_property(shutter, "position:y", shutter.position.y + 2.75, 0.7).set_trans(Tween.TRANS_SINE)
	rebake()


func close_all() -> void:
	for i in doors.size():
		if not doors_open[i]:
			continue
		doors_open[i] = false
		for shutter: Node3D in _shutters[i]:
			shutter.free()
		_shutters[i] = []
		for at: Vector3 in doors[i]["at"]:
			_shutters[i].append(_shutter(at, i))
	rebake()


func door_near(at: Vector3) -> int:
	for i in doors.size():
		if doors_open[i]:
			continue
		for spot: Vector3 in doors[i]["at"]:
			if to_local(at).distance_to(spot) < USE_RANGE:
				return i
	return -1


func supply_near(at: Vector3) -> bool:
	return to_local(at).distance_to(supply_at) < USE_RANGE + 0.6


func reset_barrels() -> void:
	var missing := barrels.size() < drum_spots.size()
	for i in drum_spots.size():
		if barrels.has(i):
			continue
		var barrel := Barrel.new()
		barrel.index = i
		barrel.position = drum_spots[i]
		barrels[i] = barrel
		add_child(barrel)
	if missing:
		rebake()


func barrel_mask() -> int:
	var mask := 0
	for i in barrels:
		mask |= 1 << int(i)
	return mask


func door_mask() -> int:
	return int(doors_open[0]) | int(doors_open[1]) << 1


func _lights() -> void:
	var env := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("2A3442")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("AEBFD2")
	settings.ambient_light_energy = 0.55
	WorldGrade.apply(settings)
	env.environment = settings
	add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color("FFD7A6")
	key.light_energy = 0.95
	key.rotation_degrees = Vector3(-52, -24, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 52.0
	add_child(key)
	# Open roof frame that the lamps hang from.
	for z: float in [-11.0, -3.0, 2.0, 7.5, 13.0]:
		for y: float in [5.75, 6.35]:
			_box(Vector3(0, y, z), Vector3(39, 0.14, 0.2), TRIM).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in 20:
			var brace := _box(Vector3(-18.5 + i * 1.95, 6.05, z), Vector3(0.09, 0.72, 0.09), TRIM)
			brace.rotation_degrees.z = 38.0 if i % 2 == 0 else -38.0
			brace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for at: Vector3 in [Vector3(-12, 5.2, 7.5), Vector3(1, 5.2, 2), Vector3(13, 5.2, 7.5), Vector3(13, 5.2, -11), Vector3(-12, 2.3, -14)]:
		var lamp := OmniLight3D.new()
		lamp.position = at
		lamp.light_color = Color("FFC588")
		lamp.light_energy = 1.3
		lamp.omni_range = 10.0 if at.y > 3.0 else 7.0
		add_child(lamp)
		if at.y > 3.0:
			_box(at + Vector3.UP * 0.25, Vector3(1.3, 0.1, 0.3), Color("FFE3B8"), false, true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_box(at + Vector3.UP * 0.42, Vector3(0.06, 0.34, 0.06), TRIM)


func _shell() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 36), Color("646B70"), true)
	for side: int in [-1, 1]:
		_box(Vector3(side * 19.5, 3.0, 0), Vector3(1, 6, 36), WALL, true)
		_box(Vector3(0, 3.0, side * 17.5), Vector3(40, 6, 1), WALL, true)
		_box(Vector3(side * 18.95, 0.2, 0), Vector3(0.12, 0.4, 34), TRIM)
		_box(Vector3(0, 0.2, side * 16.95), Vector3(38, 0.4, 0.12), TRIM)
		_box(Vector3(side * 18.95, 3.6, 0), Vector3(0.1, 0.14, 34), Boot.PLAY_ORANGE)
		_box(Vector3(0, 3.6, side * 16.95), Vector3(38, 0.14, 0.1), Boot.PLAY_ORANGE)
		for z in range(-15, 16, 6):
			_box(Vector3(side * 18.85, 3.0, z), Vector3(0.3, 6, 0.35), TRIM)
		for x in range(-15, 16, 6):
			_box(Vector3(x, 3.0, side * 16.85), Vector3(0.35, 6, 0.3), TRIM)
	# Painted lanes.
	for i in range(-8, 9):
		_box(Vector3(2.0, 0.011, float(i) * 1.9), Vector3(0.14, 0.02, 1.0), Color("C9A43C"))


func _dock() -> void:
	_container(Vector3(1.6, 0, -7.6), Vector3(6.0, 2.6, 2.4), Color("2F6276"), Color("8A4B2C"))
	_container(Vector3(-11.4, 0, 8.2), Vector3(2.4, 2.6, 6.0), Color("7B3B2B"), Color("3D5B45"))
	_barrier(Vector3(2.0, 0, 7.6), 0.0)
	_barrier(Vector3(-2.6, 0, 10.8), 90.0)
	_barrier(Vector3(-12.6, 0, 0.6), 0.0)
	_crates(Vector3(-16.4, 0, 9.0))
	_crates(Vector3(4.9, 0, 13.4))
	_pallet(Vector3(-1.2, 0, -13.2))


func _bay() -> void:
	# The wall between dock and bay, with a shutter at each end so it can be looped.
	for piece in [[-17.0, -12.0], [-9.0, 2.0], [5.0, 17.0]]:
		var length: float = piece[1] - piece[0]
		_box(Vector3(7.0, 3.0, piece[0] + length * 0.5), Vector3(0.5, 6, length), WALL, true)
		_box(Vector3(7.0, 0.2, piece[0] + length * 0.5), Vector3(0.62, 0.4, length), TRIM)
	for z: float in [-10.5, 3.5]:
		_box(Vector3(7.0, 4.4, z), Vector3(0.5, 3.2, 3.0), WALL, true)
	_container(Vector3(13.2, 0, -4.6), Vector3(2.4, 2.6, 6.0), Color("A4702C"), Color("2F6276"))
	_container(Vector3(14.4, 0, 14.6), Vector3(6.0, 2.6, 2.4), Color("3D5B45"), Color("7B3B2B"))
	_barrier(Vector3(11.6, 0, 6.6), 90.0)
	_barrier(Vector3(10.4, 0, -13.0), 0.0)
	_crates(Vector3(17.2, 0, 3.6))
	_pallet(Vector3(16.4, 0, -10.6))


func _deck() -> void:
	_box(Vector3(-12, 2.85, -13.75), Vector3(14, 0.3, 6.5), Color("59626C"), true)
	_box(Vector3(-12, 2.85, -10.46), Vector3(14, 0.34, 0.1), Boot.PLAY_ORANGE)
	for x: float in [-15.5, -10.0, -5.3]:
		_box(Vector3(x, 1.35, -10.8), Vector3(0.32, 2.7, 0.32), TRIM, true)
	_rail(Vector3(-13.5, 3, -10.6), 11.0, 0.0)
	_rail(Vector3(-5.1, 3, -13.8), 6.4, 90.0)
	# Ramp from the dock up to the deck, with solid sides.
	var run := 9.0
	var angle := atan2(3.0, run)
	var length := sqrt(run * run + 9.0)
	var tilt := Basis(Vector3.RIGHT, angle)
	var middle := Vector3(-6.6, 1.5, -6.0)
	_slab(middle - tilt.y * 0.15, Vector3(2.8, 0.3, length), tilt, Color("727B84"))
	for x: float in [-8.1, -5.1]:
		_slab(Vector3(x, 1.5, -6.0) + tilt.y * 1.05, Vector3(0.2, 2.7, length), tilt, STEEL)
		_slab(Vector3(x, 1.5, -6.0) + tilt.y * 2.42, Vector3(0.28, 0.12, length), tilt, Boot.PLAY_ORANGE, false)
	_crates(Vector3(-17.0, 3, -15.6), 1)


func _supply() -> void:
	_box(SUPPLY + Vector3(0, 0.5, 0), Vector3(3.2, 1.0, 0.8), Color("3B4A3A"), true)
	_box(SUPPLY + Vector3(0, 1.03, 0), Vector3(3.4, 0.08, 0.95), WOOD)
	_box(SUPPLY + Vector3(0, 1.75, 0.68), Vector3(3.6, 2.9, 0.14), Color("2A3029"))
	for row in 2:
		_box(SUPPLY + Vector3(0, 1.45 + row * 0.62, 0.45), Vector3(3.2, 0.05, 0.36), WOOD)
		for i in 5:
			_box(SUPPLY + Vector3(-1.25 + i * 0.62, 1.6 + row * 0.62, 0.45), Vector3(0.36, 0.24, 0.24), [Color("6B7A3E"), Color("A07B35"), Color("7D3A2C")][(i + row) % 3])
	_sign("SUPPLIES", SUPPLY + Vector3(0, 3.45, 0.55), 180.0, 110, Color("FFD98A"))
	var lamp := OmniLight3D.new()
	lamp.position = SUPPLY + Vector3(0, 2.9, -0.9)
	lamp.light_color = Color("BFE38C")
	lamp.light_energy = 1.6
	lamp.omni_range = 5.0
	add_child(lamp)


func _opening(at: Vector3, yaw: float) -> void:
	# A dark breach in the wall with broken boards around it.
	var hole := Node3D.new()
	hole.position = at
	hole.rotation_degrees.y = yaw
	add_child(hole)
	var back := -0.62
	_box(Vector3(0, 1.25, back), Vector3(1.9, 2.5, 0.06), DARK, false, true, hole)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 1.05, 1.3, back + 0.08), Vector3(0.24, 2.6, 0.2), WOOD.darkened(0.25), false, false, hole)
	_box(Vector3(0, 2.62, back + 0.08), Vector3(2.4, 0.24, 0.2), WOOD.darkened(0.25), false, false, hole)
	var plank := _box(Vector3(-0.5, 2.12, back + 0.12), Vector3(1.2, 0.2, 0.06), WOOD, false, false, hole)
	plank.rotation_degrees.z = 14.0
	plank = _box(Vector3(0.72, 0.5, back + 0.12), Vector3(0.75, 0.2, 0.06), WOOD, false, false, hole)
	plank.rotation_degrees.z = -26.0


func _shutter(at: Vector3, index: int) -> Node3D:
	var door: Dictionary = doors[index]
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var across := index == 0
	var size := Vector3(0.24, 2.8, 3.0) if across else Vector3(2.8, 2.8, 0.24)
	_box(Vector3(0, 1.4, 0), size, Color("8B9299"), true, false, root)
	for i in 9:
		_box(Vector3(0, 0.16 + i * 0.31, 0), Vector3(size.x + (0.05 if across else 0.0), 0.05, size.z + (0.0 if across else 0.05)), Color("5E656C"), false, false, root)
	for face: float in [-1.0, 1.0]:
		var out := Vector3(face * 0.17, 1.72, 0) if across else Vector3(0, 1.72, face * 0.17)
		var yaw := face * 90.0 if across else (0.0 if face > 0.0 else 180.0)
		_sign(String(door["name"]), out, yaw, 52, Color("FFE3BB"), root)
		_sign("%d POINTS" % door["cost"], out - Vector3(0, 0.36, 0), yaw, 44, Color("FFC23D"), root)
	return root


func _container(at: Vector3, size: Vector3, low: Color, high: Color) -> void:
	for level in 2:
		var tint := low if level == 0 else high
		var middle := at + Vector3.UP * (size.y * (level + 0.5))
		_box(middle, size, tint, true)
		var ribs := int(maxf(size.x, size.z) / 0.5)
		for i in ribs:
			var along := (float(i) + 0.5) / ribs - 0.5
			if size.x > size.z:
				_box(middle + Vector3(along * size.x, 0, 0), Vector3(0.12, size.y - 0.3, size.z + 0.09), tint.darkened(0.16))
			else:
				_box(middle + Vector3(0, 0, along * size.z), Vector3(size.x + 0.09, size.y - 0.3, 0.12), tint.darkened(0.16))
		for edge: float in [-1.0, 1.0]:
			_box(middle + Vector3(0, edge * (size.y * 0.5 - 0.08), 0), Vector3(size.x + 0.12, 0.15, size.z + 0.12), tint.darkened(0.3))


func _barrier(at: Vector3, yaw: float) -> void:
	var turned := is_equal_approx(yaw, 90.0)
	_box(at + Vector3(0, 0.12, 0), Vector3(0.66, 0.24, 2.8) if turned else Vector3(2.8, 0.24, 0.66), CONCRETE.darkened(0.12), true)
	_box(at + Vector3(0, 0.6, 0), Vector3(0.36, 0.8, 2.8) if turned else Vector3(2.8, 0.8, 0.36), CONCRETE, true)
	_box(at + Vector3(0, 0.82, 0), Vector3(0.38, 0.12, 2.82) if turned else Vector3(2.82, 0.12, 0.38), Color("D0A02E"))


func _crates(at: Vector3, count: int = 3) -> void:
	for i in count:
		var spot := at + Vector3(0.0, 0.55, (float(i) - 0.5) * 1.25)
		var size := Vector3.ONE * 1.1
		if i == 2:
			spot = at + Vector3(0.1, 1.45, 0.05)
			size = Vector3(0.9, 0.7, 0.9)
		_box(spot, size, WOOD.lightened(0.05 * i), true)
		for edge: float in [-1.0, 1.0]:
			_box(spot + Vector3(0, edge * (size.y * 0.5 - 0.07), 0), Vector3(size.x + 0.06, 0.13, size.z + 0.06), WOOD.darkened(0.25))


func _pallet(at: Vector3) -> void:
	_box(at + Vector3(0, 0.08, 0), Vector3(1.4, 0.16, 1.2), WOOD.darkened(0.2), true)
	for layer in 3:
		for i in 2:
			_box(at + Vector3((i - 0.5) * 0.64, 0.28 + layer * 0.25, 0), Vector3(0.6, 0.22, 1.0), Color("B8AB90").darkened(0.05 * layer), true)


func _rail(at: Vector3, length: float, yaw: float) -> void:
	var turned := is_equal_approx(yaw, 90.0)
	for y: float in [0.5, 0.96]:
		_box(at + Vector3(0, y, 0), Vector3(0.07, 0.07, length) if turned else Vector3(length, 0.07, 0.07), Color("D0A02E"))
	var posts := int(length / 1.6)
	for i in posts + 1:
		var along := (float(i) / posts - 0.5) * length
		_box(at + (Vector3(0, 0.5, along) if turned else Vector3(along, 0.5, 0)), Vector3(0.08, 1.0, 0.08), Color("D0A02E"))
	# One solid strip, so nobody slips between the bars.
	_solid(at + Vector3(0, 0.5, 0), Vector3(0.1, 1.0, length) if turned else Vector3(length, 1.0, 0.1), Basis.IDENTITY, self)


func _sign(text: String, at: Vector3, yaw: float, font_size: int, color: Color, root: Node3D = self) -> void:
	var words := Label3D.new()
	words.text = text
	words.position = at
	words.rotation_degrees.y = yaw
	words.font_size = font_size
	words.pixel_size = 0.006
	words.modulate = color
	words.outline_size = 0
	words.double_sided = false
	root.add_child(words)


func _box(at: Vector3, size: Vector3, tint: Color, solid := false, glow := false, root: Node3D = self) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var model := BoxMesh.new()
	model.size = size
	mesh.mesh = model
	mesh.material_override = _paint(tint, glow)
	mesh.position = at
	root.add_child(mesh)
	if solid:
		_solid(at, size, Basis.IDENTITY, root)
	return mesh


func _slab(at: Vector3, size: Vector3, tilt: Basis, tint: Color, solid := true) -> void:
	_box(at, size, tint).basis = tilt
	if solid:
		_solid(at, size, tilt, self)


func _solid(at: Vector3, size: Vector3, turn: Basis, root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(turn, at)
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	body.add_child(shape)
	root.add_child(body)


var _paints: Dictionary = {}

func _paint(tint: Color, glow: bool) -> StandardMaterial3D:
	var key := [tint, glow]
	if not _paints.has(key):
		_paints[key] = Boot.unshaded(tint) if glow else Boot.matte(tint)
	return _paints[key]
