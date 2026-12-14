extends Node2D
## A single reusable view for the board. Geometry is drawn in game coordinates.
## Input uses these same coordinates after Godot's viewport stretching.
## All geometry comes from the model's current map, so one view serves every map.

const Data = preload("res://scripts/game_data.gd")
const BOARD = Rect2(20, 105, 1096, 704)
var model
var selected_pad = -1
var selected_element = ""
var hover_pad = -1
var health_bars = true
var effects: Array = []
var clock = 0.0
var decoration: Array = []
var map: Dictionary = {}
var pads: Array = []
var water_body: Array = []
var water_inner: Array = []
## Dry islands on a sea map, and the causeway decks found over open water.
var island_body: Array = []
var causeway_spans: Array = []
var island_shallows: Array = []
var island_beaches: Array = []
var font = ThemeDB.fallback_font
var selected_heart = false
var aiming_earth = false
var selected_support_kind = ""
var selected_support_id = -1
## Set only on the briefing panel's own small copy of this view. It then draws
## one enemy of this kind and nothing else, using exactly the art that walks
## the road, so the portrait can never drift from the real thing.
var portrait_kind: String = ""
## The same, for a tower: the unlock popup and the field guide draw one level-1
## tower of this element with the board's own tower art.
var portrait_tower: String = ""
## And for a special (snare, beacon, quake rune) in its unlock popup.
var portrait_support: String = ""
## And for a fused tower, by its fusion key, in the popup and the field guide.
var portrait_fusion: String = ""
## While the player is choosing a fusion partner: the tower that started it
## and the towers it can merge with, which glow.
var fusing_pad = -1
var fuse_candidates: Array = []


## Called whenever the model switches map. Rebuilds the scenery for that layout.
func configure() -> void:
	if model == null:
		return
	map = model.map
	pads = model.pads
	# One merged outline for the whole body of water, plus an inset copy used
	# for the shallows band and for keeping ripples away from the shore.
	water_body = Data.water_body(map)
	water_inner = []
	for poly in water_body:
		for inset in Geometry2D.offset_polygon(poly, -16.0):
			water_inner.append(inset)
	island_body = Data.islands(map)
	causeway_spans = Data.causeways(map)
	# The shallows halo and the beach around each island, trimmed to the board
	# and worked out once rather than every frame.
	island_shallows = []
	island_beaches = []
	var edge := PackedVector2Array([BOARD.position, Vector2(BOARD.end.x, BOARD.position.y),
		BOARD.end, Vector2(BOARD.position.x, BOARD.end.y)])
	for poly in island_body:
		for ring in Geometry2D.offset_polygon(poly, 16.0):
			island_shallows.append_array(Geometry2D.intersect_polygons(ring, edge))
		for ring in Geometry2D.offset_polygon(poly, 5.0):
			island_beaches.append_array(Geometry2D.intersect_polygons(ring, edge))
	effects.clear()
	_generate_decoration()


func _in_water(p: Vector2, margin: float = 0.0) -> bool:
	# On a sea map only the islands are dry, and their shore counts as wet so
	# nothing grows right at the waterline.
	if not island_body.is_empty():
		for poly in island_body:
			if Geometry2D.is_point_in_polygon(p, poly):
				for i in range(poly.size()):
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])) < margin:
						return true
				return false
		return true
	for poly in water_body:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
		if margin > 0.0:
			for i in range(poly.size()):
				var a: Vector2 = poly[i]
				var b: Vector2 = poly[(i + 1) % poly.size()]
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < margin:
					return true
	return false


func _generate_decoration() -> void:
	decoration.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = 23152026
	for _i in range(250):
		var p = Vector2(rng.randf_range(32, 1100), rng.randf_range(117, 795))
		if _distance_from_path(p) < 62.0:
			continue
		if _in_water(p, 26.0):
			continue
		var near_pad = false
		for pad in pads:
			if pad.pos.distance_to(p) < 59:
				near_pad = true
		if not near_pad:
			decoration.append(
				{"p": p, "size": rng.randf_range(10, 26), "type": rng.randi_range(0, 4)}
			)


func _distance_from_path(p: Vector2) -> float:
	var nearest = INF
	for path in Data.lanes(map):
		for i in range(path.size() - 1):
			nearest = minf(
				nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1]))
			)
	if map.get("plaza", false) and p.distance_to(map.path[-1]) < 150.0:
		return 0.0
	return nearest


func add_effect(kind: String, at: Vector2, info: Dictionary) -> void:
	var duration = 0.28 if kind == "attack" else 1.05
	if kind in ["steam", "freeze", "gust", "shockwave", "warded", "shield_break"] or kind in ["shock", "overload", "scald", "shatter", "mire", "spray", "wildfire", "eruption", "blizzard", "sandstorm", "thunderquake"]:
		duration = 0.55
	effects.append({"kind": kind, "p": at, "info": info, "time": duration, "duration": duration})


func _process(delta: float) -> void:
	if not portrait_kind.is_empty() or not portrait_tower.is_empty() or not portrait_support.is_empty() or not portrait_fusion.is_empty():
		clock += delta
		queue_redraw()
		return
	if model != null and not model.paused:
		clock += delta
		for effect in effects:
			effect.time -= delta
		effects = effects.filter(func(effect): return effect.time > 0.0)
	queue_redraw()


func pad_near(p: Vector2) -> int:
	for tower in model.towers:
		var pos: Vector2 = pads[tower.pad].pos
		if p.distance_to(pos) < 33 or p.distance_to(pos + Vector2(0, -28)) < 30:
			return tower.pad
	return -1


func support_near(p: Vector2) -> int:
	for support in model.supports:
		if p.distance_to(support.pos) < 23:
			return support.id
	return -1


func _poly(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)


func _regular(
	center: Vector2, radius: float, sides: int, color: Color, rotation_angle: float = 0.0
) -> void:
	var points = PackedVector2Array()
	for i in range(sides):
		points.append(center + Vector2.from_angle(rotation_angle + TAU * i / sides) * radius)
	draw_colored_polygon(points, color)


func _draw() -> void:
	if not portrait_fusion.is_empty():
		draw_fused_tower(Vector2(0, 28), portrait_fusion, false)
		return
	if not portrait_support.is_empty():
		# A quake rune is shown mid-shake so the portrait reads as alive.
		var lift = Vector2(0, 12) if portrait_support == "beacon" else Vector2.ZERO
		_draw_support(lift, portrait_support, 1.0, "", 1, 1.0 if portrait_support == "quake" else 0.0)
		return
	if not portrait_tower.is_empty():
		# The tower art rises about 60px above its base, so the base sits low
		# and the whole silhouette is centred on the portrait's origin.
		draw_tower(Vector2(0, 25), portrait_tower, 1)
		return
	if not portrait_kind.is_empty():
		_draw_enemy(_portrait_sample(), Vector2.ZERO, Vector2.RIGHT)
		return
	if model == null or map.is_empty():
		return
	draw_rect(BOARD, map.ground)
	draw_rect(Rect2(22, 107, 1092, 700), Color("203b30"), false, 1)
	_draw_water()
	# Irregular foliage patches keep the path, build sites and units visually dominant.
	for item in decoration:
		var p: Vector2 = item.p
		var s: float = item.size
		var covered = false
		for tower in model.towers:
			if p.distance_to(pads[tower.pad].pos) < 46:
				covered = true
				break
		if covered:
			continue
		var decor: String = map.get("decor", "forest")
		if decor == "split":
			# Twin Gates: forest on the west side, ash and stone on the east.
			decor = "forest" if p.x < map.path[-1].x else "ash"
		if decor in ["rocks", "rubble", "ash"]:
			var tones: Array = {
				"rocks": [Color("1d222e"), Color("49515d"), Color("7f8990")],
				"rubble": [Color("1c1a16"), Color("6b604e"), Color("a39478")],
				"ash": [Color("1a1c1b"), Color("4b4a46"), Color("8a6d55")]
			}[decor]
			_regular(p + Vector2(3, 5), s * 0.9, 5, tones[0], 0.2)
			if decor == "rubble" and item.type >= 3:
				# Quarry blocks: squared stone with a chisel line.
				_poly([p + Vector2(-s * 0.7, s * 0.4), p + Vector2(-s * 0.7, -s * 0.5),
					p + Vector2(s * 0.7, -s * 0.5), p + Vector2(s * 0.7, s * 0.4)], tones[1])
				draw_line(p + Vector2(-s * 0.7, -s * 0.05), p + Vector2(s * 0.7, -s * 0.05), tones[2], 1.5)
			else:
				_poly([p + Vector2(-s, s * 0.5), p + Vector2(-s * 0.25, -s),
					p + Vector2(s * 0.7, -s * 0.4), p + Vector2(s, s * 0.5)], tones[1])
				draw_line(p + Vector2(-s * 0.25, -s), p + Vector2(s * 0.15, s * 0.25), tones[2], 1.5)
		elif item.type < 3:
			draw_circle(p + Vector2(4, 8), s, Color("14271f"))
			draw_line(p, p + Vector2(0, s * 0.9), Color("675743"), 4)
			_poly(
				[p + Vector2(0, -s * 1.2), p + Vector2(-s, s * 0.55), p + Vector2(s, s * 0.55)],
				Color("2b4b39")
			)
			_poly(
				[p + Vector2(0, -s * 1.2), p + Vector2(0, s * 0.55), p + Vector2(s, s * 0.55)],
				Color("355b42")
			)
		elif item.type == 3:
			_regular(p, s * 0.36, 5, Color("506154"), 0.4)
			_regular(p + Vector2(-2, -2), s * 0.23, 5, Color("637060"), 0.4)
		else:
			draw_line(p, p + Vector2(-4, -6), Color("45664b"), 1.2)
			draw_line(p, p + Vector2(2, -9), Color("52784d"), 1.2)
	if map.get("plaza", false):
		# A ruined stone plaza around a Heartstone in the middle of the map.
		var middle: Vector2 = map.path[-1] + Vector2(0, -8)
		draw_circle(middle, 138, Color("1b211d"))
		draw_circle(middle, 130, Color("3a3b33"))
		draw_arc(middle, 118, 0, TAU, 64, Color("4c4c42"), 3.0, true)
		for i in range(12):
			var spoke = Vector2.from_angle(i * TAU / 12 + 0.13)
			draw_line(middle + spoke * 70, middle + spoke * 128, Color("2e2f29"), 2.0, true)
	_draw_path()
	_draw_guard_range()
	_draw_base()
	# Ranges are below units and towers.
	var range_pad = selected_pad
	var range_element = ""
	var level = 1
	if selected_pad >= 0:
		var selected = model.tower_at(selected_pad)
		if not selected.is_empty():
			range_element = selected.element
			level = selected.level
	if range_pad >= 0 and not range_element.is_empty():
		var color: Color = Data.ELEMENT_COLORS[range_element]
		# Asked of the model, so a fused tower shows its own longer reach.
		var radius: float = model.tower_stats(model.tower_at(range_pad)).range
		draw_circle(pads[range_pad].pos, radius, Color(color, 0.09))
		draw_arc(pads[range_pad].pos, radius, 0, TAU, 96, Color(color, 0.65), 1.4, true)
	_draw_earth_targets()
	for i in range(pads.size()):
		_draw_pad(i)
	_draw_supports()
	_draw_placement_preview()
	_draw_fuse_candidates()
	for tower in model.towers:
		if tower.has("fusion"):
			draw_fused_tower(pads[tower.pad].pos, tower.fusion, tower.get("ascended", false))
		else:
			draw_tower(pads[tower.pad].pos, tower.element, tower.level)
	for enemy in model.enemies:
		if enemy.alive:
			_draw_enemy(enemy)
	for effect in effects:
		_draw_effect(effect)
	# Draw a visible marker when the heartstone is selected.
	if selected_heart and map.path.size() > 0:
		var base_p: Vector2 = map.path[-1] + Vector2(-12, -16)
		var alpha = 0.6 + 0.4 * sin(clock * 3.0)
		# Core position matches the gem origin in _draw_base (includes bobbing)
		var core_p: Vector2 = base_p + Vector2(0, -56 + sin(clock * 1.7) * 5.0)
		# Softer, thinner selection halo: layered arcs for a gentle glow
		var base = Color("65ffd6")
		# wide, very faint outer halo
		draw_arc(core_p, 74, 0, TAU, 64, Color(base.r, base.g, base.b, 0.06), 6.0, true)
		# mid halo
		draw_arc(core_p, 66, 0, TAU, 64, Color(base.r, base.g, base.b, 0.04), 4.0, true)
		# main bright ring
		var alpha_main = clamp(alpha, 0.15, 1.0)
		draw_arc(core_p, 52, 0, TAU, 64, Color(base.r, base.g, base.b, alpha_main), 2.0, true)
		# inner subtle ring
		draw_arc(core_p, 40, 0, TAU, 64, Color(base.r, base.g, base.b, alpha_main * 0.6), 1.2, true)
	# Small drifting motes carry movement during the planning phase.
	for i in range(14):
		var p = Vector2(
			90 + fmod(i * 191 + clock * 6, 970), 150 + fmod(i * 83 + sin(clock * 0.4 + i) * 13, 600)
		)
		draw_circle(p, 1.4, Color(0.73, 0.86, 0.52, 0.18 + 0.1 * sin(clock + i)))


