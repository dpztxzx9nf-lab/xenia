extends Node3D
## What stands in a shared world besides the ground and the towns, for the server that runs its
## infected: the houses, barns and stations along the roads, the town houses with two floors, and
## the wrecks, the clan outposts and the wooden fences. In the games those are made by world_density_manager.gd, poi_interiors_manager.gd and
## searchable_wrecks.gd, clan_bases.gd and no_fake_props.gd. Here only their solid parts are, so that nobody walks through a wall.

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Stops := preload("res://scripts/world_gen/density/roadside_stops.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Walls := preload("res://scripts/world_gen/destruction/breachable_walls.gd")
const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Outposts := preload("res://scripts/world_gen/clan_base_sites.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Desk := preload("res://scripts/coop/prop_desk.gd")
const Doors := preload("res://scripts/coop/server_doors.gd")

var zone: Node3D
var doors: Doors
var stops: Stops
var houses: Array[Building] = []
var wrecks: StaticBody3D
var outposts: Array[Transform3D] = []  # The yard of each, in world metres.


func setup(ground: Node3D, hung: Doors) -> void:
	name = "ServerSolids"
	zone = ground
	doors = hung


func _ready() -> void:
	global_transform = zone.global_transform
	stops = Stops.new()
	stops.bare = true
	stops.setup(zone, Plan.of(zone.field), null, null, null, null)
	add_child(stops)
	for row: Array in stops.openings:
		doors.want(Stops.PAD, row[0], row[1], row[2])
	for row: Array in Sites.BUILDINGS:
		_raise_house(row)
	for row in stops.rails:
		doors.fence.callv([Stops.PAD] + row)
	for row in Spots.FENCES:
		var id: StringName = Spots.BUILDINGS[row[0]][0]
		for part in Spots.lengths(row):
			doors.fence(id, row[1], row[2], Places.stand([id, part[0].x, part[0].y]), Places.stand([id, part[1].x, part[1].y]))
	for site in Outposts.SITES:
		_raise_outpost(site)
	wrecks = StaticBody3D.new()
	wrecks.name = "Wrecks"
	add_child(wrecks)
	for row: Array in Wrecks.SPOTS:
		var pad: Dictionary = zone.field.poi(row[0])
		_wreck(Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Vector3(pad["x"] + row[1], Places.height_at(pad["x"] + row[1], pad["z"] + row[2]), pad["z"] + row[2])))
	for stand: Transform3D in stops.wreck_stands:
		_wreck(stand)


func _raise_house(row: Array) -> void:
	var house := Building.new()
	house.setup(row[0], Places.stand([row[0], row[1], row[2]]), deg_to_rad(row[3]), row[4], row[5], row[6], row[7])
	add_child(house)
	houses.append(house)
	# What stands about in its rooms is only in the games.
	house.remove_child(house._detail)
	house._detail.free()
	for door in house.doors:
		doors.adopt(door, Desk.Kind.DOOR)
	for pane in house.panes:
		doors.adopt(pane, Desk.Kind.PANE)
	for panel in Walls.panels_of(house):
		add_child(panel)
		doors.adopt(panel, Desk.Kind.WALL)


func _raise_outpost(site: Dictionary) -> void:
	var frame := Outposts.frame_of(zone.field, site)
	outposts.append(frame)
	var b := Outposts.build(zone.field, site)
	var solid := PoiStreamer._make_solids(b)
	solid.position = frame.origin
	add_child(solid)
	for k in b.openings.size():
		if b.openings[k]["kind"] != &"sealed":
			doors.want(site["pad"], b.openings[k], Transform3D(Basis.IDENTITY, frame.origin) * (b.openings[k]["xf"] as Transform3D), k)
	for row in Outposts.fence_parts():
		doors.fence(site["pad"], &"plank", Outposts.PAINT[site["id"]][5], Outposts.on_ground(frame, row[0]), Outposts.on_ground(frame, row[1]))


func _wreck(stand: Transform3D) -> void:
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Wrecks.SOLID
	holder.shape = box
	holder.transform = stand * Transform3D(Basis.IDENTITY, Wrecks.SOLID_AT)
	wrecks.add_child(holder)
