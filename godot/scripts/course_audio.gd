extends Node
## Voices a timed challenge: the count, each gate or plate, a fall, and how the run ended. WorldSfx adds
## one to the course being played. It only reads the course's own numbers, so no course needs to know of it.

## Medal times, once the courses have them.
const RECORDS := "res://scripts/challenge_records.gd"

var _course: Node
var _parkour := false
var _name := ""
var _lit := 0
var _progress := 0
var _falls := 0
var _running := false
var _over := false
var _best := 0  # In milliseconds, or 0 before the first finish.


func _ready() -> void:
	_course = get_parent()
	_parkour = "_checkpoint" in _course
	if not _parkour and not _course.get("_is_challenge"):
		queue_free()
		return
	_name = "parkour_rush" if _parkour else String(_course.get("_mode"))
	if not _parkour:
		var data := ConfigFile.new()
		data.load(_course.BEST_FILE)
		_best = int(data.get_value("best_centiseconds", _name, 0)) * 10


func _process(_delta: float) -> void:
	var over: bool = _course.get("_done") if _parkour else _course.get("_results").visible
	if over:
		if not _over:
			_over = true
			_running = false
			WorldSfx.play_course(_ending())
		return
	var left: float = _course.get("_count_in")
	if left > 0.0:
		_over = false
		_running = false
		var whole: Variant = _course.get("_count_length")
		var lit := 4 - ceili(left) if whole == null else 1 + int((float(whole) - left) / float(whole) * 3.0)
		if lit > _lit:
			WorldSfx.play_course("course_count")
		_lit = lit
		return
	if not _running:
		_running = true
		_over = false
		_lit = 0
		_progress = _reached()
		_falls = _fallen()
		WorldSfx.play_course("course_go")
		return
	if _fallen() > _falls:
		WorldSfx.play_course("course_fault")
	elif _reached() > _progress:
		WorldSfx.play_course(_pace())
	_falls = _fallen()
	_progress = _reached()


func _fallen() -> int:
	return int(_course.get("_falls")) if _parkour else 0


func _reached() -> int:
	if _parkour:
		return int(_course.get("_checkpoint"))
	if _name in ["flick", "track"]:
		return 0  # Every shot there is a hit already, with a sound of its own.
	var route: Variant = _course.get("_route")
	return int(_course.get("_hits")) + (int(route.reached) if route else 0)


## A gate sounds brighter ahead of the best run and lower behind it, where the course keeps splits.
func _pace() -> String:
	var run: Variant = _course.get("_splits")
	var best: Variant = _course.get("_record_splits")
	if run == null or best == null or run.is_empty() or best.size() < run.size():
		return "course_gate"
	return "course_ahead" if run[-1] <= best[run.size() - 1] else "course_behind"


func _ending() -> String:
	if _name in ["flick", "track"]:
		return "course_finish"
	if not _parkour and float(_course.get("_elapsed")) >= float(_course.COURSE_LIMIT):
		return "course_expired"
	if ResourceLoader.exists(RECORDS):
		var records: GDScript = load(RECORDS)
		return ["medal_gold", "medal_silver", "medal_bronze", "course_finish"][clampi(records.medal(_name, _time()), 0, 3)]
	var fastest: bool = _course.get("_new_best") if _parkour else _best <= 0 or _time() < _best
	return "medal_gold" if fastest else "course_finish"


func _time() -> int:
	if _course.has_method("_score"):
		return _course.call("_score")
	if _parkour:
		return roundi(float(_course.get("_time")) * 1000.0)
	var misses := maxi(0, int(_course.get("_shots")) - int(_course.get("_hits"))) if _name != "sprint" else 0
	return roundi(float(_course.get("_elapsed")) * 100.0) * 10 + 1000 * misses
