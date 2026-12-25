extends Node3D
## The storm drains as they stand in the world, over drain_sites.gd's middle. A server gets
## the solid parts alone.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Build := preload("res://scripts/world_gen/storm_drains/drain_build.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const LAMP_EVERY := 10.0
const LAMP_UP := 1.86
const DAYLIGHT := Color("CFE6F2")
const DAY_GLOW := 1.5
const PAINT := Color("F0E6C4")

var lamps: Array[Lamp] = []
var caches: Array[Cache] = []
## The painted signs: {label, room, way, pads}.
var signs: Array[Dictionary] = []
## Everything that is only there to be looked at.
var inner: Node3D

var _shafts: Array[OmniLight3D] = []
var _sky: StandardMaterial3D


func setup(with_looks: bool) -> void:
	name = "Tunnels"
	position = Sites.HUB
	add_child(Build.new(false).body())
	if not with_looks:
		return
	inner = Node3D.new()
	inner.name = "Inside"
	add_child(inner)
	Build.new(true).commit(inner)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = Build.water()
	var flow := ShaderMaterial.new()
	flow.shader = load("res://scripts/world_gen/storm_drains/drain_water.gdshader")
	water.material_override = flow
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.add_child(water)
	_hang_lamps()
	_paint_signs()
	_open_shafts()
	for k in Sites.CACHES.size():
		var cache := Cache.new()
		cache.setup(k, Sites.CACHES[k][0], Sites.cache_at(k))
		add_child(cache)
		caches.append(cache)


func _hang(at: Transform3D) -> void:
	var lamp := Lamp.new()
	# About one in four has a bad contact.
	lamp.setup(at, 0.9 if lamps.size() % 4 == 2 else 0.0)
	add_child(lamp)
	lamps.append(lamp)


func _hang_lamps() -> void:
	for run in Sites.runs():
		var frame := Sites.frame_of(run)
		var long: float = run["long"]
		var count := roundi(long / LAMP_EVERY)
		for k in count:
			if run["dark"] and k > 0 and k < count - 1:
				continue
			# Between two ribs, on one side and then the other.
			var z := (k + 0.5) * long / count
			var side := 1.0 if k % 2 == 0 else -1.0
			if Build._by_niche(run, z, side):
				side = -side
			_hang(frame * Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3(side * (Sites.HALF - 0.01), LAMP_UP, z)))
	for id in Sites.ROOMS:
		var room := Sites.ROOMS[id]
		var half: float = room["half"]
		# In two opposite corners, on the walls beside them.
		for turn: float in [0.0, PI]:
			var spin := Basis(Vector3.UP, turn)
			var at := spin * Vector3(half - 1.1, 2.5, -half + 0.01)
			_hang(Transform3D(spin, Vector3(room["at"].x + at.x, at.y, room["at"].y + at.z)))


# Beside every mouth of a chamber, what lies that way.
func _paint_signs() -> void:
	for id in Sites.ROOMS:
		var room := Sites.ROOMS[id]
		var beside: float = -(Sites.HALF + 0.1 + float(room["half"])) * 0.5
		for way in Sites.WAYS:
			var pads := Sites.reached_by(id, way)
			var wall := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(room["at"].x, 0, room["at"].y) + Vector3(way.x, 0, way.y) * float(room["half"]))
			if not pads.is_empty():
				pads.sort_custom(func(a: StringName, b: StringName) -> bool: return Sites.route(id, a).size() < Sites.route(id, b).size())
				var names := pads.map(func(pad: StringName) -> String: return Sites.ROOMS[pad]["name"])
				var words: String = names[0]
				if names.size() > 1:
					words += "\n" + "  ·  ".join(names.slice(1, 4))
				var label := _stencil(words, wall * Transform3D(Basis.IDENTITY, Vector3(beside, 2.3, 0.03)), 44 if names.size() == 1 else 34)
				label.width = (float(room["half"]) - Sites.HALF - 0.3) / label.pixel_size
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				signs.append({"label": label, "room": id, "way": way, "pads": pads})
				# An arrow towards the mouth that is beside it.
				_arrow(wall * Transform3D(Basis.IDENTITY, Vector3(beside, 1.4, 0.03)), Places.PLACES[pads[0]]["tint"])
	for i in Sites.entrances().size():
		var foot := Sites.ladder_of(i)
		_stencil("UP TO\n" + Sites.title_of(i).to_upper(), foot * Transform3D(Basis.IDENTITY, Vector3(0, Sites.SHAFT.y + 0.62, Sites.SHAFT.z + 0.03)), 40)


func _stencil(words: String, at: Transform3D, size: int) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = size
	label.pixel_size = 0.0045
	label.outline_size = 0
	label.modulate = PAINT
	label.line_spacing = -4.0
	label.shaded = true
	label.visibility_range_end = 60.0
	label.transform = at
	inner.add_child(label)
	return label


func _arrow(at: Transform3D, tint: Color) -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = 0.9
	for part: Array in [[Vector3(-0.1, 0, 0), Vector3(0.7, 0.13, 0.012), 0.0], [Vector3(0.2, 0.11, 0), Vector3(0.38, 0.12, 0.012), -PI * 0.25], [Vector3(0.2, -0.11, 0), Vector3(0.38, 0.12, 0.012), PI * 0.25]]:
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		bar.mesh = mesh
		bar.material_override = coat
		bar.visibility_range_end = 60.0
		bar.transform = at * Transform3D(Basis(Vector3.BACK, part[2]), part[0])
		inner.add_child(bar)


# Daylight through the grate at the top of each ladder.
func _open_shafts() -> void:
	_sky = StandardMaterial3D.new()
	_sky.albedo_color = DAYLIGHT
	_sky.emission_enabled = true
	_sky.emission = DAYLIGHT
	_sky.emission_energy_multiplier = DAY_GLOW
	for i in Sites.entrances().size():
		var foot := Sites.ladder_of(i)
		var pane := MeshInstance3D.new()
		var sheet := BoxMesh.new()
		sheet.size = Vector3(Sites.SHAFT.x - 0.1, 0.04, Sites.SHAFT.z - 0.5)
		pane.mesh = sheet
		pane.material_override = _sky
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pane.transform = foot * Transform3D(Basis.IDENTITY, Vector3(0, Sites.SHAFT_TOP - 0.05, Sites.SHAFT.z * 0.5 - 0.2))
		inner.add_child(pane)
		var light := OmniLight3D.new()
		light.light_color = DAYLIGHT
		light.omni_range = 7.0
		light.light_energy = 1.3
		light.shadow_enabled = false
		light.transform = foot * Transform3D(Basis.IDENTITY, Vector3(0, 3.4, Sites.SHAFT.z * 0.5))
		inner.add_child(light)
		_shafts.append(light)


## Every frame. `here` is where the player is in this space, `day` how light it is outside.
func present(delta: float, here: Vector3, inside: bool, day: float) -> void:
	visible = inside
	if not inside:
		return
	for lamp in lamps:
		lamp.present(delta, lamp.position.distance_to(here))
	_sky.emission_energy_multiplier = lerpf(0.12, DAY_GLOW, day)
	for light in _shafts:
		light.visible = light.position.distance_to(here) < 40.0
		light.light_energy = lerpf(0.25, 1.3, day)


func lamp_near(at: Vector3) -> Lamp:
	var best: Lamp = null
	for lamp in lamps:
		if not lamp.broken and (best == null or lamp.position.distance_squared_to(at) < best.position.distance_squared_to(at)):
			best = lamp
	return best
