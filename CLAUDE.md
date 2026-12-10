# TransportTycoon (Godot)

Standalone 3D transport management game built with Godot 4.7.2-stable (standard
build, no .NET). This is an independent project: do not use or look at code from
other FrogBox Games projects or from TransportTycoonUnity.

## Layout

- `project.godot`: engine config (Forward+ renderer, 1920x1080)
- `main.tscn`: placeholder scene that only checks rendering; replace it when gameplay starts
- `export_presets.cfg`: the "Windows Desktop" preset (x86_64, PCK embedded in the exe)
- `tools/capture.sh`: captures an engine-rendered screenshot (see below)
- `.github/workflows/build-windows.yml`: CI export, then a smoke test on Windows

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
```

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
