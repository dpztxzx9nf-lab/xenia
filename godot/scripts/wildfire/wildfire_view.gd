extends Node3D
## The wildfire as this player's own game shows and feels it: flames close by, the burning edge and
## its smoke from far off, the light, the sound, the heat, and the animals that run from it. Where it
## burns is Wildfire's to say. This node lies over the zone.

const News := preload("res://scripts/world_gen/world_news.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const Fires := preload("res://scripts/fire_grid/fire_spread_manager.gd")

const CELL := 4.5
const NEAR := 125.0  # Single flames this far out,
const MOST := 620
const EDGE := 60  # and past that as many large ones along the whole front.
const PUFFS := 6  # Of smoke for each of those.
const LOOKS := 260  # Squares looked at in one frame,
const ASKS := 5  # and how many of them may ask for their ground, which costs far more.
const BURNT_OUT := 38.0  # By then the last of them has gone down.
const EARLY := 20.0  # Seconds ahead of the front that its flames are set out.
const REDRAW := 0.4
const EDGE_EVERY := 1.5
const LIGHTS := 2

const HURTS_FROM := 0.3
const HURTS := 9.0  # Health a second in the middle of it.
const BURNS_INFECTED := 1.6  # A second, in hits.
const RUNS_FROM := 70.0  # Animals run once the front is this near.
const FEEL_EVERY := 0.5

var world: Node
var zone: Node3D
var player: CharacterBody3D
var flames := MultiMesh.new()
var edge := MultiMesh.new()
var smoke := MultiMesh.new()
## 0 to 1: the smoke around the camera.
var haze := 0.0

var _id := Vector2i(-99, -99)
var _spots: Dictionary[Vector2i, Array] = {}  # Square -> [when, size, height of the ground], or [] where nothing burns.
var _wants: Array[Vector2i] = []  # Squares whose ground is still to be asked for.
var _scan := 0
var _draw_wait := 0.0
var _edge_wait := 0.0
var _feel_wait := 0.0
var _news_wait := 3.0
var _told := false
var _lights: Array[OmniLight3D] = []
var _voice: AudioStreamPlayer3D
var _parts: Array[MultiMeshInstance3D] = []
var _coat: ShaderMaterial
var _haze_goal := 0.0
var _reach := NEAR  # How far out single flames are drawn now, so that the nearest are never the ones left out.


static func install(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Wildfire"
	made.world = host
	made.zone = live_zone
	made.player = who
	host.add_child(made)
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	var fire := ShaderMaterial.new()
	fire.shader = load("res://scripts/wildfire/wildfire_flame.gdshader")
	_coat = ShaderMaterial.new()
	_coat.shader = load("res://scripts/wildfire/wildfire_smoke.gdshader")
	_add("Flames", flames, _clump(), MOST, fire)
	_add("Edge", edge, flames.mesh, EDGE, fire)
	var sheet := QuadMesh.new()
	_add("Smoke", smoke, sheet, EDGE * PUFFS, _coat)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color("FF7A2A")
		light.omni_range = 40.0
		light.omni_attenuation = 1.1
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)
	_voice = Sounds.burning("crackle", 4.0, 170.0)
	if _voice:
		_voice.unit_size = 16.0
		_voice.autoplay = false
		add_child(_voice)
	_paint({})


func _add(named: String, many: MultiMesh, mesh: Mesh, count: int, coat: Material) -> void:
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	many.visible_instance_count = 0
	many.custom_aabb = AABB(Vector3.ONE * -3000.0, Vector3.ONE * 6000.0)
	var shown := MultiMeshInstance3D.new()
	shown.name = named
	shown.multimesh = many
	shown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	shown.material_override = coat
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.visible = false
	add_child(shown)
	_parts.append(shown)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wildfire_at", Vector4.ZERO)


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


## Five tongues of flame about a metre wide and up to one tall.
static func _clump() -> ArrayMesh:
	const RINGS: Array[Vector2] = [Vector2(0.10, 0.0), Vector2(0.17, 0.2), Vector2(0.085, 0.62), Vector2(0.0, 1.0)]
	const SIDES := 7
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in 5:
		var root := Vector2.from_angle(TAU * t / 5.0) * (0.0 if t == 0 else dice.randf_range(0.2, 0.42))
		var tall := 1.0 if t == 0 else dice.randf_range(0.4, 0.75)
		var odd := Vector2(dice.randf(), dice.randf())
		for r in RINGS.size() - 1:
			for k in SIDES:
				var a := Vector2.from_angle(TAU * k / SIDES)
				var b := Vector2.from_angle(TAU * (k + 1) / SIDES)
				var low := RINGS[r]
				var up := RINGS[r + 1]
				var corners: Array[Vector3] = [Vector3(a.x * low.x, low.y * tall, a.y * low.x), Vector3(a.x * up.x, up.y * tall, a.y * up.x), Vector3(b.x * up.x, up.y * tall, b.y * up.x), Vector3(b.x * low.x, low.y * tall, b.y * low.x)]
				for i: int in ([0, 2, 1, 0, 3, 2] if r < RINGS.size() - 2 else [0, 3, 1]):
					tool.set_normal(Vector3.UP)
					tool.set_uv2(odd)
					tool.add_vertex(corners[i] + Vector3(root.x, 0, root.y))
	return tool.commit()


func _process(delta: float) -> void:
	var fire := Wildfire.now()
	_paint(fire)
	if fire.is_empty():
		if _id.x != -99:
			_forget()
			_id = Vector2i(-99, -99)
		_mind_haze(delta, 0.0)
		return
	if fire["id"] != _id:
		_forget()
		_id = fire["id"]
	var alive := Wildfire.alive(fire)
	var eye := zone.to_local(player.global_position)
	var camera := get_viewport().get_camera_3d()
	if camera:
		eye = zone.to_local(camera.global_position)
	var here := Vector2(eye.x, eye.z)
	var gap := here.distance_to(fire["at"])
	var burns := alive > 0.0
	for part in _parts:
		part.visible = burns and shown_from(here)
	if burns:
		_edge_wait -= delta
		if _edge_wait <= 0.0:
			_edge_wait = EDGE_EVERY
			_draw_edge(fire, here)
			_haze_goal = Wildfire.smoke_at(here.x, here.y) * (0.25 if zone.is_underground(eye) else 1.0)
		if gap < 3200.0:
			_look(fire, here)
			_draw_wait -= delta
			if _draw_wait <= 0.0:
				_draw_wait = REDRAW
				_draw_near(fire, here, eye)
	else:
		_haze_goal = 0.0
		_hush()
	_mind_light(fire, alive, eye)
	_mind_haze(delta, _haze_goal * alive)
	_feel_wait -= delta
	if _feel_wait <= 0.0:
		_feel_wait = FEEL_EVERY
		if burns:
			_burn(FEEL_EVERY)
			_drive_out(eye)
	_news_wait -= delta
	if _news_wait <= 0.0:
		_news_wait = 5.0
		_tell(fire, burns)


## Nothing of it is seen from under the ground.
func shown_from(_here: Vector2) -> bool:
	return zone.atmosphere == null or zone.atmosphere.shade < 0.9


func _forget() -> void:
	_spots.clear()
	_wants.clear()
	_scan = 0
	_edge_wait = 0.0
	for many: MultiMesh in [flames, edge, smoke]:
		many.visible_instance_count = 0
	for part in _parts:
		part.visible = false
	_hush()
	if _told:
		_told = false
		News.forget(&"wildfire")


## Neither light nor sound of it.
func _hush() -> void:
	for light in _lights:
		light.visible = false
	if _voice and _voice.playing:
		_voice.stop()


func _paint(fire: Dictionary) -> void:
	if fire.is_empty():
		RenderingServer.global_shader_parameter_set(&"wildfire_at", Vector4.ZERO)
		return
	var at: Vector2 = fire["at"]
	var spot := zone.to_global(Vector3(at.x, 0, at.y))
	RenderingServer.global_shader_parameter_set(&"wildfire_at", Vector4(spot.x, spot.z, Wildfire.burned(fire), Wildfire.trail(fire)))
	RenderingServer.global_shader_parameter_set(&"wildfire_way", Vector4(Wildfire.WAY.x, Wildfire.WAY.y, Wildfire.alive(fire), 0))
	if zone.atmosphere:
		var dark: float = zone.atmosphere.get_light_trigger_factor()
		_coat.set_shader_parameter("light", lerpf(0.85, 0.09, dark))
		_coat.set_shader_parameter("glow", lerpf(0.12, 0.65, dark))


# The flames close by

# Goes round the squares about the camera, a few hundred a frame, and notes those that the front is about to reach.
func _look(fire: Dictionary, here: Vector2) -> void:
	var wide := int(NEAR * 2.0 / CELL)
	var corner := Vector2i(((here - Vector2.ONE * NEAR) / CELL).floor())
	var time := Wildfire.burned(fire)
	for i in LOOKS:
		_scan = (_scan + 1) % (wide * wide)
		var cell := corner + Vector2i(_scan % wide, floori(float(_scan) / wide))
		if _spots.has(cell):
			continue
		var spot := (Vector2(cell) + Vector2(_dice(cell, 1), _dice(cell, 2))) * CELL
		var due := Wildfire.arrival(spot - fire["at"])
		if due - time < EARLY and time - due < BURNT_OUT and due < float(fire["lasts"]):
			_spots[cell] = []
			_wants.append(cell)
	for i in mini(ASKS, _wants.size()):
		var cell: Vector2i = _wants.pop_back()
		var spot := (Vector2(cell) + Vector2(_dice(cell, 1), _dice(cell, 2))) * CELL
		var fuel := Wildfire.fuel_at(spot.x, spot.y)
		if fuel < 0.12 or spared(spot):
			continue
		# Now and then a tree goes up.
		var size := lerpf(2.2, 4.8, _dice(cell, 3)) * lerpf(0.7, 1.0, fuel) * (1.9 if _dice(cell, 4) > 0.9 else 1.0)
		_spots[cell] = [Wildfire.arrival(spot - fire["at"]), size, zone.height_at(spot.x, spot.y)]


## A base is never burnt: people have cleared the ground round it.
func spared(spot: Vector2) -> bool:
	var bases: Variant = world.get("player_bases")
	if not is_instance_valid(bases) or not bases.has_method("inside"):
		return false
	for off: Vector2 in [Vector2.ZERO, Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
		if bases.inside(Vector3(spot.x + off.x, zone.height_at(spot.x, spot.y), spot.y + off.y)):
			return true
	return false


static func _dice(cell: Vector2i, k: int) -> float:
	return float(hash(Vector3i(cell.x, cell.y, k)) % 9973) / 9973.0


func _draw_near(fire: Dictionary, here: Vector2, _eye: Vector3) -> void:
	var time := Wildfire.burned(fire)
	var count := 0
	for cell: Vector2i in _spots.keys():
		var row := _spots[cell]
		var spot := (Vector2(cell) + Vector2(_dice(cell, 1), _dice(cell, 2))) * CELL
		if spot.distance_to(here) > NEAR * 1.5 or not row.is_empty() and time - float(row[0]) > BURNT_OUT:
			_spots.erase(cell)
			continue
		if row.is_empty() or count >= MOST or spot.distance_squared_to(here) > _reach * _reach:
			continue
		flames.set_instance_transform(count, Transform3D(Basis(Vector3.UP, _dice(cell, 5) * TAU), Vector3(spot.x, row[2] - 0.1, spot.y)))
		flames.set_instance_custom_data(count, Color(row[0], row[1], _dice(cell, 6), _dice(cell, 7)))
		count += 1
	flames.visible_instance_count = count
	_reach = maxf(_reach * 0.88, 40.0) if count >= MOST else minf(_reach * 1.03, NEAR * 1.5) if count < MOST * 0.9 else _reach


# The whole front, and its smoke

func _draw_edge(fire: Dictionary, here: Vector2) -> void:
	var count := 0
	var puffs := 0
	for i in EDGE:
		# More of them ahead, where most of it is.
		var share := (i + 0.5) / EDGE * 2.0 - 1.0
		var angle := PI * share * absf(share)
		var spot := Wildfire.front(fire, angle)
		var tall := Places.height_at(spot.x, spot.y)
		if Wildfire.fuel_at(spot.x, spot.y) < 0.12:
			continue
		var gap := spot.distance_to(here)
		var odd := _dice(Vector2i(i, 77), 1)
		if gap > NEAR * 0.85:
			# Larger from further off, or it would be too thin to see.
			var size := lerpf(6.0, 10.0, odd) * clampf(gap / 500.0, 0.8, 2.2)
			edge.set_instance_transform(count, Transform3D(Basis(Vector3.UP, odd * TAU), Vector3(spot.x, tall - 0.3, spot.y)))
			edge.set_instance_custom_data(count, Color(-1.0, size, odd, 0.0))
			count += 1
		var strong := lerpf(0.35, 1.0, smoothstep(PI, 0.0, absf(angle)))
		for k in PUFFS:
			var dice := _dice(Vector2i(i, k), 3)
			smoke.set_instance_transform(puffs, Transform3D(Basis.IDENTITY, Vector3(spot.x, tall, spot.y)))
			smoke.set_instance_custom_data(puffs, Color((k + dice) / PUFFS, lerpf(0.8, 1.3, dice) * lerpf(0.6, 1.0, strong), 0.42 * strong, dice))
			puffs += 1
	edge.visible_instance_count = count
	smoke.visible_instance_count = puffs


# Light and sound come from the flames nearest to the player.
func _mind_light(fire: Dictionary, alive: float, eye: Vector3) -> void:
	var time := Wildfire.burned(fire)
	if _draw_wait == REDRAW:
		var best := [INF, INF]
		var at := [Vector3.INF, Vector3.INF]
		for cell: Vector2i in _spots:
			var row := _spots[cell]
			if row.is_empty() or Wildfire.flame(time - float(row[0])) < 0.4:
				continue
			var spot := Vector3(cell.x * CELL, row[2] + 2.0, cell.y * CELL)
			var gap := spot.distance_squared_to(eye)
			if gap < best[0]:
				if at[0].distance_to(spot) > 16.0:
					best[1] = best[0]
					at[1] = at[0]
				best[0] = gap
				at[0] = spot
			elif gap < best[1] and at[0].distance_to(spot) > 16.0:
				best[1] = gap
				at[1] = spot
		for i in LIGHTS:
			_lights[i].visible = at[i].is_finite() and best[i] < 90.0 * 90.0
			if _lights[i].visible:
				_lights[i].position = at[i] if not _lights[i].position.distance_to(at[i]) < 30.0 else _lights[i].position.lerp(at[i], 0.4)
		if _voice:
			var near: bool = at[0].is_finite() and alive > 0.0
			if near:
				_voice.position = at[0]
			if near != _voice.playing:
				_voice.playing = near
	var now := Time.get_ticks_msec() * 0.001
	for i in LIGHTS:
		_lights[i].light_energy = 5.0 * alive * (0.85 + 0.1 * sin(now * 13.0 + i * 2.0) + 0.07 * sin(now * 29.0 + i))


func _mind_haze(delta: float, goal: float) -> void:
	haze = move_toward(haze, goal, delta * 0.35)
	if zone.atmosphere:
		zone.atmosphere.smoke = haze


# What it does

func _burn(step: float) -> void:
	var spot := zone.to_local(player.global_position)
	if absf(spot.y - zone.height_at(spot.x, spot.z)) < 3.0 and not zone.is_underground(spot) and not player.dying:
		var heat := Wildfire.heat_at(spot.x, spot.z)
		if heat > HURTS_FROM and not spared(Vector2(spot.x, spot.z)):
			var inside: bool = world.has_method("_riding") and world._riding()
			player.take_damage(HURTS * heat * step * (0.3 if inside else 1.0))
	var grid: Node = world.get_node_or_null(^"FireGrid")
	if grid == null:
		return
	# Whoever is nearest to one of them counts what the fire does to it, or it would burn twice for two.
	var mine: float
	for zombie: Node3D in get_tree().get_nodes_in_group(&"zombies"):
		if zombie.get("dead") == true or zombie.get_viewport() != get_viewport():
			continue
		mine = zombie.global_position.distance_squared_to(player.global_position)
		if mine > 200.0 * 200.0 or world._bodies().any(func(body: Node3D) -> bool: return body != player and body.global_position.distance_squared_to(zombie.global_position) < mine):
			continue
		var at := zone.to_local(zombie.global_position)
		if Wildfire.heat_at(at.x, at.z) > HURTS_FROM and not zone.is_underground(at):
			grid.fires._burn_zombie(zombie, BURNS_INFECTED * step)
			BurningInfected.set_alight(zombie, 1.5)


## Every animal that the front comes near to runs, away from it and with the wind.
func _drive_out(eye: Vector3) -> void:
	var life: Node = world.get_node_or_null(^"Wildlife")
	if life == null or Vector2(eye.x, eye.z).distance_to(Wildfire.now()["at"]) > 2600.0:
		return
	for herd: StringName in [&"deer", &"grazers", &"wolves", &"hunters", &"bears", &"boars", &"rabbits", &"fowl", &"infected"]:
		for one: Variant in life.get(herd):
			if not is_instance_valid(one) or one.dead or one.led_by != 0:
				continue
			var at := zone.to_local(one.global_position)
			var due := Wildfire.due_at(at.x, at.z)
			if due < -90.0 or due > RUNS_FROM:
				continue
			var from: Vector3 = life.to_local(zone.to_global(at - Vector3(Wildfire.WAY.x, 0, Wildfire.WAY.y) * 20.0))
			if one.has_method("run_from_fire"):
				one.run_from_fire(from)
			elif one.has_method("bolt"):
				one.bolt(from)
			elif one.has_method("flee"):
				one.flee(from)


func _tell(fire: Dictionary, burns: bool) -> void:
	if not burns:
		if _told:
			_told = false
			News.over(&"wildfire", "The wildfire is out", "The rain has put it out")
		return
	var head := Wildfire.head(fire, 30.0)
	var spot := Vector3(head.x, Places.height_at(head.x, head.y), head.y)
	News.tell(&"wildfire", {"title": "Wildfire near " + _near(head), "line": "The wind drives it southeast. Animals and infected run ahead of it", "at": spot, "ends": maxf(float(fire["lasts"]) - Wildfire.burned(fire), 10.0), "tint": Color("FF7A2A")})
	_told = true


## The place that it is closest to, by name.
static func _near(spot: Vector2) -> String:
	var best := ""
	var least := INF
	for region: Dictionary in Places.regions():
		for poi: Dictionary in region["pois"]:
			if spot.distance_to(poi["at"]) < least:
				least = spot.distance_to(poi["at"])
				best = String(poi["name"]).capitalize()
	return best
