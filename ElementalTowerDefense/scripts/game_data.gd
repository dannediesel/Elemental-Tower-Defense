extends RefCounted
## All balancing and campaign content lives here. No UI or scene dependencies.
## Map geometry is data, not constants: the model is handed one MAPS entry.

const ELEMENTS = ["fire", "ice", "lightning", "water", "air", "earth"]
const TARGET_BOUNDS = Rect2(20, 105, 1096, 704)
const ELEMENT_COLORS = {
	"fire": Color("ff895a"),
	"ice": Color("7cdbef"),
	"lightning": Color("c5a0ff"),
	"water": Color("5fd0c4"),
	"air": Color("c4f3ef"),
	"earth": Color("e7b06b")
}

## "terrain" decides which pads a tower may occupy. Ground towers cannot be
## built on water and the water tower cannot be built on land.
const TOWERS = {
	"fire":
	{
		"name": "Fire",
		"cost": 85,
		"range": 160.0,
		"damage": 22.0,
		"interval": 0.85,
		"unlock": 1,
		"terrain": "ground",
		"upgrades": [85, 145],
		"description": "High damage + burning",
		"detail": "Strong hits that set enemies on fire. Burning enemies keep taking damage."
	},
	"ice":
	{
		"name": "Ice",
		"cost": 95,
		"range": 155.0,
		"damage": 14.0,
		"interval": 0.9,
		"unlock": 2,
		"terrain": "ground",
		"upgrades": [90, 155],
		"description": "Slows fast enemies",
		"detail": "Slows enemies down. Wet enemies freeze solid."
	},
	"lightning":
	{
		"name": "Lightning",
		"cost": 125,
		"range": 170.0,
		"damage": 22.0,
		"interval": 1.15,
		"unlock": 4,
		"terrain": "ground",
		"upgrades": [115, 185],
		"description": "Chains through groups",
		"detail": "Zaps several enemies at once. Extra strong against wet enemies."
	},
	"air": {
		"name": "Air", "cost": 100, "range": 175.0, "damage": 14.0,
		"interval": 1.5, "unlock": 1, "terrain": "ground", "upgrades": [110, 175],
		"description": "Blows groups back along the path",
		"detail": "Blows enemies back along the road. Heavy enemies can't be pushed."
	},
	"earth": {
		"name": "Earth", "cost": 150, "range": 225.0, "damage": 48.0,
		"interval": 2.2, "unlock": 1, "terrain": "ground", "upgrades": [125, 200],
		"description": "Aim a shockwave area yourself",
		"detail": "You choose where it strikes. Hits every enemy in that spot and ignores armor."
	},
	"water":
	{
		"name": "Water",
		"cost": 80,
		"range": 200.0,
		"damage": 10.0,
		"interval": 1.0,
		"unlock": 1,
		"terrain": "water",
		"upgrades": [85, 140],
		"description": "Soaks for the others",
		"detail": "Weak alone, but makes enemies wet. Wet enemies combo with Ice and Lightning."
	}
}

## "immune" is an absolute ward, not a resistance: an element listed here does
## nothing at all, and there is no amount of that tower which gets through. It
## also takes status names — burn, slow, freeze, soak, push, chain, stun — so a
## golem cannot be blown back and a rime warden cannot be held. "weak" is the
## other direction: a multiplier above 1.0 for an element that bites harder.
## Untyped damage (the Heartstone's Last Stand) ignores both and always lands.
const ENEMIES = {
	"normal": {"name": "Wisp", "hp": 52.0, "speed": 66.0, "reward": 10, "leak": 1},
	"fast": {"name": "Runner", "hp": 42.0, "speed": 128.0, "reward": 9, "leak": 1},
	"swarm": {"name": "Swarm", "hp": 32.0, "speed": 84.0, "reward": 5, "leak": 1},
	"tank": {"name": "Golem", "hp": 260.0, "speed": 48.0, "reward": 27, "leak": 4,
		"immune": ["push"]},
	"boss": {"name": "Ancient", "hp": 1650.0, "speed": 38.0, "reward": 220, "leak": 12,
		"immune": ["push", "freeze"]},
	"raider": {"name": "Gale Raider", "hp": 95.0, "speed": 154.0, "reward": 16, "leak": 3},
	"sentinel": {"name": "Iron Sentinel", "hp": 430.0, "speed": 49.0, "reward": 38, "leak": 6,
		"armor": 0.35, "immune": ["push"], "weak": {"lightning": 1.35}},
	"mender": {"name": "Thorn Mender", "hp": 210.0, "speed": 73.0, "reward": 24, "leak": 3,
		"regen": 0.025},
	"colossus": {"name": "Storm Colossus", "hp": 2400.0, "speed": 42.0, "reward": 400, "leak": 18,
		"armor": 0.2, "immune": ["push", "lightning", "freeze"]},

	# --- the wards: one counter for each element a map can offer --------------
	"husk": {"name": "Cinder Husk", "hp": 185.0, "speed": 70.0, "reward": 21, "leak": 3,
		"immune": ["fire", "burn"]},
	"warden": {"name": "Rime Warden", "hp": 310.0, "speed": 58.0, "reward": 30, "leak": 4,
		"immune": ["ice", "slow", "freeze"]},
	"voidwing": {"name": "Voidwing", "hp": 140.0, "speed": 118.0, "reward": 19, "leak": 3,
		"immune": ["lightning", "chain", "stun"]},
	"fiend": {"name": "Tide Fiend", "hp": 245.0, "speed": 80.0, "reward": 26, "leak": 3,
		"immune": ["water", "soak"]},
	"herald": {"name": "Stone Herald", "hp": 520.0, "speed": 52.0, "reward": 44, "leak": 6,
		"armor": 0.15, "immune": ["earth", "push"]},

	# --- the later bosses ----------------------------------------------------
	"leviathan": {"name": "Drowned Leviathan", "hp": 1900.0, "speed": 36.0, "reward": 650,
		"leak": 15, "armor": 0.25, "immune": ["water", "soak", "push", "freeze"]},
	"stormlord": {"name": "Stormlord", "hp": 2600.0, "speed": 40.0, "reward": 1400, "leak": 25,
		"armor": 0.3, "immune": ["lightning", "air", "push", "chain", "freeze", "stun"]}
}

const ENEMY_HINTS = {
	"normal": "The basic enemy. Fire on a bend hits it many times.",
	"fast": "Very fast but fragile. Slow it down with Ice.",
	"swarm": "Weak, but comes in big groups. Lightning zaps many at once.",
	"tank": "Slow and very tough. Focus your damage on it.",
	"boss": "A huge boss with lots of health. Wear it down with everything you have.",
	"raider": "Fast and tougher than a Runner. Slow it, then hit it hard.",
	"sentinel": "Its armor blocks some damage. Earth ignores armor, and Lightning hits it extra hard.",
	"mender": "Heals over time. Keep it burning to stop the healing.",
	"colossus": "A giant armored boss. Earth breaks through its armor.",
	"husk": "Already burnt, so Fire can't hurt it. Any other element works.",
	"warden": "Ice can't touch it. Burn it or crush it with Earth.",
	"voidwing": "Fast, and it eats lightning. Use Fire, Ice or Earth.",
	"fiend": "It never gets wet, so water combos fail. Hit it directly.",
	"herald": "Earth can't hurt it. Fire and Lightning work well.",
	"leviathan": "A boss that water can't touch. Burn it and zap it instead.",
	"stormlord": "The final boss. Only Fire, Ice, Water and Earth can hurt him."
}

## The immunities an enemy carries, written out for the briefing panel. Element
## wards are named first because they decide which towers are worth building;
## the status wards follow.
static func ward_summary(kind: String) -> String:
	var wards: Array = ENEMIES[kind].get("immune", [])
	if wards.is_empty():
		return ""
	var names := {"burn": "burning", "slow": "slows", "freeze": "freezing",
		"soak": "soaking", "push": "knockback", "chain": "chaining", "stun": "stuns"}
	var parts: Array = []
	for key in wards:
		if ELEMENT_COLORS.has(key):
			parts.append(TOWERS[key].name)
	for key in wards:
		if names.has(key):
			parts.append(names[key])
	return ", ".join(parts)


## Enemies gain this much speed per wave, capped, on every map. A faster enemy
## spends less time inside a tower's range, so late waves squeeze the damage a
## defense can land as well as the damage it has bought.
const SPEED_RAMP = 0.015
const SPEED_RAMP_CAP = 0.45


