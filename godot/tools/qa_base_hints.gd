extends Node
## First-time Camp hints: they start at the core, move on as the player builds, and stay done.
## godot --headless --path godot res://tools/qa_base_hints.tscn -- --no-signin

const Hints := preload("res://scripts/player_bases/base_hints.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	ok("a new Camp starts at the core", Hints.from_save(null, true, Tiers.CAMP, false) == Hints.CORE)
	ok("an old later rank skips the hints", Hints.from_save(null, true, Tiers.OUTPOST, true) == Hints.DONE)
	ok("walking to the core opens the build hint", Hints.advance(Hints.CORE, true, false, false, false, Tiers.CAMP) == Hints.BUILD)
	ok("a generator opens the raid hint", Hints.advance(Hints.BUILD, true, true, false, false, Tiers.CAMP) == Hints.RAID)
	ok("calling the raid opens the raise hint", Hints.advance(Hints.RAID, true, true, true, false, Tiers.CAMP) == Hints.RAISE)
	ok("another base's raid does not skip the Camp hints", Hints.advance(Hints.CORE, false, false, false, false, Tiers.CAMP) == Hints.CORE)
	ok("raising the Camp finishes the hints", Hints.advance(Hints.RAISE, true, true, false, true, Tiers.OUTPOST) == Hints.DONE)
	ok("each open step has words", Hints.words(Hints.CORE) != "" and Hints.words(Hints.DONE) == "")
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
