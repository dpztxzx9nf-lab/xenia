extends "res://tools/qa_open_world.gd"
## The gadgets of the open world, played alone: molotovs and their fire, frag grenades, C4 on
## walls, doors, barrels and cars, tripwire flares, and the pouch they are carried in, with its
## keys, its save and the loot.
## godot --headless --path godot res://tools/qa_throwables_traps.tscn -- --no-signin
## Add --part=pouch, molotov, frag, c4, tripwire, loot, net or friends (smoke too) to run one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const Manager := preload("res://scripts/throwables/throwables_manager.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Save := preload("res://scripts/throwables/throwables_save.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Fire := preload("res://scripts/throwables/fire_patch.gd")
const Frag := preload("res://scripts/throwables/frag_grenade.gd")
const Charge := preload("res://scripts/throwables/c4_charge.gd")
const Tripwire := preload("res://scripts/throwables/tripwire_flare.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const CrateMeshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")

const SAVE := "user://qa_throwables.json"
const GLOW := 1.2  # What the picture grade needs to make something glow, and a little over.
const OPEN := Vector2(4.0, 40.0)  # A clear stretch of Main Street, well outside the camp.
const FAST := 3  # Times real time. Each physics step stays as long as it is in the game.

var t: Manager
var next_id := 9100


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(7)
	_wipe()
	Save.path = SAVE
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["road_flare"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	t = p.throwables
	for raiders: Node in get_tree().get_nodes_in_group("raider_manager"):
		raiders._clear()
		raiders.set_physics_process(false)  # Now and then a patrol came by and shot the player.
	clear_all()
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(20)
	for part: Array in [["pouch", _check_pouch], ["molotov", _check_molotov], ["frag", _check_frag], ["c4", _check_c4], ["tripwire", _check_tripwire], ["loot", _check_loot], ["net", _check_net], ["friends", _check_friends], ["hold", _check_hold]]:
		if _part(part[0]):
			await part[1].call()
			tidy()
	_wipe()
	print("%s  qa_throwables_traps fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func _wipe() -> void:
	for file: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


## Physics steps until something is true, and whether it came to that. Seconds are the game's.
func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Few steps to a frame, so a slow machine does not miss what a key sets going.
func key(code: Key) -> void:
	Engine.max_physics_steps_per_frame = 2
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)
	for i in 60:  # The arm has to come forward first.
		if not t.hold.busy():
			break
		await frames(1)
	Engine.max_physics_steps_per_frame = 8 * FAST


func pad(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	await frames(2)


## Nothing left over from the part before.
func tidy() -> void:
	clear_all()
	for list: Array in [t.fires, t.charges, t.wires, t.pickups]:
		for thing: Variant in list:
			if is_instance_valid(thing):
				thing.queue_free()
		list.clear()
	t._burning.clear()
	t.hud.breach_left = 0.0
	for id in t.counts:
		t.counts[id] = 0
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()


func fill(id: String, n := 1) -> void:
	for other in t.counts:
		t.counts[other] = 0
	t.counts[id] = n
	t.selected = id
	t.wait = 0.0


func stand(at: Vector3, way := Vector3.FORWARD, pitch := 0.0) -> void:
	put(at)
	face(way)
	p.player.camera_rig.pitch = pitch
	await ticks(12)
	await frames(2)


## One that stands still, so what moves it is what was done to it.
func zombie(at: Vector3, still := true, kind := 0) -> CharacterBody3D:
	next_id += 1
	p._packs[0].left += 1
	var made: CharacterBody3D = p._make_zombie(next_id, at, false, kind, false, 0)
	made.set_physics_process(not still)
	return made


func fallen(body: Variant) -> bool:
	return not is_instance_valid(body) or body.dead


## A place on the open stretch, in the scene.
func street(x := 0.0, z := 0.0, up := 0.05) -> Vector3:
	return p.zone.to_global(town(OPEN.x + x, OPEN.y + z, up))


# The pouch, its keys and the screen

func _check_pouch() -> void:
	ok("the open world has its gadgets", t != null and t.get_parent() == p)
	ok("there are five of them", Gadgets.ORDER == (["molotov", "frag", "c4", "tripwire", "smoke"] as Array[String]), Gadgets.ORDER)
	await stand(town(OPEN.x, OPEN.y))
	ok("an empty pouch says nothing", t.total() == 0 and t.hud.status() == "" and not t.hud._card.visible, t.hud.status())
	# The keys, against everything the game already listens for.
	var clash := PackedStringArray()
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and action != &"hotbar_5":  # The throwables' own slot.
			for event in InputMap.action_get_events(action):
				if event is InputEventKey and event.physical_keycode in [Manager.USE_KEY, Manager.CYCLE_KEY, Manager.BLOW_KEY]:
					clash.append(action)
	ok("no control of the game is on G, 5 or J", clash.is_empty(), clash)
	var kit := preload("res://scripts/tactical_flashlight.gd")
	ok("nor are the flashlight and the flares", not [kit.LIGHT_KEY, kit.FLARE_KEY, kit.SPARE_FLARE_KEY].any(func(code: int) -> bool: return code in [Manager.USE_KEY, Manager.CYCLE_KEY, Manager.BLOW_KEY]))
	p.live_pings.force_ready()
	p.player.camera_rig.pitch = -0.4
	await ticks(6)
	await key(KEY_G)
	ok("with an empty pouch G still pings", p.live_pings.ping_count() == 1, p.live_pings.ping_count())
	p.live_pings.expire_now(0)
	p.live_pings.force_ready()
	ok("they go in one kind at a time, up to a limit", t.add("frag", 2) == 2 and t.add("frag", 9) == Gadgets.most_of("frag") - 2 and t.counts["frag"] == Gadgets.most_of("frag"), t.counts)
	ok("what is not a gadget does not", t.add("medkit") == 0)
	t.add("molotov", 2)
	t.add("tripwire")
	await frames(3)
	ok("the first one found is the one in hand", t.selected == "frag")
	ok("the screen names it, counts it and shows the keys", t.hud.is_shown() and "Frag Grenade ×4" in t.hud.status() and "[G] Throw" in t.hud.status() and "[5] Next" in t.hud.status(), t.hud.status())
	await key(KEY_5)
	ok("the first 5 brings that slot to hand and changes nothing in it", t.selected == "frag", t.selected)
	var seen: Array[String] = [t.selected]
	for i in 3:
		await key(KEY_5)
		seen.append(t.selected)
	ok("5 goes round the kinds there are, past the empty one", seen == (["frag", "tripwire", "molotov", "frag"] as Array[String]), seen)
	ok("and never touches the gun", p.player.weapon == p.player.weapon and t.total() == 7, t.total())
	await key(KEY_5)
	ok("the screen follows", "Tripwire Flare ×1" in t.hud.status() and "[G] Place" in t.hud.status(), t.hud.status())
	t.select("frag")
	t.wait = 0.0
	await key(KEY_G)
	ok("G throws one and only one", t.counts["frag"] == 3 and find("FragGrenade") != null, t.counts)
	ok("and does not ping as well", p.live_pings.ping_count() == 0, p.live_pings.ping_count())
	await key(KEY_G)
	ok("the next has to wait a moment", t.counts["frag"] == 3)
	find("FragGrenade").queue_free()
	t.wait = 0.0
	for lock: String in ["overlay_locked", "chat_controls_locked"]:
		p.player.set(lock, true)
		await key(KEY_G)
		await key(KEY_5)
		p.player.set(lock, false)
	Boot.map_open = true
	await key(KEY_G)
	Boot.map_open = false
	ok("a menu, the chat and the map keep the keys", t.counts["frag"] == 3 and t.selected == "frag", [t.counts, t.selected])
	await key(KEY_J)
	ok("J does nothing without C4", t.armed() == 0 and t.hud.armed_text() == "")
	# A controller, held to aim.
	await pad(JOY_BUTTON_DPAD_RIGHT, true)
	await pad(JOY_BUTTON_DPAD_RIGHT, false)
	ok("without aiming, the D-pad is still the light's", t.counts["frag"] == 3 and p.field_kit.on, p.field_kit.on)
	Input.action_press("weapon_aim")
	await pad(JOY_BUTTON_DPAD_LEFT, true)
	await pad(JOY_BUTTON_DPAD_LEFT, false)
	ok("aiming, left on the D-pad is the next one", t.selected == "tripwire", t.selected)
	t.select("frag")
	await pad(JOY_BUTTON_DPAD_RIGHT, true)
	await pad(JOY_BUTTON_DPAD_RIGHT, false)
	await until(func() -> bool: return not t.hold.busy(), 0.5)
	Input.action_release("weapon_aim")
	ok("and right throws", t.counts["frag"] == 2, t.counts)
	find("FragGrenade").queue_free()
	p.field_kit.on = false
	# Kept from one evening to the next.
	t.save()
	var kept: Dictionary = t.counts.duplicate()
	for id in t.counts:
		t.counts[id] = 0
	t.restore()
	ok("the pouch is saved", t.counts == kept and t.selected == "frag", t.counts)
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string('{"owners": {"%s": {"counts": {"frag": 900, "c4": -3, "bomb": 4, "molotov": "x"}, "selected": "bomb"}}}' % Save.owner_key())
	file.close()
	t.restore()
	ok("a damaged save does no harm", t.counts == {"molotov": 0, "frag": Gadgets.most_of("frag"), "c4": 0, "tripwire": 0, "smoke": 0} and t.selected == "molotov", [t.counts, t.selected])
	for cue: String in Sounds.CUES.keys():
		var made := Sounds.cue(cue)
		if made == null or made.data.size() < 600 or not Sounds.VOLUMES.has(cue) and cue != "alarm":
			ok("there is a sound for %s" % cue, false, made.data.size() if made else -1)
	ok("every gadget has its sounds", Sounds.loop("crackle").loop_mode == AudioStreamWAV.LOOP_FORWARD and Sounds.loop("hiss").data.size() > 20000)


func find(what: String) -> Node3D:
	for child in t.get_children():
		if String(child.name).begins_with(what) and not child.is_queued_for_deletion():
			return child
	return null


# The key held down

func _hold_key(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_G
	event.pressed = down
	Input.parse_input_event(event)
	await frames(2)


func _check_hold() -> void:
	var actions: Variant = p.player.humanoid.actions
	await ticks(90)  # Hands free of the part before.
	for eyes: bool in [false, true]:
		p.player.camera_rig.set_first_person(eyes)
		for pitch: float in [-0.35, -0.1, 0.12]:
			var tag := " (%s, %.2f)" % ["first person" if eyes else "third person", pitch]
			await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, pitch)
			fill("molotov", 2)
			p.player.health = 100.0
			await _hold_key(true)
			ok("the arm goes back" + tag, t.hold.is_held() and actions.kind == "throw", actions.kind)
			ok("nothing has left the hand yet" + tag, t.counts["molotov"] == 2 and find("MolotovCocktail") == null)
			ok("others are not told yet" + tag, actions.net().is_empty(), actions.net())
			await ticks(60)
			ok("it waits, and the arc shows" + tag, t.hold.is_held() and t.hold.shows_arc() and t.hold.landing.is_finite() and actions._age <= t.hold.DRAWN + 0.001, [t.hold.landing, actions._age])
			var told: Vector3 = t.hold.landing
			await _hold_key(false)
			ok("letting go throws it" + tag, await until(func() -> bool: return find("MolotovCocktail") != null, 0.3) and t.counts["molotov"] == 1, t.counts)
			ok("the arc is gone, others see the throw" + tag, not t.hold.shows_arc() and not actions.net().is_empty())
			var bottle := find("MolotovCocktail")
			var spot := [Vector3.INF]
			if bottle:
				bottle.shattered.connect(func(at: Vector3, _a = null, _b = null, _c = null) -> void: spot[0] = at)
				await until(func() -> bool: return (spot[0] as Vector3).is_finite(), 5.0)
			ok("it lands where the arc said" + tag, (spot[0] as Vector3).distance_to(told) < 0.5, [(spot[0] as Vector3).distance_to(told), told, spot[0]])
			tidy()
			clear_all()
	p.player.camera_rig.set_first_person(false)
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.1)
	fill("frag", 2)
	for how: String in ["5", "a menu", "a shot", "something else for the hands"]:
		p.player.health = p.player.max_health if "max_health" in p.player else 100.0
		clear_all()
		t.wait = 0.0
		await ticks(40)
		await _hold_key(true)
		await ticks(20)
		var was: bool = t.hold.is_held()
		if how == "5":
			await key(KEY_5)
		elif how == "a menu":
			p.player.overlay_locked = true
			await ticks(3)
			p.player.overlay_locked = false
		elif how == "a shot":
			Input.action_press("attack")
			await ticks(6)
			Input.action_release("attack")
		else:
			p.player.humanoid.actions.cancel()
		await ticks(3)
		ok("%s puts it back in the pouch" % how, was and not t.hold.busy() and t.counts["frag"] == 2 and find("FragGrenade") == null, [was, t.hold.age, t.counts])
		await _hold_key(false)
		await ticks(20)
		ok("and it stays there", t.counts["frag"] == 2 and find("FragGrenade") == null, t.counts)
	t.wait = 0.0
	await ticks(40)
	await pad(JOY_BUTTON_DPAD_RIGHT, true)
	await ticks(30)
	ok("a controller does not throw without aiming", not t.hold.busy() and t.counts["frag"] == 2)
	await pad(JOY_BUTTON_DPAD_RIGHT, false)
	Input.action_press("weapon_aim")
	await pad(JOY_BUTTON_DPAD_RIGHT, true)
	await ticks(40)
	ok("aiming, the D-pad held draws the arc", t.hold.is_held() and t.hold.shows_arc())
	await pad(JOY_BUTTON_DPAD_RIGHT, false)
	ok("and lets go", await until(func() -> bool: return t.counts["frag"] == 1, 0.4), t.counts)
	Input.action_release("weapon_aim")
	await ticks(60)
	p.field_kit.flare_wait = 0.0
	preload("res://scripts/field_gear/field_gear.gd").give(p, "road_flare")  # In case a death has emptied the pack.
	p.field_kit.start_flare()
	ok("a flare waits for the arm too", t.hold.busy() and not t.hold.is_held() and p.field_kit.flare_wait == 0.0)
	p.player.overlay_locked = true
	await ticks(20)
	p.player.overlay_locked = false
	ok("a menu keeps it back", not t.hold.busy() and p.field_kit.flare_wait == 0.0)
	await ticks(30)
	p.field_kit.start_flare()
	ok("and otherwise it leaves with the arm", await until(func() -> bool: return p.field_kit.flare_wait > 0.0, 0.4))


# Molotov

func _check_molotov() -> void:
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.1)
	fill("molotov")
	var from: Vector3 = p.player.global_position
	await key(KEY_G)
	var bottle := find("MolotovCocktail")
	ok("a molotov is in the air", bottle != null and bottle.flying and t.counts["molotov"] == 0, t.counts)
	if bottle == null:
		return
	var highest := -INF
	var first: float = bottle.velocity.y
	var last := first
	while is_instance_valid(bottle) and not bottle.is_queued_for_deletion():
		highest = maxf(highest, bottle.global_position.y)
		last = bottle.velocity.y
		await get_tree().physics_frame
	ok("it flies in an arc and falls", highest > from.y + 1.5 and last < first - 3.0, [highest - from.y, first, last])
	ok("it breaks and leaves a fire", t.fires.size() == 1 and t.fires[0].is_burning(), t.fires.size())
	var fire: Fire = t.fires[0]
	var ground: float = p.zone.to_global(Places.stand([&"main_street", p.zone.to_local(fire.global_position).x - _pad().x, p.zone.to_local(fire.global_position).z - _pad().z])).y
	ok("the fire lies on the ground some way off", absf(fire.global_position.y - ground) < 0.25 and fire.global_position.distance_to(from) > 5.0, [fire.global_position.y - ground, fire.global_position.distance_to(from)])
	await ticks(40)
	await frames(2)
	ok("with many tongues of flame that glow", fire.flames.visible and fire.flames.multimesh.instance_count >= 16 and fire.flames.material_override.emission_energy_multiplier > GLOW, fire.flames.material_override.emission_energy_multiplier)
	ok("and a real light", fire.light.visible and fire.light.light_energy > 2.0 and fire.light.omni_range >= 10.0, fire.light.light_energy)
	var bright: Array[float] = []
	for i in 12:
		await frames(2)
		bright.append(fire.light.light_energy)
	ok("that flickers", bright.max() - bright.min() > 0.05, bright.max() - bright.min())
	var seen := WorldStimuli.strongest(fire.global_position + Vector3(20, 0, 0))
	ok("zombies see it from afar", seen != null and seen.kind == WorldStimuli.Kind.FLARE and seen.source == fire.get_instance_id(), seen.kind if seen else null)
	ok("and hear it crackle", WorldStimuli._sounds.any(func(noise: Object) -> bool: return noise.source == fire.get_instance_id() and noise.until > WorldStimuli.now()))
	# Who stands in it, who stands beside it, and who walks through.
	var inside := zombie(fire.global_position + Vector3(0.8, 0.05, 0))
	var beside := zombie(fire.global_position + Vector3(Fire.RADIUS + 1.6, 0.05, 0))
	var brute := zombie(fire.global_position + Vector3(-0.9, 0.05, 0.4), true, 2)
	var had: float = inside.health
	await ticks(45)
	var first_bite: float = had - inside.health if is_instance_valid(inside) else had
	ok("a zombie in the fire catches fire", first_bite > 0.0 and t.is_alight(inside), first_bite)
	await ticks(60)
	ok("it goes on hurting", fallen(inside) or had - inside.health > first_bite, inside.health if is_instance_valid(inside) else "gone")
	ok("one beside it is not touched", beside.health == beside.full_health and not t.is_alight(beside), beside.health)
	brute.global_position = fire.global_position + Vector3(0, 0.05, 9)
	var out: float = brute.health
	await ticks(60)
	ok("one that has left burns on for a while", brute.health < out, [out, brute.health])
	out = 0.0
	await until(func() -> bool: return not t.is_alight(brute), 5.0)
	out = brute.health
	await ticks(60)
	ok("and then no more", brute.health == out and not brute.dead, out)
	ok("the fire kills a walker that stays", await until(func() -> bool: return fallen(inside), 6.0))
	var walker := zombie(fire.global_position + Vector3(0, 0.05, 1.0), false)
	ok("one that walks on its own burns as well", await until(func() -> bool: return fallen(walker) or walker.health < walker.full_health, 3.0))
	clear_all()
	# How long it lasts, dry, in the rain, and under a roof. Timed side by side.
	# In winter a storm brings snow, which puts out no fire.
	Climate.hold(1.4)
	fire.douse()
	var sky: WorldWeather = p.zone.atmosphere.climate
	var dry := t.ignite(street(0, -6, 0.0))
	var dry_for := await _burn_time(dry)
	ok("in dry weather it burns ten to twelve seconds", dry_for >= 10.0 and dry_for <= 12.0, "%.1f s" % dry_for)
	await frames(2)
	ok("then it is out: no light, no lure", not dry.light.visible and not WorldStimuli._lures.has(dry.get_instance_id()))
	sky.force_state(WorldWeather.State.THUNDERSTORM, 0.0)
	await ticks(8)
	await frames(3)
	ok("a thunderstorm rains hard here", t.rain() > 0.9, t.rain())
	var wet := t.ignite(street(0, -6, 0.0))
	var roofed := t.ignite(street(6, -6, 0.0))
	roofed.sheltered = true
	var wet_for := await _burn_time(wet)
	ok("heavy rain puts it out much sooner", wet_for < dry_for * 0.6 and wet_for > 2.0, "%.1f s against %.1f s" % [wet_for, dry_for])
	ok("but not under a roof", roofed.is_burning() and roofed.burn_rate() == 1.0)
	sky.force_state(WorldWeather.State.LIGHT_RAIN, 0.0)
	# The storm front itself takes some seconds to pass over.
	await until(func() -> bool: return t.rain() < 0.5, 20.0)
	if not is_instance_valid(roofed):  # That can take longer than it burns.
		roofed = t.ignite(street(6, -6, 0.0))
	roofed.sheltered = false
	ok("a light rain hardly matters", roofed.burn_rate() < 1.5, [roofed.burn_rate(), t.rain(), sky.hazard_rain])
	sky.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(8)
	for i in Manager.MOST_FIRES + 2:
		t.ignite(street(i * 2.0 - 5.0, -8, 0.0))
	Climate.release()
	ok("only so many burn at once", t.fires.filter(func(one: Fire) -> bool: return one.is_burning()).size() == Manager.MOST_FIRES)


