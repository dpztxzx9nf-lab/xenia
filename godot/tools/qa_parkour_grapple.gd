extends Node3D
## Ledge mantles, low vaults and the winch grapple, on a yard built for it.
##   godot --headless --path godot res://tools/qa_parkour_grapple.tscn -- --no-signin
##
## Each part has a lane of its own, all walked towards -z.

const Box := preload("res://scripts/audio/sound_box.gd")
const Winch := preload("res://scripts/grapple_winch.gd")
const Parkour := preload("res://scripts/parkour_mantle.gd")
const Zombie := preload("res://scripts/zombie.gd")

const WALLS := -60.0  # Lanes by their x.
const FENCES := -30.0
const TOWERS := 40.0


## Stands in for a seat: takes the player as drivable_buggy.gd does.
class Seat extends StaticBody3D:
	func _init() -> void:
		add_to_group("vehicles")


var player: CharacterBody3D
var camera: Camera3D
var remotes: Dictionary = {}  # As the open world has. The winch looks here for other players.
var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _block(at: Vector3, size: Vector3, title := "Block", body: CollisionObject3D = StaticBody3D.new()) -> CollisionObject3D:
	body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	add_child(body)
	return body


func _tech() -> Node:
	return player.movement_tech


func _winch() -> Winch:
	return player.grapple


func _speed() -> float:
	return player.velocity.slide(Vector3.UP).length()


func _release_keys() -> void:
	for action in ["move_forward", "sprint", "crouch", "jump"]:
		Input.action_release(action)


func _place(at: Vector3, facing := Vector3.FORWARD) -> void:
	_release_keys()
	_winch().stow()
	_tech().reset()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.cam_forward = facing
	_winch().wait = 0.0
	player.brawl.stamina = player.brawl.MAX_STAMINA
	await ticks(8)


## Look from the eyes at a spot.
func _look_at(spot: Vector3) -> void:
	camera.global_position = player.global_position + Vector3.UP * 1.62
	camera.look_at(spot, Vector3.UP if absf((spot - camera.global_position).normalized().y) < 0.99 else Vector3.BACK)


func _tap(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event)


func _ready() -> void:
	# Three times as fast on the clock, with every step as long as in the game.
	Engine.physics_ticks_per_second *= 3
	Engine.time_scale = 3.0
	_block(Vector3(0, -0.5, 0), Vector3(240, 1, 240), "ConcreteFloor")
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.downed_crawl = true
	player.position = Vector3(0, 0.05, 20)
	add_child(player)
	await ticks(12)
	_check_scope()
	player.enable_field_moves()
	await _check_mantles()
	await _check_vaults()
	await _check_targets()
	await _check_pull()
	await _check_cancel()
	await _check_disabled()
	await _check_origin()
	_check_hud_and_sound()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_scope() -> void:
	ok("the winch is off until a mode asks for it", not _winch().enabled and not _winch().can_use() and not _winch().hud_shown())
	ok("sprints do not vault by themselves until then", not _tech().auto_vault)
	var used: Array[String] = []
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode == Winch.WINCH_KEY:
				used.append(String(action))
			if event is InputEventJoypadButton and event.button_index in Winch.WINCH_PADS and not String(action).begins_with("ui_"):
				used.append(String(action))
	ok("its key and buttons belong to no other action", used.is_empty(), used)


# Mantling

func _left_hand() -> Vector3:
	var bones: Skeleton3D = player.humanoid._dst
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone("hand_l")).origin


## Jump at what is ahead and see where it ends.
func _climb(at: Vector3) -> Dictionary:
	await _place(at)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	var seen := {"start": _tech().state_name(), "dip": 0.0, "steps": 0, "jolt": 0.0, "low": INF, "hand": INF}
	var before := player.global_position
	for i in 60:
		if not _tech().climbing():
			break
		await ticks(1)
		seen["steps"] += 1
		seen["dip"] = maxf(seen["dip"], _tech().camera_drop)
		seen["jolt"] = maxf(seen["jolt"], before.distance_to(player.global_position))
		seen["low"] = minf(seen["low"], player.global_position.y)
		before = player.global_position
		# Posed again for where the body is now, and not where it was last drawn.
		_tech().parkour._process(0.0)
		var lip: Vector3 = _tech().parkour._face
		seen["hand"] = minf(seen["hand"], (_left_hand() - lip).slide(Vector3.RIGHT).length())
	_release_keys()
	await ticks(14 if seen["steps"] > 0 else 60)
	seen["y"] = player.global_position.y
	return seen


