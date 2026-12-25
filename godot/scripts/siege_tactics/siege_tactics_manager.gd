extends Node3D
## Indoor tactics for the open world: leaning while aiming, planks over doorways and windows, steel
## over inside walls, breaching charges, ropes down the town buildings and cameras to watch it all.
##
## L takes out the siege kit and goes on to the next piece; so does the build key, after the
## campfire. Fire puts the piece where its outline is and aim puts the kit away. The interact key
## plants a charge as well. J sets off every planted charge and C holds up the CCTV pad. On a
## controller, the reload button does what goes with the piece in hand: the remote or the pad.
##
## Each player's own game keeps its own pieces, as with the gadgets, and they last until it is
## left. What a blast does to a zombie goes the same way as that player's shots, so whoever runs
## the zombies settles it.
##
## For a grid that can fail: `set_grid_powered(false)` cuts every camera to static until it is
## called with true again. A clan base's own breaker does that for the cameras in its yard.

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")
const Lean := preload("res://scripts/siege_tactics/ads_lean_controller.gd")
const Planks := preload("res://scripts/siege_tactics/plank_barricade.gd")
const Steel := preload("res://scripts/siege_tactics/wall_reinforcement.gd")
const Charge := preload("res://scripts/siege_tactics/breaching_charge.gd")
const Rappel := preload("res://scripts/siege_tactics/rappel_controller.gd")
const Cam := preload("res://scripts/siege_tactics/security_camera.gd")
const Viewer := preload("res://scripts/siege_tactics/cctv_viewer_ui.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")
const Blast := preload("res://scripts/throwables/gadget_blast.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const KIT_KEY := KEY_L
const BLOW_KEY := KEY_J
const PAD_KEY := KEY_C
const ROPE_KEY := KEY_R

const ORDER: Array[String] = ["planks", "steel", "charge", "camera"]
const SPECS := {
	"planks": {"label": "PLANK BARRICADE", "cost": 4, "most": 8, "hint": "Doorways and windows"},
	"steel": {"label": "STEEL REINFORCEMENT", "cost": 10, "most": 8, "hint": "Thin inside walls"},
	"charge": {"label": "BREACHING CHARGE", "cost": 6, "most": 3, "hint": "Barricades, doors, thin walls"},
	"camera": {"label": "SECURITY CAMERA", "cost": 8, "most": 6, "hint": "Walls and ceilings"},
}
const BACK := 0.5  # The share of the Scrap that comes back with a piece taken down.

const REACH := 3.6
const FACE := 0.055  # From a wall's face to the middle of the planks.
const OPEN_WIDE := Vector2(0.7, 3.0)
const OPEN_TALL := Vector2(0.7, 2.8)
const TAKE_DOWN_REACH := 1.9

const HOLE := Vector2(1.5, 2.25)
const LEAST_STRIP := 0.3  # Anything narrower comes down with the hole.
const SOFT_THICK := 0.15

const BLAST_AHEAD := 6.0
const BLAST_CONE := 0.42  # The cosine of its half angle.
const BLAST_DAMAGE := 14.0  # A walker has 3, a brute 13.
const BLAST_EDGE := 0.3
const BLAST_PUSH := 12.0
const BEHIND_COVER := 0.25
const BLAST_NOISE := 165.0
const BLAST_GLOW := 90.0
const STAGGER := 0.12

const SOFT := &"soft_walls"
const BOARDS := &"soft_boards"

var kit := ""
var grid_powered := true
var lean: Lean
var rappel: Rappel
var viewer: Viewer
var hud: LootHud
var debris: Debris
var barricades: Array[Planks] = []
var reinforcements: Array[Steel] = []
var charges: Array[Charge] = []
var cameras: Array[Cam] = []
## What the last blast did: "open", "held" by steel, or "".
var last_blast := ""

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _plan: Dictionary = {}
var _ghost: MeshInstance3D
var _ghost_coat: StandardMaterial3D
var _pill: Label
var _blast: Blast
var _offered := ""
var _named := 0
var _fort_was := 0
var _power_wait := 0.0


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "SiegeTactics"
	made._world = world
	made._zone = zone
	made._player = player
	return made


func _ready() -> void:
	add_to_group(&"siege_tactics")
	lean = Lean.new()
	lean.setup(_player)
	_player.add_child(lean)
	debris = Debris.new()
	add_child(debris)
	_blast = Blast.new()
	add_child(_blast)
	var rooms := _world.get_node_or_null(^"PoiInteriors")
	var buildings: Array = rooms.buildings if rooms else []
	for building: Building in buildings:
		_mark_soft(building)
	rappel = Rappel.new()
	add_child(rappel)
	rappel.setup(_world, buildings)
	viewer = Viewer.new()
	viewer.setup(_player)
	viewer.hour_of = func() -> float: return float(_zone.atmosphere.time_of_day)
	add_child(viewer)
	_build_hud()
	_build_ghost()
	Parts.warm_up()


func _exit_tree() -> void:
	if is_instance_valid(lean):
		lean.queue_free()


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for list: Array in [barricades, reinforcements, charges, cameras]:
		for piece: Variant in list:
			if is_instance_valid(piece):
				piece.force_update_transform()
				for child: Node in piece.get_children():
					if child is CollisionObject3D:
						child.force_update_transform()


## The thin walls inside a building, and the boards over its back door, give way to a charge.
func _mark_soft(building: Building) -> void:
	for level: Node3D in [building.ground_floor, building.second_floor]:
		for holder in level.get_children():
			if holder is StaticBody3D:
				continue
			for body in holder.get_children():
				if body is StaticBody3D and _box_of(body) != Vector3.ZERO and _box_of(body).z <= SOFT_THICK:
					body.add_to_group(SOFT)
	if building.boarded:
		building.boarded.add_to_group(BOARDS)


static func _box_of(body: Node) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return (child.shape as BoxShape3D).size
	return Vector3.ZERO


# The grid

func set_grid_powered(powered: bool) -> void:
	grid_powered = powered
	viewer.set_grid_powered(powered)


## A camera in a clan base runs off that base's breaker.
func _follow_breakers() -> void:
	var bases: Variant = _world.get("clan_bases")
	if not is_instance_valid(bases):
		return
	for camera in cameras:
		var i: int = bases.base_at(bases.to_local(camera.global_position))
		camera.set_base_powered(i < 0 or not bases.claimed(i) or bases.powered(i))


# The keys

func can_use() -> bool:
	return _player.is_physics_processing() and not _player.dying and _player.health > 0.0 and _player.traversal == null \
			and not is_instance_valid(_player.ride_vehicle) and not _busy()


func _busy() -> bool:
	return Boot.map_open or _player.chat_controls_locked or _player.match_controls_locked or _player.overlay_locked


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or viewer.is_open() or _busy():
		return
	var took := false
	if event is InputEventKey:
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
		match event.physical_keycode:
			KIT_KEY:
				took = can_use() and not _bound(event, [])
				if took:
					next_piece()
			BLOW_KEY:
				took = armed() > 0 and not _player.dying and not _bound(event, [])
				if took:
					detonate()
			PAD_KEY:
				# With Tab held it is the career page, as its own hint says.
				took = can_use() and has_pad() and not Input.is_physical_key_pressed(KEY_TAB) and not _bound(event, [&"crouch"])
				if took:
					open_pad()
			ROPE_KEY:
				# A gun that wants loading comes first.
				took = can_use() and kit == "" and not _wants_reload() and rappel.attach(_player, rappel.in_reach(_player))
	if not took and kit != "" and event.is_action_pressed("reload"):
		if kit == "camera" and has_pad():
			open_pad()
		elif armed() > 0:
			detonate()
		took = true
	if took:
		get_viewport().set_input_as_handled()


func _wants_reload() -> bool:
	return _player.weapon != "" and not Weapons.is_melee(_player.weapon) and _player._mag() < _player.mag_capacity(_player.weapon)


# Someone who has put one of their own controls on one of these keeps it.
static func _bound(event: InputEvent, but: Array[StringName]) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and action not in but and event.is_action(action):
			return true
	return false


# The kit

func next_piece() -> void:
	var at := ORDER.find(kit) + 1
	take_out(ORDER[at] if at < ORDER.size() else "")


## "" puts it away.
func take_out(piece: String) -> void:
	var forts: Variant = _world.get("forts")
	if is_instance_valid(forts) and forts.building():
		forts._leave()
	kit = piece
	_plan = {}
	_ghost.visible = false
	_player.fortify_lock = kit != ""


func _process(delta: float) -> void:
	_forget_gone()
	_share_build_key()
	_power_wait -= delta
	if _power_wait <= 0.0:
		_power_wait = 0.25
		_follow_breakers()
	if kit != "" and not can_use():
		take_out("")
	if kit != "":
		_player.fortify_lock = true
		if Input.is_action_just_pressed("weapon_aim"):
			take_out("")
		else:
			_plan = plan(kit)
			if Input.is_action_just_pressed("attack"):
				place()
	_show_plan()


## The build key goes through planks, roadblock and campfire, and then on into this kit.
func _share_build_key() -> void:
	var forts: Variant = _world.get("forts")
	if not is_instance_valid(forts):
		return
	if kit != "" and forts.building():
		next_piece()
	elif kit == "" and _fort_was == forts.Mode.FIRE and forts.mode == forts.Mode.NONE and forts._held_x and can_use():
		take_out(ORDER[0])
	_fort_was = forts.mode


func _forget_gone() -> void:
	barricades = barricades.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.gone)
	reinforcements = reinforcements.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	charges = charges.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.gone)


