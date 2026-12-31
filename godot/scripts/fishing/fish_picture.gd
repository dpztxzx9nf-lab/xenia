extends SubViewportContainer
## A fish that swims in a picture of its own, for the card of a catch and for the log. It is only
## drawn while somebody looks at it.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const FishMesh := preload("res://scripts/fishing/fish_mesh.gd")

var _room := SubViewport.new()
var _fish: MeshInstance3D
var _clock := 0.0


func _init(size_wanted := Vector2i(400, 160)) -> void:
	name = "FishPicture"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = size_wanted
	custom_minimum_size = size_wanted
	_room.size = size_wanted * 2
	stretch = true
	stretch_shrink = 1
	_room.own_world_3d = true
	_room.transparent_bg = true
	_room.msaa_3d = Viewport.MSAA_4X
	_room.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_room)
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0, 0, 0, 0)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("AEB9CC")
	air.ambient_light_energy = 0.75
	var sky := WorldEnvironment.new()
	sky.environment = air
	_room.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.45, 0)
	sun.light_energy = 1.25
	_room.add_child(sun)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 0.46
	eye.position = Vector3(0, 0, 3)
	_room.add_child(eye)


## `sick` is how the infected ones look. An unknown one is only a dark shape.
func show_fish(id: String, sick := false, known := true) -> void:
	if is_instance_valid(_fish):
		_fish.queue_free()
	_fish = FishMesh.fish(id, 1.0, sick)
	var build: String = Catalog.FISH[id]["build"]
	_fish.scale = Vector3.ONE * (0.72 if build in ["ray", "panfish"] else 0.98)
	if not known:
		var dark := StandardMaterial3D.new()
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color = Color(0.10, 0.11, 0.15)
		_fish.material_override = dark
	_room.add_child(_fish)
	_room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_lie(build)


func rest() -> void:
	_room.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_fish) and _room.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		_fish.rotation.y = PI * 0.5 + 0.22 * sin(_clock * 0.9)


func _lie(build: String) -> void:
	# Whatever is flat is seen from above.
	_fish.rotation = Vector3(0, PI * 0.5, 0)
	_fish.rotation_order = EULER_ORDER_XYZ if build in ["flat", "ray"] else EULER_ORDER_YXZ
	if build in ["flat", "ray"]:
		_fish.rotation.x = 1.0
	if DisplayServer.get_name() != "headless":
		FishMesh.move(_fish, 0.7, 5.0)
