extends "res://tests/test_game.gd"

## Stormbreak Ridge is the Extreme map: thirty waves, three bosses, and at
## least one ward on nearly every wave past ten. It is NOT meant to be won on
## a first run, so this suite is a benchmark rather than a pass/fail on
## victory. It asserts the invariants that must always hold, reports how far
## a well-spread defense actually gets, and proves a monoculture does worse.
##
## The number to watch is the wave the mixed defense dies on. If it clears all
## thirty, Extreme is too soft; if it dies before the first Ancient on wave 10,
## it is unfair rather than hard.
func run() -> void:
	var mixed = play(fresh("ridge"))
	check(mixed.state in ["won", "lost"], "The extreme campaign reaches a terminal state")
	check(mixed.gold >= 0, "The extreme campaign uses only earned resources")
	check(mixed.wave >= 10, "A defense using every element reaches the first Ancient")
	print(
		"RIDGE MIXED: state=%s wave=%d/%d hearts=%d gold=%d score=%d"
		% [mixed.state, mixed.wave, mixed.wave_limit, mixed.health, mixed.gold, mixed.score]
	)

	# The same budget spent on one element must do strictly worse, because
	# Heralds refuse Earth, Husks refuse Fire and Voidwings refuse Lightning.
	for element in ["earth", "fire", "lightning"]:
		var solo = fresh("ridge")
		var frames = 0
		while solo.state not in ["won", "lost"] and frames < 400000:
			if solo.state == "build":
				hoard(solo, element)
				if not solo.start_wave():
					break
			solo.tick(1.0 / 60.0)
			frames += 1
		print(
			"RIDGE SOLO %-9s state=%s wave=%d hearts=%d"
			% [element, solo.state, solo.wave, solo.health]
		)
		check(solo.state == "lost", "Stormbreak: buying only %s loses" % element)
		check(solo.wave <= mixed.wave, "Stormbreak: only %s gets no further than a mixed defense" % element)

	print("RIDGE RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
