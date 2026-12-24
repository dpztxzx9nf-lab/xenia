extends Node
## Keeps the regions around the home zone. Each region's roads, buildings and distant
## outline stay; its detailed chunks come and go around the player and every buggy, a
## little each frame. It also eases the sky, sun and haze from one region into the next.
##
## A server has no camera and no single player to follow, so it keeps every chunk.

const Regions := preload("res://scripts/world_regions.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const EVERY := 0.2

var regions: Array[Node3D] = []
var dedicated := false
var current_name := ""
var blend := 0.0
var _zone: Node3D
var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _base: Dictionary = {}
var _shown := 0.0
var _wait := 0.0


func setup(zone: Node3D) -> void:
	name = "RegionStreamer"
	_zone = zone
	dedicated = zone.get_parent() == null or not "player" in zone.get_parent()
	current_name = Regions.by_id(Regions.HOME_ID)["name"]
	for spec in Regions.all():
		if spec["home"]:
			continue
		var region := Node3D.new()
		region.set_script(load(spec["script"]))
		region.name = String(spec["id"]).to_pascal_case()
		zone.add_child(region)
		region.build(zone, spec, not dedicated)
		regions.append(region)
	if dedicated:
		for region in regions:
			region.load_all()
		set_process(false)
		return
	# Ground for anything that is parked out there before the first frame.
	for region in regions:
		region.stream([] as Array[Vector2], _parked())
		while region.work():
			pass
	_bind_look()
	_show_look(true)


## The region that has the ground at a spot, or null for the home zone.
func region_over(x: float, z: float) -> Node3D:
	for region in regions:
		if region.covers(x, z):
			return region
	return null


## Load everything nearby now, after a spawn or a long jump.
func flush() -> void:
	for region in regions:
		region.stream(_eyes(), _wheels())
		while region.work():
			pass
	_show_look(true)


func _parked() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for id in Highway.IDS:
		spots.append(Highway.spot(id))
	return spots


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		for region in regions:
			region.stream(_eyes(), _wheels())
	# One piece of work a frame, so crossing into a new chunk never costs a visible hitch.
	for region in regions:
		if region.work():
			break
	_show_look(false)


func _eyes() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var play := _zone.get_parent()
	var player: Variant = play.get("player") if play else null
	if is_instance_valid(player) and player.is_inside_tree():
		spots.append(_flat(player))
	return spots


func _wheels() -> Array[Vector2]:
	var play := _zone.get_parent()
	var buggies: Variant = play.get("buggies") if play else null
	if not buggies is Dictionary or buggies.is_empty():
		return _parked()
	var spots: Array[Vector2] = []
	for buggy: Variant in buggies.values():
		if is_instance_valid(buggy) and buggy.is_inside_tree():
			spots.append(_flat(buggy))
	return spots


func _flat(body: Node3D) -> Vector2:
	var local: Vector3 = _zone.to_local(body.global_position)
	return Vector2(local.x, local.z)


# Sky and light

func _bind_look() -> void:
	var world := _zone.get_parent()
	if world == null:
		return
	for found: WorldEnvironment in world.find_children("*", "WorldEnvironment", true, false):
		_env = found.environment
	for found: DirectionalLight3D in world.find_children("*", "DirectionalLight3D", true, false):
		_sun = found
	if _env == null or _sun == null:
		_env = null
		return
	if _env.sky:
		_sky = _env.sky.sky_material as ProceduralSkyMaterial
	_base = {
		"ambient": _env.ambient_light_color, "fog": _env.fog_light_color, "fog_density": _env.fog_density,
		"sun": _sun.light_color, "sun_energy": _sun.light_energy,
	}
	if _sky:
		_base.merge({"sky_top": _sky.sky_top_color, "sky_horizon": _sky.sky_horizon_color, "ground_horizon": _sky.ground_horizon_color})


func _show_look(now: bool) -> void:
	var play := _zone.get_parent()
	var player: Variant = play.get("player") if play else null
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	var spot := _flat(player)
	current_name = Regions.region_at(spot)["name"]
	blend = 0.0
	var away: Dictionary = {}
	for region in regions:
		var part := Regions.blend_at(region.spec, spot)
		if part > blend:
			blend = part
			away = region.spec["atmosphere"]
	if _env == null or _shown == blend or (absf(blend - _shown) < 0.004 and blend > 0.0 and not now):
		return
	_shown = blend
	var mixed := func(key: String) -> Color: return (_base[key] as Color).lerp(away.get(key, _base[key]), blend)
	_env.ambient_light_color = mixed.call("ambient")
	_env.fog_light_color = mixed.call("fog")
	_env.fog_density = lerpf(_base["fog_density"], away.get("fog_density", _base["fog_density"]), blend)
	_sun.light_color = mixed.call("sun")
	_sun.light_energy = float(_base["sun_energy"]) * lerpf(1.0, away.get("sun_energy", 1.0), blend)
	if _sky:
		_sky.sky_top_color = mixed.call("sky_top")
		_sky.sky_horizon_color = mixed.call("sky_horizon")
		_sky.ground_horizon_color = mixed.call("ground_horizon")
