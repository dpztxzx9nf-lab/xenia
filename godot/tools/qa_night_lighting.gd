extends Node3D
## Light after dark: the flashlight's beam by night and by day, how fires waver and how many may
## light things up, the glint in a zombie's eyes, and a landmark's main breaker cut and thrown home.
## godot --headless --path godot res://tools/qa_night_lighting.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Fire := preload("res://scripts/fire_glow.gd")
const Campfire := preload("res://scripts/world_gen/placeable_campfire.gd")
const Eyes := preload("res://scripts/zombie_eyes.gd")
const Feed := preload("res://scripts/world_gen/poi_power_feed.gd")
const Gens := preload("res://scripts/world_gen/poi_generators.gd")
const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Kind := WorldStimuli.Kind
const TOWN := &"main_street"

var fails := 0
var player: CharacterBody3D
var camera: Camera3D
var kit: TacticalFlashlight


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


## Until `done` holds, or so many seconds of the game's own time have gone.
func wait_for(done: Callable, most := 4.0) -> bool:
	var left := most
	while left > 0.0 and not done.call():
		await get_tree().physics_frame
		await get_tree().process_frame
		left -= get_physics_process_delta_time()
	return done.call()


func _ready() -> void:
	Engine.max_fps = 0
	var calm: Variant = Settings.get_value("reduced_flashes")
	Settings._current["reduced_flashes"] = false  # Only for this run; nothing is saved.
	WorldStimuli.reset()
	_check_waver()
	_check_strike()
	_check_feed()
	_check_fixture()
	var stage := _stage()
	await ticks(12)
	await _check_flashlight()
	await _check_fires(stage)
	await _check_eyes(stage)
	_check_room()
	stage.queue_free()
	await ticks(3)
	WorldStimuli.reset()
	await _check_town()
	Settings._current["reduced_flashes"] = calm
	print("%s  qa_night_lighting, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


## Open ground and the real player, with a camera of our own over their shoulder.
func _stage() -> Node3D:
	var stage := Node3D.new()
	add_child(stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0.0, 0.05, 0.0)
	stage.add_child(player)
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	rig.target = player
	player.camera_rig = rig
	stage.add_child(rig)
	kit = TacticalFlashlight.new()
	player.add_child(kit)
	return stage


# A room by day

## Daylight fills a room for whoever is in it. A roof on posts, the open and the night stay as they are.
func _check_room() -> void:
	var eyes := preload("res://scripts/world_gen/atmosphere/room_eyes.gd").new()
	var eye := Vector3(200.0, 2.0, 0.0)
	var space := get_world_3d().direct_space_state
	ok("room: the open is no room", not eyes._between_walls(eye, space))
	var room := StaticBody3D.new()
	var put := func(size: Vector3, at: Vector3) -> void:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = eye + at
		room.add_child(shape)
	put.call(Vector3(12, 0.3, 12), Vector3(0, 3, 0))
	add_child(room)
	ok("room: nor is a roof on posts", eyes._hits(eye, Vector3.UP * 9.0, space) and not eyes._between_walls(eye, space))
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]:
		put.call(Vector3(0.3, 6, 12) if way.x != 0.0 else Vector3(12, 6, 0.3), way * 6.0)
	ok("room: three walls and an open front are", eyes._between_walls(eye, space))
	eyes.inside = 1.0
	var air := Environment.new()
	air.ambient_light_energy = 0.5
	eyes.fill(air, 0.0)
	ok("room: at night it stays dark", is_equal_approx(air.ambient_light_energy, 0.5), air.ambient_light_energy)
	eyes.fill(air, 1.0)
	ok("room: by day it is bright", air.ambient_light_energy > 0.9, air.ambient_light_energy)
	room.free()


# The flashlight

func _strength(cone: MeshInstance3D) -> float:
	return (cone.material_override as ShaderMaterial).get_shader_parameter("strength")


