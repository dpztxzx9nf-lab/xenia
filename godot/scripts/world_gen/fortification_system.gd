extends Node3D
## Build mode for the open world: ghost preview, place barricades and campfires, repair,
## campfire rest, and the packets that keep every game looking at the same forts.

const Barricade := preload("res://scripts/world_gen/placeable_barricade.gd")
const Campfire := preload("res://scripts/world_gen/placeable_campfire.gd")

## This player packed up a wall of theirs, or put one up from a kit: "wood" or "metal".
signal packed(kind: String)
signal kit_used(kind: String)
## This player lit a campfire or packed one up, at a place in the scene.
signal fire_placed(at: Vector3)
signal fire_packed(at: Vector3)

enum Mode { NONE, WOOD, METAL, FIRE }

const PLACE_AHEAD := 4.2
const PLACE_FAR := 6.0
const MAX_BARRICADES := 6
const MAX_FIRES := 2
const STEEP := 0.72
const HEAL_RANGE := 5.5
const HEAL_RATE := 4.0
const HEAL_WAIT := 3.0
const KINDS := ["wood", "metal", "fire"]

var world: Node
var player: Node3D
var zone: Node3D
var server := false
var mode := Mode.NONE
var yaw := 0.0

var _ghost: Node3D
var _ghost_ok := false
var _ghost_at := Vector3.ZERO
var _ghost_normal := Vector3.UP
var _next_id := 1
var _placed: Dictionary = {}  # id -> Node3D
var _order: Dictionary = {}  # owner -> {barricade: Array, fire: Array}
var _hud: CanvasLayer
var _pill: Label
var _rest := 0.0
var _hurt_seen := 0.0
var _use_wait := 0.0
var _solids_only := false
var _from_kit := false
## Whoever knows what can be cooked. The wildlife sets it.
var kitchen: Node


func setup(host: Node, body: Node3D, ground: Node3D, as_server := false) -> void:
	world = host
	player = body
	zone = ground
	server = as_server
	_solids_only = as_server
	name = "Fortifications"


func setup_server(host: Node, ground: Node3D) -> void:
	setup(host, null, ground, true)


func _ready() -> void:
	if not server:
		_build_hud()


func tick(delta: float) -> void:
	_tick_scrap(delta)
	if server:
		return
	if player == null or zone == null:
		return
	_use_wait = maxf(_use_wait - delta, 0.0)
	_tick_input()
	_tick_ghost()
	_tick_heal(delta)
	_tick_hud()
	if player:
		player.set("fortify_lock", mode != Mode.NONE)


func server_tick(delta: float, records: Array) -> void:
	_tick_scrap(delta)
	for rec: Variant in records:
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		_heal_record(rec, delta)


func building() -> bool:
	return mode != Mode.NONE


## For aim_use.gd: ["fort", node] for each that the player has put up.
func weigh(look: RefCounted) -> void:
	_prune()
	for node: Node3D in _placed.values():
		if int(node.get("owner_id")) == _local_id():
			look.thing(["fort", node], node)


func prompt(node: Node3D, key: String) -> String:
	if node.is_in_group("barricades") and float(node.get("hp")) < float(node.get("max_hp")) - 0.5:
		return "%s  REPAIR BARRICADE" % key
	if node.is_in_group("campfires"):
		return "%s  %s" % [key, _fire_words().to_upper() if _fire_words() != "" else "PACK UP CAMPFIRE"]
	return "%s  PACK UP BARRICADE" % key


# Something to cook or to eat comes before packing up.
func _fire_words() -> String:
	return kitchen.fire_words() if is_instance_valid(kitchen) else ""


func use(node: Node3D) -> bool:
	if _use_wait > 0.0:
		return false
	_use_wait = 0.35
	if node.is_in_group("campfires") and _fire_words() != "":
		return kitchen.use_fire()
	var id := int(node.get("fort_id"))
	if node.is_in_group("barricades") and float(node.get("hp")) < float(node.get("max_hp")) - 0.5:
		_repair(id)
		_send({"t": "fort_repair", "op": "fort_repair", "id": id})
		return true
	var was := String(node.get("kind")) if node.is_in_group("barricades") else ""
	var fire := node.is_in_group("campfires")
	var at := node.global_position
	_pack(id)
	_send({"t": "fort_pack", "op": "fort_pack", "id": id})
	if fire:
		fire_packed.emit(at)
	if was != "":
		packed.emit(was)
	return true


