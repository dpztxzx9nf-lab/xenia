extends RefCounted
## Timed Challenge courses: medal times, personal bests and the split times behind the pace readout.
## Bests stay in the files each mode already used, so earlier records carry over.

const MEDALS := ["GOLD", "SILVER", "BRONZE"]
const LOCAL_BESTS := "user://local_game_bests.cfg"
const PARKOUR_BESTS := "user://parkour_rush.cfg"
## Medal times are in milliseconds, with every penalty included. "splits" counts the timed points of a full run.
const COURSES := {
	"steel": {"title": "STEEL CLEAR", "medals": [6000, 9000, 14000], "splits": 8, "next": "runshot"},
	"runshot": {"title": "SHOOT & SPRINT", "medals": [12000, 16000, 24000], "splits": 11, "next": "parkour_rush"},
	"parkour_rush": {"title": "PARKOUR RUSH", "medals": [8500, 12000, 18000], "splits": 3, "next": "steel"},
	"sprint": {"title": "CHECKPOINT SPRINT", "medals": [7500, 9500, 14000], "splits": 6, "next": "steel"},
}


static func clock(msec: int) -> String:
	var whole := maxi(0, msec)
	if whole >= 60000:
		return "%d:%02d.%03d" % [whole / 60000, whole / 1000 % 60, whole % 1000]
	return "%02d.%03d" % [whole / 1000, whole % 1000]


static func gap(msec: int) -> String:
	return "%s%.2f" % ["-" if msec < 0 else "+", absi(msec) / 1000.0]


## 0 is gold, 1 silver, 2 bronze and 3 no medal.
static func medal(course: String, msec: int) -> int:
	var times: Array = COURSES[course]["medals"]
	for i in times.size():
		if msec <= int(times[i]):
			return i
	return times.size()


## The personal best in milliseconds, or 0 before the first finish.
static func best(course: String) -> int:
	var data := _open(course)
	var exact := _whole(data.get_value("best_msec", course, 0))
	var older := _older(course, data)
	return mini(exact, older) if exact > 0 and older > 0 else maxi(exact, older)


## Times at each timed point of the personal best. Empty for a record made before splits were kept.
static func splits(course: String) -> PackedInt32Array:
	var data := _open(course)
	var kept: Variant = data.get_value("splits_msec", course, PackedInt32Array())
	if not kept is PackedInt32Array or kept.size() != int(COURSES[course]["splits"]):
		return PackedInt32Array()
	return kept if kept[-1] == best(course) else PackedInt32Array()


## Keeps a finished run if it is the fastest yet, and says whether it was.
static func save(course: String, msec: int, run: PackedInt32Array) -> bool:
	var previous := best(course)
	if msec <= 0 or (previous > 0 and msec >= previous):
		return false
	var data := _open(course)
	data.set_value("best_msec", course, msec)
	data.set_value("splits_msec", course, run)
	if course == "parkour_rush":
		data.set_value("parkour_rush", "best_seconds", msec / 1000.0)
	else:
		# Rounded up, so the coarser copy never looks faster than the real run.
		data.set_value("best_centiseconds", course, ceili(msec / 10.0))
	if data.save(_path(course)) != OK:
		push_warning("Could not save the personal best")
	return true


## How far a run is ahead of (negative) or behind the personal best, as {"known", "msec"}.
## It holds the last split, then counts up once the next one is overdue.
static func pace(now: int, run: PackedInt32Array, record: PackedInt32Array, record_time: int) -> Dictionary:
	if record.is_empty():
		return {"known": record_time > 0 and now > record_time, "msec": now - record_time}
	var done := mini(run.size(), record.size())
	var held := run[done - 1] - record[done - 1] if done > 0 else 0
	var late := now - record[done] if done < record.size() else held
	return {"known": done > 0 or late > 0, "msec": maxi(held, late)}


static func _path(course: String) -> String:
	return PARKOUR_BESTS if course == "parkour_rush" else LOCAL_BESTS


static func _open(course: String) -> ConfigFile:
	var data := ConfigFile.new()
	data.load(_path(course))
	return data


static func _older(course: String, data: ConfigFile) -> int:
	if course != "parkour_rush":
		return _whole(data.get_value("best_centiseconds", course, 0)) * 10
	var seconds: Variant = data.get_value("parkour_rush", "best_seconds", 0.0)
	return _whole(seconds * 1000.0) if seconds is float or seconds is int else 0


static func _whole(value: Variant) -> int:
	return maxi(0, roundi(value)) if (value is int or value is float) and is_finite(value) else 0