func _count(piece: String) -> int:
	return {"planks": barricades.size(), "steel": reinforcements.size(), "charge": charges.size(), "camera": cameras.size()}[piece]


func scrap() -> int:
	var purse: Variant = _world.get("trading")
	return int(purse.scrap) if is_instance_valid(purse) else 0


## Put down what is in hand where its outline is, and pay for it.
func place() -> Node3D:
	if kit == "":
		return null
	var spec: Dictionary = SPECS[kit]
	if not _plan.get("ok", false):
		hud.toast(_plan.get("why", "Not here"), Parts.HAZARD)
		return null
	if _count(kit) >= int(spec["most"]):
		hud.toast("No more than %d of these" % spec["most"], Parts.HAZARD)
		return null
	if scrap() < int(spec["cost"]) or not _world.trading.spend_scrap(int(spec["cost"])):
		hud.toast("Needs %d Scrap" % spec["cost"], Parts.HAZARD)
		return null
	var made: Node3D
	match kit:
		"planks": made = put_planks(_plan["at"], _plan["size"])
		"steel": made = put_steel(_plan["at"], _plan["size"])
		"charge": made = put_charge(_plan["at"], _plan["on"])
		"camera": made = put_camera(_plan["at"], _plan["ceiling"])
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, made.global_position, 12.0, self)
	_plan = {}
	return made


