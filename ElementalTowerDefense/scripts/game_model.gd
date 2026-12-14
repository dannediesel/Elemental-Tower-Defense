extends RefCounted
## Deterministic simulation. Rendering, sound and input react to signals.
## Keeping the model independent of the scene tree makes full campaigns testable.
## The map is data handed in at new_game(), not a constant.

const Data = preload("res://scripts/game_data.gd")
signal changed
signal feedback(kind: String, at: Vector2, info: Dictionary)

var state = "menu"
var paused = false
var map_id = Data.MAP_ORDER[0]
var map: Dictionary = Data.map_of(map_id)
var pads: Array = []
var wave_limit = map.waves.size()
var tutorial = false
var unlimited = false
var supports: Array = []
var next_support_id = 1
var last_stand = false
var heart_cooldown = 0.0
var water_shapes: Array = Data.water_body(map)
## Dry ground cut out of a sea map's water.
var island_shapes: Array = Data.islands(map)
## Every road enemies walk, and how long each one is. Most maps have one; Twin
## Gates has two that meet at the Heartstone.
var lanes: Array = Data.lanes(map)
var lane_lengths: Array = []
var wave = 0
var health = 20
## Developer mode never runs out: every purchase leaves at least this much.
const DEV_GOLD = 99999
var gold = 150:
	set(value):
		gold = maxi(value, DEV_GOLD) if unlocked_all() else value
var kills = 0
var score = 0
var enemies: Array = []
var towers: Array = []
var pending: Array = []
var spawned = 0
var wave_total = 0
var spawn_clock = 0.0
var elapsed = 0.0
var next_id = 1
## Developer mode: every element on every map and nothing waits for a wave.
## Set by the settings screen; a run in progress picks it up at once.
var dev_mode = false


## The tutorial keeps its own step-by-step unlocks even in developer mode.
func unlocked_all() -> bool:
	return dev_mode and not tutorial
var path_length = Data.total_path_length(map.path)
const LEAK_TRIGGER_DISTANCE = 48.0


## Swap the geometry without touching the run. The menu uses this to show a
## map behind the chooser before the player has committed to playing it.
func set_map(id: String = "") -> void:
	map_id = id if Data.MAPS.has(id) else map_id
	map = Data.map_of(map_id)
	pads = []
	water_shapes = Data.water_body(map)
	island_shapes = Data.islands(map)
	lanes = Data.lanes(map)
	lane_lengths = lanes.map(func(road): return Data.total_path_length(road))
	supports.clear()
	last_stand = false
	heart_cooldown = 0.0
	path_length = Data.total_path_length(map.path)
	wave_limit = map.waves.size()
	enemies.clear()
	towers.clear()
	pending.clear()
	changed.emit()


func new_game(id: String = "", is_tutorial: bool = false, endless: bool = false) -> void:
	set_map(id)
	tutorial = is_tutorial
	unlimited = endless and not tutorial
	next_support_id = 1
	wave_limit = (
		mini(Data.TUTORIAL_WAVES, map.waves.size()) if tutorial else map.waves.size()
	)
	state = "build"
	paused = false
	wave = 0
	health = map.health
	gold = map.gold
	kills = 0
	score = 0
	elapsed = 0.0
	enemies.clear()
	towers.clear()
	pending.clear()
	spawned = 0
	wave_total = 0
	next_id = 1
	changed.emit()


func pad_position(pad: int) -> Vector2:
	return pads[pad].pos


func pad_terrain(pad: int) -> String:
	return pads[pad].terrain


func at(distance: float, lane: int = 0) -> Vector2:
	return Data.path_position(lanes[clampi(lane, 0, lanes.size() - 1)], distance)


## Where an enemy is, on whichever road it walks.
func pos(enemy: Dictionary) -> Vector2:
	return at(enemy.distance, enemy.get("lane", 0))


func lane_length(lane: int) -> float:
	if lane_lengths.is_empty():
		lane_lengths = lanes.map(func(road): return Data.total_path_length(road))
	return lane_lengths[clampi(lane, 0, lane_lengths.size() - 1)]


## How far an enemy still has to go. "First" means the least left to walk,
## which on a two-road map is not the same as the furthest walked.
func remaining(enemy: Dictionary) -> float:
	return lane_length(enemy.get("lane", 0)) - enemy.distance


## The roads a wave comes down, so the board can light up the right gates.
func wave_lanes(number: int) -> Array:
	var used: Array = []
	for group in wave_data(number).groups:
		var lane: int = int(group[3]) if group.size() > 3 else -1
		for each in (range(lanes.size()) if lane < 0 else [lane]):
			if each < lanes.size() and not each in used:
				used.append(each)
	used.sort()
	return used


## The wave the player is building for: during a wave it is that wave, between
## waves it is the one about to start, so a card opens as soon as it is useful.
func build_wave() -> int:
	return wave if state == "wave" else wave + 1


## Maps pace their own roster. A map with an "unlocks" entry for this key wins;
## otherwise the tower's or support's own unlock wave applies. Supports share
## the map's unlock table with the elements — the keys cannot collide.
func unlock_wave(key: String) -> int:
	if unlocked_all():
		return 1
	var per_map: Dictionary = map.get("unlocks", {})
	if per_map.has(key):
		return int(per_map[key])
	if Data.TOWERS.has(key):
		return int(Data.TOWERS[key].unlock)
	if Data.SUPPORTS.has(key):
		return int(Data.SUPPORTS[key].get("unlock", 1))
	if key == "last_stand":
		return int(Data.LAST_STAND.unlock)
	return 1


## The elements this run can build: the map's own roster, or all of them in
## developer mode.
func elements() -> Array:
	return Data.ELEMENTS.duplicate() if unlocked_all() else map.elements.duplicate()


func available(element: String) -> bool:
	if not Data.TOWERS.has(element) or not element in elements():
		return false
	return build_wave() >= unlock_wave(element)


## Beacons and snares open on a wave of their own, so the first waves are about
## placing damage and the support layer arrives as a separate idea.
func support_available(kind: String) -> bool:
	if not kind in support_kinds():
		return false
	return build_wave() >= unlock_wave(kind)


## The specials this map offers. A map without a "supports" list offers all of
## them; developer mode opens every one everywhere, like the elements.
func support_kinds() -> Array:
	if unlocked_all() or not map.has("supports"):
		return Data.SUPPORTS.keys()
	return map.supports.duplicate()


