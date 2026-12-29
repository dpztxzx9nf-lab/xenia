class_name PoiStreamer
extends Node3D
## Raises and strikes the landmarks on WorldField's pads as the players travel.
##
##   NEAR      everything, with solid bodies, trim, signs and lamps
##   MID       walls, roofs and large pieces
##   FAR       the skyline piece alone: water tower, lookout, control tower, lighthouse
##   UNLOADED  nothing, past the end of sight
##
## Levels add tiers to each other, so what is on the horizon is the very thing you walk up
## to and nothing swaps. A new level is worked out on a worker thread and handed over one
## tier a frame; tiers no longer wanted go only after a margin, so a border does not flicker.
##
## Use it beside WorldTerrainStreamer, with the same WorldField and WorldOrigin. It must
## stay at the scene's origin; WorldOrigin decides where the places sit. A dedicated
## server calls setup() with solids_only and gets bodies but nothing to draw.

signal lod_changed(id: StringName, level: Lod)
## The bodies of a place are in the world. Spawns can wait for this.
signal solid_ready(id: StringName)

const Fire := preload("res://scripts/fire_glow.gd")

enum Lod { NEAR, MID, FAR, UNLOADED }

## Metres from the edge of a place at which each level ends, and how much further out a
## level that is already up is kept.
const ENDS: Array[float] = [240.0, 1500.0, 9200.0]
const KEEP: Array[float] = [50.0, 150.0, 500.0]
const SOLID_REACH := 170.0
const TIERS: Array[int] = [PoiBuilder.EVERYTHING, PoiBuilder.DRAW_SKYLINE | PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_SKYLINE, 0]
const PARTS: Array[int] = [PoiBuilder.SOLID, PoiBuilder.DRAW_SKYLINE, PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]
## In a dense place each square of small parts is seen from so far off its middle, and
## throws a shadow while its edge is no further than that. Leaves are seen from anywhere.
const DETAIL_SEEN := 190.0
const DETAIL_SLACK := 8.0
const DETAIL_SHADES := 16.0
const LEAF_SHADES := 55.0
const MOST_JOBS := 2
const RETHINK := 8.0


## One pad's place and what of it is up.
class Site:
	extends RefCounted
	var pad: Dictionary
	var x := 0.0
	var z := 0.0
	var reach := 0.0
	var level := Lod.UNLOADED
	var wants := 0
	var root: Node3D
	var parts: Dictionary[int, Node3D] = {}
	var task := -1
	var asked := 0
	var built: PoiBuilder
	var waiting := 0  # tiers in `built` that are not in the scene yet

	func has() -> int:
		var up := 0
		for part in parts:
			up |= part
		return up


var field: WorldField
var origin: WorldOrigin
var collision_only := false
## The doors and panes of every place worked out so far, as PoiBuilder.openings.
var openings: Dictionary[StringName, Array] = {}
## And its crates, drums and the like, as PoiBuilder.live.
var live: Dictionary[StringName, Array] = {}

var _sites: Array[Site] = []
var _view := Vector2.INF
var _solid_from: Array[Vector2] = []


func setup(world: WorldField, floating: WorldOrigin, solids_only := false) -> void:
	field = world
	origin = floating
	collision_only = solids_only
	origin.recentered.connect(_on_recentered)
	for pad in field.pads:
		if not PoiKits.SITES.has(pad["id"]):
			continue
		var plan := PoiKits.SITES[pad["id"]]
		var site := Site.new()
		site.pad = pad
		site.x = pad["x"] + plan["middle"].x
		site.z = pad["z"] + plan["middle"].y
		site.reach = plan["reach"]
		_sites.append(site)


## Look from this world place. Cheap to call every frame.
func set_view(x: float, z: float) -> void:
	var here := Vector2(x, z)
	if collision_only or here.distance_squared_to(_view) < RETHINK * RETHINK:
		return
	_view = here
	_choose()


## Keep the places around all of these solid: every player and vehicle.
func set_solid_focuses(spots: Array[Vector2]) -> void:
	_solid_from = spots.duplicate()
	_choose()


## Metres from a world place to the edge of a pad's place; 0 inside it.
func distance_to(id: StringName, x: float, z: float) -> float:
	var site := _site(id)
	return _away(site, Vector2(x, z)) if site else INF


func level_of(id: StringName) -> Lod:
	var site := _site(id)
	return site.level if site else Lod.UNLOADED


func node_of(id: StringName) -> Node3D:
	var site := _site(id)
	return site.root if site else null


