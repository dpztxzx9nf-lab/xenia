extends RefCounted
## The sea around the island, as everything in this folder asks about it: how high it stands, how
## deep it is, and the swell that boats and swimmers ride on.
##
## Places are world metres, as in live_zone.gd, so the surface is WorldField.SEA everywhere. The
## swell is too low to see in the flat painted water, and only moves what floats.

const LEVEL := WorldField.SEA
const SWELL := 0.055


static func wave(x: float, z: float, clock: float) -> float:
	return SWELL * sin(x * 0.35 + clock * 1.3) + SWELL * 0.7 * sin(z * 0.5 - clock * 1.7 + x * 0.2)


## The top of the water here, just now.
static func top(x: float, z: float, clock: float) -> float:
	return LEVEL + wave(x, z, clock)


## Metres of water over the natural sea floor. Zero or less is land.
static func depth(zone: Node3D, x: float, z: float) -> float:
	return LEVEL - zone.field.height_at(x, z)


## The nearest loaded floor under a place, whether seabed, slipway or deck, in world metres. Falls
## back on the shape of the land when no ray finds one.
static func floor_under(zone: Node3D, spot: Vector3, above: float, below: float, skip: Array[RID]) -> float:
	var hit := ray(zone, spot + Vector3.UP * above, spot + Vector3.DOWN * below, skip)
	var land: float = zone.field.height_at(spot.x, spot.z)
	return land if hit.is_empty() else maxf(land, zone.to_local(hit["position"]).y)


static func ray(zone: Node3D, from: Vector3, to: Vector3, skip: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(zone.to_global(from), zone.to_global(to), 1, skip)
	return zone.get_world_3d().direct_space_state.intersect_ray(query)
