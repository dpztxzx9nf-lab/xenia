extends RefCounted
## Where the pod network is and what shape it has. One bay in the Vault Hub for every public
## stop, and under each of those places a station of its own: stairs down from the street, a
## platform, and a bay with the pod back. The game, the dedicated server, the ground and the
## tests all ask here, so they agree. Player bases are never on it.
##
## A station has its own space: the top of its stairs is at the origin, on the ground, with +z the
## way in and down. It is turned by quarter turns only, so the hole over its stairs lies square to
## the terrain's grid. A bay has one too, the same in the hub and at every station: the middle of
## its mouth is at the origin, on the platform, and +z leads down the tunnel.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")

const HUB_ID := "vault_hub"
const HUB_NAME := "Vault Hub"
## Names from before the stations were built, for a game that has not been updated yet.
const FORMER := {"town_center": "main_town", "highway_depot": "main_town", "red_mesa_range": "red_mesa_airfield"}

# A station.
const DEPTH := 7.6  # The platform, under the ground.
const TALL := 4.6  # From the platform to its ceiling.
const RUN := 12.8  # How far the stairs go in.
const STAIR_HALF := 1.6
const HOLE_LONG := 6.0  # From here on the stairs are roofed by the ground itself.
const HALL := Rect2(-5.0, RUN, 10.0, 9.0)  # The platform, by x and z.
const HEADROOM := 2.9  # Someone under the ground is at least this far down.
const REACH := 80.0  # All of a station is this near to the middle of its platform, on the flat.

# A bay.
const TUBE := 2.5  # Its radius, as the gates of the hub are bored.
const TUBE_RISE := 1.15  # The middle of the bore over the platform.
const SCREEN := 0.75  # The glass wall on either side of the pod.
const POD := 4.4  # The middle of the pod that waits here.
const POD_LONG := 3.1  # From its middle to either end.
const POD_HALF := 1.22
const POD_TALL := 2.42
const BAY_LIT := 1 << 13  # The layer of what the lamps of the bays shine on.
const TUNNEL := 60.0  # As much of the tunnel as is there while nobody rides.

const BOARD := 2.4  # From the pod's doors.
## Where riders stand who come in together: across the pod, and from its middle on to the far end.
const SEATS: Array[Vector2] = [Vector2(0, 0), Vector2(0, -0.9), Vector2(0, 0.9), Vector2(0, -1.75), Vector2(0, 1.75), Vector2(0, -2.55), Vector2(0, 2.55)]
const SEAT_ROOM := 0.7

static var _frames: Array[Transform3D] = []
static var _inverses: Array[Transform3D] = []


static func count() -> int:
	return Vaults.STATIONS.size()


## Every stop of the network, the hub first.
static func ids() -> PackedStringArray:
	var all := PackedStringArray([HUB_ID])
	for row in Vaults.STATIONS:
		all.append(String(row["id"]))
	return all


## The station with this id, or -1. The hub is not one of them.
static func by_id(id: String) -> int:
	id = FORMER.get(id, id)
	for i in count():
		if Vaults.STATIONS[i]["id"] == id:
			return i
	return -1


## The station that serves one of the landmarks in live_places.gd, or -1.
static func at_place(pad: StringName) -> int:
	for i in count():
		if Vaults.STATIONS[i]["pad"] == pad and is_landmark(i):
			return i
	return -1


## Whether it is at a landmark, not at a place of its own out in the country.
static func is_landmark(i: int) -> bool:
	return Vector2(Vaults.STATIONS[i]["at"]).length() < 100.0


static func name_of(i: int) -> String:
	return String(Vaults.STATIONS[i]["name"])


## What a pod in this bay says it goes to.
static func goal_of(i: int, from_hub: bool) -> String:
	return name_of(i) if from_hub else HUB_NAME


# Stations

## Work out where they all are. The terrain is measured on worker threads that only read this, so
## it has to be done before the first tile. bunker_sites.gd does that.
static func survey() -> void:
	if not _frames.is_empty():
		return
	var frames: Array[Transform3D] = []
	for row in Vaults.STATIONS:
		var turn := Basis(Vector3.UP, deg_to_rad(float(row["yaw"]) + 180.0)).orthonormalized()
		frames.append(Transform3D(turn, Places.stand([row["pad"], row["at"].x, row["at"].y])))
	for frame in frames:
		_inverses.append(frame.affine_inverse())
	_frames = frames


