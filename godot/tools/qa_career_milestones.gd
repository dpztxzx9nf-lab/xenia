extends Node
## Career stats, weapon mastery, titles, and disk reload.
## godot --headless --path godot res://tools/qa_career_milestones.tscn -- --no-signin

const ACCOUNT := "qa_career"

var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	_wipe()
	Career.use_qa_account(ACCOUNT)
	ok("starts empty", Career.zombie_kills == 0 and Career.weapon_kills("m4") == 0)

	for i in 14:
		Career.note_kill("m4", i < 3)
	ok("14 kills stay below Bronze", Career.mastery_tier("m4").is_empty() and not Career.finish_unlocked("m4", "bronze"), Career.weapon_kills("m4"))
	Career.note_kill("m4", true)
	ok("Bronze unlocks at 15 kills", Career.finish_unlocked("m4", "bronze") and Career.mastery_tier("m4").get("id", "") == "bronze")
	ok("headshots counted", Career.headshot_kills == 4 and Career.weapon_headshots("m4") == 4, [Career.headshot_kills, Career.weapon_headshots("m4")])

	for i in 25:
		Career.note_kill("m4", false)
	ok("Matte Tactical Black unlocks at 40", Career.finish_unlocked("m4", "tactical_black") and not Career.finish_unlocked("m4", "titanium"), Career.weapon_kills("m4"))
	for i in 40:
		Career.note_kill("m4", false)
	ok("Brushed Titanium unlocks at 80", Career.finish_unlocked("m4", "titanium") and not Career.finish_unlocked("m4", "desert_gold"), Career.weapon_kills("m4"))
	for i in 70:
		Career.note_kill("m4", false)
	ok("Desert Gold unlocks at 150", Career.finish_unlocked("m4", "desert_gold") and Career.weapon_kills("m4") == 150, Career.weapon_kills("m4"))
	ok("another gun stays locked", not Career.finish_unlocked("ak", "bronze"))

	Career.note_loot("crate")
	Career.note_loot("wreck")
	ok("loot increments crates and wrecks", Career.loot_crates == 1 and Career.wrecks_looted == 1)
	for i in 10:
		Career.note_loot("crate")
	ok("Scavenger unlocks at 12 finds", Career.title_unlocked("scavenger"), Career.loot_total())

	for i in 21:
		Career.note_kill("ak", true)
	ok("Sharpshooter unlocks at 25 headshots", Career.title_unlocked("sharpshooter"), Career.headshot_kills)

	Career.note_distance("foot", 12.5)
	Career.note_distance("drive", 40.0)
	Career.note_distance("fly", 8.0)
	ok("distance splits foot, driven and flown", is_equal_approx(Career.foot_m, 12.5) and is_equal_approx(Career.driven_m, 40.0) and is_equal_approx(Career.flown_m, 8.0))
	Career.note_distance("drive", 3959.0)
	ok("Road Warrior stays locked under 4000 m", not Career.title_unlocked("road_warrior"), Career.driven_m)
	Career.note_distance("drive", 1.0)
	ok("Road Warrior unlocks at 4000 m driven", Career.title_unlocked("road_warrior"), Career.driven_m)

	Career.note_night(599.0)
	ok("Night Stalker stays locked under 10 minutes", not Career.title_unlocked("night_stalker"), Career.night_seconds)
	Career.note_night(1.0)
	ok("Night Stalker unlocks at 600 seconds", Career.title_unlocked("night_stalker"), Career.night_seconds)

	for i in 4:
		Career.note_event()
	ok("Outpost Engineer stays locked at 4 events", not Career.title_unlocked("outpost_engineer"), Career.events_completed)
	Career.note_event()
	ok("Outpost Engineer unlocks at 5 events", Career.title_unlocked("outpost_engineer"), Career.events_completed)

	ok("equip unlocked title", Career.equip_title("scavenger") and Career.equipped_title == "scavenger")
	ok("locked title cannot be worn", not Career.equip_title("legend"))

	ok("saved to disk", Career.save() and FileAccess.file_exists(Career.save_path()))
	Career.zombie_kills = 0
	Career.weapons.clear()
	Career.titles.clear()
	Career.reload()
	ok("reload restores kills", Career.zombie_kills == 171 and Career.weapon_kills("m4") == 150, [Career.zombie_kills, Career.weapon_kills("m4")])
	ok("reload restores mastery and titles", Career.finish_unlocked("m4", "desert_gold") and Career.title_unlocked("scavenger") and Career.equipped_title == "scavenger")
	ok("reload restores loot and travel", Career.loot_total() == 12 and is_equal_approx(Career.driven_m, 4000.0), [Career.loot_total(), Career.driven_m])

	Career._qa_account = "qa_career_other"
	ok("account switch saves the loaded profile", Career.save() and Career.account == ACCOUNT)
	var other_path := "user://xenia_career_qa_career_other.json"
	ok("account switch does not write the new key yet", not FileAccess.file_exists(other_path))
	Career.reload()
	ok("reload after switch loads the other profile empty", Career.account == "qa_career_other" and Career.zombie_kills == 0)
	Career.use_qa_account(ACCOUNT)
	ok("original profile keeps its saved kills", Career.zombie_kills == 171, Career.zombie_kills)

	_wipe()
	if FileAccess.file_exists(other_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(other_path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	var path := "user://xenia_career_%s.json" % ACCOUNT
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
