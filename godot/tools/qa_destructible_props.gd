extends "res://tools/qa_open_world.gd"
## Fuel barrels, glass and wooden fences of the open world, played alone: a shot or a swing
## lights a barrel, the blast chains, hurts and is heard far off, glass and fences give way
## and leave no collider behind.
## godot --headless --path godot res://tools/qa_destructible_props.tscn -- --no-signin

const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const Props := preload("res://scripts/world_gen/interactive_props/world_interactive_props.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	await _check_barrels()
	await _check_glass()
	await _check_fences()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func shoot(from: Vector3, at: Vector3, weapon := "m4") -> Node:
	p.player.equip_weapon(weapon)
	var gun: Dictionary = Weapons.spec(weapon)
	var dir: Vector3 = (at - from).normalized()
	var best: Node = p.player._pick_combat_target(from, dir, float(gun["range"]), float(gun["aim"]))
	if best is Barrel:
		p.player._hurt_combat_target(best, float(gun["damage"]), p.player._picked_zone)
	elif best is Pane or best is Fence:
		best.strike(at, dir, float(gun["damage"]), &"shot")
	elif best:
		p.player._hurt_combat_target(best, float(gun["damage"]), p.player._picked_zone)
	elif best == null:
		var wall: Dictionary = p.player._world_hit(from, dir, float(gun["range"]))
		var thing: Object = wall.get("collider")
		if thing is Pane or thing is Fence:
			thing.strike(wall["position"], dir, float(gun["damage"]), &"shot")
			return thing
	return best


## Stand in a prop's own frame and look at it, as qa_no_fake_props.gd does.
func stand(thing: Node3D, x: float, z: float) -> void:
	put(p.no_fake.to_local(thing.global_transform * Vector3(x, 0.25, z)))
	face((thing.global_position - p.player.global_position).slide(Vector3.UP))
	p.player.camera_rig.pitch = 0.0
	await ticks(8)


func _stand_up() -> void:
	if p.player.dying and p.player.has_method("revive"):
		p.player.revive(100.0)
	p.player.dying = false
	p.player.health = 100.0
	p.player.armor = 0.0
	p.player.world_shield = 0.0


func heard_crash(at: Vector3, by: Node3D) -> bool:
	var found: WorldStimuli.Stimulus = WorldStimuli.strongest(at)
	return found != null and found.source == by.get_instance_id() and found.kind in [WorldStimuli.Kind.CRASH, WorldStimuli.Kind.FLARE, WorldStimuli.Kind.GLOW]


func meets(thing: Node3D, from: Vector3, to: Vector3) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(thing.global_transform * from, thing.global_transform * to, 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func _check_barrels() -> void:
	var first: Barrel = p.props.barrels[0]
	var pair: Array = p.props.barrels.filter(func(barrel: Barrel) -> bool: return barrel.spot.distance_to(first.spot) < 2.0)
	put(first.spot + Vector3(8.5, 0.3, 0.4))
	await until(func() -> bool: return first.grounded, 5.0)
	ok("a red fuel barrel stands at the gas station", first.grounded and first.is_in_group("barrels") and first.pad == &"main_street")
	ok("the camp has its own barrels", p.props.barrels.any(func(barrel: Barrel) -> bool: return barrel.pad == &"camp"))
	var eye: Vector3 = p.player.global_position + Vector3.UP * 1.5
	var hit: Node = shoot(eye, first.aim_center())
	ok("the first rifle shot lights it and it holds", hit is Barrel and hit.health > 0.0 and hit.leaking > 0.0 and not hit.dead, hit.health if hit else null)
	if hit == null:
		return
	shoot(eye, hit.aim_center())
	ok("the second shot sets the fuse", hit.health <= 0.0 and hit.fuse >= 0.0, hit.health)
	WorldStimuli.reset()
	await until(func() -> bool: return hit.dead, 1.0)
	ok("it goes off and leaves a husk", hit.dead and hit._husk.visible and not hit.is_in_group("barrels"))
	ok("the boom is a crash far off", heard_crash(hit.global_position + Vector3(40, 0, 0), hit), WorldStimuli.strongest(hit.global_position + Vector3(40, 0, 0)))
	var glow := false
	for noise: WorldStimuli.Stimulus in WorldStimuli.listed_sounds():
		if noise.kind == WorldStimuli.Kind.GLOW and noise.source == hit.get_instance_id():
			glow = true
	ok("and a light pulse", glow, WorldStimuli.count())
	var others: Array = pair.filter(func(barrel: Barrel) -> bool: return barrel != hit)
	ok("nearby barrels take the fuse", others.size() >= 1 and others.all(func(barrel: Barrel) -> bool: return barrel.fuse > 0.0 or barrel.dead), others.map(func(barrel: Barrel) -> float: return barrel.fuse))
	await until(func() -> bool: return others.all(func(barrel: Barrel) -> bool: return barrel.dead), 2.0)
	ok("and then go off too", others.all(func(barrel: Barrel) -> bool: return barrel.dead))
	for barrel: Barrel in pair:
		barrel.respawn()
	await ticks(4)
	# A swing, close enough to reach.
	var swung: Barrel = pair[0]
	put(p.props.to_local(swung.global_transform * Vector3(0.0, 0.25, 1.55)))
	face((swung.aim_center() - p.player.global_position).slide(Vector3.UP))
	var look: Vector3 = swung.aim_center() - p.player.global_position
	p.player.camera_rig.pitch = atan2(look.y, Vector2(look.x, look.z).length())
	await ticks(8)
	p.player.equip_weapon("crowbar")
	p.player._strike()
	ok("a swing lights a barrel", swung.health < Barrel.HEALTH and (swung.leaking > 0.0 or swung.dead or swung.fuse >= 0.0), [swung.health, p.player.global_position.distance_to(swung.global_position)])
	if not swung.dead and swung.fuse < 0.0:
		p.player._strike()
	put(swung.spot + Vector3(8.5, 0.3, 0.4))
	await until(func() -> bool: return swung.dead, 1.5)
	ok("a second swing or the blast finishes it", swung.dead, swung.health)
	await get_tree().create_timer(0.8).timeout
	for barrel: Barrel in pair:
		if barrel.dead:
			barrel.respawn()
	_stand_up()
	await ticks(4)
	# Close enough to be thrown and hurt. A lone drum, so a chain does not kill them.
	var alone: Array = p.props.barrels.filter(func(barrel: Barrel) -> bool: return barrel.grounded and not barrel.dead and p.props.barrels.all(func(other: Barrel) -> bool: return other == barrel or other.spot.distance_to(barrel.spot) > 7.0))
	ok("a lone barrel stands away from the others", not alone.is_empty(), alone.size())
	if alone.is_empty():
		return
	var close: Barrel = alone[0]
	put(p.props.to_local(close.global_transform * Vector3(2.2, 0.25, 0.0)))
	await ticks(6)
	ok("the player stands inside the blast", p.player.global_position.distance_to(close.aim_center()) < Props.BLAST_RADIUS, p.player.global_position.distance_to(close.aim_center()))
	_stand_up()
	var hp: float = p.player.health
	var speed: float = p.player.velocity.length()
	close.take_hit(4.0)
	await until(func() -> bool: return close.dead, 1.0)
	ok("the player in the blast is hurt", p.player.health < hp, p.player.health)
	ok("and thrown back", p.player.velocity.length() > speed + 0.4, p.player.velocity.length())
	_stand_up()
	await get_tree().create_timer(0.8).timeout
	for barrel: Barrel in pair:
		if barrel.dead:
			barrel.respawn()
	if close.dead:
		close.respawn()
	ok("a blast radius is the props' own", Props.BLAST_RADIUS >= 6.0)


func _check_glass() -> void:
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return p.no_fake.panes.filter(func(one: Pane) -> bool: return one.group == &"ShopRow").size() >= 8, 5.0)
	var shop: Array = p.no_fake.panes.filter(func(one: Pane) -> bool: return one.group == &"ShopRow" and one.size.x > 1.5 and not one.broken)
	ok("shop fronts have glass", shop.size() >= 1, shop.size())
	if shop.is_empty():
		return
	var pane: Pane = shop[0]
	await stand(pane, 0.0, 2.2)
	var up: float = pane.size.y * 0.5
	ok("a whole pane is in the way", meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) == pane)
	WorldStimuli.reset()
	var from: Vector3 = pane.global_transform * Vector3(0, up, 3.0)
	shoot(from, pane.aim_center())
	ok("a shot shatters it", pane.broken and pane.collision_layer == 0 and pane._shape.disabled)
	ok("nothing is left in the way", meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) != pane)
	ok("and the break is heard", heard_crash(pane.global_position + Vector3(6, 0, 0), pane))
	var other: Pane = shop.filter(func(one: Pane) -> bool: return not one.broken)[0] if shop.any(func(one: Pane) -> bool: return not one.broken) else pane
	if other != pane:
		await stand(other, 0.0, 1.3)
		p.player.equip_weapon("crowbar")
		p.player._strike()
		ok("a swing shatters one too", other.broken and other.collision_layer == 0 and other._shape.disabled, other.broken)
	pane.mend()
	await ticks(2)
	ok("a new pane is whole", not pane.broken and not pane._shape.disabled and meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) == pane)


