extends Node
## Contracts. Handcrafted missions run fixed step lists from data; procedural
## contracts are generated from templates (deliver, multi-drop, collect,
## transport, steal, retrieve, protect, pursue, combat, investigate, escape,
## race) with random targets, rewards and complications (ambushes, police
## checkpoints). Also runs the first-session guide loop.

signal mission_started(m)
signal mission_ended(m, success: bool)
signal objective_changed(text: String)
signal offers_changed

var db := {}                     # id -> MissionTemplate
var offers: Array = []           # generated contract offers
var active := {}                 # running mission dictionary
var completed := {}              # template id -> times
var step_i := 0
var step := {}
var mission_vehicle: VehicleController = null
var mission_npcs: Array = []
var marker: Node3D = null
var _offer_t := 0.0
var _time_left := 0.0
var _step_state := {}
var _uid := 0
var guide_stage := 0
var guide_done := false

const GUIDE := [
	{"text": "Head outside and take a look around Walworth.", "event": "left_flat"},
	{"text": "Steal a car: walk up to a parked car and press F (Smash window / Pick lock).", "event": "stole_car"},
	{"text": "Sell the stolen car at Arch 42 Salvage (chop shop — marked on your map).", "event": "vehicle_sold"},
	{"text": "Big D at Borough Boxing wants to meet you. Take his contract: 'Welcome to the Estate'.", "event": "mission_h_first_job"},
	{"text": "Save up and buy your own motor at Southside Motors (£2,500+).", "event": "vehicle_bought"},
]

func _ready() -> void:
	db = DataDB.load_dir("missions")

# ================================================================ offers
func generate_offers() -> void:
	offers.clear()
	var proc := db.values().filter(func(t): return not t.handcrafted)
	proc.shuffle()
	for t in proc.slice(0, 7):
		if ReputationManager.rep < t.min_rep:
			continue
		offers.append(_make_offer(t))
	offers_changed.emit()

func _make_offer(t: MissionTemplate) -> Dictionary:
	_uid += 1
	var fac := t.faction
	if fac == "":
		var ids := GangManager.db.keys()
		fac = ids[randi() % ids.size()]
	var mult := 1.0 + ReputationManager.stage() * 0.25 + randf_range(-0.1, 0.2)
	return {"uid": _uid, "template": t.id, "title": t.display_name, "faction": fac, "reward": int(t.base_reward * mult / 10) * 10,
		"rep": t.rep_reward, "difficulty": t.difficulty, "briefing": t.briefing, "legal": t.legal, "time_limit": t.time_limit}

func handcrafted_for(fid: String) -> Array:
	var out := []
	for t in db.values():
		if t.handcrafted and t.faction == fid and not completed.has(t.id):
			out.append(t)
	out.sort_custom(func(a, b): return a.min_rep < b.min_rep)
	return out

func offers_for(fid: String) -> Array:
	return offers.filter(func(o): return o.faction == fid)

func is_mission_vehicle(v) -> bool:
	if v == null or not is_instance_valid(v):
		return false
	if v.has_meta("work"):
		return true
	return v == mission_vehicle and not active.is_empty()

func wants_prison() -> bool:
	return not active.is_empty() and step.get("type", "") == "get_jailed"

func has_hold_objective(site_id: String) -> bool:
	return not active.is_empty() and step.get("type", "") == "hold_site" and step.get("site", "") == site_id

func offer_prison_contact() -> void:
	var t: MissionTemplate = db.get("h_jailbreak")
	if t and not completed.has("h_jailbreak") and active.is_empty():
		Game.toast("Ray: 'Heard you're inside. If you get out, I've got work for you.'", "phone")

# ================================================================ start / end
func can_start(t: MissionTemplate) -> String:
	if not active.is_empty():
		return "Finish your current contract first."
	if PrisonManager.in_prison and t.id != "h_jailbreak":
		return "You're in prison."
	if ReputationManager.rep < t.min_rep:
		return "Needs %d reputation." % t.min_rep
	if GangManager.hostile(t.faction):
		return "They won't work with you."
	return ""

