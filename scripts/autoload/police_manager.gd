extends Node
## Police response. Patrols at 0 stars notice hot cars and crimes; with a
## wanted level, response units spawn by star level: patrol cars (1★), more
## cars + officers on foot (2★), armed officers + roadblocks (3★), helicopter
## (4★), armed response vehicles and vans (5★). Units chase when they can see
## you and search the last known area otherwise. Handles arrests (busted),
## surrender, fines, impound and confiscation.

signal busted

var units: Array = []          # VehicleController
var officers: Array = []       # NPC on foot
var roadblocks: Array = []
var heli: Node3D = null
var patrols: Array = []
var _spawn_t := 0.0
var _arrest_t := 0.0
var _arrest_officer = null
var _patrol_t := 3.0
var _roadblock_t := 0.0
var surrender_bonus := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	WantedManager.stars_changed.connect(_on_stars)

func _on_stars(s: int) -> void:
	if s == 0:
		_stand_down()
	surrender_bonus = false

func units_with_sirens() -> Array:
	return units.filter(func(u): return is_instance_valid(u) and u.siren_on)

func desired_units(s: int) -> int:
	return [0, 1, 3, 4, 5, 6][s]

## Can any police unit/officer/helicopter see `pos`?
func any_officer_sees(pos: Vector3, include_heli: bool = false) -> bool:
	var space: PhysicsDirectSpaceState3D = null
	for u in units + patrols:
		if not is_instance_valid(u) or u.ai == null:
			continue
		var d: float = u.global_position.distance_to(pos)
		if d < 70.0:
			if space == null:
				space = u.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(u.global_position + Vector3.UP * 1.4, pos + Vector3.UP * 1.0, CityPhysics.L_WORLD)
			if space.intersect_ray(q).is_empty():
				return true
	for o in officers:
		if is_instance_valid(o) and o.state != "dead" and o.can_see(pos + Vector3.UP, 45.0):
			return true
	for n in PedestrianManager.statics:
		if is_instance_valid(n) and n.role == "police_desk" and n.global_position.distance_to(pos) < 12.0:
			return true
	if include_heli and heli and is_instance_valid(heli):
		if Game.flat_dist(heli.global_position, pos) < 55.0 and not _under_cover(pos):
			return true
	return false

func _under_cover(pos: Vector3) -> bool:
	if Game.world == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.2, pos + Vector3.UP * 60.0, CityPhysics.L_WORLD)
	return not Game.world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func player_surrendered() -> void:
	if WantedManager.stars == 0:
		return
	surrender_bonus = true
	Game.toast("Hands up — wait for an officer", "police")

# ================================================================ update
func _physics_process(delta: float) -> void:
	if not Game.is_playing or Game.city == null:
		return
	units = units.filter(func(u): return is_instance_valid(u))
	officers = officers.filter(func(o): return is_instance_valid(o))
	patrols = patrols.filter(func(u): return is_instance_valid(u))
	var pp := Game.player_pos()
	var stars := WantedManager.stars
	_patrol_t -= delta
	if _patrol_t <= 0.0:
		_patrol_t = 2.0
		_manage_patrols(pp)
	if PrisonManager.in_prison:
		return
	if stars > 0:
		_spawn_t -= delta
		if _spawn_t <= 0.0:
			_spawn_t = maxf(2.0, 7.0 - stars)
			if units.size() < desired_units(stars):
				_spawn_unit(pp, stars)
		_update_units(pp, stars, delta)
		if stars >= 4 and (heli == null or not is_instance_valid(heli)):
			_spawn_heli(pp)
		if stars >= 3:
			_roadblock_t -= delta
			if _roadblock_t <= 0.0 and Game.player.vehicle:
				_roadblock_t = 25.0
				_spawn_roadblock(pp)
	_update_heli(delta, pp, stars)
	_update_arrest(delta)
	# despawn far police
	for u in units.duplicate():
		if Game.flat_dist(u.global_position, pp) > 320.0:
			units.erase(u)
			VehicleManager.despawn(u)
	for o in officers.duplicate():
		if Game.flat_dist(o.global_position, pp) > 200.0 or (o.state == "dead" and o.dead_t > 30.0):
			officers.erase(o)
			o.queue_free()

