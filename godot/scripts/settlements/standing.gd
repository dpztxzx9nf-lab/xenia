extends RefCounted
## What people of the open world think of this player, and what they remember of them. Anybody who
## keeps count has a name here: a settlement, or a trader. It is each player's own, kept on their disk
## per signed-in name.
##
##   Standing.did(&"ranch", &"stood", 12.0)        # remembered, and worth so much
##   Standing.of(&"ranch")                          # -100 to 100
##   Standing.level(&"ranch") >= Standing.Level.KNOWN
##   Standing.deeds(&"ranch")                       # [[deed, when], ...], the latest last

enum Level { SHUT, STRANGER, KNOWN, TRUSTED, FAMILY }

const QuietSave := preload("res://scripts/quiet_save.gd")
const Wallet := preload("res://scripts/world_gen/wallet_save.gd")
const PATH := "user://xenia_standing.json"
const FROM: Array[float] = [-100.0, -20.0, 15.0, 40.0, 75.0]  # Where each level begins.
const FORGIVES := 360.0  # Seconds of real time in which a grudge fades by one.
const REMEMBERED := 12

static var path := PATH
static var _book: Dictionary = {}
static var _whose := "-"


static func of(who: StringName) -> float:
	var row := _row(who)
	var trust := float(row["trust"])
	if trust < 0.0:
		trust = minf(0.0, trust + maxf(0.0, _now() - float(row["since"])) / FORGIVES)
	return trust


static func level(who: StringName) -> Level:
	return level_of(of(who))


static func level_of(trust: float) -> Level:
	for i in range(FROM.size() - 1, 0, -1):
		if trust >= FROM[i]:
			return i as Level
	return Level.SHUT


## Returns the level they are at now.
static func did(who: StringName, deed: StringName, worth: float) -> Level:
	var row := _row(who)
	row["trust"] = clampf(of(who) + worth, -100.0, 100.0)
	row["since"] = _now()
	row["deeds"] = ((row["deeds"] as Array) + [[String(deed), int(_now())]]).slice(-REMEMBERED)
	_keep()
	return level(who)


static func deeds(who: StringName) -> Array:
	return _row(who)["deeds"]


## Something that is only ever true once, such as having met.
static func flag(who: StringName, what: String) -> bool:
	return what in (_row(who)["flags"] as Array)


static func set_flag(who: StringName, what: String) -> void:
	if not flag(who, what):
		(_row(who)["flags"] as Array).append(what)
		_keep()


## What they have sent with this player, see parcels.gd: when it left, or 0, and when there may be more.
static func errand(who: StringName) -> Dictionary:
	return _row(who).get("errand", {"sent": 0.0, "next": 0.0})


static func set_errand(who: StringName, sent: float, next: float) -> void:
	_row(who)["errand"] = {"sent": sent, "next": next}
	_keep()


static func _now() -> float:
	return Time.get_unix_time_from_system()


static func _row(who: StringName) -> Dictionary:
	if _whose != Wallet.owner_key():
		_load()
	var key := String(who)
	if not _book.has(key):
		_book[key] = {"trust": 0.0, "since": _now(), "deeds": [], "flags": []}
	return _book[key]


# On disk

## A run without a screen is a test or a server, so it leaves the real file alone.
static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


## Not `reload`, which every script has already.
static func read_again() -> void:
	_whose = "-"


static func _load() -> void:
	_whose = Wallet.owner_key()
	_book = {}
	var mine: Variant = _all().get(_whose)
	if mine is not Dictionary:
		return
	for key: Variant in mine:
		var row: Variant = mine[key]
		if key is String and row is Dictionary and _number(row.get("trust")) and _number(row.get("since")):
			_book[key] = {"trust": clampf(row["trust"], -100.0, 100.0), "since": minf(row["since"], _now()), "deeds": _list(row.get("deeds")).filter(_is_deed), "flags": _list(row.get("flags")).filter(func(each: Variant) -> bool: return each is String)}
			var errand: Variant = row.get("errand")
			if errand is Dictionary and _number(errand.get("sent")) and _number(errand.get("next")):
				_book[key]["errand"] = {"sent": clampf(errand["sent"], 0.0, _now()), "next": clampf(errand["next"], 0.0, _now() + 86400.0)}


static func _keep() -> void:
	if not allowed():
		return
	var all := _all()
	all[_whose] = _book
	QuietSave.put(path, JSON.stringify(all, "\t"))


static func _all() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or parser.data is not Dictionary:
		return {}
	return parser.data


static func _number(told: Variant) -> bool:
	return typeof(told) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(told))


static func _list(told: Variant) -> Array:
	return told if told is Array else []


static func _is_deed(told: Variant) -> bool:
	return told is Array and told.size() == 2 and told[0] is String and _number(told[1])
