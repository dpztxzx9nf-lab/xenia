extends Node3D
## Gadgets for the open world: molotovs, frag grenades, stick-on C4 and tripwire flares. This
## holds the pouch, hears the keys, puts gadgets into the world and settles what they do to it.
##
## On foot, G throws or places the gadget that is chosen, 5 goes on to the next one, and J sets
## off every C4 charge. With an empty pouch G is left alone, and pings as it always did. On a
## controller: hold aim, then right on the D-pad to use, left for the next, left held for the C4.
##
## Each player's own game keeps its own gadgets, as with the fuel barrels. What they do to a zombie
## goes the same way as that player's shots, so whoever runs the zombies settles it. Friends are
## told of every throw and of what became of it, and see and hear it: see friends_throws.gd.

const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Save := preload("res://scripts/throwables/throwables_save.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const Molotov := preload("res://scripts/throwables/molotov_cocktail.gd")
const Fire := preload("res://scripts/throwables/fire_patch.gd")
const Frag := preload("res://scripts/throwables/frag_grenade.gd")
const Smoke := preload("res://scripts/throwables/smoke_grenade.gd")
const Charge := preload("res://scripts/throwables/c4_charge.gd")
const Tripwire := preload("res://scripts/throwables/tripwire_flare.gd")
const Blast := preload("res://scripts/throwables/gadget_blast.gd")
const BlastWave := preload("res://scripts/blast_wave.gd")
const GadgetPickup := preload("res://scripts/throwables/gadget_pickup.gd")
const Hud := preload("res://scripts/throwables/throwables_hud.gd")
const CrateMeshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Zombie := preload("res://scripts/zombie.gd")
const ThrowHold := preload("res://scripts/throwables/throw_hold.gd")
const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Shared := preload("res://scripts/coop/shared_throws.gd")
const FriendsThrows := preload("res://scripts/throwables/friends_throws.gd")
const What := Shared.What

const USE_KEY := KEY_G
const CYCLE_KEY := KEY_5
const BLOW_KEY := KEY_J
const PAD_USE := JOY_BUTTON_DPAD_RIGHT
const PAD_CYCLE := JOY_BUTTON_DPAD_LEFT
const PAD_HOLD := 0.45  # Seconds on it that set off the C4 instead.

const COOLDOWN := 0.6
const MOST_FIRES := 4
const MOST_CHARGES := 8
const MOST_WIRES := 6
const STAGGER := 0.14  # Seconds between two charges set off together.
const CHAIN_DELAY := 0.15  # As from one fuel barrel to the next.
const CHAIN_STEP := 0.05

## `damage` is in zombie health: a walker has 3, a brute 13. `edge` is the share left at the rim.
## `noise` is how far zombies hear it; a rifle is heard from 75 metres.
const FRAG_BLAST := {"radius": 6.5, "damage": 7.0, "edge": 0.25, "push": 9.5, "wear": 26.0, "noise": 130.0, "cue": "bang"}
const C4_BLAST := {"radius": 7.5, "damage": 18.0, "edge": 0.3, "push": 13.0, "wear": 48.0, "noise": 170.0, "cue": "boom"}
const COVER := 0.35  # What a wall in between lets through.
const BLASTS := 4

const BURN_BITE := 0.45  # Every half second in the fire...
const BURN_AFTER := 3.0  # ...and for this long after leaving it.

const WIRE_NEAR := 1.0
const WIRE_FAR := 3.2
const WIRE_REACH := 2.7  # Further than this to either side there is no wall to tie it to.
const WIRE_OPEN := 1.6
const WIRE_LEAST := 0.8
const WIRE_STEP := 0.9  # The most that one stake may stand over the other.

const ALERT_RANGE := 160.0
const BREACH_AGAIN := 1000  # Milliseconds between two breaches heard from one friend.

## A bottle, or what caught from it, has begun to burn there.
signal lit(fire: Fire)

var counts: Dictionary[String, int] = {}
var selected: String = Gadgets.ORDER[0]
var fires: Array[Fire] = []
var charges: Array[Charge] = []
var wires: Array[Tripwire] = []
var pickups: Array[GadgetPickup] = []
var hud: Hud
var friends: FriendsThrows
## Takes what is told of a throw. Friends hear it, unless a check listens instead.
var tell: Callable = _tell_friends
## The arm that is drawn back while the key is held.
var hold: ThrowHold
## Its own dice, so a check can ask for the same find twice.
var dice := RandomNumberGenerator.new()
var wait := 0.0

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _blasts: Array[Blast] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _burning: Dictionary[int, float] = {}  # Zombies, by instance id, out of the fire but still alight.
var _burn_wait := 0.0
var _look_wait := 0.0
var _pad_held := -1.0
var _heard_from: Dictionary[int, int] = {}
var _limits := Shared.new()
var _numbers := 0  # What was thrown so far. Each has its number, for whoever is told of it.


static func install(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(world, zone, player)
	world.add_child(made)
	return made


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "Throwables"
	_world = world
	_zone = zone
	_player = player
	dice.randomize()


func _ready() -> void:
	for id in Gadgets.ORDER:
		counts[id] = 0
	hud = Hud.new()
	hud.setup(self, _player)
	add_child(hud)
	friends = FriendsThrows.new()
	friends.setup(self)
	add_child(friends)
	hold = ThrowHold.new()
	hold.player = _player
	hold.ground = _ground_at
	add_child(hold)
	_player.throw_hold = hold
	for i in BLASTS:
		var blast := Blast.new()
		add_child(blast)
		_blasts.append(blast)
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for cue in Sounds.LOOPS:
			Sounds.loop(cue)
		for i in 10:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			add_child(voice)
			_voices.append(voice)
	var fake: Variant = _world.get("no_fake")
	if is_instance_valid(fake):
		for box: Node3D in fake.containers:
			box.searched.connect(_on_searched)
	if not Net.message.is_connected(_on_net_message):
		Net.message.connect(_on_net_message)
	_warm_up()
	restore()


## Draw every coat once, a few millimetres wide, so the first throw does not wait for shaders.
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var speck := QuadMesh.new()
	speck.size = Vector2(0.004, 0.004)
	var red := Color("FF2418")
	for coat: Material in [Blast.Meshes.paint(), Blast.Meshes.flame(), Blast.Meshes.hot(red, 2.0), Blast.Meshes.halo(red, 2.0), _blasts[0]._coats[0], ThrowHold.arc_coat()]:
		var shown := MeshInstance3D.new()
		shown.mesh = speck
		shown.material_override = coat
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.custom_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
		add_child(shown)
		shown.global_position = _player.global_position + Vector3.DOWN * 3.0


func _exit_tree() -> void:
	save()


## The floating origin moved. The stakes have to be solid there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for trap: Tripwire in _live_wires() + friends.wires():
		for stake in trap.stakes:
			stake.force_update_transform()


# The pouch

## Puts in as many as fit, and says how many that was.
func add(id: String, n := 1) -> int:
	if not Gadgets.is_one(id):
		return 0
	var room := mini(n, Gadgets.most_of(id) - counts[id])
	if room <= 0:
		return 0
	if counts[selected] == 0:
		selected = id
	counts[id] += room
	save()
	return room


func total() -> int:
	var sum := 0
	for id in counts:
		sum += counts[id]
	return sum


## On to the next kind there is any of.
func cycle() -> String:
	var at := Gadgets.ORDER.find(selected)
	for step in range(1, Gadgets.ORDER.size() + 1):
		var id := Gadgets.ORDER[(at + step) % Gadgets.ORDER.size()]
		if counts[id] > 0:
			selected = id
			break
	save()
	return selected


func select(id: String) -> void:
	if Gadgets.is_one(id):
		selected = id


func save() -> bool:
	return Save.write(Save.owner_key(), counts, selected)


func restore() -> void:
	var kept := Save.read(Save.owner_key())
	for id in Gadgets.ORDER:
		counts[id] = int(kept["counts"].get(id, 0))
	selected = kept["selected"]


# The keys

## On foot, on their feet, and not busy with a menu, the map, a wall or the chat.
func can_use() -> bool:
	return _hands_free() and _player.is_physics_processing() and _player.traversal == null and not bool(_player.get("fortify_lock"))


## The remote works from a vehicle too.
func _hands_free() -> bool:
	return _player != null and not _player.dying and _player.health > 0.0 and not Boot.map_open \
			and not _player.chat_controls_locked and not _player.match_controls_locked and not _player.overlay_locked and _player.get("in_match") != true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if not event.pressed and event.physical_keycode == USE_KEY and hold.is_held():
			hold.let_go()
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed) and not _is_bound(event) and _press(event.physical_keycode):
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and _pad(event):
		get_viewport().set_input_as_handled()


func _press(key: int) -> bool:
	match key:
		USE_KEY:
			if total() > 0 and can_use():
				draw_back()
				return true
		CYCLE_KEY:
			if hold.is_held():
				hold.drop()
				return true
			if total() > 0 and can_use():
				cycle()
				_say("click")
				return true
		BLOW_KEY:
			if armed() > 0 and _hands_free():
				detonate()
				return true
	return false


## While aiming, the D-pad's light and flare are for gadgets, if there are any.
func _pad(event: InputEventJoypadButton) -> bool:
	if event.button_index == PAD_USE and not event.pressed and hold.is_held():
		hold.let_go()
		return true
	if event.button_index == PAD_CYCLE and not event.pressed and _pad_held >= 0.0:
		_pad_held = -1.0
		if total() > 0 and can_use():
			cycle()
			_say("click")
		return true
	if not event.pressed or not Input.is_action_pressed("weapon_aim") or not can_use() or total() + armed() == 0:
		return false
	if event.button_index == PAD_USE and total() > 0:
		draw_back()
		return true
	if event.button_index == PAD_CYCLE and wants_pad_cycle():
		_pad_held = 0.0
		return true
	return false


## Whether aiming and left on the D-pad is for these: to change kinds, or to set off a charge.
## Otherwise it is the scout drone's.
func wants_pad_cycle() -> bool:
	return armed() > 0 or counts.values().filter(func(count: int) -> bool: return count > 0).size() > 1


# Someone who has put one of their own controls on G, 5 or J keeps it.
func _is_bound(event: InputEvent) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


# Using them

## The key is down: draw the arm back with the chosen gadget. It is thrown when the key comes up.
## A tripwire is placed at once.
func draw_back() -> void:
	if wait > 0.0 or hold.busy():
		return
	if counts[selected] == 0:
		cycle()
	var flight: Array = {"molotov": [Molotov.SPEED, Molotov.LIFT], "frag": [Frag.SPEED, Frag.LIFT], "c4": [Charge.SPEED, Charge.LIFT], "smoke": [Frag.SPEED, Frag.LIFT]}.get(selected, [])
	if flight.is_empty() or selected == "c4" and _live_charges().size() >= MOST_CHARGES:
		use()
		return
	var id := selected
	if hold.begin(Meshes.mesh_of(id), Meshes.paint(), flight[0], flight[1], func() -> void: _throw_drawn(id)) and id in ["frag", "smoke"]:
		_play("pin", _hand())


func _throw_drawn(id: String) -> void:
	if counts[id] > 0 and can_use():
		selected = id
		use()


## Throws or places the chosen gadget, or the next kind there is. Returns it, or null.
func use() -> Node3D:
	if wait > 0.0 or total() == 0:
		return null
	if counts[selected] == 0:
		cycle()
	var made: Node3D = null
	match selected:
		"molotov": made = throw_molotov()
		"frag": made = throw_frag()
		"c4": made = throw_charge()
		"tripwire": made = place_wire()
		"smoke": made = throw_smoke()
	if made == null:
		return null
	wait = COOLDOWN
	counts[selected] -= 1
	if counts[selected] == 0:
		cycle()
	save()
	return made


func _aim() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return -(camera.global_basis if camera else _player.global_basis).z


func _hand() -> Vector3:
	return hold.hand_at()


func _ground_at(at: Vector3) -> float:
	var spot := _zone.to_local(at)
	return _zone.global_position.y + float(_zone.floor_at(spot))


## `way` is where to, or zero for where the player looks.
func _launch(thing: Node3D, what: int, speed: float, lift: float, way: Vector3) -> void:
	add_child(thing)
	var skip: Array[RID] = [_player.get_rid()]
	var aim := way if way != Vector3.ZERO else _aim()
	thing.launch(_hand(), aim.normalized() * speed + Vector3.UP * lift + _player.velocity * 0.5, _ground_at, skip)
	_tell(what, thing, thing.global_position, thing.velocity)
	WorldSfx.play_3d("melee_swing_light", _hand(), -14.0, 20.0)
	# Thrown by the key, the arm is already on its way.
	if hold.age < 0.0 and _player and _player.has_method("act"):
		_player.act("throw")


func throw_molotov(way := Vector3.ZERO) -> Molotov:
	var bottle := Molotov.new()
	bottle.shattered.connect(func(at: Vector3, normal: Vector3, on: Object) -> void:
		_tell(What.BROKE, bottle, at, normal)
		_on_bottle_shattered(at, normal, on))
	_launch(bottle, What.BOTTLE, Molotov.SPEED, Molotov.LIFT, way)
	return bottle


func throw_frag(way := Vector3.ZERO) -> Frag:
	var frag := Frag.new()
	frag.ticked.connect(func(at: Vector3) -> void: _play("tick", at))
	frag.bounced.connect(func(at: Vector3, speed: float) -> void:
		_play("clink", at, linear_to_db(clampf(speed / 7.0, 0.15, 1.0)))
		WorldStimuli.sound(WorldStimuli.Kind.FOOTSTEP, at, 9.0, frag))
	frag.went_off.connect(func(at: Vector3) -> void:
		_tell(What.BURST, frag, at)
		explode(at, FRAG_BLAST))
	_launch(frag, What.FRAG, Frag.SPEED, Frag.LIFT, way)
	if hold.age < 0.0:
		_play("pin", _hand())
	return frag


func throw_smoke(way := Vector3.ZERO) -> Smoke:
	var can := new_smoke()
	can.went_off.connect(func(at: Vector3) -> void:
		_tell(What.SMOKED, can, at)
		_play("smoke", at))
	_launch(can, What.SMOKE, Frag.SPEED, Frag.LIFT, way)
	if hold.age < 0.0:
		_play("pin", _hand())
	return can


func new_smoke() -> Smoke:
	var can := Smoke.new()
	can.viewer = _player
	can.bounced.connect(func(at: Vector3, speed: float) -> void: _play("clink", at, linear_to_db(clampf(speed / 7.0, 0.15, 1.0))))
	return can


func throw_charge(way := Vector3.ZERO) -> Charge:
	if _live_charges().size() >= MOST_CHARGES:
		hud.note("Detonate the planted C4 first")
		return null
	var charge := Charge.new()
	charge.stuck.connect(func(on: Charge) -> void:
		_play("stick", on.global_position)
		_tell(What.STUCK, on, on.global_position, on.normal))
	charge.beeped.connect(func(at: Vector3) -> void: _play("beep", at))
	charge.went_off.connect(func(gone: Charge) -> void:
		charges.erase(gone)
		_tell(What.BLAST, gone, gone.global_position)
		explode(gone.global_position + gone.normal * 0.12, C4_BLAST))
	_launch(charge, What.CHARGE, Charge.SPEED, Charge.LIFT, way)
	charges.append(charge)
	return charge


## Across the way the player looks: from wall to wall in a doorway or an alley, and between two
## stakes a few steps apart where it is open. `ahead` is the way, or zero for the player's.
func place_wire(ahead := Vector3.ZERO) -> Tripwire:
	if _live_wires().size() >= MOST_WIRES:
		hud.note("No more than %d tripwires at once" % MOST_WIRES)
		return null
	var ends := wire_ends(ahead if ahead != Vector3.ZERO else _aim())
	if ends.is_empty():
		hud.note("No room for a tripwire here")
		return null
	return string_wire(ends[0], ends[1])


func string_wire(from: Vector3, to: Vector3) -> Tripwire:
	var trap := Tripwire.new()
	add_child(trap)
	trap.tripped.connect(_on_tripped)
	trap.stretch(from, to)
	wires.append(trap)
	_tell(What.WIRE, trap, from, to - from)
	_play("plant", trap.global_position)
	return trap


## The two places on the floor for the stakes, or nothing.
func wire_ends(aim: Vector3) -> Array[Vector3]:
	var none: Array[Vector3] = []
	var ahead := aim.slide(Vector3.UP)
	if ahead.length() < 0.05:
		ahead = -_player.global_basis.z.slide(Vector3.UP)
	ahead = ahead.normalized()
	# As far off as the player looks at the ground.
	var steep := aim.normalized().y
	var gap := clampf(1.5 * aim.normalized().slide(Vector3.UP).length() / maxf(-steep, 0.001), WIRE_NEAR, WIRE_FAR) if steep < -0.05 else 2.0
	var from := _player.global_position + Vector3.UP * 0.6
	var wall := _wall(from, from + ahead * (gap + 0.4))
	if not wall.is_empty():
		gap = from.distance_to(wall["position"]) - 0.4
		if gap < 0.5:
			return none
	var middle := _floor(from + ahead * gap)
	if not middle.is_finite():
		return none
	var side := ahead.cross(Vector3.UP).normalized()
	var ends: Array[Vector3] = []
	for way: Vector3 in [-side, side]:
		var out := middle + Vector3.UP * Tripwire.WIRE_HEIGHT
		var post := _wall(out, out + way * WIRE_REACH)
		var reach := WIRE_OPEN if post.is_empty() else maxf(out.distance_to(post["position"]) - 0.05, 0.0)
		var foot := _floor(out + way * reach)
		if not foot.is_finite() or absf(foot.y - middle.y) > WIRE_STEP:
			return none
		ends.append(foot)
	return ends if ends[0].distance_to(ends[1]) >= WIRE_LEAST and absf(ends[0].y - ends[1].y) <= WIRE_STEP else none


func _wall(from: Vector3, to: Vector3) -> Dictionary:
	return _ray(from, to, true)


## The floor under a place, or INF where there is none to stand a stake in.
func _floor(at: Vector3) -> Vector3:
	var hit := _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 2.2, true)
	return hit["position"] if not hit.is_empty() and hit["normal"].y > 0.7 else Vector3.INF


