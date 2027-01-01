extends Node3D
## The recon drone and the emergency parachute of the open world: their keys, the drone's battery
## and repairs, what it has tagged, and the way out of a helicopter in flight.
##
## A tap on X throws the drone up or calls it back. Holding X brings up the
## wheel with every gadget, see hud/gadget_wheel.gd. On a controller it is D-pad left while aiming.
## Each is an item in the field pack, see field_gear/field_gear.gd. A drone that is shot down comes
## back to the pack as a broken one.

const Drone := preload("res://scripts/aerial_gear/recon_drone.gd")
const Parachute := preload("res://scripts/aerial_gear/parachute_controller.gd")
const Model := preload("res://scripts/aerial_gear/recon_drone_mesh.gd")
const ReconHud := preload("res://scripts/aerial_gear/recon_drone_hud.gd")
const FriendsAir := preload("res://scripts/aerial_gear/friends_air.gd")
const GearHud := preload("res://scripts/aerial_gear/aerial_gear_hud.gd")
const Sounds := preload("res://scripts/aerial_gear/aerial_gear_audio.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Wheel := preload("res://scripts/hud/gadget_wheel.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const View := preload("res://scripts/vehicles/vehicle_camera.gd")

const DRONE_KEY := KEY_X
const TAG_KEY := KEY_F
const DRONE_PAD := JOY_BUTTON_DPAD_LEFT
const TAG_FOR := 12.0
const TAG_REACH := 220.0
const MOST_TAGS := 12
const RECHARGE := 60.0  # Seconds from empty to full.
const LEAST_CHARGE := 0.12
const REBUILD_SCRAP := 35
const BAIL_HOLD := 0.5
const BAIL_HEIGHT := 12.0
const LOOK := 0.0025
const PAD_LOOK := 2.6

var world: Node3D
var zone: Node3D
var player: CharacterBody3D
var parachute: Parachute
var drone: Drone
var friends: FriendsAir
var battery := 1.0
var chassis := Drone.HEALTH
## It was shot down and nobody has mended it. The pack remembers, so a spare one is as good as new.
var broken: bool:
	get:
		return Gear.has(world, Gear.WRECK) and not Gear.has(world, Gear.DRONE) if _has_pack() else _broken
	set(value):
		_broken = value
		if _has_pack():
			if value:
				Gear.turn_into(world, Gear.DRONE, Gear.WRECK)
			else:
				Gear.turn_into(world, Gear.WRECK, Gear.DRONE)
## {"node", "at", "kind", "title", "left", "whole"} for each thing with a mark on it.
var tags: Array[Dictionary] = []
var hud: GearHud
var recon: ReconHud

var _broken := false
var _held := -1.0
var _bail := 0.0
var _holstered := ""
var _has_controls := false  # The drone has the view and the keys, whatever becomes of it.
var _facing := Vector3.FORWARD
var _health_before := 0.0
var _alarm_left := 0.0
var _tag_pull := false
var _handset: MeshInstance3D


static func boot(host: Node3D, place: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "AerialGear"
	made.world = host
	made.zone = place
	made.player = who
	return made


func _ready() -> void:
	add_to_group(&"aerial_gear")
	process_physics_priority = -5  # Before the player reads the same keys.
	process_priority = 87  # After the body has been posed.
	Sounds.ready_all()
	parachute = Parachute.new()
	parachute.setup(self, player)
	player.add_child(parachute)
	friends = FriendsAir.new()
	friends.setup(self)
	add_child(friends)
	hud = GearHud.new()
	hud.tags = tags
	add_child(hud)
	recon = ReconHud.new()
	add_child(recon)
	_handset = Model.handset()
	_handset.visible = false
	add_child(_handset)


## The world's floating origin moved. The parachute hangs from the player and goes with them.
func shift_world(by: Vector3) -> void:
	if is_instance_valid(drone):
		drone.global_position += by
		drone.force_update_transform()
	friends.shift_world(by)
	for tag in tags:
		tag["at"] += by


## World places that need solid ground under them. The open world asks.
func solid_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if is_instance_valid(drone):
		var at: Vector3 = zone.to_local(drone.global_position)
		spots.append(Vector2(at.x, at.z))
	return spots


# The ground

## Metres down to whatever is solid, or to the land on the map where nothing solid is loaded.
func height_over_ground(at: Vector3, but: CollisionObject3D, nor: CollisionObject3D = null) -> float:
	var skip: Array[RID] = [but.get_rid()]
	if nor:
		skip.append(nor.get_rid())
	var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 600.0, 1, skip)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return at.y - (hit["position"] as Vector3).y
	return maxf(0.0, at.y - _land_at(at))


func _land_at(at: Vector3) -> float:
	var spot: Vector3 = zone.to_local(at)
	return zone.global_position.y + maxf(zone.height_at(spot.x, spot.z), WorldField.SEA)


## The lowest the drone may be here. On loaded ground the ground itself sees to that.
func least_height(at: Vector3) -> float:
	var spot: Vector3 = zone.to_local(at)
	var land: float = zone.height_at(spot.x, spot.z)
	if land >= WorldField.SEA and zone.is_solid(spot.x, spot.z):
		return -INF
	return zone.global_position.y + maxf(land, WorldField.SEA) + 0.35


# Keys

func _has_pack() -> bool:
	return is_instance_valid(world) and is_instance_valid(world.get("logistics"))


## There is one in the pack, or it is in the air.
func has_drone() -> bool:
	return is_instance_valid(drone) or Gear.has(world, Gear.DRONE)


func _chatting() -> bool:
	var chat: Variant = world.get("_world_chat")
	return is_instance_valid(chat) and chat.visible


func piloting() -> bool:
	return is_instance_valid(drone) and drone.piloted


func _gadgets_want_pad() -> bool:
	var gadgets: Variant = world.get("throwables")
	return is_instance_valid(gadgets) and gadgets.wants_pad_cycle()


func _can_use() -> bool:
	return player.is_physics_processing() and not player.dying and not player.in_match and player.health > 0.0 and not Boot.map_open \
			and not player.chat_controls_locked and not player.match_controls_locked and not player.overlay_locked \
			and not player.fortify_lock and not is_instance_valid(player.ride_vehicle)


func _can_fly() -> bool:
	return not Boot.map_open and not _chatting() \
			and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode())


