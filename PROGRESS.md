# APEX 24 — build state (read this first after context compaction)

Engine for verification: portable Godot 4.3 in `<scratchpad>/godot/` (not installed system-wide). Blender: not available.
Design: scenes are tiny `.tscn` roots; everything is built in GDScript. Car physics = custom integrator
(analytic ray suspension against the track spline surface), not RigidBody3D.

## Phase 1 — Scaffold
- [x] project.godot, autoloads, .gitignore, .gitattributes, VERSION
- [x] data/: config, localization, roster_data, tracks_data
- [x] tools/generate_f1_car.py
- [x] procedural car mesh + car shaders + rain LED
## Phase 2 — Graphics
- [x] environment controller, sky clouds, wet asphalt, weather/car particles, motion blur, presets
## Phase 3 — Tracks
- [x] track generator, scenery MultiMesh, 10 tracks
## Phase 4 — Driving
- [x] physics, cameras, AI, procedural audio
## Phase 5 — Multiplayer
- [x] transport, network manager, interpolation, lobby
## Phase 6 — UI & race flow
- [x] menu + updater, garage, HUD, race director, pause/settings, results
## Phase 7 — Release & QA
- [x] release.yml, export_presets, README, validator, headless tests, screenshots
- [x] MORNING_REPORT.md, push