## What stands in the way, leaving out the player and, for `still`, whatever can walk or drive off.
func _ray(from: Vector3, to: Vector3, still := false) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	var skip: Array[RID] = [_player.get_rid()]
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not still or hit["collider"] is StaticBody3D:
			return hit
		skip.append(hit["rid"])
	return {}


# C4

func _live_charges() -> Array[Charge]:
	charges = charges.filter(func(charge: Variant) -> bool: return is_instance_valid(charge) and not charge.gone)
	return charges


## How many are planted and wait for the remote.
func armed() -> int:
	return _live_charges().filter(func(charge: Charge) -> bool: return charge.planted and charge.countdown < 0.0).size()


## Sets off everything that is planted, one after another. Says how many that was.
func detonate() -> int:
	var count := 0
	for charge in _live_charges():
		if charge.planted and charge.countdown < 0.0:
			charge.detonate(STAGGER * count)
			count += 1
	if count > 0:
		_say("click")
	return count


# Tripwires

func _live_wires() -> Array[Tripwire]:
	wires = wires.filter(func(trap: Variant) -> bool: return is_instance_valid(trap) and not trap.is_queued_for_deletion())
	return wires


func _on_tripped(trap: Tripwire, _zombie: Node3D) -> void:
	_tell(What.TRIPPED, trap, trap.global_position, trap.stakes[1].global_position - trap.stakes[0].global_position)
	_play("snap", trap.global_position)
	_play("pop", trap.global_position)
	warn(trap.global_position)
	if not Net.is_online():
		return
	if not Net.using_dedicated:
		Net.send({"t": "ow_breach", "p": WorldNet.pack_vec3(trap.global_position + _frame())})
	else:
		# The shared server passes on pings, so friends there get a danger mark over the gap.
		var pings: Variant = _world.get("live_pings")
		if is_instance_valid(pings):
			pings._send(trap.global_position, "danger")


