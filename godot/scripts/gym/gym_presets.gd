extends RefCounted
## Sets of slider changes under one name, kept on this computer: everything that is tuned in the
## motion gym, together. Loading one puts all of it back the way it was when it was saved.

const Feel := preload("res://scripts/gym/feel_values.gd")
const Legacy := preload("res://scripts/gym/legacy_feel.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const SAVED := "user://gym_presets.json"
const WORD := "preset"  # What one is called on the screen.
const LEFT_OVER := "Before the last load"  # Changes that were in no preset when another was loaded.
const LONGEST := 28
const REAL := ""  # The real game, among what is compared.
const UNSAVED := "\n"  # Changes that are in no preset yet. No preset can have this name.

static var all: Dictionary[String, Dictionary] = {}  # By name, in the order they were made: {id: number}
static var active := ""  # The one that was saved or loaded last.
static var only_ticked := false  # Compare what is ticked, or everything.
static var unticked: Array[String] = []  # What is left out of the first.


static func fetch() -> void:
	all.clear()
	active = ""
	only_ticked = false
	unticked.clear()
	var said: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVED)) if FileAccess.file_exists(SAVED) else null
	if not said is Dictionary or not said.get("presets") is Array:
		said = {"presets": []}
	var base := int(said.get("base", 0))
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
		all[name] = Feel.since(tuned, base)
	# What the real game was like before is a preset too, from the first time the gym opens after the change.
	for i in range(base, Legacy.ALL.size()):
		var plain := tidy(Legacy.ALL[i]["name"])
		var name := plain
		var which := 2
		while all.has(name):  # Somebody's own preset is called that.
			name = "%s %d" % [plain.left(LONGEST - 3), which]
			which += 1
		all[name] = Feel.since({}, i)
	var last := String(said.get("active", ""))
	active = last if all.has(last) else ""
	only_ticked = said.get("only_ticked") == true
	var left_out: Variant = said.get("unticked")
	if left_out is Array:
		for name: Variant in left_out:
			if name is String and (name == REAL or all.has(name)):
				unticked.append(name)
	if base < Legacy.ALL.size():
		_put()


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
	Feel.compare(false)
	_keep_left_over("")
	Feel.reset_all()
	active = ""
	_put()


static func drop(name: String) -> void:
	all.erase(name)
	unticked.erase(name)
	if active == name:
		active = ""
	_put()


## Whether what is tuned now is just what this one holds.
static func is_on(name: String) -> bool:
	return all.has(name) and Feel.same(all[name])


# Comparing

## What one press after another goes through: the real game, what is not saved yet, and the presets.
static func stops() -> Array[String]:
	var found: Array[String] = []
	for name: String in [REAL] + all.keys():
		if not only_ticked or name not in unticked:
			found.append(name)
	if _unsaved():
		found.insert(1 if REAL in found else 0, UNSAVED)
	return found


## Which of them is played now.
static func current() -> String:
	if Feel.comparing or Feel.count() == 0 and not is_on(active):
		return REAL
	if is_on(active):
		return active
	for name: String in all:
		if is_on(name):
			return name
	return UNSAVED


## On to the next one. Says which that is.
static func step() -> String:
	var row := stops()
	if row.is_empty():
		return current()
	var next := row[(row.find(current()) + 1) % row.size()]
	if next == REAL:
		Feel.compare(true)
		return next
	Feel.compare(false)
	if next == UNSAVED:
		return next
	if _unsaved():
		# It stays one of those compared, under a name of its own.
		var which := 1
		while all.has("Unsaved %d" % which):
			which += 1
		all["Unsaved %d" % which] = Feel.changes()
	Feel.put_changes(all[next])
	active = next
	_put()
	return next


static func set_only_ticked(on: bool) -> void:
	only_ticked = on
	_put()


static func is_ticked(name: String) -> bool:
	return name not in unticked


static func tick(name: String, on: bool) -> void:
	unticked.erase(name)
	if not on:
		unticked.append(name)
	_put()


static func _unsaved() -> bool:
	return Feel.count() > 0 and not all.keys().any(is_on)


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
	return QuietSave.put(SAVED, JSON.stringify({"base": Legacy.ALL.size(), "active": active, "only_ticked": only_ticked, "unticked": unticked, "presets": rows}, "\t", true, true))
