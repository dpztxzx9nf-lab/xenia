extends "res://tools/qa_survival_buffs.gd"
## Open wounds that clot, broken legs and splints, bites and antibiotics, without the live world.
## godot --headless --path godot res://tools/qa_wounds.tscn -- --no-signin

const Wounds := preload("res://scripts/survival/wounds.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const InteriorLoot := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")


## Stands in for the wallet.
class Purse extends Node:
	var scrap := 0

	func spend_scrap(amount: int) -> bool:
		if scrap < amount:
			return false
		scrap -= amount
		return true


## Something infected that has just bitten.
class Beast extends Node3D:
	pass


var trading: Purse


func _ready() -> void:
	Engine.max_fps = 0
	_clean()
	Save.path = SAVE
	trading = Purse.new()
	add_child(trading)
	_build_stage()
	await ticks(20)
	_check_clotting()
	await _check_leg()
	_check_bite()
	_check_who_bites()
	_check_order()
	await _check_death()
	_check_kept()
	_check_loot()
	kit.queue_free()
	player.queue_free()
	await ticks(2)
	_clean()
	print("%s  qa_wounds  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _whole() -> void:
	kit.bleeding = false
	kit.wounds.clear()
	kit.wounds.spared = 0.0
	kit.wrap_left = 0.0
	kit.fall_left = 0.0
	kit.played = Kit.EASY_FOR + 1.0
	kit.satchel.bandages = 0
	kit.satchel.antibiotics = 0
	trading.scrap = 0
	player.dying = false
	player.health = 100.0
	player.velocity = Vector3.ZERO
	player.net_crouching = false
	kit.set_physics_process(false)


func _run_for(seconds: float) -> void:
	while seconds > 0.0:
		kit.tick(0.1)
		seconds -= 0.1


func _treat() -> bool:
	if not kit.start_wrap():
		return false
	_run_for(kit.aid_time + 0.2)
	return true


func _check_clotting() -> void:
	_whole()
	kit.bleeding = true
	ok("without a bandage it says what helps", "keep still" in String(kit.wound_rows()[0][0]), kit.wound_rows())
	player.net_crouching = true
	_run_for(Wounds.PRESSED * 0.5)
	ok("pressing on a wound takes a while", kit.bleeding and kit.wounds.pressed > 0.0)
	player.net_crouching = false
	_run_for(0.2)
	ok("and getting up starts it over", kit.bleeding and kit.wounds.pressed == 0.0)
	player.net_crouching = true
	_run_for(Wounds.PRESSED + 0.3)
	ok("held long enough, it stops the blood", not kit.bleeding, player.health)
	ok("which costs less than half of somebody's health", player.health > 75.0, player.health)
	_whole()
	kit.bleeding = true
	_run_for(Wounds.CLOTS + 0.5)
	ok("left alone it stops before it kills", not kit.bleeding and player.health > 10.0, player.health)


func _check_leg() -> void:
	_whole()
	kit.on_land(14.0)
	ok("five metres down breaks nothing", not kit.wounds.lame())
	kit.played = 0.0
	kit.on_land(20.0)
	ok("nor does more for somebody new", not kit.wounds.lame())
	kit.played = Kit.EASY_FOR + 1.0
	kit.on_land(20.0)
	ok("ten metres down breaks a leg", kit.wounds.lame() and player.health < 85.0, player.health)
	ok("nobody runs on it", kit.blocks_sprint() and kit.move_scale(false) < 0.85 and kit.jump_scale() < 0.7)
	kit.tick(0.05)
	ok("and the body limps", player.humanoid.limp == 1.0)
	kit.satchel.bandages = 1
	ok("no splint without scrap", not kit.can_splint())
	trading.scrap = 14
	ok("a splint is what they need", kit.next_aid() == "splint" and _treat())
	ok("it takes a bandage and scrap", kit.wounds.splint and kit.satchel.bandages == 0 and trading.scrap == 14 - Wounds.SPLINT_SCRAP, trading.scrap)
	ok("and they can run, only slower", not kit.blocks_sprint() and kit.move_scale(true) < 0.9 and kit.move_scale(false) > 0.99, kit.move_scale(true))
	_run_for(Wounds.SPLINT_LASTS + 1.0)
	ok("in the end it is mended", not kit.wounds.lame() and kit.limp() == 0.0)
	_whole()
	kit.break_leg()
	kit.rested()
	ok("a night's rest mends a leg", not kit.wounds.lame())
	player.in_match = true
	kit.wounds.break_leg()
	ok("in a match nobody limps", not kit.blocks_sprint() and kit.move_scale(true) == 1.0 and kit.limp() == 0.0)
	player.in_match = false
	await ticks(1)


func _check_bite() -> void:
	_whole()
	kit.bitten()
	ok("a bite is no more than a bite at first", kit.wounds.stage() == Wounds.Stage.BITTEN and kit.stamina_regen() == 1.0 and kit.fever() < 0.05 + 0.0)
	_run_for(Wounds.FEVER_AT + 1.0)
	ok("then comes the fever", kit.wounds.stage() == Wounds.Stage.FEVER and kit.stamina_regen() < 0.9 and kit.aim_sway() > 1.1 and "Fever" in String(kit.wound_rows()[0][0]), kit.wound_rows())
	kit.buffs["herbal_tea"] = 60.0
	ok("tea holds it down", kit.stamina_regen() == 1.0 and kit.fever() == 0.0)
	kit.buffs["herbal_tea"] = 0.0
	_run_for(Wounds.BURNING_AT - Wounds.FEVER_AT)
	ok("then they burn up", kit.wounds.stage() == Wounds.Stage.BURNING and kit.move_scale(true) < 0.95 and player.health == 100.0)
	kit.needs.food = 100.0
	kit.needs.water = 100.0
	_run_for(Wounds.DYING_AT - Wounds.BURNING_AT + 10.0)
	ok("and in the end it kills", kit.wounds.stage() == Wounds.Stage.DYING and player.health < 95.0, player.health)
	kit.satchel.antibiotics = 1
	ok("antibiotics cure even that", _treat() and kit.wounds.bite == 0.0 and kit.satchel.antibiotics == 0)
	ok("and the next bite waits a while", kit.wounds.spared > 100.0)
	_whole()
	kit.bitten()
	kit.satchel.bandages = 1
	ok("a bandage dresses a bite", _treat() and kit.wounds.dressed and kit.satchel.bandages == 0)
	var had: float = kit.wounds.bite
	_run_for(10.0)
	ok("which then takes twice as long", absf(kit.wounds.bite - had - 5.0) < 0.3, kit.wounds.bite - had)
	kit.rested()
	ok("rest does nothing for it", kit.wounds.bite > 0.0)


func _check_who_bites() -> void:
	_whole()
	kit.bite_chance = 1.0
	player.note_attacker(player.global_position + Vector3(1, 0, 0))
	player.take_damage(5.0)
	ok("a blow from nobody infected is no bite", kit.wounds.bite == 0.0)
	var beast := Beast.new()
	add_child(beast)
	beast.add_to_group("infected_predators")
	beast.global_position = player.global_position + Vector3(1, 0, 0)
	player.armor = 50.0
	player.note_attacker(beast.global_position)
	player.take_damage(5.0)
	ok("armor keeps the teeth out", kit.wounds.bite == 0.0)
	player.armor = 0.0
	kit.played = 10.0
	player.note_attacker(beast.global_position)
	player.take_damage(5.0)
	ok("somebody new is spared", kit.wounds.bite == 0.0)
	kit.played = Kit.EASY_FOR + 1.0
	player.note_attacker(beast.global_position)
	player.lose_health(5.0)
	ok("on bare flesh it is a bite, also when a server says so", kit.wounds.bite > 0.0)
	beast.free()
	kit.bite_chance = Wounds.BITE_CHANCE


func _check_order() -> void:
	_whole()
	kit.bleeding = true
	kit.break_leg()
	kit.bitten()
	trading.scrap = 50
	kit.satchel.bandages = 2
	kit.satchel.antibiotics = 1
	player.health = 90.0
	ok("three wounds, worst first", kit.injuries() == (["bleeding", "bite", "leg"] as Array[String]), kit.injuries())
	var done: Array[String] = []
	while kit.wants_wrap_key() and done.size() < 5 and not kit.injuries().is_empty():
		done.append(kit.next_aid())
		_treat()
		if done.size() == 3:
			break
	ok("one key sees to all of them", done == (["bandage", "splint", "pills"] as Array[String]) and not kit.bleeding and kit.wounds.splint and kit.wounds.bite == 0.0, done)
	ok("a medic can do the rest", kit.treat("leg", true) and not kit.wounds.lame() and not kit.treat("leg", true))
	_whole()
	kit.bleeding = true
	kit.on_medkit()
	ok("a medkit stops the blood as well", not kit.bleeding)


func _check_death() -> void:
	_whole()
	kit.bitten()
	kit.wounds.bite = Wounds.DYING_AT + 5.0
	player.go_down()
	ok("whoever goes down still has the bite", kit.wounds.bite > 0.0)
	player.revive(40.0)
	ok("helped up, there is time again", kit.wounds.stage() == Wounds.Stage.BURNING)
	kit.break_leg()
	player.go_down()
	player.respawn()
	ok("whoever wakes at home is whole", kit.injuries().is_empty(), kit.injuries())
	await ticks(1)


func _check_kept() -> void:
	_whole()
	kit.break_leg()
	kit.wounds.splint = true
	kit.bitten()
	kit.wounds.bite = 400.0
	kit.bleeding = true
	kit.satchel.antibiotics = 3
	kit.save()
	_whole()
	kit.restore()
	ok("all of it is kept", kit.wounds.splint and kit.wounds.bite == 400.0 and kit.bleeding and kit.satchel.antibiotics == 3 and kit.wounds.stage() == Wounds.Stage.FEVER, kit.wounds.pack_state())
	kit.load_state({"satchel": {"bandages": 2}})
	ok("a save from before has none of it", kit.injuries().is_empty() and kit.satchel.antibiotics == 0 and kit.satchel.bandages == 2)


func _check_loot() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var found := {&"med_cabinet": 0, &"med_cart": 0}
	for style: StringName in found:
		for i in 400:
			for row in InteriorLoot.roll(style, dice):
				if row[0] == "antibiotics":
					found[style] += int(row[1])
	ok("carts have antibiotics more often than not, cabinets now and then", found[&"med_cart"] > 200 and found[&"med_cabinet"] > 40 and found[&"med_cabinet"] < 120, found)
	var pickup := Pickup.new()
	add_child(pickup)
	pickup.count = 1
	pickup.setup(Pickup.Kind.ANTIBIOTICS, "", Vector3.UP, Vector3(1, 1, 1), 1.0, 0.0)
	ok("they can lie on the ground", pickup.label() == "Antibiotics" and pickup.tint().a == 1.0)
	pickup.queue_free()
