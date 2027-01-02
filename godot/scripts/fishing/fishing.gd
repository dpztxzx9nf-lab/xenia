extends Node3D
## Fishing, anywhere there is water. The rod is an item, see field_gear/field_gear.gd. The use key takes it out where the
## player looks at water from the bank, or the gadget wheel does. The attack key casts at the
## crosshair, works the bait, sets the hook and reels; leaning against a fish tires it.
##
##   fish_waters.gd   what swims where, the same for everybody
##   fish_guest.gd    how one fish comes to the bait
##   fish_fight.gd    how it fights
##   fishing_rod.gd   the rod, the line and the bait, held as rod_pose.gd says
##   fish_creel.gd    what was caught, for good
##   angler_guest.gd  the rods of other players
##
## Online each player says in their state what their rod does (see told()), and nobody else has a
## part in it. A fish that one of them hooks is gone for the others.

signal landed(species: String, kilos: float, at: Vector3)

const Aim := preload("res://scripts/aim_use.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Burden := preload("res://scripts/coop/burden.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Marine := preload("res://scripts/water/marine_meshes.gd")
const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")
const Guest := preload("res://scripts/fishing/fish_guest.gd")
const Fight := preload("res://scripts/fishing/fish_fight.gd")
const FishMesh := preload("res://scripts/fishing/fish_mesh.gd")
const Shadows := preload("res://scripts/fishing/fish_shadows.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Rod := preload("res://scripts/fishing/fishing_rod.gd")
const RodPose := preload("res://scripts/fishing/rod_pose.gd")
const Creel := preload("res://scripts/fishing/fish_creel.gd")
const Hud := preload("res://scripts/fishing/fishing_hud.gd")
const FishLog := preload("res://scripts/fishing/fish_log.gd")
const Audio := preload("res://scripts/fishing/fishing_audio.gd")
const Angler := preload("res://scripts/fishing/angler_guest.gd")

enum Phase { AWAY, READY, WIND, FLY, WAIT, FIGHT, SHOW }

const BLUE := Color("8CCBEA")
const NEAREST := 3.0  # Metres to the water that is offered to fish in,
const FARTHEST := 30.0  # and how far a cast goes.
const SEES := 34.0  # Metres round the player in which fish are drawn.
const NOTICES := 9.0  # Metres round the bait in which one may see it.
const DRAWS := 1.7  # Metres a second that the bait is reeled in.
const NEAR_BANK := 2.6
const PACE := 0.62  # Of walking, with the rod out.
const LONELY := 4.5  # Seconds until some fish turns up that nobody had seen.
const TAP := 0.20
const LAY_DOWN := 9.0  # Kilos from where on it is not held up any more.
const HELPS := 4.0  # From this weight on a second pair of hands is of use,
const BESIDE := 2.6  # and from this near.

var world: Node
var zone: Node3D
var player: CharacterBody3D
var waters: Waters
var creel: Creel
var prompt := LootHud.new()
var hud := Hud.new()
var log_view := FishLog.new()
var burden := Burden.new()
var shadows := Shadows.new()
var rod: Rod
var hold := RodPose.Hold.new()
var phase := Phase.AWAY
var bait := "worm"
var lure := Vector3.ZERO  # World metres, as everything here.
var guest: Guest
var fight: Fight
var helping := 0  # Whose fish this player has a hand on.
var luck := RandomNumberGenerator.new()

var _best: Variant = null
var _spot := Vector3.INF
var _age := 0.0  # Seconds in this phase.
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _fly := 0.6
var _pace := 0.0
var _twitched := 9.0
var _dip := 0.0
var _held := 0.0  # Seconds that the attack key is down.
var _pressed_in := false  # The press began with the rod out.
var _lonely := 0.0
var _look_wait := 0.0
var _bearing := 0.0
var _hooked := {}  # The fish on the line.
var _swims := Vector2.ZERO
var _body: MeshInstance3D  # It, when it can be seen.
var _bag: Node3D
var _laid := Vector3.INF
var _aloft := false
var _live := false  # There is a small fish on the hook already.
var _eye_rod: Node3D
var _stage := Node3D.new()  # In the zone, where places are world metres.
var _ring := MeshInstance3D.new()
var _reel_voice: AudioStreamPlayer3D
var _drag_voice: AudioStreamPlayer3D
var _anglers: Dictionary[int, Angler] = {}
var _greeted: Dictionary[int, bool] = {}  # Who was told which fish are gone, by the game that keeps the world.
var _stand := 0.0
var _noise_wait := 0.0
var _seen_wait := 0.0
var _seen: Array[Dictionary] = []
var _fade := 0.0


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Fishing"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	process_priority = 200  # After every body and the first person view are posed.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # All of it is placed on every frame.
	_stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	luck.randomize()
	waters = Waters.new(zone)
	creel = Creel.new()
	burden.setup(player)
	burden.works = true
	burden.put_down.connect(stow)
	add_child(burden)
	prompt.name = "FishingPrompt"
	add_child(prompt)
	add_child(hud)
	log_view.setup(player, creel)
	add_child(log_view)
	_stage.name = "FishingStage"
	zone.add_child(_stage)
	shadows.setup(zone)
	_stage.add_child(shadows)
	_ring.name = "CastRing"
	_ring.mesh = Marine.ripple()
	_ring.material_override = Marine.wake_paint()
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_stage.add_child(_ring)
	rod = Rod.new()
	rod.visible = false
	add_child(rod)
	rod.tie(bait)
	_reel_voice = Audio.voice(rod.rod, "reel")
	_drag_voice = Audio.voice(rod.rod, "drag")


func _exit_tree() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()


# The key

func offered() -> String:
	return prompt.offered()


func ui_open() -> bool:
	return log_view.is_open()


func tick(free: bool, key: String, pressed: bool) -> void:
	if not free or log_view.is_open():
		prompt.offer("", "")
		return
	if phase != Phase.AWAY:
		# Anything else that is aimed at goes first, since this aims at nothing.
		if phase == Phase.READY and _age > 0.4:
			prompt.offer(key, "Put the Rod Away", BLUE)
			if pressed:
				stow()
		else:
			prompt.offer("", "")
		return
	if helping != 0:
		prompt.offer(key, "Let Go", BLUE)
		if pressed:
			helping = 0
		return
	_best = _find()
	if _best == null:
		prompt.offer("", "")
	elif _best is int:
		prompt.offer(key, "Lend a Hand", BLUE, "It is too big for one")
		if pressed:
			helping = _best
	else:
		var here := waters.at(_spot.x, _spot.z)
		prompt.offer(key, "Fish Here", BLUE, Catalog.WATER_NAMES[here["kind"]].capitalize() if here else "")
		if pressed:
			take_out()


func _find() -> Variant:
	if not may_fish():
		return null
	var look := Aim.new(player)
	for id: int in _anglers:
		var other: Angler = _anglers[id]
		if other.wants_help() and other.place().distance_to(player.global_position) < BESIDE + 1.0:
			look.place(id, other.place() + Vector3.UP * 1.1, 0.5)
	look.later = 40.0
	# A hand on somebody else's rod is all that anybody can lend without one.
	_spot = aimed_water() if Gear.has(world, Gear.ROD) else Vector3.INF
	if _spot.is_finite() and _stand > 0.35:
		var gap := (zone.to_local(player.global_position) - _spot).length()
		var camera := get_viewport().get_camera_3d()
		if gap > NEAREST and gap < FARTHEST - 4.0:
			# The crosshair may be over the water rather than on it, so what is aimed at lies on its way.
			look.place(self, camera.global_position - camera.global_basis.z * minf(camera.global_position.distance_to(zone.to_global(_spot)), 11.0), 0.4, FARTHEST + 6.0)
	var found: Variant = look.take()
	look.lit = not is_same(found, self)
	return found


## On their own feet, with the hands to spare, and not in the middle of a match.
func may_fish() -> bool:
	if not is_instance_valid(player) or player.dying or player.health <= 0.0 or player.in_match or player.hands_full or helping != 0:
		return false
	return player.traversal == null and not is_instance_valid(player.ride_vehicle) and player.is_physics_processing() and player.is_on_floor()


## Where the crosshair meets the water, or where a cast that way would come down.
func aimed_water(reach := FARTHEST) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF
	var here := zone.to_local(player.global_position)
	var from := zone.to_local(camera.global_position)
	var way := (zone.global_basis.inverse() * -camera.global_basis.z).normalized()
	var flat := Vector2(way.x, way.z).normalized()
	var level := _level_near(here, flat)
	if not is_finite(level):
		return Vector3.INF
	var far := reach
	if way.y < -0.02 and from.y > level:
		var hit := from + way * ((level - from.y) / way.y)
		var right_there := waters.at(hit.x, hit.z)
		if Vector2(hit.x - here.x, hit.z - here.z).length() < reach and not right_there.is_empty() and absf(right_there["level"] - level) < 0.3:
			return Vector3(hit.x, right_there["level"], hit.z)
		far = clampf((Vector2(hit.x, hit.z) - Vector2(here.x, here.z)).dot(flat), 2.0, reach)
	# Shorter if that is on land, down to the first water on the way.
	for i in 7:
		var spot := Vector2(here.x, here.z) + flat * maxf(far - i * 2.5, 2.5)
		var water := waters.at(spot.x, spot.y)
		if not water.is_empty() and here.y - float(water["level"]) > -1.2 and here.y - float(water["level"]) < 14.0:
			return Vector3(spot.x, water["level"], spot.y)
		if far - i * 2.5 < 2.5:
			break
	return Vector3.INF


## The level of the first water that way, or INF. A quick look, since this is asked all the time.
func _level_near(here: Vector3, flat: Vector2) -> float:
	for far: float in [4.0, 9.0, 16.0, 26.0]:
		var water := waters.at(here.x + flat.x * far, here.z + flat.y * far)
		if not water.is_empty():
			return water["level"]
	return INF


# Taking it out and putting it away

func take_out() -> bool:
	if phase != Phase.AWAY or not may_fish() or not Gear.has(world, Gear.ROD):
		return false
	burden.swimmer = world.water.swimmer if world.get("water") else null
	hold = RodPose.Hold.new()
	hold.lift = 1.2
	burden.take(rod.rod, 0.0, PACE, _make_eye_rod, RodPose.hold_it.bind(rod.rod, hold), RodPose.in_view.bind(hold))
	player.faces_view = true
	rod.visible = true
	hud.visible = true
	_live = false
	_to_phase(Phase.READY)
	if creel.log.is_empty():
		hud.tell("Aim where you see a shadow move", 6.0)
	return true


func _make_eye_rod() -> Node3D:
	_eye_rod = Rod.piece()
	return _eye_rod


func stow() -> void:
	if phase == Phase.AWAY:
		return
	if phase == Phase.FIGHT:
		_lose("It is off. You let go of the rod")
	_clear_catch()
	guest = null
	_to_phase(Phase.AWAY)
	burden.leave()
	player.faces_view = false
	rod.visible = false
	rod.line.visible = false
	rod.lure.visible = false
	_ring.visible = false
	hud.visible = false
	hud.fight = null
	hud.bite = 0.0
	hud.hide_catch()
	_reel_voice.stop()
	_drag_voice.stop()


func _to_phase(next: Phase) -> void:
	phase = next
	_age = 0.0
	_pressed_in = false
	_held = 0.0
	player.burden_pace = 0.0 if next in [Phase.FIGHT] else PACE
	if next == Phase.READY:
		_pace = 0.0
		_dip = 0.0


## Lets the player stand up in a boat that lies still, to fish from it.
func _stand_up(boat: Node3D) -> void:
	boat.release(boat.position + boat.basis * Vector3(0.0, 0.30, -0.45))
	# The deck rocks, so it may take a moment until the feet are down.
	for i in 12:
		await get_tree().create_timer(0.1).timeout
		if not is_inside_tree() or phase != Phase.AWAY or world.water.aboard():
			return
		if i > 1 and may_fish():
			take_out()
			return


func _input(event: InputEvent) -> void:
	if phase == Phase.AWAY or log_view.is_open() or _locked():
		return
	if event.is_action_pressed("kick") and not event.is_echo() and phase in [Phase.READY, Phase.WAIT, Phase.SHOW]:
		log_view.open()
		get_viewport().set_input_as_handled()


func _locked() -> bool:
	return Boot.map_open or player.chat_controls_locked or player.overlay_locked or player.match_controls_locked


## For the gadget wheel: [what letting go does, whether it can be done].
func wheel_state() -> Array:
	if phase != Phase.AWAY:
		return ["Let go to put it away", true]
	return ["Let go to take it out", true] if may_fish() else ["Not here", false]


func wheel() -> void:
	if phase != Phase.AWAY:
		stow()
	else:
		take_out()


## Every paint of a rod and a fish, for zombie_warmup.gd.
static func coats() -> Array[Material]:
	var made: Array[Material] = [FishMesh.coat("bluegill")]
	made.append_array(Rod.coats())
	return made


## And those that many are drawn in at once: the shadows and the rings on the water.
static func school_coats() -> Array[Material]:
	return [Shadows.coat(), Marine.wake_paint()]


# Every frame

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	_tick_anglers(delta)
	_tick_boat()
	var still := player.velocity.length() < 0.7
	_stand = _stand + delta if still else 0.0
	_age += delta
	_twitched += delta
	if helping != 0:
		_tick_help()
	_show_fish(delta)
	if phase == Phase.AWAY:
		return
	if not Gear.has(world, Gear.ROD):
		stow()  # It was put down or put away.
		return
	_read_attack(delta)
	match phase:
		Phase.READY:
			_tick_ready()
		Phase.WIND:
			_tick_wind()
		Phase.FLY:
			_tick_fly()
		Phase.WAIT:
			_tick_wait(delta)
		Phase.FIGHT:
			_tick_fight(delta)
		Phase.SHOW:
			_tick_show(delta)
	if phase == Phase.AWAY:
		return
	_hold_rod(delta)
	_show_line()
	_say_keys()


var _just_pressed := false
var _just_let_go := false
var _down := false


func _read_attack(delta: float) -> void:
	var down := Input.is_action_pressed("attack") and not _locked() and not log_view.is_open()
	_just_pressed = down and not _down
	_just_let_go = _down and not down
	_down = down
	if _just_pressed:
		_pressed_in = true
		_held = 0.0
	elif down:
		_held += delta


func _tick_ready() -> void:
	if Input.is_action_just_pressed("reload") and not _locked():
		_next_bait()
	if _down and _pressed_in:
		if bait == "live" and not _live:
			if not creel.take_small():
				_next_bait()
				return
			_live = true
		_to_phase(Phase.WIND)
		_pressed_in = true
		Audio.play("creak", player.global_position + Vector3.UP * 1.4, -22.0, 1.5)


func _next_bait() -> void:
	var i := Catalog.BAITS.find(bait)
	for k in Catalog.BAITS.size():
		i = (i + 1) % Catalog.BAITS.size()
		if Catalog.BAITS[i] != "live" or _live or creel.small_ones() > 0:
			break
	bait = Catalog.BAITS[i]
	rod.tie(bait)
	WorldSfx.play_2d("ui_click", -16.0)
	hud.tell("%s. %s" % [Catalog.BAIT_NAMES[bait], Catalog.BAIT_WORDS[bait]])


func _tick_wind() -> void:
	_to = aimed_water()
	_ring.visible = _to.is_finite()
	if _to.is_finite():
		var beat := 0.55 + 0.08 * sin(_age * 7.0)
		_ring.transform = Transform3D(Basis.from_scale(Vector3(beat, 1, beat)), _to + Vector3.UP * 0.05)
	if _down or _age < 0.22:
		return
	_ring.visible = false
	if not _to.is_finite():
		_to_phase(Phase.READY)
		hud.tell("No water that way")
		return
	var spread := 0.25
	_to += Vector3(luck.randf_range(-spread, spread), 0, luck.randf_range(-spread, spread))
	_to_phase(Phase.FLY)
	_from = zone.to_local(rod.tip())
	_fly = 0.32 + _from.distance_to(_to) * 0.026
	Audio.play("cast", player.global_position + Vector3.UP * 1.6, -12.0, luck.randf_range(0.92, 1.08))


func _tick_fly() -> void:
	var part := clampf((_age - 0.09) / _fly, 0.0, 1.0)
	waters.near(Vector2(_to.x, _to.z), NOTICES + 5.0, 3)  # So that it is known by then who is there.
	if _age < 0.10:
		_from = zone.to_local(rod.tip())
	lure = _from.lerp(_to, part) + Vector3.UP * sin(part * PI) * (1.0 + _from.distance_to(_to) * 0.10)
	if part < 1.0:
		return
	lure = _to
	_to_phase(Phase.WAIT)
	_twitched = 0.0
	_lonely = 0.0
	_look_wait = 0.5
	shadows.splash(lure, 0.35 if bait != "fly" else 0.18, false)
	_splash_near()


## What is right under a splash is frightened of it.
func _splash_near() -> void:
	guest = null


func _tick_wait(delta: float) -> void:
	var here := zone.to_local(player.global_position)
	var gap := Vector2(lure.x - here.x, lure.z - here.z)
	var bites := guest != null and guest.doing == Guest.Doing.BITES
	if bites and _pressed_in and (_just_pressed or _down and (_held > 0.12 or bait == "spinner")):
		_set_hook()
		return
	if Input.is_action_just_pressed("weapon_aim") and not _locked() or gap.length() > FARTHEST + 14.0:
		_bring_in()
		return
	_pace = 0.0
	if _down and _pressed_in and _held > TAP:
		_pace = DRAWS
		var next := gap - gap.normalized() * DRAWS * delta
		lure.x = here.x + next.x
		lure.z = here.z + next.y
		hold.turn += delta * 9.0
		if next.length() < NEAR_BANK or waters.at(lure.x, lure.z).is_empty():
			_bring_in()
			return
	elif _just_let_go and _pressed_in and _held <= TAP:
		_twitch(gap)
	_dip = move_toward(_dip, 0.0, delta * 0.5)
	_run_voice(_reel_voice, _pace > 0.0, 1.0, -20.0)
	if _pace > 0.0 and _hook_bag():
		return
	_tick_guest(delta)


func _twitch(gap: Vector2) -> void:
	_twitched = 0.0
	hold.lift += 0.18
	var way := gap.normalized() * 0.28
	lure.x -= way.x
	lure.z -= way.y
	shadows.splash(lure, 0.2, false, bait == "worm")
	if guest and guest.doing == Guest.Doing.LOOKS and bait in ["worm", "live"] and luck.randf() < 0.45:
		guest.scare()  # It had it nearly in its mouth.


func _bring_in() -> void:
	guest = null
	hud.bite = 0.0
	_reel_voice.stop()
	_to_phase(Phase.READY)


# Who comes

func _tick_guest(delta: float) -> void:
	var spot := Vector2(lure.x, lure.z)
	if guest == null:
		hud.bite = 0.0
		_look_wait -= delta
		_lonely += delta * (1.0 if Guest.worked(bait, _pace, _twitched) > 0.3 else 0.35)
		if _look_wait <= 0.0:
			_look_wait = 0.35
			_invite(spot)
		return
	if _beaten_to_it():
		return
	var told := guest.tick(delta, spot, _pace, _twitched, 1.7 if guest.fish.get("boils", false) else 1.0)
	match told:
		Guest.Told.PECK:
			_dip = maxf(_dip, 0.30)
			shadows.splash(lure, 0.16, false, true)
			Audio.play("peck", zone.to_global(lure), -14.0, luck.randf_range(0.9, 1.2), 32.0)
			_rumble(0.15, 0.0, 0.06)
		Guest.Told.BITE:
			_dip = 1.0
			hud.tell("", 0.0)
			hud.about = ""
			shadows.splash(lure, 0.5, Catalog.way(guest.fish["id"]) == Catalog.Way.STRIKE)
			_rumble(0.5, 0.4, 0.22)
		Guest.Told.MISSED:
			hud.tell("It had the bait and spat it out" if bait != "live" else "It took the fish and left the hook")
			waters.take(guest.fish["key"])
			if bait == "live":
				_live = false
				guest = null
				_bring_in()
				if creel.small_ones() == 0:
					_next_bait()
				return
		Guest.Told.GONE:
			guest = null
			_look_wait = 0.6
			return
	hud.bite = clampf(guest.left / Guest.HOLDS, 0.0, 1.0) if guest.doing == Guest.Doing.BITES else 0.0


## When somebody else has hooked the very fish that was on its way here, it turns off.
func _beaten_to_it() -> bool:
	if guest == null or guest.doing == Guest.Doing.LEAVES or not waters.is_gone(guest.fish["key"]):
		return false
	guest = null
	_look_wait = 0.6
	hud.bite = 0.0
	return true


## Lets one of those nearby see the bait, by how much it cares for it and how near it is. If there is
## none, one comes up after a while that nobody had seen.
func _invite(spot: Vector2) -> void:
	var now := waters.clock()
	var hour := waters.hour_at(now)
	for fish in waters.near(spot, NOTICES + 5.0):
		if fish["id"] == Catalog.SUNK:
			continue
		var at := Waters.place(fish, now)
		var gap := at.distance_to(spot)
		var cares := Catalog.likes(fish["id"], bait) * (0.35 + 0.65 * minf(Catalog.keen(fish["id"], hour, waters.rain()), 1.2))
		if fish["legend"] != "":
			cares = Catalog.likes(fish["id"], bait) * 0.5
		var reach := NOTICES if Catalog.way(fish["id"]) in [Catalog.Way.STRIKE, Catalog.Way.CREEP] or fish["legend"] != "" else NOTICES * 0.7
		if gap < reach and luck.randf() < cares * 0.45 * (1.0 - 0.6 * gap / reach):
			guest = Guest.new(fish, at, bait)
			return
	if _lonely > LONELY and luck.randf() < 0.30:
		var from := spot + Vector2.from_angle(luck.randf() * TAU) * 5.0
		var fish := waters.unseen(from, bait, luck)
		if not fish.is_empty():
			_lonely = 0.0
			guest = Guest.new(fish, from, bait)


## A sunken bag is hooked by drawing the line over it.
func _hook_bag() -> bool:
	for fish in _seen:
		if fish["id"] == Catalog.SUNK and not waters.is_gone(fish["key"]) and (fish["home"] as Vector2).distance_to(Vector2(lure.x, lure.z)) < 0.8:
			guest = Guest.new(fish, fish["home"], bait)
			_set_hook()
			return true
	return false


# The fight

func _set_hook() -> void:
	if _beaten_to_it():
		return
	_hooked = guest.fish
	guest = null
	hud.bite = 0.0
	var here := zone.to_local(player.global_position)
	var out := Vector2(lure.x - here.x, lure.z - here.z)
	_bearing = out.angle()
	_swims = Vector2(lure.x, lure.z)
	fight = Fight.new(_hooked["id"], _hooked["kilos"], out.length(), creel.line_grade(), _hooked["legend"] != "")
	hud.fight = fight
	hud.about = _guess()
	hud.teaches = creel.log.size() < 4
	_live = false
	waters.take(_hooked["key"])
	_to_phase(Phase.FIGHT)
	_pressed_in = true
	_aloft = false
	Audio.play("hook", player.global_position + Vector3.UP * 1.4, -10.0)
	shadows.splash(lure, 0.7, true)
	_rumble(0.4, 0.8, 0.25)


## All that the bend of the rod gives away.
func _guess() -> String:
	if _hooked["id"] == Catalog.SUNK:
		return "Dead weight"
	if _hooked["kilos"] < 0.7:
		return "Something small"
	if _hooked["kilos"] < 3.0:
		return "A good fish"
	if _hooked["kilos"] < 14.0:
		return "A big one"
	return "A giant" if _hooked["legend"] == "" else "It cannot be"


func _tick_fight(delta: float) -> void:
	var lean := 0.0
	if not _locked():
		lean = Input.get_axis("move_left", "move_right")
	var before := [fight.line, fight.side]
	fight.step(delta, _down and _pressed_in, lean, _helped())
	var here := zone.to_local(player.global_position)
	var spot := Vector2(here.x, here.z) + Vector2.from_angle(_bearing + fight.side) * maxf(fight.line, 0.6)
	if waters.at(spot.x, spot.y).is_empty():
		if fight.line >= before[0] or absf(fight.side) > absf(before[1]):
			# It has come to the other bank, or to a bend.
			fight.line = before[0]
			fight.side = before[1]
			fight.pull_side = -fight.pull_side
	else:
		_swims = spot
	var level: float = _hooked["level"]
	lure = Vector3(_swims.x, level + fight.height, _swims.y)
	if fight.turned:
		_on_mood()
	_noise_wait -= delta
	if fight.mood != Fight.Mood.REST and _noise_wait <= 0.0:
		_noise_wait = 0.55
		shadows.splash(Vector3(_swims.x, level, _swims.y), clampf(0.25 + _hooked["kilos"] * 0.03, 0.25, 0.9), false, true)
	_show_hooked()
	_follow_fish(delta)
	var runs := fight.mood in [Fight.Mood.RUN, Fight.Mood.DIVE, Fight.Mood.LEAP] and not fight.tired()
	_run_voice(_drag_voice, runs and fight.line > before[0], 0.8 + fight.tension * 0.5, -16.0)
	_run_voice(_reel_voice, _down and not runs, 0.9 + 0.3 * (1.0 - fight.tension), -18.0)
	if _down:
		hold.turn += delta * lerpf(11.0, 4.0, fight.tension)
	if fight.tension > Fight.WARNING:
		_rumble(0.25, 0.25 * fight.strain, 0.1)
	match fight.over:
		Fight.End.LANDED:
			_land()
		Fight.End.SNAPPED:
			Audio.play("snap", player.global_position + Vector3.UP * 1.5, -7.0)
			_lose(Fight.why(fight.over))
		Fight.End.SPOOLED, Fight.End.SHOOK:
			_lose(Fight.why(fight.over))


func _on_mood() -> void:
	var spot := Vector3(_swims.x, _hooked["level"], _swims.y)
	var big := clampf(0.5 + _hooked["kilos"] * 0.04, 0.5, 1.6)
	if fight.mood == Fight.Mood.LEAP:
		if hud.about in ["A good fish", "A big one", "Something small"]:
			hud.about = Catalog.name_of(_hooked["id"], _hooked["infected"], _hooked["legend"])  # Now it has been seen.
		shadows.splash(spot, big, true)
	elif fight.mood == Fight.Mood.SHAKE:
		shadows.splash(spot, big * 0.7, true)
	if fight.mood in [Fight.Mood.LEAP, Fight.Mood.SHAKE]:
		# Whoever is near the water hears that.
		WorldStimuli.sound(WorldStimuli.Kind.FOOTSTEP, zone.to_global(spot), clampf(7.0 + _hooked["kilos"] * 0.4, 7.0, 20.0), self)
		_rumble(0.3, 0.5, 0.18)


## The body of it, for as long as it is out of the water.
func _show_hooked() -> void:
	var out := fight.height > 0.12
	if out and _body == null and _hooked["id"] != Catalog.SUNK:
		_body = FishMesh.fish(_hooked["id"], _hooked["kilos"], _hooked["infected"])
		_stage.add_child(_body)
	if _body == null:
		return
	if _aloft and not out:
		shadows.splash(Vector3(_swims.x, _hooked["level"], _swims.y), clampf(0.6 + _hooked["kilos"] * 0.04, 0.6, 1.7), true)
	_aloft = out
	_body.visible = out
	if out:
		var here := zone.to_local(player.global_position)
		var across := Vector3(_swims.x - here.x, 0, _swims.y - here.z).cross(Vector3.UP).normalized() * fight.pull_side
		var up := clampf((fight.height - (lure.y - _hooked["level"]) * 0.5) * 0.9, -1.0, 1.0) * (1.0 if fight.left > 0.4 else -1.0)
		_body.position = lure
		_body.basis = Basis.looking_at((across + Vector3.UP * up).normalized(), Vector3.UP).rotated(across, sin(_age * 13.0) * 0.5).scaled_local(Vector3.ONE * Catalog.length_of(_hooked["id"], _hooked["kilos"]))
		FishMesh.move(_body, 2.4, 17.0)


## The view goes along with a fish that swims to the side, and never fights the hand.
func _follow_fish(delta: float) -> void:
	var rig: Node3D = player.camera_rig
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(rig) or camera == null:
		return
	var way := zone.to_global(lure) - player.global_position
	var looks := -camera.global_basis.z
	var off := wrapf(atan2(-way.x, -way.z) - atan2(-looks.x, -looks.z), -PI, PI)
	rig.yaw = wrapf(rig.yaw + off * minf(delta * 1.4, 1.0), -PI, PI)
	player.look_yaw = rig.yaw


func _lose(why: String) -> void:
	hud.fight = null
	hud.tell(why, 4.0)
	_drop_body()
	_drag_voice.stop()
	_reel_voice.stop()
	fight = null
	_hooked = {}
	_to_phase(Phase.READY)


func _drop_body() -> void:
	if is_instance_valid(_body):
		_body.queue_free()
	_body = null
	if is_instance_valid(_bag):
		_bag.queue_free()
	_bag = null


# Landed

func _land() -> void:
	hud.fight = null
	fight = null
	_drag_voice.stop()
	_reel_voice.stop()
	_drop_body()
	var id: String = _hooked["id"]
	shadows.splash(Vector3(_swims.x, _hooked["level"], _swims.y), 0.8, true)
	if id == Catalog.SUNK:
		_open_bag()
		return
	var kilos: float = _hooked["kilos"]
	var told := creel.land(id, kilos, _hooked["infected"], _hooked["legend"])
	_body = FishMesh.fish(id, kilos, _hooked["infected"])
	_stage.add_child(_body)
	_laid = _shore() if kilos >= LAY_DOWN else Vector3.INF
	_to_phase(Phase.SHOW)
	hud.show_catch(id, kilos, _hooked["infected"], _hooked["legend"], told)
	WorldSfx.play_pickup(player.global_position)
	_rumble(0.3, 0.3, 0.2)
	_reward(id, kilos, told)
	landed.emit(id, kilos, player.global_position)


func _reward(id: String, kilos: float, told: Dictionary) -> void:
	var tree := SkillTrees.live()
	if tree:
		tree.award("fish", 1.5 if told["first"] else clampf(kilos / 4.0, 0.4, 1.5))
		if _hooked["legend"] != "":
			tree.award("legend")
	if not _hooked["infected"] and luck.randf() < SkillTrees.modifier("hunt_yield_mult", 1.0) - 1.0 and not (player.survival and player.survival.satchel.full()):
		creel.fillets += 1
		creel.save()
	if _hooked["legend"] != "" or Catalog.is_trophy(id, kilos):
		_tell_all("You", id, kilos, _hooked["legend"])
		if world.get("player_bases"):
			world.player_bases.note_find(Catalog.name_of(id, false, _hooked["legend"]) if _hooked["legend"] != "" else "Trophy %s" % Catalog.name_of(id))


func _tell_all(who: String, id: String, kilos: float, legend: String) -> void:
	if world.get("social"):
		world.social.push("%s landed %s, %s" % [who, Catalog.name_of(id, false, legend) if legend != "" else "a " + Catalog.name_of(id), Catalog.weight_words(kilos)], BLUE)


## A dry place by the water, to the player's right where the view is free, for what is too large to hold up.
func _shore() -> Vector3:
	var here := zone.to_local(player.global_position)
	var way := Vector3(_swims.x - here.x, 0, _swims.y - here.z).normalized()
	for far: float in [1.9, 1.4, 0.9, 0.4, 0.0]:
		var spot := here + way * far + way.cross(Vector3.UP) * 1.2
		var query := PhysicsRayQueryParameters3D.create(zone.to_global(spot + Vector3.UP * 1.0), zone.to_global(spot + Vector3.DOWN * 1.2), 1, [player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and waters.at(spot.x, spot.z).is_empty() or not hit.is_empty() and zone.to_local(hit["position"]).y > float(_hooked["level"]) + 0.05:
			return zone.to_local(hit["position"])
	# With water all around it floats at the surface alongside.
	var beside := here + way * 1.2 + way.cross(Vector3.UP) * 1.2
	beside.y = _hooked["level"]
	return beside


## For whoever watches: [where the fish is, how wild it is from 0 to 1, whether it is out of the
## water, its kilos, whether it is infected, where the one with the rod stands, and
## from the middle of the fish to its end]. Somebody else's
## counts as well from within `reach` of the player. Empty with nothing on the line.
func on_the_line(reach := 8.0) -> Array:
	var here := zone.to_local(player.global_position)
	var about := [_hooked.get("kilos", 1.0), _hooked.get("infected", false), here]
	if phase == Phase.FIGHT and fight:
		return [lure, 1.0 if fight.mood in [Fight.Mood.LEAP, Fight.Mood.SHAKE] else 0.0 if fight.mood in [Fight.Mood.REST, Fight.Mood.SULK] else 0.5, false] + about + [Vector3.ZERO]
	if phase == Phase.SHOW and is_instance_valid(_body):
		return [_body.position, 0.0, true] + about + [_body.basis.z * 0.5]
	for other: Angler in _anglers.values():
		if other.place().distance_to(player.global_position) < reach:
			var theirs := other.on_the_line()
			if not theirs.is_empty():
				return theirs
	return []


## [where the bait is, 0 with nothing near it, 0.5 with a fish that looks at it, 1 with one that has
## it in its mouth]. Empty while no line is out.
func line_out() -> Array:
	if phase != Phase.WAIT:
		return []
	if guest == null or guest.doing == Guest.Doing.LEAVES:
		return [lure, 0.0]
	return [lure, {Guest.Doing.BITES: 1.0, Guest.Doing.LOOKS: 0.5}.get(guest.doing, 0.0)]


func _tick_show(delta: float) -> void:
	_show_catch(_age, delta)
	if _age > 0.7 and _just_pressed or _age > 9.0:
		_clear_catch()
		_to_phase(Phase.READY)
		_pressed_in = false


func _show_catch(age: float, _delta: float) -> void:
	if not is_instance_valid(_body):
		return
	var id: String = _hooked["id"]
	var long := Catalog.length_of(id, _hooked["kilos"])
	var calm := exp(-age * 0.7)
	if _laid.is_finite():
		var here := zone.to_local(player.global_position)
		var way := Vector3(_swims.x - here.x, 0, _swims.y - here.z).normalized().rotated(Vector3.UP, 0.25)
		var side := way.cross(Vector3.UP)
		var flat: bool = Catalog.FISH[id]["build"] in ["flat", "ray"]
		var thick := FishMesh.across(id) * 0.5 * long if not flat else 0.04 * long
		var flop := absf(sin(age * 7.0)) * 0.22 * calm
		_body.position = _laid + Vector3.UP * (thick + flop + 0.01)
		_body.basis = (Basis(way, Vector3.UP, side) * Basis(Vector3.BACK, 0.0 if flat else PI * 0.5)).scaled_local(Vector3.ONE * long)
		FishMesh.move(_body, 1.7 * calm, 12.0, 0.25 * sin(age * 7.0) * calm)
		if flop < 0.02 and calm > 0.2 and _noise_wait <= 0.0:
			_noise_wait = 0.4
			Audio.play("slap", zone.to_global(_laid), -16.0 + 6.0 * calm)
		_noise_wait -= _delta
		lure = _body.position
		return
	# It hangs from the line by its mouth.
	var tip := zone.to_local(rod.tip())
	var sway := sin(age * 3.1) * 0.10 * calm
	lure = tip + Vector3(sway, -0.55, sway * 0.6)
	var facing := zone.global_basis.inverse() * player.global_basis
	var hang := Basis(facing.x, Vector3.UP, facing.z) * Basis(Vector3.UP, PI * 0.5 + sway * 2.0) * Basis(Vector3.RIGHT, PI * 0.5)
	_body.basis = hang.scaled_local(Vector3.ONE * long)
	_body.position = lure - hang.z * long * -0.48
	FishMesh.move(_body, 0.25 + 2.0 * calm, 14.0)


func _clear_catch() -> void:
	hud.hide_catch()
	_drop_body()
	_laid = Vector3.INF
	_hooked = {}


## It comes up full of water and gives what is in it.
func _open_bag() -> void:
	var from := _shore()
	var rows: Array = [["swap", luck.randi_range(18, 60), "sea"], ["scrap", luck.randi_range(4, 12)], ["ammo", 1]]
	if luck.randf() < 0.18:
		rows.append(["gun", 1, ["glock", "revolver", "mossberg"][luck.randi() % 3], luck.randi_range(1, 2)])
	Spill.burst(world, zone.to_global(from + Vector3.UP * 0.5), rows, "Sunken Bag")
	WorldSfx.play_pickup(player.global_position)
	hud.tell("A bag that somebody lost to the water")
	_hooked = {}
	_to_phase(Phase.READY)


# Showing

func _hold_rod(delta: float) -> void:
	match phase:
		Phase.READY:
			hold.ease_to(0.62, 0.0, 0.0, 0.0, delta)
		Phase.WIND:
			hold.ease_to(0.9, 0.0, -1.0, 0.0, delta)
		Phase.FLY:
			hold.ease_to(0.3, 0.0, 1.0 if _age < 0.28 else 0.0, 0.0, delta)
		Phase.WAIT:
			hold.ease_to(0.42 + (0.16 if _pace > 0.0 else 0.0), 0.0, 0.0, 0.0, delta)
		Phase.FIGHT:
			hold.ease_to(0.95 + 0.25 * fight.tension, Input.get_axis("move_left", "move_right") if not _locked() else 0.0, 0.0, fight.tension, delta)
		Phase.SHOW:
			hold.ease_to(0.30, 0.42 if not _laid.is_finite() else 0.0, 0.0, 0.0, delta)
	rod.wind(hold.turn)
	var in_eyes: bool = is_instance_valid(player.camera_rig) and player.camera_rig.in_eye_view()
	rod.shown = _eye_rod if in_eyes and is_instance_valid(_eye_rod) and _eye_rod.is_inside_tree() else rod.rod


func _show_line() -> void:
	var clock := Time.get_ticks_msec() * 0.001
	match phase:
		Phase.READY, Phase.WIND:
			rod.bend(rod.tip() + Vector3.DOWN, 0.03)
			rod.hang(clock)
		Phase.FLY:
			rod.bend(zone.to_global(lure), 0.12)
			_put_lure(lure, 0.0)
			rod.string_to(zone.to_global(lure), 0.15)
		Phase.WAIT:
			var bob := 0.012 * sin(clock * 2.3) - _dip * 0.10 * _looms(lure)
			rod.bend(zone.to_global(lure), 0.05 + 0.10 * _dip + (0.12 if _pace > 0.0 else 0.0))
			_put_lure(lure + Vector3.UP * bob, clock)
			var slack := 0.02 if _pace > 0.0 or _dip > 0.7 else 0.35
			rod.string_to(zone.to_global(lure + Vector3.UP * maxf(bob, 0.0)), slack)
		Phase.FIGHT:
			var pulls := zone.to_global(lure)
			rod.bend(pulls, 0.25 + fight.tension * 0.85)
			rod.lure.visible = false
			rod.string_to(pulls, 0.25 * maxf(0.3 - fight.tension, 0.0), fight.tension)
		Phase.SHOW:
			rod.lure.visible = false
			rod.bend(rod.tip() + Vector3.DOWN, clampf(0.12 + _hooked["kilos"] * 0.05, 0.12, 0.6) if not _laid.is_finite() else 0.02)
			if _laid.is_finite():
				rod.string_to(zone.to_global(_body.position), 0.2)
			else:
				rod.string_to(zone.to_global(lure), 0.0)


func _put_lure(at: Vector3, clock: float) -> void:
	rod.lure.visible = true
	var turn := Basis.IDENTITY
	if bait == "spinner":
		var here := zone.to_local(player.global_position)
		turn = Basis(Vector3.UP, atan2(at.x - here.x, at.z - here.z)) * Basis(Vector3.BACK, clock * 9.0 if _pace > 0.0 else 0.3)
	elif bait in ["worm", "live"]:
		turn = Basis(Vector3.RIGHT, 0.10 * sin(clock * 1.9)) * Basis(Vector3.BACK, 0.08 * sin(clock * 1.4))
	rod.lure.global_transform = Transform3D(turn.scaled(Vector3.ONE * _looms(at)), zone.to_global(at))


## A float is drawn larger the further out it is, or nobody would see it go under.
func _looms(at: Vector3) -> float:
	return clampf(zone.to_local(player.global_position).distance_to(at) * 0.24, 1.4, 4.5)


func _show_fish(delta: float) -> void:
	var out := phase != Phase.AWAY
	if not out and _stand > 0.4 and prompt.asking() and _spot.is_finite():
		out = true  # Whoever stands and looks sees them too.
	_fade = move_toward(_fade, 1.0 if out else 0.0, delta * 1.5)
	if _fade <= 0.0:
		if shadows.visible:
			shadows.visible = false
		return
	shadows.visible = true
	var here := zone.to_local(player.global_position)
	_seen_wait -= delta
	if _seen_wait <= 0.0:
		_seen = waters.near(Vector2(here.x, here.z), SEES, 3)
		_seen_wait = 0.5 if waters.waiting == 0 else 0.0
	var skip: String = _hooked.get("key", "")
	var drawn: Array = []
	if guest:
		drawn = [guest.fish, guest.at, guest.ahead]
	elif phase == Phase.FIGHT and fight.height < 0.12:
		var way := Vector2.from_angle(_bearing + fight.side)
		var ahead := way.rotated(PI * 0.5 * fight.pull_side) if fight.mood != Fight.Mood.REST else -way
		drawn = [_hooked, _swims + ahead * 0.2, ahead]
	shadows.show_fish(_seen, here, waters.clock(), skip, drawn, _fade, delta)


func _run_voice(voice: AudioStreamPlayer3D, on: bool, pitch: float, db: float) -> void:
	if on:
		voice.pitch_scale = maxf(pitch, 0.1)
		voice.volume_db = db
		if not voice.playing and not WorldSfx.silent:
			voice.play()
	elif voice.playing:
		voice.stop()


static func _rumble(weak: float, strong: float, seconds: float) -> void:
	if Controller.in_hand():
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


static func key_of(action: String) -> String:
	return Settings.pad_binding_label(action, Settings.values) if Controller.in_hand() else Settings.binding_label(action, Settings.values)


func _say_keys() -> void:
	var attack := key_of("attack")
	hud.hook_key = attack
	hud.lean_keys.assign(["Stick left", "Stick right"] if Controller.in_hand() else [key_of("move_left"), key_of("move_right")])
	var said: Array = []
	match phase:
		Phase.READY:
			said = [[attack, "Hold, aim, let go to cast"], [key_of("reload"), "Bait: %s" % Catalog.BAIT_NAMES[bait]], [key_of("kick"), "Fish log"]]
		Phase.WIND:
			said = [[attack, "Let go to cast"]]
		Phase.WAIT when hud.bite > 0.0:
			said = []  # Now there is only one thing to do, and it stands in the middle.
		Phase.WAIT:
			said = [[attack, {"worm": "Wait for a bite. Hold to reel in", "spinner": "Hold to draw it past them", "fly": "Tap to twitch it", "live": "Wait for a bite. Hold to reel in"}[bait]], [key_of("weapon_aim"), "Bring it in"]]
		Phase.SHOW:
			said = [[attack, "Fish on"], [key_of("kick"), "Fish log"]]
	hud.keys.assign(said)


# In a boat

func _tick_boat() -> void:
	if phase != Phase.AWAY or world.get("water") == null:
		return
	var boat: Node3D = world.water.aboard()
	var calm: bool = boat != null and absf(boat.speed) < 0.7 and not boat.aground and not (Boot.map_open or player.chat_controls_locked or player.overlay_locked)
	if calm:
		calm = not waters.at(boat.position.x, boat.position.z).is_empty()
	hud.visible = calm
	if not calm:
		hud.keys = []
		return
	hud.keys.assign([[key_of("reload"), "Stand up and fish"]])
	if Input.is_action_just_pressed("reload"):
		_stand_up(boat)


# Other players

## What this player's rod does, for their state: [phase, the end of the line, bend, lean, which
## fish, its weight, its name in the water]. Empty while it is put away.
func told() -> Array:
	if helping != 0:
		return [Angler.HELPS, helping]
	if phase == Phase.AWAY:
		return []
	var end := lure
	if phase in [Phase.READY, Phase.WIND]:
		end = Vector3.ZERO
	var fish := Catalog.order().find(_hooked.get("id", "")) if phase in [Phase.FIGHT, Phase.SHOW] else -1
	return [phase, snappedf(end.x, 0.05), snappedf(end.y, 0.05), snappedf(end.z, 0.05), snappedf(fight.tension if fight else 0.0, 0.05), snappedf(hold.lean, 0.1),
		fish, snappedf(_hooked.get("kilos", 0.0), 0.01), _hooked.get("key", ""), Catalog.BAITS.find(bait), 1 if _hooked.get("infected", false) else 0]


func _tick_anglers(delta: float) -> void:
	var others: Dictionary = world.remotes
	for id: int in _anglers.keys():
		if not is_instance_valid(others.get(id)):
			_anglers[id].free_all()
			_anglers.erase(id)
	for id: int in _greeted.keys():
		if not others.has(id):
			_greeted.erase(id)
	for id: int in others:
		var body: Node3D = others[id]
		if not _greeted.has(id):
			_greeted[id] = true
			if world.is_keeper and not Net.using_dedicated and Net.connected:
				Net.send_to(id, {"t": "ow_fish", "gone": waters.told_gone()})
		var said: Variant = body.rod_state() if is_instance_valid(body) and body.has_method("rod_state") else []
		if said is Array and not said.is_empty() and not _anglers.has(id):
			_anglers[id] = Angler.new(self, id, body)
		if _anglers.has(id) and not _anglers[id].hear(said, delta):
			_anglers[id].free_all()
			_anglers.erase(id)


## Whether somebody has a hand on this player's line.
func _helped() -> bool:
	return _anglers.values().any(func(other: Angler) -> bool: return other.helps == Net.local_id and Net.local_id != 0 and other.place().distance_to(player.global_position) < BESIDE + 1.5)


func _tick_help() -> void:
	var other: Angler = _anglers.get(helping)
	if other == null or not other.wants_help() or other.place().distance_to(player.global_position) > BESIDE + 1.2 or player.weapon != "" and Input.is_action_pressed("attack"):
		if other and other.phase == Phase.SHOW:
			prompt.toast("You landed it together", BLUE)
			var tree := SkillTrees.live()
			if tree:
				tree.award("fish")
		helping = 0