func _check_mantles() -> void:
	var drawn: int = player.humanoid.process_priority
	ok("hands are placed after the body is posed", _tech().parkour.process_priority > drawn and _winch().process_priority > drawn)
	var lane := 0.0
	for high: float in [1.45, 1.8, 2.15]:
		var x := WALLS + lane
		lane += 6.0
		_block(Vector3(x, high * 0.5, -3), Vector3(4, high, 4), "ConcreteWall")
		var up := await _climb(Vector3(x, 0.05, -0.45))
		ok("%.2f m ledge is taken as a mantle" % high, up["start"] == "mantle", up)
		ok("%.2f m ledge ends standing on top" % high, absf(up["y"] - high) < 0.08 and player.is_on_floor() and player.global_position.z < -1.2, player.global_position)
		ok("%.2f m ledge is climbed, not jumped to" % high, up["steps"] >= 24 and up["steps"] <= 42 and up["jolt"] < 0.22 and up["dip"] > 0.04, [up["steps"], up["jolt"], up["dip"]])
		ok("%.2f m ledge has a hand on it" % high, up["hand"] < 0.15, up["hand"])
		ok("%.2f m ledge leaves the body whole" % high, _tech().state_name() == "none" and absf(_tech().capsule_height() - 1.8) < 0.01 and _speed() < 3.0)
	# A roof over the ledge.
	_block(Vector3(WALLS + 20, 0.9, -3), Vector3(4, 1.8, 4), "LowRoomWall")
	_block(Vector3(WALLS + 20, 3.1, -3), Vector3(4, 0.2, 4), "LowRoomCeiling")
	var low := await _climb(Vector3(WALLS + 20, 0.05, -0.45))
	ok("a ledge with 1.2 m of headroom is refused", low["start"] == "none" and _tech().parkour.last_kind == "mantle" and player.global_position.y < 1.0, low)
	# A thin roof edge that stands out past its wall.
	_block(Vector3(WALLS - 20, 0.7, -3), Vector3(4, 1.4, 4), "ShedWall")
	_block(Vector3(WALLS - 20, 1.48, -2.8), Vector3(4.6, 0.16, 4.4), "ShedRoof")
	var shed := await _climb(Vector3(WALLS - 20, 0.05, -0.15))
	ok("a roof edge that stands out past the wall is climbed", shed["start"] == "mantle" and absf(shed["y"] - 1.56) < 0.08 and player.is_on_floor(), shed)
	# An eave over the player, with plenty of room above the ledge itself.
	_block(Vector3(WALLS - 8, 0.9, -3), Vector3(4, 1.8, 4), "EaveWall")
	_block(Vector3(WALLS - 8, 2.1, 0.2), Vector3(4, 0.1, 2.2), "Eave")
	await _place(Vector3(WALLS - 8, 0.05, -0.45))
	ok("an eave overhead blocks the way up", _tech().probe_ledge(Vector3.UP, Vector3.FORWARD).is_empty())
	# The top of a high wall, a slope, and a floor with nothing on it.
	_block(Vector3(WALLS - 14, 3, -3), Vector3(4, 6, 4), "HighWall")
	await _place(Vector3(WALLS - 14, 0.05, -0.45))
	ok("a 6 m wall is refused", _tech().probe_ledge(Vector3.UP, Vector3.FORWARD).is_empty())
	await _place(Vector3(0, 0.05, 40))
	ok("open ground has no ledge", _tech().probe_ledge(Vector3.UP, Vector3.FORWARD).is_empty())


# Vaulting