func put_planks(at: Transform3D, size: Vector2) -> Planks:
	var made := Planks.new()
	made.setup(size, debris)
	_stand(made, at)
	barricades.append(made)
	Parts.play("hammer", made.aim_center())
	return made


func put_steel(at: Transform3D, size: Vector2) -> Steel:
	var made := Steel.new()
	made.setup(size)
	_stand(made, at)
	reinforcements.append(made)
	Parts.play("steel", made.aim_center())
	return made


func put_charge(at: Transform3D, on: Node3D) -> Charge:
	var made := Charge.new()
	made.setup(on)
	made.went_off.connect(_on_charge_went_off)
	made.lost.connect(func(_gone: Charge) -> void: _refund("charge", 1.0, "Charge recovered"))
	_stand(made, at)
	charges.append(made)
	Parts.play("arm", made.global_position)
	return made


func put_camera(at: Transform3D, ceiling := false) -> Cam:
	_named += 1
	var made := Cam.new()
	var spot := _zone.to_local(at.origin)
	made.setup("CAM %02d · %s" % [_named, Places.title_at(spot.x, spot.z).to_upper()], ceiling)
	made.destroyed.connect(func(which: Cam) -> void: hud.toast("%s lost" % which.label.get_slice(" · ", 0), Color("FF3B2F")))
	_stand(made, at)
	cameras.append(made)
	viewer.add(made)
	_follow_breakers()
	Parts.play("hammer", made.global_position)
	return made


func _stand(piece: Node3D, at: Transform3D) -> void:
	add_child(piece)
	piece.global_transform = at


# Where a piece would go

## {ok, why, at, size, on, ceiling, box, middle} for what the player looks at. `box` and `middle`
## are the outline's.
func plan(piece: String) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {"ok": false}
	var dir := -camera.global_basis.z
	# Start level with the player, so the wall behind the shoulder camera does not count.
	var from := camera.global_position
	from += dir * maxf(0.0, (_player.global_position - from).dot(dir))
	match piece:
		"planks": return _plan_planks(from, dir)
		"steel": return _plan_steel(from, dir)
		"charge": return _plan_charge(from, dir)
	return _plan_camera(from, dir)


func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


