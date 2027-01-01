extends Node
## Takes the pictures of weapons and items that the HUD and the backpack show, from the real models.
## Needs a screen: godot --path godot res://tools/bake_item_icons.tscn
## With -- --only=drone,part_ it takes only those whose names begin like that. They land in assets/icons/items. Run it again when a model changes or a weapon is added.

const WeaponModel := preload("res://scripts/rifle_mockup.gd")
const Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")
const Throwables := preload("res://scripts/throwables/throwables_meshes.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Pick := preload("res://scripts/world_gen/loot_pickup.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const Small := preload("res://scripts/world_gen/loot_small_meshes.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const INTO := "res://assets/icons/items/"
const GUN := Vector2i(384, 144)
const THING := Vector2i(160, 160)
const TILT := Vector3(20, 30, 0)
const PART := Vector2i(192, 120)
const OVER := 3  # Drawn this much larger, then shrunk, for clean edges.

var _view := SubViewport.new()
var _rig := Node3D.new()
var _only: PackedStringArray = []
var _camera := Camera3D.new()


## `-- --only=coffee,soap` bakes no more than those.
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INTO))
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_CLEAR_COLOR
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("E4DFD8")
	sky.environment.ambient_light_energy = 1.9
	_view.add_child(sky)
	_light(Vector3(-36, -30, 0), Color("FFF1E2"), 1.3)
	_light(Vector3(-21, 149, -16), Color("DDE5F3"), 0.7)
	_light(Vector3(35, 34, 0), Color("E8EBF0"), 0.6)
	_view.add_child(_rig)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.add_child(_camera)
	_camera.make_current()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",")
	for kind in Weapons.ORDER:
		if kind == "" or not _wanted(kind):
			continue
		var model: Node3D = WeaponModel.new()
		model.use_saved_build = false
		_view.add_child(model)
		model.show_kind(kind)
		if kind == "bow":
			model._round.hide()  # Across the bow it would make everything else small.
		_view.remove_child(model)
		# From the front; edge on there is nothing to see of a shield.
		await _snap(model, kind, Vector3(-90, 0, 0) if kind == "riot_shield" else Vector3(0, 0, -90) if kind == "bow" else Vector3.ZERO, GUN)
	for id in Gadgets.ORDER:
		await _snap(Throwables.shown(id), id, TILT, THING)
	for pair: Array in [[Pick.Kind.AMMO, "ammo"], [Pick.Kind.ARMOR, "armor"], [Pick.Kind.MEDKIT, "medkit"]]:
		var shown := MeshInstance3D.new()
		shown.mesh = Pick.mesh_of(pair[0])
		shown.material_override = Pick.paint_of(pair[0])
		await _snap(shown, pair[1], TILT, THING)
	for id: String in ["fuel_can", "repair_kit", "salvage", "bundle", "parcel", "medicine", "book_guns", "book_cars", "book_locks"] + Goods.Gadgets.IDS.filter(func(id: String) -> bool: return id != "road_flare"):
		await _snap(Goods.make(id), id, Vector3(12, 12, 42) if id == "fishing_rod" else TILT, THING)
	for id: String in ["town_corn", "town_fish", "town_water"]:
		await _snap(_dimmed(Goods.make(id)), id, TILT, THING)
	for id: String in ["steel", "ingot", "marine_part", "barricade", "roadblock", "road_flare"]:
		await _snap(_sketch(id), id, TILT, THING)
	var looks: Array[String] = []
	for item: String in AmmoTypes.all():  # One picture for all the rifle rounds of a kind.
		if AmmoTypes.look_of(item) not in looks:
			looks.append(AmmoTypes.look_of(item))
			await _snap(_dimmed(Goods.make(item)), looks[-1], Vector3(24, 24, 0), THING)
	for part in GunParts.all():
		await _snap(Attachments.alone(part), GunParts.item_of(part), Vector3(16, 24, 0), PART)
	# What lies on the ground, and is traded.
	for id: String in ["coffee", "smokes", "whiskey", "batteries", "soap", "hardware", "scrap", "bandage", "antibiotics"]:
		await _snap(_small(id), id, TILT, THING)
	for id: String in Food.IDS:
		if id != "canteen":
			await _snap(_small("food", id), id, TILT, THING)
	for id: String in ["raw_meat", "cooked_meat"]:
		await _snap(_small("food", id), id, TILT, THING)
	for id: String in ["hide", "fish"]:
		await _snap(_sketch(id), id, Vector3(50, 0, 0) if id == "hide" else Vector3(0, 20, 0), THING)
	print("bake_item_icons  DONE")
	get_tree().quit()


func _wanted(id: String) -> bool:
	return _only.is_empty() or id in _only or (id.begins_with("part_") and "part_" in _only) or (id.begins_with("rounds_") and "rounds_" in _only)


static func _small(what: String, which := "") -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = Small.mesh_of(what, which, 1)
	return _dimmed(shown)


static func _dimmed(shown: MeshInstance3D) -> MeshInstance3D:
	var paint := Kit.painted()
	paint.albedo_color = Color(0.66, 0.66, 0.66)  # The light in here is made for dark guns.
	shown.material_override = paint
	return shown


func _light(turn: Vector3, tint: Color, energy: float) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = turn
	lamp.light_color = tint
	lamp.light_energy = energy
	_view.add_child(lamp)


static func _bounds(node: Node3D, by: Transform3D) -> AABB:
	var all := AABB()
	if node is MeshInstance3D and node.mesh:
		all = by * node.get_aabb()
	for child in node.get_children():
		if child is Node3D and child.visible:
			var part := _bounds(child, by * child.transform)
			if part.has_surface():
				all = all.merge(part) if all.has_surface() else part
	return all


