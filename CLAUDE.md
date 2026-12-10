# TransportTycoon (Godot)

Standalone 3D transport management game built with Godot 4.7.2-stable (standard
build, no .NET). This is an independent project: do not use or look at code from
other FrogBox Games projects or from TransportTycoonUnity.

## Layout

- `project.godot`: engine config (Forward+ renderer, 1920x1080)
- `main.tscn` + `src/main.gd`: entry point (menu, game lifecycle, autosave, benchmark,
  command-line automation; the options are listed at the top of `main.gd`)
- `src/core`: constants and tables (`C`: cargo, vehicles, industries, costs), min-heap
- `src/sim`: the simulation, plain `RefCounted` classes with no nodes, so it runs headless:
  `World` (calendar, entities, finances), `MapData` (per-tile corner heights, rail/road
  bitmasks), `Builder` (all construction and demolition, with plan_* previews), `RailNet`
  (blocks, signals, reservations, A*), `RoadNet` (lanes, junctions), `Train`,
  `RoadVehicle`, `Vehicle` (orders, loading, transfers), `CargoSystem` (industries,
  towns, payment), `WorldGen`
- `src/render`: Node3D views and procedural meshes (terrain chunks, infrastructure,
  buildings, industries, MultiMesh vehicles, `Nature`: tree species, hedgerows and
  near-camera ground dressing); `shaders/` (`common.gdshaderinc` holds the noise
  helpers and the drifting cloud shadows every lit world material applies)
- `src/game`: `Game` (owns the World and views), camera rig, day/night, settings,
  save slots, benchmark network and runner
- `src/ui`: HUD, construction tool controller, windows, minimap, guide, menus;
  `ui_kit.gd` is the theme ("heritage enamel": ink panels, brass rule, spaced-capital
  headings), `emblem.gd` draws the winged-wheel mark
- `src/audio`: audio manager; the WAVs in `assets/audio` come from `tools/gen_audio.py`
- `tests/`: headless tests and acceptance scenarios (see below)
- `export_presets.cfg`: the "Windows Desktop" preset (x86_64, PCK embedded in the exe)
- `tools/`: `capture.sh` (Movie Maker screenshot), `shot.sh` (in-game screenshot with
  game arguments), `shotset.sh` (named comparison shots of the demo save),
  `bench.sh` (rendered benchmark), `check.sh` (compile every script), `gen_audio.py`

## Rendering notes

- Procedural meshes carry a material flag in UV.x. Object shader (`obj.gdshader`):
  0 plain, 1 window (lit at night), 2 lamp, 3 always glowing, 4 process glow
  (industries, only while working), 6 foliage sway, 8 shop/station glazing,
  9 asphalt, 10 gravel, 11 roof tiles, 12 brick, 13 metal, 14 paving, 15 wood,
  16 thatch, 17 corrugated sheet. `instance uniform float active` dims windows and
  turns process glow off for idle industries. Vehicle shader: 2 lamps, 3 glow,
  4 livery (tinted by INSTANCE_CUSTOM), 5 glass, 7 signal lamp, 8 bright steel, 9 brass.
- Global shader uniforms: `night`, `wind_time`, `cloud_amount`, `sun_dir`.
- Terrain colours come from two per-tile data textures (ground colour; mask:
  field/paved, shore, rock, forest floor) blended in `terrain.gdshader`; perfectly
  vertical terrain faces (levelled tiles) are drawn as stone retaining walls.
- Industries (`industry_view.gd`) scale stockpile meshes with real stock and switch
  smoke, machinery and glow with `Industry.working`. Steam driving wheels and rods are
  separate MultiMesh kinds animated from the train's odometer.
- `.github/workflows/build-windows.yml`: CI export, then a smoke test on Windows

## Time

The simulation advances in game days. At 1x one day lasts 2 real seconds
(`C.SECONDS_PER_DAY`); 2x/4x/8x divide that. Each frame advances at most 0.1 s of real
time times the speed, split into steps of at most 1/24 day, so results do not depend
on the frame rate. Pause stops the simulation; building, inspection and windows still
work. The day/night cycle is cosmetic and lasts 7 real minutes regardless of speed.

## Environment setup (Linux container)

Godot is not in the base image. To install the same version CI uses:

```bash
V=4.7.2; B=https://github.com/godotengine/godot/releases/download/$V-stable
curl -fsSLO $B/Godot_v${V}-stable_linux.x86_64.zip && unzip -o Godot_v${V}-stable_linux.x86_64.zip
install -m755 Godot_v${V}-stable_linux.x86_64 /usr/local/bin/godot
curl -fsSLO $B/Godot_v${V}-stable_export_templates.tpz          # ~1.3 GB
T=~/.local/share/godot/export_templates/$V.stable; mkdir -p $T
unzip -joq Godot_v${V}-stable_export_templates.tpz 'templates/version.txt' 'templates/windows_*x86_64*' -d $T
apt-get install -y mesa-vulkan-drivers   # software Vulkan (lavapipe) for screenshots
```

