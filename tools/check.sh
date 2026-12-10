#!/usr/bin/env bash
# Compile-check every GDScript in src/ and tests/ headlessly; prints parse errors.
cd "$(dirname "$0")/.."
cat > /tmp/_check.gd <<'G'
extends SceneTree
func _initialize() -> void:
	var bad := 0
	for dir in ["res://src", "res://src/core", "res://src/sim", "res://src/render", "res://src/game", "res://src/ui", "res://src/audio", "res://tests"]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".gd"):
				var s = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					print("FAILED: ", dir, "/", f)
					bad += 1
	print("check done, failures: ", bad)
	quit(bad)
G
cp /tmp/_check.gd tests/_check.gd
timeout 120 godot --headless --path . --script res://tests/_check.gd 2>&1 | grep -E "SCRIPT ERROR|at: |FAILED|check done" | grep -v "GDScript::reload (res://tests/_check" | head -60
rm -f tests/_check.gd
