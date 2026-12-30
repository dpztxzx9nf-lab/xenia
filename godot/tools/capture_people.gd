extends "res://tools/capture_limbs.gd"
## Everybody who may turn up as a walker, side by side and from close by:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/capture_people.tscn -- --out=DIR

const Human := preload("res://scripts/zombie_human.gd")


func _number_of(look: int) -> int:
	var id := 40
	while Zombie.look_for(0, id, 0) != look:
		id += 1
	return id


func _run() -> void:
	var looks: Array = Zombie.LOOKS[0]
	for i in looks.size():
		var one := zombie(Vector3((i - 5.5) * 0.95, 0, 0), _number_of(looks[i]), 0)
		one.rotation.y = PI
	await wait(1.2)
	for i in 2:
		look(Vector3(-2.85 + i * 5.7, 1.25, 4.6), Vector3(-2.85 + i * 5.7, 0.95, 0))
		await shoot("row%d" % i)
	for i in looks.size():
		var at := still[i].humanoid.head_position() as Vector3
		look(at + Vector3(0.25, 0.0, 1.15), at + Vector3(0, -0.12, 0))
		await shoot("face_%02d_%s" % [i, (Human.Look.keys()[looks[i]] as String).to_lower()])