func start_handcrafted(id: String) -> void:
	var t: MissionTemplate = db.get(id)
	if t == null:
		return
	var why := can_start(t)
	if why != "":
		Game.toast(why, "error")
		return
	var steps: Array = []
	for s in t.steps:
		steps.append(s.duplicate())
	if id == "h_first_job":
		# the first job draws police attention halfway (teaches pursuit & escape)
		steps[1]["police_midway"] = true
		steps.insert(2, {"type": "lose_wanted", "text": "The police are onto you — lose them, or get nicked"})
	_begin({"uid": -1, "template": id, "title": t.display_name, "faction": t.faction, "reward": t.base_reward, "rep": t.rep_reward,
		"legal": t.legal, "time_limit": t.time_limit, "briefing": t.briefing, "success_text": t.success_text, "steps": steps})

func start_offer(uid: int) -> void:
	var o := {}
	for x in offers:
		if x.uid == uid:
			o = x
	if o.is_empty():
		return
	var t: MissionTemplate = db[o.template]
	var why := can_start(t)
	if why != "":
		Game.toast(why, "error")
		return
	offers.erase(o)
	offers_changed.emit()
	var m: Dictionary = o.duplicate()
	m["steps"] = _generate_steps(t, o)
	m["success_text"] = "Job done. Money's sent."
	_begin(m)

func _begin(m: Dictionary) -> void:
	active = m
	step_i = -1
	_time_left = float(m.time_limit)
	mission_vehicle = null
	mission_npcs.clear()
	mission_started.emit(m)
	Game.say(GangManager.faction(m.faction).leader if GangManager.faction(m.faction) else "Contact", m.briefing, 0.9)
	AudioManager.play("phone_notify", 0.7)
	_next_step()

func _end(success: bool, reason: String = "") -> void:
	if active.is_empty():
		return
	var m := active
	active = {}
	step = {}
	_clear_marker()
	UIManager.remove_blip("mission")
	for n in mission_npcs:
		if is_instance_valid(n) and n is NPC and n.state != "dead":
			n.static_npc = false
			n.state = "wander"
	mission_npcs.clear()
	if success:
		var reward: int = m.reward
		if reward > 0:
			EconomyManager.add(reward, m.title, not m.legal and m.template.begins_with("h_") == false and randf() < 0.5)
		ReputationManager.add(m.rep, m.title)
		GangManager.change(m.faction, 6 + int(m.rep * 0.3))
		completed[m.template] = int(completed.get(m.template, 0)) + 1
		StatsManager.inc("missions_done")
		AudioManager.play("mission_pass", 0.8)
		UIManager.show_banner("CONTRACT COMPLETE", Color(0.3, 1.0, 0.5))
		UIManager.show_report(m.title, [m.get("success_text", ""), "Paid: " + Game.money_str(reward), "+%d reputation" % m.rep])
		on_event("mission_" + m.template, {})
	else:
		StatsManager.inc("missions_failed")
		GangManager.change(m.faction, -4, false)
		AudioManager.play("mission_fail", 0.8)
		UIManager.show_banner("CONTRACT FAILED", Color(1.0, 0.3, 0.3))
		if reason != "":
			Game.toast(reason, "error")
	if is_instance_valid(mission_vehicle) and mission_vehicle != Game.player_vehicle():
		var mv := mission_vehicle
		get_tree().create_timer(30.0).timeout.connect(func():
			if is_instance_valid(mv) and mv.driver == null:
				VehicleManager.despawn(mv))
	mission_vehicle = null
	mission_ended.emit(m, success)
	objective_changed.emit("")

func abandon() -> void:
	_end(false, "Contract abandoned")