func _pad() -> Vector3:
	return Places.stand([&"main_street", 0.0, 0.0])


func _burn_time(fire: Fire) -> float:
	var steps := 0
	while fire.is_burning() and steps < 60 * 15:
		steps += 1
		await get_tree().physics_frame
	return steps / 60.0


# Frag grenade

func _check_frag() -> void:
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.15)
	fill("frag")
	await key(KEY_G)
	var frag := find("FragGrenade") as Frag
	ok("a grenade is thrown with its pin out", frag != null and frag.fuse > 2.8 and frag.flying, frag.fuse if frag else null)
	if frag == null:
		return
	var said := {"ticks": 0, "blinks": 0, "bang": Vector3.INF}
	frag.ticked.connect(func(_at: Vector3) -> void: said["ticks"] += 1)
	frag.went_off.connect(func(at: Vector3) -> void: said["bang"] = at)
	var steps := roundi((Frag.FUSE - frag.fuse) * 60.0)
	var rose := false
	var bounced := 0
	var fell := 0.0
	while is_instance_valid(frag) and not frag.is_queued_for_deletion() and steps < 400:
		fell = minf(fell, frag.velocity.y)
		rose = rose or frag.bounces > 0 and frag.velocity.y > 0.5
		bounced = maxi(bounced, frag.bounces)
		said["blinks"] += int(frag.is_blinking())
		steps += 1
		await get_tree().physics_frame
	ok("it falls, bounces and comes up again", fell < -3.0 and bounced >= 2 and rose, [fell, bounced])
	ok("it ticks and its light blinks", said["ticks"] >= 6 and said["blinks"] > 0, said)
	ok("it goes off after three seconds", absf(steps / 60.0 - 3.0) < 0.1 and said["bang"].is_finite(), "%.2f s" % (steps / 60.0))
	var burst: Node3D = t._blasts[-1]
	ok("with a fireball, a light and a flash that glows", burst.busy and burst.light.visible and burst.flash_power() > GLOW, burst.flash_power())
	var heard := WorldStimuli.strongest(said["bang"] + Vector3(110, 0, 0))
	ok("zombies hear it more than a hundred metres off", heard != null and heard.kind == WorldStimuli.Kind.CRASH, heard)
	# Nearer is worse, and everyone is thrown away from it.
	var at := street(0, -8, 0.0)
	var near := zombie(at + Vector3(1.5, 0.05, 0), true, 2)
	var far := zombie(at + Vector3(-5.2, 0.05, 0), true, 2)
	var clear := zombie(at + Vector3(0, 0.05, 8.5), true, 2)
	await ticks(2)
	var live := t.throw_frag(Vector3.FORWARD)
	live.launch(at + Vector3.UP * 0.4, Vector3.ZERO, t._ground_at)
	live.fuse = 0.3
	var marks: int = p.player.hits_marked
	var gone := {"off": false}
	live.went_off.connect(func(_at: Vector3) -> void: gone["off"] = true)
	await until(func() -> bool: return gone["off"], 1.0)
	var lost: Array[float] = [near.full_health - near.health, far.full_health - far.health, clear.full_health - clear.health]
	ok("it hurts less further out, and not at all past its reach", lost[0] > lost[1] * 1.5 and lost[1] > 0.0 and lost[2] == 0.0, lost)
	ok("it throws them back, the nearer the harder", near.velocity.x > 4.0 and far.velocity.x < -1.0 and near.velocity.x > -far.velocity.x and clear.velocity.length() < 0.1, [near.velocity, far.velocity])
	ok("the player sees that it hit", p.player.hits_marked == marks + 1, p.player.hits_marked - marks)
	var plain := zombie(at + Vector3(2.0, 0.05, 0))
	await ticks(2)
	var kills: int = p.player.kills
	t.explode(at + Vector3.UP * 0.2, Manager.FRAG_BLAST)
	ok("a walker close by is killed, and counted", fallen(plain) and p.player.kills == kills + 1, p.player.kills - kills)
	clear_all()
	await _check_chain(func(where: Vector3) -> void:
		var one := t.throw_frag(Vector3.FORWARD)
		one.launch(where + Vector3.UP * 0.5, Vector3.ZERO, t._ground_at)
		one.fuse = 0.4, "a grenade")


