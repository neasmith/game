# Game (working title)

A simple time-killer for iPhone: the game from those fake mobile ads, made for real.

You lead a squad down a road. The squad shoots on its own; you drag it left and right. Enemies come at you, and number gates change the size of your squad. Gates can be shot to make them better, so every moment is a choice: spend fire on the enemies or on the gate.

## Principles

- No ads.
- No tracking, no third-party SDKs.
- No artificial grind and no paywalls: if you lose, it is because of how you played.
- Easy to start, hard to master.

## Status

The whole loop works on simple shapes; now it is being balanced.

- Every soldier shoots. Up to 40 are drawn; beyond that, bullets get stronger.
- Enemies come in groups across the wide right lane, so you have to move to hit them. They get tougher over time.
- Gates in the narrow left lane are pumped by shooting them, up to a cap that grows over time.
- Standing still loses fast; good play lasts several times longer (checked with a bot, see below).

| Stage | What | State |
|---|---|---|
| 0 | Setup: engine, repository, empty project | done |
| 1 | Prototype on simple shapes: move, shoot, enemies, restart | done |
| 2 | Number gates, growing squad, score | done |
| 3 | Balance | in progress |
| 4 | Look and sound | — |
| 5 | App Store | — |

### Balance bot

`tools/balance_bot.gd` plays the game faster than real time in five styles and reports how long each survives:

```
godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,split,left,smart 7
```

Current median survival: idle 17 s, always split 14 s, always left 32 s, fight only 42 s, smart 92 s.

## Tech

- Engine: Godot 4.7.2 (standard build), GDScript
- 3D, portrait screen, Mobile renderer
- Target: iPhone

## How to run

1. Install Godot 4.7.2 (standard, not .NET).
2. In Godot: Import → pick `project.godot` from this folder.
3. Press Run (Cmd+B on Mac).

## Structure

- `project.godot` — project settings
- `scenes/main.tscn` — main scene
- `scripts/main.gd` — game logic; tuning numbers are editable in the Inspector on the `Main` node
- `tools/balance_bot.gd` — balance bot (not part of the game)
- `icon.svg` — placeholder app icon
- `export_presets.cfg` — iOS export settings
