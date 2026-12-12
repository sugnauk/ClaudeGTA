class_name VehicleAI
extends Node
## AI driver. Follows the road graph keeping LEFT (UK), obeys traffic signals,
## gives way at roundabouts (clockwise), queues behind traffic, pulls over for
## sirens, and supports chase / flee / goto / race / ram modes for police,
## mission targets and racers. Drives through the same VehicleController inputs
## the player uses.

var v: VehicleController
var mode := "traffic"           # traffic, chase, flee, goto, race, park, ram, escort
var city: CityLayout
var edge := -1
var from_node := -1
var to_node := -1
var lane := 0
var route: Array = []           # node indices for goto/chase/flee
var target: Node3D = null
var goal := Vector3.ZERO
var race_points: Array = []
var race_idx := 0
var max_speed_mult := 1.0
var aggression := 0.0
var has_npc := true
var stuck_t := 0.0
var reverse_t := 0.0
var _route_t := 0.0
var _rb_path: Array = []        # roundabout waypoints
var _junction := false
var _junction_pts: Array = []
var _next_edge := -1
var _wait_t := 0.0
var cautious := 1.0
var arrived := false
var on_arrive: Callable
var siren_on_chase := true
var _lost_t := 0.0

func _init(vehicle: VehicleController) -> void:
	v = vehicle
	name = "AI"
	city = Game.city

func has_driver() -> bool:
	return has_npc

func release() -> void:
	# player took the wheel
	v.ai = null
	queue_free()

func eject_driver(by: Node3D) -> void:
	has_npc = false
	var p := v.door_world_pos("r")
	var n := PedestrianManager.spawn_npc(p, "police" if v.is_police else "civilian")
	PedestrianManager.register(n)
	if v.is_police:
		n.chase(by)
	elif Game.rng.randf() < 0.2:
		n.attack(by)
	else:
		n.flee_from(by)

# ---------------------------------------------------------------- placement
func place_on_edge(ei: int, t: float, forward: bool) -> void:
	edge = ei
	var e: Dictionary = city.edges[ei]
	from_node = e.a if forward else e.b
	to_node = e.b if forward else e.a
	lane = 0
	var pos := _lane_point(ei, from_node, t if forward else 1.0 - t)
	var d := _edge_dir_from(ei, from_node)
	v.global_transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(pos.x, 0.25, pos.y))

func _edge_dir_from(ei: int, n: int) -> Vector2:
	var e: Dictionary = city.edges[ei]
	var other: int = e.b if e.a == n else e.a
	return (city.nodes[other] - city.nodes[n]).normalized()

func _lane_offset(ei: int) -> float:
	var e: Dictionary = city.edges[ei]
	var lanes: int = maxi(1, int(e.get("lanes", 1)))
	var half: float = e.w * 0.5
	return half * (lane + 0.5) / lanes

## point at fraction s (0 at from-node) along edge, offset to the left lane
func _lane_point(ei: int, n: int, s: float) -> Vector2:
	var e: Dictionary = city.edges[ei]
	var other: int = e.b if e.a == n else e.a
	var a: Vector2 = city.nodes[n]
	var b: Vector2 = city.nodes[other]
	var dir := (b - a).normalized()
	var left := Vector2(dir.y, -dir.x)
	return a.lerp(b, s) + left * _lane_offset(ei)

# ---------------------------------------------------------------- routing
func astar(start: int, goal_n: int) -> Array:
	if start < 0 or goal_n < 0:
		return []
	var open := {start: true}
	var came := {}
	var g := {start: 0.0}
	var f := {start: city.nodes[start].distance_to(city.nodes[goal_n])}
	var guard := 0
	while not open.is_empty() and guard < 2000:
		guard += 1
		var cur := -1
		var best := INF
		for k in open.keys():
			if f[k] < best:
				best = f[k]
				cur = k
		if cur == goal_n:
			var path := [cur]
			while came.has(cur):
				cur = came[cur]
				path.push_front(cur)
			return path
		open.erase(cur)
		for ei in city.node_edges[cur]:
			var e: Dictionary = city.edges[ei]
			var nb: int = e.b if e.a == cur else e.a
			var cost: float = e.len * (0.8 if e.kind == "main" else 1.0)
			var ng: float = g[cur] + cost
			if ng < g.get(nb, INF):
				came[nb] = cur
				g[nb] = ng
				f[nb] = ng + city.nodes[nb].distance_to(city.nodes[goal_n])
				open[nb] = true
	return []