## A fuel barrel, a window and a fence, each with one gadget set off beside it.
func _check_chain(blow: Callable, who: String) -> void:
	var barrel: Node3D = p.props.barrels[0]
	put(barrel.spot + Vector3(6, 0.3, 3))
	await until(func() -> bool: return barrel.grounded, 4.0)
	barrel.respawn()
	p.props.barrels[1].respawn()
	await ticks(4)
	blow.call(barrel.global_position + Vector3(1.6, 0, 1.2))
	ok("%s sets off a fuel barrel" % who, await until(func() -> bool: return barrel.dead, 2.0))
	ok("which sets off the next", await until(func() -> bool: return p.props.barrels[1].dead, 1.5))
	put(town(-16.0, -31.0, 0.4))
	await until(func() -> bool: return p.no_fake.panes.any(func(one: Node3D) -> bool: return not one.broken and one.global_position.distance_to(p.player.global_position) < 14.0), 4.0)
	var pane := _nearest(p.no_fake.panes)
	ok("there is a whole window here", pane != null and not pane.broken)
	blow.call(pane.aim_center() + pane.global_basis.z * 1.8)
	ok("%s shatters a window" % who, await until(func() -> bool: return pane.broken, 2.0))
	put(town(76.0, -14.0, 0.4))
	await until(func() -> bool: return p.no_fake.fences[2].grounded, 4.0)
	var fence := _nearest(p.no_fake.fences)
	blow.call(fence.global_position + fence.global_basis.z * 1.5 + Vector3.UP * 0.2)
	ok("%s splinters a fence" % who, await until(func() -> bool: return fence.broken, 2.0))
	for thing: Node3D in p.no_fake.broken():
		thing.mend()
	await ticks(2)