func _manage_patrols(pp: Vector3) -> void:
	for p in patrols.duplicate():
		if Game.flat_dist(p.global_position, pp) > 300.0:
			patrols.erase(p)
			VehicleManager.despawn(p)
	var want := 1 if Game.city.district_at(pp) in ["south", "east", "docklands"] else 2
	if patrols.size() < want and rng.randf() < 0.4:
		var v := _spawn_police_car(pp, "police_3er", 120.0, 220.0)
		if v:
			v.ai.mode = "traffic"
			patrols.append(v)
	# patrols notice hot vehicles
	var pv = Game.player_vehicle()
	if pv and pv.hot and WantedManager.stars == 0:
		for p in patrols:
			if p.global_position.distance_to(pv.global_position) < 45.0 and p.ai and p.ai._los(pv.global_position):
				WantedManager.add_heat(25.0, pv.global_position, "Driving a stolen vehicle")
				break
	# speeding / dangerous driving in front of police
	if pv and pv.speed > 30.0 and WantedManager.stars == 0:
		for p in patrols:
			if p.global_position.distance_to(pv.global_position) < 30.0:
				CrimeManager.report("speeding", pv.global_position, Game.player)
				WantedManager.add_heat(20.0, pv.global_position, "Speeding")
				break

func _spawn_police_car(pp: Vector3, model: String, rmin: float, rmax: float) -> VehicleController:
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), rmin, rmax, rng)
	if rp.is_empty():
		return null
	var pt: Vector2 = rp.point
	if not VehicleManager.vehicles_near(Vector3(pt.x, 0, pt.y), 10.0).is_empty():
		return null
	var v := VehicleManager.spawn_vehicle(model, Transform3D(Basis(), Vector3(pt.x, 0.3, pt.y)), {"locked": true})
	if v == null:
		return null
	var ai := VehicleAI.new(v)
	v.add_child(ai)
	v.ai = ai
	ai.place_on_edge(rp.edge, clampf(rp.t, 0.1, 0.9), true)
	v.set_npc_driver(true)
	v.engine_on = true
	return v

func _spawn_unit(pp: Vector3, stars: int) -> void:
	var model := "police_3er"
	if stars >= 5 and rng.randf() < 0.5:
		model = "police_arv"
	elif stars >= 3 and rng.randf() < 0.3:
		model = "police_van"
	var v := _spawn_police_car(pp, model, 90.0, 170.0)
	if v == null:
		return
	v.siren_on = true
	v.lights_on = true
	v.ai.max_speed_mult = 1.25 + stars * 0.05
	v.ai.set_chase(Game.player_node_3d())
	v.set_meta("crew", 2 if model != "police_van" else 4)
	units.append(v)

func _update_units(pp: Vector3, stars: int, _delta: float) -> void:
	var target := Game.player_node_3d()
	for u in units:
		if u.ai == null:
			continue
		if WantedManager.seen:
			if u.ai.mode != "chase" or u.ai.target != target:
				u.ai.set_chase(target)
		else:
			# search: head to last known position, then cruise around it
			if u.ai.mode != "goto" or u.ai.arrived:
				var lp := WantedManager.last_seen + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * WantedManager.search_radius * 0.5
				u.ai.set_goto(lp)
		# officers get out when the player is on foot nearby, or the car is stopped
		var d: float = u.global_position.distance_to(pp)
		if u.has_meta("crew") and int(u.get_meta("crew")) > 0 and d < 22.0 and (Game.player.vehicle == null or Game.player.vehicle.speed < 2.0) and u.speed < 4.0:
			var crew := int(u.get_meta("crew"))
			u.set_meta("crew", 0)
			for i in crew:
				var role := "armed_police" if (stars >= 4 or u.data.id == "police_arv") else "police"
				var o := PedestrianManager.spawn_npc(u.door_world_pos("r" if i % 2 == 0 else "l"), role)
				if stars >= 3 and role == "police":
					o.armed = "pistol"
				o.chase(Game.player)
				PedestrianManager.register(o)
				officers.append(o)
			u.set_npc_driver(false)
			u.ai.has_npc = false
			u.set_driver_inputs(0, 1, 0, true)
	for o in officers:
		if o.state in ["idle", "wander"] and stars > 0:
			o.chase(Game.player)

