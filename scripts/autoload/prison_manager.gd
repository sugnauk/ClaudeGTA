extends Node
## HMP Wandle — a playable prison. Sentences are in game hours. Time inside runs
## faster; working in the laundry, lifting weights and keeping out of trouble
## reduce the sentence. Inmate contacts offer favours (contraband runs) that
## pay off with a maintenance keycard. Escape via the laundry van gate (keycard)
## or the yard ladder when the guards look away — escaping makes you 3★ wanted.

signal entered
signal released(escaped: bool)

var in_prison := false
var sentence := 0.0           # hours remaining
var served := 0.0
var held_items := {}          # legal items held at reception
var held_appearance := {}
var task := ""                # current inmate task
var has_keycard := false
var laundry_shifts := 0
var favours := 0
var guards: Array = []
var inmates: Array = []
var _t := 0.0
var _alarm := false
var _escape_route := ""
var pb: PrisonBuilder

const TIME_MULT := 6.0        # prison time runs 6x faster

func send_to_prison(hours: int, report_lines: Array = []) -> void:
	pb = Game.world.prison
	var p = Game.player
	hours = clampi(hours, 6, 96)
	sentence = hours
	served = 0.0
	in_prison = true
	_alarm = false
	task = ""
	has_keycard = false
	held_items = InventoryManager.items.duplicate()
	InventoryManager.items.clear()
	InventoryManager.changed.emit()
	held_appearance = p.appearance.duplicate()
	var app := held_appearance.duplicate()
	app.top = CharacterModel.TOPS.find("prison")
	app.legs = 1
	app.legs_col = 5
	app.hat = 0
	p.set_appearance(app)
	p.weapon_id = ""
	p.state = "normal"
	p.model.anim.hands_up = false
	p.teleport(pb.markers.cell, PI)
	pb.set_gate_open(pb.main_gate, false)
	pb.set_gate_open(pb.maint_gate, false)
	_spawn_population()
	StatsManager.inc("days_in_prison", hours / 24.0)
	entered.emit()
	MissionManager.on_event("jailed", {})
	report_lines.append("Sentenced to %d hours at HMP Wandle." % hours)
	report_lines.append("Work in the laundry or hit the weights to cut your time — or find another way out...")
	UIManager.show_report("HMP Wandle", report_lines)
	AudioManager.play("cell_door", 0.8)

func _spawn_population() -> void:
	_clear_population()
	var pts: Array = pb.markers.patrol
	for i in 4:
		var g := PedestrianManager.spawn_npc(pts[i % pts.size()], "prison_guard")
		g.static_npc = true
		g.set_meta("patrol_i", i)
		PedestrianManager.register(g)
		guards.append(g)
	var spots := [pb.markers.yard, pb.markers.rec, pb.markers.food, pb.markers.weights, pb.markers.yard + Vector3(6, 0, 3), pb.markers.rec + Vector3(-3, 0, 2)]
	for s in spots:
		var n := PedestrianManager.spawn_npc(s, "prisoner")
		n.static_npc = true
		n.state = "idle"
		PedestrianManager.register(n)
		inmates.append(n)
	for key in ["inmate_contact", "inmate_fixer"]:
		var c := PedestrianManager.spawn_npc(pb.markers[key], "prisoner")
		c.static_npc = true
		c.name_tag = "Big Tel" if key == "inmate_contact" else "The Fixer"
		PedestrianManager.register(c)
		inmates.append(c)
	var desk := PedestrianManager.spawn_npc(pb.markers.guard_desk, "prison_guard")
	desk.static_npc = true
	PedestrianManager.register(desk)
	guards.append(desk)

func _clear_population() -> void:
	for n in guards + inmates:
		if is_instance_valid(n):
			n.queue_free()
	guards.clear()
	inmates.clear()

func sentence_left_str() -> String:
	return "%dh %02dm" % [int(sentence), int(fmod(sentence, 1.0) * 60)]

## Interaction handlers called by InteractionManager for prison points.
func interact(id: String) -> void:
	match id:
		"laundry_pick":
			if task == "":
				task = "laundry"
				Game.player.carrying = "laundry"
				Game.player.model.set_held("laundry")
				Game.toast("Carry the laundry to the van bay", "info")
			elif task == "contraband_pick":
				task = "contraband"
				Game.toast("Hidden the package in the laundry. Deliver it to Big Tel in the yard.", "info")
		"laundry_drop":
			if task == "laundry":
				task = ""
				Game.player.carrying = ""
				Game.player.model.set_held("")
				laundry_shifts += 1
				reduce(2.0, "Laundry shift")
				EconomyManager.add(15, "Prison wages")
				if has_keycard:
					Game.toast("The maintenance gate is right there... (use your keycard at the gate)", "info")
		"weights":
			UIManager.fade(func():
				SkillManager.add_xp("strength", 25.0)
				reduce(1.0, "Exercise")
				TimeManager.skip_hours(1))
		"food":
			Game.player.heal(40)
			Game.toast("Prison grub. Could be worse.", "info")
		"rec":
			reduce(0.5, "Good behaviour")
			Game.toast("You watch some daytime telly.", "info")
		"phone":
			Game.say("You", "It's me. I'm inside. Sort it out.", 1.0)
			GangManager.change("independents", 3)
			MissionManager.offer_prison_contact()
		"inmate_contact":
			if task == "contraband":
				task = ""
				favours += 1
				Game.say("Big Tel", "Lovely. You're alright, you are. Go see the Fixer.", 0.8)
				ReputationManager.add(15, "Prison favour")
			else:
				Game.say("Big Tel", "Need a favour. Grab my package from the laundry pile, bring it here.", 0.8)
				task = "contraband_pick"
		"inmate_fixer":
			if favours > 0 and not has_keycard:
				has_keycard = true
				Game.say("The Fixer", "Maintenance keycard. Laundry van leaves through the side gate. Don't get seen.", 0.9)
				Game.toast("Got: maintenance keycard", "item")
			elif has_keycard:
				Game.say("The Fixer", "What you still doing here?", 0.9)
			else:
				Game.say("The Fixer", "Do Big Tel a favour first. Then we talk.", 0.9)
		"maint_gate":
			if has_keycard:
				_escape("gate")
			else:
				Game.toast("Locked. Needs a maintenance keycard.", "info")
		"ladder":
			if _guards_watching(pb.markers.ladder, 22.0):
				Game.toast("A guard is watching the ladder.", "error")
			else:
				Game.player.start_ladder({"bottom": pb.markers.ladder, "top": pb.markers.ladder_top, "exit_dir": Vector3(0, 0, 1.0)})
				_escape_route = "ladder"
		"cell_bed":
			UIManager.confirm("Serve the rest of your sentence (%s)?" % sentence_left_str(), func(): serve_all())