func _draw_placement_preview() -> void:
	if not model.can_act():
		return
	var point = get_local_mouse_position()
	if not BOARD.has_point(point):
		return
	if not selected_element.is_empty() and hover_pad < 0:
		var valid: bool = model.placement_error(point, selected_element).is_empty() and model.gold >= Data.TOWERS[selected_element].cost
		var radius: float = Data.stats(selected_element, 1).range
		if valid:
			var color: Color = Data.ELEMENT_COLORS[selected_element]
			draw_circle(point, radius, Color(color, 0.07))
			draw_arc(point, radius, 0, TAU, 64, Color(color, 0.6), 1.5, true)
			draw_tower(point, selected_element, 1, 0.5)
			draw_arc(point, 29, 0, TAU, 36, color, 2, true)
		else:
			draw_tower(point, selected_element, 1, 0.3)
			_draw_blocked(point, radius, 29)
	elif not selected_support_kind.is_empty():
		var spec: Dictionary = Data.SUPPORTS[selected_support_kind]
		var valid: bool = model.support_placement_error(point, selected_support_kind).is_empty() and model.gold >= spec.cost
		if valid:
			draw_circle(point, spec.radius, Color(spec.color, 0.09))
			draw_arc(point, spec.radius, 0, TAU, 64, Color(spec.color, 0.7), 1.5, true)
			_draw_support(point, selected_support_kind, 0.6)
		else:
			_draw_support(point, selected_support_kind, 0.3)
			_draw_blocked(point, spec.radius, 24)


## The preview for a spot that cannot be built on: a pulsing, deep red ring
## with a dashed range and a cross over the footprint, so it cannot be
## mistaken for the fire tower's own orange-red.
func _draw_blocked(point: Vector2, radius: float, footprint: float) -> void:
	var pulse = 0.75 + 0.25 * sin(clock * 9.0)
	var red = Color("ff2638")
	draw_circle(point, radius, Color(red, 0.13 * pulse))
	var dashes = 40
	for i in range(dashes):
		var start = TAU * i / dashes
		draw_arc(point, radius, start, start + TAU / dashes * 0.55, 6, Color(red, 0.95 * pulse), 3.0, true)
	# The cross over the footprint: smaller and softer than the ring, so it
	# marks the spot without hiding the tower preview under it.
	var mark = footprint * 0.65
	var fade = 0.55 * pulse
	draw_circle(point, mark, Color(0.25, 0.0, 0.02, 0.25))
	draw_arc(point, mark, 0, TAU, 32, Color(0.08, 0.0, 0.0, 0.45), 4.0, true)
	draw_arc(point, mark, 0, TAU, 32, Color(red, fade), 2.2, true)
	var arm = mark * 0.6
	for d in [Vector2(arm, arm), Vector2(arm, -arm)]:
		draw_line(point - d, point + d, Color(0.08, 0.0, 0.0, 0.45), 4.5, true)
		draw_line(point - d, point + d, Color(red, fade), 2.2, true)


func _draw_supports() -> void:
	for support in model.supports:
		var spec: Dictionary = Data.SUPPORTS[support.kind]
		# A raised beacon reaches further, so the ring and the marks below it
		# have to ask the model rather than read the flat radius from the spec.
		var reach: float = model.beacon_radius(support)
		if support.id == selected_support_id:
			draw_circle(support.pos, reach, Color(spec.color, 0.09))
			draw_arc(support.pos, reach, 0, TAU, 64, Color(spec.color, 0.7), 1.5, true)
		_draw_support(support.pos, support.kind, 1.0, support.get("path", ""), support.get("level", 1),
			support.get("active", 0.0))
		if support.kind == "snare":
			for i in range(support.charges):
				draw_circle(support.pos + Vector2((i - 1) * 7, 20), 2.5, spec.color)
		elif support.kind == "beacon":
			var path: String = support.get("path", "")
			var mark: Color = Data.ELEMENT_COLORS[path] if not path.is_empty() else spec.color
			for tower in model.towers:
				if not path.is_empty() and tower.element != path:
					continue
				var point: Vector2 = pads[tower.pad].pos
				if point.distance_to(support.pos) <= reach:
					draw_arc(point, 26, 0, TAU, 32, Color(mark, 0.45), 1.5, true)


func _draw_support(
	point: Vector2, kind: String, opacity: float = 1.0, path: String = "", level: int = 1,
	active: float = 0.0
) -> void:
	var color = Color(Data.SUPPORTS[kind].color, opacity)
	draw_circle(point + Vector2(0, 4), 18, Color(0.03, 0.08, 0.1, opacity * 0.8))
	if kind == "quake":
		# A cracked stone slab set into the road. Once it goes off it judders
		# and its cracks glow until it crumbles.
		var shaking: bool = active > 0.0
		var at: Vector2 = point + (Vector2(sin(clock * 55.0), cos(clock * 47.0)) * 2.0 if shaking else Vector2.ZERO)
		_regular(at, 17.0, 6, Color("5d4a33", opacity), PI / 6)
		_regular(at, 13.0, 6, Color("7a6143", opacity), PI / 6)
		var glow = Color(color, opacity * (0.55 + 0.45 * sin(clock * 12.0)) if shaking else opacity)
		var width: float = 2.4 if shaking else 1.8
		draw_polyline(PackedVector2Array([at + Vector2(-11, -5), at + Vector2(-3, -1), at + Vector2(1, -8), at + Vector2(9, -3)]), glow, width, true)
		draw_polyline(PackedVector2Array([at + Vector2(-3, -1), at + Vector2(0, 6), at + Vector2(-6, 11)]), glow, width, true)
		draw_polyline(PackedVector2Array([at + Vector2(0, 6), at + Vector2(8, 9)]), glow, width, true)
		if shaking:
			draw_arc(point, 22 + sin(clock * 18.0) * 3.0, 0, TAU, 32, Color(color, opacity * 0.5), 2.0, true)
		return
	if kind == "beacon":
		# A raised beacon reads from the board the way an upgraded tower does:
		# tier II braces the mast with two struts, tier III adds the orbiting
		# rings, and the stone, the mast and the crown all grow with the tier.
		var tier := clampi(level, 1, 3)
		var mast: float = 24.0 + (tier - 1) * 5.0
		var crown: Vector2 = point + Vector2(0, -mast - 3)
		_regular(point, 17.0 + (tier - 1) * 2.0, 6, Color("655338", opacity), PI / 6)
		if tier >= 2:
			for side in [-1.0, 1.0]:
				var foot := point + Vector2(side * 13, 1)
				_poly([foot + Vector2(-3, 3), foot + Vector2(-3, -8),
					foot + Vector2(side * 3, -13), foot + Vector2(3, -8),
					foot + Vector2(3, 3)], Color("3d3527", opacity))
				draw_line(foot + Vector2(0, 2), foot + Vector2(0, -11), color, 1.8, true)
		draw_line(point, crown + Vector2(0, 4), color, 5, true)
		if not path.is_empty():
			# A pennant in the chosen element's colour, so the path a beacon
			# has taken is readable from the board rather than the panel.
			var flag: Color = Data.ELEMENT_COLORS[path]
			var top = crown + Vector2(2, 4)
			var sway = sin(clock * 2.2 + point.x * 0.05) * 2.5
			_poly(
				[
					top,
					top + Vector2(19 + sway, 4),
					top + Vector2(14 + sway, 9),
					top + Vector2(19 + sway, 14),
					top + Vector2(2, 13)
				],
				Color(flag, opacity)
			)
			draw_line(top, top + Vector2(0, 14), Color(0.16, 0.14, 0.11, opacity), 1.6)
		_v_glow(crown, 15.0 + (tier - 1) * 5.0, Color(color, opacity * 0.6))
		_regular(crown, 7.0 + (tier - 1) * 2.0, 4, color)
		if tier >= 3:
			_v_ring(crown, Vector2(15, 8), clock * 0.6, clock * 0.6 + TAU,
				Color("f3d99b", opacity * 0.9), 1.5)
			_v_ring(point + Vector2(0, 2), Vector2(27, 14), -clock * 0.4,
				-clock * 0.4 + TAU * 0.78, Color(color, opacity * 0.7), 1.6)
		draw_arc(point, 23, clock * 0.5, clock * 0.5 + PI * 1.5, 32, Color(color, opacity * 0.6), 1.5, true)
		# One stud per tier past the first, clear of the wider stone, read the
		# same way the snare shows its remaining bursts.
		for i in range(tier - 1):
			_regular(point + Vector2(i * 8 - (tier - 2) * 4, 25), 3, 4, Color("f0dfae", opacity))
	else:
		draw_arc(point, 18, 0, TAU, 32, color, 2, true)
		for i in range(6):
			var spoke = Vector2.from_angle(i * TAU / 6) * 14
			draw_line(point, point + spoke, color, 1.5, true)


func _draw_earth_targets() -> void:
	for tower in model.towers:
		if tower.element != "earth":
			continue
		var selected: bool = selected_pad == tower.pad
		var stats = Data.stats("earth", tower.level)
		if tower.aim != null:
			_draw_target(tower.aim, stats.blast_radius, Data.ELEMENT_COLORS.earth, selected)
		elif not aiming_earth or not selected:
			draw_string(font, pads[tower.pad].pos + Vector2(-24, -76), "AIM [T]",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Data.ELEMENT_COLORS.earth)
		if selected and aiming_earth:
			var point = get_local_mouse_position()
			if BOARD.has_point(point):
				var valid: bool = model.valid_earth_target(tower.pad, point)
				var color = Data.ELEMENT_COLORS.earth if valid else Color("f77e79")
				_draw_target(point, stats.blast_radius, color, true)
				draw_line(pads[tower.pad].pos, point, Color(color, 0.5), 1.0, true)


func _draw_target(point: Vector2, radius: float, color: Color, selected: bool) -> void:
	if selected:
		draw_circle(point, radius, Color(color, 0.09))
		draw_arc(point, radius, 0, TAU, 64, Color(color, 0.7), 1.7, true)
	var strength = 0.9 if selected else 0.35
	draw_arc(point, 12, 0, TAU, 32, Color(color, strength), 1.6, true)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(point + direction * 7, point + direction * 19, Color(color, strength), 1.6, true)


func _draw_water() -> void:
	if water_body.is_empty():
		return
	for poly in water_body:
		# Offset copy first, so the bank reads as ground dropping into water.
		var shadow = PackedVector2Array()
		for point in poly:
			shadow.append(point + Vector2(0, 5))
		draw_colored_polygon(shadow, Color("0d1f25"))
		draw_colored_polygon(poly, Color("2d626d"))
	# The inset body is the deep water; the band left showing is the shallows.
	for inset in water_inner:
		draw_colored_polygon(inset, Color("173f49"))
	_draw_ripples()
	if island_body.is_empty():
		for poly in water_body:
			var outline = PackedVector2Array(poly)
			outline.append(poly[0])
			draw_polyline(outline, Color("5fa8b0"), 2.0, true)
	_draw_islands()


## Islands on a sea map: a halo of shallows, a sandy beach, then the grass.
func _draw_islands() -> void:
	for part in island_shallows:
		draw_colored_polygon(part, Color("2d626d"))
	for part in island_beaches:
		draw_colored_polygon(part, Color("a8996a"))
	for poly in island_body:
		var shadow = PackedVector2Array()
		for point in poly:
			shadow.append(point + Vector2(0, 3))
		draw_colored_polygon(shadow, Color("6f6545"))
		draw_colored_polygon(poly, map.ground)


