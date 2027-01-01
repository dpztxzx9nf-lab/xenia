extends RefCounted
## Paces work that looks the same whether it is done sixty times a second or in every frame of a fast game.
## Not for what moves close by or is steered: that belongs in every frame.
##   var _beat := Beat.new(1.0 / 60.0)
##   var owed := _beat.due(delta)
##   if owed > 0.0: _paint(owed)

var every: float
var _owed := -1.0


func _init(seconds: float) -> void:
	every = seconds


## The time since it was last done, once that is long enough, and 0 until then. The first time it is due at once.
func due(delta: float) -> float:
	if _owed < 0.0:
		_owed = 0.0
		return maxf(delta, 0.0001)
	_owed += delta
	# A game that runs at just this pace does it in every frame.
	if _owed < every * 0.95:
		return 0.0
	var owed := _owed
	_owed = 0.0
	return owed
