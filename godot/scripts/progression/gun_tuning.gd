extends RefCounted
## Bringing a worn gun back at the Gunsmith Bay of a base, one step of condition at a time. The bay's own tier says
## how far it can go, so every tier of it is worth building.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

## Hardware and Scrap to get to each tier of loot_rarity.gd.
const PRICES: Array[Vector2i] = [Vector2i.ZERO, Vector2i(12, 20), Vector2i(30, 45), Vector2i(70, 90), Vector2i(150, 160)]
## The best that a bay of each tier can make.
const MOST: Array[int] = [Rarity.Tier.COMMON, Rarity.Tier.RARE, Rarity.Tier.EPIC, Rarity.Tier.LEGENDARY, Rarity.Tier.LEGENDARY, Rarity.Tier.LEGENDARY]


## The tier that this gun would have next, or 0 when there is none.
static func next_tier(player: Node, kind: String) -> int:
	if kind == "" or Weapons.is_melee(kind) or player.get("in_match") == true:
		return 0
	var next: int = player.loot_rarity_of(kind) + 1
	return next if next < PRICES.size() else 0


static func price(tier: int) -> Vector2i:
	return Vector2i(_cost(PRICES[tier].x), _cost(PRICES[tier].y))


static func _cost(amount: int) -> int:
	return maxi(1, ceili(amount * SkillTrees.modifier("tuning_cost_mult") * SkillTrees.bench_scale * SkillTrees.lab_scale)) if amount > 0 else 0


## The best that this player can make of a gun at a bay of this tier.
static func best(bay: int) -> int:
	var made: int = MOST[clampi(bay, 0, MOST.size() - 1)]
	return mini(made + int(SkillTrees.modifier("tuning_bonus")), PRICES.size() - 1) if bay > 0 else made


static func bay_for(tier: int) -> int:
	for bay in MOST.size():
		if best(bay) >= tier:
			return bay
	return MOST.size()


## What the bay says about the gun in hand.
static func words(player: Node, bay: int) -> String:
	var kind := String(player.weapon)
	var next := next_tier(player, kind)
	if next == 0:
		return ""
	var gun := String(Weapons.spec(kind).get("label", kind))
	if best(bay) < next:
		return "Tier %d of this bay can restore your %s to %s" % [bay_for(next), gun, Rarity.tier_name(next).capitalize()]
	return "Hold to restore your %s to %s: %d hardware and %d scrap" % [gun, Rarity.tier_name(next).capitalize(), price(next).x, price(next).y]


## "" when it was done, or why not.
static func improve(player: Node, bay: int, purse: Node) -> String:
	var kind := String(player.weapon)
	var next := next_tier(player, kind)
	if next == 0:
		return "Nothing left to improve"
	if best(bay) < next:
		return "Needs tier %d of the Gunsmith Bay" % bay_for(next)
	var cost := price(next)
	if purse == null or not purse.pay(cost.x, cost.y):
		return "Need %d hardware and %d scrap" % [cost.x, cost.y]
	player.set_loot_rarity(kind, next)
	SkillTrees.practise("tune")
	return ""