## Tell this player that a wire was cut there, unless it is too far off to matter.
func warn(at: Vector3, whose := "") -> bool:
	if at.distance_to(_player.global_position) > ALERT_RANGE:
		return false
	var spot := _zone.to_local(at)
	hud.breach(at - global_position, Places.title_at(spot.x, spot.z), whose)
	_say("alarm")
	return true


func _frame() -> Vector3:
	return _zone.frame


## `thing` keeps the number that friends know it by.
func _tell(what: int, thing: Node3D, at: Vector3, way := Vector3.ZERO) -> void:
	if not thing.has_meta(&"number"):
		_numbers += 1
		thing.set_meta(&"number", _numbers)
	tell.call({"t": Shared.OP, "w": what, "n": thing.get_meta(&"number"), "p": WorldNet.pack_vec3(at + _frame()), "v": WorldNet.pack_vec3(way)})


## A rock, a can or a noisemaker of stealth_decoys.gd has left the hand.
func tell_of_decoy(decoy: FriendsThrows.Decoy) -> void:
	_tell(Shared.DECOYS.find_key(decoy.kind), decoy, decoy.global_position, decoy.velocity)


## Lightning is about to strike here.
func tell_of_bolt(at: Vector3) -> void:
	tell.call({"t": Shared.OP, "w": What.BOLT, "n": 0, "p": WorldNet.pack_vec3(at + _frame()), "v": [0, 0, 0]})