func has_own_fire(at: Vector3, reach: float) -> bool:
	_prune()
	for node: Node3D in _placed.values():
		if node.is_in_group("campfires") and int(node.get("owner_id")) == _local_id() and node.global_position.distance_to(at) < reach:
			return true
	return false


## The fire of a camp that is there already, without a ghost.
func relight(at: Vector3) -> void:
	var who := _local_id()
	_enforce_cap(who, true)
	var node := _spawn("fire", _claim_id(who), who, at, 0.0, 0.0)
	if node:
		_send({"t": "fort_place", "op": "fort_place", "row": _row_of(node)})


## Straight to placing one wall, for a kit out of a pack or a trunk.
func begin_kit(kind: String) -> void:
	mode = Mode.METAL if kind == "metal" else Mode.WOOD
	_from_kit = true
	_ensure_ghost()


func note_shot(collider: Object, amount: float) -> void:
	if collider == null or not (collider is Node) or not (collider as Node).is_in_group("barricades"):
		return
	var wall: Node = collider
	if wall.has_method("shot_hit"):
		wall.shot_hit(amount)
	_send({"t": "fort_hit", "op": "fort_hit", "id": int(wall.get("fort_id")), "d": snappedf(amount * 16.0, 0.1)})


func barricade_hurt(wall: Node) -> void:
	if server and world and world.has_method("broadcast_fort") and is_instance_valid(wall):
		world.broadcast_fort({"op": "fort_hp", "id": int(wall.get("fort_id")), "hp": float(wall.get("hp"))})


func barricade_broke(wall: Node) -> void:
	var id := int(wall.get("fort_id"))
	_forget(id)
	if server and world and world.has_method("broadcast_fort"):
		world.broadcast_fort({"op": "fort_gone", "id": id})
	elif not server:
		_send({"t": "fort_gone", "op": "fort_gone", "id": id})


func accept(data: Dictionary) -> void:
	var op := String(data.get("op", data.get("t", "")))
	match op:
		"fort_place":
			_accept_place(data)
		"fort_hit", "fort_hp":
			_accept_hp(data)
		"fort_repair":
			_repair(int(data.get("id", 0)))
		"fort_pack", "fort_gone":
			_pack(int(data.get("id", 0)), false)
		"fort_all":
			_accept_all(data)


func pack_all() -> Array:
	var rows: Array = []
	_prune()
	for id: int in _placed:
		rows.append(_row_of(_placed[id]))
	return rows


func handle_server(rec: Dictionary, data: Dictionary) -> void:
	var op := String(data.get("op", data.get("t", "")))
	var who := int(rec.get("id", 0))
	match op:
		"fort_place":
			_server_place(rec, data)
		"fort_hit":
			_server_hit(rec, data)
		"fort_repair":
			_server_own(who, int(data.get("id", 0)), true)
		"fort_pack":
			_server_own(who, int(data.get("id", 0)), false)
		"fort_hello":
			if world and world.has_method("send_forts"):
				world.send_forts(rec, pack_all())


func qa_preview(kind: String, at: Vector3, facing := 0.0) -> Dictionary:
	mode = Mode.WOOD if kind == "wood" else (Mode.METAL if kind == "metal" else Mode.FIRE)
	yaw = facing
	_ghost_at = at
	return validate_at(at, facing, true)


func qa_place(kind: String, at: Vector3, facing := 0.0, who := 0) -> Node3D:
	mode = Mode.WOOD if kind == "wood" else (Mode.METAL if kind == "metal" else Mode.FIRE)
	var owner := who if who != 0 else _local_id()
	_enforce_cap(owner, kind == "fire")
	var check := validate_at(at, facing, true)
	if not bool(check.get("ok", false)):
		return null
	return _spawn(kind, _claim_id(owner), owner, check["at"], facing, 0.0)


func qa_count(who: int, fires: bool) -> int:
	var bag: Dictionary = _order.get(who, {"barricade": [], "fire": []})
	return (bag["fire"] as Array).size() if fires else (bag["barricade"] as Array).size()