func _run_at(at: Vector3, jump_from := -INF, crouch := false) -> Dictionary:
	await _place(at)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var seen := {"start": "none", "steps": 0, "least": INF, "high": 0.0, "entry": 0.0, "slid": false, "slid_in_air": false}
	var after := -1
	for i in 150:
		var pace := _speed()
		await ticks(1)
		if player.global_position.z < jump_from:
			jump_from = -INF
			Input.action_press("jump")
		elif jump_from == -INF:
			Input.action_release("jump")
		if _tech().climbing():
			if seen["start"] == "none":
				seen["start"] = _tech().state_name()
				seen["entry"] = pace
			seen["steps"] += 1
			seen["high"] = maxf(seen["high"], player.global_position.y)
			if crouch and seen["steps"] == 5:
				Input.action_press("crouch")
		elif seen["start"] != "none":
			after += 1
			if after > (24 if crouch else 8):
				break
		if seen["start"] != "none":
			seen["least"] = minf(seen["least"], _speed())
			if _tech().state_name() == "slide":
				seen["slid"] = true
				seen["slid_in_air"] = seen["slid_in_air"] or not player.is_on_floor()
	seen["z"] = player.global_position.z
	seen["y"] = player.global_position.y
	seen["exit"] = _speed()
	seen["sprint"] = player.net_sprinting
	_release_keys()
	return seen


func _check_vaults() -> void:
	var lane := 0.0
	for low: Array in [["wooden fence", 1.0, 0.12], ["jersey barrier", 0.85, 0.6], ["low wall", 1.22, 0.3], ["kerb block", 0.6, 0.4], ["car hood", 0.95, 1.7]]:
		var x := FENCES + lane
		lane += 6.0
		_block(Vector3(x, low[1] * 0.5, -low[2] * 0.5), Vector3(4, low[1], low[2]), "Obstacle")
		var over := await _run_at(Vector3(x, 0.05, 7.0))
		ok("a sprint vaults a %s" % low[0], over["start"] == "vault" and _tech().parkour.last_over, over)
		var fell := 0
		while not player.is_on_floor() and fell < 60:
			fell += 1
			await get_tree().physics_frame
		ok("it lands past the %s, on the ground" % low[0], over["z"] < -low[2] - 0.3 and player.global_position.y < 0.12 and over["high"] >= low[1], [over["z"], player.global_position.y, fell])
		ok("it keeps its speed over the %s" % low[0], over["entry"] > 7.0 and over["least"] > over["entry"] * 0.7 and over["exit"] > 7.0 and over["exit"] < 10.1, [over["entry"], over["least"], over["exit"]])
		ok("it is a sprint again after the %s" % low[0], over["sprint"])
	var leapt := await _run_at(Vector3(FENCES, 0.05, 7.0), 0.9)
	ok("jumping at a fence vaults it too", leapt["start"] == "vault" and leapt["z"] < -0.4, leapt)
	var slid := await _run_at(Vector3(FENCES + 6, 0.05, 7.0), -INF, true)
	ok("crouch in a vault comes out as a slide", slid["slid"], slid)
	# The low wall is the highest of them, so the longest fall.
	slid = await _run_at(Vector3(FENCES + 12, 0.05, 7.0), -INF, true)
	ok("the slide waits for the ground", slid["slid"] and not slid["slid_in_air"] and _tech().state_name() == "slide", [slid, _tech().state_name()])
	_tech().auto_vault = false
	var stopped := await _run_at(Vector3(FENCES, 0.05, 7.0))
	ok("without field moves a sprint just meets the fence", stopped["start"] == "none" and stopped["z"] > 0.0, stopped["z"])
	_tech().auto_vault = true
	# Something in the way over it, and nothing to land on past it.
	_block(Vector3(FENCES + 34, 0.5, 0), Vector3(4, 1.0, 0.3), "WindowSill")
	_block(Vector3(FENCES + 34, 2.0, 0), Vector3(4, 0.8, 0.3), "WindowHead")
	var window := await _run_at(Vector3(FENCES + 34, 0.05, 7.0))
	ok("a gap too low to pass is refused", window["start"] == "none" and window["z"] > 0.0, window["z"])
	_block(Vector3(FENCES + 40, 0.5, 0), Vector3(4, 1.0, 0.3), "BlockedFence")
	_block(Vector3(FENCES + 40, 1.5, -1.0), Vector3(4, 3.0, 1.0), "WallBehind")
	var walled := await _run_at(Vector3(FENCES + 40, 0.05, 7.0))
	ok("a fence with a wall behind it is refused", walled["start"] == "none" and walled["z"] > 0.0, walled)


# The winch