func _draw_ripples() -> void:
	# Short drifting strokes scattered inside the deep water. Sampled against
	# the inset outline so nothing is drawn across the shoreline.
	for inset in water_inner:
		var bounds = _bounds(inset)
		var rows = int(bounds.size.y / 26)
		for row in range(rows):
			var y = bounds.position.y + 13 + row * 26
			for column in range(6):
				var drift = fmod(column * 137.0 + clock * 9.0 + row * 41.0, bounds.size.x)
				var x = bounds.position.x + drift
				var here = Vector2(x, y + sin(clock * 0.9 + row * 0.7 + column) * 2.0)
				if not Geometry2D.is_point_in_polygon(here, inset):
					continue
				var width = 9.0 + 7.0 * sin(clock * 1.3 + row + column)
				var alpha = 0.13 + 0.07 * sin(clock * 1.7 + row * 0.9 + column)
				draw_line(
					here - Vector2(width, 0),
					here + Vector2(width, 0),
					Color(0.62, 0.89, 0.91, alpha),
					2.0,
					true
				)


func _bounds(poly: PackedVector2Array) -> Rect2:
	var box = Rect2(poly[0], Vector2.ZERO)
	for point in poly:
		box = box.expand(point)
	return box


func _draw_path() -> void:
	var roads: Array = Data.lanes(map)
	for lane in range(roads.size()):
		_draw_road(roads[lane], lane)
	for span in causeway_spans:
		_draw_bridge(roads[int(span[0])], float(span[1]), float(span[2]))
	_draw_gate_warnings(roads)


## Before a wave on a map with several roads, the gates it will come through
## pulse, so the player can shift their defense to meet it.
func _draw_gate_warnings(roads: Array) -> void:
	if roads.size() < 2 or model.state != "build":
		return
	var pulse = 0.5 + 0.5 * sin(clock * 4.0)
	for lane in model.wave_lanes(model.wave + 1):
		var start: Vector2 = roads[lane][0]
		var inward: Vector2 = (roads[lane][1] - start).normalized()
		var at: Vector2 = start + inward * 60.0
		draw_arc(at, 22 + pulse * 8, 0, TAU, 32, Color("f0b36a", 0.35 + 0.5 * pulse), 3.0, true)
		draw_polyline(PackedVector2Array([at - inward * 8 + inward.orthogonal() * 9, at + inward * 6,
			at - inward * 8 - inward.orthogonal() * 9]), Color("f0b36a", 0.9), 3.0, true)


func _draw_road(path: Array, lane: int) -> void:
	var route = PackedVector2Array(path)
	for spec in [[72.0, Color("12271f")], [63.0, Color("6d674e")], [53.0, Color("b6ab7d")]]:
		draw_polyline(route, spec[1], spec[0], true)
		for p in path:
			draw_circle(p, spec[0] / 2.0, spec[1])
	# (No extension here) The road is drawn up to the final path point.
	var length = Data.total_path_length(path)
	for d in range(50, int(length), 67):
		var p = Data.path_position(path, float(d))
		var tangent = (Data.path_position(path, float(d) + 1) - p).normalized()
		var normal = Vector2(-tangent.y, tangent.x)
		draw_line(p + normal * 15, p + normal * 19, Color("d3c69a"), 2)
		draw_circle(p - normal * 18, 1.5, Color("8f8864"))
	var marks = length / 6.0
	for i in range(6):
		var d = 110.0 + i * marks
		var p = Data.path_position(path, d)
		var dir = (Data.path_position(path, d + 1) - p).normalized()
		var normal = Vector2(-dir.y, dir.x)
		draw_polyline(
			PackedVector2Array([p - dir * 5 - normal * 6, p + dir * 4, p - dir * 5 + normal * 6]),
			Color("8e8967"),
			2,
			true
		)
	if lane == 0:
		for span in map.get("bridges", []):
			_draw_bridge(path, float(span[0]), float(span[1]))
	var labels: Array = map.get("entry_labels", [map.get("entry_label", "ENTRY")])
	var offsets: Array = map.get("entry_offsets", [Vector2(37, 51)])
	draw_string(
		font,
		path[0] + offsets[mini(lane, offsets.size() - 1)],
		labels[mini(lane, labels.size() - 1)],
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		13,
		Color("9aaa83")
	)


## A plank crossing over the strait. Drawn over the road surface so the route
## still reads as continuous, but obviously carried rather than laid on ground.
func _draw_bridge(path: Array, from_distance: float, to_distance: float) -> void:
	var a = Data.path_position(path, from_distance)
	var b = Data.path_position(path, to_distance)
	var direction = (b - a).normalized()
	if direction == Vector2.ZERO:
		return
	var normal = Vector2(-direction.y, direction.x)
	var half = 34.0
	var length = a.distance_to(b)
	_poly(
		[a + normal * half, b + normal * half, b - normal * half, a - normal * half],
		Color("6d5638")
	)
	var plank = 0.0
	while plank <= length:
		var at_plank = a + direction * plank
		draw_line(
			at_plank + normal * half, at_plank - normal * half, Color("503e28"), 1.8, true
		)
		plank += 11.0
	for side in [1.0, -1.0]:
		var rail = normal * (half - 3.0) * side
		draw_line(a + rail, b + rail, Color("8d7149"), 4.0, true)
		var post = 0.0
		while post <= length:
			draw_circle(a + direction * post + rail, 3.2, Color("5f4b31"))
			post += 22.0


## The footing drawn under a tower. Towers are placed freely, so this is the
## tower's own base rather than a build site the player has to aim for.
func _draw_pad(i: int) -> void:
	if model.tower_at(i).is_empty():
		return
	var p: Vector2 = pads[i].pos
	var water: bool = pads[i].terrain == "water"
	if water:
		# A stone footing standing out of the lake, with a ripple collar.
		draw_arc(p, 32 + sin(clock * 2.2 + i) * 2.0, 0, TAU, 40, Color(0.55, 0.88, 0.9, 0.35), 2)
		draw_circle(p + Vector2(0, 5), 30, Color("0d2229"))
		_regular(p, 29, 8, Color("3f5f63"), PI / 8)
		_regular(p, 24, 8, Color("5d8186"), PI / 8)
		_regular(p, 20, 8, Color("3a5c61"), PI / 8)
	else:
		draw_circle(p + Vector2(0, 5), 30, Color("142820"))
		_regular(p, 29, 8, Color("5b6b55"), PI / 8)
		_regular(p, 24, 8, Color("79866a"), PI / 8)
		_regular(p, 20, 8, Color("52654e"), PI / 8)
	if i == selected_pad or i == hover_pad:
		draw_arc(p, 33, 0, TAU, 48, Color("e1e8bd"), 1.4, true)


func _draw_guard_range() -> void:
	if model == null or not model.last_stand:
		return
	var here: Vector2 = map.path[-1]
	var pulse = 0.055 + 0.02 * sin(clock * 1.8)
	draw_circle(here, Data.LAST_STAND.range, Color(0.42, 1.0, 0.78, pulse * 0.4))
	draw_arc(here, Data.LAST_STAND.range, 0, TAU, 96, Color(0.55, 1.0, 0.82, 0.32), 1.6, true)


func _draw_base() -> void:
	# Shift the visual origin upward so the heartstone sits slightly above
	# the road terminus for a more natural placement.
	# Shift left by 12px and up by 16px for fine positioning.
	var p: Vector2 = map.path[-1] + Vector2(-12, -16)
	var c := Color("65ffd6")
	var pulse := 0.85 + sin(clock * 2.0) * 0.15
	# Move the whole artifact slightly upward so it sits naturally on the
	# road terminus; increase scale so it reads distinct from towers.
	var core := p + Vector2(0, -56 + sin(clock * 1.7) * 5.0)
	_v_glow(p, 64.0, Color(c, 0.78))
	_v_plinth(p + Vector2(0, 10), 56.0, 14.0, c)
	_v_plinth(p + Vector2(0, -10), 46.0, 12.0, c)
	_v_ring(p, Vector2(42, 20), 0, TAU, Color(c, 0.62), 2.0)
	for i in range(8):
		var a: float = TAU * i / 8.0 + clock * 0.12
		var rune := p + Vector2(cos(a) * 27, sin(a) * 13)
		draw_line(rune - Vector2(0, 2), rune + Vector2(0, 2), c, 1.5, true)
	# A light column beneath the floating crystal.
	_poly([p + Vector2(-20, -10), core + Vector2(-11, 16),
		core + Vector2(11, 16), p + Vector2(20, -10)], Color(c, 0.12 * pulse))
	_v_glow(core, 60.0, Color(c, pulse))
	_v_ring(core, Vector2(42, 18), PI, TAU, Color(c, 0.48), 2.0)
	for side in [-1.0, 1.0]:
		var shard := core + Vector2(side * 25, 17 + sin(clock * 2.3 + side) * 4)
		_v_gem(shard, Vector2(4, 10), Color("92ffe1"), side * 0.25)
	_v_gem(core, Vector2(26, 52), c)
	_v_ring(core, Vector2(42, 18), 0, PI, Color(c, 0.85), 2.6)
	for i in range(3):
		var a: float = clock * 0.65 + i * TAU / 3.0
		var orb := core + Vector2(cos(a) * 30, sin(a) * 13)
		_v_glow(orb, 5.0, c)
		draw_circle(orb, 1.8, Color("e1fff6"))
	for i in range(7):
		var life := fmod(clock * 0.28 + i * 0.143, 1.0)
		var mote := p + Vector2(sin(i * 2.4 + clock * 0.5) * 24, -12 - life * 70)
		draw_circle(mote, 1.1 + sin(life * PI), Color(c, sin(life * PI) * 0.7))
	# The textual label beneath the crystal has been removed to keep the
	# artefact clearly identifiable as the heartstone rather than a tower.


## While a fusion partner is being chosen, the towers that qualify pulse and
## are tied to the tower that started it.
func _draw_fuse_candidates() -> void:
	if fusing_pad < 0 or fusing_pad >= pads.size():
		return
	var from: Vector2 = pads[fusing_pad].pos
	var pulse = 0.5 + 0.5 * sin(clock * 5.0)
	draw_arc(from, Data.FUSION.reach, 0, TAU, 72, Color("f3d99b", 0.35), 1.2, true)
	for pad in fuse_candidates:
		if pad < 0 or pad >= pads.size():
			continue
		var to: Vector2 = pads[pad].pos
		draw_line(from, to, Color("f3d99b", 0.3 + 0.3 * pulse), 2.0, true)
		draw_arc(to, 36 + pulse * 5, 0, TAU, 40, Color("f3d99b", 0.6 + 0.4 * pulse), 3.0, true)
		draw_arc(to, 30, clock * 2.0, clock * 2.0 + PI, 24, Color("fff6d8", 0.8), 1.5, true)


