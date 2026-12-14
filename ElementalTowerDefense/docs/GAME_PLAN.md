# Elemental Tower Defense - Game Plan

**Course:** TDDD23, Linköping University
**Project members:** Daneyal Abdul (danab572), Dennis Johansson (denjo163)
**Revision 2** - updated in response to feedback on the initial plan.

---

## What changed in this revision

The feedback on our first plan raised four points. All four changed decisions in
the design, not just the wording:

| Feedback | Our response |
| --- | --- |
| "Classic TD, must be polished and perfect" | Scope narrowed to one map and three towers so effort goes into execution, not feature count. |
| "Remember also not to be too slow. Players will want to move forward fast in the beginning." | Element unlocks pulled earlier (ice wave 2, lightning wave 4) and the opening waves shortened. |
| "Perhaps it's not so important to see the individual enemy's progress bar, but rather that the flow of enemies is being affected by the damage." | Per-enemy health bars are no longer the primary damage feedback. Damage is now read at the level of the group. Bars become an optional setting. |
| "Large effects may be better than individual progress bars, effects on the mass rather than the individual, more of an overlay effect than an individual effect." | Combat visuals move from per-entity decorations to region and cluster overlays. |

The board-size question raised in the feedback is answered explicitly in
*Board and camera* below.

---

## Game idea

Elemental Tower Defense is a 2D tower defense game where the player protects a
base from waves of enemies moving along a fixed path. The
player earns gold by defeating enemies and spends it placing and upgrading
towers.

Three elemental tower types form the core mechanic:

- **Fire:** high damage, applies burning damage over time.
- **Ice:** lower damage, slows enemies.
- **Lightning:** lower single-target damage, chains to several nearby enemies.

Enemy types (normal, fast, swarm, tank, boss) differ enough that no single
element answers everything, which is what pushes the player to combine tower
types and think about placement.

The inspiration is Bloons Tower Defense. The elemental system and the
progression structure are what make it our game rather than a clone.

---

## Board and camera

**Decision: one fixed board, fully visible, no scrolling or zooming.**

The
player never spends time navigating, so reading the board costs nothing, and we
give up the challenge that comes from managing a camera.

Practically: the play area is a single screen at 1440x900, with the board on the
left and a fixed control panel on the right. The path is a fixed route with a
set number of marked build sites, so the player's attention stays on *what* to
build and *where*, never on *where am I looking*.

---

## Progression and pacing

The first plan introduced the elements too gradually. Revised pacing:

| Waves | What is new | What the player should learn |
| --- | --- | --- |
| 1 | Fire, slow basic enemies, short wave | The loop: place, kill, earn |
| 2 | Ice unlocks, fast enemies appear | Speed is a problem, slowing is an answer |
| 3 | Mixed normal + fast | Two elements in combination |
| 4 | Lightning unlocks, first dense swarm | Groups are a problem: chaining is an answer |
| 5-7 | Tanks, mixed compositions | Experiment with upgrades |
| 8-12 | Varied combinations | Committing to a strategy |
| 13-14 | Everything at once | Reading which element is under-covered |
| 15 | Boss with escorts | Full combination under pressure |

The principle: every one of the first four waves gives the player something
new. No wave in the opening exists only to be survived. The player should
reach the full toolkit early and spend the bulk of the game getting better with
it, rather than waiting for it.

We keep the total at roughly 15 waves. A full run should be short enough to
replay, because replaying with a different build order is where the strategy
actually lives.

---

## Game tech

Godot Engine with GDScript. Godot gives us 2D rendering, audio, UI, particles
and scene management without additional dependencies, and exports to both
desktop and web.

The simulation (economy, waves, targeting, damage, win/loss) is kept independent
of rendering, so the full campaign can be run and tested headlessly. Rendering
and input react to the simulation rather than driving it. 

---

## Scope

**In scope:** one map, three tower types with three levels each, five enemy
types, roughly 15 waves, main menu, pause, win and loss states, local best
score, sound effects and ambient music.

**Out of scope for this project (future addings):** multiple maps, more tower types, tower targeting modes, save/resume of an
in-progress run, more enemy types, different dificulties.
