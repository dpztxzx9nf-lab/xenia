extends Node3D
## Walkable Red Mesa gun range in the shared open world: concrete bays, steel pop-up
## silhouettes at 15/35/65/100 m, a drill console, a live LED scoreboard and a free ammo bench.
## mmo_gun_range_upgrade.gd adds the moving rail, the reset lever and the telemetry board.

## One round, or one shell, fired at the range: a {away, head, pellets} for each thing it rang.
signal shot_judged(landed: Array[Dictionary])

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Build := preload("res://scripts/world_activities/activity_build.gd")
const Sounds := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const REACH := 2.4
const RESET := 1.6
const DRILL := 30.0
const DISTANCES: Array[float] = [15.0, 35.0, 65.0, 100.0]
## Set apart so that from every bay all four can be seen past one another.
const LANES: Array[float] = [-7.0, 7.0, -5.0, 2.0]
const LENGTH := 108.0
const HALF := 9.0
const EARSHOT := 170.0  # Shots from further off than this are none of the range's business.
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
## Asked about each impact that is on none of the steel here: (end, collider) -> {} or {head, body}.
var other_steel: Callable
var _landed: Array[Dictionary] = []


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
	if player and player.has_signal("net_shot") and not player.net_shot.is_connected(_on_player_shot):
		player.net_shot.connect(_on_player_shot)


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
	_flip(index, head)
	count_hit(head)
	return true


func count_hit(head: bool) -> void:
	hits += 1
	if head:
		heads += 1
		score += HEAD_POINTS
	else:
		score += BODY_POINTS
	last_clang = true
	_paint_board()


## Everything upright and the count at nothing, unless a drill is on.
func reset_targets() -> bool:
	if mode == Mode.LIVE or mode == Mode.COUNT:
		return false
	start_free()
	return true


func status() -> String:
	return _note.text if _note else ""


func in_earshot() -> bool:
	return player != null and global_position.distance_squared_to(player.global_position) < EARSHOT * EARSHOT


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
	var build := Build.new()
	build.block(Vector3(0, -0.04, (4.8 - LENGTH) * 0.5), Vector3(HALF * 2.0 + 0.4, 0.2, LENGTH + 4.8), MeshKit.CONCRETE)
	for bay in 4:
		var x := -6.0 + float(bay) * 4.0
		build.block(Vector3(x, 0.05, 2.2), Vector3(3.2, 0.06, 3.0), MeshKit.CONCRETE_DARK, false)
		# The firing line. The gaps between the counters lead down the range.
		build.block(Vector3(x, 0.55, 0.45), Vector3(3.2, 0.9, 0.4), MeshKit.STEEL_DARK)
		build.block(Vector3(x, 1.03, 0.45), Vector3(3.26, 0.07, 0.5), MeshKit.RUST, false)
	# Open in the middle, so that it can be walked into.
	for side: float in [-1.0, 1.0]:
		build.block(Vector3(side * 5.25, 1.3, 4.6), Vector3(7.7, 2.6, 0.28), MeshKit.SAND)
		build.block(Vector3(side * 5.25, 2.64, 4.6), Vector3(7.8, 0.12, 0.4), MeshKit.STEEL_DARK, false)
		build.block(Vector3(side * 4.2, 2.4, 5.4), Vector3(0.22, 4.8, 0.22), MeshKit.STEEL_DARK)
		build.fence(Vector3(side * HALF, 0, 4.7), Vector3(side * HALF, 0, -LENGTH), 1.8)
	build.block(Vector3(0, 1.8, -LENGTH), Vector3(HALF * 2.0 + 0.4, 3.6, 0.5), MeshKit.SAND)
	for i in DISTANCES.size():
		_raise_target(i, DISTANCES[i])
		var post := Vector3(signf(LANES[i]) * (HALF - 0.12), 0, -DISTANCES[i])
		build.block(post + Vector3.UP * 1.5, Vector3(0.12, 3.0, 0.12), MeshKit.STEEL_DARK, false)
		build.block(post + Vector3(-signf(LANES[i]) * 0.55, 2.6, 0), Vector3(1.5, 0.8, 0.08), MeshKit.CHAR, false)
		Build.lettering(self, "%d m" % int(DISTANCES[i]), post + Vector3(-signf(LANES[i]) * 0.55, 2.6, 0.06), Basis.IDENTITY, 0.55, MeshKit.CREAM, 160.0)
	build.commit(self, "concrete")
	_console_at = Vector3(-2.4, 0.0, 3.4)
	_bench_at = Vector3(2.6, 0.0, 3.4)
	MeshKit.kiosk(self, _console_at, MeshKit.AMBER, "RANGE")
	MeshKit.kiosk(self, _bench_at, MeshKit.TEAL, "AMMO")
	# Over the way in. From the bays the telemetry board says the same.
	_led = MeshKit.box(self, Vector3(0, 4.5, 5.4), Vector3(8.2, 1.25, 0.12), MeshKit.NAVY, true, MeshKit.GLOW_BOARD)
	_board = Build.lettering(self, "", Vector3(0, 4.74, 5.48), Basis.IDENTITY, 0.42, MeshKit.LED, 90.0)
	_note = Build.lettering(self, "", Vector3(0, 4.2, 5.48), Basis.IDENTITY, 0.3, MeshKit.CREAM, 90.0)