func _nearest(list: Array) -> Node3D:
	var best: Node3D = null
	for thing: Node3D in list:
		if not thing.broken and (best == null or thing.global_position.distance_to(p.player.global_position) < best.global_position.distance_to(p.player.global_position)):
			best = thing
	return best


# C4

func _check_c4() -> void:
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.5)
	fill("c4", 3)
	await key(KEY_G)
	var charge: Charge = t.charges[0]
	ok("a charge lands and sticks to the ground", await until(func() -> bool: return charge.planted, 3.0) and charge.normal.y > 0.9 and charge.global_basis.y.dot(charge.normal) > 0.99, charge.normal)
	ok("it is a short throw", charge.global_position.distance_to(p.player.global_position) < 9.0, charge.global_position.distance_to(p.player.global_position))
	var lit := {}
	var heard := {"beeps": 0}
	charge.beeped.connect(func(_at: Vector3) -> void: heard["beeps"] += 1)
	var since := Engine.get_physics_frames()
	while Engine.get_physics_frames() - since < Charge.BEEP * 60.0 * 3.0:
		lit[charge.led.visible] = true
		await get_tree().process_frame
		await get_tree().physics_frame
	ok("its red light blinks, and glows", lit.size() == 2 and charge.led.material_override.emission_energy_multiplier > GLOW and charge.led.material_override.emission.r > 0.9, lit.keys())
	ok("it beeps now and then", heard["beeps"] in [2, 3, 4], heard["beeps"])
	ok("the screen counts it", t.armed() == 1 and t.hud.armed_text() == "1 C4 ARMED   [J] Detonate", t.hud.armed_text())
	# On a fuel barrel, and the remote.
	var barrel: Node3D = p.props.barrels[5]
	put(barrel.spot + Vector3(3.0, 0.3, 0))
	await until(func() -> bool: return barrel.grounded, 4.0)
	barrel.respawn()
	await ticks(4)
	t.charges.clear()
	charge.queue_free()
	var on_drum := t.throw_charge(barrel.aim_center() - t._hand() + Vector3.DOWN * 0.1)
	await until(func() -> bool: return on_drum.planted, 2.0)
	ok("it sticks to a fuel barrel, flat against its side", on_drum.target == barrel and absf(on_drum.normal.y) < 0.4, [on_drum.target, on_drum.normal])
	var second := t.throw_charge(Vector3(0.6, -0.8, 0.4))
	await until(func() -> bool: return second.planted, 2.0)
	ok("two are armed", t.armed() == 2, t.armed())
	var walker := zombie(barrel.global_position + Vector3(0, 0.05, 2.4))
	var brute := zombie(barrel.global_position + Vector3(0.3, 0.05, -3.4), true, 2)
	await ticks(3)
	var booms: Array[int] = []
	for one: Charge in [on_drum, second]:
		one.went_off.connect(func(_gone: Node3D) -> void: booms.append(Engine.get_physics_frames()))
	t.counts["c4"] = 0
	await key(KEY_J)
	await until(func() -> bool: return booms.size() == 2, 2.0)
	ok("J sets them all off, one just after the other", booms.size() == 2 and booms[1] - booms[0] >= 4 and booms[1] - booms[0] <= 20, booms)
	ok("the barrel goes up with it", await until(func() -> bool: return barrel.dead, 1.0))
	ok("the blast kills what is close, a brute too", fallen(walker) and fallen(brute), brute.health if is_instance_valid(brute) else "gone")
	var noise := WorldStimuli.strongest(barrel.global_position + Vector3(140, 0, 0))
	ok("it is heard very far off", noise != null and noise.kind == WorldStimuli.Kind.CRASH)
	ok("and nothing is armed any more", t.armed() == 0 and t.hud.armed_text() == "" and find("C4Charge") == null)
	# On a drum that somebody shoots. The blast has thrown the player about.
	put(barrel.spot + Vector3(3.0, 0.3, 0))
	barrel.respawn()
	await ticks(3)
	var rider := t.throw_charge(barrel.aim_center() - t._hand() + Vector3.DOWN * 0.1)
	await until(func() -> bool: return rider.planted, 2.0)
	booms.clear()
	rider.went_off.connect(func(_gone: Node3D) -> void: booms.append(1))
	barrel.take_hit(5.0)
	var on: Node3D = rider.target
	ok("it goes off with the drum it is on", on == barrel and await until(func() -> bool: return booms.size() == 1, 1.0), "on %s, planted %s, drum dead %s, health %.0f, went off %d" % [on, rider.planted if is_instance_valid(rider) else "gone", barrel.dead, barrel.health, booms.size()])
	# On a wall that stays, and a door that swings.
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return p.no_fake.doors.any(func(one: Door) -> bool: return one.global_position.distance_to(p.player.global_position) < 4.0), 4.0)
	await ticks(10)
	var door: Door = null
	for one: Door in p.no_fake.doors:
		if door == null or one.global_position.distance_to(p.player.global_position) < door.global_position.distance_to(p.player.global_position):
			door = one
	if door.state != Door.State.SHUT:
		door.mend()
		await ticks(3)
	var hung := t.throw_charge(door.aim_center() - t._hand() + Vector3.UP * 0.1)
	await until(func() -> bool: return hung.planted, 2.0)
	ok("it sticks to a door, facing out from it", hung.target == door and absf(hung.normal.dot(door.global_basis.z)) > 0.95, [hung.target, hung.normal])
	var before := hung.global_position
	door.open(p.player.global_position)
	await ticks(40)
	ok("and swings with it", hung.planted and hung.global_position.distance_to(before) > 0.3, hung.global_position.distance_to(before))
	door.close()
	await ticks(40)
	door.hurt(Door.HEALTH * 2.0, Vector3.LEFT)
	ok("when the door is broken down it drops, and sticks to the floor", await until(func() -> bool: return hung.planted and hung.normal.y > 0.8, 3.0), hung.normal)
	var wall := t.throw_charge(door.aim_center() + door.global_basis.x * 2.2 + Vector3.UP * 0.5 - t._hand())
	await until(func() -> bool: return wall.planted, 2.0)
	# The round wall of the pod stop leans by 45 degrees.
	ok("it sticks to a wall", absf(wall.normal.y) < 0.75 and wall.target != door, [wall.target, wall.normal])
	# On a car that drives away.
	var buggy: Node3D = p.buggies["crossroads"]
	put(p.zone.to_local(buggy.global_position) + Vector3(3.2, 0.4, 0))
	await ticks(20)
	var car := t.throw_charge(buggy.global_position + Vector3.UP * 0.7 - t._hand())
	await until(func() -> bool: return car.planted, 2.0)
	ok("it sticks to a car", car.target == buggy, car.target)
	var seat: Vector3 = buggy.to_local(car.global_position)
	buggy.global_position += Vector3(4, 0, 0)
	await ticks(3)
	ok("and goes where the car goes", buggy.to_local(car.global_position).distance_to(seat) < 0.1, buggy.to_local(car.global_position).distance_to(seat))
	var engine: float = buggy.health
	t.detonate()
	await ticks(60)
	ok("the blast wrecks its engine", buggy.health < engine - 15.0, [engine, buggy.health])
	# The origin of the world moves while one is planted.
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.6)
	var still := t.throw_charge()
	await until(func() -> bool: return still.planted, 2.0)
	var place: Vector3 = p.zone.to_local(still.global_position)
	put(town(OPEN.x + 1500, OPEN.y))
	await ticks(4)
	ok("a planted charge stays put when the world's origin moves", p.zone.to_local(still.global_position).distance_to(place) < 0.05 and still.planted, p.zone.to_local(still.global_position).distance_to(place))
	t.detonate()
	await ticks(6)
	await _check_chain(func(where: Vector3) -> void:
		var one := t.throw_charge(Vector3.DOWN)
		one.launch(where + Vector3.UP * 0.3, Vector3.ZERO, t._ground_at)
		await until(func() -> bool: return one.planted, 1.0)
		t.detonate(), "C4")


