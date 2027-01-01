class_name PenetrationSolver
extends RefCounted
## One hitscan through thin cover. Each penetrable face spends caliber budget and damage,
## then the ray starts again just past the exit so a body behind a fence can still be hit.

enum Caliber { PISTOL_SMG, SHOTGUN_PELLET, ASSAULT_RIFLE, SNIPER_HIGH_CAL }

const CALIBER_NAMES: Array[String] = ["PISTOL_SMG", "SHOTGUN_PELLET", "ASSAULT_RIFLE", "SNIPER_HIGH_CAL"]
## Metres of cover the round can spend, scaled by each material's resist.
const BUDGET := {
	Caliber.PISTOL_SMG: 0.20,
	Caliber.SHOTGUN_PELLET: 0.11,
	Caliber.ASSAULT_RIFLE: 0.55,
	Caliber.SNIPER_HIGH_CAL: 1.05,
}
const MAX_SURFACES := 6
const SKIN := 0.012
const MAX_THICK := 2.4

const Surface := MaterialClassifier.Surface


static func caliber_of(weapon: String) -> int:
	var gun := Weapons.spec(weapon)
	if gun.is_empty():
		return Caliber.ASSAULT_RIFLE
	if int(gun.get("pellets", 1)) > 1:
		return Caliber.SHOTGUN_PELLET
	var sound := String(gun.get("sound", ""))
	if sound in ["pistol", "pistol_heavy", "smg"]:
		return Caliber.PISTOL_SMG
	if float(gun.get("range", 0.0)) >= 100.0 or weapon in ["svch", "bolt", "cal50"] or gun.get("pierces", false):
		return Caliber.SNIPER_HIGH_CAL
	return Caliber.ASSAULT_RIFLE


static func budget_of(caliber: int) -> float:
	return float(BUDGET.get(caliber, BUDGET[Caliber.ASSAULT_RIFLE]))


## Full trace from `from` along `dir`. `exclude` is a list of RIDs the ray must ignore.
static func fire(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float, caliber: int, damage: float, exclude: Array[RID] = [], mask: int = 1) -> Dictionary:
	dir = dir.normalized()
	var budget := budget_of(caliber)
	var left := damage
	var travelled := 0.0
	var origin := from
	var heading := dir
	var skip: Array[RID] = exclude.duplicate()
	var hits: Array[Dictionary] = []
	var passed := 0
	var stop := {}
	var ricochet := false
	while passed <= MAX_SURFACES and travelled < reach - 0.001:
		var query := PhysicsRayQueryParameters3D.create(origin, from + dir * reach, mask)
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var at: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		var collider: Object = hit["collider"]
		var surface := MaterialClassifier.read(collider, normal)
		var thick := thickness_of(collider, at, heading, surface)
		var row := {
			"position": at,
			"normal": normal,
			"collider": collider,
			"rid": hit.get("rid", RID()),
			"surface": surface,
			"thickness": thick,
			"damage_before": left,
			"penetrated": false,
			"ricochet": false,
			"exit": at,
		}
		var verdict := try_penetrate(caliber, surface, thick, budget, left)
		row["penetrated"] = verdict["penetrated"]
		row["ricochet"] = verdict["ricochet"]
		if not verdict["penetrated"]:
			row["damage_after"] = left
			hits.append(row)
			stop = hit
			ricochet = bool(verdict["ricochet"])
			break
		var exit_at := exit_point(space, collider, at, heading, thick, skip, mask)
		row["exit"] = exit_at
		budget = float(verdict["budget"])
		left = float(verdict["damage"])
		row["damage_after"] = left
		hits.append(row)
		passed += 1
		if hit.has("rid"):
			skip.append(hit["rid"])
		heading = _scatter(heading, float(MaterialClassifier.stats(surface)["scatter"]))
		origin = exit_at + heading * SKIN
		travelled = (origin - from).dot(dir)
		stop = {}
	var end: Vector3 = stop.get("position", from + dir * reach)
	return {
		"hits": hits,
		"stop": stop,
		"end": end,
		"penetrated": passed > 0,
		"surfaces": passed,
		"ricochet": ricochet,
		"damage_before": damage,
		"damage": left,
		"budget": budget,
		"direction": heading,
		"caliber": caliber,
	}


