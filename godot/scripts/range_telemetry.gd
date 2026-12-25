extends Node3D
## The live board that hangs over a bay: the last hit, the damage rate, time to kill, totals and
## accuracy since the last reset, and the rack clock.

const Kit := preload("res://scripts/map_kit.gd")
const Zombie := preload("res://scripts/zombie.gd")
const PANEL := Color("172636")
const ROW := Color("22384D")
const QUIET := Color("8FA6B8")
const BRIGHT := Color("FFFFFF")
const GOLD := Color("FFC23D")
const HOT := Color("FF8A5C")
const SIZE := Vector2(4.4, 1.62)
const BURST_GAP := 2.0
const NAMES: Array[String] = ["DISTANCE", "DAMAGE", "LAST HIT", "LIVE DPS", "TIME TO KILL", "TOTAL DAMAGE", "ACCURACY", "HITS / SHOTS"]
## What TIME TO KILL is measured against: a standard zombie at full health.
const FOE_HEALTH := Zombie.MAX_HEALTH
## Best rack times for this session, by bay. They outlive a trip to the Gunsmith.
static var _best: Dictionary = {}

var bay := 0
var tint := Color.WHITE
var has_rack := false
var distance := 0.0
var damage := 0.0
var zone := ""
var dps := 0.0
## Seconds from the first shot to the last one needed, at the last hit's damage.
var ttk := 0.0
var total := 0.0
var hits := 0
var shots := 0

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
var _ttk_text: Label3D
var _total_text: Label3D
var _accuracy_text: Label3D
var _count_text: Label3D
var _gun_text: Label3D
var _rack_text: Label3D
## The gold plate that lights behind the word HEADSHOT.
var _badge: MeshInstance3D


func _ready() -> void:
	var top := SIZE.y * 0.5
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3.ZERO, Vector3(SIZE.x, SIZE.y, 0.09), PANEL, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, top - 0.03, 0.05), Vector3(SIZE.x, 0.06, 0.03), tint, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.16, 0.05), Vector3(SIZE.x - 0.24, 0.012, 0.012), ROW.lightened(0.12), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.17 - top, 0.05), Vector3(SIZE.x - 0.12, 0.27, 0.012), ROW, Basis.IDENTITY, 0.0)
	kit.commit(self, Kit.glowing(), ["main"])
	var values: Array[Label3D] = []
	for i in NAMES.size():
		var x := (i % 4 - 1.5) * 1.06
		var y := 0.62 - 0.55 * (i / 4)
		_text(NAMES[i], Vector3(x, y, 0.06), 38, QUIET)
		values.append(_text("--", Vector3(x, y - 0.25, 0.07), 62 if i == 2 else (92 if i < 4 else 76), BRIGHT))
	_distance_text = values[0]
	_damage_text = values[1]
	_zone_text = values[2]
	_dps_text = values[3]
	_ttk_text = values[4]
	_total_text = values[5]
	_accuracy_text = values[6]
	_count_text = values[7]
	_badge = MeshInstance3D.new()
	var plate := QuadMesh.new()
	plate.size = Vector2(1.04, 0.27)
	_badge.mesh = plate
	_badge.material_override = Boot.unshaded(GOLD)
	_badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_badge.position = _zone_text.position - Vector3(0, 0, 0.012)
	_badge.hide()
	add_child(_badge)
	_gun_text = _text("", Vector3(-2.05, 0.17 - top, 0.07), 46, BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	_rack_text = _text("", Vector3(2.05, 0.17 - top, 0.07), 46, tint, HORIZONTAL_ALIGNMENT_RIGHT)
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
	label.visibility_range_end = 15.0 # Read from its own bay, and not drawn from the next.
	add_child(label)
	return label


func show_weapon(label: String, reach: float) -> void:
	_gun_text.text = "UNARMED" if label.is_empty() else "%s   REACH %d m" % [label, roundi(reach)]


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
	total += amount
	damage = damage + amount if together else amount
	distance = away
	if not together or part == "HEADSHOT" or zone != "HEADSHOT":
		zone = part
	dps = _burst_total / maxf(now - _burst_start + cycle, 0.01)
	ttk = maxf(0.0, ceilf(FOE_HEALTH / maxf(damage, 0.001) - 0.0001) - 1.0) * cycle
	_live = true
	if not has_rack:
		_rack_text.text = ""
	var head := zone == "HEADSHOT"
	_distance_text.text = "%.1f m" % distance if distance < 99.95 else "%d m" % roundi(distance)
	_damage_text.text = "%.2f" % damage
	_damage_text.modulate = GOLD if head else BRIGHT
	_zone_text.text = zone
	_zone_text.modulate = PANEL if head else (HOT if zone == "BULLSEYE" else BRIGHT)
	_badge.visible = head
	_dps_text.text = "%.1f" % dps
	_dps_text.modulate = GOLD
	_ttk_text.text = "1 SHOT" if ttk <= 0.0 else "%.2f s" % ttk
	_total_text.text = "%.1f" % total
	# A saw bites every tick, so it has no shots to count.
	if not together and weapon != "chainsaw":
		hits += 1
		_show_accuracy()


## Rounds fired from this bay, whether they land or not.
func count_shots(fired: int) -> void:
	shots += fired
	_show_accuracy()


func accuracy() -> int:
	return roundi(100.0 * minf(1.0, float(hits) / maxf(1.0, shots)))


# A rocket can land after a reset, so there are never fewer shots than hits.
func _show_accuracy() -> void:
	var fired := maxi(shots, hits)
	_accuracy_text.text = "%d%%" % accuracy()
	_count_text.text = "%d / %d" % [hits, fired]


## Clears every number, but keeps the weapon and the rack clock.
func reset() -> void:
	distance = 0.0
	damage = 0.0
	zone = ""
	dps = 0.0
	ttk = 0.0
	total = 0.0
	hits = 0
	shots = 0
	_weapon = ""
	_burst_total = 0.0
	_last_hit = -100.0
	_frame = -1
	_live = false
	_badge.hide()
	for label: Label3D in [_distance_text, _damage_text, _zone_text, _dps_text, _ttk_text, _total_text, _accuracy_text, _count_text]:
		label.text = "--"
		label.modulate = BRIGHT


## The last rate stays up to be read, but dims once the burst is over.
func tick(now: float) -> void:
	if _live and now - _last_hit > _hold:
		_live = false
		_dps_text.modulate = QUIET


func rack_progress(down: int, total_plates: int, elapsed: float, split: float) -> void:
	if down < total_plates:
		_rack_text.text = "RACK %d/%d   %.2f s   SPLIT %.2f" % [down, total_plates, elapsed, split]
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