func _check_flashlight() -> void:
	WorldStimuli.darkness = 1.0
	kit.toggle()
	await ticks(3)
	var core := kit._haze.get_node_or_null(^"Core") as MeshInstance3D
	ok("flashlight: a wide lamp with a tight bright middle", kit.spot.visible and kit.hotspot.is_visible_in_tree() and kit.hotspot.spot_angle < kit.spot.spot_angle * 0.5, [kit.spot.spot_angle, kit.hotspot.spot_angle])
	ok("flashlight: a veil and a core hang in the air", kit._haze.is_visible_in_tree() and core != null)
	if core == null:
		return
	var wide := kit._haze.mesh as CylinderMesh
	ok("flashlight: the cone opens away from the lamp", wide.top_radius < 0.1 and wide.bottom_radius > 1.0 and (core.mesh as CylinderMesh).bottom_radius < wide.bottom_radius)
	var near_end := kit._haze.global_transform * Vector3(0, wide.height * 0.5, 0)
	var far_end := kit._haze.global_transform * Vector3(0, -wide.height * 0.5, 0)
	ok("flashlight: and lies along the beam", near_end.distance_to(kit.spot.global_position) < 0.05 and (far_end - near_end).normalized().dot(-kit.spot.global_basis.z) > 0.999)
	var shader := (kit._haze.material_override as ShaderMaterial).shader
	var knobs := shader.get_shader_uniform_list().map(func(row: Dictionary) -> String: return row["name"])
	ok("flashlight: the cone is painted by light_cone.gdshader", shader.resource_path.ends_with("light_cone.gdshader") and ["tint", "strength", "edge", "dust"].all(func(knob: String) -> bool: return knob in knobs), knobs)
	ok("flashlight: dust in the veil, a tighter edge on the core", kit._haze.material_override.get_shader_parameter("dust") > 0.0 and core.material_override.get_shader_parameter("edge") > 1.6)
	var night := [kit.spot.light_energy, kit.hotspot.light_energy, _strength(kit._haze), _strength(core)]
	ok("flashlight: at night it has all its strength", is_equal_approx(night[0], kit.ENERGY) and is_equal_approx(night[1], kit.SPOT_ENERGY), night)
	WorldStimuli.darkness = 0.0
	await ticks(1)
	ok("flashlight: it eases into the sun, and does not jump", kit.gloom > 0.5 and kit.gloom < 1.0, kit.gloom)
	await wait_for(func() -> bool: return kit.gloom <= 0.0)
	var day := [kit.spot.light_energy, kit.hotspot.light_energy, _strength(kit._haze), _strength(core)]
	ok("flashlight: by day it is weaker", is_equal_approx(day[0], kit.DAY_ENERGY) and day[1] < night[1] * 0.5, day)
	ok("flashlight: and its beam all but gone from the air", day[2] < night[2] * 0.15 and day[3] < night[3] * 0.15)
	WorldStimuli.buried = func(_at: Vector3) -> bool: return true
	await wait_for(func() -> bool: return kit.gloom >= 1.0)
	ok("flashlight: under the ground it is night at noon", is_equal_approx(kit.spot.light_energy, kit.ENERGY), kit.spot.light_energy)
	WorldStimuli.buried = Callable()
	WorldStimuli.darkness = 0.5
	await wait_for(func() -> bool: return is_equal_approx(kit.gloom, 0.5))
	ok("flashlight: dusk is in between", kit.spot.light_energy > day[0] and kit.spot.light_energy < night[0], kit.spot.light_energy)
	kit.toggle()
	await ticks(2)
	ok("flashlight: off, it lights nothing", not kit.spot.is_visible_in_tree() and not kit._haze.is_visible_in_tree() and not WorldStimuli.has_beam(kit.get_instance_id()))


# Fires

func _check_waver() -> void:
	var low := INF
	var high := -INF
	var total := 0.0
	var jump := 0.0
	var calm_low := INF
	var calm_high := -INF
	var last := Fire.waver(0.0, 3.0)
	for i in range(1, 3601):
		var now := Fire.waver(i / 60.0, 3.0)
		var calm := Fire.waver(i / 60.0, 3.0, true)
		low = minf(low, now)
		high = maxf(high, now)
		calm_low = minf(calm_low, calm)
		calm_high = maxf(calm_high, calm)
		jump = maxf(jump, absf(now - last))
		total += now
		last = now
	ok("fire: it wavers", high - low > 0.2 and low > 0.7 and high < 1.3, "%.2f to %.2f" % [low, high])
	ok("fire: about its own middle", absf(total / 3600.0 - 1.0) < 0.03, total / 3600.0)
	ok("fire: and never blinks from one frame to the next", jump < 0.08, jump)
	ok("fire: calmer for those who asked for it", calm_high - calm_low < (high - low) * 0.3, calm_high - calm_low)
	ok("fire: no two in step", absf(Fire.waver(1.0, 1.0) - Fire.waver(1.0, 2.0)) > 0.005)


