extends "res://scripts/solo_arena_bot.gd"

# All ladder weapons are already supported by the shared single-ray shot and
# avatar code. Use their real in-game ammo, damage, cadence, and reload stats.
func reset_for_round(at: Vector3, kind: String, difficulty: int) -> void:
	super.reset_for_round(at, "m4", difficulty)
	weapon_id = kind
	_gun = Weapons.spec(weapon_id)
	rounds_in_magazine = int(_gun["mag"])
	reserve_ammo = int(_gun["reserve"])
	humanoid.set_weapon(weapon_id)
	humanoid.set_weapon_pose(-1.0, 0.0)

