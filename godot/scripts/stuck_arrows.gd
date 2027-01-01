extends Node
## Pulling arrows back out. The use key does it where the world has one, for the arrow under the
## crosshair. In the other modes walking up to one is enough.

const Aim := preload("res://scripts/aim_use.gd")
const Arrow := preload("res://scripts/arrow.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const WALK_UP := 1.3
const BOX := AABB(Vector3(-0.40, -0.05, -0.05), Vector3(0.80, 0.10, 0.10))

var player: CharacterBody3D
var hud: Node


static func boot(world: Node, who: CharacterBody3D) -> Node:
	var made := new()
	made.name = "StuckArrows"
	made.player = who
	world.add_child(made)
	return made


func _ready() -> void:
	hud = LootHud.new()
	add_child(hud)
	hud.name = "ArrowHud"


func offered() -> String:
	return hud.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if Arrow.lying.is_empty():
		hud.offer("", "")
		return
	var look := Aim.new(player)
	if free:
		for arrow: Node3D in Arrow.lying:
			if is_instance_valid(arrow) and arrow.global_position.distance_squared_to(player.global_position) < 16.0:
				look.area(arrow, arrow.global_transform, BOX, Aim.REACH, arrow)
	var found: Variant = look.take()
	hud.offer(key if found else "", "Pull Out Arrow", hud.GOLD)
	if found and pressed:
		found.pull(player)
		if player._audio:
			player._audio._play_part("bow", "grab")


## For modes without a use key.
static func walk_up(who: CharacterBody3D) -> void:
	for arrow: Node3D in Arrow.lying.duplicate():
		if is_instance_valid(arrow) and arrow.global_position.distance_to(who.global_position) < WALK_UP:
			arrow.pull(who)
