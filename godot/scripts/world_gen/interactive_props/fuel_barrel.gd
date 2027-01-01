extends StaticBody3D
## A red fuel drum, or a plastic one with a red band. Two rifle shots, a swing, or one from a
## shotgun or a sniper rifle, set it off; what is left stands burnt out until it is replaced.
## world_interactive_props.gd sets it down and settles what a blast does.
##
## It is in the group "barrels", so every gun, bolt and rocket already knows how to meet it.

signal struck(barrel: StaticBody3D, at: Vector3)
## Its fuse has run out: it is gone and the blast is due.
signal burst(barrel: StaticBody3D)

const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")

const Models := preload("res://scripts/world_gen/simready/simready_models.gd")

const HEALTH := 58.0
## Weapons count damage in zombie health, about 1 for a rifle round.
const HEALTH_PER_DAMAGE := 32.0
const RESPAWN_SECONDS := 120.0
const LEAK_SECONDS := 1.5
const SEEN_FROM := 150.0
## Half the width and the height of the plastic one.
const PLASTIC := Vector2(0.25, 0.96)

var pad := &""
## Where it goes, in world metres, and which way it is turned.
var spot := Vector3.ZERO
var yaw := 0.0
var grounded := false
var dead := false
var health := HEALTH
## Seconds until it goes off, or below zero while nothing has lit it.
var fuse := -1.0
## Seconds until a burnt one is replaced.
var left := 0.0
## Seconds it still hisses after a shot, and where from, in its own space.
var leaking := 0.0
var leak_at := Vector3.UP * 0.5

## How tall and how wide the whole one is.
var tall := Meshes.DRUM_HEIGHT
var wide := Meshes.DRUM_RADIUS

var gas := false  # A tank of propane: flamethrower/propane_tank.gd.

var _shape: CollisionShape3D
var _whole: Node3D
var _husk: MeshInstance3D
var _soot: MeshInstance3D
var _met := Vector3.INF

static var _scorch: Material
static var _band: CylinderMesh


func setup(place: StringName, at: Vector3, facing: float, plastic := false) -> void:
	name = "FuelBarrel"
	if plastic:
		tall = PLASTIC.y
		wide = PLASTIC.x
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
	visible = false
	set_meta(&"surface", "metal")
	_shape = CollisionShape3D.new()
	_shape.shape = CylinderShape3D.new()
	_shape.disabled = true
	add_child(_shape)
	_size(tall)
	_whole = _plastic_drum() if plastic else _piece(Meshes.drum(), Meshes.paint())
	_husk = _piece(Meshes.husk(), Meshes.paint())
	_husk.scale = Vector3(wide / Meshes.DRUM_RADIUS, 1.0, wide / Meshes.DRUM_RADIUS)
	if _scorch == null:
		_scorch = Meshes.scorch()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * 3.6
	_soot = _piece(sheet, _scorch)
	_soot.position.y = 0.025
	_soot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_husk.visible = false
	_soot.visible = false


## The red band says what is in it: it goes up just as the red drums do.
func _plastic_drum() -> Node3D:
	var drum := Node3D.new()
	add_child(drum)
	Models.show_all(drum, &"barrel")
	if _band == null:
		_band = CylinderMesh.new()
		_band.top_radius = PLASTIC.x + 0.004
		_band.bottom_radius = PLASTIC.x + 0.004
		_band.height = 0.2
		_band.radial_segments = 32
		_band.rings = 1
		_band.cap_top = false
		_band.cap_bottom = false
		var red := StandardMaterial3D.new()
		red.albedo_color = Meshes.RED
		red.roughness = 0.5
		_band.material = red
	var band := MeshInstance3D.new()
	band.name = "Band"
	band.mesh = _band
	band.position.y = 0.5
	band.visibility_range_end = Models.MODELS[&"barrel"]["sight"]
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drum.add_child(band)
	return drum


func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.visibility_range_end = SEEN_FROM
	add_child(piece)
	return piece


func _size(height: float) -> void:
	var can := _shape.shape as CylinderShape3D
	can.radius = wide + 0.015
	can.height = height
	_shape.position.y = height * 0.5


## Stand it on the floor found under it, square to that floor, and make it solid.
func ground(at: Vector3, up: Vector3) -> void:
	position = at
	var side := up.cross(Basis(Vector3.UP, yaw).z).normalized()
	basis = Basis(side, up, side.cross(up))
	grounded = true
	visible = true
	_shape.disabled = false
	add_to_group("barrels")


## The middle of it, in the scene.
func aim_center() -> Vector3:
	return global_transform * Vector3(0, tall * 0.5, 0)


## 0 if this line meets the drum, or -1. The same shape as the one that is solid.
func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
	var turn := global_transform.affine_inverse()
	var a := turn * from
	var way := turn.basis * dir
	var r := wide + 0.03
	var enter := 0.0
	var leave := INF
	# Between the two lids...
	if absf(way.y) < 0.00001:
		if a.y < 0.0 or a.y > tall:
			return -1
	else:
		var low := -a.y / way.y
		var high := (tall - a.y) / way.y
		enter = maxf(enter, minf(low, high))
		leave = minf(leave, maxf(low, high))
	# ...and inside the wall.
	var flat := Vector2(way.x, way.z)
	var start := Vector2(a.x, a.z)
	var square := flat.length_squared()
	if square < 0.0000001:
		if start.length() > r:
			return -1
	else:
		var half := start.dot(flat)
		var room := half * half - square * (start.length_squared() - r * r)
		if room < 0.0:
			return -1
		enter = maxf(enter, (-half - sqrt(room)) / square)
		leave = minf(leave, (-half + sqrt(room)) / square)
	if enter > leave:
		return -1
	_met = from + dir * enter
	return 0


## A hit, in the weapons' own damage. True if that was the end of it.
func take_hit(amount: float, _zone: int = 0) -> bool:
	if dead or not grounded or not is_finite(amount) or amount <= 0.0:
		return false
	var at := _met if _met.is_finite() and _met.distance_to(aim_center()) < 1.2 else aim_center()
	_met = Vector3.INF
	health -= amount * HEALTH_PER_DAMAGE
	leak_at = to_local(at)
	struck.emit(self, at)
	if health > 0.0:
		leaking = LEAK_SECONDS
		return false
	light(0.0)
	return true


## Set the fuse. One that is already burning keeps the shorter.
func light(seconds: float) -> void:
	if not dead and grounded:
		fuse = seconds if fuse < 0.0 else minf(fuse, seconds)


## Every frame.
func tick(delta: float) -> void:
	leaking = maxf(0.0, leaking - delta)
	if fuse >= 0.0:
		fuse -= delta
		if fuse <= 0.0:
			_go_off()


func _go_off() -> void:
	burn_out()
	burst.emit(self)


## Only what is left of it, without the blast.
func burn_out() -> void:
	fuse = -1.0
	dead = true
	health = 0.0
	leaking = 0.0
	left = RESPAWN_SECONDS
	# From here on it is only scrap: shots stop at it as they do at a wall.
	remove_from_group("barrels")
	_whole.visible = false
	_husk.visible = true
	_soot.visible = true
	_size(Meshes.HUSK_HEIGHT)


func respawn() -> void:
	dead = false
	health = HEALTH
	fuse = -1.0
	left = 0.0
	_whole.visible = true
	_husk.visible = false
	_soot.visible = false
	_size(tall)
	add_to_group("barrels")