## A fused tower is its own design, not two towers pushed together: a heavier
## two-tier pedestal in both elements' colours, and on top of it one structure
## built from both elements, different for each of the fifteen fusions. An
## ascended one wears a white-gold halo.
func draw_fused_tower(p: Vector2, key: String, ascended: bool, opacity: float = 1.0) -> void:
	var pair: Array = Data.FUSIONS[key].order
	var a := Color(Data.ELEMENT_COLORS[pair[0]], opacity)
	var b := Color(Data.ELEMENT_COLORS[pair[1]], opacity)
	var mix := a.lerp(b, 0.5)
	var white := Color("f0fcff", opacity)
	var steel := Color("253b4c", opacity)
	var t: float = clock + p.x * 0.017 + p.y * 0.011
	draw_set_transform(p)
	_v_glow(Vector2.ZERO, 36.0, Color(mix, opacity * 0.5))
	# The pedestal: a wide foot in the first element, a drum in the second,
	# four buttresses, and a gold collar where the structure sits.
	_v_plinth(Vector2(0, 5), 28.0, 8.0, a)
	for side in [-1.0, 1.0]:
		var foot := Vector2(side * 25, -4)
		_poly([foot + Vector2(-5, 9), foot + Vector2(-5, -9), foot + Vector2(0, -17),
			foot + Vector2(5, -9), foot + Vector2(5, 9)], steel)
		draw_line(foot + Vector2(0, 5), foot + Vector2(0, -11), a if side < 0 else b, 2.2, true)
		_regular(foot + Vector2(0, -18), 3.2, 4, a if side < 0 else b)
	_v_plinth(Vector2(0, -12), 19.0, 16.0, b)
	_v_ring(Vector2(0, 3), Vector2(33, 18), t * 0.5, t * 0.5 + PI, Color(a, opacity * 0.85), 2.0)
	_v_ring(Vector2(0, 3), Vector2(33, 18), t * 0.5 + PI, t * 0.5 + TAU, Color(b, opacity * 0.85), 2.0)
	_v_ring(Vector2(0, -12), Vector2(24, 12), 0, TAU, Color("f3d99b", opacity * 0.95), 1.8)
	draw_set_transform(p + Vector2(0, -30), 0, Vector2.ONE * 1.12)
	_v_glow(Vector2(0, -8), 26.0, Color(mix, opacity * (0.8 + sin(t * 3.0) * 0.1)))
	match key:
		"freeze":
			# Glacier Spire: a tall ice spire rising out of a pool, with water
			# winding up it and freezing into shards at the top.
			_v_plinth(Vector2(0, 10), 17.0, 5.0, a)
			_v_ring(Vector2(0, 9), Vector2(16, 6), 0, TAU, a, 2.2)
			_v_gem(Vector2(-11, -1), Vector2(5, 13), b.darkened(0.15), -0.35)
			_v_gem(Vector2(11, -1), Vector2(5, 13), b.darkened(0.15), 0.35)
			_v_gem(Vector2(0, -9), Vector2(9, 25), b)
			for i in range(3):
				var turn := t * 1.1 + i * TAU / 3.0
				var rise := 2.0 - i * 11.0
				_v_ring(Vector2(0, rise), Vector2(15 - i * 3, 5), turn, turn + PI * 1.3, Color(a, opacity * 0.9), 2.0)
				_v_drop(Vector2(cos(turn) * (15 - i * 3), rise + sin(turn) * 5), 3.0, white)
			for i in range(4):
				var around := -t * 0.5 + i * TAU / 4.0
				_v_gem(Vector2(cos(around) * 19, -24 + sin(around) * 7), Vector2(2.4, 6), white, around * 0.4)
		"conduct":
			# Storm Font: a sphere of water held over a basin, a bolt alive
			# inside it and arcs leaping down into the bowl.
			_v_plinth(Vector2(0, 10), 18.0, 6.0, a)
			_v_ring(Vector2(0, 9), Vector2(17, 6), 0, TAU, a, 2.2)
			var hover := sin(t * 2.0) * 2.0
			var orb := Vector2(0, -14 + hover)
			draw_circle(orb, 15.0, Color(a.darkened(0.35), opacity * 0.95))
			draw_circle(orb + Vector2(-2, -2), 12.0, Color(a, opacity * 0.9))
			draw_arc(orb, 15.0, 0, TAU, 32, Color(white, opacity * 0.8), 1.3, true)
			_poly([orb + Vector2(3, -12), orb + Vector2(-7, 1), orb + Vector2(-1, 0),
				orb + Vector2(-4, 12), orb + Vector2(8, -3), orb + Vector2(2, -2)], b)
			draw_polyline(PackedVector2Array([orb + Vector2(2, -8), orb + Vector2(-3, 0), orb + Vector2(3, -2),
				orb + Vector2(-1, 8)]), white, 1.3, true)
			for i in range(3):
				var foot_angle := t * 0.9 + i * TAU / 3.0
				_v_bolt(orb + Vector2(cos(foot_angle) * 11, 9), Vector2(cos(foot_angle) * 15, 9 + sin(foot_angle) * 3), b, t * 3.0 + i)
			for i in range(3):
				var fall := fmod(t * 0.8 + i / 3.0, 1.0)
				_v_drop(Vector2((i - 1) * 9, orb.y + 14 + fall * 10), 2.2 * (1.0 - fall) + 0.6, Color(white, opacity * (1.0 - fall)))
		"thermal_shock":
			# Frostfire Pyre: one flame, burning on one side and frozen solid
			# on the other, cracked down the middle and steaming.
			_v_plinth(Vector2(0, 10), 16.0, 5.0, mix)
			var lick := sin(t * 7.0) * 2.5
			_poly([Vector2(0, 9), Vector2(11, 9), Vector2(16, -1), Vector2(13, -13), Vector2(9, -5),
				Vector2(7, -16), Vector2(1 + lick, -34), Vector2(0, -20)], Color("f45138", opacity))
			_poly([Vector2(0, 8), Vector2(8, 8), Vector2(10, -3), Vector2(4, -4), Vector2(1 + lick * 0.6, -25),
				Vector2(0, -12)], b)
			_poly([Vector2(0, 8), Vector2(5, 8), Vector2(2, -12), Vector2(0, -6)], Color("fff0b5", opacity))
			_poly([Vector2(0, 9), Vector2(-11, 9), Vector2(-16, 0), Vector2(-12, -14), Vector2(-8, -6),
				Vector2(-6, -20), Vector2(-1, -33), Vector2(0, -20)], a.darkened(0.25))
			_poly([Vector2(0, 8), Vector2(-9, 8), Vector2(-11, -2), Vector2(-5, -6), Vector2(-1, -27),
				Vector2(0, -14)], a)
			_poly([Vector2(0, 6), Vector2(-5, 6), Vector2(-2, -15), Vector2(0, -9)], white)
			draw_polyline(PackedVector2Array([Vector2(0, 9), Vector2(-2, 0), Vector2(1, -9), Vector2(-1, -19),
				Vector2(0, -31)]), white, 1.6, true)
			for i in range(4):
				var puff := fmod(t * 0.4 + i * 0.25, 1.0)
				draw_arc(Vector2(sin(i * 2.7 + t) * 6, -30 - puff * 22), 2.0 + puff * 5.0, 0, TAU, 14,
					Color(white, opacity * sin(puff * PI) * 0.7), 1.2, true)
		"overload":
			# Plasma Forge: a caged ball of fire inside a coil, throwing
			# bolts out through the bars.
			_v_plinth(Vector2(0, 10), 16.0, 5.0, b)
			for side in [-1.0, 1.0]:
				draw_line(Vector2(side * 15, 10), Vector2(side * 15, -26), Color("64748e", opacity), 3.0, true)
				draw_circle(Vector2(side * 15, -27), 3.2, white)
			var breath := 1.0 + sin(t * 5.0) * 0.08
			draw_circle(Vector2(0, -9), 14.0 * breath, Color("f45138", opacity))
			draw_circle(Vector2(0, -9), 10.5 * breath, a)
			draw_circle(Vector2(0, -9), 6.0 * breath, Color("fff0b5", opacity))
			_v_ring(Vector2(0, -9), Vector2(19, 7), t * 1.6, t * 1.6 + TAU * 0.8, b, 2.2)
			_v_ring(Vector2(0, -9), Vector2(7, 19), -t * 1.3, -t * 1.3 + TAU * 0.8, b, 2.2)
			for i in range(4):
				var out := t * 0.7 + i * TAU / 4.0
				var from := Vector2(cos(out) * 12, -9 + sin(out) * 12)
				_v_bolt(from, from + Vector2(cos(out), sin(out)) * 11, Color(white, opacity * 0.9), t * 4.0 + i)
			_v_bolt(Vector2(-15, -27), Vector2(15, -27), b, t * 5.0)
		"superconduct":
			# Cryo Coil: a lightning rod wound in rings of ice, frost
			# crystals growing from its tip.
			_v_plinth(Vector2(0, 10), 15.0, 5.0, a)
			draw_line(Vector2(0, 10), Vector2(0, -30), Color("64748e", opacity), 4.0, true)
			draw_line(Vector2(0, 8), Vector2(0, -28), b, 1.6, true)
			for i in range(4):
				var ring_y := 5.0 - i * 9.0
				_v_ring(Vector2(0, ring_y), Vector2(15 - i * 2, 5), 0, TAU, Color(a.darkened(0.3), opacity), 3.2)
				var glow_at := fmod(t * 1.5 - i * 0.22, 1.0)
				_v_ring(Vector2(0, ring_y), Vector2(15 - i * 2, 5), glow_at * TAU, glow_at * TAU + PI * 0.9, white, 1.6)
			_v_gem(Vector2(0, -28), Vector2(5, 14), a)
			_v_gem(Vector2(-6, -27), Vector2(3, 9), white, -0.6)
			_v_gem(Vector2(6, -27), Vector2(3, 9), white, 0.6)
			for i in range(3):
				var hop := float(i) * 9.0
				_v_bolt(Vector2(-13 + i * 2, 5 - hop), Vector2(13 - i * 2, -4 - hop), Color(b, opacity * 0.9), t * 4.0 + i * 1.7)
		"scald":
			# Steam Geyser: a brazier burning under a cauldron of water that
			# boils over in a column of steam.
			_v_plinth(Vector2(0, 10), 15.0, 4.0, b)
			var flick := sin(t * 8.0) * 1.5
			_poly([Vector2(-9, 8), Vector2(-11, 0), Vector2(-6, -6), Vector2(-4, 0), Vector2(flick, -10),
				Vector2(4, 0), Vector2(7, -6), Vector2(11, 0), Vector2(9, 8)], Color("f45138", opacity))
			_poly([Vector2(-5, 8), Vector2(-4, 1), Vector2(flick * 0.5, -5), Vector2(4, 1), Vector2(5, 8)], b)
			_poly([Vector2(-17, -8), Vector2(17, -8), Vector2(13, 2), Vector2(-13, 2)], Color("3d4a56", opacity))
			draw_line(Vector2(-18, -9), Vector2(18, -9), Color("8a97a3", opacity), 2.5, true)
			_v_ring(Vector2(0, -10), Vector2(15, 4), 0, TAU, a, 2.4)
			for i in range(3):
				var pop := fmod(t * 1.3 + i * 0.37, 1.0)
				draw_arc(Vector2((i - 1) * 8, -11), 1.5 + pop * 2.5, 0, TAU, 10, Color(white, opacity * (1.0 - pop)), 1.2, true)
			for i in range(6):
				var climb := fmod(t * 0.5 + i / 6.0, 1.0)
				var width := 3.0 + climb * 8.0
				draw_circle(Vector2(sin(i * 2.1 + t * 1.5) * (3.0 + climb * 7.0), -14 - climb * 30),
					width, Color(white, opacity * sin(climb * PI) * 0.33))
		"shatter":
			# Glacial Hammer: a boulder sheathed in ice on a short haft,
			# rising and slamming back down.
			_v_plinth(Vector2(0, 10), 14.0, 4.0, b)
			var lift := absf(sin(t * 1.6)) * 7.0
			draw_line(Vector2(0, 10), Vector2(0, -8 - lift), Color("6a5a48", opacity), 5.0, true)
			var head := Vector2(0, -16 - lift)
			_regular(head, 17.0, 6, b.darkened(0.45), 0.0)
			_regular(head + Vector2(-2, -2), 13.0, 6, b, 0.0)
			draw_polyline(PackedVector2Array([head + Vector2(-9, -6), head + Vector2(-1, 0), head + Vector2(-4, 8)]),
				Color("5c4630", opacity), 1.6, true)
			for i in range(5):
				var edge := -PI + i * PI / 4.0
				_v_gem(head + Vector2(cos(edge) * 14, sin(edge) * 11), Vector2(3.5, 11), a, edge + PI * 0.5)
			_v_gem(head + Vector2(0, -6), Vector2(6, 17), a)
			_v_gem(head + Vector2(0, -8), Vector2(3, 10), white)
			if lift < 1.5:
				draw_arc(Vector2(0, 9), 20.0, PI, TAU, 20, Color(white, opacity * 0.7), 1.5, true)
		"mire":
			# Bog Maw: a ring of standing stones around a churning pool,
			# mud bubbling up through it.
			_v_plinth(Vector2(0, 9), 19.0, 6.0, b)
			draw_set_transform(p + Vector2(0, -30), 0, Vector2(1.12, 0.62))
			draw_circle(Vector2(0, 8), 16.0, Color(a.darkened(0.45), opacity))
			draw_arc(Vector2(0, 8), 11.0 + sin(t * 2.0) * 2.0, t, t + TAU * 0.8, 24, Color(a, opacity), 2.2, true)
			draw_arc(Vector2(0, 8), 6.0 + sin(t * 2.0 + 1.0) * 1.5, -t * 1.4, -t * 1.4 + TAU * 0.7, 18, Color(white, opacity * 0.8), 1.6, true)
			draw_set_transform(p + Vector2(0, -30), 0, Vector2.ONE * 1.12)
			for i in range(6):
				var place := i * TAU / 6.0 + 0.3
				var stone := Vector2(cos(place) * 18, 5 + sin(place) * 8)
				var tall := 15.0 + (i % 2) * 7.0
				_poly([stone + Vector2(-4, 3), stone + Vector2(-5, -tall * 0.6), stone + Vector2(0, -tall),
					stone + Vector2(5, -tall * 0.55), stone + Vector2(4, 3)], b.darkened(0.25) if sin(place) < 0 else b)
				draw_line(stone + Vector2(0, -tall + 3), stone + Vector2(-1, 1), Color("5c4630", opacity), 1.1, true)
			for i in range(4):
				var swell := fmod(t * 0.7 + i * 0.25, 1.0)
				draw_arc(Vector2(sin(i * 3.1) * 9, 4 - swell * 16), 2.0 + swell * 3.5, 0, TAU, 12,
					Color(a.lightened(0.3), opacity * sin(swell * PI)), 1.4, true)
		"wildfire":
			# Firestorm Bellows: a whirlwind that has caught fire, wide at
			# the top and throwing embers.
			_v_plinth(Vector2(0, 10), 14.0, 4.0, a)
			for i in range(5):
				var whirl := t * (2.2 + i * 0.25) + i * 1.3
				var band := Color("f45138", opacity).lerp(Color("ffdc93", opacity), i / 4.0)
				_v_ring(Vector2(sin(t * 1.3 + i) * (1.0 + i), 7 - i * 9), Vector2(6 + i * 4, 3 + i),
					whirl, whirl + TAU * 0.82, band, 2.8)
			_poly([Vector2(-5, 8), Vector2(-6, -6), Vector2(-2, -3), Vector2(sin(t * 6.0) * 2.0, -26),
				Vector2(3, -4), Vector2(6, -8), Vector2(5, 8)], a)
			_poly([Vector2(-2, 8), Vector2(0, -12), Vector2(3, 8)], Color("fff0b5", opacity))
			for i in range(6):
				var fling := fmod(t * 0.6 + i / 6.0, 1.0)
				var spin := t * 3.0 + i * 1.1
				draw_circle(Vector2(cos(spin) * (8 + fling * 16), 6 - fling * 40), 1.8 * (1.0 - fling) + 0.5,
					Color("ffdc93", opacity * sin(fling * PI)))
			_v_ring(Vector2(0, -30), Vector2(24, 6), -t * 2.0, -t * 2.0 + PI * 1.3, Color(b, opacity * 0.8), 1.6)
		"spray":
			# Monsoon Vane: a spinning vane of four blades flinging water
			# off its tips, rain falling beneath it.
			_v_plinth(Vector2(0, 10), 14.0, 4.0, a)
			draw_line(Vector2(0, 10), Vector2(0, -14), Color("64748e", opacity), 3.5, true)
			var hub := Vector2(0, -15)
			for i in range(4):
				var blade := t * 2.6 + i * TAU / 4.0
				var reach := Vector2(cos(blade) * 20, sin(blade) * 8)
				var side_step := Vector2(-sin(blade) * 5, cos(blade) * 2)
				_poly([hub, hub + reach * 0.55 + side_step, hub + reach, hub + reach * 0.55 - side_step], b)
				draw_line(hub, hub + reach, white, 1.0, true)
				_v_drop(hub + reach * 1.18 + Vector2(0, 3), 3.4, a)
			draw_circle(hub, 4.5, white)
			_v_drop(hub + Vector2(0, -8), 7.0, a)
			_v_ring(hub, Vector2(24, 9), -t * 1.5, -t * 1.5 + PI * 1.2, Color(a, opacity * 0.7), 1.6)
			for i in range(6):
				var drip := fmod(t * 1.1 + i / 6.0, 1.0)
				var column := (i - 2.5) * 6.5
				draw_line(Vector2(column, -8 + drip * 16), Vector2(column - 1.5, -3 + drip * 16),
					Color(a.lightened(0.3), opacity * (1.0 - drip)), 1.4, true)
		"static":
			# Tempest Rod: a tall conductor with a storm wound round it and
			# a ball of lightning at its tip.
			_v_plinth(Vector2(0, 10), 14.0, 4.0, b)
			draw_line(Vector2(0, 10), Vector2(0, -30), Color("64748e", opacity), 4.0, true)
			for i in range(3):
				draw_line(Vector2(-6 + i, 4 - i * 9), Vector2(6 - i, 4 - i * 9), Color("8a97a3", opacity), 2.5, true)
			for i in range(4):
				var wind := t * (1.9 + i * 0.3) + i * 1.9
				_v_ring(Vector2(0, 6 - i * 9), Vector2(17 - i * 2, 5), wind, wind + TAU * 0.7, Color(a, opacity * 0.9), 2.2)
			var tip := Vector2(0, -34)
			_v_glow(tip, 12.0, b)
			draw_circle(tip, 7.0, b)
			draw_circle(tip, 4.0, white)
			for i in range(4):
				var arc_out := t * 2.4 + i * TAU / 4.0
				_v_bolt(tip, tip + Vector2(cos(arc_out) * 15, sin(arc_out) * 10), Color(white, opacity * 0.9), t * 5.0 + i)
			_v_bolt(tip, Vector2(sin(t * 3.0) * 12, 6), Color(b, opacity * 0.8), t * 6.0)
		"magma":
			# Magma Crucible: a cracked stone cauldron brimming with lava,
			# a flame standing in it and rocks bobbing round the rim.
			_v_plinth(Vector2(0, 10), 15.0, 4.0, b)
			_poly([Vector2(-19, -8), Vector2(-14, 9), Vector2(14, 9), Vector2(19, -8)], b.darkened(0.3))
			_poly([Vector2(-19, -8), Vector2(-14, 9), Vector2(-6, 9), Vector2(-9, -8)], b)
			for i in range(3):
				var seam := -10.0 + i * 10.0
				draw_polyline(PackedVector2Array([Vector2(seam, -6), Vector2(seam + 3, 0), Vector2(seam - 1, 7)]),
					Color("ffdc93", opacity * (0.6 + sin(t * 3.0 + i) * 0.3)), 1.6, true)
			draw_set_transform(p + Vector2(0, -30), 0, Vector2(1.12, 0.45))
			draw_circle(Vector2(0, -18), 19.0, Color("ffb14a", opacity))
			draw_circle(Vector2(sin(t) * 4.0, -18), 11.0, Color("fff0b5", opacity))
			draw_set_transform(p + Vector2(0, -30), 0, Vector2.ONE * 1.12)
			_v_ring(Vector2(0, -8), Vector2(19, 8.5), 0, TAU, b.lightened(0.15), 2.4)
			_poly([Vector2(-6, -8), Vector2(-7, -18), Vector2(-3, -15), Vector2(sin(t * 5.0) * 2.5, -34),
				Vector2(3, -16), Vector2(7, -20), Vector2(6, -8)], a)
			_poly([Vector2(-2.5, -8), Vector2(0, -23), Vector2(2.5, -8)], Color("fff0b5", opacity))
			for i in range(4):
				var bob := t * 0.8 + i * TAU / 4.0
				_regular(Vector2(cos(bob) * 15, -9 + sin(bob) * 6 - absf(sin(t * 2.0 + i)) * 3.0), 3.6, 5, b.darkened(0.15), bob)
			for i in range(5):
				var spit := fmod(t * 0.7 + i / 5.0, 1.0)
				draw_circle(Vector2(sin(i * 2.3) * 12, -10 - spit * 26), 1.9 * (1.0 - spit) + 0.5,
					Color("ffdc93", opacity * sin(spit * PI)))
		"blizzard":
			# Blizzard Horn: a great curled horn of ice, snow streaming out
			# of its mouth on the wind.
			_v_plinth(Vector2(0, 10), 14.0, 4.0, a)
			var curl: Array = []
			for i in range(9):
				var along := i / 8.0
				curl.append(Vector2(-14 + along * 26, 6 - sin(along * PI * 0.55) * 30))
			for i in range(8):
				draw_line(curl[i], curl[i + 1], a.darkened(0.2), 4.0 + i * 2.0, true)
				draw_line(curl[i] + Vector2(0, -1), curl[i + 1] + Vector2(0, -1), white, 1.2, true)
			var mouth: Vector2 = curl[8]
			draw_set_transform(p + Vector2(0, -30) + mouth * 1.12, -0.5, Vector2(0.5, 1.12))
			draw_circle(Vector2.ZERO, 11.0, a)
			draw_circle(Vector2.ZERO, 8.0, Color("16303f", opacity))
			draw_set_transform(p + Vector2(0, -30), 0, Vector2.ONE * 1.12)
			for i in range(4):
				_v_gem(Vector2(-12 + i * 6, 8 - i * 3), Vector2(2.6, 8), white, -0.3 + i * 0.2)
			for i in range(3):
				var wind := t * (2.0 + i * 0.4) + i * 2.0
				_v_ring(mouth + Vector2(6 + i * 5, -3 - i * 2), Vector2(7 + i * 3, 4 + i), wind, wind + TAU * 0.7, Color(b, opacity * 0.9), 2.0)
			for i in range(7):
				var drift := fmod(t * 0.6 + i / 7.0, 1.0)
				_regular(mouth + Vector2(4 + drift * 26, -2 + sin(i * 2.1 + t * 2.0) * 8 - drift * 6), 2.2, 6,
					Color(white, opacity * sin(drift * PI)), t + i)
		"sandstorm":
			# Dust Devil: a tall funnel of dust with boulders caught in it.
			_v_plinth(Vector2(0, 10), 15.0, 4.0, b)
			for i in range(3):
				_regular(Vector2(-10 + i * 10, 8 - (i % 2) * 2), 4.5, 5, b.darkened(0.25), i * 1.3)
			for i in range(6):
				var whirl := t * (2.4 + i * 0.2) + i * 1.1
				var dust := Color("b08a5c", opacity).lerp(Color("ead9b0", opacity), i / 5.0)
				_v_ring(Vector2(sin(t * 1.5 + i * 0.7) * (1.0 + i * 0.8), 6 - i * 8), Vector2(5 + i * 3.6, 2.5 + i * 0.9),
					whirl, whirl + TAU * 0.8, dust, 3.0)
			for i in range(4):
				var orbit := t * 2.0 + i * TAU / 4.0
				var height := -4.0 - i * 9.0
				var out := 9.0 + i * 3.6
				if sin(orbit) > -0.2:
					_regular(Vector2(cos(orbit) * out, height + sin(orbit) * 3.0), 4.2 - i * 0.4, 5, b, orbit)
			_v_ring(Vector2(0, -36), Vector2(26, 6), -t * 2.2, -t * 2.2 + PI * 1.3, Color(a, opacity * 0.85), 1.8)
			_v_ring(Vector2(0, -40), Vector2(20, 5), t * 1.8, t * 1.8 + PI, Color(white, opacity * 0.6), 1.3)
		"thunderquake":
			# Thunder Anvil: a block of stone under a hovering storm cloud
			# that keeps striking it.
			_v_plinth(Vector2(0, 10), 15.0, 4.0, b)
			_poly([Vector2(-10, 9), Vector2(-7, -2), Vector2(7, -2), Vector2(10, 9)], b.darkened(0.35))
			_poly([Vector2(-21, -2), Vector2(-15, -11), Vector2(17, -11), Vector2(13, -2)], b)
			_poly([Vector2(-21, -2), Vector2(-15, -11), Vector2(-9, -11), Vector2(-12, -2)], b.lightened(0.2))
			draw_line(Vector2(-15, -11), Vector2(17, -11), Color("f3d99b", opacity), 1.6, true)
			var strike := fmod(t * 1.4, 1.0)
			var cloud := Vector2(0, -34 + sin(t * 1.3) * 1.5)
			if strike < 0.35:
				_v_bolt(cloud + Vector2(0, 4), Vector2(sin(floor(t * 1.4) * 2.7) * 9, -11), white, t * 9.0)
				_v_bolt(cloud + Vector2(0, 4), Vector2(sin(floor(t * 1.4) * 2.7) * 9, -11), a, t * 7.0)
				draw_arc(Vector2(0, -10), 8.0 + strike * 40.0, PI, TAU, 18, Color(a, opacity * (1.0 - strike / 0.35)), 1.8, true)
			for i in range(3):
				_regular(Vector2(-13 + i * 12, -14 - absf(sin(t * 4.0 + i * 1.7)) * (5.0 if strike < 0.5 else 1.0)), 2.8, 5, b.darkened(0.1), t + i)
			for i in range(4):
				draw_circle(cloud + Vector2(-12 + i * 8, (i % 2) * -4), 8.0 - absf(i - 1.5) * 1.2, Color("4a5568", opacity))
			for i in range(3):
				draw_circle(cloud + Vector2(-8 + i * 8, -5), 6.0, Color("7d8aa0", opacity))
			draw_line(cloud + Vector2(-14, 5), cloud + Vector2(14, 5), Color(a, opacity * (0.5 + sin(t * 8.0) * 0.3)), 1.6, true)
	draw_set_transform(p)
	# Two sockets, one per element, where a plain tower shows its three.
	for i in range(2):
		var socket := Vector2((i * 2 - 1) * 6, 21)
		_regular(socket, 3.4, 4, Color("152632", opacity))
		_regular(socket, 2.3, 4, a if i == 0 else b)
	if ascended:
		_v_ring(Vector2(0, -70), Vector2(21, 7), 0, TAU, Color("fff6d8", opacity), 2.4)
		_v_ring(Vector2(0, -70), Vector2(27, 9), -t, -t + PI * 1.4, Color("f3d99b", opacity * 0.85), 1.5)
		for i in range(4):
			var angle := t * 0.9 + i * TAU / 4.0
			_regular(Vector2(cos(angle) * 34, -26 + sin(angle) * 15), 3.2, 4, Color("fff6d8", opacity), angle)
	draw_set_transform(Vector2.ZERO)


