extends Node3D
## Food buffs, field bandaging, hard-fall recovery and storm chill, without the live world.
## godot --headless --path godot res://tools/qa_survival_buffs.tscn -- --no-signin

const Kit := preload("res://scripts/survival/survival_kit.gd")
const Catalog := preload("res://scripts/survival/food_catalog.gd")
const Save := preload("res://scripts/survival/survival_save.gd")
const Campfire := preload("res://scripts/world_gen/placeable_campfire.gd")

const SAVE := "user://qa_survival_buffs.json"

var fails := 0
var player: CharacterBody3D
var kit: Kit
var fire: Node3D
var roof: StaticBody3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	_clean()
	Save.path = SAVE
	_build_stage()
	await ticks(4)
	await _check_food()
	_check_timers()
	await _check_bleed_and_wrap()
	_check_wrap_cancel()
	_check_hard_fall()
	await _check_chill()
	kit.queue_free()
	player.queue_free()
	await ticks(2)
	_clean()
	ok("nothing of the check is left on disk", not FileAccess.file_exists(SAVE))
	print("%s  qa_survival_buffs  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	if FileAccess.file_exists(Save.PATH):
		pass


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)
	player = load("res://scenes/player.tscn").instantiate()
	player.position = Vector3(0, 0.1, 0)
	add_child(player)
	kit = Kit.new()
	kit.listen_keys = false
	kit.setup(self, player, null)
	add_child(kit)
	kit.satchel.clear()
	for id in Catalog.IDS:
		kit.buffs[id] = 0.0
	kit.chill = 0.0
	kit.bleeding = false
	kit.forced_rain = 0.0
	kit.forced_shelter = 0
	kit.forced_campfire = 0
	kit.forced_powered = 0
	fire = Campfire.new()
	fire.setup(1, 1)
	fire.position = Vector3(1.2, 0, 0)
	add_child(fire)
	roof = StaticBody3D.new()
	var lid := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(6, 0.3, 6)
	lid.shape = slab
	roof.add_child(lid)
	roof.position = Vector3(0, 3.2, 0)
	roof.visible = false
	# Kept out of the world until the indoor check.
	roof.collision_layer = 0


func _check_food() -> void:
	player.health = 70.0
	player.max_health = 100.0
	player.brawl.stamina = 40.0
	kit.grant("hearty_stew")
	ok("hearty stew is eaten from the satchel", kit.eat("hearty_stew"))
	ok("hearty stew raises max health by 25", is_equal_approx(player.max_health, 125.0) and player.health >= 95.0, [player.max_health, player.health])
	ok("hearty stew speeds stamina regeneration", kit.stamina_regen() > 1.3, kit.stamina_regen())
	kit.grant("herbal_tea")
	ok("herbal tea is drunk", kit.eat("herbal_tea"))
	ok("herbal tea steadies aim sway", kit.aim_sway() < 0.5, kit.aim_sway())
	kit.grant("spiced_jerky")
	ok("spiced jerky is eaten", kit.eat("spiced_jerky"))
	ok("spiced jerky lowers sprint drain", kit.sprint_drain() < 0.7, kit.sprint_drain())
	ok("spiced jerky lengthens tactical recovery", kit.tac_recover() > 1.3, kit.tac_recover())
	player.health = 60.0
	kit.grant("fresh_berries")
	ok("fresh berries are eaten", kit.eat("fresh_berries"))
	kit.tick(1.0)
	ok("berries give a short health burst", player.health > 61.0, player.health)
	ok("berries give a brief movement pep", kit.move_scale(false) > 1.1, kit.move_scale(false))
	kit.grant("greenhouse_greens")
	ok("greens can be eaten", kit.eat("greenhouse_greens"))
	await ticks(2)
	ok("the hud shows the active buffs", kit.hud.badge_count() >= 4, kit.hud.badge_count())
	kit.satchel.clear()
	ok("an empty satchel cooks nothing", not kit.cook("hearty_stew") and not kit.cook("herbal_tea"))
	kit.grant("greenhouse_greens", 2)
	kit.grant("fresh_berries", 1)
	ok("a campfire cooks hearty stew from greens and berries", kit.cook("hearty_stew") and kit.satchel.food["hearty_stew"] == 1 and kit.satchel.food["fresh_berries"] == 0, kit.satchel.food)
	ok("a campfire cooks herbal tea from greens", kit.cook("herbal_tea") and kit.satchel.food["herbal_tea"] == 1 and kit.satchel.food["greenhouse_greens"] == 0, kit.satchel.food)
	var Finds := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")
	ok("a searched cooler holds both", "greenhouse_greens" in Finds.EATS[&"cooler"] and "fresh_berries" in Finds.EATS[&"cooler"])


