extends Node3D
## The ground of the live open world: WorldField's terrain and landmarks, streamed around
## whoever is playing. The game and the dedicated server both stand on this.
##
## Its own space is the shared one: world metres, x east, z south, y over the sea. So
## to_local() and to_global() turn a place in the scene into the place everybody agrees on and
## back, wherever the floating origin is. `frame` is the difference, for things sent to others.
##
## The scene keeps the height every mode has always had, one planet radius up, because the
## bodies and cameras shared with those modes find their footing there.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const TERRAIN_LAYER := 1 << 6  # As well as layer 1, so a ray can ask for the ground alone.
## Closer than WorldOrigin's own limit, so shared bodies never lean by more than a few degrees.
const RECENTRE := 1000.0
const WADES_FROM := -0.10  # Feet this far under the water splash.
const RIVER_REACH := 60.0
const VERGE := 1.4  # Loose stones along the edge of the paving.
const SNOW_FROM := 331.0
const BEACH := 3.2
const BUILT_UP := 0.45  # Standing this far over the land is standing on something built.
const HOME_GROUND := &"main_street"

var origin := WorldOrigin.new()
var field: WorldField
var terrain: WorldTerrainStreamer
var pois: PoiStreamer
var atmosphere: WorldAtmosphere
## Zombies walk straight here. There is no baked way through these places yet.
var nav_map := RID()
## What to add to a place in this scene to get the one that is sent.
var frame := Vector3.ZERO

var _ray := PhysicsRayQueryParameters3D.new()


## A server asks for solids_only and gets ground and walls, but nothing to look at.
func build(solids_only := false) -> void:
	field = Places.field()
	Bunkers.survey(field)
	origin.threshold = RECENTRE
	position.y = Boot.PLANET_RADIUS
	# The streamers place their own pieces around the origin, so they must not move with it.
	var stage := Node3D.new()
	stage.name = "Stage"
	stage.top_level = true
	add_child(stage)
	stage.global_position = Vector3(0, Boot.PLANET_RADIUS, 0)
	terrain = WorldTerrainStreamer.new()
	terrain.name = "Terrain"
	terrain.solid_layers = 1 | TERRAIN_LAYER
	stage.add_child(terrain)
	terrain.setup(field, origin, solids_only)
	pois = PoiStreamer.new()
	pois.name = "Landmarks"
	stage.add_child(pois)
	pois.setup(field, origin, solids_only)
	atmosphere = WorldAtmosphere.new()
	atmosphere.name = "Atmosphere"
	stage.add_child(atmosphere)
	atmosphere.setup(field, solids_only)
	Climate.stand_in(self)
	atmosphere.sync_clock(Places.FIRST_CLOCK)
	if not terrain.collision_only:
		for paint in terrain.daylit_paints():
			atmosphere.add_daylit(paint)
		atmosphere.climate.add_road(terrain.road_paint())
		atmosphere.climate.add_road(PoiMaterials.coat(PoiMaterials.Coat.MATTE) as ShaderMaterial)
	_ray.collision_mask = TERRAIN_LAYER
	if not solids_only:
		WorldFieldProps.new().setup(stage, field, origin, atmosphere)


# Streaming

## Look from here, in world metres. Cheap to call every frame.
func look_from(x: float, z: float) -> void:
	terrain.set_view(x, z)
	pois.set_view(x, z)
	atmosphere.set_focus(x, z)


## Keep solid ground under all of these world places.
func hold_solid(spots: Array[Vector2]) -> void:
	terrain.set_solid_focuses(spots)
	pois.set_solid_focuses(spots)


## Do not go on until there is ground to stand on: an arrival or a long jump.
func load_solid() -> void:
	terrain.flush_solids()
	pois.flush()


## Everything in sight as well. For the loading screen.
func load_all() -> void:
	terrain.flush()
	pois.flush()
	atmosphere.snap()