func draw_tower(p: Vector2, element: String, level: int, opacity: float = 1.0,
	core_offset: Vector2 = Vector2.ZERO, core_scale: float = 1.0, base: bool = true) -> void:
	var tier := clampi(level, 1, 3)
	var c := Color(Data.ELEMENT_COLORS[element], opacity)
	var white := Color("f0fcff", opacity)
	var t: float = clock + p.x * 0.017 + p.y * 0.011
	var power := (1.0 + (tier - 1) * 0.16) * core_scale
	draw_set_transform(p)
	if base:
		_v_glow(Vector2.ZERO, 27.0 + tier * 2.0, Color(c, opacity * 0.45))
		_v_plinth(Vector2(0, 3), 22.0 + tier, 7.0, c)
		_v_plinth(Vector2(0, -14), 13.0 + tier * 1.5, 18.0, c)
	# Upgraded towers gain two armoured side supports.
	if base and tier >= 2:
		for side in [-1.0, 1.0]:
			var fin := Vector2(side * 21, -10)
			_poly([fin + Vector2(-4, 6), fin + Vector2(-4, -12),
				fin + Vector2(0, -20), fin + Vector2(4, -12),
				fin + Vector2(4, 6)], Color("253b4c", opacity))
			draw_line(fin + Vector2(0, 2), fin + Vector2(0, -13), c, 2.0, true)
	if base and tier == 3:
		_v_ring(Vector2(0, 1), Vector2(27, 15), t * 0.5,
			t * 0.5 + TAU * 0.78, Color(c, opacity * 0.7), 1.6)
		_v_ring(Vector2(0, -14), Vector2(19, 10), 0, TAU,
			Color("f3d99b", opacity * 0.9), 1.5)
	# The elemental core remains at the existing projectile origin.
	draw_set_transform(p + Vector2(0, -30) + core_offset, 0, Vector2.ONE * power)
	_v_glow(Vector2(0, -6), 23.0, Color(c, opacity * (0.75 + sin(t * 3) * 0.1)))
	match element:
		"fire":
			_v_plinth(Vector2(0, 10), 15.0, 5.0, c)
			var flicker := sin(t * 7.0) * 2.5
			var flame := [Vector2(-11, 8), Vector2(-15, -2), Vector2(-9, -14),
				Vector2(-6, -5), Vector2(1 + flicker, -30), Vector2(8, -14),
				Vector2(9, -5), Vector2(13, -13), Vector2(15, 0), Vector2(10, 9)]
			_poly(flame, Color("f45138", opacity))
			_poly([Vector2(-9, 7), Vector2(-8, -5), Vector2(-3, -2),
				Vector2(2 + flicker * 0.5, -23), Vector2(9, -3), Vector2(7, 8)], c)
			_poly([Vector2(-5, 8), Vector2(0, -12), Vector2(6, 7)],
				Color("fff0b5", opacity))
			if tier >= 2:
				for side in [-1.0, 1.0]:
					_poly([Vector2(side * 13, 9), Vector2(side * 19, -4),
						Vector2(side * 17, -15), Vector2(side * 22, -6),
						Vector2(side * 21, 12)], Color("e7bc7a", opacity))
			for i in range(tier * 2):
				var life := fmod(t * 0.55 + i * 0.27, 1.0)
				var ember := Vector2(sin(i * 4.1 + t) * 12, -8 - life * 32)
				draw_circle(ember, 1.5 * (1.0 - life) + 0.4,
					Color("ffdc93", opacity * sin(life * PI)))
			if tier == 3:
				_v_ring(Vector2(0, 3), Vector2(22, 8), -t, -t + PI * 1.6,
					Color("ffc471", opacity * 0.8), 1.6)
		"ice":
			if tier >= 2:
				for side in [-1.0, 1.0]:
					_v_gem(Vector2(side * 12, 0), Vector2(6, 15), c, side * 0.4)
			_v_gem(Vector2(0, -5 + sin(t * 2) * 1.5), Vector2(10, 23), c)
			if tier == 3:
				_v_ring(Vector2(0, -6), Vector2(23, 12), t * 0.3,
					t * 0.3 + TAU, Color(c, opacity * 0.5), 1.0)
				for i in range(6):
					var a := t * 0.3 + i * TAU / 6.0
					var shard := Vector2(cos(a) * 23, -6 + sin(a) * 12)
					_v_gem(shard, Vector2(2.3, 5), white, a * 0.3)
			for i in range(tier + 1):
				var a := t * 0.4 + i * 2.4
				var sparkle := Vector2(cos(a) * 17, -8 + sin(a * 1.3) * 20)
				draw_line(sparkle - Vector2(2, 0), sparkle + Vector2(2, 0), white, 1.0, true)
				draw_line(sparkle - Vector2(0, 2), sparkle + Vector2(0, 2), white, 1.0, true)
		"lightning":
			_v_ring(Vector2(0, -4), Vector2(16, 21), 0, TAU,
				Color("64748e", opacity), 3.0)
			_v_ring(Vector2(0, -4), Vector2(16, 21), t, t + PI * 1.3, c, 1.5)
			_poly([Vector2(4, -26), Vector2(-11, -1), Vector2(-1, -2),
				Vector2(-5, 17), Vector2(13, -9), Vector2(3, -7)], c)
			draw_polyline(PackedVector2Array([Vector2(3, -20), Vector2(-5, -3),
				Vector2(5, -6), Vector2(-3, 12)]), white, 1.5, true)
			if tier >= 2:
				for side in [-1.0, 1.0]:
					var terminal := Vector2(side * 20, -13)
					draw_line(terminal + Vector2(0, 23), terminal, Color("6d7b93", opacity), 3.0, true)
					_v_glow(terminal, 6.0, c)
					draw_circle(terminal, 3.0, white)
					_v_bolt(terminal, Vector2(0, -8), c, t + side)
			if tier == 3:
				for i in range(3):
					var a := -t * 0.8 + i * TAU / 3.0
					var spark := Vector2(cos(a) * 23, -4 + sin(a) * 23)
					draw_circle(spark, 2.0, white)
					_v_bolt(spark, Vector2(0, -5), Color(c, opacity * 0.7), t + i)
		"air":
			for i in range(4):
				var spin = t * (1.6 + i * 0.2) + i * 1.7
				_v_ring(Vector2(sin(t + i) * 3, 8 - i * 9), Vector2(9 + i * 4, 4 + i),
					spin, spin + TAU * 0.8, Color(c, opacity * 0.85), 2.3)
			_v_gem(Vector2(0, -9), Vector2(4, 9), white)
			for i in range(tier + 1):
				var angle = -t * 2.0 + i * TAU / (tier + 1)
				draw_circle(Vector2(cos(angle) * 23, -9 + sin(angle) * 12), 2.0, white)
		"earth":
			_v_plinth(Vector2(0, 8), 18, 7, c)
			var bob = sin(t * 1.4) * 2
			_regular(Vector2(0, -8 + bob), 17, 6, c.darkened(0.4), 0.25)
			_regular(Vector2(-3, -11 + bob), 12, 5, c, 0.25)
			draw_polyline(PackedVector2Array([Vector2(-9, -20 + bob), Vector2(0, -9 + bob),
				Vector2(-3, 3 + bob)]), white, 2.0, true)
			for i in range(tier + 1):
				var angle = t * 0.5 + i * TAU / (tier + 1)
				_regular(Vector2(cos(angle) * 24, -7 + sin(angle) * 11), 4, 5, c, angle)
		"water":
			_v_plinth(Vector2(0, 10), 17.0, 6.0, c)
			_v_ring(Vector2(0, 9), Vector2(15, 6), 0, TAU, c, 2.0)
			var bob := sin(t * 2.2) * 2.0
			_v_drop(Vector2(0, -7 + bob), 12.0, c)
			for i in range(tier):
				var a := t * (0.8 + i * 0.15) + i * TAU / 3.0
				var orbit := Vector2(20, 9 + i * 3)
				_v_ring(Vector2(0, -5), orbit, a, a + PI * 1.2,
					Color(c, opacity * 0.65), 1.8)
				var droplet := Vector2(cos(a) * orbit.x, -5 + sin(a) * orbit.y)
				_v_drop(droplet, 3.5, white)
			if tier == 3:
				for i in range(4):
					var life := fmod(t * 0.35 + i * 0.25, 1.0)
					var bubble := Vector2(sin(i * 3.4 + t) * 16, 6 - life * 39)
					draw_arc(bubble, 1.5 + life, 0, TAU, 12,
						Color(white, opacity * sin(life * PI)), 1.0, true)
	# Three sockets make the upgrade level readable at a glance.
	draw_set_transform(p)
	if base:
		for i in range(3):
			var socket := Vector2((i - 1) * 8, 19)
			_regular(socket, 3.1, 4, Color("152632", opacity))
			if i < tier:
				_regular(socket, 2.1, 4, c)
	draw_set_transform(Vector2.ZERO)


