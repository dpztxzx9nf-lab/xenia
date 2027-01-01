extends Node3D
## Indoor tactics for the open world: leaning while aiming, planks over doorways and windows, steel
## over inside walls, breaching charges, ropes down the town buildings and cameras to watch it all.
##
## The siege kit is an item, see field_gear/field_gear.gd. L takes it out and goes on to the next piece; so does the build key, after the
## campfire. Fire puts the piece where its outline is and aim puts the kit away. The interact key
## plants a charge as well. J sets off every planted charge and C holds up the CCTV pad. On a
## controller, the reload button does what goes with the piece in hand: the remote or the pad.
##
## Everybody in a shared world sees all of them and can shoot them down, see coop/siege_desk.gd, but
## only whoever put one up can take it down by hand. They last until their owner leaves. What a blast
## does to a zombie goes the same way as that player's shots, so whoever runs the zombies settles it.
##
## For a grid that can fail: `set_grid_powered(false)` cuts every camera to static until it is
## called with true again.

const Aim := preload("res://scripts/aim_use.gd")
const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")
const Lean := preload("res://scripts/siege_tactics/ads_lean_controller.gd")
const Planks := preload("res://scripts/siege_tactics/plank_barricade.gd")
const Steel := preload("res://scripts/siege_tactics/wall_reinforcement.gd")
const Charge := preload("res://scripts/siege_tactics/breaching_charge.gd")
const Rappel := preload("res://scripts/siege_tactics/rappel_controller.gd")
const Cam := preload("res://scripts/siege_tactics/security_camera.gd")
const Viewer := preload("res://scripts/siege_tactics/cctv_viewer_ui.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Soft := preload("res://scripts/siege_tactics/soft_walls.gd")
const Desk := preload("res://scripts/coop/siege_desk.gd")
const Limits := preload("res://scripts/coop/shared_throws.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")
const Blast := preload("res://scripts/throwables/gadget_blast.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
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

const BLAST_AHEAD := 6.0
const BLAST_CONE := 0.42  # The cosine of its half angle.
const BLAST_DAMAGE := 14.0  # A walker has 3, a brute 13.
const BLAST_EDGE := 0.3
const BLAST_PUSH := 12.0
const BEHIND_COVER := 0.25
const BLAST_NOISE := 165.0
const BLAST_GLOW := 90.0
const STAGGER := 0.12

const TELL_EVERY := 0.5
const TELL_AT_ONCE := 3  # Of more than that in so short a time a world server takes no notice.
const SEEN := 150.0  # Metres. Nobody sees splinters fly further off than this.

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
## What friends put up: as coop/siege_desk.gd calls it -> the piece.
var theirs: Dictionary[String, Node3D] = {}
## Takes what is told of a piece. Friends hear it, unless a check listens instead.
var tell: Callable = _tell_friends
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
var _numbers := 0  # What was put up so far. Friends know each by its number.
var _tell_wait := 0.0
var _hearing := false
var _limits := Limits.new()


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
		Soft.mark(building)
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
	Net.message.connect(_on_net_message)
	Net.entered.connect(_on_entered)
	Net.peer_joined.connect(_on_peer_joined)


func _exit_tree() -> void:
	Net.message.disconnect(_on_net_message)
	Net.entered.disconnect(_on_entered)
	Net.peer_joined.disconnect(_on_peer_joined)
	if is_instance_valid(lean):
		lean.queue_free()


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for list: Array in [barricades, reinforcements, charges, cameras, theirs.values()]:
		for piece: Variant in list:
			if is_instance_valid(piece):
				piece.force_update_transform()
				for child: Node in piece.get_children():
					if child is CollisionObject3D:
						child.force_update_transform()


# The grid

func set_grid_powered(powered: bool) -> void:
	grid_powered = powered
	viewer.set_grid_powered(powered)


# The keys

func can_use() -> bool:
	return _player.is_physics_processing() and not _player.dying and not _player.in_match and _player.health > 0.0 and _player.traversal == null \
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
				if took and not Gear.has(_world, Gear.SIEGE):
					hud.toast(Gear.where(Gear.SIEGE), Parts.HAZARD)
				elif took:
					next_piece()
			BLOW_KEY:
				took = armed() > 0 and not _player.dying and not _player.in_match and not _bound(event, [])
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
	_tell_wait -= delta
	if _tell_wait <= 0.0:
		_tell_wait = TELL_EVERY
		_tell_the_rest()
	_power_wait -= delta
	if _power_wait <= 0.0:
		_power_wait = 0.25
	if kit != "" and not (can_use() and Gear.has(_world, Gear.SIEGE)):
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
	elif kit == "" and _fort_was == forts.Mode.FIRE and forts.mode == forts.Mode.NONE and forts._held_x and can_use() and Gear.has(_world, Gear.SIEGE):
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
	return purse.within_reach().y if is_instance_valid(purse) else 0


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
	made.plank_broken.connect(_on_plank_broken)
	made.shattered.connect(_on_shattered)
	_stand(made, at)
	barricades.append(made)
	_tell_of(made)
	Parts.play("hammer", made.aim_center())
	return made


func put_steel(at: Transform3D, size: Vector2) -> Steel:
	var made := Steel.new()
	made.setup(size)
	_stand(made, at)
	reinforcements.append(made)
	_tell_of(made)
	Parts.play("steel", made.aim_center())
	return made


func put_charge(at: Transform3D, on: Node3D) -> Charge:
	var made := Charge.new()
	made.setup(on)
	made.went_off.connect(_on_charge_went_off)
	made.lost.connect(func(gone: Charge) -> void:
		_tell_gone(gone, Desk.Why.TAKEN)
		_refund("charge", 1.0, "Charge recovered"))
	_stand(made, at)
	charges.append(made)
	_tell_of(made)
	Parts.play("arm", made.global_position)
	return made


func put_camera(at: Transform3D, ceiling := false) -> Cam:
	_named += 1
	var made := Cam.new()
	var spot := _zone.to_local(at.origin)
	made.setup("CAM %02d · %s" % [_named, Places.title_at(spot.x, spot.z).to_upper()], ceiling)
	made.destroyed.connect(func(which: Cam) -> void:
		_tell_gone(which, Desk.Why.BROKEN)
		hud.toast("%s lost" % which.label.get_slice(" · ", 0), Color("FF3B2F")))
	_stand(made, at)
	cameras.append(made)
	_tell_of(made)
	viewer.add(made)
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
	for other in _walls():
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
	if hit.is_empty() or not (hit["collider"] as Node).is_in_group(Soft.SOFT):
		var on: Variant = hit.get("collider")
		return _no("Reinforced already" if on is Steel else "Only thin inside walls need it")
	var wall: StaticBody3D = hit["collider"]
	var whole := Soft.box_of(wall)
	var spot := wall.to_local(hit["position"])
	var out: Vector3 = hit["normal"]
	if absf((wall.global_basis.inverse() * out).z) < 0.9 or whole.x < 0.5 or whole.y < 1.2:
		return _no("No room for a panel here")
	var size := Vector2(minf(whole.x, 2.4), minf(whole.y, 3.0))
	spot.x = clampf(spot.x, (size.x - whole.x) * 0.5, (whole.x - size.x) * 0.5)
	spot.y = -whole.y * 0.5
	var at := Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), wall.to_global(spot))
	var middle := at * Vector3(0, size.y * 0.5, 0)
	for other in _panels():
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
	for wall in _walls():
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
	if thing is Steel or thing.is_in_group(Soft.SOFT) or thing.is_in_group(&"hinged_doors"):
		return thing
	var over: Node = thing
	while over is Node3D:
		if over.is_in_group(Soft.BOARDS):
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
	var cut: bool = not held and target != null and (target.is_in_group(Soft.SOFT) or target.is_in_group(Soft.BOARDS))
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
	_say_of(charge, {"w": Desk.What.BLAST, "p": _pack(at), "v": [ahead.x, ahead.y, ahead.z], "r": 2 if held else int(opened), "h": cut})
	_show_blast(at, ahead, held, opened)
	WorldStimuli.crash(at, BLAST_NOISE * WorldStimuli.shot_scale(), self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, BLAST_GLOW, self)
	if held:
		hud.toast("Reinforced. The steel holds", Parts.STEEL)
	if opened:
		_hurt_ahead(at, ahead)


