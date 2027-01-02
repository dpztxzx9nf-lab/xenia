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

const BLOOD := Color("5A0A0B")
const BLOOD_BRIGHT := Color("8C1214")
const MIST := Color("5E0C0D")  # Thin enough to let light through, so it is darker by itself.
const SPARK := Color("FFB62E")
const PLATE_BLUE := Color("1FA8FF")
const PLATE_AMBER := Color("FFA51F")

## How each class of gun draws its shot. Speed is in metres a second, for the eye only.
const TRACERS := {
	"light": {"color": Color("FFDF8A"), "length": 1.7, "width": 0.014, "smoke": 0.75},
	"rifle": {"color": Color("FF9414"), "length": 4.4, "width": 0.020, "smoke": 1.0},
	"shotgun": {"color": Color("FFBE4D"), "length": 1.1, "width": 0.012, "smoke": 1.7},
	"marksman": {"color": Color("FF5A1F"), "length": 8.0, "width": 0.032, "smoke": 1.6},
}


## Blood off a body: drops and a little mist. No flash, it is not a light.
static func blood(host: Node, at: Vector3, away: Vector3, amount: int, speed: float = 2.6) -> void:
	var pool := Pool.of(host)
	if pool == null or amount <= 0:
		return
	var near := _legible(host, at)
	_drops(pool, at, away, amount, speed, 0.62, near)
	for i in 1 + int(amount * 0.08):
		pool.mist(at, _cone(away, 0.6) * speed * randf_range(0.2, 0.6), MIST, randf_range(0.07, 0.13) * near, randf_range(0.18, 0.32), 0.40)


## A shot or a blade goes in at `at` and on through the body, `thick` metres of it. A little blood
## comes back at whoever did it, and most is thrown out behind, onto the ground and the walls there.
## `power` is 1 for a rifle round.
static func wound(host: Node, at: Vector3, away: Vector3, power: float, thick := 0.24) -> void:
	var pool := Pool.of(host)
	if pool == null or power <= 0.0:
		return
	var near := _legible(host, at)
	var up := _up(at)
	_drops(pool, at, up * 0.35 - away, ceili(4.0 * power), 1.9, 0.6, near)
	pool.mist(at - away * 0.03, (up * 0.2 - away) * 0.7, MIST, 0.08 * near * sqrt(power), 0.22, 0.55)
	var out := at + away * thick
	_drops(pool, out, away + up * 0.22, ceili(12.0 * power), 4.6 * sqrt(power), 0.34, near)
	for i in ceili(1.6 * power):
		pool.mist(out, _cone(away + up * 0.1, 0.3) * randf_range(1.0, 4.0) * sqrt(power), MIST, randf_range(0.09, 0.16) * near * sqrt(power), randf_range(0.22, 0.40), 0.42)
	if randf() < 0.45 + 0.4 * power:
		splatter(host, out, away - up * randf_range(0.25, 0.9), 3.4, 0.55 + 0.45 * power)


## A limb goes: a dense spray, lumps of meat and splinters of bone.
static func limb_burst(host: Node, at: Vector3, away: Vector3, size: float) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var near := _legible(host, at)
	_drops(pool, at, away, int(38.0 * size), 4.6, 0.55, near)
	_chips(pool, at, away, int(7.0 * size), 3.4, BLOOD.srgb_to_linear(), 0.014 * near, 1.2)
	_chips(pool, at, away, int(4.0 * size), 3.8, Color("A8977A").srgb_to_linear(), 0.007 * near, 2.2)
	for i in int(6.0 * size):
		pool.mist(at, _cone(away, 0.6) * randf_range(0.4, 3.6), MIST, randf_range(0.10, 0.20) * near, randf_range(0.26, 0.46), 0.45)


## One beat of blood out of a stump. `strength` runs from 1 down to 0.
static func spurt(host: Node, at: Vector3, way: Vector3, strength: float) -> void:
	var pool := Pool.of(host)
	if pool:
		_drops(pool, at, way, 3 + int(6.0 * strength), 1.0 + 1.5 * strength, 0.20, 1.0)


