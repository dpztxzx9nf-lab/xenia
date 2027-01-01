extends Node3D
## What is under one place, over its own origin in drain_sites.gd. Its solids are there from the
## start. What is seen of it is drawn on a worker thread the first time that anybody comes near.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const Build := preload("res://scripts/world_gen/storm_drains/drain_build.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")
const Wreck := preload("res://scripts/world_gen/storm_drains/flood_wreck.gd")
const Ladder := preload("res://scripts/world_gen/storm_drains/drain_ladder.gd")
const Kit := preload("res://scripts/map_kit.gd")

const DRAWN_FROM := 260.0  # From the edge of it.
const MOUTH_SEEN := 210.0
const LID_SEEN := 14.0  # Nothing shows through a lid that is shut.
const LAMP_EVERY := 10.0
const LAMP_UP := 1.86
const LAMP_SEEN := 90.0
const DAYLIGHT := Color("CFE6F2")
const DAY_GLOW := 1.5
const PAINT := Color("F0E6C4")
const ENAMEL := Color("1E3A40")
const LIT := 40.0

## Storm water is full of earth.
const MURKY := Color(0.36, 0.34, 0.25)
const FOAM := Color(0.72, 0.7, 0.6)

signal lamp_broke(at: Vector3)

var id: StringName
var lamps: Array[Lamp] = []
var caches: Array[Cache] = []
var ladders: Array[Ladder] = []
## What a flood may leave in each mouth.
var wrecks: Array[Wreck] = []
## The painted signs: {label, room, way, ways}.
var signs: Array[Dictionary] = []
## Everything that is only there to be looked at.
var inner: Node3D
var drawn := false

var _task := -1
var _build: Build
var _lights: Array[OmniLight3D] = []
var _panes: Dictionary[int, MeshInstance3D] = {}
var _sky: StandardMaterial3D
var _flood: MeshInstance3D
var _trough: MeshInstance3D
var _murk: ShaderMaterial


func setup(which: StringName, with_looks: bool) -> void:
	id = which
	name = String(which).to_pascal_case()
	position = Sites.areas()[id]["origin"]
	add_child(Build.new(id, false).body(not with_looks))
	if not with_looks:
		return
	inner = Node3D.new()
	inner.name = "Inside"
	inner.visible = false
	add_child(inner)
	for k in Plan.CACHES.size():
		if Sites.cache_area(k) != id:
			continue
		var cache := Cache.new()
		cache.setup(k, Plan.CACHES[k][0], Sites.cache_at(k))
		add_child(cache)
		caches.append(cache)
	for i: int in Sites.areas()[id]["ways"]:
		var way := Sites.ways()[i]
		if way["kind"] != &"lid":
			if Sites.areas()[id]["wet"]:
				var wreck := Wreck.new()
				wreck.stand_in_mouth(way)
				add_child(wreck)
				caches.append(wreck)
				wrecks.append(wreck)
			continue
		var ladder := Ladder.new()
		ladder.name = "Ladder%d" % i
		ladder.number = i
		ladder.setup(way["frame"] * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.2 - Sites.SHAFT.z)), way["tall"], Vector3(0, way["tall"], -0.9))
		add_child(ladder)
		ladders.append(ladder)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Start to draw it, or have it drawn before this returns.
func draw(now := false) -> void:
	if drawn or inner == null:
		return
	if _task < 0:
		if Kit._bevel_signs.is_empty():
			Kit._make_template()  # Shared, so not by two threads at once.
		_task = WorkerThreadPool.add_task(func() -> void: _build = Build.new(id, true), false, "Draw " + name)
	if not now and not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	drawn = true
	_build.commit(inner)
	_build = null
	var wet := Build.water(id)
	if wet.get_surface_count() > 0:
		var water := MeshInstance3D.new()
		water.name = "Water"
		water.mesh = wet
		var flow := ShaderMaterial.new()
		flow.shader = load("res://scripts/world_gen/storm_drains/drain_water.gdshader")
		water.material_override = flow
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.add_child(water)
		_trough = water
		_flood = MeshInstance3D.new()
		_flood.name = "Flood"
		_flood.mesh = Build.flood(id)
		_murk = ShaderMaterial.new()
		_murk.shader = flow.shader
		_murk.set_shader_parameter("deep", MURKY)
		_murk.set_shader_parameter("pale", FOAM)
		_flood.material_override = _murk
		_flood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flood.visible = false
		inner.add_child(_flood)
	_hang_lamps()
	_paint_signs()
	_let_in_daylight()


func _hang(at: Transform3D) -> void:
	var lamp := Lamp.new()
	# About one in four has a bad contact.
	lamp.setup(at.orthonormalized(), 0.9 if lamps.size() % 4 == 2 else 0.0)
	lamp.broke.connect(func(which: Lamp) -> void: lamp_broke.emit(position + which.position))
	add_child(lamp)
	lamps.append(lamp)


