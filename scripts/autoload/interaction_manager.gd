extends Node
## Context interactions: finds the best thing to interact with near the player
## (site counters, doors, vehicles, pickups, prison points, mission markers),
## shows the prompt, and dispatches the action. Also runs timed "hold" actions
## (robbing a till, cracking a vault) and money/item pickups.

signal prompt_changed(text: String)

var sites: Array = []
var custom: Array = []         # [{id, pos, radius, prompt, cb, owner}]
var pickups: Array = []        # [{node, kind, amount, item}]
var best := {}
var hold := {}                 # {t, total, label, cb, pos, radius}
var _scan_t := 0.0
var _last_prompt := ""

func register_site(s) -> void:
	sites.append(s)

func add_point(id: String, pos: Vector3, prompt: String, cb: Callable, radius: float = 2.0) -> void:
	remove_point(id)
	custom.append({"id": id, "pos": pos, "radius": radius, "prompt": prompt, "cb": cb})

func remove_point(id: String) -> void:
	custom = custom.filter(func(c): return c.id != id)

# ---------------------------------------------------------------- scanning
func _process(delta: float) -> void:
	if not Game.is_playing or Game.player == null or not is_instance_valid(Game.player):
		_set_prompt("")
		return
	_update_pickups()
	_update_hold(delta)
	_scan_t -= delta
	if _scan_t > 0.0:
		return
	_scan_t = 0.1
	best = _find_best()
	var text := ""
	if not best.is_empty() and hold.is_empty():
		text = best.prompt
	_set_prompt(text)

func _set_prompt(t: String) -> void:
	if t != _last_prompt:
		_last_prompt = t
		prompt_changed.emit(t)

func _find_best() -> Dictionary:
	var p = Game.player
	if p.dead or p.state in ["ragdoll", "busted", "enter_vehicle", "vault", "climb"]:
		return {}
	var pp: Vector3 = p.global_position
	var cands := []
	var veh = p.vehicle
	for c in custom:
		if pp.distance_to(c.pos) < c.radius:
			cands.append({"prompt": c.prompt, "d": pp.distance_to(c.pos), "cb": c.cb})
	# sites
	for s in sites:
		if not is_instance_valid(s) or s.global_position.distance_to(pp) > maxf(s.W, s.D) + 12.0:
			continue
		for ip in s.interact_points:
			var wp: Vector3 = s.world_point(ip.local)
			var r: float = ip.get("radius", 1.8)
			var d := Game.flat_dist(wp, pp)
			if d > r or absf(wp.y - pp.y) > 3.0:
				continue
			var info := _site_prompt(s, ip.id, veh)
			if info.is_empty():
				continue
			cands.append({"prompt": info.prompt, "d": d, "cb": info.cb})
	# prison
	if PrisonManager.in_prison and Game.world:
		var m: Dictionary = Game.world.prison.markers
		var pts := {"laundry_pick": "Pick up laundry", "laundry_drop": "Load laundry into the van", "weights": "Lift weights", "food": "Eat",
			"rec": "Watch TV", "phone": "Use the payphone", "inmate_contact": "Talk to Big Tel", "inmate_fixer": "Talk to the Fixer",
			"maint_gate": "Maintenance gate", "ladder": "Climb the ladder", "cell_bed": "Lie on your bunk (serve time)"}
		for k in pts.keys():
			if m.has(k) and Game.flat_dist(m[k], pp) < 2.2:
				cands.append({"prompt": pts[k], "d": Game.flat_dist(m[k], pp), "cb": PrisonManager.interact.bind(k)})
	# vehicles (on foot)
	if veh == null:
		var v := VehicleManager.nearest_vehicle(pp, 6.0)
		if v and not v.display:
			var dd := v.door_world_pos("r").distance_to(pp)
			var dl := v.door_world_pos("l").distance_to(pp)
			var rear := v.global_transform * Vector3(0, 0.5, -v.data.length * 0.5 - 0.8)
			if minf(dd, dl) < 2.6:
				var verb := "Get in"
				if v.npc_driver or (v.ai and v.ai.has_driver()):
					verb = "Carjack"
				elif v.locked and not v.owned and not MissionManager.is_mission_vehicle(v):
					verb = "Pick lock" if InventoryManager.count("lockpick") > 0 or SkillManager.level("lockpicking") >= 3 else "Smash window"
				elif not v.owned and not MissionManager.is_mission_vehicle(v):
					verb = "Steal"
				cands.append({"prompt": "%s — %s %s" % [verb, v.data.make, v.data.display_name], "d": minf(dd, dl) + 0.5, "cb": p.try_enter.bind(v)})
			elif rear.distance_to(pp) < 1.8 and v.owned and v.data.boot_slots > 0:
				cands.append({"prompt": "Open boot", "d": 1.0, "cb": UIManager.open_boot.bind(v)})
	else:
		# fuel at shop forecourts
		for s in sites:
			if is_instance_valid(s) and s.kind == "corner_shop" and Game.flat_dist(s.world_point(Vector3(0, 0, s.D * 0.5 + 4.0)), pp) < 9.0:
				var need: float = veh.data.fuel_capacity - veh.fuel
				if need > 2.0:
					var cost := int(need * 1.55)
					cands.append({"prompt": "Refuel (%s)" % Game.money_str(cost), "d": 1.0, "cb": func():
						if EconomyManager.spend(cost, "Fuel"):
							veh.fuel = veh.data.fuel_capacity
							Game.toast("Tank full", "success")})
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a, b): return a.d < b.d)
	return cands[0]

