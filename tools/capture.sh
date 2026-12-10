#!/usr/bin/env bash
# Capture an engine-rendered frame of the game for visual inspection.
# Uses Godot's built-in Movie Maker (--write-movie): frames come straight from
# the engine's renderer, never from a desktop grab. Runs on a virtual X display
# (Xvfb) so it works in headless Linux containers.
#
# Usage: tools/capture.sh [-s res://scene.tscn] [-f frames] [-r WxH]
#                         [-o out.png] [-d vulkan|opengl3] [-k] [-- extra game args]
#   -s  scene to run (default: project main scene)
#   -f  frames to simulate before capture, at 30 fixed fps (default: 30)
#   -r  resolution (default: 1920x1080)
#   -o  output PNG (default: captures/capture.png)
#   -d  rendering driver: vulkan = Forward+ (default), opengl3 = Compatibility
#   -k  keep every frame in <out>_frames/ instead of only the last one
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
SCENE=""; FRAMES=30; RES=1920x1080; OUT="$ROOT/captures/capture.png"; DRIVER=vulkan; KEEP=0

while getopts "s:f:r:o:d:k" opt; do
  case $opt in
    s) SCENE=$OPTARG ;; f) FRAMES=$OPTARG ;; r) RES=$OPTARG ;;
    o) OUT=$OPTARG ;; d) DRIVER=$OPTARG ;; k) KEEP=1 ;;
    *) sed -n '2,16p' "$0"; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

# A fresh checkout has no .godot/ import cache yet.
[ -d "$ROOT/.godot/imported" ] || "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1

TMP="$(mktemp -d)"
# Movie Maker sizes frames from project settings, not --resolution, so the
# requested size goes in a temporary override.cfg (an engine feature).
OVERRIDE="$ROOT/override.cfg"
[ -e "$OVERRIDE" ] && { echo "capture: $OVERRIDE already exists; remove it first" >&2; exit 1; }
trap 'rm -rf "$TMP" "$OVERRIDE"' EXIT
printf '[display]\nwindow/size/window_width_override=%s\nwindow/size/window_height_override=%s\n' \
  "${RES%x*}" "${RES#*x}" > "$OVERRIDE"
mkdir -p "$(dirname "$OUT")"

# Movie Maker writes frame00000000.png, frame00000001.png, ...
xvfb-run -a -s "-screen 0 ${RES}x24" \
  "$GODOT" --path "$ROOT" --rendering-driver "$DRIVER" \
  --write-movie "$TMP/frame.png" --fixed-fps 30 --quit-after "$FRAMES" \
  ${SCENE:+"$SCENE"} "$@" >"$TMP/godot.log" 2>&1 || { cat "$TMP/godot.log"; exit 1; }

LAST="$(ls "$TMP"/frame*.png 2>/dev/null | sort | tail -n 1)"
[ -n "$LAST" ] || { cat "$TMP/godot.log"; echo "capture: no frames written" >&2; exit 1; }
cp "$LAST" "$OUT"
if [ "$KEEP" = 1 ]; then
  rm -rf "${OUT%.png}_frames"; mkdir -p "${OUT%.png}_frames"; mv "$TMP"/frame*.png "${OUT%.png}_frames/"
fi
grep -m1 -E "^(Vulkan|OpenGL)" "$TMP/godot.log" >&2 || true
echo "$OUT"
