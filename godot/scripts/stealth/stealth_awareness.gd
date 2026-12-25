extends RefCounted
## Unaware, investigating, alerted. The numbers live on the zombie already: chasing is
## alerted, walking to a noise is investigating, and the rest is unaware.

enum State { UNAWARE, INVESTIGATING, ALERTED }


static func of(zombie: Node) -> int:
	if zombie == null or not is_instance_valid(zombie) or bool(zombie.get("dead")):
		return State.UNAWARE
	if bool(zombie.get("_chasing")):
		return State.ALERTED
	if float(zombie.get("_lure_left")) > 0.0:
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
