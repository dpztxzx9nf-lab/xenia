extends Node3D
## The hideouts: one room at each of the bigger places where somebody can hold out for a night. They
## are nobody's until a player has found out how to make the room safe, and then they are that player's
## for good, each player for themselves. In a hideout they sleep, wake up again after they went down,
## and keep a few guns. It is no base: there is nothing to build and nothing to lose.
##
## How a room is made safe comes from the place itself, so each kind has a script of its own, such as
## lookout_hideout.gd. The doors are the world's own, see no_fake_props.gd, so everybody sees them
## alike. The rest is each player's own.

const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/hideouts/hideout_sites.gd")
const Save := preload("res://scripts/hideouts/hideout_save.gd")
const Closeup := preload("res://scripts/hideouts/hideout_panel.gd")
const Lockers := preload("res://scripts/world_gen/poi_stash_locker.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Box := preload("res://scripts/audio/sound_box.gd")

const KINDS := {
	&"lookout": preload("res://scripts/hideouts/lookout_hideout.gd"),
	&"vault": preload("res://scripts/hideouts/vault_hideout.gd"),
	&"tower": preload("res://scripts/hideouts/tower_hideout.gd"),
	&"light": preload("res://scripts/hideouts/light_hideout.gd"),
}
const GUNS := 4  # What the stash of one holds.
const HOLD := 0.9
const QUIET := 7.0  # Metres round the room without infected, or nobody can sleep.
const NIGHTFALL := 1.1  # Seconds until the eyes are shut,
const ASLEEP := 1.6
const WAKING := 1.3
const RESTS := 200.0  # Health, so all of it.

signal changed  # Which ones are this player's.
signal slept(i: int)

var hud: LootHud
var panel: Closeup
var stash: Lockers
var rooms: Array[Node3D] = []  # One for each site, as it is numbered there.
var stash_at := "user://xenia_hideout_%s.json"
var who := ""

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _kept: Dictionary = {}
var _held := -1.0
var _held_on := ""
var _sleeping := -1
var _slept_for := 0.0
var _had := 0.0
var _healed := false
var _lids: CanvasLayer
var _dark: ColorRect
var _voice: AudioStreamPlayer3D


func setup(host: Node, zone: Node3D, player: CharacterBody3D, owner_of: String) -> void:
	name = "Hideouts"
	_host = host
	_zone = zone
	_player = player
	who = owner_of


func _ready() -> void:
	global_transform = _zone.global_transform
	_kept = Save.read(who)
	hud = LootHud.new()
	add_child(hud)
	panel = Closeup.new()
	panel.setup(_player)
	add_child(panel)
	stash = Lockers.new()
	stash.setup(null, _player)
	stash.name = "HideoutStash"
	stash.owner_name = who
	stash.room = GUNS
	add_child(stash)
	_lids = CanvasLayer.new()
	_lids.layer = 40
	_lids.visible = false
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lids.add_child(_dark)
	add_child(_lids)
	if not WorldSfx.silent:
		_voice = AudioStreamPlayer3D.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.max_distance = 30.0
		_voice.unit_size = 6.0
		add_child(_voice)
	for i in Sites.count():
		var room: Node3D = KINDS[Sites.SITES[i]["kind"]].new()
		room.setup(self, i, _kept.get_or_add(Sites.SITES[i]["id"], {}))
		room.transform = Sites.frame_of(i)
		add_child(room)
		rooms.append(room)
	changed.emit()


# Whose they are

func mine(i: int) -> bool:
	return i >= 0 and i < Sites.count() and _kept.get(Sites.SITES[i]["id"], {}).get("mine", false) == true


func held() -> int:
	return range(Sites.count()).filter(mine).size()


## The room is safe now, and that is all it takes.
func claim(i: int) -> void:
	if mine(i):
		return
	var row := Sites.SITES[i]
	_kept[row["id"]]["mine"] = true
	save()
	changed.emit()
	News.over(StringName("hideout_%s" % row["id"]), "The %s is your hideout" % row["name"], "Sleep here, wake up here, and keep up to %d guns" % GUNS, "", true)


func save() -> void:
	Save.write(who, _kept)


## As the maps and the compass want them: see world_map.gd and minimap.gd.
func markers() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in Sites.count():
		var row := Sites.SITES[i]
		var at := Sites.frame_of(i).origin
		var own := mine(i)
		found.append({
			"at": Vector2(at.x, at.z), "name": row["name"], "claimed": own, "power": own, "tag": "HIDEOUT",
			"tint": UiKit.AMBER if own else UiKit.MUTED, "status": "Your hideout" if own else "Could be made safe to sleep in",
		})
	return found


## Where this player could wake up, nearest first, for tunnel_vaults.gd.
func beds() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in Sites.count():
		if mine(i):
			found.append({"kind": "hideout", "i": i, "name": Sites.SITES[i]["name"]})
	var here := to_local(_player.global_position)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return here.distance_squared_to(Sites.frame_of(a["i"]).origin) < here.distance_squared_to(Sites.frame_of(b["i"]).origin))
	return found