## The first thing on this line that stays where it is. `through` looks past glass, doors, planks
## and whatever else breaks.
func _ray(from: Vector3, to: Vector3, through := false) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	var skip: Array[RID] = [_player.get_rid()]
	for attempt in 12:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D and not (through and (hit["collider"] as Node).is_in_group(&"breakable")):
			return hit
		skip.append(hit["rid"])
	return {}


## Finds the doorway or window that is looked through: first the face of the wall round it, then
## its two sides, its top and its foot, felt out from just inside the wall.
func _plan_planks(from: Vector3, dir: Vector3) -> Dictionary:
	var none := _no("Look through a doorway or a window")
	var flat := dir.slide(Vector3.UP).normalized()
	var best := {}
	for step in range(-12, 13):
		var way := dir.rotated(Vector3.UP, deg_to_rad(step * 5.0))
		var hit := _ray(from, from + way * (REACH + 1.2), true)
		if hit.is_empty() or absf(hit["normal"].y) > 0.1 or (hit["normal"] as Vector3).dot(flat) > -0.5:
			continue
		var out: Vector3 = hit["normal"]
		var along := out.dot(dir)
		if along > -0.2:
			continue
		var t: float = (hit["position"] - from).dot(out) / along
		if t < 0.2 or t > REACH:
			continue
		var opening := _feel_out(from + dir * t, out)
		if not opening.is_empty() and (best.is_empty() or t < best["far"]):
			opening["far"] = t
			best = opening
	if best.is_empty():
		return none
	for other in barricades:
		if other.aim_center().distance_to(best["middle"]) < 0.6:
			return _no("Boarded up already")
	return best


func _feel_out(on_face: Vector3, out: Vector3) -> Dictionary:
	var inside := on_face - out * 0.05
	# The line of sight has to go on through.
	if not _ray(on_face + out * 0.1, on_face - out * 0.4, true).is_empty():
		return {}
	var right := Vector3.UP.cross(out).normalized()
	var ends: Array[Vector3] = []
	for way: Vector3 in [-right, right, Vector3.DOWN, Vector3.UP]:
		var edge := _ray(inside, inside + way * OPEN_WIDE.y, true)
		if edge.is_empty() or (edge["normal"] as Vector3).dot(way) > -0.7:
			return {}
		ends.append(edge["position"])
	var wide := (ends[1] - ends[0]).dot(right)
	var tall := ends[3].y - ends[2].y
	if wide < OPEN_WIDE.x or wide > OPEN_WIDE.y or tall < OPEN_TALL.x or tall > OPEN_TALL.y:
		return {}
	var foot := on_face + right * ((ends[0] + ends[1]) * 0.5 - on_face).dot(right)
	foot.y = ends[2].y
	var at := Transform3D(Basis(right, Vector3.UP, out), foot + out * FACE)
	return {"ok": true, "at": at, "size": Vector2(wide, tall), "box": Vector3(wide + Planks.LAP * 2.0, tall, 0.08), "middle": at * Vector3(0, tall * 0.5, 0)}


func _plan_steel(from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, from + dir * REACH)
	if hit.is_empty() or not (hit["collider"] as Node).is_in_group(SOFT):
		var on: Variant = hit.get("collider")
		return _no("Reinforced already" if on is Steel else "Only thin inside walls need it")
	var wall: StaticBody3D = hit["collider"]
	var whole := _box_of(wall)
	var spot := wall.to_local(hit["position"])
	var out: Vector3 = hit["normal"]
	if absf((wall.global_basis.inverse() * out).z) < 0.9 or whole.x < 0.5 or whole.y < 1.2:
		return _no("No room for a panel here")
	var size := Vector2(minf(whole.x, 2.4), minf(whole.y, 3.0))
	spot.x = clampf(spot.x, (size.x - whole.x) * 0.5, (whole.x - size.x) * 0.5)
	spot.y = -whole.y * 0.5
	var at := Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), wall.to_global(spot))
	var middle := at * Vector3(0, size.y * 0.5, 0)
	for other in reinforcements:
		var gap := other.to_local(middle)
		if absf(gap.z) < 0.08 and absf(gap.x) < (other.size.x + size.x) * 0.5 - 0.05 and absf(gap.y - other.size.y * 0.5) < 1.0:
			return _no("Reinforced already")
	return {"ok": true, "at": at, "size": size, "box": Vector3(size.x, size.y, Steel.THICK * 2.0), "middle": middle}