func _edge_between(a: int, b: int) -> int:
	for ei in city.node_edges[a]:
		var e: Dictionary = city.edges[ei]
		if (e.a == a and e.b == b) or (e.b == a and e.a == b):
			return ei
	return -1

func set_goto(p: Vector3, cb: Callable = Callable()) -> void:
	mode = "goto"
	goal = p
	on_arrive = cb
	arrived = false
	_replan()

func set_chase(t: Node3D) -> void:
	mode = "chase"
	target = t
	aggression = 0.6
	_route_t = 0.0

func set_flee(from: Node3D) -> void:
	mode = "flee"
	target = from
	max_speed_mult = 1.35
	_route_t = 0.0

func set_race(points: Array) -> void:
	mode = "race"
	race_points = points
	race_idx = 0
	max_speed_mult = 1.0

func _replan() -> void:
	var here := v.global_position
	var sn := city.nearest_node(Vector2(here.x, here.z))
	var gp := goal
	if mode == "chase" and target:
		gp = target.global_position
	elif mode == "flee" and target:
		var away := (here - target.global_position).normalized()
		gp = here + away * 300.0
		gp.x = clampf(gp.x, CityLayout.MIN_X + 40, CityLayout.MAX_X - 40)
		gp.z = clampf(gp.z, CityLayout.MIN_Z + 40, CityLayout.MAX_Z - 40)
	var gn := city.nearest_node(Vector2(gp.x, gp.z))
	route = astar(sn, gn)
	if route.size() >= 2:
		from_node = route[0]
		to_node = route[1]
		edge = _edge_between(from_node, to_node)
		route.pop_front()

# ---------------------------------------------------------------- driving
func drive(dt: float) -> void:
	if not has_npc or v.health <= 0.0:
		v.set_driver_inputs(0, 0.6, 0, true)
		return
	if v.driver != null:
		release()
		return
	if mode == "park":
		v.set_driver_inputs(0, 1, 0, true)
		return
	v.engine_on = true
	if reverse_t > 0.0:
		reverse_t -= dt
		v.set_driver_inputs(0, 1.0, -stuck_dir, false)
		return
	var pos := v.global_position
	var p2 := Vector2(pos.x, pos.z)
	var aim := Vector2.ZERO
	var want_speed := 12.0
	match mode:
		"traffic", "goto", "escort":
			var r := _follow_graph(p2, dt)
			aim = r[0]
			want_speed = r[1]
		"chase", "ram":
			_route_t -= dt
			if target == null or not is_instance_valid(target):
				mode = "traffic"
				return
			var tp: Vector3 = target.global_position
			var d := pos.distance_to(tp)
			var los := d < 70.0 and _los(tp)
			if los or d < 25.0:
				var lead: Vector3 = tp
				if target is RigidBody3D:
					lead += target.linear_velocity * clampf(d / 30.0, 0.0, 1.2)
				aim = Vector2(lead.x, lead.z)
				want_speed = clampf(d * 0.9, 6.0, 45.0)
				if d < 12.0 and mode == "chase" and target is RigidBody3D and target.speed < 4.0:
					want_speed = 2.0
				if mode == "chase" and target == Game.player and Game.player.vehicle == null and d < 10.0:
					want_speed = 0.0
			else:
				if _route_t <= 0.0:
					_route_t = 2.0
					_replan()
				var r2 := _follow_graph(p2, dt)
				aim = r2[0]
				want_speed = r2[1] * 1.5
		"flee":
			_route_t -= dt
			if _route_t <= 0.0 or route.is_empty():
				_route_t = 6.0
				_replan()
			var r3 := _follow_graph(p2, dt)
			aim = r3[0]
			want_speed = r3[1] * 1.4
		"race":
			if race_points.is_empty():
				return
			var cp: Vector3 = race_points[race_idx % race_points.size()]
			var nxt: Vector3 = race_points[(race_idx + 1) % race_points.size()]
			if Vector2(cp.x, cp.z).distance_to(p2) < 14.0:
				race_idx += 1
			aim = Vector2(cp.x, cp.z)
			var turn := _turn_angle(Vector2(pos.x, pos.z), Vector2(cp.x, cp.z), Vector2(nxt.x, nxt.z))
			want_speed = lerpf(v.data.top_speed * 0.95, 14.0, clampf(turn / 1.6, 0, 1)) * max_speed_mult
	_steer_to(aim, want_speed, dt)

