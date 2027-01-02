extends Node
## Location perks, production over time, stalling without fuel, and the status panel.
## godot --headless --path godot res://tools/qa_base_prod.tscn -- --no-signin

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Prod := preload("res://scripts/player_bases/base_production.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")

const SAVE := "user://qa_base_prod.json"

var fails := 0
var p: Node3D
var bases: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	Save.path = SAVE
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	ok("player bases boot", bases != null)
	_check_survey()
	_check_stand()
	await _check_live()
	if p:
		p.queue_free()
	await ticks(2)
	Save.wipe()
	Save.path = Save.DEFAULT
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_survey() -> void:
	var field := Places.field()
	var desert := Vector3(4200.0, 0.0, -200.0)
	desert.y = field.height_at(desert.x, desert.z)
	var dry := Perks.survey(desert)
	ok("the desert is known as desert", dry["desert"] == true, dry)
	var river := Vector3.INF
	for z in range(-800, 800, 40):
		var x: float = field.river_x(float(z)) + 28.0
		var spot := Vector3(x, field.height_at(x, float(z)), float(z))
		if spot.y > 1.0 and Perks.survey(spot)["water"] == true:
			river = spot
			break
	ok("ground by the river unlocks a fishing dock", river.is_finite(), river)
	if river.is_finite():
		var dock := Perks.dock_of(river, 0.0, Perks.survey(river))
		ok("the dock has a length", not dock.is_empty() and float(dock["long"]) >= 6.0, dock)
	var gas := Places.stand([&"main_street", -20.0, 43.0])
	var near := gas + Vector3(40.0, 0.0, 40.0)
	near.y = field.height_at(near.x, near.z)
	var claimed := Perks.survey(near)
	ok("a base near Xenia Gas claims the pumps", String(claimed["station"]) != "", claimed)
	var woods := Vector3.INF
	for x in range(-400, 200, 40):
		for z in range(-900, -200, 40):
			var spot := Vector3(float(x), field.height_at(float(x), float(z)), float(z))
			if spot.y > 8.0 and Perks.survey(spot)["forest"] == true:
				woods = spot
				break
		if woods.is_finite():
			break
	ok("woods give a woodpile", woods.is_finite(), woods)
	ok("open water is water", not Waters.water_of(field, field.river_x(0.0), 0.0).is_empty())


