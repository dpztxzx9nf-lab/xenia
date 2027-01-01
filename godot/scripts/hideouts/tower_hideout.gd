extends "res://scripts/hideouts/hideout_room.gd"
## The cab of the control tower at Red Mesa Airfield, with one door and nineteen metres of stairs
## before it. Whoever worked there last locked the key away: every hangar has a tin on its bench, and
## each is locked with the number of a flight. The board of the day's flights still lies in the cab.
## It says which plane was the last one due out that never left, from which hangar, and its number.
## The key turns from the inside.
##
## The cab is built by PoiKitMesa and PoiHangars. This node lies in the middle of its floor.

const Mesa := preload("res://scripts/world_gen/poi/poi_kit_mesa.gd")

const NOTE := Vector3(0.1, 0.775, -2.13)
const BOARD := AABB(Vector3(2.08, 0.86, -0.27), Vector3(0.74, 0.12, 1.54))
const LOCK := Vector3(1.04, 1.32, -0.06)  # On the leaf, from its hinge.
const BED := AABB(Vector3(-0.38, 0.0, -0.98), Vector3(0.76, 0.3, 1.96))
const BED_AT := Vector3(-1.84, 0, 1.84)
const STASH := AABB(Vector3(-0.55, 0.0, -0.26), Vector3(1.1, 0.95, 0.52))
const STASH_AT := Vector3(1.9, 0, 1.9)
const TIN := Vector3(11.1, 1.06, -4.6)  # In each hangar, from its middle.

var has_key := false  # Kept, once it is found.
var locked := false
## The day's flights: [number, hangar from 1, due, left], the last as it is written on the strip.
var flights: Array[Array] = []

var _answer := 0
var _trying := 0
var _key: Node3D


func setup(hideouts: Node3D, i: int, kept: Dictionary) -> void:
	super(hideouts, i, kept)
	has_key = kept.get("open", false) == true
	_plan_day()


func _plan_day() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = luck("tower")
	var hangars: Array[int] = [1, 2, 3]
	for k in [2, 1]:
		var j := dice.randi_range(0, k)
		var was := hangars[k]
		hangars[k] = hangars[j]
		hangars[j] = was
	# In the order in which they were due: two left, one of the others never did, one was called off.
	var from: Array[int] = [dice.randi_range(1, 3), hangars[0], dice.randi_range(1, 3), hangars[1], hangars[2]]
	var due := 6 * 60 + dice.randi_range(0, 50)
	for k in 5:
		var number := 100 + k * 150 + dice.randi_range(4, 145)
		var left := "" if k in [1, 3] else "called off" if k == 4 else _clock(due + dice.randi_range(1, 19))
		flights.append([number, from[k], _clock(due), left])
		due += dice.randi_range(35, 95)
	# Their numbers say nothing about when they were due.
	var numbers: Array = flights.map(func(row: Array) -> int: return row[0])
	for k in range(4, 0, -1):
		var j := dice.randi_range(0, k)
		var was: int = numbers[k]
		numbers[k] = numbers[j]
		numbers[j] = was
	for k in 5:
		flights[k][0] = numbers[k]
	_answer = flights[3][0]
	flights.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])


static func _clock(minutes: int) -> String:
	return "%02d:%02d" % [minutes / 60, minutes % 60]


func _ready() -> void:
	_paper(NOTE).rotation = Vector3(PI * 0.5, 0.12, 0)
	for k in 3:
		_piece(func(kit: Kit) -> void:
			var paint: Color = [Color("2f8f8c"), Color("a8382e"), Color("d9a531")][k]
			kit.box(Vector3(0, 0, 0), Vector3(0.24, 0.12, 0.36), paint)
			kit.box(Vector3(0, 0.075, 0), Vector3(0.26, 0.03, 0.38), paint.darkened(0.2))
			kit.box(Vector3(-0.135, 0.0, 0), Vector3(0.03, 0.06, 0.06), Color("b8924a"))
			for side: float in [-0.02, 0.02]:
				kit.tube(Vector3(-0.135, 0.03, side), Vector3(-0.135, 0.07, side), 0.006, Color("9aa3ab"))
			kit.box(Vector3(-0.122, -0.01, 0.12), Vector3(0.006, 0.05, 0.08), Color("e8dfc6")), tin(k))
	_key = _piece(func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0, 0), Vector3(0, 0, -0.05), 0.006, Color("c9a24c"), 8)
		kit.box(Vector3(0, 0, -0.06), Vector3(0.035, 0.05, 0.006), Color("c9a24c"))
		kit.box(Vector3(0, -0.07, -0.062), Vector3(0.05, 0.08, 0.004), Color("a8382e")), Vector3.ZERO)
	_key.visible = false


