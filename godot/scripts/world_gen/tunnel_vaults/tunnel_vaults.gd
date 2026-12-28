extends Node3D
## The tunnel vaults: where everybody enters Xenia, the only fast travel there is, and where
## each player wakes up again. See vault_sites.gd for where they are.
##
## In the shared world the server decides whether somebody may climb, and puts them where they
## asked to wake up, as it also checks how far people can have walked. A server from before the
## vaults never says that it has them, and then every hatch stays sealed and the plaza and the
## map work as they always did. This node lies over the zone.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const View := preload("res://scripts/world_gen/tunnel_vaults/vault_view.gd")
const Hatch := preload("res://scripts/world_gen/tunnel_vaults/vault_hatch.gd")
const CampKit := preload("res://scripts/world_gen/tunnel_vaults/camp_kit.gd")
const Hud := preload("res://scripts/world_gen/tunnel_vaults/vault_hud.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")
const Props := preload("res://scripts/world_gen/tunnel_vaults/vault_props.gd")
const Sounds := preload("res://scripts/world_gen/storm_drains/drain_sounds.gd")
const PropSounds := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")
const LootSounds := preload("res://scripts/world_gen/loot_sounds.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")

const RED := Color("F2776B")
const GREEN := Color("8FD18A")
const REACH := 2.3
const TERMINAL_REACH := 1.7
const SLACK := 2.5  # Someone else's place arrives a little late.
const ANSWER := 2.5  # Seconds the server has to let someone climb.
const FIRE_GAP := 2.5  # A fire this near the camp is the camp's own.
const CAMP_BACK := 5.0
const HIGHEST_CAMP := 40.0  # Over the ground, on somebody's roof.
const LOOK_EVERY := 0.25
const CHOOSE_TIME := 5.0  # Alone on the ground, with more than one place to wake up in.

signal arrived(station: int, down: bool)

var view: View
var hatches: Array[Hatch] = []
var hud: Hud
var props: Props  # The wall switches, the rack, the lockers and the map boards.
var busy := false
## This player's camp in world metres, or infinite.
var camp := Vector3.INF
## The id of the clan base that is this player's main home, or "" for the first one they hold.
var home := ""

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _answer: Dictionary = {}
var _camp_kit: CampKit
var _look_wait := 0.0
var _choices: Array[Dictionary] = []
var _choice := 0
var _was_dying := false
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var vaults := new()
	vaults._host = world
	vaults._zone = zone
	vaults._player = player
	return vaults


## On the dedicated server.
static func serve(server: Node, zone: Node3D) -> Node3D:
	var vaults := new()
	vaults._host = server
	vaults._zone = zone
	vaults._serves = true
	return vaults


## Whether this world has them at all: only an older server does not.
static func are_open() -> bool:
	return not Net.using_dedicated or Net.vaults


func _init() -> void:
	name = "TunnelVaults"


func _ready() -> void:
	global_transform = _zone.global_transform
	view = View.new()
	view.setup(not _serves)
	add_child(view)
	for i in Sites.STATIONS.size():
		var hatch := Hatch.new()
		hatch.setup(i, not _serves)
		add_child(hatch)
		hatches.append(hatch)
	if _serves:
		return
	hud = Hud.new()
	add_child(hud)
	props = Props.new()
	props.setup(view.lights)
	add_child(props)
	props.said.connect(hud.toast)
	props.used.connect(func(cue: String, at: Vector3) -> void: _play(Sites.HUB + at, -6.0, cue))
	view.lights.burst.connect(func(at: Vector3) -> void: _play(Sites.HUB + at, -3.0, "bulb"))
	_furnish()
	Settings.changed.connect(_apply_settings)
	_apply_settings()
	Net.world_event.connect(_on_world_event)
	var forts: Node = _host.forts
	forts.fire_placed.connect(_on_fire_placed)
	forts.fire_packed.connect(_on_fire_packed)
	_host.clan_bases.changed.connect(_mark)
	_host.clan_bases.terminal.homed.connect(_on_homed)
	_host.clan_bases.terminal.main_home = func(i: int) -> bool: return main_home() == i
	if not WorldSfx.silent:
		Sounds.cue("grate")
		for k in 3:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.max_distance = 45.0
			voice.unit_size = 7.0
			add_child(voice)
			_voices.append(voice)
	var kept := Save.read()
	home = String(kept.get("home", ""))
	var before: Variant = kept.get("camp")
	if before is Array and before.size() == 3 and WorldNet.vec3(before).is_finite():
		camp = WorldNet.vec3(before)
	_mark()