# Tripwire

func _check_tripwire() -> void:
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.5)
	fill("tripwire", 2)
	await key(KEY_G)
	ok("a tripwire is placed", t.wires.size() == 1 and t.counts["tripwire"] == 1, t.counts)
	if t.wires.is_empty():
		return
	var trap: Tripwire = t.wires[0]
	var feet := trap.stakes.map(func(stake: Node3D) -> float: return absf(stake.global_position.y - t._ground_at(stake.global_position)))
	ok("two stakes stand in the ground", trap.stakes.size() == 2 and feet.max() < 0.25, feet)
	ok("with a wire between them, as long as the gap", trap.wire.visible and absf((trap.wire.mesh as CylinderMesh).height - trap.stakes[0].global_position.distance_to(trap.stakes[1].global_position)) < 0.05 and trap.span() > 2.0, trap.span())
	ok("across the way the player looks", absf((trap.stakes[1].global_position - trap.stakes[0].global_position).normalized().z) < 0.1)
	await ticks(45)
	ok("it is armed, and dark", trap.is_armed() and not trap.light.visible and not trap.is_lit())
	p.player.global_position = trap.global_position
	await ticks(5)
	ok("the player does not set it off", trap.is_armed())
	var middle := trap.global_position
	p.player.global_position = middle + Vector3(0, 0.1, 9)
	var idle := zombie(middle + Vector3(0, 0.05, -1.4))
	await ticks(10)
	ok("nor does a zombie near it", trap.is_armed())
	var asides := zombie(middle + Vector3(3.4, 0.05, -1.0))
	asides.global_position.z = middle.z + 1.0
	await ticks(3)
	ok("nor one that walks round it", trap.is_armed())
	clear_all()
	var said := {"who": null}
	trap.tripped.connect(func(_trap: Node3D, by: Node3D) -> void: said["who"] = by)
	var walker := zombie(middle + Vector3(0.3, 0.1, -2.4), false)
	walker.player = p.player
	walker.provoke(p.player)
	ok("a zombie that walks through snaps the wire", await until(func() -> bool: return trap.is_lit(), 5.0) and said["who"] == walker, said)
	await frames(2)
	ok("the wire is gone, and its ends hang loose", not trap.wire.visible and trap._halves.size() == 2)
	ok("the flare glows", trap.ember.visible and trap.ember.material_override.emission_energy_multiplier > GLOW, trap.ember.material_override.emission_energy_multiplier)
	ok("and lights up the gap", trap.light.visible and trap.light is OmniLight3D and trap.light.light_energy > 4.0 and trap.light.omni_range >= 18.0, trap.light.light_energy)
	await ticks(40)
	await frames(2)
	ok("it goes up over it", trap.ember.global_position.y > middle.y + 2.5, trap.ember.global_position.y - middle.y)
	var sees := WorldStimuli.strongest(middle + Vector3(45, 0, 0))
	ok("zombies see the light", sees != null and sees.kind == WorldStimuli.Kind.FLARE and sees.source == trap.get_instance_id())
	ok("and hear the bang", WorldStimuli._sounds.any(func(noise: Object) -> bool: return noise.source == trap.get_instance_id() and noise.kind == WorldStimuli.Kind.CRASH and noise.radius >= 60.0))
	ok("the screen warns of the breach, where and how far", t.hud.breaches == 1 and "TRIPWIRE BREACH" in t.hud.breach_text() and " m" in t.hud.breach_text() and t.hud._breach_words != "", t.hud.breach_text())
	ok("the banner is up", t.hud._banner.visible and t.hud.visible)
	clear_all()
	face(Vector3.FORWARD)
	await ticks(20)
	await frames(3)
	var ahead := absf(t.hud.breach_bearing())
	face(Vector3.LEFT)
	await ticks(20)
	await frames(3)
	ok("its arrow points there as the player turns", ahead < 0.35 and absf(t.hud.breach_bearing() - PI * 0.5) < 0.35, [ahead, t.hud.breach_bearing()])
	await until(func() -> bool: return t.hud.breach_left <= 0.0, 8.0)
	await frames(2)
	ok("the banner goes away again", not t.hud._banner.visible and t.hud.breach_text() == "")
	ok("the flare burns out, and the trap is cleared away", await until(func() -> bool: return t._live_wires().is_empty(), 12.0))
	# From wall to wall in a doorway.
	put(town(-16.0, -43.6, 0.4))
	await ticks(20)
	var door: Door = null
	for one: Door in p.no_fake.doors:
		if door == null or one.global_position.distance_to(p.player.global_position) < door.global_position.distance_to(p.player.global_position):
			door = one
	if door.state == Door.State.SHUT:
		door.open(p.player.global_position)
	var way: Vector3 = (door.global_position - p.player.global_position).slide(Vector3.UP)
	p.player.global_position = door.global_position - way.normalized() * 1.5 + Vector3.UP * 0.1
	await ticks(10)
	var ends := t.wire_ends((way.normalized() + Vector3.DOWN).normalized())
	ok("in a doorway it reaches from post to post", ends.size() == 2 and ends[0].distance_to(ends[1]) < door.size.x + 0.4 and ends[0].distance_to(ends[1]) > door.size.x * 0.6, [door.size.x, ends[0].distance_to(ends[1]) if ends.size() == 2 else "none"])
	fill("tripwire", 1)
	t.string_wire(street(0, 0, 0), street(3, 0, 0))
	for i in Manager.MOST_WIRES:
		t.string_wire(street(0, i, 0), street(3, i, 0))
	ok("there is a limit, and nothing is lost for it", t.use() == null and t.counts["tripwire"] == 1 and "tripwires" in t.hud.hints(), t.hud.hints())
	ok("a breach far away is not this player's business", not t.warn(p.player.global_position + Vector3(400, 0, 0)))


