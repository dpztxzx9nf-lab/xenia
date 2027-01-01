extends "res://tools/qa_open_world.gd"
## Leaning, plank barricades, steel reinforcements, breaching charges, rappelling and CCTV, in the
## real open world with real keys, shots and prompts.
## godot --headless --path godot res://tools/qa_siege_tactics.tscn -- --no-signin [--part=friends]

const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Rappel := preload("res://scripts/siege_tactics/rappel_controller.gd")
const Cam := preload("res://scripts/siege_tactics/security_camera.gd")

const DOOR_X := 1.15  # The doorway in the inside wall, see multi_story_building.gd.
const WALL_X := 3.6
const WALL_Z := 0.15

var siege: Node3D
var house: Building
## Not called `player`, or the career page would take this scene for the game and open on C.
var me: CharacterBody3D
var rig: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	# Three times as fast, in the same steps of a sixtieth.
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	seed(29)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["siege_kit"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	me = p.player
	rig = me.camera_rig
	siege = p.get_node_or_null("SiegeTactics")
	ok("the world has its siege tactics", siege != null)
	if siege == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	house = p.get_node("PoiInteriors").buildings[0]
	p.trading.scrap = 400
	me.equip_weapon("m4")
	rig.set_first_person(true)
	if not "--part=friends" in OS.get_cmdline_user_args():
		await _check_lean()
		await _check_planks()
		await _check_steel()
		await _check_breach()
		await _check_rappel()
		await _check_cctv()
		await _check_shift()
	await _check_friends()
	await _check_friends_rope()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Wolves and wandering infected find the player here now and then, and a dead one presses no key.
func _physics_process(_delta: float) -> void:
	if is_instance_valid(me) and not me.dying:
		if me.health < 60.0:
			print("somebody hurt the player: %.0f left, infected near %s, last hit by %s" % [me.health, p._zombies.values().filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.is_physics_processing() and one.global_position.distance_to(me.global_position) < 20.0).size(), p.survival.bleeding])
		me.health = maxf(me.health, 100.0)


# Hands

func stand(local: Vector3) -> void:
	put(p.zone.to_local(house.to_global(local)))
	await ticks(6)


func look_at_spot(spot: Vector3) -> void:
	for i in 3:
		var way: Vector3 = spot - rig._eye_point()
		face(way.slide(Vector3.UP))
		rig.pitch = asin(clampf(way.normalized().y, -1.0, 1.0))
		await ticks(3)
		await get_tree().process_frame


func look_local(local: Vector3) -> void:
	await look_at_spot(house.to_global(local))


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	await get_tree().process_frame
	key(code, false)
	await ticks(2)


## One round from the gun in hand, the way the trigger does it.
func shoot(spot: Vector3) -> void:
	rig.clear_recoil()
	await look_at_spot(spot)
	me.resupply_match_ammo()
	var before: int = me.shots_fired
	Input.action_press("attack")
	for i in 40:
		await get_tree().physics_frame
		if me.shots_fired > before:
			break
	Input.action_release("attack")
	await ticks(8)
	if me.shots_fired == before:
		ok("the gun fires", false)


func sees(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, [me.get_rid()])
	return me.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func dummy(id: int, local: Vector3) -> CharacterBody3D:
	var zombie: CharacterBody3D = p._make_zombie(id, house.to_global(local), false, 0, false, 0)
	zombie.set_physics_process(false)
	return zombie


func retire(zombie: Node) -> void:
	if is_instance_valid(zombie):
		p._zombies.erase(p._zombies.find_key(zombie))
		p._retire(zombie)


func build(piece: String) -> Node3D:
	siege.take_out(piece)
	await ticks(3)
	await get_tree().process_frame
	await get_tree().process_frame
	var plan: Dictionary = siege._plan
	if not plan.get("ok", false):
		print("     no place: ", plan.get("why"))
	var made: Node3D = siege.place()
	siege.take_out("")
	await ticks(2)
	return made


# 1