func _plan_charge(from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, from + dir * (REACH - 0.8))
	var boards := _between_planks(from, dir, hit)
	if not boards.is_empty():
		hit = boards
	var on := _breachable(hit.get("collider"))
	if on == null or absf(hit["normal"].y) > 0.3:
		return _no("Stick it on a barricade, a door or a thin wall")
	var out: Vector3 = hit["normal"].slide(Vector3.UP).normalized()
	var at := Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), hit["position"] + out * 0.01)
	return {"ok": true, "at": at, "on": on, "box": Vector3(Charge.SIDE + 0.1, Charge.SIDE + 0.1, 0.1), "middle": at.origin}


## Aimed through the gap between two planks: the nearest whole one, as if the ray had met it.
func _between_planks(from: Vector3, dir: Vector3, hit: Dictionary) -> Dictionary:
	var nearest := (hit["position"] as Vector3).distance_to(from) if hit else REACH - 0.8
	var found := {}
	for wall in barricades:
		var eye: Vector3 = wall.to_local(from)
		var way: Vector3 = wall.global_basis.inverse() * dir
		if absf(way.z) < 0.05:
			continue
		var t := -eye.z / way.z
		var on := eye + way * t
		if t <= 0.0 or t > nearest or absf(on.x) > wall.size.x * 0.5 or on.y < 0.0 or on.y > wall.size.y:
			continue
		var best: Node3D = null
		for plank: Node3D in wall.planks:
			if not plank.broken and (best == null or absf(plank.position.y - on.y) < absf(best.position.y - on.y)):
				best = plank
		if best == null:
			continue
		# Straight at the middle of its height, for the face it really has there.
		var aim: Vector3 = wall.to_global(Vector3(on.x, best.position.y, best.position.z))
		var face := _ray(from, from + (aim - from) * 1.1)
		if face and face["collider"] == best:
			nearest = t
			found = face
	return found


## What a charge on this would be meant for, or null.
func _breachable(thing: Variant) -> Node3D:
	if not is_instance_valid(thing):
		return null
	if thing is Planks.Plank:
		return thing._wall
	if thing is Steel or thing.is_in_group(SOFT) or thing.is_in_group(&"hinged_doors"):
		return thing
	var over: Node = thing
	while over is Node3D:
		if over.is_in_group(BOARDS):
			return over
		over = over.get_parent()
	return null


func _plan_camera(from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, from + dir * REACH)
	if hit.is_empty() or (hit["collider"] as Node).is_in_group(&"breakable") or (hit["collider"] as Node).is_in_group(&"security_cameras"):
		return _no("Look at a wall or a ceiling")
	var out: Vector3 = hit["normal"]
	var ceiling := out.y < -0.8
	if not ceiling and absf(out.y) > 0.3:
		return _no("Look at a wall or a ceiling")
	var ahead := (dir if ceiling else out).slide(Vector3.UP).normalized()
	if ahead.length() < 0.5:
		ahead = -_player.global_basis.z
	var spot: Vector3 = hit["position"] + (Vector3.DOWN * 0.18 if ceiling else out.slide(Vector3.UP).normalized() * 0.2)
	for other in cameras:
		if other.global_position.distance_to(spot) < 0.5:
			return _no("Too close to another camera")
	return {"ok": true, "at": Transform3D(Basis.looking_at(ahead, Vector3.UP), spot), "ceiling": ceiling, "box": Vector3.ONE * 0.34, "middle": spot}


# Charges

func armed() -> int:
	return charges.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.gone and one.countdown < 0.0).size()


## Sets off every planted charge, one after another. C4 that waits for the same key goes too.
func detonate() -> int:
	var count := 0
	for charge in charges:
		if is_instance_valid(charge) and not charge.gone and charge.countdown < 0.0:
			charge.detonate(STAGGER * count)
			count += 1
	var gadgets: Variant = _world.get("throwables")
	if is_instance_valid(gadgets) and gadgets.armed() > 0:
		gadgets.detonate()
	if count > 0:
		Parts.play("switch", _player.global_position)
	return count


func _on_charge_went_off(charge: Charge) -> void:
	var at := charge.global_position
	var ahead := charge.ahead()
	var target: Node3D = charge.target if is_instance_valid(charge.target) else null
	var opened := false
	var held := target is Steel or guarded(at)
	if target is Planks:
		held = false
		opened = not target.gone
		target.breach(ahead)
	elif not held and target:
		opened = _open(target, at, ahead)
	if not held:
		var wd: Node = _world.get_node_or_null("WorldDestruction")
		if wd and wd.has_method("try_breach_at") and wd.try_breach_at(at, 1.6, 120.0):
			opened = true
	last_blast = "held" if held else ("open" if opened else "")
	Parts.play("breach", at)
	_blast.fire(at, 3.2 if opened else 2.2)
	WorldStimuli.crash(at, BLAST_NOISE * WorldStimuli.shot_scale(), self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, BLAST_GLOW, self)
	_shake(at)
	if held:
		Parts.play("steel", at)
		Parts.sparks(self, at, -ahead, 30)
		hud.toast("Reinforced. The steel holds", Parts.STEEL)
	if opened:
		_hurt_ahead(at, ahead)