func _check_timers() -> void:
	kit.buffs["hearty_stew"] = 2.0
	kit.buffs["herbal_tea"] = 2.0
	kit.buffs["spiced_jerky"] = 2.0
	kit.buffs["fresh_berries"] = 2.0
	kit.buffs["greenhouse_greens"] = 2.0
	kit._stew_on = true
	player.max_health = 125.0
	player.health = minf(player.health, 125.0)
	kit.tick(2.1)
	ok("stew, tea, jerky, berries and greens all expire", Catalog.IDS.all(func(id: String) -> bool: return kit.buffs[id] <= 0.0), kit.buffs)
	ok("max health returns when the stew ends", is_equal_approx(player.max_health, 100.0), player.max_health)
	ok("expired buffs no longer change stamina or sway", is_equal_approx(kit.stamina_regen(), 1.0) and is_equal_approx(kit.sprint_drain(), 1.0), [kit.stamina_regen(), kit.aim_sway()])


func _check_bleed_and_wrap() -> void:
	player.dying = false
	player.health = 80.0
	kit.bleeding = false
	kit.wrap_left = 0.0
	kit.burst_left = 0.0
	kit.burst_rate = 0.0
	player.take_damage(8.0)
	ok("a light hit does not start bleeding", not kit.bleeding, player.health)
	player.take_damage(18.0)
	ok("a heavy hit starts bleeding", kit.bleeding)
	var before: float = player.health
	kit.tick(1.0)
	ok("bleeding ticks health down", player.health < before - 1.0, [before, player.health, kit.bleeding])
	await ticks(2)
	ok("the bleed pulse is on the hud", kit.hud.bleed_alpha() > 0.05, kit.hud.bleed_alpha())
	kit.grant_bandage(1)
	ok("a field bandage wrap can start", kit.start_wrap() and kit.wrap_left > 2.0)
	kit.tick(1.0)
	ok("the wrap is still going after one second", kit.wrap_left > 1.0 and kit.bleeding)
	var hurt: float = player.health
	kit.tick(1.6)
	ok("the wrap finishes, stops bleeding and restores health", not kit.bleeding and kit.wrap_left <= 0.0 and player.health > hurt, [kit.bleeding, player.health, kit.satchel.bandages])
	ok("the wrap spends the bandage", kit.satchel.bandages == 0)


func _check_wrap_cancel() -> void:
	player.health = 70.0
	kit.bleeding = true
	kit.grant_bandage(1)
	ok("a second wrap starts", kit.start_wrap())
	Input.action_press("sprint")
	kit.tick(0.2)
	Input.action_release("sprint")
	ok("sprinting cancels the wrap and keeps the bandage", kit.wrap_left <= 0.0 and kit.satchel.bandages == 1 and kit.bleeding)
	ok("the wrap can start again", kit.start_wrap())
	Input.action_press("attack")
	kit.tick(0.2)
	Input.action_release("attack")
	ok("firing cancels the wrap", kit.wrap_left <= 0.0 and kit.satchel.bandages == 1 and kit.bleeding)
	kit.bleeding = false


func _check_hard_fall() -> void:
	kit.fall_left = 0.0
	kit.on_land(6.0)
	ok("an ordinary landing does not slow a sprint", kit.fall_left <= 0.0 and is_equal_approx(kit.move_scale(true), 1.0))
	kit.on_land(13.5)
	ok("a hard fall slows sprint speed", kit.fall_left > 3.0 and kit.move_scale(true) < 0.7, [kit.fall_left, kit.move_scale(true)])
	kit.tick(1.0)
	ok("the slow is still there a second later", kit.fall_left > 2.0)
	kit.grant_bandage(1)
	ok("a bandage can be wrapped after a hard fall", kit.start_wrap())
	kit.tick(Kit.WRAP_TIME + 0.05)
	ok("bandaging clears the hard-fall slow", kit.fall_left <= 0.0, kit.fall_left)
	kit.on_land(14.0)
	kit.tick(Kit.FALL_SLOW + 0.05)
	ok("the hard-fall slow also recovers on its own", kit.fall_left <= 0.0)
	kit.played = Kit.EASY_FOR
	player.health = player.max_health
	kit.on_land(14.0)
	ok("after the first stretch a hard landing hurts", player.health < player.max_health - 2.0, player.health)
	player.health = player.max_health


func _around(air: float, rain := 0.0) -> void:
	kit.forced_air = air
	kit.forced_rain = rain
	kit.forced_shelter = 0
	kit.forced_campfire = 0
	kit.forced_powered = 0
	kit._look_wait = 0.0


func _pass(seconds: float) -> void:
	for i in ceili(seconds * 4.0):
		kit.tick(0.25)


func _bare() -> void:
	kit.chill = 0.0
	kit.body.heat = 0.0
	kit.body.soak = 0.0
	kit.needs.water = 100.0
	kit.needs.food = 100.0


