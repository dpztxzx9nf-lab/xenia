extends RefCounted
## Survival map catalog for private Zombie Rounds. One selection for rematches; no network protocol changes.
const SURVIVAL_MODES: Array[String] = ["zombies"]
const TITLES := {
	"zombies": "Zombie Rounds",
}
const MAPS := {
	"survival": [
		{"id": "depot", "title": "Depot", "description": "Brick rail shed under sodium lamps and a glass roof."},
		{"id": "substation", "title": "Substation", "description": "Storm-lit yard circling a giant transformer."},
		{"id": "drydock", "title": "Drydock", "description": "A trawler propped up in a drained moonlit dock."},
	],
}
static var pending_mode: String = "zombies"
static var _selection: Dictionary = {"survival": "depot"}

static func family_for(mode: String) -> String:
	if mode in SURVIVAL_MODES:
		return "survival"
	return ""

static func maps_for(family: String) -> Array:
	return MAPS.get(family, [])

static func selected(family: String) -> String:
	var entries := maps_for(family)
	for info in entries:
		if String(info.id) == String(_selection.get(family, "")):
			return String(info.id)
	return String(entries[0].id) if not entries.is_empty() else ""

static func map_title(id: String) -> String:
	for f in MAPS:
		for info in maps_for(f):
			if String(info.id) == id:
				return String(info.title)
	return id.capitalize()

static func map_description(id: String) -> String:
	for f in MAPS:
		for info in maps_for(f):
			if String(info.id) == id:
				return String(info.description)
	return ""

static func title_for(mode: String) -> String:
	return String(TITLES.get(mode, mode.capitalize()))

static func choose(id: String) -> void:
	var family := family_for(pending_mode)
	var entries := maps_for(family)
	if entries.is_empty():
		return
	if id == "random":
		var options: Array[String] = []
		for info in entries:
			if String(info.id) != selected(family):
				options.append(String(info.id))
		id = options.pick_random() if not options.is_empty() else selected(family)
	for info in entries:
		if String(info.id) == id:
			_selection[family] = id
			return

static func launch(tree: SceneTree) -> void:
	pending_mode = "zombies"
	Net.leave()
	tree.change_scene_to_file("res://scenes/private_match.tscn")

static func back(tree: SceneTree) -> void:
	tree.change_scene_to_file("res://scenes/lobby.tscn")