## The level for a distance, given the one that is up now.
static func level_for(distance: float, now: Lod) -> Lod:
	for level in 3:
		if distance < ENDS[level] + (KEEP[level] if now <= level else 0.0):
			return level as Lod
	return Lod.UNLOADED


func is_settled() -> bool:
	for site in _sites:
		if site.task >= 0 or site.waiting != 0 or site.has() != site.wants:
			return false
	return true


## Finish everything asked for now: a spawn, a long jump, a screenshot.
func flush() -> void:
	while not is_settled():
		_start(_sites.size())
		for site in _sites:
			if site.task >= 0:
				WorkerThreadPool.wait_for_task_completion(site.task)
				_collect(site)
			while site.waiting != 0:
				_raise(site)


func _process(_delta: float) -> void:
	var raised := false
	for site in _sites:
		if site.task >= 0 and WorkerThreadPool.is_task_completed(site.task):
			WorkerThreadPool.wait_for_task_completion(site.task)
			_collect(site)
		if site.waiting != 0 and not raised:
			_raise(site)
			raised = true
	_start(MOST_JOBS)


func _exit_tree() -> void:
	for site in _sites:
		if site.task >= 0:
			WorkerThreadPool.wait_for_task_completion(site.task)
			site.task = -1


func _site(id: StringName) -> Site:
	for site in _sites:
		if site.pad["id"] == id:
			return site
	return null


static func _away(site: Site, spot: Vector2) -> float:
	return maxf(sqrt((spot.x - site.x) * (spot.x - site.x) + (spot.y - site.z) * (spot.y - site.z)) - site.reach, 0.0)


func _choose() -> void:
	for site in _sites:
		var level := Lod.UNLOADED
		if not collision_only and _view.is_finite():
			level = level_for(_away(site, _view), site.level)
		var wants := TIERS[level]
		for spot in _solid_from:
			var held := KEEP[0] if site.wants & PoiBuilder.SOLID else 0.0
			if _away(site, spot) < SOLID_REACH + held:
				wants |= PoiBuilder.SOLID
				break
		site.wants = wants
		_strike(site)
		if level != site.level:
			site.level = level
			lod_changed.emit(site.pad["id"], level)


## Take down what is no longer wanted.
func _strike(site: Site) -> void:
	site.waiting &= site.wants
	# While a job is out, `built` is the worker's to fill.
	if site.waiting == 0 and site.task < 0:
		site.built = null
	for part: int in site.parts.keys():
		if site.wants & part == 0:
			# Give up the name now: the same part may be raised again before this one is gone.
			site.root.remove_child(site.parts[part])
			site.parts[part].queue_free()
			site.parts.erase(part)
	if site.wants == 0 and site.root:
		site.root.queue_free()
		site.root = null


func _start(most: int) -> void:
	var busy := 0
	for site in _sites:
		busy += int(site.task >= 0)
	# Nearest first.
	while busy < most:
		var best: Site = null
		for site in _sites:
			if site.task < 0 and site.waiting == 0 and site.wants & ~site.has() != 0:
				if best == null or _nearest(site) < _nearest(best):
					best = site
		if best == null:
			return
		best.asked = best.wants & ~best.has()
		best.task = WorkerThreadPool.add_task(_work.bind(best, best.asked))
		busy += 1


func _nearest(site: Site) -> float:
	var best := _away(site, _view) if _view.is_finite() else INF
	for spot in _solid_from:
		best = minf(best, _away(site, spot))
	return best


func _work(site: Site, wants: int) -> void:
	site.built = PoiKits.build(field, site.pad, wants)
	if collision_only:
		site.built.fix_panes()
	else:
		site.built.cut()


func _collect(site: Site) -> void:
	site.task = -1
	openings[site.pad["id"]] = site.built.openings
	live[site.pad["id"]] = site.built.live
	# Whoever asked may have moved on while it was being worked out.
	site.waiting = site.asked & site.wants & ~site.has()
	if site.waiting == 0:
		site.built = null


## Put the next waiting tier in the scene, the solid one first.
func _raise(site: Site) -> void:
	if site.root == null:
		site.root = Node3D.new()
		site.root.name = String(site.pad["id"]).to_pascal_case()
		_place(site)
		add_child(site.root)
	for part in PARTS:
		if site.waiting & part == 0:
			continue
		site.waiting &= ~part
		var node := _make_solids(site.built) if part == PoiBuilder.SOLID else _make_tier(site.built, part, PoiKits.SITES[site.pad["id"]].has("dense"))
		site.parts[part] = node
		site.root.add_child(node)
		if part == PoiBuilder.SOLID:
			solid_ready.emit(site.pad["id"])
		break
	if site.waiting == 0:
		site.built = null