func _spawn_roadblock(pp: Vector3) -> void:
	var pv = Game.player_vehicle()
	if pv == null:
		return
	var ahead: Vector3 = pp + pv.linear_velocity.normalized() * 140.0
	var nr = Game.city.nearest_road(Vector2(ahead.x, ahead.z))
	if nr.edge < 0 or nr.dist > 30.0:
		return
	var e: Dictionary = Game.city.edges[nr.edge]
	var dir = Game.city.edge_dir(nr.edge)
	var c: Vector2 = nr.point
	var perp := Vector2(dir.y, -dir.x)
	var yaw := atan2(perp.x, perp.y)
	for i in [-1, 1]:
		var p: Vector2 = c + perp * i * e.w * 0.25
		var v := VehicleManager.spawn_vehicle("police_3er", Transform3D(Basis(Vector3.UP, yaw + 0.3 * i), Vector3(p.x, 0.3, p.y)), {"locked": true})
		if v:
			v.siren_on = true
			v.handbrake = true
			roadblocks.append(v)
			for k in 1:
				var o := PedestrianManager.spawn_npc(Vector3(p.x, 0.12, p.y) - Vector3(dir.x, 0, dir.y) * 4.0, "police")
				o.armed = "pistol"
				o.chase(Game.player)
				PedestrianManager.register(o)
				officers.append(o)
	Game.toast("Roadblock ahead!", "police")

func _stand_down() -> void:
	for u in units:
		if is_instance_valid(u):
			u.siren_on = false
			if u.ai:
				u.ai.mode = "traffic"
	for o in officers:
		if is_instance_valid(o) and o.state != "dead":
			o.state = "wander"
			o.model.anim.aim = false
	for r in roadblocks:
		if is_instance_valid(r):
			VehicleManager.despawn(r)
	roadblocks.clear()
	_arrest_t = 0.0

# ================================================================ helicopter
func _spawn_heli(pp: Vector3) -> void:
	heli = Node3D.new()
	heli.name = "PoliceHeli"
	var vb := VoxelBuilder.new(99)
	var body := Color(0.15, 0.2, 0.45)
	var yel := Color(0.9, 0.8, 0.1)
	vb.box(Vector3(0, 0, 0), Vector3(1.8, 1.6, 3.6), body)
	vb.box(Vector3(0, 0.2, 1.6), Vector3(1.6, 1.0, 0.8), Color(0.3, 0.4, 0.5))
	vb.box(Vector3(0, 0.3, -3.2), Vector3(0.4, 0.4, 3.4), body)
	vb.box(Vector3(0, 0.9, -4.8), Vector3(0.15, 1.2, 0.8), yel)
	vb.box(Vector3(0, -0.6, 0), Vector3(1.9, 0.2, 2.0), yel)
	vb.box(Vector3(-0.8, -1.1, 0), Vector3(0.12, 0.12, 3.2), Color(0.2, 0.2, 0.2))
	vb.box(Vector3(0.8, -1.1, 0), Vector3(0.12, 0.12, 3.2), Color(0.2, 0.2, 0.2))
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat_fine
	heli.add_child(mi)
	var rotor := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(9.0, 0.08, 0.35)
	rotor.mesh = rm
	rotor.position = Vector3(0, 1.0, 0)
	rotor.name = "Rotor"
	rotor.material_override = Game.lamp_mats["off"]
	heli.add_child(rotor)
	var spot := SpotLight3D.new()
	spot.name = "Spot"
	spot.spot_range = 90.0
	spot.spot_angle = 14.0
	spot.light_energy = 6.0
	spot.rotation = Vector3(-PI / 2, 0, 0)
	spot.position = Vector3(0, -1.0, 1.0)
	heli.add_child(spot)
	Game.spawn(heli, pp + Vector3(120, 55, 0))
	AudioManager.attach_loop(heli, "helicopter", 0.9, 200.0)
	Game.toast("Police helicopter overhead", "police")

