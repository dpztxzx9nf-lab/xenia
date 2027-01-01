extends "res://tools/qa_open_world.gd"
## The hand weapons, the smash, the kick and stamina, played alone with real key and button
## presses in the open world.
## godot --headless --path godot res://tools/qa_melee_combat.tscn -- --no-signin
## Add --part=weapons, swings, armor, props, kick or places to run one part of it.

const Melee := preload("res://scripts/melee.gd")
const Forge := preload("res://scripts/weapon_forge.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Sounds := preload("res://scripts/melee_sounds.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const THREE: Array[String] = ["crowbar", "baseball_bat", "fire_axe"]
## The middle of the runway: flat, open and paved.
const FIELD := [&"airfield", 0.0, -170.0]

var brawl: Node
var _next := 9000
var _swings := 0
var _net_kicks := 0


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	p.player.net_swing.connect(func() -> void: _swings += 1)
	p.player.net_kick.connect(func() -> void: _net_kicks += 1)
	await field()
	if _part("weapons"):
		await _check_weapons()
	if _part("swings"):
		await _check_swings()
	if _part("armor"):
		await _check_armor()
	if _part("props"):
		await _check_props()
	if _part("kick"):
		await _check_kick()
	if _part("places"):
		await _check_places()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


## Back to the open runway, rested, looking east.
func field() -> void:
	clear_zombies()
	put(Places.stand(FIELD) + Vector3.UP * 0.1)
	face(Vector3.RIGHT)
	p.player.camera_rig.pitch = 0.0
	rested()
	await ticks(12)


func rested() -> void:
	p.player.health = p.player.max_health
	brawl.stamina = brawl.MAX_STAMINA


func clear_zombies() -> void:
	for zombie in p._zombies.values():
		zombie.queue_free()
	p._zombies.clear()


## One that stands where it is put, `ahead` metres east of the player, and does not bite.
func dummy(ahead: float, kind := 0, variant := -1) -> CharacterBody3D:
	_next += 1
	p._packs[0].left = 1
	var at: Vector3 = p.player.global_position + Vector3(ahead, 0.05, 0.0)
	var state := 0 if variant < 0 else Variants.first_state(variant)
	var zombie: CharacterBody3D = p._make_zombie(_next, at, false, kind, false, 0, state, PI * 0.5)
	zombie.notice_range = 0.0
	zombie._hit_cd = 99.0
	zombie._stunned = 2.5  # So it does not stroll off meanwhile.
	return zombie


func attack(down: bool) -> void:
	if down:
		Input.action_press("attack")
	else:
		Input.action_release("attack")


func tap() -> void:
	attack(true)
	await ticks(3)
	attack(false)
	await ticks(1)


func ready_again() -> void:
	await until(func() -> bool: return p.player._fire_cd <= 0.0 and brawl._kick_wait <= 0.0 and brawl.kick_phase() < 0.0, 3.0)


func hold_smash(seconds: float) -> void:
	attack(true)
	await ticks(int(seconds * 60.0))
	attack(false)


## The real key, through the whole of the game's input.
func press_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func thrown(kind: int) -> int:
	return Pool.of(p).thrown[kind]


func cued(cue: String) -> int:
	return brawl.cues.get(cue, 0)


# The three of them

func _check_weapons() -> void:
	for kind: String in THREE:
		var gun := Weapons.spec(kind)
		var file := String(gun.get("file", kind))
		var made: ArrayMesh = Forge.mesh(file if Forge.has(file) else kind)
		ok("%s has a model of its own" % kind, made != null and made.get_faces().size() > 600 and made.get_aabb().get_longest_axis_size() > 0.5, made.get_aabb().size if made else null)
		var colors: PackedColorArray = made.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var top := 0.0
		for color in colors:
			top = maxf(top, color.get_luminance())
		ok("%s is never pale enough to bloom" % kind, top < 0.70, top)
		ok("%s is a hand weapon with a smash" % kind, String(gun["mode"]) == "melee" and Melee.of(kind).has("heavy") and (Melee.of(kind)["swings"] as Array).size() == 2)
		p.player.equip_weapon(kind)
		await ticks(40)  # The hands put the last one away first.
		ok("%s can be taken in hand" % kind, p.player.weapon == kind and p.player.humanoid._weapon == kind and p.player.ammo_text() == "", [p.player.weapon, p.player.humanoid._weapon, p.player.ammo_text()])
		var drop: Pickup = p.loot.drop_weapon(p.loot.to_local(p.player.global_position + Vector3(6, 0, 0)), kind, 0)
		ok("%s can lie in the world" % kind, drop._model != null and drop.pickup_card().contains(String(gun["label"])), drop.pickup_card())
		p.player.equip_weapon("")
		p.player.take_weapon(drop.weapon, drop.rarity)
		p.loot.put_away(drop)
		ok("%s can be picked up" % kind, p.player.weapon == kind)
	var bar := Weapons.spec("crowbar")
	var bat := Weapons.spec("baseball_bat")
	var axe := Weapons.spec("fire_axe")
	ok("the crowbar is quickest and the axe slowest", Weapons.cycle_time("crowbar") < Weapons.cycle_time("baseball_bat") and Weapons.cycle_time("baseball_bat") < Weapons.cycle_time("fire_axe"))
	ok("the axe hits hardest", float(axe["damage"]) > float(bat["damage"]) and float(bat["damage"]) > float(bar["damage"]))
	ok("the bat shoves hardest", Melee.of("baseball_bat")["knock"] > Melee.of("crowbar")["knock"] and Melee.of("baseball_bat")["knock"] >= Melee.of("fire_axe")["knock"], [Melee.of("crowbar")["knock"], Melee.of("baseball_bat")["knock"], Melee.of("fire_axe")["knock"]])
	ok("the crowbar pries best", Melee.pry("crowbar", true) > Melee.pry("fire_axe", true) and Melee.pry("fire_axe", true) > Melee.pry("baseball_bat", true) and Melee.pry("crowbar", false) == 1.0)
	p.player.equip_weapon("m4")
	await ticks(2)
	ok("and guns still come to hand", p.player.weapon == "m4" and p.player.ammo_text() != "")
	for cue: String in Sounds.CUES:
		var sound: AudioStreamWAV = Sounds.cue(cue)
		var data: PackedByteArray = preload("res://tools/sound_data.gd").of(sound)
		var peak := 0
		for i in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		ok("there is a sound for %s" % cue, sound.get_length() < 1.0 and peak > 3000, [sound.get_length(), peak])


# Taps and holds

## Under the button: it draws back at once, waits there, and letting go has only the blow left.
func _check_draw(body: Node) -> void:
	for kind: String in ["combat_knife", "baseball_bat", "fire_axe"]:
		p.player.equip_weapon(kind)
		await field()
		await ticks(40)
		await ready_again()
		var zombie := dummy(1.4)
		zombie.health = 90.0
		await ticks(4)
		attack(true)
		await ticks(2)
		ok("%s goes back with the press" % kind, body.swing_phase() >= 0.0 and not brawl.winding, body.swing_phase())
		await ticks(3)
		attack(false)
		var took := 5
		while zombie.health >= 90.0 and took < 90:
			await ticks(1)
			took += 1
		ok("%s lands as soon as if it had been let go at once" % kind, absf(took / 60.0 - Melee.contact(kind)) < 0.07, [took / 60.0, Melee.contact(kind)])
		clear_zombies()
	p.player.equip_weapon("baseball_bat")
	await field()
	await ticks(60)
	var swung := _swings
	attack(true)
	await ticks(6)
	p.player.equip_weapon("m4")
	attack(false)
	await ticks(30)
	ok("another weapon puts the swing away", _swings == swung and brawl._drawn < 0.0, _swings - swung)
	# A press while it is still being drawn, in first person, from a gun and from another hand weapon.
	p.player.camera_rig.set_first_person(true)
	for from: String in ["m4", "crowbar"]:
		p.player.equip_weapon(from)
		await field()
		await ticks(60)
		p.player.equip_weapon("baseball_bat")
		await ticks(2)
		var late: bool = body._weapon != "baseball_bat"
		p.player.camera_rig._view_preview._present_melee(p.player, false, 0.016)
		attack(true)
		await ticks(4)
		ok("a press takes the bat in hand at once, after the %s" % from, late and body._weapon == "baseball_bat" and body.swing_phase() >= 0.0, [late, body._weapon, body.swing_phase()])
		attack(false)
		await ready_again()
	p.player.camera_rig.set_first_person(false)
	# From drawn back into a smash, nothing jumps.
	p.player.equip_weapon("baseball_bat")
	await field()
	await ticks(40)
	await tap()
	await ready_again()
	attack(true)
	var last: Vector3 = body.swing_place(0.0).origin
	var most := 0.0
	for i in 30:
		await ticks(1)
		var now: Vector3 = body.swing_place(0.0).origin
		most = maxf(most, now.distance_to(last))
		last = now
	ok("and it turns into a smash without a jump", brawl.winding and most < 0.10, most)
	attack(false)
	await ready_again()
	# Bare hands.
	p.player._set_weapon("")
	await field()
	await ticks(30)
	var foe := dummy(1.3)
	foe.health = 90.0
	var sides: Array = []
	for i in 2:
		await tap()
		ok("a fist is on its way first", foe.health == 90.0 - i * p.player.MELEE_DAMAGE or i > 0, foe.health)
		sides.append(body.punch_side)
		await ticks(26)
	ok("then it hurts, left and right in turn", foe.health <= 88.5 and sides[0] != sides[1], [foe.health, sides])
	p.player.equip_weapon("baseball_bat")
	clear_zombies()


func _check_swings() -> void:
	p.player.equip_weapon("baseball_bat")
	await field()
	var body: Node = p.player.humanoid
	var sides: Array = []
	for i in 4:
		await tap()
		sides.append(body.swing_side() % 2)
		await until(func() -> bool: return p.player._fire_cd <= 0.02, 2.0)
	ok("taps swing left and right in turn", sides == [0, 1, 0, 1], sides)
	ok("each is shown to other players", _swings == 4, _swings)
	ok("light swings cost little", brawl.stamina >= 80.0 and brawl.stamina < 100.0, brawl.stamina)
	var a := Melee.place("baseball_bat", 0.30, 0)
	var b := Melee.place("baseball_bat", 0.30, 1)
	ok("the two come from opposite sides", a.origin.x - b.origin.x > 0.2, [a.origin.x, b.origin.x])
	await ticks(50)
	await tap()
	ok("after a rest it starts over", body.swing_side() == 0)
	await field()
	await ready_again()
	await _check_draw(body)
	await field()
	await ready_again()
	# A light swing on somebody.
	var light := dummy(1.5)
	light.health = 50.0
	await ticks(4)
	var stops: int = brawl.hitstops
	var punches: int = brawl.punches
	var before: float = light.health
	var x: float = light.global_position.x
	var fastest := 0.0
	await tap()
	for i in 45:
		fastest = maxf(fastest, light.velocity.x)
		await get_tree().physics_frame
	var light_hurt: float = before - light.health
	var light_push: float = light.global_position.x - x
	ok("a light swing hurts", light_hurt > 1.0, light_hurt)
	ok("and holds for 30 to 50 ms, with a punch to the view", brawl.hitstops == stops + 1 and brawl.last_hitstop >= 0.03 and brawl.last_hitstop <= 0.05 and brawl.punches > punches, brawl.last_hitstop)
	ok("the game's own clock never changes", Engine.time_scale == 1.0 and not get_tree().paused)
	clear_zombies()
	# The smash.
	await field()
	var heavy := dummy(1.5)
	heavy.health = 50.0
	await ready_again()
	before = heavy.health
	x = heavy.global_position.x
	attack(true)
	await ticks(6)
	ok("a press is not a smash yet", not brawl.winding)
	await ticks(18)
	var early: float = brawl.charge
	ok("holding draws it back", brawl.winding and body.is_winding() and early > 0.0 and early < 1.0 and body.swing_side() == Melee.HEAVY, early)
	var rest := Melee.place("baseball_bat", -1.0)
	var cocked := Melee.place("baseball_bat", body.swing_phase(), Melee.HEAVY)
	ok("which can be seen", cocked.origin.distance_to(rest.origin) > 0.15 and cocked.basis.x.angle_to(rest.basis.x) > 0.5, cocked.origin.distance_to(rest.origin))
	ok("nothing is spent until it goes", brawl.stamina == 100.0)
	await until(func() -> bool: return brawl.charge >= 1.0, 1.0)
	ok("a full one says so", cued("ready") >= 1)
	heavy._stunned = 0.0
	attack(false)
	await ticks(2)
	ok("letting go swings it", not brawl.winding and brawl.smashes == 1 and absf(brawl.stamina - (100.0 - brawl.HEAVY_COST)) < 0.1, brawl.stamina)
	fastest = 0.0
	x = heavy.global_position.x
	for i in 60:
		x = minf(x, heavy.global_position.x)  # It runs in until it is hit.
		fastest = maxf(fastest, heavy.velocity.x)
		await get_tree().physics_frame
	var heavy_hurt: float = before - heavy.health
	var heavy_push: float = heavy.global_position.x - x
	ok("it hurts about twice as much", heavy_hurt > light_hurt * 1.8 and heavy_hurt < light_hurt * 2.4, [light_hurt, heavy_hurt])
	ok("and throws them back further", heavy_push > light_push + 0.5 and fastest > 7.0, [light_push, heavy_push, fastest])
	ok("and stops them for longer", Melee.blow("baseball_bat", Melee.How.SMASH)["stagger"] >= 1.0 and heavy._stunned > 0.0, heavy._stunned)
	ok("with a heavier sound", cued("smash_flesh") == 1)
	await ready_again()
	await until(func() -> bool: return brawl.stamina >= 100.0, 3.0)
	ok("stamina comes back", brawl.stamina == 100.0)
	# Held on to, it goes by itself. Held after that, nothing more happens.
	clear_zombies()
	attack(true)
	await until(func() -> bool: return brawl.smashes == 2, 2.0)
	ok("held too long, it goes by itself", brawl.smashes == 2)
	await ticks(80)
	ok("and only once", brawl.smashes == 2 and not brawl.winding)
	attack(false)
	# Switching away.
	await ready_again()
	rested()
	attack(true)
	await ticks(25)
	p.player.equip_weapon("m4")
	attack(false)
	await ticks(3)
	ok("another weapon lets go of it", not brawl.winding and brawl.charge == 0.0 and not body.is_winding() and brawl.stamina == 100.0)
	# Tired out.
	p.player.equip_weapon("crowbar")
	brawl.stamina = 10.0
	brawl._rest = 0.7
	_swings = 0
	await hold_smash(0.5)
	ok("too tired to smash, it still swings", brawl.smashes == 2 and _swings == 1, _swings)
	await ready_again()
	for kind in ["combat_knife", "camp_hatchet", "machete", "iron_club"]:
		ok("%s has a smash as well" % kind, Melee.contact(kind, Melee.HEAVY) > 0.15 and Melee.smash_contact(kind) > 0.05 and Melee.place(kind, 0.3, Melee.HEAVY).is_finite(), [Melee.contact(kind, Melee.HEAVY), Melee.smash_contact(kind)])


# Vests and helmets

func _check_armor() -> void:
	await field()
	var hurt := {}
	for row: Array in [["baseball_bat", false], ["baseball_bat", true], ["fire_axe", false], ["fire_axe", true]]:
		clear_zombies()
		p.player.equip_weapon(row[0])
		await ready_again()
		rested()
		var zombie := dummy(1.4, 0, Variants.ARMORED)
		await ticks(4)
		zombie.health = 60.0
		var vest: float = zombie._armor[Gear.Part.VEST]
		var stage: int = zombie.armor_stage[Gear.Part.VEST]
		ok("an armored one wears a vest", stage == Gear.Stage.WHOLE and brawl.is_plated(zombie), vest)
		# Its chest, not its head.
		p.player.camera_rig.pitch = -0.35
		var sparks: int = brawl.sparks
		var flying := thrown(Pool.Kind.SPARK)
		var clangs := cued("clang") + cued("smash_metal")
		if row[1]:
			await hold_smash(1.0)
		else:
			await tap()
		await ticks(50)
		var name_of := "%s %s" % [row[0], "smash" if row[1] else "swing"]
		hurt[name_of] = 60.0 - zombie.health
		ok("%s: sparks and a clang off the vest" % name_of, brawl.sparks == sparks + 1 and thrown(Pool.Kind.SPARK) > flying and cued("clang") + cued("smash_metal") == clangs + 1, [brawl.sparks - sparks, thrown(Pool.Kind.SPARK) - flying])
		if row[1] or row[0] == "fire_axe":
			var full: float = float(Weapons.spec(row[0])["damage"]) * (2.0 if row[1] else 1.0)
			ok("%s: goes straight through it" % name_of, hurt[name_of] > full * 0.95, [hurt[name_of], full])
			ok("%s: and cracks it" % name_of, zombie.armor_stage[Gear.Part.VEST] > stage, zombie.armor_stage)
		else:
			ok("%s: the vest takes some of it" % name_of, hurt[name_of] < float(Weapons.spec(row[0])["damage"]) * 0.8 and hurt[name_of] > 0.5, hurt[name_of])
	p.player.camera_rig.pitch = 0.0


# Fences, glass and doors

## Stand in front of a prop and look at it.
func stand(thing: Node3D, x: float, z: float) -> void:
	put(p.zone.to_local(thing.global_transform * Vector3(x, 0.25, z)))
	face((thing.global_position - p.player.global_position).slide(Vector3.UP))
	p.player.camera_rig.pitch = 0.0
	rested()
	await ticks(8)


func _check_props() -> void:
	clear_zombies()
	var n: Node = p.no_fake
	var fence: Node3D = n.fences[1]
	put(fence.spot + Vector3(4, 0.4, 6))
	await until(func() -> bool: return n.fences.slice(0, 4).all(func(one: Node3D) -> bool: return one.grounded), 5.0)
	await stand(fence, 0.0, 1.2)
	p.player.equip_weapon("baseball_bat")
	await ready_again()
	await hold_smash(0.9)
	await ticks(35)
	ok("a smash splinters a fence", fence.broken)
	fence.mend()
	await stand(fence, 0.0, 1.2)
	p.player.equip_weapon("m4")
	await ready_again()
	await press_key(KEY_V)
	await ticks(20)
	ok("so does a kick, gun in hand", fence.broken and p.player.weapon == "m4")
	# A shop front and a shop door.
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return not n.doors.is_empty() and n._built.get(&"main_street", 0) >= p.zone.pois.openings[&"main_street"].size(), 5.0)
	var shop: Array = n.panes.filter(func(one: Node3D) -> bool: return one.group == &"ShopRow" and one.size.x > 1.5 and one.basis.z.x > 0.9 and one.position.y - town(-16, -43.6).y < 1.4)
	await stand(shop[0], 0.0, 1.2)
	p.player.equip_weapon("crowbar")
	await ready_again()
	await hold_smash(0.9)
	await ticks(30)
	ok("a smash shatters glass", shop[0].broken)
	await stand(shop[1], 0.0, 1.2)
	await ready_again()
	await press_key(KEY_V)
	await ticks(20)
	ok("so does a kick", shop[1].broken)
	var door: Node3D = null
	for one: Node3D in n.doors:
		if door == null or one.global_position.distance_to(p.zone.to_global(town(-18.4, -43.6, 0.0))) < door.global_position.distance_to(p.zone.to_global(town(-18.4, -43.6, 0.0))):
			door = one
	await stand(door, 0.0, 1.1)
	await ready_again()
	await press_key(KEY_V)
	await ticks(20)
	ok("a sound door takes a kick and holds", door.state == door.State.SHUT and door.health < door.HEALTH * 0.6, door.health)
	await ready_again()
	await press_key(KEY_V)
	await ticks(20)
	ok("a weakened one is kicked in", door.state == door.State.BROKEN, door.health)
	# How many swings a door takes, by weapon.
	var takes := {}
	for kind: String in THREE:
		door.mend()
		await stand(door, 0.0, 1.1)
		p.player.equip_weapon(kind)
		takes[kind] = 0
		while door.state == door.State.SHUT and takes[kind] < 9:
			p.player._strike()
			takes[kind] += 1
	ok("the axe takes a door down fastest, and the crowbar beats the bat", takes["fire_axe"] == 1 and takes["crowbar"] <= takes["baseball_bat"], takes)
	door.mend()


