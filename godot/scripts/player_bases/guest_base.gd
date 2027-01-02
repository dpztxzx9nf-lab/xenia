extends "res://scripts/player_bases/player_base_compound.gd"
## Somebody else's compound, as their game describes it. What the clan does here is asked of the
## owner's game through player_bases_manager.gd, and shows once that has said yes.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")

var host: Node  # player_bases_manager.gd
var peer := 0
var row: Dictionary = {}
var _drawn := ""
var _stood := Vector3.INF
var _near := false  # Whether anybody here could see it. Only then is it built.
var _blows := {}  # [part, whether it was a blast] -> how hard this player has hit it since that was last told.

const BUILT_NEAR := 420.0
const LET_GO := 520.0
## A shot that hits a wall was meant for the infected if one of them was this close to where it went,
## more the further off they are, and a blast or a blow if one was this close to what it hit.
const MISSED_BY := 1.6
const MISSED_BY_FAR := 0.07  # For each metre.
const BESIDE := 5.0
const BEHIND := 30.0  # Of the wall, for whoever shoots out from inside.


func setup(manager: Node, whose: int) -> void:
	host = manager
	peer = whose
	name = "GuestBase%d" % whose
	_zone = manager._zone
	_player = manager._player
	trade = manager.trade


## `told` has been through Rules.clean.
func follow(told: Dictionary) -> void:
	row = told
	var was := wear
	read_row(told)
	_show_shelf()
	_show_larder()
	_show_wear(was)
	if is_instance_valid(_root):
		_glow()
		_mark_bays()


## Two compounds cannot stand in each other, so one of them may have to wait.
func stand(yes: bool) -> void:
	_planted = yes
	_near = _gap() < (LET_GO if _near else BUILT_NEAR)
	var look := "" if not yes or not _near else JSON.stringify([clan_tag, banner, trim_i, accent_i, gate_locked, walls_tier, hold_tier, row["at"], _yaw, _bays, fitted, traps, lamps, sign_words, trophies, furniture, Talents.PATHS.map(talent)])
	if look == _drawn:
		return
	_drawn = look
	if look == "":
		_clear_view()
		_hang_ladders()
		_hang_guns()
		_keep_bare(0.0)
	else:
		_raise()
	if yes and _near and _stood != _at:
		host.push_out(self)
	_stood = _at if yes and _near else Vector3.INF


func _gap() -> float:
	return _zone.to_local(_player.global_position).distance_to(_at) if _player and _zone else 0.0


## There may be hundreds in the world, so they are put up as somebody gets near.
func mind_distance() -> void:
	if _planted and (_gap() < (LET_GO if _near else BUILT_NEAR)) != _near:
		stand(true)


## Whether its owner has left the world. The server has the say in it then.
func is_absent() -> bool:
	return peer < 0


func struck(part: String, amount: float, blow: StringName) -> void:
	if lets_me_in() or _player.dying or _player.in_match:
		return
	if not Rules.raidable(row):
		host.say_nothing_to_raid(self)
		return
	if _helps(part):
		return
	var key := [part, 1 if blow == &"blast" else 0]
	_blows[key] = float(_blows.get(key, 0.0)) + amount
	raise_alarm(_player)


## Whoever fights infected at somebody's walls is no raider, wherever their stray shots land. Else the
## guns of the base would turn on those who came to help.
func _helps(part: String) -> bool:
	var zombies: Variant = host._world.get("_zombies") if host._world else null
	if zombies is not Dictionary or _player.camera_rig == null:
		return false
	var hit := part_spot(part)
	var eye := _zone.to_local(_player.camera_rig.camera.global_position)
	var way: Vector3 = (_zone.global_transform.basis.inverse() * -_player.camera_rig.camera.global_transform.basis.z).normalized()
	# With those that the same shot or blast has just killed, which happens before the walls hear of it.
	var fallen := _player.get_tree().get_nodes_in_group(&"fallen_zombies").filter(func(one: Node) -> bool: return one.just_fell())
	for one: Variant in zombies.values() + fallen:
		if not is_instance_valid(one) or one.get("dead") == true and one not in fallen:
			continue
		var chest := _zone.to_local(one.global_position) + Vector3.UP
		if chest.distance_to(hit) < BESIDE:
			return true
		var far := (chest - eye).dot(way)
		if far > 0.0 and far < eye.distance_to(hit) + BEHIND and chest.distance_to(eye + way * far) < MISSED_BY + far * MISSED_BY_FAR:
			return true
	return false


func send_blows() -> void:
	if _blows.is_empty():
		return
	var rows: Array = []
	for key: Array in _blows:
		rows.append([key[0], snappedf(_blows[key], 0.01), key[1]])
	_blows.clear()
	host._send_to(peer, {"do": "strike", "rows": rows.slice(0, 12), "k": ClanPass.secret()})


## What fell out of the broken vault, for whoever is quick.
func loot() -> void:
	host.ask(peer, "loot", {})


func lets_me_in() -> bool:
	return Rules.lets_in(row, ClanPass.uid())


func can_build() -> bool:
	return lets_me_in()


