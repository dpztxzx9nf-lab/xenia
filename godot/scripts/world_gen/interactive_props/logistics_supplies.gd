extends Node3D
## Fuel cans and repair kits standing about at the pumps, depots, hangars and yards. One that was
## taken is gone for everybody until somebody leaves another there, see stock_keeper.gd.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Meshes := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")

const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.15
const SEEN_FROM := 90.0
const TOSS_TIME := 0.62
const MOST_LEFT := 48  # Bundles that a search left lying. The oldest goes first.

## [item, pad, x, z, yaw]: metres from the pad's middle, and degrees. All of them are outdoors.
const SPOTS: Array[Array] = [
	# By the gas station's drums, on the pump island's end, behind the hardware store, the diner lot.
	["fuel_can", &"main_street", -31.6, 54.4, 20.0], ["fuel_can", &"main_street", -14.6, 54.6, -15.0],
	["repair_kit", &"main_street", -19.6, 54.4, 10.0], ["fuel_can", &"main_street", -32.4, -45.2, 70.0],
	["repair_kit", &"main_street", 36.4, 36.0, -90.0],
	# The airfield's fuel depot and hangars.
	["fuel_can", &"airfield", 48.8, -65.8, 90.0], ["fuel_can", &"airfield", 40.2, -59.4, 0.0],
	["repair_kit", &"airfield", 40.0, -64.6, 90.0], ["fuel_can", &"airfield", -85.4, -46.2, 30.0],
	# The harbour's quay pump and upper yard.
	["fuel_can", &"kelp_bay_port", -25.0, 315.2, 0.0], ["fuel_can", &"kelp_bay_port", 24.4, 312.2, 100.0],
	["repair_kit", &"kelp_bay_port", 29.6, 312.0, -80.0], ["fuel_can", &"kelp_bay_port", 30.8, 88.0, 40.0],
	# The motel's fuel tank and pump.
	["fuel_can", &"desert_rose_motel", -44.2, 36.4, 60.0], ["repair_kit", &"desert_rose_motel", -10.8, 24.4, 0.0],
	["fuel_can", &"desert_rose_motel", -10.6, 29.6, 15.0],
	# Up in the pass, where there is no pump at all.
	["fuel_can", &"timber_lodge", 13.2, -28.6, -30.0], ["repair_kit", &"timber_lodge", 13.2, -31.0, -90.0],
	["fuel_can", &"fire_lookout", 8.4, 25.4, 0.0], ["fuel_can", &"camp", 15.4, 5.6, 0.0],
	["fuel_can", &"lighthouse", 18.8, 22.4, 0.0],
	# Gadgets, see field_gear/field_gear.gd. Rods by the water, what the rangers and the helicopter's
	# crew left on the mountain, a pilot's chute, tools behind the shops, flares where cars stop.
	["fishing_rod", &"kelp_bay_port", -24.2, 315.0, 80.0], ["fishing_rod", &"lighthouse", 19.0, 21.6, 20.0],
	["fishing_rod", &"camp", 15.2, 6.4, -35.0],
	["handset", &"fire_lookout", 7.6, 25.6, 15.0], ["grapple", &"fire_lookout", 9.2, 25.2, -25.0],
	["handset", &"airfield", 39.8, -65.4, 90.0], ["parachute", &"airfield", -85.6, -47.0, 60.0],
	["siege_kit", &"main_street", 36.6, 36.8, -90.0], ["road_flare", &"main_street", -14.8, 53.8, 30.0],
	["road_flare", &"desert_rose_motel", -10.8, 30.4, 0.0], ["road_flare", &"timber_lodge", 14.0, -28.8, -60.0],
]


## One can or kit, waiting to be picked up.
class Supply extends Node3D:
	var item := ""
	var pad := &""
	var spot := Vector3.ZERO
	var grounded := false
	var left := 0.0  # Above 0 while it is gone. world_gen/stock/ says when it is back.
	var amount := 1
	var once := false  # Left by a search, so it does not come back.
	var flies := false
	var since := 0.0  # When it was sent, if it is a parcel.
	var ask: Callable  # In a shared world it goes to one player only, so whoever wants it asks first.

	func waiting() -> bool:
		return grounded and left <= 0.0 and not flies

	func go() -> void:
		left = 1.0
		visible = false

	func come_back() -> void:
		left = 0.0
		visible = waiting()


var supplies: Array[Supply] = []
var stock: Node
var give_back: Callable  # Takes one of an item out of the pack again.

