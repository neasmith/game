# Squad vs Slime

The game from those fake mobile ads, made for real — and made honest.

Lead a squad down a three-lane road. Slimes pour down the middle lane; growth gates come down the left one, upgrade crates down the right one. Your squad shoots on its own; you drag it between lanes. Every second you choose: fight, grow, or power up.

> This is the `experiment/full-game` branch: a complete version built end to end as an experiment. The `main` branch holds the step-by-step prototype.

<p>
  <img src="docs/screenshots/menu.png" width="250" alt="Menu">
  <img src="docs/screenshots/gameplay.png" width="250" alt="Gameplay">
  <img src="docs/screenshots/results.png" width="250" alt="Results">
</p>

## Principles

- **No ads, no tracking, no third-party SDKs.** No cookie banner, nothing to consent to.
- **No paywalls and no grind.** All power is earned inside a run; nothing is bought between runs.
- **If you lose, it is because of how you played.** It is hard on purpose: a bot that stands still dies in about 40 seconds, one that only shoots lasts a minute, and good play lasts a few minutes. Danger starts in the first minute.
- **Easy to start, hard to master.**

## How it plays

| Lane | What comes | What you do |
|---|---|---|
| Left (green) | Growth gates. They start negative. | Shoot a gate to raise its number up to its max, then step in to add soldiers. |
| Middle | Slimes | Don't let them through: each one that reaches the squad takes soldiers. |
| Right (amber) | Crates with the reward shown on top | Break the crate, then step in to collect: fire rate, damage, spread, bomb or reinforcements. |

- **Every soldier shoots.** Up to 40 are drawn; beyond that each bullet carries more damage and gets bigger.
- **Slimes:** normal; fast (zigzags); heavy (pops into three); and a crowned **boss** at the end of every third wave.
- **Gates and crates cost firepower.** Each one takes a set amount of your squad's fire (at least a second for a gate and three for a crate, and crates get pricier with every upgrade you own). A big squad can't take everything for free: you choose what is worth it.
- **Waves** last 20 s and end with a short calm. Each wave has a flavour: mixed, swarm, heavy or lines. Slimes get 50% tougher every wave.
- The boss is always a real fight: its health scales with your squad's firepower. A boss that gets through takes soldiers like any slime, by the health it has left, so it usually ends the run.
- Score is distance; the best distance is saved on the device.

## Tech

- Godot 4.7.2 (standard build), GDScript, Mobile renderer, portrait, one finger
- Everything is drawn from primitives in code — no 3D models, no textures except SVG icons
- Squad, bullets, slimes and particles are rendered with `MultiMesh`; bullet hits use a per-lane grid
- UI is built in code; the camera adapts to the screen's aspect ratio; the HUD respects the notch
- Sounds and music are synthesized by a script — no samples

## Project structure

```
scenes/main.tscn          main scene: sky, fog, sun, camera
data/balance.tres         every balance number, editable in the Inspector
scripts/game.gd           states, waves, events, wiring between systems
scripts/balance.gd        balance resource definition
scripts/geo.gd            road geometry
scripts/style.gd          palette, fonts, shared materials
scripts/save_data.gd      record, stats and settings (user://save.cfg)
scripts/world/squad.gd    formation, firing, upgrades, running animation
scripts/world/bullets.gd  bullets and hits
scripts/world/enemies.gd  slimes: spawning, movement, splitting, boss, rendering
scripts/world/lanes.gd    growth gates and upgrade crates
scripts/world/scenery.gd  scrolling road, curbs, trees, bushes, rocks
scripts/world/effects.gd  particles, puddles, floating text, camera shake
scripts/audio/sound.gd    sound effects and music with a muffled menu mix
scripts/ui/game_ui.gd     menu, HUD, pause, results, hints
tools/balance_bot.gd      headless balance bot
tools/gen_audio.py        sound and music generator
assets/                   fonts, SVG icons, generated sounds
```

## How to run

1. Install Godot 4.7.2 (standard, not .NET).
2. Import `project.godot` and press Run (Cmd+B on Mac).
3. On a computer: drag with the mouse or use the arrow keys; Esc pauses, Space starts.
4. On iPhone: Project → Export → iOS → Export Project, open the Xcode project, Run.

## Balance bot

`tools/balance_bot.gd` plays the game faster than real time and reports how long each play style survives:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,left,right,smart,human 8
```

| Style | What it does | Median life |
|---|---|---|
| idle | stands in the middle | 43 s |
| right | stays in the crate lane | 20 s |
| left | stays in the gate lane | 30 s |
| fighter | only shoots slimes | 60 s |
| human | plays like smart, but with a 0.3 s reaction, a slower finger and aim error | 164 s (58–282) |
| smart | fights, grows and powers up with instant reactions | 251 s (200–294) |

Any balance number can be overridden for an experiment: `... -- smart 5 enemy_hp_growth=1.4 gate_max=6`.

`trace` mode prints a single run wave by wave — squad size, firepower, pressure (slime health arriving per second of full fire), soldiers lost, upgrades and where the fire went:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- trace human 1001
```

## Sound

All sounds and the music loop are generated by `tools/gen_audio.py` (numpy + scipy + ffmpeg):

```
python3 tools/gen_audio.py
```

## Credits and licences

- Code, icons, app icon, sounds and music: made for this project.
- Fonts: [Russo One](https://fonts.google.com/specimen/Russo+One) by Jovanny Lemonad and [Rubik](https://fonts.google.com/specimen/Rubik) by the Rubik Project Authors, both under the SIL Open Font License 1.1 (see `assets/fonts/`).
