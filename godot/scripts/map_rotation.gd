extends RefCounted
## Local map catalog. One selection per family for rematches; no network protocol changes.
const TEAM_MODES: Array[String]=["team_deathmatch","domination","hardpoint","kill_confirmed","search_destroy","capture_flag"]
const DUEL_MODES: Array[String]=["solo_arena","gun_game"]
const SURVIVAL_MODES: Array[String]=["zombies","last_stand","extraction"]
const TITLES := {
	"team_deathmatch":"Team Deathmatch","domination":"Domination","hardpoint":"Hardpoint",
	"kill_confirmed":"Kill Confirmed","search_destroy":"Search & Destroy","capture_flag":"Capture the Flag",
	"solo_arena":"Solo Arena","gun_game":"Gun Game","zombies":"Zombie Rounds","last_stand":"Last Stand","extraction":"Extraction"
}
const MAPS := {
	"team":[
		{"id":"crossover","title":"Crossover Station","description":"Motorway flyover above an underpass."},
		{"id":"harbor","title":"Harbor Exchange","description":"Foggy container canyons by a freighter."},
		{"id":"courtyard","title":"Sunken Courtyard","description":"Palace arcades around a sunken garden."},
		{"id":"metro","title":"Metro Exchange","description":"Last train at the platform, vault above."},
		{"id":"foundry","title":"Foundry Works","description":"Molten iron splits a night casting hall."},
		{"id":"terminal","title":"Departure Terminal","description":"Airliner at the gate, lounge overhead."},
		{"id":"canals","title":"Canal Quarter","description":"Violet dusk over bridges and a bell tower."}
	],
	"duel":[
		{"id":"arena","title":"Arena 01","description":"Sunny turf bowl under a bronze sphere."},
		{"id":"courier_yard","title":"Courier Yard","description":"Snowy sorting yard around a spiral chute."},
		{"id":"skybridge","title":"Skybridge","description":"Glass bridge above the clouds, clear sightlines."},
		{"id":"arcade","title":"Arcade","description":"Neon hall built like a giant pinball table."}
	],
	"survival":[
		{"id":"depot","title":"Depot","description":"Brick rail shed under sodium lamps and a glass roof."},
		{"id":"substation","title":"Substation","description":"Storm-lit yard circling a giant transformer."},
		{"id":"drydock","title":"Drydock","description":"A trawler propped up in a drained moonlit dock."}
	]
}
static var pending_mode: String="team_deathmatch"
static var _selection: Dictionary={"team":"crossover","duel":"arena","survival":"depot"}

static func family_for(mode:String)->String:
	if mode in TEAM_MODES:
		return "team"
	if mode in DUEL_MODES:
		return "duel"
	if mode in SURVIVAL_MODES:
		return "survival"
	return ""

static func maps_for(family:String)->Array:
	return MAPS.get(family,[])

static func selected(family:String)->String:
	var entries:=maps_for(family)
	for info in entries:
		if String(info.id)==String(_selection.get(family,"")):
			return String(info.id)
	return String(entries[0].id) if not entries.is_empty() else ""

static func map_title(id:String)->String:
	for f in MAPS:
		for info in maps_for(f):
			if String(info.id)==id:
				return String(info.title)
	return id.capitalize()

static func map_description(id:String)->String:
	for f in MAPS:
		for info in maps_for(f):
			if String(info.id)==id:
				return String(info.description)
	return ""

static func title_for(mode:String)->String:
	return String(TITLES.get(mode,mode.capitalize()))

static func preview_path(id:String)->String:
	return "res://mockup_assets/map_thumbnails/"+id+".webp"

static func choose(id:String)->void:
	var family:=family_for(pending_mode)
	var entries:=maps_for(family)
	if entries.is_empty():
		return
	if id=="random":
		var options: Array[String]=[]
		for info in entries:
			if String(info.id)!=selected(family):
				options.append(String(info.id))
		id=options.pick_random() if not options.is_empty() else selected(family)
	for info in entries:
		if String(info.id)==id:
			_selection[family]=id
			return

static func launch(tree:SceneTree)->void:
	var mode:=pending_mode
	if mode in TEAM_MODES:
		Boot.range_mode=mode
		tree.change_scene_to_file("res://scenes/team_match.tscn")
	elif mode=="zombies":
		Net.leave()
		tree.change_scene_to_file("res://scenes/private_match.tscn")
	elif mode in DUEL_MODES or mode in ["last_stand","extraction"]:
		tree.change_scene_to_file("res://scenes/"+mode+".tscn")

static func back(tree:SceneTree)->void:
	if pending_mode=="zombies":
		Boot.local_zombie_menu_pending=true
		tree.change_scene_to_file("res://scenes/lobby.tscn")
	else:
		tree.change_scene_to_file("res://scenes/range_select.tscn")