## True if a hole here would have to go through a steel panel, on either side of the wall.
func guarded(at: Vector3) -> bool:
	for panel in reinforcements:
		if is_instance_valid(panel) and panel.collision_layer != 0 and panel.guards(at, HOLE.x):
			return true
	return false


func _open(target: Node3D, at: Vector3, ahead: Vector3) -> bool:
	if target.is_in_group(&"hinged_doors"):
		target.hurt(10000.0, ahead, at)
	elif target.is_in_group(BOARDS):
		_drop_boards(target, at, ahead)
	elif target.is_in_group(SOFT):
		_cut_hole(target as StaticBody3D, at, ahead)
	else:
		return false
	return true


func _drop_boards(boards: Node3D, at: Vector3, ahead: Vector3) -> void:
	boards.remove_from_group(BOARDS)
	boards.visible = false
	for body: CollisionObject3D in [boards] + boards.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 0
	_rubble(at, ahead, Parts.WOOD)


## Takes a man-high piece out of one length of thin wall, and stands what is left of it back up.
func _cut_hole(wall: StaticBody3D, at: Vector3, ahead: Vector3) -> void:
	var whole := _box_of(wall)
	var spot := wall.to_local(at)
	var full := Rect2(-whole.x * 0.5, -whole.y * 0.5, whole.x, whole.y)
	var half := minf(HOLE.x, whole.x) * 0.5
	var middle := clampf(spot.x, full.position.x + half, full.end.x - half)
	var hole := Rect2(middle - half, full.position.y, half * 2.0, minf(HOLE.y, whole.y))
	if hole.position.x - full.position.x < LEAST_STRIP:
		hole = hole.expand(full.position)
	if full.end.x - hole.end.x < LEAST_STRIP:
		hole = hole.expand(Vector2(full.end.x, full.position.y))
	var tint := Parts.WOOD
	var paint: Material = null
	for child in wall.get_children():
		if child is MeshInstance3D and child.material_override:
			paint = child.material_override
			if paint is StandardMaterial3D:
				tint = (paint as StandardMaterial3D).albedo_color
	var holder := wall.get_parent() as Node3D
	for left: Rect2 in Building._cut(full, hole):
		if left.size.x < 0.02 or left.size.y < 0.02:
			continue
		var strip := StaticBody3D.new()
		strip.collision_layer = 1
		strip.set_meta(&"surface", wall.get_meta(&"surface", "stone"))
		strip.transform = wall.transform * Transform3D(Basis.IDENTITY, Vector3(left.get_center().x, left.get_center().y, 0))
		Lod.mark_detail(Parts.box(strip, Vector3.ZERO, Vector3(left.size.x, left.size.y, whole.z), paint))
		Parts.solid(strip, Vector3.ZERO, Vector3(left.size.x, left.size.y, whole.z))
		strip.add_to_group(SOFT)
		holder.add_child(strip)
	# The studs, broken off round the edge.
	var stud := Boot.matte(Parts.WOOD_DARK)
	for i in 5:
		var x := lerpf(hole.position.x + 0.1, hole.end.x - 0.1, i / 4.0)
		var long: float = [0.22, 0.1, 0.16, 0.08, 0.2][i]
		for low in 2:
			var y := hole.position.y + long * 0.25 if low else hole.end.y - long * 0.5
			Lod.mark_detail(Parts.box(holder, wall.transform * Vector3(x, y, 0), Vector3(0.06, long * (0.5 if low else 1.0), whole.z * 0.6), stud))
	wall.collision_layer = 0
	wall.visible = false
	wall.remove_from_group(SOFT)
	wall.queue_free()
	_rubble(at, ahead, tint)
	var rooms := _world.get_node_or_null(^"PoiInteriors")
	if rooms:
		rooms.wall_opened(at, HOLE.x)  # What hung there comes down.


