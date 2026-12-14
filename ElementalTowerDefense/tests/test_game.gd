extends SceneTree
## Run: godot --headless --path . --script res://tests/test_game.gd

const Model = preload("res://scripts/game_model.gd")
const Data = preload("res://scripts/game_data.gd")
var passed = 0
var failed = 0


func _init() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + message)


## Tests the merged, smoothed outline - the water as actually drawn - rather
## than the raw shapes it is built from.
func wet(map: Dictionary, point: Vector2) -> bool:
	for shape in Data.water_body(map):
		if Geometry2D.is_point_in_polygon(point, shape):
			return true
	return false


## Placement is free now, so tests ask the model for the first legal spot
## rather than naming a platform index.
func spot(game, element: String) -> Vector2:
	var y = 130.0
	while y < 790.0:
		var x = 50.0
		while x < 1090.0:
			var point = Vector2(x, y)
			if game.placement_error(point, element).is_empty():
				return point
			x += 24.0
		y += 24.0
	return Vector2(NAN, NAN)


## Builds at the first legal spot and returns the tower's site id.
## Fixtures that call attack() with {"pad": 0} need a pad 0 to fire from, and
## a fresh game has none since placement went free. This one holds no tower, so
## nothing fires from it, and is not marked free, so build_at never reuses it.
func rig(game):
	if game.pads.is_empty():
		game.pads.append({"pos": Vector2(40, 140), "terrain": "ground"})
	return game


func plant(game, element: String) -> int:
	return game.build_at(spot(game, element), element)


func fresh(id: String = "verdant", tutorial: bool = false):
	var game = Model.new()
	game.new_game(id, tutorial)
	return game


func run() -> void:
	test_map_data()
	test_wards()
	test_new_maps()
	test_difficulty_curve()
	test_economy()
	test_unlocks()
	test_support_unlocks()
	test_dev_mode()
	test_quake()
	test_shields()
	test_fusion()
	test_terrain()
	test_support_terrain()
	test_beacon_paths()
	test_beacon_tiers()
	test_last_stand()
	test_simulation()
	test_status_effects()
	test_soak()
	test_reactions()
	test_target_modes()
	test_tower_stats()
	test_targeting()
	test_air()
	test_earth()
	test_elites()
	test_defeat()
	test_tutorial()
	campaign("verdant", true)
	campaign("verdant", false)
	campaign("tidal", true)
	campaign("ridge", true)
	campaign("ridge", false)
	# One run per element that some enemy on that map refuses outright.
	monoculture("verdant", "fire")
	monoculture("verdant", "ice")
	monoculture("verdant", "lightning")
	monoculture("tidal", "fire")
	monoculture("ridge", "earth")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func test_map_data() -> void:
	check(Data.MAP_ORDER.size() == 6, "Six maps are offered")
	var lengths := {"verdant": 15, "quarry": 18, "tidal": 20, "archipelago": 20, "ridge": 30, "twin": 30}
	for id in Data.MAP_ORDER:
		var map: Dictionary = Data.map_of(id)
		check(map.waves.size() == lengths[id], "%s runs %d waves" % [id, lengths[id]])
		check(map.path.size() >= 2, "%s has a usable path" % id)
		check(not map.has("pads") and not map.has("water_pads"), "%s declares no fixed platforms" % id)
		check(
			Data.path_position(map.path, 0.0) == map.path[0], "%s path begins at the entry" % id
		)
		check(
			Data.path_position(map.path, Data.total_path_length(map.path) + 1) == map.path[-1],
			"%s path ends at the base" % id
		)
		for element in map.elements:
			check(Data.TOWERS.has(element), "%s only offers real elements" % id)
	var ridge = Data.map_of("ridge")
	check(Data.total_path_length(ridge.path) < Data.total_path_length(Data.map_of("tidal").path), "The extreme route gives enemies a shorter march")
	check(Data.map_of("nonexistent") == Data.map_of(Data.MAP_ORDER[0]), "Unknown map falls back")
	var tidal: Dictionary = Data.map_of("tidal")
	check(tidal.water.size() > 0, "The hard map has water")
	check(Data.map_of("verdant").water.is_empty(), "The easy map has no water")
	# The shapes are meant to overlap into one body of water, not two puddles.
	var body = Data.water_body(tidal)
	check(body.size() == 1, "The lakes and the strait merge into one body of water")
	check(tidal.bridges.size() == 1, "The hard map has exactly one bridge")
	check(Data.map_of("verdant").bridges.is_empty(), "The easy map has no bridge")
	# The route must cross the water exactly where the bridge is, and nowhere else.
	var span: Array = tidal.bridges[0]
	var length = Data.total_path_length(tidal.path)
	var crossed = 0
	var stray = 0
	var distance = 0.0
	while distance < length:
		var here = Data.path_position(tidal.path, distance)
		var over = false
		for offset in [-30.0, 0.0, 30.0]:
			if wet(tidal, here + Vector2(0, offset)):
				over = true
		if over:
			if distance >= span[0] and distance <= span[1]:
				crossed += 1
			else:
				stray += 1
		distance += 2.0
	check(crossed > 0, "The route does cross the water")
	check(stray == 0, "The route never touches water except on the bridge")


## The point of the wards is that one element is never the whole answer. Each
## map must field a counter for every element it offers, and no enemy may be
## immune to a map's entire roster of elements.
## The three newer maps each bring a layout of their own.
func test_new_maps() -> void:
	for tier in Data.DIFFICULTIES:
		check(not Data.tier_maps(tier).is_empty(), "%s has at least one map" % tier)
	check(Data.tier_maps("Hard").size() == 2 and Data.tier_maps("Extreme").size() == 2, "Hard and Extreme have two maps each")
	# Shattered Quarry: Verdant's elements, plus the Quake Rune early on.
	var quarry = fresh("quarry")
	check(quarry.map.elements == Data.map_of("verdant").elements, "The quarry keeps the easy map's elements")
	check(quarry.unlock_wave("quake") == 4 and "quake" in quarry.support_kinds(), "The quarry opens the Quake Rune on wave four")
	# Drowned Archipelago: sea everywhere, ground only on the islands.
	var sea = fresh("archipelago")
	check(not sea.island_shapes.is_empty(), "The archipelago has islands")
	check(not sea.is_water(sea.map.path[-1] + Vector2(-12, -16)), "The Heartstone stands on land")
	var open_sea = Vector2(520, 410)
	check(sea.is_water(open_sea), "Away from the islands it is sea")
	check(sea.placement_error(open_sea, "fire") != "", "Ground towers cannot stand in the sea")
	check(sea.placement_error(open_sea, "water") == "", "Water towers can stand in open sea")
	check(not Data.causeways(sea.map).is_empty(), "The road crosses the water on causeways")
	# Twin Gates: two roads, one Heartstone in the middle.
	var twin = rig(fresh("twin"))
	check(twin.lanes.size() == 2, "Twin Gates has two roads")
	check(twin.lanes[0][-1] == twin.lanes[1][-1], "Both roads end at the Heartstone")
	check(is_equal_approx(twin.lane_length(0), twin.lane_length(1)), "Both marches are equally long")
	check(twin.wave_lanes(1) == [0] and twin.wave_lanes(2) == [1] and twin.wave_lanes(3) == [0, 1],
		"The first waves teach one gate, then the other, then both")
	for n in range(4, 13):
		check(twin.wave_lanes(n).size() == 1, "Wave %d comes through a single gate" % n)
	check(twin.placement_error(Vector2(560, 345), "fire") == "",
		"Towers can stand at the plaza's edge, close enough to cover both roads")
	twin.wave = 2
	twin.towers.append({"pad": 0, "element": "fire", "level": 1, "cooldown": 99.0, "aim": null, "spent": 0})
	twin.start_wave()
	var lanes_used: Dictionary = {}
	for entry in twin.pending:
		lanes_used[entry.lane] = true
	check(lanes_used.size() == 2, "A both-gates wave sends enemies down each road")
	var west = twin.spawn_enemy("normal", 0)
	var east = twin.spawn_enemy("normal", 1)
	west.distance = 100.0
	east.distance = 300.0
	check(twin.pos(west).x < twin.pos(east).x, "Each enemy walks its own road")
	check(twin._ranks_above(east, west, "first"), "First means closest to the Heartstone, on any road")
	east.distance = twin.lane_length(1) - 10.0
	twin.state = "wave"
	twin.pending.clear()
	var health: int = twin.health
	twin.tick(0.05)
	check(twin.health < health, "Leaking from the east gate costs hearts too")


