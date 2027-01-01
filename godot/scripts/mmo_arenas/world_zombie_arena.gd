extends Node3D
## Fenced quarantine yard in the open world. The siren lever starts escalating human-proportioned
## zombie waves; extract between rounds to bank Hardware and Scrap, or keep pushing deeper.

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Zombie := preload("res://scripts/zombie.gd")

const REACH := 2.5
const YARD := 14.0
const BETWEEN := 8.0
const SIREN_RADIUS := 120.0
const GLOW_RADIUS := 80.0

enum Phase { IDLE, LIVE, BREAK, OVER }

var site := Vector3.ZERO
var yaw := 0.0
var phase := Phase.IDLE
var round_number := 0
var pending_hardware := 0
var pending_scrap := 0
var last_hardware := 0
var last_scrap := 0
var banked_hardware := 0
var banked_scrap := 0
var stimuli_live := false
var between_seconds := BETWEEN
var pack: Array = []
var player: Node3D
var zone: Node3D
var host: Node3D

var _siren_at := Vector3.ZERO
var _extract_at := Vector3.ZERO
var _board: Label3D
var _strobe: MeshInstance3D
var _lamp: OmniLight3D
var _clock := 0.0
var _break_left := 0.0
var _next_id := 8100
var _pulse := 0.0


func setup(at: Vector3, facing: float, who: Node3D, live_zone: Node3D, world: Node3D) -> void:
	name = "WorldZombieArena"
	site = at
	yaw = facing
	player = who
	zone = live_zone
	host = world
	position = at
	rotation.y = facing


func _ready() -> void:
	_build()
	_paint()


func siren_at() -> Vector3:
	return _world(_siren_at)


func extract_at() -> Vector3:
	return _world(_extract_at)


func glow_energy() -> float:
	return MeshKit.glow_energy(_strobe)


func alive() -> int:
	var n := 0
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			n += 1
	return n


func owns(node: Node) -> bool:
	if node == null:
		return false
	for zombie: Variant in pack:
		if zombie == node:
			return true
	return false


func hurt(node: Node, amount: float, zone_hit: int) -> bool:
	if not owns(node) or node.get("dead") == true:
		return false
	if player:
		node.set("hit_from", player.global_position)
		node.set("hit_by", player.get("weapon"))
	node.take_hit(amount, zone_hit)
	_watch_pack()
	return true


func offer(here: Vector3, key: String) -> Dictionary:
	if _near(here, extract_at()) and (phase == Phase.BREAK or phase == Phase.LIVE or pending_hardware > 0 or pending_scrap > 0):
		if phase == Phase.LIVE:
			return {"text": "Abort Wave  ·  take nothing from this round", "act": "abort"}
		return {"text": "Extract  ·  take %d Hardware and %d Scrap" % [pending_hardware, pending_scrap], "act": "extract"}
	if _near(here, siren_at()):
		if phase == Phase.IDLE or phase == Phase.OVER:
			return {"text": "Pull Quarantine Siren", "act": "siren"}
		if phase == Phase.BREAK:
			return {"text": "Next round in %d" % ceili(_break_left), "act": ""}
		return {"text": "ROUND %d   %d LEFT" % [round_number, alive()], "act": ""}
	return {}


func pull_siren() -> bool:
	if phase != Phase.IDLE and phase != Phase.OVER:
		return false
	round_number = 0
	pending_hardware = 0
	pending_scrap = 0
	last_hardware = 0
	last_scrap = 0
	_sound_siren()
	_begin_round(1)
	return true


func extract() -> bool:
	if phase == Phase.LIVE:
		return abort()
	if pending_hardware <= 0 and pending_scrap <= 0 and phase != Phase.BREAK:
		return false
	_bank()
	_clear_pack()
	phase = Phase.OVER
	round_number = 0
	_stop_siren()
	_paint()
	return true


func abort() -> bool:
	_clear_pack()
	pending_hardware = 0
	pending_scrap = 0
	phase = Phase.OVER
	round_number = 0
	_stop_siren()
	_paint()
	return true