func is_solid(x: float, z: float) -> bool:
	if not terrain.has_solid_ground(x, z):
		return false
	for pad in field.pads:
		var id: StringName = pad["id"]
		if pois.distance_to(id, x, z) <= 0.0:
			var place := pois.node_of(id)
			return place != null and place.has_node(^"Solids")
	return true


## Move the origin if this world place is far from it. Returns how far everything else in the
## scene has to move to stay where it is, or zero.
func recentre(x: float, z: float) -> Vector3:
	var was := Vector3(origin.origin_x, 0.0, origin.origin_z)
	if not origin.maybe_recenter_at(x, z):
		return Vector3.ZERO
	frame = Vector3(origin.origin_x, 0.0, origin.origin_z)
	position = Vector3(-frame.x, position.y, -frame.z)
	force_update_transform()
	# Now, not at the end of the step: everyone still to move in this one needs the ground.
	for body: Node in terrain.get_children() + pois.get_children():
		_settle_bodies(body)
	return was - frame


func _settle_bodies(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).force_update_transform()
		return
	for child in node.get_children():
		if child is not VisualInstance3D:
			_settle_bodies(child)


# Questions, in world metres

func height_at(x: float, z: float) -> float:
	return Places.height_at(x, z)


## The floor of the bunker or the tunnel that a spot is in, or else the ground there.
func floor_at(spot: Vector3) -> float:
	var below := _under_ground(spot)
	return height_at(spot.x, spot.z) if below.normal == Vector3.ZERO else _on_plane(below, spot.x, spot.z)


# A floor under the ground, or a plane without a normal.
func _under_ground(spot: Vector3) -> Plane:
	var below := Vaults.footing(spot)
	if below.normal == Vector3.ZERO:
		below = Drains.footing(spot)
	if below.normal == Vector3.ZERO:
		below = Transit.footing(spot)
	return below if below.normal != Vector3.ZERO else Bunkers.footing(spot)


## Whether a place in world metres has a roof of earth: a bunker, a drain or a tunnel.
func is_underground(spot: Vector3) -> bool:
	return _under_ground(spot).normal != Vector3.ZERO


## The plane of the ground under a spot: the very triangle, once that ground is loaded. In a
## bunker or a storm drain it is the floor, the stairs or the bed of the water.
func footing(spot: Vector3) -> Plane:
	var below := _under_ground(spot)
	if below.normal != Vector3.ZERO:
		return below
	var from := to_global(spot + Vector3.UP * 0.7)
	_ray.from = from
	_ray.to = from + Vector3.DOWN * 80.0
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.05:
		var up := field.normal_at(spot.x, spot.z)
		return Plane(up, Vector3(spot.x, field.height_at(spot.x, spot.z), spot.z))
	# From the tile's own numbers, because places this high up are only good to 2 mm.
	var holder := (hit["collider"] as Node3D).get_child(0) as CollisionShape3D
	var faces := (holder.shape as ConcavePolygonShape3D).get_faces()
	var first: int = int(hit.get("face_index", -1)) * 3
	if first < 0 or first + 2 >= faces.size():
		return Plane(hit["normal"], to_local(hit["position"]))
	var face := Plane(faces[first], faces[first + 1], faces[first + 2])
	if face.normal.y < 0.0:
		face = -face
	var middle: PackedFloat64Array = (hit["collider"] as Node).get_meta(&"middle")
	return Plane(face.normal, faces[first] + Vector3(middle[0], 0.0, middle[1]))


func _on_plane(under: Plane, x: float, z: float) -> float:
	return (under.d - under.normal.x * x - under.normal.z * z) / under.normal.y


## The slope of the land, for something laid flat on it.
func ground_plane(x: float, z: float) -> Plane:
	return Plane(field.normal_at(x, z), Vector3(x, height_at(x, z), z))