# ================================================================ generation
func _rand_point(min_d: float, max_d: float) -> Vector3:
	var pp := Game.player_pos()
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), min_d, max_d, Game.rng)
	if rp.is_empty():
		return pp + Vector3(200, 0, 0)
	var e: Dictionary = Game.city.edges[rp.edge]
	var dir = Game.city.edge_dir(rp.edge)
	var pt: Vector2 = rp.point + Vector2(dir.y, -dir.x) * (e.w * 0.5 + 1.5)
	return Vector3(pt.x, 0.12, pt.y)

func _generate_steps(t: MissionTemplate, o: Dictionary) -> Array:
	var fsite: String = GangManager.faction(o.faction).contact_site
	var amb := randf() < t.complication_chance
	var pol := randf() < t.police_chance
	var models := ["golfer_gti", "bavaria3", "audax4", "qashquay", "fiestro", "cooperton", "jagwire_xe", "range_rogue", "nine_eleven", "elise", "caprio"]
	match t.id:
		"proc_deliver":
			return [{"type": "give_item", "item": t.item_given}, {"type": "goto_point", "pos": _rand_point(250, 600), "text": "Deliver the package to the drop", "ambush": amb, "police": pol}, {"type": "take_item", "item": t.item_given}]
		"proc_multi_drop":
			var s := [{"type": "give_item", "item": t.item_given, "n": 3}]
			for i in 3:
				s.append({"type": "goto_point", "pos": _rand_point(150 + i * 120, 350 + i * 150), "text": "Drop %d of 3" % (i + 1), "police": pol and i == 1, "ambush": amb and i == 2})
				s.append({"type": "take_item", "item": t.item_given})
			return s
		"proc_collect":
			var p := _rand_point(200, 500)
			return [{"type": "goto_point", "pos": p, "text": "Go to the pickup", "ambush": amb}, {"type": "drop_items", "item": "package", "count": 1, "pos": p}, {"type": "collect_drop", "item": "package", "count": 1, "text": "Grab the package"}, {"type": "goto_site", "site": fsite, "text": "Bring it back", "police": pol}, {"type": "take_item", "item": "package"}]
		"proc_transport":
			var sp := _rand_point(120, 250)
			return [{"type": "spawn_vehicle", "model": "transporter", "pos": sp, "cargo": true}, {"type": "enter_mission_vehicle", "text": "Get in the van"}, {"type": "deliver_vehicle", "pos": _rand_point(400, 800), "text": "Deliver the van", "police": pol, "ambush": amb}]
		"proc_steal":
			var mdl: String = models[randi() % models.size()]
			return [{"type": "steal_model", "model": mdl, "text": "Steal a %s %s" % [VehicleManager.get_data(mdl).make, VehicleManager.get_data(mdl).display_name]}, {"type": "deliver_vehicle", "site": "chop_shop" if randf() < 0.5 else fsite, "text": "Deliver it undamaged", "min_condition": 0.6, "police": pol}]
		"proc_retrieve":
			var rp := _rand_point(250, 500)
			return [{"type": "goto_point", "pos": rp, "text": "Find the thieves"}, {"type": "clear_hostiles", "pos": rp, "count": 3 + t.difficulty, "text": "Deal with the thieves"}, {"type": "drop_items", "item": "cargo_crate", "count": 1, "pos": rp}, {"type": "collect_drop", "item": "cargo_crate", "count": 1, "text": "Recover the cargo"}, {"type": "goto_site", "site": fsite, "text": "Return the cargo", "police": pol}, {"type": "take_item", "item": "cargo_crate"}]
		"proc_protect":
			return [{"type": "escort_vehicle", "model": "transporter", "dest": _rand_point(400, 700), "text": "Escort the shipment", "ambush": true}]
		"proc_pursue":
			return [{"type": "pursue_target", "model": models[randi() % models.size()], "text": "Stop the thief (ram them)"}, {"type": "enter_mission_vehicle", "text": "Take the car back"}, {"type": "deliver_vehicle", "site": fsite, "text": "Return the car"}]
		"proc_combat":
			var cp := _rand_point(200, 450)
			return [{"type": "goto_point", "pos": cp, "text": "Go to the corner"}, {"type": "clear_hostiles", "pos": cp, "count": 4 + t.difficulty, "text": "Move the rivals on"}]
		"proc_investigate":
			var c := _rand_point(200, 400)
			return [{"type": "search_points", "center": c, "count": 3, "text": "Search the area for clues"}, {"type": "clear_hostiles", "pos": c, "count": 1, "text": "Deal with the grass", "flee": true}]
		"proc_escape":
			var ep := _rand_point(150, 300)
			return [{"type": "goto_point", "pos": ep, "text": "Pick up the package"}, {"type": "give_item", "item": "stolen_goods"}, {"type": "set_wanted", "stars": 3}, {"type": "lose_wanted", "text": "Lose the police tail"}, {"type": "goto_site", "site": fsite, "text": "Deliver the goods"}, {"type": "take_item", "item": "stolen_goods"}]
		"proc_race":
			var races := ["south_sprint", "embankment_p2p", "drift_wharf", "hatch_cup"]
			return [{"type": "race", "race": races[randi() % races.size()], "text": "Win the race"}]
	return [{"type": "goto_point", "pos": _rand_point(200, 400), "text": "Go to the location"}]

