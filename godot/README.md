# ERANGEL-3D (Godot 4.3+ Edition)

Native **Godot 4** migration of `erangel-3d-fullstack`, generated directly from your exact `shared/` map data (`WORLD_SIZE = 320`, 7 POIs, 23 buildings, 6 containers, 9 props, 44 rocks, 135 trees, 64 loot spawns, 9 weapons, and 6-phase Blue Zone).

## Quick Start (Play in 10 seconds)
1. Download **Godot 4.3+** (Standard edition): https://godotengine.org/download
2. Open Godot → **Import** → select `godot/project.godot`
3. Press **F5** to play immediately (you + 23 autonomous AI bots, full Erangel map, true projectile ballistics, lean peeking, ADS, FPP/TPP, Blue Zone, and `F3` FPS/draw-call overlay!)

## Controls
- **WASD** Move · **Shift** Sprint · **Space** Jump · **C / Z** Crouch / Prone
- **Q / E** Lean peek · **V** Toggle TPP/FPP · **RMB** ADS · **LMB** Fire
- **1 / 2 / 3** Switch weapons · **R** Reload · **F** Pick up loot · **H** Heal
- **ESC** Release/lock mouse · **F3** FPS / Draw-call stats

## Upgrading Graphics & Multiplayer
- **Terrain3D:** Follow `../godot-pipeline/README.md` to import the sculpted terrain heightmap into **TokisanGames/Terrain3D** (`https://github.com/TokisanGames/Terrain3D`).
- **`.glb` packs:** Drop CC0 models into `godot/assets/` (see `assets/README.md`).
- **ENet UDP Multiplayer:** `res://scripts/Network.gd` is already autoloaded — call `Network.host_server(7777)` or `Network.join_server("IP", 7777)` to run true UDP multiplayer without TCP lag.
- **Re-exporting from `shared/`:** Run `node tools/export_to_godot.mjs` from the repo root anytime you edit `shared/terrain.js`, `shared/world.js`, or `shared/weapons.js`.
