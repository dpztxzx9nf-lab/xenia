extends Node3D
## Walkable Red Mesa gun range in the shared open world: concrete bays, steel pop-up
## silhouettes at 15/30/50/75 m, a drill console, a live LED scoreboard and a free ammo bench.

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Sounds := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const REACH := 2.4
const RESET := 1.6
const DRILL := 30.0
const DISTANCES: Array[float] = [15.0, 30.0, 50.0, 75.0]
const BODY_POINTS := 100
const HEAD_POINTS := 150

enum Mode { IDLE, FREE, COUNT, LIVE, DONE }

var site := Vector3.ZERO
var yaw := 0.0
var mode := Mode.IDLE
var hits := 0
var shots := 0
var score := 0
var heads := 0
var left := 0.0
var dps := 0.0
var drill_seconds := DRILL
var count_seconds := 3.0
var last_clang := false
var targets: Array[Dictionary] = []

var _board: Label3D
var _note: Label3D
var _led: MeshInstance3D
var _console_at := Vector3.ZERO
var _bench_at := Vector3.ZERO
var _clock := 0.0
var _shown_shots := 0
var _shot_scored := false
var player: Node3D


func setup(at: Vector3, facing: float, who: Node3D) -> void:
	name = "WorldGunRange"
	site = at
	yaw = facing
	player = who
	position = at
	rotation.y = facing


func _ready() -> void:
	_build()
	_paint_board()
	if player and player.has_signal("net_shot") and not player.net_shot.is_connected(_on_net_shot):
		player.net_shot.connect(_on_net_shot)


func console_at() -> Vector3:
	return site + Vector3(_console_at.x, 0.0, _console_at.z).rotated(Vector3.UP, yaw)


func bench_at() -> Vector3:
	return site + Vector3(_bench_at.x, 0.0, _bench_at.z).rotated(Vector3.UP, yaw)


func glow_energy() -> float:
	return MeshKit.glow_energy(_led)


func offer(here: Vector3, key: String) -> Dictionary:
	if _near(here, bench_at()):
		return {"text": "Free Range Ammo Bench", "act": "ammo"}
	if _near(here, console_at()):
		if mode == Mode.LIVE or mode == Mode.COUNT:
			return {"text": "Drill live  %.0fs" % ceilf(left), "act": ""}
		if mode == Mode.FREE:
			return {"text": "Start 30s Accuracy Drill", "act": "drill"}
		return {"text": "Start 30s Drill  ·  [E] again for Free-Fire", "act": "console"}
	return {}


func use(act: String) -> bool:
	match act:
		"ammo":
			return refill()
		"drill":
			return start_drill()
		"console":
			if mode == Mode.FREE:
				return start_drill()
			start_free()
			return true
		"free":
			start_free()
			return true
	return false


func start_free() -> void:
	mode = Mode.FREE
	_reset_score()
	_raise_all()
	_paint_board()


func start_drill() -> bool:
	if mode == Mode.LIVE or mode == Mode.COUNT:
		return false
	mode = Mode.COUNT
	left = count_seconds
	_reset_score()
	_drop_all()
	_paint_board()
	return true


func finish_drill() -> void:
	if mode != Mode.LIVE and mode != Mode.COUNT:
		return
	mode = Mode.DONE
	left = 0.0
	_drop_all()
	_paint_board()


func refill() -> bool:
	if player == null or not player.has_method("add_ammo"):
		return false
	player.add_ammo()
	if player.has_method("_ensure_ammo") and String(player.get("weapon")) != "":
		player._ensure_ammo(player.weapon)
		var bag: Dictionary = player._ammo[player.weapon]
		bag["mag"] = int(player.mag_capacity(player.weapon)) if player.has_method("mag_capacity") else int(bag["mag"])
		player._ammo[player.weapon] = bag
	return true


func hit_target(index: int, head := false) -> bool:
	if index < 0 or index >= targets.size():
		return false
	var row: Dictionary = targets[index]
	if not bool(row["up"]):
		return false
	_flip(index)
	hits += 1
	if head:
		heads += 1
		score += HEAD_POINTS
	else:
		score += BODY_POINTS
	last_clang = true
	_paint_board()
	return true


func note_shot() -> void:
	shots += 1
	_paint_board()


func accuracy() -> float:
	return 0.0 if shots <= 0 else float(hits) / float(shots)


func target_up(index: int) -> bool:
	return index >= 0 and index < targets.size() and bool(targets[index]["up"])


func target_body(index: int) -> StaticBody3D:
	return targets[index]["body"] if index >= 0 and index < targets.size() else null


