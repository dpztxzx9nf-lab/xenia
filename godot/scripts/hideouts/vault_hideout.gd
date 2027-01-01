extends "res://scripts/hideouts/hideout_room.gd"
## The vault of the bank in Kelp Bay City. Its door still swings, but the bolts only go home once the
## combination is set, and no one person at the bank ever knew all of that. The manager had the first
## number and the head teller the second, and both wrote theirs down at their desks. The third is the
## year over the door. A guard who held out in there says so in a note. Then the dial on the door is
## turned to them, the door pulled to, and the wheel on the inside throws the bolts.
##
## The room is built by PoiKitCity.bank() and city_rooms.gd. This node lies in the middle of the
## building, and the vault is at its back, behind z = -7.

const NOTE := Vector3(2.7, 1.5, -7.365)
const MANAGER := Vector3(-9.95, 0.775, -8.4)
const TELLER := Vector3(9.3, 0.775, -8.0)
const DIAL := Vector3(1.1, 1.68, 0.24)  # On the leaf, from its hinge.
const WHEEL := Vector3(1.1, 1.09, -0.3)
const DRAWER := AABB(Vector3(4.05, 0.02, -10.4), Vector3(0.95, 0.62, 1.4))
const COT := AABB(Vector3(-4.75, 0.2, -10.7), Vector3(0.8, 0.4, 1.95))
const YEAR := 38
const OFF_BY := 1

var opened := false  # The combination is set, and stays so.
var bolted := false

var _bolts: Node3D


func setup(hideouts: Node3D, i: int, kept: Dictionary) -> void:
	super(hideouts, i, kept)
	opened = kept.get("open", false) == true


func _ready() -> void:
	_paper(NOTE)
	_paper(MANAGER, Vector2(0.15, 0.11)).rotation = Vector3(PI * 0.5, 0.3, 0)
	_paper(TELLER, Vector2(0.15, 0.11)).rotation = Vector3(PI * 0.5, -0.25, 0)
	_bolts = _piece(func(kit: Kit) -> void:
		for part: float in [0.2, 0.4, 0.6, 0.8]:
			for side: float in [-1.0, 1.0]:
				kit.tube(Vector3(side * 0.9, 2.47 * part, 0), Vector3(side * 1.22, 2.47 * part, 0), 0.036, Color("c4ccd3"), 10), Vector3(0, 0.015, -7.0))
	_bolts.visible = false


func combination() -> Array[int]:
	var first := 12 + posmod(luck("manager"), 76)
	var second := 12 + posmod(luck("teller"), 76)
	if absi(first - second) < 8:
		second = 12 + posmod(second - 12 + 30, 76)
	return [first, second, YEAR]


func fast() -> bool:
	return bolted


func _on_forced() -> void:
	bolted = false
	_bolts.visible = false
	_hideouts.sound("gate_slide", to_global(Vector3(0, 1.2, -7.0)))


## A place on the leaf, wherever that has swung to.
func _on_leaf(at: Vector3) -> Vector3:
	return door()._hinges[0].global_transform * at


func weigh(look: RefCounted) -> void:
	look.area("note", global_transform * Transform3D(Basis.IDENTITY, NOTE), AABB(Vector3(-0.16, -0.2, -0.04), Vector3(0.32, 0.4, 0.06)), look.REACH)
	look.place("manager", global_transform * MANAGER, 0.17)
	look.place("teller", global_transform * TELLER, 0.17)
	look.area("cot", global_transform, COT, look.REACH)
	look.area("drawer", global_transform, DRAWER, look.REACH)
	var hung := door()
	if hung == null or hung.state == Door.State.BROKEN:
		return
	if not opened:
		look.place("dial", _on_leaf(DIAL), 0.19)
	if shut_inside():
		look.place("wheel", _on_leaf(WHEEL), 0.36)


func offer(what: String) -> Dictionary:
	match what:
		"note":
			return {"line": "Read Note"}
		"manager", "teller":
			return {"line": "Read Card"}
		"dial":
			return {"line": "Turn the Dial"}
		"wheel":
			if bolted:
				return {"line": "Draw the Bolts Back"}
			if not opened:
				return {"no": true, "line": "The bolts are locked", "more": "The dial outside has to be set first"}
			var why := why_open()
			return {"no": true, "line": why} if why != "" else {"line": "Throw the Bolts", "hold": true}
		"cot":
			var why := why_awake("Throw the bolts before you sleep")
			return {"no": true, "line": why} if why != "" else {"line": "Sleep", "hold": true}
		"drawer":
			if not _hideouts.mine(index):
				return {"no": true, "line": "Make the vault safe before you settle in"}
			return {"line": "Open Hideout Stash"}
	return {}


func use(what: String) -> void:
	var set_to := combination()
	match what:
		"note":
			_hideouts.panel.show_note("Day 9 in the vault", PackedStringArray([
				"Nothing gets through this door with the bolts out.",
				"But they only go home once the dial is set, and the",
				"bank never let one person know all three numbers.",
				"The first was the manager's. The second was the",
				"head teller's. Both kept a card at their desks, one",
				"on each side of the vault. The last is the year over",
				"the door, just the end of it.",
				"Then shut it and spin the wheel in here.     T. Osei",
			]))
		"manager":
			_hideouts.panel.show_note("Manager's half", PackedStringArray(["Start to the right, stop at  %02d" % set_to[0], "Then it is the head teller's turn."]))
		"teller":
			_hideouts.panel.show_note("Head teller's half", PackedStringArray(["After the manager, back to the left, stop at  %02d" % set_to[1], "Then right again, to the last two of the year."]))
		"dial":
			if not _hideouts.panel.dialled.is_connected(_on_dialled):
				_hideouts.panel.dialled.connect(_on_dialled)
				_hideouts.panel.closed.connect(func() -> void: _hideouts.panel.dialled.disconnect(_on_dialled), CONNECT_ONE_SHOT)
			_hideouts.panel.show_safe()
		"wheel":
			if bolted:
				bolted = false
				_hideouts.sound("ratchet", _on_leaf(WHEEL))
			elif opened and why_open() == "":
				bolted = true
				_hideouts.sound("slam", _on_leaf(WHEEL))
				_hideouts.claim(index)
			_bolts.visible = bolted
		"cot":
			_hideouts.sleep(index)
		"drawer":
			_hideouts.sound("rummage", to_global(DRAWER.get_center()))
			_hideouts.open_stash(index)


func _on_dialled(said: Array[int]) -> void:
	var right := combination()
	if said.size() != 3 or not range(3).all(func(k: int) -> bool: return absf(wrapf(said[k] - right[k], -50.0, 50.0)) <= OFF_BY):
		return
	_hideouts.panel.close()
	opened = true
	_kept["open"] = true
	_hideouts.save()
	_hideouts.sound("impact_steel", _on_leaf(DIAL))
	_hideouts.hud.toast("The bolts are free", _hideouts.UiKit.GOOD)
