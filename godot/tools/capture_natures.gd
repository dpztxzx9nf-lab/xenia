extends "res://tools/capture_limbs.gd"
## Every nature on foot, from the front and from the side:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/capture_natures.tscn -- --out=DIR

const Nature := preload("res://scripts/zombie_nature.gd")


## The first number that gives this nature.
func number_of(sort: int, kind := 0, after := 0) -> int:
	var id := after
	while Nature.of(id, kind, 0) != sort:
		id += 1
	return id


func _physics_process(delta: float) -> void:
	for one in still:
		if is_instance_valid(one):
			one.global_position -= one.global_basis.z * float(one.get_meta(&"pace", 0.0)) * delta


func _run() -> void:
	var words := OS.get_cmdline_user_args()
	var runs := "--run" in words
	var sorts: Array = [1, 6, 4] if runs else range(Nature.Sort.size())
	var aside := "--side" in words
	for i in sorts.size():
		var one := zombie(Vector3(-3.8 + i * 0.95, 0, -2), number_of(sorts[i], int(runs), i * 40), int(runs))
		one.rotation.y = PI * (0.5 if aside else 1.0)
	look(Vector3(0, 1.4, 6.6), Vector3(0, 0.95, 0))
	await wait(1.2)
	await shoot("stand")
	for one in still:
		one.set_meta(&"pace", (4.9 if runs else 2.2) * one.nature.pace)
	await wait(1.0)
	var at: float = still[4 if not runs else 1].position.x
	for k in 8:
		if aside:
			at = still[4 if not runs else 1].position.x
			look(Vector3(at, 1.3, 6.0), Vector3(at, 0.95, -2))
		for one in still:
			one.humanoid.watch = Vector3(3, 1.5, 4) if k > 4 else Vector3.INF
		await shoot("walk%02d" % k)
		await wait(0.15)
