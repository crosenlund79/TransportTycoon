#!/usr/bin/env bash
# Runs the in-game benchmark (rendered) for each vehicle count and prints the reports.
# Usage: tools/bench.sh [WxH] [seconds] [counts...]   e.g. tools/bench.sh 1280x720 30 50 100 250 500
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RES=${1:-1280x720}; SECS=${2:-30}; shift 2 || true
COUNTS=${*:-50 100 250 500}
OVR="$ROOT/override.cfg"
trap 'rm -f "$OVR"' EXIT
printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\nwindow/vsync/vsync_mode=0\n' "${RES%x*}" "${RES#*x}" > "$OVR"
for n in $COUNTS; do
  timeout 600 xvfb-run -a -s "-screen 0 ${RES}x24" godot --path "$ROOT" --rendering-driver vulkan -- --benchrun="$n" --benchsecs="$SECS" ${BENCH_ARGS:-} 2>&1 \
    | grep -A12 "Transport Tycoon benchmark"
  echo
done
