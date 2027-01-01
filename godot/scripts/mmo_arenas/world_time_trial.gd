extends Node3D
## Two physical courses in the open world: a rooftop-and-yard parkour sprint and a highway and
## dirt rally ring. Running or driving through the start arch starts the clock; the kiosk beside
## it still gives a counted start. world_trial_courses.gd builds what stands here.

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Courses := preload("res://scripts/world_activities/world_trial_courses.gd")

const REACH := 2.6
const RING_REACH := 2.2
const LEAP := 25.0  # Further than this in one frame is a respawn or a waypoint, not a run.
const WATCHED := 150.0
const LOST_AFTER := 8.0
const PAINT_EVERY := 0.2
const COUNT := 3.0
const SAVE := "user://mmo_arena_bests.cfg"

enum Kind { PARKOUR, HIGHWAY }
enum Phase { IDLE, COUNTDOWN, LIVE, DONE }

const COURSES := {
	Kind.PARKOUR: {
		"id": "parkour",
		# The times of the short course that stood here before stay under "id", untouched.
		"record": "parkour_rooftop_loop",
		"title": "ROOFTOP & YARD SPRINT",
		"medals": [32.0, 45.0, 70.0],
		"limit": 180.0,
		"stray": 90.0,
		"pay": [[22, 36], [14, 22], [8, 12], [4, 6]],
	},
	Kind.HIGHWAY: {
		"id": "highway",
		"record": "highway_rally_ring",
		"title": "HIGHWAY & DIRT RALLY",
		"limit": 300.0,
		"stray": 420.0,
		"medals": [40.0, 65.0, 95.0],
		"pay": [[24, 40], [15, 24], [9, 14], [5, 8]],
	},
}

var kind := Kind.PARKOUR
var site := Vector3.ZERO
var yaw := 0.0
var phase := Phase.IDLE
var clock := 0.0
var count_left := 0.0
var next_gate := 0
var splits: PackedFloat32Array = PackedFloat32Array()
var last_time := 0.0
var last_medal := 3
var last_hardware := 0
var last_scrap := 0
var paid := false
var best := 0.0
var require_vehicle := false
var count_seconds := COUNT
## Every checkpoint after the start, in metres from the site: where, which way through, and half
## the width of its arch. A ring to run through has no width.
var gates: Array[Vector3] = []
var ways: Array[Vector3] = []
var halves: Array[float] = []
var start_at := Vector3.ZERO
var start_way := Vector3.FORWARD
var start_half := 3.0
var best_splits: PackedFloat32Array = PackedFloat32Array()
var last_cue := ""
var tint := MeshKit.TEAL
var lit: Array[StandardMaterial3D] = []
var player: Node3D

var _kiosk_at := Vector3.ZERO
var _board: Label3D
var _lamps: Array[MeshInstance3D] = []
var _was := Vector3.INF
var _astray := 0.0
var _paint_wait := 0.0


func setup(which: int, at: Vector3, facing: float, who: Node3D) -> void:
	kind = which
	site = at
	yaw = facing
	player = who
	require_vehicle = which == Kind.HIGHWAY
	name = "WorldTimeTrialParkour" if which == Kind.PARKOUR else "WorldTimeTrialHighway"
	position = at
	rotation.y = facing
	tint = MeshKit.TEAL if which == Kind.PARKOUR else MeshKit.ORANGE
	_load_best()


func _ready() -> void:
	Courses.raise(self)
	MeshKit.kiosk(self, _kiosk_at, tint, "START")
	_paint()


func running() -> bool:
	return phase == Phase.LIVE


func kiosk_at() -> Vector3:
	return _world(_kiosk_at)


func glow_energy() -> float:
	if _lamps.is_empty():
		return MeshKit.GLOW_GATE
	return MeshKit.glow_energy(_lamps[0])


func offer(here: Vector3, key: String) -> Dictionary:
	if not _near(here, kiosk_at()):
		return {}
	if phase == Phase.COUNTDOWN:
		return {"text": "COUNTDOWN  %d" % ceili(count_left), "act": ""}
	if phase == Phase.LIVE:
		return {"text": "%s  %s" % [COURSES[kind]["title"], _clock_text(clock)], "act": ""}
	return {"text": "Start %s" % COURSES[kind]["title"], "act": "start"}


func start() -> bool:
	if phase == Phase.COUNTDOWN or phase == Phase.LIVE:
		return false
	phase = Phase.COUNTDOWN
	count_left = count_seconds
	_clear_run()
	_cue("course_count")
	_paint()
	return true


## The clock runs from here: through the arch, or at the end of the count.
func _go() -> void:
	phase = Phase.LIVE
	_clear_run()
	_cue("course_go")
	_paint()


func _clear_run() -> void:
	clock = 0.0
	next_gate = 0
	splits = PackedFloat32Array()
	last_time = 0.0
	last_medal = 3
	last_hardware = 0
	last_scrap = 0
	paid = false
	_astray = 0.0


