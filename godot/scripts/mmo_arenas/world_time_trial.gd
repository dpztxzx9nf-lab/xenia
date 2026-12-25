extends Node3D
## Two physical start/finish courses in the open world: a rooftop-and-yard parkour sprint
## and a highway/dirt vehicle time trial. Start kiosks run the countdown, splits and medals.

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")

const REACH := 2.6
const GATE := 3.4
const COUNT := 3.0
const SAVE := "user://mmo_arena_bests.cfg"

enum Kind { PARKOUR, HIGHWAY }
enum Phase { IDLE, COUNTDOWN, LIVE, DONE }

const COURSES := {
	Kind.PARKOUR: {
		"id": "parkour",
		"title": "ROOFTOP & YARD SPRINT",
		"medals": [45.0, 70.0, 100.0],
		"pay": [[220, 36], [140, 22], [80, 12], [40, 6]],
	},
	Kind.HIGHWAY: {
		"id": "highway",
		"title": "HIGHWAY & DIRT TRIAL",
		"medals": [40.0, 65.0, 95.0],
		"pay": [[240, 40], [150, 24], [90, 14], [45, 8]],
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
var last_cash := 0
var last_scrap := 0
var paid := false
var best := 0.0
var require_vehicle := false
var count_seconds := COUNT
var gates: Array[Vector3] = []
var player: Node3D

var _kiosk_at := Vector3.ZERO
var _board: Label3D
var _lamps: Array[MeshInstance3D] = []
var _rings: Array[Node3D] = []


func setup(which: int, at: Vector3, facing: float, who: Node3D) -> void:
	kind = which
	site = at
	yaw = facing
	player = who
	require_vehicle = which == Kind.HIGHWAY
	name = "WorldTimeTrialParkour" if which == Kind.PARKOUR else "WorldTimeTrialHighway"
	position = at
	rotation.y = facing
	best = _load_best()


func _ready() -> void:
	_build()
	_paint()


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
	clock = 0.0
	next_gate = 0
	splits = PackedFloat32Array()
	last_time = 0.0
	last_medal = 3
	last_cash = 0
	last_scrap = 0
	paid = false
	_paint()
	return true


func tick(delta: float, here: Vector3, riding: bool) -> void:
	if phase == Phase.COUNTDOWN:
		count_left -= delta
		if count_left <= 0.0:
			phase = Phase.LIVE
			clock = 0.0
		_paint()
		return
	if phase != Phase.LIVE:
		return
	clock += delta
	if require_vehicle and not riding:
		_paint()
		return
	if next_gate < gates.size() and _near_gate(here, _world(gates[next_gate])):
		splits.append(clock)
		next_gate += 1
		if next_gate >= gates.size():
			_finish()
	_paint()


func force_gate() -> bool:
	if phase == Phase.COUNTDOWN:
		phase = Phase.LIVE
		clock = 0.0
		count_left = 0.0
	if phase != Phase.LIVE or next_gate >= gates.size():
		return false
	splits.append(clock)
	next_gate += 1
	if next_gate >= gates.size():
		_finish()
	_paint()
	return true


func medal_name(tier := -1) -> String:
	var rank := last_medal if tier < 0 else tier
	return ["GOLD", "SILVER", "BRONZE", "FINISH"][clampi(rank, 0, 3)]


func _finish() -> void:
	phase = Phase.DONE
	last_time = maxf(clock, 0.001)
	last_medal = _medal(last_time)
	var pay: Array = COURSES[kind]["pay"][last_medal]
	last_cash = int(pay[0])
	last_scrap = int(pay[1])
	if best <= 0.0 or last_time < best:
		best = last_time
		_save_best()
	_paint()


func _medal(seconds: float) -> int:
	var times: Array = COURSES[kind]["medals"]
	for i in times.size():
		if seconds <= float(times[i]):
			return i
	return 3


func _build() -> void:
	_kiosk_at = Vector3(0, 0, 2.4)
	MeshKit.kiosk(self, _kiosk_at, MeshKit.TEAL if kind == Kind.PARKOUR else MeshKit.ORANGE, "START")
	if kind == Kind.PARKOUR:
		_build_parkour()
	else:
		_build_highway()
	_board = MeshKit.label(self, String(COURSES[kind]["title"]), Vector3(0, 3.8, 2.4), 28, MeshKit.CREAM)


func _build_parkour() -> void:
	MeshKit.slab(self, Vector3(0, 0.05, -8.0), Vector3(10.0, 0.1, 22.0), MeshKit.CONCRETE)
	MeshKit.slab(self, Vector3(-3.2, 0.55, -4.0), Vector3(2.4, 1.1, 2.4), MeshKit.CONCRETE_DARK)
	MeshKit.slab(self, Vector3(3.0, 1.15, -8.5), Vector3(2.6, 2.3, 2.6), MeshKit.SAND)
	MeshKit.slab(self, Vector3(0.2, 1.85, -13.2), Vector3(3.2, 0.22, 3.2), MeshKit.STEEL)
	MeshKit.box(self, Vector3(0.2, 2.55, -13.2), Vector3(3.0, 0.12, 0.18), MeshKit.AMBER)
	MeshKit.post(self, Vector3(-2.4, 0, -10.4), 3.4, MeshKit.STEEL_DARK, 0.09)
	MeshKit.post(self, Vector3(2.6, 0, -16.0), 3.6, MeshKit.STEEL_DARK, 0.09)
	var spots: Array[Vector3] = [
		Vector3(0, 1.4, -3.2), Vector3(-2.6, 1.8, -6.4), Vector3(2.4, 2.6, -10.0),
		Vector3(0.2, 2.8, -13.2), Vector3(0, 1.5, -18.4),
	]
	for i in spots.size():
		gates.append(spots[i])
		var tint := MeshKit.GREEN if i == spots.size() - 1 else MeshKit.TEAL
		_rings.append(MeshKit.ring(self, spots[i], tint, 1.25 if i < spots.size() - 1 else 1.55))
		_lamps.append(MeshKit.box(self, spots[i] + Vector3(0, 1.5, 0), Vector3(0.18, 0.18, 0.18), tint, true, MeshKit.GLOW_GATE))
	MeshKit.gate(self, Vector3(0, 0, -18.6), 0.0, MeshKit.GREEN, "FINISH", 3.6, 3.0)


func _build_highway() -> void:
	MeshKit.slab(self, Vector3(0, 0.04, -28.0), Vector3(12.0, 0.08, 64.0), MeshKit.ASPHALT)
	MeshKit.slab(self, Vector3(7.4, 0.03, -40.0), Vector3(6.0, 0.06, 28.0), MeshKit.SAND)
	var spots: Array[Vector3] = [
		Vector3(0, 0, -8.0), Vector3(0, 0, -20.0), Vector3(6.2, 0, -34.0),
		Vector3(6.2, 0, -46.0), Vector3(0, 0, -58.0),
	]
	for i in spots.size():
		gates.append(spots[i])
		var finish := i == spots.size() - 1
		var tint := MeshKit.GREEN if finish else MeshKit.ORANGE
		var title := "FINISH" if finish else "GATE %d" % (i + 1)
		MeshKit.gate(self, spots[i], 0.0, tint, title, 6.4, 4.2)
		_lamps.append(MeshKit.box(self, spots[i] + Vector3(0, 4.5, 0.2), Vector3(0.28, 0.28, 0.1), tint, true, MeshKit.GLOW_GATE))


func _paint() -> void:
	if _board == null:
		return
	match phase:
		Phase.COUNTDOWN:
			_board.text = "COUNTDOWN  %d" % ceili(count_left)
		Phase.LIVE:
			_board.text = "%s   GATE %d/%d" % [_clock_text(clock), mini(next_gate + 1, gates.size()), gates.size()]
		Phase.DONE:
			_board.text = "%s  %s   +$%d  +%d SCRAP" % [medal_name(), _clock_text(last_time), last_cash, last_scrap]
		_:
			var best_text := "NO BEST" if best <= 0.0 else "BEST %s" % _clock_text(best)
			_board.text = "%s   %s" % [COURSES[kind]["title"], best_text]


func _clock_text(seconds: float) -> String:
	var whole := maxi(0, int(seconds * 1000.0))
	return "%02d.%03d" % [whole / 1000, whole % 1000]


func _world(local: Vector3) -> Vector3:
	return site + local.rotated(Vector3.UP, yaw)


func _near(here: Vector3, at: Vector3) -> bool:
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.4


func _near_gate(here: Vector3, at: Vector3) -> bool:
	var reach := GATE if kind == Kind.HIGHWAY else 1.8
	return Vector2(here.x - at.x, here.z - at.z).length() <= reach and absf(here.y - at.y) < 3.8


func _load_best() -> float:
	var data := ConfigFile.new()
	if data.load(SAVE) != OK:
		return 0.0
	return float(data.get_value("best", String(COURSES[kind]["id"]), 0.0))


func _save_best() -> void:
	var data := ConfigFile.new()
	data.load(SAVE)
	data.set_value("best", String(COURSES[kind]["id"]), best)
	data.save(SAVE)
