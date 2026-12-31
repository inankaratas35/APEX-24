# APEX 24

A Formula racing game built with **Godot 4.3** (Forward+ / Vulkan). 12 teams, 24 drivers,
10 circuits laid out at real size, solo races against AI and 24-player multiplayer. Turkish (default) and English.

All teams, drivers, sponsors and tracks are invented. This project is not affiliated with,
endorsed by or connected to Formula 1, the FIA, any real team, driver or sponsor.

## İndir ve oyna / Download

**[Son sürümü indir / Get the latest release](https://github.com/inankaratas35/APEX-24/releases/latest)**
(Godot gerekmez / no Godot needed.)

- **Windows:** `APEX24-Windows.zip` indir, klasöre çıkart, `APEX24.exe` çalıştır. "Windows kişisel bilgisayarınızı
  korudu" uyarısı çıkarsa **Ek bilgi > Yine de çalıştır** (oyun imzasız).
- **Linux:** `APEX24-Linux.zip` indir, çıkart, `./APEX24.x86_64` çalıştır.
- **Birlikte oynamak:** herkes aynı sürümü kullanmalı; bağlantı için [Multiplayer](#multiplayer).

## Run from source

1. Install [Godot 4.3+](https://godotengine.org/download) (standard build, not .NET).
2. Import `project.godot` and press **F5**.

Or from a terminal: `godot --path .`

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake (hold brake when stopped to reverse) | W / S or Up / Down | RT / LT |
| Steer | A / D or Left / Right | Left stick |
| DRS (inside DRS zones) | Space | A |
| ERS boost | Shift | B |
| Camera (T-cam by default / cockpit / chase; the choice is remembered) | C | X |
| Look back | X | LB or right stick click |
| **BOX BOX** (call or cancel a pit stop) | B | Y, or the race menu |
| Pit strategy panel | P | RB |
| Next tyre compound | Q / E | Race menu |
| Toggle damage repair | V | Race menu |
| Race menu (pit request, tyre, repair) | | D-pad: up / down picks a row, left / right changes it |
| Manual pit limiter | L | Left stick click |
| Full standings (you and two either side are always shown) | T | Back |
| Back to the track (only when the car is stuck) | hold R for 1.5 s | hold D-pad up for 1.5 s |
| Pause | Esc | Start |

Menus work entirely from the gamepad (A confirms, B goes back, LB / RB switch settings pages). Stick
deadzone, steering sensitivity, vibration and a layout for pads without analogue triggers are in
**Settings > Controller**. The racing line (full / corners only / off), and the
driving assists are in **Settings > Driving**; the rear-view mirror has its own switch. The starting tyre and ghost mode are chosen in race setup.

## On screen

Only position, lap, the speed dial, the rear-view mirror and the map are always up. The damage card, the tyre card,
the pit strategy panel and sector times appear when there is something to say, and only
one big message shows at a time. **Settings > General** offers a full, simple (default) or hidden HUD, its
size, and whether it shakes on a hard knock.

## Finding your way

- **Racing line:** see-through blocks on the road, green for full throttle, yellow to ease off, red to brake. Red
  comes earlier when you arrive too fast.
- **Corners:** chevron walls on the outside of every turn, 150 / 100 / 50 m braking boards before the
  heavy ones.
- **Pit lane:** boards at 200 m and 100 m, painted entry lines, a **PIT ENTRY** board over the lane,
  a beacon over your stall and the lane on the minimap. Call **BOX BOX** and the racing line is replaced
  by a cyan guide from 300 m out, through the entry, down to 80 km/h and into your box.

## Race systems

- **Circuits:** 3.3 to 5.9 km, under invented names, from the centrelines of
  [bacinger/f1-circuits](https://github.com/bacinger/f1-circuits) (MIT, see `THIRD_PARTY.md`), with hand-made
  height profiles. Gravel, grass and tarmac run-off drive differently; street circuits have the walls at the
  roadside.
- **Race length:** 1 to 20 laps, 25 %, 50 %, the full Grand Prix distance or any number up to 78. The setup
  screen shows how long it will take. Tyre wear scales with the distance, so a full race needs a stop or two.
- **Damage** (Off / Visual / Standard / Realistic, chosen in race setup): twelve zones (both halves of the
  front wing, nose, rear wing, both sidepods, engine cover, floor, four wheels) that scuff, bend and come
  off. A damaged car stays drivable to the pits except in Realistic mode.
- **Debris:** parts that come off stay on the road as physical objects. Running over one costs floor, wing
  and tyre; only a loose wheel met flat out lifts the car. The computer drivers steer round what they see;
  marshals clear it after 45 s.
- **Accidents:** contact is worked out part by part (tyres, wing tips, nose, sidepods, rear wing). What
  touches, at what angle and how fast decides the result, and the same accident always ends the same way:
  side-by-side rubbing is a shake, a shove on a rear tyre spins the car, a wing tip can cut a tyre, and a
  car only takes off by climbing another's rear wheel. A car left upside down is put back after 3 s, or is
  out of the race in Realistic mode.
- **Pit stops and tyres:** all ten circuits have a drivable pit lane with an 80 km/h limit. Five compounds
  (Soft, Medium, Hard, Intermediate, Wet) with wear and temperature. Press **B**, drive into the lane and
  the car stops in your team box, gets new tyres and repairs, and drives out.
- **Box crew:** Şef Düdük, a little purple van with a screen for a face, waves you in while Cıvata, a
  one-eyed robot on tracks, changes all four wheels.
- **Ghost mode** (four rules, chosen in race setup): **Smart** (default) ghosts the cars in a pile-up and a
  car about to ram another without braking; the car being rammed stays solid. **Pile-ups only** and **Off**
  are two more. Nobody is ghosted off the start. **Full ghost** turns contact off altogether: cars pass through
  each other on track and in the pits (walls stay solid), and nearby cars turn translucent.
- **Race control** (decided by the host): yellow and double-yellow flags by sector, green, red, blue,
  black-and-white and chequered, on lamp boards, the HUD and the map. A stuck car brings a virtual Safety Car,
  a blocked road the real one, which joins from the pit lane, collects the field and comes in with a lap's
  notice. Settings: Safety Car off / few / normal, rules off / simple (flags and warnings) / full (penalties
  for track limits, collisions that are plainly someone's fault, passing under flags, pit speeding and jump
  starts, served at a stop or added at the flag). Full ghost rooms get yellow flags only.
- **Car customiser** (Garage): team paint or your own design with six patterns, four finishes, colours,
  number, three-letter tag, helmet and an aero setup (balanced / high downforce / low drag). Saved to
  `user://custom_car.cfg` and seen by everyone online.

## Graphics

Five presets from **Potato** (integrated GPUs, 75% render scale with FSR 1.0) to **Ultra**, plus render scale,
FSR, MSAA, V-Sync and FPS cap in **Settings > Graphics**.

## Multiplayer

The host creates a room (UDP port 24240 by default) and shares a `host:port` string.

- **Same network:** copy the address in the lobby (every address is listed, the Radmin VPN one first).
- **Internet:** make a free UDP tunnel with [playit.gg](https://playit.gg) to local port 24240 and share
  the address playit shows, or put everyone on one Radmin VPN network and use the host's VPN IP.

Host and clients must run the same version. The host's machine is authoritative.

## Layout

```
data/      roster, tracks, circuit centrelines, localization, config
scripts/   autoload, car, track, gfx, camera, audio, race, net, ui
shaders/   car paint, carbon, tyres, asphalt, kerbs, water, sky, motion blur
scenes/    one small scene per screen (content is built in code)
tools/     validator, headless tests, screenshot/benchmark tools, Blender car generator
```

## Tests

```
python tools/validate_project.py
python tools/verify_audio.py
godot --headless --path . res://tools/smoke_test.tscn -- all 1     # 10 tracks, 24 AI cars
godot --headless --path . res://tools/track_test.tscn              # real lengths, no kinks, run-off surfaces
godot --headless --path . res://tools/laptime_test.tscn            # AI laps against each circuit's target time
godot --headless --path . res://tools/race_length_test.tscn        # lap choices, race time, tyre life
godot --headless --path . res://tools/full_race_test.tscn          # a whole Grand Prix with 24 cars
godot --path . res://tools/load_test.tscn                          # every circuit loads in under 20 s
godot --headless --path . res://tools/pit_entry_test.tscn          # who gets taken into the pits
godot --headless --path . res://tools/reset_test.tscn              # holding to get back on the track
godot --headless --path . res://tools/full_ghost_test.tscn         # no contact at all for five laps
godot --headless --path . res://tools/race_control_test.tscn       # flags, Safety Car, limits, penalties
godot --headless --path . res://tools/riviera_test.tscn            # Monte Azur: harbour, town, tunnel, AI in the narrow streets
godot --headless --path . res://tools/surroundings_test.tscn       # the other nine circuits' horizons and landmarks
godot --headless --path . res://tools/address_test.tscn            # which address the room hands out
godot --headless --path . res://tools/handling_test.tscn           # real keyboard and gamepad events
godot --headless --path . res://tools/corner_test.tscn             # turning radius, hairpins and S-bends
godot --headless --path . res://tools/input_test.tscn
godot --headless --path . res://tools/ground_test.tscn            # tarmac rubber, textured verge, short grass, guide blocks
godot --headless --path . res://tools/scenery_test.tscn           # woods, levels of detail, trackside, crowd
godot --headless --path . res://tools/light_test.tscn             # clear-weather sun, shade, haze, roadside shadows
godot --headless --path . res://tools/spray_test.tscn              # rain lamps, red glow, spray cloud, slanting rain, lens drops
godot --headless --path . res://tools/hud_test.tscn               # what is on screen when, layout, one message at a time
godot --headless --path . res://tools/guide_test.tscn              # corner and pit guidance, box crew
godot --headless --path . res://tools/damage_test.tscn
godot --headless --path . res://tools/pit_test.tscn                # full pit cycle on every track
godot --headless --path . res://tools/ghost_test.tscn
godot --headless --path . res://tools/pad_test.tscn
godot --headless --path . res://tools/debris_test.tscn             # fallen parts, launches, replication
godot --headless --path . res://tools/camera_test.tscn            # T-cam framing and the remembered view
godot --headless --path . res://tools/contact_test.tscn           # every accident type at three severities, rollover, starts
godot --headless --path . res://tools/crash_stats.tscn            # airborne / spins / damage over ten races
godot --path . res://tools/crash_shots.tscn -- <folder>           # picture sequence of each accident
godot --headless --path . res://tools/custom_test.tscn             # car designs, aero presets
godot --headless --path . res://tools/model_test.tscn              # car and driver parts, triangle budgets, detail levels
godot --path . res://tools/clearance_test.tscn                     # nothing built reaches over the road (needs a window)
godot --headless --path . res://tools/records_test.tscn            # best laps kept per circuit
godot --headless --path . res://tools/showroom_test.tscn           # studio and podium
godot --headless --path . res://tools/net_test.tscn -- host 2      # plus two "-- client" processes
godot --path . res://tools/bench.tscn                              # FPS on every preset
```

Sounds are generated by `python tools/generate_audio.py` (needs numpy) and checked with `python tools/verify_audio.py`.

## Release

Pushing a `v*` tag runs `.github/workflows/release.yml`, which exports Windows and Linux builds and
publishes them as a GitHub Release.

```
git tag v1.0.0 && git push origin v1.0.0
```

## Car model

The trees, leaf textures and advert boards (all brands invented) come from
`blender --background --factory-startup --python tools/generate_scenery.py` into `assets/models/scenery/`.

The car is modelled by code in Blender: `blender --background --factory-startup --python tools/generate_f1_car.py`
writes four detail levels to `assets/models/car/` (about 280k, 30k, 9k and 3k triangles) and bakes
`car_maps.png` (panel-line normals and ambient occlusion) on the graphics card when there is one.  Each part
is its own module in `tools/f1car/`, and the twelve teams differ in nose, sidepods and front-wing tips.  The
Safety Car comes from `tools/generate_safety_car.py`.  The results are committed, so playing and building
need no Blender.