func _hang_lamps() -> void:
	for run: Dictionary in Sites.areas()[id]["runs"]:
		if run["mouth"] >= 0:
			continue
		var long: float = run["long"]
		var count := maxi(roundi(long / LAMP_EVERY), 1)
		for k in count:
			if run["dark"] and k > 0 and k < count - 1:
				continue
			# Between two ribs, on one side and then the other.
			var z := (k + 0.5) * long / count
			var side := 1.0 if k % 2 == 0 else -1.0
			if Build._by_niche(run, z, side):
				side = -side
			if run["made"] == &"service":
				_hang(Sites.level_in(run, Vector3(0, float(run["crown"]) - 0.01, z)) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
			else:
				_hang(Sites.level_in(run, Vector3(side * (float(run["half"]) - 0.01), minf(LAMP_UP, float(run["spring"]) - 0.2), z), -PI * 0.5 * side))
	for room: StringName in Sites.areas()[id]["rooms"]:
		var half: float = Plan.ROOMS[room]["half"]
		var tall: float = Plan.CHAMBERS[Sites.made_of(room)]["tall"]
		# In two opposite corners, on the walls beside them.
		for turn: float in [0.0, PI]:
			var spin := Basis(Vector3.UP, turn)
			var wall := Vector2(0, -1) if turn == 0.0 else Vector2(0, 1)
			var at := Vector3(half - 1.1, minf(2.5, tall - 0.4), -half + 0.01)
			if Sites.lids_of(room).any(func(i: int) -> bool: return Sites.ways()[i]["wall"] == wall and float(Sites.ways()[i].get("shift", 0.0)) > 1.0):
				at = Vector3(1.1 - half, 3.3, at.z)
			_hang(Transform3D(spin, Sites.middle_of(room) + spin * at))


# Beside every mouth of a room, what lies that way and how far it is on foot.
func _paint_signs() -> void:
	for room: StringName in Sites.areas()[id]["rooms"]:
		var made := Sites.made_of(room)
		var half: float = Plan.ROOMS[room]["half"]
		var bare := made in [&"cellar", &"rock", &"culvert"]
		for way in Sites.WAYS:
			var run := Sites.run_at(room, way)
			if run.is_empty() or bare:
				continue
			var goals := Sites.ways_by(room, way)
			if goals.is_empty():
				continue
			var wide: float = half - float(run["half"]) - 0.3
			var wall := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Sites.middle_of(room) + Vector3(way.x, 0, way.y) * half)
			# Left of the mouth, or right of it where something tall stands in the left corner.
			var along := Vector2(wall.basis.x.x, wall.basis.x.z)
			var side := 1.0 if _tall_in(room, way - along) and not _tall_in(room, way + along) else -1.0
			var beside: float = side * (float(run["half"]) + 0.1 + half) * 0.5
			wall.origin.y += 0.25 if side > 0.0 else 0.0  # Over what a mission chalks there, see story_plan.gd.
			var far: float = Sites.reach_from(room)[Sites.ways()[goals[0]]["room"]][0]
			var words: String = String(Sites.ways()[goals[0]]["name"]).to_upper()
			if far > 5.0:
				words += "\n%d M" % (roundi(far / 10.0) * 10)
			wide = minf(wide, 2.3)
			var out := 0.03 if made != &"mine" else 0.3
			_board(wall * Transform3D(Basis.IDENTITY, Vector3(beside, 1.98, out)), Vector2(wide + 0.1, 1.5), made == &"mine")
			out += 0.035
			var label := _stencil(words, wall * Transform3D(Basis.IDENTITY, Vector3(beside, 2.2, out)), 0.21)
			label.width = (wide - 0.1) / label.pixel_size
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			signs.append({"label": label, "room": room, "way": way, "ways": goals})
			# An arrow towards the mouth that is beside it.
			_arrow(wall * Transform3D(Basis(Vector3.BACK, PI if side > 0.0 else 0.0), Vector3(beside, 1.48, out)), Build.tint_of(run))
	for i: int in Sites.areas()[id]["ways"]:
		var way := Sites.ways()[i]
		if way["kind"] == &"lid":
			var up: float = Plan.CHAMBERS[Sites.made_of(way["room"])]["tall"] - Sites.SHAFT.y
			if up > 0.7:
				_stencil("UP TO\n" + String(way["name"]).to_upper(), way["frame"] * Transform3D(Basis.IDENTITY, Vector3(0, Sites.SHAFT.y + 0.24 + minf(up - 0.24, 0.9) * 0.5, 0.03)), 0.17)


# Whether shelves or a boiler hide the walls of a corner.
static func _tall_in(room: StringName, corner: Vector2) -> bool:
	for row in Plan.DRESSING:
		if row[0] == room and row[3] in [Plan.Thing.SHELVES, Plan.Thing.BOILER] and Vector2(row[1], row[2]).is_equal_approx(corner):
			return true
	return false


# What a sign is painted on: enamel in the drains, planks in a mine.
func _board(at: Transform3D, size: Vector2, planks: bool) -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = Build.TIMBER_DARK.darkened(0.25) if planks else ENAMEL
	coat.roughness = 0.95 if planks else 0.55
	var board := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, 0.05)
	board.mesh = mesh
	board.material_override = coat
	board.visibility_range_end = 60.0
	board.transform = at
	inner.add_child(board)