func _exit_tree() -> void:
	if not _serves:
		Hatch.clear()
		Props.clear()
		View.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _apply_settings() -> void:
	var calm := bool(Settings.get_value("reduced_flashes"))
	Hatch.hold_steady(calm)
	view.lights.hold_steady(calm)


# The lockers go with all the others. Those ask here whether something of the hub's own suits the
# key better, on top of whoever they asked before.
func _furnish() -> void:
	var no_fake: Node3D = _host.no_fake
	if no_fake == null:
		return
	props.furnish(no_fake)
	var before: Callable = no_fake.rival
	no_fake.rival = func(at: Vector3, ahead: Vector3) -> float:
		var other := float(before.call(at, ahead)) if before.is_valid() else INF
		var spot: Vector3 = _zone.to_local(at)
		return minf(other, float(props.best(spot - Sites.HUB, ahead)[1])) if Sites.inside(spot) else other


func _process(delta: float) -> void:
	if _serves:
		return
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var inside := Sites.inside(spot)
	view.present(inside)
	props.visible = inside
	props.mind(spot - Sites.HUB)
	# bunker_vaults.gd has already set this for the bunkers.
	_zone.atmosphere.bounce = view.lights.brightness() if inside else 0.0
	if inside:
		_zone.atmosphere.shade = 1.0
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_keep_fire(spot)


func inside() -> bool:
	return Sites.inside(_zone.to_local(_player.global_position))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# The key

## Every frame, after everything else that wants the key.
func tick(free: bool, key: String, pressed: bool) -> void:
	if not free or busy:
		hud.offer("", "")
		return
	var spot: Vector3 = _zone.to_local(_player.global_position)
	if not Sites.inside(spot):
		var above := _hatch_near(spot)
		if above < 0:
			hud.offer("", "")
			return
		if not are_open():
			hud.offer(key, "Hatch sealed. This server has no tunnels yet", RED)
			return
		hud.offer(key, "Open Hatch: Down to the Vault Hub", Sites.tint_of(above))
		if pressed:
			hud.offer("", "")
			use(above, true)
		return
	var here := spot - Sites.HUB
	if _tick_props(here, key, pressed):
		return
	for z in Sites.TERMINALS:
		if _flat(here, Vector3(0, 0, z)) < TERMINAL_REACH:
			hud.offer(key, "Transit Map: Pick a Station", Pins.VAULT)
			if pressed:
				hud.offer("", "")
				_host._set_map_open(true)
			return
	for i in Sites.STATIONS.size():
		if _flat(Sites.ladder_of(i), spot) < REACH:
			hud.offer(key, "Open Hatch: Up to %s" % Sites.STATIONS[i]["name"], Sites.tint_of(i))
			if pressed:
				hud.offer("", "")
				use(i, false)
			return
	hud.offer("", "")


# True if the key is for something on the walls.
func _tick_props(here: Vector3, key: String, pressed: bool) -> bool:
	var row: Dictionary = props.best(here, Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD)[0]
	if row.is_empty():
		return false
	var words := props.words_for(row, _player)
	hud.offer(key, words[0], words[1], words[2])
	if pressed:
		hud.offer("", "")
		if row.has("board"):
			_host._set_map_open(true)
		elif row.has("circuit"):
			props.flip(row)
		else:
			props.take(row, _player)
	return true


func offered() -> String:
	return hud.offered() if hud else ""


func _hatch_near(spot: Vector3) -> int:
	for i in hatches.size():
		if _flat(hatches[i].position, spot) < 6.0 and _flat(Sites.doorstep_of(i), spot) < REACH and absf(hatches[i].position.y - spot.y) < 2.5:
			return i
	return -1


# Climbing

## The map asks for a station. That works from the tunnels alone.
func travel(way: String) -> void:
	var i := Sites.by_way(way)
	if i < 0 or busy:
		return
	if not inside():
		hud.toast("Fast travel runs through the tunnels. Find a vault hatch", Pins.VAULT)
		return
	if Boot.map_open:
		_host._set_map_open(false)
	use(i, false)


