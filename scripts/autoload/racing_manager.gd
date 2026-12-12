extends Node
## Racing: street sprints, point-to-point, circuit races at the Docklands
## Circuit, time trials, drag, drift scoring, motorcycle runs and a
## championship series. AI opponents use VehicleAI race mode. Local
## leaderboards keep best times. Illegal street races draw police attention.

signal race_started(id: String)
signal race_finished(id: String, place: int)

var db := {}
var active := {}           # running race state
var leaderboards := {}     # id -> [{name, time}]
var championship := {}     # series id -> points
var _cp_marker: Node3D = null
var _countdown := 0.0

const AI_NAMES := ["Dazza", "Shaz", "Big Mike", "Tommo", "Kezza", "Ricky V", "Priya", "Jonno", "Mo", "Sully", "Gaz", "Lil Ade"]

func _ready() -> void:
	db = DataDB.load_dir("races")
	for id in db.keys():
		if not leaderboards.has(id):
			leaderboards[id] = _seed_board(db[id])
	Game.world_ready.connect(_register_starts)

func _seed_board(r: RaceData) -> Array:
	var base := 60.0 + r.checkpoints.size() * 14.0 * r.laps
	var out := []
	for i in 4:
		out.append({"name": AI_NAMES[(hash(r.id) + i) % AI_NAMES.size()], "time": base * (1.0 + i * 0.06)})
	return out

func checkpoints_for(r: RaceData) -> Array:
	var pts := []
	if r.use_circuit and Game.world and Game.world.landmarks:
		for p in Game.world.landmarks.circuit_points:
			pts.append(p)
		return pts
	for p in r.checkpoints:
		var nr = Game.city.nearest_road(Vector2(p.x, p.z))
		var q: Vector2 = nr.point if nr.edge >= 0 else Vector2(p.x, p.z)
		pts.append(Vector3(q.x, 0.1, q.y))
	return pts

func _register_starts() -> void:
	for r in db.values():
		if r.kind == "championship":
			continue
		var pts := checkpoints_for(r)
		if pts.is_empty():
			continue
		var start: Vector3 = pts[0] if not r.use_circuit else Game.world.landmarks.circuit_entry
		InteractionManager.add_point("race_" + r.id, start, "Start race: %s (entry %s)" % [r.display_name, Game.money_str(r.entry_fee)], start_race.bind(r.id, false), 10.0)

func is_racing() -> bool:
	return not active.is_empty()

func start_race(id: String, from_mission: bool = false) -> void:
	var r: RaceData = db.get(id)
	if r == null or is_racing():
		return
	var p = Game.player
	if p.vehicle == null or p.seat != 0:
		Game.toast("You need to be driving to race.", "error")
		return
	var v: VehicleController = p.vehicle
	if r.vehicle_class != "" and v.data.category != r.vehicle_class:
		Game.toast("This race is for %s only." % r.vehicle_class, "error")
		return
	if WantedManager.stars > 0:
		Game.toast("Lose the police first.", "error")
		return
	if not from_mission and not EconomyManager.spend(r.entry_fee, "Race entry: " + r.display_name):
		return
	var pts := checkpoints_for(r)
	if pts.size() < 2:
		return
	# grid: player and opponents behind the first checkpoint
	var dir: Vector3 = (pts[1] - pts[0]).normalized()
	var yaw := atan2(dir.x, dir.z)
	var start: Vector3 = pts[0] - dir * 12.0
	var right := Vector3(-dir.z, 0, dir.x)
	p.teleport(start + right * 2.5, yaw)
	var opponents := []
	if r.kind not in ["time_trial", "drift"]:
		for i in r.opponents:
			var model := _opponent_model(r, v.data)
			var gp := start - dir * (8.0 * (1 + i / 2)) + right * (2.5 if i % 2 == 1 else -2.5)
			var ov := VehicleManager.spawn_vehicle(model, Transform3D(Basis(Vector3.UP, yaw), gp + Vector3.UP * 0.3), {"locked": true})
			if ov == null:
				continue
			var ai := VehicleAI.new(ov)
			ov.add_child(ai)
			ov.ai = ai
			ov.set_npc_driver(true)
			var route := []
			for k in r.laps:
				route.append_array(pts)
			ai.set_race(route.slice(1) if r.laps == 1 else route)
			ai.mode = "park"
			ai.max_speed_mult = randf_range(0.88, 1.0) + ReputationManager.stage() * 0.02
			opponents.append({"v": ov, "name": AI_NAMES[randi() % AI_NAMES.size()], "done": false, "time": 0.0})
	active = {"id": id, "pts": pts, "cp": 1, "lap": 1, "laps": r.laps, "t": 0.0, "opps": opponents, "finished": [], "mission": from_mission,
		"kind": r.kind, "score": 0.0, "legal": r.legal}
	_countdown = 3.5
	p.input_locked = true
	_place_cp()
	race_started.emit(id)
	UIManager.show_banner("3", Color.WHITE)

