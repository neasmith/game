# Lamplighters (working title)

A night town overrun by rats. The last townsfolk haul a lantern cart down the cobbled road, and its beam is their only weapon: every rat it lights catches fire. You drag the crowd left and right to steer the cart and its beam. The more people pull the cart, the hotter and longer the beam.

The main mode is an endless **journey** of nights. A night is four districts, each ending with its own monster, and a beacon at the end. After every boss the road really forks: you steer into the branch of the next district and its twist. After every beacon a crossroads of three roads: each is the curse of the next night. A shop between runs, no ads. "Lamplighters" is a working title.

> This is the `experiment/full-game` branch: a complete version built end to end as an experiment. The `main` branch holds the step-by-step prototype.

<p>
  <img src="docs/screenshots/menu.png" width="160" alt="Menu">
  <img src="docs/screenshots/road.png" width="160" alt="One road">
  <img src="docs/screenshots/lanes.png" width="160" alt="Three lanes">
  <img src="docs/screenshots/boss.png" width="160" alt="The Plague Cultist">
  <img src="docs/screenshots/lens.png" width="160" alt="Choosing a lens">
  <img src="docs/screenshots/gift.png" width="160" alt="A gift and the journey">
  <img src="docs/screenshots/shop.png" width="160" alt="Shop">
</p>

## How it plays