func tick(delta: float) -> void:
	_clock += delta
	_watch_resets(delta)
	if mode == Mode.COUNT:
		left -= delta
		if left <= 0.0:
			mode = Mode.LIVE
			left = drill_seconds
			_raise_all()
		_paint_board()
	elif mode == Mode.LIVE:
		left -= delta
		var gone := maxf(drill_seconds - left, 0.05)
		dps = float(score) / gone
		if left <= 0.0:
			finish_drill()
		else:
			_paint_board()
	_watch_player_shots()


func present() -> void:
	if _led:
		var pulse := 0.55 + 0.45 * absf(sin(_clock * 4.0))
		(_led.material_override as StandardMaterial3D).emission_energy_multiplier = MeshKit.GLOW_BOARD * pulse


func _build() -> void:
	MeshKit.slab(self, Vector3(0, 0.06, -38.0), Vector3(18.0, 0.12, 92.0), MeshKit.CONCRETE)
	for bay in 4:
		var x := -6.0 + float(bay) * 4.0
		MeshKit.slab(self, Vector3(x, 0.14, 2.2), Vector3(3.2, 0.08, 3.4), MeshKit.CONCRETE_DARK)
		MeshKit.box(self, Vector3(x, 0.55, 3.7), Vector3(3.2, 0.9, 0.16), MeshKit.STEEL_DARK)
	MeshKit.slab(self, Vector3(0, 1.3, 4.6), Vector3(18.2, 2.6, 0.28), MeshKit.SAND)
	for i in DISTANCES.size():
		_raise_target(i, DISTANCES[i])
	_console_at = Vector3(-2.4, 0.0, 3.4)
	_bench_at = Vector3(2.6, 0.0, 3.4)
	MeshKit.kiosk(self, _console_at, MeshKit.AMBER, "RANGE")
	MeshKit.kiosk(self, _bench_at, MeshKit.TEAL, "AMMO")
	var gantry := Node3D.new()
	gantry.position = Vector3(0, 0, 5.4)
	add_child(gantry)
	MeshKit.slab(gantry, Vector3(-4.2, 2.4, 0), Vector3(0.22, 4.8, 0.22), MeshKit.STEEL_DARK)
	MeshKit.slab(gantry, Vector3(4.2, 2.4, 0), Vector3(0.22, 4.8, 0.22), MeshKit.STEEL_DARK)
	_led = MeshKit.box(gantry, Vector3(0, 4.55, 0), Vector3(7.6, 1.15, 0.12), MeshKit.NAVY, true, MeshKit.GLOW_BOARD)
	_board = MeshKit.label(gantry, "RED MESA RANGE", Vector3(0, 4.7, 0.12), 36, MeshKit.LED)
	_note = MeshKit.label(gantry, "FREE FIRE READY", Vector3(0, 4.28, 0.12), 22, MeshKit.CREAM)
	MeshKit.fence_run(self, Vector3(-9.0, 0, 5.2), Vector3(-9.0, 0, -82.0), 1.8)
	MeshKit.fence_run(self, Vector3(9.0, 0, 5.2), Vector3(9.0, 0, -82.0), 1.8)
	MeshKit.slab(self, Vector3(0, 1.6, -83.0), Vector3(18.4, 3.2, 0.4), MeshKit.SAND)


