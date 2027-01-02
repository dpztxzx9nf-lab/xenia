extends Node
## The compound rank table: five ranks, growing snap slots, and what a rank-up asks for.
## godot --headless --path godot res://tools/qa_base_tiers.tscn -- --no-signin

const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	ok("the rank table matches the catalog", Tiers.sane())
	ok("there are five ranks", Tiers.LAST - Tiers.FIRST + 1 == 5, Tiers.NAMES)
	ok("a new plant is a Camp", Tiers.FIRST == Tiers.CAMP and Tiers.name_of(Tiers.CAMP) == "Camp")
	ok("Camp opens four snap slots", Tiers.slots(Tiers.CAMP) == 4 and Tiers.bays_open(Tiers.CAMP).size() == 4)
	ok("Outpost opens the ring", Tiers.slots(Tiers.OUTPOST) == Catalog.RING)
	ok("Compound opens the corner lots", Tiers.slots(Tiers.COMPOUND) == Catalog.PLOTS)
	ok("Fortress opens every bay the catalog has", Tiers.slots(Tiers.FORTRESS) == Catalog.BAYS)
	ok("slots only grow", Tiers.slots(1) < Tiers.slots(2) and Tiers.slots(2) < Tiers.slots(3) and Tiers.slots(3) < Tiers.slots(4) and Tiers.slots(4) < Tiers.slots(5))
	ok("a Camp bay stays open later", Tiers.bay_open(Tiers.FORTRESS, 0) and Tiers.bay_open(Tiers.CAMP, 0))
	ok("a Fortress plot is shut at Camp", not Tiers.bay_open(Tiers.CAMP, 15))
	ok("Camp asks for no raid", not Tiers.needs_raid(Tiers.CAMP) and Tiers.cost_hardware(Tiers.CAMP) == 0)
	ok("Outpost asks for materials and a held raid", Tiers.needs_raid(Tiers.OUTPOST) and Tiers.cost_hardware(Tiers.OUTPOST) > 0 and Tiers.cost_scrap(Tiers.OUTPOST) > 0)
	ok("materials alone are not enough", not Tiers.ready(Tiers.CAMP, 999, 999, false))
	ok("a held raid and the materials are enough", Tiers.ready(Tiers.CAMP, Tiers.cost_hardware(Tiers.OUTPOST), Tiers.cost_scrap(Tiers.OUTPOST), true))
	ok("too little hardware is not enough", not Tiers.ready(Tiers.CAMP, 0, 999, true))
	ok("a Fortress cannot rank up", Tiers.next_rank(Tiers.FORTRESS) == 0 and not Tiers.ready(Tiers.FORTRESS, 999, 999, true))
	ok("an old save with no rank keeps every bay", Tiers.from_save(null) == Tiers.LAST)
	ok("a named rank is read", Tiers.from_save("outpost") == Tiers.OUTPOST)
	ok("rank 3 is Compound", Tiers.from_save(3) == Tiers.COMPOUND and Tiers.id_of(3) == "compound")
	ok("nonsense falls back", Tiers.from_save("nope", Tiers.CAMP) == Tiers.CAMP)
	ok("a bay past Camp infers a later rank", Tiers.inferred({"12": {"kind": "garden", "tier": 1}}, 0) >= Tiers.STRONGHOLD)
	ok("Camp walls are none", Tiers.walls_of(Tiers.CAMP) == 0)
	ok("Outpost walls are scrap", Tiers.walls_of(Tiers.OUTPOST) == 1)
	ok("the next-rank words name the raid", "raid" in Tiers.need_words(Tiers.CAMP).to_lower() and "Outpost" in Tiers.need_words(Tiers.CAMP))
	ok("each rank has a look", Tiers.look_of(Tiers.CAMP) != "" and Tiers.landmarks(Tiers.FORTRESS).has("vault"))
	ok("proving raids grow with the rank", Tiers.raid_size(Tiers.CAMP) < Tiers.raid_size(Tiers.OUTPOST) and Tiers.raid_size(Tiers.STRONGHOLD) < Tiers.raid_size(Tiers.FORTRESS))
	ok("a proving raid opens with a smaller wave", Tiers.raid_open(Tiers.CAMP) < Tiers.raid_size(Tiers.CAMP) and Tiers.raid_open(Tiers.FORTRESS) < Tiers.raid_size(Tiers.FORTRESS))
	ok("higher proving raids end with a heavy infected", not Tiers.raid_boss(Tiers.CAMP) and not Tiers.raid_boss(Tiers.OUTPOST) and Tiers.raid_boss(Tiers.COMPOUND) and Tiers.raid_boss(Tiers.FORTRESS))
	ok("each raise names what opened", "eight snap slots" in Tiers.unlock_words(Tiers.OUTPOST) and "vault hatch" in Tiers.unlock_words(Tiers.FORTRESS))
	ok("the next goal names what is still missing", "more hardware" in Tiers.goal_words(Tiers.CAMP, 0, 0, false) and "proving raid" in Tiers.goal_words(Tiers.CAMP, 99, 99, false))
	ok("a ready Camp says the Outpost can be raised", Tiers.goal_words(Tiers.CAMP, Tiers.cost_hardware(Tiers.OUTPOST), Tiers.cost_scrap(Tiers.OUTPOST), true) == "Ready to raise Outpost.")
	ok("the first rank is a short grind", Tiers.cost_hardware(Tiers.OUTPOST) <= 12 and Tiers.cost_scrap(Tiers.OUTPOST) <= 28)
	ok("Camp has fewer colors than Fortress", Tiers.trim_count(Tiers.CAMP) < Tiers.trim_count(Tiers.FORTRESS) and Tiers.paint_count(Tiers.CAMP) == 0)
	ok("Outpost opens paint, a flag and a sign", Tiers.paint_count(Tiers.OUTPOST) > 0 and Tiers.lets_flag(Tiers.OUTPOST) and Tiers.lets_sign(Tiers.OUTPOST))
	ok("wall shapes open at Compound and a banner at Stronghold", Tiers.lets_shape(Tiers.COMPOUND) and not Tiers.lets_shape(Tiers.OUTPOST) and Tiers.lets_banner(Tiers.STRONGHOLD))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
