extends Node3D
## Open-world stamina: sprint, climb, a heavy load, a hard landing, and the breath after a run.
## godot --headless --path godot res://tools/qa_body_stamina.tscn -- --no-signin

const Kit := preload("res://scripts/survival/survival_kit.gd")
const Save := preload("res://scripts/survival/survival_save.gd")
const Brawl := preload("res://scripts/melee_combat.gd")

const SAVE := "user://qa_body_stamina.json"

var fails := 0
var player: CharacterBody3D
var kit: Kit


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
	if kit == null or player == null:
		print("FAIL  qa_body_stamina  DONE fails=1")
		get_tree().quit(1)
		return
	await ticks(4)
	_check_run()
	_check_climb()
	_check_load()
	_check_land()
	_check_breath()
	kit.queue_free()
	player.queue_free()
	await ticks(2)
	_clean()
	print("%s  qa_body_stamina  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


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
	if kit == null:
		ok("survival kit compiles", false)
		get_tree().quit(1)
		return
	kit.listen_keys = false
	kit.setup(self, player, null)
	add_child(kit)
	kit.played = Kit.EASY_FOR
	player.survival = kit


func _check_run() -> void:
	player.brawl.stamina = player.brawl.max_stamina()
	player.brawl.winded = false
	ok("a rested body can run", player._body_can_run())
	player.brawl.spend_run(1.0, false)
	ok("an ordinary sprint spends stamina", player.brawl.stamina < player.brawl.max_stamina() - 6.0, player.brawl.stamina)
	var after_run: float = player.brawl.stamina
	player.brawl.spend_run(1.0, true)
	ok("a tactical sprint spends more", player.brawl.stamina < after_run - 12.0, player.brawl.stamina)
	player.brawl.stamina = 4.0
	player.brawl.spend_run(1.0, false)
	ok("an empty tank leaves them winded", player.brawl.winded and not player._body_can_run(), [player.brawl.stamina, player.brawl.winded])
	player.brawl.stamina = Brawl.WINDED_UNTIL
	player.brawl.winded = false
	ok("once some breath is back they can run again", player._body_can_run())
	player.in_match = true
	player.brawl.stamina = 0.0
	player.brawl.winded = true
	ok("a match never holds a sprint for stamina", player._body_can_run())
	player.in_match = false
	player.brawl.stamina = player.brawl.max_stamina()
	player.brawl.winded = false
	kit.wounds.break_leg()
	ok("a broken leg blocks a sprint before stamina is spent", player._sprint_blocked())
	player.brawl.stamina = 80.0
	Input.action_press("sprint")
	player._update_sprint(1.0, true, false, false)
	Input.action_release("sprint")
	ok("holding sprint on a broken leg spends nothing", is_equal_approx(player.brawl.stamina, 80.0), player.brawl.stamina)
	kit.wounds.mend_leg()
	player.hands_full = true
	ok("carrying somebody blocks a sprint before stamina is spent", player._sprint_blocked())
	player.hands_full = false
	ok("otherwise a sprint is free to spend stamina", not player._sprint_blocked())
	player.brawl.stamina = player.brawl.max_stamina()
	player.brawl.winded = false


func _check_climb() -> void:
	player.brawl.stamina = 80.0
	player.brawl.spend_climb(true)
	ok("a vault costs a little stamina", is_equal_approx(player.brawl.stamina, 80.0 - Brawl.VAULT_COST), player.brawl.stamina)
	player.brawl.spend_climb(false)
	ok("a mantle costs more than a vault", is_equal_approx(player.brawl.stamina, 80.0 - Brawl.VAULT_COST - Brawl.CLIMB_COST), player.brawl.stamina)


func _check_load() -> void:
	ok("no load keeps the usual pace", is_equal_approx(Carry.pace(0.0), 1.0))
	ok("a heavy load slows them a little", Carry.pace(1.0) < 0.96 and Carry.pace(1.0) > 0.90, Carry.pace(1.0))


func _check_land() -> void:
	player.health = player.max_health
	kit.fall_left = 0.0
	kit.on_land(6.0)
	ok("an ordinary landing does not hurt", is_equal_approx(player.health, player.max_health) and kit.fall_left <= 0.0, player.health)
	kit.on_land(14.0)
	ok("a hard landing hurts and slows a sprint", player.health < player.max_health - 2.0 and kit.fall_left > 3.0, [player.health, kit.fall_left])
	player.health = player.max_health


func _check_breath() -> void:
	var clip := preload("res://scripts/survival/survival_sounds.gd").breath(0.8)
	ok("catching breath has a sound", clip != null and clip.data.size() > 100, clip.data.size() if clip else 0)
	player.brawl.stamina = 40.0
	kit._was_spent = true
	kit._breath_wait = 0.0
	kit._tick_breath(0.016)
	ok("spent breath waits before the next one", kit._breath_wait > 0.5, kit._breath_wait)