func test_wards() -> void:
	for id in Data.MAP_ORDER:
		var map: Dictionary = Data.map_of(id)
		var kinds := {}
		for wave in map.waves:
			for group in wave.groups:
				kinds[group[0]] = true
		var countered := {}
		for kind in kinds:
			var wards: Array = Data.ENEMIES[kind].get("immune", [])
			var blocked := 0
			for element in map.elements:
				if element in wards:
					countered[element] = true
					blocked += 1
			check(blocked < map.elements.size(),
				"%s: %s can still be killed with something the map offers" % [id, kind])
		for element in map.elements:
			check(countered.has(element),
				"%s: something on the map refuses %s, so it cannot be spammed alone" % [id, element])
	check(Data.ward_summary("husk").begins_with("Fire"), "A ward summary names the element first")
	# The guide works out who blocks a reaction from the wards themselves.
	check("husk" in Data.reaction_blockers("thermal_shock") and "warden" in Data.reaction_blockers("thermal_shock"),
		"Thermal Shock is blocked by what never burns and what is never chilled")
	check("fiend" in Data.reaction_blockers("freeze") and not "husk" in Data.reaction_blockers("freeze"),
		"Freeze is blocked by the unsoakable, not by the fireproof")
	for entry in Data.REACTION_GUIDE:
		for element in entry.elements:
			check(Data.TOWERS.has(element), "%s names real elements" % entry.name)
	check(Data.ward_summary("normal").is_empty(), "An ordinary enemy carries no wards")


## Health has to COMPOUND, not climb in a straight line. A player's damage is
## the running total of everything they have ever earned, so linear health
## loses that race by construction and the campaign becomes unlosable. This
## test exists so that curve cannot quietly go back to being linear.
func test_difficulty_curve() -> void:
	for id in Data.MAP_ORDER:
		var game = fresh(id)
		var growth: float = game.map.get("hp_growth", 0.13)
		var early := []
		var late := []
		for wave in [1, 2, 3]:
			game.wave = wave
			early.append(game.spawn_enemy("normal").max_hp)
		game.wave = game.wave_limit
		var last: float = game.spawn_enemy("normal").max_hp
		var linear: float = early[0] * (1.0 + (game.wave_limit - 1) * growth)
		check(last > linear * 1.6,
			"%s: health compounds well past the straight line by its last wave" % id)
		var step_early: float = early[2] - early[1]
		game.wave = game.wave_limit - 1
		var step_late: float = last - game.spawn_enemy("normal").max_hp
		check(step_late > step_early * 2.0,
			"%s: each wave adds more health than the one before it" % id)
		# A faster enemy spends less time in range, so the ramp squeezes the
		# damage a defense can land rather than the damage it has bought.
		game.wave = 1
		var slow: float = game.spawn_enemy("normal").speed
		game.wave = game.wave_limit
		var quick: float = game.spawn_enemy("normal").speed
		check(quick > slow, "%s: enemies quicken across the campaign" % id)
		check(quick <= slow * (1.0 + Data.SPEED_RAMP_CAP) + 0.01,
			"%s: the speed ramp stays inside its cap" % id)


func test_economy() -> void:
	var game = fresh()
	check(game.gold == game.map.gold and game.health == 20, "Initial resources")
	# The arithmetic below is easier to follow from a round purse.
	game.gold = 150
	check(not game.start_wave(), "Cannot start an empty defense")
	check(game.build_at(Vector2(NAN, 0), "fire") == -1, "Invalid coordinates rejected")
	check(game.build_at(spot(game, "fire"), "unknown") == -1, "Invalid element rejected")
	var first = plant(game, "fire")
	check(first >= 0, "Build fire on open ground")
	check(game.gold == 65, "Purchase debits gold exactly once")
	check(game.build_at(game.pad_position(first), "fire") == -1, "Cannot stack towers")
	check(plant(game, "fire") == -1, "Insufficient funds rejected")
	check(not game.upgrade(first), "Cannot afford an upgrade")
	check(game.sell_value(first) == 42, "Refund is half the investment")
	check(game.sell(first) and game.gold == 107, "Selling refunds resources")
	check(not game.sell(first), "Cannot sell twice")
	game.gold = 500
	var second = plant(game, "fire")
	check(game.upgrade(second) and game.upgrade(second), "Two upgrade tiers")
	check(game.tower_at(second).level == 3, "Maximum level is three")
	check(not game.upgrade(second) and game.upgrade_cost(second) == -1, "Maximum upgrade rejected")
	check(game.sell_value(second) == 157, "Refund includes upgrades")
	game.paused = true
	var before = game.gold
	check(not game.sell(second) and plant(game, "fire") == -1, "No purchases or selling while paused")
	check(game.gold == before, "Pause preserves resources")
	var hard = fresh("tidal")
	check(hard.gold == 190, "The hard map starts with its own purse")


func test_unlocks() -> void:
	var game = fresh()
	check(game.available("fire"), "Fire is available from the start")
	check(not game.available("ice"), "Ice is locked at the start")
	check(not game.available("lightning"), "Lightning is locked at the start")
	check(not game.available("water"), "Water never appears on the easy map")
	check(plant(game, "ice") == -1, "Locked tower cannot be bought")
	game.wave = 1
	check(game.available("ice"), "Ice unlocks before wave two")
	check(not game.available("lightning"), "Lightning is still locked at wave two")
	game.wave = 3
	check(game.available("lightning"), "Lightning unlocks before wave four")
	var hard = fresh("tidal")
	check(hard.available("fire"), "Fire is available on the hard map")
	check(not hard.available("water"), "The hard map paces water rather than opening with it")
	check(hard.unlock_wave("water") == 3, "A map's own schedule overrides the tower's")
	hard.wave = 2
	check(hard.available("water"), "Water unlocks before wave three on the hard map")
	check(not hard.available("lightning"), "The hard map holds lightning back a wave longer")
	var expert = fresh("ridge")
	check(expert.available("air") and not expert.available("earth"),
		"Stormbreak opens with fire and air, earth a wave later")
	check(expert.unlock_wave("lightning") == 6, "The expert map spreads its six elements out")


## Beacons and snares are paced like towers, so the first waves stay about
## placing damage rather than solving a support puzzle.
func test_support_unlocks() -> void:
	var game = fresh()
	check(not game.support_available("snare"), "The snare is locked at the start")
	check(not game.support_available("beacon"), "The beacon is locked at the start")
	check(game.unlock_wave("snare") == 3 and game.unlock_wave("beacon") == 5,
		"The easy map names its own support waves")
	game.gold = 4000
	check(game.place_support(game.at(120), "snare") == -1, "A locked support cannot be bought")
	game.wave = 2
	check(game.support_available("snare"), "The snare opens before wave three")
	check(not game.support_available("beacon"), "The beacon is still locked")
	check(game.place_support(game.at(120), "snare") >= 0, "An unlocked snare can be bought")
	game.wave = 4
	check(game.support_available("beacon"), "The beacon opens before wave five")
	var hard = fresh("tidal")
	check(hard.unlock_wave("beacon") == 6, "The hard map holds the beacon back a wave longer")


## Builds a tower on the first legal spot beside the road at "along".
func beside_road(game, element: String, along: float) -> int:
	var road: Vector2 = game.at(along)
	for dy in [-80, 80, -100, 100, -120, 120]:
		for dx in [0, 60, -60, 120, -120]:
			var point: Vector2 = road + Vector2(dx, dy)
			if game.placement_error(point, element).is_empty():
				return game.build_at(point, element)
	return -1


