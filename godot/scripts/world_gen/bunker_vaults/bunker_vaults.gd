extends Node3D
## The bunker vaults under the landmarks, and everything that happens in them.
##
## Down the stairs it is dark. Throwing the breakers brings back the emergency lamps and the
## power to the vault lock; the panel by the vault then takes half a minute, with the alarm
## calling in every infected around; and behind the door is the armory. After a while the
## bunker seals itself and starts over.
##
## Whoever runs the world decides, as with the zombies: the keeper among friends, the server
## in the shared world. What is in an armory belongs to each player's own game, as all crates
## do (see world_loot_crates.gd). This node lies over the zone.

const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Rules := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd")
const View := preload("res://scripts/world_gen/bunker_vaults/bunker_view.gd")
const Build := preload("res://scripts/world_gen/bunker_vaults/bunker_build.gd")
const Infected := preload("res://scripts/world_gen/bunker_vaults/bunker_infected.gd")
const Armory := preload("res://scripts/world_gen/bunker_vaults/bunker_armory.gd")
const Hud := preload("res://scripts/world_gen/bunker_vaults/bunker_hud.gd")
const Sounds := preload("res://scripts/world_gen/bunker_vaults/bunker_sounds.gd")

const Phase := Rules.Phase
const SEND_EVERY := 2.0
const KLAXON_EVERY := 1.05
const ALARM_HEARD := 90.0

var rules := Rules.new()
var infected := Infected.new()
var views: Array[View] = []
var armory: Armory
var hud: Hud

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _send: Callable  # On the server: hand a message to everyone.
var _was_keeper := false
var _send_wait := 0.0
var _klaxon_wait := 0.0
const UNASKED := 0.12  # Seconds without a question before the prompt is put away.
var _unasked := 0.0
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _hum: AudioStreamPlayer3D