## Where the tin of a hangar stands, 0 to 2.
func tin(k: int) -> Vector3:
	return Vector3(Mesa.HANGAR_X[k] - Mesa.ATC.x, 0.06 - Mesa.ATC_DECK, Mesa.HANGAR_Z - Mesa.ATC.y) + TIN


func fast() -> bool:
	return locked


func _on_forced() -> void:
	locked = false
	_key.visible = false
	_hideouts.sound("latch", to_global(Vector3(0, 1.2, 3.1)))


func _on_leaf(at: Vector3) -> Vector3:
	return door()._hinges[0].global_transform * at


func weigh(look: RefCounted) -> void:
	for k in 3:
		look.place("tin%d" % k, global_transform * tin(k), 0.22)
	look.place("note", global_transform * NOTE, 0.2)
	look.area("board", global_transform, BOARD, look.REACH)
	look.area("bed", global_transform * Transform3D(Basis(Vector3.UP, PI * 0.25), BED_AT), BED, look.REACH)
	look.area("stash", global_transform * Transform3D(Basis(Vector3.UP, PI * 0.25), STASH_AT), STASH, look.REACH)
	if shut_inside():
		look.place("lock", _on_leaf(LOCK), 0.2)


func offer(what: String) -> Dictionary:
	match what:
		"note":
			return {"line": "Read Note"}
		"board":
			return {"line": "Read Flight Board"}
		"tin0", "tin1", "tin2":
			return {"no": true, "line": "The tin is empty now"} if has_key else {"line": "Try the Padlock"}
		"lock":
			if locked:
				return {"line": "Unlock the Door"}
			if not has_key:
				return {"no": true, "line": "It takes a key"}
			var why := why_open()
			return {"no": true, "line": why} if why != "" else {"line": "Lock the Door", "hold": true}
		"bed":
			var why := why_awake("Lock the door before you sleep")
			return {"no": true, "line": why} if why != "" else {"line": "Sleep", "hold": true}
		"stash":
			if not _hideouts.mine(index):
				return {"no": true, "line": "Lock the door before you settle in"}
			return {"line": "Open Hideout Stash"}
	return {}


func use(what: String) -> void:
	match what:
		"note":
			_hideouts.panel.show_note("If you made it up here", PackedStringArray([
				"One door, one stair, and you see them from",
				"a mile off. I never slept better than in here.",
				"I left the key with the last plane due out that",
				"never left. It is in the tin on her hangar's bench.",
				"Every tin there has a padlock, and the lock is",
				"always the flight number. It is all on the board.",
				"Lock it from the inside.     J. Whitlock, tower",
			]))
		"board":
			_hideouts.panel.show_board("DEPARTURES", flights)
		"tin0", "tin1", "tin2":
			if has_key:
				return
			_trying = int(what.right(1)) + 1
			if not _hideouts.panel.tried.is_connected(_on_tried):
				_hideouts.panel.tried.connect(_on_tried)
				_hideouts.panel.closed.connect(func() -> void: _hideouts.panel.tried.disconnect(_on_tried), CONNECT_ONE_SHOT)
			_hideouts.panel.show_dial()
		"lock":
			if locked:
				locked = false
				_hideouts.sound("latch", _on_leaf(LOCK))
			elif has_key and why_open() == "":
				locked = true
				_key.global_transform = door()._hinges[0].global_transform * Transform3D(Basis.IDENTITY, LOCK)
				_hideouts.sound("latch", _on_leaf(LOCK))
				_hideouts.claim(index)
			_key.visible = locked
		"bed":
			_hideouts.sleep(index)
		"stash":
			_hideouts.sound("rummage", to_global(STASH_AT + Vector3(0, 0.6, 0)))
			_hideouts.open_stash(index)


func _on_tried(said: int) -> void:
	if not flights.any(func(row: Array) -> bool: return row[0] == said and row[1] == _trying):
		return
	_hideouts.panel.close()
	_hideouts.sound("can", to_global(tin(_trying - 1)))
	if said != _answer:
		_hideouts.hud.toast("Nothing in it but a photograph", _hideouts.UiKit.AMBER)
		return
	has_key = true
	_kept["open"] = true
	_hideouts.save()
	_hideouts.hud.toast("Got the tower key", _hideouts.UiKit.GOOD)