# Shared drawing helpers. All positions are local to the current draw transform.
func _v_glow(p: Vector2, radius: float, c: Color) -> void:
	for i in range(5, 0, -1):
		draw_circle(p, radius * i / 5.0, Color(c, c.a * 0.035))


func _v_ring(p: Vector2, radius: Vector2, start: float, end: float,
	c: Color, width: float = 1.0) -> void:
	var points := PackedVector2Array()
	for i in range(33):
		var a := lerpf(start, end, i / 32.0)
		points.append(p + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_polyline(points, c, width, true)


func _v_plinth(p: Vector2, radius: float, height: float, c: Color) -> void:
	var rim := PackedVector2Array()
	for i in range(8):
		var a := TAU * i / 8.0
		rim.append(p + Vector2(cos(a) * radius, sin(a) * radius * 0.5))
	for i in range(4):
		var a := rim[i]
		var b := rim[(i + 1) % 8]
		_poly([a, b, b + Vector2(0, height), a + Vector2(0, height)],
			Color(Color("172632").lightened(0.035 * i), c.a))
	draw_colored_polygon(rim, Color("354956", c.a))
	var outline := PackedVector2Array(rim)
	outline.append(rim[0])
	draw_polyline(outline, Color("75949f", c.a * 0.65), 1.2, true)
	_v_ring(p + Vector2(0, 2), Vector2(radius * 0.86, radius * 0.43),
		0, PI, Color(c, c.a * 0.8), 1.5)


func _v_gem(p: Vector2, size: Vector2, c: Color, tilt: float = 0.0) -> void:
	var tip := p + Vector2(0, -size.y).rotated(tilt)
	var left := p + Vector2(-size.x, -size.y * 0.22).rotated(tilt)
	var right := p + Vector2(size.x, -size.y * 0.22).rotated(tilt)
	var bottom := p + Vector2(0, size.y * 0.72).rotated(tilt)
	var middle := p + Vector2(-size.x * 0.16, size.y * 0.06).rotated(tilt)
	_poly([tip, left, middle], Color(c.lightened(0.55), c.a))
	_poly([tip, middle, right], c)
	_poly([left, bottom, middle], Color(c.darkened(0.12), c.a))
	_poly([middle, bottom, right], Color(c.darkened(0.38), c.a))
	draw_polyline(PackedVector2Array([left, tip, right]),
		Color("e1ffff", c.a * 0.85), 1.0, true)
	draw_line(tip, middle, Color("ffffff", c.a * 0.7), 1.0, true)


func _v_drop(p: Vector2, size: float, c: Color) -> void:
	var points := PackedVector2Array([p + Vector2(0, -size * 1.65)])
	for i in range(17):
		var a := lerpf(-PI * 0.25, PI * 1.25, i / 16.0)
		points.append(p + Vector2(cos(a), sin(a)) * size * 0.75)
	draw_colored_polygon(points, Color(c.darkened(0.25), c.a))
	_poly([p + Vector2(0, -size * 1.5), p + Vector2(-size * 0.57, size * 0.3),
		p + Vector2(0, size * 0.63), p + Vector2(size * 0.24, -size * 0.08)], c)
	draw_line(p + Vector2(-size * 0.15, -size * 0.65),
		p + Vector2(-size * 0.38, 0), Color("ddfff9", c.a * 0.9), 1.5, true)


func _v_bolt(a: Vector2, b: Vector2, c: Color, phase: float) -> void:
	var points := PackedVector2Array([a])
	var normal := (b - a).normalized().orthogonal()
	for i in range(1, 5):
		points.append(a.lerp(b, i / 5.0) + normal * sin(phase * 17 + i * 2.7) * 3.0)
	points.append(b)
	draw_polyline(points, Color(c, c.a * 0.18), 5.0, true)
	draw_polyline(points, c, 1.5, true)
	draw_polyline(points, Color("ffffff", c.a * 0.85), 0.6, true)


## An enemy warded against an element wears that element's colour as a broken
## ring: one arc per element it cannot be hurt by. Without this the player only
## learns an immunity by watching a tower fail, which reads as a bug.
## A shielded enemy wears a pale hexagonal bubble while the shield stands.
## Broken, only a few faint shards orbit it until the shield grows back.
func _draw_shield(enemy: Dictionary, p: Vector2, radius: float) -> void:
	if not enemy.get("shielded", false):
		return
	var shell: float = radius + 9.0
	var tint = Color("bfe7ff")
	if enemy.get("shield_break", 0.0) <= 0.0:
		var pulse = 0.75 + 0.25 * sin(clock * 3.0 + enemy.get("id", 0))
		var corners := PackedVector2Array()
		for i in range(7):
			corners.append(p + Vector2.from_angle(i * TAU / 6 + PI / 6) * shell)
		draw_colored_polygon(corners.slice(0, 6), Color(tint, 0.1 * pulse))
		draw_polyline(corners, Color(tint, 0.85 * pulse), 2.2, true)
		draw_arc(p, shell - 3, clock * 0.8, clock * 0.8 + PI * 0.6, 12, Color(Color.WHITE, 0.5 * pulse), 1.4, true)
	else:
		# The broken shield: shards, fading in as it is about to return.
		var back: float = 1.0 - clampf(enemy.shield_break / 5.0, 0.0, 1.0)
		for i in range(3):
			var at = p + Vector2.from_angle(clock * 1.6 + i * TAU / 3) * shell
			_regular(at, 3.0, 3, Color(tint, 0.25 + 0.5 * back), clock + i)


func _draw_wards(enemy: Dictionary, p: Vector2, radius: float) -> void:
	var wards: Array = []
	for key in enemy.get("immune", []):
		if Data.ELEMENT_COLORS.has(key):
			wards.append(key)
	if wards.is_empty():
		return
	var ring: float = radius + 7.0
	var span: float = TAU / wards.size()
	for i in range(wards.size()):
		var start: float = clock * 0.35 + i * span
		draw_arc(p, ring, start + 0.22, start + span - 0.22, 20,
			Color(Data.ELEMENT_COLORS[wards[i]], 0.85), 2.4, true)


const ENEMY_RADIUS = {
	"swarm": 9.0, "husk": 15.0, "voidwing": 15.0, "mender": 17.0, "warden": 18.0,
	"fiend": 18.0, "tank": 21.0, "sentinel": 24.0, "herald": 25.0, "boss": 29.0,
	"leviathan": 32.0, "colossus": 34.0, "stormlord": 38.0
}


static func enemy_radius(kind: String) -> float:
	return ENEMY_RADIUS.get(kind, 13.0)


## A resting sample of one enemy kind for the portrait: no statuses, full
## health, and the kind's own wards so its immunity rings show.
func _portrait_sample() -> Dictionary:
	var base: Dictionary = Data.ENEMIES[portrait_kind]
	return {"id": 0, "kind": portrait_kind, "distance": 0.0, "hp": 1.0, "max_hp": 1.0,
		"immune": base.get("immune", []), "soak": 0.0, "frozen": 0.0,
		"slow_time": 0.0, "burn": 0.0, "stun": 0.0, "flash": 0.0}


## "at" and "facing" let the portrait draw an enemy without a model or a road;
## the board leaves them unset and places the enemy along the path as before.
func _draw_enemy(enemy: Dictionary, at: Vector2 = Vector2.INF, facing: Vector2 = Vector2.ZERO) -> void:
	var p = at if at.is_finite() else model.pos(enemy)
	var radius: float = enemy_radius(enemy.kind)
	draw_circle(p + Vector2(2, 6), radius, Color(0.06, 0.1, 0.09, 0.55))
	var color = Color("b97b69")
	if enemy.kind == "fast":
		color = Color("e1c276")
	if enemy.kind == "swarm":
		color = Color("ad91a6")
	if enemy.kind == "tank":
		color = Color("738381")
	if enemy.kind == "boss":
		color = Color("857169")
	if enemy.kind == "raider":
		color = Color("f39b91")
	if enemy.kind == "sentinel":
		color = Color("a1afc9")
	if enemy.kind == "mender":
		color = Color("91c780")
	if enemy.kind == "colossus":
		color = Color("ba89e1")
	if enemy.kind == "husk":
		color = Color("6b5a52")
	if enemy.kind == "warden":
		color = Color("9fc6d8")
	if enemy.kind == "voidwing":
		color = Color("574a6b")
	if enemy.kind == "fiend":
		color = Color("4f907f")
	if enemy.kind == "herald":
		color = Color("8c7a63")
	if enemy.kind == "leviathan":
		color = Color("3f7f85")
	if enemy.kind == "stormlord":
		color = Color("6f6ab4")
	if enemy.soak > 0:
		color = color.lerp(Color("4fb9c9"), 0.5)
	if enemy.slow_time > 0:
		color = color.lerp(Color("91e3f4"), 0.65)
		draw_arc(p, radius + 4, 0, TAU, 24, Color("a8e9f6"), 1.5, true)
	if enemy.frozen > 0:
		color = color.lerp(Color("dff6ff"), 0.7)
	if enemy.flash > 0:
		color = color.lightened(0.4)
	var bob = Vector2(0, sin(clock * 6 + enemy.id) * 1.5)
	if enemy.frozen > 0:
		bob = Vector2.ZERO
	if enemy.kind in ["tank", "boss", "sentinel", "colossus", "herald", "leviathan", "stormlord"]:
		_regular(p + bob, radius, 6, Color("35403c"), PI / 6)
		_regular(p + bob - Vector2(1, 2), radius - 3, 6, color, PI / 6)
		draw_line(
			p + Vector2(-radius * 0.5, -3), p + Vector2(radius * 0.5, -3), Color("e3d2a7"), 3, true
		)
		if enemy.kind in ["boss", "colossus", "leviathan", "stormlord"]:
			for i in range(3):
				var horn = p + Vector2((i - 1) * 14, -23)
				_poly(
					[horn + Vector2(-6, 4), horn + Vector2(0, -13), horn + Vector2(6, 4)],
					Color("e2c37d")
				)
	elif enemy.kind in ["fast", "raider", "voidwing"]:
		var direction = facing if facing != Vector2.ZERO else (model.at(enemy.distance + 2, enemy.get("lane", 0)) - p).normalized()
		var normal = Vector2(-direction.y, direction.x)
		_poly(
			[
				p + direction * 18,
				p - direction * 10 + normal * 12,
				p - direction * 6,
				p - direction * 10 - normal * 12
			],
			color
		)
		draw_line(p - direction * 23, p - direction * 15, Color(color, 0.5), 2)
	else:
		_regular(p + bob, radius, 6, color, PI / 6 + sin(clock * 2 + enemy.id) * 0.08)
		draw_circle(p + bob + Vector2(-4, -3), 2, Color("fff3d7"))
		draw_circle(p + bob + Vector2(4, -3), 2, Color("fff3d7"))
	if enemy.kind in ["sentinel", "colossus", "herald", "stormlord"]:
		draw_arc(p, radius + 4, -PI * 0.85, PI * 0.85, 32, Color("d5dfef"), 2.5, true)
	if enemy.kind == "mender":
		var glow = Color("b2f196") if enemy.burn <= 0 else Color("7f7056")
		draw_line(p + Vector2(-6, 0), p + Vector2(6, 0), glow, 3, true)
		draw_line(p + Vector2(0, -6), p + Vector2(0, 6), glow, 3, true)
		draw_arc(p, radius + 5, clock, clock + PI * 1.5, 32, Color(glow, 0.5), 1.2, true)
	_draw_wards(enemy, p, radius)
	_draw_shield(enemy, p, radius)
	if enemy.soak > 0 and enemy.frozen <= 0:
		# Running droplets mark an enemy the other elements can exploit.
		for i in range(3):
			var drip = p + Vector2(
				sin(clock * 3.4 + i * 2.1) * radius * 0.75,
				radius * 0.35 + fmod(clock * 34 + i * 11, 14)
			)
			draw_circle(drip, 1.9, Color(0.48, 0.86, 0.93, 0.85))
	if enemy.frozen > 0:
		var shell = radius + 5
		_poly(
			[
				p + Vector2(0, -shell),
				p + Vector2(shell * 0.85, -shell * 0.3),
				p + Vector2(shell * 0.6, shell * 0.8),
				p + Vector2(-shell * 0.6, shell * 0.8),
				p + Vector2(-shell * 0.85, -shell * 0.3)
			],
			Color(0.69, 0.93, 1.0, 0.42)
		)
		draw_line(
			p + Vector2(-shell * 0.4, -shell * 0.4),
			p + Vector2(shell * 0.25, shell * 0.5),
			Color(0.93, 0.99, 1.0, 0.8),
			2
		)
	if enemy.burn > 0:
		for i in range(3):
			var f = (
				p
				+ Vector2(
					sin(clock * 9 + i * 2) * radius * 0.65, -radius - fmod(clock * 25 + i * 8, 15)
				)
			)
			_poly([f + Vector2(-3, 3), f + Vector2(1, -7), f + Vector2(4, 4)], Color("ffa15e"))
	if enemy.stun > 0:
		draw_line(p + Vector2(-4, -radius - 11), p + Vector2(3, -radius - 16), Color("dec5ff"), 2)
	# Brittle: pale cracks across the body. Everything hits it harder.
	if enemy.get("brittle", 0.0) > 0.0:
		var crack = Color(1.0, 0.93, 0.8, 0.9)
		draw_line(p + Vector2(-radius * 0.5, -radius * 0.3), p + Vector2(0, 0), crack, 1.6, true)
		draw_line(p + Vector2(0, 0), p + Vector2(radius * 0.4, -radius * 0.45), crack, 1.6, true)
		draw_line(p + Vector2(0, 0), p + Vector2(radius * 0.15, radius * 0.5), crack, 1.6, true)
	# Mire: mud clinging round the base.
	if enemy.get("mire", 0.0) > 0.0:
		draw_arc(p + Vector2(0, radius * 0.55), radius * 0.95, 0.15, PI - 0.15, 18,
			Color(0.42, 0.31, 0.18, 0.95), 3.2, true)
	# Charged: a spark or two jumping off it, waiting for a bolt.
	if enemy.get("charged", 0.0) > 0.0:
		var spark = p + Vector2.from_angle(clock * 7.0 + enemy.id) * (radius + 3)
		draw_line(spark, spark + Vector2(4, -5), Data.ELEMENT_COLORS.lightning, 1.6, true)
	if health_bars and (enemy.hp < enemy.max_hp or enemy.kind in ["tank", "boss", "sentinel", "colossus"]):
		var w = radius * 2.2
		var bar = p + Vector2(-w / 2, -radius - 12)
		draw_rect(Rect2(bar - Vector2.ONE, Vector2(w + 2, 5)), Color("152720"))
		draw_rect(Rect2(bar, Vector2(w * enemy.hp / enemy.max_hp, 3)), Color("b7d57e"))


func _draw_effect(effect: Dictionary) -> void:
	var alpha = effect.time / effect.duration
	var p: Vector2 = effect.p
	var info: Dictionary = effect.info
	if effect.kind == "attack":
		var points: Array = info.points
		var color: Color = Data.ELEMENT_COLORS[info.element]
		color.a = alpha
		if info.element == "lightning":
			for i in range(points.size() - 1):
				var start: Vector2 = points[i]
				if i == 0:
					start -= Vector2(0, 29)
				var end: Vector2 = points[i + 1]
				var normal = (end - start).normalized().orthogonal()
				var line = PackedVector2Array([start])
				for j in range(1, 5):
					line.append(start.lerp(end, j / 5.0) + normal * sin(j * 7.0 + clock * 40) * 7)
				line.append(end)
				draw_polyline(line, Color(color, alpha * 0.2), 7, true)
				draw_polyline(line, color, 2.1, true)
		else:
			var start: Vector2 = points[0] - Vector2(0, 30)
			var end: Vector2 = points[1]
			var head = start.lerp(end, minf(1, (1 - alpha) * 2.8))
			draw_line(start.lerp(head, 0.7), head, color, 3, true)
			draw_circle(head, 4.0, color)
			draw_arc(end, 5 + (1 - alpha) * 12, 0, TAU, 24, Color(color, alpha * 0.45), 1.3, true)
	elif effect.kind == "shockwave":
		var radius: float = info.radius
		var color = Color(Data.ELEMENT_COLORS.earth, alpha)
		draw_circle(p, radius, Color(color, alpha * 0.07))
		for i in range(3):
			var ring = clampf((1.0 - alpha) * 1.6 - i * 0.18, 0.0, 1.0) * radius
			if ring > 0:
				draw_arc(p, ring, 0, TAU, 64, Color(color, alpha * (1.0 - i * 0.2)), 3.0 - i * 0.6, true)
		for i in range(10):
			var direction = Vector2.from_angle(i * TAU / 10 + 0.3)
			var tip = p + direction * radius * (1.0 - alpha)
			draw_line(p + direction * radius * 0.25, tip, Color(color, alpha * 0.5), 1.5, true)
			_regular(tip, 3.0 * alpha, 4, color, i)
	elif effect.kind == "gust":
		var end: Vector2 = info.to
		var direction = (end - p).normalized()
		var normal = direction.orthogonal()
		for i in range(3):
			var head = p.lerp(end, 1.0 - alpha) + normal * (i - 1) * 8
			draw_line(head - direction * 18, head, Color(Data.ELEMENT_COLORS.air, alpha), 2, true)
			draw_arc(head, 5, clock + i, clock + i + PI, 16, Color(Data.ELEMENT_COLORS.air, alpha), 1.5, true)
	elif effect.kind == "kill":
		var color = Color(0.94, 0.82, 0.45, alpha)
		draw_string(
			font,
			p + Vector2(-8, -20 - (1 - alpha) * 22),
			"+%d" % info.gold,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			17,
			color
		)
		for i in range(5):
			var v = Vector2.from_angle(i * TAU / 5) * (1 - alpha) * 23
			draw_circle(p + v, 2 * alpha, color)
	elif effect.kind == "leak":
		# If the leak was emitted at the map terminus, anchor the visual to
		# the heartstone's animated core position so the red ring is centred.
		var leak_pos := p
		# Consider any leak near the path end as a heartstone leak and anchor it
		# to the animated core position. Use a tolerance to catch the earlier
		# trigger point emitted from the model.
		if map != null and not map.is_empty() and leak_pos.distance_to(map.path[-1]) <= 64.0:
			var base_p = map.path[-1] + Vector2(-12, -16)
			leak_pos = base_p + Vector2(0, -56 + sin(clock * 1.7) * 5.0)
		draw_arc(leak_pos, 35 + (1 - alpha) * 30, 0, TAU, 48, Color(1.0, 0.43, 0.37, alpha), 3, true)
		draw_string(
			font,
			leak_pos + Vector2(-18, -67 - (1 - alpha) * 20),
			"-%d" % info.damage,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			22,
			Color(1.0, 0.6, 0.5, alpha)
		)
	elif effect.kind == "shock":
		# Thermal Shock: a starburst from fire-orange to ice-blue.
		for i in range(8):
			var ray = Vector2.from_angle(i * TAU / 8 + 0.2) * (10 + (1 - alpha) * 22)
			var hue = Data.ELEMENT_COLORS.fire.lerp(Data.ELEMENT_COLORS.ice, float(i % 2))
			draw_line(p + ray * 0.4, p + ray, Color(hue, alpha), 2.4, true)
	elif effect.kind == "overload":
		# Overload: the burn going off, ringed in lightning violet.
		var reach: float = info.get("radius", 60.0) * (0.35 + (1 - alpha) * 0.65)
		draw_circle(p, reach * 0.6, Color(Data.ELEMENT_COLORS.fire, alpha * 0.25))
		draw_arc(p, reach, 0, TAU, 40, Color(Data.ELEMENT_COLORS.lightning, alpha), 3, true)
	elif effect.kind == "scald":
		# Scald: a pale ring of steam rolling out to the burst's edge.
		var reach: float = info.get("radius", 55.0) * (0.3 + (1 - alpha) * 0.7)
		draw_arc(p, reach, 0, TAU, 36, Color(0.92, 0.95, 0.94, alpha * 0.8), 2.5, true)
		for i in range(5):
			var puff = p + Vector2.from_angle(i * TAU / 5) * reach * 0.8
			draw_circle(puff, 4 + (1 - alpha) * 7, Color(0.87, 0.92, 0.92, alpha * 0.35))
	elif effect.kind == "eruption":
		# Eruption: the ground glows and throws up gouts of lava.
		var wide: float = info.get("radius", 100.0)
		draw_set_transform(p, 0, Vector2(1.0, 0.6))
		draw_circle(Vector2.ZERO, wide * (0.5 + (1 - alpha) * 0.5), Color(1.0, 0.42, 0.16, alpha * 0.35))
		draw_arc(Vector2.ZERO, wide * (0.5 + (1 - alpha) * 0.5), 0, TAU, 40, Color(1.0, 0.78, 0.4, alpha), 2.5, true)
		draw_set_transform(Vector2.ZERO)
		for i in range(7):
			var spot = p + Vector2(cos(i * 2.4) * wide * 0.6, sin(i * 2.4) * wide * 0.32)
			var high: float = sin((1 - alpha) * PI) * (22 + (i % 3) * 9)
			_poly([spot + Vector2(-4, 0), spot + Vector2(0, -high), spot + Vector2(4, 0)], Color(1.0, 0.55, 0.22, alpha))
	elif effect.kind == "thunderquake":
		# Thunderquake: bolts dropping straight down across the blast.
		var wide: float = info.get("radius", 100.0)
		for i in range(5):
			var spot = p + Vector2(cos(i * 1.9 + 0.4) * wide * 0.6, sin(i * 1.9 + 0.4) * wide * 0.32)
			_v_bolt(spot + Vector2(sin(i * 3.0) * 14, -90), spot, Color(1.0, 0.95, 0.6, alpha), i * 2.0 + alpha * 6.0)
			draw_circle(spot, 5 + (1 - alpha) * 6, Color(1.0, 0.95, 0.7, alpha * 0.5))
	elif effect.kind == "sandstorm":
		# Sandstorm: dust rings spinning out from the impact.
		var wide: float = info.get("radius", 100.0)
		draw_set_transform(p, 0, Vector2(1.0, 0.6))
		for i in range(3):
			var turn: float = (1 - alpha) * 5.0 + i * 2.1
			draw_arc(Vector2.ZERO, wide * (0.35 + i * 0.25) * (0.6 + (1 - alpha) * 0.5), turn, turn + TAU * 0.7, 28,
				Color(0.85, 0.72, 0.5, alpha * 0.85), 3.0, true)
		draw_set_transform(Vector2.ZERO)
	elif effect.kind == "blizzard":
		# Blizzard: snow whirling round the gust.
		var wide: float = info.get("radius", 80.0)
		draw_arc(p, wide * (0.5 + (1 - alpha) * 0.5), 0, TAU, 36, Color(0.8, 0.96, 1.0, alpha * 0.7), 2.0, true)
		for i in range(10):
			var flake = p + Vector2.from_angle(i * TAU / 10 + (1 - alpha) * 3.0) * wide * (0.3 + (i % 3) * 0.3)
			_regular(flake, 2.6, 6, Color(0.95, 1.0, 1.0, alpha))
	elif effect.kind == "shatter":
		# Shatter: shards of the broken ice flying outward.
		for i in range(6):
			var dir = Vector2.from_angle(i * TAU / 6 + 0.5)
			var tip = p + dir * (8 + (1 - alpha) * 30)
			var side = Vector2(-dir.y, dir.x) * 4
			_poly([tip + dir * 7, tip + side, tip - side], Color(0.85, 0.97, 1.0, alpha))
	elif effect.kind == "mire":
		# Mire: a brown splash flattening onto the road.
		draw_set_transform(p, 0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 12 + (1 - alpha) * 16, Color(0.36, 0.27, 0.16, alpha * 0.7))
		draw_set_transform(Vector2.ZERO)
	elif effect.kind == "spray":
		# Spray: droplets thrown across the gust.
		for i in range(8):
			var drop = p + Vector2.from_angle(i * TAU / 8) * (10 + (1 - alpha) * 34)
			draw_circle(drop, 2.4, Color(Data.ELEMENT_COLORS.water, alpha))
	elif effect.kind == "wildfire":
		# Wildfire: embers carried round the gust.
		for i in range(7):
			var ember = p + Vector2.from_angle(i * TAU / 7 + (1 - alpha) * 2.0) * (14 + (1 - alpha) * 28)
			_poly([ember + Vector2(-3, 3), ember + Vector2(0, -6), ember + Vector2(3, 3)],
				Color(1.0, 0.6, 0.3, alpha))
	elif effect.kind == "steam":
		# Fire meeting soak: a pale cloud that rises and thins.
		for i in range(4):
			var puff = p + Vector2(
				sin(i * 1.9) * 13 * (1 - alpha), -6 - (1 - alpha) * 30 - i * 4
			)
			draw_circle(puff, 5 + (1 - alpha) * 10, Color(0.87, 0.92, 0.92, alpha * 0.4))
	elif effect.kind == "freeze":
		draw_arc(p, 12 + (1 - alpha) * 26, 0, TAU, 40, Color(0.75, 0.96, 1.0, alpha), 3, true)
		for i in range(6):
			var spike = Vector2.from_angle(i * TAU / 6 + 0.3) * (16 + (1 - alpha) * 16)
			draw_line(p + spike * 0.55, p + spike, Color(0.9, 0.99, 1.0, alpha * 0.9), 2, true)
	elif effect.kind == "fuse":
		# The second tower streams into the first, then both colours burst.
		var pair: Array = Data.FUSIONS[info.key].order
		var one = Color(Data.ELEMENT_COLORS[pair[0]], alpha)
		var two = Color(Data.ELEMENT_COLORS[pair[1]], alpha)
		var source: Vector2 = info.get("from", p)
		draw_line(source.lerp(p, 1.0 - alpha), p, Color(one.lerp(two, 0.5), alpha * 0.7), 4.0, true)
		draw_arc(p, 20 + (1 - alpha) * 46, 0, PI, 40, one, 3.5, true)
		draw_arc(p, 20 + (1 - alpha) * 46, PI, TAU, 40, two, 3.5, true)
		for i in range(8):
			var out = Vector2.from_angle(i * TAU / 8 + clock) * (16 + (1 - alpha) * 52)
			draw_circle(p + out + Vector2(0, -20), 3.0 * alpha + 0.5, one if i % 2 == 0 else two)
	elif effect.kind == "shield_break":
		# The shield bursts: a ring and six shards thrown outward.
		var tint = Color("bfe7ff", alpha)
		draw_arc(p, 18 + (1 - alpha) * 22, 0, TAU, 32, tint, 2.5, true)
		for i in range(6):
			var out = Vector2.from_angle(i * TAU / 6 + PI / 6) * (20 + (1 - alpha) * 26)
			_regular(p + out, 4.0 * alpha + 1.0, 3, tint, i)
	elif effect.kind == "warded":
		# A hit that did nothing: the element's own colour struck through, so a
		# stray shockwave or gust on a warded enemy reads as blocked, not missed.
		var ward = Color(Data.ELEMENT_COLORS.get(info.get("element", "fire"), Color.WHITE), alpha)
		draw_arc(p, 14 + (1 - alpha) * 8, 0, TAU, 28, ward, 2.0, true)
		var bar = 12 + (1 - alpha) * 6
		draw_line(p + Vector2(-bar, -bar), p + Vector2(bar, bar), ward, 2.6, true)
	elif effect.kind == "guard":
		# Last Stand: a beam from the Heartstone to whatever it just struck.
		var to: Vector2 = info.get("to", p)
		var beam = Color(0.55, 1.0, 0.82, alpha)
		draw_line(p + Vector2(-12, -56), to, beam, 3.0, true)
		draw_arc(to, 10 + (1 - alpha) * 16, 0, TAU, 28, Color(beam, alpha * 0.8), 2.0, true)
		draw_circle(to, 4.0 * alpha, beam)
	elif effect.kind in ["build", "upgrade", "sell"]:
		var color = Color("d3e6ae")
		if Data.ELEMENT_COLORS.has(info.get("element", "")):
			color = Data.ELEMENT_COLORS[info.element]
		draw_arc(p, 20 + (1 - alpha) * 35, 0, TAU, 48, Color(color, alpha), 2, true)