func _aim_from(at: Vector3, spot: Vector3) -> bool:
	await _place(at, (spot - at).slide(Vector3.UP).normalized())
	_look_at(spot)
	return not _winch().find_target().is_empty()


func _refused(what: String, at: Vector3, spot: Vector3, why: String) -> void:
	var held := await _aim_from(at, spot)
	var said := _winch().refused
	var stamina: float = player.brawl.stamina
	var went := _winch().fire()
	ok("%s is refused" % what, not held and not went and said == why, said)
	ok("%s costs nothing" % what, _winch().wait == 0.0 and player.brawl.stamina == stamina and not _winch().active() and not _winch().cable_shown())


func _check_targets() -> void:
	_block(Vector3(TOWERS, 5, -20), Vector3(8, 10, 8), "Building")
	var home := Vector3(TOWERS, 0.05, 4)
	ok("a wall 20 m away holds", await _aim_from(home, Vector3(TOWERS, 8, -16)), _winch().target_along(camera.global_position, -camera.global_basis.z))
	await _refused("the sky", home, Vector3(TOWERS, 60, -10), "sky")
	await _refused("a wall out of reach", Vector3(TOWERS, 0.05, 20), Vector3(TOWERS, 8, -16), "range")
	await _refused("a wall at arm's length", Vector3(TOWERS, 0.05, -14), Vector3(TOWERS, 1.6, -16), "close")
	await _refused("bare ground", home, Vector3(TOWERS + 12, 0, -6), "smooth")
	# A real zombie, by its own body; then one that another game runs, which a ray goes through.
	var zombie: CharacterBody3D = Zombie.new()
	zombie.position = Vector3(TOWERS, 0.05, -6)
	add_child(zombie)
	zombie.set_physics_process(false)
	await ticks(3)
	ok("the zombie is one", zombie.is_in_group("zombies"))
	await _refused("a zombie", home, zombie.global_position + Vector3.UP * 1.1, "living")
	zombie.collision_layer = 0
	await _refused("a zombie with nothing for a ray to hit", home, zombie.global_position + Vector3.UP * 1.1, "living")
	zombie.free()
	var friend := Node3D.new()
	add_child(friend)
	friend.global_position = Vector3(TOWERS, 0, -6)
	remotes[7] = friend
	await _refused("another player", home, Vector3(TOWERS, 1.1, -6), "living")
	remotes.clear()
	friend.free()
	var person := _block(Vector3(TOWERS, 1, -6), Vector3(0.6, 2, 0.6), "Trader", CharacterBody3D.new())
	await _refused("a person", home, Vector3(TOWERS, 1.1, -6), "living")
	person.free()
	var car := _block(Vector3(TOWERS, 1, -6), Vector3(2, 2, 4), "Buggy", Seat.new())
	await _refused("a vehicle", home, Vector3(TOWERS, 1.1, -6), "vehicle")
	car.free()
	var crate := RigidBody3D.new()
	crate.freeze = true
	_block(Vector3(TOWERS, 1, -6), Vector3(2, 2, 2), "Crate", crate)
	await _refused("something loose", home, Vector3(TOWERS, 1.1, -6), "loose")
	crate.free()
	var pool := StaticBody3D.new()
	pool.add_to_group("water")
	_block(Vector3(TOWERS, 1, -6), Vector3(6, 2, 2), "Pool", pool)
	await _refused("water", home, Vector3(TOWERS, 1.1, -6), "water")
	pool.free()


## Fire, and follow the whole ride.
func _ride(most := 300) -> Dictionary:
	var from := player.global_position
	var before: float = player.brawl.stamina
	var seen := {"fired": _winch().fire(), "cable": false, "taut": true, "spent": before - player.brawl.stamina, "fastest": 0.0, "top": from.y, "steps": 0, "nearer": 0.0, "arm": 0.0}
	if not seen["fired"]:
		return seen
	var hook := _winch().anchor()
	var start := from.distance_to(hook)
	for i in most:
		await ticks(1)
		await get_tree().process_frame
		if _winch().phase == Winch.Phase.PULLING:
			seen["steps"] += 1
			seen["cable"] = seen["cable"] or _winch().cable_shown()
			var ends := _winch().cable_ends()
			# The first is still drawn from before it took hold.
			seen["taut"] = seen["taut"] and (seen["steps"] < 3 or (minf(ends[0].distance_to(hook), ends[1].distance_to(hook)) < 0.05 and ends[0].distance_to(ends[1]) > 0.3 and _winch().cable_width() > 0.02))
			seen["fastest"] = maxf(seen["fastest"], player.velocity.length())
			seen["nearer"] = maxf(seen["nearer"], start - player.global_position.distance_to(hook))
			seen["weapon"] = player.weapon
			var chest := player.global_position + Vector3.UP * 1.42
			seen["arm"] = maxf(seen["arm"], (_left_hand() - chest).dot((hook - chest).normalized()))
		seen["top"] = maxf(seen["top"], player.global_position.y)
		if not _winch().active():
			break
	seen["end"] = _winch().last_end
	return seen