## The least and the most light that a lamp gives over a while.
func _watch(lamp: OmniLight3D, count := 90) -> Vector2:
	var span := Vector2(INF, -INF)
	for i in count:
		await get_tree().process_frame
		span = Vector2(minf(span.x, lamp.light_energy), maxf(span.y, lamp.light_energy))
	return span


func _is_warm(tint: Color) -> bool:
	return tint.r > tint.g and tint.g > tint.b


func _sparks_rise(sparks: CPUParticles3D) -> bool:
	return sparks != null and sparks.emitting and sparks.amount > 0 and sparks.direction.y > 0.9 and sparks.gravity.y > 0.0 and sparks.visibility_range_end > 0.0


func _check_fires(stage: Node3D) -> void:
	ok("fire: none burns yet", Fire.lights.is_empty(), Fire.lights.size())
	WorldStimuli.darkness = 1.0
	var flare := RoadFlare.launch(stage, Vector3(3, 0.4, -4), Vector3.ZERO)
	await wait_for(func() -> bool: return flare.settled and flare.burn_left < RoadFlare.BURN - 0.5)
	var glow := await _watch(flare._light)
	ok("flare: lit, warm and wavering", flare._light.visible and _is_warm(flare._light.light_color) and glow.y > glow.x * 1.03 and glow.x > 3.0, glow)
	ok("flare: sparks rise from its tip", _sparks_rise(flare._sparks) and flare._sparks.position.distance_to(flare._ember.position) < 0.01)
	ok("flare: it is on the fires' list, and calls zombies", flare._light in Fire.lights and WorldStimuli.strongest(flare.global_position).kind == Kind.FLARE)
	var camp := Campfire.new()
	camp.setup(1, 1)
	camp.position = Vector3(-3, 0, -4)
	stage.add_child(camp)
	await ticks(4)
	glow = await _watch(camp._light)
	ok("campfire: lit, warm and wavering", camp._light.visible and _is_warm(camp._light.light_color) and glow.y > glow.x * 1.03, glow)
	ok("campfire: sparks rise from it", _sparks_rise(camp._sparks))
	WorldStimuli.darkness = 0.0
	await ticks(2)
	var noon := await _watch(camp._light)
	ok("campfire: weaker by day", noon.y < glow.x * 0.75, noon)
	WorldStimuli.darkness = 1.0
	var ghost := Campfire.new()
	ghost.setup(2, 1, true)
	stage.add_child(ghost)
	ok("campfire: one only being placed gives no light", ghost._light == null and ghost._sparks == null and Fire.lights.size() == 2)
	ghost.free()
	# A landmark's own, and too many of them.
	var hearth := Fire.new()
	hearth.position = Vector3(0, 0, -6)
	stage.add_child(hearth)
	await ticks(4)
	glow = await _watch(hearth.light)
	ok("landmark fire: lit, warm and wavering", hearth.light.visible and _is_warm(hearth.light.light_color) and glow.y > glow.x * 1.03, glow)
	ok("landmark fire: three tongues of flame and sparks", hearth.flames.size() == 3 and _sparks_rise(hearth.sparks))
	var more: Array[Node3D] = [hearth]
	for i in 9:
		var fire := Fire.new()
		fire.position = Vector3(i - 4.0, 0, -12.0 - i * 3.0)
		stage.add_child(fire)
		more.append(fire)
	var shining := func() -> Array: return Fire.lights.filter(func(lamp: OmniLight3D) -> bool: return lamp.visible)
	await wait_for(func() -> bool: return shining.call().size() <= Fire.LIGHTS_MOST)
	await ticks(60)
	ok("budget: twelve burn and six light things up", Fire.lights.size() == 12 and shining.call().size() == Fire.LIGHTS_MOST, "%d of %d" % [shining.call().size(), Fire.lights.size()])
	var eye := camera.global_position
	var ranked := Fire.lights.duplicate()
	ranked.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	ok("budget: the nearest six", ranked.slice(0, Fire.LIGHTS_MOST).all(func(lamp: OmniLight3D) -> bool: return lamp.visible))
	ok("budget: the others still show their flames", more[-1].flames[0].is_visible_in_tree() and not more[-1].light.visible)
	var next: OmniLight3D = ranked[Fire.LIGHTS_MOST]
	(ranked[0] as OmniLight3D).get_parent().free()
	ok("budget: one that is gone leaves the list", Fire.lights.size() == 11)
	ok("budget: and the next one takes its place", await wait_for(func() -> bool: return next.visible))
	var far := Fire.new()
	far.position = Vector3(0, 0, -Fire.LIGHTS_REACH - 30.0)
	stage.add_child(far)
	ok("budget: none beyond its reach", not Fire.may_shine(far.light))
	for fire: Variant in more + [far, camp, flare]:  # One of them is gone already.
		if is_instance_valid(fire):
			fire.free()
	ok("fire: all put out, and none left on the list", Fire.lights.is_empty() and RoadFlare.burning().is_empty(), Fire.lights.size())
	WorldStimuli.reset()


