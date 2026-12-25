extends "res://scripts/open_world.gd"
## The old hand-built zone and its regions, played as they were before the live world moved to
## WorldField. The checks of that map's own roads, seams and buildings run here:
## qa_highway, qa_region_pass and qa_four_regions. The game itself never loads this.

const Zone := preload("res://scripts/zone_map.gd")
const Kit := preload("res://scripts/map_kit.gd")


func _choose_world(_live: bool) -> void:
	pass


func _make_world() -> void:
	var world := Node3D.new()
	world.set_script(load("res://scripts/globe.gd"))
	add_child(world)
	zone = Node3D.new()
	zone.set_script(Zone)
	zone.name = "Zone"
	zone.position.y = Boot.PLANET_RADIUS + Zone.LIFT
	add_child(zone)
	zone.build()
	Kit.hold_effects(zone)


func _furnish() -> void:
	pass


func _pack_spots() -> Array[Array]:
	var spots: Array[Array] = []
	for spot: Array in Zone.PACKS + Regions.extra_packs():
		spots.append([spot[0], 0.0, spot[1], spot[2], spot[3]])
	return spots


func _initial_spawn() -> Vector3:
	var step: Vector2 = Zone.ARRIVALS[posmod(Net.slot, Zone.ARRIVALS.size())]
	return zone.to_global(Zone.CAMP + Vector3(step.x, 0.12, step.y))


func _arrival_yaw() -> float:
	return -PI * 0.5


func _supplies() -> Vector3:
	return Zone.SUPPLIES


func _nav_area_for(at: Vector3) -> Rect2:
	return Rect2(Zone.NAV_AREA) if Zone.NAV_AREA.has_point(Vector2(at.x, at.z)) else Rect2()


func _walk_on_footing() -> void:
	player.add_collision_exception_with(zone.ground_body)
	for region: Node3D in zone.streamer.regions:
		region.walk_on_footing(player)


func _physics_process(delta: float) -> void:
	var spot: Vector3 = zone.to_local(player.global_position + player.velocity * delta)
	if _on_the_map(spot, Zone.RADIUS - Zone.GRID) and spot.y > -30.0:
		_lay_footing(spot)
	else:
		_footing.collision_layer = 0


func _on_the_map(spot: Vector3, reach: float) -> bool:
	return Vector2(spot.x, spot.z).length() < reach or zone.region_over(spot.x, spot.z) != null


func _catch_fall() -> void:
	if _on_the_map(zone.to_local(player.global_position), 340.0):
		super._catch_fall()


func _tick_ground() -> void:
	pass


func _ground_ready(_at: Vector3) -> bool:
	return true


func _tick_place() -> void:
	pass


func _open_ground(spot: Vector3) -> Vector3:
	zone.streamer.flush()
	return zone.to_global(spot)


func _go_home() -> void:
	player.respawn()


func _clock_to_send() -> float:
	return 0.0


func _follow_clock(_clock: Variant) -> void:
	pass


func _paved(at: Vector3) -> bool:
	return zone.on_deck(Vector2(at.x, at.z))