func _tell_friends(words: Dictionary) -> void:
	if Net.is_online():
		Net.send(words)


## A friend threw something, or it broke, stuck or went off.
func _on_friends_throw(from: int, data: Dictionary) -> void:
	var others: Variant = _world.get("remotes")
	var friend: Variant = others.get(from) if others is Dictionary else null
	if not is_instance_valid(friend) or not friend.got_state or not Net.using_dedicated and not _limits.may(from):
		return
	var good := Shared.checked(data, friend.global_position + _frame())
	if good.is_empty():
		return
	var at := WorldNet.vec3(good["p"]) - _frame()
	if at.distance_to(_player.global_position) <= Shared.SHOWN:
		friends.show_it(from, friend as Node as CollisionObject3D, good, at)


func _on_net_message(from: int, data: Dictionary) -> void:
	if String(data.get("t", "")) == Shared.OP:
		_on_friends_throw(from, data)
		return
	if String(data.get("t", "")) != "ow_breach" or Net.using_dedicated:
		return
	var friends: Variant = _world.get("remotes")
	var now := Time.get_ticks_msec()
	if friends is not Dictionary or not friends.has(from) or now < int(_heard_from.get(from, 0)):
		return
	var shared := WorldNet.vec3(data.get("p"))
	if not shared.is_finite():
		return
	_heard_from[from] = now + BREACH_AGAIN
	warn(shared - _frame(), String(_world._survivor_name(from)))