func buildable(pad: int, element: String) -> bool:
	if pad < 0 or pad >= pads.size() or not Data.TOWERS.has(element):
		return false
	for support in supports:
		if support.pos.distance_to(pads[pad].pos) < 48.0:
			return false
	return Data.TOWERS[element].terrain == pads[pad].terrain


func tower_at(pad: int) -> Dictionary:
	for tower in towers:
		if tower.pad == pad:
			return tower
	return {}


func can_act() -> bool:
	return state in ["build", "wave"] and not paused


func build(pad: int, element: String) -> bool:
	if not can_act() or pad < 0 or pad >= pads.size() or not available(element):
		return false
	if not buildable(pad, element):
		return false
	var cost = Data.TOWERS[element].cost
	if not tower_at(pad).is_empty() or gold < cost:
		return false
	gold -= cost
	towers.append({"pad": pad, "element": element, "level": 1, "spent": cost, "cooldown": 0.0,
		"target": "first", "kills": 0, "dealt": 0.0,
		"aim": null})
	feedback.emit("build", pads[pad].pos, {"element": element})
	changed.emit()
	return true


func wave_data(number: int) -> Dictionary:
	if number <= map.waves.size():
		return map.waves[clampi(number - 1, 0, map.waves.size() - 1)]
	return Data.endless_wave(map, number)


func continue_endless() -> bool:
	if state != "won" or tutorial:
		return false
	unlimited = true
	state = "build"
	paused = false
	changed.emit()
	return true


func path_distance(point: Vector2) -> float:
	var nearest = INF
	for road in lanes:
		for i in range(road.size() - 1):
			nearest = minf(nearest, point.distance_to(Geometry2D.get_closest_point_to_segment(point, road[i], road[i + 1])))
	return nearest


func is_water(point: Vector2) -> bool:
	return Data.wet_at(point, water_shapes, island_shapes)


func placement_error(point: Vector2, element: String) -> String:
	if not Data.TOWERS.has(element) or not point.is_finite() or not Data.TARGET_BOUNDS.grow(-30).has_point(point):
		return "Keep the tower inside the map."
	if point.distance_to(map.path[-1] + Vector2(-12, -40)) < map.get("heart_clearance", 100.0):
		return "Leave room around the Heartstone."
	if path_distance(point) < 58:
		return "Place towers beside the path."
	var needs_water: bool = Data.TOWERS[element].terrain == "water"
	for offset in [Vector2.ZERO, Vector2(22, 0), Vector2(-22, 0), Vector2(0, 22), Vector2(0, -22)]:
		if is_water(point + offset) != needs_water:
			return "Water needs a lake; other towers need dry ground."
	for tower in towers:
		if point.distance_to(pad_position(tower.pad)) < 58:
			return "Leave space between towers."
	for support in supports:
		if point.distance_to(support.pos) < 48:
			return "Leave space around the support item."
	return ""


## Free towers use stable pad IDs too, so selection, upgrades and Earth aiming
## share the existing tower rules. Empty custom sites are invisible and reusable.
func build_at(point: Vector2, element: String) -> int:
	if not can_act() or not available(element) or gold < Data.TOWERS[element].cost:
		return -1
	if not placement_error(point, element).is_empty():
		return -1
	var index = pads.size()
	for i in range(pads.size()):
		if pads[i].get("free", false) and tower_at(i).is_empty():
			index = i
			break
	var site = {"pos": point, "terrain": Data.TOWERS[element].terrain, "free": true}
	if index == pads.size():
		pads.append(site)
	else:
		pads[index] = site
	if build(index, element):
		return index
	return -1


func support_at(id: int) -> Dictionary:
	for support in supports:
		if support.id == id:
			return support
	return {}


func support_placement_error(point: Vector2, kind: String = "") -> String:
	if not point.is_finite() or not Data.TARGET_BOUNDS.grow(-22).has_point(point):
		return "Keep support items inside the map."
	if point.distance_to(map.path[-1] + Vector2(-12, -40)) < map.get("heart_clearance", 100.0) - 5.0:
		return "Leave room around the Heartstone."
	if Data.SUPPORTS.has(kind):
		var terrain: String = Data.SUPPORTS[kind].get("terrain", "ground")
		if terrain == "road":
			# Snares and quake runes sit on the road to catch what walks over it.
			if path_distance(point) > Data.ROAD_HALF:
				return "Set the %s down on the road itself." % str(Data.SUPPORTS[kind].name).to_lower()
		else:
			if path_distance(point) < Data.ROAD_HALF + 10.0:
				return "Keep the beacon off the road."
			for offset in [Vector2.ZERO, Vector2(16, 0), Vector2(-16, 0), Vector2(0, 16), Vector2(0, -16)]:
				if is_water(point + offset):
					return "The beacon needs dry ground."
	for tower in towers:
		if point.distance_to(pad_position(tower.pad)) < 48:
			return "Place beside a tower, not on top of it."
	for support in supports:
		if point.distance_to(support.pos) < 44:
			return "Leave space between support items."
	return ""


func place_support(point: Vector2, kind: String) -> int:
	if not can_act() or not support_available(kind):
		return -1
	if not support_placement_error(point, kind).is_empty():
		return -1
	var cost: int = Data.SUPPORTS[kind].cost
	if gold < cost:
		return -1
	gold -= cost
	var id = next_support_id
	next_support_id += 1
	supports.append({"id": id, "kind": kind, "pos": point, "charges": 3, "cooldown": 0.0,
		"path": "", "level": 1, "spent": cost, "active": 0.0, "pulse": 0.0})
	feedback.emit("build", point, {})
	changed.emit()
	return id


## Element paths are limited to what the map actually offers, so the panel
## never shows a path whose towers cannot be built here.
func beacon_paths() -> Array:
	return elements()


## A beacon's reach and both of its boosts come from its tier, so everything
## that asks about a beacon asks through here rather than the flat constants.
func beacon_tier(support: Dictionary) -> Dictionary:
	return Data.beacon_tier(support.get("level", 1))


func beacon_radius(support: Dictionary) -> float:
	if support.kind != "beacon":
		return Data.SUPPORTS[support.kind].radius
	return beacon_tier(support).radius