# What a room asks

## The world's own door that hangs there, or null while the place is not built.
func door_of(i: int) -> Door:
	var at: Vector3 = to_global(Sites.frame_of(i) * (Sites.SITES[i]["door"] as Vector3))
	for door: Door in _host.no_fake.doors:
		if is_instance_valid(door) and door.global_position.distance_squared_to(at) < 0.25:
			return door
	return null


## The living infected in a room, or within so many metres of its walls.
func infected_in(i: int, around := 0.0) -> int:
	var frame := global_transform * Sites.frame_of(i)
	var area: AABB = (Sites.SITES[i]["room"] as AABB).grow(around)
	var many := 0
	for zombie: Node3D in get_tree().get_nodes_in_group(&"zombies"):
		if not zombie.get("dead") and area.has_point(frame.affine_inverse() * zombie.global_position):
			many += 1
	return many


func is_inside(i: int) -> bool:
	return (Sites.SITES[i]["room"] as AABB).has_point((global_transform * Sites.frame_of(i)).affine_inverse() * _player.global_position)


## Whether the player is within so many metres of a place.
func near(at: Vector3, metres: float) -> bool:
	return _player.global_position.distance_squared_to(at) < metres * metres


func open_stash(i: int) -> void:
	stash.open_kept(Sites.SITES[i]["name"], stash_at % Sites.SITES[i]["id"])


func sound(title: String, at: Vector3) -> void:
	if _voice:
		_voice.global_position = at
		_voice.stream = Box.take(title)
		_voice.play()


# The use key

func ui_open() -> bool:
	return panel.is_open() or stash.ui_open() or _sleeping >= 0


func offered() -> String:
	return hud.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if stash.ui_open():
		hud.offer("", "")
		stash.tick(free, key, pressed)
		return
	if panel.is_open():
		if pressed and not Controller.in_hand():
			panel.press()
		hud.offer("", "")
		return
	var room := _room_here() if free and _sleeping < 0 else null
	if room == null:
		_let_go()
		hud.offer("", "")
		return
	var look := Aim.new(_player)
	room.weigh(look)
	var what: Variant = look.take()
	var offer: Dictionary = room.offer(what) if what != null else {}
	if offer.is_empty():
		_let_go()
		hud.offer("", "")
	elif offer.get("no", false):
		_let_go()
		hud.say(offer["line"], UiKit.MUTED, offer.get("more", ""))
	elif offer.get("hold", false):
		hud.offer(key, "Hold to " + String(offer["line"]), LootHud.GOLD, offer.get("more", ""))
		if _hold(pressed, what):
			room.use(what)
	else:
		_let_go()
		hud.offer(key, offer["line"], LootHud.GOLD, offer.get("more", ""))
		if pressed:
			room.use(what)


func _room_here() -> Node3D:
	for room in rooms:
		if room.global_position.distance_to(_player.global_position) < float(Sites.SITES[room.index]["reach"]):
			return room
	return null


func _hold(pressed: bool, what: String) -> bool:
	if pressed:
		_held = 0.0
		_held_on = what
	elif _held >= 0.0:
		if not Input.is_action_pressed("interact") or _held_on != what:
			_let_go()
			return false
		_held += get_process_delta_time()
		if _held >= HOLD:
			_let_go()
			return true
	hud.progress(_held / HOLD if _held > 0.0 else -1.0)
	return false


func _let_go() -> void:
	if _held >= 0.0:
		hud.progress(-1.0)
	_held = -1.0


# Sleep

func sleep(i: int) -> void:
	if _sleeping >= 0:
		return
	_sleeping = i
	_slept_for = 0.0
	_healed = false
	_had = _player.health
	_player.overlay_locked = true
	_lids.visible = true
	hud.offer("", "")


func _process(delta: float) -> void:
	if _sleeping < 0:
		return
	_slept_for += delta
	# A blow wakes anybody.
	if _player.dying or _player.health < _had - 0.5:
		_wake()
		hud.toast("Something woke you", UiKit.BAD)
		return
	_had = _player.health
	var out := _slept_for - NIGHTFALL - ASLEEP
	_dark.color.a = smoothstep(0.0, NIGHTFALL, _slept_for) if out < 0.0 else 1.0 - smoothstep(0.0, WAKING, out)
	if _slept_for > NIGHTFALL + ASLEEP * 0.5 and not _healed:
		_healed = true
		_player.heal(RESTS)
		_host.survival.rested()
		slept.emit(_sleeping)
	if out >= WAKING:
		_wake()
		hud.toast("Rested", UiKit.GOOD)


func _wake() -> void:
	_sleeping = -1
	_dark.color.a = 0.0
	_lids.visible = false
	_player.overlay_locked = false
