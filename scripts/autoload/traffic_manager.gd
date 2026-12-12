extends Node
## Traffic simulation: spawns AI traffic in the correct (left) lanes around the
## player, parked cars along kerbs (theft targets), a double-decker on the bus
## route, and runs UK traffic-signal phasing (red → red+amber → green → amber).
## Distance-based: vehicles outside the bubble are despawned.

const SPAWN_MIN := 70.0
const SPAWN_MAX := 190.0
const DESPAWN := 260.0
const PHASE_GREEN := 13.0
const PHASE_AMBER := 3.0
const PHASE_RA := 1.5
const PHASE_ALLRED := 1.5

var city: CityLayout
var traffic: Array = []
var parked: Array = []
var signal_groups := {}   # node -> {edge: group(0/1)}
var signal_lamps := {}    # Vector2i(node, edge) -> Array[MeshInstance3D]
var offsets := {}
var rng := RandomNumberGenerator.new()
var _t := 0.0
var _spawn_t := 0.0
var _lamp_t := 0.0
var bus: VehicleController = null
var enabled := true

func setup(c: CityLayout) -> void:
	city = c
	rng.randomize()
	for n in city.junction_lights:
		var groups := {}
		var axis := Vector2.ZERO
		for ei in city.node_edges[n]:
			var e: Dictionary = city.edges[ei]
			var other: int = e.b if e.a == n else e.a
			var d := (city.nodes[other] - city.nodes[n]).normalized()
			if axis == Vector2.ZERO:
				axis = d
			groups[ei] = 0 if absf(d.dot(axis)) > 0.7 else 1
		signal_groups[n] = groups
		offsets[n] = float(hash(n) % 1000) / 1000.0 * cycle_len()

func cycle_len() -> float:
	return 2.0 * (PHASE_RA + PHASE_GREEN + PHASE_AMBER + PHASE_ALLRED)

func register_signal_lamps(node: int, ei: int, lamps: Array) -> void:
	signal_lamps[Vector2i(node, ei)] = lamps

## "green", "amber", "red", "red_amber" for traffic approaching `node` along `ei`.
func signal_state(node: int, ei: int) -> String:
	if not signal_groups.has(node):
		return "green"
	var g: int = signal_groups[node].get(ei, 0)
	var half := PHASE_RA + PHASE_GREEN + PHASE_AMBER + PHASE_ALLRED
	var t := fmod(_t + offsets[node], cycle_len())
	var local := t - g * half
	if local < 0.0 or local >= half:
		# other group's phase: red, except our red+amber at the very end
		var to_ours := fposmod(g * half - t, cycle_len())
		if to_ours < PHASE_RA:
			return "red_amber"
		return "red"
	if local < PHASE_GREEN:
		return "green"
	if local < PHASE_GREEN + PHASE_AMBER:
		return "amber"
	return "red"

func horn_at(src: VehicleController) -> void:
	for v in VehicleManager.vehicles_near(src.global_position + src.global_basis.z * 8.0, 10.0):
		if v != src and v.ai and rng.randf() < 0.4:
			get_tree().create_timer(rng.randf_range(0.3, 0.9)).timeout.connect(func():
				if is_instance_valid(v):
					AudioManager.play_3d("horn", v.global_position, 0.7, 0.9))

func target_count() -> int:
	if city == null:
		return 0
	var h := TimeManager.hour()
	var tod := 1.0
	if h >= 1 and h < 5:
		tod = 0.3
	elif (h >= 7 and h < 10) or (h >= 16 and h < 19):
		tod = 1.3
	var q: float = [0.45, 0.75, 1.0][clampi(Game.settings.quality, 0, 2)]
	return int(22 * tod * float(Game.settings.traffic_density) * q)

func clear_all() -> void:
	for v in traffic + parked:
		if is_instance_valid(v):
			VehicleManager.despawn(v)
	traffic.clear()
	parked.clear()

func _process(delta: float) -> void:
	if city == null:
		return
	_t += delta
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 0.25
		_update_lamps()

func _update_lamps() -> void:
	var pp := Game.player_pos()
	for key in signal_lamps.keys():
		var lamps: Array = signal_lamps[key]
		if lamps.is_empty() or not is_instance_valid(lamps[0]):
			signal_lamps.erase(key)
			continue
		if lamps[0].global_position.distance_to(pp) > 180.0:
			continue
		var st := signal_state(key.x, key.y)
		lamps[0].material_override = Game.lamp_mats["red"] if st in ["red", "red_amber"] else Game.lamp_mats["off"]
		lamps[1].material_override = Game.lamp_mats["amber"] if st in ["amber", "red_amber"] else Game.lamp_mats["off"]
		lamps[2].material_override = Game.lamp_mats["green"] if st == "green" else Game.lamp_mats["off"]

