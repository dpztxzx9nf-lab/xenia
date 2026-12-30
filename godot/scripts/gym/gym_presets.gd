extends RefCounted
## Sets of slider changes under one name, kept on this computer: everything that is tuned in the
## motion gym, together. Loading one puts all of it back the way it was when it was saved.

const Feel := preload("res://scripts/gym/feel_values.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const SAVED := "user://gym_presets.json"
const WORD := "preset"  # What one is called on the screen.
const LEFT_OVER := "Before the last load"  # Changes that were in no preset when another was loaded.
const LONGEST := 28

static var all: Dictionary[String, Dictionary] = {}  # By name, in the order they were made: {id: number}
static var active := ""  # The one that was saved or loaded last.


static func fetch() -> void:
	all.clear()
	active = ""
	if not FileAccess.file_exists(SAVED):
		return
	var said: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVED))
	if not said is Dictionary or not said.get("presets") is Array:
		return
	for each: Variant in said["presets"]:
		if not each is Dictionary or not each.get("tuned") is Dictionary:
			continue
		var name := tidy(String(each.get("name", "")))
		if name == "":
			continue
		var tuned := {}
		for id: String in each["tuned"]:
			var number: Variant = each["tuned"][id]
			if number is float and is_finite(number):
				tuned[id] = number
		all[name] = tuned
	var last := String(said.get("active", ""))
	active = last if all.has(last) else ""


static func tidy(name: String) -> String:
	return name.strip_edges().left(LONGEST).strip_edges()


## The name that a new one gets if nobody types one, so that a controller can save as well.
static func free_name() -> String:
	var which := 1
	while all.has("%s %d" % [WORD.capitalize(), which]):
		which += 1
	return "%s %d" % [WORD.capitalize(), which]


## Everything that is changed now, under this name. One that has the name already is written over.
static func keep(name: String) -> bool:
	name = tidy(name)
	if name == "" or Feel.count() == 0:
		return false
	all[name] = Feel.changes()
	active = name
	return _put()


## False if there is no such preset.
static func load_up(name: String) -> bool:
	if not all.has(name):
		return false
	_keep_left_over(name)
	Feel.put_changes(all[name])
	active = name
	_put()
	return true


## Back to the real game's feel, with nothing changed.
static func clear() -> void:
	_keep_left_over("")
	Feel.reset_all()
	active = ""
	_put()


static func drop(name: String) -> void:
	all.erase(name)
	if active == name:
		active = ""
	_put()


## Whether what is tuned now is just what this one holds.
static func is_on(name: String) -> bool:
	return all.has(name) and Feel.same(all[name])


static func _keep_left_over(next: String) -> void:
	if next == LEFT_OVER or Feel.count() == 0 or all.keys().any(is_on):
		return
	all.erase(LEFT_OVER)  # So that it is the last in the list.
	all[LEFT_OVER] = Feel.changes()


static func _put() -> bool:
	var rows := []
	for name: String in all:
		rows.append({"name": name, "tuned": all[name]})
	Feel.save()
	return QuietSave.put(SAVED, JSON.stringify({"active": active, "presets": rows}, "\t", true, true))