## -1 when the beacon is already at the top tier or the next one is still
## locked, which is what the panel reads to decide whether to offer the button.
func beacon_level_cost(id: int) -> int:
	var support = support_at(id)
	if support.is_empty() or support.kind != "beacon":
		return -1
	var level: int = support.get("level", 1)
	if level >= Data.BEACON_TIERS.size():
		return -1
	var next: Dictionary = Data.BEACON_TIERS[level]
	if wave < next.unlock and not unlocked_all():
		return -1
	return next.cost


## The wave a beacon's next tier opens on, so the panel can say "wave 8"
## instead of silently hiding the option. 0 once there is nothing left to buy.
func beacon_next_unlock(id: int) -> int:
	var support = support_at(id)
	if support.is_empty() or support.kind != "beacon":
		return 0
	var level: int = support.get("level", 1)
	if level >= Data.BEACON_TIERS.size():
		return 0
	return Data.BEACON_TIERS[level].unlock


func raise_beacon(id: int) -> bool:
	if not can_act():
		return false
	var cost = beacon_level_cost(id)
	if cost < 0 or gold < cost:
		return false
	var support = support_at(id)
	gold -= cost
	support.level = support.get("level", 1) + 1
	support.spent = support.get("spent", Data.SUPPORTS.beacon.cost) + cost
	# A beacon raised before it has a path has no element to colour the ring
	# with, so the effect falls back to the plain build colour.
	var path: String = support.get("path", "")
	feedback.emit("upgrade", support.pos, {"element": path} if not path.is_empty() else {})
	changed.emit()
	return true


func beacon_upgrade_cost(id: int) -> int:
	var support = support_at(id)
	if support.is_empty() or support.kind != "beacon" or not support.get("path", "").is_empty():
		return -1
	return Data.BEACON_UPGRADE.cost


func upgrade_beacon(id: int, element: String) -> bool:
	if not can_act() or not element in beacon_paths():
		return false
	var cost = beacon_upgrade_cost(id)
	if cost < 0 or gold < cost:
		return false
	var support = support_at(id)
	gold -= cost
	support.path = element
	support.spent = support.get("spent", Data.SUPPORTS.beacon.cost) + cost
	feedback.emit("upgrade", support.pos, {"element": element})
	changed.emit()
	return true


## The Heartstone's Last Stand, bought once and kept for the rest of the run.
func last_stand_available() -> bool:
	return not last_stand and (unlocked_all() or wave >= unlock_wave("last_stand"))


func buy_last_stand() -> bool:
	if not can_act() or last_stand or not last_stand_available() or gold < Data.LAST_STAND.cost:
		return false
	gold -= Data.LAST_STAND.cost
	last_stand = true
	heart_cooldown = 0.0
	feedback.emit("upgrade", map.path[-1], {})
	changed.emit()
	return true


func heart_strike(delta: float) -> void:
	if not last_stand:
		return
	heart_cooldown = maxf(0.0, heart_cooldown - delta)
	if heart_cooldown > 0.0:
		return
	var here: Vector2 = map.path[-1]
	var target = find_target(here, Data.LAST_STAND.range)
	if target.is_empty():
		return
	heart_cooldown = Data.LAST_STAND.interval
	damage(target, Data.LAST_STAND.damage)
	feedback.emit("guard", here, {"to": pos(target)})


func support_sell_value(id: int) -> int:
	var support = support_at(id)
	if support.is_empty():
		return 0
	var fraction = support.charges / 3.0 if support.kind == "snare" else 1.0
	# A quake rune that has already gone off is spent.
	if support.kind == "quake" and support.get("active", 0.0) > 0.0:
		fraction = 0.0
	var spent: int = support.get("spent", Data.SUPPORTS[support.kind].cost)
	return int(spent * Data.SELL_REFUND * fraction)


func sell_support(id: int) -> bool:
	var support = support_at(id)
	if not can_act() or support.is_empty():
		return false
	gold += support_sell_value(id)
	supports.erase(support)
	feedback.emit("sell", support.pos, {})
	changed.emit()
	return true


func tower_stats(tower: Dictionary) -> Dictionary:
	if tower.has("fusion"):
		return fusion_stats(tower)
	var stats = Data.stats(tower.element, tower.level)
	var boost: float = beacon_bonus(tower).boost
	stats.damage *= boost
	stats.burn_dps *= boost
	return stats


## The best beacon currently helping this tower, so the info panel can say so.
## An unspecialised beacon helps everything a little; a specialised one helps
## its own element a lot and everything else not at all.
func beacon_bonus(tower: Dictionary) -> Dictionary:
	var best := {"boost": 1.0, "path": ""}
	for support in supports:
		if support.kind != "beacon":
			continue
		if support.pos.distance_to(pad_position(tower.pad)) > beacon_radius(support):
			continue
		var tier: Dictionary = beacon_tier(support)
		var path: String = support.get("path", "")
		var boost := 1.0
		if path.is_empty():
			boost = tier.base
		elif path == tower.element or path in tower.get("elements", []):
			boost = tier.path
		if boost > best.boost:
			best = {"boost": boost, "path": path}
	return best


func tick_supports(delta: float) -> void:
	var changed_support = false
	var spent: Array = []
	for support in supports:
		if support.kind == "quake":
			if _tick_quake(support, delta):
				changed_support = true
			if support.get("done", false):
				spent.append(support)
			continue
		if support.kind != "snare":
			continue
		support.cooldown = maxf(0.0, support.cooldown - delta)
		if support.cooldown > 0.0:
			continue
		var triggered = false
		for enemy in enemies:
			if warded(enemy, "slow"):
				continue
			if enemy.alive and support.pos.distance_to(pos(enemy)) <= Data.SUPPORTS.snare.radius:
				enemy.slow = minf(enemy.slow, 0.4) if enemy.slow_time > 0 else 0.4
				enemy.slow_time = maxf(enemy.slow_time, 3.0)
				triggered = true
		if triggered:
			changed_support = true
			support.charges -= 1
			support.cooldown = 5.0
			feedback.emit("freeze", support.pos, {"snare": true})
	var remaining = supports.filter(func(item): return (item.kind != "snare" or item.charges > 0) and not item in spent)
	if remaining.size() != supports.size():
		supports = remaining
	if changed_support:
		changed.emit()


