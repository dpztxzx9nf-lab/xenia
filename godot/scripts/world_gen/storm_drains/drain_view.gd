extends Node3D
## Everything under the ground as it stands in the world, one drain_area.gd for each place. This
## node lies over the zone. A server gets the solid parts alone.

const Beat := preload("res://scripts/beat.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Area := preload("res://scripts/world_gen/storm_drains/drain_area.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Cache := preload("res://scripts/world_gen/storm_drains/drain_cache.gd")

signal lamp_broke(at: Vector3)

var _outside := Beat.new(1.0 / 30.0)
## By their names in drain_plan.gd.
var areas: Dictionary[StringName, Area] = {}
var caches: Array[Cache] = []


func setup(with_looks: bool) -> void:
	name = "Tunnels"
	for id in Sites.areas():
		var area := Area.new()
		area.setup(id, with_looks)
		area.lamp_broke.connect(lamp_broke.emit)
		add_child(area)
		areas[id] = area
		caches.append_array(area.caches)


## Every frame. `spot` is where the player is in world metres, `day` how light it is outside.
func present(delta: float, spot: Vector3, here: StringName, day: float) -> void:
	# From outside only a mouth shows any of it, and most are far away.
	var owed := _outside.due(delta)
	for id in areas:
		if id == here:
			areas[id].present(delta, spot, true, day)
		elif owed > 0.0:
			areas[id].present(owed, spot, false, day)


## Where something of an area is in world metres.
func spot_of(thing: Node3D) -> Vector3:
	return (thing.get_parent() as Node3D).position + thing.position


## Every lamp that is there by now.
func lamps() -> Array[Lamp]:
	var found: Array[Lamp] = []
	for area: Area in areas.values():
		found.append_array(area.lamps)
	return found
