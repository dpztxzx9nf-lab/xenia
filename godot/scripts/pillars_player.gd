extends "res://scripts/player.gd"
## Match-only hooks; the shared player and MMO scene remain unchanged.
var gear: Node3D

func take_damage(amount: float) -> void:
	if health <= 0.0 or amount <= 0.0:
		return
	var armor := maxf(0.0, float(get_meta("pillar_armor", 0.0)))
	var absorbed := minf(armor, amount)
	set_meta("pillar_armor", armor - absorbed)
	if amount > absorbed:
		super.take_damage(amount - absorbed)
	else:
		hurt_flash = 0.10
		_report_hurt(amount)


func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not match_controls_locked and int(get_meta("pillar_traverse_until", 0)) > now and not dying:
		# The equipment component exclusively moves this body for the short transfer.
		if humanoid:
			humanoid.animate(delta, 0.0, false, false, false, not weapon.is_empty())
		return
	super._physics_process(delta)
	if int(get_meta("pillar_slow_until", 0)) > now:
		var horizontal := velocity.slide(Vector3.UP).limit_length(2.0)
		velocity = horizontal + Vector3.UP * velocity.y


func _tick_combat(delta: float) -> void:
	if int(get_meta("pillar_flash_until", 0)) > Time.get_ticks_msec():
		return
	super._tick_combat(delta)



func _shot_end(best: Node, from: Vector3, dir: Vector3, reach: float) -> Vector3:
	if best == null and not _wall_hit.is_empty() and is_instance_valid(gear):
		var wall := _wall_hit["collider"] as Node
		if is_instance_valid(wall) and wall.is_in_group("pillar_cover"):
			gear.hurt_cover(wall, float(Weapons.spec(weapon).get("damage", 0.0)) * damage_scale)
	return super._shot_end(best,from,dir,reach)
