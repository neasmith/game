# Last Fire (Последний огонь)

A night town overrun by rats. The last townsfolk walk the cobbled road with torches and lanterns, led by the lantern-keeper. They throw fire on their own; you drag the crowd left and right. Warm light is yours, cold dark belongs to the rats: the bigger the crowd, the wider its light, and rats slow down inside it.

Two endless modes, a shop between runs, no ads. "Last Fire" is the working title; the theme's own twist is still to come.

> This is the `experiment/full-game` branch: a complete version built end to end as an experiment. The `main` branch holds the step-by-step prototype.

<p>
  <img src="docs/screenshots/menu.png" width="190" alt="Menu">
  <img src="docs/screenshots/lanes.png" width="190" alt="Three lanes">
  <img src="docs/screenshots/road.png" width="190" alt="One road">
  <img src="docs/screenshots/shop.png" width="190" alt="Shop">
  <img src="docs/screenshots/results.png" width="190" alt="Results">
</p>

## The look

- **Palette** from the UI kit: night `#1a2b48`, black `#120f14`, teal `#2d818e`, ash `#69717d`, orange `#eb6113`, gold `#fda819`, candle `#ffdc71`, rust `#a23b29`.
- **Night:** moonlit sky, a gothic skyline with a bell tower, teal fog. Far away you only see the rats' yellow eyes — they glow through the fog.
- **Warm light:** a light over the crowd that grows with it; every torch and lantern flickers.
- **Lamps along the road are lit up to your record.** Past it they are dark, and your crowd lights each one as it walks by. Where your best run ended there are two braziers and a fallen lantern.
- **The town:** cobblestones, stone walls with lanterns between the lanes, half-timbered houses with lit windows, ruins with a candle inside, dead trees, small graveyards behind iron fences.
- Everything is low-poly and faceted, built from primitives in code. No textures except SVG interface art.

## Principles

- **No ads, no tracking, no third-party SDKs.** No cookie banner, nothing to consent to.
- **No paywalls and no walls.** Coins are earned only by playing, and the next level of any shop upgrade costs about one to three runs. Upgrades help, but enemies grow exponentially, so skill still decides how far you get.
- **If you lose, it is because of how you played.** It is hard on purpose: danger starts in the first minute, and without upgrades even a good run lasts two to three minutes.
- **Easy to start, hard to master.**
- **Inspired, not copied.** The gothic mood owes something to Darkest Dungeon, but nothing is taken from it: story, characters and art are our own.

## Modes

### Three lanes

| Lane | What comes | What you do |
|---|---|---|
| Left (cool stones) | Chapels with a stained-glass number. They start negative. | Shoot the glass to raise its number up to its max, then walk through to add people. |
| Middle | Rats | Don't let them through: each one that reaches the crowd takes people. |
| Right (warm stones) | Chests with the reward shown on top | Break the chest, then step in to collect: fire rate, damage, spread or reinforcements. |

Chapels and chests cost firepower: each one takes at least a second (chapel) or three seconds (chest) of your whole crowd's fire, and chests get pricier with every upgrade you own. You can't take everything.

### One road

- No walls: rats and rows of stained-glass doors come across the whole road.
- A row has two or three doors side by side, with no gaps. **Each part of the crowd gets what its own door gives**: +N, ×2, −N or ÷2. A wide crowd splits between doors.
- **Shooting a door always helps you**: a good door gets wider, a bad one narrower. A door that can't change any more lets your fire through, so rats can't hide behind it.
- **Rats don't come right behind a row of doors**: the crowd gets a moment to regroup.
- **Weapon-upgrade doors start locked**, with a number on them like a chest. Shoot the lock off, then lead at least half the crowd through.
- **×2 is the Rat King's reward.** After each king, the next row has ×2 and +N and no bad doors. The ×2 has a cap written on it, so the crowd can't outgrow the rats for good.

## The crowd