## Go down through a hatch or up to one. Ends once the player stands at the other end.
func use(i: int, down: bool) -> void:
	if i < 0 or busy or _player.dying or _player.traversal != null or _host._riding():
		return
	if _host._carrying():
		hud.toast("Set the crate down first", RED)
		return
	busy = true
	if down:
		hatches[i].swing()
		_play(hatches[i].position + Vector3.UP * 1.2, -2.0)
	else:
		view.swing(i)
		_play(Sites.ladder_of(i) + Vector3.UP * 1.2, -2.0)
	# Long enough to see it open.
	await get_tree().create_timer(View.SWING * 0.8).timeout
	await hud.cover(true)
	if Net.using_dedicated:
		_answer = {}
		Net.send({"op": "ow_vault", "i": i, "down": down})
		var asked := Time.get_ticks_msec()
		while _answer.is_empty() and Time.get_ticks_msec() - asked < ANSWER * 1000.0:
			await get_tree().process_frame
		if _answer.is_empty() or _player.dying or _player.in_match:
			hud.toast("The hatch will not move", RED)
			hud.cover(false)
			busy = false
			return
	if not _player.dying and not _player.in_match:
		if down:
			_stand(Sites.landing_of(i), -Sites.gate_of(i).basis.z)
			view.swing(i)
		else:
			_stand(Sites.exit_of(i), Sites.look_of(i))
			hatches[i].swing()
		_play(_zone.to_local(_player.global_position) + Vector3.UP, -7.0)
		hud.toast("Vault Hub  ·  %s gate" % Sites.STATIONS[i]["name"] if down else String(Sites.STATIONS[i]["name"]), Sites.tint_of(i))
		arrived.emit(i, down)
	hud.cover(false)
	busy = false


# As every long jump in open_world.gd: the ground first, then whoever stands on it.
func _stand(spot: Vector3, look: Vector3) -> void:
	_player.global_position = _host._open_ground(spot)
	_player.velocity = Vector3.ZERO
	face(atan2(-look.x, -look.z))
	_host._snap_footing()
	_player.force_update_transform()
	_player.reset_physics_interpolation()
	if _player.camera_rig:
		_player.camera_rig.reset_physics_interpolation()


func face(yaw: float) -> void:
	_player.rotation.y = yaw
	_player.look_yaw = yaw
	if _player.camera_rig:
		_player.camera_rig.yaw = yaw


# The camp

## Every campfire a player lights is their camp from then on.
func _on_fire_placed(at: Vector3) -> void:
	var spot: Vector3 = _zone.to_local(at)
	if _zone.is_underground(spot):
		hud.toast("No camp down here. Light a fire under the open sky", RED)
		return
	camp = spot
	_keep()
	hud.toast("Camp set. You can wake up here", GREEN)


func _on_fire_packed(at: Vector3) -> void:
	if camp.is_finite() and _flat(_zone.to_local(at), camp) < 0.6:
		camp = Vector3.INF
		_keep()
		hud.toast("Camp packed up", GREEN)


# The fire of a camp from an earlier day is lit again by whoever comes back to it.
func _keep_fire(spot: Vector3) -> void:
	if not camp.is_finite() or _player.dying or _flat(spot, camp) > CAMP_BACK or absf(spot.y - camp.y) > 3.0:
		return
	if _host.forts.has_own_fire(_zone.to_global(camp), FIRE_GAP):
		return
	_host.forts.relight(_zone.to_global(camp))


func _keep() -> void:
	Save.write(camp, home)
	_mark()


# What the compass and the world show of the camp and the homes.
func _mark() -> void:
	if camp.is_finite():
		if _camp_kit == null:
			_camp_kit = CampKit.new()
			add_child(_camp_kit)
		_camp_kit.position = camp
	elif _camp_kit:
		_camp_kit.queue_free()
		_camp_kit = null
	var compass: Node = _host.field_hud
	if compass == null:
		return
	compass.camp_at = Vector2(camp.x, camp.z) if camp.is_finite() else Vector2.INF
	var main := main_home()
	compass.home_at = _host.clan_bases.markers()[main]["at"] if main >= 0 else Vector2.INF
	if are_open() and compass.hatches.is_empty():
		for i in Sites.STATIONS.size():
			var at := hatches[i].position
			compass.hatches.append(Vector2(at.x, at.z))