func _rubble(at: Vector3, ahead: Vector3, tint: Color) -> void:
	Parts.chips(self, at, ahead, 40, tint, 14)
	for i in 12:
		debris.toss(Transform3D(Basis.from_euler(Parts.any_way() * PI), at + ahead * 0.25 + Vector3(randf_range(-0.5, 0.5), randf_range(-0.8, 0.8), 0)), [Vector3(0.34, 0.26, 0.09), Vector3(0.2, 0.3, 0.09), Vector3(0.5, 0.1, 0.07)][i % 3],
			tint.darkened(0.08 * (i % 3)), ahead * randf_range(3.0, 8.0) + Parts.any_way() * 2.0 + Vector3.UP * randf_range(0.5, 2.5))


## All its force goes through the hole: whoever stands behind it is in the way of the wall.
func _hurt_ahead(at: Vector3, ahead: Vector3) -> void:
	var total := 0.0
	var from := at + ahead * 0.3
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is not CharacterBody3D or zombie.get("dead") == true:
			continue
		var share := force_at(at, ahead, zombie.aim_center())
		if share <= 0.0:
			continue
		if not _ray(from, zombie.aim_center()).is_empty():
			share *= BEHIND_COVER
		zombie.set("hit_from", at)
		if zombie.get("replica") != true:
			zombie.velocity += (ahead + Vector3.UP * 0.3) * BLAST_PUSH * share
		var landed := true
		if _player.match_hit.is_valid():
			landed = bool(_player.match_hit.call(zombie, BLAST_DAMAGE * share, Zombie.Zone.BLAST))
		else:
			zombie.take_hit(BLAST_DAMAGE * share, Zombie.Zone.BLAST)
		if landed:
			total += BLAST_DAMAGE * share
	if total > 0.0:
		_player._mark_hit(Zombie.Zone.BLAST, total)


## The share of the blast that reaches a place, from 0 to 1. Nothing goes back or to the sides.
static func force_at(at: Vector3, ahead: Vector3, spot: Vector3) -> float:
	var way := spot - at
	var gap := way.length()
	if gap > BLAST_AHEAD or way.dot(ahead) < 0.0 or gap > 0.8 and way.dot(ahead) < gap * BLAST_CONE:
		return 0.0
	return lerpf(1.0, BLAST_EDGE, gap / BLAST_AHEAD)


func _shake(at: Vector3) -> void:
	var gap := _player.global_position.distance_to(at)
	if gap < 40.0 and is_instance_valid(_player.camera_rig):
		var kick := clampf(0.4 / maxf(gap, 6.0), 0.0, 0.06)
		_player.camera_rig.add_shake(kick, randf_range(-kick, kick) * 0.45, 7.0)


# The CCTV pad

## Whoever has put up a camera carries it. At a clan terminal there is always one.
func has_pad() -> bool:
	return not cameras.is_empty() or _at_terminal()


func _at_terminal() -> bool:
	var bases: Variant = _world.get("clan_bases")
	return is_instance_valid(bases) and bases._nearest()[0] == &"terminal"


func open_pad() -> void:
	take_out("")
	viewer.open()


# The interact key

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	hud._offer.position.y = LootHud.OFFER_AT + (58.0 if rappel.holds(_player) or _at_terminal() else 0.0)
	var what := ""
	if viewer.is_open() or _busy():
		pass
	elif rappel.holds(_player):
		what = rappel.offer()
		if what != "" and pressed and _offered == what and not rappel.use():
			hud.toast("The way in is blocked", Parts.HAZARD)
	elif free and can_use() and not _others_want():
		what = _use(pressed)
	elif _at_terminal() and can_use():
		hud.offer("C", "CCTV Cameras")
		_offered = ""
		return
	# Only what was already on offer is used, so one press never does two things.
	_offered = what
	hud.offer(key if what != "" else "", what)


func offered() -> String:
	return hud.offered()


func _others_want() -> bool:
	for path: NodePath in [^"PoiInteriors", ^"SupplyDrops"]:
		var other := _world.get_node_or_null(path)
		if other and other.offered() != "":
			return true
	var raiders := _world.get_node_or_null(^"Raiders")
	return raiders != null and raiders.hud.offered() != ""