var stuck_dir := 0.0

func _turn_angle(a: Vector2, b: Vector2, c: Vector2) -> float:
	var d1 := (b - a).normalized()
	var d2 := (c - b).normalized()
	return absf(d1.angle_to(d2))

func _los(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 1.2, p + Vector3.UP * 1.0, CityPhysics.L_WORLD)
	return v.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _steer_to(aim: Vector2, want_speed: float, dt: float) -> void:
	var pos := v.global_position
	var fwd := v.global_basis.z
	var to := Vector3(aim.x - pos.x, 0, aim.y - pos.z)
	var ang := 0.0
	if to.length() > 0.5:
		ang = Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))
	var steer := clampf(ang * 2.0, -1.0, 1.0)
	# obstacle check ahead
	var obstacle := _obstacle_ahead()
	if obstacle >= 0.0 and mode in ["traffic", "goto", "escort"]:
		want_speed = minf(want_speed, maxf(0.0, (obstacle - 4.5) * 0.9))
	elif obstacle >= 0.0 and obstacle < 8.0 and mode in ["chase", "flee", "race"]:
		steer = clampf(steer + 0.6 * (1.0 if steer >= 0 else -1.0), -1, 1)
	# sirens behind -> pull over
	if mode == "traffic":
		for pv in PoliceManager.units_with_sirens():
			if pv != v and pv.global_position.distance_to(pos) < 30.0 and (pos - pv.global_position).dot(fwd) > 0:
				want_speed = minf(want_speed, 3.0)
				steer = clampf(steer - 0.25, -1, 1)
				break
	var spd := v.speed_fwd
	var t := 0.0
	var b := 0.0
	var err := want_speed - spd
	if err > 0.5:
		t = clampf(err * 0.25, 0.2, 1.0)
	elif err < -1.0:
		b = clampf(-err * 0.15, 0.1, 1.0)
	if want_speed < 0.3 and spd < 1.0:
		b = 1.0
		t = 0.0
	# stuck detection
	if t > 0.3 and v.speed < 0.8:
		stuck_t += dt
		if stuck_t > (1.6 if mode != "traffic" else 4.0):
			stuck_t = 0.0
			reverse_t = 1.4
			stuck_dir = steer if steer != 0.0 else 1.0
	else:
		stuck_t = maxf(0.0, stuck_t - dt)
	# indicators for turns
	if mode == "traffic":
		v.indicator = (-1 if ang < -0.35 else (1 if ang > 0.35 else 0)) if _junction else 0
	v.set_driver_inputs(t, b, steer, false)

func _obstacle_ahead() -> float:
	var pos := v.global_position
	var fwd := v.global_basis.z
	var look := clampf(v.speed * 1.6 + 8.0, 9.0, 40.0)
	var best := -1.0
	for o in VehicleManager.active:
		if o == v or not is_instance_valid(o):
			continue
		var rel: Vector3 = o.global_position - pos
		var along := rel.dot(fwd)
		if along < 0.0 or along > look:
			continue
		var side := absf(rel.dot(v.global_basis.x))
		if side < (v.data.width + o.data.width) * 0.5 + 0.2:
			if best < 0.0 or along < best:
				best = along
	# pedestrians / player on the road
	var pl = Game.player
	if pl and is_instance_valid(pl) and pl.vehicle == null:
		var rp: Vector3 = pl.global_position - pos
		var al := rp.dot(fwd)
		if al > 0.0 and al < look and absf(rp.dot(v.global_basis.x)) < v.data.width * 0.5 + 0.8:
			if best < 0.0 or al < best:
				best = al
			if al < 12.0 and v.speed < 2.0 and Game.rng.randf() < 0.005:
				AudioManager.play_3d("horn", pos, 0.7)
	return best