func interact(_player) -> void:
	if not hold.is_empty():
		return
	if best.is_empty():
		best = _find_best()
	if not best.is_empty():
		AudioManager.play("ui_click", 0.4)
		best.cb.call()
		_scan_t = 0.0

# ---------------------------------------------------------------- site actions
func _site_prompt(s, id: String, veh) -> Dictionary:
	var k: String = s.kind
	var sid: String = s.site.id
	match id:
		"counter":
			if k == "bank":
				return {"prompt": "Bank counter (deposit / withdraw)", "cb": UIManager.open_bank}
			return {"prompt": "Shop counter", "cb": UIManager.open_shop.bind(k)}
		"rob":
			if Game.player.weapon_id == "" or veh:
				return {}
			if s.has_meta("robbed_day") and int(s.get_meta("robbed_day")) == TimeManager.day:
				return {}
			return {"prompt": "Rob the till!", "cb": start_robbery.bind(s, "till")}
		"wardrobe":
			return {"prompt": "Clothes rail" if k == "clothes" else "Wardrobe", "cb": UIManager.open_wardrobe.bind(k == "clothes")}
		"bar":
			return {"prompt": "Buy a drink (£5)", "cb": func():
				if EconomyManager.spend(5, "Drink"):
					Game.player.heal(5)
					Game.say("Barkeep", ["There you go, love.", "Cheers, mate.", "Mind how you go."][randi() % 3], 1.0)
					Game.camera_rig.add_shake(0.3)}
		"dance":
			return {"prompt": "Dance", "cb": func():
				Game.player.model.anim.dance = true
				SkillManager.add_xp("charisma", 5.0)
				get_tree().create_timer(5.0).timeout.connect(func(): Game.player.model.anim.dance = false)}
		"vault":
			if MissionManager.has_hold_objective(sid):
				return {}
			return {"prompt": "Vault (locked — needs a plan)", "cb": func(): Game.toast("The vault needs a proper crew. Check the planning board.", "info")}
		"cases":
			return {"prompt": "Display cases (attack to smash)", "cb": func(): Game.toast("Smash them with a melee attack.", "info")}
		"desk":
			if WantedManager.stars > 0:
				return {"prompt": "Hand yourself in", "cb": func():
					Game.player.surrendering = true
					PoliceManager.surrender_bonus = true
					PoliceManager.arrest_player()}
			return {"prompt": "Front desk", "cb": func(): Game.say("Desk Sergeant", "Nothing to report? Then move along, sunshine.", 0.9)}
		"reception":
			return {"prompt": "A&E: treatment (£150)", "cb": func():
				if Game.player.health >= Game.player.max_health:
					Game.say("Nurse", "You look fine to me. Next!", 1.15)
				elif EconomyManager.spend(150, "Hospital treatment"):
					Game.player.heal(999)}
		"door":
			var pd := PropertyManager.property_for_site(sid)
			if pd == null:
				return {}
			if PropertyManager.owns(pd.id):
				return {"prompt": "%s (yours)" % pd.display_name, "cb": func(): Game.toast("Home sweet home.", "info")}
			return {"prompt": "Buy %s — %s" % [pd.display_name, Game.money_str(pd.price)], "cb": UIManager.open_property.bind(pd.id)}
		"bed":
			var pd2 := PropertyManager.property_for_site(sid)
			if pd2 == null or not PropertyManager.owns(pd2.id):
				return {}
			return {"prompt": "Sleep & save", "cb": PropertyManager.sleep.bind(pd2.id)}
		"stash":
			var pd3 := PropertyManager.property_for_site(sid)
			if pd3 == null or not PropertyManager.owns(pd3.id):
				return {}
			return {"prompt": "Stash", "cb": UIManager.open_stash.bind(pd3.id)}
		"planning":
			var pd4 := PropertyManager.property_for_site(sid)
			if pd4 == null or not PropertyManager.owns(pd4.id):
				return {}
			return {"prompt": "Planning board", "cb": UIManager.open_planning}
		"contact":
			if sid == "gunsmith":
				if ReputationManager.stage() < 1:
					return {"prompt": "Talk", "cb": func(): Game.say("Dealer", "Don't know you. Come back when you've got a name.", 0.8)}
				return {"prompt": "Browse the merchandise", "cb": UIManager.open_shop.bind("gunsmith")}
			if sid == "security_firm":
				return {"prompt": "Sentinel Security — sign on", "cb": UIManager.open_jobs.bind(sid)}
			var cp := PropertyManager.property_for_site(sid)
			if cp:
				if PropertyManager.owns(cp.id):
					return {"prompt": "%s (yours)" % cp.display_name, "cb": func(): Game.toast("Your tenants are paying on time.", "info")}
				return {"prompt": "Buy %s — %s" % [cp.display_name, Game.money_str(cp.price)], "cb": UIManager.open_property.bind(cp.id)}
			var fid := _faction_for_site(sid)
			if fid == "":
				return {}
			return {"prompt": "Talk to %s" % GangManager.faction(fid).leader, "cb": UIManager.open_contact.bind(fid)}
		"business":
			var bd := BusinessManager.business_for_site(sid)
			if bd == null:
				return {}
			return {"prompt": "%s — manager" % bd.display_name, "cb": UIManager.open_business.bind(bd.id)}
		"customs":
			if veh == null:
				return {}
			return {"prompt": "Torque Lab — modify vehicle", "cb": UIManager.open_customs.bind(veh)}
		"respray":
			if veh == null:
				return {}
			return {"prompt": "Kwik Fix — respray & repair", "cb": UIManager.open_respray.bind(veh)}
		"dealer":
			return {"prompt": "Browse vehicles", "cb": UIManager.open_dealer.bind(s)}
		"chop":
			if veh == null:
				return {}
			var why := VehicleMarketManager.can_chop(veh)
			if why != "":
				return {"prompt": "Chop shop: " + why.substr(0, 40), "cb": func(): Game.say("Fence", why, 0.85)}
			return {"prompt": "Sell to chop shop (%s)" % Game.money_str(VehicleMarketManager.chop_value(veh)), "cb": VehicleMarketManager.chop.bind(veh)}
		"scrap":
			if veh == null:
				return {}
			return {"prompt": "Scrap vehicle (%s)" % Game.money_str(VehicleMarketManager.scrap_value(veh)), "cb": func(): UIManager.confirm("Scrap this vehicle?", VehicleMarketManager.scrap.bind(veh))}
		"impound":
			return {"prompt": "Impound office", "cb": UIManager.open_impound.bind(s)}
		"job":
			return {"prompt": "Sign on for work", "cb": UIManager.open_jobs.bind(sid)}
		"garage":
			var pd5 := PropertyManager.property_for_site(sid)
			if pd5 == null:
				var fid2 := _faction_for_site(sid)
				if fid2 != "" and veh:
					return {}
				return {}
			if not PropertyManager.owns(pd5.id):
				return {"prompt": "Buy %s — %s" % [pd5.display_name, Game.money_str(pd5.price)], "cb": UIManager.open_property.bind(pd5.id)}
			if veh:
				return {"prompt": "Store vehicle", "cb": VehicleOwnershipManager.store_in_garage.bind(veh, pd5.id)}
			return {"prompt": "Garage", "cb": UIManager.open_garage.bind(pd5.id, s)}
	return {}

