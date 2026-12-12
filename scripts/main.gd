extends Node
## Game flow: main menu → loading (world build) → play. Handles new game /
## load, session reset when returning to the menu, and death → hospital.

var world: Node3D
var _building := false

func _ready() -> void:
	Game.is_playing = false
	get_tree().paused = false
	_reset_session()
	# a dim backdrop camera for the menu
	var cam := Camera3D.new()
	cam.name = "MenuCam"
	add_child(cam)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.06, 0.09)
	env.environment = e
	env.name = "MenuEnv"
	add_child(env)
	UIManager.open_main_menu(self)
	if not Game.player_died.is_connected(_on_player_died):
		Game.player_died.connect(_on_player_died)
	# automation hook: ?autostart in URL or --autostart on the command line
	if "--autostart" in OS.get_cmdline_user_args() or (OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search")).contains("autostart")):
		UIManager._clear_menu()
		start_game(0)

func _reset_session() -> void:
	EconomyManager.reset()
	InventoryManager.items.clear()
	InventoryManager.owned_clothes.clear()
	SkillManager.from_dict({})
	StatsManager.stats.clear()
	ReputationManager.from_dict({"rep": 0})
	GangManager.reset()
	VehicleOwnershipManager.from_dict({})
	VehicleMarketManager.refresh_wanted()
	VehicleMarketManager.sold_today = 0
	MissionManager.from_dict({})
	MissionManager.offers.clear()
	MissionManager.mission_vehicle = null
	PropertyManager.reset()
	BusinessManager.owned.clear()
	WantedManager.clear()
	PrisonManager.in_prison = false
	PrisonManager.guards.clear()
	PrisonManager.inmates.clear()
	PoliceManager.units.clear()
	PoliceManager.officers.clear()
	PoliceManager.patrols.clear()
	PoliceManager.roadblocks.clear()
	PoliceManager.heli = null
	PedestrianManager.ambient.clear()
	PedestrianManager.statics.clear()
	PedestrianManager.extra.clear()
	PedestrianManager.city = null
	TrafficManager.traffic.clear()
	TrafficManager.parked.clear()
	TrafficManager.signal_lamps.clear()
	TrafficManager.city = null
	TrafficManager.bus = null
	VehicleManager.active.clear()
	InteractionManager.sites.clear()
	InteractionManager.custom.clear()
	InteractionManager.pickups.clear()
	InteractionManager.hold = {}
	JobManager.job = ""
	JobManager.task = {}
	RacingManager.active = {}
	DynamicEventManager.current = {}
	WorldStreamingManager.world = null
	UIManager.blips.clear()
	UIManager.close_all()
	if UIManager.phone_open:
		UIManager.toggle_phone()
	UIManager.map_panel.visible = false
	TimeManager.day = 1
	TimeManager.minutes = 9 * 60.0
	WeatherManager.set_weather("cloudy", true)
	SaveManager.play_time = 0.0
	Game.player = null
	Game.city = null
	Game.world = null
	Game.world_root = null

func start_game(slot: int) -> void:
	if _building:
		return
	_building = true
	UIManager.show_loading(true)
	AudioManager.set_music("")
	for n in ["MenuCam", "MenuEnv"]:
		if has_node(n):
			get_node(n).queue_free()
	var W: GDScript = load("res://scripts/world/world.gd")
	world = W.new()
	add_child(world)
	world.progress.connect(UIManager.set_loading)
	await world.build_world()
	world.apply_quality()
	UIManager.set_loading(0.97, "Waking up in Walworth...")
	await get_tree().process_frame
	# player
	var p := PlayerController.new()
	var spawn := PropertyManager.spawn_point()
	world.dynamic_root.add_child(p)
	p.global_position = spawn.origin
	p.rotation.y = spawn.basis.get_euler().y
	if p.cam:
		p.cam.yaw = p.rotation.y + PI
	Game.player = p
	if slot > 0:
		SaveManager.load_game(slot)
	else:
		_new_game_setup(p)
	WorldStreamingManager.update_streaming(true)
	await get_tree().process_frame
	UIManager.show_loading(false)
	Game.is_playing = true
	UIManager._update_mouse()
	Game.player_spawned.emit(p)
	Game.game_started.emit()
	MissionManager.generate_offers()
	_building = false
	if slot == 0:
		_intro()

func _new_game_setup(p) -> void:
	EconomyManager.reset()
	InventoryManager.add_item("sandwich", 1, true)
	InventoryManager.add_item("phone_burner", 1, true)
	TimeManager.day = 1
	TimeManager.minutes = 9 * 60.0
	WeatherManager.set_weather("cloudy", true)
	p.heal(999)

func _intro() -> void:
	await get_tree().create_timer(1.0).timeout
	Game.say("Mum (text)", "Rent's due Friday love. Don't do anything stupid. x", 1.15)
	await get_tree().create_timer(4.0).timeout
	Game.toast("Welcome to The Big Smoke. £500 to your name, a flat on the Wendover Estate, and a whole city to take.", "guide")
	Game.toast(MissionManager.guide_text(), "guide")
	Game.toast("Tab: phone • M: map • F: interact • Esc: pause/controls", "info")

func _on_player_died() -> void:
	if not Game.is_playing:
		return
	AudioManager.play("wasted", 0.9)
	UIManager.show_banner("HOSPITALISED", Color(1, 0.3, 0.3))
	MissionManager.on_event("player_died", {})
	if JobManager.on_shift():
		JobManager.stop("You were hospitalised.")
	await get_tree().create_timer(4.0).timeout
	UIManager.fade(func():
		var lost := EconomyManager.lose_cash_share(0.2, "Dropped while unconscious")
		var fee := EconomyManager.charge(mini(1500, 200 + int(EconomyManager.total() * 0.03)), "Hospital fee")
		WantedManager.clear()
		PoliceManager._stand_down()
		TimeManager.skip_hours(4)
		var h: SiteNode = Game.world.site("hospital")
		var pos := h.world_point(Vector3(0, 0.15, h.D * 0.5 + 2.5)) if h else Game.START_POS
		Game.player.revive(pos, h.global_rotation.y if h else 0.0)
		UIManager.show_report("St Thomas' A&E", ["You were patched up and discharged.", "Hospital fee: " + Game.money_str(fee), "Cash lost: " + Game.money_str(lost)]))