func test_fusion() -> void:
	var easy = fresh()
	check(not easy.fusion_unlocked(), "The easy campaign has no fusion")
	easy.unlimited = true
	check(easy.fusion_unlocked(), "Endless opens fusion on every map")
	check(Data.FUSIONS.size() == 15, "Every pair of elements has a fusion")
	for key in Data.FUSIONS:
		var pair: Array = Data.FUSIONS[key].order
		check(Data.fusion_of(pair[0], pair[1]) == key and Data.fusion_of(pair[1], pair[0]) == key,
			"%s is found from either element first" % key)
		if Data.FUSIONS[key].has("combo"):
			check(Data.reaction(key).is_empty(), "%s is fusion-only: no combo between plain towers" % key)
		else:
			check(pair.all(func(e): return e in Data.reaction(key).elements), "%s uses its reaction's elements" % key)
	check(Data.fusion_of("fire", "earth") == "magma" and Data.fusion_of("fire", "fire") == "",
		"Fire and Earth fuse; a tower cannot fuse with its own element")
	check(Data.REACTION_GUIDE.size() == 11, "The fusion-only pairs add no ordinary combos")
	test_fusion_only()

	var game = fresh("tidal")
	game.gold = 50000
	check(not game.fusion_unlocked(), "Fusion is locked early on a hard map")
	game.wave = int(game.map.fusion) - 1
	check(game.fusion_unlocked(), "Fusion opens on its wave")
	var fire: int = beside_road(game, "fire", 300.0)
	var ice: int = beside_road(game, "ice", 300.0)
	check(fire >= 0 and ice >= 0, "Fixture: two towers stand together by the road")
	check(game.fusion_between(fire, ice) == "", "Towers below level 3 cannot fuse")
	for pad in [fire, ice]:
		game.upgrade(pad)
		game.upgrade(pad)
	check(game.fusion_between(fire, ice) == "thermal_shock", "Level 3 Fire and Ice fuse into Thermal Shock")
	check(game.fusion_partners(fire) == [ice], "The partner list names the tower it can merge with")
	var spent: int = game.tower_at(fire).spent + game.tower_at(ice).spent
	var purse: int = game.gold
	var kept: int = game.fuse(fire, ice)
	var fused: Dictionary = game.tower_at(kept)
	check(kept == fire and game.towers.size() == 1, "The fused tower stands where the first one stood")
	check(game.gold == purse - Data.FUSION.cost, "Fusing costs its price")
	check(fused.fusion == "thermal_shock" and fused.spent == spent + Data.FUSION.cost,
		"The fused tower remembers everything spent on the pair")
	var fire3: Dictionary = Data.stats("fire", 3)
	var ice3: Dictionary = Data.stats("ice", 3)
	var stats: Dictionary = game.fusion_stats(fused)
	check(is_equal_approx(stats.range, maxf(fire3.range, ice3.range)), "It reaches as far as the longer-ranged of the two")
	var before: float = fire3.damage / fire3.interval + ice3.damage / ice3.interval
	var after: float = stats.damage / stats.interval
	check(after > before and after < before * 1.25, "It out-damages the pair, but only by a little")
	check(game.fusion_partners(kept).is_empty(), "A fused tower cannot be fused again")

	# It performs its combo alone, and a ward still stops one half of it.
	game.state = "wave"
	game.pending.clear()
	var golem = game.spawn_enemy("tank")
	golem.distance = 300.0
	game.tick(0.001)
	check(golem.brittle > 0.0, "One shot from the fused tower sets off Thermal Shock by itself")
	golem.alive = false
	var husk = game.spawn_enemy("husk")
	husk.distance = 300.0
	var full: float = husk.hp
	fused.cooldown = 0.0
	game.tick(0.001)
	var half: float = full - husk.hp
	check(half > 0.0 and is_equal_approx(half, stats.first.damage), "A fireproof enemy only takes the Ice half")
	check(game.upgrade_cost(kept) == Data.FUSION.ascend_cost, "A fused tower's one upgrade is ascending")
	check(game.upgrade(kept) and fused.ascended and game.upgrade_cost(kept) == -1, "Ascending is bought once")
	husk.hp = full
	husk.slow_time = 0.0
	fused.cooldown = 0.0
	game.tick(0.001)
	check(full - husk.hp > half * 1.5, "An ascended tower's Fire now burns through the ward")

	# A pair with Water stays on the water, whichever tower started it.
	var sea = fresh("archipelago")
	sea.gold = 50000
	sea.wave = int(sea.map.fusion) - 1
	var water: int = sea.build_at(Vector2(520, 410), "water")
	var frost: int = sea.build_at(Vector2(440, 380), "ice")
	check(water >= 0 and frost >= 0, "Fixture: a Water tower in the sea beside an Ice tower on land")
	for pad in [water, frost]:
		sea.upgrade(pad)
		sea.upgrade(pad)
	check(sea.fuse(frost, water) == water, "A Water fusion stands on the Water tower's spot")
	check(sea.tower_at(water).fusion == "freeze", "Water and Ice fuse into Freeze")

	# Earth pairs are aimed by hand and hit the whole area.
	var ridge = rig(fresh("ridge"))
	ridge.towers.append({"pad": 0, "element": "earth", "elements": ["ice", "earth"], "fusion": "shatter",
		"level": 3, "ascended": false, "spent": 0, "cooldown": 0.0, "target": "first", "kills": 0, "dealt": 0.0,
		"aim": ridge.at(400.0)})
	ridge.state = "wave"
	ridge.pending.clear()
	var packed = ridge.spawn_enemy("tank")
	packed.distance = 400.0
	var packed_hp: float = packed.hp
	ridge.tick(0.001)
	var hammer: Dictionary = ridge.fusion_stats(ridge.towers[0])
	check(packed_hp - packed.hp > hammer.second.damage * 2.0, "The Glacial Hammer freezes and shatters what it hits")


func test_shields() -> void:
	check(not fresh().spawn_enemy("boss").shielded, "Verdant's bosses carry no shield")
	var tidal = fresh("tidal")
	check(tidal.spawn_enemy("boss").shielded and not tidal.spawn_enemy("sentinel").shielded,
		"Tidewrack shields only its bosses")
	var game = rig(fresh("ridge"))
	game.state = "wave"
	game.pending.clear()
	var guard = game.spawn_enemy("sentinel")
	check(guard.shielded and game.shield_up(guard), "Stormbreak's elites are shielded")
	var hp: float = guard.hp
	game.damage(guard, 100.0, true, "fire")
	check(is_equal_approx(hp - guard.hp, 100.0 * Data.SHIELD.take), "A standing shield lets only a quarter through")
	game.react_on(guard)
	check(not game.shield_up(guard), "Any reaction breaks the shield")
	hp = guard.hp
	game.damage(guard, 100.0, true, "fire")
	check(is_equal_approx(hp - guard.hp, 100.0), "A broken shield lets the whole hit through")
	guard.shield_break = 0.05
	game.tick(0.1)
	check(game.shield_up(guard), "The shield grows back")
	var wet = game.spawn_enemy("herald")
	wet.soak = 3.0
	hit(game, "ice", wet)
	check(wet.frozen > 0.0 and not game.shield_up(wet), "Freezing a wet elite breaks its shield")
	var calm = game.spawn_enemy("sentinel")
	hp = calm.hp
	game.damage(calm, 100.0)
	check(is_equal_approx(hp - calm.hp, 100.0 * (1.0 - calm.armor)), "Untyped Heartstone damage ignores the shield")


func test_quake() -> void:
	var easy = fresh()
	easy.wave = 20
	check(not easy.support_available("quake"), "The easy map never offers the quake rune")
	easy.dev_mode = true
	check(easy.support_available("quake"), "Developer mode opens the quake rune everywhere")
	var game = fresh("tidal")
	check(game.unlock_wave("quake") == 8, "The hard map opens the quake rune on wave eight")
	check(not game.support_available("quake"), "The quake rune is locked early")
	game.wave = 7
	game.gold = 1000
	check(game.support_available("quake"), "The quake rune opens in time for wave eight")
	check(not game.support_placement_error(spot(game, "fire"), "quake").is_empty(),
		"A quake rune has to sit on the road")
	var road: Vector2 = game.at(200)
	var rune: int = game.place_support(road, "quake")
	check(rune >= 0 and game.gold == 1000 - Data.SUPPORTS.quake.cost, "A quake rune can be bought on the road")
	game.tick_supports(0.1)
	check(game.support_at(rune).active == 0.0, "A quake rune waits for an enemy")
	game.state = "wave"
	var golem = tank_at(game, 200)
	var herald = tank_at(game, 205, "herald")
	var full: float = golem.hp
	game.tick_supports(0.05)
	check(game.support_at(rune).active > 0.0, "An enemy on the rune sets it off")
	check(golem.hp < full, "The quake hurts what stands on it")
	check(is_equal_approx(full - golem.hp, Data.SUPPORTS.quake.damage), "Each shake deals the listed damage")
	check(herald.hp == herald.max_hp, "Stone Heralds shrug off the quake like Earth")
	check(game.support_sell_value(rune) == 0, "A rune that has gone off sells for nothing")
	for i in range(50):
		game.tick_supports(0.1)
	check(game.support_at(rune).is_empty(), "The rune crumbles once its shaking ends")


