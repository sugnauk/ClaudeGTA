extends Node
## Generic headless test runner: godot --headless res://tests/runner.tscn -- res://tests/xyz.gd
## The target script must define `func run(root: Node) -> int` (may await).
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <script>")
		get_tree().quit(2)
		return
	var s = load(args[0])
	if s == null:
		get_tree().quit(3)
		return
	var t = s.new()
	var code = await t.run(self)
	print("RESULT: ", code)
	get_tree().quit(code if code is int else 1)
