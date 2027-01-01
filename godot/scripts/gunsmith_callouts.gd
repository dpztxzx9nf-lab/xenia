extends Control

## The names of a weapon's pieces while the Gunsmith has it apart. Each piece gets a small
## label in a row above or below the weapon, and a thin line from the label to the piece.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Explode := preload("res://scripts/gunsmith_explode.gd")

const NAMES := {
	"receiver": "RECEIVER", "stock": "STOCK", "front": "BARREL + HANDGUARD", "muzzle": "MUZZLE", "optic": "OPTIC",
	"mag": "MAGAZINE", "under": "GRIP", "side": "RAIL", "action": "SLIDE", "handle": "CHARGING HANDLE",
	"pump": "PUMP", "cover": "FEED COVER", "round": "BOLT", "cylinder": "CYLINDER", "cases": "CARTRIDGES",
	"crane": "CRANE", "hammer": "HAMMER", "lever": "LEVER", "limb_r": "LIMBS",
}
## Weapons whose pieces go by another name.
const OWN := {
	"glock": {"receiver": "FRAME", "front": "BARREL"},
	"deagle": {"receiver": "FRAME", "front": "BARREL"},
	"revolver": {"receiver": "FRAME", "front": "BARREL", "stock": "GRIP"},
	"mossberg": {"front": "BARREL"},
	"mac1014": {"front": "BARREL"},
	"spas12": {"front": "BARREL"},
	"mp7": {"front": "BARREL"},
	"ruger22": {"front": "BARREL", "action": "BOLT"},
	"mini14": {"front": "BARREL", "action": "BOLT"},
	"lever3030": {"front": "BARREL", "action": "BOLT"},
	"m1911": {"receiver": "FRAME", "front": "BARREL"},
	"honeybadger": {"front": "HANDGUARD", "muzzle": "SILENCER", "action": "BOLT"},
	"galil": {"action": "BOLT"},
	"mp9": {"front": "BARREL", "action": "BOLT"},
	"staccato": {"receiver": "FRAME", "front": "BARREL"},
	"mcx_spear": {"front": "HANDGUARD", "action": "BOLT"},
	"vss": {"front": "HANDGUARD", "muzzle": "SILENCER", "action": "BOLT"},
	"ksg": {"front": "TWIN TUBES"},
	"m18": {"receiver": "FRAME", "front": "BARREL"},
	"uzi": {"front": "BARREL"},
	"sawed_off": {"front": "BARREL"},
	"bolt": {"front": "BARREL"},
	"crossbow": {"front": "FLIGHT RAIL", "muzzle": "RISER"},
}
## What is fitted there names the piece better than the place does.
const FITTED := {
	"muzzle": {"suppressor": "SUPPRESSOR", "short_can": "SUPPRESSOR", "heavy_can": "SUPPRESSOR", "bottle": "BOTTLE", "compensator": "COMPENSATOR", "brake": "MUZZLE BRAKE", "choke": "CHOKE"},
	"under": {"bare": "", "bipod": "BIPOD"},
	"side": {"none": "", "laser": "LASER", "red_laser": "LASER", "light": "FLASHLIGHT", "mini_light": "FLASHLIGHT", "search_light": "SEARCHLIGHT"},
}
const SLOT := {"muzzle": "muzzle", "under": "underbarrel", "side": "side"}
## Pieces named in the row under the weapon. The rest are named above it.
const BELOW := ["receiver", "mag", "under", "side", "pump", "crane", "lever"]

const INK := UiKit.INK
const LINE := Color(UiKit.AMBER, 0.80)
const PLATE := Color(UiKit.PLATE, 0.86)
const LIFT := 40.0
const GAP := 14.0
## How many corners of a piece are tried for the end of its line.
const TRIES := 600

## The part of the screen the labels may use, and a panel in it they keep clear of.
var area := Rect2()
var keep_clear := Rect2()
var font: Font

## [label, the mesh it names, whether it is in the lower row, where on the mesh its line ends],
## by piece.
var _rows := {}
var _ends := {}


func _init() -> void:
	name = "Callouts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Take the pieces of the weapon that has just been built or cut. A whole one has none.
func attach(explode: Explode, kind: String, build: Dictionary) -> void:
	var before := _rows
	_rows = {}
	var groups := explode.groups() if explode.open or explode.progress > 0.0 else {}
	for group: String in groups:
		var title := title_of(kind, group, build)
		var mesh := _largest(groups[group])
		if title == "" or mesh == null:
			continue
		var label: Label = before[group][0] if before.has(group) else _make(group)
		var spot: Vector3 = before[group][3] if before.has(group) and before[group][4] == mesh.mesh else _solid_spot(mesh.mesh)
		before.erase(group)
		label.text = title
		_rows[group] = [label, mesh, group in BELOW, spot, mesh.mesh]
	for group: String in before:
		(before[group][0] as Label).free()
		_ends.erase(group)


