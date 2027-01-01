extends Node
## Loot-beam HDR glow, field weapon benches, attachment stats, stimuli and persistence.
## godot --headless --path godot res://tools/qa_weapon_benches.tscn -- --no-signin --weapon-build-qa

const Facing := preload("res://tools/qa_look.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Grade := preload("res://scripts/world_grade.gd")
const Benches := preload("res://scripts/world_gen/world_weapon_bench.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")

var fails := 0
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	_reset_builds()
	_check_beams()
	_check_attachments()
	await _check_benches()
	WeaponBuild.in_field = false  # What the menu saved, not what the guns in the world have on them.
	_check_persist()
	_reset_builds()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _reset_builds() -> void:
	for kind: String in WeaponBuild.weapons():
		var clean: Dictionary = WeaponBuild.defaults(kind)
		for category: String in ["muzzle", "optic", "magazine", "underbarrel"]:
			if category in WeaponBuild.slots(kind):
				WeaponBuild.apply_part(kind, category, String(clean[category]))


func _check_beams() -> void:
	ok("AgX glow still starts at 1.15", is_equal_approx(Grade.GLOW_FROM, 1.15) and is_equal_approx(Beam.glow_cut(), 1.15))
	var holder := Node3D.new()
	add_child(holder)
	var last := 0.0
	for tier in 5:
		var beam := Beam.new()
		holder.add_child(beam)
		beam.setup(tier)
		var hdr := beam.pillar_hdr()
		var ring := beam.ring_hdr()
		if tier == Rarity.Tier.COMMON:
			ok("common pillar stays under the glow cut", hdr < Grade.GLOW_FROM, hdr)
		else:
			ok("%s pillar emits above the AgX glow cut" % Rarity.tier_name(tier), hdr > Grade.GLOW_FROM, hdr)
			ok("%s ring halo also clears the glow cut" % Rarity.tier_name(tier), ring > Grade.GLOW_FROM, ring)
			ok("%s glow is stronger than the tier below" % Rarity.tier_name(tier), hdr > last, [last, hdr])
		last = hdr
		var pillar := beam.get_child(0) as MeshInstance3D
		ok("%s beam stays GL Compatibility safe" % Rarity.tier_name(tier),
			pillar != null and pillar.material_override is StandardMaterial3D
			and (pillar.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	ok("legendary is the brightest pillar", last > 1.6, last)
	holder.queue_free()


func _check_attachments() -> void:
	ok("standard M4 mag stays at 30", WeaponBuild.mag_size("m4", 30) == 30)
	WeaponBuild.apply_part("m4", "magazine", "extended")
	ok("fitted extended mag holds 42", WeaponBuild.mag_size("m4", 30) == 42, WeaponBuild.mag_size("m4", 30))
	ok("extended mag reloads a little slower", WeaponBuild.reload_scale("m4") > 1.0, WeaponBuild.reload_scale("m4"))
	WeaponBuild.apply_part("m4", "magazine", "standard")

	WeaponBuild.apply_part("m4", "muzzle", "suppressor")
	ok("suppressor cuts attraction by about 60%", is_equal_approx(WeaponBuild.stimuli_scale("m4"), 0.40))
	var loud := WorldStimuli.gun_radius("m4", false)
	var quiet := WorldStimuli.gun_radius("m4", true)
	ok("WorldStimuli hears a suppressed M4 at 40% range", is_equal_approx(quiet, loud * 0.40), [loud, quiet])
	ok("suppressor softens the flash", WeaponBuild.flash_scale("m4") < 0.3, WeaponBuild.flash_scale("m4"))
	WeaponBuild.apply_part("m4", "muzzle", "compensator")
	ok("compensator tightens recoil", WeaponBuild.recoil_scale("m4") < 0.85, WeaponBuild.recoil_scale("m4"))
	ok("compensator is the louder report", WorldStimuli.gun_radius("m4", false, true) > loud, WorldStimuli.gun_radius("m4", false, true))
	ok("compensator flash is larger", WeaponBuild.flash_scale("m4") > 1.0, WeaponBuild.flash_scale("m4"))
	WeaponBuild.apply_part("m4", "muzzle", "flash_hider")

	WeaponBuild.apply_part("m4", "optic", "iron")
	var iron_zoom := float(WeaponSights.gun("m4").get("zoom", 0.0))
	WeaponBuild.apply_part("m4", "optic", "red_dot")
	var dot_zoom := float(WeaponSights.gun("m4").get("zoom", 0.0))
	WeaponBuild.apply_part("m4", "optic", "holo2")
	var holo_zoom := float(WeaponSights.gun("m4").get("zoom", 0.0))
	ok("iron, red-dot and 2x holo change ADS zoom", iron_zoom > 1.0 and dot_zoom > 1.0 and is_equal_approx(holo_zoom, 2.0), [iron_zoom, dot_zoom, holo_zoom])
	WeaponBuild.apply_part("m4", "optic", "holo")

	WeaponBuild.apply_part("m4", "underbarrel", "angled")
	var angled_ads := float(WeaponSights.raise_time("m4"))
	WeaponBuild.apply_part("m4", "underbarrel", "vertical")
	ok("vertical grip cuts spread", WeaponBuild.spread_scale("m4") < 0.90, WeaponBuild.spread_scale("m4"))
	WeaponBuild.apply_part("m4", "underbarrel", "angled")
	ok("angled grip raises faster than a bare rail", angled_ads < 0.23, angled_ads)
	WeaponBuild.apply_part("m4", "underbarrel", "bare")

	var gun := Rifle.new()
	gun.use_saved_build = true
	add_child(gun)
	WeaponBuild.apply_part("m4", "muzzle", "suppressor")
	WeaponBuild.apply_part("m4", "optic", "red_dot")
	WeaponBuild.apply_part("m4", "magazine", "extended")
	WeaponBuild.apply_part("m4", "underbarrel", "vertical")
	gun.show_kind("m4")
	var fit := gun.get_node_or_null("Model/Attachments")
	ok("fitted parts show on the weapon model",
		fit != null
		and fit.get_node_or_null("Suppressor") != null
		and gun.get_node_or_null("Model/Optic") != null
		and gun.get_node_or_null("Model/Mag/Extension") != null
		and fit.get_node_or_null("VerticalGrip") != null,
		fit.get_children().map(func(n: Node) -> String: return n.name) if fit else [])
	gun.queue_free()
	_reset_builds()


func _check_benches() -> void:
	ok("fourteen places and the gun range have a weapon bench planned", Benches.SPOTS.size() == 15)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	ok("PLAY raises the weapon benches", p.benches != null and p.benches.bench_count() == 15, p.benches.bench_count() if p.benches else 0)
	if p.benches == null:
		return
	p.player.equip_weapon("m4")
	var town: int = 0
	ok("a dark hub keeps its bench shut", p.poi_gens != null and not p.poi_gens.powered(p.poi_gens.index_of(&"main_street")))
	p.player.global_position = p._open_ground(p.benches.bench_at(town) + Vector3(0, 0.1, 1.3))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	await Facing.about(p, "needs power")
	p.benches.tick(true, "E", false)
	ok("a dark bench asks for power", "needs power" in p.benches.offered(), p.benches.offered())
	var gen: int = p.poi_gens.index_of(&"main_street")
	ok("the hub generator starts", p.poi_gens.start(gen, p.poi_gens.generator_at(gen)), gen)
	await Facing.about(p, "Use Weapon Bench")
	p.benches.tick(true, "E", false)
	ok("walking up offers the weapon bench", "Use Weapon Bench" in p.benches.offered(), p.benches.offered())
	p.benches.tick(true, "E", true)
	await ticks(4)
	ok("E opens the attachment overlay", p.benches.ui_open())
	ok("the overlay fitted the M4 in hand", p.benches.overlay.kind == "m4", p.benches.overlay.kind)
	p.logistics.pack.add("part_suppressor")
	p.benches.overlay.studio._select_category("muzzle")
	p.benches.overlay.studio._pick_part("suppressor")
	ok("the part came out of the pack", p.logistics.pack.count("part_suppressor") == 0)
	ok("the overlay writes the suppressor onto the M4", WeaponBuild.suppressed("m4"))
	ok("the held M4 now draws zombies from a shorter range",
		is_equal_approx(WorldStimuli.gun_radius("m4", WeaponBuild.suppressed("m4")), WorldStimuli.gun_radius("m4") * 0.40))
	p.benches.overlay.close()
	ok("closing the overlay frees the player", not p.benches.ui_open() and not p.player.overlay_locked)

	var camp := 1
	p.player.global_position = p._open_ground(p.benches.bench_at(camp) + Vector3(0, 0.1, 1.3))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	await Facing.about(p, "Use Weapon Bench")
	p.benches.tick(true, "E", false)
	ok("an unpowered place still has a live bench", "Use Weapon Bench" in p.benches.offered(), p.benches.offered())


func _check_persist() -> void:
	WeaponBuild.apply_part("m4", "muzzle", "compensator")
	WeaponBuild.apply_part("m4", "optic", "holo2")
	WeaponBuild.apply_part("m4", "magazine", "extended")
	WeaponBuild.apply_part("m4", "underbarrel", "angled")
	WeaponBuild.reload_saved()
	ok("muzzle choice reloads from disk", WeaponBuild.part_id("m4", "muzzle") == "compensator", WeaponBuild.part_id("m4", "muzzle"))
	ok("optic choice reloads from disk", WeaponBuild.part_id("m4", "optic") == "holo2", WeaponBuild.part_id("m4", "optic"))
	ok("magazine choice reloads from disk", WeaponBuild.part_id("m4", "magazine") == "extended", WeaponBuild.part_id("m4", "magazine"))
	ok("grip choice reloads from disk", WeaponBuild.part_id("m4", "underbarrel") == "angled", WeaponBuild.part_id("m4", "underbarrel"))
	ok("reloaded extended mag still holds 42", WeaponBuild.mag_size("m4", 30) == 42)
	if FileAccess.file_exists(WeaponBuild.QA_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WeaponBuild.QA_PATH))