func test_dev_mode() -> void:
	var game = fresh()
	check(not game.available("earth"), "Earth is not on the easy map's roster")
	game.dev_mode = true
	for element in Data.ELEMENTS:
		check(game.available(element), "Developer mode opens %s on wave one" % element)
	check(game.support_available("beacon") and game.support_available("snare"),
		"Developer mode opens the supports on wave one")
	check(game.last_stand_available(), "Developer mode opens the Last Stand at once")
	check(game.beacon_paths().size() == Data.ELEMENTS.size(), "Every element is a beacon path")
	game.gold = game.gold
	var purse: int = game.gold
	check(purse >= game.DEV_GOLD, "Developer mode fills the purse")
	check(game.build_at(spot(game, "fire"), "fire") >= 0 and game.gold >= game.DEV_GOLD,
		"Developer mode never runs out of gold")
	game.dev_mode = false
	check(not game.available("earth") and not game.support_available("beacon"),
		"Turning developer mode off brings the locks back")
	var lesson = fresh("verdant", true)
	lesson.dev_mode = true
	check(lesson.elements() == lesson.map.elements, "The tutorial keeps its own roster")


func test_terrain() -> void:
	var hard = fresh("tidal")
	hard.gold = 4000
	check(hard.pads.is_empty(), "A fresh map starts with no build sites at all")
	var dry = spot(hard, "fire")
	var lake = spot(hard, "water")
	check(dry.is_finite() and lake.is_finite(), "Both dry ground and open water are available")
	check(not hard.is_water(dry), "The dry spot really is dry")
	check(hard.is_water(lake), "The lake spot really is water")
	check(hard.build_at(dry, "water") == -1, "Water towers cannot stand on land")
	check(hard.build_at(lake, "fire") == -1, "Ground towers cannot stand on water")
	var tower = hard.build_at(lake, "water")
	check(tower >= 0 and hard.tower_at(tower).element == "water", "Water tower builds on the lake")
	check(hard.pad_terrain(tower) == "water", "Its site records the water terrain")
	check(hard.build_at(dry, "fire") >= 0, "Ground tower builds on dry land")

	# Nothing may be built on the road itself.
	var on_road = hard.at(Data.total_path_length(hard.map.path) * 0.4)
	check(hard.build_at(on_road, "fire") == -1, "Towers cannot be built on the road")
	check(hard.placement_error(on_road, "fire") == "Place towers beside the path.",
		"Road refusal explains itself")

	# Spacing is the only thing limiting how many towers fit.
	var near = hard.pad_position(tower) + Vector2(20, 0)
	check(hard.build_at(near, "water") == -1, "Towers cannot be packed on top of each other")


func test_support_terrain() -> void:
	var hard = fresh("tidal")
	# Past the support unlock waves: the schedule has its own test above.
	hard.wave = 8
	hard.gold = 4000
	var road = hard.at(Data.total_path_length(hard.map.path) * 0.4)
	var grass = spot(hard, "fire")
	var lake = spot(hard, "water")

	# Snares belong on the road, and nowhere else.
	check(hard.place_support(road, "snare") >= 0, "A snare can be set down on the road")
	check(hard.place_support(grass, "snare") == -1, "A snare cannot sit on the grass")
	check(hard.place_support(lake, "snare") == -1, "A snare cannot sit on the water")

	# Beacons want open dry ground: not the road, not the water.
	check(hard.place_support(grass, "beacon") >= 0, "A beacon stands on dry ground")
	var other_road = hard.at(Data.total_path_length(hard.map.path) * 0.7)
	check(hard.place_support(other_road, "beacon") == -1, "A beacon cannot sit on the road")
	check(hard.place_support(lake, "beacon") == -1, "A beacon cannot sit on the water")
	check(hard.support_placement_error(lake, "beacon") == "The beacon needs dry ground.",
		"Beacon water refusal explains itself")
	check(hard.support_placement_error(grass, "snare") == "Set the frost snare down on the road itself.",
		"Snare refusal explains itself")


func test_beacon_paths() -> void:
	var game = fresh("tidal")
	game.wave = 8
	game.gold = 4000
	var fire = plant(game, "fire")
	var here: Vector2 = game.pad_position(fire)
	var beacon = game.place_support(here + Vector2(70, 0), "beacon")
	check(beacon >= 0, "A beacon can be placed beside a tower")
	check(is_equal_approx(game.beacon_bonus(game.tower_at(fire)).boost, Data.BEACON_BASE_BOOST),
		"An unspecialised beacon reports its own boost")
	var base: float = Data.stats("fire", 1).damage
	check(is_equal_approx(game.tower_stats(game.tower_at(fire)).damage, base * Data.BEACON_BASE_BOOST),
		"An unspecialised beacon boosts everything by a quarter")
	check(game.beacon_upgrade_cost(beacon) == Data.BEACON_UPGRADE.cost, "An unspecialised beacon can be upgraded")
	check(not game.upgrade_beacon(beacon, "earth"), "A path the map does not offer is rejected")
	check(game.beacon_paths() == Data.map_of("tidal").elements, "Paths come from the map's own elements")
	check(game.upgrade_beacon(beacon, "fire"), "A beacon can take the fire path")
	check(game.support_at(beacon).path == "fire", "The beacon remembers its path")
	check(is_equal_approx(game.tower_stats(game.tower_at(fire)).damage, base * Data.BEACON_UPGRADE.boost),
		"A matching tower gets the stronger boost")
	check(game.beacon_upgrade_cost(beacon) == -1, "A beacon can only take one path")
	var bonus: Dictionary = game.beacon_bonus(game.tower_at(fire))
	check(is_equal_approx(bonus.boost, Data.BEACON_UPGRADE.boost) and bonus.path == "fire",
		"The tower can report which beacon is helping it")
	check(not game.upgrade_beacon(beacon, "ice"), "A specialised beacon cannot switch path")

	# A tower of another element loses the help entirely.
	game.gold = 4000
	game.wave = 5
	var ice = plant(game, "ice")
	var ice_at: Vector2 = game.pad_position(ice)
	if ice_at.distance_to(game.support_at(beacon).pos) <= Data.SUPPORTS.beacon.radius:
		check(is_equal_approx(game.tower_stats(game.tower_at(ice)).damage, Data.stats("ice", 1).damage),
			"A non-matching tower gets nothing from a specialised beacon")
	check(game.support_sell_value(beacon) ==
		int((Data.SUPPORTS.beacon.cost + Data.BEACON_UPGRADE.cost) * Data.SELL_REFUND),
		"The refund includes what the upgrade cost")


## Raising a beacon is late-game money: the tier has to be unlocked by wave and
## paid for, and it deepens both boosts and widens the aura.
func test_beacon_tiers() -> void:
	var game = fresh("tidal")
	game.wave = 8
	game.gold = 4000
	var fire = plant(game, "fire")
	var here: Vector2 = game.pad_position(fire)
	var beacon = game.place_support(here + Vector2(70, 0), "beacon")
	check(game.support_at(beacon).level == 1, "A new beacon starts at tier I")
	var two: Dictionary = Data.BEACON_TIERS[1]
	check(game.beacon_next_unlock(beacon) == two.unlock, "The panel can name the wave tier II opens on")
	game.wave = two.unlock - 1
	check(game.beacon_level_cost(beacon) == -1, "Tier II is locked early")
	check(not game.raise_beacon(beacon), "A locked tier cannot be bought")
	game.wave = two.unlock
	check(game.beacon_level_cost(beacon) == two.cost, "Tier II opens on its wave")
	check(two.cost > Data.TOWERS.earth.cost, "Raising a beacon costs more than any tower")
	game.gold = two.cost - 1
	check(not game.raise_beacon(beacon), "A tier cannot be bought without the gold")
	game.gold = two.cost + 500
	var purse: int = game.gold
	var rings: Array = []
	var listen = func(kind, _at, info): rings.append([kind, info])
	game.feedback.connect(listen)
	check(game.raise_beacon(beacon), "Tier II can be bought once unlocked and affordable")
	game.feedback.disconnect(listen)
	check(rings.size() == 1 and rings[0][0] == "upgrade" and not rings[0][1].has("element"),
		"A beacon raised before taking a path sends no empty element to the board")
	check(game.gold == purse - two.cost, "Raising a beacon charges for it")
	check(game.support_at(beacon).level == 2, "The beacon remembers its tier")
	var base: float = Data.stats("fire", 1).damage
	check(is_equal_approx(game.tower_stats(game.tower_at(fire)).damage, base * two.base),
		"A raised beacon boosts the aura harder")
	check(game.beacon_radius(game.support_at(beacon)) == two.radius, "A raised beacon reaches further")
	check(game.upgrade_beacon(beacon, "fire"), "A raised beacon can still take a path")
	check(is_equal_approx(game.tower_stats(game.tower_at(fire)).damage, base * two.path),
		"The path boost scales with the tier too")

	# The top tier, and then nothing left to sell.
	var three: Dictionary = Data.BEACON_TIERS[2]
	game.wave = three.unlock
	game.gold = 4000
	check(game.raise_beacon(beacon), "Tier III can be bought on its own wave")
	check(game.beacon_level_cost(beacon) == -1, "A beacon stops at the top tier")
	check(game.beacon_next_unlock(beacon) == 0, "A maxed beacon has no next tier to name")
	check(not game.raise_beacon(beacon), "A maxed beacon cannot be raised again")
	check(game.support_sell_value(beacon) == int(
		(Data.SUPPORTS.beacon.cost + Data.BEACON_UPGRADE.cost + two.cost + three.cost) * Data.SELL_REFUND),
		"The refund includes every tier that was paid for")