func tick(delta: float, here: Vector3, riding: bool) -> void:
	if phase != Phase.LIVE and phase != Phase.COUNTDOWN and here.distance_squared_to(site) > WATCHED * WATCHED:
		_was = Vector3.INF
		return
	var was := _was if _was.is_finite() and _was.distance_to(here) < LEAP else here
	_was = here
	var fit := (riding or not require_vehicle) if kind == Kind.HIGHWAY else not riding
	# On the ring the start is the finish too, once every checkpoint is behind.
	var home := phase == Phase.LIVE and next_gate == gates.size() - 1 and gates[-1].is_equal_approx(start_at)
	if fit and not home and _crossed(start_at, start_way, start_half, was, here):
		_go()
		return
	if phase == Phase.COUNTDOWN:
		var second := ceili(count_left)
		count_left -= delta
		if count_left <= 0.0:
			_go()
		elif ceili(count_left) < second:
			_cue("course_count")
			_paint()
		return
	if phase != Phase.LIVE:
		return
	clock += delta
	if fit and next_gate < gates.size() and _passed(next_gate, was, here):
		_pass_gate()
		return
	_astray = _astray + delta if here.distance_to(_world(gates[next_gate])) > float(COURSES[kind]["stray"]) else 0.0
	if _astray > LOST_AFTER or clock > float(COURSES[kind]["limit"]):
		_give_up()
		return
	_paint_wait -= delta
	if _paint_wait <= 0.0:
		_paint_wait = PAINT_EVERY
		_paint()


func force_gate() -> bool:
	if phase == Phase.COUNTDOWN:
		_go()
	if phase != Phase.LIVE or next_gate >= gates.size():
		return false
	_pass_gate()
	return true


func _pass_gate() -> void:
	splits.append(clock)
	next_gate += 1
	if next_gate >= gates.size():
		_finish()
		return
	if best_splits.size() != gates.size():
		_cue("course_gate")
	else:
		_cue("course_ahead" if clock <= best_splits[next_gate - 1] else "course_behind")
	_paint()


## Wandered off, or far too slow. The arch is there for another go.
func _give_up() -> void:
	phase = Phase.IDLE
	_clear_run()
	_cue("course_expired")
	_paint()


func _cue(cue: String) -> void:
	last_cue = cue
	WorldSfx.play_course(cue)


func medal_name(tier := -1) -> String:
	var rank := last_medal if tier < 0 else tier
	return ["GOLD", "SILVER", "BRONZE", "FINISH"][clampi(rank, 0, 3)]


func _finish() -> void:
	phase = Phase.DONE
	last_time = maxf(clock, 0.001)
	last_medal = _medal(last_time)
	var pay: Array = COURSES[kind]["pay"][last_medal]
	last_hardware = int(pay[0])
	last_scrap = int(pay[1])
	if best <= 0.0 or last_time < best:
		best = last_time
		best_splits = splits.duplicate()
		_save_best()
	_cue(["medal_gold", "medal_silver", "medal_bronze", "course_finish"][last_medal])
	_paint()


func _medal(seconds: float) -> int:
	var times: Array = COURSES[kind]["medals"]
	for i in times.size():
		if seconds <= float(times[i]):
			return i
	return 3


## Letters the board at the finish, and lights the waypoint that is due.
func _paint() -> void:
	Courses.light(self)
	if _board == null:
		return
	var medals: Array = COURSES[kind]["medals"]
	var said := "BEST  --"
	if best > 0.0:
		said = "BEST  %s  %s" % [_clock_text(best), medal_name(_medal(best))]
	var now := "THROUGH THE ARCH TO START"
	match phase:
		Phase.COUNTDOWN:
			now = "READY  %d" % ceili(count_left)
		Phase.LIVE:
			now = "RUN  %.1f   GATE %d/%d" % [clock, mini(next_gate + 1, gates.size()), gates.size()]
		Phase.DONE:
			now = "LAST  %s  %s" % [_clock_text(last_time), medal_name()]
	_board.text = "%s\n%s\n%s\nGOLD %d   SILVER %d   BRONZE %d" % [COURSES[kind]["title"], said, now, medals[0], medals[1], medals[2]]


func board_text() -> String:
	return _board.text if _board else ""


func _clock_text(seconds: float) -> String:
	var whole := maxi(0, int(seconds * 1000.0))
	return "%02d.%03d" % [whole / 1000, whole % 1000]


func _world(local: Vector3) -> Vector3:
	return site + local.rotated(Vector3.UP, yaw)


func _near(here: Vector3, at: Vector3) -> bool:
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.4


## Went through an arch between two frames, the right way round.
func _crossed(at: Vector3, way: Vector3, half: float, from: Vector3, to: Vector3) -> bool:
	var on := way.rotated(Vector3.UP, yaw)
	var middle := _world(at)
	var before := (from - middle).dot(on)
	var after := (to - middle).dot(on)
	if before >= 0.0 or after < 0.0:
		return false
	var through := from.lerp(to, before / (before - after)) - middle
	return absf(through.dot(Vector3(on.z, 0, -on.x))) <= half and through.y > -1.5 and through.y < 4.5


func _passed(gate: int, from: Vector3, to: Vector3) -> bool:
	if halves[gate] > 0.0:
		return _crossed(gates[gate], ways[gate], halves[gate], from, to)
	var middle := _world(gates[gate])
	var near := Geometry3D.get_closest_point_to_segment(middle + Vector3.DOWN * 0.9, from, to)
	return Vector2(near.x - middle.x, near.z - middle.z).length() <= RING_REACH and absf(near.y + 0.9 - middle.y) < 1.9


func _load_best() -> void:
	var data := ConfigFile.new()
	if data.load(SAVE) != OK:
		return
	best = float(data.get_value("best", String(COURSES[kind]["record"]), 0.0))
	var kept: Variant = data.get_value("splits", String(COURSES[kind]["record"]), PackedFloat32Array())
	if kept is PackedFloat32Array:
		best_splits = kept


func _save_best() -> void:
	var data := ConfigFile.new()
	data.load(SAVE)
	data.set_value("best", String(COURSES[kind]["record"]), best)
	data.set_value("splits", String(COURSES[kind]["record"]), best_splits)
	if data.save(SAVE) != OK:
		push_warning("Could not save the course time")