func _opponent_model(r: RaceData, pd: VehicleData) -> String:
	var cands := []
	for d in VehicleManager.db.values():
		if d.category in ["police", "emergency", "bus", "lorry", "van", "taxi"]:
			continue
		if r.vehicle_class != "" and d.category != r.vehicle_class:
			continue
		if r.vehicle_class == "" and absf(d.top_speed - pd.top_speed) > 14.0:
			continue
		cands.append(d.id)
	if cands.is_empty():
		return pd.id
	return cands[randi() % cands.size()]

func _place_cp() -> void:
	if _cp_marker and is_instance_valid(_cp_marker):
		_cp_marker.queue_free()
	var pts: Array = active.pts
	var idx: int = active.cp % pts.size()
	var tm := TorusMesh.new()
	tm.inner_radius = 6.0
	tm.outer_radius = 6.6
	tm.rings = 12
	tm.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	var last: bool = active.lap == active.laps and active.cp == pts.size() - (0 if active.laps > 1 else 1)
	mi.material_override = Game.lamp_mats["white" if last else "amber"]
	Game.spawn(mi, pts[idx] + Vector3.UP * 3.0)
	mi.rotation = Vector3(PI / 2, 0, 0)
	var nxt: Vector3 = pts[(idx + 1) % pts.size()]
	mi.look_at(nxt + Vector3.UP * 3.0, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI / 2)
	_cp_marker = mi
	UIManager.add_blip("race_cp", pts[idx], "checkpoint", Color(1, 0.8, 0.2))

func _process(delta: float) -> void:
	if active.is_empty():
		return
	var p = Game.player
	if _countdown > 0.0:
		var before := int(ceil(_countdown - 0.5))
		_countdown -= delta
		var after := int(ceil(_countdown - 0.5))
		if after != before and after > 0:
			UIManager.show_banner(str(after), Color.WHITE)
			AudioManager.play("ui_click", 0.8)
		if _countdown <= 0.5:
			UIManager.show_banner("GO!", Color(0.3, 1, 0.3))
			AudioManager.play("level_up", 0.8)
			p.input_locked = false
			for o in active.opps:
				if is_instance_valid(o.v) and o.v.ai:
					o.v.ai.mode = "race"
			_countdown = 0.0
		return
	active.t += delta
	if p.vehicle == null:
		_finish(-1, "You left your vehicle")
		return
	if active.kind == "drift" and p.vehicle.skid > 0.5 and p.vehicle.speed > 8.0:
		active.score += p.vehicle.skid * p.vehicle.speed * delta * 10.0
	var pts: Array = active.pts
	var cp: Vector3 = pts[active.cp % pts.size()]
	if Game.flat_dist(p.vehicle.global_position, cp) < 9.0:
		AudioManager.play("pickup", 0.7)
		active.cp += 1
		var lap_end: bool = active.cp >= pts.size() if active.laps == 1 else (active.cp % pts.size() == 1 and active.cp > 1)
		if active.laps > 1 and active.cp % pts.size() == 1 and active.cp > 1:
			active.lap += 1
		if (active.laps == 1 and active.cp >= pts.size()) or active.lap > active.laps:
			_finish(_player_place(), "")
			return
		_place_cp()
	# opponents finishing
	for o in active.opps:
		if not o.done and is_instance_valid(o.v) and o.v.ai:
			var total: int = o.v.ai.race_points.size()
			if o.v.ai.race_idx >= total:
				o.done = true
				o.time = active.t
				active.finished.append(o.name)
	# illegal race: police may join
	if not active.legal and randf() < delta * 0.01 and WantedManager.stars == 0:
		WantedManager.set_stars(1, "Illegal street racing")

