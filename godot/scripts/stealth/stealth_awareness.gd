extends RefCounted
## Unaware, investigating, alerted. The numbers live on the zombie already: chasing is
## alerted, walking to a noise is investigating, and the rest is unaware. Raiders are in the same
## group without those numbers, and null cannot be turned into a bool or a float.

enum State { UNAWARE, INVESTIGATING, ALERTED }


static func of(zombie: Node) -> int:
	if zombie == null or not is_instance_valid(zombie) or zombie.get("dead") == true:
		return State.UNAWARE
	if zombie.get("_chasing") == true:
		return State.ALERTED
	var lure_left: Variant = zombie.get("_lure_left")
	if lure_left is float and lure_left > 0.0:
		return State.INVESTIGATING
	return State.UNAWARE


static func unaware(zombie: Node) -> bool:
	return of(zombie) == State.UNAWARE


static func title(state: int) -> String:
	match state:
		State.ALERTED:
			return "ALERTED"
		State.INVESTIGATING:
			return "INVESTIGATING"
		_:
			return "UNAWARE"