- Townsfolk of five kinds: a hood and a torch, a wide hat and a lantern, a cap and a crossbow, a tricorn and a musket, bare-headed with a pitchfork. Coats and hats come from a palette. In front walks the lantern-keeper in a rust cloak, holding his lantern high.
- People stand in a loose heap, not in ranks: each one keeps its place in a sunflower spiral and follows it on a spring with its own stiffness, so the crowd stretches and jostles when it moves.
- Up to 180 people are drawn in three lanes and 360 on the road; beyond that each one stands for several. The camera pulls back as the crowd grows.
- The whole crowd is one `MultiMesh` of one merged model that contains all five kinds; the shader hides the parts of the other kinds and paints the clothes. Running, swaying and flickering flames run on the GPU; the CPU only moves the points.
- Fire comes from the whole crowd, up to 240 sparks a second; beyond that each spark carries more damage.
- **Light:** the radius grows from 4.6 m to 13 m with the square root of the crowd. Inside it rats move at 60–85% speed (chargers don't care).

## Rats and waves

- **Normal; fast** (thin, zigzags); **fat** (pops into three); **jumper** (creeps low, then leaps); **charger** (slow, then rushes when close, glowing with rage); **cultist** (a hooded rat with a cold-fire staff that drops fast rats as it walks); and the **Rat King** — a heap of rats with tangled tails and a crown — at the end of every third wave.
- Rats run with moving legs and wiggling tails; their eyes glow and are not hidden by fog. Burned rats leave ash, sparks and a scorch mark.
- Waves have names. The first nine come in a fixed order so new rats arrive one at a time: Mixed, Swarm, Lines, Chargers, Fat, Jumpers, Pincer, Cultists, Wall. After that they are shuffled.
- Rats get 62% tougher every wave (75% on the road) and 5% faster; the road itself speeds up 3% a wave.
- The king's health scales with your firepower. A king that gets through takes people by the health it has left, so it usually ends the run.

## Progression

- **Candles** are the currency: 1 per 10 m and 15 per Rat King, plus 10% per Income level.
- **The shop:** Crowd (+2 people at the start per level), Fire rate (+6%), Damage (+8%), Income (+10%). Ten levels each; prices grow by about 38% a level.
- **Records** are kept per mode. The lamps along the road show how far your record reaches, and braziers mark the spot.

## Tech

- Godot 4.7.2 (standard build), GDScript, Mobile renderer, portrait, one finger
- Every 3D model is assembled in code from primitives by `MeshKit` into one mesh with vertex colors; UV carries tags (variant, glow, flame), so one shader can hide parts, light windows and flicker flames
- Faceted look: the shaders take the face normal from screen-space derivatives
- The cobblestones, ground and wall masonry are procedural shaders (Voronoi stones) that scroll with the distance travelled
- Crowd, sparks, rats and particles are rendered with `MultiMesh`; hits use a grid of narrow strips along the road
- UI is built in code from SVG art (chamfered buttons, panels, tiles, banner, boss bar) as nine-slice styles; the HUD respects the notch
- Sounds and music are synthesized by a script — no samples

## Project structure

```
scenes/main.tscn          main scene: night sky, fog, moonlight, camera
data/balance.tres         balance numbers for three lanes, editable in the Inspector
data/balance_road.tres    balance numbers for the one-road mode
scripts/game.gd           modes, states, waves, events, coins, wiring between systems
scripts/balance.gd        balance resource definition
scripts/meta.gd           coins and the shop between runs
scripts/geo.gd            road geometry for both modes
scripts/style.gd          palette, fonts, shared materials (stained glass, light pools)
scripts/save_data.gd      records per mode, candles, shop levels, settings (user://save.cfg)
scripts/world/mesh_kit.gd builds models from primitives; the shared faceted shader
scripts/world/squad.gd    the crowd: townsfolk, leader, light, formation, firing, upgrades
scripts/world/bullets.gd  fire sparks and hits
scripts/world/enemies.gd  rats, cultist, Rat King: spawning, fear of light, splitting, rendering
scripts/world/lanes.gd    chapels and upgrade chests (three lanes)
scripts/world/doors.gd    rows of stained-glass doors (one road)
scripts/world/scenery.gd  road, walls, lamps to the record, houses, trees, graves, skyline, moon
scripts/world/effects.gd  ash, sparks, scorch marks, floating text, camera shake
scripts/audio/sound.gd    sound effects and music with a muffled menu mix
scripts/ui/game_ui.gd     menu, mode switch, shop, HUD, pause, results, hints
tools/balance_bot.gd      headless balance bot
tools/gen_audio.py        sound and music generator
assets/                   fonts, SVG icons and interface art, generated sounds
icon.png                  app icon (1024×1024)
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
| idle | stands in the middle | 26 / 50 / 58 s | 55 / 60 / 80 s |
| fighter | only shoots the nearest rat | 55 / 115 / 117 s | 102 / 213 / 251 s |
| human | plays like smart, with a 0.3 s reaction, a slower finger and aim error | 56 / 187 / 233 s | 123 / 216 / 248 s |
| smart | fights, grows, powers up, picks the best door; instant reactions | 152 / 237 / 253 s | 159 / 220 / 270 s |

`trace` mode prints a single run wave by wave — crowd size, firepower, pressure (rat health arriving per second of full fire), people lost, upgrades and where the fire went:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- trace human 1001 mode=road
```

## Sound

All sounds and the music loop are generated by `tools/gen_audio.py` (numpy + scipy + ffmpeg): fire-spark shots, rat squeaks, a lamp catching fire, and a gothic loop in D minor (pulsing bass, choir-like pad, bell melody).

```
python3 tools/gen_audio.py
```

## Credits and licences

- Code, icons, interface art, sounds and music: made for this project.
- App icon and concept art: generated for this project from our own prompts, then cleaned up for iOS.
- Fonts: [Russo One](https://fonts.google.com/specimen/Russo+One) by Jovanny Lemonad and [Rubik](https://fonts.google.com/specimen/Rubik) by the Rubik Project Authors, both under the SIL Open Font License 1.1 (see `assets/fonts/`).
