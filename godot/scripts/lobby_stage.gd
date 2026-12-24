extends Node3D
## The outpost lookout the lobby character stands on: a deck with a railing, a few supplies and
## a lamp, and a turntable that turns with them. The wallpaper from lobby_view.gd fills the rest.
##
## Everything is merged into one mesh for the deck and one for the turntable, so it costs little.

const MapKit := preload("res://scripts/map_kit.gd")
const STAND := Vector3(1.4, 0.0, 0.0)
const DECK_REACH := 2.45
const DECK_DEEP := 0.24
const TABLE_REACH := 0.66
const PULSE_SECONDS := 0.55

const PLATE := Color("4A5670")
const PLATE_LIGHT := Color("5B6985")
const TABLE := Color("39435C")
const FRAME := Color("2C3347")
const TRIM := Color("F2873A")
const CREAM := Color("F3E3C6")
const TEAL := Color("2F9C95")
const CRATE := Color("D9672E")
const OLIVE := Color("76834A")

var _table: Node3D
var _ring: StandardMaterial3D
var _ring_color := Color("F2873A")
var _pulse := 0.0


func _ready() -> void:
	position = STAND
	var kit := MapKit.new()
	kit.ground_shade = false
	_deck(kit)
	_railing(kit)
	_supplies(kit)
	_mast(kit)
	var paint := MapKit.painted()
	var made := kit.commit(self, paint, ["glow"])
	(made["glow"] as MeshInstance3D).material_override = MapKit.glowing()
	_turntable(paint)
	_contact_shadow()
	_lamp_light()


## Turn the turntable with the character.
func face(yaw: float) -> void:
	_table.rotation.y = yaw


## Light the turntable in an outfit's color. A pulse shows that the outfit just changed.
func show_outfit(color: Color, pulse: bool) -> void:
	_ring_color = color
	if pulse:
		_pulse = 1.0


func _process(delta: float) -> void:
	_pulse = move_toward(_pulse, 0.0, delta / PULSE_SECONDS)
	var lit := _ring_color.lerp(Color.WHITE, 0.55 * _pulse * _pulse)
	_ring.albedo_color = _ring.albedo_color.lerp(lit, 1.0 - exp(-14.0 * delta))