## A quake rune waits until an enemy is inside its ring, then shakes every
## half second for its duration, hitting everything inside with armor-piercing
## Earth damage. Returns true when something visible changed.
func _tick_quake(support: Dictionary, delta: float) -> bool:
	var spec: Dictionary = Data.SUPPORTS.quake
	var inside: Array = []
	for enemy in enemies:
		if enemy.alive and support.pos.distance_to(pos(enemy)) <= spec.radius:
			inside.append(enemy)
	if support.get("active", 0.0) <= 0.0:
		if inside.is_empty():
			return false
		support.active = spec.duration
		support.pulse = 0.0
	support.active = maxf(0.0, support.active - delta)
	support.pulse = support.get("pulse", 0.0) - delta
	if support.pulse <= 0.0:
		support.pulse += spec.pulse
		for enemy in inside:
			damage(enemy, spec.damage, true, "earth")
		feedback.emit("shockwave", support.pos, {"radius": spec.radius})
	if support.active <= 0.0:
		support.done = true
	return true


func valid_earth_target(pad: int, point: Vector2) -> bool:
	var tower = tower_at(pad)
	return (not tower.is_empty() and tower.element == "earth"
		and point.is_finite() and Data.TARGET_BOUNDS.has_point(point)
		and pad_position(pad).distance_to(point) <= tower_stats(tower).range)


func set_earth_target(pad: int, point: Vector2) -> bool:
	if not can_act() or not valid_earth_target(pad, point):
		return false
	tower_at(pad).aim = point
	changed.emit()
	return true


## Fusion opens on a late wave of the harder maps, and on every map once a
## run goes endless.
func fusion_unlocked() -> bool:
	if tutorial:
		return false
	if unlimited or dev_mode:
		return true
	return map.has("fusion") and build_wave() >= int(map.fusion)


## The reaction two towers would fuse into, or "" when they cannot: both must
## be plain level 3 towers of different elements, with a reaction between
## them, standing close together.
func fusion_between(pad_a: int, pad_b: int) -> String:
	var a = tower_at(pad_a)
	var b = tower_at(pad_b)
	if pad_a == pad_b or a.is_empty() or b.is_empty() or a.has("fusion") or b.has("fusion"):
		return ""
	if a.level < 3 or b.level < 3:
		return ""
	if pad_position(pad_a).distance_to(pad_position(pad_b)) > Data.FUSION.reach:
		return ""
	return Data.fusion_of(a.element, b.element)


## Every tower this one could fuse with right now.
func fusion_partners(pad: int) -> Array:
	var result: Array = []
	if not fusion_unlocked():
		return result
	for tower in towers:
		if not fusion_between(pad, tower.pad).is_empty():
			result.append(tower.pad)
	return result


## Merges two towers into one. It stands where the first tower stood, unless
## one of the pair is a Water tower: then it stays on the water. Returns the
## fused tower's pad, or -1.
func fuse(pad_a: int, pad_b: int) -> int:
	var key: String = fusion_between(pad_a, pad_b)
	if not can_act() or not fusion_unlocked() or key.is_empty() or gold < Data.FUSION.cost:
		return -1
	var a = tower_at(pad_a)
	var b = tower_at(pad_b)
	var spec: Dictionary = Data.FUSIONS[key]
	var keep: int = pad_b if b.element == "water" else pad_a
	var aim = a.aim if a.element == "earth" else (b.aim if b.element == "earth" else null)
	gold -= int(Data.FUSION.cost)
	towers.erase(a)
	towers.erase(b)
	var fused := {"pad": keep, "element": spec.order[1], "elements": spec.order.duplicate(), "fusion": key,
		"level": 3, "ascended": false, "spent": a.spent + b.spent + int(Data.FUSION.cost), "cooldown": 0.0,
		"target": a.get("target", "first"), "kills": int(a.get("kills", 0)) + int(b.get("kills", 0)),
		"dealt": float(a.get("dealt", 0.0)) + float(b.get("dealt", 0.0)), "aim": null}
	towers.append(fused)
	# An Earth pair keeps its target if the new tower can still reach it.
	if aim != null and valid_earth_target(keep, aim):
		fused.aim = aim
	feedback.emit("fuse", pads[keep].pos, {"key": key, "from": pads[pad_b if keep == pad_a else pad_a].pos})
	changed.emit()
	return keep


## What a fused tower fires with. Each element keeps the damage per second it
## had at level 3, times the fusion bonus, but both now land in one shot on a
## shared reload. Range is the longer of the two.
func fusion_stats(tower: Dictionary) -> Dictionary:
	var spec: Dictionary = Data.FUSIONS[tower.fusion]
	var first: Dictionary = Data.stats(spec.order[0], 3)
	var second: Dictionary = Data.stats(spec.order[1], 3)
	var ascended: bool = tower.get("ascended", false)
	var scale: float = Data.FUSION.damage * (Data.FUSION.ascend_damage if ascended else 1.0)
	scale *= beacon_bonus(tower).boost
	var interval: float = (first.interval + second.interval) * 0.5
	for part in [first, second]:
		part.damage = part.damage * interval / part.interval * scale
		part.burn_dps *= scale
	var reach: float = maxf(first.range, second.range) + (Data.FUSION.ascend_range if ascended else 0.0)
	first.range = reach
	second.range = reach
	return {"range": reach, "interval": interval, "first": first, "second": second,
		"damage": first.damage + second.damage, "blast_radius": second.blast_radius}