## Fusion: late on the harder maps, and in endless on every map, two level 3
## towers of different elements standing close together can be merged into
## one. The fused tower strikes with both elements on every shot, in the order
## that sets off their reaction, so it performs that combo on its own. It
## reaches as far as the longer-ranged of the two and out-damages the pair by
## a little. Ascending it is the expensive endless upgrade: barely stronger,
## but its hits ignore elemental immunities.
const FUSION = {
	"cost": 280, "reach": 170.0, "damage": 1.1,
	"ascend_cost": 900, "ascend_damage": 1.1, "ascend_range": 10.0
}
## One fusion per reaction, keyed like REACTION_GUIDE. "order" is setup first,
## trigger second. A pair with Earth is aimed by hand like an Earth tower, and
## a pair with Water always stands on the Water tower's spot.
## The last four are the pairs with no reaction between plain towers. They
## carry "combo" and "summary" themselves: an effect only the fused tower has.
const FUSIONS = {
	"freeze": {"name": "Glacier Spire", "order": ["water", "ice"],
		"detail": "Soaks and freezes its target solid with every shot."},
	"conduct": {"name": "Storm Font", "order": ["water", "lightning"],
		"detail": "Soaks its target, then chains lightning through the wet crowd."},
	"thermal_shock": {"name": "Frostfire Pyre", "order": ["ice", "fire"],
		"detail": "Chills, then scorches: every hit leaves its target brittle."},
	"overload": {"name": "Plasma Forge", "order": ["fire", "lightning"],
		"detail": "Sets its target alight and detonates the fire at once."},
	"superconduct": {"name": "Cryo Coil", "order": ["ice", "lightning"],
		"detail": "Chills its target so the lightning arcs on at full power."},
	"scald": {"name": "Steam Geyser", "order": ["water", "fire"],
		"detail": "Soaks, then boils: every hit bursts into steam on the enemies nearby."},
	"shatter": {"name": "Glacial Hammer", "order": ["ice", "earth"],
		"detail": "Freezes everything where you aim, then shatters it with a shockwave."},
	"mire": {"name": "Bog Maw", "order": ["water", "earth"],
		"detail": "Floods where you aim, then churns it to mud with a shockwave."},
	"wildfire": {"name": "Firestorm Bellows", "order": ["fire", "air"],
		"detail": "Ignites its target and fans the flames through the whole group."},
	"spray": {"name": "Monsoon Vane", "order": ["water", "air"],
		"detail": "Soaks its target and blows the water over the whole group."},
	"static": {"name": "Tempest Rod", "order": ["air", "lightning"],
		"detail": "Hurls a gust that charges the group, then strikes with extra jumps."},
	"magma": {"name": "Magma Crucible", "order": ["fire", "earth"],
		"detail": "Erupts where you aim: the blast sets everything it hits burning.",
		"combo": "Eruption", "summary": "Everything in the blast burns."},
	"blizzard": {"name": "Blizzard Horn", "order": ["ice", "air"],
		"detail": "Chills its target and blows the cold over the whole group.",
		"combo": "Blizzard", "summary": "The gust slows every enemy it touches."},
	"sandstorm": {"name": "Dust Devil", "order": ["air", "earth"],
		"detail": "Slams where you aim and hurls everything it hits back down the road.",
		"combo": "Sandstorm", "summary": "Everything in the blast is thrown back."},
	"thunderquake": {"name": "Thunder Anvil", "order": ["lightning", "earth"],
		"detail": "Calls lightning down where you aim, then slams the stunned crowd.",
		"combo": "Thunderquake", "summary": "Everything in the blast is stunned."}
}
## What the four fusion-only effects do.
const FUSION_ONLY = {"burn": 3.0, "slow": 2.5, "stun": 0.6}


## The fusion two elements make, or "" for a tower with itself.
static func fusion_of(first: String, second: String) -> String:
	for key in FUSIONS:
		var pair: Array = FUSIONS[key].order
		if first != second and first in pair and second in pair:
			return key
	return ""


## Shields: on the harder maps, bosses and some elites only take a quarter of
## any hit until a reaction lands on them. Any reaction breaks the shield for a
## few seconds, then it grows back, so a combo is needed for the whole fight.
## The Heartstone's untyped Last Stand is the one thing that ignores it.
const SHIELD = {"take": 0.25, "time": 5.0}


## Element reactions: a status one element leaves behind, struck by another.
## Every reaction spends the status that set it up, so it is a choice — soak can
## become a freeze, a conduct, a scald or a mire, but only one of them. Each is
## also refused by a ward: a Husk never burns, a Fiend is never wet, a Warden is
## never chilled, so the enemy roster decides which combos a wave allows.
const REACTIONS = {
	# Fire on a chilled or frozen enemy, or Ice on a burning one.
	"thermal_shock": {"time": 3.0, "brittle": 1.6},
	# Lightning on a burning enemy detonates what is left of the burn.
	"overload": {"radius": 60.0, "burst": 1.5, "splash": 0.75},
	# Lightning keeps its power through chilled enemies; frozen ones take more.
	"superconduct": {"frozen": 1.5},
	# Fire on a wet enemy boils the soak into a scalding burst.
	"scald": {"radius": 55.0, "splash": 0.4},
	# Earth on a frozen enemy breaks the ice for double damage.
	"shatter": {"damage": 3.0},
	# Earth on a wet enemy churns the ground to mud. Its own slow, not Ice's,
	# so a Rime Warden that is wet can still be mired.
	"mire": {"time": 2.5, "speed": 0.55},
	# Air spreads fire to dry enemies in the gust, and water to all of them.
	"wildfire": {"share": 0.6, "time": 3.0},
	# Air leaves pushed enemies charged; each one adds a jump to Lightning.
	"charge": {"time": 3.0, "max_extra": 3}
}

## One line per reaction an element takes part in, for the element card tooltips.
const REACTION_TEXT = {
	"fire": ["Cold enemy — Thermal Shock: it takes extra damage.",
		"Wet enemy — Scald: a steam burst hits enemies nearby."],
	"ice": ["Wet enemy — Freeze: it stops completely.",
		"Burning enemy — Thermal Shock: it takes extra damage."],
	"lightning": ["Wet enemy — Conduct: extra damage.",
		"Burning enemy — Overload: the fire explodes.",
		"Cold enemy — Superconduct: zaps stay strong.",
		"Pushed enemy — Static: one more zap."],
	"water": ["Wet enemies combo with Ice, Lightning, Fire and Earth."],
	"air": ["Spreads fire and water to enemies nearby.",
		"Pushed enemies draw extra Lightning zaps."],
	"earth": ["Frozen enemy — Shatter: triple damage.",
		"Wet enemy — Mire: stuck in mud."]
}


## The field guide's page for each reaction, in the order the guide lists them.
## "needs" names every element and status the reaction depends on, so the
## enemies that block it are worked out from their wards rather than listed by
## hand, and the guide can never drift from how the combat actually behaves.
const REACTION_GUIDE = [
	{"key": "freeze", "name": "Freeze", "elements": ["water", "ice"],
		"needs": ["soak", "slow", "freeze"],
		"trigger": "Ice hits a wet enemy.",
		"summary": "Ice freezes a wet enemy solid for a moment, using up the wet."},
	{"key": "conduct", "name": "Conduct", "elements": ["water", "lightning"],
		"needs": ["soak", "lightning"],
		"trigger": "Lightning hits a wet enemy.",
		"summary": "Lightning deals +120% damage to a wet enemy and zaps further."},
	{"key": "thermal_shock", "name": "Thermal Shock", "elements": ["fire", "ice"],
		"needs": ["fire", "burn", "slow"],
		"trigger": "Fire hits a cold enemy, or Ice hits a burning one.",
		"summary": "Fire on a cold enemy, or Ice on a burning one, makes it take +60% damage for 3s."},
	{"key": "overload", "name": "Overload", "elements": ["fire", "lightning"],
		"needs": ["burn", "lightning"],
		"trigger": "Lightning hits a burning enemy.",
		"summary": "Lightning makes a burning enemy's fire explode, splashing three quarters of it onto enemies nearby."},
	{"key": "superconduct", "name": "Superconduct", "elements": ["ice", "lightning"],
		"needs": ["slow", "lightning"],
		"trigger": "Lightning hits a cold enemy.",
		"summary": "Lightning keeps full power through cold enemies and deals +50% to frozen ones."},
	{"key": "scald", "name": "Scald", "elements": ["water", "fire"],
		"needs": ["soak", "fire", "burn"],
		"trigger": "Fire hits a wet enemy.",
		"summary": "Fire on a wet enemy makes a steam burst that hits nearby enemies for 40% of the hit."},
	{"key": "shatter", "name": "Shatter", "elements": ["ice", "earth"],
		"needs": ["freeze", "earth"],
		"trigger": "Earth hits a frozen enemy.",
		"summary": "Earth deals triple damage to a frozen enemy and breaks the ice."},
	{"key": "mire", "name": "Mire", "elements": ["water", "earth"],
		"needs": ["soak", "earth"],
		"trigger": "Earth hits a wet enemy.",
		"summary": "Earth traps a wet enemy in mud, slowing it 45% for 2.5s, even a Rime Warden."},
	{"key": "wildfire", "name": "Wildfire", "elements": ["fire", "air"],
		"needs": ["burn"],
		"trigger": "Air blows on a burning enemy.",
		"summary": "Air spreads a burning enemy's fire to every dry enemy in the gust."},
	{"key": "spray", "name": "Spray", "elements": ["water", "air"],
		"needs": ["soak"],
		"trigger": "Air blows on a wet enemy.",
		"summary": "Air spreads the wet from a wet enemy to every enemy in the gust."},
	{"key": "static", "name": "Static", "elements": ["air", "lightning"],
		"needs": ["push"],
		"trigger": "Air pushes an enemy.",
		"summary": "Air-pushed enemies stay charged for 3s, and each one gives Lightning an extra jump, up to 3."}
]


static func reaction(key: String) -> Dictionary:
	for entry in REACTION_GUIDE:
		if entry.key == key:
			return entry
	return {}


## Every reaction an element takes part in, by guide key.
static func reactions_for(element: String) -> Array:
	var keys: Array = []
	for entry in REACTION_GUIDE:
		if element in entry.elements:
			keys.append(entry.key)
	return keys