# ================================================================ step runner
func _next_step() -> void:
	step_i += 1
	_step_state = {}
	_clear_marker()
	UIManager.remove_blip("mission")
	if step_i >= active.steps.size():
		_end(true)
		return
	step = active.steps[step_i]
	var text: String = step.get("text", "")
	if text != "":
		objective_changed.emit(text)
	_setup_step()

func _site_pos(id: String) -> Vector3:
	var s: SiteNode = Game.world.site(id)
	if s == null:
		return Game.player_pos()
	if s.drive_in:
		return s.world_point(Vector3(0, 0.1, 0))
	return s.world_point(Vector3(0, 0.1, s.D * 0.5 + 2.0))

func _target_pos() -> Vector3:
	if step.has("site"):
		return _site_pos(step.site)
	if step.has("pos"):
		return step.pos
	return Vector3.INF

func _setup_step() -> void:
	match step.type:
		"give_item":
			InventoryManager.add_item(step.item, int(step.get("n", 1)))
			_next_step.call_deferred()
		"take_item":
			InventoryManager.remove_item(step.item, 1)
			_next_step.call_deferred()
		"set_wanted":
			WantedManager.set_stars(int(step.stars), "Contract heat")
			_next_step.call_deferred()
		"goto_site", "goto_point", "deliver_vehicle":
			var tp := _target_pos()
			_place_marker(tp)
			_step_state["start_d"] = Game.flat_dist(Game.player_pos(), tp)
		"spawn_vehicle":
			var at: Vector3 = step.get("pos", Vector3.ZERO)
			if step.has("site"):
				at = _site_pos(step.site)
			mission_vehicle = VehicleManager.spawn_vehicle(step.model, Transform3D(Basis(), at + Vector3.UP * 0.4), {"locked": false})
			if mission_vehicle:
				mission_vehicle.cargo = {"mission": true}
			_next_step.call_deferred()
		"enter_mission_vehicle":
			if mission_vehicle:
				UIManager.add_blip("mission", mission_vehicle, "car", Color(0.2, 0.7, 1.0))
		"steal_model":
			var near := VehicleManager.nearest_vehicle(Game.player_pos(), 400.0, func(v): return v.data.id == step.model and not v.owned)
			if near == null:
				var p := _rand_point(150, 300)
				near = VehicleManager.spawn_vehicle(step.model, Transform3D(Basis(Vector3.UP, randf() * TAU), p + Vector3.UP * 0.3), {"parked": true, "locked": true})
			if near:
				UIManager.add_blip("mission", near, "car", Color(0.2, 0.7, 1.0))
				_step_state["target"] = near
		"rob_site", "smash_cases", "hold_site":
			_place_marker(_site_pos(step.site))
			if step.type == "smash_cases":
				var s: SiteNode = Game.world.site(step.site)
				if s:
					s.set_meta("cases_smashed", 0)
		"lose_wanted":
			if WantedManager.stars == 0:
				_next_step.call_deferred()
		"passenger":
			var pos := Game.player_pos() + Vector3(2, 0, 2)
			var n := PedestrianManager.spawn_npc(pos, "civilian")
			n.name_tag = "DJ"
			n.state = "follow"
			n.target = Game.player
			PedestrianManager.register(n)
			mission_npcs.append(n)
			_step_state["npc"] = n
		"pursue_target":
			var p2 := _rand_point(160, 260)
			var v := VehicleManager.spawn_vehicle(step.model, Transform3D(Basis(), p2 + Vector3.UP * 0.3), {"locked": true})
			if v:
				if step.get("armoured", false):
					v.health = 2500.0
					v.mass *= 1.6
				var ai := VehicleAI.new(v)
				v.add_child(ai)
				v.ai = ai
				var nr = Game.city.nearest_road(Vector2(p2.x, p2.z))
				ai.place_on_edge(nr.edge, clampf(nr.t, 0.1, 0.9), true)
				v.set_npc_driver(true)
				mission_vehicle = v
				UIManager.add_blip("mission", v, "target", Color(1, 0.3, 0.2))
		"drop_items":
			var dp: Vector3 = step.get("pos", Game.player_pos())
			if mission_vehicle and is_instance_valid(mission_vehicle) and step_i > 0 and active.steps[step_i - 1].type == "pursue_target":
				dp = mission_vehicle.global_position
			for i in int(step.count):
				InteractionManager.spawn_pickup("item", dp + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), 1, step.item)
			_next_step.call_deferred()
		"collect_drop":
			_step_state["got"] = 0
			if step_i > 0 and active.steps[step_i - 1].type == "pursue_target" and mission_vehicle:
				for i in int(step.count):
					InteractionManager.spawn_pickup("item", mission_vehicle.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), 1, step.item)
			for pk in InteractionManager.pickups:
				if pk.item == step.item:
					_place_marker(pk.node.global_position)
					break
		"clear_hostiles":
			var cp: Vector3 = step.pos
			var list := []
			for i in int(step.count):
				var n2 := PedestrianManager.spawn_npc(cp + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)), "gang")
				n2.armed = ["bat", "knife", "pistol", ""][randi() % 4]
				n2.hostile = true
				PedestrianManager.register(n2)
				if step.get("flee", false):
					n2.name_tag = "The Grass"
				list.append(n2)
			mission_npcs.append_array(list)
			_step_state["hostiles"] = list
			_place_marker(cp)
		"search_points":
			var pts := []
			for i in int(step.count):
				var c: Vector3 = step.center
				pts.append(c + Vector3(randf_range(-40, 40), 0, randf_range(-40, 40)))
			_step_state["points"] = pts
			_place_marker(pts[0])
		"escort_vehicle":
			var sp := _rand_point(30, 60)
			var v2 := VehicleManager.spawn_vehicle(step.model, Transform3D(Basis(), sp + Vector3.UP * 0.3), {"locked": true})
			if v2:
				var ai2 := VehicleAI.new(v2)
				v2.add_child(ai2)
				v2.ai = ai2
				v2.set_npc_driver(true)
				ai2.max_speed_mult = 0.75
				ai2.set_goto(step.dest, func(): _step_state["arrived"] = true)
				mission_vehicle = v2
				UIManager.add_blip("mission", v2, "car", Color(0.3, 1.0, 0.4))
				_place_marker(step.dest)
		"race":
			RacingManager.start_race(step.race, true)
		"get_jailed", "prison_escape":
			if step.type == "prison_escape" and not PrisonManager.in_prison:
				_next_step.call_deferred()