func reduce(hours: float, why: String) -> void:
	sentence = maxf(0.0, sentence - hours)
	Game.toast("-%s sentence (%s). Remaining %s" % [str(snappedf(hours, 0.5)) + "h", why, sentence_left_str()], "info")
	if sentence <= 0.0:
		release(false)

func serve_all() -> void:
	UIManager.fade(func():
		TimeManager.skip_hours(int(ceil(sentence)))
		release(false))

func _guards_watching(p: Vector3, r: float) -> bool:
	for g in guards:
		if is_instance_valid(g) and g.state != "dead" and g.global_position.distance_to(p) < r and g.can_see(p + Vector3.UP, r):
			return true
	return false

func _escape(route: String) -> void:
	if route == "gate":
		pb.set_gate_open(pb.maint_gate, true)
		Game.player.teleport(pb.markers.maint_gate + Vector3(0, 0, 4.0), 0.0)
	_finish_escape()

func _finish_escape() -> void:
	in_prison = false
	sentence = 0.0
	StatsManager.inc("escapes")
	_restore_player(false)
	WantedManager.set_stars(3, "Escaped from HMP Wandle")
	CrimeManager.record.append("prison_escape")
	MissionManager.on_event("escaped", {})
	ReputationManager.add(60, "Escaped from prison")
	released.emit(true)
	_clear_population_later()

func _clear_population_later() -> void:
	get_tree().create_timer(20.0).timeout.connect(func():
		if not in_prison:
			_clear_population())

func release(escaped: bool) -> void:
	if not in_prison:
		return
	in_prison = false
	sentence = 0.0
	_restore_player(true)
	Game.player.teleport(pb.markers.release, PI)
	released.emit(escaped)
	UIManager.show_report("Released", ["You've served your time. Your belongings have been returned.", "Laundry shifts worked: %d" % laundry_shifts])
	_clear_population()
	WantedManager.clear()

func _restore_player(return_items: bool) -> void:
	var p = Game.player
	if not held_appearance.is_empty():
		p.set_appearance(held_appearance)
	if return_items:
		for k in held_items.keys():
			var it: ItemData = InventoryManager.item(k)
			if it and not it.illegal:
				InventoryManager.items[k] = held_items[k]
	held_items.clear()
	p.carrying = ""
	InventoryManager.changed.emit()

func _process(delta: float) -> void:
	if not in_prison or Game.player == null:
		return
	# prison time passes faster; sentence counts down with it
	var game_hours := delta * TIME_MULT * 24.0 / TimeManager.DAY_REAL_SECONDS
	TimeManager.advance(delta * (TIME_MULT - 1.0) * 1440.0 / TimeManager.DAY_REAL_SECONDS)
	sentence -= game_hours
	served += game_hours
	if sentence <= 0.0:
		release(false)
		return
	var pp: Vector3 = Game.player.global_position
	# ladder escape completes when the player drops outside the wall
	if _escape_route == "ladder" and Game.player.state != "ladder" and not PrisonBuilder.RECT.grow(-3.0).has_point(Vector2(pp.x, pp.z)):
		_escape_route = ""
		_finish_escape()
		return
	if _escape_route == "ladder" and Game.player.state == "normal" and pp.y > 5.0:
		Game.player.teleport(pb.markers.outside_drop, 0.0)
	# guard patrols
	_t -= delta
	if _t <= 0.0:
		_t = 1.0
		var pts: Array = pb.markers.patrol
		for g in guards:
			if not is_instance_valid(g) or not g.has_meta("patrol_i") or g.state == "fight":
				continue
			if g.state == "idle":
				var i: int = (int(g.get_meta("patrol_i")) + 1) % pts.size()
				g.set_meta("patrol_i", i)
				g.go_to(pts[i])
		# out-of-bounds: if seen on the roof / walls, guards respond
		if pp.y > 3.0 and _guards_watching(pp, 35.0) and Game.player.state != "ladder":
			for g in guards:
				if is_instance_valid(g):
					g.attack(Game.player)
			sentence += 4.0
			Game.toast("Spotted! +4h sentence", "error")