# Fire

func _on_bottle_shattered(at: Vector3, normal: Vector3, on: Object) -> void:
	show_shatter(at, normal)
	WorldStimuli.crash(at, 30.0)
	if on is Node3D and (on as Node3D).is_in_group("zombies"):
		_burning[on.get_instance_id()] = BURN_AFTER
	elif on is Node3D and (on as Node3D).is_in_group("breakable"):
		on.strike(at, -normal, 1.0, &"shot")
	lit.emit(ignite(floor_under(at, normal)))


## Something in a room has caught from the fire beside it. Friends see that as well.
func kindle(at: Vector3) -> void:
	_play("ignite", at, -6.0)
	_tell(What.KINDLED, ignite(at), at, Vector3.UP)


## The glass and the first flames of a bottle.
func show_shatter(at: Vector3, normal: Vector3) -> void:
	_play("glass", at)
	_play("ignite", at)
	var pool := Pool.of(get_parent())
	if pool:
		for i in 30:
			var out := (normal * 0.7 + _any_way()).normalized()
			pool.piece(Pool.Kind.CHIP, at + normal * 0.05, out * randf_range(1.5, 6.0), Color("5E9455") if i % 3 else Color("A9CF9C"), randf_range(0.012, 0.035), randf_range(0.5, 1.0), 10.0, 0.5, 2.0)
		for i in 14:
			pool.piece(Pool.Kind.PUFF, at + normal * 0.1, (normal * 0.5 + _any_way()) * randf_range(1.5, 4.5), [Color("FFC23D"), Color("FF8A22"), Color("E2501A")][i % 3], randf_range(0.16, 0.36), randf_range(0.25, 0.5), -1.5, 4.0)