func test_last_stand() -> void:
	var game = fresh("verdant")
	game.gold = 4000
	var lonely = plant(game, "fire")
	check(is_equal_approx(game.beacon_bonus(game.tower_at(lonely)).boost, 1.0),
		"A tower with no beacon nearby reports no boost")
	check(not game.last_stand, "The Heartstone starts undefended")
	check(not game.last_stand_available(), "Last Stand is locked early")
	check(not game.buy_last_stand(), "Last Stand cannot be bought early")
	game.wave = game.unlock_wave("last_stand")
	check(game.last_stand_available(), "Last Stand unlocks at its wave")
	game.gold = Data.LAST_STAND.cost - 1
	check(not game.buy_last_stand(), "Last Stand still costs gold")
	game.gold = Data.LAST_STAND.cost
	check(game.buy_last_stand() and game.last_stand, "Last Stand can be bought once unlocked")
	check(game.gold == 0, "Last Stand charges exactly its cost")
	check(not game.buy_last_stand(), "Last Stand cannot be bought twice")
	# Every map must open it with waves left to use it, and never on wave one.
	for id in Data.MAP_ORDER:
		var run = fresh(id)
		var opens: int = run.unlock_wave("last_stand")
		check(opens < run.wave_limit,
			"%s opens Last Stand before its final wave (%d of %d)" % [id, opens, run.wave_limit])
		check(opens > run.wave_limit / 2,
			"%s keeps Last Stand a late reward rather than a standard buy" % id)

	# It strikes what is near the Heartstone, and nothing far from it.
	game.state = "wave"
	game.pending.clear()
	var length = Data.total_path_length(game.map.path)
	var close = game.spawn_enemy("tank")
	close.distance = length - 20.0
	var far = game.spawn_enemy("tank")
	far.distance = 40.0
	var close_hp: float = close.hp
	var far_hp: float = far.hp
	game.tick(0.001)
	check(is_equal_approx(close.hp, close_hp - Data.LAST_STAND.damage), "The Heartstone strikes a near enemy")
	check(is_equal_approx(far.hp, far_hp), "It does not reach the far end of the route")
	check(game.heart_cooldown > 0.0, "Striking starts a reload")
	var after: float = close.hp
	game.tick(0.01)
	check(is_equal_approx(close.hp, after), "It cannot strike again while reloading")


func test_simulation() -> void:
	var game = fresh()
	var enemy = game.spawn_enemy("normal")
	var initial_gold = game.gold
	game.damage(enemy, 1000)
	game.damage(enemy, 1000)
	check(game.kills == 1 and game.gold == initial_gold + enemy.reward, "A dead enemy cannot pay twice")
	check(enemy.reward == int(Data.ENEMIES.normal.reward * game.map.gold_scale),
		"Kill gold follows the map's gold scale")
	game.new_game("verdant")
	plant(game, "fire")
	check(game.start_wave(), "Can start first wave")
	check(not game.start_wave(), "Cannot overlap waves")
	game.paused = true
	game.tick(3)
	check(game.spawned == 0 and game.elapsed == 0, "Paused simulation does not advance")
	game.paused = false
	game.tick(0.5)
	check(game.spawned == 1, "First enemy spawns")
	game.new_game("verdant")
	check(
		game.enemies.is_empty() and game.towers.is_empty() and game.pending.is_empty(),
		"Restart clears the whole run"
	)
	check(
		game.wave == 0 and game.kills == 0 and game.score == 0 and game.gold == game.map.gold,
		"Restart restores counters"
	)
	# Switching map mid-session must swap the geometry, not just the wave table.
	var before = game.path_length
	game.new_game("tidal")
	check(game.map_id == "tidal", "New game switches map")
	check(not is_equal_approx(before, game.path_length), "Switching map changes the route")
	check(game.pads.is_empty(), "Switching map clears every build site")


func test_status_effects() -> void:
	var game = fresh()
	rig(game)
	game.state = "wave"
	game.wave = 3
	var enemy = game.spawn_enemy("tank")
	enemy.distance = 100
	var tower = {"pad": 0, "element": "fire", "level": 1}
	var flame = Data.stats("fire", 1)
	var hp = enemy.hp
	game.attack(tower, enemy, flame)
	check(is_equal_approx(hp - enemy.hp, flame.damage), "Fire direct damage")
	check(enemy.burn == 3 and enemy.burn_dps == flame.burn_dps, "Fire applies a timed burn")
	hp = enemy.hp
	game.tick(0.5)
	check(is_equal_approx(hp - enemy.hp, flame.burn_dps * 0.5), "Burn deals damage over time")

	# A dry, unburnt enemy, so the slow is measured on its own.
	var cold = game.spawn_enemy("tank")
	cold.distance = 100
	var frost = Data.stats("ice", 1)
	game.attack({"pad": 0, "element": "ice", "level": 1}, cold, frost)
	var distance = cold.distance
	game.tick(0.5)
	check(is_equal_approx(cold.distance - distance, cold.speed * frost.slow * 0.5), "Ice slows actual movement")
	cold.stun = 0.5
	distance = cold.distance
	game.tick(0.25)
	check(cold.distance == distance, "Stun suspends movement")


func test_soak() -> void:
	var game = fresh("tidal")
	rig(game)
	game.state = "wave"
	game.wave = 5
	var water = {"pad": 0, "element": "water", "level": 1}
	var stats = Data.stats("water", 1)

	# Water soaks but barely hurts.
	var enemy = game.spawn_enemy("tank")
	enemy.distance = 100
	var hp = enemy.hp
	game.attack(water, enemy, stats)
	check(is_equal_approx(hp - enemy.hp, stats.damage), "Water does little direct damage")
	check(is_equal_approx(enemy.soak, stats.soak_time), "Water soaks its target")
	game.tick(0.5)
	check(enemy.soak < stats.soak_time, "Soak wears off over time")

	# Ice freezes a soaked enemy solid instead of merely slowing it.
	var frozen = game.spawn_enemy("tank")
	frozen.distance = 100
	game.attack(water, frozen, stats)
	game.attack({"pad": 0, "element": "ice", "level": 1}, frozen, Data.stats("ice", 1))
	check(frozen.frozen > 0.0, "Ice freezes a soaked enemy")
	check(frozen.soak == 0.0, "Freezing consumes the soak")
	check(frozen.slow_time == 0.0, "A freeze replaces the ordinary slow")
	var held = frozen.distance
	game.tick(0.25)
	check(frozen.distance == held, "A frozen enemy does not move")

	# Ice without soak still only slows.
	var dry = game.spawn_enemy("tank")
	dry.distance = 100
	game.attack({"pad": 0, "element": "ice", "level": 1}, dry, Data.stats("ice", 1))
	check(dry.frozen == 0.0 and dry.slow_time > 0.0, "Ice alone slows rather than freezes")

	# Fire boils the soak away and does not ignite a burn.
	var steamed = game.spawn_enemy("tank")
	steamed.distance = 100
	game.attack(water, steamed, stats)
	game.attack({"pad": 0, "element": "fire", "level": 1}, steamed, Data.stats("fire", 1))
	check(steamed.soak == 0.0, "Fire boils soak away")
	check(steamed.burn == 0.0, "Fire cannot burn what water protected")

	# Lightning hits a soaked enemy harder than a dry one. Each sample runs in
	# its own game so a chain cannot reach across and pollute the measurement.
	var bolt = Data.stats("lightning", 1)
	var wet_game = fresh("tidal")
	rig(wet_game)
	wet_game.state = "wave"
	var wet = wet_game.spawn_enemy("tank")
	wet.distance = 100
	wet_game.attack(water, wet, stats)
	var wet_before = wet.hp
	wet_game.attack({"pad": 0, "element": "lightning", "level": 1}, wet, bolt)
	var wet_damage = wet_before - wet.hp
	var dry_game = fresh("tidal")
	rig(dry_game)
	dry_game.state = "wave"
	var arid = dry_game.spawn_enemy("tank")
	arid.distance = 100
	var dry_before = arid.hp
	dry_game.attack({"pad": 0, "element": "lightning", "level": 1}, arid, bolt)
	var dry_damage = dry_before - arid.hp
	check(wet_damage > dry_damage, "Lightning does more to a soaked enemy")
	check(is_equal_approx(wet_damage, bolt.damage * bolt.conduct), "Conduction multiplier applies")
	check(wet.soak > 0.0, "Conducting does not dry the enemy out")