func validate_at(at: Vector3, facing: float, loose := false) -> Dictionary:
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space == null:
		return {"ok": false, "why": "no world"}
	var from := at + Vector3.UP * 2.4
	var query := PhysicsRayQueryParameters3D.create(from, at + Vector3.DOWN * 4.0, 1)
	if player is CollisionObject3D:
		query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {"ok": false, "why": "no floor"}
	var normal: Vector3 = hit["normal"]
	if normal.y < STEEP:
		return {"ok": false, "why": "steep", "at": hit["position"], "normal": normal}
	var stand: Vector3 = hit["position"]
	if not loose and player and stand.distance_to(player.global_position) < 1.15:
		return {"ok": false, "why": "player", "at": stand, "normal": normal}
	if not loose and player and player.global_position.distance_to(stand) > PLACE_FAR + 1.4:
		return {"ok": false, "why": "far", "at": stand, "normal": normal}
	if _overlaps(stand, facing):
		return {"ok": false, "why": "overlap", "at": stand, "normal": normal}
	return {"ok": true, "at": stand, "normal": normal}


func _tick_input() -> void:
	if player == null or player.get("dying") or player.get("health") <= 0.0:
		_leave()
		return
	if Boot.map_open or player.get("chat_controls_locked") or player.get("match_controls_locked"):
		return
	if _riding():
		_leave()
		return
	var cycle_down := Input.is_physical_key_pressed(KEY_Y) or _pad_build_pressed()
	if cycle_down and not _held_x:
		_held_x = true
		_cycle()
	elif not cycle_down:
		_held_x = false
	if mode == Mode.NONE:
		return
	if Input.is_action_just_pressed("weapon_aim"):
		_leave()
		return
	var turn := Input.is_action_just_pressed("reload") or (Input.is_physical_key_pressed(KEY_R) and not _held_r)
	if turn:
		yaw = wrapf(yaw + PI * 0.25, -PI, PI)
		_held_r = true
	elif not Input.is_physical_key_pressed(KEY_R) and not Input.is_action_pressed("reload"):
		_held_r = false
	if Input.is_action_just_pressed("attack") and _ghost_ok:
		_place_here()


var _held_x := false
var _held_r := false


func _cycle() -> void:
	_from_kit = false
	mode = ((mode + 1) % 4) as Mode
	if mode == Mode.NONE:
		_leave()
	else:
		_ensure_ghost()


func _leave() -> void:
	mode = Mode.NONE
	_from_kit = false
	if player:
		player.set("fortify_lock", false)
	_clear_ghost()


func _place_here() -> void:
	var kind := _kind_name()
	if not _put(kind, _ghost_at, yaw):
		return
	if _from_kit:
		_leave()
		kit_used.emit(kind)


## A campfire without the build mode, where validate_at() had nothing against it.
func light_at(at: Vector3) -> bool:
	return _put("fire", at, 0.0)


func _put(kind: String, at: Vector3, facing: float) -> bool:
	var who := _local_id()
	_enforce_cap(who, kind == "fire")
	var node := _spawn(kind, _claim_id(who), who, at, facing, 0.0)
	if node == null:
		return false
	_send({"t": "fort_place", "op": "fort_place", "row": _row_of(node)})
	WorldSfx.play_3d("ignite" if kind == "fire" else "build", node.global_position, -3.0, 24.0, 6.0)
	if kind == "fire":
		fire_placed.emit(node.global_position)
	return true


func _tick_ghost() -> void:
	if mode == Mode.NONE:
		_clear_ghost()
		return
	_ensure_ghost()
	var look := _look_flat()
	var guess: Vector3 = player.global_position + look * PLACE_AHEAD
	var check := validate_at(guess, yaw)
	_ghost_ok = bool(check.get("ok", false))
	if check.has("at"):
		_ghost_at = check["at"]
		_ghost_normal = check.get("normal", Vector3.UP)
	else:
		_ghost_at = guess
	if _ghost:
		_ghost.global_position = _ghost_at
		_ghost.rotation = Vector3.ZERO
		_ghost.rotate_y(yaw)
		if _ghost.has_method("paint_ghost"):
			_ghost.paint_ghost(_ghost_ok)


func _tick_heal(delta: float) -> void:
	if player == null or player.get("dying") or float(player.get("health")) <= 0.0:
		_rest = 0.0
		return
	var flash := float(player.get("hurt_flash"))
	if flash > _hurt_seen + 0.01:
		_rest = 0.0
	_hurt_seen = flash
	if not _near_fire(player.global_position):
		_rest = 0.0
		return
	_rest += delta
	if _rest < HEAL_WAIT:
		return
	if Net.using_dedicated:
		return
	var cap := float(player.get("max_health"))
	player.set("health", minf(float(player.get("health")) + HEAL_RATE * delta, cap))


