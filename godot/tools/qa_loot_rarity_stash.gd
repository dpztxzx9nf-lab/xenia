extends Node
## Rarity tables, loot beams, grounded gun polish, and POI stash lockers.
## godot --headless --path godot res://tools/qa_loot_rarity_stash.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")
const Glow := preload("res://scripts/world_gen/rarity_glow.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Stash := preload("res://scripts/world_gen/poi_stash_locker.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	_check_tables()
	_check_polish()
	await _check_beams()
	await _check_stash()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_tables() -> void:
	ok("six named tiers", Rarity.NAMES.size() == 6 and Rarity.tier_name(0) == "BEAT UP" and Rarity.tier_name(4) == "LIKE NEW")
	ok("tier colours match the field kit",
		Rarity.color_of(0).is_equal_approx(Color("D4501E"))
		and Rarity.color_of(1).is_equal_approx(Color("EAF04A"))
		and Rarity.color_of(2).is_equal_approx(Color("3ECF6E"))
		and Rarity.color_of(3).is_equal_approx(Color("3B9EFF"))
		and Rarity.color_of(4).is_equal_approx(Color("FFAE1F")))
	var dice := RandomNumberGenerator.new()
	dice.seed = 19
	var wreck := Rarity.tally("wreck", dice, 4000)
	dice.seed = 19
	var crate := Rarity.tally("poi_crate", dice, 4000)
	dice.seed = 19
	var drop := Rarity.tally("supply_drop", dice, 4000)
	dice.seed = 19
	var night := Rarity.tally("supply_drop", dice, 4000, true)
	dice.seed = 19
	var hot := Rarity.tally("hotspot", dice, 4000)
	print("wreck ", wreck, " crate ", crate, " drop ", drop, " night drop ", night, " hotspot ", hot)
	ok("wrecks stay mostly common", wreck[0] > wreck[1] and wreck[0] > 2400 and wreck[4] == 0, wreck)
	ok("POI crates lean uncommon", crate[1] > crate[0] and crate[2] > crate[3], crate)
	ok("supply drops never roll below rare", drop[0] == 0 and drop[1] == 0 and drop[2] > 0, drop)
	ok("supply drops can roll epic or legendary", drop[3] + drop[4] > 200, drop)
	ok("night supply drops raise epic and legendary", night[3] + night[4] > drop[3] + drop[4], [drop, night])
	ok("hotspots beat ordinary crates for rare+", hot[2] + hot[3] + hot[4] > crate[2] + crate[3] + crate[4], [hot, crate])
	ok("every source has a table", Rarity.SOURCES.size() == 5)


func _check_polish() -> void:
	ok("common keeps factory numbers",
		is_equal_approx(Rarity.damage_scale(0), 1.0) and Rarity.mag_size(30, 0) == 30)
	ok("legendary stays inside the grounded band",
		Rarity.damage_scale(4) <= 1.15 and Rarity.mag_scale(4) <= 1.35
		and Rarity.reload_scale(4) >= 0.86 and Rarity.recoil_scale(4) < 1.0)
	ok("higher tiers tighten handling",
		Rarity.damage_scale(4) > Rarity.damage_scale(2) and Rarity.mag_size(30, 3) > Rarity.mag_size(30, 1)
		and Rarity.reload_scale(4) < Rarity.reload_scale(1))
	ok("pickup highlights name the three stats", "Damage" in Rarity.highlights(3) and "Mag" in Rarity.highlights(3) and "Handling" in Rarity.highlights(3), Rarity.highlights(3))


func _check_beams() -> void:
	var holder := Node3D.new()
	add_child(holder)
	for tier in 6:
		var beam := Beam.new()
		holder.add_child(beam)
		beam.setup(tier)
		ok("%s beam uses its tier colour" % Rarity.tier_name(tier), beam.tint().is_equal_approx(Rarity.color_of(tier)), beam.tint())
		ok("%s beam has a pillar and a ring" % Rarity.tier_name(tier), beam.get_child_count() >= 2, beam.get_child_count())
		var pillar := beam.get_child(0) as MeshInstance3D
		ok("%s beam stays GL Compatibility safe" % Rarity.tier_name(tier),
			pillar != null and pillar.material_override is StandardMaterial3D
			and (pillar.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	var pickup := Pickup.new()
	holder.add_child(pickup)
	pickup.setup(Pickup.Kind.WEAPON, "m4", Vector3.ZERO, Vector3(0, 1, 0), 1.0, 0.0, Rarity.Tier.EPIC)
	ok("an epic pickup keeps its tier", pickup.rarity == Rarity.Tier.EPIC and pickup.rarity_name() == "WELL KEPT")
	ok("the pickup card names the gun and tier", pickup.pickup_card() == "Pick Up M4 [WELL KEPT]", pickup.pickup_card())
	ok("the pickup carries a beam", pickup.get_node_or_null("LootBeam") != null)
	ok("an epic gun glows in its colour", _glow_on(pickup).is_equal_approx(Color(Rarity.color_of(3), Glow.EDGE[3])), _glow_on(pickup))
	ok("with a light behind it", pickup.get_node_or_null("RarityLight") != null)
	var bought := Pickup.new()
	holder.add_child(bought)
	bought.setup(Pickup.Kind.WEAPON, "deagle", Vector3.ZERO, Vector3(0, 1, 0), 1.0, 0.0, Rarity.Tier.CONTRABAND)
	ok("a contraband gun can lie in the world too, in its own colour", bought.get_node_or_null("LootBeam") != null and _glow_on(bought).is_equal_approx(Color(Rarity.color_of(5), Glow.EDGE[5])), _glow_on(bought))
	var shown := preload("res://scripts/weapon_display.gd").model("m4")
	holder.add_child(shown)
	ok("a gun in the hands has no glow", _glow_of(shown) == null or (_glow_of(shown) as Color).a == 0.0, _glow_of(shown))
	var rounds := Pickup.new()
	holder.add_child(rounds)
	rounds.setup(Pickup.Kind.AMMO, "", Vector3.ZERO, Vector3(0, 1, 0), 1.0, 0.0)
	ok("ammunition keeps its plain look", rounds.get_node_or_null("RarityLight") == null and rounds.tint().is_equal_approx(Beam.PLAIN[0]) and rounds.get_node("LootBeam").tint().is_equal_approx(Beam.PLAIN[0]), rounds.tint())
	holder.queue_free()
	await get_tree().process_frame


func _glow_of(gun: Node) -> Variant:
	return (gun.find_child("Body", true, false) as MeshInstance3D).get_instance_shader_parameter(&"rarity")


func _glow_on(pickup: Node) -> Color:
	var found: Variant = _glow_of(pickup)
	return found if found is Color else Color.TRANSPARENT


func _check_stash() -> void:
	ok("fourteen places have a stash locker planned", Stash.SPOTS.size() == 14 and Places.PLACES.size() == 14)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	ok("PLAY raises the stash lockers", p.stash != null and p.stash.locker_count() == 14, p.stash.locker_count() if p.stash else 0)
	if p.stash == null:
		return
	ok("a dark hub keeps its locker shut", p.poi_gens != null and not p.poi_gens.powered(p.poi_gens.index_of(&"main_street")))
	p.stash.stash_path = "user://qa_loot_rarity_stash.json"
	p.stash.owner_name = "qa_stash"
	p.stash.stash.clear()
	p.stash.save_stash()
	p.player.take_weapon("scar", Rarity.Tier.EPIC)
	ok("an epic SCAR takes the larger magazine", p.player.weapon == "scar" and p.player.mag_capacity("scar") == Rarity.mag_size(20, Rarity.Tier.EPIC), p.player.mag_capacity("scar"))
	ok("and the tighter reload", p.player.loot_reload_scale() < 1.0 and p.player.loot_damage_scale() > 1.1, [p.player.loot_reload_scale(), p.player.loot_damage_scale()])
	var locker: Dictionary = p.stash.lockers[0]
	p.player.global_position = p.stash.to_global(locker["spot"] + Vector3(0, 0.1, 1.4))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	await Facing.about(p, "needs power")
	p.stash.tick(true, "E", false)
	ok("a dark locker asks for power", "needs power" in p.stash.offered(), p.stash.offered())
	var gen: int = p.poi_gens.index_of(&"main_street")
	ok("the hub generator starts", p.poi_gens.start(gen, p.poi_gens.generator_at(gen)), gen)
	await Facing.about(p, "Open Stash Locker")
	p.stash.tick(true, "E", false)
	ok("walking up offers the stash locker", "Open Stash Locker" in p.stash.offered(), p.stash.offered())
	p.stash.open_locker(0)
	await ticks(30)
	ok("the locker door swings open", p.stash.ui_open() and locker["open"] and absf(locker["door"].rotation.y) > 1.0, locker["door"].rotation.y)
	for button: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = true
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
	ok("a controller can use it", get_viewport().gui_get_focus_owner() is Button and p.stash._panel.is_ancestor_of(get_viewport().gui_get_focus_owner()), get_viewport().gui_get_focus_owner())
	ok("the epic SCAR banks with its tier", p.stash.bank_held() and p.stash.stash.size() == 1 and int(p.stash.stash[0]["rarity"]) == Rarity.Tier.EPIC and String(p.stash.stash[0]["weapon"]) == "scar", p.stash.stash)
	ok("banking takes the gun out of hand", p.player.weapon != "scar", p.player.weapon)
	p.stash.save_stash()
	p.stash.stash.clear()
	p.stash.load_stash()
	ok("the stash reloads from disk with the same tier", p.stash.stash.size() == 1 and int(p.stash.stash[0]["rarity"]) == Rarity.Tier.EPIC, p.stash.stash)
	ok("withdraw puts the epic SCAR back in hand", p.stash.withdraw(0) and p.player.weapon == "scar" and p.player.loot_rarity_of("scar") == Rarity.Tier.EPIC, [p.player.weapon, p.player.loot_rarity_of("scar")])
	p.stash.close_ui()
	ok("a searched locker stays open, so it reads as used", not p.stash.ui_open() and locker["open"])
	if FileAccess.file_exists(p.stash.stash_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p.stash.stash_path))