## A clean board for one reaction: every element, mid-wave, a pad to fire from
## and nothing else on the field.
func lab():
	var game = rig(fresh("ridge"))
	game.state = "wave"
	game.wave = 12
	return game


func tank_at(game, distance: float, kind: String = "tank") -> Dictionary:
	var enemy = game.spawn_enemy(kind)
	enemy.distance = distance
	return enemy


## "target" is untyped because Earth takes none: it strikes the tower's aim.
func hit(game, element: String, target, extra: Dictionary = {}) -> void:
	var tower = {"pad": 0, "element": element, "level": 1, "aim": null}
	tower.merge(extra, true)
	if element == "earth":
		game.shockwave(tower, Data.stats("earth", 1))
	else:
		game.attack(tower, target, Data.stats(element, 1))


## The nine reactions. Each spends the status that set it up, and each is
## refused by the ward that refuses that status.
func test_reactions() -> void:
	var R = Data.REACTIONS
	var flame = Data.stats("fire", 1)
	var bolt = Data.stats("lightning", 1)

	# Thermal Shock, both ways round.
	var game = lab()
	var cold = tank_at(game, 400)
	hit(game, "ice", cold)
	hit(game, "fire", cold)
	check(cold.brittle > 0.0 and cold.slow_time == 0.0 and cold.burn == 0.0,
		"Fire on a chilled enemy: Thermal Shock spends the chill and does not burn")
	var before: float = cold.hp
	game.damage(cold, 100.0)
	check(is_equal_approx(before - cold.hp, 100.0 * R.thermal_shock.brittle),
		"A brittle enemy takes more from everything")
	game = lab()
	var hot = tank_at(game, 400)
	hit(game, "fire", hot)
	hit(game, "ice", hot)
	check(hot.brittle > 0.0 and hot.burn == 0.0 and hot.slow_time == 0.0,
		"Ice on a burning enemy: Thermal Shock puts the fire out and does not slow")

	# Overload. A Voidwing next to it refuses lightning, so any damage it takes
	# is the burn detonating onto it.
	game = lab()
	var lit = tank_at(game, 400)
	var bystander = tank_at(game, 412, "voidwing")
	hit(game, "fire", lit)
	var stored: float = lit.burn_dps * lit.burn
	before = lit.hp
	var side: float = bystander.hp
	hit(game, "lightning", lit)
	check(lit.burn == 0.0 and lit.burn_dps == 0.0, "Lightning detonates a burn")
	check(is_equal_approx(before - lit.hp, bolt.damage + stored * R.overload.burst),
		"Overload lands the remaining burn at once, and harder")
	check(is_equal_approx(side - bystander.hp, stored * R.overload.splash),
		"Overload spills onto enemies beside the target")

	# Superconduct: frozen takes more, and the arc keeps its power through it.
	game = lab()
	var ice_block = tank_at(game, 400)
	var next_in_line = tank_at(game, 440)
	hit(game, "water", ice_block)
	hit(game, "ice", ice_block)
	check(ice_block.frozen > 0.0, "Fixture: the first target is frozen")
	before = ice_block.hp
	var second: float = next_in_line.hp
	hit(game, "lightning", ice_block)
	check(is_equal_approx(before - ice_block.hp, bolt.damage * R.superconduct.frozen),
		"Superconduct: a frozen target takes the bolt harder")
	check(is_equal_approx(second - next_in_line.hp, bolt.damage),
		"Superconduct: the arc loses no power passing through the cold")

	# Scald: the soak bursts onto neighbours; a Husk beside it refuses the fire.
	game = lab()
	var wet = tank_at(game, 400)
	var neighbour = tank_at(game, 420)
	var husk = tank_at(game, 385, "husk")
	hit(game, "water", wet)
	var n_hp: float = neighbour.hp
	var h_hp: float = husk.hp
	hit(game, "fire", wet)
	check(wet.soak == 0.0 and wet.burn == 0.0, "Scald boils the soak off and does not ignite")
	check(is_equal_approx(n_hp - neighbour.hp, flame.damage * R.scald.splash),
		"Scald bursts onto the enemies beside the target")
	check(is_equal_approx(h_hp, husk.hp), "A Cinder Husk refuses the scalding burst")

	# Shatter and Mire, from the one shockwave each.
	game = lab()
	var brittle_ice = tank_at(game, 400)
	hit(game, "water", brittle_ice)
	hit(game, "ice", brittle_ice)
	before = brittle_ice.hp
	hit(game, "earth", null, {"aim": game.at(400)})
	check(brittle_ice.frozen == 0.0, "Shatter breaks the ice")
	check(is_equal_approx(before - brittle_ice.hp, Data.stats("earth", 1).damage * R.shatter.damage),
		"Shatter doubles the shockwave")
	game = lab()
	var mud = tank_at(game, 400)
	hit(game, "water", mud)
	hit(game, "earth", null, {"aim": game.at(400)})
	check(mud.mire > 0.0 and mud.soak == 0.0, "Earth on a wet enemy mires it and spends the soak")
	var start: float = mud.distance
	game.tick(0.5)
	check(is_equal_approx(mud.distance - start, mud.speed * R.mire.speed * 0.5), "Mud slows real movement")

	# Wildfire and Spray from one gust. Tanks, so nobody is pushed out of it.
	game = lab()
	var torch = tank_at(game, 400)
	var dry = tank_at(game, 410)
	var damp = tank_at(game, 420)
	var ash = tank_at(game, 405, "husk")
	hit(game, "fire", torch)
	hit(game, "water", damp)
	hit(game, "air", torch)
	check(dry.burn > 0.0 and is_equal_approx(dry.burn_dps, torch.burn_dps * R.wildfire.share),
		"Wildfire: a gust spreads the burn to a dry neighbour")
	check(damp.burn == 0.0, "Wildfire: wet enemies do not catch")
	check(ash.burn == 0.0, "Wildfire: a Cinder Husk cannot be set alight")
	check(torch.soak > 0.0 and dry.soak > 0.0 and ash.soak > 0.0, "Spray: the gust carries the soak to all of them")

	# Static: each charged enemy adds one jump, up to the cap.
	for charged in [false, true]:
		game = lab()
		var line: Array = []
		for i in range(7):
			var e = tank_at(game, 400 + i * 30)
			if charged:
				e.charged = R.charge.time
			line.append(e)
		hit(game, "lightning", line[0])
		var struck := 0
		for e in line:
			if e.hp < e.max_hp:
				struck += 1
		var expected: int = bolt.chains + (R.charge.max_extra if charged else 0)
		check(struck == expected, "Static: %s arcs through %d enemies" % ["charged" if charged else "uncharged", expected])

	# The wards close off whole families of reactions.
	game = lab()
	var warden = tank_at(game, 400, "warden")
	hit(game, "ice", warden)
	hit(game, "fire", warden)
	check(warden.brittle == 0.0 and warden.burn > 0.0, "A Rime Warden is never chilled, so never shocked")
	game = lab()
	var fiend = tank_at(game, 400, "fiend")
	hit(game, "water", fiend)
	hit(game, "ice", fiend)
	check(fiend.soak == 0.0 and fiend.frozen == 0.0 and fiend.slow_time > 0.0,
		"A Tide Fiend is never wet, so Ice only slows it")