func _show_blast(at: Vector3, ahead: Vector3, held: bool, opened: bool) -> void:
	Parts.play("breach", at)
	_blast.fire(at, 3.2 if opened else 2.2)
	_shake(at)
	if held:
		Parts.play("steel", at)
		Parts.sparks(self, at, -ahead, 30)


## True if a hole here would have to go through a steel panel, on either side of the wall.
func guarded(at: Vector3) -> bool:
	for panel in _panels():
		if panel.collision_layer != 0 and panel.guards(at, Soft.HOLE.x):
			return true
	return false


func _open(target: Node3D, at: Vector3, ahead: Vector3) -> bool:
	if target.is_in_group(&"hinged_doors"):
		target.hurt(10000.0, ahead, at)
	elif target.is_in_group(Soft.BOARDS):
		_drop_boards(target, at, ahead)
	elif target.is_in_group(Soft.SOFT):
		_cut_hole(target as StaticBody3D, at, ahead)
	else:
		return false
	return true


func _drop_boards(boards: Node3D, at: Vector3, ahead: Vector3) -> void:
	Soft.drop_boards(boards)
	_rubble(at, ahead, Parts.WOOD)


func _cut_hole(wall: StaticBody3D, at: Vector3, ahead: Vector3) -> void:
	_rubble(at, ahead, Soft.cut(wall, at))
	_bring_down(at)