func _settle() -> float:
	var top := player.global_position.y
	for i in 150:
		await ticks(1)
		top = maxf(top, player.global_position.y)
		if player.is_on_floor() and not _tech().climbing() and i > 5:
			break
	return top


func _check_pull() -> void:
	player.equip_weapon("ak")
	# Just under the edge of the roof: up, and over it.
	await _aim_from(Vector3(TOWERS, 0.05, 4), Vector3(TOWERS, 9.0, -16))
	var up := await _ride()
	ok("the hook goes out and pulls", up["fired"] and up["steps"] > 30, up)
	ok("a solid cable is drawn, taut from hand to hook", up["cable"] and up["taut"])
	ok("the arm is held out along it", up["arm"] > 0.4, up["arm"])
	ok("the pull goes to the hook", up["nearer"] > 17.0, up["nearer"])
	ok("the pull is quick but no catapult", up["fastest"] > 9.0 and up["fastest"] <= Winch.TOP_SPEED + 0.01, up["fastest"])
	ok("the weapon is away while it pulls", up["weapon"] == "" and player.weapon == "ak", [up["weapon"], player.weapon])
	ok("it costs stamina", up["spent"] >= Winch.COST - 1.0, up["spent"])
	ok("at an edge it ends in a mantle", up["end"] == "mantle" and _tech().climbing(), up["end"])
	var top := await _settle()
	ok("and leaves them standing on the roof", absf(player.global_position.y - 10.0) < 0.1 and player.is_on_floor() and _speed() < 3.0, player.global_position)
	ok("without being thrown over it", top < 10.5, top)
	ok("the cable is put away", not _winch().cable_shown())
	ok("then it has to recharge", _winch().wait > 4.0 and _winch().wait <= Winch.RECHARGE and not _winch().fire(), _winch().wait)
	# The roof itself, seen from a lower one.
	_block(Vector3(TOWERS + 14, 3, 0), Vector3(6, 6, 6), "Perch")
	_block(Vector3(TOWERS + 14, 2, -20), Vector3(8, 4, 8), "LowRoof")
	await _place(Vector3(TOWERS + 14, 6.05, -1), Vector3.FORWARD)
	_look_at(Vector3(TOWERS + 14, 4.0, -18.5))
	var roof := await _ride()
	await _settle()
	ok("a flat roof is taken by its near edge", roof["fired"] and roof["end"] == "mantle" and absf(player.global_position.y - 4.0) < 0.1, [roof, player.global_position])
	_block(Vector3(TOWERS + 14, 4.1, -45), Vector3(8, 8.2, 8), "House")
	_block(Vector3(TOWERS + 14, 8.3, -45), Vector3(8.8, 0.2, 8.8), "HouseRoof")
	await _aim_from(Vector3(TOWERS + 14, 0.05, -25), Vector3(TOWERS + 14, 7.4, -41))
	var eaves := await _ride()
	await _settle()
	ok("a hook under the eaves still gets them onto the roof", eaves["end"] == "mantle" and absf(player.global_position.y - 8.4) < 0.1, [eaves, player.global_position])
	# The middle of a high wall, with nothing to climb: a drop.
	await _aim_from(Vector3(TOWERS, 0.05, 4), Vector3(TOWERS, 5.0, -16))
	var wall := await _ride()
	var pace := player.velocity.length()
	ok("with no edge in reach it lets go gently", wall["end"] == "drop" and pace < 4.2, [wall["end"], player.velocity])
	top = await _settle()
	ok("and comes down in place", player.is_on_floor() and player.global_position.y < 0.1 and top < 5.5 and absf(player.global_position.z + 15.5) < 1.5, player.global_position)
	# A thin pole.
	_block(Vector3(TOWERS - 14, 6, -14), Vector3(0.3, 12, 0.3), "Pole")
	await _aim_from(Vector3(TOWERS - 14, 0.05, 2), Vector3(TOWERS - 14, 7.0, -14))
	var pole := await _ride()
	top = await _settle()
	ok("a pole holds, and does not swing them past", pole["end"] == "drop" and player.is_on_floor() and player.global_position.z > -17.0 and top < 8.0, [pole, player.global_position])
	# Something between: pulled against it, not through it, and never for ever.
	var roofed := _block(Vector3(TOWERS + 30, 4, -8), Vector3(8, 0.3, 14), "Canopy")
	_block(Vector3(TOWERS + 30, 5, -20), Vector3(8, 10, 1), "BackWall")
	await _aim_from(Vector3(TOWERS + 30, 0.05, 2.0), Vector3(TOWERS + 30, 3.0, -19.5))
	var under := await _ride()
	ok("under a canopy it stays under it", under["fired"] and under["top"] < 3.85 and under["end"] in ["drop", "mantle"], under)
	roofed.free()
	# Recharging.
	await _place(Vector3(TOWERS, 0.05, 4))
	_winch().wait = 0.5
	ok("not ready during the recharge", not _winch().is_ready())
	await ticks(34)
	ok("ready again after it", _winch().is_ready() and _winch().wait == 0.0)
	player.brawl.stamina = 20.0
	_look_at(Vector3(TOWERS, 9.0, -16))
	ok("with no stamina it stays put", not _winch().fire() and _winch().status() == "Winded")


