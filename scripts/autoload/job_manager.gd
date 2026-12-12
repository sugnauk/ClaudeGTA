extends Node
## Legal work (spec §21): taxi, bus, parcel delivery, cargo haulage, vehicle
## recovery, mechanic, chauffeur, security patrol. Each job is a shift of
## generated tasks; pay depends on speed and care (vehicle condition, fares'
## ratings). A shift ends when the player quits or leaves the work vehicle.

signal job_changed(text: String)

const JOBS := {
	"taxi": {"name": "Black Cab Driver", "depot": "taxi_rank", "vehicle": "black_cab", "pay": 60, "desc": "Pick up fares and drive them across London. Fast and smooth earns tips."},
	"chauffeur": {"name": "Chauffeur", "depot": "taxi_rank", "vehicle": "jagwire_xe", "pay": 140, "desc": "Drive VIPs in style. Don't scratch the car.", "min_stage": 2},
	"bus": {"name": "Bus Driver", "depot": "bus_depot", "vehicle": "routeliner", "pay": 35, "desc": "Drive the route and stop at each bus stop."},
	"parcel": {"name": "Parcel Courier", "depot": "parcel_depot", "vehicle": "transporter", "pay": 45, "desc": "Deliver parcels to doorsteps around the area."},
	"cargo": {"name": "HGV Haulage", "depot": "haulage_yard", "vehicle": "haulier", "pay": 220, "desc": "Haul containers between the port and warehouses."},
	"recovery": {"name": "Vehicle Recovery", "depot": "recovery_depot", "vehicle": "", "pay": 150, "desc": "Fetch broken-down vehicles back to the depot."},
	"mechanic": {"name": "Mechanic", "depot": "recovery_depot", "vehicle": "", "pay": 90, "desc": "Fix customers' cars in the yard. Skill makes it faster."},
	"security": {"name": "Security Guard", "depot": "security_firm", "vehicle": "", "pay": 25, "desc": "Patrol checkpoints. Deal with trouble."},
}

var job := ""
var vehicle: VehicleController = null
var task := {}
var earned := 0
var tasks_done := 0
var _t := 0.0
var _npc: NPC = null
var _marker: Node3D = null

func jobs_at(depot: String) -> Array:
	var out := []
	for k in JOBS.keys():
		if JOBS[k].depot == depot:
			out.append(k)
	return out

func on_shift() -> bool:
	return job != ""

func start(id: String) -> void:
	if on_shift():
		Game.toast("Finish your current shift first.", "error")
		return
	if not MissionManager.active.is_empty():
		Game.toast("Finish your contract first.", "error")
		return
	var j: Dictionary = JOBS[id]
	if ReputationManager.stage() < int(j.get("min_stage", 0)):
		Game.toast("Not experienced enough yet.", "error")
		return
	job = id
	earned = 0
	tasks_done = 0
	var depot: SiteNode = Game.world.site(j.depot)
	if j.vehicle != "":
		var at := Transform3D(depot.global_basis, depot.world_point(Vector3(0, 0.3, depot.D * 0.5 + 4.0)))
		vehicle = VehicleManager.spawn_vehicle(j.vehicle, at, {"locked": false, "plate": "WRK %03d" % (randi() % 999)})
		if vehicle:
			vehicle.owned = false
			vehicle.set_meta("work", true)
			Game.player.enter_vehicle(vehicle, 0)
	Game.toast("Shift started: %s. Press [phone] > Jobs to clock off." % j.name, "job")
	_next_task()

func stop(reason: String = "") -> void:
	if not on_shift():
		return
	var j: Dictionary = JOBS[job]
	if earned > 0:
		EconomyManager.add(earned, j.name + " shift")
	StatsManager.inc("jobs_done", tasks_done)
	ReputationManager.add(tasks_done, "")
	UIManager.show_report("Shift over — " + j.name, ["Tasks completed: %d" % tasks_done, "Earned: " + Game.money_str(earned), reason])
	job = ""
	task = {}
	_clear()
	if is_instance_valid(vehicle):
		var v := vehicle
		get_tree().create_timer(15.0).timeout.connect(func():
			if is_instance_valid(v) and v.driver == null:
				VehicleManager.despawn(v))
	vehicle = null
	job_changed.emit("")

func _clear() -> void:
	if _marker and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null
	UIManager.remove_blip("job")
	if _npc and is_instance_valid(_npc):
		_npc.queue_free()
	_npc = null