func _check_fences() -> void:
	var fence: Fence = p.no_fake.fences[1]
	put(fence.spot + Vector3(4, 0.4, 6))
	await until(func() -> bool: return fence.grounded, 5.0)
	ok("a wooden fence stands", fence.grounded and fence.visible)
	var tall: float = fence.tall()
	ok("one is in the way", meets(fence, Vector3(0, tall * 0.5, 1), Vector3(0, tall * 0.5, -1)) == fence)
	await stand(fence, 0.0, 3.2)
	WorldStimuli.reset()
	shoot(fence.global_transform * Vector3(0, 1.4, 5), fence.aim_center(), "uzi")
	ok("one light round does not fell it", not fence.broken and fence.health < Fence.HEALTH, fence.health)
	shoot(fence.global_transform * Vector3(0, 1.4, 5), fence.aim_center(), "svch")
	ok("a heavy one splinters it", fence.broken and fence.collision_layer == 0 and fence._shape.disabled)
	ok("nothing is left in the way", meets(fence, Vector3(0, tall * 0.5, 1), Vector3(0, tall * 0.5, -1)) != fence)
	ok("and it can be heard", heard_crash(fence.global_position + Vector3(8, 0, 0), fence))
	var struck: Fence = p.no_fake.fences[4]
	put(struck.spot + Vector3(3, 0.4, 4))
	await until(func() -> bool: return struck.grounded, 5.0)
	await stand(struck, 0.0, 1.3)
	p.player.equip_weapon("crowbar")
	p.player._strike()
	ok("a swing splinters one", struck.broken and struck.collision_layer == 0 and struck._shape.disabled, struck.health)
	ok("debris stays inside its cap", p.no_fake.debris.count() <= 56, p.no_fake.debris.count())