# Eyes

func _zombie(stage: Node3D, at: Vector3) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = 100 + stage.get_child_count()
	zombie.position = at
	zombie.replica = true  # It stands where it is put.
	zombie.target_position = at
	stage.add_child(zombie)
	return zombie


## Shine a lamp from beside the camera on something.
func _shine_on(at: Vector3) -> void:
	var from := camera.global_position + Vector3(0.2, -0.1, 0)
	WorldStimuli.beam(77, from, (at - from).normalized(), 42.0, deg_to_rad(21.0))


func _check_eyes(stage: Node3D) -> void:
	WorldStimuli.reset()
	var zombie := _zombie(stage, Vector3(0, 0.05, -9))
	await ticks(20)
	var eyes: Eyes = zombie.humanoid.eyes
	ok("eyes: a zombie has them, on its head", eyes != null and eyes.bone_name == "Head" and eyes.place().y > 1.1, eyes.place() if eyes else null)
	if eyes == null:
		return
	# Look at the camera, whichever way that is for its model.
	var ahead := eyes.global_basis.z
	var to_eye := camera.global_position - eyes.place()
	zombie.rotation.y += atan2(to_eye.x, to_eye.z) - atan2(ahead.x, ahead.z)
	zombie.target_yaw = zombie.rotation.y
	await ticks(10)
	var paint := eyes.glint.material_override as ShaderMaterial
	ok("eyes: painted by zombie_eye_glint.gdshader", paint.shader.resource_path.ends_with("zombie_eye_glint.gdshader") and eyes.glint.mesh.surface_get_array_len(0) == 8)
	WorldStimuli.darkness = 1.0
	await ticks(50)
	ok("eyes: dark while nothing shines on them", eyes.shine == 0.0 and not eyes.glint.visible, eyes.shine)
	# Kept burning by asking again every step, as a real lamp does.
	var lamp := func() -> void: _shine_on(eyes.place())
	get_tree().physics_frame.connect(lamp)
	ok("eyes: they catch a flashlight in the dark", await wait_for(func() -> bool: return eyes.glint.visible and eyes.shine > 0.4), eyes.shine)
	await ticks(30)
	var beside := eyes.shine
	var shown: float = eyes.glint.get_instance_shader_parameter(&"shine")
	ok("eyes: a glint and not a lamp", shown > 0.0 and shown <= Eyes.MOST, shown)
	var aside := eyes.caught(eyes.place() + (camera.global_position - eyes.place()).rotated(Vector3.UP, 1.4))
	ok("eyes: brightest from beside the lamp", aside < beside * 0.6, [beside, aside])
	WorldStimuli.darkness = 0.0
	ok("eyes: nothing in bright daylight, lamp or no lamp", await wait_for(func() -> bool: return eyes.shine == 0.0 and not eyes.glint.visible), eyes.shine)
	await ticks(50)
	ok("eyes: and it stays so", eyes.shine == 0.0 and not eyes.is_processing())
	WorldStimuli.darkness = 1.0
	await wait_for(func() -> bool: return eyes.shine > 0.4)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 6, 0.3)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 3, -6)
	stage.add_child(wall)
	ok("eyes: no light through a wall", await wait_for(func() -> bool: return not eyes.glint.visible), eyes.shine)
	wall.free()
	get_tree().physics_frame.disconnect(lamp)
	WorldStimuli.end_beam(77)
	await wait_for(func() -> bool: return eyes.shine == 0.0)
	# By the light of a flare, which lies between them.
	var flare := RoadFlare.launch(stage, Vector3(0.4, 0.3, -5), Vector3.ZERO)
	ok("eyes: they catch a flare too", await wait_for(func() -> bool: return eyes.glint.visible and eyes.shine > 0.05), eyes.shine)
	ok("eyes: less than a flashlight", eyes.shine < beside, [eyes.shine, beside])
	flare.free()
	await wait_for(func() -> bool: return eyes.shine == 0.0)
	# And it dies in the light.
	get_tree().physics_frame.connect(lamp)
	await wait_for(func() -> bool: return eyes.shine > 0.4)
	var last := eyes.shine
	zombie.humanoid.die(Vector3.BACK)
	await ticks(4)
	ok("eyes: death does not snap them off", eyes.shine > 0.0 and eyes.shine < last, [last, eyes.shine])
	ok("eyes: they dim and close", await wait_for(func() -> bool: return eyes.shine == 0.0 and not eyes.glint.visible, Eyes.DEATH_FADE + 0.4), eyes.shine)
	await ticks(50)
	ok("eyes: and never open again", eyes.shine == 0.0 and not eyes.glint.visible)
	get_tree().physics_frame.disconnect(lamp)
	WorldStimuli.end_beam(77)
	zombie.free()


