#!/usr/bin/env bash
# Run a headless GDScript (extends SceneTree) with a timeout; prints filtered output.
# Usage: tools/run_script.sh res://tests/foo.gd [timeout_s] [-- args]
cd "$(dirname "$0")/.."
S=$1; T=${2:-300}; shift; shift || true
timeout "$T" godot --headless --path . --script "$S" "$@" 2>&1 | grep -v "^\s*$"
exit ${PIPESTATUS[0]}