## What hung on the wall there comes down.
func _bring_down(at: Vector3) -> void:
	var rooms := _world.get_node_or_null(^"PoiInteriors")
	if rooms:
		rooms.wall_opened(at, Soft.HOLE.x)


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
		_player._mark_hit(Zombie.Zone.BLAST, total, at + ahead)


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


# Friends

func _walls() -> Array[Planks]:
	var all := barricades.duplicate()
	for piece: Variant in theirs.values():
		if is_instance_valid(piece) and piece is Planks and not piece.gone:
			all.append(piece)
	return all


func _panels() -> Array[Steel]:
	var all: Array[Steel] = []
	for piece: Variant in reinforcements + theirs.values():
		if is_instance_valid(piece) and piece is Steel and not piece.is_queued_for_deletion():
			all.append(piece)
	return all


func _pack(at: Vector3) -> Array:
	var spot := _zone.to_local(at)
	return [snappedf(spot.x, 0.001), snappedf(spot.y, 0.001), snappedf(spot.z, 0.001)]


func _tell_friends(words: Dictionary) -> void:
	if Net.is_online():
		Net.send(words)


func _say_of(piece: Node3D, words: Dictionary) -> void:
	if piece.has_meta(&"number"):
		tell.call(words.merged({"t": Desk.OP, "n": piece.get_meta(&"number")}))


func _say_what(piece: Node3D, what: int, index: int, way := Vector3.ZERO) -> void:
	if not _hearing:
		_say_of(piece, {"w": what, "o": piece.get_meta(&"owner", Net.local_id), "i": index, "v": [way.x, way.y, way.z]})


func _tell_gone(piece: Node3D, why: int) -> void:
	_say_what(piece, Desk.What.GONE, why)


func _on_plank_broken(wall: Planks, index: int) -> void:
	_say_what(wall, Desk.What.BOARD, index)


func _on_shattered(wall: Planks) -> void:
	_say_what(wall, Desk.What.GONE, Desk.Why.BROKEN)


func _tell_of(piece: Node3D) -> void:
	if not piece.has_meta(&"number"):
		_numbers += 1
		piece.set_meta(&"number", _numbers)
	piece.set_meta(&"told", Net.is_online())
	var kind := Desk.Piece.PLANKS if piece is Planks else Desk.Piece.STEEL if piece is Steel else Desk.Piece.CHARGE if piece is Charge else Desk.Piece.CAMERA
	var boards := 0
	if piece is Planks:
		for plank in piece.planks:
			boards |= int(plank.broken) << plank.index
	var size: Vector2 = piece.size if "size" in piece else Vector2.ONE
	_say_of(piece, {"w": Desk.What.PUT, "k": kind, "p": _pack(piece.global_position), "y": piece.global_rotation.y, "s": [size.x, size.y], "b": boards, "c": piece is Cam and piece.on_ceiling, "d": piece is Cam and piece.dead})


## What was put up alone, or before the connection was lost, is told of once its owner is beside it.
func _tell_the_rest() -> void:
	if not Net.is_online():
		return
	for key: String in theirs.keys():
		if _their_piece(key) == null:
			theirs.erase(key)
	var left := TELL_AT_ONCE
	for piece: Variant in barricades + reinforcements + charges + cameras:
		if is_instance_valid(piece) and not piece.get_meta(&"told", false) and piece.global_position.distance_to(_player.global_position) < Desk.NEAR:
			_tell_of(piece)
			left -= 1
			if left == 0:
				break
	# Without a server nobody says that somebody has left.
	if not Net.using_dedicated:
		for key: String in theirs.keys():
			if not _world.remotes.has(int(key.get_slice(" ", 0))):
				_clear(key)


