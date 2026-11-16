# Game (working title)

A simple time-killer for iPhone: the game from those fake mobile ads, made for real.

You lead a squad down a road. The squad shoots on its own; you drag it left and right. Enemies come at you, and number gates change the size of your squad. Gates can be shot to make them better, so every moment is a choice: spend fire on the enemies or on the gate.

## Principles

- No ads.
- No tracking, no third-party SDKs.
- No artificial grind and no paywalls: if you lose, it is because of how you played.
- Easy to start, hard to master.

## Status

Stage 1, prototype on simple shapes. You can drag the squad, it shoots on its own, enemies walk down the right lane, and the run ends when one gets through. Number gates and a growing squad come next.

| Stage | What | State |
|---|---|---|
| 0 | Setup: engine, repository, empty project | done |
| 1 | Prototype on simple shapes: move, shoot, enemies, restart | in progress |
| 2 | Number gates, growing squad, score | — |
| 3 | Balance | — |
| 4 | Look and sound | — |
| 5 | App Store | — |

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
- `icon.svg` — placeholder app icon
- `export_presets.cfg` — iOS export settings