# The feed, on its own

func _check_strike() -> void:
	var dips := 0
	var last := 0.0
	for i in 240:
		var now := Feed.strike(i / 120.0, 3)
		dips += int(now < last - 0.1)
		last = now
	ok("strike: a lamp stutters as it comes up", dips >= 2, dips)
	ok("strike: dark at first, and full within a second or so", Feed.strike(0.0, 3) == 0.0 and Feed.strike(Feed.WARM.y + Feed.APART, 3) == 1.0)
	ok("strike: neighbours are not in step", range(8).any(func(n: int) -> bool: return absf(Feed.strike(0.3, n) - Feed.strike(0.3, n + 1)) > 0.05))
	var swells := true
	for i in 120:
		swells = swells and Feed.strike((i + 1) / 100.0, 3, true) >= Feed.strike(i / 100.0, 3, true)
	ok("strike: for those who want calm lights it only swells", swells)


func _check_feed() -> void:
	var feed := Feed.new()
	feed.setup([TOWN])
	var said: Array[String] = []
	feed.flooded.connect(func(_id: StringName) -> void: said.append("flooded"))
	feed.cut.connect(func(_id: StringName) -> void: said.append("cut"))
	ok("feed: whole to begin with", feed.share(TOWN) == 1.0 and not feed.busy())
	ok("feed: the breaker opens once", feed.tell(TOWN, false, false) and not feed.tell(TOWN, false, false) and said == ["cut"], said)
	var ember := feed.share(TOWN)
	ok("feed: a dying filament is left", ember > 0.0 and ember <= Feed.EMBER, ember)
	feed.advance(Feed.EMBER_TIME + 0.05)
	ok("feed: and then nothing", feed.share(TOWN) == 0.0 and not feed.live(TOWN) and not feed.busy())
	ok("feed: town lines do not bring it back", not feed.carries(TOWN, true))
	ok("feed: thrown home it floods", feed.tell(TOWN, true, false) and said[-1] == "flooded" and feed.busy() and feed.share(TOWN) < 1.0)
	feed.advance(Feed.WARM.y + Feed.APART + 0.05)
	ok("feed: and settles at full", feed.share(TOWN) == 1.0 and not feed.busy())
	feed.tell(TOWN, true, true)
	feed.advance(2.0)
	ok("feed: a generator carries it without the town", feed.backed(TOWN) and feed.carries(TOWN, false))
	ok("feed: a place it does not know is left alone", feed.share(&"nowhere") == 1.0 and feed.live(&"nowhere"))


func _check_fixture() -> void:
	var lamp := Fixture.new()
	lamp.setup(&"strip", Vector3.ZERO, 0.0, Fixture.WARM, 7.0, 1.35)
	add_child(lamp)
	lamp.set_lit(true)
	lamp.shine(1.0)
	var full := lamp.shining()
	var bright := lamp._lens.material_override
	lamp.feed(0.5)
	lamp.shine(1.0)
	ok("ceiling light: half the current, half the light", is_equal_approx(lamp.shining(), full * 0.5) and full > 1.0, [full, lamp.shining()])
	lamp.feed(0.1)
	lamp.shine(1.0)
	ok("ceiling light: its glass goes dull before it is out", lamp.shining() > 0.0 and lamp._lens.material_override != bright)
	lamp.feed(0.0)
	lamp.shine(1.0)
	ok("ceiling light: no current, no light", lamp.shining() == 0.0 and lamp.lit)
	lamp.feed(1.0)
	lamp.shine(1.0)
	ok("ceiling light: and all of it back", is_equal_approx(lamp.shining(), full) and lamp._lens.material_override == bright)
	lamp.free()