func _raise_target(index: int, metres: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Steel%d" % int(metres)
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(LANES[index], 0.95, -metres)
	body.set_meta(&"surface_material", "reinforced_steel")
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
	voice.stream = Sounds.cue("steel_ring")
	voice.bus = "Effects"
	voice.unit_size = 24.0
	voice.max_distance = 150.0
	body.add_child(voice)
	targets.append({"body": body, "hinge": hinge, "shape": shape, "voice": voice, "up": true, "wait": 0.0, "metres": metres})


func _flip(index: int, head := false) -> void:
	var row: Dictionary = targets[index]
	row["up"] = false
	row["wait"] = RESET
	(row["shape"] as CollisionShape3D).disabled = true
	var hinge: Node3D = row["hinge"]
	# Knocked flat, and it bounces once off its stop.
	var tween := _swing(row)
	tween.tween_property(hinge, "rotation:x", deg_to_rad(-88.0), 0.13).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(hinge, "rotation:x", deg_to_rad(-74.0), 0.07)
	tween.tween_property(hinge, "rotation:x", deg_to_rad(-86.0), 0.08)
	var voice: AudioStreamPlayer3D = row["voice"]
	if voice:
		voice.stream = Sounds.cue("steel_ding" if head else "steel_ring")
		voice.play()
	targets[index] = row


func _stand(index: int) -> void:
	var row: Dictionary = targets[index]
	row["up"] = true
	row["wait"] = 0.0
	(row["shape"] as CollisionShape3D).disabled = false
	var hinge: Node3D = row["hinge"]
	_swing(row).tween_property(hinge, "rotation:x", 0.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	targets[index] = row


## Whatever it was doing before, it does this now.
func _swing(row: Dictionary) -> Tween:
	var before: Tween = row.get("tween")
	if before:
		before.kill()
	row["tween"] = create_tween()
	return row["tween"]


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
	if not in_earshot():
		_shot_scored = false
		return
	if mode == Mode.IDLE or mode == Mode.DONE:
		start_free()
	note_shot()
	if _shot_scored:
		_shot_scored = false
		return
	_landed = []
	_trace_actual_shot()
	shot_judged.emit(_landed)


func _on_player_shot(from: Vector3, ends: Array) -> void:
	if in_earshot():
		_on_net_shot(from, ends)


func _on_net_shot(from: Vector3, ends: Array) -> void:
	if mode == Mode.COUNT:
		return
	if mode == Mode.IDLE or mode == Mode.DONE:
		start_free()
	_shot_scored = true
	_landed = []
	for end: Variant in ends:
		_score_impact(from, end as Vector3)
	shot_judged.emit(_landed)


## Notes what a round rang. The pellets of one shell on the same steel are one hit.
func _land(steel: Object, head: bool, from: Vector3, at: Vector3) -> bool:
	for row in _landed:
		if row["steel"] == steel:
			row["pellets"] += 1
			row["head"] = row["head"] or head
			return false
	_landed.append({"steel": steel, "head": head, "away": from.distance_to(at), "pellets": 1})
	return true


func _strike(index: int, local: Vector3, from: Vector3, at: Vector3) -> void:
	if _land(targets[index]["body"], local.y > 0.42, from, at):
		hit_target(index, local.y > 0.42)


func _score_impact(from: Vector3, end: Vector3) -> void:
	var span := end - from
	if span.length() < 0.35:
		return
	for i in targets.size():
		var body: Node3D = targets[i]["body"]
		# One that this same shell has just knocked over still takes the rest of it.
		if not bool(targets[i]["up"]) and not _landed.any(func(row: Dictionary) -> bool: return row["steel"] == body):
			continue
		var local: Vector3 = body.to_local(end)
		if absf(local.x) <= 0.34 and local.y >= -0.42 and local.y <= 0.78 and absf(local.z) <= 0.16:
			_strike(i, local, from, end)
			return
	if _strike_other(end, null, from):
		return
	var query := PhysicsRayQueryParameters3D.create(from, end + span.normalized() * 0.12, 1)
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_score_collider(hit.get("collider"), hit.get("position", end), from)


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
	_score_collider(hit.get("collider"), hit.get("position", from), from)


func _score_collider(collider: Object, at: Vector3, from: Vector3) -> void:
	for i in targets.size():
		if collider == targets[i]["body"]:
			if bool(targets[i]["up"]):
				_strike(i, (targets[i]["body"] as Node3D).to_local(at), from, at)
			return
	_strike_other(at, collider, from)


func _strike_other(at: Vector3, collider: Object, from: Vector3) -> bool:
	if not other_steel.is_valid():
		return false
	var found: Dictionary = other_steel.call(at, collider)
	if found.is_empty():
		return false
	if _land(found["body"], found["head"], from, at):
		count_hit(found["head"])
	return true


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
			_note.text = "FREE FIRE   ACC %d%%" % int(round(minf(accuracy(), 1.0) * 100.0))
		_:
			_note.text = "RED MESA RANGE   OPEN"


func _near(here: Vector3, at: Vector3) -> bool:
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.2
