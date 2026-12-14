extends "res://tests/test_interface.gd"

const Model = preload("res://scripts/game_model.gd")

func open_point(model, element: String) -> Vector2:
	for y in range(145, 775, 35):
		for x in range(60, 1060, 35):
			var point = Vector2(x, y)
			if model.placement_error(point, element).is_empty():
				return point
	return Vector2.INF


func run() -> void:
	test_endless_rules()
	test_free_placement()
	test_supports()
	game = load("res://scenes/main.tscn").instantiate()
	game.settings_path = "user://expansion_test_%d.cfg" % OS.get_process_id()
	root.add_child(game)
	await process_frame
	await test_new_ui()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.settings_path))
	game.queue_free()
	game = null
	await create_timer(0.12).timeout
	print("EXPANSION RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func test_endless_rules() -> void:
	var model = Model.new()
	model.new_game("verdant", false, true)
	check(model.unlimited, "Unlimited is selected before starting a run")
	model.build_at(open_point(model, "fire"), "fire")
	model.wave = 15
	check(model.start_wave() and model.wave == 16, "Unlimited starts wave 16")
	check(not model.pending.is_empty(), "Procedural waves have enemies")
	var first = model.spawn_enemy("normal")
	model.wave = 17
	var next = model.spawn_enemy("normal")
	check(next.max_hp > first.max_hp and next.speed > first.speed, "Endless health and speed scale each round")
	model.pending.clear()
	model.enemies.clear()
	model.tick(0.01)
	check(model.state == "build", "Clearing an endless wave returns to preparation")
	check(model.start_wave() and model.wave == 18, "Endless can advance repeatedly")
	var total = 0
	for group in model.wave_data(10000).groups:
		total += group[1]
		check(group[2] >= 0.1, "Late waves keep a bounded spawn rate")
	check(total <= 500, "Endless army size remains bounded for performance")
	model.new_game("ridge", true, true)
	check(not model.unlimited and model.wave_limit == 5, "Tutorial remains a five-wave lesson")
	model.new_game("ridge")
	model.gold = 1000
	model.build_at(open_point(model, "earth"), "earth")
	model.set_earth_target(0, model.at(160))
	model.wave = 15
	model.state = "won"
	var gold = model.gold
	var tower = model.tower_at(0)
	check(model.continue_endless(), "A won campaign can continue")
	check(model.gold == gold and model.tower_at(0) == tower and tower.aim != null, "Continue preserves gold, defense and aim")
	check(model.start_wave() and model.wave == 16, "Continued campaign begins at wave 16")
	check(not model.continue_endless(), "Continue cannot duplicate a running wave")


func test_free_placement() -> void:
	var model = Model.new()
	model.new_game("ridge")
	# Stormbreak opens earth on wave 2 and the supports later still, so the
	# placement fixtures jump past the schedule rather than testing it here.
	model.wave = 8
	model.gold = 2000
	var point = open_point(model, "earth")
	check(point.is_finite(), "Map offers valid free ground")
	var before = model.pads.size()
	var pad = model.build_at(point, "earth")
	check(pad >= before and model.tower_at(pad).element == "earth", "Towers can be built on open ground")
	check(model.gold == 1850 and model.pads[pad].get("free", false), "Free building charges once and stores a stable site")
	check(model.build_at(point, "fire") == -1, "Free towers cannot overlap")
	check(model.build_at(model.at(200), "fire") == -1, "Towers cannot block the road")
	check(model.build_at(Vector2(-50, 500), "fire") == -1, "Off-board construction is rejected")
	check(model.build_at(Vector2(NAN, 300), "fire") == -1, "Invalid coordinates are rejected")
	check(model.build_at(point, "water") == -1, "Water still requires water terrain")
	check(model.upgrade(pad), "Free towers can upgrade")
	check(model.set_earth_target(pad, point), "Free Earth towers can aim")
	model.paused = true
	check(model.build_at(open_point(model, "fire"), "fire") == -1, "Free building respects pause")
	model.paused = false
	check(model.sell(pad), "Free towers can be sold")
	var point2 = open_point(model, "fire")
	check(model.build_at(point2, "fire") == pad and model.pads.size() == before + 1, "Vacant free slots are reused without unbounded growth")
	model.new_game("tidal")
	model.wave = 8
	model.gold = 1000
	var water_point = open_point(model, "water")
	check(water_point.is_finite() and model.build_at(water_point, "water") >= 0, "Water towers can be placed freely within a lake")
	check(model.build_at(water_point, "fire") == -1, "Ground towers are still refused on the lake")


func test_supports() -> void:
	var model = Model.new()
	model.new_game("ridge")
	model.wave = 8
	model.gold = 2000
	var fire_pad = model.build_at(open_point(model, "fire"), "fire")
	var beside: Vector2 = model.pad_position(fire_pad) + Vector2(60, 0)
	var id = model.place_support(beside, "beacon")
	check(id >= 0, "A beacon can be placed next to a tower")
	check(is_equal_approx(model.tower_stats(model.tower_at(fire_pad)).damage, 27.5), "Beacon boosts damage by 25 percent")
	model.place_support(beside + Vector2(60, 0), "beacon")
	check(is_equal_approx(model.tower_stats(model.tower_at(fire_pad)).damage, 27.5), "Beacon effects do not stack")
	check(model.place_support(model.pad_position(fire_pad), "snare") == -1, "Supports cannot overlap a tower")
	check(model.place_support(beside, "beacon") == -1, "Supports cannot overlap each other")
	var snare = model.place_support(model.at(100), "snare")
	check(snare >= 0, "Snares can be placed directly on the path")
	var a = model.spawn_enemy("normal")
	var b = model.spawn_enemy("normal")
	a.distance = 100
	b.distance = 110
	model.tick_supports(0.01)
	check(a.slow == 0.4 and b.slow == 0.4, "Snare slows every enemy in its area")
	check(model.support_at(snare).charges == 2, "A group consumes only one snare charge")
	model.tick_supports(0.01)
	check(model.support_at(snare).charges == 2, "Snare respects its reload timer")
	check(model.support_sell_value(snare) < int(Data.SUPPORTS.snare.cost * Data.SELL_REFUND), "Used snare refund reflects remaining charges")
	model.tick_supports(5.0)
	model.tick_supports(5.0)
	check(model.support_at(snare).is_empty(), "A snare expires after three bursts")
	model.state = "wave"
	model.wave = 2
	var target = model.spawn_enemy("normal")
	target.distance = 440
	var hp: float = target.hp
	model.tick(0.001)
	check(is_equal_approx(target.hp, hp - 27.5), "The combat loop applies the beacon damage bonus")
	model.build_at(open_point(model, "ice"), "ice")
	target.slow_time = 3.0
	target.slow = 0.4
	model.attack(model.tower_at(0), target, model.tower_stats(model.tower_at(0)))
	check(target.slow_time == 3.0 and target.slow == 0.4, "Ice cannot shorten a stronger snare slow")
	check(model.sell_support(id), "Support items can be sold")
	model.new_game("verdant")
	check(model.supports.is_empty(), "New games reset support items")


func click_ui(point: Vector2) -> void:
	var event = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game._unhandled_input(event)


func test_new_ui() -> void:
	# A real save may have briefings hidden; this test needs all of them.
	game.muted_briefings.clear()
	game._new_game("ridge", false)
	# Stormbreak opens with Fire and Air, then the two enemies of wave one.
	check(game.enemy_intro_panel.visible and game.intro_queue.size() == 4, "Unlocked towers and new enemies are both briefed")
	check(game.enemy_intro_header.text == "NEW TOWER UNLOCKED" and game.enemy_intro_name.text == "Fire",
		"Towers are introduced before the enemies")
	check(game.seen.towers.has("fire") and game.seen.enemies.has("normal"), "Briefings fill in the field guide")
	game.model.build_at(open_point(game.model, "fire"), "fire")
	game.auto_start = true
	game._update_autostart(10)
	check(game.model.state == "build", "Briefing holds back autostart")
	game.enemy_intro_button.pressed.emit()
	check(game.enemy_intro_name.text == "Air", "Every tower that unlocks gets its own page")
	check(game.enemy_intro_mute.visible and game.enemy_intro_button.text == "Next (2 left)",
		"Each briefing offers Next and Don't show again side by side")
	game.enemy_intro_button.pressed.emit()
	check(game.enemy_intro_header.text == "PREPARE FOR A NEW ENEMY" and game.enemy_intro_name.text == "Wisp",
		"Briefing names the first new enemy")
	game.enemy_intro_button.pressed.emit()
	check(game.enemy_intro_name.text == "Runner", "Multiple new types are queued")
	game.enemy_intro_button.pressed.emit()
	check(not game.enemy_intro_panel.visible, "Ready dismisses the briefing")
	game._refresh()
	check(not game.enemy_intro_panel.visible, "The briefing is not repeated by HUD updates")
	game.model.wave = 1
	game.model.changed.emit()
	check(game.enemy_intro_name.text == "Earth", "A tower unlocking next wave is briefed first")
	game.enemy_intro_button.pressed.emit()
	check(game.enemy_intro_name.text == "Gale Raider", "Next wave previews a newly introduced elite")
	game._brief_support("snare")
	check(game.enemy_intro_header.text == "NEW SPECIAL UNLOCKED" and game.enemy_intro_name.text == "Frost Snare"
		and game.enemy_portrait.portrait_support == "snare", "Specials get an unlock popup with their own portrait")
	game._brief_enemy("raider")
	check(game.enemy_portrait.portrait_support.is_empty(), "An enemy briefing clears the special's portrait")
	game._open_guide()
	check(game.guide_open and game.model.paused, "The field guide pauses a run")
	game._show_guide("reactions", "")
	game._close_guide()
	check(not game.guide_open and not game.model.paused and not game.overlay.visible,
		"Closing the guide resumes where it left off")
	game._open_settings()
	game._record("verdant").score = 999
	game.seen.enemies["husk"] = true
	game._confirm_reset()
	check(game._record("verdant").score == 999, "Asking to reset changes nothing until confirmed")
	game._reset_progress()
	check(game._record("verdant").score == 0 and game.seen.enemies.is_empty(), "Reset wipes records and the field guide")
	check(game.settings_open, "Resetting returns to the settings screen")
	game._close_settings()
	game._toggle_pause()
	check(not game.enemy_intro_panel.visible, "Pause hides the briefing")
	game._toggle_pause()
	check(game.enemy_intro_panel.visible, "Resume restores the briefing")
	# Hiding a briefing moves on, and it is skipped when that wave is briefed again.
	check(game.intro_queue[0].key == "raider", "Fixture: the Gale Raider is being briefed")
	game.enemy_intro_mute.pressed.emit()
	check(game.muted_briefings.has("enemy:raider"), "Don't show again remembers the enemy")
	game.introduced_enemies.erase("raider")
	game.intro_wave = -1
	game._refresh()
	check(not game.intro_queue.any(func(e): return e.key == "raider"), "A hidden briefing is not shown again")
	check(game.seen.enemies.has("raider"), "A hidden briefing still counts for the field guide")
	game._restore_briefings("enemies", "")
	check(game.muted_briefings.is_empty(), "The field guide can bring hidden briefings back")
	game.muted_briefings["enemy:raider"] = true
	# The hints switch hides every briefing but still fills the field guide.
	game._set_hints(false)
	check(game.intro_queue.is_empty() and not game.enemy_intro_panel.visible, "Hints off clears waiting briefings")
	game.introduced_enemies.clear()
	game.seen.enemies.clear()
	game.intro_wave = -1
	game._refresh()
	check(game.intro_queue.is_empty(), "Hints off shows no briefings")
	check(not game.seen.enemies.is_empty(), "Hints off still fills the field guide")
	game._set_hints(true)
	game.muted_briefings.clear()
	while not game.intro_queue.is_empty():
		game._dismiss_enemy_intro()
	game.auto_start = false
	game.model.gold = 5000
	var seed_pad: int = game.model.build_at(open_point(game.model, "fire"), "fire")
	var seed_at: Vector2 = game.model.pad_position(seed_pad)
	click_board(seed_at)
	check(game.selected_pad == seed_pad, "A placed tower can be selected")
	click_ui(Vector2(1230, 580))
	check(game.selected_pad == seed_pad, "Empty info-panel space preserves tower selection")
	click_board(seed_at)
	check(game.selected_pad == -1, "Clicking the same tower deselects it")
	game.model.gold = 5000
	game._select_element("earth")
	var point = open_point(game.model, "earth")
	click_board(point)
	var pad: int = game.selected_pad
	check(pad >= 0 and game.aiming_earth, "UI places an Earth tower on open ground and opens aim mode")
	click_ui(Vector2(1230, 580))
	check(game.selected_pad == pad and game.aiming_earth, "Info-panel clicks also preserve aiming")
	click_board(point)
	check(game.selected_pad == -1 and not game.aiming_earth, "Clicking the same Earth tower cancels its selection and aim")
	# The snare opens on Stormbreak's wave four.
	game.model.wave = game.model.unlock_wave("snare") - 1
	game._select_support("snare")
	var laid: int = game.model.supports.size()
	click_board(game.model.at(100))
	check(game.model.supports.size() == laid + 1 and game.selected_support_kind == "snare",
		"Placing a snare keeps snare placement going")
	click_board(game.model.at(180))
	check(game.model.supports.size() == laid + 2, "A second snare goes down without picking it again")
	click_board(game.model.at(180), MOUSE_BUTTON_RIGHT)
	check(game.selected_support_kind.is_empty(), "Right-click ends snare placement")
	click_board(game.model.at(100))
	var id: int = game.selected_support_id
	check(id >= 0 and game.labels.tower_title.text == "Frost Snare", "Support placement opens its management panel")
	game.sell_button.pressed.emit()
	check(game.model.support_at(id).is_empty(), "Support sell button is connected")
	game._show_map_select()
	await process_frame
	var option = button_labelled(game.overlay, "Unlimited rounds")
	check(option != null, "Map chooser exposes the unlimited option")
	option.button_pressed = true
	button_labelled(game.overlay, "Play  ").pressed.emit()
	check(game.model.unlimited and game.labels.wave.text.ends_with("∞"), "Menu option starts unlimited mode with the correct counter")
	game.model.wave = 15
	game.model.build_at(open_point(game.model, "fire"), "fire")
	game._start_wave()
	check(game.model.wave == 16, "UI starts endless waves beyond fifteen")
	game._replay()
	check(game.model.unlimited and game.model.wave == 0, "Replay keeps the chosen mode")
	game._new_game("ridge", false)
	game.model.build_at(open_point(game.model, "earth"), "earth")
	game.model.wave = 15
	game.model.state = "won"
	game.model.score = 1234
	game._show_result(true)
	var wins: int = game._record("ridge").wins
	var proceed = button_labelled(game.overlay, "Continue")
	check(proceed != null, "Campaign victory offers unlimited continuation")
	proceed.pressed.emit()
	check(game.model.unlimited and game.model.wave == 15 and not game.overlay.visible, "Continue keeps the existing run")
	game.model.wave = 18
	game.model.score = 2345
	game.model.state = "lost"
	game._show_result(false)
	check(game._record("ridge").wins == wins and game._record("ridge").score == 1234, "Endless results do not overwrite campaign records")
	check(game._record("ridge").endless_wave == 18 and game._record("ridge").endless_score == 2345, "Endless results have separate records")