func _check_cancel() -> void:
	for how: String in ["jump", "key"]:
		await _aim_from(Vector3(TOWERS, 0.05, 4), Vector3(TOWERS, 9.0, -16))
		_tap(Winch.WINCH_KEY)
		await ticks(2)
		ok("the key fires it", _winch().active())
		for i in 60:
			await ticks(1)
			if player.velocity.length() > 9.0 and _winch().phase == Winch.Phase.PULLING:
				break
		if how == "jump":
			Input.action_press("jump")
		else:
			_tap(Winch.WINCH_KEY)
		await ticks(2)
		Input.action_release("jump")
		var left := player.velocity
		ok("%s lets go" % how, not _winch().active() and player.traversal == null and _winch().last_end == "cancel", _winch().last_end)
		ok("%s leaves no more speed than a jump" % how, left.slide(Vector3.UP).length() <= Winch.LET_GO_FLAT + 0.01 and left.y <= Winch.LET_GO_UP + 0.01, left)
		var from := player.global_position
		var top := await _settle()
		ok("%s falls back to the ground nearby" % how, player.is_on_floor() and top - from.y < 0.8 and player.global_position.distance_to(from) < 9.0, [from, player.global_position])


func _check_disabled() -> void:
	var home := Vector3(TOWERS, 0.05, 4)
	var spot := Vector3(TOWERS, 9.0, -16)
	# In a seat, as drivable_buggy.gd leaves its riders.
	await _aim_from(home, spot)
	player.set_physics_process(false)
	player.match_controls_locked = true
	for i in 3:
		await get_tree().process_frame
	_tap(Winch.WINCH_KEY)
	ok("no grapple from a seat", not _winch().can_use() and not _winch().fire() and not _winch().active() and not _winch().hud_shown())
	player.set_physics_process(true)
	player.match_controls_locked = false
	_winch().fire()
	await ticks(35)
	ok("a pull is under way", _winch().phase == Winch.Phase.PULLING)
	player.set_physics_process(false)
	await ticks(2)
	ok("taking a seat lets go", not _winch().active() and player.traversal == null)
	player.set_physics_process(true)
	# A passenger may shoot, so their own physics goes on. See passenger_combat.gd.
	await _aim_from(home, spot)
	var seat := Seat.new()
	add_child(seat)
	player.ride_vehicle = seat
	ok("no grapple for an armed passenger", player.is_physics_processing() and not _winch().can_use() and not _winch().fire())
	player.ride_vehicle = null
	seat.free()
	ok("and again once they are out", _winch().can_use())
	# Seated in the middle of a mantle, and out again somewhere else.
	await _place(Vector3(WALLS + 6, 0.05, -0.45))
	_tech().begin_climb(_tech().probe_ledge(Vector3.UP, Vector3.FORWARD))
	await ticks(6)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 0.05, 40)
	player.set_physics_process(true)
	await ticks(3)
	ok("a mantle broken off by a seat does not pull them back", not _tech().climbing() and player.global_position.distance_to(Vector3(0, 0, 40)) < 0.5, player.global_position)
	# Down.
	await _aim_from(home, spot)
	_winch().fire()
	await ticks(45)
	ok("a pull is under way again", _winch().phase == Winch.Phase.PULLING)
	player.go_down()
	await ticks(2)
	ok("going down lets go and lands them", not _winch().active() and player.traversal == null and player.global_position.y < 0.3, player.global_position)
	_winch().wait = 0.0
	_tap(Winch.WINCH_KEY)
	ok("no grapple while down", not _winch().can_use() and not _winch().fire() and not _winch().active())
	player.global_position = Vector3(WALLS + 6, 0.05, -0.45)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(12)
	ok("no mantle while down", not _tech().climbing() and player.global_position.y < 0.3, player.global_position)
	_release_keys()
	for i in 3:
		await get_tree().process_frame
	ok("its HUD is away while down", not _winch().hud_shown())
	player.revive(60.0)
	await _aim_from(home, spot)
	ok("back up, it works", _winch().can_use() and _winch().fire())
	_winch().stow()
	for lock in ["chat_controls_locked", "overlay_locked", "fortify_lock"]:
		_winch().wait = 0.0
		player.set(lock, true)
		ok("no grapple with %s" % lock, not _winch().can_use())
		player.set(lock, false)