## What runs down a wall, or off whoever was hit, burns on the floor below.
func floor_under(at: Vector3, normal: Vector3) -> Vector3:
	var floor_at := _floor(at + normal * 0.25)
	if not floor_at.is_finite():
		var below := _ray(at + normal * 0.25, at + normal * 0.25 + Vector3.DOWN * 12.0, true)
		floor_at = below["position"] if not below.is_empty() else at
	return floor_at


func ignite(at: Vector3) -> Fire:
	fires = fires.filter(func(old: Variant) -> bool: return is_instance_valid(old) and old.is_burning())
	if fires.size() >= MOST_FIRES:
		fires.pop_front().douse()
	var fire := Fire.new()
	fire.rain = rain
	fire.scorched.connect(_on_scorched)
	add_child(fire)
	fire.light_up(at)
	fires.append(fire)
	return fire


## How hard it rains on this player, from 0 to 1.
func rain() -> float:
	var sky: Variant = _zone.get("atmosphere")
	if is_instance_valid(sky) and is_instance_valid(sky.climate):
		return sky.climate.rain_intensity
	return WorldStimuli.rain


func _on_scorched(zombie: Node3D) -> void:
	_burning[zombie.get_instance_id()] = BURN_AFTER


func is_alight(zombie: Node3D) -> bool:
	return _burning.has(zombie.get_instance_id())


func _tick_burning(delta: float) -> void:
	_burn_wait -= delta
	if _burn_wait > 0.0:
		return
	_burn_wait += Fire.BITE
	for id: int in _burning.keys():
		var zombie := instance_from_id(id) as CharacterBody3D
		if zombie == null or zombie.get("dead") == true or zombie.is_queued_for_deletion():
			_burning.erase(id)
			continue
		_burning[id] -= Fire.BITE
		_lick(zombie)
		# A burn is no blow: it does not push, whatever gun is in hand.
		var pace: Vector3 = zombie.velocity
		_hurt(zombie, BURN_BITE, Zombie.Zone.BODY)
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			zombie.velocity = pace
		if _burning[id] <= 0.0:
			_burning.erase(id)


func _lick(zombie: Node3D) -> void:
	var pool := Pool.of(get_parent())
	if pool == null or zombie.global_position.distance_to(_player.global_position) > 90.0:
		return
	for i in 7:
		var at := zombie.global_position + Vector3(randf_range(-0.25, 0.25), randf_range(0.3, 1.6), randf_range(-0.25, 0.25))
		pool.piece(Pool.Kind.PUFF, at, Vector3(randf_range(-0.3, 0.3), randf_range(0.8, 1.7), randf_range(-0.3, 0.3)), [Color("FFC23D"), Color("FF8A22"), Color("E2501A")][i % 3], randf_range(0.09, 0.19), randf_range(0.3, 0.55), -1.8, 1.5)
	pool.smoke(zombie.global_position + Vector3.UP * 1.7, Vector3.UP * 1.4, Color("2B2624"), 0.3, 0.9, 0.3)