func _update_heli(delta: float, pp: Vector3, stars: int) -> void:
	if heli == null or not is_instance_valid(heli):
		return
	var target := WantedManager.last_seen if not WantedManager.seen else pp
	if stars < 4:
		target = heli.global_position + Vector3(300, 30, 0)
		if Game.flat_dist(heli.global_position, pp) > 350.0:
			heli.queue_free()
			heli = null
			return
	var goal := target + Vector3(sin(Time.get_ticks_msec() * 0.0003) * 20.0, 45.0, cos(Time.get_ticks_msec() * 0.0003) * 20.0)
	heli.global_position = heli.global_position.move_toward(goal, delta * 28.0)
	var to := target - heli.global_position
	heli.rotation.y = lerp_angle(heli.rotation.y, atan2(to.x, to.z), delta)
	heli.get_node("Rotor").rotation.y += delta * 30.0
	var spot: SpotLight3D = heli.get_node("Spot")
	spot.visible = TimeManager.night_factor() > 0.3
	if spot.visible:
		spot.look_at(target, Vector3.FORWARD)

# ================================================================ arrest
func officer_in_arrest_range(o) -> void:
	var p = Game.player
	if p == null or p.dead or PrisonManager.in_prison:
		return
	if p.vehicle and p.vehicle.speed > 1.5:
		return
	if p.vehicle == null and Vector2(p.velocity.x, p.velocity.z).length() > 3.0 and WantedManager.stars >= 2 and not p.state == "ragdoll":
		return
	_arrest_officer = o

func _update_arrest(delta: float) -> void:
	if _arrest_officer == null or not is_instance_valid(_arrest_officer) or _arrest_officer.state == "dead":
		_arrest_t = maxf(0.0, _arrest_t - delta)
		_arrest_officer = null
		return
	var p = Game.player
	if p == null or p.dead or WantedManager.stars == 0:
		_arrest_officer = null
		_arrest_t = 0.0
		return
	if Game.flat_dist(_arrest_officer.global_position, p.global_position) > 2.6:
		_arrest_officer = null
		return
	_arrest_t += delta * (2.5 if p.surrendering else 1.0)
	if _arrest_t > 1.8:
		_arrest_t = 0.0
		_arrest_officer = null
		arrest_player()

func arrest_progress() -> float:
	return clampf(_arrest_t / 1.8, 0.0, 1.0)

func arrest_player() -> void:
	var p = Game.player
	if p.vehicle:
		p.exit_vehicle(true)
	var stars := WantedManager.stars
	var record_sev := CrimeManager.severity()
	var surrendered: bool = p.surrendering or surrender_bonus
	p.state = "busted"
	p.surrendering = false
	p.model.anim.hands_up = true
	StatsManager.inc("arrests")
	busted.emit()
	AudioManager.play("busted", 0.9)
	UIManager.show_banner("BUSTED", Color(0.3, 0.5, 1.0))
	var taken := InventoryManager.confiscate_illegal()
	var dirty_lost := EconomyManager.dirty
	EconomyManager.dirty = 0
	var vehicle_note := ""
	var last_v = VehicleOwnershipManager.last_vehicle()
	if last_v and is_instance_valid(last_v) and last_v.global_position.distance_to(p.global_position) < 30.0:
		if last_v.owned:
			VehicleOwnershipManager.impound(last_v)
			vehicle_note = "Your vehicle was impounded."
		else:
			VehicleManager.despawn(last_v)
	await get_tree().create_timer(2.5).timeout
	WantedManager.clear()
	_stand_down()
	var lines := ["You were arrested."]
	if taken.size() > 0:
		lines.append("Confiscated: " + ", ".join(taken))
	if dirty_lost > 0:
		lines.append("Seized dirty money: " + Game.money_str(dirty_lost))
	if vehicle_note != "":
		lines.append(vehicle_note)
	if stars >= 3 or MissionManager.wants_prison():
		var hours := int((stars * 8 + record_sev * 2) * (0.6 if surrendered else 1.0))
		PrisonManager.send_to_prison(hours, lines)
	else:
		var fine := int((stars * 250 + record_sev * 40) * (0.6 if surrendered else 1.0))
		var paid := EconomyManager.charge(fine, "Police fine")
		lines.append("Fined %s (paid %s)." % [Game.money_str(fine), Game.money_str(paid)])
		TimeManager.skip_hours(2)
		var station: SiteNode = Game.world.site("police_south") if Game.city.district_at(p.global_position) in ["south", "west", "docklands"] else Game.world.site("police_central")
		p.state = "normal"
		p.model.anim.hands_up = false
		p.teleport(station.world_point(Vector3(0, 0.15, station.D * 0.5 + 2.5)), station.global_rotation.y)
		UIManager.show_report("Released from custody", lines)
