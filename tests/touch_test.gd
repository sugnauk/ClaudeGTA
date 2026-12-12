extends RefCounted
## Forces touch mode on and checks the touch overlay lays out and drives input.
var root: Node

func frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame

func run(r: Node) -> int:
	root = r
	var fails := 0
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await frames(5)
	UIManager._clear_menu()
	await main.start_game(0)
	UIManager.set_touch_mode(true)
	await frames(10)
	var t: TouchControls = UIManager.touch
	print("touch size ", t._vs(), " visible ", t.visible, " root size ", UIManager.root.size, " ctx ", t._ctx())
	var shown := 0
	for b in TouchControls.BUTTONS:
		if t._button_shown(b):
			shown += 1
	print("buttons shown ", shown)
	if shown < 10 or t._vs().x < 100:
		fails += 1
	t.stick = Vector2(0, -1)
	await frames(30)
	var moved := Input.get_action_strength("move_forward")
	print("move_forward strength ", moved)
	if moved < 0.9:
		fails += 1
	t.stick = Vector2.ZERO
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS") + "touch_desk.png")
	# driving layout
	var v := VehicleManager.spawn_vehicle("fiestro", Transform3D(Basis(), Game.player.global_position - Game.player.global_transform.basis.z * 0.0 + Game.camera_rig.forward_flat() * 5.0 + Vector3.UP * 0.5), {"locked": false})
	Game.player.enter_vehicle(v, 0)
	await frames(20)
	print("ctx ", t._ctx())
	t.held["gas"] = true
	var top := 0.0
	for i in 200:
		await frames(1)
		top = maxf(top, v.speed)
	print("top speed ", top, " accel ", Input.get_action_strength("accelerate"), " locked ", Game.player.input_locked, " ui ", Game.paused_by_ui)
	if t._ctx() != "car" or top < 2.0:
		fails += 1
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS") + "touch_car.png")
	t.held.erase("gas")
	print("FAILS ", fails)
	return fails