func _place_marker(p: Vector3) -> void:
	_clear_marker()
	marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.6
	cm.bottom_radius = 1.6
	cm.height = 60.0
	cm.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.2, 0.25)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = mat
	marker.mesh = cm
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.spawn(marker, p + Vector3.UP * 30.0)
	UIManager.add_blip("mission", p, "objective", Color(1.0, 0.85, 0.2))

func _clear_marker() -> void:
	if marker and is_instance_valid(marker):
		marker.queue_free()
	marker = null

func _process(delta: float) -> void:
	_offer_t -= delta
	if _offer_t <= 0.0 and Game.is_playing:
		_offer_t = 360.0
		generate_offers()
	_guide_tick()
	if active.is_empty() or step.is_empty() or not Game.is_playing:
		return
	var p = Game.player
	if p == null:
		return
	if _time_left > 0.0:
		_time_left -= delta
		if _time_left <= 0.0:
			_end(false, "Out of time")
			return
	if is_instance_valid(mission_vehicle) and mission_vehicle.health <= 0.0 and step.type in ["deliver_vehicle", "enter_mission_vehicle", "escort_vehicle"]:
		_end(false, "The vehicle was destroyed")
		return
	var pp: Vector3 = p.global_position
	match step.type:
		"goto_site", "goto_point":
			var tp := _target_pos()
			var d := Game.flat_dist(pp, tp)
			if step.get("police_midway", false) and not _step_state.has("pol") and d < _step_state.start_d * 0.55:
				_step_state["pol"] = true
				WantedManager.set_stars(2, "Spotted carrying a suspicious package")
			if step.get("police", false) and not _step_state.has("pol") and d < _step_state.start_d * 0.5:
				_step_state["pol"] = true
				WantedManager.set_stars(2, "Police checkpoint")
			if step.get("ambush", false) and not _step_state.has("amb") and d < _step_state.start_d * 0.6:
				_step_state["amb"] = true
				_ambush()
			if d < (6.0 if p.vehicle == null else 9.0):
				_next_step()
		"deliver_vehicle":
			var v = p.vehicle
			var tp2 := _target_pos()
			if v and (v == mission_vehicle or (mission_vehicle == null and v.stolen)) and Game.flat_dist(v.global_position, tp2) < 9.0 and v.speed < 3.0:
				if v.condition() < float(step.get("min_condition", 0.0)):
					if not _step_state.has("warned"):
						_step_state["warned"] = true
						Game.say("Contact", "It's battered. I said undamaged!", 0.9)
					_end(false, "Vehicle too damaged")
					return
				p.exit_vehicle(true)
				var mv = v
				get_tree().create_timer(1.5).timeout.connect(func():
					if is_instance_valid(mv):
						VehicleManager.despawn(mv))
				_next_step()
			elif step.get("ambush", false) and not _step_state.has("amb") and Game.flat_dist(pp, tp2) < _step_state.start_d * 0.6:
				_step_state["amb"] = true
				_ambush()
			elif step.get("police", false) and not _step_state.has("pol") and Game.flat_dist(pp, tp2) < _step_state.start_d * 0.5:
				_step_state["pol"] = true
				WantedManager.set_stars(2, "Police checkpoint")
		"enter_mission_vehicle":
			if p.vehicle and p.vehicle == mission_vehicle:
				_next_step()
		"steal_model":
			if p.vehicle and p.vehicle.data.id == step.model and not p.vehicle.owned:
				mission_vehicle = p.vehicle
				_next_step()
		"lose_wanted":
			if WantedManager.stars == 0:
				_next_step()
		"passenger":
			var n = _step_state.get("npc")
			if n == null or not is_instance_valid(n) or n.state == "dead":
				_end(false, "The DJ didn't make it")
				return
			if p.vehicle and p.vehicle.data.seats > 1 and n.global_position.distance_to(p.vehicle.global_position) < 10.0:
				n.visible = false
				n.get_node("Shape").disabled = true
				n.state = "idle"
				n.reparent(p.vehicle)
				n.position = p.vehicle.seat_position(1) + Vector3(0, -0.45, -0.1)
				n.model.anim.sit = true
				mission_vehicle = p.vehicle
				n.visible = true
				_next_step()
		"hold_site":
			var s: SiteNode = Game.world.site(step.site)
			var hp := s.world_point(_point_local(s, step.get("point", "vault")))
			if InteractionManager.hold.is_empty() and Game.flat_dist(pp, hp) < 3.0 and not _step_state.has("held"):
				if step.has("wanted"):
					WantedManager.set_stars(int(step.wanted), "Bank alarm")
					CrimeManager.report("bank_robbery", hp, p)
				InteractionManager.start_hold(step.text, float(step.seconds), hp, 6.0, func():
					_step_state["held"] = true
					AudioManager.play("cash", 1.0)
					InventoryManager.add_item("cash_bag", 1)
					_next_step())
		"pursue_target":
			var t = mission_vehicle
			if t == null or not is_instance_valid(t):
				_end(false, "Target lost")
				return
			var dist := Game.flat_dist(pp, t.global_position)
			if t.ai and dist < 70.0 and t.ai.mode != "flee":
				t.ai.set_flee(Game.player_node_3d())
			if dist > 600.0:
				_end(false, "The target got away")
				return
			if t.health < 400.0 or (t.speed < 1.0 and dist < 15.0 and t.health < 900.0):
				if t.ai:
					t.ai.has_npc = false
					t.set_npc_driver(false)
					var thief := PedestrianManager.spawn_npc(t.door_world_pos("r"), "civilian")
					thief.flee_from(Game.player)
				t.locked = false
				t.health = maxf(t.health, 300.0)
				Game.toast("Target stopped!", "success")
				_next_step()
		"collect_drop":
			pass
		"clear_hostiles":
			var alive := 0
			for n in _step_state.hostiles:
				if is_instance_valid(n) and n.state != "dead":
					alive += 1
					if n.state in ["idle", "wander"] and Game.flat_dist(n.global_position, pp) < 30.0:
						if n.name_tag == "The Grass":
							n.flee_from(p)
						else:
							n.attack(p)
			if alive == 0:
				_next_step()
		"search_points":
			var pts: Array = _step_state.points
			if pts.size() > 0 and Game.flat_dist(pp, pts[0]) < 5.0:
				pts.pop_front()
				Game.toast("Found a clue (%d left)" % pts.size(), "info")
				if pts.is_empty():
					_next_step()
				else:
					_place_marker(pts[0])
		"escort_vehicle":
			var ev = mission_vehicle
			if ev == null or not is_instance_valid(ev):
				_end(false, "Shipment lost")
				return
			if Game.flat_dist(pp, ev.global_position) > 160.0:
				_end(false, "You lost the shipment")
				return
			if not _step_state.has("amb") and Game.flat_dist(ev.global_position, step.dest) < 250.0:
				_step_state["amb"] = true
				_ambush(ev)
			if _step_state.get("arrived", false) or Game.flat_dist(ev.global_position, step.dest) < 15.0:
				_next_step()