## Returns [aim_point, target_speed] following edges + junction logic.
func _follow_graph(p2: Vector2, dt: float) -> Array:
	if edge < 0:
		var nr := city.nearest_road(p2)
		if nr.edge < 0:
			return [p2, 0.0]
		var fwd := v.global_basis.z
		var d := city.edge_dir(nr.edge)
		place_hint(nr.edge, d.dot(Vector2(fwd.x, fwd.z)) > 0)
	var e: Dictionary = city.edges[edge]
	var limit := 15.0 if e.kind == "main" else (11.0 if e.kind == "street" else 8.0)
	if e.bridge:
		limit = 17.0
	limit *= max_speed_mult
	var to_c: Vector2 = city.nodes[to_node]
	var info: Dictionary = city.node_info[to_node]
	var rad: float = info.radius
	var dist_end := p2.distance_to(to_c)
	if _junction:
		# traverse junction waypoints
		while _junction_pts.size() > 0 and p2.distance_to(_junction_pts[0]) < 4.0:
			_junction_pts.pop_front()
		if _junction_pts.is_empty():
			_junction = false
			from_node = to_node
			edge = _next_edge
			var ne: Dictionary = city.edges[edge]
			to_node = ne.b if ne.a == from_node else ne.a
			if mode in ["goto", "chase", "flee", "escort"] and route.size() > 0 and route[0] == from_node:
				route.pop_front()
			return [p2, limit]
		return [_junction_pts[0], minf(limit, 9.0 if info.roundabout else 8.0)]
	# approaching end of edge
	var s := clampf(1.0 - (dist_end - rad) / maxf(1.0, e.len), 0.0, 1.0)
	var look := clampf(v.speed * 0.6 + 6.0, 6.0, 18.0)
	var s_aim := clampf(s + look / maxf(1.0, e.len), 0.0, 1.0)
	var aim := _lane_point(edge, from_node, s_aim)
	# keep aim before stop line
	var stop_d := dist_end - rad - 2.0
	var speed := limit
	if stop_d < 30.0:
		if _next_edge < 0 or _next_edge == edge:
			_next_edge = _choose_next()
		var turn := 0.0
		if _next_edge >= 0:
			var d_in := _edge_dir_from(edge, from_node)
			var d_out := _edge_dir_from(_next_edge, to_node)
			turn = absf(d_in.angle_to(d_out))
		speed = minf(speed, lerpf(limit, 6.0, clampf(turn / 1.5, 0, 1)) if stop_d < 18 else limit)
		# signals / give way
		var must_stop := false
		if info.lights:
			var st := TrafficManager.signal_state(to_node, edge)
			if st == "red" or st == "red_amber" or (st == "amber" and stop_d > 6.0):
				must_stop = true
		elif info.roundabout:
			if _roundabout_busy(to_c, rad):
				must_stop = true
		elif e.kind != "main":
			for ei in city.node_edges[to_node]:
				if city.edges[ei].kind == "main" and ei != edge:
					# minor road joining a main road: give way if traffic close
					if _crossing_traffic(to_c, rad + 12.0):
						must_stop = true
					break
		if mode in ["chase", "flee"] or (mode == "escort" and v.siren_on):
			must_stop = false
		if must_stop:
			speed = minf(speed, maxf(0.0, stop_d * 0.7))
		if stop_d < 1.5 and not must_stop and _next_edge >= 0:
			_enter_junction(to_c, rad, info.roundabout)
	return [aim, speed]

