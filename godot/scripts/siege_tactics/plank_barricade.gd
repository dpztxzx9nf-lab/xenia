extends Node3D
## Five planks nailed across a doorway or a window. Every plank is solid by itself and takes its
## own hits, so a broken one leaves a real gap to see and shoot through. When the third one goes,
## or a breaching charge does, the rest comes down with it and the way is open.
##
## It stands on the sill or the floor, in the middle of the opening, with whoever built it at +z.

signal plank_broken(barricade: Node3D, index: int)
signal shattered(barricade: Node3D)

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")

const PLANKS := 5
const GIVES_WAY := 3
const THICK := 0.05
const LAP := 0.14  # How far a plank reaches past the opening on each side.
const HEALTH := 0.9  # In the weapons' own damage: one rifle round, or two from a pistol.
const PER_BLOW := 3.0
const PER_BITE := 0.05  # A zombie's blow counts in player health.
const NOISE := 26.0
const FALL_NOISE := 38.0
const TILTS: Array[float] = [0.012, -0.016, 0.02, -0.01, 0.015]

var size := Vector2(1.2, 2.1)
var planks: Array[Plank] = []
var gone := false
var debris: Debris

var _frame: Node3D


func setup(opening: Vector2, scraps: Debris = null) -> void:
	name = "PlankBarricade"
	size = opening
	debris = scraps
	add_to_group(&"barricades")
	add_to_group(&"fortifications")
	add_to_group(&"plank_barricades")
	_frame = Node3D.new()
	add_child(_frame)
	var dark := Boot.matte(Parts.WOOD_DARK)
	for side: float in [-1.0, 1.0]:
		Parts.box(_frame, Vector3(side * (size.x * 0.5 + 0.05), size.y * 0.5, -0.03), Vector3(0.09, size.y, 0.05), dark)
	var pitch := size.y / PLANKS
	for i in PLANKS:
		var plank := Plank.new()
		plank.setup(self, i, Vector2(size.x + LAP * 2.0, pitch * 0.9))
		plank.position = Vector3(0, pitch * (i + 0.5), 0.02)
		plank.rotation.z = TILTS[i]
		add_child(plank)
		planks.append(plank)


func standing() -> int:
	return planks.filter(func(plank: Plank) -> bool: return not plank.broken).size()


func broken_count() -> int:
	return PLANKS - standing()


func aim_center() -> Vector3:
	return to_global(Vector3(0, size.y * 0.5, 0))


## A zombie that is held up by it, though the plank in front of its chest is gone already.
func hurt(amount: float, way := Vector3.ZERO, _at := Vector3.INF) -> void:
	for i: int in [1, 2, 0, 3, 4]:
		if not gone and not planks[i].broken:
			planks[i].hurt(amount, way)
			return


## All of it at once.
func breach(way := Vector3.ZERO) -> void:
	if gone:
		return
	gone = true
	remove_from_group(&"barricades")
	remove_from_group(&"fortifications")
	remove_from_group(&"plank_barricades")
	for plank in planks:
		if not plank.broken:
			plank.give_way()
			_splinter(plank, plank.aim_center(), way)
	_frame.visible = false
	Parts.play("plank", aim_center())
	WorldStimuli.crash(aim_center(), FALL_NOISE, self)
	shattered.emit(self)
	queue_free()


## One board less, without splinters or noise: it broke before anybody here saw it, or elsewhere.
func lose(index: int) -> void:
	if not gone and not planks[index].broken:
		planks[index].give_way()


## Taken down by hand: no splinters and no noise.
func take_down() -> void:
	gone = true
	queue_free()


func _on_plank_broken(plank: Plank, at: Vector3, way: Vector3) -> void:
	_splinter(plank, at, way)
	Parts.play("plank", at)
	WorldStimuli.crash(at, NOISE, self)
	plank_broken.emit(self, plank.index)
	if broken_count() >= GIVES_WAY:
		breach(way)


func _splinter(plank: Plank, at: Vector3, way: Vector3) -> void:
	var out := way.slide(Vector3.UP)
	out = out.normalized() if out.length() > 0.05 else -global_basis.z
	Parts.chips(get_parent(), at, out, 14, Parts.WOOD, 3)
	if debris == null or not debris.is_inside_tree():
		return
	for i in 4:
		var spot := plank.to_global(Vector3((i - 1.5) * 0.25 * plank.size.x, 0, 0))
		debris.toss(Transform3D(plank.global_basis * Basis(Vector3.BACK, randf_range(-0.6, 0.6)), spot), [Vector3(0.42, 0.12, 0.04), Vector3(0.3, 0.06, 0.04)][i % 2], Parts.WOOD.darkened(0.1 * (i % 3)), out * randf_range(2.0, 5.0) + Parts.any_way() * 1.3 + Vector3.UP * randf_range(0.6, 2.4))


## One board. Shots, blows, blasts, vehicles and zombies all find it in the group "breakable".
class Plank:
	extends StaticBody3D

	var index := 0
	var size := Vector2.ONE
	var broken := false
	var health := HEALTH
	var _wall: Node3D
	var _shown: Node3D

	func setup(wall: Node3D, which: int, face: Vector2) -> void:
		name = "Plank%d" % which
		_wall = wall
		index = which
		size = face
		collision_layer = 1
		collision_mask = 0
		set_meta(&"surface", "wood")
		add_to_group(&"breakable")
		Parts.solid(self, Vector3.ZERO, Vector3(size.x, size.y, THICK))
		_shown = Node3D.new()
		add_child(_shown)
		var coat := Boot.matte(Parts.WOOD.darkened(0.09 * (which % 3)))
		Parts.box(_shown, Vector3.ZERO, Vector3(size.x, size.y, THICK), coat)
		var nail := Boot.matte(Parts.STEEL_DARK)
		for side: float in [-1.0, 1.0]:
			for lift: float in [-0.25, 0.25]:
				Parts.box(_shown, Vector3(side * (size.x * 0.5 - 0.07), lift * size.y, THICK * 0.5), Vector3(0.03, 0.03, 0.015), nail)

	func aim_center() -> Vector3:
		return global_position

	func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
		if broken or not is_finite(amount) or amount <= 0.0:
			return
		health -= amount * (PER_BLOW if blow == &"melee" else 1.0)
		if health > 0.0:
			Parts.chips(_wall.get_parent(), at, -way.normalized(), 5, Parts.WOOD, 0)
			return
		give_way()
		_wall._on_plank_broken(self, at, way)

	func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
		strike(at if at.is_finite() else aim_center(), way, amount * PER_BITE, &"bite")

	## Called by BallisticsManager when a penetrating rifle/sniper round punches through this board.
	func shot_hit(keep: float) -> void:
		strike(aim_center(), -_wall.global_basis.z, maxf(keep * 1.5, HEALTH), &"shot")

	## Out of the way at once, so that the next shot in the same breath goes through the gap.
	func give_way() -> void:
		broken = true
		collision_layer = 0
		remove_from_group(&"breakable")
		_shown.queue_free()
		for child in get_children():
			if child is CollisionShape3D:
				child.queue_free()
