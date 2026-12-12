extends Node
## Loads every script to surface parse errors. Run: godot --headless -s tests/check_scripts.gd
func _ready() -> void:
	var bad := 0
	var files := []
	_collect("res://scripts", files)
	for f in files:
		var s = load(f)
		if s == null or not s.can_instantiate():
			print("FAILED: ", f)
			bad += 1
	print("checked ", files.size(), " scripts, failures: ", bad)
	get_tree().quit(1 if bad > 0 else 0)

func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)