static func frame_of(i: int) -> Transform3D:
	survey()
	return _frames[i]


## A place in world metres, in a station's own space.
static func into(i: int, spot: Vector3) -> Vector3:
	survey()
	return _inverses[i] * spot


## The holes over the stairs, by world x and z.
static func holes() -> Array[Rect2]:
	survey()
	var found: Array[Rect2] = []
	for frame in _frames:
		var a := frame * Vector3(-STAIR_HALF, 0, 0)
		var b := frame * Vector3(STAIR_HALF, 0, HOLE_LONG)
		found.append(Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)).abs())
	return found


## Where somebody stands who has just come up the stairs.
static func street_of(i: int) -> Vector3:
	var at := frame_of(i) * Vector3(0, 0, -1.6)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)


## The station whose way in is this near to a place in world metres, on the flat, or -1.
static func stairs_near(spot: Vector3, reach: float) -> int:
	survey()
	for i in _frames.size():
		var mid := _frames[i] * Vector3(0, 0, HOLE_LONG * 0.5)
		if Vector2(mid.x - spot.x, mid.z - spot.z).length() < reach:
			return i
	return -1


## The way that they look.
static func street_look(i: int) -> Vector3:
	return -frame_of(i).basis.z


static func ramp_at(z: float) -> float:
	return -DEPTH * clampf(z / RUN, 0.0, 1.0)


# Whether something in a station's own space is on its stairs, over the hole or beyond it.
static func _on_stairs(at: Vector3) -> bool:
	return absf(at.x) <= STAIR_HALF + 0.05 and at.z >= 0.0 and at.z < RUN and (at.z <= HOLE_LONG or at.y < -1.5)


static func _in_rooms(at: Vector3) -> bool:
	if at.y > -HEADROOM or at.y < -DEPTH - 3.0:
		return false
	return HALL.grow(0.45).has_point(Vector2(at.x, at.z)) \
			or absf(at.x) <= TUBE + 0.3 and at.z >= HALL.end.y and at.z <= HALL.end.y + TUNNEL


## The station that this place in world metres is inside of, stairs included, or -1.
static func inside(spot: Vector3) -> int:
	survey()
	for i in _frames.size():
		if absf(_frames[i].origin.x - spot.x) > REACH + 10.0 or absf(_frames[i].origin.z - spot.z) > REACH + 10.0:
			continue
		var at := _inverses[i] * spot
		if _in_rooms(at) or _on_stairs(at) and at.y < 1.0:
			return i
	return -1


## How deep in the dark somebody is, from 0 at the top of the stairs to 1 on the platform.
static func depth_in(i: int, spot: Vector3) -> float:
	return clampf(into(i, spot).z / HOLE_LONG - 0.2, 0.0, 1.0)


## Where nobody is hunted: the platform under the Black Market.
static func inside_market(spot: Vector3) -> bool:
	var i := inside(spot)
	return i >= 0 and Vaults.STATIONS[i].get("market", false)


## The floor or the stairs under a place in world metres. Its normal is zero where there is only
## the land.
static func footing(spot: Vector3) -> Plane:
	survey()
	for i in _frames.size():
		if absf(_frames[i].origin.x - spot.x) > REACH + 10.0 or absf(_frames[i].origin.z - spot.z) > REACH + 10.0:
			continue
		var at := _inverses[i] * spot
		if _on_stairs(at):
			return Plane((_frames[i].basis * Vector3(0, RUN, DEPTH)).normalized(), _frames[i] * Vector3(0, ramp_at(at.z), at.z))
		if _in_rooms(at):
			return Plane(Vector3.UP, _frames[i] * Vector3(at.x, -DEPTH, at.z))
	return Plane()


# Bays

