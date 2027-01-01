extends MultiMeshInstance3D
## The tracks that animals leave, for a player with Tracker. In snow, and behind one that bleeds,
## everybody sees the freshest of them. Every animal that is up has a trail
## behind it: where this game has seen it walk, and before that a way it may have come. All of it is
## one MultiMesh, laid anew a few times a second round the player.
##
## Animals are each player's own, see wildlife_manager.gd, and so are their tracks.

const PRINT := preload("res://shaders/track_print.gdshader")
const Places := preload("res://scripts/world_gen/live_places.gd")

const ROOM := 420
const SEEN := 38.0  # Metres round the player in which prints are drawn.
const LONG := 210  # Prints in one trail.
const LAY_EVERY := 0.3
const TRAILS := 6  # The nearest so many animals.
const READ := 2.6  # Metres at which somebody notices whose they are.
const LIFT := 0.012
const PLAIN := 80  # The newest so many of a trail are plain to see for anybody in snow.
const SNOW := 0.3
## What each leaves: hoof or paw, the size of one in metres, the length of a step, and how far apart
## left and right are.
const FEET: Dictionary[StringName, Array] = {
	&"deer": [0, Vector2(0.075, 0.095), 0.62, 0.09], &"boars": [0, Vector2(0.075, 0.08), 0.46, 0.11],
	&"grazers": [0, Vector2(0.10, 0.12), 0.8, 0.14], &"hunters": [1, Vector2(0.07, 0.08), 0.5, 0.07], &"bears": [1, Vector2(0.17, 0.2), 0.72, 0.19], &"wolves": [1, Vector2(0.1, 0.115), 0.6, 0.09], &"infected": [1, Vector2(0.11, 0.125), 0.6, 0.1],
}

var world: Node
var player: Node3D

var _trails: Dictionary[int, Trail] = {}
var _wait := 0.0
var _keen := false
var _snow := 0.0


class Trail:
	extends RefCounted

	var beast: Node3D
	var herd: StringName
	var steps: Array[Vector3] = []  # From the oldest to the newest, in the wildlife's space.
	var prints: Dictionary[Vector3, Transform3D] = {}  # Each step as it lies on the ground, once it was near.
	var told := false


func setup(host: Node, who: Node3D) -> void:
	world = host
	player = who
	name = "AnimalTracks"


func _ready() -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = sheet
	multimesh.instance_count = ROOM
	multimesh.visible_instance_count = 0
	material_override = ShaderMaterial.new()
	material_override.shader = PRINT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	hide()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LAY_EVERY
	var life: Node3D = world.get_node_or_null(^"Wildlife") if world else null
	_keen = SkillTrees.modifier("tracker_bonus") >= 0.5
	_snow = Climate.snow_at(life.here.x, life.here.z) if life else 0.0
	if life == null or player == null or not _keen and _snow < SNOW and not _any_bleeds(life):
		if visible:
			_trails.clear()
			hide()
		return
	global_transform = life.global_transform
	_follow(life)
	_lay(life.here)


func _any_bleeds(life: Node3D) -> bool:
	for herd in FEET:
		for beast: Variant in life.get(herd):
			if is_instance_valid(beast) and not beast.dead and beast.is_bleeding():
				return true
	return false


## The nearest animals that walk, each with its trail.
func _follow(life: Node3D) -> void:
	var close: Array[Array] = []
	for herd in FEET:
		for beast: Variant in life.get(herd):
			if is_instance_valid(beast) and not beast.dead:
				close.append([beast.position.distance_squared_to(life.here), beast, herd])
	close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var kept: Dictionary[int, bool] = {}
	for row in close.slice(0, TRAILS):
		var id: int = row[1].get_instance_id()
		kept[id] = true
		if not _trails.has(id):
			_trails[id] = _begin(row[1], row[2], life.here)
		_walk(_trails[id])
	for id: int in _trails.keys():
		if not kept.has(id):
			_trails.erase(id)