## How tall its letters are is in metres. The paint throws light back, so it can be read in the dark.
func _stencil(words: String, at: Transform3D, tall: float) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 72
	label.pixel_size = tall / 72.0
	label.outline_size = 0
	label.modulate = PAINT.darkened(0.3)
	label.line_spacing = -8.0
	label.shaded = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.visibility_range_end = 60.0
	label.transform = at
	inner.add_child(label)
	return label


func _arrow(at: Transform3D, tint: Color) -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint.darkened(0.25)
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for part: Array in [[Vector3(-0.1, 0, 0), Vector3(0.7, 0.13, 0.012), 0.0], [Vector3(0.2, 0.11, 0), Vector3(0.38, 0.12, 0.012), -PI * 0.25], [Vector3(0.2, -0.11, 0), Vector3(0.38, 0.12, 0.012), PI * 0.25]]:
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		bar.mesh = mesh
		bar.material_override = coat
		bar.visibility_range_end = 60.0
		bar.transform = at * Transform3D(Basis(Vector3.BACK, part[2]), part[0])
		inner.add_child(bar)


# Daylight through the lid over each ladder and in at every mouth.
func _let_in_daylight() -> void:
	_sky = StandardMaterial3D.new()
	_sky.albedo_color = DAYLIGHT
	_sky.emission_enabled = true
	_sky.emission = DAYLIGHT
	_sky.emission_energy_multiplier = DAY_GLOW
	for i: int in Sites.areas()[id]["ways"]:
		var way := Sites.ways()[i]
		var light := OmniLight3D.new()
		light.light_color = DAYLIGHT
		light.shadow_enabled = false
		if way["kind"] == &"mouth":
			var run: Dictionary = way["runs"][1]
			light.omni_range = 11.0
			light.position = run["frame"] * Vector3(0, float(run["crown"]) * 0.6, float(run["roof"]) - 0.6)
		else:
			for k in 9:
				# What falls between the bars.
				var pane := MeshInstance3D.new()
				var sheet := BoxMesh.new()
				sheet.size = Vector3(0.045, 0.01, 0.84)
				pane.mesh = sheet
				pane.material_override = _sky
				pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pane.position = Vector3((k - 4) * 0.12, 0, 0)
				if k == 0:
					var holder := MeshInstance3D.new()
					holder.transform = way["frame"] * Transform3D(Basis.IDENTITY, Vector3(0, float(way["tall"]) + 0.06, -Sites.SHAFT.z * 0.5))
					inner.add_child(holder)
					_panes[i] = holder
				_panes[i].add_child(pane)
			light.omni_range = 7.0
			light.transform = way["frame"] * Transform3D(Basis.IDENTITY, Vector3(0, minf(3.4, float(way["tall"]) - 1.0), -Sites.SHAFT.z * 0.5 + 0.1))
		inner.add_child(light)
		_lights.append(light)


## Whether the lid over a ladder is open, so that the sky itself is seen.
func show_open(i: int, open: bool) -> void:
	if _panes.has(i):
		_panes[i].visible = not open


func present(delta: float, spot: Vector3, inside: bool, day: float) -> void:
	var seen := inside
	if not seen:
		var bounds: AABB = Sites.areas()[id]["bounds"]
		var near := Vector2(spot.x, spot.z).clamp(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.end.x, bounds.end.z)).distance_to(Vector2(spot.x, spot.z))
		if near > DRAWN_FROM:
			_show(false)
			return
		for i: int in Sites.areas()[id]["ways"]:
			var way := Sites.ways()[i]
			if spot.distance_squared_to(way["street"].origin) < (MOUTH_SEEN * MOUTH_SEEN if way["kind"] == &"mouth" else LID_SEEN * LID_SEEN):
				seen = true
				break
	if not drawn:
		draw(inside)
	_show(seen)
	if not seen or not drawn:
		return
	var here := spot - position
	if _flood:
		var over := Flood.deep(id)
		_flood.visible = over > Flood.LOW + 0.01
		_flood.position.y = over
		_trough.visible = over < 0.05
		_murk.set_shader_parameter("rough", smoothstep(0.0, 1.2, over))
	for lamp in lamps:
		var gap := lamp.position.distance_to(here)
		lamp.visible = gap < LAMP_SEEN
		if lamp.visible:
			lamp.present(delta, gap)
	_sky.emission_energy_multiplier = lerpf(0.12, DAY_GLOW, day)
	for light in _lights:
		light.visible = light.position.distance_to(here) < LIT
		light.light_energy = lerpf(0.25, 1.3, day)


func _show(on: bool) -> void:
	if inner.visible == on:
		return
	inner.visible = on
	for lamp in lamps:
		lamp.visible = on
	for cache in caches:
		cache.visible = on and cache.there
	for ladder in ladders:
		ladder.visible = on


func lamp_near(at: Vector3) -> Lamp:
	var best: Lamp = null
	for lamp in lamps:
		if not lamp.broken and (best == null or lamp.position.distance_squared_to(at) < best.position.distance_squared_to(at)):
			best = lamp
	return best
