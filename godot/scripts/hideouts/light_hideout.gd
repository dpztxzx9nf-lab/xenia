extends "res://scripts/hideouts/hideout_room.gd"
## The foot of the lighthouse on the headland. Its door takes a bar from the inside, and the keeper
## chained that bar to the wall with a lock of four letters, so that nobody would shut them out. The
## word is what they still fly from the pole outside: four signal flags, read from the top. What each
## flag stands for is on a card in the keeper's cottage, for whoever does not know them by heart.
##
## The room is built by PoiKitHarbor. This node lies in the middle of its floor.

const Harbor := preload("res://scripts/world_gen/poi/poi_kit_harbor.gd")
const Flags := preload("res://scripts/hideouts/signal_flags.gd")

## No letter twice in any of them: a keeper has only one flag of each.
const WORDS: Array[String] = ["KELP", "TIDE", "BUOY", "MAST", "FOAM", "DECK", "WAKE", "LINE", "SALT", "SAND", "CREW", "HELM", "BOAT", "DOCK", "WIND", "SHIP", "GALE", "ROPE", "CRAB", "FISH"]
const NOTE_TURN := 24.0  # Round the wall from the door, in degrees.
const BAR_AT := Vector3(-1.72, 0.06, 2.72)  # Its foot, where it leans.
const LOCK := Vector3(-1.66, 1.05, 2.62)
const BRACKETS := Vector3(0, 1.2, 4.72)  # Across the door.
const BED := AABB(Vector3(-0.42, 0.1, -0.95), Vector3(0.84, 0.5, 1.9))
const BED_AT := Vector3(-2.3, 0.06, -0.7)
const CHEST := AABB(Vector3(-0.58, 0, -0.3), Vector3(1.16, 0.6, 0.6))
const CHEST_AT := Vector3(1.75, 0.06, -2.05)
const CARD := Vector3(-1.55, 1.55, 3.92)  # In the cottage, on the wall beside its door.
const CARD_SIZE := Vector2(0.62, 0.46)
const FLAG := Vector2(1.5, 1.05)
const TOP_FLAG := 8.55  # Over the foot of the pole.

var free := false  # The bar is off its chain, and stays so.
var barred := false

var _bar: Node3D
var _chain: Node3D
var _hoist: Array[Node3D] = []
var _clock := 0.0


func setup(hideouts: Node3D, i: int, kept: Dictionary) -> void:
	super(hideouts, i, kept)
	free = kept.get("open", false) == true


func word() -> String:
	return WORDS[posmod(luck("signal"), WORDS.size())]


## A place on the headland, in the room's own space.
func _from_pad(at: Vector3) -> Vector3:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(Harbor.HEADLIGHT_YAW)), Vector3(Harbor.HEADLIGHT.x, Harbor.HEADLIGHT_TOP, Harbor.HEADLIGHT.y)).affine_inverse() * at


func _turned(degrees: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(degrees - Harbor.HEADLIGHT_YAW))


func card() -> Transform3D:
	return Transform3D(_turned(Harbor.KEEPER.z), _from_pad(Vector3(Harbor.KEEPER.x, 0.1, Harbor.KEEPER.y) + Basis(Vector3.UP, deg_to_rad(Harbor.KEEPER.z)) * CARD))


func note() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(NOTE_TURN)), Harbor._round(Harbor.ROOM - 0.1, NOTE_TURN, 1.55))


func _ready() -> void:
	_paper(Vector3.ZERO).transform = note()
	_piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0, 0.008), Vector3(CARD_SIZE.x + 0.06, CARD_SIZE.y + 0.06, 0.012), Color("6a4a2e"))
		kit.box(Vector3.ZERO, Vector3(CARD_SIZE.x, CARD_SIZE.y, 0.006), Color("e8dfc6")), Vector3.ZERO).transform = card()
	for k in 26:
		var small := _cloth(char(65 + k), Vector2(0.06, 0.042), SEEN_FROM * 0.4)
		small.transform = card() * Transform3D(Basis(Vector3.UP, PI), Vector3(0.265 - k % 7 * 0.08, 0.19 - k / 7 * 0.1, -0.005)).scaled_local(Vector3(1, 1, 0.05))
	_bar = _piece(func(kit: Kit) -> void:
		kit.box(Vector3.ZERO, Vector3(1.72, 0.14, 0.08), Color("8a5a34"))
		for x: float in [-0.7, 0.7]:
			kit.box(Vector3(x, 0, 0), Vector3(0.08, 0.15, 0.09), Color("5d666e")), Vector3.ZERO)
	_piece(func(kit: Kit) -> void:
		for x: float in [-0.76, 0.76]:
			kit.box(Vector3(x, 0, 0.0), Vector3(0.07, 0.2, 0.03), Color("454c52"))
			kit.box(Vector3(x, -0.1, -0.06), Vector3(0.07, 0.03, 0.15), Color("454c52"))
			kit.box(Vector3(x, -0.03, -0.13), Vector3(0.07, 0.14, 0.02), Color("454c52")), BRACKETS - Vector3(0, 0, 1.28))
	_chain = _piece(func(kit: Kit) -> void:
		for k in 9:
			var turn := TAU * k / 9.0
			kit.box(Vector3(cos(turn) * 0.13, 0.03 * sin(turn), sin(turn) * 0.1), Vector3(0.05, 0.03, 0.03), Color("8a939c"))
		kit.box(Vector3(0.0, -0.07, -0.13), Vector3(0.15, 0.09, 0.05), Color("4d6a78")), LOCK)
	_lay_bar()
	for k in 4:
		var flag := _cloth(word()[k], FLAG, 170.0)
		flag.position = _from_pad(Vector3(Harbor.SIGNALS.x, _foot_of_pole() + TOP_FLAG - k * (FLAG.y + 0.14), Harbor.SIGNALS.y))
		_hoist.append(flag)
	_sway()