func _point_local(s: SiteNode, id: String) -> Vector3:
	for ip in s.interact_points:
		if ip.id == id:
			return ip.local
	return Vector3.ZERO

func _ambush(target_node: Node3D = null) -> void:
	var pp := Game.player_pos()
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), 60.0, 110.0, Game.rng)
	if rp.is_empty():
		return
	var pt: Vector2 = rp.point
	var v := VehicleManager.spawn_vehicle("bavaria3", Transform3D(Basis(), Vector3(pt.x, 0.4, pt.y)), {"locked": true, "paint": Color(0.1, 0.1, 0.1)})
	if v == null:
		return
	var ai := VehicleAI.new(v)
	v.add_child(ai)
	v.ai = ai
	v.set_npc_driver(true)
	ai.set_chase(target_node if target_node else Game.player_node_3d())
	ai.mode = "ram"
	ai.max_speed_mult = 1.3
	Game.toast("Ambush! Rivals are coming for you", "danger")
	get_tree().create_timer(60.0).timeout.connect(func():
		if is_instance_valid(v) and v.driver == null:
			VehicleManager.despawn(v))

# ================================================================ events
func on_event(ev: String, data: Dictionary) -> void:
	_guide_event(ev)
	if active.is_empty() or step.is_empty():
		return
	match step.type:
		"rob_site":
			if ev == "robbed" and data.get("site", "") == step.site:
				_next_step()
		"smash_cases":
			if ev == "case_smashed" and int(data.count) >= int(step.count):
				_next_step()
		"collect_drop":
			if ev == "picked_up" and data.get("item", "") == step.item:
				_step_state["got"] = int(_step_state.get("got", 0)) + 1
				if _step_state.got >= int(step.count):
					_next_step()
				else:
					for pk in InteractionManager.pickups:
						if pk.item == step.item:
							_place_marker(pk.node.global_position)
							break
		"get_jailed":
			if ev == "jailed":
				_next_step()
		"prison_escape":
			if ev == "escaped":
				_next_step()
		"race":
			if ev == "race_won":
				_next_step()
			elif ev == "race_lost":
				_end(false, "You lost the race")
	if ev == "player_died":
		_end(false, "You were hospitalised")
	elif ev == "jailed" and step.get("type", "") not in ["get_jailed", "prison_escape"]:
		_end(false, "You were arrested")