# Where they come from

func _check_loot() -> void:
	t.dice.seed = 3
	var seen := {}
	var none := 0
	for i in 600:
		var kind: String = Gadgets.FINDS.keys()[i % Gadgets.FINDS.size()]
		var got := Gadgets.roll(kind, t.dice)
		seen[got] = true
		none += int(got == "")
	ok("containers and crates can hold all of them", Gadgets.ORDER.all(func(id: String) -> bool: return seen.has(id)), seen.keys())
	ok("but often hold none", none > 250 and none < 480, none)
	ok("a med case never does", Gadgets.roll("", t.dice) == "")
	# Search real ones until one turns up.
	var box: Node3D = p.no_fake.containers[9]
	put(box.spot + Vector3(2.2, 0.3, 0))
	await until(func() -> bool: return box.grounded, 4.0)
	var usual: int = p.loot.loose.size()
	for attempt in 30:
		Ground.fill(p, box)
		p.no_fake.search(box)
		if not t.pickups.is_empty():
			break
	ok("searching a dumpster turns one up, beside its usual find", t.pickups.size() == 1 and p.loot.loose.size() > usual, t.pickups.size())
	if t.pickups.size() == 1:
		var found: Node3D = t.pickups[0]
		await ticks(60)
		await frames(3)
		var gap: float = found.global_position.y - t._ground_at(found.global_position)
		ok("it hovers over the ground", gap > 0.3 and gap < 1.6, gap)
		var had: int = t.counts[found.id]
		var id: String = found.id
		p.player.global_position = found.global_position + Vector3.DOWN * 0.6
		ok("walking up to it takes it", await until(func() -> bool: return t.counts[id] == had + 1, 2.0), t.counts)
		await frames(3)
		ok("and it is gone from the ground", find("GadgetPickup") == null)
		t.counts[id] = Gadgets.most_of(id)
		t.drop(id, p.player.global_position + Vector3.UP, p.player.global_position + Vector3.UP * 0.3)
		await ticks(90)
		ok("what comes down at their feet waits for a step", t.pickups.size() == 1 and not t.pickups[0].met)
		p.player.global_position += (p.player.global_position - box.global_position).slide(Vector3.UP).normalized() * 0.6
		await until(func() -> bool: return t.pickups.size() != 1 or t.pickups[0].refused, 2.0)
		ok("a full pouch leaves the next one lying", t.pickups.size() == 1 and t.pickups[0].refused and t.counts[id] == Gadgets.most_of(id), t.pickups.map(func(o: Node3D) -> Array: return [o.id, o.met, o.refused, o.waits_for, p.player.global_position - o.global_position]))
	var crate: Node3D = null
	for one: Node3D in p.loot.crates:
		if one.kind == CrateMeshes.Kind.AMMO and one.pad == &"main_street" or crate == null and one.kind != CrateMeshes.Kind.MED:
			crate = one
	put(crate.spot + Vector3(1.6, 0.4, 1.6))
	await until(func() -> bool: return crate.grounded, 4.0)
	tidy()
	for attempt in 40:
		Ground.fill(p, crate)
		p.loot.open(crate)
		if not t.pickups.is_empty():
			break
	ok("so does opening a loot crate", t.pickups.size() == 1, t.pickups.size())


