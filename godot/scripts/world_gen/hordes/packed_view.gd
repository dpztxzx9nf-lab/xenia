extends Node3D
## What a building full of infected shows of it: scratches on its doors, blood where they were dragged
## in over the step, and the pack of whoever hid in there. It is made from what whoever runs the
## hordes tells everybody, so all see the same. What was there stays until the player has gone.

const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const Bag := preload("res://scripts/world_gen/hordes/packed_bag.gd")
const Blood := preload("res://scripts/blood_marks.gd")
const HouseFire := preload("res://scripts/world_gen/hordes/house_fire.gd")
const Rules := preload("res://scripts/world_gen/stock/world_stock.gd")

const LOOK_EVERY := 0.5
const SHOWN := 105.0
const GONE := 150.0
const DRY := 60.0  # Seconds that the blood has been there.
const LASTS := 30000.0

var world: Node
var zone: Node3D
var player: CharacterBody3D
## Number of the building -> how many are in it.
var full: Dictionary[int, int] = {}
var signs: Dictionary[int, Signs] = {}
var fire: HouseFire

var _rows: Callable
var _wait := 0.0
var _scratches: Array[ShaderMaterial] = []


class Signs:
	extends Node3D
	var house: Houses.House
	var bag: Bag
	var blood: Blood
	var room: Node3D
	var scratches: Array[Array] = []  # [the door, its sheet]


func setup(host: Node, ground: Node3D, who: CharacterBody3D, rows: Callable) -> void:
	name = "PackedBuildings"
	world = host
	zone = ground
	player = who
	_rows = rows
	for i in 3:
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/door_scratches.gdshader")
		paint.set_shader_parameter("seed", float(i) * 0.37)
		_scratches.append(paint)
	fire = HouseFire.new()
	fire.setup(self)
	add_child(fire)


func _ready() -> void:
	global_transform = zone.global_transform
	var gadgets: Variant = world.get("throwables")
	if is_instance_valid(gadgets):
		gadgets.lit.connect(fire.catch)


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		look()


func look() -> void:
	full.clear()
	for each: Array in Hordes.checked(_rows.call()):
		if int(each[10]) == Hordes.Why.CROWD and int(each[6]) == 0:
			var house := Houses.at(Vector2(each[1], each[2]))
			if house:
				full[house.id] = int(each[4])
	var here := zone.to_local(player.global_position)
	for id in full:
		if not signs.has(id) and Houses.all()[id].middle.distance_to(here) < SHOWN:
			_put_up(Houses.all()[id])
	for id: int in signs.keys():
		var gap := signs[id].house.middle.distance_to(here)
		if gap > GONE or not full.has(id) and gap > SHOWN:
			_take_down(id)
			continue
		for row: Array in signs[id].scratches:
			if is_instance_valid(row[0]) and is_instance_valid(row[1]):
				(row[1] as Node3D).visible = row[0].state != row[0].State.BROKEN


func _put_up(house: Houses.House) -> void:
	var made := Signs.new()
	made.name = "Packed%d" % house.id
	made.house = house
	signs[house.id] = made
	add_child(made)
	var dice := RandomNumberGenerator.new()
	dice.seed = house.id * 7919 + 11
	made.blood = Blood.new(48)
	made.add_child(made.blood)
	for door in house.doors:
		_drag_blood(made.blood, door, house.way_out(door), dice)
		_scratch(made, door, dice)
	made.blood._now = DRY
	made.blood._until = LASTS
	_lay_bag(made, house)