var _zone: Node3D
var _player: Node3D
var _wait := 0.0
var _solid_since: Dictionary[Supply, int] = {}


func setup(zone: Node3D, player: Node3D) -> void:
	name = "LogisticsSupplies"
	_zone = zone
	_player = player


func _ready() -> void:
	for row in SPOTS:
		var supply := Supply.new()
		supply.item = row[0]
		supply.pad = row[1]
		supply.spot = Places.stand([row[1], row[2], row[3]])
		supply.position = supply.spot
		supply.rotation.y = deg_to_rad(row[4])
		supply.visible = false
		var shown := Meshes.make(supply.item)
		shown.visibility_range_end = SEEN_FROM
		supply.add_child(shown)
		add_child(supply)
		supplies.append(supply)


## For aim_use.gd.
func weigh(look: RefCounted) -> void:
	for supply in supplies:
		if supply.waiting():
			look.thing(supply, supply)


## Set something down for good at a place in the scene: what a search turned up. It waits there
## until somebody has taken all of it.
func leave(item: String, amount: int, at: Vector3) -> Supply:
	var old := supplies.filter(func(supply: Supply) -> bool: return supply.once and not supply.ask.is_valid() and not CarParts.is_item(supply.item))
	if old.size() >= MOST_LEFT:
		_drop(old[0])
	var supply := Supply.new()
	supply.item = item
	supply.amount = amount
	supply.once = true
	supply.grounded = true
	var shown := Meshes.make(item)
	shown.visibility_range_end = SEEN_FROM
	supply.add_child(shown)
	add_child(supply)
	var hit := _floor_under(to_local(at))
	supply.spot = to_local(hit["position"]) if not hit.is_empty() else to_local(at)
	supply.position = supply.spot
	supply.rotation.y = randf() * TAU
	supplies.append(supply)
	return supply


## The same, thrown there from somewhere else in the scene. `at` is on the floor.
func toss(item: String, amount: int, from: Vector3, at: Vector3) -> Supply:
	var supply := leave(item, amount, at)
	supply.spot = to_local(at)
	supply.flies = true
	var start := to_local(from)
	var turned := supply.rotation.y
	var fly := func(part: float) -> void:
		supply.position = start.lerp(supply.spot, 1.0 - pow(1.0 - part, 2.0)) + Vector3.UP * sin(part * PI) * 0.55
		supply.rotation = Vector3((1.0 - part) * 3.0, turned - (1.0 - part) * 2.0, 0)
		supply.scale = Vector3.ONE * lerpf(0.3, 1.0, minf(part * 1.6, 1.0))
	fly.call(0.0)
	var way := supply.create_tween()
	way.tween_method(fly, 0.0, 1.0, TOSS_TIME)
	way.tween_method(func(part: float) -> void: supply.position.y = supply.spot.y + sin(part * PI) * 0.07, 0.0, 1.0, 0.2)
	way.tween_callback(func() -> void: supply.flies = false)
	return supply


func _drop(supply: Supply) -> void:
	supplies.erase(supply)
	supply.queue_free()


## `taken` of them went into the pack.
func collect(supply: Supply, taken := 1) -> void:
	if supply.once:
		supply.amount -= taken
		if supply.amount < 1:
			_drop(supply)
		return
	supply.go()
	if stock:
		stock.open(supply, supply.global_position, [], "Loot", -INF, false, give_back.bind(supply.item))


## Each is set down once the floor meant for it is there: the first time anyone is near.
func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = SETTLE_EVERY
	var here := to_local(_player.global_position)
	for supply in supplies:
		if supply.grounded or here.distance_to(supply.spot) > SETTLE_RANGE:
			continue
		if not _zone.is_solid(supply.spot.x, supply.spot.z):
			_solid_since.erase(supply)
			continue
		# The bodies of a place answer a ray only from the next step on.
		_solid_since[supply] = _solid_since.get(supply, 0) + 1
		if _solid_since[supply] < 2:
			continue
		var hit := _floor_under(supply.spot)
		if not hit.is_empty():
			var up: Vector3 = hit["normal"]
			var side := up.cross(Basis(Vector3.UP, supply.rotation.y).z).normalized()
			supply.transform = Transform3D(Basis(side, up, side.cross(up)), to_local(hit["position"]))
			supply.grounded = true
			supply.visible = supply.waiting()
			_solid_since.erase(supply)


func _floor_under(spot: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * 1.4), to_global(spot + Vector3.DOWN * 6.0), 1)
	var skip: Array[RID] = []
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		skip.append(hit["rid"])
	return {}
