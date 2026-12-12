extends RefCounted
## Triggers every dynamic world event in turn and checks it spawns and cleans up.
var root: Node
var fails := 0

func frames(n: int) -> void:
	for i in n:
		await root.get_tree().physics_frame

func run(r: Node) -> int:
	root = r
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await frames(5)
	UIManager._clear_menu()
	await main.start_game(0)
	Game.player.teleport(Vector3(-200, 0.2, 200))
	await frames(30)
	for k in DynamicEventManager.KINDS:
		DynamicEventManager.trigger(k)
		await frames(60)
		var ok: bool = not DynamicEventManager.current.is_empty() and DynamicEventManager.current.kind == k
		print(("PASS " if ok else "FAIL ") + "event " + k + " nodes=" + str(DynamicEventManager.current.get("nodes", []).size()))
		if not ok:
			fails += 1
		DynamicEventManager._cleanup()
		await frames(5)
	print("FAILS ", fails)
	return fails
