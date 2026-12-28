extends RefCounted

## Short-lived combat effects shared by players, bots, zombies, barrels and rockets. Shots
## and hits draw through CombatVfxPool, so none of them adds a node.

const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Surface := preload("res://scripts/surface_kind.gd")
const Kind := Pool.Kind

## Last surface family a burst routed, for tests. Audio uses the same family.
static var last_impact_family := ""
static var _impact_ms := -10000
const IMPACT_GAP_MS := 28

const BLOOD := Color("86121A")
const BLOOD_BRIGHT := Color("D3202C")
const SPARK := Color("FFB62E")
const PLATE_BLUE := Color("1FA8FF")
const PLATE_AMBER := Color("FFA51F")

## How each class of gun draws its shot. Speed is in metres a second, for the eye only.
const TRACERS := {
	"light": {"color": Color("FFDF8A"), "length": 1.7, "width": 0.014, "speed": 240.0, "smoke": 0.75},
	"rifle": {"color": Color("FF9414"), "length": 4.4, "width": 0.020, "speed": 330.0, "smoke": 1.0},
	"shotgun": {"color": Color("FFBE4D"), "length": 1.1, "width": 0.012, "speed": 210.0, "smoke": 1.7},
	"marksman": {"color": Color("FF5A1F"), "length": 8.0, "width": 0.032, "speed": 430.0, "smoke": 1.6},
}


## A burst off a body: a quick pale core, red flecks and a little red mist.
static func blood(host: Node, at: Vector3, away: Vector3, amount: int, speed: float = 2.6) -> void:
	var pool := Pool.of(host)
	if pool == null or amount <= 0:
		return
	var near := _legible(host, at)
	if not _quiet():
		pool.piece(Kind.STAR, at, Vector3.ZERO, BLOOD_BRIGHT, (0.07 + 0.003 * mini(amount, 20)) * near, 0.08, 0.0, 1.0)
	for i in amount:
		pool.piece(Kind.CHIP, at, _cone(away, 0.62) * speed * randf_range(0.45, 1.15), BLOOD_BRIGHT if i % 3 else BLOOD, randf_range(0.013, 0.030) * near, randf_range(0.32, 0.60), 9.8, 1.2, 1.3)
	for i in 2 + int(amount * 0.17):
		pool.piece(Kind.PUFF, at, _cone(away, 0.7) * speed * randf_range(0.25, 0.6), BLOOD_BRIGHT, randf_range(0.040, 0.070) * near, randf_range(0.18, 0.30), 1.5, 5.0)


## Which look a gun's shot has, from what the gun is rather than its name.
static func tracer_class(weapon: String) -> String:
	var gun := Weapons.spec(weapon)
	if int(gun.get("pellets", 1)) > 1:
		return "shotgun"
	if float(gun.get("range", 0.0)) >= 100.0:
		return "marksman"
	return "light" if String(gun.get("sound", "")) in ["pistol", "pistol_heavy", "smg"] else "rifle"


## One bullet from the muzzle to where it stopped. `skip` hides the first metres, for a gun
## that is not drawn itself.
static func tracer(host: Node, from: Vector3, to: Vector3, weapon: String, skip: float = 0.0) -> void:
	var pool := Pool.of(host)
	var flight := to - from
	var span := flight.length()
	if pool == null or span < 0.18:
		return
	var kind := tracer_class(weapon)
	var look: Dictionary = TRACERS[kind]
	var seconds := clampf(span / float(look["speed"]), 0.055, 0.34)
	# Never most of the way at once, so a close shot still travels.
	pool.tracer(from, flight, look["color"], minf(look["length"], span * 0.55), look["width"], seconds, minf(skip, span * 0.5))
	if kind == "marksman" and span > 4.0:
		# The trail starts well clear of the gun, so it never lies across the sights.
		pool.vapor(from, flight, Color(0.93, 0.97, 1.0, 0.34 if skip > 0.0 else 0.80), 0.045, seconds, 0.62, minf(6.0 if skip > 0.0 else 1.6, span * 0.5))


