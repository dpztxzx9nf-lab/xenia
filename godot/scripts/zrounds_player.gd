extends "res://scripts/player.gd"
## The player in Zombie Rounds: guns that can be upgraded, and a count of rounds that hit.

const Upgrades := preload("res://scripts/zrounds_upgrades.gd")

var tiers: Dictionary = {}  # weapon -> tier. Missing means as bought.
var rounds_fired := 0
var rounds_hit := 0
var _last_hit := 0


func tier_of(kind: String) -> int:
	return clampi(int(tiers.get(kind, Upgrades.FIRST)), Upgrades.FIRST, Upgrades.TOP)


func mag_size(kind: String) -> int:
	return Upgrades.rounds(WeaponBuild.mag_size(kind, int(Weapons.spec(kind)["mag"])), tier_of(kind))


func reserve_size(kind: String) -> int:
	return Upgrades.rounds(int(Weapons.spec(kind)["reserve"]), tier_of(kind))


func clear_count() -> void:
	rounds_fired = 0
	rounds_hit = 0
	_last_hit = 0


func accuracy() -> float:
	return clampf(float(rounds_hit) / rounds_fired, 0.0, 1.0) if rounds_fired > 0 else 0.0


func reload_time() -> float:
	return super.reload_time() * float(Upgrades.RELOAD[tier_of(weapon)])


func grant_round_ammo(pistol: String) -> void:
	for kind: String in _ammo:
		var bag: Dictionary = _ammo[kind]
		var most := reserve_size(kind)
		bag["reserve"] = most if kind == pistol else mini(most, int(bag["reserve"]) + mag_size(kind))


func _ensure_ammo(kind: String) -> void:
	if kind == "" or _ammo.has(kind) or Weapons.spec(kind).is_empty():
		return
	_ammo[kind] = {"mag": mag_size(kind), "reserve": reserve_size(kind)}


func _start_reload() -> void:
	if weapon == "" or _reloading:
		return
	_ensure_ammo(weapon)
	var bag: Dictionary = _ammo[weapon]
	if int(bag["mag"]) >= mag_size(weapon) or int(bag["reserve"]) <= 0:
		return
	_reloading = true
	_reload_left = reload_time()
	_stop_saw()


func _finish_reload() -> void:
	_reloading = false
	_reload_left = 0.0
	if weapon == "" or not _ammo.has(weapon):
		return
	var bag: Dictionary = _ammo[weapon]
	var take := mini(mag_size(weapon) - int(bag["mag"]), int(bag["reserve"]))
	bag["mag"] = int(bag["mag"]) + take
	bag["reserve"] = int(bag["reserve"]) - take


func _shoot(gun: Dictionary) -> void:
	rounds_fired += 1
	super._shoot(gun)


func _hurt_combat_target(node: Node, amount: float, zone: int = Zombie.Zone.BODY, with: String = "") -> float:
	# A rocket or a bolt may land after its gun was put away.
	var used := with if with != "" else ("rpg" if zone == Zombie.Zone.BLAST else weapon)
	var dealt := super._hurt_combat_target(node, amount * float(Upgrades.DAMAGE[tier_of(used)]), zone, with)
	# One round counts once, however many pellets or zombies that was.
	if dealt > 0.0 and used not in ["", "chainsaw", "kick"] and not Weapons.is_melee(used) and _last_hit != rounds_fired:
		_last_hit = rounds_fired
		rounds_hit += 1
	return dealt
