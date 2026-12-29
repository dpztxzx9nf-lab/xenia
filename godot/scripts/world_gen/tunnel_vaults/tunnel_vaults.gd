extends Node3D
## The Vault Hub: where everybody enters Xenia, and where each player wakes up again. The pods
## that leave from it are tunnel_transit/tunnel_transit.gd's. See vault_sites.gd for where it is.
##
## In the shared world the server puts people where they asked to wake up, as it also checks how
## far they can have walked. A server from before the hub never says that it has one, and then the
## plaza and the map work as they always did. This node lies over the zone.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const View := preload("res://scripts/world_gen/tunnel_vaults/vault_view.gd")
const CampKit := preload("res://scripts/world_gen/tunnel_vaults/camp_kit.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Hud := preload("res://scripts/world_gen/tunnel_vaults/vault_hud.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")
const Props := preload("res://scripts/world_gen/tunnel_vaults/vault_props.gd")
const PropSounds := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")
const LootSounds := preload("res://scripts/world_gen/loot_sounds.gd")

const RED := Color("F2776B")
const GREEN := Color("8FD18A")
const FIRE_GAP := 2.5  # A fire this near the camp is the camp's own.
const CAMP_BACK := 5.0
const HIGHEST_CAMP := 40.0  # Over the ground, on somebody's roof.
const LOOK_EVERY := 0.25
const CHOOSE_TIME := 5.0  # Alone on the ground, with more than one place to wake up in.

var view: View
var hud: Hud
var props: Props  # The wall switches, the rack, the lockers and the map boards.
## This player's camp in world metres, or infinite.
var camp := Vector3.INF
## The id of the clan base that is this player's main home, or "" for the first one they hold.
var home := ""

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _camp_kit: CampKit
var _look_wait := 0.0
var _choices: Array[Dictionary] = []
var _choice := 0
var _was_dying := false
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _money_key := MoneyKey.new()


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
	var forts: Node = _host.forts
	forts.fire_placed.connect(_on_fire_placed)
	forts.fire_packed.connect(_on_fire_packed)
	_host.clan_bases.changed.connect(_mark)
	_host.clan_bases.terminal.homed.connect(_on_homed)
	_host.clan_bases.terminal.main_home = func(i: int) -> bool: return main_home() == i
	if not WorldSfx.silent:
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
		Props.clear()
		View.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _apply_settings() -> void:
	view.lights.hold_steady(bool(Settings.get_value("reduced_flashes")))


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
	if inside and _host.trading:
		view.show_account(Vector2i(_host.trading.banked_cash, _host.trading.banked_scrap))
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
	var spot: Vector3 = _zone.to_local(_player.global_position)
	if not free or not Sites.inside(spot) or not _tick_props(spot - Sites.HUB, key, pressed):
		hud.offer("", "")


# True if the key is for something on the walls.
func _tick_props(here: Vector3, key: String, pressed: bool) -> bool:
	var row: Dictionary = props.best(here, Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD)[0]
	if row.is_empty():
		return false
	if row.has("bank"):
		return _tick_bank(row, key, pressed)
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


func _tick_bank(row: Dictionary, key: String, pressed: bool) -> bool:
	var purse: Variant = _host.trading
	if purse == null:
		return false
	props.account = Vector2i(purse.banked_cash, purse.banked_scrap)
	props.carried = Vector2i(purse.cash, purse.scrap)
	var words := props.words_for(row, _player)
	hud.offer(key, words[0], words[1], words[2])
	match _money_key.tick(pressed, get_process_delta_time()):
		&"tap":
			if props.carried != Vector2i.ZERO:
				hud.toast("%s is in the bank now, and always safe" % MoneyKey.words(purse.bank_all()), Props.LIT)
				_play(Sites.HUB + Sites.BANK, -6.0, "switch")
		&"out":
			var some := _money_key.portion()
			if purse.take_from_bank(some.x, some.y) != Vector2i.ZERO:
				_play(Sites.HUB + Sites.BANK, -14.0, "switch")
	hud.progress(_money_key.part())
	return true


func offered() -> String:
	return hud.offered() if hud else ""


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
			var at: Vector3 = _host.shared.bunk_for(rec, int(data["i"]) if ClanPass.number(data.get("i")) else 0)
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


func _play(place: Vector3, level: float, cue: String) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.position = place
	voice.volume_db = level
	voice.pitch_scale = randf_range(0.95, 1.05)
	match cue:
		"weapon":
			voice.stream = LootSounds.cue(cue)
		_:
			voice.stream = PropSounds.cue(cue)
	voice.play()
