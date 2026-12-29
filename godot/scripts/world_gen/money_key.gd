extends RefCounted
## The key at a vault or at the bank. A tap puts away everything that is carried. Kept down, it
## counts money out again, faster and faster, until it is let go: so a player takes with them just
## what they mean to risk.

const HOLD := 0.5  # Seconds until the counting starts.
const EVERY := 0.2
const NOTES: Array[int] = [20, 20, 40, 40, 80, 100, 200, 200, 400, 500]  # Cash each time. The last one goes on.
const SCRAP_PART := 5  # For so much Cash, one Scrap.

var _down := -1.0  # How long the key has been down, or -1.
var _count := 0
var _seen := 0  # The frame it was last asked about.


## &"tap" when it is let go before the counting starts, &"out" each time that some more is to be
## counted out: see `portion`.
func tick(pressed: bool, delta: float) -> StringName:
	# Whoever walked away with the key down, or was interrupted, has let go of it.
	if Engine.get_process_frames() - _seen > 1:
		_down = -1.0
	_seen = Engine.get_process_frames()
	if pressed:
		_down = 0.0
		_count = 0
		return &""
	if _down < 0.0:
		return &""
	if not Input.is_action_pressed("interact"):
		var tapped := _count == 0
		_down = -1.0
		return &"tap" if tapped else &""
	_down += delta
	if _down < HOLD + _count * EVERY:
		return &""
	_count += 1
	return &"out"


## [Cash, Scrap] for this time.
func portion() -> Vector2i:
	var cash := NOTES[clampi(_count - 1, 0, NOTES.size() - 1)]
	return Vector2i(cash, ceili(cash / float(SCRAP_PART)))


func let_go() -> void:
	_down = -1.0


## How far the key is on its way to counting, for the ring round it, or -1.
func part() -> float:
	return _down / HOLD if _down > 0.12 and _count == 0 else -1.0


static func words(money: Vector2i) -> String:
	return "$%s and %s scrap" % [grouped(money.x), grouped(money.y)]


## 12,400 rather than 12400.
static func grouped(amount: int) -> String:
	var digits := str(absi(amount))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return ("-" if amount < 0 else "") + digits