## One shot from a fused tower: the setup element, then the trigger element,
## so the reaction between them goes off every time. Returns whether it fired.
func _fused_fire(tower: Dictionary) -> bool:
	var spec: Dictionary = Data.FUSIONS[tower.fusion]
	var stats: Dictionary = fusion_stats(tower)
	var previous: Dictionary = current_tower
	current_tower = tower
	piercing = tower.get("ascended", false)
	var fired := false
	if "earth" in spec.order:
		# Aimed like Earth: everything in the blast is soaked or frozen
		# first, then the shockwave lands on it.
		if tower.aim != null:
			var setup: String = spec.order[0]
			var caught: Array = []
			for enemy in enemies:
				if enemy.alive and tower.aim.distance_to(pos(enemy)) <= stats.second.blast_radius:
					caught.append(enemy)
			for enemy in caught:
				damage(enemy, stats.first.damage, false, setup)
				if not enemy.alive:
					continue
				if setup == "water" and not warded(enemy, "soak"):
					enemy.soak = maxf(enemy.soak, stats.first.soak_time)
				elif setup == "ice" and not warded(enemy, "slow") and not warded(enemy, "freeze"):
					enemy.frozen = maxf(enemy.frozen, stats.first.freeze_time)
				elif setup == "fire" and not warded(enemy, "burn"):
					# Eruption: the whole blast is left burning.
					enemy.burn = maxf(enemy.burn, Data.FUSION_ONLY.burn)
					enemy.burn_dps = maxf(enemy.burn_dps, stats.first.burn_dps)
					enemy.burn_source = tower
					react_on(enemy)
				elif setup == "lightning" and not warded(enemy, "stun"):
					# Thunderquake: the strike holds them still for the blow.
					enemy.stun = maxf(enemy.stun, Data.FUSION_ONLY.stun)
					react_on(enemy)
			if not caught.is_empty():
				if setup == "fire":
					feedback.emit("eruption", tower.aim, {"radius": stats.second.blast_radius})
				elif setup == "lightning":
					feedback.emit("thunderquake", tower.aim, {"radius": stats.second.blast_radius})
				_shockwave(tower, stats.second)
				if setup == "air":
					# Sandstorm: whatever the blast hit is thrown back, after
					# the blow so nothing is pushed out from under it.
					for enemy in caught:
						if enemy.alive and not warded(enemy, "push"):
							var before = pos(enemy)
							enemy.distance = maxf(0.0, enemy.distance - stats.first.push * (1.0 - enemy.push_resist))
							enemy.push_recovery = 0.9
							react_on(enemy)
							feedback.emit("gust", before, {"to": pos(enemy)})
					feedback.emit("sandstorm", tower.aim, {"radius": stats.second.blast_radius})
				fired = true
	else:
		var target = find_target(pads[tower.pad].pos, stats.range, [],
			"" if piercing else spec.order[0], tower.get("target", "first"), spec.order[1])
		if not target.is_empty():
			var center: Vector2 = pos(target)
			_attack(tower, target, stats.first, spec.order[0])
			if tower.fusion == "blizzard":
				# Blizzard: the cold rides the gust onto everything near.
				for enemy in enemies:
					if enemy.alive and center.distance_to(pos(enemy)) <= stats.second.gust_radius \
							and not warded(enemy, "slow"):
						enemy.slow = minf(enemy.slow, stats.first.slow) if enemy.slow_time > 0.0 else stats.first.slow
						enemy.slow_time = maxf(enemy.slow_time, Data.FUSION_ONLY.slow)
						react_on(enemy)
				feedback.emit("blizzard", center, {"radius": stats.second.gust_radius})
				_attack(tower, target, stats.second, spec.order[1])
			elif target.alive:
				_attack(tower, target, stats.second, spec.order[1])
			fired = true
	current_tower = previous
	piercing = false
	return fired


func upgrade_cost(pad: int) -> int:
	var tower = tower_at(pad)
	# A fused tower has one upgrade left: ascending.
	if not tower.is_empty() and tower.has("fusion"):
		return -1 if tower.get("ascended", false) else int(Data.FUSION.ascend_cost)
	if tower.is_empty() or tower.level >= 3:
		return -1
	return Data.TOWERS[tower.element].upgrades[tower.level - 1]


func upgrade(pad: int) -> bool:
	var cost = upgrade_cost(pad)
	if not can_act() or cost < 0 or gold < cost:
		return false
	var tower = tower_at(pad)
	gold -= cost
	tower.spent += cost
	if tower.has("fusion"):
		tower.ascended = true
	else:
		tower.level += 1
	feedback.emit("upgrade", pads[pad].pos, {"element": tower.element})
	changed.emit()
	return true


func sell_value(pad: int) -> int:
	var tower = tower_at(pad)
	return 0 if tower.is_empty() else int(tower.spent * Data.SELL_REFUND)


func sell(pad: int) -> bool:
	if not can_act() or tower_at(pad).is_empty():
		return false
	gold += sell_value(pad)
	towers.erase(tower_at(pad))
	feedback.emit("sell", pads[pad].pos, {})
	changed.emit()
	return true


func start_wave() -> bool:
	if state != "build" or paused or towers.is_empty() or (not unlimited and wave >= wave_limit):
		return false
	wave += 1
	state = "wave"
	spawned = 0
	pending.clear()
	for group in wave_data(wave).groups:
		# A fourth value names the road; without one, enemies take turns.
		var lane: int = int(group[3]) if group.size() > 3 else -1
		for i in range(group[1]):
			var road: int = lane if lane >= 0 else i % lanes.size()
			pending.append({"kind": group[0], "spacing": float(group[2]), "lane": mini(road, lanes.size() - 1)})
	wave_total = pending.size()
	spawn_clock = 0.4
	feedback.emit("wave", map.path[0], {"wave": wave})
	changed.emit()
	return true


func spawn_enemy(kind: String, lane: int = 0) -> Dictionary:
	var base = Data.ENEMIES[kind]
	# Health COMPOUNDS. It used to be linear, which it could never win: a
	# player's damage is the running total of every coin they have earned, so
	# it grows with the integral of their income while linear health grows in a
	# straight line. The gap only ever widened, and a run that could kill wave
	# one comfortably could kill wave thirty comfortably. An exponent is the
	# only shape that eventually outruns a bank balance.
	var growth: float = map.get("hp_growth", 0.13)
	var multiplier = pow(1.0 + growth, maxf(0.0, wave - 1)) * map.get("hp_scale", 1.0)
	var extra = maxi(0, wave - map.waves.size()) if unlimited else 0
	# Endless sits on top of an already exponential curve, so its own step is
	# gentler than it was when the base was flat.
	multiplier *= 1.0 + extra * 0.08
	var enemy = {
		"id": next_id,
		"kind": kind,
		"lane": lane,
		"distance": 0.0,
		"hp": base.hp * multiplier,
		"max_hp": base.hp * multiplier,
		# Enemies quicken as the campaign goes on, which shrinks the window every
		# tower gets on the route. It squeezes the damage a defense can actually
		# land, not just the damage it owns on paper.
		"speed": base.speed * (1.0 + minf(Data.SPEED_RAMP_CAP, maxf(0.0, wave - 1) * Data.SPEED_RAMP))
			* (1.0 + minf(0.6, extra * 0.012)),
		"reward": int(base.reward * map.get("gold_scale", 1.0)
			* (1.0 + mini(extra, 100) * 0.025)),
		"leak": base.leak,
		"burn": 0.0,
		"burn_dps": 0.0,
		"slow_time": 0.0,
		"slow": 1.0,
		"stun": 0.0,
		"soak": 0.0,
		"frozen": 0.0,
		"brittle": 0.0,
		"shielded": kind in map.get("shielded", []),
		"shield_break": 0.0,
		"mire": 0.0,
		"charged": 0.0,
		"flash": 0.0,
		"armor": base.get("armor", 0.0),
		"immune": base.get("immune", []),
		"weak": base.get("weak", {}),
		"regen": base.get("regen", 0.0),
		"push_resist": (1.0 if "push" in base.get("immune", [])
			else base.get("push_resist", 0.7 if kind == "boss" else (0.45 if kind == "tank" else 0.0))),
		"push_recovery": 0.0,
		"alive": true
	}
	next_id += 1
	enemies.append(enemy)
	return enemy