func _foot_of_pole() -> float:
	var pad: Dictionary = Places.field().poi(&"lighthouse")
	return Places.field().height_at(pad["x"] + Harbor.SIGNALS.x, pad["z"] + Harbor.SIGNALS.y) - pad["height"]


func _cloth(letter: String, size: Vector2, seen: float) -> MeshInstance3D:
	var flag := MeshInstance3D.new()
	flag.mesh = Flags.cloth(letter, size.x, size.y)
	flag.material_override = Kit.painted()
	flag.visibility_range_end = seen
	add_child(flag)
	return flag


func _process(delta: float) -> void:
	super(delta)
	_clock += delta
	if _hideouts.near(_hoist[0].global_position, 170.0):
		_sway()


func _sway() -> void:
	for k in _hoist.size():
		_hoist[k].basis = _turned(205.0 + sin(_clock * 1.3 + k * 0.7) * 7.0 + sin(_clock * 2.9 + k) * 2.5) * Basis(Vector3.BACK, sin(_clock * 1.7 + k * 1.1) * 0.03)


func _lay_bar() -> void:
	_chain.visible = not free
	_bar.transform = Transform3D(Basis.IDENTITY, BRACKETS - Vector3(0, 0, 1.34)) if barred else Transform3D(Basis(Vector3.UP, deg_to_rad(-32.0)) * Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.BACK, PI * 0.5), BAR_AT + Vector3(0, 0.86, 0))


func fast() -> bool:
	return barred


func _on_forced() -> void:
	barred = false
	_lay_bar()
	_hideouts.sound("gate_slide", to_global(BRACKETS))


func weigh(look: RefCounted) -> void:
	look.area("note", global_transform * note(), AABB(Vector3(-0.16, -0.2, -0.04), Vector3(0.32, 0.4, 0.06)), look.REACH)
	look.area("card", global_transform * card(), AABB(Vector3(-CARD_SIZE.x * 0.5, -CARD_SIZE.y * 0.5, -0.04), Vector3(CARD_SIZE.x, CARD_SIZE.y, 0.06)), look.REACH)
	look.area("bed", global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(15.0)), BED_AT), BED, look.REACH)
	look.area("chest", global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(-40.0)), CHEST_AT), CHEST, look.REACH)
	if not barred:
		look.area("bar", global_transform * _bar.transform, AABB(Vector3(-0.86, -0.12, -0.1), Vector3(1.72, 0.24, 0.2)), look.REACH)
	elif shut_inside():
		look.area("bar", global_transform * _bar.transform, AABB(Vector3(-0.6, -0.1, -0.06), Vector3(1.2, 0.2, 0.12)), look.REACH)


func offer(what: String) -> Dictionary:
	match what:
		"note":
			return {"line": "Read Note"}
		"card":
			return {"line": "Read Flag Card"}
		"bar":
			if barred:
				return {"line": "Lift the Bar"}
			if not free:
				return {"line": "Try the Letter Lock"}
			var why := why_open()
			return {"no": true, "line": why} if why != "" else {"line": "Bar the Door", "hold": true}
		"bed":
			var why := why_awake("Bar the door before you sleep")
			return {"no": true, "line": why} if why != "" else {"line": "Sleep", "hold": true}
		"chest":
			if not _hideouts.mine(index):
				return {"no": true, "line": "Bar the door before you settle in"}
			return {"line": "Open Hideout Stash"}
	return {}


func use(what: String) -> void:
	match what:
		"note":
			_hideouts.panel.show_note("To whoever finds the light out", PackedStringArray([
				"I sawed the stair off. Nothing comes down it now.",
				"The door holds with the bar across. I chained the",
				"bar up so nobody could shut me out of here.",
				"The lock takes a word of four letters. I still fly",
				"it from the pole outside, top flag first.",
				"Can't read flags? The card is in my cottage, on the",
				"wall by the door.     M. Brandt, keeper",
			]))
		"card":
			_hideouts.panel.show_flags("SIGNAL FLAGS")
		"bar":
			if barred:
				barred = false
			elif not free:
				if not _hideouts.panel.spelled.is_connected(_on_spelled):
					_hideouts.panel.spelled.connect(_on_spelled)
					_hideouts.panel.closed.connect(func() -> void: _hideouts.panel.spelled.disconnect(_on_spelled), CONNECT_ONE_SHOT)
				_hideouts.panel.show_word()
				return
			elif why_open() == "":
				barred = true
				_hideouts.claim(index)
			_lay_bar()
			_hideouts.sound("gate_slide", to_global(_bar.position))
		"bed":
			_hideouts.sleep(index)
		"chest":
			_hideouts.sound("rummage", to_global(CHEST_AT))
			_hideouts.open_stash(index)


func _on_spelled(said: String) -> void:
	if said != word():
		return
	_hideouts.panel.close()
	free = true
	_kept["open"] = true
	_hideouts.save()
	_lay_bar()
	_hideouts.sound("clink", to_global(LOCK))
	_hideouts.hud.toast("The bar is free", _hideouts.UiKit.GOOD)