## They were dragged in over the step, and some of them leaned on the wall.
func _drag_blood(blood: Blood, door: Vector3, out: Vector3, dice: RandomNumberGenerator) -> void:
	var side := out.cross(Vector3.UP)
	for i in 3:
		var from := door + out * (0.5 + i * 0.95) + side * dice.randf_range(-0.4, 0.4)
		var hit := _meets(from + Vector3.UP * 1.0, from + Vector3.DOWN * 1.2)
		if hit:
			blood.lay(to_local(hit["position"]), hit["normal"], out.rotated(Vector3.UP, dice.randf_range(-0.35, 0.35)), Vector2(dice.randf_range(0.5, 0.75), dice.randf_range(0.16, 0.26)), Blood.Form.SMEAR, 0.0, LASTS)
	var step := _meets(door + out * 0.95 + side * 0.5 + Vector3.UP, door + out * 0.95 + side * 0.5 + Vector3.DOWN * 1.2)
	if step:
		blood.lay(to_local(step["position"]), step["normal"], out, Vector2(0.5, 0.42), Blood.Form.POOL, 0.0, LASTS)
	for way: float in [-1.0, 1.0]:
		var at := door + side * way * dice.randf_range(1.0, 1.35) + Vector3.UP * dice.randf_range(1.05, 1.45)
		var wall := _meets(at + out * 1.0, at - out * 0.5)
		if wall and absf(wall["normal"].y) < 0.3:
			blood.lay(to_local(wall["position"]), wall["normal"], Vector3.DOWN.rotated(out, dice.randf_range(-0.5, 0.5)), Vector2(0.32, 0.13), Blood.Form.SMEAR, 0.0, LASTS)
			blood.lay(to_local(wall["position"]) + side * 0.12, wall["normal"], Vector3.UP, Vector2(0.4, 0.34), Blood.Form.SPATTER, 0.0, LASTS)


func _meets(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(from), to_global(to), 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _scratch(made: Signs, spot: Vector3, dice: RandomNumberGenerator) -> void:
	for door in _doors():
		if door.global_position.distance_to(to_global(spot)) > 0.4:
			continue
		for i in door._leaves.size():
			var leaf: MeshInstance3D = door._leaves[i]
			var box := leaf.mesh.get_aabb()
			for face: float in [-1.0, 1.0]:
				var sheet := QuadMesh.new()
				sheet.size = Vector2(box.size.x * 0.94, box.size.y * 0.8)
				var shown := MeshInstance3D.new()
				shown.mesh = sheet
				shown.material_override = _scratches[dice.randi() % _scratches.size()]
				shown.position = box.get_center() + Vector3(0, -box.size.y * 0.06, 0)
				shown.position.z = face * 0.058
				shown.rotation.y = 0.0 if face > 0.0 else PI
				shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				shown.visibility_range_end = 60.0
				leaf.add_child(shown)
				made.scratches.append([door, shown])
		return


func _doors() -> Array:
	var all: Array = []
	if is_instance_valid(world.get("no_fake")):
		all.append_array(world.no_fake.doors)
	var indoors := world.get_node_or_null(^"PoiInteriors")
	if indoors:
		for building: Node3D in indoors.buildings:
			all.append_array(building.doors)
	return all


func _lay_bag(made: Signs, house: Houses.House) -> void:
	var indoors := world.get_node_or_null(^"PoiInteriors")
	if indoors == null:
		return
	for room: Node3D in indoors.rooms:
		if zone.to_local(room.global_position).distance_to(house.stand.origin) > 0.5:
			continue
		made.room = room
		made.bag = Bag.new()
		made.bag.lay(house.pad, house.stand.affine_inverse() * house.bag, house.id * 2.1)
		made.bag.set_meta(&"stock", Rules.key_of(house.bag))
		room.add_child(made.bag)
		room.boxes.append(made.bag)
		# Nobody has seen to the lights in there for a long time.
		for circuit: Node3D in room.circuits:
			if circuit.on and circuit.at_first:
				circuit.turn(false)
			circuit.at_first = false
		world.stock.settle(made.bag)
		return


func _take_down(id: int) -> void:
	var old := signs[id]
	signs.erase(id)
	for row: Array in old.scratches:
		if is_instance_valid(row[1]):
			row[1].queue_free()
	if is_instance_valid(old.bag):
		old.room.boxes.erase(old.bag)
		old.bag.queue_free()
	old.queue_free()
