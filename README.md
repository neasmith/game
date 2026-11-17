# Squad vs Slime

The game from those fake mobile ads, made for real — and made honest.

Lead a crowd of soldiers down the road. They shoot on their own; you drag them left and right. Enemies run at you, and so do things that make your crowd bigger or stronger — but taking them costs firepower and position. Two modes, a shop between runs, no ads.

> This is the `experiment/full-game` branch: a complete version built end to end as an experiment. The `main` branch holds the step-by-step prototype.

<p>
  <img src="docs/screenshots/menu.png" width="190" alt="Menu">
  <img src="docs/screenshots/lanes.png" width="190" alt="Three lanes">
  <img src="docs/screenshots/road.png" width="190" alt="One road">
  <img src="docs/screenshots/shop.png" width="190" alt="Shop">
  <img src="docs/screenshots/results.png" width="190" alt="Results">
</p>

## Principles

- **No ads, no tracking, no third-party SDKs.** No cookie banner, nothing to consent to.
- **No paywalls and no walls.** Coins are earned only by playing, and the next level of any shop upgrade costs about one to three runs. Upgrades help, but enemies grow exponentially, so skill still decides how far you get.
- **If you lose, it is because of how you played.** It is hard on purpose: danger starts in the first minute, and without upgrades even a good run lasts two to three minutes.
- **Easy to start, hard to master.**

## Modes

### Three lanes

| Lane | What comes | What you do |
|---|---|---|
| Left (green) | Growth gates. They start negative. | Shoot a gate to raise its number up to its max, then step in to add soldiers. |
| Middle | Enemies | Don't let them through: each one that reaches the crowd takes soldiers. |
| Right (amber) | Crates with the reward shown on top | Break the crate, then step in to collect: fire rate, damage, spread or reinforcements. |

Gates and crates cost firepower: each one takes at least a second (gate) or three seconds (crate) of your whole crowd's fire, and crates get pricier with every upgrade you own. You can't take everything.

### One road

- No walls: enemies and rows of doors come across the whole road.
- A row has two or three doors side by side, with no gaps. **Each part of the crowd gets what its own door gives**: +N, ×2, −N or ÷2. A wide crowd splits between doors.
- **Shooting a door always helps you**: a good door gets wider, a bad one narrower. Enemies walk in front of the doors and catch your bullets first.
- **Weapon-upgrade doors start locked**, with a number on them like a crate. Shoot the lock off, then lead at least half the crowd through.
- **×2 is a boss reward.** After each boss, the next row has ×2 and +N and no bad doors. The ×2 has a cap written on it, so the crowd can't outgrow the enemies for good.

## The crowd

- Soldiers stand in a loose heap, not in ranks: each one keeps its place in a sunflower spiral and follows it on a spring with its own stiffness, so the crowd stretches and jostles when it moves.
- Up to 180 soldiers are drawn in three lanes and 360 on the road; beyond that each one stands for several. The camera pulls back as the crowd grows.
- The whole crowd is one merged low-poly model in one `MultiMesh` — one draw call. The running animation runs in a vertex shader; the CPU only moves the points.
- Fire comes from the whole crowd, up to 240 bullets a second; beyond that each bullet carries more damage.

## Enemies and waves

- **Normal; fast** (zigzags); **heavy** (pops into three); **jumper** (crawls, then leaps); **charger** (slow, then rushes when close); **brood mother** (drops fast ones as it walks); and a crowned **boss** at the end of every third wave.
- Waves have names. The first nine come in a fixed order so new enemies arrive one at a time: Mixed, Swarm, Lines, Chargers, Heavy, Jumpers, Pincer, Brood, Wall. After that they are shuffled.
- Enemies get 62% tougher every wave (75% on the road) and 5% faster; the road itself speeds up 3% a wave.
- The boss's health scales with your firepower. A boss that gets through takes soldiers by the health it has left, so it usually ends the run.

## Progression

- **Coins:** 1 per 10 m and 15 per boss, plus 10% per Income level.
- **Shop:** Squad (+2 soldiers at the start per level), Fire rate (+6%), Damage (+8%), Income (+10%). Ten levels each; prices grow by about 38% a level.
- **Records** are kept per mode. A golden line on the road shows where your record is, so you can see it coming.

## Tech

- Godot 4.7.2 (standard build), GDScript, Mobile renderer, portrait, one finger
- Everything is drawn from primitives in code — no 3D models, no textures except SVG icons
- Crowd, bullets, enemies and particles are rendered with `MultiMesh`; bullet hits use a per-lane grid
- UI is built in code; the camera adapts to the screen's aspect ratio; the HUD respects the notch
- Sounds and music are synthesized by a script — no samples

## Project structure

```
scenes/main.tscn          main scene: sky, fog, sun, camera
data/balance.tres         balance numbers for three lanes, editable in the Inspector
data/balance_road.tres    balance numbers for the one-road mode
scripts/game.gd           modes, states, waves, events, coins, wiring between systems
scripts/balance.gd        balance resource definition
scripts/meta.gd           coins and the shop between runs
scripts/geo.gd            road geometry for both modes
scripts/style.gd          palette, fonts, shared materials
scripts/save_data.gd      records per mode, coins, shop levels, settings (user://save.cfg)
scripts/world/squad.gd    the crowd: formation, springs, firing, upgrades, shader
scripts/world/bullets.gd  bullets and hits
scripts/world/enemies.gd  enemies: spawning, movement, splitting, boss, rendering
scripts/world/lanes.gd    growth gates and upgrade crates (three lanes)
scripts/world/doors.gd    rows of doors (one road)
scripts/world/scenery.gd  scrolling road for both modes, curbs, trees, bushes, rocks
scripts/world/effects.gd  particles, puddles, floating text, camera shake
scripts/audio/sound.gd    sound effects and music with a muffled menu mix
scripts/ui/game_ui.gd     menu, mode switch, shop, HUD, pause, results, hints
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
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,smart,human 8
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- smart,human 8 mode=road meta=5
```

`mode=road` picks the one-road mode, `meta=N` sets every shop upgrade to level N, and any balance number can be overridden: `enemy_hp_growth=1.5`.

Median life, 8 runs each:

| Style | What it does | 3 lanes, shop 0 / 5 / 10 | Road, shop 0 / 5 / 10 |
|---|---|---|---|
| idle | stands in the middle | 30 / 50 / 57 s | 34 / 52 / 55 s |
| fighter | only shoots the nearest enemy | 55 / 115 / 117 s | 119 / 190 / 223 s |
| human | plays like smart, with a 0.3 s reaction, a slower finger and aim error | 56 / 204 / 237 s | 128 / 196 / 251 s |
| smart | fights, grows, powers up, picks the best door; instant reactions | 169 / 245 / 261 s | 130 / 213 / 250 s |

`trace` mode prints a single run wave by wave — squad size, firepower, pressure (enemy health arriving per second of full fire), soldiers lost, upgrades and where the fire went:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- trace human 1001 mode=road
```

## Sound

All sounds and the music loop are generated by `tools/gen_audio.py` (numpy + scipy + ffmpeg):

```
python3 tools/gen_audio.py
```

## Credits and licences

- Code, icons, app icon, sounds and music: made for this project.
- Fonts: [Russo One](https://fonts.google.com/specimen/Russo+One) by Jovanny Lemonad and [Rubik](https://fonts.google.com/specimen/Rubik) by the Rubik Project Authors, both under the SIL Open Font License 1.1 (see `assets/fonts/`).