## Asphalt or paving, as a tyre feels it. Takes a place in the scene.
func is_paved(at: Vector3) -> bool:
	var spot := to_local(at)
	if Bunkers.inside(spot) >= 0 or Drains.inside(spot) or Vaults.inside(spot) or Transit.inside(spot) >= 0:
		return true
	if on_deck(Vector2(spot.x, spot.z)):
		return true
	var place := Places.place_at(spot.x, spot.z)
	if place == &"":
		return false
	var pad := field.poi(place)
	if place == &"kelp_bay_port" and Places.QUAY.has_point(Vector2(spot.x - pad["x"], spot.z - pad["z"])):
		return true
	# The ground of a pad is never above its level, and the paving on it always is, by a kerb.
	var over: float = spot.y - pad["height"]
	return over > 0.045 and over < 0.25


## What a tyre stands on, as in vehicle_profiles.gd. `steep` is 0 on the level, `hard` what is_paved says.
func tyre_ground(at: Vector3, steep: float, hard: bool) -> String:
	var spot := to_local(at)
	if is_underground(spot):
		return "asphalt"
	var land := height_at(spot.x, spot.z)
	var road := field.roads.kind_at(spot.x, spot.z)
	if not hard and road < 0 and spot.y > land + BUILT_UP:
		return "asphalt"
	var shares := field.biome_weights(spot.x, spot.z)
	var snowy := maxf(Climate.snow_from(shares, land, Climate.shares()), smoothstep(SNOW_FROM, SNOW_FROM + 20.0, land) * shares.y) > 0.5
	if hard or road >= 0:
		return "packed" if snowy else "asphalt" if hard else "gravel"
	if steep > 0.17:
		return "rock"
	if snowy:
		return "snow"
	if shares.z > 0.5 or shares.w > 0.15 and spot.y < BEACH:
		return "sand"
	return "grass"


func on_deck(spot: Vector2) -> bool:
	return field.roads.kind_at(spot.x, spot.y) == WorldRoadSplines.Kind.HIGHWAY


## What a foot comes down on here, where nothing built says so: see TAKES in world_sfx.gd.
func ground_kind(at: Vector3) -> String:
	var spot := to_local(at)
	if Drains.inside(spot):
		return "water" if Drains.in_water(spot, WADES_FROM - 0.13) or Flood.over_feet(spot) > 0.04 else "concrete"
	if is_underground(spot):
		return "concrete"
	var sea := WorldField.SEA if not WorldField.has_river(spot.z) or absf(spot.x - field.river_x(spot.z)) > RIVER_REACH else field.river_level(spot.z)
	if spot.y < sea + WADES_FROM:
		return "water"
	if spot.y > height_at(spot.x, spot.z) + BUILT_UP:
		return "concrete"
	var road := field.roads.kind_at(spot.x, spot.z)
	if road == WorldRoadSplines.Kind.HIGHWAY or is_paved(at):
		return "concrete"
	if road >= 0 or field.roads.gap_at(spot.x, spot.z) <= VERGE:
		return "gravel"
	var shares := field.biome_weights(spot.x, spot.z)
	var slope := 1.0 - field.normal_at(spot.x, spot.z).y
	# The same lines that world_ground.gdshader draws, without its wobble.
	if shares.y > 0.45 and slope < 0.3 and spot.y > SNOW_FROM + slope * 130.0:
		return "snow"
	if slope < 0.3 and Climate.snow_from(shares, spot.y, Climate.shares()) > 0.6:
		return "snow"
	if shares.z > 0.5:
		return "concrete" if slope > 0.17 else "sand"
	if slope > 0.18:
		return "gravel"
	if shares.w > 0.15 and spot.y < BEACH:
		return "sand"
	return "grass"


## Where nothing hunts anybody: the plaza, the Vault Hub and the Black Market's station.
func in_camp(at: Vector3) -> bool:
	var spot := to_local(at)
	if Vaults.inside(spot) or Transit.inside_market(spot):
		return true
	var gap := spot - Places.camp()
	return Vector2(gap.x, gap.z).length() < Places.CAMP_SIZE + 1.5