func _faction_for_site(sid: String) -> String:
	for f in GangManager.db.values():
		if f.contact_site == sid:
			return f.id
	return ""

# ---------------------------------------------------------------- robbery / holds
func start_hold(label: String, secs: float, pos: Vector3, radius: float, cb: Callable, fail_cb: Callable = Callable()) -> void:
	hold = {"t": 0.0, "total": secs, "label": label, "cb": cb, "fail": fail_cb, "pos": pos, "radius": radius}

func hold_progress() -> float:
	return 0.0 if hold.is_empty() else hold.t / hold.total

func _update_hold(delta: float) -> void:
	if hold.is_empty():
		return
	var p = Game.player
	if p.dead or Game.flat_dist(p.global_position, hold.pos) > hold.radius or p.state == "busted":
		var f: Callable = hold.fail
		hold = {}
		Game.toast("Interrupted!", "error")
		if f.is_valid():
			f.call()
		return
	hold.t += delta
	if hold.t >= hold.total:
		var cb: Callable = hold.cb
		hold = {}
		cb.call()

func start_robbery(s, kind: String) -> void:
	var keeper = null
	for n in s.spawned_npcs:
		if is_instance_valid(n) and n is NPC and n.state != "dead":
			keeper = n
	if keeper:
		keeper.state = "cower"
		Game.say("Shopkeeper", ["Alright, alright! Take it!", "Please, I've got kids!", "Don't shoot!"][randi() % 3], 1.1)
	AudioManager.play_3d("shop_alarm", s.global_position, 0.5)
	CrimeManager.report("robbery", s.global_position, Game.player, keeper)
	StatsManager.inc("robberies")
	start_hold("Emptying the till...", 7.0, Game.player.global_position, 4.0, func():
		var amount: int = randi_range(180, 520) * (2 if s.site.district in ["central", "west"] else 1)
		EconomyManager.add(amount, "Robbery", true)
		ReputationManager.add(8, "Robbed a shop")
		s.set_meta("robbed_day", TimeManager.day)
		MissionManager.on_event("robbed", {"site": s.site.id})
		Game.toast("Grabbed %s" % Game.money_str(amount), "money"))