static func drip(host: Node, at: Vector3) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	pool.piece(Kind.DROP, at, Vector3.ZERO, BLOOD, 0.007, 0.55, 9.8, 0.4, 0.6)
	if randf() < 0.35:
		_lay(host, at, -_up(at), 2.4, Vector2.ONE * randf_range(0.03, 0.06), Pool.Blood.Form.DROP)


## One drop off somebody who walks about with an open wound, large enough to be followed by.
static func bleed_drop(host: Node, at: Vector3) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	pool.piece(Kind.DROP, at, Vector3.ZERO, BLOOD, 0.012, 0.55, 9.8, 0.4, 0.6)
	_lay(host, at, -_up(at), 2.4, Vector2.ONE * randf_range(0.22, 0.38), Pool.Blood.Form.TRAIL)


## Blood that flies this way and stays on what it meets.
static func splatter(host: Node, at: Vector3, way: Vector3, reach: float, size: float) -> void:
	var long := randf_range(0.20, 0.34) * size
	_lay(host, at, way.normalized(), reach, Vector2(long, long * randf_range(0.55, 0.8)), Pool.Blood.Form.SPATTER)


## What a body that drags itself along leaves behind.
static func smear(host: Node, at: Vector3, way: Vector3, size: float) -> void:
	_lay(host, at, -_up(at), 1.2, Vector2(0.27, 0.13 * size), Pool.Blood.Form.SMEAR, way)


## A pool on the ground under this place.
static func puddle(host: Node, at: Vector3, width: float, seconds: float) -> void:
	_lay(host, at, -_up(at), 2.0, Vector2(width * 1.5, width * 1.15), Pool.Blood.Form.POOL, Vector3.ZERO, seconds)


static func _lay(host: Node, at: Vector3, way: Vector3, reach: float, half: Vector2, form: int, along := Vector3.ZERO, seconds := Pool.Blood.LIFE) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var world := host.get_viewport().find_world_3d()
	var met := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way * reach, 1)) if world else {}
	# It cannot follow what moves.
	if met.is_empty() or not _stands_still(met["collider"]):
		return
	var slant := 1.0 + 0.9 * way.slide(met["normal"]).length() if form == Pool.Blood.Form.SPATTER else 1.0
	pool.blood.lay(met["position"], met["normal"], along if along != Vector3.ZERO else way, Vector2(half.x * slant, half.y), form, at.distance_to(met["position"]) / 9.0, seconds)


static func _drops(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, wide: float, near: float) -> void:
	for i in amount:
		# Many small ones and a few large.
		var size := lerpf(0.0030, 0.0095, pow(randf(), 2.0))
		pool.piece(Kind.DROP, at, _cone(away, wide) * speed * randf_range(0.35, 1.25), BLOOD_BRIGHT if i % 3 else BLOOD, size * near, randf_range(0.35, 0.70), 9.8, 1.1, randf_range(0.7, 1.2))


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
	var seconds := clampf(Rounds.time_to(Rounds.of(weapon), span), 0.055, Rounds.LONGEST)
	# Never most of the way at once, so a close shot still travels.
	pool.tracer(from, flight, look["color"], minf(look["length"], span * 0.55), look["width"], seconds, minf(skip, span * 0.5))
	if kind == "marksman":
		vapor(host, from, to, seconds, skip > 0.0)


## The trail of a heavy round. It starts well clear of the gun, so it never lies across the sights.
static func vapor(host: Node, from: Vector3, to: Vector3, seconds: float, sighted: bool) -> void:
	var pool := Pool.of(host)
	var flight := to - from
	var span := flight.length()
	if pool and span > 4.0:
		pool.vapor(from, flight, Color(0.93, 0.97, 1.0, 0.34 if sighted else 0.80), 0.045, seconds, clampf(seconds + 0.3, 0.62, 1.2), minf(6.0 if sighted else 1.6, span * 0.5))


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