func _check_chill() -> void:
	kit.played = kit.EASY_FOR
	kit.buffs["herbal_tea"] = 0.0
	_bare()
	_around(16.0)
	_pass(300.0)
	ok("a mild day costs nothing", kit.chill == 0.0 and kit.body.heat == 0.0 and kit.move_scale(true) == 1.0 and kit.body.words() == "")
	var mild_water: float = kit.needs.water
	_bare()
	_around(8.0, 0.9)
	_pass(180.0)
	ok("rain soaks and chills on a cool day", kit.body.soak > 0.8 and kit.chill > 0.05 and kit.chill < 0.4, [kit.body.soak, kit.chill])
	_bare()
	_around(-6.0)
	_pass(400.0)
	var frosty: float = kit.chill
	ok("light frost makes somebody cold and no more", frosty > 0.2 and frosty < 0.45, frosty)
	_bare()
	_around(-28.0)
	_pass(60.0)
	ok("a minute of hard frost is a warning", kit.chill > 0.2 and kit.chill < 0.6, kit.chill)
	_pass(500.0)
	ok("hard frost goes on until somebody is freezing", kit.chill > 0.85 and kit.body.words() == "Freezing", kit.chill)
	await ticks(2)
	ok("which shows as frost on the edge of the screen", kit.hud.frost_alpha() > 0.3, kit.hud.frost_alpha())
	ok("freezing is slower, clumsier and out of breath", kit.move_scale(false) < 0.85 and kit.hand_scale() > 1.3 and kit.jump_scale() < 0.92 and kit.stamina_regen() < 0.65 and kit.aim_sway() > 1.4, [kit.move_scale(false), kit.hand_scale(), kit.jump_scale()])
	player.health = 100.0
	kit.on_hurt(10.0)
	ok("and wounds cost more", player.health < 97.0 and player.health > 94.0, player.health)
	player.health = 100.0
	kit.bleeding = false
	_pass(200.0)
	ok("but the cold alone takes no health", player.health == 100.0, player.health)
	kit.forced_campfire = 1
	kit._look_wait = 0.0
	_pass(15.0)
	ok("a campfire warms within seconds", kit.chill < 0.25, kit.chill)
	kit.chill = 0.9
	kit.forced_campfire = 0
	kit.forced_powered = 1
	kit._look_wait = 0.0
	_pass(45.0)
	ok("a heated base warms", kit.chill < 0.15, kit.chill)
	kit.chill = 0.9
	kit.forced_powered = 0
	kit.forced_shelter = 1
	kit._look_wait = 0.0
	_pass(90.0)
	ok("a roof alone helps a lot in hard frost, but is no fire", kit.chill < 0.4 and kit.chill > 0.05, kit.chill)
	var bare := 0.0
	for pieces in 4:
		_bare()
		_around(-22.0)
		kit.lining = pieces
		_pass(600.0)
		ok("each piece of fur helps", pieces == 0 or kit.chill < bare - 0.1, [pieces, kit.chill])
		bare = kit.chill
	kit.lining = 0
	_bare()
	kit.played = 0.0
	_around(-28.0)
	_pass(600.0)
	ok("a new player never gets more than chilly", kit.chill <= kit.EASY_CHILL + 0.001 and kit.move_scale(true) > 0.98, [kit.chill, kit.move_scale(true)])
	kit.played = kit.EASY_FOR
	_bare()
	_around(43.0)
	_pass(300.0)
	ok("desert heat needs far more water", 100.0 - kit.needs.water > (100.0 - mild_water) * 2.2, [100.0 - mild_water, 100.0 - kit.needs.water])
	ok("and says so", kit.body.words() == "Overheating", [kit.body.words(), kit.body.heat])
	var hot: float = kit.body.heat
	kit.body.soak = 1.0
	_pass(20.0)
	ok("a swim cools", kit.body.heat < hot - 0.2, [hot, kit.body.heat])
	_bare()
	kit.chill = 0.8
	kit.grant("herbal_tea")
	kit.eat("herbal_tea")
	ok("hot tea warms at once", kit.chill < 0.6, kit.chill)
	var kept: Dictionary = JSON.parse_string(JSON.stringify(kit.pack_state()))
	kit.lining = 2
	kept["lining"] = 9
	kept["heat"] = "hot"
	kit.load_state(kept)
	ok("a save keeps it, and nonsense in one does no harm", kit.lining == 3 and kit.body.heat == 0.0 and absf(kit.chill - 0.55) < 0.05, [kit.lining, kit.chill])
	kit.lining = 0
	_bare()
	kit.forced_air = NAN
	kit.buffs["herbal_tea"] = 0.0
	kit.chill = 0.0
	kit.forced_rain = 0.0
	kit.forced_shelter = -1
	kit.forced_campfire = -1
	kit.forced_powered = -1
	player.global_position = fire.global_position + Vector3(0.4, 0.1, 0)
	ok("standing by a real campfire counts as warmth", kit._near_campfire())
	add_child(roof)
	roof.collision_layer = 1
	player.global_position = Vector3(0, 0.1, 0)
	await ticks(3)
	ok("a solid roof counts as shelter", kit._under_roof())
