extends SceneTree

## Checks that every Gunsmith part touches the weapon it is fitted to, on the weapon as it
## looks with that part on. Run it after changing a model or a socket:
##
##   godot --headless --path godot --script res://tools/check_gunsmith_fit.gd [-- m4 glock ...]

const GAP := 0.0008  # the most daylight allowed under a mounting face, in metres
const SUNK := 0.0045  # the most a mounting face may sit inside the weapon
const LOOSE := 0.0030  # the most room between a collar and the barrel or tube inside it

const Sockets := preload("res://scripts/weapon_sockets.gd")

var _bad := 0
var _checked := 0


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var build: Node = root.get_node("WeaponBuild")
	var Model: GDScript = load("res://scripts/rifle_mockup.gd")
	var only := OS.get_cmdline_user_args()
	for kind: String in build.weapons():
		if not only.is_empty() and kind not in only:
			continue
		for category: String in build.slots(kind):
			if category == "finish":
				continue
			for part: Dictionary in build.parts(kind, category):
				for slot: int in (build.side_slots(kind) if category == "side" and part["id"] != "none" else 1):
					var spec: Dictionary = build.defaults(kind)
					spec[category] = part["id"]
					spec["side_slot"] = slot
					var gun: Node3D = Model.new()
					gun.use_saved_build = true
					gun.preview_spec = spec
					root.add_child(gun)
					gun.show_kind(kind)
					_check(gun, "%s %s %s%s" % [kind, category, part["id"], " slot %d" % slot if category == "side" else ""])
					gun.free()
	print("CHECK-GUNSMITH %d joints, %d bad" % [_checked, _bad])
	quit(int(_bad > 0 or _checked == 0))


func _check(gun: Node3D, title: String) -> void:
	var model := gun.get_node("Model") as Node3D
	var faces := PackedVector3Array()
	for piece in model.get_children():
		if piece is MeshInstance3D and piece.name not in ["Optic", "Glass"]:
			faces.append_array(piece.transform * (piece.mesh as Mesh).get_faces())
	var mag := model.get_node_or_null("Mag") as MeshInstance3D
	if mag and mag.has_node("Rounds"):
		_check_well(model, mag, title)
	for piece: Node in model.find_children("*", "MeshInstance3D", true, false):
		for joint: Array in piece.get_meta("seat", []):
			var into: Vector3 = (joint[1] as Vector3).normalized()
			# Rays over the whole mounting face. Rails have gaps between their teeth and
			# handguards have slots, so it has to be touching at a third of them.
			var gaps: Array[float] = []
			var across := into.cross(Vector3.RIGHT)
			for x in 9:
				for z in 5:
					var from: Vector3 = joint[0] + Vector3.RIGHT * (x - 4) * 0.0035 + across * (z - 2) * 0.0035 - into * 0.030
					gaps.append(_hit(faces, from, into) - 0.030)
			gaps.sort()
			var touching := gaps.filter(func(gap: float) -> bool: return gap <= GAP and gap >= -SUNK)
			_checked += 1
			if touching.size() < gaps.size() / 3:
				_fail(title, piece.name, gaps[gaps.size() / 3])
		if piece.has_meta("barrel"):
			var joint: Array = piece.get_meta("barrel")
			# The tube has to fill the collar on every side that is not open.
			var worst := -INF
			var hits := 0
			for turn in 8:
				var out := Vector3(0.0, cos(TAU * turn / 8.0), sin(TAU * turn / 8.0))
				var wide := 0.0
				for x: float in [-0.004, 0.0]:
					var far := _hit(faces, joint[0] + Vector3(x, 0.0, 0.0), out, true)
					if far < INF:
						wide = maxf(wide, far)
				if wide > 0.0:
					hits += 1
					worst = maxf(worst, float(joint[1]) - wide)
			_checked += 1
			if hits < 5 or worst > LOOSE:
				_fail(title, piece.name, worst if hits >= 5 else INF)


## A window magazine has to reach up past the lowest edge of the well, front and back.
func _check_well(model: Node3D, mag: MeshInstance3D, title: String) -> void:
	var body := ((model.get_node("Body") as MeshInstance3D).mesh as Mesh).get_faces()
	var box := mag.mesh.get_aabb()
	var gap := 0.0
	for t: float in [0.15, 0.4, 0.65]:
		# Just outside the magazine's side wall, near its top.
		var ring: Array = Sockets.of(title.get_slice(" ", 0))["mag"]["slices"][0]
		var edge := INF
		for out: float in [0.001, 0.002, 0.003, 0.005]:
			var spot := Vector3(lerpf(ring[1], ring[2], t), -0.3, float(ring[3]) + out)
			edge = minf(edge, spot.y + _hit(body, spot, Vector3.UP))
		gap = maxf(gap, edge - box.end.y)
	_checked += 1
	if gap > 0.0:
		_fail(title, "Magazine", gap)


func _fail(title: String, piece: String, gap: float) -> void:
	_bad += 1
	print("  %s: %s is %s" % [title, piece, "not touching anything" if gap == INF else "%.1f mm %s" % [absf(gap) * 1000.0, "off the weapon" if gap > 0.0 else "inside it"]])


## How far along the ray the weapon starts. With `through`, the first face seen from behind,
## which is the outside of a tube the ray starts in.
func _hit(faces: PackedVector3Array, from: Vector3, way: Vector3, through := false) -> float:
	var best := INF
	for i in range(0, faces.size(), 3):
		if through and (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(way) <= 0.0:
			continue
		var at: Variant = Geometry3D.ray_intersects_triangle(from, way, faces[i], faces[i + 1], faces[i + 2])
		if at != null:
			best = minf(best, from.distance_to(at))
	return best