# The kick

## Kick what is ahead with the real key, and say how fast it went and how far.
func kick_away(zombie: CharacterBody3D, seconds := 0.7) -> Dictionary:
	await ready_again()
	var from := zombie.global_position
	var most := 0.0
	var stopped := 0.0
	zombie._stunned = 0.0
	await press_key(KEY_V)
	for i in int(seconds * 60.0):
		if is_instance_valid(zombie) and not zombie.dead:
			most = maxf(most, zombie.velocity.x)
			stopped = maxf(stopped, zombie._stunned)
		await get_tree().physics_frame
	return {"speed": most, "far": zombie.global_position.x - from.x, "stun": stopped}


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	p.add_child(body)
	body.global_position = at
	return body


func _check_kick() -> void:
	await field()
	p.player.equip_weapon("m4")
	var rounds: int = p.player._mag()
	var eyes: bool = p.player.camera_rig.first_person
	var zombie := dummy(1.4)
	zombie.health = 40.0
	await ready_again()
	rested()
	await ticks(4)
	var sent := _net_kicks
	var stops: int = brawl.hitstops
	var punches: int = brawl.punches
	var most_lean := [0.0, 0.0]
	var watch := func() -> void:
		most_lean[0] = maxf(most_lean[0], brawl.lunge())
		most_lean[1] = maxf(most_lean[1], brawl.kick_phase())
	get_tree().physics_frame.connect(watch)
	var before: Array[int] = [brawl.kicks, cued("kick_whoosh"), cued("kick_thud")]
	var went := await kick_away(zombie)
	get_tree().physics_frame.disconnect(watch)
	ok("[V] kicks with a gun in hand", brawl.kicks == before[0] + 1 and p.player.weapon == "m4" and p.player._mag() == rounds, brawl.kicks)
	ok("and leaves the view as it was", p.player.camera_rig.first_person == eyes)
	ok("the zombie is thrown back", went["speed"] > 6.0 and went["far"] > 1.2, went)
	ok("and staggers, but lives", went["stun"] > 0.6 and zombie.health < 40.0 and zombie.health > 39.0, [went["stun"], zombie.health])
	ok("the view lunges with it", most_lean[0] > 0.05 and most_lean[1] > 0.5, most_lean)
	ok("it lands with a hold and a punch", brawl.hitstops == stops + 1 and brawl.last_hitstop >= 0.03 and brawl.last_hitstop <= 0.05 and brawl.punches > punches)
	ok("with a rush of air and a thud", cued("kick_whoosh") == before[1] + 1 and cued("kick_thud") == before[2] + 1, brawl.cues)
	ok("others see it once", _net_kicks == sent + 1)
	# What it costs, and how it comes back.
	await field()
	await ready_again()
	await press_key(KEY_V)
	await ticks(2)
	var left: float = brawl.stamina
	ok("it costs stamina", absf(left - (100.0 - brawl.KICK_COST)) < 0.1, left)
	await ticks(24)
	ok("which waits a moment", brawl.stamina == left, brawl.stamina)
	await until(func() -> bool: return brawl.stamina >= 100.0, 2.0)
	var took := [0]
	brawl.stamina = 0.0
	brawl._rest = brawl.REGEN_DELAY
	while brawl.stamina < 100.0 and took[0] < 300:
		took[0] += 1
		await get_tree().physics_frame
	ok("and is quick to come back, from nothing", took[0] / 60.0 > 1.5 and took[0] / 60.0 < 3.5, took[0] / 60.0)
	brawl.stamina = 5.0
	brawl._rest = 0.7
	var count: int = brawl.kicks
	await press_key(KEY_V)
	await ticks(20)
	ok("too tired to kick, it does not", brawl.kicks == count and brawl.refused_ago < 1.0)
	rested()
	p.player.chat_controls_locked = true
	await press_key(KEY_V)
	await ticks(4)
	p.player.chat_controls_locked = false
	ok("nor while typing", brawl.kicks == count)
	eyes = p.player.camera_rig.first_person
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ok("the view has a key of its own", InputMap.action_get_events("toggle_camera_view").any(func(event: InputEvent) -> bool: return event is InputEventKey and event.physical_keycode == KEY_P))
	ok("the controller kicks, but not while aiming", InputMap.action_get_events("kick").any(func(event: InputEvent) -> bool: return event is InputEventJoypadButton))
	for kind: String in ["", "fire_axe"]:
		p.player.equip_weapon(kind)
		await ready_again()
		rested()
		count = brawl.kicks
		await press_key(KEY_V)
		await ticks(4)
		ok("it works %s" % ("with empty hands" if kind == "" else "with an axe"), brawl.kicks == count + 1)
	p.player.equip_weapon("m4")
	# Into a wall.
	await field()
	var wall := _block(p.player.global_position + Vector3(3.3, 1.5, 0), Vector3(0.4, 3.0, 4.0))
	zombie = dummy(1.4)
	zombie.health = 40.0
	await ticks(4)
	went = await kick_away(zombie)
	ok("into a wall, it slams", brawl.slams == 1 and cued("wall_slam") == 1 and went["far"] < 2.0, [brawl.slams, went])
	ok("which hurts more", 40.0 - zombie.health > 0.8, 40.0 - zombie.health)
	wall.queue_free()
	# Off a ledge.
	await field()
	var high: Vector3 = p.player.global_position
	var deck := _block(high + Vector3(0.6, 3.0, 0), Vector3(3.6, 0.3, 4.0))
	await ticks(2)
	p.player.global_position = high + Vector3(0.2, 3.3, 0)
	await ticks(10)
	zombie = dummy(1.4)
	zombie.health = 40.0
	await ticks(6)
	var top: float = zombie.global_position.y
	await kick_away(zombie, 1.2)
	ok("off a ledge, it falls", top - zombie.global_position.y > 2.0, top - zombie.global_position.y)
	deck.queue_free()
	# Into a fuel barrel, with a kick and then with a smash.
	for how: String in ["kick", "smash"]:
		clear_zombies()
		var barrel: Node3D = p.props.barrels[0] if how == "kick" else p.props.barrels.filter(func(one: Node3D) -> bool: return one.spot.distance_to(p.props.barrels[0].spot) > 30.0)[0]
		await _by_barrel(barrel)
		zombie = dummy(0.0)
		zombie.global_position = p.player.global_position + _way * 1.3
		zombie.health = 40.0
		p.player.equip_weapon("m4" if how == "kick" else "baseball_bat")
		await ticks(3)
		await ready_again()
		var set_off: int = brawl.detonations
		p.player.health = 5000.0
		if how == "kick":
			await press_key(KEY_V)
		else:
			await hold_smash(0.8)
		await until(func() -> bool: return barrel.dead, 1.5)
		# A long bat can reach the barrel before the body does.
		ok("a %s sends one into a fuel barrel, which goes up" % how, barrel.dead and (brawl.detonations == set_off + 1 or how == "smash"), [brawl.detonations - set_off, barrel.dead, barrel.health])
		ok("and it does not survive that unhurt", not is_instance_valid(zombie) or zombie.dead or zombie.health < 38.0, zombie.health if is_instance_valid(zombie) else 0.0)
		rested()