## The same road as this player's shots. True if it landed.
func _hurt(zombie: Node, amount: float, zone: int) -> bool:
	if _player.match_hit.is_valid():
		return bool(_player.match_hit.call(zombie, amount, zone))
	if not zombie.has_method("take_hit"):
		return false
	zombie.take_hit(amount, zone)
	return true


# Blasts

## Everything a blast does, at a place in the scene.
func explode(at: Vector3, plan: Dictionary) -> void:
	plan = plan.duplicate()
	plan["radius"] = float(plan["radius"]) * SkillTrees.modifier("blast_radius_mult")
	plan["damage"] = float(plan["damage"]) * SkillTrees.modifier("blast_damage_mult")
	var radius: float = plan["radius"]
	_flash(at, radius)
	_play(plan["cue"], at)
	WorldStimuli.crash(at, float(plan["noise"]) * WorldStimuli.shot_scale())
	_shake(at, radius)
	BlastWave.push(self, at, radius)
	# Glass and planks give way first, so they are no cover.
	_break_near(at, radius, plan["damage"])
	_light_barrels(at, radius)
	_wear_vehicles(at, radius, plan["wear"])
	_hurt_near(at, plan)
	var wreck: Variant = _world.get_node_or_null("WorldDestruction") if _world else null
	if is_instance_valid(wreck) and wreck.has_method("try_breach_at"):
		wreck.try_breach_at(at, radius, float(plan["damage"]))


## Only what is seen and heard of one that somebody else reckons up.
func show_blast(at: Vector3, radius: float, cue := "boom") -> void:
	_flash(at, radius)
	_play(cue, at)
	_shake(at, radius)
	BlastWave.push(self, at, radius)


func _flash(at: Vector3, radius: float) -> void:
	var free: Blast = _blasts[0]
	for blast in _blasts:
		if not blast.busy:
			free = blast
			break
	_blasts.erase(free)
	_blasts.append(free)
	free.fire(at + Vector3.UP * 0.25, radius)


func _break_near(at: Vector3, radius: float, damage: float) -> void:
	for thing: Node3D in get_tree().get_nodes_in_group("breakable"):
		var middle: Vector3 = thing.aim_center()
		if middle.distance_to(at) <= radius:
			thing.strike(middle, middle - at, damage, &"blast")


## Fuel barrels close by go up too, the nearest first.
func _light_barrels(at: Vector3, radius: float) -> void:
	var near: Array[Node3D] = []
	for barrel: Node3D in get_tree().get_nodes_in_group("barrels"):
		if barrel.has_method("light") and float(barrel.get("fuse")) < 0.0 and barrel.aim_center().distance_to(at) <= radius:
			near.append(barrel)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.aim_center().distance_squared_to(at) < b.aim_center().distance_squared_to(at))
	for i in near.size():
		near[i].light(CHAIN_DELAY + CHAIN_STEP * i)


func _wear_vehicles(at: Vector3, radius: float, wear: float) -> void:
	for vehicle: Node3D in get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("aircraft"):
		var gap := vehicle.global_position.distance_to(at)
		if gap < radius and vehicle.has_method("blast_hit"):
			vehicle.blast_hit(wear * (1.0 - 0.7 * gap / radius), at)
		elif gap < radius and vehicle.has_method("apply_vehicle_damage"):
			vehicle.apply_vehicle_damage(wear * (1.0 - 0.7 * gap / radius))


## What is left of a blast this far out, from 1 to `edge`, or 0 beyond its reach.
static func falloff(gap: float, radius: float, edge: float) -> float:
	return lerpf(1.0, edge, gap / radius) if gap <= radius else 0.0


func _hurt_near(at: Vector3, plan: Dictionary) -> void:
	var radius: float = plan["radius"]
	var total := 0.0
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is not CharacterBody3D or zombie.get("dead") == true:
			continue
		var body := zombie as CharacterBody3D
		var gap := body.global_position + Vector3.UP * 0.6 - at
		var share := falloff(gap.length(), radius, plan["edge"])
		if share <= 0.0:
			continue
		var wall := _ray(at + Vector3.UP * 0.25, zombie.aim_center(), true)
		if not wall.is_empty():
			share *= COVER
		zombie.set("hit_from", at)
		if zombie.get("replica") != true:
			var away := gap.slide(Vector3.UP)
			away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT
			body.velocity += (away + Vector3.UP * 0.35) * float(plan["push"]) * share
		var amount: float = plan["damage"] * share
		if _hurt(zombie, amount, Zombie.Zone.BLAST):
			total += amount
	for animal: Node3D in get_tree().get_nodes_in_group("wildlife"):
		var share := falloff(animal.global_position.distance_to(at), radius, plan["edge"])
		animal.set("hit_from", at)
		if share > 0.0 and _hurt(animal, float(plan["damage"]) * share, Zombie.Zone.BLAST):
			total += float(plan["damage"]) * share
	for other: Node3D in get_tree().get_nodes_in_group("rivals"):
		var share := falloff(other.aim_center().distance_to(at), radius, plan["edge"])
		if share <= 0.0 or other.get("dead") == true:
			continue
		if not _ray(at + Vector3.UP * 0.25, other.aim_center(), true).is_empty():
			share *= COVER
		if _hurt(other, float(plan["damage"]) * share, Zombie.Zone.BLAST):
			total += float(plan["damage"]) * share
	if total > 0.0:
		_player._mark_hit(Zombie.Zone.BLAST, total, at)