func clear_wave() -> void:
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.has_method("take_hit"):
			zombie.take_hit(999.0)
	_watch_pack()


func tick(delta: float) -> void:
	_clock += delta
	if stimuli_live:
		_pulse -= delta
		if _pulse <= 0.0:
			_pulse = 0.7
			WorldStimuli.klaxon(_scene(siren_at()), self)
			WorldStimuli.sound(WorldStimuli.Kind.GLOW, _scene(site + Vector3.UP * 4.2), GLOW_RADIUS, self)
	if phase == Phase.LIVE:
		_watch_pack()
	elif phase == Phase.BREAK:
		_break_left -= delta
		if _break_left <= 0.0:
			_begin_round(round_number + 1)
	_paint()


func present() -> void:
	if _strobe == null:
		return
	var on := stimuli_live and fmod(_clock, 0.36) < 0.18
	var energy := (MeshKit.GLOW_STROBE + 0.8) if on else (MeshKit.GLOW_STROBE if stimuli_live else 0.15)
	(_strobe.material_override as StandardMaterial3D).emission_energy_multiplier = energy
	if _lamp:
		_lamp.light_energy = 6.5 if on else (2.2 if stimuli_live else 0.2)
		_lamp.visible = stimuli_live


func _begin_round(number: int) -> void:
	round_number = number
	phase = Phase.LIVE
	_clear_pack()
	_spawn_wave(number)
	_paint()


func _watch_pack() -> void:
	if phase != Phase.LIVE:
		return
	if alive() > 0:
		return
	_pay_round(round_number)
	phase = Phase.BREAK
	_break_left = between_seconds
	_paint()


func _pay_round(number: int) -> void:
	last_hardware = 4 + 2 * number
	last_scrap = 8 + 4 * number
	pending_hardware += last_hardware
	pending_scrap += last_scrap


func _bank() -> void:
	banked_hardware = pending_hardware
	banked_scrap = pending_scrap
	pending_hardware = 0
	pending_scrap = 0


func _spawn_wave(number: int) -> void:
	var count := mini(3 + number, 10)
	for n in count:
		var out := Vector2.from_angle(float(n) / float(count) * TAU) * (5.0 + float(n % 3))
		var local := site + Vector3(out.x, 0.05, out.y)
		var zombie := CharacterBody3D.new()
		zombie.name = "YardZombie%d" % _next_id
		zombie.set_script(Zombie)
		zombie.arena_id = _next_id
		_next_id += 1
		if number >= 4 and n == 0:
			zombie.kind = Zombie.Kind.BRUTE
		elif n % 3 == 0:
			zombie.kind = Zombie.Kind.RUNNER
		else:
			zombie.kind = Zombie.Kind.WALKER
		zombie.health = 3.0 if zombie.kind == Zombie.Kind.WALKER else (2.4 if zombie.kind == Zombie.Kind.RUNNER else 8.0)
		zombie.full_health = zombie.health
		add_child(zombie)
		zombie.global_position = zone.to_global(local) if zone else local
		zombie.home = zombie.global_position
		zombie.home_range = YARD
		if zone and zone.get("nav_map") != null:
			zombie.nav_map = zone.nav_map
		if player:
			zombie.player = player
		pack.append(zombie)


func shift_pack(by: Vector3) -> void:
	for zombie: Variant in pack:
		if not is_instance_valid(zombie):
			continue
		zombie.home += by
		zombie.target_position += by
		zombie.hit_from += by
		if zombie._lure != Vector3.INF:
			zombie._lure += by
		zombie._flank_from += by
		zombie._enter_from += by
		for i in zombie._path.size():
			zombie._path[i] += by


func _clear_pack() -> void:
	for zombie: Variant in pack:
		if is_instance_valid(zombie):
			zombie.queue_free()
	pack.clear()


