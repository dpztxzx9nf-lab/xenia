extends "res://tools/capture_limbs.gd"
## A few of them round something to eat, from the side and from the front:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/capture_feeding.tscn -- --out=DIR

const RaiderMesh := preload("res://scripts/raiders/raider_mesh.gd")
const Meals := preload("res://scripts/zombie_meals.gd")


func _run() -> void:
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps.
	var body := Node3D.new()
	body.set_script(preload("res://scripts/mockup_human.gd"))
	body.rotation.y = 0.9
	body.position = Vector3(0, 0, -0.5)
	add_child(body)
	body.setup(true, true, "drift", RaiderMesh.outfit(0, 3)["skin"])
	RaiderMesh.dress(body, 0, 3)
	body.set_downed(true)
	await wait(3.0)
	var bones: Skeleton3D = body._dst
	var meal := Meals.lay(Vector3.ZERO, 1000.0, body, func() -> Array:
		return ["Head", "foot_l"].map(func(bone: String) -> Vector3: return bones.global_transform * bones.get_bone_global_pose(bones.find_bone(bone)).origin))
	body.position -= meal.place().slide(Vector3.UP)
	for i in 4:
		var at := Meals.seat_at(meal, i)
		var one := zombie(at, 101 + i * 7, 0)
		one.look_at(Meals.faces(meal, i) * Vector3(1, 0, 1) + Vector3.UP * at.y)
		one.rotation.x = 0.0
		one.feeding = true
		one.humanoid.feeding = true
	var alone := zombie(Vector3(2.4, 0, 0), 101, 0)
	alone.rotation.y = PI * 0.5
	alone.humanoid.feeding = true
	var looks := zombie(Vector3(3.6, 0, 0), 113, 0)
	looks.rotation.y = PI * 0.8
	looks.humanoid.feeding = true
	await wait(1.5)
	for k in 4:
		looks.humanoid.watch = Vector3(3.0, 1.6, 6.0)
		look(Vector3(1.6, 1.5, 4.6), Vector3(1.3, 0.55, 0))
		await shoot("feed%d" % k)
		await wait(0.45)
	look(Vector3(-2.6, 1.9, 2.2), Vector3(0, 0.3, 0))
	await shoot("feed_side")