func _heal_record(rec: Dictionary, delta: float) -> void:
	if rec.get("downed", false):
		rec["fort_rest"] = 0.0
		return
	var body: Node3D = rec.get("body")
	if body == null:
		return
	if float(rec.get("hurt_age", 99.0)) < HEAL_WAIT:
		rec["fort_rest"] = 0.0
		return
	if not _near_fire(body.global_position):
		rec["fort_rest"] = 0.0
		return
	rec["fort_rest"] = float(rec.get("fort_rest", 0.0)) + delta
	if float(rec["fort_rest"]) < HEAL_WAIT:
		return
	rec["health"] = minf(float(rec.get("health", 100.0)) + HEAL_RATE * delta, 100.0)


func _near_fire(at: Vector3) -> bool:
	_prune()
	for node: Node3D in _placed.values():
		if node.is_in_group("campfires") and node.has_method("covers") and node.covers(at):
			return true
	return false


func _tick_hud() -> void:
	if _pill == null:
		return
	_pill.visible = mode != Mode.NONE
	if mode == Mode.NONE:
		return
	var title := "WOOD BARRICADE" if mode == Mode.WOOD else ("METAL ROADBLOCK" if mode == Mode.METAL else "CAMP")
	var cap := "  ·  %d/%d" % [qa_count(_local_id(), mode == Mode.FIRE), MAX_FIRES if mode == Mode.FIRE else MAX_BARRICADES]
	_pill.text = title + cap + "    " + Controller.either("[Y] Switch  [R] Rotate  [LMB] Place  [RMB] Cancel", "[D-Down] Switch  [X] Rotate  [RT] Place  [LT] Cancel")


func _tick_scrap(delta: float) -> void:
	for node in get_tree().get_nodes_in_group("fort_scrap"):
		if not node is Node3D:
			continue
		var bit := node as Node3D
		var vel: Vector3 = bit.get_meta("scrap_vel", Vector3.ZERO)
		vel.y -= 14.0 * delta
		bit.global_position += vel * delta
		bit.rotate_y(delta * 4.0)
		bit.set_meta("scrap_vel", vel)
		var life := float(bit.get_meta("scrap_life", 0.0)) - delta
		bit.set_meta("scrap_life", life)
		if life <= 0.0:
			bit.queue_free()


func _ensure_ghost() -> void:
	var want := _kind_name()
	if _ghost and String(_ghost.get_meta("kind", "")) == want:
		return
	_clear_ghost()
	_ghost = _make_piece(want, 0, _local_id(), true)
	if _ghost:
		_ghost.set_meta("kind", want)
		add_child(_ghost)


func _clear_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null


func _spawn(kind: String, id: int, who: int, at: Vector3, facing: float, hp: float) -> Node3D:
	if _placed.has(id) and is_instance_valid(_placed[id]):
		return _placed[id]
	_placed.erase(id)
	var node := _make_piece(kind, id, who, false)
	if node == null:
		return null
	add_child(node)
	node.global_position = at
	node.rotation.y = facing
	if hp > 0.0 and node.has_method("set_hp"):
		node.set_hp(hp)
	_placed[id] = node
	_remember(who, kind == "fire", id)
	_next_id = maxi(_next_id, id + 1)
	return node


func _make_piece(kind: String, id: int, who: int, as_ghost: bool) -> Node3D:
	if kind == "fire":
		var fire: Node3D = Campfire.new()
		fire.setup(id, who, as_ghost)
		return fire
	var wall: Node3D = Barricade.new()
	wall.setup(kind, id, who, as_ghost)
	return wall


func _accept_place(data: Dictionary) -> void:
	var row: Variant = data.get("row", data)
	if typeof(row) != TYPE_DICTIONARY:
		return
	var kind := String(row.get("k", "wood"))
	if kind not in KINDS:
		return
	var id := int(row.get("id", 0))
	var who := int(row.get("o", 0))
	var at := _scene_of(row.get("p"))
	if id > 0 and _placed.has(id) and is_instance_valid(_placed[id]):
		return
	_enforce_cap(who, kind == "fire")
	_spawn(kind, id, who, at, float(row.get("yaw", 0.0)), float(row.get("hp", 0.0)))


