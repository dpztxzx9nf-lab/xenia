extends "res://tools/qa_tunnel_transit.gd"
## Dogs on the pods: they get in with their person, ride in the cabin and get out again, without a
## skip on any drawn frame. One dog, a whole pack, a change of mind, one told to stay.
## qa_dog_pods_net.gd has a friend's.
## godot --headless --path godot res://tools/qa_dog_pods.tscn -- --no-signin
## Add --part=one, pack, mind or stay to run one part, and --out=<folder> for stills, with a screen.

const Dog := preload("res://scripts/wildlife/companion_dog.gd")
const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const WildSave := preload("res://scripts/wildlife/wildlife_save.gd")
const SAVE := "user://qa_dog_pods.json"
const SKIP := 0.45  # Metres between two drawn frames that no dog can run.

var w: Node3D
var out := ""
var _was: Dictionary[Node3D, Vector3] = {}
var _was_by: Node3D
var _watched: Array = []
## What was seen since watch() began: {skips, worst, far, outside}.
var seen := {}


func _ready() -> void:
	Engine.max_fps = 120
	process_priority = 1000
	Climate.hold(1.4)
	WildSave.path = SAVE
	_wipe()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = out == ""
	Save.path = "user://qa_dog_pods_vaults.json"
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	await ticks(30)
	net = p.get_node("TunnelTransit")
	w = p.get_node("Wildlife")
	w.load_state({})
	w._loose = false
	for part: String in ["one", "pack", "mind", "stay"]:
		if _part(part):
			await call("_check_" + part)
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path: String in [SAVE, "user://qa_dog_pods_vaults.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func own(breed: String, off: Vector3, soul := 7) -> Dog:
	var dog := Dog.new()
	dog.soul = soul
	dog.order = Dog.Order.FOLLOW
	dog.setup(w, breed, w.to_local(p.player.global_position) + off, 0.0)
	dog.dog_name = Breeds.name_for(breed, soul, w.crew.names())
	w.add_child(dog)
	w._take_on(dog)
	return dog


func only(breeds: Array) -> Array[Dog]:
	for dog: Node3D in w.pack:
		if is_instance_valid(dog):
			dog.queue_free()
	w.pack.clear()
	_watched = []
	await ticks(2)
	var made: Array[Dog] = []
	var back: Vector3 = w.player_view() * -1.0
	for i in breeds.size():
		made.append(own(breeds[i], back * (1.6 + 0.7 * (i / 2)) + back.cross(Vector3.UP) * (0.7 if i % 2 else -0.7), 7 + i))
	return made


## The pod that the player is in and that drives, or none.
func _moving() -> Node3D:
	return net._ridden if net.leg == Transit.Leg.RIDING else null


## Look at the dogs on every drawn frame for as long as `going` says, after everybody has moved. Places
## count against the pod while it drives, since that is what the eye goes by.
func watch(dogs: Array, going: Callable, most := 40.0) -> void:
	seen = {"skips": 0, "worst": 0.0, "far": 0.0, "outside": 0, "frames": 0}
	_was.clear()
	_watched = dogs
	var until := Time.get_ticks_msec() + most * 1000.0
	while going.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_watched = []


func _process(delta: float) -> void:
	if _watched.is_empty():
		return
	var pod := _moving()
	if pod != _was_by:
		_was.clear()
		_was_by = pod
	seen["frames"] += 1
	for dog: Node3D in _watched:
		var at: Vector3 = p.zone.to_local(dog.global_position) if pod == null else pod.get_global_transform_interpolated().affine_inverse() * dog.global_position
		if _was.has(dog):
			var step := at.distance_to(_was[dog])
			# A slow frame is a long step for anybody.
			if step > maxf(SKIP, delta * 14.0):
				seen["skips"] += 1
			seen["worst"] = maxf(seen["worst"], step)
		_was[dog] = at
		if pod:
			seen["far"] = maxf(seen["far"], at.length())
			if absf(at.x) > 1.15 or absf(at.z) > 3.0 or absf(at.y) > 0.3:
				seen["outside"] += 1


func still(title: String) -> void:
	if out == "":
		return
	# Nothing is drawn between stills, which is most of the time that this takes without a graphics card.
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	print("WROTE ", title)


func _trip(titled: String, i: int, in_hub: bool, breeds: Array) -> void:
	await _stand_at(i, in_hub)
	var dogs := await only(breeds)
	await ticks(30)
	await turn_to(net._zone.global_transform * Sites.bay_of(i, in_hub) * net.DOORS.get_center())
	watch(dogs, func() -> bool: return net.leg != Transit.Leg.RIDING, 12.0)
	await tap("interact")
	await settled(func() -> bool: return net.leg == Transit.Leg.RIDING, 12.0)
	await get_tree().process_frame
	ok("%s: no dog skips while they get in" % titled, seen["skips"] == 0, seen)
	var ride := func() -> bool: return net.leg == Transit.Leg.RIDING
	if out != "":
		_shoot_ride(titled)
	await watch(dogs, ride)
	ok("%s: every dog is in the pod for the whole ride" % titled, seen["frames"] > 60 and seen["outside"] == 0 and seen["far"] < 3.2, seen)
	ok("%s: and keeps its place in it" % titled, seen["skips"] == 0, seen)
	watch(dogs, func() -> bool: return true, 9.0)
	await settled(func() -> bool: return not net.busy)
	await _walk_to(Sites.bay_of(i, not in_hub) * Vector3(0, 0, -4.5))
	ok("%s: they all get out after them" % titled, await settled(func() -> bool: return dogs.all(func(dog: Dog) -> bool: return (Sites.bay_of(i, not in_hub).affine_inverse() * p.zone.to_local(dog.global_position)).z < 0.3), 8.0), dogs.map(func(dog: Dog) -> Vector3: return Sites.bay_of(i, not in_hub).affine_inverse() * p.zone.to_local(dog.global_position)))
	await ticks(60)
	ok("%s: without a skip" % titled, seen["skips"] == 0, seen)
	ok("%s: on the floor, and near them" % titled, dogs.all(func(dog: Dog) -> bool: return dog.position.distance_to(w.here) < 9.0 and absf(dog.position.y - w.here.y) < 0.25 and absf(dog.rotation.x) < 0.1), dogs.map(func(dog: Dog) -> Vector3: return dog.position - w.here))
	await still(titled.replace(" ", "_") + "_out")


# Over the shoulder, and then with their own eyes, looking along the cabin.
func _shoot_ride(titled: String) -> void:
	await get_tree().create_timer(2.5).timeout
	p.player.camera_rig.pitch = -0.3
	await still(titled.replace(" ", "_") + "_ride")
	p.player.camera_rig.yaw += PI * 0.8
	await still(titled.replace(" ", "_") + "_ride_back")
	Input.action_press("toggle_camera_view")
	await get_tree().create_timer(0.1).timeout
	Input.action_release("toggle_camera_view")
	await get_tree().create_timer(0.6).timeout
	p.player.camera_rig.pitch = -0.5
	await still(titled.replace(" ", "_") + "_ride_eyes")


func _check_one() -> void:
	await _trip("one dog out", Sites.by_id("main_town"), true, ["lab"])
	await _trip("one dog back", Sites.by_id("main_town"), false, ["shepherd"])


func _check_pack() -> void:
	await _trip("a pack out", Sites.by_id("trail_camp"), true, ["lab", "rottweiler", "terrier", "greyhound"])
	await _trip("a pack back", Sites.by_id("trail_camp"), false, ["husky", "collie", "bloodhound", "pointer"])


func _in_pod(dog: Dog, i: int, in_hub: bool) -> bool:
	return Sites.in_pod(i, in_hub, p.zone.to_local(dog.global_position))


## In and out on foot with no ride at all, and out again with the key before the doors shut.
func _check_mind() -> void:
	var i := Sites.by_id("main_town")
	await _stand_at(i, true)
	var dogs := await only(["lab", "terrier"])
	await ticks(30)
	watch(dogs, func() -> bool: return true, 40.0)
	await _walk_to(Sites.bay_of(i, true) * Vector3(0, 0, 4.6))
	ok("they come along into a pod that only stands there", await settled(func() -> bool: return dogs.all(func(dog: Dog) -> bool: return dog.ride != null and _in_pod(dog, i, true)), 6.0), dogs.map(func(dog: Dog) -> bool: return dog.ride != null))
	await _walk_to(Sites.bay_of(i, true) * Vector3(0, 0, -5.0))
	ok("and out of it again", await settled(func() -> bool: return dogs.all(func(dog: Dog) -> bool: return dog.ride == null and not _in_pod(dog, i, true)), 8.0), dogs.map(func(dog: Dog) -> Vector3: return p.zone.to_local(dog.global_position)))
	await _stand_at(i, true)
	await ticks(60)
	await tap("interact")
	ok("they get in", await settled(func() -> bool: return dogs.any(func(dog: Dog) -> bool: return dog.ride != null), 3.0))
	net._get_off()
	net._step_out()
	ok("they turn round with somebody who steps out", await settled(func() -> bool: return dogs.all(func(dog: Dog) -> bool: return dog.ride == null and not _in_pod(dog, i, true)), 8.0) and net.leg == Transit.Leg.NONE, [net.leg, dogs.map(func(dog: Dog) -> bool: return dog.ride != null)])
	await settled(func() -> bool: return net.runs.is_empty(), 25.0)
	_watched = []
	ok("all without a skip", seen["skips"] == 0, seen)


## One told to stay does so, and comes when it is called from the other end. One that is down is left.
func _check_stay() -> void:
	var i := Sites.by_id("trail_camp")
	await _stand_at(i, true)
	var dogs := await only(["lab", "shepherd"])
	dogs[0].order = Dog.Order.STAY
	dogs[0].home = dogs[0].position
	var was: Vector3 = dogs[0].position
	await ticks(30)
	await tap("interact")
	await settled(func() -> bool: return net.leg == Transit.Leg.RIDING, 12.0)
	await settled(func() -> bool: return not net.busy, 25.0)
	ok("one told to stay is where it was", dogs[0].ride == null and dogs[0].position.distance_to(was) < 1.0, dogs[0].position - was)
	ok("the other one came", dogs[1].ride != null or dogs[1].position.distance_to(w.here) < 8.0, dogs[1].position - w.here)
	await _walk_to(Sites.bay_of(i, false) * Vector3(0, 0, -5.0))
	await settled(func() -> bool: return dogs[1].ride == null, 8.0)
	dogs[0].order = Dog.Order.FOLLOW
	ok("called from there, it gets to them", await settled(func() -> bool: return dogs[0].position.distance_to(w.here) < 12.0, 20.0), dogs[0].position - w.here)
	ok("and not on the rails", not w.on_rails(dogs[0].position), dogs[0].position)