## A pool that spreads under a body, then goes with it.
static func stain(host: Node, at: Vector3, width: float, seconds: float) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	var up := _up(at)
	var side := up.cross(Vector3.FORWARD).normalized().rotated(up, randf() * TAU)
	pool.blood.lay(at, up, side, Vector2(width * 1.5, width * 1.15), Pool.Blood.Form.POOL, 0.0, seconds)


## A shot meeting something solid. Give the collider when it is known; without it a short ray
## looks for one. `incoming` is the way the bullet flew, so sparks glance off instead of
## bursting straight out.
static func impact(host: Node, at: Vector3, normal: Vector3, collider: Object = null, incoming: Vector3 = Vector3.ZERO) -> void:
	var surface := surface_at(host, at, normal, collider)
	burst(host, at, normal, surface, incoming)
	mark(host, at, normal, surface, collider)


## How large a hole each class of gun leaves.
const HOLES := {"light": 0.90, "rifle": 1.08, "shotgun": 0.78, "marksman": 1.42}


## Leave a bullet hole. Only on what stands still: a mark cannot follow a car or a drum.
static func mark(host: Node, at: Vector3, normal: Vector3, surface: String, collider: Object, weapon: String = "") -> void:
	if not _stands_still(collider):
		return
	var pool := Pool.of(host)
	if pool:
		pool.marks.lay(at, normal, surface, HOLES[tracer_class(weapon)] if weapon != "" else 1.0)


static func _stands_still(what: Object) -> bool:
	return is_instance_valid(what) and what is StaticBody3D and not what is AnimatableBody3D and not (what.is_in_group("barrels") or what.is_in_group("pillar_cover") or what.is_in_group("breakable"))


## The open world moved its origin, so what lies on its walls moves along.
static func shift_world(host: Node, by: Vector3) -> void:
	var pool := Pool.of(host)
	if pool:
		pool.marks.shift(by)
		pool.blood.shift(by)


static func surface_at(host: Node, at: Vector3, normal: Vector3, collider: Object = null) -> String:
	if collider == null and is_instance_valid(host) and host.is_inside_tree() and normal.length_squared() > 0.5:
		var world := host.get_viewport().find_world_3d()
		var query := PhysicsRayQueryParameters3D.create(at + normal * 0.05, at - normal * 0.08, 0xFFFFFFFF & ~(1 << 12))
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
				pool.piece(Kind.STAR, at, Vector3.ZERO, SPARK, randf_range(0.30, 0.40) * near, 0.12, 0.0, 1.0)
			_sparks(pool, at, out, int(24 * few), 10.4, SPARK, near)
			_chips(pool, at, normal, 3, 3.0, Color("4A4F57"), 0.013 * near)
		"wood":
			_chips(pool, at, out, int(13 * few), 4.2, Color("E2A35A"), 0.020 * near, 3.8)
			_chips(pool, at, out, int(6 * few), 3.0, Color("8A5226"), 0.022 * near, 2.6)
			_puffs(pool, at, normal, 6, 2.6, Color("E6C596"), 0.090 * near)
		"flesh":
			blood(host, at, out, 9)
		"concrete":
			_puffs(pool, at, normal, int(13 * few), 3.8, Color("E4E0D6"), 0.128 * near)
			_chips(pool, at, out, int(11 * few), 5.0, Color("8E8A84"), 0.028 * near)
		_:
			if surface == "grass":
				_puffs(pool, at, normal, int(8 * few), 2.8, Color("8EAE4A"), 0.100 * near)
				_chips(pool, at, normal, int(11 * few), 3.8, Color("6FA63A"), 0.024 * near, 1.8)
			else:
				_puffs(pool, at, normal, int(11 * few), 3.4, Color("C98F52"), 0.122 * near)
				_chips(pool, at, normal, int(10 * few), 4.4, Color("7D4E2A"), 0.028 * near, 1.0)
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