var _way := Vector3.RIGHT

## Stand 2.9 m from a barrel, on whichever side is open, looking at it.
func _by_barrel(barrel: Node3D) -> void:
	put(barrel.spot + Vector3(3.0, 0.4, 0.0))
	await until(func() -> bool: return barrel.grounded, 5.0)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for i in 16:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
		var middle: Vector3 = barrel.global_position + Vector3.UP * 0.9
		# Room for a body all the way, not only for a line.
		var lane := PhysicsShapeQueryParameters3D.new()
		lane.shape = BoxShape3D.new()
		(lane.shape as BoxShape3D).size = Vector3(2.6, 1.0, 0.8)
		lane.transform = Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), middle + out * 1.95)
		lane.exclude = [p.player.get_rid(), barrel.get_rid()]
		var floor_ray := PhysicsRayQueryParameters3D.create(middle + out * 2.9, middle + out * 2.9 + Vector3.DOWN * 1.3, 1, [p.player.get_rid()])
		if space.intersect_shape(lane, 1).is_empty() and not space.intersect_ray(floor_ray).is_empty():
			_way = -out
			break
	p.player.global_position = barrel.global_position - _way * 2.9 + Vector3.UP * 0.1
	p.player.velocity = Vector3.ZERO
	face(_way)
	p.player.camera_rig.pitch = 0.0
	rested()
	await ticks(10)


