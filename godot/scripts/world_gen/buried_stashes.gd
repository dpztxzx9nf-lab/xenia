extends Node3D
## What people buried near the places before they ran: a low mound of turned earth with a stick and
## a rag to find it by. It takes a shovel, held in hand or carried, and three spits of digging. What
## was in it comes out on the ground for everybody. They lie at the same spots in every game, and
## stock/stock_keeper.gd keeps which of them have been dug up.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Wild := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Aim := preload("res://scripts/aim_use.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Kit := preload("res://scripts/map_kit.gd")
const FX := preload("res://scripts/combat_fx.gd")

const TOOL := "shovel"
const EACH_PLACE := 3
const BESIDE := Vector2(14.0, 110.0)  # Metres out from the edge of the place.
const APART := 45.0
const SPITS := 3
const SPIT_TIME := 0.85  # Seconds of the key for each.
const LAID_WITHIN := 90.0
const SEEN_FROM := 85.0
const HEARD := 14.0  # Metres, by the infected.
const KATANA_IN := 9  # One in so many holds a katana.
const LOOK_EVERY := 0.5
const EARTH := Color("6B5138")

static var _spots: Array[Vector3] = []
static var _shapes: Array[Mesh] = []

## One for each spot: {"spot", "node", "taken", "dug", "of"}.
var stashes: Array[Dictionary] = []
var hud: Node

var _zone: Node3D
var _player: CharacterBody3D
var _near := NearBy.new(LAID_WITHIN, func(one: Dictionary) -> Vector3: return one["spot"])
var _wait := 0.0
var _on: Dictionary = {}
var _done := -1.0