func _use(pressed: bool) -> String:
	if kit != "":
		if kit == "charge" and _plan.is_empty():
			_plan = plan(kit)
		if kit != "charge" or not _plan.get("ok", false):
			return ""
		if pressed and _offered == "Plant Breaching Charge":
			place()
			return ""
		return "Plant Breaching Charge"
	var anchor := rappel.in_reach(_player)
	if not anchor.is_empty():
		var words := "Rappel Down" if (anchor["building"] as Node3D).to_local(_player.global_position).y > 2.0 else "Climb the Rope"
		if pressed and _offered == words:
			rappel.attach(_player, anchor)
			return ""
		return words
	var own := _own_near()
	if own == null:
		return ""
	var words := _words_for(own)
	if pressed and _offered == words:
		take_down(own)
		return ""
	return words


func _words_for(piece: Node3D) -> String:
	if piece is Planks:
		return "Take Down Barricade"
	if piece is Steel:
		return "Unbolt Reinforcement"
	return "Clear Broken Camera" if piece.dead else "Take Down Camera"


## The piece of this player's that they stand at and look at.
func _own_near() -> Node3D:
	var chest := _player.global_position + Vector3.UP * 1.2
	var ahead := Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD
	var best: Node3D = null
	var gap := TAKE_DOWN_REACH
	for list: Array in [barricades, reinforcements, cameras]:
		for piece: Variant in list:
			if not is_instance_valid(piece):
				continue
			var way: Vector3 = piece.aim_center() - chest
			var flat := way.slide(Vector3.UP)
			if absf(way.y) < 1.9 and flat.length() < gap and (flat.length() < 0.3 or flat.normalized().dot(ahead) > 0.6):
				gap = flat.length()
				best = piece
	return best


func take_down(piece: Node3D) -> void:
	if piece is Cam:
		cameras.erase(piece)
		viewer.forget(piece)
		_refund("camera", 0.0 if piece.dead else BACK, "Camera taken down")
	else:
		if piece is Planks:
			barricades.erase(piece)
		elif piece is Steel:
			reinforcements.erase(piece)
		_refund("planks" if piece is Planks else "steel", BACK * (piece.standing() / 5.0 if piece is Planks else 1.0), "Taken down")
	piece.take_down()
	Parts.play("hammer", _player.global_position)


func _refund(piece: String, share: float, words: String) -> void:
	var back := floori(float(SPECS[piece]["cost"]) * share)
	var purse: Variant = _world.get("trading")
	if back > 0 and is_instance_valid(purse):
		purse.add_scrap(back)  # It says how much.
	hud.toast(words, Parts.STEEL)


# On the screen

func _build_hud() -> void:
	hud = LootHud.new()
	add_child(hud)
	hud.name = "SiegeHud"
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_pill = Label.new()
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_font_size_override("font_size", 16)
	_pill.add_theme_color_override("font_color", Color("FFF4D6"))
	_pill.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pill.offset_left = -560
	_pill.offset_right = 560
	_pill.offset_top = -96
	_pill.offset_bottom = -48
	_pill.visible = false
	layer.add_child(_pill)


func _build_ghost() -> void:
	_ghost_coat = StandardMaterial3D.new()
	_ghost_coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_coat.albedo_color = Color(0.28, 0.86, 0.38, 0.42)
	_ghost = Parts.box(self, Vector3.ZERO, Vector3.ONE, _ghost_coat)
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false


func _show_plan() -> void:
	_pill.visible = kit != "" and not Boot.map_open
	_ghost.visible = kit != "" and _plan.get("ok", false)
	if _ghost.visible:
		_ghost.global_transform = Transform3D((_plan["at"] as Transform3D).basis, _plan["middle"])
		_ghost.scale = _plan["box"]
		var paid := scrap() >= int(SPECS[kit]["cost"]) and _count(kit) < int(SPECS[kit]["most"])
		_ghost_coat.albedo_color = Color(0.28, 0.86, 0.38, 0.42) if paid else Color(0.9, 0.22, 0.18, 0.42)
	if not _pill.visible:
		return
	var spec: Dictionary = SPECS[kit]
	var pad := not Input.get_connected_joypads().is_empty()
	var keys := "[D-Down] Next  [RT] Place  [LT] Put away" if pad else "[L] Next  [LMB] Place  [RMB] Put away"
	if kit == "charge" and armed() > 0:
		keys += "  [X] Detonate" if pad else "  [J] Detonate"
	elif kit == "camera" and has_pad():
		keys += "  [X] CCTV" if pad else "  [C] CCTV"
	_pill.text = "%s  ·  %d Scrap (have %d)  ·  %d/%d\n%s    %s" % [spec["label"], spec["cost"], scrap(), _count(kit), spec["most"], spec["hint"], keys]
