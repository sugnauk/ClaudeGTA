extends Node
## Developer console (` or F1): spawn vehicles/NPCs, test missions, change
## wanted level, time, weather, money, teleport, regenerate nearby blocks,
## inspect the economy. Type "help" for commands.

var panel: PanelContainer
var input: LineEdit
var output: RichTextLabel
var god := false
var history: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	panel = PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(1100, 460)
	panel.visible = false
	layer.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	output = RichTextLabel.new()
	output.custom_minimum_size = Vector2(1080, 400)
	output.scroll_following = true
	output.bbcode_enabled = true
	v.add_child(output)
	input = LineEdit.new()
	input.placeholder_text = "command (help)"
	input.text_submitted.connect(_run)
	v.add_child(input)
	_print("[color=gold]Big Smoke dev console[/color] — type help")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_console") and Game.is_playing:
		panel.visible = not panel.visible
		if panel.visible:
			input.grab_focus()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Game.paused_by_ui = true
		else:
			Game.paused_by_ui = UIManager.phone_open
			UIManager._update_mouse()
		get_viewport().set_input_as_handled()

func _print(t: String) -> void:
	output.append_text(t + "\n")

func _process(_d: float) -> void:
	if god and Game.player and is_instance_valid(Game.player):
		Game.player.health = Game.player.max_health
		if Game.player.vehicle:
			Game.player.vehicle.health = 1000.0

func run_command(line: String) -> String:
	var a := line.strip_edges().split(" ", false)
	if a.is_empty():
		return ""
	var p = Game.player
	match a[0]:
		"help":
			return "money N | wanted 0-5 | spawn <vehicle> | vehicles | npc [role] [n] | give <item> [n] | items | tp <site> | sites | time H | weather <state> | mission <id> | missions | offers | rep N | skill <id> N | heal | god | kill | jail H | free | economy | regen | race <id> | job <id> | event <kind> | save | fps"
		"money":
			EconomyManager.add(int(a[1]) if a.size() > 1 else 10000, "Dev")
			return "cash now " + Game.money_str(EconomyManager.cash)
		"wanted":
			WantedManager.set_stars(int(a[1]) if a.size() > 1 else 0, "Dev")
			if WantedManager.stars == 0:
				WantedManager.clear()
			return "stars %d" % WantedManager.stars
		"spawn":
			var id := a[1] if a.size() > 1 else "golfer_gti"
			if VehicleManager.get_data(id) == null:
				return "unknown vehicle"
			var fwd: Vector3 = p.cam.forward_flat() if p.cam else Vector3.FORWARD
			var v := VehicleManager.spawn_vehicle(id, Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), p.global_position + fwd * 6.0 + Vector3.UP), {"locked": false})
			return "spawned " + (v.data.display_name if v else "nothing")
		"vehicles":
			return ", ".join(VehicleManager.all_ids())
		"npc":
			var role := a[1] if a.size() > 1 else "civilian"
			var n := int(a[2]) if a.size() > 2 else 1
			for i in n:
				var npc := PedestrianManager.spawn_npc(p.global_position + Vector3(randf_range(-5, 5), 0.2, randf_range(-5, 5)), role)
				PedestrianManager.register(npc)
				if role in ["goon", "gang"]:
					npc.attack(p)
			return "spawned %d %s" % [n, role]
		"give":
			InventoryManager.add_item(a[1], int(a[2]) if a.size() > 2 else 1)
			return "ok"
		"items":
			return ", ".join(InventoryManager.db.keys())
		"tp":
			var s: SiteNode = Game.world.site(a[1]) if a.size() > 1 else null
			if s == null:
				return "unknown site"
			p.teleport(MissionManager._site_pos(a[1]) + Vector3.UP * 0.3, s.global_rotation.y)
			return "teleported"
		"sites":
			return ", ".join(Game.world.sites.keys())
		"time":
			var h := int(a[1]) if a.size() > 1 else 12
			TimeManager.minutes = h * 60.0
			return TimeManager.clock_string()
		"weather":
			WeatherManager.set_weather(a[1] if a.size() > 1 else "clear", true)
			return WeatherManager.state
		"mission":
			if a.size() < 2 or not MissionManager.db.has(a[1]):
				return "unknown mission"
			if MissionManager.db[a[1]].handcrafted:
				MissionManager.start_handcrafted(a[1])
			else:
				var o := MissionManager._make_offer(MissionManager.db[a[1]])
				MissionManager.offers.append(o)
				MissionManager.start_offer(o.uid)
			return "started " + a[1]
		"missions":
			return ", ".join(MissionManager.db.keys())
		"offers":
			MissionManager.generate_offers()
			return "%d offers" % MissionManager.offers.size()
		"rep":
			ReputationManager.add(int(a[1]) if a.size() > 1 else 100, "Dev")
			return "rep %d (%s)" % [ReputationManager.rep, ReputationManager.stage_name()]
		"skill":
			SkillManager.add_xp(a[1], float(a[2]) if a.size() > 2 else 100.0)
			return "%s level %d" % [a[1], SkillManager.level(a[1])]
		"heal":
			p.heal(999)
			p.armour = 100.0
			return "healed"
		"god":
			god = not god
			return "god " + str(god)
		"kill":
			p.die()
			return "ouch"
		"jail":
			PrisonManager.send_to_prison(int(a[1]) if a.size() > 1 else 12, [])
			return "jailed"
		"free":
			PrisonManager.release(false)
			return "released"
		"economy":
			var lines := ["cash %s bank %s dirty %s" % [Game.money_str(EconomyManager.cash), Game.money_str(EconomyManager.bank), Game.money_str(EconomyManager.dirty)],
				"earned %s spent %s" % [Game.money_str(EconomyManager.earned_total), Game.money_str(EconomyManager.spent_total)],
				"chop sold today %d, wanted list %s" % [VehicleMarketManager.sold_today, str(VehicleMarketManager.wanted_list)],
				"businesses %s" % str(BusinessManager.owned.keys()), "properties %s" % str(PropertyManager.owned)]
			for e in EconomyManager.log.slice(0, 6):
				lines.append("  %s %s %s" % [e.t, e.amount, e.reason])
			return "\n".join(lines)
		"regen":
			WorldStreamingManager.rebuild_near(p.global_position)
			return "rebuilt nearby blocks"
		"race":
			RacingManager.start_race(a[1] if a.size() > 1 else "south_sprint", false)
			return "race"
		"job":
			JobManager.start(a[1] if a.size() > 1 else "taxi")
			return "job"
		"event":
			DynamicEventManager.trigger(a[1] if a.size() > 1 else "mugging")
			return "event"
		"save":
			return "saved" if SaveManager.save_game() else "save refused: " + SaveManager.can_save()
		"fps":
			Game.settings.show_fps = not Game.settings.show_fps
			return "fps " + str(Game.settings.show_fps)
	return "unknown command"

func _run(line: String) -> void:
	input.clear()
	history.append(line)
	_print("> " + line)
	_print(run_command(line))