func _check_lean() -> void:
	var lean: Node = siege.lean
	# In the middle of the open floor: from both sides of the room the walls are far off.
	await stand(Vector3(0.6, 0.25, 2.3))
	await look_local(Vector3(0.6, 1.7, -3.0))
	var shoulder: bool = Boot.camera_left_shoulder
	key(KEY_Q, true)
	await ticks(10)
	ok("Q without aiming does not lean", lean.amount == 0.0 and rig.lean_offset == Vector3.ZERO)
	key(KEY_Q, false)
	await ticks(2)
	ok("Q without aiming still swaps shoulders", Boot.camera_left_shoulder != shoulder or not rig._gameplay_pointer_captured(), Boot.camera_left_shoulder)
	shoulder = Boot.camera_left_shoulder
	Input.action_press("weapon_aim")
	await ticks(75)  # Until the view has settled, or the first lean is measured against a moving eye.
	var eye: Vector3 = rig.camera.global_position
	var right: Vector3 = me.cam_forward.cross(Vector3.UP).normalized()
	var level: Vector3 = rig.camera.global_basis.x
	for row: Array in [[KEY_Q, -1.0, "left"], [KEY_E, 1.0, "right"]]:
		key(row[0], true)
		await ticks(3)
		var early: float = absf((rig.camera.global_position - eye).dot(right))
		await ticks(45)
		var out: float = (rig.camera.global_position - eye).dot(right)
		# Seen from behind, a lean to the right turns the view clockwise.
		var roll: float = rad_to_deg(asin(clampf(-rig.camera.global_basis.x.y, -1.0, 1.0)))
		ok("aiming, the key leans %s" % row[2], out * row[1] > 0.30 and out * row[1] < 0.37, "%.3f m" % out)
		ok("it eases %s rather than jumping" % row[2], early > 0.01 and early < 0.25, "%.3f m" % early)
		ok("the view rolls 8 to 10 degrees %s" % row[2], roll * row[1] >= 8.0 and roll * row[1] <= 10.0, "%.2f" % roll)
		var gun: Node3D = rig._view_preview
		await get_tree().process_frame
		ok("the gun cants the same way", gun != null and gun.rotation.z * row[1] < -0.04, gun.rotation.z if gun else 0.0)
		ok("a shot starts from the leaned eye", (me._aim()["from"] as Vector3).distance_to(rig.camera.global_position) < 0.1)
		key(row[0], false)
		await ticks(50)
		ok("letting go comes back to the middle", rig.lean_offset == Vector3.ZERO and rig.camera.global_position.distance_to(eye) < 0.02 and rig.camera.global_basis.x.angle_to(level) < 0.01, "%s, %.3f m off, turned %.3f" % [rig.lean_offset, rig.camera.global_position.distance_to(eye), rig.camera.global_basis.x.angle_to(level)])
	ok("the shoulder has not been swapped", Boot.camera_left_shoulder == shoulder)
	# With the body against the wall on the right.
	await stand(Vector3(Building.WIDE * 0.5 - 0.46, 0.25, 1.3))
	await look_local(Vector3(Building.WIDE * 0.5 - 0.46, 1.6, -9.0))
	await ticks(20)
	key(KEY_E, true)
	await ticks(45)
	var spot := house.to_local(rig.camera.global_position)
	var inner := Building.WIDE * 0.5 - Building.WALL * 0.5
	ok("a wall stops the lean short of it", spot.x < inner - 0.1 and rig.lean_offset.length() < 0.3, "%.3f of %.3f" % [spot.x, inner])
	rig.set_first_person(false)
	await ticks(40)
	spot = house.to_local(rig.camera.global_position)
	ok("nor does the shoulder camera go through", spot.x < inner - 0.05, "%.3f" % spot.x)
	key(KEY_E, false)
	await ticks(40)
	rig.set_first_person(true)
	# Held on after the sights come down, and then run.
	await stand(Vector3(0.6, 0.25, 3.4))
	await look_local(Vector3(DOOR_X, 1.6, 0.0))
	key(KEY_Q, true)
	await ticks(20)
	Input.action_release("weapon_aim")
	await ticks(20)
	ok("a held lean outlasts the sights", lean.amount < -0.8, lean.amount)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var ran := false
	for i in 24:
		await get_tree().physics_frame
		ran = ran or me.net_sprinting
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok("a sprint ends the lean, with the key still down", ran and absf(lean.amount) < 0.15, [ran, lean.amount])
	await ticks(30)
	ok("and it is gone cleanly", rig.lean_offset == Vector3.ZERO and rig.lean_roll == 0.0 and me.humanoid.rotation.z == 0.0)
	key(KEY_Q, false)
	# E is for doors again.
	var door: Node3D = house.doors[0]
	await stand(Vector3(0, 0.25, 3.4))
	await look_local(Vector3(0, 1.2, 4.4))
	await ticks(4)
	Input.action_press("weapon_aim")
	await ticks(20)
	await tap(KEY_E)
	ok("aiming at a door, E leans and leaves it shut", door.state == door.State.SHUT)
	Input.action_release("weapon_aim")
	await ticks(20)
	await tap(KEY_E)
	ok("without aiming, E opens it", door.state == door.State.OPEN)
	door.close()
	await ticks(40)


# 2

