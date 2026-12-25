extends Node3D
## A searchable Military Vault or boss reward crate. [E] pays Cash, Scrap, ammo and a rare mod.

const Meshes := preload("res://scripts/world_bosses/boss_mesh.gd")

const REACH := 3.1

var kind := "vault"
var searched := false
var cash := 0
var scrap := 0
var blueprint := ""
var gun := ""
var site := Vector3.ZERO

var _lid: MeshInstance3D


func setup(at: Vector3, payout: Dictionary) -> void:
	name = "BossLoot"
	site = at
	position = at
	kind = String(payout.get("kind", "vault"))
	cash = int(payout.get("cash", 0))
	scrap = int(payout.get("scrap", 0))
	blueprint = String(payout.get("blueprint", ""))
	gun = String(payout.get("gun", ""))
	var view := Meshes.vault_crate()
	add_child(view)
	_lid = view.get_node_or_null("Lid") as MeshInstance3D
	_solid()


func near(spot: Vector3) -> bool:
	if searched:
		return false
	var gap := Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	return gap <= REACH and absf(spot.y - global_position.y) < 3.4


func offer() -> String:
	if searched:
		return ""
	return "Search Military Vault Crate" if kind == "vault" else "Search Boss Reward Crate"


func search() -> Dictionary:
	if searched:
		return {}
	searched = true
	if _lid:
		_lid.rotation.x = deg_to_rad(-72.0)
		_lid.position += Vector3(0, 0.18, -0.28)
	return {"cash": cash, "scrap": scrap, "blueprint": blueprint, "gun": gun, "kind": kind}


func glow_energy() -> float:
	return Meshes.GLOW_CRATE


func _solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.3, 0.9, 1.0)
	shape.shape = box
	shape.position.y = 0.45
	body.add_child(shape)
	add_child(body)