## The open world moves everything when its origin does.
func _check_origin() -> void:
	var by := Vector3(-1024, 0, 512)
	await _place(Vector3(WALLS + 6, 0.05, -0.45))
	_tech().begin_climb(_tech().probe_ledge(Vector3.UP, Vector3.FORWARD))
	await ticks(8)
	_shift(by)
	await ticks(40)
	ok("a mantle carries on through a move of the origin", player.global_position.distance_to(by + Vector3(WALLS + 6, 1.8, -1.6)) < 0.8 and player.is_on_floor(), player.global_position - by)
	_shift(-by)
	await _aim_from(Vector3(TOWERS, 0.05, 4), Vector3(TOWERS, 9.0, -16))
	_winch().fire()
	await ticks(45)
	_shift(by)
	for i in 200:
		await ticks(1)
		if not _winch().active():
			break
	await _settle()
	ok("so does a pull", _winch().last_end == "mantle" and absf(player.global_position.y - 10.0) < 0.1, [_winch().last_end, player.global_position - by])
	_shift(-by)


func _shift(by: Vector3) -> void:
	for child in get_children():
		if child.has_method("shift_world"):
			child.shift_world(by)
		elif child is Node3D:
			child.global_position += by
		if child is CollisionObject3D:
			child.force_update_transform()


func _check_hud_and_sound() -> void:
	_winch().stow()
	_winch().wait = 3.25
	ok("the pill counts the recharge down", _winch().status() == "3.2 s" or _winch().status() == "3.3 s", _winch().status())
	_winch().wait = 0.0
	player.brawl.stamina = player.brawl.MAX_STAMINA
	ok("the pill says when it is ready, with its key", _winch().status() == "Grapple" and Winch.key_name() == "U", Winch.key_name())
	for kind in ["launch", "bite", "motor", "deny", "release", "grab", "rustle", "plant"]:
		var wave: AudioStreamWAV = Box.loop("grapple_loop") if kind == "motor" else Box.take(Winch.SOUNDS[kind] if Winch.SOUNDS.has(kind) else Parkour.SOUNDS[kind])
		var data: PackedByteArray = preload("res://tools/sound_data.gd").of(wave)
		var loudest := 0
		for i in range(0, data.size(), 2):
			loudest = maxi(loudest, absi(data.decode_s16(i)))
		ok("the %s sound is heard and does not clip" % kind, loudest > 1500 and loudest < 32000, loudest)