func place_hint(ei: int, forward: bool) -> void:
	edge = ei
	var e: Dictionary = city.edges[ei]
	from_node = e.a if forward else e.b
	to_node = e.b if forward else e.a

func _choose_next() -> int:
	var opts: Array = city.node_edges[to_node]
	if mode in ["goto", "chase", "flee", "escort"] and route.size() > 0:
		var idx := route.find(to_node)
		if idx >= 0 and idx + 1 < route.size():
			var ei := _edge_between(to_node, route[idx + 1])
			if ei >= 0:
				return ei
		elif idx == route.size() - 1 and mode == "goto" and not arrived:
			arrived = true
			if on_arrive.is_valid():
				on_arrive.call()
	if opts.size() == 1:
		return opts[0]  # dead end: u-turn
	var choices := []
	var din := _edge_dir_from(edge, from_node)
	for ei in opts:
		if ei == edge:
			continue
		var dout := _edge_dir_from(ei, to_node)
		var w := 1.0 + din.dot(dout)   # prefer straight on
		if city.edges[ei].kind == "main":
			w += 0.6
		choices.append([ei, w])
	var total := 0.0
	for c in choices:
		total += c[1]
	var r := Game.rng.randf() * total
	for c in choices:
		r -= c[1]
		if r <= 0.0:
			return c[0]
	return choices[0][0]

func _enter_junction(c: Vector2, rad: float, roundabout: bool) -> void:
	_junction = true
	_junction_pts.clear()
	var entry := _lane_point(edge, from_node, 1.0)
	var out_dir := _edge_dir_from(_next_edge, to_node)
	var exit_pt := c + out_dir * (rad + 2.5) + Vector2(out_dir.y, -out_dir.x) * _lane_offset(_next_edge)
	if roundabout:
		# clockwise around the island (UK)
		var r := rad - 3.5
		var a0 := atan2(entry.y - c.y, entry.x - c.x)
		var a1 := atan2(exit_pt.y - c.y, exit_pt.x - c.x)
		var da := fposmod(a1 - a0, TAU)
		if da < 0.4:
			da += TAU
		var steps := int(da / 0.5) + 1
		for i in range(1, steps + 1):
			var a := a0 + da * float(i) / steps
			_junction_pts.append(c + Vector2(cos(a), sin(a)) * r)
		_junction_pts.append(exit_pt)
	else:
		var din := _edge_dir_from(edge, from_node)
		var mid := c + (din * -1.0 + out_dir).normalized() * 0.0
		if din.dot(out_dir) < -0.8:
			# u-turn at a dead end
			_junction_pts.append(c + Vector2(-din.y, din.x) * 3.0 + din * 3.0)
		elif absf(din.angle_to(out_dir)) > 0.4:
			mid = (entry + exit_pt) * 0.5 + (c - (entry + exit_pt) * 0.5) * 0.35
			_junction_pts.append(mid)
		_junction_pts.append(exit_pt)

func _roundabout_busy(c: Vector2, rad: float) -> bool:
	# give way to traffic already on the roundabout coming from the right (anticlockwise side)
	for o in VehicleManager.vehicles_near(Vector3(c.x, 0, c.y), rad + 6.0):
		if o == v:
			continue
		var op := Vector2(o.global_position.x, o.global_position.z)
		if op.distance_to(c) < rad and o.speed > 2.0:
			var my := Vector2(v.global_position.x, v.global_position.z)
			var a_me := atan2(my.y - c.y, my.x - c.x)
			var a_o := atan2(op.y - c.y, op.x - c.x)
			var ahead := fposmod(a_me - a_o, TAU)
			if ahead < 1.6:
				return true
	return false

func _crossing_traffic(c: Vector2, r: float) -> bool:
	for o in VehicleManager.vehicles_near(Vector3(c.x, 0, c.y), r):
		if o != v and o.speed > 3.0:
			var to_c := c - Vector2(o.global_position.x, o.global_position.z)
			if to_c.dot(Vector2(o.linear_velocity.x, o.linear_velocity.z)) > 0:
				return true
	return false