func _check_planks() -> void:
	var wd: Node = p.get_node_or_null("WorldDestruction")
	if wd and wd.has_method("try_breach_at"):
		wd.try_breach_at(house.to_global(Vector3(DOOR_X, 1.0, WALL_Z)), 1.6, 200.0)
	await stand(Vector3(DOOR_X, 0.25, 2.3))
	await look_local(Vector3(DOOR_X + 0.1, 1.2, WALL_Z))
	var purse: int = p.trading.scrap
	await tap(KEY_L)
	ok("L takes out the siege kit", siege.kit == "planks" and me.fortify_lock, siege.kit)
	var wall: Node3D = await build("planks")
	ok("planks go up across a doorway", wall != null)
	if wall == null:
		return
	ok("and cost Scrap", p.trading.scrap == purse - 4, p.trading.scrap)
	ok("they fit it", wall.size.x > 1.0 and wall.size.x < 1.3 and wall.size.y > 1.85 and wall.size.y < 2.2 and absf(house.to_local(wall.global_position).x - DOOR_X) < 0.06, [wall.size, house.to_local(wall.global_position)])
	ok("there are five, each solid by itself", wall.planks.size() == 5 and wall.planks.all(func(plank: StaticBody3D) -> bool: return plank.collision_layer == 1))
	var ahead := -wall.global_basis.z
	var middle: Vector3 = wall.planks[2].global_position
	ok("nothing is seen through a whole plank", not sees(middle - ahead * 0.6, middle + ahead * 0.6))
	Input.action_press("move_forward")
	await ticks(60)
	Input.action_release("move_forward")
	ok("nobody walks through it", house.to_local(me.global_position).z > WALL_Z + 0.3, house.to_local(me.global_position))
	await stand(Vector3(DOOR_X, 0.25, 2.3))
	WorldStimuli.reset()
	await shoot(middle)
	ok("a bullet breaks the plank it hits", wall.planks[2].broken and wall.broken_count() == 1, wall.broken_count())
	ok("that opens a line of sight there", sees(middle - ahead * 0.6, middle + ahead * 0.6))
	ok("and only there", not sees(wall.planks[3].global_position - ahead * 0.6, wall.planks[3].global_position + ahead * 0.6))
	ok("its mesh and its collider are gone", wall.planks[2].find_children("*", "MeshInstance3D", true, false).is_empty() and wall.planks[2].find_children("*", "CollisionShape3D", true, false).is_empty())
	ok("splintering is heard", WorldStimuli.signature(middle, 4.0)["noise"] > 15.0)
	# A zombie on the far side can be shot through the hole.
	var zombie := dummy(9101, Vector3(DOOR_X, 0.17, -1.0))
	await ticks(3)
	var hp: float = zombie.health
	Input.action_press("weapon_aim")
	await ticks(12)
	await shoot(middle)
	Input.action_release("weapon_aim")
	await ticks(6)
	ok("a shot goes through the gap and hits", not is_instance_valid(zombie) or zombie.dead or zombie.health < hp, zombie.health if is_instance_valid(zombie) else 0)
	retire(zombie)
	# A blow at arm's length.
	var before: int = wall.broken_count()
	await stand(Vector3(DOOR_X, 0.25, 1.3))
	me._set_weapon("")
	await look_at_spot(wall.planks[3].global_position)
	me.try_attack()
	await ticks(10)
	ok("a punch breaks a plank as well", wall.broken_count() == before + 1 and is_instance_valid(wall) and not wall.gone, wall.broken_count())
	me.equip_weapon("m4")
	await stand(Vector3(DOOR_X, 0.25, 2.3))
	await ticks(20)
	await shoot(wall.planks[0].global_position)
	ok("the third brings all of it down", not is_instance_valid(wall) or wall.gone)
	await ticks(4)
	ok("nothing is left in the way", siege.barricades.is_empty() and sees(middle - ahead * 0.6, middle + ahead * 0.6))
	await look_local(Vector3(DOOR_X, 1.2, -3.0))
	Input.action_press("move_forward")
	await ticks(60)
	Input.action_release("move_forward")
	ok("and the doorway can be walked through", house.to_local(me.global_position).z < WALL_Z - 0.4, house.to_local(me.global_position))
	# A window takes planks too, and a zombie beats them in.
	await stand(Vector3(2.825, 0.25, 2.6))
	await look_local(Vector3(2.825, 1.5, 4.4))
	var over: Node3D = await build("planks")
	ok("planks go up across a window", over != null and over.size.y < 1.5, over.size if over else null)
	if over:
		for i in 12:
			if is_instance_valid(over) and not over.gone:
				over.hurt(12.0, Vector3.FORWARD)
		ok("a zombie's blows bring them down", not is_instance_valid(over) or over.gone)