func _check_stand() -> void:
	var bays := {"6": {"kind": "generator", "tier": 1}}
	var row := Prod.fresh(1_000)
	var sky := {"hour": 22.0, "desert": false, "forest": false, "station": false, "running": true, "gen": 1, "bench": 1, "bays": bays, "water": 8.0, "ready": 0}
	var later := Prod.stand(row, 1_000 + 600, sky)
	ok("the generator burns fuel while it runs", float(later["fuel"]) < float(row["fuel"]), [row["fuel"], later["fuel"]])
	var empty := Prod.stand({"at": 1_000, "fuel": 0.2, "wood": 0.0, "parts": 0.0, "scrap": 30.0}, 1_000 + 3600, sky)
	ok("an empty tank stalls", not Prod.can_run(empty, sky), empty)
	ok("the bench turns scrap into parts", float(empty["parts"]) > 0.0 and float(empty["scrap"]) < 30.0, empty)
	var sun := sky.duplicate()
	sun["hour"] = 12.0
	sun["desert"] = true
	var noon := Prod.stand({"at": 1_000, "fuel": 0.0, "wood": 0.0, "parts": 0.0, "scrap": 0.0}, 1_000 + 600, sun)
	ok("desert sun keeps the generator running at noon", Prod.can_run(noon, sun) and float(noon["fuel"]) > 0.0, noon)
	ok("desert sun and burn are counted once", absf(float(noon["fuel"]) - 1.5) < 0.2, noon["fuel"])
	var pumps := sky.duplicate()
	pumps["station"] = true
	var filled := Prod.stand({"at": 1_000, "fuel": 1.0, "wood": 0.0, "parts": 0.0, "scrap": 0.0}, 1_000 + 600, pumps)
	ok("claimed pumps fill the tank", float(filled["fuel"]) > 1.0, filled)
	ok("claimed pumps keep a dry generator running", Prod.can_run({"fuel": 0.0, "wood": 0.0}, pumps), pumps)
	var woods := sky.duplicate()
	woods["forest"] = true
	woods["running"] = false
	var piled := Prod.stand({"at": 1_000, "fuel": 4.0, "wood": 0.0, "parts": 0.0, "scrap": 0.0}, 1_000 + 600, woods)
	ok("the woodpile fills in the forest", float(piled["wood"]) > 0.0, piled)
	var cleaned := Rules.clean({
		"uid": "aaaaaaaaaaaaaaaa", "owner": "Pat", "at": [10.0, 4.0, 10.0], "yaw": 0.0,
		"bays": bays, "prod": {"at": 50, "fuel": 9.0, "wood": 3.0, "parts": 2.0, "scrap": 6.0},
	})
	ok("production goes through the shared rules", cleaned.get("prod") is Dictionary and float(cleaned["prod"]["fuel"]) == 9.0, cleaned.get("prod"))
	ok("prod is something the clan may ask", "prod" in Rules.ASKS)
	var desk := FileAccess.get_file_as_string("res://scripts/coop/shared_desk.gd")
	ok("the dedicated server forwards production asks", desk.contains("\"branch\", \"prod\""), desk.contains("prod"))
	ok("and it returns wood taken from a clan pile", desk.contains("\"food\", \"wood\""))
	var kept := Prod.clean({"at": 1_000, "fuel": 0.0, "wood": 8.0, "parts": 3.0, "scrap": 12.0}, bays)
	ok("an empty generator tank does not wipe wood, parts or scrap", float(kept["wood"]) == 8.0 and float(kept["parts"]) == 3.0 and float(kept["scrap"]) == 12.0, kept)
	var room := Prod.feed_scrap({"scrap": 88.0, "at": 1_000}, 12.0)
	ok("a nearly full bench takes only what fits", room == 2.0, room)


func _surface_spot() -> Vector3:
	var guesses: Array[Vector3] = [
		Places.stand([&"camp", 48.0, 36.0]),
		Places.stand([&"main_street", 70.0, 55.0]),
		Vector3(90.0, Places.height_at(90.0, 70.0), 70.0),
	]
	for spot in guesses:
		if bool(bases.valid_surface(spot)["ok"]):
			return spot
	return guesses[0]


func _check_live() -> void:
	var spot := _surface_spot()
	p.player.global_position = p._open_ground(spot)
	await ticks(6)
	ok("planting a core works", bases.plant_core(spot), bases.last_error)
	ok("a planted core surveys its ground", bases.perks() is Dictionary)
	bases._set_station("generator", 6, 1)
	ok("a new generator has starter fuel", float(bases.prod.get("fuel", 0.0)) > 0.0, bases.prod)
	ok("the generator runs on that fuel", bases.powered())
	bases.prod["fuel"] = 0.0
	bases.prod["wood"] = 0.0
	bases.prod["at"] = Prod.now()
	var sky: Dictionary = Prod.sky_of(bases, 22.0)
	sky["desert"] = false
	sky["station"] = false
	ok("without fuel, sun or pumps it does not run", not Prod.can_run(bases.prod, sky), sky)
	bases.prod = Prod.fresh()
	Prod.pour(bases.prod, Prod.CAN, 1)
	ok("a fuel can fills the tank", float(bases.prod["fuel"]) > Prod.STARTER, bases.prod)
	ok("the status panel can open", bases.status_ui != null)
	bases.status_ui.open(bases)
	await get_tree().process_frame
	ok("the status panel is open", bases.status_ui.is_open())
	bases.status_ui.close()
	ok("and it closes", not bases.status_ui.is_open())
	bases.save_state()
	var saved := Save.read()
	ok("production is saved with the base", saved.get("prod") is Dictionary, saved.get("prod"))
