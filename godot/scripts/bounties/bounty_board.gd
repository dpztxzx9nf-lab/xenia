extends Node3D
## A notice board of planks beside a stall, with a paper for each contract that is still to be had.
## +z looks at whoever reads it, and the floor is at y = 0.

const Kit := preload("res://scripts/map_kit.gd")
const Plan := preload("res://scripts/bounties/job_plan.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")

const SEEN_FROM := 70.0
const READ_FROM := 14.0
## Where it stands beside a stall, in the stall's own space, and how far it is turned to the front.
const BESIDE := Vector3(2.42, 0.0, 0.1)
const TURNED := -0.18
const FRONT := Vector3(0.0, 0.0, 1.2)
const PAPER := Vector2(0.37, 0.43)
const SPOTS: Array[Vector2] = [Vector2(-0.41, 1.69), Vector2(0.01, 1.71), Vector2(0.42, 1.68), Vector2(-0.21, 1.21), Vector2(0.23, 1.2)]
const TILTS: Array[float] = [0.04, -0.03, 0.02, -0.05, 0.03]

const WOOD := Color("7A5636")
const POST := Color("60432E")
const PLANK := Color("A87B4C")
const INK := Color("0F0A07")
const INK_SIZE := 43
const SHEETS: Array[Color] = [Color("CDBE9C"), Color("C4B48F"), Color("D1C4A5"), Color("C7B893"), Color("CDBE9C")]  # Dark enough to read in the sun.
const PINS: Array[Color] = [Color("C8402F"), Color("3E6FA8"), Color("C8402F"), Color("D9A441"), Color("3E6FA8")]

static var _wood: Mesh
static var _sheets: Array[Mesh] = []
static var _paint: Material

var number := 0
var papers: Array[MeshInstance3D] = []


func setup(which: int, stall: Transform3D, covered: bool) -> void:
	number = which
	name = "Board_%d" % which
	transform = stall * Transform3D(Basis(Vector3.UP, TURNED), BESIDE)
	if _wood == null:
		_paint = WorldStyle.loose()
		_wood = _made(_draw_frame)
		for i in SPOTS.size():
			_sheets.append(_made(_draw_sheet.bind(i)))
	var frame := _show(_wood, SEEN_FROM)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if covered else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(frame)
	var head := _words("BOUNTIES", 84, 0.0021, Color("F0E6CC"))
	head.position = Vector3(0, 2.045, 0.052)
	head.visibility_range_end = 40.0
	add_child(head)
	for i in SPOTS.size():
		var sheet := _show(_sheets[i], 34.0)
		sheet.position = Vector3(SPOTS[i].x, SPOTS[i].y, 0.048)
		sheet.rotation.z = TILTS[i]
		var text := _words("", INK_SIZE, 0.00104, INK)
		text.shaded = false  # The shine of the sun on it made black ink pale.
		text.name = "Text"
		text.width = (PAPER.x - 0.05) / text.pixel_size
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.position = Vector3(0, -0.018, 0.018)  # Over the corners that curl up, or they hide the last lines.
		text.visibility_range_end = READ_FROM
		sheet.add_child(text)
		sheet.visible = false
		add_child(sheet)
		papers.append(sheet)
	var body := StaticBody3D.new()
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.42, 2.2, 0.16)
	shape.shape = box
	shape.position.y = 1.1
	body.add_child(shape)


static func clear() -> void:
	_wood = null
	_sheets.clear()
	_paint = null


func front() -> Vector3:
	return to_global(FRONT)


## A place in it that a look has to be on, for the use key.
func middle() -> Vector3:
	return to_global(Vector3(0, 1.45, 0.06))


## Only what this player can still take hangs there.
func pin(jobs: Array[Dictionary], gone: Callable) -> void:
	for i in papers.size():
		var up: bool = i < jobs.size() and not gone.call(jobs[i]["id"])
		papers[i].visible = up
		if up:
			var job := jobs[i]
			var said := "%s\n%s" % [job["title"], "\n".join(job["pays"].map(func(row: Array) -> String: return Plan.Trade.row_words([row])))]
			if job["part"] != "":
				said += "\n+ %s" % String(Registry.SPECS[job["part"]]["short"]).capitalize()
			elif job["plan"]:
				said += "\n+ blueprint"
			_write(papers[i].get_node(^"Text"), said)