## Hot gas leaving the barrel. Aiming down the sights keeps only a wisp, under the barrel.
static func muzzle_smoke(host: Node, at: Vector3, along: Vector3, weapon: String, aiming: bool, strength: float = 1.0) -> void:
	var pool := Pool.of(host)
	if pool == null or strength <= 0.0:
		return
	var up := _up(at)
	var weight := float(TRACERS[tracer_class(weapon)]["smoke"]) * clampf(strength, 0.4, 1.0)
	var side := along.cross(up).normalized()
	if aiming:
		pool.smoke(at - up * 0.03, along * 3.0 + side * (0.9 if randf() < 0.5 else -0.9) - up * 0.8, Color("E9E4DA"), 0.035 * weight, 0.16, 0.12)
		return
	for i in 2 if weight < 1.5 else 4:
		var drift := side * randf_range(-0.7, 0.7) + up * randf_range(0.0, 0.5)
		pool.smoke(at + along * 0.04 * i, along * randf_range(1.8, 4.2) + drift, Color("F1ECE2"), randf_range(0.050, 0.075) * weight, randf_range(0.20, 0.32), 0.30)


## One thread of the smoke that goes on curling out of a warm barrel. `warmth` is from 0 to 1.
static func muzzle_wisp(host: Node, at: Vector3, along: Vector3, drift: Vector3, warmth: float) -> void:
	var pool := Pool.of(host)
	if pool == null or warmth <= 0.0:
		return
	var up := _up(at)
	var side := along.cross(up).normalized()
	var way := up * randf_range(0.35, 0.65) + along * randf_range(0.05, 0.30) + side * randf_range(-0.18, 0.18) + drift * 0.5
	pool.smoke(at + along * 0.02, way, Color("D9D6D0"), randf_range(0.045, 0.075), randf_range(0.65, 1.0), lerpf(0.07, 0.20, warmth), 0.9)