# Someone who has put one of their own controls on X keeps it.
static func _is_bound(event: InputEvent) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


func _input(event: InputEvent) -> void:
	if piloting():
		if _can_fly() and _pilot_input(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == DRONE_KEY:
		if not event.pressed:
			if _held >= 0.0:
				_held = -1.0
				press_drone()
				get_viewport().set_input_as_handled()
		elif not event.echo and _can_use() and not _is_bound(event) and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			_held = 0.0
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.button_index == DRONE_PAD and event.pressed \
			and Input.is_action_pressed("weapon_aim") and _can_use() and not _gadgets_want_pad():
		press_drone()
		get_viewport().set_input_as_handled()


## True when the event was for the drone. The map, the chat and the menus still get theirs.
func _pilot_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN and is_instance_valid(player.camera_rig):
			motion = player.camera_rig._remote_pointer_motion(event)
		var turn := LOOK * float(Settings.get_value("look_sens")) / drone.magnification()
		drone.look(-motion.x * turn, -motion.y * turn * (-1.0 if bool(Settings.get_value("invert_y")) else 1.0))
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			drone.zoom_by(1.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			drone.zoom_by(-1.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			spot_and_tag()
		return true
	if event is InputEventJoypadButton and event.button_index == DRONE_PAD:
		if event.pressed:
			recall()
		return true
	if event is not InputEventKey:
		return false
	var key: int = event.physical_keycode
	if key != DRONE_KEY and key != TAG_KEY and key != KEY_ESCAPE:
		return false
	if event.pressed and not event.echo:
		if key == TAG_KEY:
			spot_and_tag()
		else:
			recall()
	return true


# The drone

## What a tap on X does.
func press_drone() -> void:
	if is_instance_valid(drone):
		if drone.piloted:
			recall()
		elif _can_use() and drone.take_over():
			_take_controls()
	elif broken:
		rebuild()
	elif not has_drone():
		hud.say(Gear.where(Gear.DRONE))
	else:
		deploy()


func deploy() -> bool:
	if is_instance_valid(drone) or broken or not has_drone() or not _can_use() or player.traversal != null or not player.is_on_floor():
		return false
	if battery < LEAST_CHARGE:
		hud.say("Drone charging  %d%%" % roundi(battery * 100.0))
		Sounds.play("miss", player.global_position, -10.0)
		return false
	var up := player.up_direction
	var ahead: Vector3 = player.cam_forward.slide(up).normalized()
	if ahead.is_zero_approx():
		ahead = (-player.global_basis.z).slide(up).normalized()
	# Never through the wall right in front.
	var chest := player.global_position + up * 1.5
	var query := PhysicsRayQueryParameters3D.create(chest, chest + ahead * 1.3, 1, [player.get_rid()])
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	var room := 0.8 if wall.is_empty() else clampf(chest.distance_to(wall["position"]) - 0.5, 0.0, 0.8)
	drone = Drone.new()
	drone.setup(self, player, battery, chassis)
	drone.came_home.connect(_pack)
	drone.wrecked.connect(_wreck)
	drone.link_lost.connect(_on_link_lost)
	add_child(drone)
	drone.toss(chest + ahead * room, ahead, player.velocity)
	Sounds.play("deploy", chest, -7.0)
	_take_controls()
	return true


## The pilot stands still with the handset. The drone finds its own way back to the pack.
func recall() -> void:
	if is_instance_valid(drone):
		drone.go_home()


func _on_link_lost(why: String) -> void:
	_give_controls_back()
	if why != "":
		hud.say("%s  -  DRONE RETURNING" % why)


func _pack() -> void:
	_give_controls_back()
	battery = drone.battery
	chassis = drone.health
	Sounds.play("stow", player.global_position + player.up_direction, -9.0)
	_clear_drone()


## In scrap.
static func rebuild_cost() -> int:
	return roundi(REBUILD_SCRAP * SkillTrees.modifier("drone_mend_mult"))


func _wreck() -> void:
	_give_controls_back()
	battery = drone.battery
	broken = true
	chassis = Drone.HEALTH  # Of the next one up: this one mended, or another that was found.
	Sounds.play("wreck", drone.global_position, -3.0, 80.0)
	for i in 3:
		FX.burst(world, drone.global_position, Vector3.UP.rotated(Vector3.RIGHT, i - 1.0), "metal")
	hud.say("DRONE DESTROYED  -  %s Rebuild for %d Scrap" % [Controller.either("[X]", "[Hold Left]"), rebuild_cost()] if broken else "DRONE DESTROYED")
	_clear_drone()


func _clear_drone() -> void:
	WorldStimuli.silence(drone)
	drone.gone = true  # It may have one more step to go, and must not come home twice.
	drone.queue_free()
	drone = null


## A new frame out of Scrap. A world without a purse builds it for nothing.
func rebuild() -> bool:
	if not broken:
		return false
	var purse: Variant = world.get("trading")
	if is_instance_valid(purse) and purse.has_method("spend_scrap") and not purse.spend_scrap(rebuild_cost()):
		hud.say("Rebuild needs %d Scrap" % rebuild_cost())
		Sounds.play("miss", player.global_position, -10.0)
		return false
	broken = false
	chassis = Drone.HEALTH
	hud.say("Drone rebuilt")
	Sounds.play("deploy", player.global_position, -9.0)
	return true


# The player's body is left where it is, as in a vehicle's seat, but it still falls and is hurt.
func _take_controls() -> void:
	drone.piloted = true
	_has_controls = true
	_health_before = player.health
	_alarm_left = 0.0
	_tag_pull = true
	_holstered = player.weapon
	player._set_weapon("")
	player._clear_control_latches()
	player.chat_controls_locked = true
	_facing = player.cam_forward
	var before := get_viewport().get_camera_3d()
	if before:
		drone.camera.cull_mask = before.cull_mask | 1 << (player.camera_rig.LOCAL_AVATAR_OCCLUDED_LAYER - 1)
		drone.camera.far = before.far
		drone.camera.environment = before.environment
		drone.camera.attributes = before.attributes
	var rig: Node3D = player.camera_rig
	rig.set_process(false)
	rig.set_physics_process(false)
	rig.visible = false
	player.humanoid.visible = true
	drone.camera.make_current()
	recon.begin(drone)
	_handset.visible = true


func _give_controls_back() -> void:
	if not _has_controls:
		return
	_has_controls = false
	if is_instance_valid(drone):
		drone.piloted = false
		drone.camera.current = false
	recon.end()
	_handset.visible = false
	player.chat_controls_locked = _chatting()
	# The press that called it back must not also jump, crouch or fire.
	player._resume_from_modal = true
	if _holstered != "" and player.weapon == "":
		player._set_weapon(_holstered)
	_holstered = ""
	View.hand_back(player, _facing)


# Every physics step

func _physics_process(delta: float) -> void:
	if _held >= 0.0:
		_held += delta
		if _held >= Wheel.HOLD:
			_held = -1.0
			var wheel := Wheel.of(world)
			if wheel and _can_use():
				wheel.open(DRONE_KEY)
	if not is_instance_valid(drone):
		_give_controls_back()  # Freed by something else in the middle of a flight.
		battery = minf(1.0, battery + delta / RECHARGE)
	elif not Gear.has(world, Gear.DRONE):
		if drone.piloted:
			recall()
		_clear_drone()  # Put away or lost while it was up: it is where its item is.
	elif drone.piloted:
		_fly(delta)
	_tick_tags(delta)
	_tick_bail(delta)


func _fly(delta: float) -> void:
	player.chat_controls_locked = true  # A chat that closes would let go of it.
	if player.dying or not player.is_physics_processing():
		recall()
		return
	if player.health < _health_before - 0.01:
		_alarm_left = 2.5
	_health_before = player.health
	_alarm_left -= delta
	recon.alarm = "YOU ARE UNDER ATTACK" if _alarm_left > 0.0 else ""
	recon.with_pad = Controller.in_hand()
	if not _can_fly():
		drone.want = Vector3.ZERO
		drone.peeking = false
		return
	var stick := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var down := maxf(Input.get_action_strength("crouch"), float(Input.is_physical_key_pressed(KEY_CTRL)))
	drone.want = Vector3(stick.x, Input.get_action_strength("jump") - down, stick.y)
	drone.peeking = Input.is_action_pressed("weapon_aim")
	var look: Vector2 = player.camera_rig._read_look_stick()
	if look.length() > float(Settings.get_value("pad_deadzone_min")):
		var turn := PAD_LOOK * delta / drone.magnification()
		drone.look(-look.x * turn * float(Settings.get_value("pad_horizontal")), \
				-look.y * turn * float(Settings.get_value("pad_vertical")) * (-1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0))
	# The mouse has its own event. This is the trigger.
	var pull := false
	for pad in Input.get_connected_joypads():
		pull = pull or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.5
	if pull and not _tag_pull:
		spot_and_tag()
	_tag_pull = pull


# Spot and tag

## Marks what the middle of the picture is on. Returns its tag, or {}.
func spot_and_tag() -> Dictionary:
	if not is_instance_valid(drone):
		return {}
	var found := look_at_target()
	if found.is_empty():
		Sounds.play("miss", drone.global_position, -14.0)
		return {}
	for tag in tags:
		if tag["node"] == found["node"]:
			tag["left"] = TAG_FOR
			Sounds.play("tag", drone.global_position, -12.0)
			return tag
	if tags.size() >= MOST_TAGS:
		tags.pop_front()
	found["left"] = TAG_FOR
	found["whole"] = TAG_FOR
	tags.append(found)
	Sounds.play("tag", drone.global_position, -12.0)
	hud.say("%s tagged" % found["title"])
	return found


## Zombies run by someone else's game and closed crates have nothing for a ray to hit, so ask how
## near the line of sight passes, and then whether a wall is in between.
func look_at_target() -> Dictionary:
	var from := drone.camera.global_position
	var ahead := drone.view_dir()
	var best := {}
	var best_off := INF
	for row in _candidates():
		var at: Vector3 = row["at"]
		var along := (at - from).dot(ahead)
		if along < 1.0 or along > TAG_REACH:
			continue
		var miss := (from + ahead * along).distance_to(at)
		# A little help from afar, as a pixel is wider there.
		var wide: float = row["wide"] + along * 0.012 / drone.magnification()
		if miss > wide or miss / wide >= best_off or not _sees(from, at, row["node"]):
			continue
		best_off = miss / wide
		best = row
	return best


func _sees(from: Vector3, at: Vector3, node: Node3D) -> bool:
	var skip: Array[RID] = [drone.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(from, at, 1)
	for attempt in 4:
		query.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(at) < 0.7:
			return true
		var on := hit["collider"] as Node
		if on == null or on != node and not node.is_ancestor_of(on) and not on.is_in_group("glass_panes"):
			return false
		skip.append(hit["rid"])
	return false


func _candidates() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for body: Node in get_tree().get_nodes_in_group("zombies"):
		if body is Node3D and body.get("dead") != true:
			var human := body.is_in_group("raiders")
			_offer(rows, body, "raider" if human else "zombie", "Raider" if human else "Infected", 1.0)
	for body: Node in get_tree().get_nodes_in_group("vehicles"):
		_offer(rows, body, "vehicle", "Vehicle", 2.2)
	for body: Node in get_tree().get_nodes_in_group("aircraft"):
		_offer(rows, body, "vehicle", "Helicopter", 3.0)
	for body: Node in get_tree().get_nodes_in_group("loot"):
		if body.get("is_open") != true:
			_offer(rows, body, "loot", "Loot", 0.9)
	return rows


func _offer(rows: Array[Dictionary], body: Node, kind: String, title: String, wide: float) -> void:
	if body is Node3D and (body as Node3D).is_visible_in_tree() and body.global_position.distance_to(drone.global_position) < TAG_REACH:
		rows.append({"node": body, "at": _middle_of(body, kind), "kind": kind, "title": title, "wide": wide})


static func _middle_of(body: Node3D, kind: String) -> Vector3:
	if body.has_method("aim_center"):
		return body.aim_center()
	return body.global_position + Vector3.UP * ({"vehicle": 0.9, "loot": 0.3}.get(kind, 1.1) as float)


func _tick_tags(delta: float) -> void:
	for i in range(tags.size() - 1, -1, -1):
		var tag := tags[i]
		tag["left"] -= delta
		var node: Variant = tag["node"]
		if tag["left"] <= 0.0 or not is_instance_valid(node) or node.is_queued_for_deletion() or not node.is_inside_tree() \
				or node.get("dead") == true or tag["kind"] == "loot" and node.get("is_open") == true:
			tags.remove_at(i)
			continue
		tag["at"] = _middle_of(node, tag["kind"])


# Out of a helicopter

## The helicopter to jump from: in the air, too high to step out of, and nobody is on its rope.
func _bail_from() -> Node3D:
	var fleet: Variant = world.get("aircraft")
	if not is_instance_valid(fleet) or player.dying or player.chat_controls_locked or Boot.map_open:
		return null
	var craft: Node3D = fleet.flown()
	if craft == null or craft.altitude < BAIL_HEIGHT or craft.can_leave() or craft.rope and (craft.rope.deployed or craft.rope.riding(player)):
		return null
	return craft


func _tick_bail(delta: float) -> void:
	var craft := _bail_from()
	if craft == null or not Input.is_action_pressed("interact"):
		_bail = 0.0
		return
	_bail += delta
	if _bail >= BAIL_HOLD:
		_bail = 0.0
		bail_out(craft)


func bail_out(craft: Node3D) -> bool:
	var push: Vector3 = craft.velocity
	var side: Vector3 = craft.global_basis.x.slide(Vector3.UP).normalized()
	if not craft.leave_seat(player):
		return false
	player.global_position = craft.global_position + side * 2.6 + Vector3.DOWN * 1.4
	player.velocity = push.limit_length(16.0) + side * 2.0 + Vector3.DOWN * 2.0
	player.ride_safe_land = false
	player.reset_physics_interpolation()
	return true


# What is on the screen

func _process(_delta: float) -> void:
	var words := parachute.prompt()
	if words == "" and parachute.is_open:
		words = parachute.hint()
	if words == "" and _bail_from():
		words = ("Hold [%s] Bail Out" if Gear.has(world, Gear.CHUTE) else "Hold [%s] Bail Out Without a Parachute") % world._key_name()
	hud.prompt = words
	hud.pill = _pill_text()
	hud.pill_stays = is_instance_valid(drone)
	hud.pill_news = "broken" if broken else ("ready" if battery >= LEAST_CHARGE else "flat")
	hud.pill_tint = Color("FF4B3E") if broken else (Color("7BD66B") if battery >= LEAST_CHARGE else GearHud.MUTED)
	if piloting():
		recon.over_target = not look_at_target().is_empty()
		_hold_handset()


func _pill_text() -> String:
	if piloting() or not player.is_physics_processing() or player.dying or player.in_match or player.match_controls_locked:
		return ""
	if not has_drone() and not broken:
		return ""
	var key := Controller.either("[X]", "[Hold Left]")  # On a controller it is on the gadget wheel.
	if is_instance_valid(drone):
		return "%s Drone returning" % key
	if broken:
		return "%s Rebuild Drone  %d Scrap" % [key, rebuild_cost()]
	return "%s Drone %d%%%s" % [key, roundi(battery * 100.0), Controller.either("   Hold: Gadgets", "")]


func _hold_handset() -> void:
	var up := player.up_direction
	var human: Node3D = player.humanoid
	var base := player.global_basis.orthonormalized()
	var at := player.global_position + up * 1.10 - base.z * 0.34
	_handset.global_transform = Transform3D(base * Basis(Vector3.RIGHT, 0.35), at)
	if human.has_method("_reach_arm") and human.get("_dst"):
		for side: float in [-1.0, 1.0]:
			var letter := "l" if side < 0.0 else "r"
			human._reach_arm("upperarm_" + letter, "lowerarm_" + letter, "hand_" + letter, at + base.x * side * 0.13 + base.z * 0.05, at + base.x * side * 0.5 - up * 0.5 + base.z * 0.4)
