extends Node3D
## The live board that hangs over a bay: the last hit, the damage rate and the rack clock.

const Kit := preload("res://scripts/map_kit.gd")
const PANEL := Color("172636")
const ROW := Color("22384D")
const QUIET := Color("8FA6B8")
const BRIGHT := Color("FFFFFF")
const GOLD := Color("FFC23D")
const HOT := Color("FF8A5C")
const SIZE := Vector2(4.4, 1.12)
const BURST_GAP := 2.0
## Best rack times for this session, by bay. They outlive a trip to the Gunsmith.
static var _best: Dictionary = {}

var bay := 0
var tint := Color.WHITE
var has_rack := false
var distance := 0.0
var damage := 0.0
var zone := ""
var dps := 0.0

var _weapon := ""
var _burst_start := 0.0
var _burst_total := 0.0
var _last_hit := -100.0
var _hold := BURST_GAP
var _frame := -1
var _live := false
var _distance_text: Label3D
var _damage_text: Label3D
var _zone_text: Label3D
var _dps_text: Label3D
var _gun_text: Label3D
var _rack_text: Label3D


func _ready() -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3.ZERO, Vector3(SIZE.x, SIZE.y, 0.09), PANEL, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, SIZE.y * 0.5 - 0.03, 0.05), Vector3(SIZE.x, 0.06, 0.03), tint, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.37, 0.05), Vector3(SIZE.x - 0.12, 0.27, 0.012), ROW, Basis.IDENTITY, 0.0)
	kit.commit(self, Kit.glowing(), ["main"])
	var values: Array[Label3D] = []
	for i in 4:
		var x := (i - 1.5) * 1.06
		_text(["DISTANCE", "DAMAGE", "LAST HIT", "LIVE DPS"][i], Vector3(x, 0.37, 0.06), 40, QUIET)
		values.append(_text("--", Vector3(x, 0.07, 0.06), 100 if i != 2 else 62, BRIGHT))
	_distance_text = values[0]
	_damage_text = values[1]
	_zone_text = values[2]
	_dps_text = values[3]
	_gun_text = _text("", Vector3(-2.05, -0.37, 0.07), 46, BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	_rack_text = _text("", Vector3(2.05, -0.37, 0.07), 46, tint, HORIZONTAL_ALIGNMENT_RIGHT)
	clear_rack()


func _text(value: String, at: Vector3, size: int, color: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.font_size = size
	label.pixel_size = 0.0031
	label.outline_size = 0
	label.modulate = color
	label.horizontal_alignment = side
	label.double_sided = false
	label.position = at
	label.visibility_range_end = 40.0
	add_child(label)
	return label


func show_weapon(label: String, reach: float) -> void:
	var line := "UNARMED" if label.is_empty() else "%s   REACH %d m" % [label, roundi(reach)]
	if _gun_text.text != line:
		_gun_text.text = line


## One hit. Pellets that land together read as one shot.
## `cycle` is how long the weapon needs per shot, so a single hit already has an honest rate.
func record(amount: float, away: float, part: String, weapon: String, cycle: float, now: float) -> void:
	var frame := Engine.get_physics_frames()
	var together := frame == _frame and weapon == _weapon
	_hold = maxf(BURST_GAP, cycle * 1.6)
	if weapon != _weapon or now - _last_hit > _hold:
		_burst_start = now
		_burst_total = 0.0
	_weapon = weapon
	_frame = frame
	_last_hit = now
	_burst_total += amount
	damage = damage + amount if together else amount
	distance = away
	if not together or part == "HEADSHOT" or zone != "HEADSHOT":
		zone = part
	dps = _burst_total / maxf(now - _burst_start + cycle, 0.01)
	_live = true
	if not has_rack:
		_rack_text.text = ""
	_distance_text.text = "%.1f m" % distance if distance < 99.95 else "%d m" % roundi(distance)
	_damage_text.text = "%.2f" % damage
	_zone_text.text = zone
	_zone_text.modulate = GOLD if zone == "HEADSHOT" else (HOT if zone == "BULLSEYE" else BRIGHT)
	_dps_text.text = "%.1f" % dps
	_dps_text.modulate = GOLD


## The last rate stays up to be read, but dims once the burst is over.
func tick(now: float) -> void:
	if _live and now - _last_hit > _hold:
		_live = false
		_dps_text.modulate = QUIET


func rack_progress(down: int, total: int, elapsed: float, split: float) -> void:
	if down < total:
		_rack_text.text = "RACK %d/%d   %.2f s   SPLIT %.2f" % [down, total, elapsed, split]
		return
	var best := minf(elapsed, float(_best.get(bay, INF)))
	_best[bay] = best
	_rack_text.text = "CLEAR %.2f s   SPLIT %.2f   BEST %.2f" % [elapsed, split, best]


func clear_rack() -> void:
	if not has_rack:
		_rack_text.text = "HITS SHOW HERE"
	elif _best.has(bay):
		_rack_text.text = "RACK READY   BEST %.2f s" % _best[bay]
	else:
		_rack_text.text = "RACK READY"
