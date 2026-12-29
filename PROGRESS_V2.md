# APEX 24 V2 — build state (READ THIS FIRST after context compaction)

Verification engine: portable Godot 4.3 in `<scratchpad>/godot/` (copied from V1 session). Python venv with
numpy/scipy/pyyaml in `<scratchpad>/venv/`. Commit after each phase: `feat(v2-phase-X): ...`. Push at end. NO tag.

## Phase 1 — Physics & controls
- [x] handling_test.gd (keyboard + gamepad bots, dry + rain) + baseline numbers
      V1 baseline: corner-exit slip angle 1.24 rad (spin), 300 km/h 0.25 s tap yaw 1.34 rad/s
      V2: 0.044 rad, 0.12 rad/s, all 10 tracks clean laps keys+pad dry+rain
- [x] tire model + slip-ratio TC (Full/Medium/Off), ABS, stability + counter-steer
- [x] speed-sensitive steering, keyboard ramping, gamepad curve/deadzone/all devices, vibration, look back
- [x] assist settings UI, assists replicated to host (scripts/input/input_flags.gd)
- [x] handling test green, AI retuned (24/24 finish on 10 tracks dry+rain), commit
## Phase 2 — Audio
- [x] CC0 search: only CC0 loops found are pitch-shifted road-car start-up sound; Commons F1 clip is CC BY-SA → synthesise
- [x] tools/generate_audio.py → assets/audio/*.wav (34 files), tools/validate_audio.py passes
- [x] scripts/audio/audio_bank.gd + race_audio.gd, buses, 4 mixer sliders, cockpit EQ (audio_synth.gd removed)
- [x] tools/audio_runtime_test.tscn passes (mix captured from master bus), commit
## Phase 3 — Damage
- [x] scripts/car/damage_model.gd (7 zones, 4 modes, impacts, mechanical effects, byte encoding)
- [x] breakable wing meshes, scratches, debris_pool.gd, sparks, engine smoke, damage_widget.gd, lobby/setup option, snapshots
- [x] tools/damage_test.tscn passes; AI follow-distance fix (cars needing repair per 2 laps ~3/24), commit
## Phase 4 — Pit stops and tyres
- [x] drivable pit lane on all 10 tracks (track_generator, road_builder), scenery kept out
- [x] tyre_set.gd (S/M/H/I/W, wear, temperature, weather grip), per-instance sidewall colours
- [x] pit_system.gd (limiter, lane assist, box capture, service, release), pit_crew.gd, sounds
- [x] pit_panel.gd (BOX BOX banner, MFD), tyre_widget.gd, settings, AI strategy, snapshots
- [x] tools/pit_test.tscn: 20/20 cycles (AI + keyboard driver on 10 tracks), commit
## Phase 5 — Anti-pileup ghost mode
- [x] ghost_system.gd (cluster zones, individual hazards, start ghost option, overlap-safe re-solidify)
- [x] hologram shader, HUD alert, snapshot flag, lobby/setup toggle
- [x] tools/ghost_test.tscn passes (3.2% of car-time ghosted in a normal 24-car race), commit
## Phase 6 — Performance
- [x] baseline FPS (V1 re-measured with the same bench, 24-car heavy rain 1600x900, RTX 3070 Laptop,
      avg / 1% low: low 132/69, medium 88/45, high 63/33, ultra 30/18)
- [x] 5 presets, render scale/FSR, fps cap/vsync, draw distance and tree density per preset, spray culling,
      car LOD, instance uniforms, painted sky, shadows, fake wet reflection, AI stagger, pre-warm
- [x] benchmark all 5, two runs (avg / 1% low): potato 176-220 / 68-84, low 148-171 / 60-68,
      medium 101-111 / 51-65, high 74-77 / 45-47, ultra 52-55 / 27-38
      Intel UHD iGPU: potato 63-65 / 17-29, low 41-47 / 19-27
- Ultra ships with SDFGI off (it cost about 10 fps); it can be switched on in Settings > Graphics
## Phase 7 — QA & release
- [x] validator 0 errors, audio tests, handling/input/damage/pit/ghost tests, 10-track 24-car races in
      sunny, rain and dynamic weather, net test (1 host + 2 clients) covering damage, tyres, pit, ghost
- [x] fixed: clients marking cars finished one lap early; ghost tint on the blob shadow
- [x] screenshots reviewed, release.yml checked (not run: no tag), README, MORNING_REPORT_V2.md, push