func _snap(what: Node3D, id: String, turn: Vector3, size: Vector2i) -> void:
	if not _wanted(id):
		what.free()
		return
	_view.size = size * OVER
	_rig.add_child(what)
	_rig.rotation_degrees = turn
	await get_tree().process_frame
	await get_tree().process_frame
	var box := _bounds(_rig, Transform3D(_rig.basis, Vector3.ZERO))
	_camera.position = box.get_center() + Vector3(0, 0, 4)
	_camera.size = maxf(box.size.y, box.size.x * size.y / size.x) * 1.04
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 8:  # The first with a new paint comes out empty while its shader is built.
		await RenderingServer.frame_post_draw
	var picture := _view.get_texture().get_image()
	picture.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	picture.fix_alpha_edges()
	picture.save_png(INTO + id + ".png")
	what.free()


## Goods with no model of their own that stands alone.
static func _sketch(id: String) -> Node3D:
	if id == "road_flare":
		var stick := MeshInstance3D.new()
		stick.mesh = RoadFlare._sculpt()
		var red := StandardMaterial3D.new()
		red.albedo_color = Color("C8321F")
		red.roughness = 0.7
		stick.material_override = red
		stick.rotation_degrees = Vector3(0, 0, -50)
		var holder := Node3D.new()
		holder.add_child(stick)
		return holder
	var kit := Kit.new()
	kit.ground_shade = false
	var steel := Color("6E7984")
	var wood := Color("B98350")
	match id:
		"hide":
			var fur := Color("7A5233")
			kit.pillow(Vector3.ZERO, Vector3(0.62, 0.08, 0.86), fur)
			for side: float in [-1.0, 1.0]:
				kit.pillow(Vector3(side * 0.34, 0, 0.3), Vector3(0.34, 0.06, 0.17), fur.darkened(0.15))
				kit.pillow(Vector3(side * 0.34, 0, -0.3), Vector3(0.34, 0.06, 0.17), fur.darkened(0.15))
			kit.pillow(Vector3(0, 0, -0.5), Vector3(0.24, 0.06, 0.26), fur.darkened(0.15))
			kit.pillow(Vector3(0, 0.03, 0.02), Vector3(0.24, 0.07, 0.6), fur.lightened(0.25))
		"fish":
			var skin := Color("5F7F8C")
			kit.pillow(Vector3.ZERO, Vector3(0.9, 0.3, 0.14), skin)
			kit.pillow(Vector3(0.02, -0.05, 0.02), Vector3(0.74, 0.18, 0.13), Color("B9C8C6"))
			for way: float in [-1.0, 1.0]:
				kit.box(Vector3(-0.5, way * 0.1, 0), Vector3(0.2, 0.08, 0.03), skin.darkened(0.2), Basis(Vector3.BACK, -way * 0.7), 0.01)
			kit.box(Vector3(0.0, 0.17, 0), Vector3(0.24, 0.09, 0.02), skin.darkened(0.2), Basis(Vector3.BACK, 0.15), 0.01)
			kit.tube(Vector3(0.32, 0.04, 0.05), Vector3(0.32, 0.04, 0.075), 0.025, Color("16181C"), 10)
		"steel":
			for i in 5:
				var row := i / 3
				kit.box(Vector3((i % 3 - 1.0 + row * 0.5) * 0.2, row * 0.13, 0), Vector3(0.17, 0.11, 0.8), steel.lightened(0.12 * (i % 2)), Basis.IDENTITY, 0.02)
		"ingot":
			for i in 3:
				kit.box(Vector3((i - 0.5) * 0.36 if i < 2 else 0.0, 0.0 if i < 2 else 0.17, 0), Vector3(0.3, 0.15, 0.6), Color("B9822A").lightened(0.1 * i), Basis.IDENTITY, 0.03)
		"marine_part":
			for i in 8:
				var way := Vector3.UP.rotated(Vector3.BACK, TAU * i / 8.0)
				kit.box(way * 0.34, Vector3(0.12, 0.16, 0.13), steel, Basis(Vector3.BACK, TAU * i / 8.0), 0.01)
			kit.tube(Vector3(0, 0, -0.06), Vector3(0, 0, 0.06), 0.3, steel, 28)
			kit.tube(Vector3(0, 0, -0.1), Vector3(0, 0, 0.1), 0.11, Color("2F7FA8"), 20)
		"barricade":
			for side: float in [-0.42, 0.42]:
				kit.box(Vector3(side, 0, -0.05), Vector3(0.12, 0.95, 0.09), wood.darkened(0.25), Basis.IDENTITY, 0.01)
			for i in 3:
				kit.box(Vector3(0, -0.3 + i * 0.3, 0.03), Vector3(1.15, 0.19, 0.06), wood.lightened(0.08 * i), Basis(Vector3.BACK, deg_to_rad([4.0, -3.0, 2.0][i])), 0.01)
		"roadblock":
			kit.box(Vector3(0, 0.1, 0), Vector3(1.2, 0.34, 0.1), Color("E9E6DF"), Basis.IDENTITY, 0.01)
			for i in 4:
				kit.box(Vector3(-0.45 + i * 0.3, 0.1, 0.01), Vector3(0.12, 0.34, 0.1), Color("D8472F"), Basis.IDENTITY, 0.0)
			for side: float in [-0.45, 0.45]:
				kit.box(Vector3(side, -0.2, 0), Vector3(0.09, 0.5, 0.09), steel, Basis.IDENTITY, 0.01)
				kit.box(Vector3(side, -0.44, 0), Vector3(0.12, 0.07, 0.5), steel, Basis.IDENTITY, 0.01)
	var holder := Node3D.new()
	var parts: Dictionary = kit.commit(holder, Kit.painted())
	assert(not parts.is_empty())
	return holder