## Pays now. The money comes back if the owner's game says no.
func place_or_upgrade(kind: String, bay: int) -> bool:
	var next := next_tier(kind, bay)
	if next == 0:
		return false
	if not lets_me_in():
		last_error = "No build permission"
		return false
	var hardware := priced_hardware(kind, next)
	var scrap := priced_scrap(kind, next)
	if not _pay(hardware, scrap):
		return false
	host.ask(peer, "build", {"kind": kind, "bay": bay, "tier": next}, hardware, scrap)
	return true


func move_bay(from: int, to: int) -> bool:
	if not lets_me_in():
		last_error = "No build permission"
		return false
	if not can_move_bay(from, to):
		return false
	host.ask(peer, "move", {"from": from, "to": to})
	return true


func set_branch(bay: int, branch: String) -> bool:
	if not lets_me_in():
		last_error = "No build permission"
		return false
	if not can_set_branch(bay, branch):
		return false
	var held := bay_of(bay)
	var hardware := 0
	var scrap := 0
	if String(held.get("branch", "")) != "":
		hardware = priced_hardware_respec(int(held["tier"]))
		scrap = priced_scrap_respec(int(held["tier"]))
		if not _pay(hardware, scrap):
			return false
	host.ask(peer, "branch", {"bay": bay, "branch": branch}, hardware, scrap)
	return true


func swap_scrap(scrap: int) -> bool:
	last_error = ""
	if not lets_me_in():
		last_error = "No build permission"
		return false
	if branch_of("vault") != "trade_post" or not works("vault"):
		last_error = "There is no Trade Post here"
		return false
	scrap = clampi(scrap, 1, 40)
	if not _pay(0, scrap):
		return false
	host.ask(peer, "swap", {"scrap": scrap}, 0, scrap)
	return true


## Pays now, as for building.
func mend(part := "") -> bool:
	last_error = ""
	var price := mend_price(part)
	if not lets_me_in():
		last_error = "No build permission"
	if wear.is_empty() or last_error != "" or not _pay(price.x, price.y):
		return false
	host.ask(peer, "mend", {"part": part}, price.x, price.y)
	return true


func brace(part: String) -> bool:
	last_error = ""
	if not _pay(0, brace_price()):
		return false
	host.ask(peer, "brace", {"part": part}, 0, brace_price())
	return true


func turn_flood(side: int) -> void:
	host.ask(peer, "flood", {"bay": side})


func light_ditch(side: int) -> bool:
	last_error = ""
	if not _pay(0, Works.LIGHT_UP):
		return false
	host.ask(peer, "ditch", {"bay": side}, 0, Works.LIGHT_UP)
	return true


func call_hold() -> bool:
	last_error = ""
	if not lets_me_in():
		last_error = "No build permission"
		return false
	host.ask(peer, "hold", {})
	return true


func pick_spec(bay: int, spec: String) -> bool:
	last_error = ""
	if not lets_me_in():
		last_error = "No build permission"
		return false
	host.ask(peer, "spec", {"bay": bay, "spec": spec})
	return true


func cycle_paint() -> void:
	paint = Hold.PAINTS[(Hold.PAINTS.find(paint) + 1) % Hold.PAINTS.size()]
	host.ask(peer, "dress", {"paint": paint})


func cycle_shape() -> void:
	wall_shape = Hold.WALL_SHAPES[(Hold.WALL_SHAPES.find(wall_shape) + 1) % Hold.WALL_SHAPES.size()]
	host.ask(peer, "dress", {"shape": wall_shape})


func set_sign(words: String) -> void:
	host.ask(peer, "dress", {"sign": words})


func place_trap(part: String, kind: String) -> bool:
	host.ask(peer, "trap", {"part": part, "kind": kind})
	return true


func place_lamp(part: String, kind: String) -> bool:
	host.ask(peer, "trap", {"part": part, "kind": kind, "lamp": true})
	return true


func add_furniture(kind: String) -> void:
	var next := furniture.duplicate()
	next.append(kind)
	host.ask(peer, "dress", {"furniture": next})


func toggle_gate() -> void:
	last_error = _gate_trouble()
	if last_error == "":
		host.ask(peer, "gate", {"locked": not gate_locked})


## The bundles are out of the pack already. What does not fit comes back.
func fill_shelf(n: int) -> void:
	host.ask(peer, "shelf", {"put": n})


func take_bundle() -> void:
	host.ask(peer, "shelf", {"put": -1})


func toggle_power() -> void:
	host.ask(peer, "power", {"off": not shut_down})


func toggle_lamps() -> void:
	host.ask(peer, "power", {"unlit": not unlit})


func use_vault() -> void:
	var hardware := clampi(vault_shelf() - stash_hardware, 0, int(trade.hardware))
	var scrap := clampi(vault_room() - stash_scrap, 0, int(trade.scrap))
	if hardware + scrap > 0 and trade.hand_over(hardware, scrap):
		host.ask(peer, "put", {"hardware": hardware, "scrap": scrap}, hardware, scrap)


func withdraw_vault(hardware: int, scrap: int) -> bool:
	host.ask(peer, "take", {"hardware": hardware, "scrap": scrap})
	return true


## Somebody who lives here is helped up.
func aid(who: int) -> bool:
	host.ask(peer, "aid", {"bay": who})
	return true
