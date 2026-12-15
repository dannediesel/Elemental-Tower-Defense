# Elemental Tower Defense

A 2D tower defense game built in Godot. Protect the Heartstone with six elements
across six maps and four difficulties.

---

## Play in your browser

**[Launch Elemental Tower Defense](https://dannediesel.github.io/Elemental-Tower-Defense/)** · [Controls](#controls) · [Maps](#the-maps)

Use a desktop browser with WebGL 2 and a mouse. The first download includes the Godot engine and game data. For a first run, choose **Play** and start on **Verdant Pass**. Place a Fire tower near a bend, then press **Space** to start the first wave.

GitHub Actions exports the game with Godot 4.7.2 and publishes it to GitHub Pages when game files change.

## Play on Windows

**[Download Elemental Tower Defense for Windows (64-bit, ZIP, 39 MB)](https://github.com/dannediesel/Elemental-Tower-Defense/releases/download/v1.0.0/ElementalTowerDefense-Windows-x64.zip)**

Extract the ZIP file and run `ElementalTowerDefense.exe`. No Godot installation is required.

## Run from source with Godot

1. Install **Godot 4.4 or later**, the standard version - .NET is not required.
   Download: https://godotengine.org/download/
   (The project file was last saved with Godot 4.7.)
2. In the Godot project manager, choose **Import**.
3. Select `ElementalTowerDefense/project.godot` and open the project.
4. Press **F5** to run.
5. Click **Play** and choose a map. Scroll between maps with the arrows, the mouse wheel or the left/right keys.

Everything the game needs is in the repository. No plugins, accounts, servers
or external assets.

## How the game works

Enemies enter at a gate and walk a fixed road toward your base - the
**Heartstone**. On most maps it waits at the far end of the road; on Twin Gates
it stands in the middle and enemies come from two gates. Your job is to destroy
them before they arrive.

- Every map starts with 20 health. Starting gold depends on the map: Verdant **180 G**, Quarry **185 G**, Tidewrack **190 G**, Archipelago **200 G**, Stormbreak **300 G**, Twin Gates **320 G**.
- Every enemy you kill pays out gold. Clearing a wave pays a bonus.
- Every enemy that reaches the Heartstone costs you health. Ordinary enemies
  cost 1, Golems cost 3, the boss costs 10.
- At 0 health you lose. Survive every wave of a map (15 to 30 depending on the map) to win a campaign, then choose **Continue — unlimited rounds** to keep your defense and resources.

Build on the **marked stone pads**, or select an element and click a clear spot
off the platforms. Ground towers need dry land; Water towers need a lake.
Towers cannot overlap or block the road or Heartstone. A tower shoots automatically at the enemy furthest along the path within its
range. **Earth is aimed manually:** choose a point within its range and it automatically sends shockwaves into that area when enemies enter. The decisions are *which* element, *where*, and
whether to buy another tower or upgrade one you already have.

## Your first minute

1. Click a free stone pad near the path to mark the build site.
2. Click a glowing element card on the right (or press `1` for Fire) to build there.
3. Press **Space** to start wave 1.
4. Watch where enemies survive longest - that's where your next tower goes.

## The maps

| Map | Difficulty | Waves | What's different |
| --- | --- | --- | --- |
| **Verdant Pass** | Easy | 15 | A forest trail with Fire, Ice and Lightning. Also hosts the tutorial |
| **Shattered Quarry** | Medium | 18 | The same three elements in a stone quarry, plus the Quake Rune from wave 4 |
| **Tidewrack Hollow** | Hard | 20 | A flooded hollow that adds Water, with a lake and a bridge |
| **Drowned Archipelago** | Hard | 20 | Open sea: Water towers go anywhere, ground towers only on the islands |
| **Stormbreak Ridge** | Extreme | 30 | All six elements on a short mountain route, with shielded elites |
| **Twin Gates** | Extreme | 30 | The Heartstone in the middle and enemies from two gates; only bosses are shielded |

Maps unlock a whole difficulty at a time: win any map of one difficulty and
every map of the next one opens. Locked maps still show in the chooser with a
padlock. Before each wave on Twin Gates, the gates that wave will use pulse.

Each map keeps its own campaign best score and win count, plus separate endless
score and wave records (shown in the map card tooltip). The tutorial records nothing.

**Unlimited rounds** can be enabled in the map chooser or after a campaign win.
After wave 15, waves are generated with increasing health, army size and spawn
pressure; speed also rises up to a cap. Every fifth wave brings bosses. Army sizes
are bounded to keep long runs manageable, while enemy health keeps growing.
Continuing preserves your towers, support items, gold, health and Earth targets.

A small **enemy briefing** appears before the first wave featuring each enemy
type. It names the enemy and suggests a counter. **Ready** dismisses it; several
new types are shown one at a time. Autostart waits until you finish reading.
You can also start the wave manually when prepared.

## The elements

| Element | Cost | Unlocks | What it does |
| --- | --- | --- | --- |
| **Fire** | 80 G | Wave 1 | High damage, then burns for 5 damage/s over 3 seconds |
| **Ice** | 100 G | Wave 2 | Low damage, but slows movement by 45% for 2 seconds |
| **Lightning** | 135 G | Wave 4 | Chains to 3 nearby enemies and briefly stuns them |
| **Water** | 90 G | Hard and Extreme maps | Barely hurts on its own — it soaks enemies for the other elements |
| **Air** | 110 G | Extreme maps only | Gusts damage groups and push enemies backward along the route |
| **Earth** | 140 G | Extreme maps only | Shockwaves deal 48 damage to every enemy in a chosen area, bypassing armor |

**Water is a support tower**, placed on lake platforms or freely within a lake. Soaking changes
what everything else does to that enemy:

| Element hits a soaked enemy | Result |
| --- | --- |
| **Lightning** | 1.6× damage, and the chain reaches further — soaked ranks conduct |
| **Ice** | Freezes it solid and stops it dead, instead of just slowing it |
| **Fire** | Boils the soak off — normal damage, but no burn, and the soak is wasted |

That last one is the trade-off: fire and water work against each other, so on the
hard map you have to decide which stretch of path belongs to which pair.

**Air** pushes enemies back 65 path units (85 / 105 when upgraded), including
around corners. Heavy enemies resist the push. A 0.9-second recovery prevents
multiple gusts from pushing the same enemy repeatedly at once.

**Earth** enters aim mode as soon as you build it. Click within the range ring to
set a target; the preview circle shows the entire damage area. Its radius grows
from 82 to 106 with upgrades. Select an Earth tower and press **T** or **Set target**
to move the area, including during a wave. Right-click or Escape cancels aiming
and keeps the previous target. Each tower keeps its own target and reload timer;
a tower with no target waits until you aim it.

Each tower can be upgraded **twice**, to level 3. Upgrades raise damage and
range and shorten the reload time. Selling a tower refunds **70%** of
everything you've spent on it, so repositioning early is cheap.

## Fusion

Late on the Hard and Extreme maps (wave 14 and wave 18), and on every map once
a run continues into unlimited rounds, two towers can be **fused** into one.

- Both towers must be **level 3**, of **different elements** that have a
  reaction together, and stand close to each other.
- Select one, press **Fuse** (280 G), then click the glowing partner.
- The fused tower strikes with both elements in every shot, so it sets off
  their reaction on its own. It reaches as far as the longer-ranged of the two
  and deals about 10% more damage than the pair did.
- It stands where the first tower stood; a fusion with Water always stays on
  the Water tower's spot. A fusion with Earth is aimed by hand like Earth.
- **Ascend** (900 G) is its one upgrade: slightly stronger, and its hits ignore
  elemental immunities. It is priced for unlimited rounds.

Every pair of elements fuses, fifteen in all. Eleven perform the pair's
reaction. The other four pairs (Fire + Earth, Ice + Air, Air + Earth,
Lightning + Earth) have no reaction as separate towers, so their fusions get
an effect of their own that only the fused tower has: Eruption burns the
blast, Blizzard slows the whole gust, Sandstorm throws the blast back and
Thunderquake stuns it. These break shields like any reaction. The Field guide
lists the fusions you have made.

## Support items — playable experiment

| Item | Cost | Placement and effect |
| --- | --- | --- |
| **Ember Beacon** (`7`) | 120 G | Place near a cluster of towers. Towers within 150 units deal **25% more damage**, including burns. Permanent; overlapping auras do not stack. |
| **Frost Snare** (`8`) | 65 G | Place on or near the road. Each burst slows every enemy within 58 units by **60% for 3 seconds**. Has **3 bursts**, with a **5-second reload**, then disappears. |
| **Quake Rune** (`9`) | 80 G | Place on the road. When an enemy steps on it, it shakes for 4 seconds, dealing Earth damage that ignores armor to everything nearby, then crumbles. Medium, Hard and Extreme maps. |

Both can be placed freely, including on the road, with space left around towers,
other support items and the Heartstone. The placement preview shows the radius.
Click a placed item to see its effect and sell it; used snares refund less as their
charges run out. A golden ring marks towers within a Beacon aura.

Try a Beacon beside Fire and Earth, and a Snare in Earth's target area. Air can
push escaped enemies back into that area. This trades gold between permanent
tower strength and temporary control of a dangerous stretch of road.

## The enemies

| Enemy | Character | How to handle it |
| --- | --- | --- |
| **Wisp** | The standard enemy | Anything works |
| **Runner** | Fast, low health | Slow it with ice so your towers get more shots |
| **Swarm** | Small, weak, arrives in crowds | Lightning chains through the group |
| **Golem** | Slow, very tough | Sustained fire damage wears it down |
| **Ancient** | The final boss on Verdant and Shattered Quarry, and a mid-map boss on the hard maps | Everything you have, at once |
| **Gale Raider** | Faster and tougher than a Runner; leaks 2 health | Ice and Air buy time for your damage towers |
| **Iron Sentinel** | Blocks 35% damage, resists 75% knockback; leaks 4 health | Earth shockwaves bypass its armor |
| **Thorn Mender** | Regenerates 2.5% of maximum health per second | Fire stops regeneration while it burns |
| **Storm Colossus** | Armored final boss on Stormbreak, resists 85% knockback; leaks 15 health | Upgrade Earth and keep moving its targets as the boss advances |

Enemy health compounds every wave, and the harder maps start higher and grow
faster. A defense that was comfortable at wave 5 will not hold at wave 12
without upgrades.

## Controls

| Action | Mouse | Keyboard |
| --- | --- | --- |
| Select an element | Click the tower card | `1`–`6` |
| Place a tower | Select a free stone pad, then click a glowing element card | `1`–`6` after selecting a pad |
| Place a support item | Click **Beacon** or **Snare**, then a location | `7` / `8` |
| Aim / retarget Earth | **Set target**, then click inside range | Select Earth, then `T` and click |
| Select / deselect a tower | Click the tower; click it again to deselect | - |
| Upgrade selected tower | **Upgrade** button | `U` |
| Sell selected tower | **Sell** button | - |
| Start the next wave | **Start wave** button | `Space` |
| Pause / resume | Play/pause icon | `P` |
| Open settings | Gear icon beside play/pause | - |
| Cancel a tower selection | Right-click | `Esc` |
| Pause (when nothing is selected) | - | `Esc` |
| Toggle 1x / 2x speed | **Speed** button | `F` |
| Sound on / off | **Sound** button | `M` |

Clicking empty space in the right-hand information panel preserves your selection.
The selected pad stays marked while you choose. Elements that fit its terrain,
are unlocked, and are affordable glow in the sidebar. You can also select an
element first, then hover a pad to preview the tower and its range before clicking.

## Tips

- **Cover a bend, not a straight.** Enemies spend longer inside a tower's range
  where the path turns back on itself.
- **Ice is a force multiplier.** Slowed enemies stay inside your fire towers'
  range longer - the two elements are worth more together than apart.
- **Upgrade rather than sprawl.** A level 3 tower on a good pad usually beats
  two level 1 towers on mediocre ones.
- **Read the wave hint.** The text below the map title explains what is coming, so
  you can build for it rather than react to it.
- **You can build during a wave.** Gold earned mid-wave is spendable
  immediately.

## Settings and progress

The gear icon opens Settings and pauses the round while the menu is open.
Closing Settings restores whether the round was running or already paused.
Settings lets you toggle sound effects, music and enemy health bars, view all
shortcuts under Controls, restart or return to the title screen. Your settings and each map's
best score and win count are saved locally between sessions.

An in-progress campaign is **not** saved when you quit - each run is played in
one sitting.

## Repository layout

```
ElementalTowerDefense/
├── scripts/        game_data, game_model, board_view, main, sound_bank
├── scenes/         main.tscn
├── assets/audio/   sound effects and ambient loop
├── tests/          headless rule and interface tests
├── docs/           game plan, code guide, validation notes
```

Built in **Godot 4 / GDScript**. The game rules live in a simulation layer
independent of rendering, so full campaigns can be played headlessly in tests.

Run the test suites from the `ElementalTowerDefense/` folder:

```sh
godot --headless --path . --script res://tests/test_game.gd
godot --headless --path . --script res://tests/test_interface.gd
godot --headless --path . --script res://tests/test_ridge_campaign.gd
godot --headless --path . --script res://tests/test_expansion.gd
```

## Documentation

- [`docs/GAME_PLAN.md`](ElementalTowerDefense/docs/GAME_PLAN.md) — game plan and design decisions