func _place(site: Site) -> void:
	site.root.position = origin.to_local(site.pad["x"], site.pad["height"], site.pad["z"])


func _on_recentered(_shift: Vector3) -> void:
	for site in _sites:
		if site.root:
			_place(site)
			site.root.reset_physics_interpolation()


# Nodes

## `dense` is for a place with so much in it that its far end goes without its small parts.
static func _make_tier(b: PoiBuilder, part: int, dense := false) -> Node3D:
	var tier := roundi(log(part) / log(2.0))
	var node := Node3D.new()
	node.name = ["Skyline", "Shell", "Detail"][tier]
	b.cut()
	var keys: Array = range(tier * 4, tier * 4 + 4)
	if part == PoiBuilder.DRAW_DETAIL:
		keys.append(PoiBuilder.LEAVES)
	for key: int in keys:
		var skin := key % 4
		if not b.bins.has(key) or b.bins[key].order.is_empty():
			continue
		for i in b.cuts[key].size():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.cuts[key][i])
			mesh.surface_set_material(0, PoiMaterials.of_bin(key))
			if not (b.shadows[key][i] as Array).is_empty():
				var outline := ArrayMesh.new()
				outline.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.shadows[key][i])
				mesh.shadow_mesh = outline
			var piece := MeshInstance3D.new()
			piece.name = ("Leaves" if key == PoiBuilder.LEAVES else ["Matte", "Glow", "Glass", "Pane"][skin]) + (str(i + 1) if i > 0 else "")
			piece.mesh = mesh
			if skin != PoiMaterials.Coat.MATTE:
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif dense and key == PoiBuilder.Tier.DETAIL * 4:
				Settings.limit_sight(piece, DETAIL_SEEN, DETAIL_SLACK)
				piece.set_meta(&"shade_within", DETAIL_SHADES)
			elif dense and key == PoiBuilder.LEAVES:
				piece.set_meta(&"shade_within", LEAF_SHADES)
			node.add_child(piece)
	if part == PoiBuilder.DRAW_SKYLINE:
		node.set_meta(&"beacons", b.beacons)
	if part == PoiBuilder.DRAW_DETAIL:
		node.set_meta(&"lamp_heads", b.heads)
		for lamp in b.lamps:
			var light := OmniLight3D.new()
			light.position = lamp["at"]
			light.omni_range = lamp["reach"]
			light.light_energy = lamp["energy"]
			light.light_color = lamp["tint"]
			light.set_meta(&"by_day", lamp["by_day"])
			light.distance_fade_enabled = true
			light.distance_fade_begin = lamp["seen"]
			light.distance_fade_length = lamp["seen"] / 3.0
			node.add_child(light)
		for spot in b.fires:
			var fire := Fire.new()
			fire.position = spot
			node.add_child(fire)
		for spot in b.taps:
			var tap := Node3D.new()
			tap.position = Vector3(spot.x, spot.y, spot.z)
			tap.set_meta(&"wide", spot.w)
			tap.add_to_group(&"water_taps")
			node.add_child(tap)
		for row in b.patches:
			var patch := Node3D.new()
			patch.transform = row["xf"]
			patch.set_meta(&"size", row["size"])
			patch.set_meta(&"gives", row["gives"])
			patch.add_to_group(&"food_patches")
			node.add_child(patch)
	return node


## One StaticBody3D for each named building.
static func _make_solids(b: PoiBuilder) -> Node3D:
	var node := Node3D.new()
	node.name = "Solids"
	var bodies: Dictionary[StringName, StaticBody3D] = {}
	for solid in b.solids:
		var named: StringName = solid["group"]
		if not bodies.has(named):
			bodies[named] = StaticBody3D.new()
			bodies[named].name = named
		var holder := CollisionShape3D.new()
		holder.shape = shape_of(solid)
		holder.transform = solid["xf"]
		if solid.has("tread"):
			holder.set_meta(&"tread", String(solid["tread"]))
		bodies[named].add_child(holder)
	for named in bodies:
		node.add_child(bodies[named])
	return node


static func shape_of(solid: Dictionary) -> Shape3D:
	if solid.has("size"):
		var box := BoxShape3D.new()
		box.size = solid["size"]
		return box
	if solid.has("radius"):
		var drum := CylinderShape3D.new()
		drum.radius = solid["radius"]
		drum.height = solid["height"]
		return drum
	var hull := ConvexPolygonShape3D.new()
	hull.points = solid["points"]
	return hull
