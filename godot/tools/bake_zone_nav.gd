extends Node

# Bakes where zombies can walk in the open world's first zone, in tiles that join at
# their edges. Run after changing any scripts/zone_*.gd:
#   godot --headless --path godot res://tools/bake_zone_nav.tscn

const Zone := preload("res://scripts/zone_map.gd")
const TILE := 110.0
const CELL := 0.25


func _ready() -> void:
	var zone := Node3D.new()
	zone.set_script(Zone)
	add_child(zone)
	zone.build(false)
	zone.add_to_group("zone_solid")
	# Zombies slide round a tree trunk well enough. Cutting out each of them would make
	# the mesh ten times larger and every path that much slower to find.
	for trunks in get_tree().get_nodes_in_group("zone_trunks"):
		trunks.free()
	await get_tree().physics_frame
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_blank(), source, zone)
	var area := Zone.NAV_AREA
	var regions := Node3D.new()
	regions.name = "ZoneNav"
	var count := 0
	for j in ceili(area.size.y / TILE):
		for i in ceili(area.size.x / TILE):
			var mesh := _blank()
			var corner := area.position + Vector2(i, j) * TILE
			mesh.border_size = CELL * 6.0
			mesh.filter_baking_aabb = AABB(Vector3(corner.x, -4, corner.y), Vector3(TILE, 40, TILE)).grow(mesh.border_size)
			NavigationServer3D.bake_from_source_geometry_data(mesh, source)
			if mesh.get_polygon_count() == 0:
				continue
			count += mesh.get_polygon_count()
			var region := NavigationRegion3D.new()
			region.name = "Tile_%d_%d" % [i, j]
			region.navigation_mesh = mesh
			regions.add_child(region)
			region.owner = regions
	print("Navigation tiles: ", regions.get_child_count(), ", polygons: ", count)
	var packed := PackedScene.new()
	packed.pack(regions)
	print("Saved: ", error_string(ResourceSaver.save(packed, Zone.NAV, ResourceSaver.FLAG_COMPRESS)))
	regions.free()
	zone.free()
	get_tree().quit()


func _blank() -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"zone_solid"
	mesh.cell_size = CELL
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	mesh.region_min_size = 12.0
	# Paths are followed over the ground, so the mesh need not match its height.
	mesh.detail_sample_distance = 16.0
	mesh.detail_sample_max_error = 16.0
	return mesh
