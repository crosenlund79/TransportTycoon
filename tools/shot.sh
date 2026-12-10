#!/usr/bin/env bash
# Engine-rendered screenshot of the game via an in-game viewport capture.
# Usage: tools/shot.sh out.png [WxH] [game args...]   e.g. --seed=5 --cam=64,64,40,45 --tod=0.5
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT=$(realpath -m "$1"); RES=${2:-1600x900}; shift 2 || true
OVR="$ROOT/override.cfg"
trap 'rm -f "$OVR"' EXIT
printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\n' "${RES%x*}" "${RES#*x}" > "$OVR"
mkdir -p "$(dirname "$OUT")"
timeout 300 xvfb-run -a -s "-screen 0 ${RES}x24" godot --path "$ROOT" --rendering-driver vulkan -- --capture="$OUT" "$@" 2>&1 | grep -vE "^\s*$" | grep -iE "error|warn|captured|generated" | head -30
