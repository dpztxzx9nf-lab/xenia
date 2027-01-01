class_name BallisticsManager
extends Node3D
## Open-world ballistics: classify the face, spend caliber budget through thin cover, and
## play a pooled burst and a short material cue. Player shots ask `continue_shot` after the
## first wall is known, so a rifle can still reach a body behind glass, plank or sheet.

const KEEP_META := &"ballistics_keep"
const RICOCHET_META := &"ballistics_ricochet"

var fx: ImpactFx
var audio: ImpactAudio
var world: Node
var player: Node

static var active: BallisticsManager
## What the round was short of when it came to this stretch of its path, in metres of cover,
static var worn := 0.0
## and how much more the cover on it has cost.
static var used := 0.0
## What kind of round it is, as so many times the cover that its caliber goes through.
static var cuts := 1.0
static var last_hits: Array[Dictionary] = []
static var last_from := Vector3.ZERO
static var last_dir := Vector3.FORWARD


static func install(host: Node, who: Node) -> BallisticsManager:
	var made := BallisticsManager.new()
	made.setup(host, who)
	host.add_child(made)
	return made


func setup(host: Node, who: Node) -> void:
	name = "Ballistics"
	world = host
	player = who
	fx = ImpactFx.new()
	audio = ImpactAudio.new()
	add_child(fx)
	add_child(audio)
	active = self


func _exit_tree() -> void:
	if active == self:
		active = null


static func keep(shooter: Object) -> float:
	if is_instance_valid(shooter) and shooter is Node and (shooter as Node).has_meta(KEEP_META):
		return float((shooter as Node).get_meta(KEEP_META))
	return 1.0


## Damage left after every cover closer than `along` metres. A body in front of a fence
## still takes the full round.
static func keep_before(shooter: Object, along: float) -> float:
	var left := 1.0
	for hit in last_hits:
		if not bool(hit.get("penetrated", false)):
			continue
		var at: Vector3 = hit.get("position", last_from)
		if (at - last_from).dot(last_dir) + 0.001 < along:
			left *= float(hit.get("keep", 1.0))
	if is_instance_valid(shooter) and shooter is Node:
		(shooter as Node).set_meta(KEEP_META, left)
	return left


## What the cover closer than `along` metres took out of the round.
static func used_before(along: float) -> float:
	var sum := 0.0
	for hit in last_hits:
		if bool(hit.get("penetrated", false)) and ((hit["position"] as Vector3) - last_from).dot(last_dir) + 0.001 < along:
			sum += float(hit.get("cost", 0.0))
	return sum