## An enemy warded against an element takes nothing at all from it: no chip
## damage, no brute-forcing it with more of the same tower. "element" is empty
## for untyped damage — burn ticks carry "fire", the Heartstone carries nothing
## and so always lands.
func warded(enemy: Dictionary, key: String) -> bool:
	return key in enemy.get("immune", [])


## The tower whose shot is resolving right now. Every hit and kill in that
## moment is credited to it: splashes, chains and reactions included. A burn
## remembers the tower that lit it, so its ticks credit that tower too. Empty
## for damage no tower dealt, such as the Heartstone's Last Stand.
var current_tower: Dictionary = {}
## Set while an ascended fused tower is attacking: its hits ignore elemental
## immunities, which is the whole of what ascending buys.
var piercing = false


func damage(
	enemy: Dictionary, amount: float, bypass_armor: bool = false, element: String = ""
) -> void:
	if not enemy.alive:
		return
	if not element.is_empty() and warded(enemy, element) and not piercing:
		feedback.emit("warded", pos(enemy), {"element": element})
		return
	var protection = 0.0 if bypass_armor else float(enemy.get("armor", 0.0))
	var vulnerability: float = float(enemy.get("weak", {}).get(element, 1.0))
	if enemy.get("brittle", 0.0) > 0.0:
		vulnerability *= Data.REACTIONS.thermal_shock.brittle
	# A standing shield turns every typed hit into a scratch.
	if shield_up(enemy) and not element.is_empty():
		vulnerability *= Data.SHIELD.take
	var before: float = enemy.hp
	enemy.hp = maxf(0.0, enemy.hp - maxf(0.0, amount) * vulnerability * (1.0 - protection))
	enemy.flash = 0.1
	if not current_tower.is_empty():
		current_tower["dealt"] = current_tower.get("dealt", 0.0) + (before - enemy.hp)
	if enemy.hp <= 0.0:
		enemy.alive = false
		kills += 1
		if not current_tower.is_empty():
			current_tower["kills"] = current_tower.get("kills", 0) + 1
		gold += enemy.reward
		score += enemy.reward * 10
		feedback.emit("kill", pos(enemy), {"gold": enemy.reward, "kind": enemy.kind})
		changed.emit()


func tick(delta: float) -> void:
	if state != "wave" or paused or delta <= 0.0:
		return
	elapsed += delta
	spawn_clock -= delta
	while spawn_clock <= 0.0 and not pending.is_empty():
		var next = pending.pop_front()
		spawn_enemy(next.kind, next.get("lane", 0))
		spawned += 1
		spawn_clock += next.spacing

	for enemy in enemies:
		if not enemy.alive:
			continue
		enemy.flash = maxf(0.0, enemy.flash - delta)
		enemy.push_recovery = maxf(0.0, enemy.push_recovery - delta)
		if enemy.regen > 0.0 and enemy.burn <= 0.0:
			enemy.hp = minf(enemy.max_hp, enemy.hp + enemy.max_hp * enemy.regen * delta)
		enemy.soak = maxf(0.0, enemy.soak - delta)
		enemy.brittle = maxf(0.0, enemy.brittle - delta)
		enemy.shield_break = maxf(0.0, enemy.get("shield_break", 0.0) - delta)
		enemy.charged = maxf(0.0, enemy.charged - delta)
		if enemy.burn > 0.0:
			current_tower = enemy.get("burn_source", {})
			damage(enemy, enemy.burn_dps * minf(delta, enemy.burn), false, "fire")
			current_tower = {}
			enemy.burn = maxf(0.0, enemy.burn - delta)
			if enemy.burn <= 0.0:
				enemy.burn_dps = 0.0
		if not enemy.alive:
			continue
		var hold = maxf(enemy.stun, enemy.frozen)
		var movement = delta
		if hold > 0.0:
			movement = maxf(0.0, delta - hold)
		enemy.stun = maxf(0.0, enemy.stun - delta)
		enemy.frozen = maxf(0.0, enemy.frozen - delta)
		var slow = enemy.slow if enemy.slow_time > 0.0 else 1.0
		enemy.slow_time = maxf(0.0, enemy.slow_time - delta)
		if enemy.slow_time <= 0.0:
			enemy.slow = 1.0
		var mud = Data.REACTIONS.mire.speed if enemy.mire > 0.0 else 1.0
		enemy.mire = maxf(0.0, enemy.mire - delta)
		enemy.distance += movement * enemy.speed * slow * mud
		# Trigger a leak slightly before the absolute path end so damage is
		# applied when the enemy physically reaches the heartstone area.
		var road_length: float = lane_length(enemy.get("lane", 0))
		if enemy.distance >= road_length - LEAK_TRIGGER_DISTANCE:
			enemy.alive = false
			health = maxi(0, health - enemy.leak)
			var leak_point = at(maxf(0.0, road_length - LEAK_TRIGGER_DISTANCE), enemy.get("lane", 0))
			feedback.emit("leak", leak_point, {"damage": enemy.leak})
			changed.emit()
			if health <= 0:
				state = "lost"
				feedback.emit("lost", leak_point, {})
				changed.emit()
				return

	tick_supports(delta)
	for tower in towers:
		tower.cooldown = maxf(0.0, tower.cooldown - delta)
		if tower.cooldown > 0.0:
			continue
		if tower.has("fusion"):
			if _fused_fire(tower):
				tower.cooldown = fusion_stats(tower).interval
			continue
		var stats = tower_stats(tower)
		if tower.element == "earth":
			if tower.aim != null and shockwave(tower, stats):
				tower.cooldown = stats.interval
			continue
		var origin = pads[tower.pad].pos
		var target = find_target(origin, stats.range, [], tower.element, tower.get("target", "first"))
		if target.is_empty():
			continue
		attack(tower, target, stats)
		tower.cooldown = stats.interval

	heart_strike(delta)
	enemies = enemies.filter(func(enemy): return enemy.alive)
	if pending.is_empty() and enemies.is_empty():
		var bonus = Data.WAVE_PAYOUT.base + wave * Data.WAVE_PAYOUT.per_wave
		gold += bonus
		score += health * 25
		state = "won" if not unlimited and wave >= wave_limit else "build"
		feedback.emit(
			state if state == "won" else "clear", Vector2(568, 457), {"bonus": bonus}
		)
		changed.emit()