static func _octagon(reach: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in 8:
		outline.append(Vector2.from_angle(TAU * (i + 0.5) / 8.0) * reach)
	return outline


func _deck(kit: MapKit) -> void:
	kit.plate(_octagon(DECK_REACH), -DECK_DEEP, -0.05, FRAME)
	kit.plate(_octagon(DECK_REACH - 0.03), -0.05, -0.022, TRIM)
	# Eight floor plates with a dark joint between them.
	kit.plate(_octagon(DECK_REACH - 0.12), -0.022, -0.016, FRAME)
	for i in 8:
		var from := TAU * (i + 0.5) / 8.0 + 0.012
		var to := TAU * (i + 1.5) / 8.0 - 0.012
		var plate := PackedVector2Array()
		for corner: Array in [[TABLE_REACH + 0.10, from], [DECK_REACH - 0.17, from], [DECK_REACH - 0.17, to], [TABLE_REACH + 0.10, to]]:
			plate.append(Vector2.from_angle(corner[1]) * float(corner[0]))
		kit.plate(plate, -0.016, -0.006, PLATE if i % 2 == 0 else PLATE_LIGHT)


func _railing(kit: MapKit) -> void:
	var corners := _octagon(DECK_REACH - 0.10)
	# The back three sides. The front stays open toward the camera.
	var posts: Array[Vector3] = []
	for i: int in [4, 5, 6]:
		var a := corners[i]
		var b := corners[(i + 1) % 8]
		for step in 2:
			var at := a.lerp(b, step * 0.5)
			posts.append(Vector3(at.x, 0.0, at.y))
	posts.append(Vector3(corners[7].x, 0.0, corners[7].y))
	for i in posts.size():
		var post := posts[i]
		var turn := Basis(Vector3.UP, -atan2(post.z, post.x))
		kit.box(post + Vector3.UP * 0.40, Vector3(0.07, 0.84, 0.07), FRAME, turn, 0.012)
		kit.box(post + Vector3.UP * 0.02, Vector3(0.16, 0.05, 0.16), TRIM, turn, 0.012)
		if i == 0:
			continue
		var before := posts[i - 1]
		kit.tube(before + Vector3.UP * 0.84, post + Vector3.UP * 0.84, 0.034, CREAM, 10)
		kit.tube(before + Vector3.UP * 0.46, post + Vector3.UP * 0.46, 0.017, TEAL, 8)
		# A solid kick panel along the floor.
		var along := post - before
		kit.box((before + post) * 0.5 + Vector3.UP * 0.13, Vector3(along.length() - 0.10, 0.17, 0.03), TEAL,
				Basis(Vector3.UP, -atan2(along.z, along.x)), 0.008)


func _crate(kit: MapKit, at: Vector3, size: Vector3, color: Color, turn: float) -> void:
	var held := kit.frame
	kit.frame = held * Transform3D(Basis(Vector3.UP, turn), at)
	kit.box(Vector3.UP * size.y * 0.5, size * Vector3(0.96, 0.96, 0.96), color)
	# Lid, straps and corner feet keep the silhouette readable from the menu camera.
	kit.box(Vector3.UP * size.y * 0.90, Vector3(size.x, size.y * 0.16, size.z), color.lightened(0.14), Basis.IDENTITY, 0.02)
	for side: float in [-0.28, 0.28]:
		kit.box(Vector3(size.x * side, size.y * 0.5, 0.0), Vector3(0.05, size.y * 1.01, size.z * 1.02), FRAME, Basis.IDENTITY, 0.008)
	kit.box(Vector3(0.0, size.y * 0.72, size.z * 0.5), Vector3(0.10, 0.07, 0.03), CREAM, Basis.IDENTITY, 0.006)
	kit.frame = held


func _supplies(kit: MapKit) -> void:
	_crate(kit, Vector3(1.38, 0.0, -1.05), Vector3(0.78, 0.46, 0.52), CRATE, -0.42)
	_crate(kit, Vector3(1.34, 0.46, -1.08), Vector3(0.52, 0.32, 0.38), OLIVE, -0.16)
	_crate(kit, Vector3(-1.50, 0.0, -0.92), Vector3(0.66, 0.40, 0.46), TEAL, 0.52)
	# A water can beside the crates.
	kit.box(Vector3(1.86, 0.22, -0.52), Vector3(0.20, 0.40, 0.30), OLIVE, Basis(Vector3.UP, 0.35), 0.03)
	kit.tube(Vector3(1.86, 0.42, -0.60), Vector3(1.86, 0.48, -0.60), 0.035, CREAM)


func _mast(kit: MapKit) -> void:
	var foot := Vector3(-1.02, 0.0, -1.62)
	kit.box(foot + Vector3.UP * 0.05, Vector3(0.34, 0.10, 0.34), TRIM, Basis.IDENTITY, 0.02)
	kit.tube(foot, foot + Vector3.UP * 2.70, 0.055, FRAME, 10, 0.040)
	kit.tube(foot + Vector3.UP * 2.62, foot + Vector3(0.62, 2.78, 0.20), 0.028, FRAME, 8)
	kit.box(foot + Vector3(0.66, 2.74, 0.21), Vector3(0.34, 0.09, 0.20), CREAM, Basis(Vector3.UP, -0.32), 0.02)
	# A swallow-tailed pennant with a cream band, in the game's own colors.
	var top := foot + Vector3(-0.05, 2.46, 0.0)
	for facing: float in [-1.0, 1.0]:
		var lift := top + Vector3(0.0, 0.0, 0.004 * facing)
		var out := Vector3(0, 0, facing)
		for half: float in [0.0, -0.20]:
			# Upper and lower halves meet at the notch in the tail.
			var tip := Vector3(-0.60, -0.02 if half == 0.0 else -0.38, 0.0)
			var notch := Vector3(-0.44, -0.20, 0.0)
			var edge := Vector3(0.0, half, 0.0)
			var under := Vector3(0.0, half - 0.20, 0.0)
			var far := [tip, notch] if half == 0.0 else [notch, tip]
			kit.quad(lift + edge.lerp(far[0], 0.22), lift + far[0], lift + far[1], lift + under.lerp(far[1], 0.22), out, TRIM)
			kit.quad(lift + edge, lift + edge.lerp(far[0], 0.22), lift + under.lerp(far[1], 0.22), lift + under, out, CREAM)
	kit.batch = "glow"
	kit.box(foot + Vector3(0.66, 2.685, 0.21), Vector3(0.28, 0.03, 0.15), Color("FFE3A8"), Basis(Vector3.UP, -0.32), 0.0)
	kit.batch = "main"


func _turntable(paint: Material) -> void:
	_table = Node3D.new()
	_table.name = "Turntable"
	add_child(_table)
	var kit := MapKit.new()
	kit.ground_shade = false
	kit.tube(Vector3.DOWN * 0.03, Vector3.DOWN * 0.001, TABLE_REACH, TABLE, 56)
	for i in 12:
		# Short marks around the rim make the turn easy to see.
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0)
		kit.box(out * (TABLE_REACH - 0.115), Vector3(0.10 if i % 3 == 0 else 0.05, 0.004, 0.022), CREAM, Basis(Vector3.UP, TAU * i / 12.0), 0.0)
	kit.commit(_table, paint)

	_ring = StandardMaterial3D.new()
	_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.albedo_color = _ring_color
	var band := TorusMesh.new()
	band.inner_radius = TABLE_REACH
	band.outer_radius = TABLE_REACH + 0.055
	band.rings = 56
	band.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = band
	ring.material_override = _ring
	ring.scale.y = 0.35
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


## A soft patch under the feet, so the character stays grounded in every wallpaper's light.
func _contact_shadow() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(0.05, 0.04, 0.09, 0.62), Color(0.05, 0.04, 0.09, 0.30), Color(0.05, 0.04, 0.09, 0.0)])
	var patch := GradientTexture2D.new()
	patch.gradient = fade
	patch.width = 64
	patch.height = 64
	patch.fill = GradientTexture2D.FILL_RADIAL
	patch.fill_from = Vector2(0.5, 0.5)
	patch.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = patch
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.95, 0.80)
	var shadow := MeshInstance3D.new()
	shadow.mesh = plane
	shadow.material_override = material
	shadow.position.y = 0.006
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)


func _lamp_light() -> void:
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.36, 2.50, -1.30)
	lamp.light_color = Color("FFC27A")
	lamp.light_energy = 1.5
	lamp.omni_range = 4.6
	add_child(lamp)