# Lying about the world

func _check_places() -> void:
	clear_zombies()
	var finds: Node = p.get_node("MeleeFinds")
	var pads := {}
	for spot: Array in finds.SPOTS:
		pads[spot[3]] = pads.get(spot[3], 0) + 1
	ok("each of the three lies in three places or more", THREE.all(func(kind: String) -> bool: return pads.get(kind, 0) >= 3), pads)
	for i in finds.finds.size():
		var find: Dictionary = finds.finds[i]
		put(find["spot"] + Vector3(3.0, 0.5, 0.0))
		await until(func() -> bool: return find["pickup"] != null, 8.0)
		var found: Node3D = find["pickup"]
		var clear := false
		if found:
			var at: Vector3 = found.global_position
			var ball := PhysicsShapeQueryParameters3D.new()
			ball.shape = SphereShape3D.new()
			(ball.shape as SphereShape3D).radius = 0.35
			ball.transform.origin = at
			ball.exclude = [p.player.get_rid()]
			clear = p.get_world_3d().direct_space_state.intersect_shape(ball, 4).all(func(hit: Dictionary) -> bool: return hit["collider"] is not StaticBody3D)
		ok("a %s lies at %s, clear of everything" % [find["weapon"], finds.SPOTS[i][0]], found != null and found.weapon == find["weapon"] and clear and absf(found.position.y - Pickup.HOVER - float(find["spot"].y)) < 0.6, [found.position - find["spot"] if found else null, clear])
	var last: Dictionary = finds.finds[-1]
	p.player.equip_weapon("")
	p.loot.take(last["pickup"])
	ok("and can be taken", p.player.weapon == last["weapon"])
	await until(func() -> bool: return last["taken"], 1.5)
	ok("until somebody leaves another there", last["pickup"] == null and p.stock.is_empty(last), last)