func find_target(
	origin: Vector2, radius: float, excluded: Array = [], element: String = "", mode: String = "first",
	also: String = ""
) -> Dictionary:
	var target: Dictionary = {}
	for enemy in enemies:
		if not enemy.alive or enemy.id in excluded:
			continue
		# A tower skips what it cannot hurt rather than emptying its shots
		# into a ward; the enemy walking through untouched is the lesson.
		# A fused tower passes its second element as "also", and only skips
		# an enemy that shrugs off both.
		if not element.is_empty() and warded(enemy, element) and (also.is_empty() or warded(enemy, also)):
			continue
		if origin.distance_squared_to(pos(enemy)) > radius * radius:
			continue
		if target.is_empty() or _ranks_above(enemy, target, mode):
			target = enemy
	return target


## Whether "a" should be shot before "b" under a targeting mode. Ties on health
## fall back to whoever is further along, so a tie never lets one slip past.
func _ranks_above(a: Dictionary, b: Dictionary, mode: String) -> bool:
	match mode:
		"last":
			return remaining(a) > remaining(b)
		"strongest":
			if not is_equal_approx(a.max_hp, b.max_hp):
				return a.max_hp > b.max_hp
		"weakest":
			if not is_equal_approx(a.max_hp, b.max_hp):
				return a.max_hp < b.max_hp
	return remaining(a) < remaining(b)


## Steps a tower to its next targeting mode. Earth aims by hand instead.
func cycle_target(pad: int) -> bool:
	var tower = tower_at(pad)
	if not can_act() or tower.is_empty() or tower.element == "earth":
		return false
	var modes: Array = Data.TARGET_MODES
	tower.target = modes[(modes.find(tower.get("target", "first")) + 1) % modes.size()]
	changed.emit()
	return true


## Aimed towers keep their chosen point between shots and never auto-retarget.
func shockwave(tower: Dictionary, stats: Dictionary) -> bool:
	if tower.aim == null:
		return false
	var previous: Dictionary = current_tower
	current_tower = tower
	var hit: bool = _shockwave(tower, stats)
	current_tower = previous
	return hit


func _shockwave(tower: Dictionary, stats: Dictionary) -> bool:
	var point: Vector2 = tower.aim
	var hit = false
	for enemy in enemies:
		if enemy.alive and point.distance_to(pos(enemy)) <= stats.blast_radius:
			hit = true
			var blow: float = stats.damage
			if not warded(enemy, "earth"):
				if enemy.frozen > 0.0:
					# Shatter: the ice breaks, and takes the blow twice over.
					enemy.frozen = 0.0
					react_on(enemy)
					blow *= Data.REACTIONS.shatter.damage
					feedback.emit("shatter", pos(enemy), {})
				elif enemy.soak > 0.0:
					# Mire: wet ground churns to mud around the enemy's feet.
					enemy.soak = 0.0
					react_on(enemy)
					enemy.mire = Data.REACTIONS.mire.time
					feedback.emit("mire", pos(enemy), {})
			damage(enemy, blow, true, "earth")
	if hit:
		feedback.emit("shockwave", point, {"radius": stats.blast_radius})
	return hit


func shield_up(enemy: Dictionary) -> bool:
	return enemy.get("shielded", false) and enemy.get("shield_break", 0.0) <= 0.0


## Every reaction calls this on the enemy it lands on: a shielded enemy loses
## its shield for a few seconds. Called before the reaction's own damage, so
## the combo that breaks the shield also gets to hit the enemy behind it.
func react_on(enemy: Dictionary) -> void:
	if not enemy.get("shielded", false) or not enemy.alive:
		return
	if enemy.get("shield_break", 0.0) <= 0.0:
		feedback.emit("shield_break", pos(enemy), {})
	enemy.shield_break = Data.SHIELD.time


## Chilled means slowed by Ice or frozen solid. Both set up Thermal Shock and
## Superconduct, and both are refused by the same ward.
func chilled(enemy: Dictionary) -> bool:
	return enemy.slow_time > 0.0 or enemy.frozen > 0.0


## Damage spilling from a reaction onto everything near its target. Typed, so
## a ward still refuses it: a Husk beside an Overload takes nothing.
func splash(center: Vector2, radius: float, amount: float, element: String, skip: int) -> void:
	for enemy in enemies:
		if enemy.alive and enemy.id != skip and center.distance_to(pos(enemy)) <= radius:
			damage(enemy, amount, false, element)


## Thermal Shock spends both statuses — the chill and the burn — and leaves the
## target brittle, taking more damage from everything for a few seconds.
func _thermal_shock(target: Dictionary) -> void:
	target.slow_time = 0.0
	target.slow = 1.0
	target.frozen = 0.0
	target.brittle = Data.REACTIONS.thermal_shock.time
	react_on(target)
	feedback.emit("shock", pos(target), {})