# A breaker in the open world, by the player's own hand

func _noise(kind: Kind, from: Object) -> WorldStimuli.Stimulus:
	for noise in WorldStimuli.listed_sounds():
		if noise.kind == kind and noise.source == from.get_instance_id():
			return noise
	return null


func _tap() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")


func _check_town() -> void:
	var world: Node3D = load("res://scenes/play.tscn").instantiate()
	add_child(world)
	for i in world._packs.size():
		world._send_to_sleep(i)
		world._packs[i]["rest"] = 99999.0
	world.zone.atmosphere.day_length_seconds = 1.0e9
	world.zone.atmosphere.set_time_of_day(0.0)
	await ticks(40)
	var gens: Gens = world.poi_gens
	var lamps: Node3D = world.night_lights
	var interiors: Node = world.get_node_or_null("PoiInteriors")
	var n := gens.box_of(TOWN)
	ok("town: fourteen landmarks have a breaker, all of them in", gens.boxes.size() == 14 and range(14).all(func(k: int) -> bool: return not gens.is_cut(k)))
	ok("town: lamps and rooms ask the same feed", interiors != null and lamps.feed == gens.feed and interiors._feed == gens.feed)
	if interiors == null:
		return
	player = world.player
	player.global_position = world._open_ground(gens.box_at(n) + Vector3(0, 0.12, 1.2))
	player.velocity = Vector3.ZERO
	world._snap_footing()
	await ticks(20)
	lamps.refresh()
	var detail: Node3D = world.zone.pois.node_of(TOWN).get_node("Detail")
	var glow: Node = detail.get_node("NightGlow")
	var heads: int = detail.get_meta(&"lamp_heads").size()
	var out := func() -> int: return (glow.get_meta(&"out", {}) as Dictionary).size()
	var real := func() -> int: return lamps._lights.filter(func(lamp: OmniLight3D) -> bool: return lamp.visible and lamp.light_energy > 0.0).size()
	var rooms: Array = interiors.rooms.filter(func(room: Node) -> bool: return room.pad == TOWN)
	var fixtures: Array = []
	for room: Node in rooms:
		for circuit in room.circuits:
			circuit.on = true
			circuit.refresh()
			fixtures.append_array(circuit.fixtures)
	interiors._share_light()
	ok("town: at midnight its streetlamps are lit", WorldStimuli.darkness > 0.9 and heads > 0 and out.call() == 0 and real.call() > 0, "%d heads, %d real lights" % [heads, real.call()])
	ok("town: and its rooms", not fixtures.is_empty() and fixtures.all(func(lamp: Fixture) -> bool: return lamp.lit), fixtures.size())
	ok("town: the box offers to cut the power", "Cut Main Breaker" in world._prompt.text, world._prompt.text)
	WorldStimuli.reset()
	var box: Node3D = gens.box_views[n]
	await _tap()
	ok("town: the key opens the breaker", gens.is_cut(n))
	var clunk := _noise(Kind.BREAKER, box)
	ok("town: the clunk is heard, and no light with it", clunk != null and is_equal_approx(clunk.radius, WorldStimuli.BREAKER_RADIUS) and _noise(Kind.GLOW, box) == null, clunk.radius if clunk else 0.0)
	await wait_for(func() -> bool: return not gens.feed.busy())
	await ticks(3)
	ok("town: every streetlamp is out", out.call() == heads and real.call() == 0, "%d of %d" % [out.call(), heads])
	# Rooms further off take turns, as nobody sees their lamps.
	await wait_for(func() -> bool: return fixtures.all(func(lamp: Fixture) -> bool: return not lamp.lit))
	ok("town: and every ceiling light", fixtures.all(func(lamp: Fixture) -> bool: return not lamp.lit and lamp.shining() == 0.0))
	var pane := world.zone.pois.node_of(TOWN).get_node_or_null("Shell/Pane") as MeshInstance3D
	ok("town: and the windows", pane == null or (pane.material_override as StandardMaterial3D).emission_energy_multiplier == 0.0)
	ok("town: the other landmarks keep theirs", gens.feed.share(&"camp") == 1.0 and gens.feed.live(&"lighthouse"))
	ok("town: a friend is told", Gens.unpack_breakers(gens.pack()) == 1 << n, gens.pack())
	await _tap()
	ok("town: the switch cannot strobe", gens.is_cut(n))
	# The switch goes by the real clock, and a scene timer runs fast under --fixed-fps.
	var again := Time.get_ticks_msec() + int(Gens.FLIP_AGAIN) + 100
	while Time.get_ticks_msec() < again:
		await get_tree().process_frame
	await ticks(3)
	ok("town: the box offers to restore it", "Restore Main Breaker" in world._prompt.text, world._prompt.text)
	for room: Node in rooms:
		for circuit in room.circuits:
			circuit.on = false
			circuit.refresh()
	WorldStimuli.reset()
	WorldStimuli.darkness = 1.0  # Until the world next says so itself.
	Input.action_press("interact")
	await wait_for(func() -> bool: return not gens.is_cut(n), 0.5)
	Input.action_release("interact")
	ok("town: the key throws it home", not gens.is_cut(n))
	await get_tree().process_frame
	ok("town: the breaker is heard thrown home", _noise(Kind.BREAKER, box) != null)
	var flood := _noise(Kind.GLOW, box)
	ok("town: and the flood of light is seen from afar", flood != null and is_equal_approx(flood.radius, Gens.FLOOD_GLOW) and WorldStimuli.reach_of(flood) > Gens.FLOOD_GLOW, WorldStimuli.reach_of(flood) if flood else 0.0)
	var seen: Array[float] = []
	await wait_for(func() -> bool:
		seen.append(gens.feed.share(TOWN, 0))
		return not gens.feed.busy() and seen.size() > 3)
	var dips := 0
	for i in range(1, seen.size()):
		dips += int(seen[i] < seen[i - 1] - 0.1)
	ok("town: the lamps stutter as they warm up", dips >= 1 and seen[-1] == 1.0, "%d dips in %d frames" % [dips, seen.size()])
	await ticks(3)
	ok("town: every streetlamp is back", out.call() == 0 and real.call() > 0)
	ok("town: rooms flood with light whatever their switches said", fixtures.all(func(lamp: Fixture) -> bool: return lamp.lit))
	await _check_diner(world, fixtures)
	# The generator works through the same breaker.
	var i := gens.index_of(TOWN)
	gens.boxes[n]["cut"] = true
	gens.present(0.0)
	gens.feed.advance(1.0)
	ok("town: starting the generator throws the breaker home", gens.start(i, gens.generator_at(i)) and not gens.is_cut(n))
	await wait_for(func() -> bool: return not gens.feed.busy())
	gens.present(0.0)
	ok("town: and lights its floods", gens.flood_lit(i) and gens.feed.backed(TOWN))
	world.queue_free()
	await ticks(3)


