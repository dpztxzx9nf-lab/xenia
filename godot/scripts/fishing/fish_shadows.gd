extends Node3D
## The dark shapes of the fish near a rod, seen through the surface, and the rings and splashes where
## a school feeds. All fish are one MultiMesh, and there are only ever a few near enough to see.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const FishMesh := preload("res://scripts/fishing/fish_mesh.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")
const Marine := preload("res://scripts/water/marine_meshes.gd")
const Audio := preload("res://scripts/fishing/fishing_audio.gd")
const COAT := preload("res://scripts/fishing/fish_shadow.gdshader")

const MOST := 40
const OVER := 0.08  # Metres over the surface, or they flicker in it.
const RINGS := 14

var zone: Node3D
var _all := MultiMeshInstance3D.new()
var _rings := MultiMeshInstance3D.new()
var _ages := PackedFloat32Array()
var _spots: Array[Vector3] = []
var _sizes := PackedFloat32Array()
var _next := 0
var _spray: CPUParticles3D
static var _coat: ShaderMaterial


func setup(live_zone: Node3D) -> void:
	name = "FishShadows"
	zone = live_zone
	_all.name = "Shapes"
	_all.multimesh = _many(QuadMesh.new(), MOST)
	(_all.multimesh.mesh as QuadMesh).orientation = PlaneMesh.FACE_Y
	_all.material_override = coat()
	_rings.name = "Rings"
	_rings.multimesh = _many(Marine.ripple(), RINGS)
	_rings.material_override = Marine.wake_paint()
	for one: MultiMeshInstance3D in [_all, _rings]:
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		one.custom_aabb = AABB(Vector3(-60, -4, -60), Vector3(120, 8, 120))
		add_child(one)
	_ages.resize(RINGS)
	_ages.fill(9.0)
	_sizes.resize(RINGS)
	_spots.resize(RINGS)
	_spray = Marine.spray(16, 0.55)
	_spray.one_shot = true
	_spray.explosiveness = 0.9
	_spray.direction = Vector3.UP
	add_child(_spray)


static func coat() -> ShaderMaterial:
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = COAT
	return _coat


static func _many(mesh: Mesh, count: int) -> MultiMesh:
	var made := MultiMesh.new()
	made.transform_format = MultiMesh.TRANSFORM_3D
	made.use_colors = true
	made.use_custom_data = true
	made.mesh = mesh
	made.instance_count = count
	made.visible_instance_count = 0
	return made


## `middle` is where they are looked at from, in world metres, and this node stays there. `skip` is
## the key of the fish that is drawn elsewhere, `guest` the one that has left its way for the bait:
## [fish, place, heading].
func show_fish(fish: Array[Dictionary], middle: Vector3, now: float, skip: String, guest: Array, fade: float, delta: float) -> void:
	position = middle
	var i := 0
	for one in fish:
		if i >= MOST - 1 or one["key"] == skip and skip != "" or not guest.is_empty() and is_same(one, guest[0]):
			continue
		var at := Waters.place(one, now)
		var ahead := Waters.place(one, now + 0.4) - at
		_put(i, one, at, ahead, fade, 6.0)
		i += 1
		if one.get("boils", false) and randf() < delta * 0.5:
			splash(Vector3(at.x, one["level"], at.y), 0.45, false)
	if not guest.is_empty():
		_put(i, guest[0], guest[1], guest[2], 1.0, 13.0)
		i += 1
	_all.multimesh.visible_instance_count = i
	_age(delta)


func _put(i: int, one: Dictionary, at: Vector2, ahead: Vector2, fade: float, beat: float) -> void:
	var bag: bool = one["id"] == Catalog.SUNK
	var long: float = 0.75 if bag else maxf(Catalog.length_of(one["id"], one["kilos"]) * 1.25, 0.30)
	var turn := Basis(Vector3.UP, atan2(-ahead.x, -ahead.y) if ahead.length_squared() > 0.000001 else 0.0)
	var spot := Vector3(at.x, float(one["level"]) + OVER, at.y) - position
	var ray: bool = not bag and Catalog.FISH[one["id"]]["build"] == "ray"
	_all.multimesh.set_instance_transform(i, Transform3D(turn.scaled_local(Vector3(long, 1, long)), spot))
	var dark := lerpf(0.62, 0.30, float(one["deep"])) * fade
	_all.multimesh.set_instance_custom_data(i, Color(dark, 0.9 if ray else (0.5 if bag else clampf(FishMesh.across(one["id"]) * 1.05, 0.05, 0.42)), beat, 2.0 if bag else (1.0 if ray else 0.0)))


# On the surface

## `size` is the radius of the ring, in metres. A `large` one throws up water as well.
func splash(at: Vector3, size: float, large := true, quiet := false) -> void:
	_ages[_next] = 0.0
	_spots[_next] = at
	_sizes[_next] = size
	_next = (_next + 1) % RINGS
	if large or size > 0.4:
		_spray.position = at - position
		_spray.initial_velocity_min = 1.2 + size
		_spray.initial_velocity_max = 2.2 + size * 2.4
		_spray.restart()
	if not quiet:
		Audio.play("splash" if large else "plop", zone.to_global(at), -9.0 if large else -19.0 + size * 6.0, randf_range(0.9, 1.2), 45.0)


func _age(delta: float) -> void:
	var shown := 0
	for i in RINGS:
		_ages[i] += delta * 0.75
		if _ages[i] >= 1.0:
			continue
		var wide := _sizes[i] * 2.0 * (0.25 + 1.1 * sqrt(_ages[i]))
		_rings.multimesh.set_instance_transform(shown, Transform3D(Basis.from_scale(Vector3(wide, 1, wide)), _spots[i] + Vector3.UP * (OVER + 0.01) - position))
		_rings.multimesh.set_instance_color(shown, Color(0.90, 0.97, 0.98, 0.55 * (1.0 - _ages[i])))
		shown += 1
	_rings.multimesh.visible_instance_count = shown


func idle(delta: float) -> void:
	_all.multimesh.visible_instance_count = 0
	_age(delta)