func _accept_hp(data: Dictionary) -> void:
	var id := int(data.get("id", 0))
	var raw: Variant = _placed.get(id)
	if raw == null or not is_instance_valid(raw):
		return
	var node: Node3D = raw
	if not node.has_method("set_hp"):
		return
	if data.has("hp"):
		node.set_hp(float(data["hp"]))
	elif data.has("d") and node.has_method("hurt"):
		node.hurt(float(data["d"]))


func _accept_all(data: Dictionary) -> void:
	var rows: Variant = data.get("rows", [])
	if typeof(rows) != TYPE_ARRAY:
		return
	for row: Variant in rows:
		if typeof(row) == TYPE_DICTIONARY:
			_accept_place({"row": row})


func _repair(id: int) -> void:
	var raw: Variant = _placed.get(id)
	if raw != null and is_instance_valid(raw) and raw.has_method("repair"):
		raw.repair()


func _pack(id: int, tell := true) -> void:
	var raw: Variant = _placed.get(id)
	_forget(id)
	if raw != null and is_instance_valid(raw):
		var node: Node3D = raw
		if node.has_method("hush"):
			node.hush()
		node.queue_free()
	if tell and server and world and world.has_method("broadcast_fort"):
		world.broadcast_fort({"op": "fort_gone", "id": id})


func _forget(id: int) -> void:
	var raw: Variant = _placed.get(id)
	_placed.erase(id)
	if raw == null or not is_instance_valid(raw):
		return
	var node: Node3D = raw
	var who := int(node.get("owner_id"))
	var bag: Dictionary = _order.get(who, {"barricade": [], "fire": []})
	(bag["fire"] as Array).erase(id)
	(bag["barricade"] as Array).erase(id)
	_order[who] = bag


func _enforce_cap(who: int, fire: bool) -> void:
	var bag: Dictionary = _order.get(who, {"barricade": [], "fire": []})
	var list: Array = bag["fire"] if fire else bag["barricade"]
	var cap := MAX_FIRES if fire else MAX_BARRICADES
	while list.size() >= cap:
		var old := int(list[0])
		_pack(old, false)
		_send({"t": "fort_gone", "op": "fort_gone", "id": old})
		if server and world and world.has_method("broadcast_fort"):
			world.broadcast_fort({"op": "fort_gone", "id": old})
		list = (_order.get(who, {"barricade": [], "fire": []})["fire" if fire else "barricade"] as Array)
	bag = _order.get(who, {"barricade": [], "fire": []})
	_order[who] = bag


func _remember(who: int, fire: bool, id: int) -> void:
	var bag: Dictionary = _order.get(who, {"barricade": [], "fire": []})
	var list: Array = bag["fire"] if fire else bag["barricade"]
	if not list.has(id):
		list.append(id)
	if fire:
		bag["fire"] = list
	else:
		bag["barricade"] = list
	_order[who] = bag


func _overlaps(at: Vector3, facing: float) -> bool:
	var size := Vector3(1.15, 0.55, 1.15) if mode == Mode.FIRE else (Vector3(2.35, 1.42, 0.52) if mode == Mode.METAL else Vector3(2.2, 1.32, 0.5))
	if _ghost and _ghost.has_method("footprint"):
		size = _ghost.footprint()
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = size * 0.92
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = box
	params.transform = Transform3D(Basis(Vector3.UP, facing), at + Vector3.UP * (size.y * 0.5 + 0.04))
	params.collision_mask = 1
	if player is CollisionObject3D:
		params.exclude = [player.get_rid()]
	var hits := space.intersect_shape(params, 12)
	for hit: Dictionary in hits:
		var collider: Object = hit.get("collider")
		if collider is Node and ((collider as Node).is_in_group("fortifications") or (collider as Node).is_in_group("barricades") or (collider as Node).is_in_group("campfires")):
			return true
	_prune()
	for node: Node3D in _placed.values():
		if node.global_position.distance_to(at) < 1.05:
			return true
	if player and at.distance_to(player.global_position) < 1.05:
		return true
	return false


