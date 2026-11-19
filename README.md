# Lamplighters (working title)

A night town overrun by rats. The last townsfolk haul a lantern cart down the cobbled road, and its beam is their only weapon: every rat it lights catches fire. You drag the crowd left and right to steer the cart and its beam. The more people pull the cart, the hotter and longer the beam.

Two endless modes, a shop between runs, no ads. "Lamplighters" is a working title.

> This is the `experiment/full-game` branch: a complete version built end to end as an experiment. The `main` branch holds the step-by-step prototype.

<p>
  <img src="docs/screenshots/menu.png" width="160" alt="Menu">
  <img src="docs/screenshots/road.png" width="160" alt="One road">
  <img src="docs/screenshots/lanes.png" width="160" alt="Three lanes">
  <img src="docs/screenshots/burning.png" width="160" alt="Rats burning in the beam">
  <img src="docs/screenshots/boss.png" width="160" alt="The Rat King">
  <img src="docs/screenshots/shop.png" width="160" alt="Shop">
</p>

## How it plays

- **The cart is in the middle of the crowd.** Two townsfolk pull it by the shafts, the rest walk around it. New people join at the back.
- **The beam is the weapon.** It lies on the road in front of the crowd: narrow at the cart, opening to its full width further out. Everything inside it burns at the same time. Heat fades towards the far end, like real light.
- **Rats fear the light:** inside the beam they slow down (chargers don't care, the king barely does).
- **The crowd powers the lantern.** Heat grows with the square root of the crowd, reach and width grow a little too. Upgrades add **Heat**, **Reach** and **Width**, and you can see them on the road: the beam gets longer, wider and whiter.
- **After each Rat King you choose one of three gifts** for the rest of the run: Blazing lens (heat ×1.35), Long lens (+4 m), Wide lens (+0.6 m, road only), Reinforcements (+35% people), Dread light (rats in the beam 30% slower), Kindling (doors and chapels light twice as fast). A king who reaches the crowd takes at least half of it.
- **Rats come in hordes**, hundreds at a time, packed so tight they climb over each other into heaps. Far away in the dark you only see a dark mass and its eyes.

## Modes

### One road

- Rats and rows of stained-glass doors come across the whole road.
- A row has two or three doors side by side, with no gaps. **Each part of the crowd gets what its own door gives:** +N, ×2 (up to a cap), −N, ÷2 (up to a cap), or a lantern upgrade.
- **The beam passes through doors** and always helps: a lit good door gets wider and its number grows (up to +60%); a lit bad door gets narrower and weaker (down to 30%). Lighting a door costs beam time you are not spending on rats.
- **Upgrade doors (Heat, Width, Reach) start locked.** Burn the lock off, then lead at least half the crowd through.
- A row comes about every 12 seconds. After each Rat King the next row is a reward: ×2 and a big +N, no bad doors.

### Three lanes

| Lane | What comes | What you do |
|---|---|---|
| Left | Chapels with a stained-glass number. They start negative. | Light the glass to raise its number, then walk through to add people. |
| Middle | Rats | Burn them before they reach the crowd: each one that does takes people. |
| Right | Chests with a lantern upgrade shown on top | Burn the chest open, then step in to collect Heat, Reach or more people. |

The walls are low, so the beam shines over them. Standing at a wall you can burn rats and light a chapel at the same time, but only half and half.

## Rats and waves

- **Normal; fast** (small, zigzags); **fat** (pops into three); **jumper** (creeps, then leaps); **charger** (rushes when close, red-hot, fearless); **brood mother** (big, drops fast rats as she walks); and the **Rat King**, a giant rat, at the end of every third wave.
- Burning rats char, catch fire and throw sparks; a burned rat flares, leaves ash and a glowing scorch mark on the stones.
- Waves have names. The first nine come in a fixed order so new rats arrive one at a time: Mixed, Swarm, Lines, Rams, Fat ones, Jumpers, Pincers, Brood, The wall. Then they are shuffled.
- Hordes grow every wave; rats get 37% tougher and 4% faster per wave. Lines start narrow and widen with the waves. Special rats stay few: each is dangerous on its own.
- A rat that gets through takes people by the health it has left (at least one).

## The look

- **Models made with [Tripo](https://www.tripo3d.ai)** from our concept art, in one painted, inked, dark gothic style: the lantern cart, a townswoman, an old man and a rat. They were reduced for phones (cart 6k triangles, people 1.6–1.7k, rat 900) with the tools in `tools/models/`.
- **First animated townsman** (made with [Meshy](https://www.meshy.ai), rigged there with walk and run clips). A crowd of hundreds is one MultiMesh, which cannot play bones, so the clips are baked into a vertex animation texture: the shader reads each vertex's position and normal for the current frame. Every person has their own phase, so the crowd does not march in step; the crowd runs during a run and slows to a walk in the menu. 1.2k triangles, 24 frames per clip. The townswoman and the old man still only sway until they get rigged too.
- **Night:** a dark moonlit town, fog, houses with lit windows, dead trees, graveyards. Most of the light comes from the lantern.
- **The beam lights the stones themselves:** the road, ground and wall shaders read the beam's shape from global shader parameters, so lit cobblestones look lit, not painted over. A spotlight lights the rats, doors and people in the beam.
- **Lamps along the road are lit up to your record.** Past it they are dark, and your crowd lights each one as it walks by. Braziers and a fallen lantern mark where your best run ended.

## Progression

- **Candles** are the currency: 1 per 10 m and 15 per Rat King, plus 10% per Income level.
- **The shop:** Crowd (+2 people at the start per level), Reach (+4%), Heat (+8%), Income (+10%). Ten levels each; prices grow by about 38% a level.
- **Records** are kept per mode.

## Principles

- **No ads, no tracking, no third-party SDKs.** No cookie banner, nothing to consent to.
- **No paywalls and no walls.** Candles are earned only by playing, and the next level of any shop upgrade costs about one to three runs.
- **If you lose, it is because of how you played.** Difficulty should build up over minutes, not hit a wall.
- **Inspired, not copied.** The gothic mood owes something to Darkest Dungeon, but nothing is taken from it.

## Tech

- Godot 4.7.2 (standard build), GDScript, **Mobile renderer**, portrait, one finger
- Crowd: two `MultiMesh`es (townswoman, old man) with a shared shader: texture × per-person tint, walking bob, the haulers lean forward. The CPU only moves points on springs.
- Rats: heaps come from a coarse grid over the road: each extra rat in a cell climbs one layer higher. Each small rat also drags two light 300-triangle extras (drawn from the same instance, visual only), and a dark fur blob under every rat merges the horde into one mass.
- Rats: one `MultiMesh` for bodies (up to 900), one for glowing eyes (they ignore fog), one for flames (camera-facing billboards with a procedural fire shader). Kinds differ by size and tint.
- Beam: gameplay shape and damage in `beam.gd`; the same shape in a GLSL snippet shared by the road, ground and wall shaders via global uniforms (`[shader_globals]` in `project.godot`).
- Particles (sparks, ash, flares) and scorch marks are scripted and drawn with `MultiMesh`.
- Performance: with ~880 rats and 200 people the game logic takes about 2.5 ms per frame on a desktop CPU.
- UI is built in code from temporary SVG art; it will be redrawn later.
- Screenshots and lighting are checked in the real Mobile renderer (Vulkan, software rasterizer), not the compatibility renderer.

## Project structure

```
scenes/main.tscn          main scene: night sky, fog, moonlight, camera
data/balance.tres         balance numbers for three lanes, editable in the Inspector
data/balance_road.tres    balance numbers for the one-road mode
scripts/game.gd           modes, states, waves and hordes, events, candles, wiring between systems
scripts/balance.gd        balance resource definition
scripts/meta.gd           candles and the shop between runs
scripts/geo.gd            road geometry for both modes
scripts/style.gd          palette, fonts, shared materials (stained glass, light pools)
scripts/save_data.gd      records per mode, candles, shop levels, settings (user://save.cfg)
scripts/world/models.gd   loads the Tripo models; shaders for people, rats, eyes, flames, cart
scripts/world/squad.gd    the crowd and the cart: formation, haulers, beam strength, upgrades
scripts/world/beam.gd     the lantern beam: shape, heat, door charging, lighting
scripts/world/enemies.gd  rats and the Rat King: hordes, fear of light, burning, rendering
scripts/world/doors.gd    rows of stained-glass doors (one road)
scripts/world/lanes.gd    chapels and upgrade chests (three lanes)
scripts/world/scenery.gd  road, walls, lamps to the record, houses, trees, graves, skyline, moon
scripts/world/effects.gd  sparks, ash, flares, scorch marks, floating text, camera shake
scripts/world/mesh_kit.gd builds scenery props from primitives
scripts/audio/sound.gd    sound effects and music with a muffled menu mix
scripts/ui/game_ui.gd     menu, mode switch, shop, HUD, pause, results, hints, vignette
tools/balance_bot.gd      headless balance bot
tools/gen_audio.py        sound and music generator
tools/models/             scripts that prepare models for the phone (incl. baking animations)
assets/models/            the models (GLB) and the townsman's animation texture
assets/                   fonts, SVG icons and interface art, generated sounds
icon.png                  app icon (1024×1024)
```

## How to run

1. Install Godot 4.7.2 (standard, not .NET).
2. Import `project.godot` and press Run (Cmd+B on Mac).
3. On a computer: drag with the mouse or use the arrow keys; Esc pauses, Space starts.
4. On iPhone: Project → Export → iOS → Export Project, open the Xcode project, Run. The launch screen is our own (dark background and the icon, set in `export_presets.cfg`); iOS caches launch screens, so delete the old app from the phone once to see it.

## Preparing a new model

Tripo exports heavy models (around 260k triangles) with UV seams that stop a normal simplifier. `tools/models/bake.py` welds the seams, simplifies, unwraps new UVs and bakes the colours from the heavy model into a new texture; `fix_normals.py` adds smooth normals (Godot needs them for lighting):

```
python3 tools/models/bake.py rat_tripo.glb rat.glb 900 512
python3 tools/models/fix_normals.py rat.glb rat.glb
```

For a rigged character with clips (e.g. from Meshy), `vat.py` simplifies it and bakes the clips into an animation texture; `vat_res.gd` turns that into a Godot resource:

```
python3 tools/models/vat.py townsman_meshy.glb out townsman Walking,Running 1200 512 24 1.0
godot --headless --path . -s tools/models/vat_res.gd -- out/townsman_vat.bin res://assets/models/townsman_vat.res
```

For models that are already light, `reduce.py in.glb out.glb 1600` simplifies and keeps the original UVs. Needs `trimesh`, `meshoptimizer`, `xatlas`, `scipy`, `Pillow`.

## Balance bot

`tools/balance_bot.gd` plays the game faster than real time and reports how long each play style survives:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,human,smart 6
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- human,smart 6 mode=road meta=5
```

`mode=road` picks the one-road mode, `meta=N` sets every shop upgrade to level N, and any balance number can be overridden: `enemy_hp_growth=1.4`.

Median life, 6 runs each (19.11.2026):

| Style | What it does | 3 lanes, shop 0 / 5 / 10 | Road, shop 0 / 5 / 10 |
|---|---|---|---|
| idle | stands in the middle | 107 / 218 / 283 s | 180 / 207 / 257 s |
| fighter | only steers the beam at the nearest horde | 107 / 233 / 288 s | 218 / 344 / 374 s |
| human | plays like smart, with a 0.3 s reaction, a slower finger and aim error | 40 / 379 / 423 s | 286 / 310 / 374 s |
| smart | burns, grows, powers up, picks the best door; instant reactions | 335 / 423 / 445 s | 226 / 331 / 377 s |

Later on 19.11 hordes became about 2.5 times bigger, each rat weaker, and packed into heaps. Shop 0, road: idle 36 s, fighter 294 s, human 289 s, smart 284 s; three lanes: idle 105 s, human 27 s, smart 412 s.

Losses now build up over the last two minutes of a run instead of hitting a wall in one wave. Known weak spots: on the road a player who never moves still lives about three minutes (the beam lights the door in front of them), and in three lanes the `human` bot dies early at shop 0 because it chases chapels with a slow reaction (the `smart` bot, doing the same with instant reactions, lives over five minutes).

`trace` prints a single run wave by wave: crowd, heat, reach, width, pressure, rats burned, people lost by rat kind, upgrades:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- trace human 1001 mode=road
```

## Sound

All sounds and the music loop are generated by `tools/gen_audio.py` (numpy + scipy + ffmpeg): rats sizzling in the beam, squeaks, a lamp catching fire, and a gothic loop in D minor.

```
python3 tools/gen_audio.py
```

## Credits and licences

- **3D models:** made with [Tripo](https://www.tripo3d.ai) from our concept art (free models, CC BY 4.0), then reduced for phones. The menu shows "3D models made with Tripo".
- Code, interface art, sounds and music: made for this project.
- App icon and concept art: generated for this project from our own prompts.
- Fonts: [Russo One](https://fonts.google.com/specimen/Russo+One) by Jovanny Lemonad and [Rubik](https://fonts.google.com/specimen/Rubik) by the Rubik Project Authors, both under the SIL Open Font License 1.1 (see `assets/fonts/`).