static func try_penetrate(caliber: int, surface: int, thickness: float, budget: float, damage: float) -> Dictionary:
	var info: Dictionary = MaterialClassifier.stats(surface)
	var ricochet := bool(info["ricochet"]) and surface in [Surface.SHEET_METAL, Surface.REINFORCED_STEEL]
	if not bool(info["penetrable"]) or surface == Surface.REINFORCED_STEEL or surface == Surface.CONCRETE or surface == Surface.DIRT or surface == Surface.FLESH:
		return {"penetrated": false, "ricochet": ricochet or surface == Surface.REINFORCED_STEEL, "budget": budget, "damage": damage}
	var cost := float(info["resist"]) * maxf(thickness, 0.008)
	if cost > budget + 0.0001:
		return {"penetrated": false, "ricochet": ricochet, "budget": budget, "damage": damage}
	var keep := float(info["keep"])
	# A thicker sheet spends more of the round than the listed share alone.
	keep *= clampf(1.0 - 0.35 * (cost / maxf(budget_of(caliber), 0.01)), 0.45, 1.0)
	return {
		"penetrated": true,
		"ricochet": false,
		"budget": budget - cost,
		"damage": damage * keep,
		"cost": cost,
	}


static func thickness_of(collider: Object, hit: Vector3, dir: Vector3, surface: int) -> float:
	if is_instance_valid(collider) and collider is Node and (collider as Node).has_meta(&"surface_thickness"):
		return maxf(float((collider as Node).get_meta(&"surface_thickness")), 0.008)
	var measured := _shape_thickness(collider, hit, dir)
	if measured > 0.008:
		return measured
	return float(MaterialClassifier.stats(surface)["thickness"])


static func exit_point(space: PhysicsDirectSpaceState3D, collider: Object, entry: Vector3, dir: Vector3, thickness: float, skip: Array[RID], mask: int) -> Vector3:
	var far := entry + dir * (thickness + 0.45)
	var query := PhysicsRayQueryParameters3D.create(far, entry - dir * 0.02, mask)
	var others: Array[RID] = skip.duplicate()
	query.exclude = others
	var back := space.intersect_ray(query)
	if not back.is_empty() and back.get("collider") == collider:
		return back["position"]
	return entry + dir * thickness


static func _shape_thickness(collider: Object, hit: Vector3, dir: Vector3) -> float:
	if not is_instance_valid(collider) or not collider is CollisionObject3D:
		return -1.0
	var body := collider as CollisionObject3D
	var best := INF
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		var xf := body.global_transform * body.shape_owner_get_transform(owner_id)
		for i in body.shape_owner_get_shape_count(owner_id):
			var shape := body.shape_owner_get_shape(owner_id, i)
			var span := _span(shape, xf, hit, dir)
			if span > 0.008:
				best = minf(best, span)
	return best if best < INF else -1.0


static func _span(shape: Shape3D, xf: Transform3D, hit: Vector3, dir: Vector3) -> float:
	if shape is BoxShape3D:
		var box := shape as BoxShape3D
		var local_hit := xf.affine_inverse() * hit
		var local_dir := (xf.basis.inverse() * dir).normalized()
		var half := box.size * 0.5
		var t_exit := MAX_THICK
		for axis in 3:
			var d: float = local_dir[axis]
			if absf(d) < 0.0008:
				continue
			var face: float = half[axis] if d > 0.0 else -half[axis]
			var t: float = (face - local_hit[axis]) / d
			if t > 0.001:
				t_exit = minf(t_exit, t)
		return t_exit if t_exit < MAX_THICK else -1.0
	if shape is SphereShape3D:
		return (shape as SphereShape3D).radius * 2.0
	if shape is CapsuleShape3D:
		return (shape as CapsuleShape3D).radius * 2.0
	if shape is CylinderShape3D:
		return (shape as CylinderShape3D).radius * 2.0
	return -1.0


static func _scatter(dir: Vector3, amount: float) -> Vector3:
	if amount <= 0.0001:
		return dir
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var side := dir.cross(up).normalized()
	var lift := side.cross(dir).normalized()
	return (dir + side * randf_range(-amount, amount) + lift * randf_range(-amount, amount)).normalized()
