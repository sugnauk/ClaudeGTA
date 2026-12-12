#!/bin/bash
# Refresh the class cache (import) then load every script to surface parse errors.
cd "$(dirname "$0")/.."
timeout 300 godot --headless --editor --quit > /tmp/godot_import.txt 2>&1
timeout 300 godot --headless res://tests/check_scripts.tscn > /tmp/godot_check.txt 2>&1
grep -E "SCRIPT ERROR|FAILED|checked" -A1 /tmp/godot_check.txt | grep -v "^--$" | grep -v "GDScript backtrace" | head -${1:-40}
