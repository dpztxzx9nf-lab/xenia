extends Node3D
## The pack a raider leaves behind. It can be searched once, and then it goes. Each player's own
## game has its own, as it has its own crates, so nobody is beaten to it by a friend.

const Kit := preload("res://scripts/map_kit.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")

const STAYS := 180.0
const REACH := 2.2
## By role: the least and the most of each.
const WORTH := {Meshes.Role.SCOUT: [18, 36], Meshes.Role.RIFLEMAN: [26, 48], Meshes.Role.BREACHER: [38, 72]}
const SCRAP := {Meshes.Role.SCOUT: [4, 8], Meshes.Role.RIFLEMAN: [5, 11], Meshes.Role.BREACHER: [8, 16]}
const AMMO_CHANCE := 0.75
const MED_CHANCE := 0.28
const ROUNDS_CHANCE := {Meshes.Role.SCOUT: 0.20, Meshes.Role.RIFLEMAN: 0.35, Meshes.Role.BREACHER: 0.50}  # Special ones.
const GADGETS := {Meshes.Role.SCOUT: "molotov", Meshes.Role.RIFLEMAN: "frag", Meshes.Role.BREACHER: "c4"}
const GADGET_CHANCE := 0.16

var role := 0
var holds: Dictionary = {}
var age := 0.0
var gone := false

static var _bags: Dictionary[Color, Mesh] = {}


static func roll(kind: int, dice: RandomNumberGenerator) -> Dictionary:
	return {
		"swap": dice.randi_range(WORTH[kind][0], WORTH[kind][1]),
		"scrap": dice.randi_range(SCRAP[kind][0], SCRAP[kind][1]),
		"ammo": dice.randf() < AMMO_CHANCE,
		"medkit": dice.randf() < MED_CHANCE,
		"rounds": AmmoTypes.found(AmmoTypes.carried(), ["ap", "ap", "sub", "slug"], dice) if dice.randf() < ROUNDS_CHANCE[kind] else [],
		"gadget": GADGETS[kind] if dice.randf() < GADGET_CHANCE else "",
	}


func setup(kind: int, number: int, dice: RandomNumberGenerator) -> void:
	name = "RaiderPack"
	role = kind
	holds = roll(kind, dice)
	add_to_group("loot")
	var shown := MeshInstance3D.new()
	shown.mesh = _bag(Meshes.outfit(kind, number)["pack"])
	shown.material_override = Meshes.paint()
	shown.rotation.y = dice.randf() * TAU
	shown.visibility_range_end = 90.0
	add_child(shown)
	var beam := Beam.new()
	beam.setup(1 if holds["gadget"] != "" or holds["medkit"] else 0)
	add_child(beam)


static func _bag(tint: Color) -> Mesh:
	if not _bags.has(tint):
		var kit := Kit.new()
		kit.ground_shade = false
		var dark := tint.darkened(0.25)
		var tip := Basis(Vector3.RIGHT, -1.42)
		kit.frame = Transform3D(tip, Vector3(0, 0.085, 0))
		kit.box(Vector3.ZERO, Vector3(0.30, 0.42, 0.15), tint, Basis.IDENTITY, 0.045)
		kit.box(Vector3(0, 0.17, 0.0), Vector3(0.28, 0.10, 0.165), dark, Basis.IDENTITY, 0.035)
		kit.box(Vector3(0, -0.06, 0.088), Vector3(0.21, 0.18, 0.04), dark, Basis.IDENTITY, 0.012)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.085, 0.02, 0.079), Vector3(0.026, 0.41, 0.012), Color("23272E"), Basis.IDENTITY, 0.0)
		var holder := Node3D.new()
		_bags[tint] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _bags[tint]


func _process(delta: float) -> void:
	age += delta
	if age > STAYS and not gone:
		leave()


## What was in it, once. Empty after that.
func search() -> Dictionary:
	if gone:
		return {}
	var found := holds
	leave()
	return found


func leave() -> void:
	gone = true
	remove_from_group("loot")
	var going := create_tween()
	going.tween_property(self, "scale", Vector3.ONE * 0.01, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	going.tween_callback(queue_free)