func _sound_siren() -> void:
	stimuli_live = true
	_pulse = 0.0
	WorldStimuli.klaxon(_scene(siren_at()), self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, _scene(site + Vector3.UP * 4.2), GLOW_RADIUS, self)
	WorldStimuli.sound(WorldStimuli.Kind.HORN, _scene(siren_at()), SIREN_RADIUS, self)


func _stop_siren() -> void:
	stimuli_live = false
	WorldStimuli.silence(self)


func _build() -> void:
	MeshKit.slab(self, Vector3(0, 0.06, 0), Vector3(YARD * 2.0, 0.12, YARD * 2.0), MeshKit.CONCRETE)
	MeshKit.fence_run(self, Vector3(-YARD, 0, -YARD), Vector3(YARD, 0, -YARD), 2.6)
	MeshKit.fence_run(self, Vector3(-YARD, 0, YARD), Vector3(-3.2, 0, YARD), 2.6)
	MeshKit.fence_run(self, Vector3(3.2, 0, YARD), Vector3(YARD, 0, YARD), 2.6)
	MeshKit.fence_run(self, Vector3(-YARD, 0, -YARD), Vector3(-YARD, 0, YARD), 2.6)
	MeshKit.fence_run(self, Vector3(YARD, 0, -YARD), Vector3(YARD, 0, YARD), 2.6)
	_siren_at = Vector3(-2.2, 0, 11.6)
	_extract_at = Vector3(2.2, 0, 11.6)
	_lever(_siren_at, MeshKit.RED, "SIREN")
	_lever(_extract_at, MeshKit.TEAL, "EXTRACT")
	MeshKit.slab(self, Vector3(-6.4, 2.6, 0), Vector3(0.24, 5.2, 0.24), MeshKit.STEEL_DARK)
	MeshKit.slab(self, Vector3(6.4, 2.6, 0), Vector3(0.24, 5.2, 0.24), MeshKit.STEEL_DARK)
	MeshKit.box(self, Vector3(0, 5.15, 0), Vector3(13.2, 0.28, 0.28), MeshKit.STEEL)
	_strobe = MeshKit.box(self, Vector3(0, 5.55, 0), Vector3(0.7, 0.38, 0.7), MeshKit.AMBER, true, MeshKit.GLOW_STROBE)
	_board = MeshKit.label(self, "QUARANTINE YARD", Vector3(0, 6.15, 0), 32, MeshKit.CREAM)
	_lamp = OmniLight3D.new()
	_lamp.light_color = MeshKit.AMBER
	_lamp.light_energy = 0.2
	_lamp.omni_range = 18.0
	_lamp.position = Vector3(0, 5.4, 0)
	add_child(_lamp)


func _lever(at: Vector3, tint: Color, title: String) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	MeshKit.slab(root, Vector3(0, 0.55, 0), Vector3(0.28, 1.1, 0.28), MeshKit.STEEL_DARK)
	MeshKit.box(root, Vector3(0, 1.18, 0.12), Vector3(0.12, 0.55, 0.12), tint, true, MeshKit.GLOW_LED)
	MeshKit.box(root, Vector3(0, 1.48, 0.22), Vector3(0.22, 0.16, 0.28), tint)
	MeshKit.label(root, title, Vector3(0, 1.85, 0), 24, MeshKit.CREAM)


func _paint() -> void:
	if _board == null:
		return
	match phase:
		Phase.LIVE:
			_board.text = "ROUND %d    %d LEFT" % [round_number, alive()]
		Phase.BREAK:
			_board.text = "ROUND %d CLEAR    %d HARDWARE" % [round_number, pending_hardware]
		Phase.OVER:
			_board.text = "EXTRACTED    %d HARDWARE   %d SCRAP" % [banked_hardware, banked_scrap]
		_:
			_board.text = "QUARANTINE YARD"


func _world(local: Vector3) -> Vector3:
	return site + local.rotated(Vector3.UP, yaw)


func _scene(at: Vector3) -> Vector3:
	return zone.to_global(at) if zone else at


func _near(here: Vector3, at: Vector3) -> bool:
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.2