## The enemy kinds whose wards shut a reaction off.
static func reaction_blockers(key: String) -> Array:
	var kinds: Array = []
	var needs: Array = reaction(key).get("needs", [])
	for kind in ENEMIES:
		for ward in ENEMIES[kind].get("immune", []):
			if ward in needs:
				kinds.append(kind)
				break
	return kinds


## What a tower aims at. "first" is the enemy furthest along the road, which is
## how every tower targeted before modes existed. Strongest and weakest go by
## an enemy's maximum health, so they pick by kind (a Golem over a Wisp)
## rather than chasing whoever happens to be wounded. Earth has no mode: it
## strikes the point the player aims it at.
const TARGET_MODES = ["first", "last", "strongest", "weakest"]
const TARGET_NAMES = {"first": "First", "last": "Last", "strongest": "Strongest", "weakest": "Weakest"}


## What a cleared wave pays. Kill gold used to be over 90% of all income, so
## every enemy added to make a wave harder also paid for the defense against
## it. This payout ignores enemy count, which lets the waves get harder without
## the bank balance following them up.
const WAVE_PAYOUT = {"base": 40, "per_wave": 5}

## What selling returns. At half, a placement is a commitment rather than a
## free experiment you can undo at no real cost.
const SELL_REFUND = 0.5


## Half the drawn width of the road. Placement rules measure against this.
const ROAD_HALF = 36.0

## The Heartstone's own upgrade. It lands about four fifths of the way through
## a map — wave 12 of 15, 16 of 20, 24 of 30 — so it rewards a run that is going
## well rather than replacing a defense. Maps override the wave through their
## own "unlocks" table; the value here is only the fallback. Its damage is
## untyped, which makes it the one answer no ward refuses.
const LAST_STAND = {
	"name": "Last Stand",
	"cost": 400,
	"unlock": 12,
	"range": 200.0,
	"damage": 80.0,
	"interval": 1.1,
	"detail": "The Heartstone strikes the closest enemy."
}

## Upgrading a beacon commits it to one element: it stops helping everything
## and instead boosts that element alone, much harder.
const BEACON_UPGRADE = {"cost": 140, "boost": 1.6}
const BEACON_BASE_BOOST = 1.25

## A beacon can also be raised through three tiers, which widen the aura and
## deepen both boosts. This is late-game money on purpose: tier II costs more
## than any tower and tier III more than Last Stand, so raising a beacon has to
## be weighed against simply buying more towers. Tier I is what a beacon is
## built at, so its cost is nothing and its numbers match the constants above.
const BEACON_TIERS = [
	{"name": "I", "cost": 0, "unlock": 1, "base": BEACON_BASE_BOOST, "path": 1.6, "radius": 125.0},
	{"name": "II", "cost": 260, "unlock": 8, "base": 1.4, "path": 1.85, "radius": 145.0},
	{"name": "III", "cost": 480, "unlock": 14, "base": 1.55, "path": 2.15, "radius": 165.0}
]


## Levels are 1-based and clamped, so a malformed save cannot index past the end.
static func beacon_tier(level: int) -> Dictionary:
	return BEACON_TIERS[clampi(level - 1, 0, BEACON_TIERS.size() - 1)]

## "terrain" says where a support may stand: a beacon needs open dry ground,
## a snare has to sit on the road itself to catch what walks over it. "unlock"
## is the wave a support becomes buyable, on the same schedule as the towers,
## so the opening waves stay about placing damage rather than support puzzles.
const SUPPORTS = {
	"beacon": {"name": "Ember Beacon", "cost": 120, "radius": 125.0, "color": Color("f3cb78"),
		"terrain": "ground", "unlock": 5,
		"detail": "Boosts every tower in its aura. Upgrade it, or pick an element to boost that one more."},
	"snare": {"name": "Frost Snare", "cost": 65, "radius": 58.0, "color": Color("91dbf4"),
		"terrain": "road", "unlock": 3,
		"detail": "Place it on the road. Slows every enemy that walks over it."},
	# Waits on the road like the snare; the first enemy to step in sets it off,
	# and it shakes for a few seconds, then crumbles. Earth damage that ignores
	# armor, so Stone Heralds shrug it off like an Earth tower.
	"quake": {"name": "Quake Rune", "cost": 80, "radius": 62.0, "color": Color("d49a5c"),
		"terrain": "road", "unlock": 7, "damage": 26.0, "pulse": 0.5, "duration": 4.0,
		"detail": "Place it on the road. When an enemy steps on it, the ground shakes and hurts everything nearby."}
}


## Keep army sizes bounded for long runs; health continues to grow every round.
static func endless_wave(map: Dictionary, number: int) -> Dictionary:
	var extra = maxi(1, number - map.waves.size())
	var groups: Array = []
	for group in map.waves[-2].groups:
		groups.append([group[0], mini(120, group[1] + extra * 2), maxf(0.1, group[2] / (1.0 + extra * 0.04))])
	if number % 5 == 0:
		groups.append(["colossus" if "earth" in map.elements else "boss", mini(5, 1 + extra / 15), 2.0])
	return {"name": "Endless assault %d" % number, "groups": groups,
		"hint": "Endless: enemies gain health every round. Upgrade, expand and move your Earth targets. Bosses every fifth wave."}

# Each group is [enemy type, count, spacing in seconds]. Groups follow one another.
# Verdant Pass: fire from wave 1, ice from wave 2, lightning from wave 4.
const WAVES_VERDANT = [
	{
		"name": "First embers",
		"groups": [["normal", 8, 1.5]],
		"hint": "Fire awakens. Build where the road bends and the flames get several shots."
	},
	{
		"name": "A cold welcome",
		"groups": [["fast", 8, 1.2], ["normal", 6, 0.9]],
		"hint": "Ice awakens. Runners move quickly, but ice holds them back."
	},
	{
		"name": "Quick and quiet",
		"groups": [["normal", 9, 0.75], ["fast", 12, 0.65]],
		"hint": "Frost snares can be laid on the road itself now."
	},
	{
		"name": "A gathering storm",
		"groups": [["swarm", 26, 0.26]],
		"hint": "Lightning awakens. Watch it jump through the swarm."
	},
	{
		"name": "Heavy footsteps",
		"groups": [["tank", 4, 2.8], ["normal", 14, 0.6]],
		"hint": "Golems are far too heavy to blow back. Ember beacons awaken — one lifts every tower in its aura."
	},
	{
		"name": "Burnt out",
		"groups": [["husk", 6, 1.2], ["fast", 12, 0.5], ["swarm", 16, 0.24]],
		"hint": "Cinder Husks cannot be burned at all. If you built only Fire, they walk straight through."
	},
	{
		"name": "Ash and stone",
		"groups": [["tank", 6, 2.6], ["normal", 16, 0.55], ["husk", 6, 1.2]],
		"hint": "Ice and Lightning are the only things the Husks feel. A leak from one costs 3 hearts."
	},
	{
		"name": "Winter walks",
		"groups": [["warden", 6, 1.6], ["fast", 14, 0.45], ["husk", 8, 1.1]],
		"hint": "Rime Wardens carry their own winter: Ice does nothing and no snare will hold them."
	},
	{
		"name": "The long march",
		"groups": [["tank", 8, 2.4], ["normal", 18, 0.5], ["warden", 7, 1.5]],
		"hint": "Wardens beside Golems: nothing here can be slowed and nothing can be pushed."
	},
	{
		"name": "The wings",
		"groups": [["voidwing", 9, 0.85], ["fast", 14, 0.42], ["tank", 5, 2.2]],
		"hint": "Voidwings swallow Lightning whole and the chain dies on them. Fire and Ice still bite."
	},
	{
		"name": "Everything at once",
		"groups": [["swarm", 40, 0.16], ["husk", 12, 1.0], ["voidwing", 10, 0.8]],
		"hint": "A swarm your chains cannot cross and half of which your fires cannot burn."
	},
	{
		"name": "Three wards",
		"groups": [["warden", 10, 1.4], ["tank", 9, 2.1], ["voidwing", 12, 0.75]],
		"hint": "The Heartstone's Last Stand can be bought now — its damage is untyped, so no ward refuses it."
	},
	{
		"name": "The turning",
		"groups": [["husk", 14, 0.95], ["fast", 20, 0.34], ["warden", 10, 1.3]],
		"hint": "Fire and Ice are both refused somewhere in this wave. Lightning and the Heartstone carry it."
	},
	{
		"name": "The last push",
		"groups": [["tank", 10, 1.9], ["voidwing", 14, 0.7], ["husk", 14, 0.9], ["warden", 10, 1.3]],
		"hint": "Every ward on the map, together. Spend everything you have."
	},
	{
		"name": "The Ancient wakes",
		"groups": [["boss", 1, 4.0], ["tank", 7, 1.8], ["swarm", 30, 0.18], ["voidwing", 14, 0.7],
			["warden", 12, 1.2], ["husk", 14, 0.85]],
		"hint": "The Ancient cannot be pushed or frozen, and costs 12 hearts. Everything you have, along its whole route."
	}
]