func _mark(p: Vector3, text: String) -> void:
	if _marker and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.0
	cm.bottom_radius = 2.0
	cm.height = 0.3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.9, 1.0, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.material = mat
	_marker.mesh = cm
	Game.spawn(_marker, p + Vector3.UP * 0.2)
	UIManager.remove_blip("job")
	UIManager.add_blip("job", p, "job", Color(0.2, 0.9, 1.0))
	job_changed.emit(text)

func _road_point(min_d: float, max_d: float, from: Vector3 = Vector3.INF) -> Vector3:
	var c := Game.player_pos() if from == Vector3.INF else from
	var rp = Game.city.random_road_point(Vector2(c.x, c.z), min_d, max_d, Game.rng)
	if rp.is_empty():
		return c + Vector3(100, 0, 0)
	var e: Dictionary = Game.city.edges[rp.edge]
	var dir = Game.city.edge_dir(rp.edge)
	var pt: Vector2 = rp.point + Vector2(dir.y, -dir.x) * (e.w * 0.5 + 1.0)
	return Vector3(pt.x, 0.12, pt.y)

func _next_task() -> void:
	_clear()
	_t = 0.0
	match job:
		"taxi", "chauffeur":
			var p := _road_point(80, 250)
			_npc = PedestrianManager.spawn_npc(p, "civilian")
			_npc.state = "idle"
			PedestrianManager.register(_npc)
			task = {"stage": "pickup", "pos": p, "dest": _road_point(300, 700, p)}
			_mark(p, "Pick up the fare")
		"bus":
			var route: Array = Game.city.bus_route
			var idx := int(task.get("idx", -1)) + 1
			var n: int = route[idx % route.size()]
			var np: Vector2 = Game.city.nodes[n]
			task = {"stage": "stop", "pos": Vector3(np.x, 0.1, np.y), "idx": idx}
			_mark(task.pos, "Drive to bus stop %d" % (idx % route.size() + 1))
		"parcel":
			task = {"stage": "drop", "pos": _road_point(80, 260), "left": int(task.get("left", 6))}
			_mark(task.pos, "Deliver parcel (%d left) — stop and press nothing, just park up" % task.left)
		"cargo":
			var port := Vector3(560, 0.1, 360)
			var wh: SiteNode = Game.world.site("warehouse_east")
			var dest := wh.world_point(Vector3(0, 0.1, 0)) if int(task.get("n", 0)) % 2 == 0 else port
			task = {"stage": "haul", "pos": dest, "n": int(task.get("n", 0)) + 1}
			_mark(dest, "Haul the container")
		"recovery":
			var p2 := _road_point(150, 350)
			var v := VehicleManager.spawn_vehicle(VehicleManager.random_traffic(Game.city.district_at(p2), Game.rng, false), Transform3D(Basis(Vector3.UP, randf() * TAU), p2 + Vector3.UP * 0.3), {"locked": false})
			if v:
				v.health = 250.0
				v.smoke.emitting = true
				v.set_meta("work", true)
			task = {"stage": "fetch", "pos": p2, "car": v}
			_mark(p2, "Collect the broken-down vehicle")
		"mechanic":
			var depot: SiteNode = Game.world.site("recovery_depot")
			var p3 := depot.world_point(Vector3(3, 0.3, 0))
			var v2 := VehicleManager.spawn_vehicle(VehicleManager.random_traffic("south", Game.rng, false), Transform3D(depot.global_basis, p3), {"locked": true})
			if v2:
				v2.health = 300.0
				v2.set_meta("work", true)
			task = {"stage": "fix", "pos": p3, "car": v2, "progress": 0.0}
			_mark(p3, "Repair the customer's car (stand next to it)")
		"security":
			task = {"stage": "patrol", "pos": _road_point(40, 120), "n": int(task.get("n", 0)) + 1}
			_mark(task.pos, "Patrol checkpoint %d" % task.n)

