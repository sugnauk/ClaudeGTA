extends RefCounted
## Builds the world and renders screenshots from several viewpoints.
func run(root: Node) -> int:
	var w = load("res://scripts/world/world.gd").new()
	root.add_child(w)
	var t0 := Time.get_ticks_msec()
	await w.build_world()
	print("world built ms: ", Time.get_ticks_msec() - t0)
	Game.is_playing = true
	var cam := Camera3D.new()
	cam.far = 2500
	root.add_child(cam)
	cam.current = true
	var shots: Array = [
		["street_south", Vector3(-118, 3.0, 168), Vector3(-90, 2, 140), 13.0],
		["aerial_central", Vector3(-150, 90, 120), Vector3(-120, 0, -60), 15.0],
		["river", Vector3(-60, 25, 40), Vector3(150, 0, -10), 11.0],
		["canary", Vector3(380, 60, 150), Vector3(600, 40, 50), 16.0],
		["night_street", Vector3(-30, 3.0, -230), Vector3(10, 3, -260), 22.5],
	]
	for s in shots:
		TimeManager.minutes = s[3] * 60.0
		WorldStreamingManager.focus_override = s[1]
		WorldStreamingManager.update_streaming(true)
		cam.global_position = s[1]
		cam.look_at(s[2])
		for i in 8:
			await root.get_tree().process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("/tmp/claude-0/s/487801737889/scratchpad/shot_%s.png" % s[0])
		print("shot ", s[0], " chunks loaded ", WorldStreamingManager.loaded.size())
	return 0
