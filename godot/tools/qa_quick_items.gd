extends "res://tools/qa_survival_buffs.gd"
## Painkillers, adrenaline, duct tape and the gut poncho, as the body feels them, without the live world.
## godot --headless --path godot res://tools/qa_quick_items.tscn -- --no-signin

const Wounds := preload("res://scripts/survival/wounds.gd")
const Quick := preload("res://scripts/survival/quick_items.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")


class Hud extends RefCounted:
	var said := ""

	func toast(words: String, _tint: Color) -> void:
		said = words


## Stands in for the field pack and the vehicles.
class Logistics extends Node:
	const GOOD := Color.WHITE
	var pack := Trunk.new(16)
	var hud := Hud.new()
	var refused := ""
	var crafts := {}

	func vehicles() -> Dictionary:
		return crafts

	func _can_reach(craft: Node3D) -> bool:
		return craft.position.length() < 3.0

	func _changed() -> void:
		pass

	func _refuse(words: String) -> bool:
		refused = words
		return false


## A dead infected, as far as the poncho goes.
class Fallen extends Node3D:
	var dead := true

	func sinking() -> bool:
		return false

	func lies_at() -> Vector3:
		return global_position


var logistics: Logistics


func _ready() -> void:
	Engine.max_fps = 0
	WorldSfx.silent = true
	_clean()
	Save.path = SAVE
	logistics = Logistics.new()
	add_child(logistics)
	_build_stage()
	await ticks(20)
	_check_pills()
	_check_adrenaline()
	await _check_tape()
	_check_poncho()
	_check_wheel()
	_check_kept()
	_check_found()
	kit.queue_free()
	player.queue_free()
	await ticks(2)
	_clean()
	print("%s  qa_quick_items  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _whole() -> void:
	kit.quick.drop()
	kit.wounds.clear()
	kit.bleeding = false
	kit.wrap_left = 0.0
	kit.played = Kit.EASY_FOR + 1.0
	kit.forced_rain = 0.0
	kit._look_around()
	player.health = 100.0
	player.armor = 0.0
	player.velocity = Vector3.ZERO
	player._fire_cd = 0.0
	logistics.pack.slots.clear()
	logistics.refused = ""
	logistics.hud.said = ""
	kit.set_physics_process(false)


func _run_for(seconds: float) -> void:
	while seconds > 0.0:
		kit.tick(0.1)
		seconds -= 0.1


func _use(id: String, n := 1) -> bool:
	logistics.pack.add(id, n)
	if not kit.quick.use(id, logistics.pack):
		return false
	_run_for(kit.aid_time + 0.15)
	return true


func _check_pills() -> void:
	_whole()
	kit.wounds.break_leg()
	kit.wounds.bite = Wounds.BURNING_AT + 1.0
	var shaky := kit.aim_sway()
	ok("painkillers are taken", _use("painkillers", 2) and logistics.pack.count("painkillers") == 1)
	ok("a broken leg runs on them", not kit.blocks_sprint() and kit.limp() == 0.0 and kit.move_scale(true) > 0.8, kit.move_scale(true))
	ok("and an aim that fever shook is steady", kit.aim_sway() < shaky - 0.3, [shaky, kit.aim_sway()])
	ok("the leg is as broken as before, and the bite goes on", kit.wounds.lame() and kit.wounds.bite > Wounds.BURNING_AT)
	ok("friends see no limp", Wounds.limp_of(Wounds.heard(kit.told())) == 0.0 and "leg" in Wounds.open_injuries(Wounds.heard(kit.told())))
	ok("no second dose while the first one works", not kit.quick.use("painkillers", logistics.pack) and logistics.pack.count("painkillers") == 1, logistics.refused)
	ok("the screen counts them down", kit.badge_rows().any(func(row: Dictionary) -> bool: return row["label"] == "PAINKILLERS"))
	_run_for(Quick.NUMB_FOR)
	ok("then the pain is back", kit.blocks_sprint() and kit.limp() == 1.0)
	_whole()
	logistics.pack.add("painkillers")
	kit.quick.use("painkillers", logistics.pack)
	kit.on_hurt(5.0)
	_run_for(3.0)
	ok("a blow knocks them out of the hand, and they are not used up", kit.quick.numb == 0.0 and logistics.pack.count("painkillers") == 1)


func _check_adrenaline() -> void:
	_whole()
	logistics.pack.add("adrenaline", 2)
	ok("the shot is given", kit.quick.use("adrenaline", logistics.pack))
	kit.on_hurt(5.0)
	kit.on_sprint_or_fire()
	_run_for(1.1)
	ok("even on the run and under attack", kit.quick.rush > 0.0 and logistics.pack.count("adrenaline") == 1)
	ok("they run faster and never tire", kit.move_scale(true) > 1.1 and kit.sprint_drain() == 0.0 and kit.stamina_regen() > 2.5, kit.move_scale(true))
	ok("a walk is a walk", is_equal_approx(kit.move_scale(false), 1.0))
	ok("one at a time", not kit.quick.use("adrenaline", logistics.pack))
	_run_for(Quick.RUSH_FOR)
	ok("afterwards they are worn out", kit.quick.worn > 0.0 and kit.move_scale(true) < 0.9 and kit.stamina_regen() < 0.5 and kit.aim_sway() > 0.1, [kit.move_scale(true), kit.aim_sway()])
	ok("with another no help", not kit.quick.use("adrenaline", logistics.pack), logistics.refused)
	_run_for(Quick.WORN_FOR + 0.2)
	ok("and then they are themselves again", is_equal_approx(kit.move_scale(true), 1.0) and is_equal_approx(kit.stamina_regen(), 1.0))


func _check_tape() -> void:
	_whole()
	ok("tape finds nothing to hold on somebody whole", not _use("duct_tape") and logistics.pack.count("duct_tape") == 1, logistics.refused)
	player.armor = 20.0
	ok("it holds a cracked plate", _use("duct_tape") and is_equal_approx(player.armor, 35.0) and logistics.pack.count("duct_tape") == 1, player.armor)
	player.armor = 45.0
	_use("duct_tape", 0)
	ok("but makes none as good as new", is_equal_approx(player.armor, Quick.TAPE_ARMOR_MOST) and not kit.quick.use("duct_tape", logistics.pack), player.armor)
	_whole()
	var car: Node3D = preload("res://scripts/vehicles/drivable_buggy.gd").new()
	car.position = Vector3(2.5, 0.3, 0)
	add_child(car)
	await ticks(3)
	logistics.crafts = {"car": car}
	car.health = 20.0
	car.hurt_tire(1, 99.0)
	car.hurt_tire(2, 99.0)
	ok("two flat tires", car.tires_mask() == 6, car.tires_mask())
	ok("a strip for each", _use("duct_tape", 3) and car.tires_mask() == 4 and logistics.pack.count("duct_tape") == 2, car.tires_mask())
	ok("others hear which one is taped", car.tires_told() == 4 | 32, car.tires_told())
	car.apply_tires_mask(car.tires_told())
	ok("and it is as weak in their hands", car.tires_mask() == 4 and car.tire_hp[1] == 5.0 and car.tire_hp[0] > 10.0, car.tire_hp)
	car.hurt_tire(1, 6.0)
	ok("a taped tire does not take much", car.tires_mask() == 6)
	_use("duct_tape", 0)
	_use("duct_tape", 0)
	ok("with the tires up it goes on the tank", car.tires_mask() == 0 and car.health == 20.0, [car.tires_mask(), car.health])
	_use("duct_tape", 1)
	ok("which stops the leak", car.health >= Condition.BURNS and car.health <= Condition.TAPE_MOST, car.health)
	# Online the answer comes later, and until then only a tire that is up again counts.
	logistics.pack.slots.clear()
	logistics.pack.add("duct_tape")
	car.hurt_tire(0, 99.0)
	kit.quick._taping = {"craft": car, "health": car.health, "tires": car.tires_mask(), "source": logistics.pack, "left": 2.0}
	car.hurt_tire(3, 99.0)
	_run_for(0.2)
	ok("one more flat is no repair", logistics.pack.count("duct_tape") == 1 and not kit.quick._taping.is_empty())
	car.tape_up()
	_run_for(0.2)
	ok("one that holds again is", logistics.pack.count("duct_tape") == 0 and kit.quick._taping.is_empty())
	logistics.crafts = {}
	car.queue_free()


func _check_poncho() -> void:
	_whole()
	ok("no poncho without a body", not _use("poncho") and not kit.quick.masked(), logistics.refused)
	var body := Fallen.new()
	add_child(body)
	body.global_position = player.global_position + Vector3(1.5, 0, 0)
	Zombie._corpses.append(body)
	ok("beside one of the dead it is covered in blood", _use("poncho", 0) and kit.quick.masked() and logistics.pack.count("poncho") == 1)
	ok("the infected are told", Zombie.Wits.masked(player) and Zombie.Wits.passes(player))
	ok("so are friends", Wounds.heard(kit.told()) & Wounds.MASKED != 0)
	ok("everybody sees it on them", player.humanoid.has_meta(&"gut_poncho"))
	_run_for(20.0)
	ok("it lasts in the dry", kit.quick.masked())
	kit.forced_rain = 1.0
	kit._look_around()
	_run_for(Quick.RAIN_FOR + 0.3)
	ok("rain washes it off", not kit.quick.masked() and not Zombie.Wits.masked(player) and not player.humanoid.has_meta(&"gut_poncho") and logistics.pack.count("poncho") == 1)
	ok("and nothing holds while it rains", not kit.quick.use("poncho", logistics.pack), logistics.refused)
	kit.forced_rain = 0.0
	kit._look_around()
	ok("dry again, so is a second coat", _use("poncho", 0) and kit.quick.masked())
	player.shots_fired += 1
	_run_for(0.1)
	ok("a shot ends it", not kit.quick.masked(), kit._news)
	_use("poncho", 0)
	ok("it comes off when asked", kit.quick.use("poncho", logistics.pack) and not kit.quick.masked())
	_use("poncho", 0)
	logistics.pack.slots.clear()
	_run_for(0.1)
	ok("given away, it is gone", not kit.quick.masked())
	_use("poncho")
	_run_for(Quick.BLOOD_FOR + 1.0)
	ok("in the end it dries", not kit.quick.masked(), kit._news)
	kit.quick.take_off("")
	logistics.pack.slots.clear()
	var trunk := Trunk.new(4)
	trunk.add("poncho")
	kit.quick.use("poncho", trunk)
	_run_for(kit.aid_time + 1.0)
	ok("one out of a trunk stays on, and is in the pack then", kit.quick.masked() and trunk.count("poncho") == 0 and logistics.pack.count("poncho") == 1)
	kit.on_death()
	ok("and whoever goes down wears nothing", not kit.quick.masked() and not player.humanoid.has_meta(&"gut_poncho"))
	Zombie._corpses.erase(body)
	body.queue_free()


func _check_wheel() -> void:
	_whole()
	ok("with none of them the wheel has nothing", kit.quick.carried().is_empty())
	logistics.pack.add("duct_tape")
	logistics.pack.add("painkillers")
	logistics.pack.add("adrenaline")
	kit.wounds.break_leg()
	ok("a broken leg asks for painkillers", kit.quick.best() == "painkillers", kit.quick.wheel_state())
	kit.wounds.clear()
	player.armor = 10.0
	ok("a cracked plate for tape", kit.quick.best() == "duct_tape", kit.quick.wheel_state())
	ok("and letting go does it", kit.quick.use_best() and kit.aid == "duct_tape")


func _check_kept() -> void:
	_whole()
	kit.quick.numb = 50.0
	kit.quick.worn = 12.0
	kit.quick.blood = 0.5
	var saved: Variant = JSON.parse_string(JSON.stringify(kit.pack_state()))
	kit.quick.drop()
	kit.load_state(saved)
	ok("all of it is kept", kit.quick.numb == 50.0 and kit.quick.worn == 12.0 and kit.quick.blood == 0.5 and Zombie.Wits.masked(player))
	kit.load_state({"quick": {"numb": "x", "rush": 1e30, "blood": -4}})
	ok("nonsense is not", kit.quick.numb == 0.0 and kit.quick.rush == Quick.RUSH_FOR and not kit.quick.masked())
	_whole()


func _check_found() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var found := {}
	for style: StringName in Gear.BOXES:
		for i in 300:
			for row: Array in Gear.roll(style, &"", dice):
				found[row[0]] = true
	ok("all four lie in places where they belong", Quick.ORDER.all(func(id: String) -> bool: return found.has(id)), found.keys())
	var Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")
	ok("each with a shape of its own", Quick.ORDER.all(func(id: String) -> bool: return Goods.mesh_of(id) != null and Goods.mesh_of(id).get_aabb().size.length() > 0.1 and Goods.mesh_of(id).get_aabb().position.y > -0.01), Quick.ORDER.map(func(id: String) -> AABB: return Goods.mesh_of(id).get_aabb()))
	ok("and a name, a word and a use", Quick.ORDER.all(func(id: String) -> bool: return Trunk.ITEMS.has(id) and Gear.how(id) != "" and load("res://scripts/hud/backpack_sheet.gd").ABOUT.has(id)))