## First, Last, Strongest, Weakest. Strength is an enemy's full health, so
## the choice is by kind rather than by whoever happens to be wounded.
func test_target_modes() -> void:
	var game = fresh("ridge")
	game.wave = 8
	game.gold = 4000
	var wisp = tank_at(game, 300, "normal")
	var golem = tank_at(game, 320)
	var swarm = tank_at(game, 340, "swarm")
	var here: Vector2 = game.at(320)
	check(game.find_target(here, 400, [], "", "first").id == swarm.id, "First takes the enemy furthest along")
	check(game.find_target(here, 400, [], "", "last").id == wisp.id, "Last takes the newest arrival")
	check(game.find_target(here, 400, [], "", "strongest").id == golem.id, "Strongest takes the biggest kind")
	check(game.find_target(here, 400, [], "", "weakest").id == swarm.id, "Weakest takes the smallest kind")
	golem.hp = 1.0
	check(game.find_target(here, 400, [], "", "strongest").id == golem.id,
		"Strongest goes by full health, not what is left")
	var husk = tank_at(game, 330, "husk")
	husk.max_hp = 99999.0
	check(game.find_target(here, 400, [], "fire", "strongest").id == golem.id,
		"A mode never picks an enemy the tower cannot hurt")

	var fire = plant(game, "fire")
	check(game.tower_at(fire).target == "first", "Towers start on First")
	var order: Array = []
	for _i in range(4):
		game.cycle_target(fire)
		order.append(game.tower_at(fire).target)
	check(order == ["last", "strongest", "weakest", "first"], "The button steps through every mode and wraps")
	var earth = plant(game, "earth")
	check(not game.cycle_target(earth), "Earth keeps its hand-aimed target instead of a mode")
	game.upgrade(fire)
	game.cycle_target(fire)
	check(game.tower_at(fire).target == "last", "A tower keeps its mode through an upgrade")


## Every tower keeps a tally of what it has killed and how much damage it
## has done, including kills made by its burn after the shot itself.
func test_tower_stats() -> void:
	var game = lab()
	game.gold = 4000
	var fire_pad = plant(game, "fire")
	var ice_pad = plant(game, "ice")
	var fire = game.tower_at(fire_pad)
	var ice = game.tower_at(ice_pad)
	check(fire.kills == 0 and fire.dealt == 0.0, "A new tower has no kills yet")
	var victim = tank_at(game, 400, "normal")
	victim.hp = 1.0
	game.attack(fire, victim, Data.stats("fire", 1))
	check(fire.kills == 1 and ice.kills == 0, "A kill is credited to the tower that made it")
	check(fire.dealt > 0.0, "Damage dealt is recorded")
	# A burn keeps crediting the tower that lit it after the shot is over.
	var smoulder = tank_at(game, 600)
	game.attack(fire, smoulder, Data.stats("fire", 1))
	smoulder.hp = 0.5
	game.tick(0.5)
	check(not smoulder.alive and fire.kills == 2, "A burn's kill belongs to the tower that lit it")
	var before: int = game.kills
	game.damage(tank_at(game, 800, "swarm"), 99999.0)
	check(game.kills == before + 1 and fire.kills == 2 and ice.kills == 0,
		"Damage no tower dealt is credited to no tower")


func test_targeting() -> void:
	var game = fresh()
	rig(game)
	game.state = "wave"
	game.wave = 5
	var a = game.spawn_enemy("tank")
	var b = game.spawn_enemy("tank")
	var c = game.spawn_enemy("tank")
	var d = game.spawn_enemy("tank")
	a.distance = 100
	b.distance = 120
	c.distance = 140
	d.distance = 170
	var picked = game.find_target(Vector2(160, 270), 100)
	check(picked.id == d.id, "Towers prioritize the enemy closest to the base")
	game.attack({"pad": 0, "element": "lightning", "level": 1}, a, Data.stats("lightning", 1))
	var hit = 0
	for e in [a, b, c, d]:
		if e.hp < e.max_hp:
			hit += 1
	check(hit == 3, "Level-one lightning hits exactly three distinct enemies")
	check(a.stun > 0, "Lightning applies its brief stun")


func test_defeat() -> void:
	var game = fresh()
	game.state = "wave"
	game.wave = 5
	var d = game.spawn_enemy("tank")
	d.distance = game.path_length - 1
	game.health = 3
	game.tick(0.1)
	check(game.state == "lost" and game.health == 0, "A golem leak can end the game")
	var lost_gold = game.gold
	game.tick(100)
	check(game.gold == lost_gold, "No simulation continues after defeat")
	check(plant(game, "fire") == -1 and not game.sell(0), "No game actions after defeat")


func test_air() -> void:
	var game = fresh("ridge")
	var air_pad = plant(game, "air")
	var tower = game.tower_at(air_pad)
	var gust = Data.stats("air", 1)
	var target = game.spawn_enemy("normal")
	# Cross a corner: knockback must use route distance, not a straight world offset.
	target.distance = 350.0
	var nearby = game.spawn_enemy("normal")
	nearby.distance = 360.0
	var distant = game.spawn_enemy("normal")
	distant.distance = 700.0
	game.attack(tower, target, gust)
	check(is_equal_approx(target.distance, 350.0 - gust.push), "Air pushes backward around path corners")
	check(is_equal_approx(nearby.distance, 360.0 - gust.push), "Air pushes the group around its target")
	check(is_equal_approx(distant.distance, 700.0), "Air leaves enemies outside its gust alone")
	check(target.charged > 0.0 and distant.charged == 0.0, "A pushed enemy is left charged for Lightning")
	game.attack(tower, target, gust)
	check(is_equal_approx(target.distance, 350.0 - gust.push), "Overlapping gusts cannot chain push during recovery")
	target.distance = 5.0
	target.push_recovery = 0.0
	game.attack(tower, target, gust)
	check(target.distance == 0.0, "Air cannot push before the entry")
	var armored = game.spawn_enemy("sentinel")
	armored.distance = 800.0
	game.attack(tower, armored, gust)
	check(is_equal_approx(armored.distance, 800.0), "Heavy enemies are too heavy to be blown back")
	check(armored.charged == 0.0, "Nothing moved, so nothing is charged")
	game.state = "wave"
	game.pending.clear()
	game.tick(1.0)
	check(target.push_recovery == 0.0, "Knockback recovery expires as simulation advances")


func test_earth() -> void:
	var game = fresh("ridge")
	game.wave = 1
	var earth_pad = plant(game, "earth")
	var tower = game.tower_at(earth_pad)
	var point = game.at(160.0)
	check(tower.aim == null, "Earth waits for the player to choose a target")
	check(not game.set_earth_target(-1, point), "Invalid Earth tower is rejected")
	check(not game.set_earth_target(earth_pad, Vector2(1000, 700)), "Earth cannot aim out of range")
	check(not game.set_earth_target(earth_pad, Vector2(175, 80)), "Earth cannot aim outside the board")
	check(game.set_earth_target(earth_pad, point), "Player can choose an Earth target")
	game.paused = true
	check(not game.set_earth_target(earth_pad, point + Vector2(10, 0)), "Earth aim cannot change during pause")
	game.paused = false
	var first = game.spawn_enemy("sentinel")
	first.distance = 160.0
	# Stormbreak shields its Sentinels; shields have their own test.
	first.shielded = false
	var second = game.spawn_enemy("normal")
	second.distance = 200.0
	var outside = game.spawn_enemy("normal")
	outside.distance = 250.0
	var hp: float = first.hp
	var other_hp: float = second.hp
	var outside_hp: float = outside.hp
	game.state = "wave"
	game.pending.clear()
	game.tick(0.001)
	check(is_equal_approx(first.hp, hp - 48.0), "Earth shockwave bypasses Sentinel armor")
	check(is_equal_approx(second.hp, other_hp - 48.0), "Earth hits every enemy in its area")
	check(is_equal_approx(outside.hp, outside_hp), "Earth does not damage outside its area")
	check(tower.cooldown > 0.0 and tower.aim == point, "Earth reloads and keeps its chosen target")
	game.set_earth_target(earth_pad, point + Vector2(10, 0))
	check(tower.cooldown > 0.0, "Retargeting does not reset the reload timer")
	game.tick(0.01)
	check(is_equal_approx(first.hp, hp - 48.0), "Earth cannot fire again during reload")
	game.enemies.clear()
	check(not game.shockwave(tower, Data.stats("earth", 1)), "Empty areas do not consume a shot")
	game.gold = 500
	var aim_before: Vector2 = tower.aim
	game.upgrade(earth_pad)
	check(tower.aim == aim_before, "Upgrading keeps Earth aim")
	check(Data.stats("earth", 2).blast_radius > Data.stats("earth", 1).blast_radius, "Earth upgrades expand AoE")
	game.sell(earth_pad)
	var rebuilt = plant(game, "earth")
	check(game.tower_at(rebuilt).aim == null, "Rebuilding does not inherit a sold tower target")


