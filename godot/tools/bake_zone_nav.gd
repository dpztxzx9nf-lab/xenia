extends Node

# Bakes where zombies can walk in the open world's first zone. Run after changing
# scripts/zone_map.gd:  godot --headless --path godot res://tools/bake_zone_nav.tscn

const Zone := preload("res://scripts/zone_map.gd")


func _ready() -> void:
	var zone := Node3D.new()
	zone.set_script(Zone)
	add_child(zone)
	zone.build()
	zone.add_to_group("zone_solid")
	await get_tree().physics_frame
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"zone_solid"
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	mesh.region_min_size = 12.0
	var area := Zone.NAV_AREA
	mesh.filter_baking_aabb = AABB(Vector3(area.position.x, -2, area.position.y), Vector3(area.size.x, 6, area.size.y))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, zone)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	print("Navigation polygons: ", mesh.get_polygon_count())
	print("Saved: ", error_string(ResourceSaver.save(mesh, Zone.NAV, ResourceSaver.FLAG_COMPRESS)))
	get_tree().quit()