## The mouth of a bay, in world metres: in the hub, or at the station itself.
static func bay_of(i: int, in_hub: bool) -> Transform3D:
	if in_hub:
		var gate := Vaults.gate_of(i)
		return Transform3D(gate.basis, Vaults.HUB + gate.origin)
	return frame_of(i) * Transform3D(Basis.IDENTITY, Vector3(0, -DEPTH, HALL.end.y))


## Where a rider stands, from the middle of the pod. Its +z is always the end away from the hub.
static func seat(k: int) -> Vector3:
	var place := SEATS[posmod(k, SEATS.size())]
	return Vector3(place.x, 0.03, place.y)


## Where a pod stands in a bay, with the end that faces the hub at -z.
static func docked(i: int, in_hub: bool) -> Transform3D:
	return bay_of(i, in_hub) * Transform3D(Basis.IDENTITY if in_hub else Basis(Vector3.UP, PI), Vector3(0, 0, POD))


## Where a rider stands once the pod has come in, inside it.
static func arrival_of(i: int, in_hub: bool, k := 0) -> Vector3:
	return docked(i, in_hub) * seat(k)


## On the platform before the doors, for somebody who cannot stay in the pod. Several of them, by
## any number that is their own, do not all land in one spot.
static func platform_of(i: int, in_hub: bool, who := 0) -> Vector3:
	return bay_of(i, in_hub) * Vector3([0.0, 0.8, -0.8, 1.6, -1.6][posmod(who, 5)], 0.03, -1.4)


## Whether a place in world metres is where the pod of this bay stands or drives: past the glass, in
## the tunnel. Nobody may be there but the riders while the pods are under way.
static func on_track(i: int, in_hub: bool, spot: Vector3) -> bool:
	var at := bay_of(i, in_hub).affine_inverse() * spot
	return at.z > SCREEN and at.z < TUNNEL and absf(at.x) < TUBE and absf(at.y) < 2.6


## Whether a place in world metres is inside the pod that stands in this bay.
static func in_pod(i: int, in_hub: bool, spot: Vector3) -> bool:
	var at := docked(i, in_hub).affine_inverse() * spot
	return absf(at.x) < POD_HALF and absf(at.z) < POD_LONG + 0.2 and at.y > -0.6 and at.y < POD_TALL


## The way that they look: out over the platform.
static func look_of(i: int, in_hub: bool) -> Vector3:
	return -bay_of(i, in_hub).basis.z


## The first place in it, from `first` on, that nobody in `others` stands in.
static func free_seat(i: int, in_hub: bool, others: Array[Vector3], first := 0) -> int:
	for k in SEATS.size():
		var seat := posmod(first + k, SEATS.size())
		var at := arrival_of(i, in_hub, seat)
		if others.all(func(other: Vector3) -> bool: return Vector2(other.x - at.x, other.z - at.z).length() > SEAT_ROOM or absf(other.y - at.y) > 2.5):
			return seat
	return posmod(first, SEATS.size())


## The bay whose pod somebody stands at: {i, in_hub}, or nothing. `slack` is for someone else's
## place, which arrives a little late.
static func bay_at(spot: Vector3, slack := 0.0) -> Dictionary:
	var in_hub := Vaults.inside(spot)
	var here := -1 if in_hub else inside(spot)
	if not in_hub and here < 0:
		return {}
	var best := {}
	var least := BOARD + slack
	for i in count():
		if not in_hub and i != here:
			continue
		var at := bay_of(i, in_hub).affine_inverse() * spot
		# From the doors, or no way at all for somebody who is already in the pod.
		var gap := Vector2(maxf(absf(at.x) - 0.5, 0.0), maxf(POD - POD_LONG - at.z, 0.0)).length()
		if gap < least and at.z < POD + POD_LONG + 1.0 and absf(at.y) < 2.6:
			least = gap
			best = {"i": i, "in_hub": in_hub}
	return best


## True when this public list would ever name a player or clan base.
static func lists_a_base() -> bool:
	for row in Vaults.STATIONS:
		var titled := String(row["name"]).to_lower()
		var id := String(row["id"]).to_lower()
		if titled.contains("base") or id.contains("base") or id.contains("clan"):
			return true
		for site in Bases.SITES:
			if titled == String(site["name"]).to_lower() or id == String(site["id"]).to_lower():
				return true
	return false
