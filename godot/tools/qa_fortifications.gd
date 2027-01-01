extends "res://tools/qa_open_world.gd"
## Placeable barricades and campfires, played alone:
## godot --headless --path godot res://tools/qa_fortifications.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")

var forts: Node
var _strip := Vector3.ZERO


func _ready() -> void:
	Engine.max_fps = 0
	seed(9)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	forts = p.forts
	ok("fortification system is in the world", forts != null)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	_strip = Places.stand([&"airfield", -80.0, -170.0]) + Vector3.UP * 0.1
	put(_strip)
	await ticks(8)
	await _check_preview_and_place()
	await _check_collision()
	await _check_zombie_break()
	await _check_campfire_heal()
	await _check_cap()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _spot(ahead: float) -> Vector3:
	return p.zone.to_global(p.zone.to_local(p.player.global_position) + Vector3(ahead, 0.2, 0.0))


func _check_preview_and_place() -> void:
	var at := _spot(3.6)
	var preview: Dictionary = forts.qa_preview("wood", at)
	ok("ghost placement validates flat terrain", bool(preview.get("ok", false)), preview)
	var wood: Node3D = forts.qa_place("wood", at)
	ok("places a wood barricade", wood != null and wood.is_in_group("barricades"), wood)
	ok("wood barricade starts at 250 HP", wood != null and is_equal_approx(float(wood.hp), 250.0), wood.hp if wood else -1)
	var metal: Node3D = forts.qa_place("metal", _spot(-3.6))
	ok("places a metal barricade", metal != null and metal.is_in_group("barricades"), metal)
	ok("metal roadblock starts at 500 HP", metal != null and is_equal_approx(float(metal.hp), 500.0), metal.hp if metal else -1)
	var fire: Node3D = forts.qa_place("fire", _spot(0.0) + p.player.global_transform.basis.z * 3.4)
	ok("places a campfire", fire != null and fire.is_in_group("campfires"), fire)
	await ticks(2)


func _solid_ahead(from: Vector3, toward: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.9, toward + Vector3.UP * 0.9, 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray)


func _check_collision() -> void:
	var wood: Node3D = null
	for node in get_tree().get_nodes_in_group("barricades"):
		if String(node.get("kind")) == "wood":
			wood = node
			break
	ok("wood barricade is still standing", wood != null)
	if wood == null:
		return
	var hit := _solid_ahead(p.player.global_position, wood.global_position)
	ok("wood barricade has real collision", not hit.is_empty() and hit.get("collider") == wood, hit.get("collider"))
	var metal: Node3D = null
	for node in get_tree().get_nodes_in_group("barricades"):
		if String(node.get("kind")) == "metal":
			metal = node
			break
	if metal:
		var metal_hit := _solid_ahead(p.player.global_position, metal.global_position)
		ok("metal barricade has real collision", not metal_hit.is_empty() and metal_hit.get("collider") == metal, metal_hit.get("collider"))
	var fire: Node3D = get_tree().get_nodes_in_group("campfires")[0] if get_tree().get_nodes_in_group("campfires").size() > 0 else null
	ok("campfire is lit in the world", fire != null)


func _check_zombie_break() -> void:
	for id in p._zombies.keys():
		p._retire(p._zombies[id])
		p._zombies.erase(id)
	var wall: Node3D = forts.qa_place("wood", _spot(3.2))
	ok("fresh wood wall for the zombie", wall != null)
	if wall == null:
		return
	var z: CharacterBody3D = p._make_zombie(9401, wall.global_position + (wall.global_position - p.player.global_position).normalized() * 1.3, false, Zombie.Kind.WALKER, false, 0)
	z.player = p.player
	z.notice_range = 40.0
	z.lose_range = 50.0
	z.wits = null  # It knows where the player is. What it can see and hear has its own tests.
	var before := float(wall.hp)
	var t := 0
	while is_instance_valid(wall) and float(wall.hp) >= before and t < 720:
		t += 1
		await get_tree().physics_frame
	ok("zombie attacks damage the barricade", is_instance_valid(wall) and float(wall.hp) < before, wall.hp if is_instance_valid(wall) else "gone")
	if is_instance_valid(wall):
		wall.hurt(float(wall.hp))
	await ticks(2)
	ok("barricade shatters at 0 HP", not is_instance_valid(wall) or float(wall.get("hp")) <= 0.0)
	if is_instance_valid(z):
		p._retire(z)
		p._zombies.erase(9401)


func _check_campfire_heal() -> void:
	var fire: Node3D = null
	for node in get_tree().get_nodes_in_group("campfires"):
		fire = node
		break
	if fire == null:
		fire = forts.qa_place("fire", _spot(2.4))
	ok("campfire ready for rest", fire != null)
	if fire == null:
		return
	p.player.global_position = fire.global_position + Vector3(1.2, 0.1, 0.0)
	p.player.velocity = Vector3.ZERO
	p.player.health = 60.0
	p.player.hurt_flash = 0.25
	await ticks(10)
	var started := float(p.player.health)
	# Three seconds out of combat, then a second of rest by the fire.
	for i in 250:
		p.player.hurt_flash = 0.0
		await get_tree().physics_frame
	ok("campfire regenerates health after a short rest", float(p.player.health) > started + 2.0, p.player.health)


func _check_cap() -> void:
	var who := 1
	# Clear what this player already put down so the cap is counted cleanly.
	for id: int in forts._placed.keys():
		forts._pack(int(id), false)
	await ticks(2)
	put(_strip)
	await ticks(4)
	for i in 7:
		var at: Vector3 = p.zone.to_global(p.zone.to_local(p.player.global_position) + Vector3(2.4 + float(i) * 0.15, 0.2, 2.8 + float(i) * 1.3))
		forts.qa_place("wood", at, 0.0, who)
	ok("per-player barricade cap stays at 6", forts.qa_count(who, false) == 6, forts.qa_count(who, false))
	for i in 3:
		var at: Vector3 = p.zone.to_global(p.zone.to_local(p.player.global_position) + Vector3(-2.6 - float(i) * 0.2, 0.2, 2.6 + float(i) * 1.4))
		forts.qa_place("fire", at, 0.0, who)
	ok("per-player campfire cap stays at 2", forts.qa_count(who, true) == 2, forts.qa_count(who, true))
