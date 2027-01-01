extends Node
## A building that is full of infected burns from end to end once somebody sets a room of it alight.
## Each fire in there catches what stands beside it, and goes up the stairs, so it walks through all
## of the rooms, twice: first what lies about and then the floors. It is the same fire as that of any
## bottle, see fire_patch.gd, so it burns whoever is in it. What was trapped in there burns as well.
##
## Only the game of whoever threw the bottle does this. Friends are told of each fire as of a bottle.

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const Fire := preload("res://scripts/throwables/fire_patch.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const CATCHES := 2.4  # Seconds that a fire has to burn until what is beside it catches.
const BURNS := 2.3  # Metres round it that are burnt out after it.
const PASSES := 2
const STOREY := 1.5
const AFTER := 9.0  # Seconds of the last fire that are worth watching the smoke for.

var view: Node3D  # packed_view.gd
## Number of the building -> {house, left: places that have not burned, passes, last: where it is, next, gone}
var burning: Dictionary[int, Dictionary] = {}
var _puff := 0.0


func setup(shown: Node3D) -> void:
	name = "HouseFire"
	view = shown


## A fire of this player's has begun to burn. `fire` stands where it is by now.
func catch(fire: Fire) -> void:
	var at: Vector3 = view.zone.to_local(fire.global_position)
	for id: int in view.full:
		var house: Houses.House = Houses.all()[id]
		if not house.has(at, -0.2) or at.y < house.middle.y - 1.0 or at.y > house.middle.y + 9.0:
			continue
		if not burning.has(id):
			burning[id] = {"house": house, "left": house.spots.duplicate(), "passes": PASSES, "last": at, "next": CATCHES, "gone": 0.0}
		_burn_out(burning[id], at)
		return


func _physics_process(delta: float) -> void:
	for id: int in burning.keys():
		var row := burning[id]
		row["next"] -= delta
		if row["next"] > 0.0:
			continue
		row["next"] = CATCHES
		if (row["left"] as Array).is_empty():
			row["passes"] -= 1
			if row["passes"] <= 0:
				row["gone"] += CATCHES
				if row["gone"] > AFTER:
					burning.erase(id)
				continue
			row["left"] = row["house"].spots.duplicate()
		var at := _next_to(row)
		_burn_out(row, at)
		view.world.throwables.kindle(view.zone.to_global(at))


## The nearest that has not burned yet. Rather on the same floor than up the stairs.
func _next_to(row: Dictionary) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for spot: Vector3 in row["left"]:
		var gap: float = spot.distance_to(row["last"]) + (6.0 if absf(spot.y - row["last"].y) > STOREY else 0.0)
		if gap < least:
			least = gap
			best = spot
	return best


func _burn_out(row: Dictionary, at: Vector3) -> void:
	row["last"] = at
	row["left"] = row["left"].filter(func(spot: Vector3) -> bool: return spot.distance_to(at) > BURNS)
	var signs: Variant = view.signs.get(row["house"].id)
	if is_instance_valid(signs) and is_instance_valid(signs.bag) and not signs.bag.looted and row["house"].bag.distance_to(at) < BURNS:
		var bag: Node3D = signs.bag
		bag.burn()
		view.world.stock.open(bag, bag.global_position, [], "Burned", -INF, false)
		view.world.loot.hud.toast("The pack in there burned with them", Color("E0A04A"))


## It comes out at every door.
func _process(delta: float) -> void:
	if burning.is_empty():
		return
	_puff -= delta
	if _puff > 0.0:
		return
	_puff = 0.12
	var pool := Pool.of(view.world)
	if pool == null:
		return
	for row: Dictionary in burning.values():
		var house: Houses.House = row["house"]
		var door: Vector3 = house.doors.pick_random()
		var out := house.way_out(door)
		pool.smoke(view.zone.to_global(door + out * 0.35 + Vector3.UP * randf_range(1.7, 2.2)), out * randf_range(0.5, 1.1) + Vector3.UP * randf_range(1.4, 2.4), Color("2B2624"), randf_range(0.45, 0.8), 2.2, 0.4)
