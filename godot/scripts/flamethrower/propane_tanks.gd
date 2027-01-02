extends Node3D
## Propane: the twenty pound tanks beside grills and at filling stations, the grills themselves, and
## the racks of green camping bottles. A tank goes up when it is shot. It can also be carried, and
## inside anybody's base its gas fills small bottles, which are what the flamethrower burns.
##
## Where tanks stand is the same for everybody: each is told through coop/shared_props.gd by its
## place. One that belongs there is WHOLE, taken away (OFF) or BROKEN. One that somebody set down is
## standing (ON), standing empty (OFF), blown up (BROKEN), or was picked up again (WHOLE).
## This node lies over the zone, so a place in here is a place in world metres.

const Tank := preload("res://scripts/flamethrower/propane_tank.gd")
const Shapes := preload("res://scripts/flamethrower/propane_meshes.gd")
const Sites := preload("res://scripts/flamethrower/propane_sites.gd")
const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")
const Aim := preload("res://scripts/aim_use.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Desk := preload("res://scripts/coop/prop_desk.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Burden := preload("res://scripts/coop/burden.gd")
const CarryPose := preload("res://scripts/coop/carry_pose.gd")

const FILLS := 8  # Small bottles from one tank.
const FILL_TIME := 2.6  # Seconds of the key.
const TAP := 0.3  # Shorter than this, and it is picked up.
const PACE := 0.72  # Of a walk, with thirty eight pounds in front.
const LAID_WITHIN := 110.0
const SEEN_FROM := 95.0
const LOOK_EVERY := 0.5
const SAME := 0.3
const SAME_UP := 0.8
const BACK_AFTER := {true: 1200.0, false: 1800.0}  # Seconds, blown up or carried off.
const LEFT_FOR := 1800.0  # How long one stands where somebody put it.
const CLEAR := 30.0  # Nothing comes or goes with somebody this near.
const GRILL_KEEPS: Array = [["propane", 0.85, 1, 2], ["food", 0.35, 1, 1], ["scrap", 0.4, 4, 9]]

var tanks: Array[Tank] = []
const SIZES := {&"grill": Shapes.GRILL, &"rack": Shapes.RACK, &"case": Shapes.CASE}
## What each says in the prompt.
const TITLES := {&"grill": "Grill", &"rack": "Propane Rack", &"case": "Definitely Not a Flamethrower"}

## A grill, a rack or the case in the tunnels: {"spot", "yaw", "what", "node", "looted", "of"}.
var stands: Array[Dictionary] = []
var hud: Node
var burden: Burden

var _zone: Node3D
var _player: CharacterBody3D
var _world: Node3D
var _near := NearBy.new(LAID_WITHIN, func(one: Dictionary) -> Vector3: return one["spot"])
var _wait := 0.0
var _puff := 0.0
var _held := -1.0  # How long the key has been down on a tank.
var _on: Tank
var _hands: Node3D
var _hands_spent := false


static func boot(world: Node3D, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "PropaneTanks"
	made._world = world
	made._zone = zone
	made._player = player
	return made


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "PropaneHud"
	burden = Burden.new()
	burden.setup(_player)
	add_child(burden)
	burden.name = "TankBurden"
	burden.put_down.connect(put_down)
	for row in Sites.all():
		if row[0] == &"tank":
			_add_tank(row[1], row[2], true)
		else:
			stands.append({"spot": row[1], "yaw": row[2], "what": row[0], "node": null, "looted": false, "of": self})


func _add_tank(at: Vector3, yaw: float, home: bool) -> Tank:
	var tank := Tank.new()
	tank.setup(&"propane", at, yaw)
	tank.home = home
	tank.struck.connect(_world.props._on_barrel_struck)
	tank.burst.connect(_on_burst)
	add_child(tank)
	tanks.append(tank)
	_world.props.others.append(tank)
	return tank


func _drop(tank: Tank) -> void:
	tanks.erase(tank)
	_world.props.others.erase(tank)
	tank.queue_free()


func _on_burst(tank: Tank) -> void:
	_world.props._on_barrel_burst(tank)
	_world.no_fake.blast(tank.aim_center(), _world.props.BLAST_RADIUS)


func _process(delta: float) -> void:
	_puff -= delta
	var puff := _puff <= 0.0
	if puff:
		_puff = 0.06
	for tank: Tank in tanks:
		if not tank.gone and (tank.leaking > 0.0 or tank.fuse >= 0.0):
			tank.tick(delta)
			if puff and tank.leaking > 0.0:
				_world.props._leak(tank)


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var here := to_local(_player.global_position)
	for one: Dictionary in _near.of(stands, here):
		if one["node"] == null and here.distance_to(one["spot"]) < LAID_WITHIN:
			_lay(one)
	for one in stands:
		if one["node"] != null and here.distance_to(one["spot"]) > LAID_WITHIN * 1.5:
			one["node"].queue_free()
			one["node"] = null
	for tank: Tank in tanks.duplicate():
		if not tank.grounded:
			if here.distance_to(tank.spot) < LAID_WITHIN and _zone.is_solid(tank.spot.x, tank.spot.z):
				var under: Dictionary = _world.props.floor_under(tank.spot)
				if not under.is_empty():
					tank.ground(to_local(under["position"]), under["normal"])
			continue
		_grow_old(tank)


## What is gone comes back in time, and what was left somewhere is cleared away. A world server says
## when, and otherwise each game for itself.
func _grow_old(tank: Tank) -> void:
	if tank.home and not tank.gone and not tank.spent:
		return
	tank.age += LOOK_EVERY
	if tank.dead and tank.age > Tank.SOOT_LASTS and (tank._soot.visible or not tank.home):
		tank._soot.visible = false
		if not tank.home:
			_drop(tank)
			return
	var lasts: float = (BACK_AFTER[tank.dead] if tank.home else LEFT_FOR) * (1.5 if Net.using_dedicated else 1.0)
	if tank.age < lasts or tank.gone and not tank.home or tank.global_position.distance_to(_player.global_position) < CLEAR:
		return
	if tank.home:
		tank.respawn()
	else:
		_drop(tank)


# Grills and racks

func _lay(one: Dictionary) -> void:
	var at: Vector3 = one["spot"]
	if not _zone.is_solid(at.x, at.z):
		return
	var under: Dictionary = _world.props.floor_under(at)
	if under.is_empty() or absf(to_local(under["position"]).y - at.y) > 0.8:
		return
	var node := StaticBody3D.new()
	node.name = String(one["what"]).capitalize()
	node.set_meta(&"surface", "metal")
	node.position = to_local(under["position"])
	node.rotation.y = one["yaw"]
	var size: Vector3 = SIZES[one["what"]]
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(size.x - 0.04, size.y - (0.05 if one["what"] == &"grill" else 0.0), size.z - 0.06)
	shape.position.y = size.y * 0.5
	node.add_child(shape)
	var shown := MeshInstance3D.new()
	shown.name = "Shown"
	shown.material_override = Meshes.paint()
	shown.visibility_range_end = SEEN_FROM
	node.add_child(shown)
	add_child(node)
	one["node"] = node
	_show(one)


func _show(one: Dictionary) -> void:
	if one["node"] != null:
		one["node"].get_node(^"Shown").mesh = Shapes.stand_of(one["what"], one["looted"])


static func title_of(one: Dictionary) -> String:
	return TITLES[one["what"]]


## What is in it falls out in front of it, for everybody.
func search(one: Dictionary) -> void:
	if one["looted"] or one["node"] == null:
		return
	one["looted"] = true
	_show(one)
	_player.act("loot")
	var node: Node3D = one["node"]
	if one["what"] == &"case":
		hud.toast("It is not a flamethrower. It says so.", hud.GOLD)
	WorldSfx.play_impact("metal", node.global_position + Vector3.UP * 0.7)
	WorldStimuli.crash(node.global_position, 9.0, node)
	_world.stock.open(one, node.to_global(Vector3(0, 0.8, 0.42)), _holds(one), title_of(one))


func _holds(one: Dictionary) -> Array:
	if one["what"] == &"rack":
		return [["propane", 2], ["propane", 1], ["propane", randi_range(1, 2)]]
	if one["what"] == &"case":
		return [["gun", 1, "flamethrower", Rarity.Tier.EPIC], ["propane", 2], ["propane", 1]]
	var rows: Array = []
	for row: Array in GRILL_KEEPS:
		if randf() < float(row[1]):
			rows.append([row[0], randi_range(row[2], row[3])] + (["canned_food"] if row[0] == "food" else []))
	return rows


## For stock_keeper.gd: somebody else has opened it.
func show_open(one: Dictionary) -> void:
	one["looted"] = true
	_show(one)


func refill(one: Dictionary) -> void:
	one["looted"] = false
	_show(one)


# The key

func offered() -> String:
	return hud.offered() if hud else ""


func carrying() -> bool:
	return burden.busy()


func tick(free: bool, key: String, pressed: bool) -> void:
	if burden.busy():
		var home := _in_base(_player.global_position)
		hud.offer(key if free else "", "Put Down", hud.GOLD, "Empty Tank" if _hands_spent else "Inside your walls: its gas fills small bottles" if home else "Propane Tank. Carry it into a base to fill small bottles")
		if free and pressed:
			put_down()
		return
	var look := Aim.new(_player)
	if free and not _player.hands_full:
		var here := to_local(_player.global_position)
		for tank: Tank in tanks:
			if tank.grounded and not tank.gone and tank.fuse < 0.0 and here.distance_squared_to(tank.position) < 16.0:
				look.area(tank, tank.global_transform, AABB(Vector3(-tank.wide, 0, -tank.wide), Vector3(tank.wide * 2.0, tank.tall, tank.wide * 2.0)), Aim.REACH, tank)
		for one: Dictionary in _near.of(stands, here):
			if one["node"] != null and not one["looted"]:
				var size: Vector3 = SIZES[one["what"]]
				look.area(one, one["node"].global_transform, AABB(Vector3(-size.x * 0.5, 0, -size.z * 0.5), size), Aim.REACH, one["node"])
	var found: Variant = look.take()
	if found == null:
		_let_go()
		hud.offer("", "")
	elif found is Dictionary:
		_let_go()
		hud.offer(key, "Open %s" % title_of(found), hud.GOLD)
		if pressed:
			search(found)
	else:
		_tick_tank(found, key, pressed)


func _tick_tank(tank: Tank, key: String, pressed: bool) -> void:
	if tank != _on:
		_let_go()
		_on = tank
	if tank.spent:
		hud.offer(key, "Carry Empty Tank", hud.GOLD)
		if pressed:
			pick_up(tank)
		return
	if not _in_base(tank.global_position):
		hud.offer(key, "Carry Propane Tank", hud.GOLD, "In a base its gas fills small bottles. It blows up when shot")
		if pressed:
			pick_up(tank)
		return
	hud.offer(key, "Hold to Fill %d Bottles" % FILLS, hud.GOLD, "Tap to carry the tank")
	if pressed:
		_held = 0.0
	if _held < 0.0:
		return
	if not Input.is_action_pressed("interact"):
		var tapped := _held < TAP
		_let_go()
		if tapped:
			pick_up(tank)
		return
	_held += get_process_delta_time()
	hud.progress(clampf((_held - TAP) / (FILL_TIME - TAP), 0.0, 1.0) if _held > TAP else -1.0)
	if _held >= FILL_TIME:
		_let_go()
		fill(tank)


func _let_go() -> void:
	_on = null
	if _held >= 0.0:
		hud.progress(-1.0)
	_held = -1.0


func _in_base(at: Vector3) -> bool:
	var bases: Variant = _world.get("player_bases")
	var spot := _zone.to_local(at)
	return is_instance_valid(bases) and (bases.inside(spot) or bases.at_home(spot))


## The gas goes into small bottles, which stand round it for whoever wants them.
func fill(tank: Tank) -> void:
	if tank.spent or tank.gone:
		return
	tank.drain()
	_tell(tank, _word_of(tank))
	_world.props._play("hiss", tank.aim_center())
	_player.act("loot")
	var rows: Array = []
	for i in FILLS / 2:
		rows.append(["propane", 2])
	Spill.burst(_world, tank.to_global(Vector3(0, tank.tall, 0)), rows, "Propane")
	hud.toast("%d Propane Bottles filled" % FILLS, hud.GOLD)


# Carrying

func pick_up(tank: Tank) -> void:
	if burden.busy() or tank.gone or _player.hands_full or tank.fuse >= 0.0:
		return
	_hands_spent = tank.spent
	_tell(tank, Desk.OFF if tank.home else Desk.State.WHOLE)
	if tank.home:
		tank.take_away()
	else:
		_drop(tank)
	_hands = Shapes.in_hands(_hands_spent)
	add_child(_hands)
	_hands.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	burden.swimmer = _world.water.swimmer if is_instance_valid(_world.get("water")) else null
	burden.take(_hands, Shapes.GRIPS, PACE, Shapes.in_hands.bind(_hands_spent))
	_world.props._play("clank", _player.global_position + Vector3.UP * 0.6)


## 0 with empty hands, 1 with a full tank and 2 with an empty one, for the others.
func held_word() -> int:
	return 0 if not burden.busy() else 2 if _hands_spent else 1


## The gas goes into a generator instead of into bottles. The empty tank stays in hand.
func empty_held() -> bool:
	if not burden.busy() or _hands_spent:
		return false
	_hands_spent = true
	if is_instance_valid(_hands):
		_hands.queue_free()
	_hands = Shapes.in_hands(true)
	add_child(_hands)
	_hands.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	burden.take(_hands, Shapes.GRIPS, PACE, Shapes.in_hands.bind(true))
	_world.props._play("hiss", _player.global_position + Vector3.UP * 0.6)
	return true


func put_down() -> void:
	if not burden.busy():
		return
	burden.leave()
	if is_instance_valid(_hands):
		_hands.queue_free()
	_hands = null
	var spot := _room_ahead()
	var under: Dictionary = _world.props.floor_under(to_local(spot))
	var at := to_local(under["position"]) if not under.is_empty() else to_local(_player.global_position)
	var tank := _stand(at, _player.global_rotation.y, _hands_spent, under.get("normal", Vector3.UP))
	_tell(tank, _word_of(tank))
	_world.props._play("clank", tank.aim_center())


## In front of the player, or as far that way as a whole tank gets before something is in the way.
func _room_ahead() -> Vector3:
	var can := CylinderShape3D.new()
	can.radius = 0.18
	can.height = 0.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = can
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	query.transform.origin = _player.global_position + Vector3.UP * 0.6
	query.motion = -_player.global_basis.z.slide(Vector3.UP).normalized() * 0.68
	return _player.global_position + query.motion * get_world_3d().direct_space_state.cast_motion(query)[0]


## A tank stands here from now on: the one that belongs here, or another.
func _stand(at: Vector3, yaw: float, spent: bool, up := Vector3.UP) -> Tank:
	var old := _tank_at(at)
	if old and old.home and (old.gone or not spent):
		old.respawn()
		if spent:
			old.drain()
		return old
	if old and not old.home:
		_drop(old)
	var tank := _add_tank(at, yaw, false)
	tank.spent = spent
	tank.ground(at, up)
	return tank


func _tank_at(at: Vector3) -> Tank:
	for tank: Tank in tanks:
		if absf(tank.position.y - at.y) < SAME_UP and Vector2(tank.position.x - at.x, tank.position.z - at.z).length() < SAME:
			return tank
	return null


# With others

## How one that stands is told. One that belongs there is WHOLE, ON once it is empty and OFF once it is
## carried off. Any other is ON, OFF once it is empty and WHOLE once it is not there any more.
func _word_of(tank: Tank) -> int:
	if tank.home:
		return Desk.ON if tank.spent else Desk.State.WHOLE
	return Desk.OFF if tank.spent else Desk.ON


func _tell(tank: Tank, state: int) -> void:
	if _world.props.told.is_valid():
		_world.props.told.call(tank, Desk.Kind.TANK, state)


## What shared_props.gd heard of one. `quiet` is for what happened before anybody here could see it.
func hear(at: Vector3, state: int, quiet: bool) -> void:
	var tank := _tank_at(at)
	if tank and tank.home:
		if not tank.grounded:
			tank.gone = state == Desk.OFF or state == Desk.State.BROKEN
			tank.spent = state == Desk.ON
		elif state == Desk.State.BROKEN and not tank.gone:
			_burn(tank, quiet)
		elif state == Desk.OFF and not tank.gone:
			tank.take_away()
		elif state == Desk.ON and (tank.gone or not tank.spent):
			tank.respawn()
			tank.drain()
		elif state == Desk.State.WHOLE and (tank.gone or tank.spent):
			tank.respawn()
		return
	match state:
		Desk.ON, Desk.OFF:
			if tank == null or tank.gone:
				_stand(at, at.x * 3.0, state == Desk.OFF)
			elif state == Desk.OFF and not tank.spent:
				tank.drain()
		Desk.State.WHOLE:
			if tank:
				_drop(tank)
		Desk.State.BROKEN:
			if tank and not tank.gone:
				_burn(tank, quiet)


func _burn(tank: Tank, quiet: bool) -> void:
	tank.burn_out()
	if quiet:
		tank._soot.visible = false
	else:
		_world.props.show_blast(tank.aim_center())