const WAVES_TIDAL = [
	{
		"name": "Rising tide",
		"groups": [["normal", 10, 1.3]],
		"hint": "Fire awakens. The hollow floods; build on the dry ground."
	},
	{
		"name": "Runners in the shallows",
		"groups": [["fast", 12, 1.0], ["normal", 8, 0.85]],
		"hint": "Ice awakens. Slow the runners before they reach the bridge."
	},
	{
		"name": "Low water",
		"groups": [["normal", 12, 0.75], ["fast", 16, 0.55]],
		"hint": "Water awakens, and frost snares can be laid on the road itself."
	},
	{
		"name": "The shoal",
		"groups": [["swarm", 32, 0.23], ["tank", 3, 2.6]],
		"hint": "Soak the crowd with Water: soaked enemies freeze on Ice and conduct Lightning."
	},
	{
		"name": "Drowned embers",
		"groups": [["husk", 7, 1.2], ["tank", 4, 2.5], ["normal", 14, 0.6]],
		"hint": "Lightning awakens. Cinder Husks are fireproof — Water, Ice and Lightning are all that touch them."
	},
	{
		"name": "Gale over the water",
		"groups": [["fast", 12, 0.42], ["husk", 5, 1.3], ["raider", 6, 1.0]],
		"hint": "Gale Raiders outrun almost everything. Ember beacons awaken."
	},
	{
		"name": "Deep tread",
		"groups": [["tank", 8, 2.3], ["normal", 20, 0.5], ["husk", 8, 1.1]],
		"hint": "Upgrade rather than add once the ground is already covered."
	},
	{
		"name": "The unsoakable",
		"groups": [["fiend", 8, 1.2], ["husk", 5, 1.3], ["fast", 14, 0.38]],
		"hint": "Tide Fiends cannot be soaked, so your freeze and conduct combos simply will not fire on them."
	},
	{
		"name": "Thorns in the reeds",
		"groups": [["tank", 8, 2.1], ["husk", 7, 1.3], ["warden", 6, 1.5]],
		"hint": "Menders heal unless they burn, and the Wardens beside them refuse Ice entirely."
	},
	{
		"name": "The Ancient rises",
		"groups": [["boss", 1, 4.0], ["tank", 6, 2.1], ["raider", 10, 0.75], ["husk", 10, 1.0]],
		"hint": "The first Ancient. It cannot be pushed or frozen, and costs 12 hearts."
	},
	{
		"name": "Wings over the lake",
		"groups": [["voidwing", 10, 0.8], ["fiend", 9, 1.15], ["husk", 5, 1.3]],
		"hint": "Voidwings are immune to Lightning and break the chain. With Fiends beside them, Water is out too."
	},
	{
		"name": "Winter in the hollow",
		"groups": [["warden", 9, 1.5], ["tank", 10, 1.9], ["husk", 10, 1.0]],
		"hint": "Rime Wardens ignore Ice and snares. With Husks beside them, Lightning and Water carry the wave."
	},
	{
		"name": "Bloom and swarm",
		"groups": [["swarm", 48, 0.15], ["warden", 5, 1.5], ["fiend", 10, 1.1]],
		"hint": "Menders behind a swarm are hard to reach, and the Fiends beside them refuse the soak."
	},
	{
		"name": "The raid",
		"groups": [["husk", 8, 1.1], ["warden", 10, 1.4], ["voidwing", 12, 0.75]],
		"hint": "Nothing you can slow, and nothing your chains will cross."
	},
	{
		"name": "The second Ancient",
		"groups": [["boss", 1, 4.5], ["husk", 16, 0.95], ["fiend", 12, 1.05], ["tank", 10, 1.8]],
		"hint": "A second Ancient, and beside it two wards. Fire and Water are both refused here."
	},
	{
		"name": "The long heal",
		"groups": [["husk", 13, 1.0], ["tank", 12, 1.7], ["voidwing", 14, 0.7]],
		"hint": "Twelve Menders will outheal a thin defense, and the Voidwings keep Lightning off them. Last Stand can be bought now."
	},
	{
		"name": "Everything that resists",
		"groups": [["husk", 10, 1.0], ["warden", 12, 1.3], ["fiend", 14, 1.0]],
		"hint": "Three wards at once. Whatever single element you leaned on, this is the wave that finds it."
	},
	{
		"name": "Ash on the water",
		"groups": [["husk", 18, 0.9], ["voidwing", 16, 0.68], ["swarm", 44, 0.15], ["tank", 12, 1.7]],
		"hint": "Fire and Lightning are both refused by most of this wave."
	},
	{
		"name": "Before the deep",
		"groups": [["warden", 14, 1.25], ["fiend", 16, 0.95], ["raider", 24, 0.5], ["husk", 13, 1.0]],
		"hint": "The last build phase before the Leviathan. Spend every coin."
	},
	{
		"name": "The Drowned Leviathan",
		"groups": [["leviathan", 1, 5.0], ["fiend", 14, 1.0], ["warden", 12, 1.3],
			["raider", 20, 0.55], ["husk", 16, 0.9]],
		"hint": "Water does nothing to it and it cannot be soaked, pushed or frozen. 15 hearts if it reaches the Heartstone."
	}
]


const VERDANT_PATH = [
	Vector2(10, 270),
	Vector2(325, 270),
	Vector2(325, 530),
	Vector2(145, 530),
	Vector2(145, 740),
	Vector2(810, 740),
	Vector2(810, 470),
	Vector2(585, 470),
	Vector2(585, 225),
	Vector2(955, 225),
	Vector2(955, 600),
	Vector2(1080, 600)
]


const TIDAL_PATH = [
	Vector2(10, 640),
	Vector2(250, 640),
	Vector2(250, 760),
	Vector2(640, 760),
	Vector2(640, 620),
	Vector2(380, 620),
	Vector2(380, 430),
	Vector2(180, 430),
	Vector2(180, 210),
	Vector2(620, 210),
	Vector2(620, 350),
	Vector2(900, 350),
	Vector2(900, 640),
	Vector2(1080, 640)
]


## Lake surfaces. Three overlapping shapes that are merged and smoothed at load
## time into one flowing body of water: two broad lakes joined by a neck that
## curves between them. The neck bends rather than running straight down,
## because the lakes are offset horizontally - a vertical neck would poke out
## past one lake's shore and leave a notch where they meet.
const TIDAL_WATER = [[
	Vector2(1083, 198),
	Vector2(1070, 230),
	Vector2(1035, 256),
	Vector2(985, 277),
	Vector2(930, 290),
	Vector2(865, 309),
	Vector2(835, 331),
	Vector2(824, 358),
	Vector2(825, 392),
	Vector2(823, 430),
	Vector2(835, 470),
	Vector2(839, 508),
	Vector2(830, 544),
	Vector2(806, 573),
	Vector2(771, 594),
	Vector2(730, 604),
	Vector2(688, 600),
	Vector2(648, 582),
	Vector2(612, 556),
	Vector2(589, 528),
	Vector2(584, 500),
	Vector2(594, 470),
	Vector2(616, 439),
	Vector2(665, 410),
	Vector2(680, 382),
	Vector2(670, 352),
	Vector2(681, 320),
	Vector2(690, 286),
	Vector2(691, 254),
	Vector2(690, 225),
	Vector2(693, 198),
	Vector2(706, 169),
	Vector2(735, 145),
	Vector2(777, 127),
	Vector2(822, 116),
	Vector2(866, 114),
	Vector2(914, 118),
	Vector2(963, 128),
	Vector2(1008, 140),
	Vector2(1048, 155),
	Vector2(1075, 175)
]]

## Path distance covered by the bridge. Water runs under the road from 2396
## to 2575; the deck overhangs a little onto each bank.
const TIDAL_BRIDGE = [2384.0, 2587.0]


# A shorter mountain switchback with exposed stretches and only 15 ground pads.
const RIDGE_PATH = [
	Vector2(10, 230), Vector2(350, 230), Vector2(350, 470),
	Vector2(180, 470), Vector2(180, 710), Vector2(640, 710),
	Vector2(640, 500), Vector2(530, 500), Vector2(530, 230),
	Vector2(920, 230), Vector2(920, 660), Vector2(1080, 660)
]
const RIDGE_WATER = [[
	Vector2(695, 315), Vector2(757, 295), Vector2(805, 360),
	Vector2(820, 445), Vector2(770, 485), Vector2(710, 455)
]]