## In a game that is played.
static func raise(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var bunkers := new()
	bunkers._host = world
	bunkers._zone = zone
	bunkers._player = player
	var make := func(spot: Vector3, kind: int, state: int, yaw: float, pack: int) -> CharacterBody3D:
		var id: int = world._next_id
		world._next_id += 1
		return world._make_zombie(id, spot, false, kind, false, pack, state, yaw)
	bunkers.infected.setup(world, zone, bunkers.rules, make)
	world.add_child(bunkers)
	return bunkers


## On the dedicated server. `send` takes a message for everyone.
static func serve(server: Node, zone: Node3D, send: Callable) -> Node3D:
	var bunkers := new()
	bunkers._host = server
	bunkers._zone = zone
	bunkers._serves = true
	bunkers._send = send
	var make := func(spot: Vector3, kind: int, state: int, yaw: float, pack: int) -> CharacterBody3D:
		var id: int = server._next_zombie
		server._next_zombie += 1
		return server._make_zombie(id, spot, kind, false, pack, state, yaw)
	bunkers.infected.setup(server, zone, bunkers.rules, make)
	server.add_child(bunkers)
	return bunkers


func _init() -> void:
	name = "BunkerVaults"
	rules.changed.connect(_on_changed)


func _ready() -> void:
	global_transform = _zone.global_transform
	for i in Sites.SITES.size():
		var view := View.new()
		view.setup(i, rules, not _serves)
		add_child(view)
		views.append(view)
	if _serves:
		return
	armory = Armory.new()
	armory.setup(_host, _zone, _player)
	add_child(armory)
	hud = Hud.new()
	add_child(hud)
	# Flares have to come to rest on these floors, not on the ground above them.
	if _host.get("field_kit"):
		_host.field_kit.ground = func(at: Vector3) -> float: return _zone.global_position.y + _zone.floor_at(_zone.to_local(at))
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for k in 5:
			_voices.append(_voice(38.0))
		_hum = _voice(22.0)
		_hum.stream = Sounds.cue("hum")
		_hum.volume_db = -14.0
	Net.message.connect(_on_message)
	Net.world_event.connect(_on_world_event)


func _exit_tree() -> void:
	infected.clear()
	if _zone and _zone.get("atmosphere"):
		_zone.atmosphere.shade = 0.0
	View.clear()
	Build.clear()


func _voice(reach: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.max_distance = reach
	voice.unit_size = 7.0
	add_child(voice)
	return voice


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	infected.moved()


# Who decides

func _runs_world() -> bool:
	return _serves or not Net.using_dedicated and bool(_host.is_keeper)


func _physics_process(delta: float) -> void:
	if not _runs_world():
		if _was_keeper:
			infected.forget()
		_was_keeper = false
		rules.coast(delta)
		return
	if not _was_keeper:
		_was_keeper = true
		infected.adopt()
	var bodies: Array[Node3D] = _host._bodies()
	var inside := PackedInt32Array()
	var alive := PackedInt32Array()
	inside.resize(rules.rows.size())
	alive.resize(rules.rows.size())
	for body in bodies:
		var i := Sites.inside(_zone.to_local(body.global_position))
		if i >= 0:
			inside[i] += 1
			alive[i] += int(_stands(body))
	rules.tick(delta, inside, alive)
	infected.tick(delta, bodies)
	_send_wait -= delta
	if _send_wait <= 0.0:
		_share()


func _stands(body: Node3D) -> bool:
	return not body.get_meta("downed", false) if _serves else _host._standing(body)


func _share() -> void:
	_send_wait = SEND_EVERY
	if _serves:
		_send.call({"op": "bunker_state", "s": rules.pack()})
	elif not Net.using_dedicated and Net.is_online() and not Net.peers.is_empty():
		Net.send({"t": "bunker_state", "s": rules.pack()})


## Something a player does. Followers ask; whoever runs the world just does it.
func ask(i: int, what: String, part := 0) -> void:
	if _runs_world():
		rules.use(i, what, part, Sites.into(i, _zone.to_local(_player.global_position)))
	else:
		Net.send({"op" if Net.using_dedicated else "t": "ow_bunker", "do": what, "i": i, "b": part})


## Somebody else asks, from where their body is known to be.
func handle(data: Dictionary, body: Node3D) -> void:
	for part: String in ["i", "b"]:
		if typeof(data.get(part)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(data[part]):
			return
	var i := int(data["i"])
	if i >= 0 and i < rules.rows.size() and typeof(data.get("do")) == TYPE_STRING and _stands(body):
		rules.use(i, data["do"], int(data["b"]), Sites.into(i, _zone.to_local(body.global_position)), Rules.REACH + Rules.SLACK)


func _on_message(from: int, data: Dictionary) -> void:
	if Net.using_dedicated or not Net.peers.has(from):
		return
	match data.get("t"):
		"ow_bunker":
			var friend: Node3D = _host.remotes.get(from)
			if _runs_world() and friend and friend.got_state:
				handle(data, friend)
		"bunker_state":
			if not _runs_world() and from == _host._keeper:
				rules.follow(data.get("s"))


func _on_world_event(data: Dictionary) -> void:
	if Net.using_dedicated and data.get("op") == "bunker_state":
		rules.follow(data.get("s"))


# What happens then

func _on_changed(i: int, what: String, part: int) -> void:
	if i >= views.size():
		return
	views[i].refresh()
	# So that the others hear of it with the next step, not in two seconds.
	_send_wait = 0.0
	var by: Object = _player if _player else null
	match what:
		"hatch":
			_play("hatch", at(i, Rules.HATCH), -5.0)
		"breaker":
			var place := at(i, Rules.BREAKERS[part][0])
			WorldStimuli.breaker(place, views[i])
			_play("breaker", place, -1.0)
			_say(i, "Breaker %d online" % (part + 1), Color("FFA04D"))
		"deserted":
			_play("trip", at(i, Rules.PANEL), -4.0)
			_say(i, "Breach abandoned. The vault locked itself again.", Color("F2776B"))
		"phase":
			_on_phase(i, part)


func _on_phase(i: int, phase: int) -> void:
	match phase:
		Phase.POWERED:
			_say(i, "Vault lock has power", Color("FFC247"))
		Phase.BREACHING:
			_klaxon_wait = 0.0
			_play("bolt", at(i, Rules.PANEL), -2.0)
			_say(i, "Breach started. Hold the corridor!", Color("FF6A3D"))
		Phase.OPEN:
			WorldStimuli.crash(at(i, Rules.PANEL), 30.0, views[i])
			_play("vault", at(i, Vector3(0, -Sites.DEPTH + 1.4, 34.7)), 0.0)
			_say(i, "Vault open", Color("6BE07F"))
			if armory:
				armory.fill(i, int(rules.rows[i]["cycle"]))
		Phase.COOLDOWN:
			_play("trip", at(i, Rules.HATCH), -4.0)
			if armory:
				armory.empty(i)


## A place of a bunker's own space, in the scene.
func at(i: int, spot: Vector3) -> Vector3:
	return _zone.to_global(Sites.frame_of(i) * spot)


func _play(cue: String, place: Vector3, level: float) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Sounds.cue(cue)
	voice.max_distance = ALARM_HEARD if cue in ["klaxon", "vault"] else 38.0
	voice.global_position = place
	voice.volume_db = level
	voice.play()


# Only those who are at the place are told of it.
func _say(i: int, words: String, tint: Color) -> void:
	if hud and _here(i).distance_to(Sites.MIDDLE) < 45.0:
		hud.toast(words, tint)


func _here(i: int) -> Vector3:
	return Sites.into(i, _zone.to_local(_player.global_position)) if _player else Vector3.INF


func _process(delta: float) -> void:
	_klaxon_wait -= delta
	var sound_now := _klaxon_wait <= 0.0
	if sound_now:
		_klaxon_wait = KLAXON_EVERY
	for i in rules.rows.size():
		if rules.rows[i]["phase"] == Phase.BREACHING and sound_now:
			var place := at(i, Rules.PANEL)
			# What it calls them to is the floor before the panel.
			WorldStimuli.klaxon(at(i, Vector3(Rules.PANEL.x - 0.8, -Sites.DEPTH, 33.6)), views[i])
			_play("klaxon", place, -3.0)
	if _serves:
		return
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var near := Sites.near(spot, 110.0)
	for i in views.size():
		if i == near:
			views[i].present(delta, Sites.into(i, spot))
		else:
			views[i].inner.visible = false
	var inside := Sites.inside(spot)
	var deep := smoothstep(1.2, 4.6, -Sites.into(inside, spot).y) if inside >= 0 else 0.0
	_zone.atmosphere.shade = move_toward(_zone.atmosphere.shade, deep, delta * 2.5)
	_tick_hum(near)
	var alarm: bool = near >= 0 and rules.rows[near]["phase"] == Phase.BREACHING and Sites.into(near, spot).distance_to(Sites.MIDDLE) < 60.0
	hud.show_breach(rules.rows[near]["left"] if alarm else -1.0, rules.breach_time, inside == near)
	# The world asks some twenty times a second. One slow frame is not a silence.
	_unasked += minf(delta, 0.05)
	if _unasked > UNASKED:
		hud.offer("", "")


func _tick_hum(near: int) -> void:
	if _hum == null:
		return
	var on: bool = near >= 0 and rules.flipped_count(near) > 0 and rules.rows[near]["phase"] != Phase.COOLDOWN
	if on:
		_hum.global_position = views[near].generator.global_position + Vector3.UP * 0.8
	if on != _hum.playing:
		_hum.playing = on


# What a player does

## Every frame that nothing before this wants the key. True if this wants it.
func offered() -> String:
	return hud.offered()


func tick(free: bool, key: String, pressed: bool) -> bool:
	_unasked = 0.0
	if not free or _host._riding() or _player.traversal != null:
		hud.offer("", "")
		return false
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var i := Sites.near(spot)
	if i < 0:
		hud.offer("", "")
		return false
	var look := Aim.new(_player)
	_weigh(i, Sites.into(i, spot), look)
	armory.weigh(i, look)
	var offer: Dictionary = look.best if look.best != null else {}
	if offer.is_empty():
		hud.offer("", "")
		return false
	look.take()
	if offer.has("bunker"):
		armory.offer(offer, key, pressed, hud)
		return true
	hud.offer(key if offer.has("do") else String(offer["key"]), offer["words"], rules.tint(i), "%s   %s" % [Sites.SITES[i]["name"], rules.status(i)])
	if pressed and offer.has("do"):
		ask(i, offer["do"], offer.get("part", 0))
		hud.offer("", "")
	return true


# What there is to use: {words, and either do and part, or the key's stand-in}.
func _weigh(i: int, here: Vector3, look: RefCounted) -> void:
	var phase := int(rules.rows[i]["phase"])
	var frame := _zone.global_transform * Sites.frame_of(i)
	var view: Node3D = views[i]
	if phase == Phase.DARK:
		for b in Rules.breaker_count(i):
			if not rules.flipped(i, b):
				var way: Vector3 = Rules.BREAKERS[b][1]
				look.area({"do": "breaker", "part": b, "words": "Flip breaker %d of %d" % [b + 1, Rules.breaker_count(i)]}, frame * Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), Rules.BREAKERS[b][0]), AABB(Vector3(-0.28, -0.46, 0.0), Vector3(0.56, 0.92, 0.45)), look.REACH, view)
	var panel := {}
	match phase:
		Phase.DARK:
			var left := Rules.breaker_count(i) - rules.flipped_count(i)
			panel = {"key": "NO POWER", "words": "Vault lock needs %d more breaker%s" % [left, "" if left == 1 else "s"]}
		Phase.POWERED: panel = {"do": "panel", "words": "Start the vault breach"}
		Phase.BREACHING: panel = {"key": "LOCKED", "words": "Vault opens in %d" % ceili(rules.rows[i]["left"])}
	if not panel.is_empty() and here.z < 35.0:
		look.area(panel, frame * Transform3D(Basis(Vector3.UP, PI), Rules.PANEL), AABB(Vector3(-0.37, -0.4, -0.12), Vector3(0.74, 0.75, 0.22)), look.REACH, view)
	var hatch := {}
	if phase == Phase.COOLDOWN and here.z < Rules.HATCH.z:
		hatch = {"key": "SEALED", "words": "Blast doors are locked down"}
	elif phase in [Phase.DARK, Phase.POWERED, Phase.COOLDOWN]:
		hatch = {"do": "hatch", "words": "Close the blast doors" if rules.hatch_open(i) else "Open the blast doors"}
	if hatch.is_empty():
		return
	if not rules.hatch_open(i):
		look.area(hatch, frame, AABB(Vector3(-1.6, 0.0, Rules.HATCH.z - 0.15), Vector3(3.2, 2.7, 0.3)), look.REACH, view)
		return
	# Open, only the edges of its leaves stand out of the wall.
	for x: float in [-2.05, 1.15]:
		look.area(hatch, frame, AABB(Vector3(x, 0.0, Rules.HATCH.z - 0.3), Vector3(0.9, 2.7, 0.6)), look.REACH, view)


# For the maps

## Each entrance as {at: world x and z, name, status, tint, phase}.
func map_rows() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in rules.rows.size():
		var top := Sites.frame_of(i).origin
		found.append({"at": Vector2(top.x, top.z), "name": Sites.SITES[i]["name"], "status": rules.status(i), "tint": rules.tint(i), "phase": int(rules.rows[i]["phase"])})
	return found
