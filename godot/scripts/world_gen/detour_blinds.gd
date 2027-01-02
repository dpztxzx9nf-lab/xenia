extends Node3D
## Hunter blinds off the roads: a lean-to, a cold fire ring and a crate worth the walk.
## They sit on the open ground already used for field drops, a short step aside.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")
const WorldTag := preload("res://scripts/hud/world_tag.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

## [pad, x, z, yaw] in pad metres. Each is beside a field site, clear of the drop itself.
const SITES: Array[Array] = [
	[&"timber_lodge", -38.0, -48.0, 40.0],
	[&"desert_rose_motel", 24.0, -48.0, 200.0],
	[&"kelp_bay_city", 78.0, 46.0, 140.0],
	[&"maple_heights", 78.0, -18.0, 90.0],
	[&"millbrook", 54.0, -32.0, 20.0],
	[&"cinder_ridge", -68.0, 68.0, 310.0],
	[&"silver_gulch", -44.0, 58.0, 160.0],
	[&"gull_cove", -54.0, 22.0, 250.0],
]

var blinds: Array[Node3D] = []
var _zone: Node3D
var _no_fake: Node3D
var _solids_only := false


func setup(zone: Node3D, no_fake: Node3D, solids_only := false) -> void:
	name = "DetourBlinds"
	_zone = zone
	_no_fake = no_fake
	_solids_only = solids_only


func _ready() -> void:
	global_transform = _zone.global_transform
	for i in SITES.size():
		_raise(i)


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for root in blinds:
		root.force_update_transform()
		for child in root.get_children():
			if child is Node3D:
				(child as Node3D).force_update_transform()


func _raise(i: int) -> void:
	var row: Array = SITES[i]
	var at := Places.stand([row[0], row[1], row[2]])
	var root := Node3D.new()
	root.name = "Blind%d" % i
	root.position = at
	root.rotation.y = deg_to_rad(float(row[3]))
	add_child(root)
	blinds.append(root)
	var pad := {"id": StringName("blind_%d" % i), "x": at.x, "z": at.z, "height": at.y}
	var b := PoiBuilder.new(_zone.field, pad)
	b.group(&"Blind")
	b.use(PoiBuilder.Tier.SHELL)
	for x: float in [-1.5, 1.5]:
		b.block(Vector3(x, 1.15, -1.1), Vector3(0.16, 2.3, 0.16), P.TIMBER_DARK)
		b.block(Vector3(x, 0.95, 1.15), Vector3(0.14, 1.9, 0.14), P.TIMBER)
	b.block(Vector3(0, 2.15, 0.05), Vector3(3.4, 0.12, 2.6), P.TIMBER, Basis(Vector3.RIGHT, -0.18))
	b.block(Vector3(0, 1.05, -1.15), Vector3(3.2, 1.7, 0.1), P.TIMBER_DARK)
	if not _solids_only:
		var shell := PoiStreamer._make_tier(b, PoiBuilder.DRAW_SHELL)
		for piece in shell.get_children():
			if piece is MeshInstance3D:
				(piece as MeshInstance3D).visibility_range_end = 160.0
		root.add_child(shell)
	root.add_child(PoiStreamer._make_solids(b))
	if not _solids_only:
		var fire := Camp.campfire()
		fire.position = Vector3(0.0, 0.0, 2.4)
		fire.visibility_range_end = 120.0
		root.add_child(fire)
		WorldTag.over(root, "HUNTER BLIND", Vector3(0, 2.6, 0))
	if _no_fake:
		var crate_at := at + root.transform.basis * Vector3(1.7, 0.0, 0.4)
		crate_at.y = Places.height_at(crate_at.x, crate_at.z)
		_no_fake.put_at(StringName("blind_%d" % i), &"crate", Transform3D(Basis(Vector3.UP, root.rotation.y), crate_at), P.TIMBER, self)