func _process(delta: float) -> void:
	if not on_shift() or Game.player == null:
		return
	var p = Game.player
	var pp: Vector3 = p.global_position
	_t += delta
	var j: Dictionary = JOBS[job]
	if j.vehicle != "" and (vehicle == null or not is_instance_valid(vehicle) or vehicle.health <= 0.0):
		stop("Work vehicle lost.")
		return
	if WantedManager.stars >= 2:
		stop("Sacked — the police are after you.")
		return
	match job:
		"taxi", "chauffeur":
			if task.stage == "pickup":
				if p.vehicle == vehicle and Game.flat_dist(pp, task.pos) < 10.0 and vehicle.speed < 2.0:
					if _npc and is_instance_valid(_npc):
						_npc.queue_free()
					_npc = null
					task.stage = "ride"
					task.t0 = _t
					task.cond0 = vehicle.condition()
					_mark(task.dest, "Drive the fare to their destination")
					Game.say("Fare", ["Alright driver, take me here please.", "Quick as you can, I'm late!", "No rush, mate."][randi() % 3], randf_range(0.8, 1.2))
			elif task.stage == "ride" and p.vehicle == vehicle and Game.flat_dist(pp, task.dest) < 12.0 and vehicle.speed < 2.0:
				var dist := Game.flat_dist(task.pos, task.dest)
				var secs: float = _t - task.t0
				var base: float = j.pay + dist * (0.35 if job == "taxi" else 0.8)
				var care: float = clampf(1.0 - (task.cond0 - vehicle.condition()) * 4.0, 0.2, 1.0)
				var speed_bonus := clampf(dist / maxf(secs, 1.0) / 12.0, 0.6, 1.4)
				var pay := int(base * care * speed_bonus)
				earned += pay
				tasks_done += 1
				SkillManager.add_xp("driving", 6.0)
				SkillManager.add_xp("charisma", 2.0)
				Game.toast("Fare paid %s" % Game.money_str(pay), "money")
				_next_task()
		"bus":
			if p.vehicle == vehicle and Game.flat_dist(pp, task.pos) < 16.0 and vehicle.speed < 1.5:
				earned += j.pay
				tasks_done += 1
				Game.toast("Passengers boarded (+%s)" % Game.money_str(j.pay), "money")
				_next_task()
		"parcel":
			if p.vehicle == null and Game.flat_dist(pp, task.pos) < 4.0:
				earned += j.pay
				tasks_done += 1
				var left: int = task.left - 1
				if left <= 0:
					earned += 120
					Game.toast("Route complete! Bonus £120", "money")
					task = {"left": 6}
				else:
					task = {"left": left}
				_next_task()
			elif p.vehicle == vehicle and Game.flat_dist(pp, task.pos) < 10.0:
				job_changed.emit("Get out and walk the parcel to the door")
		"cargo":
			if p.vehicle == vehicle and Game.flat_dist(pp, task.pos) < 18.0 and vehicle.speed < 1.5:
				var pay := int(j.pay * (0.5 + 0.5 * vehicle.condition()))
				earned += pay
				tasks_done += 1
				Game.toast("Load delivered (+%s)" % Game.money_str(pay), "money")
				_next_task()
		"recovery":
			var car = task.get("car")
			if car == null or not is_instance_valid(car):
				_next_task()
				return
			if task.stage == "fetch" and p.vehicle == car:
				var depot: SiteNode = Game.world.site("recovery_depot")
				task.stage = "return"
				task.pos = depot.world_point(Vector3(0, 0.1, 0))
				_mark(task.pos, "Drive it back to the recovery depot")
			elif task.stage == "return" and p.vehicle == car and Game.flat_dist(pp, task.pos) < 12.0 and car.speed < 1.5:
				p.exit_vehicle(true)
				earned += j.pay
				tasks_done += 1
				var c = car
				get_tree().create_timer(3.0).timeout.connect(func():
					if is_instance_valid(c):
						VehicleManager.despawn(c))
				_next_task()
		"mechanic":
			var car2 = task.get("car")
			if car2 == null or not is_instance_valid(car2):
				_next_task()
				return
			if p.vehicle == null and Game.flat_dist(pp, car2.global_position) < 4.0:
				task.progress += delta * (0.12 + SkillManager.level("mechanics") * 0.03)
				job_changed.emit("Repairing... %d%%" % int(task.progress * 100))
				if task.progress >= 1.0:
					car2.repair()
					earned += j.pay
					tasks_done += 1
					SkillManager.add_xp("mechanics", 12.0)
					var c2 = car2
					get_tree().create_timer(3.0).timeout.connect(func():
						if is_instance_valid(c2):
							VehicleManager.despawn(c2))
					_next_task()
		"security":
			if Game.flat_dist(pp, task.pos) < 4.0:
				earned += j.pay
				tasks_done += 1
				if randf() < 0.25:
					var thug := PedestrianManager.spawn_npc(pp + Vector3(8, 0, 6), "goon")
					thug.attack(p)
					PedestrianManager.register(thug)
					Game.toast("Trouble at the checkpoint!", "danger")
				_next_task()