## A flat stain that spreads under a body, then fades with it.
static func stain(host: Node, at: Vector3, width: float, seconds: float) -> void:
	var up := Boot.surface_up(at)
	for i in 4:
		var pool := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		var size := width * randf_range(0.3, 0.6) if i > 0 else width
		shape.top_radius = size
		shape.bottom_radius = size
		shape.height = 0.004
		shape.radial_segments = 14
		shape.rings = 1
		pool.mesh = shape
		pool.material_override = Boot.matte(BLOOD.darkened(0.3))
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(pool)
		var side := up.cross(Vector3.FORWARD).normalized().rotated(up, randf() * TAU)
		pool.global_position = at + up * (0.012 + 0.003 * i) + side * (width * 0.9 if i > 0 else 0.0)
		pool.scale = Vector3(0.05, 1.0, 0.05)
		var spread := pool.create_tween()
		spread.tween_property(pool, "scale", Vector3.ONE, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		spread.tween_interval(maxf(0.0, seconds - 1.7))
		spread.tween_property(pool, "scale", Vector3(0.05, 1.0, 0.05), 0.8)
		spread.tween_callback(pool.queue_free)


## A shot meeting something solid. Give the collider when it is known; without it a short ray
## looks for one. `incoming` is the way the bullet flew, so sparks glance off instead of
## bursting straight out.
static func impact(host: Node, at: Vector3, normal: Vector3, collider: Object = null, incoming: Vector3 = Vector3.ZERO) -> void:
	var surface := surface_at(host, at, normal, collider)
	burst(host, at, normal, surface, incoming)
	mark(host, at, normal, surface, collider)


## How large a hole each class of gun leaves.
const HOLES := {"light": 0.85, "rifle": 1.0, "shotgun": 0.70, "marksman": 1.35}


## Leave a bullet hole. Only on what stands still: a mark cannot follow a car or a drum.
static func mark(host: Node, at: Vector3, normal: Vector3, surface: String, collider: Object, weapon: String = "") -> void:
	if not is_instance_valid(collider) or not collider is StaticBody3D or collider is AnimatableBody3D or collider.is_in_group("barrels") or collider.is_in_group("pillar_cover") or collider.is_in_group("breakable"):
		return
	var pool := Pool.of(host)
	if pool:
		pool.marks.lay(at, normal, surface, HOLES[tracer_class(weapon)] if weapon != "" else 1.0)


## The open world moved its origin, so what lies on its walls moves along.
static func shift_world(host: Node, by: Vector3) -> void:
	var pool := Pool.of(host)
	if pool:
		pool.marks.shift(by)


static func surface_at(host: Node, at: Vector3, normal: Vector3, collider: Object = null) -> String:
	if collider == null and is_instance_valid(host) and host.is_inside_tree() and normal.length_squared() > 0.5:
		var world := host.get_viewport().find_world_3d()
		var query := PhysicsRayQueryParameters3D.create(at + normal * 0.05, at - normal * 0.08)
		collider = world.direct_space_state.intersect_ray(query).get("collider") if world else null
	var up := _up(at)
	var found := Surface.read(collider, normal, up)
	# Open ground knows where its grass and boardwalks are.
	return WorldSfx._open_world_surface(at) if found == "dirt" and normal.dot(up) > 0.72 else found


static func burst(host: Node, at: Vector3, normal: Vector3, surface: String, incoming: Vector3 = Vector3.ZERO) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	normal = normal.normalized() if normal.length_squared() > 0.0001 else _up(at)
	var out := normal
	if incoming.length_squared() > 0.0001 and incoming.dot(normal) < 0.0:
		out = (normal * 0.7 + incoming.normalized().bounce(normal)).normalized()
	at += normal * 0.02
	var near := _legible(host, at)
	var few := 0.5 if _quiet() else 1.0
	var family := Surface.family(surface)
	last_impact_family = family
	if pool.has_method("note_surface"):
		pool.note_surface(family)
	match family:
		"metal":
			if not _quiet():
				pool.piece(Kind.STAR, at, Vector3.ZERO, SPARK, randf_range(0.26, 0.34) * near, 0.10, 0.0, 1.0)
			_sparks(pool, at, out, int(20 * few), 9.2, SPARK, near)
			_chips(pool, at, normal, 2, 2.6, Color("4A4F57"), 0.012 * near)
		"wood":
			_chips(pool, at, out, int(11 * few), 3.8, Color("E2A35A"), 0.019 * near, 3.8)
			_chips(pool, at, out, int(5 * few), 2.8, Color("8A5226"), 0.021 * near, 2.6)
			_puffs(pool, at, normal, 5, 2.4, Color("E6C596"), 0.085 * near)
		"flesh":
			blood(host, at, out, 7)
		"concrete":
			_puffs(pool, at, normal, int(11 * few), 3.6, Color("E4E0D6"), 0.120 * near)
			_chips(pool, at, out, int(9 * few), 4.6, Color("8E8A84"), 0.026 * near)
		_:
			_puffs(pool, at, normal, int(9 * few), 3.2, Color("C98F52"), 0.115 * near)
			_chips(pool, at, normal, int(9 * few), 4.2, Color("6FA63A") if surface == "grass" else Color("7D4E2A"), 0.026 * near, 1.8 if surface == "grass" else 1.0)
	_voice_impact(at, family)


## Surface ping, chip, thud or flesh, from a stream made once. Headless stays silent.
static func _voice_impact(at: Vector3, family: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _impact_ms < IMPACT_GAP_MS:
		return
	_impact_ms = now
	WorldSfx.play_made(Surface.impact_clip(family), at, Surface.impact_db(family), Surface.impact_reach(family), 8.0)


## A bullet caught by a vest or a heavy coat: a tuft of torn cloth and a little dust.
static func armor_puff(host: Node, at: Vector3, away: Vector3, cloth: Color) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var near := _legible(host, at)
	_chips(pool, at, away, 6, 2.4, cloth.lightened(0.12), 0.014 * near)
	_puffs(pool, at, away, 3, 1.3, Color("A79B86"), 0.045 * near)


## A bullet that glances off a helmet or a plate.
static func armor_spark(host: Node, at: Vector3, away: Vector3) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var near := _legible(host, at)
	if not _quiet():
		pool.piece(Kind.STAR, at, Vector3.ZERO, PLATE_BLUE, 0.13 * near, 0.09, 0.0, 1.0)
	_sparks(pool, at, away, 5 if _quiet() else 9, 6.0, SPARK, near)
	_chips(pool, at, away, 3, 2.8, PLATE_BLUE, 0.014 * near)


## A plate giving way: blue and amber shards thrown wide. `gone` when it falls off for good.
static func armor_shatter(host: Node, at: Vector3, away: Vector3, gone: bool = true) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var near := _legible(host, at)
	var many := (1.0 if gone else 0.5) * (0.5 if _quiet() else 1.0)
	if not _quiet():
		pool.piece(Kind.STAR, at, Vector3.ZERO, PLATE_BLUE, (0.42 if gone else 0.28) * near, 0.13, 0.0, 1.0)
	for i in int(22 * many):
		var tint := PLATE_AMBER if i % 3 == 0 else (PLATE_BLUE if i % 3 == 1 else Color("9BE4FF"))
		pool.piece(Kind.CHIP, at, _cone(away, 1.0) * randf_range(1.8, 5.2), tint, randf_range(0.026, 0.050) * near, randf_range(0.38, 0.66), 9.8, 1.4, 1.7)
	_sparks(pool, at, away, int(10 * many), 8.0, Color("56C8FF"), near, 0.9)
	_sparks(pool, at, away, int(8 * many), 7.0, PLATE_AMBER, near, 0.9)


static func _sparks(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, near: float, wide: float = 0.62) -> void:
	for i in amount:
		pool.piece(Kind.SPARK, at, _cone(away, wide) * speed * randf_range(0.35, 1.15), color, 0.012 * near, randf_range(0.14, 0.32), 13.0, 2.0, near)


static func _chips(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float, stretch: float = 1.0) -> void:
	for i in amount:
		pool.piece(Kind.CHIP, at, _cone(away, 0.7) * speed * randf_range(0.4, 1.1), color, size * randf_range(0.7, 1.35), randf_range(0.30, 0.55), 11.0, 1.5, stretch)


static func _puffs(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float) -> void:
	for i in amount:
		pool.piece(Kind.PUFF, at, _cone(away, 0.6) * speed * randf_range(0.2, 1.2), color, size * randf_range(0.65, 1.25), randf_range(0.26, 0.46), 0.4, 5.0)


## A direction within `wide` of this one. 1 is about half a ball.
static func _cone(along: Vector3, wide: float) -> Vector3:
	var stray := Vector3(randfn(0.0, 0.58), randfn(0.0, 0.58), randfn(0.0, 0.58)).limit_length(1.0)
	var out := along.normalized() + stray * wide
	return out.normalized() if out.length_squared() > 0.0001 else along


## Far bursts are drawn a little larger, so a hit across the map can still be read.
static func _legible(host: Node, at: Vector3) -> float:
	var camera := host.get_viewport().get_camera_3d()
	return clampf(camera.global_position.distance_to(at) / 14.0, 1.0, 2.4) if camera else 1.0


## The open world is a planet around the origin. Arenas are flat and near it.
static func _up(at: Vector3) -> Vector3:
	return at.normalized() if at.length() > Boot.PLANET_RADIUS * 0.5 else Vector3.UP


static func _quiet() -> bool:
	return bool(Settings.get_value("reduced_flashes"))


const DUST := Color("B7A27C")
static var _ring_mesh: TorusMesh


## A low puff of dirt from a heavy foot or a falling body.
static func dust(host: Node, at: Vector3, size: float) -> void:
	_kick_up(host, at, 5 + int(size * 6.0), 0.9 + size * 1.6, size)


## Grounded melee contact: dirt at the feet, and a few sparks when the weapon is metal.
static func melee_impact(host: Node, at: Vector3, away: Vector3, metal: bool = false) -> void:
	dust(host, at, 0.28 if metal else 0.38)
	var pool := Pool.of(host)
	if pool == null:
		return
	var near := _legible(host, at)
	if metal:
		_sparks(pool, at, away, 4 if _quiet() else 7, 4.4, SPARK, near, 0.55)
	else:
		_puffs(pool, at, away, 3, 1.1, DUST, 0.038 * near)


## Dirt thrown out in a ring where two fists hit the ground.
static func slam(host: Node, at: Vector3, radius: float) -> void:
	if host == null:
		return
	_kick_up(host, at, 22, radius * 1.5, 1.25)
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.90
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 32
		_ring_mesh.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = Boot.matte(DUST)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ring)
	var up := Boot.surface_up(at)
	ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * 0.3), at)
	var grow := ring.create_tween()
	grow.tween_property(ring, "scale", Vector3(radius, 0.5, radius), 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(ring, "scale", Vector3(radius * 1.06, 0.01, radius * 1.06), 0.14)
	grow.tween_callback(ring.queue_free)


static func _kick_up(host: Node, at: Vector3, amount: int, speed: float, size: float) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var up := _up(at)
	for i in amount:
		var out := (up * 0.35 + _cone(Vector3.ZERO, 1.0).slide(up)).normalized()
		pool.piece(Kind.PUFF, at + up * 0.05, out * speed * randf_range(0.5, 1.4), DUST, 0.075 * size * randf_range(0.5, 1.4), randf_range(0.40, 0.62), 1.6, 2.4)


static func explosion(host: Node, at: Vector3, radius: float) -> void:
	var up := Boot.surface_up(at)
	var center := at + up * 0.6
	# Whoever it throws about should be told where it came from.
	var me: Variant = host.get("player") if host else null
	if is_instance_valid(me) and me.has_method("note_attacker") and me.global_position.distance_to(at) < radius:
		me.note_attacker(at)
	if not Settings.get_value("reduced_flashes"):
		_ball(host, center, radius * 0.30, Color("FFF0CC"), 0.12)
	# Many small bursts of fire read as one rolling fireball.
	for i in 22:
		var side := Vector3(randf_range(-1, 1), randf_range(-0.35, 1.1), randf_range(-1, 1)).normalized()
		var out := randf_range(0.05, 0.34) * radius
		var hot: Color = [Color("FFD267"), Color("FF9A2B"), Color("EE6A1C"), Color("B23A14")][mini(3, int(out / radius * 11.0))]
		_ball(host, center + side * out, radius * randf_range(0.09, 0.17), hot, randf_range(0.22, 0.5))
	_spray(host, center, up, 30, radius * 2.0, Color("2C2623"), 0.07, 1.1)
	_spray(host, center, up, 24, radius * 2.6, Color("FFB347"), 0.03, 0.7)
	for i in 14:
		var side := Vector3.RIGHT.rotated(up, TAU * float(i) / 14.0 + randf() * 0.4)
		_smoke(host, center + side * radius * randf_range(0.05, 0.26), side * radius * 0.2 + up * randf_range(0.9, 3.0), radius * randf_range(0.09, 0.17))
	if not Settings.get_value("reduced_flashes"):
		var glow := OmniLight3D.new()
		glow.light_color = Color("FFB055")
		glow.light_energy = 5.0
		glow.omni_range = radius * 2.4
		host.add_child(glow)
		glow.global_position = center + up
		var fade := glow.create_tween()
		fade.tween_property(glow, "light_energy", 0.0, 0.35)
		fade.tween_callback(glow.queue_free)


## Loose debris: `amount` solid flecks in a cone.
static func _spray(host: Node, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float, life: float) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	for i in amount:
		pool.piece(Kind.CHIP, at, _cone(away, 0.66) * speed * randf_range(0.4, 1.0), color, size * randf_range(0.6, 1.6), life * randf_range(0.75, 1.0), 9.8, 0.1)


static func _ball(host: Node, at: Vector3, radius: float, color: Color, seconds: float) -> void:
	var ball := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	ball.mesh = shape
	ball.material_override = Boot.unshaded(color)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ball)
	ball.global_position = at
	ball.scale = Vector3.ONE * 0.3
	var grow := ball.create_tween()
	grow.tween_property(ball, "scale", Vector3.ONE, seconds * 0.35).set_ease(Tween.EASE_OUT)
	grow.tween_property(ball, "scale", Vector3.ONE * 0.05, seconds * 0.65)
	grow.tween_callback(ball.queue_free)


static func _smoke(host: Node, at: Vector3, drift: Vector3, radius: float) -> void:
	var puff := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 12
	shape.rings = 6
	puff.mesh = shape
	var ink := Boot.matte(Color("3B332F"))
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color.a = 0.8
	# A crisp light side and shadow side, like the clouds.
	ink.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	ink.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	ink.roughness = 0.1
	puff.material_override = ink
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.4
	var rise := puff.create_tween().set_parallel()
	rise.tween_property(puff, "global_position", at + drift, 1.1).set_ease(Tween.EASE_OUT)
	rise.tween_property(puff, "scale", Vector3.ONE * 1.5, 1.1)
	rise.tween_property(ink, "albedo_color:a", 0.0, 1.1)
	rise.chain().tween_callback(puff.queue_free)