# Homes, and waking up again

func _on_homed(i: int) -> void:
	home = String(_host.clan_bases.bases[i]["id"])
	_keep()
	hud.toast("%s is your main home now" % _host.clan_bases.bases[i]["name"], GREEN)


## The base this player wakes up in, or -1.
func main_home() -> int:
	var bases: Node = _host.clan_bases
	var first := -1
	for i: int in bases.base_count():
		if bases.is_mine(i):
			if String(bases.bases[i]["id"]) == home:
				return i
			if first < 0:
				first = i
	return first


## Everywhere this player could wake up, best first: {kind, i, name}, and `at` for a bunk.
func choices() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not are_open():
		return found
	var bases: Node = _host.clan_bases
	var own: Variant = _host.get("player_bases")
	if is_instance_valid(own):
		found.append_array(own.bunks())
	var main := main_home()
	if main >= 0:
		found.append({"kind": "base", "i": main, "name": bases.bases[main]["name"]})
	if camp.is_finite():
		found.append({"kind": "camp", "i": 0, "name": "Your Camp"})
	for i: int in bases.base_count():
		if i != main and bases.is_mine(i):
			found.append({"kind": "base", "i": i, "name": bases.bases[i]["name"]})
	found.append({"kind": "hub", "i": 0, "name": "Vault Hub"})
	return found


## Every frame that the player lies on the ground. Left and right go through the choices.
func tick_down(dying: bool) -> void:
	if not dying:
		_was_dying = false
		_choices.clear()
		return
	var before := _choice
	if not _was_dying:
		_was_dying = true
		_choices = choices()
		_choice = 0
		before = -1
	if _choices.size() > 1 and not Boot.map_open and not _player.chat_controls_locked:
		if Input.is_action_just_pressed("move_right"):
			_choice = (_choice + 1) % _choices.size()
		elif Input.is_action_just_pressed("move_left"):
			_choice = posmod(_choice - 1, _choices.size())
	if before != _choice and Net.using_dedicated and not _choices.is_empty():
		_tell(_choices[_choice])


## The words for the prompt: where to, and how to change it.
func choice_words() -> String:
	if _choices.is_empty():
		return "RETURN TO CAMP"
	var words := "RESPAWN: %s" % String(_choices[_choice]["name"]).to_upper()
	if _choices.size() > 1:
		words += "    ‹ %s / %s ›" % [_key_of("move_left"), _key_of("move_right")]
	return words


func has_choice() -> bool:
	return _choices.size() > 1


static func _key_of(action: String) -> String:
	if not Input.get_connected_joypads().is_empty():
		return "Left" if action == "move_left" else "Right"
	return Settings.binding_label(action, Settings.values)


func _tell(row: Dictionary) -> void:
	var words := {"op": "ow_home", "kind": row["kind"], "i": row["i"], "of": _choices.size()}
	if row["kind"] == "camp":
		words["p"] = WorldNet.pack_vec3(camp)
	Net.send(words)


## Where this player wakes up now, in world metres.
func wake_spot(slot: int) -> Vector3:
	if not are_open():
		return Places.arrival(slot) + Vector3.UP * 0.05
	var row: Dictionary = _choices[_choice] if _choice < _choices.size() else {}
	if row.is_empty():
		row = choices()[0]
	return _spot_for(String(row["kind"]), int(row["i"]), row.get("at", camp), slot)


static func _spot_for(kind: String, i: int, at: Vector3, slot: int) -> Vector3:
	match kind:
		"base":
			return Sites.yard_of(i, slot)
		"camp":
			# Beside the fire, not in it.
			var beside := at + Vector3(0, 0.05, 1.35)
			var land := Places.height_at(beside.x, beside.z) + 0.05
			# On open ground it is the ground there that counts, on a roof it is the roof.
			return Vector3(beside.x, land if at.y - land < 1.0 else beside.y, beside.z)
		"bunk":
			return at + Vector3.UP * 0.05
	return Sites.arrival(slot)


# In the shared world

