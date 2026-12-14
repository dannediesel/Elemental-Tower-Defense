extends SceneTree
## Checks the actual Godot scene, signal wiring, menus and input commands.
## This does not claim browser compatibility or replace human usability testing.

const Data = preload("res://scripts/game_data.gd")
var passed = 0
var failed = 0
var game


func _init() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + message)


func buttons_in(node: Node) -> Array:
	var found: Array = []
	for child in node.get_children():
		if child is Button:
			found.append(child)
		found.append_array(buttons_in(child))
	return found


func button_labelled(node: Node, text: String) -> Button:
	for button in buttons_in(node):
		if button.text.begins_with(text):
			return button
	return null


## There are no fixed platforms any more, so tests look up a legal point.
func open_point(model, element: String) -> Vector2:
	for y in range(145, 775, 30):
		for x in range(60, 1070, 30):
			var point = Vector2(x, y)
			if model.placement_error(point, element).is_empty():
				return point
	return Vector2.INF


func click_board(position: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var event = InputEventMouseButton.new()
	event.position = game.board.get_global_transform_with_canvas() * position
	event.button_index = button
	event.pressed = true
	game._unhandled_input(event)


func new_game(id: String, tutorial: bool) -> void:
	game._new_game(id, tutorial)
	# Existing controls tests proceed after reading the new enemy briefings.
	while not game.intro_queue.is_empty():
		game._dismiss_enemy_intro()


func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.settings_path = "user://interface_test_%d.cfg" % OS.get_process_id()
	root.add_child(game)
	await process_frame

	# --- title screen -------------------------------------------------------
	check(game.model.state == "menu" and game.overlay.visible, "Game opens at the title screen")
	check(game.sounds.samples.size() == Data.ELEMENTS.size() + 10, "All sound effects load")
	check(game.sounds.samples.has("water"), "The water cue is loaded")
	var play = button_labelled(game.overlay, "Play")
	var tutorial = button_labelled(game.overlay, "Tutorial")
	check(play != null and tutorial != null, "Title offers exactly Play and Tutorial")
	check(buttons_in(game.overlay).size() == 4, "Title screen shows Play, Tutorial, Field guide and Settings only")
	button_labelled(game.overlay, "Settings").pressed.emit()
	check(game.settings_open and button_labelled(game.overlay, "Back") != null, "Settings opens from the title screen")
	check(button_labelled(game.overlay, "Restart") == null and button_labelled(game.overlay, "Main menu") == null,
		"Settings only holds settings")
	button_labelled(game.overlay, "Back").pressed.emit()
	check(not game.settings_open and button_labelled(game.overlay, "Tutorial") != null, "Back returns to the title screen")

	# --- map select ---------------------------------------------------------
	# Maps open in order, so start from a save that has won nothing yet.
	for id in Data.MAP_ORDER:
		game._record(id).wins = 0
	# The title was rebuilt when Settings closed, so find Play again.
	play = button_labelled(game.overlay, "Play")
	play.pressed.emit()
	await process_frame
	check(game.model.state == "menu" and game.overlay.visible, "Play opens the map chooser")
	check(not game.ui.visible, "The in-game HUD is hidden behind a menu")
	var choices = buttons_in(game.overlay)
	check(choices.size() == game.MAP_PAGE + 3, "Three cards, Play, Back and Settings")
	button_labelled(game.overlay, "Settings").pressed.emit()
	check(game.settings_open, "Settings opens from the map chooser")
	button_labelled(game.overlay, "Back").pressed.emit()
	check(not game.settings_open and game.map_cards.size() == game.MAP_PAGE, "Back returns to the map chooser")
	for id in Data.MAP_ORDER.slice(0, game.MAP_PAGE):
		check(game.map_cards.has(id), "%s has a clickable card" % id)
	# The rest are a scroll away, and scrolling does not change the selection.
	for i in range(Data.MAP_ORDER.size()):
		game._scroll_maps(1)
		await process_frame
	check(game.map_cards.has(Data.MAP_ORDER[-1]) and not game.map_cards.has(Data.MAP_ORDER[0]),
		"Scrolling right shows the last maps")
	check(game.map_scroll == Data.MAP_ORDER.size() - game.MAP_PAGE, "The carousel stops at the last page")
	check(game.chosen_map == Data.MAP_ORDER[0], "Scrolling leaves the selection alone")
	for i in range(Data.MAP_ORDER.size()):
		game._scroll_maps(-1)
		await process_frame
	check(game.map_scroll == 0 and game.map_cards.has(Data.MAP_ORDER[0]), "Scrolling left comes back to the start")
	# The arrow keys move the selection, and the carousel follows it.
	for i in range(game.MAP_PAGE):
		game._step_map(1)
		await process_frame
	check(game.chosen_map == Data.MAP_ORDER[game.MAP_PAGE] and game.map_cards.has(game.chosen_map),
		"The right key selects the next map and brings it into view")
	for i in range(game.MAP_PAGE):
		game._step_map(-1)
		await process_frame
	check(game.chosen_map == Data.MAP_ORDER[0], "The left key steps back again")
	check(game.chosen_map == Data.MAP_ORDER[0], "The first map is selected by default")
	check(game.model.map_id == game.chosen_map, "The board behind previews the selection")

	# Clicking the other card selects it and swaps the board behind the chooser.
	var other: String = Data.MAP_ORDER[1]
	game.map_cards[other].pressed.emit()
	await process_frame
	await process_frame
	check(game.chosen_map == other, "Clicking a card selects that map")
	check(game.model.map_id == other, "The previewed map follows the selection")
	check(
		game.board.map.path == Data.map_of(other).path,
		"The board behind the chooser redraws as the selected map"
	)
	check(game.model.state == "menu", "Selecting a map does not start a game")
	check(game.model.towers.is_empty(), "Previewing leaves no towers behind")
	check(game.map_cards.has(other), "The chooser is still open after selecting")

	# A locked map can be looked at but not started.
	check(button_labelled(game.overlay, "Play  ") == null, "A locked map cannot be started")
	var locked = button_labelled(game.overlay, "Locked")
	check(locked != null and locked.disabled, "The start button says what unlocks the map")
	check(not game._map_unlocked("tidal"), "A Hard map waits on the Medium one, not the Easy one")
	game._record(Data.MAP_ORDER[0]).wins = 1
	check(game._map_unlocked(other) and not game._map_unlocked("tidal"), "A win opens exactly the next difficulty")
	# A whole difficulty opens at once, from a win on any map of the one below.
	game._record("quarry").wins = 1
	check(game._map_unlocked("tidal") and game._map_unlocked("archipelago"), "Both Hard maps open together")
	check(not game._map_unlocked("ridge") and not game._map_unlocked("twin"), "The Extreme maps still wait")
	check(game._unlock_requirement("twin") == "a Hard map", "A two-map tier is named by its difficulty")
	game._record("archipelago").wins = 1
	check(game._map_unlocked("ridge") and game._map_unlocked("twin"), "Either Hard map opens both Extreme maps")
	game._record("quarry").wins = 0
	game._record("archipelago").wins = 0
	game.map_cards[other].pressed.emit()
	await process_frame
	await process_frame

	# The commit button plays whatever is selected.
	var commit = button_labelled(game.overlay, "Play  " + str(Data.map_of(other).name))
	check(commit != null, "The commit button names the selected map")
	var back = button_labelled(game.overlay, "Back")
	check(back != null, "The map chooser can be left")
	back.pressed.emit()
	await process_frame
	check(buttons_in(game.overlay).size() == 4, "Back returns to the title screen (Play, Tutorial, Field guide, Settings)")

	# Reopening the chooser remembers the selection, then commits it.
	button_labelled(game.overlay, "Play").pressed.emit()
	await process_frame
	check(game.chosen_map == other, "The chooser remembers the last selection")
	button_labelled(game.overlay, "Play  " + str(Data.map_of(other).name)).pressed.emit()
	await process_frame
	check(game.model.state == "build", "The commit button starts the game")
	check(game.model.map_id == other, "It starts the map that was selected")
	check(game.ui.visible, "The HUD returns once play begins")

	# --- starting a campaign ------------------------------------------------
	new_game("verdant", false)
	check(game.model.state == "build" and not game.overlay.visible, "New game closes the menu")
	check(game.model.map_id == "verdant", "The chosen map is the one that loads")
	check(game.selected_element.is_empty(), "New game waits for an element choice")
	check(game.start_button.disabled, "Start wave waits for a first tower")
	check(not game.cards.water.visible, "The water card is hidden on the easy map")
	game.model.build_at(open_point(game.model, "fire"), "fire")
	check(not game.start_button.disabled, "First tower enables the wave button")
	check(
		game.cards.ice.disabled and game.cards.lightning.disabled, "Locked cards cannot be clicked"
	)
	game.start_button.pressed.emit()
	check(
		game.model.state == "wave" and game.start_button.disabled,
		"Wave button is connected and prevents duplicate starts"
	)
	game.pause_button.pressed.emit()
	check(game.model.paused and game.pause_open, "Pause icon pauses and shows the pause card")
	check(button_labelled(game.overlay, "Back to game") != null and button_labelled(game.overlay, "Restart") != null
		and button_labelled(game.overlay, "Main menu") != null, "The pause card offers resume, restart and main menu")
	check(not game.overlay.get_children().any(func(c): return c is ColorRect), "The pause card does not shade the screen")
	check(game.pause_button.text.is_empty() and game.pause_button.icon == game.play_icon, "Paused game displays a play icon without text")
	check(game.settings_button.icon != null and game.settings_button.text.is_empty(), "Settings has an icon without text")
	check(game.pause_button.position.x >= game.settings_button.get_rect().end.x, "Pause sits to the right of settings")
	check(game.cards.fire.disabled, "Tower controls are unavailable during pause")
	var before = game.speed
	game._toggle_speed()
	check(game.speed == before, "Paused speed changes do nothing")
	var event = InputEventKey.new()
	event.keycode = KEY_P
	event.pressed = true
	game._unhandled_input(event)
	check(not game.model.paused and not game.overlay.visible, "Keyboard P resumes play")
	check(game.pause_button.icon == game.pause_icon, "Resuming restores the pause icon")
	game.pause_button.pressed.emit()
	game.pause_button.pressed.emit()
	check(not game.model.paused, "Play icon resumes the game when clicked")
	game.settings_button.pressed.emit()
	check(game.settings_open and game.overlay.visible and game.model.paused, "Settings pauses the round and opens its menu")
	check(button_labelled(game.overlay, "Choose map") == null, "Settings no longer offers Choose map")
	check(button_labelled(game.overlay, "Back to game").position.y < button_labelled(game.overlay, "Controls").position.y, "Back to game appears above Controls")
	button_labelled(game.overlay, "Controls").pressed.emit()
	check(game.controls_open and game.settings_open and game.model.paused, "Controls opens without resuming the round")
	game._unhandled_input(event)
	check(game.model.paused and game.settings_open, "P cannot resume simulation behind settings")
	button_labelled(game.overlay, "Back to Settings").pressed.emit()
	check(not game.controls_open and game.settings_open and game.model.paused, "Back from Controls restores Settings while paused")
	button_labelled(game.overlay, "Controls").pressed.emit()
	event.keycode = KEY_ESCAPE
	game._unhandled_input(event)
	check(not game.controls_open and game.settings_open and game.overlay.visible, "Escape from Controls returns to Settings")
	button_labelled(game.overlay, "Back to game").pressed.emit()
	check(not game.model.paused and not game.overlay.visible and not game.settings_open, "Closing settings resumes a previously running game")
	game.pause_button.pressed.emit()
	game.settings_button.pressed.emit()
	button_labelled(game.overlay, "Controls").pressed.emit()
	button_labelled(game.overlay, "Back to Settings").pressed.emit()
	event.keycode = KEY_ESCAPE
	game._unhandled_input(event)
	check(game.model.paused and game.pause_open and not game.settings_open,
		"Escape closes settings and returns to the pause card")
	button_labelled(game.overlay, "Restart").pressed.emit()
	check(not game.model.paused and not game.pause_open and not game.overlay.visible, "Restart from the pause card clears pause and menu state")
	event.keycode = KEY_F
	game._unhandled_input(event)
	check(game.speed == 2.0, "Keyboard F switches game speed")

	# --- unlock pacing matches the plan -------------------------------------
	new_game("verdant", false)
	check(game.speed == 1.0 and game.model.towers.is_empty(), "Restart resets speed and defense")
	game.model.wave = 1
	game._refresh()
	check(
		not game.cards.ice.disabled and game.cards.lightning.disabled,
		"Ice card unlocks at wave two"
	)
	game.model.wave = 3
	game._refresh()
	check(not game.cards.lightning.disabled, "Lightning card unlocks at wave four")

	# --- tower management ---------------------------------------------------
	game.model.gold = 600
	var managed: int = game.model.build_at(open_point(game.model, "fire"), "fire")
	game.selected_element = ""
	game.selected_pad = managed
	game._refresh()
	check(
		game.upgrade_button.visible and game.sell_button.visible,
		"Selected tower exposes management controls"
	)
	game.upgrade_button.pressed.emit()
	check(game.model.tower_at(managed).level == 2, "Upgrade button acts on the selected tower")
	game.sell_button.pressed.emit()
	check(
		game.model.tower_at(managed).is_empty() and game.selected_pad == -1,
		"Sell button removes and deselects the tower"
	)

	# --- towers resolve from their position on every map --------------------
	for id in Data.MAP_ORDER:
		new_game(id, false)
		await process_frame
		check(game.model.pads.is_empty(), "%s starts with no build sites" % id)
		# This check is about geometry, not pacing, so it runs past every
		# map's unlock schedule and builds the full roster at once.
		game.model.wave = 12
		game.model.gold = 5000
		var placed: Array = []
		for element in game.model.map.elements:
			var where: Vector2 = open_point(game.model, element)
			if where.is_finite():
				placed.append(game.model.build_at(where, element))
		check(placed.size() == game.model.map.elements.size(), "%s has room for every element" % id)
		for pad in placed:
			check(
				game.board.pad_near(game.model.pad_position(pad)) == pad,
				"%s tower %d resolves from its position" % [id, pad]
			)
	check(
		game.board.pad_near(Vector2(1400, 10)) == -1, "Empty ground resolves to no tower"
	)

	# --- the hard map and its water tower -----------------------------------
	new_game("tidal", false)
	game._refresh()
	check(game.cards.water.visible, "The water card appears on the hard map")
	check(game.cards.water.disabled, "Water is paced rather than open from wave one")
	check(game.cost_labels.water.text == "Wave 3", "A locked card names the wave it opens on")
	check(game.support_buttons.beacon.disabled, "The beacon is locked at the start of the hard map")
	check(game.support_cost_labels.beacon.text == "Wave 6",
		"A locked support names its wave instead of its price")
	# The rail has two pages, and the page follows what the player picks.
	check(game.rail_pages.elements.visible and not game.rail_pages.specials.visible, "The rail opens on the elements")
	game.tab_buttons.specials.pressed.emit()
	check(game.rail_pages.specials.visible and not game.rail_pages.elements.visible, "The Specials tab shows the specials")
	check(game.heart_cost_label.text == "Wave %d" % game.model.unlock_wave("last_stand"), "The Heartstone card names Last Stand's wave")
	game.heart_card.pressed.emit()
	check(game.selected_heart and game.labels.tower_title.text == "Heartstone", "The Heartstone card selects the Heartstone")
	game.heart_card.pressed.emit()
	check(not game.selected_heart, "Clicking the Heartstone card again deselects it")
	game.cards.fire.pressed.emit()
	check(game.rail_pages.elements.visible, "Picking an element shows the elements page")
	game._deselect()
	game.model.wave = 3
	game._refresh()
	check(not game.cards.water.disabled, "Water opens on its own wave")
	game.model.gold = 600
	var dry: Vector2 = open_point(game.model, "fire")
	var lake: Vector2 = open_point(game.model, "water")
	check(dry.is_finite() and lake.is_finite(), "The hard map offers both ground and open water")
	check(game.model.build_at(dry, "water") == -1, "Water cannot be placed on land through the model")
	var lake_pad: int = game.model.build_at(lake, "water")
	check(lake_pad >= 0, "Water places on the lake")
	game.selected_pad = lake_pad
	game.selected_element = ""
	game._refresh()
	check(game.labels.tower_title.text.begins_with("Water"), "The panel names the water tower")

	# --- element first, then a click on open ground -------------------------
	new_game("tidal", false)
	game.model.gold = 900
	check(game.model.pads.is_empty(), "A fresh map has no build sites at all")
	dry = open_point(game.model, "fire")
	lake = open_point(game.model, "water")
	var road: Vector2 = game.model.at(Data.total_path_length(game.board.map.path) * 0.4)
	game.cards.fire.pressed.emit()
	check(game.selected_element == "fire", "Clicking a card selects that element")
	check(game.cards.ice.disabled, "Locked elements stay unavailable")
	click_board(road)
	check(game.model.towers.is_empty(), "A tower cannot be built on the road")
	click_board(lake)
	check(game.model.towers.is_empty(), "A ground tower cannot be built on the lake")
	var gold_before: int = game.model.gold
	click_board(dry)
	check(game.model.towers.size() == 1, "Clicking open ground builds the tower")
	var built: int = game.selected_pad
	check(game.model.tower_at(built).element == "fire", "It builds the element that was selected")
	check(game.model.gold == gold_before - Data.TOWERS.fire.cost, "Building charges exactly one tower")
	check(game.upgrade_button.visible and game.sell_button.visible, "The new tower stays selected")
	click_board(dry)
	check(game.selected_pad == -1, "Clicking the same tower deselects it")

	# Water opens on Tidewrack's wave three; skip its briefing so the panel
	# does not sit over the lake being clicked.
	game.hints_on = false
	game.model.wave = game.model.unlock_wave("water") - 1
	game._refresh()
	game.hints_on = true
	game.cards.water.pressed.emit()
	click_board(dry + Vector2(120, 0))
	check(game.model.towers.size() == 1, "A water tower is refused on dry land")
	click_board(lake)
	check(game.model.towers.size() == 2, "A water tower is accepted on the lake")
	check(game.model.tower_at(game.selected_pad).element == "water", "The lake holds the water tower")

	game.cards.fire.pressed.emit()
	event.keycode = KEY_ESCAPE
	game._unhandled_input(event)
	check(game.selected_element.is_empty() and not game.model.paused,
		"Escape cancels a pending element without pausing")
	game.cards.fire.pressed.emit()
	click_board(open_point(game.model, "fire"), MOUSE_BUTTON_RIGHT)
	check(game.selected_element.is_empty(), "Right-click cancels a pending element")
	check(game.model.towers.size() == 2, "Cancelling builds nothing")

	click_board(game.board.map.path[-1] + Vector2(-12, -72))
	check(game.selected_heart, "Heartstone remains selectable")
	game._toggle_pause()
	check(game.cards.fire.disabled, "Cards update while Heartstone is selected and paused")
	game._toggle_pause()
	new_game("verdant", false)
	check(not game.selected_heart and not game.board.selected_heart, "Restart clears Heartstone selection")
	game.model.gold = 600
	game.cards.fire.pressed.emit()
	click_board(open_point(game.model, "fire"))
	check(game.model.tower_at(game.selected_pad).element == "fire", "Element-first building works on Verdant Pass too")

	# --- Air / Earth on the expert map --------------------------------------
	new_game("ridge", false)
	check(game.cards.air.visible and game.cards.earth.visible, "Expert map offers both new elements")
	check(not game.cards.air.disabled and game.cards.earth.disabled, "Air opens at once, Earth a wave later")
	game.hints_on = false
	game.model.wave = game.model.unlock_wave("earth") - 1
	game._refresh()
	game.hints_on = true
	check(not game.cards.earth.disabled, "Earth opens on its own wave")
	game.model.gold = 5000
	game.cards.earth.pressed.emit()
	click_board(open_point(game.model, "earth"))
	var earth_pad: int = game.selected_pad
	check(earth_pad >= 0 and game.aiming_earth and game.board.aiming_earth,
		"Building Earth enters target selection")
	check(game.aim_button.visible, "Earth exposes the aim control")
	var point = game.model.at(160.0)
	click_board(Vector2(1080, 750))
	check(game.aiming_earth and game.model.tower_at(earth_pad).aim == null,
		"Out of range click keeps aim mode open")
	click_board(point)
	check(not game.aiming_earth and game.model.tower_at(earth_pad).aim.is_equal_approx(point),
		"Board click sets Earth target")
	event.keycode = KEY_T
	game._unhandled_input(event)
	check(game.aiming_earth, "T allows Earth retargeting")
	click_board(point, MOUSE_BUTTON_RIGHT)
	check(not game.aiming_earth and game.model.tower_at(earth_pad).aim.is_equal_approx(point),
		"Cancel keeps the previous target")
	game.aim_button.pressed.emit()
	game._toggle_pause()
	click_board(point + Vector2(20, 0))
	check(game.model.tower_at(earth_pad).aim.is_equal_approx(point), "Paused board cannot retarget")
	game._toggle_pause()
	click_board(point + Vector2(20, 0))
	check(game.model.tower_at(earth_pad).aim.is_equal_approx(point + Vector2(20, 0)),
		"Aim resumes after unpausing")
	game.model.gold = 600
	game._deselect()
	event.keycode = KEY_5
	game._unhandled_input(event)
	click_board(open_point(game.model, "air"))
	check(game.model.tower_at(game.selected_pad).element == "air", "Key 5 builds Air")
	game._deselect()
	game.model.gold = 600
	event.keycode = KEY_6
	game._unhandled_input(event)
	click_board(open_point(game.model, "earth"))
	check(game.model.tower_at(game.selected_pad).element == "earth" and game.aiming_earth,
		"Key 6 builds and aims Earth")
	new_game("verdant", false)
	check(not game.aiming_earth and not game.board.aiming_earth, "Restart clears targeting")
	check(not game.cards.air.visible and not game.cards.earth.visible, "Original maps retain their element sets")

	# --- speed steps --------------------------------------------------------
	new_game("verdant", false)
	game.model.gold = 600
	game.model.build_at(open_point(game.model, "fire"), "fire")
	check(game.speed == 1.0, "A run starts at normal speed")
	var seen: Array = []
	for _step in range(4):
		game._toggle_speed()
		seen.append(game.speed)
	check(seen == [2.0, 4.0, 0.5, 1.0], "Speed cycles 1x, 2x, 4x, 0.5x and back")
	game._toggle_speed()
	game._refresh()
	check(game.speed_button.text == "Speed 2x", "Whole speeds read without a decimal")
	game._toggle_speed()
	game._toggle_speed()
	game._refresh()
	check(game.speed_button.text == "Speed 0.5x", "The half-speed step keeps its decimal")

	# --- the endless offer lives on the victory screen ----------------------
	new_game("verdant", false)
	check(buttons_in(game.overlay).is_empty(), "No overlay while playing")
	game._show_map_select()
	await process_frame
	for button in buttons_in(game.overlay):
		check(not button.text.to_lower().contains("unlimited"),
			"The map chooser no longer offers endless")
	new_game("verdant", false)
	game._show_result(true)
	var offer = button_labelled(game.overlay, "Continue")
	check(offer != null, "Winning offers the endless continuation")
	check(button_labelled(game.overlay, "Play again") != null, "Winning still offers a replay")
	new_game("verdant", false)
	game._show_result(false)
	check(button_labelled(game.overlay, "Continue") == null, "Losing does not offer endless")

	# --- heartstone: whole silhouette, own text, Last Stand -----------------
	new_game("verdant", false)
	var heart_base: Vector2 = game.board.map.path[-1] + Vector2(-12, -16)
	click_board(heart_base + Vector2(0, -95))
	check(game.selected_heart, "The gem tip selects the Heartstone")
	game._deselect()
	click_board(heart_base + Vector2(0, 20))
	check(game.selected_heart, "The plinth selects the Heartstone too")
	game._deselect()
	click_board(heart_base + Vector2(-50, -10))
	check(game.selected_heart, "So does its left edge")
	check(not game.labels.tower_info.text.contains(Data.map_of("verdant").blurb),
		"The Heartstone panel describes the Heartstone, not the map")
	check(game.labels.tower_info.text.to_lower().contains("last stand"),
		"The panel mentions Last Stand")
	check(game.upgrade_button.visible and game.upgrade_button.disabled,
		"Last Stand is shown but locked before its wave")
	check(game.model.unlock_wave("last_stand") < game.model.wave_limit, "Last Stand unlocks before the last wave")
	game.model.wave = Data.LAST_STAND.unlock
	game.model.gold = Data.LAST_STAND.cost
	game._refresh()
	check(not game.upgrade_button.disabled, "Last Stand unlocks at its wave")
	game.upgrade_button.pressed.emit()
	check(game.model.last_stand, "The upgrade button buys Last Stand")
	game._refresh()
	check(not game.upgrade_button.visible, "Once bought it is no longer offered")

	# --- tutorial -----------------------------------------------------------
	game.muted_briefings.clear()
	game._start_tutorial()
	check(game.model.tutorial, "Tutorial button starts a tutorial run")
	check(game.model.wave_limit == Data.TUTORIAL_WAVES, "The tutorial is five waves")
	check(game.model.map_id == Data.TUTORIAL_MAP, "The tutorial runs on the easy map")
	check(game.labels.wave.text.ends_with("%02d" % Data.TUTORIAL_WAVES), "Wave counter shows 05")
	# The coach walks the player through it and moves on when they act.
	check(game.coach_panel.visible and game.tutorial_step == 0, "The tutorial opens with its coach")
	check(game.coach_button.text == "Got it", "An explanation step waits for the player")
	game.coach_button.pressed.emit()
	check(game.tutorial_step == 1 and game.coach_title.text == "Read the briefing", "Got it moves to the next step")
	while not game.intro_queue.is_empty():
		game._dismiss_enemy_intro()
	check(game.coach_title.text == "Choose a tower", "Closing the briefing completes that step")
	game._select_element("fire")
	check(game.coach_title.text == "Build beside the road", "Picking Fire completes that step")
	game.model.build_at(open_point(game.model, "fire"), "fire")
	game._refresh()
	check(game.coach_title.text == "Start the wave", "Building completes that step")
	var at_step: int = game.tutorial_step
	game.coach_button.pressed.emit()
	check(game.tutorial_step == at_step + 1, "An action step can be skipped")
	check(game.coach_panel.visible, "The coach stays up during the tutorial")
	new_game("verdant", false)
	check(not game.coach_panel.visible, "A normal run has no coach")
	game._start_tutorial()
	check(game.tutorial_step == 0, "A new tutorial starts from the first step")
	var recorded = game._record("verdant").wins
	game.model.score = 99999
	game._show_result(true)
	check(game._record("verdant").wins == recorded, "A tutorial win is not recorded")
	check(game._record("verdant").score != 99999, "A tutorial score is not recorded")

	# --- a real win is recorded, per map ------------------------------------
	new_game("tidal", false)
	var wins_before = game._record("tidal").wins
	game.model.score = 4242
	game._show_result(true)
	check(game._record("tidal").wins == wins_before + 1, "A campaign win is recorded for its map")
	check(game._record("tidal").score >= 4242, "A campaign score is recorded for its map")
	check(game._record("verdant").score != 4242, "Scores do not leak between maps")

	# --- returning to the title ---------------------------------------------
	game._show_title()
	check(
		game.model.state == "menu" and game.pause_button.disabled,
		"Returning to the menu stops the game"
	)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.settings_path))
	game.queue_free()
	game = null
	await create_timer(0.12).timeout
	print("INTERFACE RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
