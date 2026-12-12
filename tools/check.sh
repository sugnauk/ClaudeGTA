#!/bin/bash
# Refresh the class cache (import) then load every script to surface parse errors.
# Usage: tools/check.sh [max_lines]   (set GODOT=/path/to/godot to override the binary)
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
timeout 300 "$G" --headless --editor --quit > /tmp/godot_import.txt 2>&1
timeout 300 "$G" --headless res://tests/check_scripts.tscn > /tmp/godot_check.txt 2>&1
grep -E "SCRIPT ERROR|FAILED|checked" -A1 /tmp/godot_check.txt | grep -v "^--$" | grep -v "GDScript backtrace" | head -${1:-40}
grep -q "failures: 0" /tmp/godot_check.txt