## Wildfire and Spray: a gust carries whatever it passes through. Fire moves
## first and only onto dry enemies, since wet things do not catch; then the
## soak spreads to everything the gust touched.
func _spread(caught: Array, center: Vector2) -> void:
	var flame := 0.0
	var lit_by: Dictionary = {}
	var water := 0.0
	for enemy in caught:
		if enemy.alive:
			if enemy.burn > 0.0 and enemy.burn_dps > flame:
				flame = enemy.burn_dps
				lit_by = enemy.get("burn_source", {})
			water = maxf(water, enemy.soak)
	if flame > 0.0:
		var lit := false
		for enemy in caught:
			if enemy.alive and enemy.burn <= 0.0 and enemy.soak <= 0.0 and not warded(enemy, "burn"):
				enemy.burn = Data.REACTIONS.wildfire.time
				enemy.burn_dps = flame * Data.REACTIONS.wildfire.share
				# Spread fire still belongs to the tower that lit it.
				enemy.burn_source = lit_by
				react_on(enemy)
				lit = true
		if lit:
			feedback.emit("wildfire", center, {})
	if water > 0.0:
		var wet := false
		for enemy in caught:
			if enemy.alive and enemy.soak < water and not warded(enemy, "soak"):
				enemy.soak = water
				react_on(enemy)
				wet = true
		if wet:
			feedback.emit("spray", center, {})


func attack(tower: Dictionary, target: Dictionary, stats: Dictionary) -> void:
	var previous: Dictionary = current_tower
	current_tower = tower
	_attack(tower, target, stats)
	current_tower = previous


func _attack(tower: Dictionary, target: Dictionary, stats: Dictionary, as_element: String = "") -> void:
	# A fused tower attacks twice, once as each of its elements.
	var element: String = as_element if not as_element.is_empty() else tower.element
	var origin: Vector2 = pads[tower.pad].pos
	var positions: Array = [origin, pos(target)]
	if element == "air":
		var center = pos(target)
		var caught: Array = []
		for enemy in enemies:
			if not enemy.alive or center.distance_to(pos(enemy)) > stats.gust_radius:
				continue
			caught.append(enemy)
			damage(enemy, stats.damage, false, "air")
			if enemy.alive and enemy.push_recovery <= 0.0 and not warded(enemy, "push"):
				var before = pos(enemy)
				enemy.distance = maxf(0.0, enemy.distance - stats.push * (1.0 - enemy.push_resist))
				enemy.push_recovery = 0.9
				# Static: whatever the wind moved carries a charge for Lightning.
				enemy.charged = Data.REACTIONS.charge.time
				feedback.emit("gust", before, {"to": pos(enemy)})
		_spread(caught, center)
	elif element == "lightning":
		var hit: Array = []
		var current = target
		var power = stats.damage
		var jumps: int = int(stats.chains)
		var ceiling: int = jumps + int(Data.REACTIONS.charge.max_extra)
		var step := 0
		while step < jumps:
			step += 1
			hit.append(current.id)
			if not warded(current, "stun"):
				current.stun = maxf(current.stun, 0.13)
			var wet: bool = current.soak > 0.0
			var cold: bool = chilled(current)
			var bolt: float = power * (stats.conduct if wet else 1.0)
			if wet or cold:
				react_on(current)
			if wet:
				feedback.emit("conduct", pos(current), {})
			# Superconduct: a frozen target takes the bolt harder.
			if current.frozen > 0.0:
				bolt *= Data.REACTIONS.superconduct.frozen
			if cold:
				feedback.emit("superconduct", pos(current), {})
			damage(current, bolt, false, "lightning")
			var here = pos(current)
			# Overload: a burning target's remaining burn goes off all at once.
			if current.burn > 0.0:
				var stored: float = current.burn_dps * current.burn
				react_on(current)
				current.burn = 0.0
				current.burn_dps = 0.0
				damage(current, stored * Data.REACTIONS.overload.burst, false, "fire")
				splash(here, Data.REACTIONS.overload.radius,
					stored * Data.REACTIONS.overload.splash, "fire", current.id)
				feedback.emit("overload", here, {"radius": Data.REACTIONS.overload.radius})
			# A warded enemy breaks the arc rather than carrying it onward.
			if warded(current, "chain"):
				break
			# Static: a charged enemy spends its charge on one more jump.
			if current.charged > 0.0 and jumps < ceiling:
				current.charged = 0.0
				react_on(current)
				jumps += 1
				feedback.emit("static", here, {})
			var next = find_target(here, stats.chain_range * (1.3 if wet else 1.0), hit, "" if piercing else "lightning")
			if next.is_empty():
				break
			positions.append(pos(next))
			# Superconduct: the arc loses no power passing through the cold.
			if not cold:
				power *= 0.82
			current = next
	elif element == "water":
		damage(target, stats.damage, false, "water")
		if target.alive and not warded(target, "soak"):
			target.soak = maxf(target.soak, stats.soak_time)
	elif element == "fire":
		var was_cold: bool = chilled(target)
		damage(target, stats.damage, false, "fire")
		if not warded(target, "burn"):
			if target.soak > 0.0:
				# Scald: the soak boils off in a burst onto everything nearby.
				# It fires even if the hit was the killing blow.
				target.soak = 0.0
				react_on(target)
				var here = pos(target)
				splash(here, Data.REACTIONS.scald.radius,
					stats.damage * Data.REACTIONS.scald.splash, "fire", target.id)
				feedback.emit("scald", here, {"radius": Data.REACTIONS.scald.radius})
			elif was_cold and target.alive:
				# Thermal Shock: heat on a chilled body. No burn; it turns brittle.
				_thermal_shock(target)
			elif target.alive:
				target.burn = 3.0
				target.burn_dps = maxf(target.burn_dps, stats.burn_dps)
				target.burn_source = tower
	elif element == "ice":
		var was_burning: bool = target.burn > 0.0
		damage(target, stats.damage, false, "ice")
		if target.alive and not warded(target, "slow"):
			if target.soak > 0.0 and not warded(target, "freeze"):
				# A soaked enemy freezes solid rather than merely slowing.
				target.soak = 0.0
				react_on(target)
				target.frozen = maxf(target.frozen, stats.freeze_time)
				feedback.emit("freeze", pos(target), {})
			elif was_burning:
				# Thermal Shock: cold on a burning body. The fire goes out and
				# the target turns brittle instead of merely slowing.
				target.burn = 0.0
				target.burn_dps = 0.0
				_thermal_shock(target)
			else:
				target.slow = minf(target.slow, stats.slow) if target.slow_time > 0.0 else stats.slow
				target.slow_time = maxf(target.slow_time, 2.0)
	feedback.emit("attack", origin, {"element": element, "points": positions})
