extends RefCounted
## The key at a vault or at the bank. A tap puts away everything that is carried. Kept down, it
## counts things out again, faster and faster, until it is let go: so a player takes with them just
## what they mean to risk.

const Materials := preload("res://scripts/trade/materials.gd")
const HOLD := 0.5  # Seconds until the counting starts.
const EVERY := 0.2
const PIECES: Array[int] = [2, 2, 4, 4, 8, 10, 20, 20, 40, 50]  # Hardware each time. The last one goes on.
const SCRAP_EACH := 2  # Scrap for each of them.
const GOODS: Array[int] = [1, 1, 1, 2, 2, 3, 4, 5, 8, 10]  # And so many of every kind of goods.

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


## [Hardware, Scrap] for this time.
func portion() -> Vector2i:
	var hardware := PIECES[clampi(_count - 1, 0, PIECES.size() - 1)]
	return Vector2i(hardware, hardware * SCRAP_EACH)


func goods_portion() -> int:
	return GOODS[clampi(_count - 1, 0, GOODS.size() - 1)]


func let_go() -> void:
	_down = -1.0


## How far the key is on its way to counting, for the ring round it, or -1.
func part() -> float:
	return _down / HOLD if _down > 0.12 and _count == 0 else -1.0


## "12 hardware, 7 nails and 6 to trade". `goods` is how many things that are good for trading.
static func words(money: Vector2i, goods := 0) -> String:
	var parts: Array[String] = []
	if money.x > 0 or money.y <= 0 and goods <= 0:
		parts.append("%s hardware" % grouped(money.x))
	if money.y > 0:
		parts.append(Materials.cost_words(money.y))
	if goods > 0:
		parts.append("%s trade goods" % grouped(goods))
	if parts.size() == 1:
		return parts[0]
	var last: String = parts[-1]
	var head := ", ".join(parts.slice(0, -1))
	return "%s, and %s" % [head, last] if " and " in head else "%s and %s" % [head, last]


static func count(goods: Dictionary) -> int:
	return goods.values().reduce(func(sum: int, some: int) -> int: return sum + some, 0)


## 12,400 rather than 12400.
static func grouped(amount: int) -> String:
	var digits := str(absi(amount))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return ("-" if amount < 0 else "") + digits