func _check_steel() -> void:
	await stand(Vector3(WALL_X, FLOOR_Y, 2.0))
	await look_local(Vector3(WALL_X, 1.4, WALL_Z))
	var purse: int = p.trading.scrap
	var panel: Node3D = await build("steel")
	ok("steel goes up on an inside wall for Scrap", panel != null and p.trading.scrap == purse - 10, p.trading.scrap)
	if panel == null:
		return
	ok("not twice on the same place", siege.plan("steel").get("ok", false) == false)
	await shoot(panel.aim_center())
	await shoot(panel.aim_center() + Vector3.UP * 0.3)
	ok("gunfire leaves it standing", is_instance_valid(panel) and panel.collision_layer == 1 and siege.reinforcements.size() == 1)
	var beyond := dummy(9102, Vector3(WALL_X, 0.17, -1.2))
	await ticks(2)
	await look_at_spot(panel.aim_center())
	var hp: float = beyond.health
	var charge: Node3D = await build("charge")
	ok("a charge can be stuck on it", charge != null)
	siege.detonate()
	await ticks(12)
	ok("a charge does not get through", siege.last_blast == "held" and is_instance_valid(panel) and panel.collision_layer == 1)
	ok("nor hurts who is behind it", is_instance_valid(beyond) and beyond.health == hp)
	ok("the wall still stands", not sees(house.to_global(Vector3(WALL_X, 1.4, -0.6)), house.to_global(Vector3(WALL_X, 1.4, 0.0 + WALL_Z))))
	# From the bare side of the same wall.
	await stand(Vector3(WALL_X - 0.2, FLOOR_Y, -1.9))
	retire(beyond)
	await ticks(2)
	await look_local(Vector3(WALL_X - 0.2, 1.4, WALL_Z))
	siege.last_blast = ""
	await build("charge")
	siege.detonate()
	await ticks(12)
	ok("nor from the bare side", siege.last_blast == "held" and is_instance_valid(panel), siege.last_blast)
	siege.take_down(panel)
	await ticks(3)
	ok("whoever put it up can unbolt it", siege.reinforcements.is_empty())


const FLOOR_Y := 0.25


# 3

func _check_breach() -> void:
	# Through planks.
	await stand(Vector3(DOOR_X, FLOOR_Y, 2.3))
	await look_local(Vector3(DOOR_X, 1.3, WALL_Z))
	var wall: Node3D = await build("planks")
	var zombie := dummy(9103, Vector3(DOOR_X, 0.17, -1.4))
	var aside := dummy(9104, Vector3(DOOR_X, 0.17, 3.6))
	await ticks(2)
	siege.take_out("charge")
	await ticks(4)
	await get_tree().process_frame
	await get_tree().process_frame
	await look_for("Plant Breaching Charge")
	ok("the key offers to plant it", siege.offered().contains("Plant Breaching Charge"), siege.offered())
	await tap(KEY_E)
	siege.take_out("")
	ok("E plants a charge on the barricade", siege.charges.size() == 1 and siege.charges[0].target == wall, siege.charges.size())
	if siege.charges.is_empty():
		return
	var charge: Node3D = siege.charges[0]
	var tints: Dictionary = {}
	for i in 80:
		await get_tree().physics_frame
		var coat: StandardMaterial3D = charge.led.material_override
		tints[coat.emission.to_html(false)] = coat.emission_energy_multiplier
	ok("its lamp blinks green and amber, and blooms", tints.size() == 2 and tints.values().all(func(power: float) -> bool: return power > 1.2), tints)
	WorldStimuli.reset()
	var hp: float = zombie.health
	var hp_aside: float = aside.health
	var at: Vector3 = charge.global_position
	var before := "armed %d, busy %s, dying %s, health %.0f, map %s" % [siege.armed(), siege._busy(), me.dying, me.health, Boot.map_open]
	await tap(KEY_J)
	await ticks(12)
	var trace := WorldStimuli.signature(at, 3.0)
	ok("J sets it off, and it is heard and seen from afar", trace["noise"] > 100.0 and trace["light"] > 20.0, [trace, before])
	ok("the barricade is gone", siege.last_blast == "open" and siege.barricades.is_empty() and siege.charges.is_empty())
	ok("whoever stood behind it is hurt", not is_instance_valid(zombie) or zombie.dead or zombie.health < hp)
	ok("and nobody on the near side", is_instance_valid(aside) and aside.health == hp_aside)
	retire(zombie)
	retire(aside)
	# Through the wall itself.
	await stand(Vector3(WALL_X, FLOOR_Y, 2.0))
	await look_local(Vector3(WALL_X, 1.3, WALL_Z))
	var from := house.to_global(Vector3(WALL_X, 1.3, 0.9))
	var to := house.to_global(Vector3(WALL_X, 1.3, -0.6))
	ok("the thin wall is whole", not sees(from, to))
	zombie = dummy(9105, Vector3(WALL_X, 0.17, -1.0))
	await ticks(2)
	hp = zombie.health
	charge = await build("charge")
	ok("a charge sticks to a thin wall", charge != null)
	siege.detonate()
	await ticks(12)
	ok("and blows a hole in it", siege.last_blast == "open" and sees(from, to))
	ok("into who was behind", not is_instance_valid(zombie) or zombie.dead or zombie.health < hp)
	retire(zombie)
	ok("what is over the hole stays up", not sees(house.to_global(Vector3(WALL_X, 2.8, 0.9)), house.to_global(Vector3(WALL_X, 2.8, -0.6))))
	Input.action_press("move_forward")
	await ticks(55)
	Input.action_release("move_forward")
	ok("a player walks through it", house.to_local(me.global_position).z < WALL_Z - 0.4, house.to_local(me.global_position))
	await stand(Vector3(0, FLOOR_Y, 3.2))
	await look_local(Vector3(0.0, 1.5, Building.DEEP))
	ok("an outside wall cannot be chosen", not siege._plan_charge(house.to_global(Vector3(-1.4, 1.5, 3.4)), house.global_basis.z).get("ok", false))