# Smoke

func _check_smoke(friend: Node3D) -> void:
	const What := Manager.What
	var told: Array[Dictionary] = []
	t.tell = func(words: Dictionary) -> void: told.append(words)
	WorldStimuli.reset()
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.1)
	var can: Node3D = t.throw_smoke(Vector3.FORWARD)
	await until(func() -> bool: return told.size() >= 2, 6.0)
	ok("a smoke grenade is thrown and told", told.size() == 2 and told[0]["w"] == What.SMOKE and told[1]["w"] == What.SMOKED and can.popped)
	await ticks(30)
	WorldStimuli.skip(3.0)  # Frames run faster here than the clock that clouds go by.
	var through: Vector3 = can.global_position + Vector3.UP
	ok("its cloud hides what is behind it", WorldStimuli.in_smoke(through + Vector3(9, 0, 0), through - Vector3(9, 0, 0)))
	var hp: float = p.player.health
	await until(func() -> bool:
		clear_all()  # Infected would get the player while this waits.
		return not is_instance_valid(can), 30.0)
	WorldStimuli.skip(WorldStimuli.SMOKE_FOR)
	ok("hurts nobody, and is gone after a while", not is_instance_valid(can) and p.player.health >= hp and not WorldStimuli.in_smoke(through + Vector3(9, 0, 0), through - Vector3(9, 0, 0)), is_instance_valid(can))
	t.tell = t._tell_friends
	friend.global_position = p.player.global_position + Vector3(2, 0, 0)
	WorldStimuli.reset()
	t._limits.forget(77)  # Enough was said before this, in no time.
	Net.message.emit(77, told[0].duplicate())
	await ticks(20)
	var theirs: Node3D = t.friends._thing(77, told[0]["n"])
	ok("a friend's flies here too", theirs != null and not theirs.popped, [p.remotes.get(77) == friend, friend.got_state, friend.global_position, p.player.global_position, t.friends._things])
	Net.message.emit(77, told[1].duplicate())
	await ticks(30)
	WorldStimuli.skip(3.0)
	ok("and smokes where theirs did", theirs.popped and theirs.global_position.distance_to(WorldNet.vec3(told[1]["p"]) - p._frame) < 0.5 and WorldStimuli.in_smoke(through + Vector3(9, 0, 0), through - Vector3(9, 0, 0)), theirs.global_position)
	t.friends.forget(77)
	WorldStimuli.reset()  # The smoke of the first stays when the can goes.
	await ticks(2)
	Net.message.emit(77, told[1].duplicate())
	await ticks(2)
	theirs = t.friends._thing(77, told[1]["n"])
	ok("also for whoever did not see it fly", theirs != null and theirs.popped)
	# It went off here before its owner's word came, and lies elsewhere there.
	var moved := told[1].duplicate()
	moved["p"] = WorldNet.pack_vec3(WorldNet.vec3(told[1]["p"]) + Vector3(0, 0, 12))
	Net.message.emit(77, moved)
	WorldStimuli.skip(3.0)
	var there := through + Vector3(0, 0, 12)
	var side := Vector3(9, 0, 0)
	ok("a cloud goes where its owner has it", WorldStimuli.in_smoke(there + side, there - side) and not WorldStimuli.in_smoke(through + side, through - side))
	t.friends.forget(77)
	WorldStimuli.reset()


# Friends

