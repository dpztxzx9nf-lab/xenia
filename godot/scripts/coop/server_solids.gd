extends Node3D
## What stands in a shared world besides the ground and the towns, for the server that runs its
## infected: the houses, barns and stations along the roads, the town houses with two floors, and
## the wrecks, the clan outposts, the wooden fences and what stands about in the rooms. In the games those are made by world_density_manager.gd, poi_interiors_manager.gd and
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
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Desk := preload("res://scripts/coop/prop_desk.gd")
const Doors := preload("res://scripts/coop/server_doors.gd")
const Stock := preload("res://scripts/world_gen/stock/world_stock.gd")

const STAYS: Array[StringName] = [&"crate", &"ice_chest"]
const LOOK_EVERY := 0.5

var zone: Node3D
var doors: Doors
var stops: Stops
var houses: Array[Building] = []
var wrecks: StaticBody3D
var heaps: StaticBody3D  # Crates and ice chests.
var furnished: Array[StaticBody3D] = []  # One for the inside of each place.
var outposts: Array[Transform3D] = []  # The yard of each, in world metres.

var stock: Stock  # What has been opened, and so stands open.
var ends: Dictionary[int, StaticBody3D] = {}  # The doors of the shipping containers, by their number in there.

var _wait := 0.0
var _heaped: Dictionary[StringName, bool] = {}


func setup(ground: Node3D, hung: Doors, kept: Stock = null) -> void:
	name = "ServerSolids"
	stock = kept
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
	for row in Room.Plans.shells():
		_furnish(row[0], row[5], Room.stand_of(row))
	heaps = StaticBody3D.new()
	heaps.name = "Heaps"
	add_child(heaps)
	for row in stops.heaps:
		_heap(row[0], row[1])
	wrecks = StaticBody3D.new()
	wrecks.name = "Wrecks"
	add_child(wrecks)
	for row: Array in Wrecks.SPOTS:
		var pad: Dictionary = zone.field.poi(row[0])
		_wreck(Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Vector3(pad["x"] + row[1], Places.height_at(pad["x"] + row[1], pad["z"] + row[2]), pad["z"] + row[2])))
	for stand: Transform3D in stops.wreck_stands:
		_wreck(stand)


## The towns are worked out one after another.
func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		for key in ends:
			ends[key].collision_layer = 0 if stock and stock.is_empty(key) else 1
	for id: StringName in zone.pois.live:
		if not _heaped.has(id):
			_heaped[id] = true
			var pad: Dictionary = zone.field.poi(id)
			_heap(Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"])), zone.pois.live[id])
			return


## Crates and the like that stay where they are, whatever is done to them.
func _heap(base: Transform3D, rows: Array) -> void:
	for row: Dictionary in rows:
		if row["kind"] == &"shipping":
			var stand := base * (row["xf"] as Transform3D)
			var end := StaticBody3D.new()
			end.collision_mask = 0
			for part: Array in row["solids"]:
				_block(end, stand * Transform3D(Basis.IDENTITY, part[0]), part[1])
			add_child(end)
			ends[Stock.key_of(stand.origin)] = end
		if row["kind"] in STAYS:
			for part: Array in row["solids"]:
				_block(heaps, base * (row["xf"] as Transform3D) * Transform3D(Basis.IDENTITY, part[0]), part[1])


func _raise_house(row: Array) -> void:
	var house := Building.new()
	house.setup(row[0], Places.stand([row[0], row[1], row[2]]), deg_to_rad(row[3]), row[4], row[5], row[6], row[7])
	add_child(house)
	houses.append(house)
	house.remove_child(house._detail)
	house._detail.free()
	_furnish(house.pad, house.use, house.transform)
	for door in house.doors:
		doors.adopt(door, Desk.Kind.DOOR)
	for pane in house.panes:
		doors.adopt(pane, Desk.Kind.PANE)
	for panel in Walls.panels_of(house):
		add_child(panel)
		doors.adopt(panel, Desk.Kind.WALL)


## The furniture of one place and what there is to search in it, without anything to look at.
func _furnish(id: StringName, what: StringName, stand: Transform3D) -> void:
	var plan := Room.Plans.plan_of(what)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.transform = stand
	add_child(body)
	furnished.append(body)
	var kit := Room.Kit.new()
	for row: Array in plan["furniture"]:
		kit.frame = Transform3D(Basis(Vector3.UP, deg_to_rad(row[2])), row[1])
		for solid: Array in Room.Furniture.furnish(kit, row[0], row[3], row[4] if row[4] is Color else Color.WHITE):
			_block(body, kit.frame * Transform3D(Basis.IDENTITY, solid[0]), solid[1])
	for row: Array in plan["boxes"]:
		var style: Dictionary = Room.Box.STYLES[row[0]]
		if not style.get("hung", false):
			var size: Vector3 = style["size"]
			_block(body, Transform3D(Basis(Vector3.UP, deg_to_rad(row[2])), row[1]) * Transform3D(Basis.IDENTITY, Vector3.UP * size.y * 0.5), size)
	for row: Array in plan["barriers"]:
		doors.barrier(id, row, stand)


static func _block(body: StaticBody3D, at: Transform3D, size: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	holder.transform = at
	body.add_child(holder)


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
	_block(wrecks, stand * Transform3D(Basis.IDENTITY, Wrecks.SOLID_AT), Wrecks.SOLID)