# ================================================================ guide
func _guide_tick() -> void:
	if guide_done or not Game.is_playing or Game.world == null:
		return
	if guide_stage == 0:
		var flat: SiteNode = Game.world.site("player_flat")
		if flat and Game.flat_dist(Game.player_pos(), flat.global_position) > 35.0:
			_guide_event("left_flat")

func guide_text() -> String:
	if guide_done or guide_stage >= GUIDE.size():
		return ""
	return GUIDE[guide_stage].text

func _guide_event(ev: String) -> void:
	if guide_done:
		return
	if ev == "picked_lock" or ev == "vehicle_stolen":
		ev = "stole_car"
	var hit := -1
	for i in range(guide_stage, GUIDE.size()):
		if GUIDE[i].event == ev:
			hit = i
			break
	if hit >= 0:
		guide_stage = hit + 1
		AudioManager.play("phone_notify", 0.6)
		if guide_stage == 2:
			UIManager.add_blip("guide", _site_pos("chop_shop"), "chop", Color(1, 0.6, 0.1), 0.0)
		elif guide_stage == 3:
			UIManager.remove_blip("guide")
			UIManager.add_blip("guide", _site_pos("gang_borough"), "gang", Color(1, 0.3, 0.3), 0.0)
		elif guide_stage == 4:
			UIManager.remove_blip("guide")
			UIManager.add_blip("guide", _site_pos("dealer_south"), "car", Color(0.3, 0.8, 1), 0.0)
		if guide_stage >= GUIDE.size():
			guide_done = true
			UIManager.remove_blip("guide")
			Game.toast("You're finding your feet. Check your phone for contracts, jobs and races.", "success")
		else:
			Game.toast(GUIDE[guide_stage].text, "guide")

func to_dict() -> Dictionary:
	return {"completed": completed, "guide_stage": guide_stage, "guide_done": guide_done}

func from_dict(d: Dictionary) -> void:
	completed = d.get("completed", {})
	guide_stage = int(d.get("guide_stage", 0))
	guide_done = bool(d.get("guide_done", false))
	active = {}
	step = {}