func _raise_target(index: int, metres: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Steel%d" % int(metres)
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3((-1.5 + float(index) * 1.0), 0.95, -metres)
	add_child(body)
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	body.add_child(hinge)
	MeshKit.box(hinge, Vector3(0, 0.12, 0), Vector3(0.52, 0.72, 0.06), MeshKit.STEEL)
	MeshKit.box(hinge, Vector3(0, 0.58, 0), Vector3(0.28, 0.28, 0.06), MeshKit.AMBER)
	MeshKit.box(body, Vector3(0, -0.55, 0.08), Vector3(0.7, 0.18, 0.28), MeshKit.STEEL_DARK)
	var shape := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = Vector3(0.56, 1.05, 0.12)
	shape.shape = hull
	shape.position = Vector3(0, 0.18, 0)
	body.add_child(shape)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = Sounds.cue("clank")
	voice.bus = "Effects"
	voice.unit_size = 10.0
	voice.max_distance = 70.0
	body.add_child(voice)
	targets.append({"body": body, "hinge": hinge, "shape": shape, "voice": voice, "up": true, "wait": 0.0, "metres": metres})


func _flip(index: int) -> void:
	var row: Dictionary = targets[index]
	row["up"] = false
	row["wait"] = RESET
	(row["shape"] as CollisionShape3D).disabled = true
	var hinge: Node3D = row["hinge"]
	var tween := create_tween()
	tween.tween_property(hinge, "rotation:x", deg_to_rad(-86.0), 0.16)
	var voice: AudioStreamPlayer3D = row["voice"]
	if voice:
		voice.play()
	targets[index] = row


func _stand(index: int) -> void:
	var row: Dictionary = targets[index]
	row["up"] = true
	row["wait"] = 0.0
	(row["shape"] as CollisionShape3D).disabled = false
	var hinge: Node3D = row["hinge"]
	var tween := create_tween()
	tween.tween_property(hinge, "rotation:x", 0.0, 0.18)
	targets[index] = row


func _watch_resets(delta: float) -> void:
	for i in targets.size():
		var row: Dictionary = targets[i]
		if bool(row["up"]):
			continue
		row["wait"] = float(row["wait"]) - delta
		targets[i] = row
		if float(row["wait"]) <= 0.0 and mode != Mode.COUNT:
			_stand(i)


func _raise_all() -> void:
	for i in targets.size():
		if not bool(targets[i]["up"]):
			_stand(i)


func _drop_all() -> void:
	for i in targets.size():
		if bool(targets[i]["up"]):
			_flip(i)
			targets[i]["wait"] = 999.0


func _reset_score() -> void:
	hits = 0
	shots = 0
	score = 0
	heads = 0
	dps = 0.0
	last_clang = false


func _watch_player_shots() -> void:
	if player == null:
		return
	var n := int(player.get("shots_fired"))
	if n <= _shown_shots:
		_shown_shots = n
		return
	_shown_shots = n
	if mode == Mode.IDLE or mode == Mode.DONE:
		start_free()
	note_shot()
	if _shot_scored:
		_shot_scored = false
		return
	_trace_actual_shot()


func _on_net_shot(from: Vector3, ends: Array) -> void:
	if mode == Mode.COUNT:
		return
	if mode == Mode.IDLE or mode == Mode.DONE:
		start_free()
	_shot_scored = true
	for end: Variant in ends:
		_score_impact(from, end as Vector3)


func _score_impact(from: Vector3, end: Vector3) -> void:
	var span := end - from
	if span.length() < 0.35:
		return
	for i in targets.size():
		if not bool(targets[i]["up"]):
			continue
		var body: Node3D = targets[i]["body"]
		var local: Vector3 = body.to_local(end)
		if absf(local.x) <= 0.34 and local.y >= -0.42 and local.y <= 0.78 and absf(local.z) <= 0.16:
			hit_target(i, local.y > 0.42)
			return
	var query := PhysicsRayQueryParameters3D.create(from, end + span.normalized() * 0.12, 1)
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_score_collider(hit.get("collider"), hit.get("position", end))


func _trace_actual_shot() -> void:
	if player == null or not is_inside_tree():
		return
	var from := player.global_position + Vector3.UP * 1.4
	var dir := Vector3.ZERO
	if player.has_method("_aim"):
		var aim: Dictionary = player._aim()
		if not aim.is_empty():
			from = aim["from"]
			dir = aim["dir"]
	var shot_dir: Variant = player.get("_shot_dir")
	if shot_dir is Vector3 and (shot_dir as Vector3).length() > 0.1:
		dir = shot_dir
	if dir.length() < 0.1:
		return
	var reach := 90.0
	var weapon := String(player.get("weapon"))
	if weapon != "":
		reach = float(Weapons.spec(weapon).get("range", reach))
	var query := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * reach, 1)
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_score_collider(hit.get("collider"), hit.get("position", from))


func _score_collider(collider: Object, at: Vector3) -> void:
	for i in targets.size():
		if collider == targets[i]["body"]:
			var local: Vector3 = (targets[i]["body"] as Node3D).to_local(at)
			hit_target(i, local.y > 0.42)
			return


func _paint_board() -> void:
	if _board == null:
		return
	_board.text = "HITS %d   SCORE %d" % [hits, score]
	match mode:
		Mode.COUNT:
			_note.text = "DRILL IN %d" % ceili(left)
		Mode.LIVE:
			_note.text = "DRILL  %.0fs   DPS %.0f   ACC %d%%" % [ceilf(left), dps, int(round(accuracy() * 100.0))]
		Mode.DONE:
			_note.text = "DRILL DONE   DPS %.0f   ACC %d%%" % [dps, int(round(accuracy() * 100.0))]
		Mode.FREE:
			_note.text = "FREE FIRE   DPS %.0f" % dps
		_:
			_note.text = "RED MESA RANGE"


func _near(here: Vector3, at: Vector3) -> bool:
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.2
