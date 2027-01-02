extends RefCounted
## The next thing worth saving for: the station, tier or better gun that the player is nearest to.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Trade := preload("res://scripts/trade/goods.gd")
const Tuning := preload("res://scripts/progression/gun_tuning.gd")
const Market := preload("res://scripts/black_market/market_catalog.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const NUMERALS: Array[String] = ["", "I", "II", "III", "IV", "V"]


## {words, hardware, scrap}, and for what is only traded {words, worth}, or {} when there is nothing left to want.
static func next(world: Node, player: Node, purse: Node) -> Dictionary:
	var best: Dictionary = {}
	var least := INF
	for each in choices(world, player):
		# How much of the price is still to be found. Of those that can be had, the dearest first.
		var short := missing(each, purse)
		var gap := short.x + short.y * 4.0
		if gap == 0.0:
			gap = -float(each["hardware"]) - float(each.get("worth", 0)) / Trade.HARDWARE
		if gap > 0.0 and least <= 0.0:
			continue
		if gap < least:
			least = gap
			best = each
	return best


static func choices(world: Node, player: Node) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var bases: Variant = world.get("player_bases")
	if not is_instance_valid(bases):
		return found
	if not bases.planted():
		return [{"words": "Your own base", "hardware": bases.CORE_COST_HARDWARE, "scrap": bases.CORE_COST_SCRAP}]
	for kind in Catalog.KINDS:
		var tier: int = bases.tier_of(kind) + 1
		if tier <= Catalog.max_tier(kind):
			var title := String(Catalog.spec(kind)["short"])
			found.append({
				"words": "%s %s" % [title, NUMERALS[tier]] if tier > 1 else title,
				"hardware": SkillTrees.station_cost(Catalog.cost_hardware(kind, tier)), "scrap": SkillTrees.station_cost(Catalog.cost_scrap(kind, tier)),
			})
	var gun := String(player.weapon)
	var better := Tuning.next_tier(player, gun)
	if better > 0 and Tuning.best(bases.tier_of("gunsmith")) >= better:
		found.append({"words": "%s %s" % [Rarity.tier_name(better).capitalize(), Weapons.spec(gun)["label"]], "hardware": Tuning.price(better).x, "scrap": Tuning.price(better).y})
	for kind: String in Market.CONTRABAND:
		if kind not in player.owned_weapons or player.loot_rarity_of(kind) < Rarity.Tier.CONTRABAND:
			var row: Dictionary = Market.CONTRABAND[kind]
			found.append({"words": "Contraband %s at %s" % [Weapons.spec(kind)["label"], row["place"]], "hardware": 0, "scrap": 0, "worth": row["price"]})
	return found


## Both, or for what is only traded how many magazines more it would take, as people count.
static func missing(goal: Dictionary, purse: Node) -> Vector2i:
	if goal.is_empty():
		return Vector2i.ZERO
	if goal.has("worth"):
		var stashed: int = Trade.worth_of(purse.world.player_bases.stash_goods) + _in_vault(purse).x * Trade.HARDWARE if _in_vault_of(purse) else 0
		return Vector2i(maxi(0, ceili(float(goal["worth"] - purse.all_worth() - stashed) / Trade.HARDWARE)), 0)
	return (Vector2i(goal["hardware"], goal["scrap"]) - Vector2i(purse.hardware + purse.banked_hardware, purse.scrap + purse.banked_scrap) - _in_vault(purse)).max(Vector2i.ZERO)


static func _in_vault_of(purse: Node) -> bool:
	return purse.world != null and is_instance_valid(purse.world.get("player_bases"))


static func _in_vault(purse: Node) -> Vector2i:
	var bases: Variant = purse.world.get("player_bases") if purse.world else null
	return Vector2i(bases.stash_hardware, bases.stash_scrap) if is_instance_valid(bases) else Vector2i.ZERO
