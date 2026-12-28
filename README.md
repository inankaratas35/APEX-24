# APEX 24

A parody Formula racing game built with **Godot 4.3** (Forward+ / Vulkan). 12 teams, 24 drivers,
10 original circuits, solo races against AI and 24-player multiplayer. Turkish (default) and English.

All teams, drivers, sponsors and tracks are parodies or inventions. This project is not affiliated with,
endorsed by or connected to Formula 1, the FIA, any real team, driver or sponsor.

## Run

1. Install [Godot 4.3+](https://godotengine.org/download) (standard build, not .NET).
2. Import `project.godot` and press **F5**.

Or from a terminal: `godot --path .`

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake (hold brake when stopped to reverse) | W / S or Up / Down | RT / LT |
| Steer | A / D or Left / Right | Left stick |
| DRS (inside DRS zones) | Space | X |
| ERS boost | Shift | A |
| Camera (chase / T-cam / cockpit) | C | Y |
| Timing tower | T | Back |
| Reset to track | R | B |
| Pause | Esc | Start |

## Multiplayer

The host creates a room (UDP port 24240 by default) and shares a `host:port` string.

- **Same network:** use the address shown in the lobby.
- **Internet:** make a free UDP tunnel with [playit.gg](https://playit.gg) to local port 24240 and share
  the address playit shows, or put everyone on one Radmin VPN network and use the host's VPN IP.

Host and clients must run the same version. The host's machine is authoritative.

## Layout

```
data/      roster, tracks, localization, config
scripts/   autoload, car, track, gfx, camera, audio, race, net, ui
shaders/   car paint, carbon, tyres, asphalt, kerbs, water, sky, motion blur
scenes/    one small scene per screen (content is built in code)
tools/     validator, headless tests, screenshot/benchmark tools, Blender car generator
```

## Tests

```
python tools/validate_project.py
godot --headless --path . res://tools/smoke_test.tscn -- all 1     # 10 tracks, 24 AI cars
godot --headless --path . res://tools/input_test.tscn              # handling through real inputs
godot --headless --path . res://tools/net_test.tscn -- host 2      # plus two "-- client" processes
```

## Release

Pushing a `v*` tag runs `.github/workflows/release.yml`, which exports Windows and Linux builds and
publishes them as a GitHub Release.

```
git tag v1.0.0 && git push origin v1.0.0
```

## Optional Blender model

`blender --background --python tools/generate_f1_car.py` writes `assets/models/apex24_car.glb`.
The game uses its own procedural mesh and does not load that file.