static func title_of(kind: String, group: String, build: Dictionary) -> String:
	if group == "optic":
		var sight := WeaponBuild.sight_def(kind, WeaponSights.DEFS.get(kind, {}), build)
		return "OPTIC" if String(sight.get("type", "")) in ["dot", "holo", "scope"] else "SIGHTS"
	if FITTED.has(group):
		var fitted := String(build.get(SLOT[group], ""))
		if (FITTED[group] as Dictionary).has(fitted):
			return FITTED[group][fitted]
	return String((OWN.get(kind, {}) as Dictionary).get(group, NAMES.get(group, "")))


## The names on show, by piece.
func shown() -> Dictionary:
	var made := {}
	for group: String in _rows:
		var label := _rows[group][0] as Label
		if label.is_visible_in_tree():
			made[group] = label.text
	return made


## Run last, once the pieces and the camera are where they will be drawn this frame.
func follow(camera: Camera3D, share: float, delta: float) -> void:
	var fade := smoothstep(0.45, 1.0, share)
	if fade <= 0.0:
		visible = false
		_ends.clear()
		return
	visible = true
	modulate.a = fade
	var high := INF
	var low := -INF
	var above: Array[Array] = []
	var below: Array[Array] = []
	for group: String in _rows:
		var row: Array = _rows[group]
		var label := row[0] as Label
		var mesh := row[1] as MeshInstance3D
		label.visible = mesh.is_visible_in_tree()
		if not label.visible:
			_ends.erase(group)
			continue
		var box := mesh.mesh.get_aabb()
		for i in 8:
			var y := camera.unproject_position(mesh.global_transform * box.get_endpoint(i)).y
			high = minf(high, y)
			low = maxf(low, y)
		(below if row[2] else above).append([group, label, camera.unproject_position(mesh.global_transform * (row[3] as Vector3))])
	_lay(above, high - LIFT, false, delta)
	_lay(below, low + LIFT, true, delta)
	queue_redraw()


## Spread one row of labels over their pieces, in the order the pieces stand on the screen.
func _lay(row: Array[Array], y: float, under: bool, delta: float) -> void:
	if row.is_empty():
		return
	row.sort_custom(func(a: Array, b: Array) -> bool: return a[2].x < b[2].x)
	for one in row:
		# The size a label had before its words changed would let it run into the next one.
		one[1].size = one[1].get_combined_minimum_size()
	var tall := (row[0][1] as Label).size.y
	y = clampf(y, area.position.y + tall * 0.5, area.end.y - tall * 0.5)
	var right := area.end.x
	if keep_clear.has_area() and y - tall * 0.5 < keep_clear.end.y:
		right = minf(right, keep_clear.position.x - GAP)
	var at := PackedFloat32Array()
	var edge := area.position.x
	for one in row:
		var wide: float = one[1].size.x
		var x := maxf(edge, one[2].x - wide * 0.5)
		at.append(x)
		edge = x + wide + GAP
	edge = right
	for i in range(row.size() - 1, -1, -1):
		at[i] = minf(at[i], edge - row[i][1].size.x)
		edge = at[i] - GAP
	for i in row.size():
		var group: String = row[i][0]
		var label := row[i][1] as Label
		var goal := Vector2(at[i], y - tall * 0.5)
		# Two pieces that pass each other while the weapon turns trade places without a jump.
		var spot: Vector2 = (_ends[group][2] as Vector2).lerp(goal, 1.0 - exp(-14.0 * delta)) if _ends.has(group) else goal
		label.position = spot.round()
		_ends[group] = [spot + Vector2(label.size.x * 0.5, 0.0 if under else tall), row[i][2], spot]


func _draw() -> void:
	for group: String in _ends:
		var from: Vector2 = _ends[group][0]
		var to: Vector2 = _ends[group][1]
		draw_line(from, to, LINE, 1.0, true)
		draw_circle(to, 4.0, PLATE, true, -1.0, true)
		draw_circle(to, 2.4, LINE, true, -1.0, true)


func _make(group: String) -> Label:
	var label := Label.new()
	label.name = group
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", INK)
	var plate := StyleBoxFlat.new()
	plate.bg_color = PLATE
	plate.border_color = Color(LINE, 0.45)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(3)
	plate.content_margin_left = 8
	plate.content_margin_right = 8
	plate.content_margin_top = 2
	plate.content_margin_bottom = 2
	label.add_theme_stylebox_override("normal", plate)
	add_child(label)
	return label


## The corner of a mesh nearest its middle. The middle itself can be the hole in a stock, or
## the air between two sights.
static func _solid_spot(mesh: Mesh) -> Vector3:
	var middle := mesh.get_aabb().get_center()
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var best := middle
	var near := INF
	for i in range(0, points.size(), maxi(1, points.size() / TRIES)):
		var away := points[i].distance_squared_to(middle)
		if away < near:
			near = away
			best = points[i]
	return best


## The line points at the biggest mesh of a piece.
static func _largest(nodes: Array) -> MeshInstance3D:
	var best: MeshInstance3D
	var most := 0.0
	for node: Node in nodes:
		var meshes: Array = [node] if node is MeshInstance3D and node.mesh != null else node.find_children("*", "MeshInstance3D", true, false)
		for mesh: MeshInstance3D in meshes:
			var size := mesh.mesh.get_aabb().size.length()
			if size > most:
				most = size
				best = mesh
	return best