func _on_entered(_online: bool) -> void:
	for key: String in theirs.keys():
		_clear(key)
	for piece: Variant in barricades + reinforcements + charges + cameras:
		if is_instance_valid(piece):
			piece.set_meta(&"told", false)


func _on_peer_joined() -> void:
	if not Net.using_dedicated:
		for piece: Variant in barricades + reinforcements + charges + cameras:
			if is_instance_valid(piece):
				piece.set_meta(&"told", false)


func _clear(key: String) -> void:
	var piece: Variant = theirs.get(key)
	theirs.erase(key)
	if is_instance_valid(piece) and not piece.is_queued_for_deletion():
		piece.take_down()


func _on_net_message(from: int, data: Dictionary) -> void:
	match data.get("t"):
		Desk.OP:
			if not Net.using_dedicated and (not _world.remotes.has(from) or not _limits.may(from)):
				return
			var word := Desk.checked(data, from)
			if word and (Net.using_dedicated or _is_fair(from, word)):
				follow(word)
		Desk.ALL:
			if from == 0 and Net.using_dedicated:
				_take_all(data)


## Between players without a server, each game sees to it that nobody takes liberties.
func _is_fair(from: int, word: Dictionary) -> bool:
	if word["w"] == Desk.What.PUT:
		return theirs.keys().filter(func(key: String) -> bool: return int(key.get_slice(" ", 0)) == from).size() < 25
	return word["o"] == from or word["w"] != Desk.What.GONE or word["i"] == Desk.Why.BROKEN


func _take_all(data: Dictionary) -> void:
	if data.get("rows") is Array:
		for row: Variant in data["rows"]:
			var word := Desk.checked(row, int(row.get("o", 0))) if row is Dictionary else {}
			if word:
				follow(word, true)
	if data.get("holes") is Array:
		for row: Variant in data["holes"]:
			if row is Array and row.size() == 5:
				var wall := Soft.find(self, _zone.to_global(Vector3(row[0], row[1], row[2])))
				if wall:
					_open_quietly(wall, _zone.to_global(Vector3(row[0], row[1], row[2])))


## A friend or the server said this. `quiet` is for what was so before this player came.
func follow(word: Dictionary, quiet := false) -> void:
	var own: bool = int(word["o"]) == Net.local_id
	var key := Desk.key_of(word["o"], word["n"])
	var piece := _own_piece(word["n"]) if own else _their_piece(key)
	# What breaks here makes its noise where the infected are run, told by whoever broke it.
	var told := WorldStimuli.told
	WorldStimuli.told = Callable()
	_hearing = true
	match word["w"]:
		Desk.What.PUT:
			if piece == null and not own:
				_put_theirs(key, word, quiet)
		Desk.What.BOARD:
			if piece is Planks and not piece.gone and not piece.planks[word["i"]].broken:
				if _is_seen(piece):
					var plank: Planks.Plank = piece.planks[word["i"]]
					plank.give_way()
					piece._on_plank_broken(plank, plank.aim_center(), Vector3.ZERO)
				else:
					piece.lose(word["i"])
		Desk.What.GONE:
			if piece is Cam and word["i"] == Desk.Why.BROKEN:
				piece.strike(piece.global_position, Vector3.ZERO, 1e3, &"shot")
			elif piece is Planks and word["i"] == Desk.Why.BROKEN and _is_seen(piece):
				piece.breach()
			elif own:
				if piece is Planks:
					piece.take_down()
			else:
				_clear(key)
		Desk.What.BLAST:
			if not own:
				_clear(key)
				_follow_blast(word)
	if _their_piece(key) == null:
		theirs.erase(key)
	_hearing = false
	WorldStimuli.told = told


func _is_seen(piece: Node3D) -> bool:
	return piece.global_position.distance_to(_player.global_position) < SEEN


func _follow_blast(word: Dictionary) -> void:
	var at := _zone.to_global(Desk.spot_of(word))
	var ahead := WorldNet.vec3(word["v"]).limit_length(1.0)
	var wall := Soft.find(self, at) if word["h"] else null
	if at.distance_to(_player.global_position) > SEEN:
		if wall:
			_open_quietly(wall, at)
		return
	if wall:
		_open(wall, at, ahead)
	_show_blast(at, ahead, word["r"] == 2, word["r"] == 1)


func _open_quietly(wall: Node3D, at: Vector3) -> void:
	if wall.is_in_group(Soft.BOARDS):
		Soft.drop_boards(wall)
	else:
		Soft.cut(wall as StaticBody3D, at)
		_bring_down(at)