## The way it may have come: winding, and more often than not across the player's own way.
func _begin(beast: Node3D, herd: StringName, here: Vector3) -> Trail:
	var made := Trail.new()
	made.beast = beast
	made.herd = herd
	var dice := RandomNumberGenerator.new()
	dice.seed = beast.get_instance_id()
	var stride: float = FEET[herd][2]
	var at := beast.position
	var to_me := here - at
	var way := atan2(to_me.x, to_me.z) + dice.randf_range(-0.5, 0.5)
	var bend := 0.0
	var back: Array[Vector3] = []
	for i in LONG:
		if i % 9 == 0:
			bend = dice.randf_range(-0.06, 0.06)
		way += bend
		at += Vector3(sin(way), 0, cos(way)) * stride
		if Places.height_at(at.x, at.z) < 0.4:
			break  # Out of the water, then.
		back.append(at)
	back.reverse()
	made.steps = back
	return made


func _walk(trail: Trail) -> void:
	var stride: float = FEET[trail.herd][2]
	var to: Vector3 = trail.beast.position
	if trail.steps.is_empty():
		trail.steps.append(to)  # It stood by the water, so there was no way it came.
	var from: Vector3 = trail.steps[-1]
	var gap := Vector2(to.x - from.x, to.z - from.z).length()
	for k in mini(floori(gap / stride), 12):
		trail.steps.append(from.lerp(to, (k + 1) * stride / gap))
	if trail.steps.size() > LONG:
		for old: Vector3 in trail.steps.slice(0, trail.steps.size() - LONG):
			trail.prints.erase(old)
		trail.steps = trail.steps.slice(trail.steps.size() - LONG)


func _lay(here: Vector3) -> void:
	var count := 0
	var noticed: Trail = null
	for trail: Trail in _trails.values():
		var bleeds: bool = is_instance_valid(trail.beast) and trail.beast.is_bleeding()
		if not _keen and _snow < SNOW and not bleeds:
			continue
		var feet: Array = FEET[trail.herd]
		for i in range(1 if _keen or bleeds else maxi(1, trail.steps.size() - PLAIN), trail.steps.size()):
			var at := trail.steps[i]
			var gap := Vector2(at.x - here.x, at.z - here.z).length_squared()
			if gap > SEEN * SEEN or count >= ROOM:
				continue
			if not trail.prints.has(at):
				trail.prints[at] = _pressed(trail, i)
			var lies: Transform3D = trail.prints[at]
			if absf(lies.origin.y - here.y) > 14.0:
				continue
			multimesh.set_instance_transform(count, lies)
			multimesh.set_instance_custom_data(count, Color(feet[0], float(i) / trail.steps.size(), _snow, 0))
			count += 1
			if _keen and gap < READ * READ and not trail.told:
				noticed = trail
	multimesh.visible_instance_count = count
	visible = count > 0
	if noticed:
		noticed.told = true
		var life: Node3D = world.get_node(^"Wildlife")
		life.say("%s tracks, %d m %s" % [noticed.beast.called(), roundi(noticed.beast.position.distance_to(here)), _bearing(noticed.beast.position - here)])


## One print in the ground, turned the way the animal went.
static func _pressed(trail: Trail, i: int) -> Transform3D:
	var feet: Array = FEET[trail.herd]
	var at := trail.steps[i]
	var way := at - trail.steps[i - 1]
	way.y = 0.0
	way = way.normalized() if way.length_squared() > 0.0001 else Vector3.FORWARD
	var spot := at + way.cross(Vector3.UP) * float(feet[3]) * (1.0 if roundi((at.x + at.z) * 100.0) % 2 else -1.0)
	spot.y = Places.height_at(spot.x, spot.z)
	var up := Vector3(Places.height_at(spot.x - 0.3, spot.z) - Places.height_at(spot.x + 0.3, spot.z), 0.6, Places.height_at(spot.x, spot.z - 0.3) - Places.height_at(spot.x, spot.z + 0.3)).normalized()
	var ahead := way.slide(up).normalized()
	var size: Vector2 = feet[1]
	return Transform3D(Basis(ahead.cross(up) * size.x, up, -ahead * size.y), spot + up * LIFT)


## North is -z.
static func _bearing(off: Vector3) -> String:
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][posmod(roundi(atan2(off.x, -off.z) / (TAU / 8.0)), 8)]