func _server_place(rec: Dictionary, data: Dictionary) -> void:
	var row: Variant = data.get("row", {})
	if typeof(row) != TYPE_DICTIONARY:
		return
	var who := int(rec.get("id", 0))
	row["o"] = who
	var kind := String(row.get("k", ""))
	if kind not in KINDS:
		return
	var body: Node3D = rec.get("body")
	var at := _scene_of(row.get("p"))
	if body and body.global_position.distance_to(at) > PLACE_FAR + 2.0:
		return
	var id := int(row.get("id", 0))
	if id > 0 and _placed.has(id) and is_instance_valid(_placed[id]):
		if world and world.has_method("broadcast_fort"):
			world.broadcast_fort({"op": "fort_place", "row": _row_of(_placed[id])})
		return
	_enforce_cap(who, kind == "fire")
	if id <= 0:
		id = _claim_id(who)
		row["id"] = id
	var node := _spawn(kind, id, who, at, float(row.get("yaw", 0.0)), float(row.get("hp", 0.0)))
	if node and world and world.has_method("broadcast_fort"):
		world.broadcast_fort({"op": "fort_place", "row": _row_of(node)})


func _server_hit(rec: Dictionary, data: Dictionary) -> void:
	var id := int(data.get("id", 0))
	var raw: Variant = _placed.get(id)
	if raw == null or not is_instance_valid(raw) or not raw.has_method("hurt"):
		return
	var node: Node3D = raw
	var body: Node3D = rec.get("body")
	if body and body.global_position.distance_to(node.global_position) > 80.0:
		return
	var amount := clampf(float(data.get("d", 0.0)), 0.0, 80.0)
	node.hurt(amount)
	if is_instance_valid(node) and world and world.has_method("broadcast_fort"):
		world.broadcast_fort({"op": "fort_hp", "id": id, "hp": float(node.get("hp"))})


func _server_own(who: int, id: int, repair: bool) -> void:
	var raw: Variant = _placed.get(id)
	if raw == null or not is_instance_valid(raw) or int(raw.get("owner_id")) != who:
		return
	if repair:
		_repair(id)
		if world and world.has_method("broadcast_fort"):
			world.broadcast_fort({"op": "fort_repair", "id": id})
	else:
		_pack(id)


func _row_of(node: Node3D) -> Dictionary:
	var kind := "fire" if node.is_in_group("campfires") else String(node.get("kind"))
	var at := zone.to_local(node.global_position) if zone else node.global_position
	return {
		"id": int(node.get("fort_id")),
		"o": int(node.get("owner_id")),
		"k": kind,
		"p": WorldNet.pack_vec3(at),
		"yaw": snappedf(node.rotation.y, 0.01),
		"hp": snappedf(float(node.get("hp")) if node.get("hp") != null else 0.0, 0.1),
	}


func _scene_of(sent: Variant) -> Vector3:
	var shared := WorldNet.vec3(sent)
	if zone == null:
		return shared
	return zone.to_global(shared)


func _send(data: Dictionary) -> void:
	if server or not Net.is_online():
		return
	if Net.using_dedicated:
		Net.send(data)
	else:
		Net.send(data)


func _claim_id(who: int) -> int:
	var id := who * 1000 + (_next_id % 1000)
	while _placed.has(id):
		_next_id += 1
		id = who * 1000 + (_next_id % 1000)
	_next_id += 1
	return id


func _local_id() -> int:
	return Net.local_id if Net.local_id != 0 else 1


func _kind_name() -> String:
	match mode:
		Mode.WOOD:
			return "wood"
		Mode.METAL:
			return "metal"
		Mode.FIRE:
			return "fire"
		_:
			return "wood"


func _look_flat() -> Vector3:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var look := -cam.global_basis.z if cam else -player.global_basis.z
	look.y = 0.0
	if look.length() < 0.001:
		look = Vector3.FORWARD
	return look.normalized()


func _prune() -> void:
	var dead: Array[int] = []
	for id: int in _placed:
		if not is_instance_valid(_placed[id]):
			dead.append(id)
	for id in dead:
		_forget(id)


func _pad_build_pressed() -> bool:
	for device in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
			return true
	return false


func _riding() -> bool:
	return world != null and world.has_method("_riding") and world._riding()


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 9
	_hud.name = "FortHud"
	add_child(_hud)
	_pill = Label.new()
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_font_size_override("font_size", 16)
	_pill.add_theme_color_override("font_color", Color("FFF4D6"))
	_pill.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_pill.add_theme_constant_override("shadow_offset_x", 1)
	_pill.add_theme_constant_override("shadow_offset_y", 1)
	_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pill.offset_left = -420
	_pill.offset_right = 420
	_pill.offset_top = -78
	_pill.offset_bottom = -48
	_pill.visible = false
	_hud.add_child(_pill)
