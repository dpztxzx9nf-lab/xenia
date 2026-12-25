extends Node
## Wires stance, concealment, decoys, takedowns and the stealth HUD into the open world.
## The player already carries its stance; this adds the world-facing pieces.

const Senses := preload("res://scripts/stealth/stealth_senses.gd")
const Decoys := preload("res://scripts/stealth/stealth_decoys.gd")
const Takedown := preload("res://scripts/stealth/stealth_takedown.gd")
const Hud := preload("res://scripts/stealth/stealth_hud.gd")
const Stance := preload("res://scripts/stealth/stealth_stance.gd")

var player: CharacterBody3D
var stance: Stance
var senses: Senses
var decoys: Decoys
var takedown: Takedown
var hud: Hud


static func install(world: Node, zone: Node3D, body: CharacterBody3D) -> Node:
	var kit := new()
	kit.setup(world, zone, body)
	world.add_child(kit)
	return kit


func setup(world: Node, zone: Node3D, body: CharacterBody3D) -> void:
	name = "StealthKit"
	player = body
	stance = body.get("stealth") as Stance
	if stance == null:
		stance = Stance.new()
		stance.setup(body)
		body.add_child(stance)
		body.stealth = stance
	senses = Senses.new()
	senses.setup(body, stance)
	add_child(senses)
	decoys = Decoys.new()
	decoys.setup(world, zone, body)
	add_child(decoys)
	takedown = Takedown.new()
	takedown.setup(body, stance)
	add_child(takedown)
	hud = Hud.new()
	hud.setup(body, stance, senses)
	add_child(hud)


func _process(_delta: float) -> void:
	if senses:
		senses.tick()


func shift_world(by: Vector3) -> void:
	if decoys:
		decoys.shift_world(by)
