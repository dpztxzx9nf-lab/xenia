extends "res://tools/qa_open_world.gd"
## Looks for room for the battery rack and the steel store at every holdout, and prints the tables
## for holdout_sites.gd. Run it again when a place is laid out anew.
## `--only=a,b` looks at those places, `--far` lets the store stand further off.
## godot --headless --path godot res://tools/find_team_spots.tscn -- --no-signin

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Mesh3 := preload("res://scripts/poi_holdouts/team_mesh.gd")


func _ready() -> void:
	Engine.max_fps = 0
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	clear_all()
	var hold: Node = p.get_node("PoiHoldouts")
	for each: Node in hold.view.racks + hold.view.stores:
		each.process_mode = Node.PROCESS_MODE_DISABLED
		each.collision_layer = 0
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	var reach := 19.0 if "--far" in OS.get_cmdline_user_args() else 13.0
	var racks := ""
	var stores := ""
	for i in Sites.count():
		if only != "" and String(Sites.pad_of(i)) not in only.split(","):
			continue
		put(Sites.stand_of(i) + Vector3(0.4, 0.2, 1.4))
		await ticks(90)
		var store := _best(i, Mesh3.STORE, 4.5, reach, Vector3.INF)
		var rack := _best(i, Mesh3.RACK, 15.0, 26.0, store[1])
		if store[0].is_empty() or rack[0].is_empty():
			print("NONE for ", Sites.pad_of(i), " store ", store, " rack ", rack)
		stores += "\t&\"%s\": %s,\n" % [Sites.pad_of(i), store[0]]
		racks += "\t&\"%s\": %s,\n" % [Sites.pad_of(i), rack[0]]
		print(Sites.pad_of(i), " store ", store, " rack ", rack)
	print("RACKS\n", racks, "STORES\n", stores)
	get_tree().quit()


## [[x, z, yaw] from the generator, where that is, score].
func _best(i: int, size: Vector3, least: float, most: float, not_at: Vector3) -> Array:
	var frame := Sites._post_frame(i) * Transform3D(Basis.IDENTITY, Sites.POST_AT) if Sites.is_post(i) else Transform3D(Basis.IDENTITY, Sites.stand_of(i))
	var stand := Sites.stand_of(i)
	var best: Array = []
	var found := Vector3.INF
	var top := -INF
	for x in range(-int(most) * 2, int(most) * 2 + 1):
		for z in range(-int(most) * 2, int(most) * 2 + 1):
			var off := Vector3(x * 0.5, 0, z * 0.5)
			if off.length() < least or off.length() > most:
				continue
			for quarter in 4:
				var turn := Basis(Vector3.UP, quarter * PI * 0.5)
				var ahead := turn.z
				var facing := ahead.dot(-off.normalized())
				if facing < -0.1:
					continue
				var at := frame * Transform3D(turn, off)
				at.origin.y = Places.height_at(at.origin.x, at.origin.z)
				var up := _floor(at.origin)  # A yard's slab lies over the land.
				if is_nan(up):
					continue
				at.origin.y += up
				# Not behind the store either.
				if not_at.is_finite() and absf(wrapf(Vector2(at.origin.x - stand.x, at.origin.z - stand.z).angle() - Vector2(not_at.x - stand.x, not_at.z - stand.z).angle(), -PI, PI)) < 0.5:
					continue
				if absf(at.origin.y - stand.y) > 1.6 or not_at.is_finite() and not_at.distance_to(at.origin) < 9.0 or not "--paved" in OS.get_cmdline_user_args() and p._paved(p.zone.to_global(at.origin)):
					continue
				if not _fits(at, size):
					continue
				var front := at * Vector3(0, 0.05, size.z * 0.5 + 0.9)
				if not Ways._ground(front, p.zone).is_finite() or not Ways._lane(front, stand, 1.7, p.zone):
					continue
				var score := facing * 2.0 + (4.0 if _backed(at, size) else 0.0) - absf(off.length() - (8.0 if most < 20.0 else 21.0)) * 0.25
				if score > top:
					top = score
					best = [snappedf(off.x, 0.1), snappedf(off.z, 0.1), quarter * 90.0, snappedf(up, 0.01)]
					found = at.origin
	return [best, found, snappedf(top, 0.01)]


## Level, under the sky, with nothing in it and room to walk up to its front.
func _fits(at: Transform3D, size: Vector3) -> bool:
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			var corner := at * Vector3(x * size.x, 0, z * size.z)
			if not absf(Places.height_at(corner.x, corner.z) + _floor(corner) - at.origin.y) < 0.07:
				return false
	return not _touches(at * Transform3D(Basis.IDENTITY, Vector3(0, 0.3 + size.y * 0.5, 0.75)), Vector3(size.x + 0.5, size.y - 0.2, size.z + 1.6))


## How far the floor under the sky lies over the land there, or NAN where something stands.
func _floor(at: Vector3) -> float:
	var land := Places.height_at(at.x, at.z)
	var from := Vector3(at.x, land + 40.0, at.z)
	var down := PhysicsRayQueryParameters3D.create(p.zone.to_global(from), p.zone.to_global(from + Vector3.DOWN * 41.0), 1)
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(down)
	if hit.is_empty():
		return NAN
	var up: float = p.zone.to_local(hit["position"]).y - land
	return up if absf(up) < 0.25 else NAN


func _touches(at: Transform3D, size: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var look := PhysicsShapeQueryParameters3D.new()
	look.shape = box
	look.collision_mask = 1
	look.exclude = [p.player.get_rid()]
	look.transform = p.zone.global_transform * at
	return not p.get_world_3d().direct_space_state.intersect_shape(look, 1).is_empty()


## Something tall stands right behind it.
func _backed(at: Transform3D, size: Vector3) -> bool:
	var from: Vector3 = p.zone.global_transform * (at * Vector3(0, 1.3, -size.z * 0.5))
	var to: Vector3 = p.zone.global_transform * (at * Vector3(0, 1.3, -size.z * 0.5 - 0.9))
	return not p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()