# 4

func _check_rappel() -> void:
	var ropes: Node3D = siege.rappel
	ok("every building has its anchors", ropes.anchors.size() == p.get_node("PoiInteriors").buildings.size() * 4, ropes.anchors.size())
	var roof := Rappel.roof_spot(ropes.anchors[1])
	await stand(roof + Vector3.UP * 0.1)
	await ticks(8)
	await look_local(roof + Vector3(0, 1.5, 6))
	await get_tree().process_frame
	await look_for("Rappel")
	ok("the roof edge offers the rope", siege.offered().contains("Rappel"), siege.offered())
	me.resupply_match_ammo()
	await tap(KEY_R)
	ok("R hooks on", ropes.holds(me) and me.traversal == ropes)
	if not ropes.holds(me):
		return
	await ticks(70)
	var here := house.to_local(me.global_position)
	ok("over the edge, on the outside of the wall", here.z > Building.DEEP * 0.5 + 0.4 and here.y > 5.0, here)
	await get_tree().process_frame
	await get_tree().process_frame
	var top := house.to_global(Rappel.tip_of(ropes.anchors[1]))
	var end: Vector3 = ropes.rope.global_transform * Vector3(0, 0.5, 0)
	var low: Vector3 = ropes.rope.global_transform * Vector3(0, -0.5, 0)
	ok("the rope is seen, taut from the bracket to the hands", ropes.rope.visible and minf(end.distance_to(top), low.distance_to(top)) < 0.05 and maxf(low.distance_to(me.global_position), 0.0) < 2.0, [end.distance_to(top), low.distance_to(me.global_position)])
	ok("and hangs on down to the ground", ropes.tail.visible)
	Input.action_press("move_back")
	var worst := 0.0
	var was := here.y
	while here.y > 4.2 and worst < 1.0:
		await get_tree().physics_frame
		here = house.to_local(me.global_position)
		worst = maxf(worst, absf(here.y - was))
		was = here.y
	Input.action_release("move_back")
	await ticks(3)
	ok("it goes down smoothly along the wall", worst < 0.12 and absf(here.z - Building.DEEP * 0.5 - Rappel.STAND_OFF) < 0.05, [worst, here])
	var held := house.to_local(me.global_position).y
	await ticks(30)
	ok("and stays where it is let", absf(house.to_local(me.global_position).y - held) < 0.02)
	# In at the window beside it.
	ok("a whole window is to be kicked in", siege.offered().contains("Kick Window In"), siege.offered())
	await tap(KEY_E)
	var pane: Node3D = ropes.window()
	ok("E breaks it", pane != null and pane.broken)
	await get_tree().process_frame
	await get_tree().process_frame
	ok("then it can be climbed through", siege.offered().contains("Climb Through"), siege.offered())
	await tap(KEY_E)
	await ticks(75)
	here = house.to_local(me.global_position)
	ok("and lets go inside, on the upper floor", me.traversal == null and here.z < Building.DEEP * 0.5 - 0.5 and absf(here.y - Building.STOREY - Building.FLOOR) < 0.15 and me.is_on_floor(), here)
	ok("the gun is back in hand and the rope is gone", me.weapon == "m4" and not ropes.rope.visible, me.weapon)
	# Up from the ground.
	await stand(Vector3(3.2, 0.3, Building.DEEP * 0.5 + 0.9))
	await look_local(Vector3(3.2, 2.0, 0))
	await get_tree().process_frame
	ok("the foot of the wall offers it too", siege.offered().contains("Climb the Rope"), siege.offered())
	await tap(KEY_E)
	Input.action_press("move_forward")
	for i in 420:
		await get_tree().physics_frame
		if me.traversal == null:
			break
	Input.action_release("move_forward")
	await ticks(20)
	here = house.to_local(me.global_position)
	ok("all the way up is over the parapet onto the roof", ropes.last_end == ropes.End.ROOF and absf(here.y - Rappel.roof_y()) < 0.15 and here.z < Building.DEEP * 0.5 - 0.4 and me.is_on_floor(), here)
	# And down to the ground.
	await turn_to(house.to_global(Rappel.tip_of({"x": roof.x, "side": 1.0})))
	await tap(KEY_E)
	Input.action_press("move_back")
	for i in 420:
		await get_tree().physics_frame
		if me.traversal == null:
			break
	Input.action_release("move_back")
	await ticks(20)
	here = house.to_local(me.global_position)
	ok("all the way down is the ground", ropes.last_end == ropes.End.GROUND and here.y < 0.6 and me.is_on_floor(), here)