## As large as the paper allows.
static func _write(text: Label3D, said: String) -> void:
	text.text = said
	var size := INK_SIZE
	while size > 26:
		var room := (PAPER - Vector2(0.05, 0.06)) / text.pixel_size
		if text.font.get_multiline_string_size(said, HORIZONTAL_ALIGNMENT_CENTER, room.x, size).y + said.count("\n") <= room.y:
			break
		size -= 1
	text.font_size = size


static func _words(said: String, size: int, pixel: float, tint: Color) -> Label3D:
	var made := Label3D.new()
	made.text = said
	made.font = UiKit.far_font()
	made.font_size = size
	made.pixel_size = pixel
	made.outline_size = 0
	made.modulate = tint
	made.shaded = true
	made.double_sided = false
	return made


func _show(mesh: Mesh, seen: float) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = _paint
	piece.visibility_range_end = seen
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func _made(draw: Callable) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	var root := Node3D.new()
	kit.commit(root, null)
	var mesh := (root.get_child(0) as MeshInstance3D).mesh
	root.free()
	return mesh


static func _draw_frame(kit: Kit) -> void:
	for x: float in [-0.68, 0.68]:
		kit.box(Vector3(x, 1.08, 0.0), Vector3(0.09, 2.16, 0.09), POST)
		kit.box(Vector3(x, 0.05, 0.0), Vector3(0.12, 0.10, 0.44), POST.darkened(0.1))
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(x, 0.2, 0.12 * way), Vector3(0.05, 0.34, 0.05), POST.darkened(0.06), Basis(Vector3.RIGHT, -0.62 * way))
	for i in 5:
		kit.box(Vector3(0.0, 1.03 + 0.198 * i, 0.012), Vector3(1.30, 0.19, 0.03), PLANK if i % 2 == 0 else PLANK.darkened(0.09))
	for z: float in [-1.0, 1.0]:
		kit.box(Vector3(0.0, 1.45, -0.02), Vector3(0.07, 1.0, 0.03), WOOD, Basis(Vector3.BACK, 0.72 * z))
	# The headboard with the name on it, and a plank over it that keeps the rain off.
	kit.box(Vector3(0.0, 2.045, 0.02), Vector3(1.24, 0.20, 0.05), WOOD.darkened(0.35))
	kit.box(Vector3(0.0, 2.20, 0.05), Vector3(1.60, 0.035, 0.30), WOOD, Basis(Vector3.RIGHT, 0.16))
	kit.box(Vector3(0.0, 0.915, 0.035), Vector3(1.30, 0.045, 0.08), WOOD)
	for x: float in [-0.6, 0.6]:
		for i in 5:
			kit.tube(Vector3(x, 1.03 + 0.198 * i, 0.026), Vector3(x, 1.03 + 0.198 * i, 0.031), 0.009, Color("7E8891"), 6)


static func _draw_sheet(kit: Kit, i: int) -> void:
	var half := PAPER * 0.5
	var tint := SHEETS[i]
	# The lower corners have curled up a little.
	var low := Vector3(0, -half.y, 0.016)
	kit.quad(Vector3(-half.x, half.y, 0), Vector3(-half.x, -half.y * 0.5, 0.001), Vector3(half.x, -half.y * 0.5, 0.001), Vector3(half.x, half.y, 0), Vector3.BACK, tint)
	kit.quad(Vector3(-half.x, -half.y * 0.5, 0.001), low + Vector3(-half.x, 0, 0), low + Vector3(half.x, 0, -0.008), Vector3(half.x, -half.y * 0.5, 0.001), Vector3.BACK, tint.darkened(0.04))
	kit.tube(Vector3(0, half.y - 0.028, 0), Vector3(0, half.y - 0.028, 0.012), 0.011, PINS[i], 10)