## The same from inside, where the ceiling lights are near enough to shine for real.
func _check_diner(world: Node3D, fixtures: Array) -> void:
	var gens: Gens = world.poi_gens
	var n := gens.box_of(TOWN)
	player.global_position = world._open_ground(Places.stand([TOWN, 28.0, 28.0]) + Vector3.UP * 0.4)
	player.velocity = Vector3.ZERO
	world._snap_footing()
	var light := func() -> float: return fixtures.reduce(func(sum: float, lamp: Fixture) -> float: return sum + lamp.shining(), 0.0)
	await wait_for(func() -> bool: return light.call() > 0.0, 2.0)
	var full: float = light.call()
	ok("diner: its ceiling lights shine", full > 1.0, full)
	gens.boxes[n]["cut"] = true
	await wait_for(func() -> bool: return gens.feed.busy(), 0.5)
	var ember: float = light.call()
	ok("diner: a cut leaves only a dying glow", ember < full * 0.3, ember)
	await wait_for(func() -> bool: return not gens.feed.busy())
	await ticks(3)
	ok("diner: and then the dark", light.call() == 0.0, light.call())
	gens.boxes[n]["cut"] = false
	var seen: Array[float] = []
	await wait_for(func() -> bool:
		seen.append(light.call())
		return seen.size() > 10 and not gens.feed.busy())
	await ticks(3)
	var dips := 0
	for i in range(1, seen.size()):
		dips += int(seen[i] < seen[i - 1] - 0.1)
	ok("diner: the lights stutter and come back in full", dips >= 1 and is_equal_approx(light.call(), full), "%d dips, %.2f" % [dips, light.call()])