func test_elites() -> void:
	var game = fresh("ridge")
	var sentinel = game.spawn_enemy("sentinel")
	var hp: float = sentinel.hp
	game.damage(sentinel, 100.0)
	check(is_equal_approx(sentinel.hp, hp - 65.0), "Sentinels block 35 percent of regular damage")
	var mender = game.spawn_enemy("mender")
	mender.hp -= 50.0
	hp = mender.hp
	game.state = "wave"
	game.tick(0.5)
	check(mender.hp > hp, "Menders regenerate during a wave")
	mender.burn = 2.0
	mender.burn_dps = 5.0
	hp = mender.hp
	game.tick(0.5)
	check(is_equal_approx(mender.hp, hp - 2.5), "Burning suppresses regeneration")
	check(Data.ENEMIES.raider.speed > Data.ENEMIES.fast.speed, "Raiders are faster than Runners")
	var boss = game.spawn_enemy("colossus")
	check(boss.hp > game.spawn_enemy("boss").hp, "The new boss is tougher than the Ancient")
	game.enemies = [boss]
	boss.distance = game.path_length - 49.0
	game.tick(0.1)
	check(game.state == "lost", "The Colossus threatens the entire Heartstone")


func test_tutorial() -> void:
	var game = fresh("verdant", true)
	check(game.tutorial, "Tutorial flag is set")
	check(game.wave_limit == Data.TUTORIAL_WAVES, "The tutorial is five waves long")
	check(game.map_id == Data.TUTORIAL_MAP, "The tutorial uses the easy map")
	var full = fresh("verdant", false)
	check(full.wave_limit == 15, "A full campaign on the easy map is fifteen waves long")
	# The tutorial must end after its fifth wave, not run on into the campaign.
	game.wave = Data.TUTORIAL_WAVES
	plant(game, "fire")
	check(not game.start_wave(), "The tutorial refuses a sixth wave")
	var finished = play(fresh("verdant", true))
	check(finished.state == "won", "The tutorial is winnable in five waves")
	check(finished.wave == Data.TUTORIAL_WAVES, "The tutorial ends on its last wave")


## A deliberately simple opponent: cover as much path as possible, spread the
## elements, then upgrade. Deterministic, so campaign results are reproducible.
func count_of(game, element: String) -> int:
	var total = 0
	for tower in game.towers:
		if tower.element == element:
			total += 1
	return total


var samples: Dictionary = {}


func path_samples(game) -> Array:
	if not samples.has(game.map_id):
		var points: Array = []
		var distance = 0.0
		while distance < game.path_length:
			points.append(game.at(distance))
			distance += 20.0
		samples[game.map_id] = points
	return samples[game.map_id]


func path_cover(game, pos: Vector2, radius: float) -> int:
	var hits = 0
	for point in path_samples(game):
		if pos.distance_to(point) <= radius:
			hits += 1
	return hits


## With free placement there is no list of sites to rank, so the auto-player
## sweeps a coarse grid and keeps the legal point that covers the most road.
func best_point(game, element: String) -> Vector2:
	var best = Vector2(NAN, NAN)
	var best_score = 0
	var radius: float = Data.stats(element, 1).range
	var y = 130.0
	while y < 790.0:
		var x = 50.0
		while x < 1090.0:
			var point = Vector2(x, y)
			if game.placement_error(point, element).is_empty():
				var score = path_cover(game, point, radius)
				if score > best_score:
					best_score = score
					best = point
			x += 30.0
		y += 30.0
	return best


func best_pad(game, element: String) -> int:
	var point = best_point(game, element)
	return game.build_at(point, element) if point.is_finite() else -1


func spend(game) -> void:
	for _attempt in range(40):
		var acted = false
		var options: Array = []
		for element in game.map.elements:
			if game.available(element) and game.gold >= Data.TOWERS[element].cost:
				options.append(element)
		options.sort_custom(func(a, b): return count_of(game, a) < count_of(game, b))
		for element in options:
			var pad = best_pad(game, element)
			if pad >= 0:
				if element == "earth":
					var best_point = game.pad_position(pad)
					var coverage = -1
					for point in path_samples(game):
						if game.valid_earth_target(pad, point):
							var covered = path_cover(game, point, Data.stats("earth", 1).blast_radius)
							if covered > coverage:
								coverage = covered
								best_point = point
					game.set_earth_target(pad, best_point)
				acted = true
				break
		if acted:
			continue
		var target = -1
		var cheapest = 1 << 30
		for tower in game.towers:
			var cost = game.upgrade_cost(tower.pad)
			if cost > 0 and cost < cheapest and game.gold >= cost:
				cheapest = cost
				target = tower.pad
		if target >= 0 and game.upgrade(target):
			acted = true
		if not acted:
			return


## Buy one element, forever, whenever it is affordable. This is the strategy
## the wards exist to defeat: on every map something refuses each element, so
## a monoculture has to hit a wave it cannot kill however much gold it spent.
func hoard(game, element: String) -> void:
	for _attempt in range(40):
		if not game.available(element) or game.gold < Data.TOWERS[element].cost:
			break
		var pad = best_pad(game, element)
		if pad < 0:
			break
		if element == "earth":
			game.set_earth_target(pad, game.at(Data.total_path_length(game.map.path) * 0.5))
	for tower in game.towers:
		var cost = game.upgrade_cost(tower.pad)
		while cost > 0 and game.gold >= cost:
			if not game.upgrade(tower.pad):
				break
			cost = game.upgrade_cost(tower.pad)


func monoculture(id: String, element: String) -> void:
	var game = fresh(id)
	var frames = 0
	while game.state not in ["won", "lost"] and frames < 400000:
		if game.state == "build":
			hoard(game, element)
			if not game.start_wave():
				break
		game.tick(1.0 / 60.0)
		frames += 1
	print("MONOCULTURE map=%s element=%s state=%s wave=%d/%d hearts=%d"
		% [id, element, game.state, game.wave, game.wave_limit, game.health])
	check(game.state == "lost",
		"%s: buying only %s loses, however much gold it spends" % [id, element])


func play(game, invest: bool = true):
	var frames = 0
	while game.state not in ["won", "lost"] and frames < 400000:
		if game.state == "build":
			if invest:
				spend(game)
			elif game.towers.is_empty():
				best_pad(game, "fire")
			check(game.gold >= 0, "A campaign never overspends")
			if not game.start_wave():
				break
		game.tick(1.0 / 60.0)
		frames += 1
	return game


func campaign(id: String, invest: bool) -> void:
	var game = play(fresh(id), invest)
	print(
		(
			"CAMPAIGN map=%s invest=%s state=%s wave=%d/%d hearts=%d gold=%d score=%d time=%.1f"
			% [
				id,
				invest,
				game.state,
				game.wave,
				game.wave_limit,
				game.health,
				game.gold,
				game.score,
				game.elapsed
			]
		)
	)
	check(game.state in ["won", "lost"], "%s campaign reaches a terminal state" % id)
	if id == "verdant" and invest:
		check(
			game.state == "won" and game.wave == 15,
			"A defense that spreads across all three elements still wins the easy map"
		)
	elif id == "verdant":
		check(game.state == "lost", "An unattended single tower eventually loses")
	# The hard and extreme maps report rather than assert: their difficulty is a
	# design decision that needs play, not a number this suite can settle. The
	# monoculture runs above are the assertion that matters — a single element
	# must never be enough, on any map.


## The four pairs without a combo still fuse, each with an effect of its own.
func test_fusion_only() -> void:
	for key in ["magma", "sandstorm", "thunderquake", "blizzard"]:
		var game = rig(fresh("ridge"))
		game.state = "wave"
		game.pending.clear()
		var best := 400.0
		game.pads.append({"pos": game.at(best) + Vector2(0, 60), "terrain": "ground", "free": true})
		var order: Array = Data.FUSIONS[key].order
		var tower := {"pad": game.pads.size() - 1, "element": order[1], "elements": order, "fusion": key, "level": 3,
			"ascended": false, "spent": 0, "cooldown": 0.0, "target": "first", "kills": 0, "dealt": 0.0, "aim": null}
		game.towers.append(tower)
		var foe: Dictionary = game.spawn_enemy("normal")
		foe.distance = best
		foe.hp = 100000.0
		foe.max_hp = 100000.0
		foe.shielded = true
		foe.immune = []
		tower.aim = game.pos(foe)
		check(game._fused_fire(tower), "%s fires" % key)
		check(foe.hp < 100000.0, "%s damages its target" % key)
		check(foe.get("shield_break", 0.0) > 0.0, "%s breaks a shield like a combo" % key)
		match key:
			"magma":
				check(foe.burn > 0.0, "Magma Crucible leaves the blast burning")
			"sandstorm":
				check(foe.distance < best, "Dust Devil throws the blast back")
			"thunderquake":
				check(foe.stun >= Data.FUSION_ONLY.stun - 0.01, "Thunder Anvil stuns the blast")
			"blizzard":
				check(foe.slow_time > 0.0 and foe.slow < 1.0, "Blizzard Horn slows the group")