## Where somebody belongs who joins or gets up again. Only a game that knows of the tunnels is
## sent there.
static func spawn_for(rec: Dictionary) -> Vector3:
	var slot := int(rec.get("slot", 0))
	if not rec.get("vaults", false):
		return Places.arrival(slot) + Vector3.UP * 0.05
	var wish: Dictionary = rec.get("home", {})
	return _spot_for(String(wish.get("kind", "hub")), int(wish.get("i", 0)), wish.get("at", Vector3.ZERO), slot)


## Somebody asks the server to let them climb, from where it knows them to be.
func handle(rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	var i := _whole(data.get("i"), Sites.STATIONS.size())
	if body == null or i < 0 or typeof(data.get("down")) != TYPE_BOOL or rec.get("downed", false) or _host._rider_seat(int(rec["id"])) >= 0:
		return
	var down: bool = data["down"]
	if not may_climb(i, down, _zone.to_local(body.global_position)):
		return
	body.global_position = _zone.to_global(Sites.landing_of(i) if down else Sites.exit_of(i))
	rec["last_pose"] = body.global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS
	_host._link.send_to(rec["peer"], {"op": "ow_vault", "i": i, "down": down}, true)


## Down at the hatch itself. Up from anywhere in the tunnels, as the terminals and the map work
## for the whole network.
static func may_climb(i: int, down: bool, spot: Vector3) -> bool:
	if not down:
		return Sites.inside(spot)
	var from := Sites.doorstep_of(i)
	return _flat(from, spot) <= REACH + SLACK and absf(from.y - spot.y) < 3.5


## Where somebody wants to wake up. The bases and the camps are kept by each player's own game,
## so all there is to check is that it is a place to stand.
func handle_home(rec: Dictionary, data: Dictionary) -> void:
	var choosing := _whole(data.get("of"), 16) > 1
	if choosing and not rec.get("choosing", false) and rec.get("downed", false):
		# The first word of it comes after the count was cut short.
		rec["down_left"] = maxf(float(rec.get("down_left", 0.0)), CHOOSE_TIME)
	rec["choosing"] = choosing
	match data.get("kind"):
		"hub":
			rec["home"] = {}
		"base":
			var i := _whole(data.get("i"), Sites.Bases.SITES.size())
			if i >= 0:
				rec["home"] = {"kind": "base", "i": i}
		"bunk":
			# In a base of their own, or one whose owner lets them in. It may be gone by the time
			# they get up, and then it is still a place to stand.
			var at: Vector3 = _host.shared.bunk_for(rec, _whole(data.get("i"), 1 << 30))
			if at.is_finite():
				rec["home"] = {"kind": "bunk", "at": at}
		"camp":
			var sent: Variant = data.get("p")
			if not sent is Array or sent.size() != 3 or not sent.all(func(part: Variant) -> bool: return typeof(part) in [TYPE_INT, TYPE_FLOAT] and is_finite(part)):
				return
			var at := WorldNet.vec3(sent)
			if maxf(absf(at.x), absf(at.z)) > WorldField.CORE:
				return
			var land := Places.height_at(at.x, at.z)
			at.y = clampf(at.y, land, land + HIGHEST_CAMP)
			rec["home"] = {"kind": "camp", "at": at}


static func _whole(asked: Variant, below: int) -> int:
	if typeof(asked) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(asked) or asked < 0 or asked >= below:
		return -1
	return int(asked)


func _on_world_event(data: Dictionary) -> void:
	if Net.using_dedicated and data.get("op") == "ow_vault":
		_answer = data


# For the maps

## Every hatch: {at: world x and z, name, tint}.
func map_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if are_open():
		for i in hatches.size():
			rows.append({"at": Vector2(hatches[i].position.x, hatches[i].position.z), "name": Sites.STATIONS[i]["name"], "tint": Pins.VAULT})
	return rows


func _play(place: Vector3, level: float, cue := "grate") -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.position = place
	voice.volume_db = level
	voice.pitch_scale = randf_range(0.95, 1.05)
	match cue:
		"grate":
			voice.stream = Sounds.cue(cue)
			voice.pitch_scale = randf_range(0.7, 0.8)  # Heavier than a street grate.
		"weapon":
			voice.stream = LootSounds.cue(cue)
		_:
			voice.stream = PropSounds.cue(cue)
	voice.play()