- **The crowd pushes the cart from behind.** The front row leans into the back of the cart; everyone else walks behind it and beside it, across the road. When the cart moves, the crowd flows after it with a lag and squeezes against the walls. Nobody has a skeleton: a calm gait in the shader (step, weight shift, shoulders turning, each person at their own pace) is enough from this camera and costs nothing. Every townsperson carries a torch, and sparks fly from the torches into the lantern.
- **The beam is the weapon.** An even cone from the lens: narrow at the cart, widening steadily to its full width at the far end. Everything inside it burns at the same time. Heat fades towards the far end, like real light. It never reaches further than 18 m (so rats always come close enough to see) and is never wider than 4.8 m at the far end (no lens covers the whole road).
- **The lamplighter sits on the cart** behind the lantern. Passive: +15% heat. Active: **Flash** (button bottom right, Space on a computer) — for 2 seconds the beam covers the whole road at full strength and 1.5× heat; recharges in 20 s.
- **The lens is chosen on the Cart screen** and stays until you change it: Clear (balanced), Wide (0.65× reach, 1.6× width, 1.25× heat — holds the road up close) or Focus (1.45× reach, 0.55× width, 0.85× heat — reaches far but must be steered). About a third of hordes walk along a wall, so a narrow beam has to move.
- **Rats fear the light:** inside the beam they slow down (chargers don't care, the king barely does).
- **The crowd powers the lantern.** Heat grows with the square root of the crowd, reach and width grow a little too. Upgrades add **Heat**, **Reach** and **Width**, and you can see them on the road: the beam gets longer, wider and whiter.
- **The journey:** four districts — The Outskirts, The Market, The Graveyard, The Cathedral. Each district is three waves and ends with its own boss: **the Rat King** (huge and tough; hordes flank you while you burn him), **the Brood Mother** (slow, keeps birthing fast rats until she burns), **the Gravebreaker** (a tombstone on his head shields him from the beam; he picks the cart's lane, the lane glows red, and a moment later he charges down it — whoever is still in it dies; step aside and he slams into the road, stunned, and burns twice as hot) and **the Plague Cultist** (inside his aura the beam is weaker and rats stop fearing the light).
- **Forks.** The first night starts in the Outskirts. After every boss a reward row comes, then the road itself **splits in two** at an angle, a signpost where the branches part, each branch lined with the houses of its district and its name over it. Cards at the top of the screen describe both; the branch on your side of the road lights up. Seven metres before the split your choice is fixed and everything ahead turns so the chosen branch becomes the road. A district does not repeat within a night, so the last stage of a night offers one district with two twists. One twist is safe — **Quiet streets** (packs 20% smaller), **Powder stores** (kegs on the road), **Rich quarter** (doors more often, packs a bit bigger) — and one is risky with a reward: **Carrion** (carcass heaps; a second gift after the boss), **Sewers** (manholes; a second gift), **Hungry rats** (rats 12% faster; reinforcements at once).
- **Nights.** Burn the fourth boss of a night and the beacon is lit. Then comes a **crossroads of three roads** with lamplighter monuments: each road is the next night's **curse** with a reward (reinforcements, candles or beam heat ×1.12) and the district it leads to. Every night the road and rats get 6% faster and the beam 7% narrower (down to 70%). Curses stay for the rest of the run: Blood moon (rats 15% faster, red sky), Swarming, Thick fog, Dark streets (fewer doors, darker), Iron rats (fat rats in packs), Restless dead (rams and jumpers in packs, green sky), Carrion night, Overflowing sewers. There is always a short goal ahead: the next beacon.
- **Every district has its own palette** (sky, fog, light, a tint on the road and houses), its own houses (eight models: cottages and burned houses in the Outskirts, shops and half-timbered houses in the Market, tower houses and ruins in the Graveyard, tall townhouses at the Cathedral), its props and its boss. In the first night it brings exactly its three patterns; later, half of the waves are its own patterns and half are any. Curses lay their colour on top.
- **Road events.** **Carcasses:** small rats nearby run to a carcass and climb it into a heap up to a metre high. Touch anyone on the heap with the beam and the whole heap catches fire. Leave it, and 10 m from you it breaks loose and rushes the crowd faster than normal. **Powder kegs:** light one for about half a second, a short fuse, and everything within 2.6 m burns (an orange glow on the road shows the reach). **Manholes:** the lid rattles and steams as it comes closer; 15 m away it flies off and a pack climbs out — unless you lit the lid first, which welds it shut. Events come about every 9 seconds, much more often in a district with the matching twist; during a boss only kegs come.
- **Pacing:** in each district the first wave is lighter and the third, before the boss, is the densest. After every boss there is a breather.
- **After each boss you choose one of three gifts** for the rest of the run. Plain gifts can be taken again, but not two bosses in a row: Blazing lens (heat ×1.35), Long lens (+4 m), Wide lens (+0.6 m, road only), Reinforcements (+35% people), Dread light (rats in the beam 30% slower), Kindling (doors light twice as fast). **Special gifts change how you play**, are taken once, and every choice has at least one: Wildfire (a rat that burns to death sets its neighbours on fire), Slow burn (rats keep burning for 2 s after the beam), Torch wall (the crowd's torches burn rats that come close), Searing reach (the far end of the beam burns as hot as the near end), Crowd of fire (heat grows much faster with the crowd), Bold doors (good doors ×1.6, heat ×0.85), Powder monkey (kegs far more often, blasts 40% wider), Iron cart (a boss takes a quarter of the crowd, not half; rams take half as many), Steady light (in the beam jumpers can't leap and chargers can't rush), Lamp oil (Flash lasts 3 s, recharges twice as fast), Bounty (+50% candles). Two or three of them make a build, so runs differ. A boss who reaches the crowd takes at least half of it.
- **Rats come in hordes**, hundreds at a time, packed so tight they climb over each other into heaps. Far away in the dark you only see a dark mass and its eyes.

## Modes

### One road

- Rats and rows of stone gates come across the whole road.
- A row has two or three gates side by side, with no gaps. **The gate the cart drives through counts for the whole crowd:** +N, −N, ÷2 (up to a cap) or a lantern upgrade. ×2 appears only in the first district; later it would only be a small capped bonus. After a boss comes a reward row of two good gates.
- Gates keep their proportions: a wider gate is also taller.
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
- **Waves are patterns.** Each district has its own: the Outskirts — Mixed, Swarm, Lines; the Market — Rams, Brood, Zigzag (three packs in turn, left and right); the Graveyard — Jumpers, Ambush (dust rises over a wall, then a pack leaps out close to you), Pincers; the Cathedral — Sweep (a diagonal line across the road), Fat ones, Stampede (a wide wave of fast rats). The order of districts is up to the player.
- **Difficulty comes from patterns, not just health.** In the first night rats get 33% tougher per wave; after it only 15%. Instead, a second pack more and more often follows from the other side of the road, and night curses pile up. Losing should come from mistakes, not from a wall.
- Hordes grow every wave; the road gets 3.5% faster per wave (up to 1.7×), rats 4.5% (up to 2×). Rats mostly creep: it is you driving into them. Fat rats come more and more often. Lines start narrow and widen with the waves. Special rats stay few: each is dangerous on its own.
- A rat that gets through takes people by the health it has left (at least one).

## The look

- **Models** generated from our concept art, in one painted, inked, dark gothic style: the lantern cart, the lamplighter, four townsfolk (a young woman, an old man, a young man and an old woman, each with a torch), the rat (518 triangles; drawn a little chunkier than the model so a horde reads from above), the Rat King, the Brood Mother (babies on her back), the Gravebreaker (a tombstone strapped to his head), the Plague Cultist, two gates, and the town itself. Seen from above the crowd is a mass of people, so every townsperson is only ~1000 triangles with a 256 px texture and no skeleton; the triangles go to the rats instead (up to 1400 on screen). Tools in `tools/models/`.
- **Bosses:** the Rat King, the Brood Mother and the Gravebreaker have their own models (about 3–4k triangles, no skeleton; legs and tail move in the rat shader); the Plague Cultist is a rigged model that really walks (skeletal animation; only one on screen).
- **Doors are stone gates:** good doors have wooden leaves, bad ones a portcullis. The opening glows in the door's colour and stays see-through, so rats behind a gate stay visible.
- **The cart** has a lit lantern in front, the driver's bench in the middle and a push bar at the back. The lamplighter is a rigged model playing a sitting loop. The cart rocks faster with a bigger crowd (only for the look; the road speed is the difficulty and does not change).
- **Menu:** Hero, Cart and Shop screens, a gear for Settings (sound, vibration; more to come). The frozen Three lanes mode is a small button at the bottom.
- **Toon style:** thick black outlines and flat light in two or three steps, like a cartoon. Colours follow the "road" concept: purple-grey stones, teal-blue night, orange lamp light.
- **Night town:** a cobbled road between low stone walls, street lamps standing on the walls, half-timbered houses with lit windows behind them, graveyards behind iron fences, dead trees.
- **Each district looks different:** haystacks, farm carts and wells in the Outskirts; market stalls and barrels in the Market; crypts and weeping angels among the graves in the Graveyard; saints with lanterns and candle shrines near the Cathedral.
- **Far away:** the cathedral with its red rose window at the end of the road, two bell towers and a line of roofs are real models in their own haze, in the same style as everything else; behind them, a painted sky with the moon.
- **The beam lights the stones themselves:** the road, ground and wall shaders read the beam's shape from global shader parameters, so lit cobblestones look lit, not painted over. A spotlight lights the rats, doors and people in the beam.
- **Lamps along the road are lit up to your record.** Past it they are dark, and your crowd lights each one as it walks by. Braziers and a fallen lantern mark where your best run ended.

## Progression

- **Candles** are the currency: 1 per 10 m and 15 per boss, plus 10% per Income level.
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
- Toon look (`toon.gd`): every lit shader gets a `light()` function with stepped light; Godot materials of rigged models switch to `DIFFUSE_TOON`. The outline is one full-screen quad that reads the depth buffer and draws a line where an object stands clearly in front of what is behind it; lines fade out with distance so a rat horde does not turn into a black mass. The Mobile renderer gives the depth buffer to shaders only without MSAA, so anti-aliasing is FXAA. Tonemapping is linear, so the painted textures keep their colours.
- Scenery: road, ground and lane-wall textures scroll in the shaders; the walls along the road move on a looping belt; houses, fences, graves and trees are `MultiMesh`es on 40 m tiles that are rebuilt when they leave the screen.
- Screenshots and lighting are checked in the real Mobile renderer (Vulkan, software rasterizer), not the compatibility renderer.

## Project structure

```
scenes/main.tscn          main scene: night colours, fog, moonlight, camera
data/balance.tres         balance numbers for three lanes, editable in the Inspector
data/balance_road.tres    balance numbers for the one-road mode
scripts/game.gd           modes, states, waves and hordes, events, candles, wiring between systems
scripts/balance.gd        balance resource definition
scripts/meta.gd           candles and the shop between runs
scripts/geo.gd            road geometry for both modes
scripts/style.gd          palette, fonts, shared materials (stained glass, light pools)
scripts/save_data.gd      records per mode, candles, shop levels, settings (user://save.cfg)
scripts/world/models.gd   loads the models; shaders for people, rats, eyes, flames, cart, gates
scripts/world/squad.gd    the crowd and the cart: formation, haulers, beam strength, upgrades
scripts/world/beam.gd     the lantern beam: shape, heat, door charging, lighting
scripts/world/enemies.gd  rats and the Rat King: hordes, fear of light, burning, rendering
scripts/world/doors.gd    rows of gates and the fork (one road)
scripts/world/road_events.gd  carcasses with rat heaps, powder kegs, manholes (one road)
scripts/world/fork_road.gd    the real fork: branches, signpost, the turn (one road)
scripts/world/lanes.gd    chapels and upgrade chests (three lanes)
scripts/world/scenery.gd  road, walls, lamps to the record, houses, graveyards, district props, the far cathedral and sky
scripts/world/toon.gd     toon light and the black outline
scripts/world/effects.gd  sparks, ash, flares, scorch marks, floating text, camera shake
scripts/world/mesh_kit.gd builds small props (dead trees, lane posts) from primitives
scripts/audio/sound.gd    sound effects and music with a muffled menu mix
scripts/ui/game_ui.gd     menu, settings, hero and cart screens, shop, HUD, pause, results, hints, vignette
tools/balance_bot.gd      headless balance bot
tools/perf_probe.gd       how many ms a frame the rats cost at N rats
tools/gen_audio.py        sound and music generator
tools/models/             scripts that prepare models for the phone (incl. baking animations)
assets/models/            the models (GLB); env_* line the road, far_* stand far away, boss_* are the bosses
assets/textures/          road, ground and wall textures, the sky
assets/                   fonts, SVG icons and interface art, generated sounds
icon.png                  app icon (1024×1024)
```

## How to run

1. Install Godot 4.7.2 (standard, not .NET).
2. Import `project.godot` and press Run (Cmd+B on Mac).
3. On a computer: drag with the mouse or use the arrow keys; Esc pauses, Space starts.
4. On iPhone: Project → Export → iOS → Export Project, open the Xcode project, Run. The launch screen is our own (dark background and the icon, set in `export_presets.cfg`); iOS caches launch screens, so delete the old app from the phone once to see it.

## Preparing a new model

Some generators export heavy models (around 260k triangles) with UV seams that stop a normal simplifier. `tools/models/bake.py` welds the seams, simplifies, unwraps new UVs and bakes the colours from the heavy model into a new texture; `fix_normals.py` adds smooth normals (Godot needs them for lighting):

```
python3 tools/models/bake.py rat_tripo.glb rat.glb 900 512
python3 tools/models/fix_normals.py rat.glb rat.glb
```

For a rigged character with clips (e.g. from Meshy), `vat.py` simplifies it and bakes the clips into an animation texture; `vat_res.gd` turns that into a Godot resource:

```
python3 tools/models/vat.py townsman_meshy.glb out townsman Walking,Running 1200 512 24 1.0
godot --headless --path . -s tools/models/vat_res.gd -- out/townsman_vat.bin res://assets/models/townsman_vat.res
```

For Meshy models that are already light, `slim.py in.glb out.glb 256 --height 1.0` keeps the geometry (and the skeleton, without `--height`), drops normal and roughness maps, shrinks the colour texture and puts the model on the ground. `--width W` and `--length L` size it by the other axes, `--yaw DEG` turns it to face +z first, `--stretch sx,sy,sz` squashes or stretches it at the end.

For models that are already light, `reduce.py in.glb out.glb 1600` simplifies and keeps the original UVs and normals. Needs `trimesh`, `meshoptimizer`, `xatlas`, `scipy`, `Pillow`.

Scenery props from Meshy (about 15k triangles each) go through both: `reduce.py` (it stops early where UV seams block it, which is fine), then `slim.py` with the real size in metres (people are 1 m tall):

```
python3 tools/models/reduce.py house_1.glb /tmp/h.glb 2600 0.06
python3 tools/models/slim.py /tmp/h.glb assets/models/env_house_1.glb 1024 --height 4.8
```

Sizes used: house 4.8 and 4.6 m tall (new ones: tall townhouse 6.0, cottage 3.4, half-timbered 5.0, tower house 6.6, burned house 4.6, shop 4.8; all reduced to 3,000 triangles), signpost 2.6, monument 5.5, lamp 2.4, fence 1.1, wall segment 1.6 long, graves 1.3 wide; haystack 1.6 tall, farm cart 2.4 long, well 2.2, market stall 2.6 wide, barrels 1.5 wide, crypt 3.2, angel 2.4, saint 2.8, shrine 2.0, dead tree 4.0 tall; far cathedral 30 m, bell tower 26 m. The rat is 1 long with `--stretch 1.6,1.5,1.0`; the Gravebreaker needed `--yaw 41.8` (Meshy made him diagonal).

## Balance bot

`tools/balance_bot.gd` plays the game faster than real time and reports how long each play style survives:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,human,smart 6
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- human,smart 6 mode=road meta=5
```

`mode=road` picks the one-road mode, `meta=N` sets every shop upgrade to level N, and any balance number can be overridden: `enemy_hp_growth=1.4`. The bot takes whichever fork gate comes first (so its route is random) and the first night card.

Median life, 6 runs each (19.11.2026):

| Style | What it does | 3 lanes, shop 0 / 5 / 10 | Road, shop 0 / 5 / 10 |
|---|---|---|---|
| idle | stands in the middle | 107 / 218 / 283 s | 180 / 207 / 257 s |
| fighter | only steers the beam at the nearest horde | 107 / 233 / 288 s | 218 / 344 / 374 s |
| human | plays like smart, with a 0.3 s reaction, a slower finger and aim error | 40 / 379 / 423 s | 286 / 310 / 374 s |
| smart | burns, grows, powers up, picks the best door; instant reactions | 335 / 423 / 445 s | 226 / 331 / 377 s |

Later on 19.11 hordes became about 2.5 times bigger, each rat weaker, and packed into heaps. Shop 0, road: idle 36 s, fighter 294 s, human 289 s, smart 284 s; three lanes: idle 105 s, human 27 s, smart 412 s.

Losses now build up over the last two minutes of a run instead of hitting a wall in one wave. Known weak spots: on the road a player who never moves still lives about three minutes (the beam lights the door in front of them), and in three lanes the `human` bot dies early at shop 0 because it chases chapels with a slow reaction (the `smart` bot, doing the same with instant reactions, lives over five minutes).

**25.11.2026, patterns and nights** (road, shop 0, 6 runs). The first night is about as hard as before; after it there is no wall any more. `human`: 2 of 6 runs reach the third night (wave 28, ~12 minutes), the rest fall in the Graveyard (waves 8–9: ambush and pincers). `smart`: most runs end in the first night, one reaches wave 25. Late runs end when a boss gets through, not from a sudden jump in rat health. Set `BOT_CAUSES=1` to print, for each run, the wave it ended on and the people lost by rat kind.

**25.11.2026, forks and road events** (road, shop 0, `human`, 6 runs): waves 9, 9, 36, 6, 9, 36. Two runs last the full 15 minutes into the third night, three fall at wave 9, one at wave 6 (the Graveyard with Carrion as its second stage). Rewards that add people are sized by the doors, not as a share of the crowd: a share made one run snowball to 11,000 people. Late in long runs the 1,600-rat cap holds back new rats.

**Speed.** Rats are drawn from fixed slots: colour, size and phase are written once when a rat appears, and each frame only position, heat and what moves for its kind. On this machine (no rendering) 1,400 rats cost about 3.5 ms a frame (was 8.7). `godot --headless --path . --script tools/perf_probe.gd -- 1400` measures it.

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

- **3D models:** generated in Meshy for this project from our own pictures, then reduced for phones.
- Code, interface art, sounds and music: made for this project.
- App icon, concept art, the road, ground and wall textures and the sky: generated for this project from our own prompts.
- Fonts: [Grenze Gotisch](https://fonts.google.com/specimen/Grenze+Gotisch) by the Grenze Gotisch Project Authors (titles) and [Alegreya Sans](https://fonts.google.com/specimen/Alegreya+Sans) by the Alegreya Sans Project Authors (text), both under the SIL Open Font License 1.1 (see `assets/fonts/FONTS-OFL.txt`).