func progress_of_player() -> float:
	return float(active.cp) if not active.is_empty() else 0.0

func _player_place() -> int:
	return active.finished.size() + 1

func position_now() -> int:
	if active.is_empty():
		return 0
	var mine: float = active.cp * 1000.0 - Game.flat_dist(Game.player_pos(), active.pts[active.cp % active.pts.size()])
	var place := 1
	for o in active.opps:
		if not is_instance_valid(o.v) or o.v.ai == null:
			continue
		if o.done:
			place += 1
			continue
		var idx: int = o.v.ai.race_idx + 1
		var theirs: float = idx * 1000.0 - Game.flat_dist(o.v.global_position, o.v.ai.race_points[mini(o.v.ai.race_idx, o.v.ai.race_points.size() - 1)])
		if theirs > mine:
			place += 1
	return place

func _finish(place: int, reason: String) -> void:
	var r: RaceData = db[active.id]
	var t: float = active.t
	if _cp_marker and is_instance_valid(_cp_marker):
		_cp_marker.queue_free()
	UIManager.remove_blip("race_cp")
	Game.player.input_locked = false
	for o in active.opps:
		var ov = o.v
		if is_instance_valid(ov):
			if ov.ai:
				ov.ai.mode = "traffic"
			get_tree().create_timer(20.0).timeout.connect(func():
				if is_instance_valid(ov) and ov.driver == null:
					VehicleManager.despawn(ov))
	var mission: bool = active.mission
	var kind: String = active.kind
	var score: float = active.score
	active = {}
	if place < 0:
		Game.toast("Race abandoned: " + reason, "error")
		race_finished.emit(r.id, -1)
		MissionManager.on_event("race_lost", {})
		return
	var won := place == 1
	if kind == "time_trial":
		won = r.time_target <= 0.0 or t <= r.time_target
	elif kind == "drift":
		won = score >= 3000.0
	var board: Array = leaderboards.get(r.id, [])
	board.append({"name": "You", "time": t})
	board.sort_custom(func(a, b): return a.time < b.time)
	leaderboards[r.id] = board.slice(0, 8)
	var lines := ["Time: %s" % _fmt(t), "Position: %d" % place]
	if kind == "drift":
		lines.append("Drift score: %d (need 3000)" % int(score))
	if won:
		var prize := r.prize if not mission else 0
		if prize > 0:
			EconomyManager.add(prize, "Race prize: " + r.display_name, not r.legal)
			lines.append("Prize: " + Game.money_str(prize))
		ReputationManager.add(10 + r.prize / 500, "Won " + r.display_name)
		GangManager.change("motor_club", 4)
		SkillManager.add_xp("driving", 30.0)
		StatsManager.inc("races_won")
		AudioManager.play("mission_pass", 0.8)
		MissionManager.on_event("race_won", {"race": r.id})
	else:
		AudioManager.play("mission_fail", 0.6)
		MissionManager.on_event("race_lost", {"race": r.id})
	race_finished.emit(r.id, place)
	UIManager.show_report(r.display_name + (" — WON" if won else " — finished"), lines)

static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]

func to_dict() -> Dictionary:
	return {"leaderboards": leaderboards, "championship": championship}

func from_dict(d: Dictionary) -> void:
	var lb: Dictionary = d.get("leaderboards", {})
	for k in lb.keys():
		leaderboards[k] = lb[k]
	championship = d.get("championship", {})