const WAVES_RIDGE = [
	{
		"name": "Storm front",
		"groups": [["normal", 14, 0.95], ["fast", 6, 0.85]],
		"hint": "Fire and Air awaken. Gusts push a group back along the road — the light ones, at least."
	},
	{
		"name": "Gale raiders",
		"groups": [["raider", 10, 0.85], ["normal", 12, 0.75]],
		"hint": "Earth awakens. Aim its shockwave yourself and it hits everything in the marked area."
	},
	{
		"name": "Iron on the ridge",
		"groups": [["sentinel", 3, 3.0], ["fast", 14, 0.48]],
		"hint": "Iron Sentinels block 35% of damage, cannot be pushed, and cost 6 hearts. Earth ignores armor entirely."
	},
	{
		"name": "The scree",
		"groups": [["swarm", 42, 0.19], ["raider", 10, 0.75]],
		"hint": "Frost snares open. One on the road buys your towers a long moment."
	},
	{
		"name": "Thorns and iron",
		"groups": [["warden", 6, 1.5], ["sentinel", 4, 2.8], ["husk", 6, 1.2]],
		"hint": "Ice awakens. Menders heal unless they burn — but the Husks beside them refuse Fire entirely."
	},
	{
		"name": "Heavy weather",
		"groups": [["tank", 8, 2.1], ["voidwing", 12, 0.8], ["husk", 8, 1.15]],
		"hint": "Ember beacons open. Golems and Sentinels are both too heavy for the wind."
	},
	{
		"name": "Burnt out",
		"groups": [["husk", 10, 1.1], ["warden", 7, 1.6], ["normal", 16, 0.55]],
		"hint": "Husks refuse Fire and Wardens refuse Ice. Earth and Air are what is left to you here."
	},
	{
		"name": "The iron line",
		"groups": [["sentinel", 6, 2.5], ["mender", 10, 1.25], ["warden", 8, 1.5]],
		"hint": "Lightning awakens, and iron conducts: it hits Sentinels 35% harder than anything else you own."
	},
	{
		"name": "The swarm climbs",
		"groups": [["warden", 5, 1.5], ["raider", 20, 0.5], ["husk", 12, 1.05]],
		"hint": "Earth hits the whole group at once and bypasses armor entirely."
	},
	{
		"name": "The Ancient climbs",
		"groups": [["boss", 1, 4.0], ["sentinel", 7, 2.3], ["tank", 10, 1.8], ["warden", 9, 1.45]],
		"hint": "The first Ancient. It cannot be pushed or frozen, and costs 12 hearts."
	},
	{
		"name": "Winter on the ridge",
		"groups": [["warden", 10, 1.45], ["raider", 18, 0.5], ["mender", 12, 1.15], ["voidwing", 8, 0.85]],
		"hint": "Wardens refuse Ice and Voidwings refuse Lightning. Water awakens on wave twelve."
	},
	{
		"name": "The mountain answers",
		"groups": [["herald", 5, 2.6], ["sentinel", 7, 2.2], ["swarm", 44, 0.16], ["husk", 12, 1.0]],
		"hint": "Stone Heralds are the mountain: Earth does nothing to them, they cannot be pushed, and each costs 6 hearts."
	},
	{
		"name": "Wings and ash",
		"groups": [["voidwing", 14, 0.75], ["husk", 14, 0.95], ["tank", 10, 1.7], ["herald", 5, 2.5]],
		"hint": "Lightning, Fire and Earth are each refused by something here. Ice, Water and Air are the answer."
	},
	{
		"name": "The unsoakable",
		"groups": [["fiend", 12, 1.05], ["warden", 12, 1.4], ["raider", 22, 0.48]],
		"hint": "Tide Fiends cannot be soaked. Water is dead weight against them and Ice against the Wardens."
	},
	{
		"name": "Iron and stone",
		"groups": [["sentinel", 12, 2.1], ["herald", 8, 2.4], ["husk", 16, 0.95]],
		"hint": "Armor everywhere. Lightning for the iron, anything but Earth for the stone."
	},
	{
		"name": "The grey tide",
		"groups": [["swarm", 62, 0.14], ["voidwing", 16, 0.7], ["husk", 16, 0.9], ["fiend", 12, 1.0]],
		"hint": "A swarm your chains cannot cross, your fires cannot burn and your water cannot soak."
	},
	{
		"name": "The slow wall",
		"groups": [["herald", 10, 2.3], ["husk", 20, 0.8], ["warden", 14, 1.3]],
		"hint": "Nothing here can be pushed and nothing here can be slowed."
	},
	{
		"name": "Full gale",
		"groups": [["husk", 13, 0.9], ["fiend", 16, 0.95], ["sentinel", 12, 2.0], ["voidwing", 16, 0.68]],
		"hint": "Beacon tiers widen the aura as well as deepening it. Now is when that matters."
	},
	{
		"name": "Regrowth",
		"groups": [["mender", 18, 0.95], ["husk", 18, 0.85], ["voidwing", 18, 0.65], ["herald", 8, 2.3]],
		"hint": "Eighteen Menders, and the one element that stops their healing does nothing to the Husks beside them."
	},
	{
		"name": "The Storm Colossus",
		"groups": [["colossus", 1, 5.0], ["sentinel", 12, 1.9], ["herald", 10, 2.2], ["warden", 14, 1.25]],
		"hint": "Lightning does nothing to the Colossus and it cannot be pushed. 18 hearts if it lands."
	},
	{
		"name": "After the storm",
		"groups": [["warden", 16, 1.2], ["fiend", 18, 0.9], ["raider", 28, 0.4], ["husk", 18, 0.85]],
		"hint": "Ten more waves. Everything from here carries at least one ward."
	},
	{
		"name": "The long climb",
		"groups": [["herald", 14, 2.1], ["voidwing", 20, 0.62], ["tank", 16, 1.55], ["mender", 16, 1.0]],
		"hint": "Earth and Lightning are both refused by half of this wave."
	},
	{
		"name": "Ash and thorns",
		"groups": [["swarm", 68, 0.13], ["husk", 20, 0.82], ["mender", 18, 0.92], ["fiend", 16, 0.95]],
		"hint": "Burn the Menders, break the Husks with anything else, and forget soaking the Fiends."
	},
	{
		"name": "The iron mountain",
		"groups": [["sentinel", 16, 1.85], ["herald", 14, 2.0], ["husk", 26, 0.8], ["warden", 16, 1.2]],
		"hint": "Armor, stone, unsoakable water and unslowable winter. Last Stand can be bought now — nothing refuses it."
	},
	{
		"name": "The last gale",
		"groups": [["raider", 32, 0.36], ["warden", 18, 1.15], ["voidwing", 22, 0.58], ["husk", 20, 0.8]],
		"hint": "Fast, unslowable, immune to your chains and unburnable."
	},
	{
		"name": "Two Ancients",
		"groups": [["boss", 2, 4.5], ["tank", 18, 1.5], ["husk", 22, 0.78], ["herald", 12, 2.0]],
		"hint": "Two of them, together. Neither can be pushed or frozen, and each costs 12 hearts."
	},
	{
		"name": "The mountain holds",
		"groups": [["herald", 18, 1.95], ["husk", 25, 0.8], ["sentinel", 18, 1.75],
			["voidwing", 20, 0.6]],
		"hint": "Every armored thing on the ridge at once."
	},
	{
		"name": "Four wards",
		"groups": [["fiend", 24, 0.85], ["voidwing", 24, 0.55], ["warden", 20, 1.1], ["husk", 22, 0.78]],
		"hint": "Water, Lightning, Ice and Fire are every one of them refused somewhere in this wave."
	},
	{
		"name": "Two Colossi",
		"groups": [["colossus", 2, 5.0], ["herald", 18, 1.85], ["raider", 32, 0.34], ["warden", 18, 1.1]],
		"hint": "The last build phase before the Stormlord. Spend every coin you have."
	},
	{
		"name": "The Stormlord",
		"groups": [["stormlord", 1, 6.0], ["colossus", 1, 5.0], ["sentinel", 20, 1.65],
			["herald", 18, 1.8], ["husk", 24, 0.75]],
		"hint": "Lightning and Air do nothing to him. He cannot be pushed, frozen or stunned, and a leak costs 25 hearts. Fire, Ice, Water and Earth are all you have."
	}
]

# Shattered Quarry: terraces cut into the rock. The two upper roads run close
# together, so one tower between them covers both, and the long straights
# are where a row of Quake Runes pays off.
const QUARRY_PATH = [
	Vector2(10, 190), Vector2(760, 190), Vector2(760, 330), Vector2(220, 330),
	Vector2(220, 490), Vector2(880, 490), Vector2(880, 700), Vector2(1080, 700)
]


# Drowned Archipelago: open sea, with the road hopping between islands on
# causeways. Ground towers fit only on the islands; Water goes anywhere.
const ARCHIPELAGO_PATH = [
	Vector2(10, 280), Vector2(330, 280), Vector2(330, 560), Vector2(620, 560),
	Vector2(620, 250), Vector2(900, 250), Vector2(900, 620), Vector2(1080, 620)
]
const ARCHIPELAGO_ISLANDS = [
	[Vector2(-40, 165), Vector2(170, 160), Vector2(215, 215), Vector2(210, 350), Vector2(160, 400), Vector2(-40, 405)],
	[Vector2(250, 195), Vector2(410, 190), Vector2(470, 250), Vector2(470, 420), Vector2(425, 520),
		Vector2(410, 615), Vector2(330, 645), Vector2(250, 615), Vector2(232, 480), Vector2(238, 300)],
	[Vector2(500, 490), Vector2(600, 465), Vector2(690, 478), Vector2(725, 560), Vector2(700, 672),
		Vector2(600, 708), Vector2(508, 680), Vector2(488, 600)],
	[Vector2(555, 135), Vector2(700, 115), Vector2(795, 148), Vector2(805, 262), Vector2(762, 352),
		Vector2(650, 372), Vector2(568, 330), Vector2(540, 228)],
	[Vector2(838, 148), Vector2(960, 130), Vector2(1015, 198), Vector2(995, 330), Vector2(962, 422),
		Vector2(852, 425), Vector2(826, 300)],
	[Vector2(818, 522), Vector2(940, 500), Vector2(1060, 478), Vector2(1160, 495), Vector2(1160, 790),
		Vector2(1000, 795), Vector2(868, 762), Vector2(806, 662)],
	[Vector2(725, 405), Vector2(810, 398), Vector2(832, 455), Vector2(806, 518), Vector2(735, 518), Vector2(712, 460)],
	[Vector2(88, 560), Vector2(200, 548), Vector2(242, 620), Vector2(202, 702), Vector2(98, 712), Vector2(58, 640)]
]