func _shake(at: Vector3, radius: float) -> void:
	var gap := _player.global_position.distance_to(at)
	var rig: Variant = _player.get("camera_rig")
	if gap < 50.0 and is_instance_valid(rig):
		var kick := clampf(0.07 * radius / maxf(gap, 7.0), 0.0, 0.055)
		rig.add_shake(kick, randf_range(-kick, kick) * 0.45, 7.0)


static func _any_way() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)


# Finds

func _on_searched(box: Searchable) -> void:
	var found := roll_for(["locker", "toolbox", "dumpster"][box.kind])
	if found != "":
		_world.stock.also([found, 1])


## What a container of this sort has in it as well this time, or "".
func roll_for(sort: String) -> String:
	return Gadgets.roll(sort, dice)


## Leave one on the floor for whoever walks up to it. Both places are the scene's.
func drop(id: String, from: Vector3, to: Vector3) -> GadgetPickup:
	var lands := _floor(to)
	if not lands.is_finite() or not _wall(from + Vector3.UP * 0.4, lands + Vector3.UP * 0.6).is_empty():
		var under := _ray(from, from + Vector3.DOWN * 3.0, true)
		lands = lands if lands.is_finite() else (under["position"] if not under.is_empty() else to)
	var pickup := GadgetPickup.new()
	add_child(pickup)
	pickup.setup(id, to_local(from), to_local(lands))
	pickups.append(pickup)
	return pickup


func _collect() -> void:
	pickups = pickups.filter(func(old: Variant) -> bool: return is_instance_valid(old) and not old.is_queued_for_deletion())
	if _player.dying or not _player.is_physics_processing():
		return
	for pickup in pickups:
		var gap := pickup.global_position - _player.global_position
		if not pickup.is_ready() or not GadgetPickup.Pickup.walked_up(pickup, to_local(_player.global_position), Vector2(gap.x, gap.z).length() <= 1.15 and absf(gap.y) <= 1.8):
			pickup.refused = pickup.refused and gap.length() < 3.0
		elif counts[pickup.id] < Gadgets.most_of(pickup.id):
			if pickup.ask.is_valid():
				pickup.ask.call()
			else:
				take(pickup)
		elif not pickup.refused:
			pickup.refused = true
			_toast("No room for another %s" % Gadgets.label_of(pickup.id), Color("9AA7B8"))


func take(pickup: GadgetPickup) -> bool:
	if add(pickup.id) < 1:
		return false
	_toast("+1 %s" % Gadgets.label_of(pickup.id), Gadgets.tint_of(pickup.id))
	WorldSfx.play_pickup(_player.global_position)
	pickup.queue_free()
	return true


func _toast(words: String, tint: Color) -> void:
	var loot: Variant = _world.get("loot")
	if is_instance_valid(loot):
		loot.hud.toast(words, tint)


# Every frame

func _process(delta: float) -> void:
	wait = maxf(0.0, wait - delta)
	if hold.busy() and not (can_use() if hold.is_held() else _hands_free()):
		hold.drop()
	if _pad_held >= 0.0:
		_pad_held += delta
		if _pad_held >= PAD_HOLD:
			_pad_held = -1.0
			detonate()
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.15
		_collect()
		friends.look_after(_world.get("remotes"))


func _physics_process(delta: float) -> void:
	if not _burning.is_empty():
		_tick_burning(delta)


# Sound

func _play(cue: String, at: Vector3, quieter := 0.0) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	var plan: Array = Sounds.VOLUMES[cue]
	voice.stream = Sounds.cue(cue)
	voice.global_position = at
	voice.volume_db = float(plan[0]) + quieter
	voice.max_distance = plan[1]
	voice.unit_size = plan[2]
	voice.pitch_scale = 1.0 if cue in ["beep", "tick"] else randf_range(0.94, 1.06)
	voice.play()


## In the player's own ear.
func _say(cue: String) -> void:
	hud.say(cue)