func _their_piece(key: String) -> Node3D:
	var piece: Variant = theirs.get(key)
	return piece if is_instance_valid(piece) and not piece.is_queued_for_deletion() else null


func _own_piece(number: int) -> Node3D:
	for piece: Variant in barricades + reinforcements + charges + cameras:
		if is_instance_valid(piece) and piece.get_meta(&"number", 0) == number:
			return piece
	return null


func _put_theirs(key: String, word: Dictionary, quiet: bool) -> void:
	var made: Node3D
	var size := Vector2(word["s"][0], word["s"][1])
	var cue := "hammer"
	match word["k"]:
		Desk.Piece.PLANKS:
			made = Planks.new()
			made.setup(size, debris)
			made.plank_broken.connect(_on_plank_broken)
			made.shattered.connect(_on_shattered)
		Desk.Piece.STEEL:
			made = Steel.new()
			made.setup(size)
			cue = "steel"
		Desk.Piece.CHARGE:
			made = Charge.new()
			made.only_shown = true
			made.setup(null)
			cue = "arm"
		Desk.Piece.CAMERA:
			made = Cam.new()
			made.setup("CAM", word["c"])
			made.set_grid_powered(grid_powered)
			made.destroyed.connect(func(which: Cam) -> void: _tell_gone(which, Desk.Why.BROKEN))
	made.set_meta(&"owner", int(word["o"]))
	made.set_meta(&"number", int(word["n"]))
	_stand(made, Transform3D(Basis(Vector3.UP, word["y"]), _zone.to_global(Desk.spot_of(word))))
	theirs[key] = made
	if made is Planks:
		for i in Desk.BOARDS:
			if int(word["b"]) & 1 << i:
				made.lose(i)
	elif made is Cam and word["d"]:
		made.strike(made.global_position, Vector3.ZERO, 1e3, &"shot")
	if not quiet and _is_seen(made):
		Parts.play(cue, made.global_position)


# The CCTV pad

## Whoever has put up a camera carries it.
func has_pad() -> bool:
	return not cameras.is_empty()


func open_pad() -> void:
	take_out("")
	viewer.open()


# The interact key

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	var what := ""
	if viewer.is_open() or _busy():
		pass
	elif rappel.holds(_player):
		what = rappel.offer()
		if what != "" and pressed and _offered == what and not rappel.use():
			hud.toast("The way in is blocked", Parts.HAZARD)
	elif free and can_use():
		what = _use(pressed)
	# Only what was already on offer is used, so one press never does two things.
	_offered = what
	hud.offer(key if what != "" else "", what)


func offered() -> String:
	return hud.offered()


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
	var look := Aim.new(_player)
	rappel.weigh(look, _player)
	for list: Array in [barricades, reinforcements, cameras]:
		for piece: Variant in list:
			if is_instance_valid(piece):
				look.thing(piece, piece)
	var found: Variant = look.take()
	if found is Dictionary:
		var anchor: Dictionary = found
		var words := "Rappel Down" if (anchor["building"] as Node3D).to_local(_player.global_position).y > 2.0 else "Climb the Rope"
		if pressed and _offered == words:
			rappel.attach(_player, anchor)
			return ""
		return words
	if found == null:
		return ""
	var own: Node3D = found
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


func take_down(piece: Node3D) -> void:
	if piece is Cam:
		cameras.erase(piece)
		viewer.forget(piece)
		_tell_gone(piece, Desk.Why.TAKEN)
		_refund("camera", 0.0 if piece.dead else BACK, "Camera taken down")
	else:
		if piece is Planks:
			barricades.erase(piece)
		elif piece is Steel:
			reinforcements.erase(piece)
		_tell_gone(piece, Desk.Why.TAKEN)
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
	var pad := Controller.in_hand()
	var keys := "[D-Down] Next  [RT] Place  [LT] Put away" if pad else "[L] Next  [LMB] Place  [RMB] Put away"
	if kit == "charge" and armed() > 0:
		keys += "  [X] Detonate" if pad else "  [J] Detonate"
	elif kit == "camera" and has_pad():
		keys += "  [X] CCTV" if pad else "  [C] CCTV"
	_pill.text = "%s  ·  %d Scrap (have %d)  ·  %d/%d\n%s    %s" % [spec["label"], spec["cost"], scrap(), _count(kit), spec["most"], spec["hint"], keys]