# Twin Gates: the Heartstone in the middle of a ruined plaza, with a road from
# each side. The east road is the west one turned half a circle about the
# plaza, so both marches are exactly as long.
const TWIN_WEST = [
	Vector2(10, 170), Vector2(440, 170), Vector2(440, 300), Vector2(130, 300),
	Vector2(130, 640), Vector2(400, 640), Vector2(400, 470), Vector2(560, 470)
]
const TWIN_EAST = [
	Vector2(1110, 770), Vector2(680, 770), Vector2(680, 640), Vector2(990, 640),
	Vector2(990, 300), Vector2(720, 300), Vector2(720, 470), Vector2(560, 470)
]
# A pond inside each road's loop, so Water has somewhere to stand.
const TWIN_WATER = [
	[Vector2(215, 410), Vector2(285, 395), Vector2(325, 450), Vector2(315, 525), Vector2(255, 545), Vector2(205, 500)],
	[Vector2(905, 530), Vector2(835, 545), Vector2(795, 490), Vector2(805, 415), Vector2(865, 395), Vector2(915, 440)]
]


# Shattered Quarry, the medium map: Verdant's three elements plus the Quake
# Rune, which unlocks on wave four just as the Golems start arriving in packs.
const WAVES_QUARRY = [
	{"name": "Dust on the road", "groups": [["normal", 9, 1.4]], "hint": "Fire awakens."},
	{"name": "Loose stones", "groups": [["fast", 10, 1.1], ["normal", 8, 0.85]], "hint": "Ice awakens."},
	{"name": "Rockfall", "groups": [["swarm", 28, 0.24], ["normal", 6, 0.9]], "hint": "Lightning awakens."},
	{"name": "Heavy load", "groups": [["tank", 5, 0.9], ["swarm", 20, 0.2]], "hint": "Quake runes awaken: Golems walk in a tight pack."},
	{"name": "Stone packs", "groups": [["tank", 6, 0.8], ["normal", 18, 0.35]], "hint": "Snares awaken."},
	{"name": "The crush", "groups": [["swarm", 40, 0.12], ["tank", 5, 1.0]], "hint": "Beacons awaken."},
	{"name": "Gale through the cut", "groups": [["raider", 8, 0.9], ["fast", 14, 0.45]], "hint": "Fast raiders."},
	{"name": "Burnt timber", "groups": [["husk", 7, 1.1], ["tank", 6, 1.0], ["normal", 14, 0.5]], "hint": "Fireproof husks."},
	{"name": "Moss menders", "groups": [["mender", 7, 1.2], ["swarm", 32, 0.15], ["husk", 6, 1.1]], "hint": "Menders heal unless burning."},
	{"name": "Cold seam", "groups": [["warden", 7, 1.4], ["tank", 8, 0.9], ["fast", 16, 0.4]], "hint": "Wardens ignore ice."},
	{"name": "Wings in the quarry", "groups": [["voidwing", 9, 0.8], ["husk", 8, 1.0], ["normal", 18, 0.45]], "hint": "Voidwings ignore lightning."},
	{"name": "Rubble river", "groups": [["swarm", 50, 0.12], ["tank", 9, 0.85], ["warden", 8, 1.3]], "hint": "A long crowd."},
	{"name": "Ash and frost", "groups": [["husk", 12, 0.9], ["warden", 10, 1.2], ["raider", 12, 0.6]], "hint": "Two wards at once."},
	{"name": "The deep cut", "groups": [["tank", 12, 0.8], ["mender", 10, 1.0], ["voidwing", 12, 0.7]], "hint": "Heavy and healing."},
	{"name": "Landslide", "groups": [["swarm", 60, 0.11], ["husk", 14, 0.85], ["tank", 10, 0.85]], "hint": "The biggest crowd yet."},
	{"name": "Three wards", "groups": [["warden", 12, 1.1], ["voidwing", 14, 0.65], ["husk", 14, 0.8]], "hint": "Every element meets a ward."},
	{"name": "Before the fall", "groups": [["tank", 14, 0.75], ["raider", 18, 0.45], ["mender", 12, 0.95], ["warden", 10, 1.1]], "hint": "Hold the line."},
	{"name": "The Ancient rises", "groups": [["boss", 1, 4.0], ["tank", 10, 0.8], ["swarm", 40, 0.13], ["husk", 14, 0.8], ["voidwing", 12, 0.7]], "hint": "The Ancient."}
]


# Drowned Archipelago: Water from the first wave, ground towers only on the
# islands, and Tide Fiends throughout so Water can never be the whole answer.
const WAVES_ARCHIPELAGO = [
	{"name": "Low water", "groups": [["normal", 10, 1.3]], "hint": "Water and Fire awaken."},
	{"name": "Spray", "groups": [["fast", 12, 1.0], ["normal", 8, 0.85]], "hint": "Ice awakens."},
	{"name": "Shoals", "groups": [["swarm", 30, 0.23], ["normal", 6, 0.9]], "hint": "Snares awaken."},
	{"name": "The first fiends", "groups": [["fiend", 5, 1.4], ["normal", 14, 0.6]], "hint": "Lightning awakens. Fiends never get wet."},
	{"name": "Driftwood", "groups": [["tank", 5, 2.4], ["fast", 14, 0.5], ["husk", 5, 1.2]], "hint": "Golems and husks."},
	{"name": "Squall", "groups": [["raider", 8, 0.95], ["swarm", 28, 0.2], ["fiend", 5, 1.3]], "hint": "Beacons awaken."},
	{"name": "Ember tide", "groups": [["husk", 8, 1.1], ["tank", 7, 2.2], ["normal", 18, 0.5]], "hint": "Fireproof husks."},
	{"name": "Cold current", "groups": [["warden", 7, 1.5], ["fiend", 8, 1.2], ["fast", 14, 0.4]], "hint": "Quake runes awaken."},
	{"name": "Reef menders", "groups": [["mender", 7, 1.4], ["tank", 8, 2.0], ["husk", 7, 1.2]], "hint": "Menders heal unless burning."},
	{"name": "The Ancient surfaces", "groups": [["boss", 1, 4.0], ["fiend", 8, 1.2], ["raider", 10, 0.75], ["warden", 6, 1.4]], "hint": "A shielded boss."},
	{"name": "Storm birds", "groups": [["voidwing", 10, 0.8], ["husk", 8, 1.1], ["swarm", 36, 0.17]], "hint": "Voidwings ignore lightning."},
	{"name": "Iron keel", "groups": [["sentinel", 5, 2.4], ["fiend", 10, 1.1], ["fast", 16, 0.36]], "hint": "Armored sentinels."},
	{"name": "Riptide", "groups": [["raider", 16, 0.6], ["warden", 10, 1.35], ["husk", 10, 1.0]], "hint": "Two wards at once."},
	{"name": "Black water", "groups": [["fiend", 14, 0.95], ["voidwing", 12, 0.75], ["tank", 10, 1.8]], "hint": "Neither water nor lightning."},
	{"name": "The Ancient returns", "groups": [["boss", 1, 4.5], ["husk", 14, 0.9], ["warden", 10, 1.3], ["mender", 10, 1.1]], "hint": "A shielded boss."},
	{"name": "Undertow", "groups": [["sentinel", 8, 2.1], ["fiend", 14, 0.95], ["voidwing", 14, 0.7]], "hint": "Iron and fiends."},
	{"name": "Spring tide", "groups": [["swarm", 50, 0.14], ["husk", 14, 0.9], ["warden", 12, 1.25]], "hint": "A long crowd."},
	{"name": "Maelstrom", "groups": [["fiend", 16, 0.9], ["raider", 22, 0.5], ["voidwing", 16, 0.65], ["tank", 12, 1.7]], "hint": "Everything fast."},
	{"name": "The deep stirs", "groups": [["warden", 14, 1.2], ["husk", 16, 0.88], ["sentinel", 10, 1.9], ["mender", 12, 1.1]], "hint": "The last calm."},
	{"name": "The Drowned Leviathan", "groups": [["leviathan", 1, 5.0], ["fiend", 14, 1.0], ["husk", 14, 0.9], ["warden", 12, 1.3], ["raider", 18, 0.55]], "hint": "The Leviathan."}
]