static func boot(zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "BuriedStashes"
	made._zone = zone
	made._player = player
	for spot in spots():
		made.stashes.append({"spot": spot, "node": null, "taken": false, "dug": 0, "of": made})
	return made


## Where they are, in metres of the live world.
static func spots() -> Array[Vector3]:
	if not _spots.is_empty():
		return _spots
	var pads := {}
	for pad: Dictionary in Places.field().pads:
		pads[pad["id"]] = pad
	for place: StringName in Places.PLACES:
		if not pads.has(place):
			continue
		var pad: Dictionary = pads[place]
		var dice := RandomNumberGenerator.new()
		dice.seed = hash("buried %s" % place)
		var laid := 0
		for attempt in 160:
			if laid == EACH_PLACE:
				break
			var out := Vector2.RIGHT.rotated(dice.randf() * TAU) * (float(pad["inner"]) + dice.randf_range(BESIDE.x, BESIDE.y))
			var at := Vector2(float(pad["x"]) + out.x, float(pad["z"]) + out.y)
			if not Wild.open_ground(at.x, at.y, 9.0, BESIDE.x * 0.8, 0.30):
				continue
			var spot := Vector3(at.x, Places.height_at(at.x, at.y), at.y)
			if _spots.any(func(old: Vector3) -> bool: return old.distance_to(spot) < APART):
				continue
			_spots.append(spot)
			laid += 1
	return _spots


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "BuriedHud"
	add_to_group(&"diggable")


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var here := to_local(_player.global_position)
	for one: Dictionary in _near.of(stashes, here):
		if one["node"] == null and here.distance_to(one["spot"]) < LAID_WITHIN:
			_lay(one)
	for one in stashes:
		if one["node"] != null and here.distance_to(one["spot"]) > LAID_WITHIN * 1.5:
			one["node"].queue_free()
			one["node"] = null


func _lay(one: Dictionary) -> void:
	var at: Vector3 = one["spot"]
	if not _zone.is_solid(at.x, at.z):
		return
	var ray := PhysicsRayQueryParameters3D.create(to_global(at + Vector3.UP * 2.0), to_global(at + Vector3.DOWN * 2.0), 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	# Somebody has built there since.
	if ground.is_empty() or absf(to_local(ground["position"]).y - at.y) > 0.5:
		return
	var node := Node3D.new()
	node.name = "BuriedStash"
	add_child(node)
	node.position = to_local(ground["position"])
	var up: Vector3 = ground["normal"]
	node.basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, hash(at) % 628 * 0.01)
	var shown := MeshInstance3D.new()
	shown.name = "Shown"
	shown.material_override = WorldStyle.loose(0.9, 0.0)
	shown.visibility_range_end = SEEN_FROM
	node.add_child(shown)
	one["node"] = node
	_show(one)


func _show(one: Dictionary) -> void:
	if one["node"] != null:
		one["node"].get_node(^"Shown").mesh = _shape(SPITS if one["taken"] else int(one["dug"]))


## The mound, less and less of it, and in the end the hole.
static func _shape(dug: int) -> Mesh:
	if _shapes.is_empty():
		for i in SPITS + 1:
			_shapes.append(_draw(i))
	return _shapes[dug]


static func _draw(dug: int) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	var dice := RandomNumberGenerator.new()
	dice.seed = 40
	var left := 1.0 - dug / float(SPITS)
	# Clods, heaped over it at first and thrown out to one side as it is dug.
	for i in 26:
		var round_it := dice.randf() * TAU
		var out := sqrt(dice.randf())
		var high := 0.15 * (1.0 - out * out)
		var size := dice.randf_range(0.10, 0.24)
		var at := Vector3(cos(round_it) * out * 0.72, high - 0.03, sin(round_it) * out * 0.42)
		if i / 26.0 >= left:
			at = Vector3(cos(round_it) * out * 0.55, high * 1.3 - 0.02, 0.78 + sin(round_it) * out * 0.26)
		var turn := Basis.from_euler(Vector3(dice.randf_range(-0.4, 0.4), dice.randf() * TAU, dice.randf_range(-0.4, 0.4)))
		kit.box(at, Vector3(size, size * 0.55, size * 0.8), EARTH.darkened(dice.randf_range(0.0, 0.32)), turn, size * 0.16)
	if dug > 0:
		# The dark of the hole, and at the bottom the lid of what was buried.
		kit.box(Vector3(0, 0.004, 0), Vector3(1.16, 0.02, 0.66), Color("1E1712"), Basis.IDENTITY, 0.0)
	if dug == SPITS:
		const BOARD := Color("8A6B45")
		for k in 4:
			kit.box(Vector3(-0.27 + 0.18 * k, 0.03, 0.0), Vector3(0.165, 0.025, 0.42), BOARD.darkened(0.12 * (k % 2)), Basis(Vector3.UP, 0.03 * (k - 1)), 0.004)
		kit.box(Vector3(0.12, 0.10, -0.30), Vector3(0.74, 0.03, 0.40), BOARD.darkened(0.2), Basis(Vector3.RIGHT, 1.0), 0.004)
	# The stick with its rag.
	const STICK := Color("7A5C3C")
	var foot := Vector3(-0.66, -0.12, -0.34)
	var top := foot + Vector3(0.10, 1.06, -0.05)
	kit.tube(foot, top, 0.019, STICK, 7)
	kit.tube(foot + Vector3(-0.10, 0.80, 0.02), foot + Vector3(0.26, 0.88, -0.06), 0.014, STICK.darkened(0.15), 6)
	for k in 3:
		kit.box(top + Vector3(0.05 + 0.075 * k, -0.16 - 0.035 * k * k, 0.012 * k), Vector3(0.085, 0.15 - 0.02 * k, 0.008), Color("B5382E").darkened(0.08 * k), Basis(Vector3.BACK, -0.25 - 0.28 * k), 0.0)
	var holder := Node3D.new()
	var made: Mesh = kit.commit(holder, null)["main"].mesh
	holder.free()
	return made


# Digging

func _has_tool() -> bool:
	return _player.weapon == TOOL or TOOL in _player.owned_weapons


## What the player is told about the key, or "".
func offered() -> String:
	return hud.offered() if hud else ""


func tick(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(_player)
	if free:
		for one: Dictionary in _near.of(stashes, to_local(_player.global_position)):
			if one["node"] != null and not one["taken"]:
				look.area(one, one["node"].global_transform, AABB(Vector3(-0.75, -0.05, -0.5), Vector3(1.5, 0.5, 1.0)), Aim.REACH, one["node"])
	var found: Variant = look.take()
	if found == null:
		_stop()
		hud.offer("", "")
		return
	var one: Dictionary = found
	if not is_same(one, _on):
		_stop()
		_on = one
	if not _has_tool():
		hud.offer(key, "Buried Stash", hud.GOLD, "You need a shovel to dig it up")
		return
	hud.offer(key, "Hold to Dig", hud.GOLD, "Something is buried here")
	if pressed:
		_done = 0.0
		if _player.weapon != TOOL:
			_player.equip_weapon(TOOL)
	elif _done >= 0.0 and not Input.is_action_pressed("interact"):
		_done = -1.0
	if _done < 0.0:
		hud.progress(-1.0)
		return
	var before := _done
	_done += get_process_delta_time()
	if _player.weapon == TOOL and _player.humanoid and before <= 0.0:
		_player.humanoid.swing()
		_player.net_swing.emit()
	hud.progress((float(one["dug"]) + minf(_done / SPIT_TIME, 1.0)) / SPITS)
	if _done >= SPIT_TIME:
		_done = 0.0
		dig(one)


func _stop() -> void:
	_on = {}
	_done = -1.0


## A swing of the shovel that met nobody. True if it went into one of them.
func struck_by_shovel(from: Vector3, dir: Vector3) -> void:
	for one: Dictionary in _near.of(stashes, to_local(_player.global_position)):
		if one["node"] == null or one["taken"]:
			continue
		var at: Vector3 = one["node"].global_position
		var past := (at - from).dot(dir)
		if at.distance_to(_player.global_position) < 2.6 and past > 0.0 and (from + dir * past).distance_to(at) < 0.9:
			dig(one)
			return


func dig(one: Dictionary) -> void:
	if one["taken"] or one["node"] == null:
		return
	one["dug"] = int(one["dug"]) + 1
	var at: Vector3 = one["node"].global_position
	FX.dust(get_parent(), at + Vector3.UP * 0.12, 0.5)
	WorldSfx.play_impact("dirt", at)
	WorldStimuli.crash(at, HEARD, one["node"])
	if int(one["dug"]) < SPITS:
		_show(one)
		return
	one["taken"] = true
	_show(one)
	_player.act("loot")
	get_parent().stock.open(one, at + Vector3.UP * 0.25, _holds(one), "Buried Stash")


## A good gun, now and then the katana, with something to go with it.
func _holds(one: Dictionary) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.randomize()
	var night: bool = _zone.atmosphere.is_night()
	var guns := LootCrates.GUNS.filter(func(gun: String) -> bool: return gun != _player.weapon)
	var gun: String = "katana" if dice.randi() % KATANA_IN == 0 else guns[dice.randi() % guns.size()]
	var rows := [["gun", 1, gun, maxi(Rarity.Tier.RARE, Worth.tier("poi_crate", dice, one["spot"], night))], ["bundle", 1], ["swap", dice.randi_range(60, 180)]]
	rows.append([["ammo", 2], ["medkit", 1], ["40mm", 3], ["bandage", 3]][dice.randi() % 4])
	return rows


# For stock_keeper.gd

## Somebody else has dug it up.
func show_open(one: Dictionary) -> void:
	one["taken"] = true
	_show(one)


func refill(one: Dictionary) -> void:
	one["taken"] = false
	one["dug"] = 0
	_show(one)
