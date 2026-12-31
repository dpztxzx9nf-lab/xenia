extends Node3D
## Fresh water out in the world: wells, rain barrels, troughs and wind pumps that poi_props.gd and its
## neighbors put up, and the river. Whoever aims at it drinks their fill and tops up the canteen.
## The sea is salt. And food that stands there to be picked: vegetable patches and cornfields. Each
## player picks for themselves, and a patch has more for them after a while.

const Aim := preload("res://scripts/aim_use.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sea := preload("res://scripts/water/sea.gd")
const GROUP := &"water_taps"
const PATCHES := &"food_patches"
const NEAR := 6.0
const PATCH_REACH := 3.6  # A patch is wide, and whoever stands at its edge looks at the middle of it.
const DROP := 2.6  # Metres from the eyes down to a river that can still be reached.
const GREEN := Color("8FCB7A")
const BLUE := Color("8CCBEA")

var world: Node
var player: CharacterBody3D
var zone: Node3D
var prompt := LootHud.new()
var _best: Variant = null


func setup(host: Node, body: CharacterBody3D, live_zone: Node3D) -> void:
	name = "WaterSpots"
	world = host
	player = body
	zone = live_zone


func _ready() -> void:
	prompt.name = "WaterPrompt"
	add_child(prompt)


func offered() -> String:
	return prompt.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if not free or not is_instance_valid(player) or not _found():
		prompt.offer("", "")
		return
	var kit: Node = player.survival
	if _best is Node3D and _best.has_meta(&"gives"):
		_offer_patch(kit, key, pressed)
		return
	if not kit.could_drink():
		prompt.say("Fresh Water", BLUE, "Your canteen is full")
		return
	prompt.offer(key, "Drink", BLUE, "Fills your canteen too")
	if pressed:
		kit.drink_here()


func _offer_patch(kit: Node, key: String, pressed: bool) -> void:
	var gives: Dictionary = _best.get_meta(&"gives")
	var title: String = kit.Catalog.label(gives.keys()[0]) if gives.size() == 1 else "Vegetables"
	if not kit.may_pick(_name_of(_best)):
		prompt.say("Picked Clean", GREEN, "It grows back in a while")
		return
	if kit.satchel.full():
		prompt.say(title, GREEN, kit.FULL_WORDS)
		return
	prompt.offer(key, "Pick %s" % title, GREEN)
	if not pressed:
		return
	var words := PackedStringArray()
	for id: String in gives:
		kit.grant(id, int(gives[id]))
		words.append("+%d %s" % [int(gives[id]), kit.Catalog.label(id)])
	kit.picked(_name_of(_best))
	prompt.toast("   ".join(words), GREEN)
	WorldSfx.play_pickup(player.global_position)


## The same for a place in every session.
func _name_of(patch: Node3D) -> String:
	var at := zone.to_local(patch.global_position)
	return "%d,%d" % [roundi(at.x), roundi(at.z)]


func _found() -> bool:
	if player.survival == null:
		return false
	var look := Aim.new(player)
	if not player.survival.could_drink():
		look.later = look.SPENT
	for tap: Node3D in get_tree().get_nodes_in_group(GROUP):
		if tap.global_position.distance_squared_to(player.global_position) < NEAR * NEAR:
			look.place(tap, tap.global_position, tap.get_meta(&"wide", 0.45))
	for patch: Node3D in get_tree().get_nodes_in_group(PATCHES):
		var size: Vector3 = patch.get_meta(&"size")
		if patch.global_position.distance_to(player.global_position) > size.length() * 0.5 + NEAR:
			continue
		look.later = 0.0 if player.survival.may_pick(_name_of(patch)) else look.SPENT
		if look.later > 0.0 and size.x > 6.0:
			continue  # Whoever hides in a field does not want to hear of it all the time.
		look.area(patch, patch.global_transform, AABB(Vector3(-size.x * 0.5, -0.1, -size.z * 0.5), size), PATCH_REACH)
	look.later = 0.0 if player.survival.could_drink() else look.SPENT
	var river := _river()
	if river.is_finite():
		look.place(self, river, 0.3)
	_best = look.take()
	look.lit = not is_same(_best, self)  # The river, or a square of it would shine.
	return _best != null


## Where on the river the crosshair rests, in the scene, if that is within reach.
func _river() -> Vector3:
	var field: Variant = zone.get("field") if is_instance_valid(zone) else null
	var camera := get_viewport().get_camera_3d()
	if field is not WorldField or camera == null:
		return Vector3.INF
	var here := zone.to_local(player.global_position)
	if not WorldField.has_river(here.z) or absf(here.x - field.river_x(here.z)) > 90.0:
		return Vector3.INF
	var level: float = field.river_level(here.z)
	if level <= Sea.LEVEL + 0.1 or here.y + 1.6 - level > DROP or here.y + 1.6 < level:
		return Vector3.INF
	var from := zone.to_local(camera.global_position)
	var way := zone.global_basis.inverse() * -camera.global_basis.z
	if way.y > -0.05 or from.y < level:
		return Vector3.INF
	var spot := from + way * ((level - from.y) / way.y)
	if spot.distance_to(here) > 6.0 or field.height_at(spot.x, spot.z) > level - 0.05:
		return Vector3.INF
	return zone.to_global(spot)