# 5

func _check_cctv() -> void:
	await stand(Vector3(-2.4, FLOOR_Y, 2.4))
	await tap(KEY_C)
	ok("no camera, no pad", not siege.viewer.is_open())
	Career.ensure_overlay()
	await look_local(Vector3(-5.0, 2.4, 2.4))
	var purse: int = p.trading.scrap
	var first: Cam = await build("camera")
	ok("a camera goes on a wall for Scrap", first != null and p.trading.scrap == purse - 8, p.trading.scrap)
	await look_local(Vector3(-2.6, 3.2, 1.7))
	var second: Cam = await build("camera")
	ok("and one on the ceiling", second != null and second.on_ceiling)
	if first == null or second == null:
		return
	ok("its lamp is dark while nobody watches", first.led_glow() == 0.0 and second.led_glow() == 0.0)
	await tap(KEY_C)
	var viewer: CanvasLayer = siege.viewer
	ok("C holds up the pad", viewer.is_open() and me.overlay_locked)
	await ticks(3)
	await get_tree().process_frame
	ok("it shows the first camera, live", viewer.current() == first and viewer.status_text() == "LIVE" and viewer._picture.visible and not viewer._snow.visible, viewer._title.text)
	ok("from where that camera is", viewer.eye.global_position.distance_to(first.lens().origin) < 0.01 and viewer.feed.world_3d == null and viewer.feed.find_world_3d() == me.get_world_3d())
	ok("whose red lamp now blooms", first.led_glow() > 1.2 and second.led_glow() == 0.0, first.led_glow())
	var pan := first.pan
	var tilt := first.tilt
	var at := me.global_position
	Input.action_press("move_right")
	Input.action_press("move_forward")
	await ticks(20)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	await get_tree().process_frame
	ok("it pans and tilts, and the player stays put", first.pan < pan and first.tilt > tilt and me.global_position.distance_to(at) < 0.05, viewer._angles.text)
	ok("the overlay has a label, the hour and the angles", viewer._title.text.contains("CAM 01") and viewer._clock.text.count(":") == 2 and viewer._angles.text.contains("PAN"), [viewer._title.text, viewer._clock.text])
	await tap(KEY_E)
	await get_tree().process_frame
	ok("E goes on to the next camera", viewer.current() == second and second.led_glow() > 1.2 and first.led_glow() == 0.0 and viewer.eye.global_position.distance_to(second.lens().origin) < 0.01)
	siege.set_grid_powered(false)
	await ticks(2)
	await get_tree().process_frame
	ok("a blackout cuts it to static", viewer.status_text() == "POWER OUTAGE STATIC" and viewer._snow.visible and not viewer._picture.visible and second.led_glow() == 0.0, viewer.status_text())
	await tap(KEY_Q)
	ok("on every camera", viewer.current() == first and viewer.is_static())
	siege.set_grid_powered(true)
	await ticks(2)
	await get_tree().process_frame
	ok("the power brings the picture back", viewer.status_text() == "LIVE" and viewer._picture.visible and first.led_glow() > 1.2, viewer.status_text())
	await tap(KEY_C)
	ok("C puts the pad away", not viewer.is_open() and not me.overlay_locked and first.led_glow() == 0.0 and get_tree().get_nodes_in_group("holds_interact").is_empty())
	WorldStimuli.reset()
	await shoot(first.global_position)
	ok("a shot ends the camera", first.dead and first.state() == Cam.State.DESTROYED and not first.is_in_group("breakable"))
	siege.open_pad()
	viewer.cycle(posmod(siege.cameras.find(first) - viewer.index, 2))
	await ticks(2)
	await get_tree().process_frame
	ok("the pad says so, over static", viewer.current() == first and viewer.status_text() == "DESTROYED" and viewer._snow.visible, viewer.status_text())
	siege.set_grid_powered(false)
	siege.set_grid_powered(true)
	ok("and power does not mend it", viewer.status_text() == "DESTROYED" and first.led_glow() == 0.0)
	viewer.cycle(1)
	ok("the other one still works", viewer.status_text() == "LIVE")
	await tap(KEY_ESCAPE)
	ok("Escape only puts the pad away", not viewer.is_open() and is_instance_valid(p) and p.is_inside_tree())