## After glass has already been skipped, walk any remaining thin cover and remember how
## much damage is left. Returns the wall that finally stops the round, or empty.
static func continue_shot(shooter: Node, from: Vector3, dir: Vector3, reach: float, wall: Dictionary, glass: Array[Dictionary] = []) -> Dictionary:
	last_hits = []
	used = 0.0
	if is_instance_valid(shooter):
		shooter.set_meta(KEEP_META, 1.0)
		shooter.set_meta(RICOCHET_META, false)
	if not is_instance_valid(shooter) or not shooter.is_inside_tree():
		return wall
	var space: PhysicsDirectSpaceState3D = shooter.get_world_3d().direct_space_state
	var weapon := String(shooter.get("weapon"))
	var caliber: int = PenetrationSolver.caliber_of(weapon)
	var damage := 1.0
	var budget: float = PenetrationSolver.budget_of(caliber) * cuts - worn
	var skip: Array[RID] = _skip_of(shooter, glass)
	var heading := dir.normalized()
	last_hits = []
	last_from = from
	last_dir = heading
	# Glass already stepped over still spends a little of the round.
	for pane in glass:
		var thick: float = PenetrationSolver.thickness_of(pane.get("collider"), pane.get("position", from), heading, MaterialClassifier.Surface.GLASS)
		var before := damage
		var verdict: Dictionary = PenetrationSolver.try_penetrate(caliber, MaterialClassifier.Surface.GLASS, thick, budget, damage)
		_present(shooter, pane.get("position", from), pane.get("normal", -heading), MaterialClassifier.Surface.GLASS, heading, false)
		if verdict["penetrated"]:
			used += float(verdict["cost"])
			budget = float(verdict["budget"])
			damage = float(verdict["damage"])
			last_hits.append({"position": pane.get("position", from), "penetrated": true, "keep": damage / maxf(before, 0.0001), "cost": float(verdict["cost"])})
	var hops := 0
	while hops < PenetrationSolver.MAX_SURFACES and not wall.is_empty():
		var collider: Object = wall.get("collider")
		var at: Vector3 = wall.get("position", from)
		var normal: Vector3 = wall.get("normal", -heading)
		var surface: int = MaterialClassifier.read(collider, normal)
		var thick: float = PenetrationSolver.thickness_of(collider, at, heading, surface)
		var before := damage
		var verdict: Dictionary = PenetrationSolver.try_penetrate(caliber, surface, thick, budget, damage)
		var went := bool(verdict["penetrated"])
		_present(shooter, at, normal, surface, heading, bool(verdict["ricochet"]) and not went)
		if not went:
			last_hits.append({"position": at, "penetrated": false, "keep": 1.0, "ricochet": bool(verdict["ricochet"])})
			if is_instance_valid(shooter):
				shooter.set_meta(KEEP_META, damage)
				shooter.set_meta(RICOCHET_META, bool(verdict["ricochet"]))
			return wall
		used += float(verdict["cost"])
		budget = float(verdict["budget"])
		damage = float(verdict["damage"])
		last_hits.append({"position": at, "penetrated": true, "keep": damage / maxf(before, 0.0001), "collider": collider, "carried": before, "cost": float(verdict["cost"])})
		if collider is Node and (collider as Node).has_method("shot_hit"):
			var struck := collider as Node
			if struck.is_in_group("vehicles") or struck.is_in_group("aircraft"):
				struck.shot_hit(damage, at)
			else:
				struck.shot_hit(damage)
		if wall.has("rid"):
			skip.append(wall["rid"])
		var exit_at: Vector3 = PenetrationSolver.exit_point(space, collider, at, heading, thick, skip, 1)
		heading = PenetrationSolver._scatter(heading, float(MaterialClassifier.stats(surface)["scatter"]))
		var start := exit_at + heading * PenetrationSolver.SKIN
		var query := PhysicsRayQueryParameters3D.create(start, from + dir * reach, 1)
		query.exclude = skip
		wall = space.intersect_ray(query)
		hops += 1
	if is_instance_valid(shooter):
		shooter.set_meta(KEEP_META, damage)
	return wall


static func present_hit(host: Node, at: Vector3, normal: Vector3, collider: Object, incoming: Vector3, ricochet: bool = false) -> void:
	var surface: int = MaterialClassifier.read(collider, normal)
	_present(host, at, normal, surface, incoming, ricochet)


static func _present(host: Node, at: Vector3, normal: Vector3, surface: int, incoming: Vector3, ricochet: bool) -> void:
	var manager: BallisticsManager = active
	if manager == null and is_instance_valid(host):
		manager = _find(host)
	if manager == null:
		return
	if manager.fx:
		manager.fx.burst(host, at, normal, surface, incoming, ricochet)
	if manager.audio:
		manager.audio.play(surface, at, ricochet)


static func _find(host: Node) -> BallisticsManager:
	var tree := host.get_tree()
	if tree == null:
		return null
	var found := tree.root.find_child("Ballistics", true, false)
	return found as BallisticsManager if found is BallisticsManager else null


static func _skip_of(shooter: Node, glass: Array[Dictionary]) -> Array[RID]:
	var skip: Array[RID] = []
	if shooter is CollisionObject3D:
		skip.append((shooter as CollisionObject3D).get_rid())
	var ride: Variant = shooter.get("ride_vehicle")
	if is_instance_valid(ride) and ride is CollisionObject3D:
		skip.append(ride.get_rid())
	if shooter.has_method("combat_targets"):
		for node in shooter.combat_targets():
			if node is CollisionObject3D:
				skip.append(node.get_rid())
	for pane in glass:
		if pane.has("rid"):
			skip.append(pane["rid"])
	return skip