func melee_at(pos: Vector3, _attacker) -> void:
	# smashing jewellery display cases
	var s = Game.world.site("jewellers") if Game.world else null
	if s and s.global_position.distance_to(pos) < 14.0:
		var cp: Vector3 = s.world_point(Vector3(0, 1, -0.5))
		if cp.distance_to(pos) < 4.0:
			var n := int(s.get_meta("cases_smashed", 0)) + 1
			s.set_meta("cases_smashed", n)
			AudioManager.play_3d("crash", pos, 0.5, 1.6)
			InventoryManager.add_item("jewels", 1)
			CrimeManager.report("jewel_robbery", pos, Game.player)
			MissionManager.on_event("case_smashed", {"count": n})

func shot_fired(_shooter, _target: Vector3) -> void:
	pass

# ---------------------------------------------------------------- pickups
func spawn_pickup(kind: String, pos: Vector3, amount: int = 1, item: String = "") -> Node3D:
	var n := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.22, 0.25) if kind == "cash" else Vector3(0.4, 0.4, 0.4)
	n.mesh = bm
	n.material_override = Game.lamp_mats["green"] if kind == "cash" else Game.lamp_mats["amber"]
	Game.spawn(n, pos + Vector3.UP * 0.4)
	pickups.append({"node": n, "kind": kind, "amount": amount, "item": item, "t": 0.0})
	return n

func _update_pickups() -> void:
	var pp := Game.player_pos()
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		var n: Node3D = pk.node
		if not is_instance_valid(n):
			pickups.remove_at(i)
			continue
		pk.t += get_process_delta_time()
		n.rotation.y += 0.05
		if pk.t > 120.0:
			n.queue_free()
			pickups.remove_at(i)
			continue
		if Game.player.vehicle == null and n.global_position.distance_to(pp + Vector3.UP * 0.5) < 1.4:
			if pk.kind == "cash":
				EconomyManager.add(pk.amount, "Picked up cash")
			elif pk.item != "":
				if not InventoryManager.add_item(pk.item, pk.amount):
					continue
				MissionManager.on_event("picked_up", {"item": pk.item})
			AudioManager.play("pickup", 0.6)
			n.queue_free()
			pickups.remove_at(i)