# Twin Gates: the same armies as Stormbreak Ridge, split between two roads.
# A fourth value picks the road: 0 the west gate, 1 the east gate, -1 both,
# alternating enemy by enemy. Groups still follow one another in order.
# Waves 4 to 12 come through one gate each, taking turns, so the player can
# build up each side before both are pressed at once.
const WAVES_TWIN = [
	{
		"name": "The west gate opens",
		"groups": [["normal", 14, 0.95, 0], ["fast", 6, 0.85, 0]],
		"hint": "West gate."
	},
	{
		"name": "The east gate opens",
		"groups": [["raider", 10, 0.85, 1], ["normal", 12, 0.75, 1]],
		"hint": "East gate."
	},
	{
		"name": "Both gates",
		"groups": [["sentinel", 3, 3.0, -1], ["fast", 14, 0.48, -1]],
		"hint": "Both gates."
	},
	{
		"name": "Swarm from the west",
		"groups": [["swarm", 42, 0.19, 0], ["raider", 10, 0.75, 0]],
		"hint": "West gate."
	},
	{
		"name": "Ash and frost",
		"groups": [["warden", 6, 1.5, 1], ["sentinel", 4, 2.8, 1], ["husk", 6, 1.2, 1]],
		"hint": "East gate."
	},
	{
		"name": "West winds",
		"groups": [["tank", 8, 2.1, 0], ["voidwing", 12, 0.8, 0], ["husk", 8, 1.15, 0]],
		"hint": "West gate."
	},
	{
		"name": "Wards at the east gate",
		"groups": [["husk", 10, 1.1, 1], ["warden", 7, 1.6, 1], ["normal", 16, 0.55, 1]],
		"hint": "East gate."
	},
	{
		"name": "Iron at the west gate",
		"groups": [["sentinel", 6, 2.5, 0], ["mender", 10, 1.25, 0], ["warden", 8, 1.5, 0]],
		"hint": "West gate."
	},
	{
		"name": "Flood of feet",
		"groups": [["warden", 5, 1.5, 1], ["raider", 20, 0.5, 1], ["husk", 12, 1.05, 1]],
		"hint": "East gate."
	},
	{
		"name": "The Ancient at the gate",
		"groups": [["boss", 1, 4.0, 0], ["sentinel", 7, 2.3, 0], ["tank", 10, 1.8, 0], ["warden", 9, 1.45, 0]],
		"hint": "West gate."
	},
	{
		"name": "Raiders at the east gate",
		"groups": [["warden", 10, 1.45, 1], ["raider", 18, 0.5, 1], ["mender", 12, 1.15, 1], ["voidwing", 8, 0.85, 1]],
		"hint": "East gate."
	},
	{
		"name": "Heralds from the west",
		"groups": [["herald", 5, 2.6, 0], ["sentinel", 7, 2.2, 0], ["swarm", 44, 0.16, 0], ["husk", 12, 1.0, 0]],
		"hint": "West gate."
	},
	{
		"name": "Wings over the plaza",
		"groups": [["voidwing", 14, 0.75, 1], ["husk", 14, 0.95, 0], ["tank", 10, 1.7, 1], ["herald", 5, 2.5, 0]],
		"hint": "Both gates."
	},
	{
		"name": "Tide and winter",
		"groups": [["fiend", 12, 1.05, 0], ["warden", 12, 1.4, 1], ["raider", 22, 0.48, 0]],
		"hint": "Both gates."
	},
	{
		"name": "Stone and thorn",
		"groups": [["sentinel", 12, 2.1, 1], ["herald", 8, 2.4, 0], ["husk", 16, 0.95, 1]],
		"hint": "Both gates."
	},
	{
		"name": "The swarm divides",
		"groups": [["swarm", 62, 0.14, -1], ["voidwing", 16, 0.7, 1], ["husk", 16, 0.9, 0], ["fiend", 12, 1.0, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Heavy east, cold west",
		"groups": [["herald", 10, 2.3, 1], ["husk", 20, 0.8, 0], ["warden", 14, 1.3, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Raiders on both roads",
		"groups": [["husk", 13, 0.9, 0], ["fiend", 16, 0.95, 1], ["sentinel", 12, 2.0, 0], ["voidwing", 16, 0.68, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Menders in the dust",
		"groups": [["mender", 18, 0.95, 1], ["husk", 18, 0.85, 0], ["voidwing", 18, 0.65, 1], ["herald", 8, 2.3, 0]],
		"hint": "Both gates."
	},
	{
		"name": "The Colossus comes",
		"groups": [["colossus", 1, 5.0, 1], ["sentinel", 12, 1.9, 1], ["herald", 10, 2.2, 0], ["warden", 14, 1.25, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Four wards",
		"groups": [["warden", 16, 1.2, 1], ["fiend", 18, 0.9, 0], ["raider", 28, 0.4, 1], ["husk", 18, 0.85, 0]],
		"hint": "Both gates."
	},
	{
		"name": "Heralds and wings",
		"groups": [["herald", 14, 2.1, 0], ["voidwing", 20, 0.62, 1], ["tank", 16, 1.55, 0], ["mender", 16, 1.0, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Green and grey",
		"groups": [["swarm", 68, 0.13, -1], ["husk", 20, 0.82, 0], ["mender", 18, 0.92, 1], ["fiend", 16, 0.95, 0]],
		"hint": "Both gates."
	},
	{
		"name": "The iron wall",
		"groups": [["sentinel", 16, 1.85, 0], ["herald", 14, 2.0, 1], ["husk", 26, 0.8, 0], ["warden", 16, 1.2, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Gale through both gates",
		"groups": [["raider", 32, 0.36, 1], ["warden", 18, 1.15, 0], ["voidwing", 22, 0.58, 1], ["husk", 20, 0.8, 0]],
		"hint": "Both gates."
	},
	{
		"name": "Twin Ancients",
		"groups": [["boss", 2, 4.5, -1], ["tank", 18, 1.5, 1], ["husk", 22, 0.78, 0], ["herald", 12, 2.0, 1]],
		"hint": "Both gates."
	},
	{
		"name": "The long siege",
		"groups": [["herald", 18, 1.95, 1], ["husk", 25, 0.8, 0], ["sentinel", 18, 1.75, 1], ["voidwing", 20, 0.6, 0]],
		"hint": "Both gates."
	},
	{
		"name": "Every ward at once",
		"groups": [["fiend", 24, 0.85, 0], ["voidwing", 24, 0.55, 1], ["warden", 20, 1.1, 0], ["husk", 22, 0.78, 1]],
		"hint": "Both gates."
	},
	{
		"name": "Two storms",
		"groups": [["colossus", 2, 5.0, -1], ["herald", 18, 1.85, 0], ["raider", 32, 0.34, 1], ["warden", 18, 1.1, 0]],
		"hint": "Both gates."
	},
	{
		"name": "The Stormlord's gate",
		"groups": [["stormlord", 1, 6.0, 0], ["colossus", 1, 5.0, 1], ["sentinel", 20, 1.65, 0], ["herald", 18, 1.8, 1], ["husk", 24, 0.75, 0]],
		"hint": "Both gates."
	}
]


const MAPS = {
	"verdant":
	{
		"name": "Verdant Pass",
		"difficulty": "Easy",
		"blurb": "A forest trail that lets you explore the first three elements.",
		"path": VERDANT_PATH,
		"water": [],
		"bridges": [],
		"waves": WAVES_VERDANT,
		"elements": ["fire", "ice", "lightning"],
		"unlocks": {"fire": 1, "ice": 2, "snare": 3, "lightning": 4, "beacon": 5,
			"last_stand": 12},
		# The quake rune is kept for the harder maps.
		"supports": ["snare", "beacon"],
		"gold": 180,
		"health": 20,
		# Eased a step: the Easy map should be beatable, if only just, by a
		# player who spreads across all three elements.
		"gold_scale": 0.55,
		"hp_growth": 0.125,
		"ground": Color("172e27"),
		"entry_label": "BRAMBLE GATE"
	},
	"quarry":
	{
		"name": "Shattered Quarry",
		"difficulty": "Medium",
		"blurb": "An old stone quarry on the same three elements, where the Quake Rune is born.",
		"path": QUARRY_PATH,
		"water": [],
		"bridges": [],
		"waves": WAVES_QUARRY,
		"elements": ["fire", "ice", "lightning"],
		"unlocks": {"fire": 1, "ice": 2, "lightning": 3, "quake": 4, "snare": 5, "beacon": 6,
			"last_stand": 14},
		"gold": 185,
		"health": 20,
		"gold_scale": 0.5,
		"hp_growth": 0.13,
		"ground": Color("2a2722"),
		"decor": "rubble",
		"entry_label": "QUARRY ROAD"
	},
	"tidal":
	{
		"name": "Tidewrack Hollow",
		"difficulty": "Hard",
		"blurb": "A flooded hollow with tougher enemies and the new water element.",
		"path": TIDAL_PATH,
		"water": TIDAL_WATER,
		"bridges": [TIDAL_BRIDGE],
		"waves": WAVES_TIDAL,
		"elements": ["fire", "ice", "lightning", "water"],
		# Only the bosses are shielded here; Stormbreak shields its elites too.
		"shielded": ["boss", "leviathan"],
		"unlocks": {"fire": 1, "ice": 2, "water": 3, "snare": 3, "lightning": 4, "quake": 8,
			"beacon": 6, "last_stand": 16},
		"gold": 190,
		"health": 20,
		"gold_scale": 0.4,
		"hp_scale": 1.08,
		"hp_growth": 0.14,
		"ground": Color("15292e"),
		"fusion": 14, "entry_label": "WRECK SHORE"
	},
	"ridge": {
		"name": "Stormbreak Ridge", "difficulty": "Extreme",
		"blurb": "A storm-swept mountain route with all six elements and shielded elites.",
		"path": RIDGE_PATH,
		"water": RIDGE_WATER, "bridges": [], "waves": WAVES_RIDGE,
		"elements": ELEMENTS,
		"shielded": ["boss", "colossus", "stormlord", "sentinel", "herald"],
		"unlocks": {"fire": 1, "air": 1, "earth": 2, "snare": 4, "quake": 10, "ice": 4,
			"beacon": 6, "lightning": 7, "water": 10, "last_stand": 24},
		"gold": 300, "health": 20, "gold_scale": 0.35,
		"hp_scale": 1.18, "hp_growth": 0.1,
		"ground": Color("292e3b"), "fusion": 18, "decor": "rocks", "entry_label": "STORM FRONT"
	},
	"archipelago":
	{
		"name": "Drowned Archipelago",
		"difficulty": "Hard",
		"blurb": "Open sea and small islands. Water goes anywhere, the other towers need land.",
		"path": ARCHIPELAGO_PATH,
		# The whole board is sea; the islands are the only dry ground, and the
		# road crosses the water between them on causeways.
		"sea": true,
		"water": [],
		"islands": ARCHIPELAGO_ISLANDS,
		"bridges": [],
		"waves": WAVES_ARCHIPELAGO,
		"elements": ["fire", "ice", "lightning", "water"],
		"shielded": ["boss", "leviathan"],
		"unlocks": {"fire": 1, "water": 1, "ice": 2, "snare": 3, "lightning": 4, "beacon": 6,
			"quake": 8, "last_stand": 16},
		"gold": 220,
		"health": 20,
		"gold_scale": 0.5,
		"hp_scale": 0.92,
		"hp_growth": 0.14,
		"ground": Color("1f3b2c"),
		"fusion": 14, "entry_label": "DROWNED STEPS"
	},
	"twin":
	{
		"name": "Twin Gates",
		"difficulty": "Extreme",
		"blurb": "The Heartstone stands in the middle. Enemies march on it from two gates at once.",
		"path": TWIN_WEST,
		"extra_paths": [TWIN_EAST],
		"water": TWIN_WATER,
		"bridges": [],
		"waves": WAVES_TWIN,
		"elements": ELEMENTS,
		# Split pressure is the challenge here, so only the bosses are shielded.
		"shielded": ["boss", "colossus", "stormlord"],
		"unlocks": {"fire": 1, "air": 1, "earth": 2, "ice": 3, "snare": 4, "lightning": 5,
			"beacon": 6, "water": 8, "quake": 10, "last_stand": 24},
		"gold": 350, "health": 20, "gold_scale": 0.45,
		"hp_scale": 1.0, "hp_growth": 0.1,
		"ground": Color("232a26"), "decor": "split", "plaza": true,
		# A smaller no-build ring around the Heartstone than other maps, so
		# towers on the plaza's edge can reach both roads.
		"heart_clearance": 80.0,
		"fusion": 18, "entry_label": "WEST GATE", "entry_labels": ["WEST GATE", "EAST GATE"],
		"entry_offsets": [Vector2(37, 51), Vector2(-150, -50)]
	}
}

const MAP_ORDER = ["verdant", "quarry", "tidal", "archipelago", "ridge", "twin"]
## Maps unlock a whole difficulty at a time: winning any map of one tier opens
## every map of the next.
const DIFFICULTIES = ["Easy", "Medium", "Hard", "Extreme"]
const TUTORIAL_MAP = "verdant"
const TUTORIAL_WAVES = 5


static func map_of(id: String) -> Dictionary:
	return MAPS[id if MAPS.has(id) else MAP_ORDER[0]]




## Every road on a map: the main one, plus any extra gates. All of them end at
## the Heartstone, which sits at the end of the main path.
static func lanes(map: Dictionary) -> Array:
	var result: Array = [map.path]
	result.append_array(map.get("extra_paths", []))
	return result


## The maps of one difficulty, in chooser order.
static func tier_maps(difficulty: String) -> Array:
	return MAP_ORDER.filter(func(id): return map_of(id).difficulty == difficulty)


## Island outlines on a sea map, rounded the same way the lakes are.
static func islands(map: Dictionary) -> Array:
	var result: Array = []
	# Islands may run off the edge of the map; they are trimmed to the board
	# so nothing is drawn or built outside it.
	var board := PackedVector2Array([TARGET_BOUNDS.position, Vector2(TARGET_BOUNDS.end.x, TARGET_BOUNDS.position.y),
		TARGET_BOUNDS.end, Vector2(TARGET_BOUNDS.position.x, TARGET_BOUNDS.end.y)])
	for shape in map.get("islands", []):
		var round_shape := _thin(_relax(_chaikin(PackedVector2Array(shape), 3), 2, 0.4), 4.0)
		result.append_array(Geometry2D.intersect_polygons(round_shape, board))
	return result


## Whether a point is open water, given a map's merged water and its islands.
static func wet_at(point: Vector2, water: Array, land: Array) -> bool:
	for shape in land:
		if Geometry2D.is_point_in_polygon(point, shape):
			return false
	for shape in water:
		if Geometry2D.is_point_in_polygon(point, shape):
			return true
	return false


## On a sea map the causeways are found rather than listed: every stretch of a
## road over open water, split at the bends so each deck is one straight run.
## Returns [lane, from, to] spans.
static func causeways(map: Dictionary) -> Array:
	if not map.get("sea", false):
		return []
	var water: Array = water_body(map)
	var land: Array = islands(map)
	var spans: Array = []
	var roads: Array = lanes(map)
	for lane in range(roads.size()):
		var path: Array = roads[lane]
		var start := 0.0
		for i in range(path.size() - 1):
			var length: float = path[i].distance_to(path[i + 1])
			var run_from := -1.0
			var d := 0.0
			while d <= length:
				var wet: bool = wet_at(path[i].lerp(path[i + 1], d / length), water, land)
				if wet and run_from < 0.0:
					run_from = d
				elif not wet and run_from >= 0.0:
					spans.append([lane, start + maxf(0.0, run_from - 10.0), start + d + 10.0])
					run_from = -1.0
				d += 4.0
			if run_from >= 0.0:
				spans.append([lane, start + maxf(0.0, run_from - 10.0), start + length])
			start += length
	return spans


## The lake shapes overlap on purpose; merging them gives the single outline
## that gets drawn and tested against, with no seams where they join.
static func water_body(map: Dictionary) -> Array:
	# A sea map is water from edge to edge; its islands are cut out of it.
	if map.get("sea", false):
		return [PackedVector2Array([TARGET_BOUNDS.position, Vector2(TARGET_BOUNDS.end.x, TARGET_BOUNDS.position.y),
			TARGET_BOUNDS.end, Vector2(TARGET_BOUNDS.position.x, TARGET_BOUNDS.end.y)])]
	var shapes: Array = map.get("water", [])
	if shapes.is_empty():
		return []
	var body: Array = [PackedVector2Array(shapes[0])]
	for i in range(1, shapes.size()):
		var next := PackedVector2Array(shapes[i])
		var kept: Array = []
		var joined = false
		for poly in body:
			var union = Geometry2D.merge_polygons(poly, next)
			if not joined and union.size() == 1:
				next = union[0]
				joined = true
			else:
				kept.append(poly)
		kept.append(next)
		body = kept
	var smoothed: Array = []
	for poly in body:
		smoothed.append(_thin(_relax(_chaikin(poly, 3), 2, 0.4), 4.0))
	return smoothed


## Chaikin corner cutting: replaces every corner with two points a quarter in
## from each end, which rounds the joins where the lake shapes meet.
static func _chaikin(poly: PackedVector2Array, passes: int) -> PackedVector2Array:
	var current := poly
	for _pass in range(passes):
		var next := PackedVector2Array()
		var count = current.size()
		for i in range(count):
			var a: Vector2 = current[i]
			var b: Vector2 = current[(i + 1) % count]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		current = next
	return current


## Nudges each point toward the midpoint of its neighbours, easing out the
## last of the tight turns Chaikin leaves behind.
static func _relax(poly: PackedVector2Array, passes: int, strength: float) -> PackedVector2Array:
	var current := poly
	for _pass in range(passes):
		var next := PackedVector2Array()
		var count = current.size()
		for i in range(count):
			var before: Vector2 = current[(i - 1 + count) % count]
			var here: Vector2 = current[i]
			var after: Vector2 = current[(i + 1) % count]
			next.append(here.lerp((before + after) * 0.5, strength))
		current = next
	return current


## Drops points closer together than the spacing, so smoothing does not leave
## a thousand-point outline to redraw every frame.
static func _thin(poly: PackedVector2Array, spacing: float) -> PackedVector2Array:
	if poly.size() < 16:
		return poly
	var result := PackedVector2Array([poly[0]])
	for i in range(1, poly.size()):
		if result[result.size() - 1].distance_to(poly[i]) >= spacing:
			result.append(poly[i])
	return result


static func total_path_length(path: Array) -> float:
	var result = 0.0
	for i in range(path.size() - 1):
		result += path[i].distance_to(path[i + 1])
	return result


static func path_position(path: Array, distance: float) -> Vector2:
	var remaining = maxf(0.0, distance)
	for i in range(path.size() - 1):
		var length = path[i].distance_to(path[i + 1])
		if remaining <= length:
			return path[i].lerp(path[i + 1], remaining / length)
		remaining -= length
	return path[-1]


static func stats(element: String, level: int) -> Dictionary:
	var base = TOWERS[element]
	return {
		"range": base.range + (level - 1) * 17.0,
		"damage": base.damage * [1.0, 1.8, 3.2][level - 1],
		"interval": base.interval * pow(0.9, level - 1),
		"burn_dps": 5.0 * level,
		"slow": 0.55 - 0.06 * (level - 1),
		"chains": level + 2,
		"chain_range": 115.0 + level * 8.0,
		"soak_time": 3.5 + 0.6 * (level - 1),
		"freeze_time": 0.85 + 0.15 * (level - 1),
		"conduct": 2.2,
		"push": 75.0 + (level - 1) * 20.0,
		"gust_radius": 60.0 + (level - 1) * 10.0,
		"blast_radius": 82.0 + (level - 1) * 12.0
	}