Already in the image: `xvfb-run`, Python 3.13 with numpy and Pillow (for procedural
assets), and git-lfs.

## Commands

```bash
godot --headless --path . --import            # build the .godot/ import cache (a fresh checkout needs this)
godot --headless --path . --export-release "Windows Desktop" build/windows/TransportTycoon.exe
godot --path . --headless --quit-after 60     # quick boot check, no rendering
tools/capture.sh                              # screenshot -> captures/capture.png
tools/check.sh                                # compile-check every script
```

## Tests

```bash
godot --headless --path . --script res://tests/test_signals.gd   # block signals, passing loop, no collisions
godot --headless --path . --script res://tests/test_road.gd      # road traffic, junction, level crossing
godot --headless --path . --script res://tests/test_save.gd      # save, reload, continue safely
godot --headless --path . --script res://tests/scenarios.gd      # acceptance scenarios 1,2,4,5,6,7,9
godot --headless --path . --script res://tests/scenarios.gd -- --only=2
godot --headless --path . --script res://tests/test_bench_sim.gd # simulation cost of the benchmark networks
tools/bench.sh 1280x720 30 50 100 250 500                        # rendered benchmark reports
```

The UI test drives the real interface with synthesized input and needs a rendered
window (the headless viewport is only 64x64):

```bash
printf '[display]\nwindow/size/viewport_width=1600\nwindow/size/viewport_height=900\n' > override.cfg
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan -- --seed=1950 --uitest
rm override.cfg
```

Headless scripts hang instead of exiting on a script error: always use `timeout`, and
read the error without a `grep` pipe. After adding a `class_name`, run `--import` once
so the class is registered.

`tests/make_demo_save.gd` builds a demo network into the manual save slot (it prints
"save: OK" and then has to be stopped by its timeout); then
`tools/shot.sh captures/x.png 1600x900 --load=manual --cam=x,y,dist,yaw --open=vehicle:4`
captures it, and `tools/shotset.sh PREFIX [RES] [names...]` captures the named set
(overview, town, dusk, night, steam, i_coal, menu, ...) to `captures/PREFIX_<name>.png`.
`tests/where.gd` prints where the demo save's towns, industries and vehicles are.

The benchmark report includes render CPU/GPU time, draw calls and primitives per
frame; `BENCH_ARGS=--quality=2 tools/bench.sh 1280x720 30 100` picks the quality preset
(`--quality=0..2` works for any run and is not saved).

`build/`, `captures/`, `.godot/` and `override.cfg` are gitignored.

## Screenshots for visual inspection

`tools/capture.sh` runs the game under Xvfb with Godot's Movie Maker
(`--write-movie`), so each frame is the engine's own rendered output, never a
desktop grab. Time is fixed at 30 fps, so captures are deterministic.

```bash
tools/capture.sh -s res://some_scene.tscn -f 90 -r 1280x720 -o captures/x.png
tools/capture.sh -d opengl3     # Compatibility renderer instead of Forward+/Vulkan
tools/capture.sh -k             # also keep every frame in captures/capture_frames/
```

- `-f` is the number of frames simulated before the last frame is kept (default 30).
- Resolution is applied through a temporary `override.cfg`, which is deleted on exit.
- Rendering runs on the CPU (llvmpipe), so allow about 20 s for a 1080p capture.
  Software rendering can differ slightly from a GPU, mostly in performance and in
  some post-processing effects.
- Open the PNG with the Read tool to inspect it.

## CI

On a push to `main`, on pull requests, or when run manually: Ubuntu downloads Godot and
checks it against the official SHA512 list (cached per version), imports the project,
exports the release build, and uploads the **TransportTycoon-windows-x64** artifact
(the exe). Then a `windows-latest` job runs the exe with `--headless --quit-after 120`
and fails if the exit code is not 0.

To change the Godot version, update `GODOT_VERSION` in the workflow, `config/features`
in `project.godot`, and this file.

## Git

- Binary assets (images, audio, models, fonts, `.res`/`.scn`) are stored with Git LFS
  (see `.gitattributes`). Text resources (`.tscn`, `.tres`, `.gd`, `.import`, `.uid`) stay in plain Git.
- Commit the `.import` and `.uid` files that Godot generates next to assets.
- Line endings are LF.
