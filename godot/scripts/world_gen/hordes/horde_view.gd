extends Node3D
## Hordes as they are seen and heard from further off than anybody's zombies are up: a crowd of
## plain figures that walk, in the very places where the real ones take over, and their voices run
## together. The first time that one comes within earshot, a line says where it is and where it goes.

const Beat := preload("res://scripts/beat.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Hud := preload("res://scripts/world_gen/poi_generator_hud.gd")

const SEEN := 1400.0
const BEYOND := 100.0
const NEAREST := 95.0  # Nearer than this only the real ones are shown.
const HEARD := 420.0
const TELLS := 330.0
const INDOORS := 130.0  # From how far off one hears those who fill a building.
const WALLS := -5.0  # Decibels that its walls take,
const DULL := 700.0  # and what is above this pitch.
const FORGETS := 700.0
const FEELS := 1.0 / 60.0
const EASES := 3.0
const JUMPS := 40.0
const SPREADS := 8.0  # Seconds in which a horde that stays somewhere becomes a crowd.
const CLOTHES: Array[Color] = [Color("4a4b47"), Color("5a4a3c"), Color("3d4650"), Color("6a6455"), Color("46392f"), Color("505a4c"), Color("6b5148")]
const WINDS: Array[String] = ["EAST", "SOUTHEAST", "SOUTH", "SOUTHWEST", "WEST", "NORTHWEST", "NORTH", "NORTHEAST"]
const LURED: Array[String] = ["Walking %s along the road", "Drawn by gunfire", "Following an engine", "Drawn by a noise", "Drawn by the lights", "Drawn by a generator", "Drawn by a base", "Drawn by a base", "Running from the fire", "Their noise is drawing in more"]

var _beat := Beat.new(1.0 / 60.0)
var zone: Node3D
var hud: Hud
var _rows: Callable
var _housed: Dictionary[int, Array] = {}  # [where it is told to be, the building that it fills]
var _crowds: Array[MultiMeshInstance3D] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _at: Dictionary[int, Vector2] = {}
var _heading: Dictionary[int, float] = {}
var _ground: Dictionary[int, PackedFloat32Array] = {}  # Under the middle, and then under each of them.
var _stood: Dictionary[int, float] = {}  # From 0, in file, to 1, as a crowd stands.
var _next := 0
var _feel_wait := 0.0
var _feels := false
var _known: Dictionary[int, bool] = {}


## `told` returns what Hordes.pack_rows() says, of whoever runs the zombies.
func setup(ground: Node3D, told: Callable) -> void:
	name = "Hordes"
	zone = ground
	_rows = told
	hud = Hud.new()
	add_child(hud)
	var look := ShaderMaterial.new()
	look.shader = preload("res://scripts/world_gen/hordes/horde_walk.gdshader")
	var body := figure()
	body.surface_set_material(0, look)
	for slot in Hordes.SLOTS:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.use_custom_data = true
		many.mesh = body
		many.instance_count = Hordes.CROWD_MOST
		many.visible_instance_count = 0
		for i in Hordes.CROWD_MOST:
			many.set_instance_color(i, CLOTHES[(i * 5 + slot) % CLOTHES.size()].lightened(fmod(i * 0.37, 0.12)))
		var crowd := MultiMeshInstance3D.new()
		crowd.multimesh = many
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		crowd.visible = false
		add_child(crowd)
		_crowds.append(crowd)
		if WorldSfx.silent:
			continue
		var voice := AudioStreamPlayer3D.new()
		voice.stream = preload("res://audio/soundscape/horde_far.wav")
		voice.bus = WorldSfx.effects_bus()
		voice.unit_size = 34.0
		voice.max_distance = HEARD
		voice.max_db = -8.0
		voice.attenuation_filter_cutoff_hz = 20500.0
		add_child(voice)
		_voices.append(voice)


func _process(delta: float) -> void:
	# Nearer than NEAREST none of these is shown, so none is close enough to tell.
	delta = _beat.due(delta)
	if delta <= 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := zone.to_local(camera.global_position)
	var here := Vector2(eye.x, eye.z)
	var up: Dictionary[int, bool] = {}
	_feel_wait += delta
	_feels = _feel_wait >= FEELS
	if _feels:
		_feel_wait = 0.0
	for each: Array in Hordes.checked(_rows.call()):
		var slot := int(each[0])
		up[slot] = true
		_show(slot, each, here, delta)
	for slot in Hordes.SLOTS:
		if not up.has(slot):
			_crowds[slot].visible = false
			_at.erase(slot)
			_known.erase(slot)
			if slot < _voices.size():
				_voices[slot].stop()


func _show(slot: int, each: Array, here: Vector2, delta: float) -> void:
	var told := Vector2(each[1], each[2])
	var at: Vector2 = _at.get(slot, told)
	var anew := not _at.has(slot) or at.distance_to(told) >= JUMPS
	var ease_in := 1.0 - exp(-EASES * delta)
	at = at.lerp(told, ease_in) if at.distance_to(told) < JUMPS else told
	_at[slot] = at
	_heading[slot] = lerp_angle(_heading.get(slot, each[3]), each[3], ease_in)
	var gap := here.distance_to(at)
	var house := _house_of(slot, each)
	_tell(slot, each, here, gap, house)
	if gap > SEEN + BEYOND:
		# Neither to be seen nor heard from here, so the land under it is not asked for.
		_crowds[slot].visible = false
		_ground.erase(slot)
		if slot < _voices.size() and _voices[slot].playing:
			_voices[slot].stop()
		return
	var stands := float(is_crowd(each))
	_stood[slot] = stands if anew else move_toward(_stood.get(slot, stands), stands, delta / SPREADS)
	var ground := _feel(slot, at, Vector2.from_angle(_heading[slot]), anew)
	var middle := zone.to_global(Vector3(at.x, ground[0], at.y))
	if slot < _voices.size():
		var voice := _voices[slot]
		voice.global_position = middle + Vector3.UP * 1.5
		voice.volume_db = linear_to_db(clampf(float(each[4]) / Hordes.MOST, 0.05, 1.0)) - 2.0 + (WALLS if house else 0.0)
		voice.unit_size = 14.0 if house else 34.0
		voice.attenuation_filter_cutoff_hz = DULL if house else 20500.0
		if gap < HEARD and not voice.playing:
			voice.play(randf() * 12.0)
		elif gap > HEARD * 1.1 and voice.playing:
			voice.stop()
	var crowd := _crowds[slot]
	var unseen := clampi(int(each[5]), 0, Hordes.CROWD_MOST)
	crowd.visible = gap < SEEN and unseen > 0 and house == null
	if not crowd.visible:
		return
	crowd.global_transform = Transform3D(Basis.IDENTITY, middle)
	var head := Vector2.from_angle(_heading[slot])
	var shown := 0
	# The last places are the ones that nobody has come up in yet.
	for i in range(int(each[4]) - unseen, int(each[4])):
		var spot := _place(slot, at, head, i)
		if spot.distance_to(here) < NEAREST or shown >= Hordes.CROWD_MOST:
			continue
		var turn := Basis(Vector3.UP, atan2(-head.x, -head.y) + sin(i * 7.7) * lerpf(0.25, PI, _stood[slot])).scaled(Vector3.ONE * (0.94 + fmod(i * 0.173, 0.12)))
		crowd.multimesh.set_instance_transform(shown, Transform3D(turn, zone.to_global(Vector3(spot.x, ground[i + 1], spot.y)) - middle))
		crowd.multimesh.set_instance_custom_data(shown, Color(fmod(i * 0.618, 1.0), float(each[6]), 0.85 + fmod(i * 0.29, 0.3), 0.0))
		shown += 1
	crowd.multimesh.visible_instance_count = shown


func _place(slot: int, at: Vector2, head: Vector2, i: int) -> Vector2:
	var stood: float = smoothstep(0.0, 1.0, _stood.get(slot, 0.0))
	if stood <= 0.0:
		return Hordes.place_of(at, head, i)
	return Hordes.place_of(at, head, i).lerp(Hordes.stands_at(at, i), stood)


func _house_of(slot: int, each: Array) -> Houses.House:
	if not is_crowd(each):
		_housed.erase(slot)
		return null
	var told := Vector2(each[1], each[2])
	if not _housed.has(slot) or _housed[slot][0] != told:
		_housed[slot] = [told, Houses.at(told)]
	return _housed[slot][1]


static func is_crowd(each: Array) -> bool:
	return int(each[10]) == Hordes.Why.CROWD and int(each[6]) == 0


## The land is dear to ask, and they are slow: two of them are enough, sixty times a second.
func _feel(slot: int, at: Vector2, head: Vector2, anew: bool) -> PackedFloat32Array:
	var ground: PackedFloat32Array = _ground.get(slot, PackedFloat32Array())
	anew = anew or ground.is_empty()
	ground.resize(Hordes.CROWD_MOST + 1)
	if not anew and not _feels:
		return ground
	for n in (ground.size() if anew else 2):
		_next = (_next + 1) % ground.size()
		var i := n if anew else _next
		var spot := at if i == 0 else _place(slot, at, head, i - 1)
		ground[i] = Places.height_at(spot.x, spot.y)
	_ground[slot] = ground
	return ground


## Said once for each time that one comes near.
func _tell(slot: int, each: Array, here: Vector2, gap: float, house: Houses.House) -> void:
	if gap > FORGETS:
		_known.erase(slot)
	if gap > (INDOORS if house else TELLS) or _known.has(slot) or int(each[4]) < Hordes.ENOUGH:
		return
	_known[slot] = true
	var off := Vector2(each[1], each[2]) - here
	if house:
		hud.announce("MOANING TO THE " + wind_of(off), "It comes from inside " + house.title, "horde")
		return
	var why: String = LURED[clampi(int(each[10]), 0, LURED.size() - 1)]
	hud.announce(("CROWD TO THE " if is_crowd(each) else "HORDE TO THE ") + wind_of(off), why % wind_of(Vector2.from_angle(each[3])).to_lower() if why.contains("%s") else why, "horde")


static func wind_of(way: Vector2) -> String:
	return WINDS[posmod(roundi(way.angle() / TAU * 8.0), 8)]


# The figure

## About 300 triangles. UV.x says how much a part swings with the step and UV.y from which height;
## the arms reach a little forward, and the head hangs.
static func figure() -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color(1.25, 1.2, 1.05)
	var dark := Color(0.62, 0.62, 0.68)
	for side: float in [-1.0, 1.0]:
		_limb(made, [Vector3(side * 0.10, 0.92, 0.0), Vector3(side * 0.115, 0.50, -0.01), Vector3(side * 0.12, 0.06, 0.03)], [0.095, 0.07, 0.05], dark, side, 0.92)
		_limb(made, [Vector3(side * 0.12, 0.05, 0.05), Vector3(side * 0.13, 0.04, -0.15)], [0.05, 0.045], Color(0.35, 0.32, 0.3), side, 0.92)
		_limb(made, [Vector3(side * 0.21, 1.42, -0.03), Vector3(side * 0.26, 1.14, -0.08)], [0.062, 0.05], Color.WHITE, -side * 0.5, 1.42)
		_limb(made, [Vector3(side * 0.26, 1.14, -0.08), Vector3(side * 0.23, 0.93, -0.24), Vector3(side * 0.22, 0.86, -0.31)], [0.046, 0.036, 0.04], skin, -side * 0.5, 1.42)
	_limb(made, [Vector3(0, 0.86, 0.0), Vector3(0, 1.06, 0.0), Vector3(0, 1.32, -0.03), Vector3(0, 1.47, -0.07)], [0.155, 0.15, 0.19, 0.09], Color.WHITE, 0.0, 0.9, 1.25)
	_limb(made, [Vector3(0, 1.45, -0.07), Vector3(0, 1.55, -0.12)], [0.055, 0.05], skin, 0.0, 0.9)
	_limb(made, [Vector3(0, 1.52, -0.13), Vector3(0, 1.60, -0.14), Vector3(0, 1.70, -0.13), Vector3(0, 1.76, -0.11)], [0.06, 0.085, 0.09, 0.045], skin, 0.0, 0.9)
	made.generate_normals()
	return made.commit()


static func _limb(made: SurfaceTool, through: Array, wide: Array, tint: Color, swing: float, hinge: float, broad := 1.0) -> void:
	const SIDES := 7
	var rings: Array = []
	for i in through.size():
		var along: Vector3 = (through[mini(i + 1, through.size() - 1)] - through[maxi(i - 1, 0)]).normalized()
		var across := along.cross(Vector3.FORWARD if absf(along.z) < 0.8 else Vector3.UP).normalized()
		var over := across.cross(along).normalized()
		var ring: Array = []
		for k in SIDES:
			var turn := TAU * k / SIDES
			ring.append(through[i] + across * cos(turn) * float(wide[i]) * broad + over * sin(turn) * float(wide[i]))
		rings.append(ring)
	made.set_color(tint)
	made.set_uv(Vector2(swing, hinge))
	made.set_smooth_group(0)
	for i in rings.size() - 1:
		for k in SIDES:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % SIDES]
			var c: Vector3 = rings[i + 1][k]
			var d: Vector3 = rings[i + 1][(k + 1) % SIDES]
			for corner: Vector3 in [a, b, c, b, d, c]:
				made.add_vertex(corner)
	for end: int in [0, rings.size() - 1]:
		for k in SIDES:
			var fan: Array = [through[end], rings[end][k], rings[end][(k + 1) % SIDES]]
			if end == 0:
				fan.reverse()
			for corner: Vector3 in fan:
				made.add_vertex(corner)
