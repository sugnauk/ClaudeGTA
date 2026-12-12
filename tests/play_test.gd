extends RefCounted
## End-to-end smoke test of the first gameplay loop: new game, walk, steal a
## car, drive, sell at chop shop, mission start, wanted/police, arrest/prison,
## death/hospital, save/load. Prints PASS/FAIL per step and saves screenshots.
var SHOTS: String = OS.get_environment("SHOTS") if OS.get_environment("SHOTS") != "" else OS.get_user_data_dir() + "/"
var root: Node
var fails := 0

func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await root.get_tree().physics_frame

func shot(n: String) -> void:
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	root.get_viewport().get_texture().get_image().save_png(SHOTS + "play_%s.png" % n)

func run(r: Node) -> int:
	root = r
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await frames(5)
	UIManager._clear_menu()
	var t0 := Time.get_ticks_msec()
	await main.start_game(0)
	print("start_game ms ", Time.get_ticks_msec() - t0)
	check("playing", Game.is_playing and Game.player != null)
	var p = Game.player
	await frames(60)
	check("player on ground", p.global_position.y > -1.0 and p.global_position.y < 3.0)
	await shot("01_flat")
	# walk forward
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	print("player pos ", p.global_position)
	await shot("02_walk")
	# traffic/peds spawned?
	await frames(120)
	print("vehicles ", VehicleManager.active.size(), " peds ", PedestrianManager.ambient.size(), " parked ", TrafficManager.parked.size(), " traffic ", TrafficManager.traffic.size())
	check("traffic spawned", TrafficManager.traffic.size() + TrafficManager.parked.size() > 0)
	check("peds spawned", PedestrianManager.ambient.size() > 0)
	# steal a car: spawn one next to player and enter
	var fwd: Vector3 = p.cam.forward_flat()
	var v := VehicleManager.spawn_vehicle("golfer_gti", Transform3D(Basis(Vector3.UP, 0), p.global_position + fwd * 4.0 + Vector3.UP * 0.5), {"locked": true, "parked": true})
	await frames(30)
	p.try_enter(v)
	await frames(200)
	check("entered vehicle", p.vehicle == v)
	check("vehicle stolen flag", v.stolen)
	await shot("03_in_car")
	# drive
	Input.action_press("accelerate")
	await frames(180)
	Input.action_release("accelerate")
	print("car speed after accel ", v.speed, " pos ", v.global_position)
	check("car moved", v.global_position.distance_to(p.global_position) < 5.0 and v.speed > 2.0)
	await shot("04_driving")
	Input.action_press("brake")
	await frames(120)
	Input.action_release("brake")
	# teleport to chop shop and sell
	var chop: SiteNode = Game.world.site("chop_shop")
	p.teleport(chop.world_point(Vector3(0, 0.4, -1.0)), chop.global_rotation.y)
	await frames(60)
	var cash0: int = EconomyManager.cash
	VehicleMarketManager.chop(v)
	await frames(10)
	check("sold car", EconomyManager.cash > cash0 and p.vehicle == null)
	print("guide stage ", MissionManager.guide_stage)
	await shot("05_chop")
	# mission
	MissionManager.start_handcrafted("h_first_job")
	await frames(10)
	check("mission active", not MissionManager.active.is_empty() and InventoryManager.has_item("package"))
	# wanted & police
	WantedManager.set_stars(3, "test")
	await frames(400)
	print("police units ", PoliceManager.units.size(), " officers ", PoliceManager.officers.size())
	check("police spawned", PoliceManager.units.size() > 0)
	await shot("06_police")
	# arrest -> prison
	PoliceManager.arrest_player()
	await frames(240)
	check("in prison", PrisonManager.in_prison)
	check("mission failed on arrest", MissionManager.active.is_empty())
	await shot("07_prison")
	PrisonManager.release(false)
	await frames(30)
	check("released", not PrisonManager.in_prison and WantedManager.stars == 0)
	UIManager.close_all()
	# death -> hospital
	p.die()
	await frames(60)
	check("dead", p.dead)
	await root.get_tree().create_timer(6.0).timeout
	check("revived", not p.dead)
	UIManager.close_all()
	# night + rain render
	TimeManager.minutes = 22 * 60.0
	WeatherManager.set_weather("rain", true)
	await frames(90)
	await shot("08_night_rain")
	# save & load
	EconomyManager.add(1234, "test")
	var money: int = EconomyManager.cash
	check("save", SaveManager.save_game(1))
	EconomyManager.cash = 0
	check("load", SaveManager.load_game(1))
	check("money restored", EconomyManager.cash == money)
	# dev console
	print(DevTools.run_command("economy"))
	# buy car at dealer
	EconomyManager.add(5000, "test")
	var dealer: SiteNode = Game.world.site("dealer_south")
	var bought = VehicleMarketManager.buy(VehicleManager.get_data("corsette"), Color.RED, dealer)
	check("bought car", bought != null and VehicleOwnershipManager.owned.size() == 1)
	# race
	p.teleport(dealer.world_point(Vector3(0, 0.3, dealer.D * 0.5 + 4.0)), 0)
	await frames(20)
	p.enter_vehicle(bought, 0)
	RacingManager.start_race("south_sprint", true)
	await frames(30)
	check("race started", RacingManager.is_racing())
	await shot("09_race")
	print("FAILS ", fails)
	return fails