## Everything goes along when the floating origin moves.
func _check_shift() -> void:
	await stand(Vector3(DOOR_X, FLOOR_Y, 2.3))
	await look_local(Vector3(DOOR_X, 1.2, WALL_Z))
	var wall: Node3D = await build("planks")
	if wall == null:
		ok("planks for the origin check", false)
		return
	var before := house.to_local(wall.global_position)
	await stand(Vector3(DOOR_X, FLOOR_Y, 2.3) + Vector3(3000, 0, 0))
	await stand(Vector3(DOOR_X, FLOOR_Y, 2.3))
	ok("pieces keep their place when the origin moves", house.to_local(wall.global_position).distance_to(before) < 0.02 and not sees(house.to_global(Vector3(DOOR_X, 1.2, 1.0)), house.to_global(Vector3(DOOR_X, 1.2, -0.6))))
	siege.take_down(wall)


# Friends

## What is told of this player's own pieces is said again by a friend, in a house nothing was done to.
func _check_friends() -> void:
	const Desk := preload("res://scripts/coop/siege_desk.gd")
	const What := Desk.What
	house = p.get_node("PoiInteriors").buildings[1]
	await stand(Vector3(DOOR_X, FLOOR_Y, 2.3))
	var told: Array[Dictionary] = []
	siege.tell = func(words: Dictionary) -> void: told.append(words)
	var stand_at := func(local: Vector3) -> Transform3D: return Transform3D(house.global_basis.orthonormalized(), house.to_global(local))
	var wall: Node3D = siege.put_planks(stand_at.call(Vector3(DOOR_X, FLOOR_Y, WALL_Z + 0.1)), Vector2(1.1, 2.1))
	wall.planks[2].strike(wall.aim_center(), Vector3.FORWARD, 5.0, &"shot")
	var soft: StaticBody3D = siege.Soft.find(siege, house.to_global(Vector3(WALL_X, 1.3, WALL_Z)))
	ok("the wall of this house is still whole", soft != null)
	if soft == null:
		return
	var steel: Node3D = siege.put_steel(stand_at.call(Vector3(-2.0, FLOOR_Y, WALL_Z + 0.1)), Vector2(1.5, 2.4))
	var camera: Node3D = siege.put_camera(stand_at.call(Vector3(3.0, 2.2, 2.0)))
	var charge: int = siege.put_charge(stand_at.call(Vector3(WALL_X, 1.3, WALL_Z + 0.06)), soft).get_meta(&"number")
	var own: int = siege.cameras.size() - 1
	ok("what is put up is told, and every board that breaks", told.map(func(words: Dictionary) -> int: return words["w"]) == [What.PUT, What.BOARD, What.PUT, What.PUT, What.PUT], told)
	siege._tell_of(wall)
	ok("a board that is broken already is told of too", told[-1]["b"] == 4, told[-1])
	told.remove_at(0)
	told.remove_at(0)
	told.push_front(told.pop_back())
	var before := told.size()
	siege.take_down(wall)
	siege.take_down(steel)
	siege.take_down(camera)
	siege.charges[0].queue_free()
	await ticks(3)
	ok("and that they were taken down", told.slice(before).map(func(words: Dictionary) -> Array: return [words["w"], words["i"]]) == [[What.GONE, 0], [What.GONE, 0], [What.GONE, 0]], told.slice(before))
	var friend: Node3D = p._remote_for(77)
	friend.set_process(false)
	friend.set_physics_process(false)
	var say := func(words: Dictionary, from := 77) -> void: Net.message.emit(from, words)
	for i in 4:
		say.call(told[i])
	ok("a friend's pieces stand here", siege.theirs.size() == 4 and siege.barricades.is_empty() and siege.cameras.size() == own, siege.theirs.keys())
	wall = siege.theirs.values()[0]
	ok("in the same place, as broken as theirs", wall.broken_count() == 1 and wall.planks[2].broken and house.to_local(wall.global_position).distance_to(Vector3(DOOR_X, FLOOR_Y, WALL_Z + 0.1)) < 0.02 and absf(angle_difference(wall.global_rotation.y, house.global_rotation.y)) < 0.01, house.to_local(wall.global_position))
	siege.follow(Desk.checked(told[0], 77))
	ok("and only once", siege.theirs.size() == 4)
	await look_at_spot(wall.planks[1].global_position)
	await ticks(3)
	ok("only they can take one down by hand", siege.offered() == "", siege.offered())
	told.clear()
	wall.planks[0].strike(wall.aim_center(), Vector3.FORWARD, 5.0, &"shot")
	ok("but anybody can shoot it, and they hear", told.size() == 1 and told[0]["w"] == What.BOARD and told[0]["o"] == 77 and told[0]["i"] == 0, told)
	var number: int = wall.get_meta(&"number")
	WorldStimuli.reset()
	say.call({"t": Desk.OP, "w": What.BOARD, "n": number, "o": 77, "i": 4, "v": [0, 0, 0]})
	await ticks(3)
	ok("with the third board the rest comes down, and is not told again", siege._walls().is_empty() and told.size() == 1, [siege._walls().size(), told])
	var through := [house.to_global(Vector3(WALL_X, 1.3, 0.9)), house.to_global(Vector3(WALL_X, 1.3, -0.6))]
	var on: Array = siege._pack(house.to_global(Vector3(WALL_X, 1.3, WALL_Z + 0.06)))
	var ahead: Vector3 = -house.global_basis.z
	ok("the wall is whole until their charge goes off", not sees(through[0], through[1]))
	say.call({"t": Desk.OP, "w": What.BLAST, "n": charge, "p": on, "v": [ahead.x, ahead.y, ahead.z], "r": 1, "h": true})
	await ticks(4)
	ok("then it is open here too, and the charge is gone", sees(through[0], through[1]) and not siege.theirs.has("77 %d" % charge) and told.size() == 1, siege.theirs.keys())
	say.call({"t": Desk.OP, "w": What.PUT, "n": 9, "k": 0, "p": "here", "y": 0, "s": [1, 1]})
	say.call({"t": Desk.OP, "w": What.PUT, "n": 9, "k": 0, "p": on, "y": 0, "s": [1, 1]}, 5150)
	say.call({"t": Desk.OP, "w": What.PUT, "n": 9, "k": 0, "p": on, "y": NAN, "s": [1, 1]})
	ok("strangers and nonsense are ignored", siege.theirs.size() == 2, siege.theirs.keys())
	siege._on_entered(false)
	await ticks(3)
	ok("without a connection theirs are gone", siege.theirs.is_empty() and get_tree().get_nodes_in_group(&"wall_reinforcements").is_empty())
	p.remotes.erase(77)
	friend.queue_free()
	siege.tell = siege._tell_friends