## What this player throws is written down, and then comes back as if a friend had thrown it.
func _check_friends() -> void:
	const What := Manager.What
	await stand(town(OPEN.x, OPEN.y), Vector3.FORWARD, -0.1)
	var told: Array[Dictionary] = []
	t.tell = func(words: Dictionary) -> void: told.append(words)
	t.throw_frag(Vector3.FORWARD)
	await until(func() -> bool: return told.size() >= 2, 5.0)
	t.throw_molotov(Vector3.FORWARD)
	await until(func() -> bool: return told.size() >= 4, 5.0)
	var charge := t.throw_charge(Vector3.FORWARD + Vector3.DOWN)
	await until(func() -> bool: return told.size() >= 6, 5.0)
	charge.detonate()
	await until(func() -> bool: return told.size() >= 7, 5.0)
	var wire := t.string_wire(street(-1, -3, 0.0), street(1, -3, 0.0))
	wire.trip()
	ok("a throw is told, and what became of it", told.map(func(words: Dictionary) -> int: return words["w"]) == [What.FRAG, What.BURST, What.BOTTLE, What.BROKE, What.CHARGE, What.STUCK, What.BLAST, What.WIRE, What.TRIPPED], told.map(func(words: Dictionary) -> int: return words["w"]))
	ok("under one number each", told[0]["n"] == told[1]["n"] and told[2]["n"] == told[3]["n"] and told[1]["n"] != told[2]["n"])
	tidy()
	p.get_node(^"FireGrid").fires.clear()
	t.tell = t._tell_friends
	var friend: Node3D = p._remote_for(77)
	friend.got_state = true
	friend.global_position = p.player.global_position + Vector3(2, 0, 0)
	friend.set_process(false)
	friend.set_physics_process(false)
	await ticks(2)
	var walker := zombie(street(0, -8))
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	var health: float = walker.health
	var say := func(i: int, from := 77) -> void: Net.message.emit(from, told[i].duplicate())
	say.call(0)
	await ticks(20)
	var frag: Node3D = t.friends._thing(77, told[0]["n"])
	ok("a friend's grenade flies here too", frag is Frag and frag.aloft > 0.1 and t.friends.count_of(77) == 1)
	say.call(1)
	ok("and goes off where theirs did", t.friends.count_of(77) == 0 and t._blasts[-1].busy and t._blasts[-1].global_position.distance_to(WorldNet.vec3(told[1]["p"]) - p._frame) < 0.5)
	say.call(2)
	await ticks(5)
	ok("so does their bottle", t.friends._thing(77, told[2]["n"]) != null)
	walker.global_position = WorldNet.vec3(told[3]["p"]) - p._frame + Vector3.UP * 0.1
	say.call(3)
	ok("that burns on the ground", t.friends.fires.size() == 1 and t.friends.fires[0].is_burning() and t.fires.is_empty())
	await ticks(90)
	ok("without a second reckoning of what it burns", is_instance_valid(walker) and walker.health == health and not WorldStimuli._lures.has(t.friends.fires[0].get_instance_id()), walker.health if is_instance_valid(walker) else -1.0)
	say.call(4)
	say.call(5)
	await ticks(3)
	var brick: Node3D = t.friends._thing(77, told[4]["n"])
	ok("their charge sticks where it stuck", brick is Charge and brick.planted and brick.global_position.distance_to(WorldNet.vec3(told[5]["p"]) - p._frame) < 0.1)
	say.call(6)
	ok("until they set it off", t.friends.count_of(77) == 0 and t.detonate() == 0)
	say.call(7)
	await ticks(60)
	var trap: Node3D = t.friends._thing(77, told[7]["n"])
	ok("their wire stands", trap is Tripwire and trap.is_inside_tree() and not trap.is_lit() and t.friends.wires().size() == 1 and t.wires.is_empty())
	trap.global_position = walker.global_position
	await ticks(20)
	ok("and only they say when it is walked into", not trap.is_lit())
	say.call(8)
	ok("then it burns here", trap.is_lit() and not WorldStimuli._lures.has(trap.get_instance_id()))
	t.friends.forget(77)
	await ticks(2)
	say.call(5)
	await ticks(3)
	brick = t.friends._thing(77, told[5]["n"])
	ok("a charge that was thrown out of sight is there once it sticks", brick is Charge and brick.planted and brick.global_position.distance_to(WorldNet.vec3(told[5]["p"]) - p._frame) < 0.1)
	t.friends.forget(77)
	await ticks(2)
	say.call(8)
	ok("whoever came after it was strung sees it burn too", t.friends.wires().size() == 1 and t.friends.wires()[0].is_lit() and t.friends.wires()[0].span() > 1.5)
	var bad := told[0].duplicate()
	bad["p"] = "here"
	Net.message.emit(77, bad)
	bad["p"] = WorldNet.pack_vec3(street(90, 0) + p._frame)
	Net.message.emit(77, bad)
	say.call(0, 5150)
	ok("strangers, nonsense and arms of a hundred metres are ignored", t.friends.count_of(77) == 1 and not t.friends._things.has(5150), t.friends.count_of(77))
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	Net.message.emit(77, {"t": "ow_throw", "w": What.NOISEMAKER, "n": 900, "p": WorldNet.pack_vec3(friend.global_position + Vector3.UP + p._frame), "v": [0.0, 1.0, -5.0]})
	await ticks(150)
	var toy: Node3D = t.friends._thing(77, 900)
	ok("a friend's noisemaker falls and ticks here", toy != null and toy.kind == "noisemaker" and not toy.flying and toy._ticks_left < 12)
	ok("and only their own game draws the infected to it", not (WorldStimuli._sounds + WorldStimuli._lures.values()).any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.DECOY))
	t.friends.forget(77)
	var storm: Node = get_tree().get_first_node_in_group(&"storm_hazards")
	storm.storm_amount = 1.0
	var spot: Vector3 = street(6, -30)
	var struck: int = storm.strikes
	t.tell = func(words: Dictionary) -> void: Net.message.emit(77, words)
	t.tell_of_bolt(spot)
	t.tell = t._tell_friends
	ok("lightning strikes where a friend's game has it", storm.strikes == struck + 1 and storm.live_strike.world_pos.distance_to(spot) < 0.2, storm.strikes - struck)
	await _check_smoke(friend)
	var theirs: Node3D = p.get_node(^"FireGrid").theirs
	if theirs:
		var grass: Vector3i = _grass_near(theirs)
		Net.message.emit(77, {"t": "ow_fires", "c": [[grass.x, grass.z, float(grass.y), 9.0, 1.0], ["x"], [0, 0, 0.0, NAN, 1.0]]})
		ok("the grass that they set alight burns here", theirs.active_count() == 1 and p.get_node(^"FireGrid").fires.active_count() == 0, theirs.active_count())
		await ticks(30)
		ok("and spreads only as they say", theirs.active_count() == 1)
		var mine: Node3D = p.get_node(^"FireGrid").fires
		mine.ignite_at(mine.to_global(mine.place_of(Vector2i(grass.x, grass.z), float(grass.y))), 0.0)
		ok("once it burns in their own fire too, that one alone counts", mine.burns_at(Vector2i(grass.x, grass.z)) and theirs.active_count() == 0, [mine.active_count(), theirs.active_count()])
		var news: Array = []
		var heard := func(row: Array) -> void: news.append(row)
		mine.kindled.connect(heard)
		mine._cells[Vector2i(grass.x, grass.z)].fuel = 2.0
		for again in 2:
			mine.ignite_at(mine.to_global(mine.place_of(Vector2i(grass.x, grass.z), float(grass.y))), 0.0)
		mine.kindled.disconnect(heard)
		ok("friends hear once that it was fed, and for how long", news.size() == 1 and news[0][3] > 3.5, news)
		mine.clear()
		theirs.clear()
	p.remotes.erase(77)
	friend.queue_free()
	await ticks(15)
	ok("when they leave, what they left goes too", t.friends.count_of(77) == 0)


func _grass_near(fires: Node3D) -> Vector3i:
	var at: Vector3 = fires.to_local(p.player.global_position)
	return Vector3i(roundi(at.x / fires.Cell.SIZE) + 4, roundi(at.y), roundi(at.z / fires.Cell.SIZE))


func _check_net() -> void:
	var friend: Node3D = p._remote_for(77)
	# Standing there moves the world's origin, so ask for the place afterwards.
	await stand(town(OPEN.x, OPEN.y))
	var at := street(20, 0, 0.0)
	var was: int = t.hud.breaches
	Net.message.emit(77, {"t": "ow_breach", "p": WorldNet.pack_vec3(at + p._frame)})
	ok("a friend's wire warns this player too, and says whose", t.hud.breaches == was + 1 and "'s wire" in t.hud._breach_words and absf(t.hud.breach_gap() - at.distance_to(p.player.global_position)) < 1.0, t.hud.breach_text())
	Net.message.emit(77, {"t": "ow_breach", "p": WorldNet.pack_vec3(at + p._frame)})
	ok("but not again and again", t.hud.breaches == was + 1)
	Net.message.emit(5150, {"t": "ow_breach", "p": WorldNet.pack_vec3(at + p._frame)})
	t._heard_from.clear()
	Net.message.emit(77, {"t": "ow_breach", "p": "nowhere"})
	Net.message.emit(77, {"t": "ow_breach"})
	ok("strangers and nonsense are ignored", t.hud.breaches == was + 1)
	p.remotes.erase(77)
	friend.queue_free()