func _physics_process(delta: float) -> void:
	if city == null or not Game.is_playing or not enabled:
		return
	_spawn_t -= delta
	if _spawn_t > 0.0:
		return
	_spawn_t = 0.3
	var pp := Game.player_pos()
	var cam_fwd := Vector3.FORWARD
	if Game.camera_rig:
		cam_fwd = Game.camera_rig.forward_flat()
	# despawn
	for list in [traffic, parked]:
		for i in range(list.size() - 1, -1, -1):
			var v = list[i]
			if not is_instance_valid(v):
				list.remove_at(i)
				continue
			if v.driver == Game.player or v.owned or MissionManager.is_mission_vehicle(v):
				list.remove_at(i)   # player took it: no longer ambient
				continue
			if Game.flat_dist(v.global_position, pp) > DESPAWN:
				VehicleManager.despawn(v)
				list.remove_at(i)
	if traffic.size() < target_count():
		_spawn_moving(pp, cam_fwd)
	if parked.size() < int(14 * float(Game.settings.traffic_density)):
		_spawn_parked(pp)
	if (bus == null or not is_instance_valid(bus)) and city.bus_route.size() > 1:
		_spawn_bus(pp)

func _spawn_moving(pp: Vector3, cam_fwd: Vector3) -> void:
	var rp := city.random_road_point(Vector2(pp.x, pp.z), SPAWN_MIN, SPAWN_MAX, rng)
	if rp.is_empty():
		return
	var pt: Vector2 = rp.point
	var p3 := Vector3(pt.x, 0, pt.y)
	# prefer spawning out of view
	if (p3 - pp).normalized().dot(cam_fwd) > 0.5 and Game.flat_dist(p3, pp) < 140.0:
		return
	var e: Dictionary = city.edges[rp.edge]
	if e.len < 20.0:
		return
	if not VehicleManager.vehicles_near(p3, 12.0).is_empty():
		return
	var district := city.district_at(p3)
	var d: VehicleData = VehicleManager.random_traffic(district, rng, false)
	if d == null or d.category in ["police", "emergency"]:
		return
	var v := VehicleManager.spawn_vehicle(d, Transform3D(Basis(), p3 + Vector3.UP * 0.3), {"is_traffic": true, "locked": rng.randf() < 0.3})
	if v == null:
		return
	var ai := VehicleAI.new(v)
	v.add_child(ai)
	v.ai = ai
	ai.place_on_edge(rp.edge, clampf(rp.t, 0.15, 0.85), rng.randf() < 0.5)
	ai.max_speed_mult = rng.randf_range(0.85, 1.1)
	v.set_npc_driver(true)
	v.engine_on = true
	traffic.append(v)

func _spawn_parked(pp: Vector3) -> void:
	var rp := city.random_road_point(Vector2(pp.x, pp.z), 50.0, 170.0, rng)
	if rp.is_empty():
		return
	var e: Dictionary = city.edges[rp.edge]
	if e.kind == "main" or e.bridge or e.len < 25.0:
		return
	var dir := city.edge_dir(rp.edge)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var left := Vector2(dir.y, -dir.x) * side
	var pt: Vector2 = rp.point + left * (e.w * 0.5 - 1.1)
	var p3 := Vector3(pt.x, 0.3, pt.y)
	if not VehicleManager.vehicles_near(p3, 7.0).is_empty():
		return
	if city.road_clearance(pt, rp.edge) < 2.0:
		return  # too close to a junction
	var d: VehicleData = VehicleManager.random_traffic(city.district_at(p3), rng, false)
	if d == null or d.category in ["bus", "lorry", "police", "emergency"]:
		return
	var travel := dir * side
	var yaw := atan2(travel.x, travel.y)
	var v := VehicleManager.spawn_vehicle(d, Transform3D(Basis(Vector3.UP, yaw), p3), {"parked": true, "locked": rng.randf() < 0.7})
	if v:
		v.handbrake = true
		parked.append(v)

func _spawn_bus(pp: Vector3) -> void:
	var start: int = city.bus_route[rng.randi() % city.bus_route.size()]
	var np: Vector2 = city.nodes[start]
	if Game.flat_dist(Vector3(np.x, 0, np.y), pp) < 80.0:
		return
	var d := VehicleManager.get_data("routeliner")
	if d == null or city.node_edges[start].is_empty():
		return
	var v := VehicleManager.spawn_vehicle(d, Transform3D(Basis(), Vector3(np.x, 0.3, np.y)), {"is_traffic": true, "locked": true})
	if v == null:
		return
	var ai := VehicleAI.new(v)
	v.add_child(ai)
	v.ai = ai
	var ei: int = city.node_edges[start][0]
	ai.place_on_edge(ei, 0.2, city.edges[ei].a == start)
	ai.max_speed_mult = 0.8
	v.set_npc_driver(true)
	bus = v
	_bus_next(ai, city.bus_route.find(start))

func _bus_next(ai: VehicleAI, idx: int) -> void:
	var n: int = city.bus_route[(idx + 1) % city.bus_route.size()]
	var np: Vector2 = city.nodes[n]
	ai.set_goto(Vector3(np.x, 0, np.y), func():
		if is_instance_valid(ai):
			_bus_next(ai, (idx + 1) % city.bus_route.size()))