func _check_friends_rope() -> void:
	var ropes: Node3D = siege.rappel
	var anchor: Dictionary = ropes.anchors[1]
	var friend: Node3D = load("res://scripts/remote_player.gd").new()
	p.add_child(friend)
	friend.apply_look({"skin": "drift", "female": true})
	var at: Vector3 = anchor["building"].to_global(Rappel._on_rope(anchor, 4.0))
	var said := func(kind: String) -> void:
		for i in 12:
			var turn: Quaternion = anchor["building"].global_basis.get_rotation_quaternion()
			friend.push_state({"p": [at.x, at.y, at.z], "q": [turn.x, turn.y, turn.z, turn.w], "fl": false, "mt": kind, "mw": 1.0, "mp": 0.3})
			await get_tree().create_timer(0.05, true, false, true).timeout
	await said.call("rope")
	var strands: Array = friend.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D and one.top_level)
	ok("a friend on the wall has a rope", strands.size() == 2 and strands[0].visible and strands[1].visible, strands.size())
	var top: Vector3 = anchor["building"].to_global(Rappel.tip_of(anchor))
	ok("from the bracket", strands.size() == 2 and minf((strands[0].global_transform * Vector3(0, 0.5, 0)).distance_to(top), (strands[0].global_transform * Vector3(0, -0.5, 0)).distance_to(top)) < 0.05)
	await said.call("")
	ok("which goes when they let go", friend.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D and one.top_level).is_empty())
	await said.call("rope")
	friend.free()
	ok("or leave", ropes.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D).size() == 2)
