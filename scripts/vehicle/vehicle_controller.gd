class_name VehicleController
extends RigidBody3D
## Custom arcade vehicle: raycast suspension, friction-circle tyres, weight
## transfer, handbrake drifting, automatic gearbox, damage + deformation,
## lights, indicators, horn, sirens, doors, fuel and water handling.
## Driven by the player (input) or an AI controller (sets the same inputs).

signal crashed(impulse: float, other)
signal wrecked

var data: VehicleData
var paint := Color.WHITE
var mods := {}
var model := {}

# control inputs (0..1 / -1..1)
var throttle := 0.0
var brake_in := 0.0
var steer_in := 0.0
var handbrake := false
var steer_smooth := 0.0

# state
var health := 1000.0
var engine_on := false
var lights_on := false
var siren_on := false
var indicator := 0          # -1 left, 1 right, 2 hazards
var fuel := 40.0
var gear := 1
var rpm := 900.0
var speed := 0.0
var speed_fwd := 0.0
var grounded_wheels := 0
var skid := 0.0
var in_water := false
var upside_t := 0.0
var horn_on := false

# ownership / crime
var vid := ""               # unique id for owned vehicles
var owned := false
var stolen := false
var hot := false            # reported stolen
var locked := false
var alarm := false
var display := false
var plate := ""
var boot: Array = []
var cargo := {}             # mission cargo
var is_police := false
var is_traffic := false
var parked := false
var npc_driver: CharacterModel = null
var driver = null           # PlayerController or "npc"
var passengers: Array = []
var ai = null               # VehicleAI node
var player_seat := -1

# visuals
var body_mi: MeshInstance3D
var glass_mi: MeshInstance3D
var head_mi: MeshInstance3D
var tail_mi: MeshInstance3D
var ind_l_mi: MeshInstance3D
var ind_r_mi: MeshInstance3D
var beacon_a: MeshInstance3D
var beacon_b: MeshInstance3D
var door_nodes := {}
var door_open := {"l": 0.0, "r": 0.0}
var door_target := {"l": 0.0, "r": 0.0}
var wheels: Array = []
var smoke: CPUParticles3D
var headlight_l: SpotLight3D
var body_arrays: Array = []
var orig_verts := PackedVector3Array()
var _crash_cd := 0.0
var _blink := 0.0
var _wheel_rot := 0.0
var _ray_q := PhysicsRayQueryParameters3D.new()
var tail_dim_mat: StandardMaterial3D
var mod_power := 1.0
var mod_grip := 1.0
var mod_brake := 1.0
var mod_top := 1.0
var mod_accel_gear := 1.0
var susp_rest := 0.28
var susp_k := 0.0
var susp_c := 0.0
var drag_c := 0.0
var lean := 0.0

const REVERSE_MAX := 9.0
const SUSP_TRAVEL := 0.18

func setup(d: VehicleData, col: Color, m: Dictionary = {}, opts: Dictionary = {}) -> void:
	data = d
	paint = col
	mods = m.duplicate()
	name = "Vehicle_" + d.id
	mass = d.mass
	collision_layer = CityPhysics.L_VEHICLE
	collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE | CityPhysics.L_DEBRIS
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.42 if d.height < 2.2 else 0.9, 0)
	linear_damp = 0.05
	angular_damp = 1.2
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	continuous_cd = false
	var pm := PhysicsMaterial.new()
	pm.friction = 0.4
	pm.bounce = 0.05
	physics_material_override = pm
	fuel = d.fuel_capacity * Game.rng.randf_range(0.4, 1.0)
	is_police = d.category == "police"
	display = opts.get("display", false)
	locked = opts.get("locked", false)
	plate = opts.get("plate", _random_plate())
	for k in opts.keys():
		if k in ["owned", "vid", "stolen", "hot", "boot", "parked", "is_traffic"]:
			set(k, opts[k])
	if opts.has("health"):
		health = opts.health
	if opts.has("fuel"):
		fuel = opts.fuel
	_apply_mods()
	_build_visuals()
	_build_collision()
	_ray_q.exclude = [get_rid()]
	_ray_q.collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE
	var per_wheel := mass * 9.8 / 4.0
	susp_k = per_wheel / 0.09
	susp_c = 2.0 * sqrt(susp_k * mass * 0.25) * 0.32
	drag_c = (data.power * mod_power) / pow(data.top_speed * mod_top, 2.0)

func _random_plate() -> String:
	var letters := "ABCDEFGHJKLMNOPRSTUVWXY"
	var r := Game.rng
	return "%s%s%02d %s%s%s" % [letters[r.randi() % letters.length()], letters[r.randi() % letters.length()], r.randi_range(51, 74), letters[r.randi() % letters.length()], letters[r.randi() % letters.length()], letters[r.randi() % letters.length()]]

func _apply_mods() -> void:
	mod_power = 1.0 + int(mods.get("engine", 0)) * 0.12
	mod_top = 1.0 + int(mods.get("engine", 0)) * 0.05 + int(mods.get("transmission", 0)) * 0.03
	mod_accel_gear = 1.0 + int(mods.get("transmission", 0)) * 0.06
	mod_grip = 1.0 + int(mods.get("tyres", 0)) * 0.07 + int(mods.get("suspension", 0)) * 0.03
	mod_brake = 1.0 + int(mods.get("brakes", 0)) * 0.15
	susp_rest = 0.28 - int(mods.get("suspension", 0)) * 0.03
	if mods.has("plate_text") and str(mods.plate_text) != "":
		plate = mods.plate_text
	if mods.has("paint"):
		paint = Color(mods.paint)

func reapply_mods(m: Dictionary) -> void:
	mods = m.duplicate()
	_apply_mods()
	drag_c = (data.power * mod_power) / pow(data.top_speed * mod_top, 2.0)
	for c in get_children():
		if c is CollisionShape3D or c is CharacterModel or c is AudioStreamPlayer3D or c is Light3D or c is Node3D and c.name == "AI":
			continue
		if c is Node3D:
			remove_child(c)
			c.queue_free()
	wheels.clear()
	door_nodes.clear()
	_build_visuals()

func _mi(mesh: Mesh, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat if mat else Game.voxel_mat_fine
	add_child(mi)
	return mi

func _build_visuals() -> void:
	var vm := VehicleModel.new()
	model = vm.build(data, paint, mods)
	# body mesh is duplicated so it can be deformed per vehicle
	var src: ArrayMesh = model.body
	var am := ArrayMesh.new()
	if src.get_surface_count() > 0:
		body_arrays = src.surface_get_arrays(0)
		orig_verts = body_arrays[Mesh.ARRAY_VERTEX].duplicate()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body_arrays)
	body_mi = _mi(am)
	body_mi.name = "Body"
	var gm: StandardMaterial3D = Game.glass_mat
	glass_mi = _mi(model.glass, gm)
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head_mi = _mi(model.head, Game.lamp_mats["off"])
	tail_dim_mat = StandardMaterial3D.new()
	tail_dim_mat.albedo_color = Color(0.5, 0.05, 0.05)
	tail_dim_mat.emission_enabled = true
	tail_dim_mat.emission = Color(0.8, 0.05, 0.05)
	tail_dim_mat.emission_energy_multiplier = 0.6
	tail_mi = _mi(model.tail, tail_dim_mat)
	ind_l_mi = _mi(model.ind_l, Game.lamp_mats["off"])
	ind_r_mi = _mi(model.ind_r, Game.lamp_mats["off"])
	beacon_a = _mi(model.beacon_a, Game.lamp_mats["off"])
	beacon_b = _mi(model.beacon_b, Game.lamp_mats["off"])
	for side in ["l", "r"]:
		var dm = model.get("door_" + side)
		if dm == null:
			continue
		var pivot := Node3D.new()
		pivot.name = "Door_" + side
		pivot.position = model.door_info[side + "_hinge"]
		add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = dm
		mi.material_override = Game.voxel_mat_fine
		pivot.add_child(mi)
		door_nodes[side] = pivot
	for wp in VehicleModel.wheel_positions(data):
		var pivot := Node3D.new()
		pivot.position = wp
		add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = model.wheel
		mi.material_override = Game.voxel_mat_fine
		pivot.add_child(mi)
		wheels.append({"pos": wp, "node": pivot, "mesh": mi, "front": wp.z > 0, "comp": 0.0, "prev": 0.0, "contact": false, "y": wp.y})
	if plate != "" and (owned or data.category in ["police", "taxi"]):
		var pl := Label3D.new()
		pl.text = plate
		pl.font_size = 32
		pl.pixel_size = 0.004
		pl.modulate = Color(0, 0, 0)
		pl.outline_size = 0
		pl.position = Vector3(0, data.wheel_radius * 0.75 + 0.12, -data.length * 0.5 - 0.07)
		pl.rotation.y = PI
		pl.visibility_range_end = 25.0
		add_child(pl)
	smoke = CPUParticles3D.new()
	smoke.amount = 24
	smoke.lifetime = 1.6
	smoke.emitting = false
	smoke.direction = Vector3.UP
	smoke.spread = 25
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.5
	smoke.gravity = Vector3(0, 0.8, 0)
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.4
	var sm := BoxMesh.new()
	sm.size = Vector3(0.3, 0.3, 0.3)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.25, 0.25, 0.25, 0.6)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	smoke.mesh = sm
	smoke.position = Vector3(0, data.height * 0.6, data.length * 0.35)
	add_child(smoke)

func _build_collision() -> void:
	for c in get_children():
		if c is CollisionShape3D:
			c.queue_free()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var bike := data.body in ["motorbike", "scooter"]
	var bottom := data.wheel_radius * 0.6
	bs.size = Vector3(data.width if not bike else 0.5, data.height - bottom, data.length)
	cs.shape = bs
	cs.position = Vector3(0, bottom + (data.height - bottom) * 0.5, 0)
	add_child(cs)

func set_npc_driver(on: bool) -> void:
	if on and npc_driver == null and data.body not in ["motorbike", "scooter"]:
		npc_driver = CharacterModel.new()
		add_child(npc_driver)
		npc_driver.setup(CharacterModel.random_appearance(Game.rng, "police" if is_police else ""))
		npc_driver.position = seat_position(0) + Vector3(0, -0.45, -0.1)
		npc_driver.anim.sit = true
		npc_driver.animate(1.0)
	elif not on and npc_driver:
		npc_driver.queue_free()
		npc_driver = null

func seat_position(seat: int) -> Vector3:
	var y := data.height * 0.38 + 0.15
	var z := data.length * 0.05
	if data.body in ["motorbike", "scooter"]:
		return Vector3(0, data.wheel_radius + 0.55, -0.3 - seat * 0.35)
	if data.body == "bus_dd":
		return Vector3(-0.6, 1.3, data.length * 0.5 - 1.2)
	match seat:
		0: return Vector3(-data.width * 0.22, y, z)      # driver (right-hand drive)
		1: return Vector3(data.width * 0.22, y, z)
		2: return Vector3(-data.width * 0.22, y, z - 0.9)
		_: return Vector3(data.width * 0.22, y, z - 0.9)

func door_world_pos(side: String) -> Vector3:
	var x := -data.width * 0.5 - 0.7 if side == "r" else data.width * 0.5 + 0.7
	if data.body in ["motorbike", "scooter"]:
		x = -0.8
	return global_transform * Vector3(x, 0.2, data.length * 0.08)

func open_door(side: String, open: bool) -> void:
	door_target[side] = 1.0 if open else 0.0

# ================================================================ physics
func _physics_process(dt: float) -> void:
	if data == null:
		return
	if display:
		freeze = true
		return
	if ai:
		ai.drive(dt)
	var basis := global_basis
	var up := basis.y
	var fwd := basis.z
	speed = linear_velocity.length()
	speed_fwd = linear_velocity.dot(fwd)
	if sleeping and driver == null and ai == null:
		_update_visual_wheels(dt, false)
		return
	_crash_cd = maxf(0.0, _crash_cd - dt)
	var has_power = engine_on and health > 0.0 and (fuel > 0.0 or not Game.settings.fuel_enabled) and not in_water
	steer_smooth = move_toward(steer_smooth, steer_in, dt * (4.0 if absf(steer_in) > absf(steer_smooth) else 6.0))
	var steer_ang := data.steer_angle * lerpf(1.0, 0.32, clampf(absf(speed_fwd) / 45.0, 0.0, 1.0)) * steer_smooth
	var st := get_world_3d().direct_space_state
	var com_g := global_transform * center_of_mass
	var driven := 0
	for w in wheels:
		if data.drive == "AWD" or (data.drive == "FWD" and w.front) or (data.drive == "RWD" and not w.front):
			driven += 1
	var weather_grip := WeatherManager.grip_factor()
	var top := data.top_speed * mod_top
	var engine_force := data.power * mod_power
	# automatic gearbox (for sound/feel)
	var ratio := clampf(absf(speed_fwd) / top, 0.0, 1.0)
	gear = clampi(int(ratio * data.gears) + 1, 1, data.gears)
	var band := ratio * data.gears - (gear - 1)
	rpm = lerpf(rpm, 1100.0 + band * 5200.0 + throttle * 600.0 if has_power else 0.0, dt * 6.0)
	# low gears pull harder
	var gear_mult := lerpf(1.35, 0.8, ratio) * mod_accel_gear
	var want_reverse := brake_in > 0.1 and speed_fwd < 1.0 and throttle < 0.1
	grounded_wheels = 0
	skid = 0.0
	for w in wheels:
		var wp: Vector3 = w.pos
		var mount := global_transform * Vector3(wp.x, wp.y + susp_rest, wp.z)
		var ray_len := susp_rest + SUSP_TRAVEL + data.wheel_radius
		_ray_q.from = mount
		_ray_q.to = mount - up * ray_len
		var hit := st.intersect_ray(_ray_q)
		var wheel_local_y := wp.y - SUSP_TRAVEL
		w.contact = false
		if hit.is_empty():
			w.comp = 0.0
			w.prev = 0.0
		else:
			var dist := mount.distance_to(hit.position)
			var comp := (susp_rest + data.wheel_radius) - dist
			var vel = (comp - w.prev) / dt
			w.prev = comp
			w.comp = comp
			wheel_local_y = wp.y + susp_rest - (dist - data.wheel_radius)
			var load := maxf(0.0, susp_k * comp + susp_c * vel)
			load = minf(load, mass * 9.8 * 3.0)
			var contact: Vector3 = hit.position
			var rel := contact - global_position
			apply_force(up * load, rel)
			w.contact = true
			grounded_wheels += 1
			# tyre forces
			var yaw := -steer_ang if w.front else 0.0
			var wf := fwd.rotated(up, yaw)
			var n: Vector3 = hit.normal
			wf = (wf - n * wf.dot(n)).normalized()
			var lat := wf.cross(n).normalized()
			var cv := linear_velocity + angular_velocity.cross(contact - com_g)
			var lat_v := cv.dot(lat)
			var long_v := cv.dot(wf)
			var mu := 1.25 * data.grip * mod_grip * weather_grip
			if handbrake and not w.front:
				mu *= data.drift
			var surface_grip := 1.0
			if Game.city and not w.front and Game.city.road_clearance(Vector2(contact.x, contact.z)) > 4.0:
				surface_grip = 0.85
			mu *= surface_grip
			var lat_f := -lat_v * mass * 0.25 * 9.0
			var long_f := 0.0
			var is_driven: bool = data.drive == "AWD" or (data.drive == "FWD" and w.front) or (data.drive == "RWD" and not w.front)
			if has_power and is_driven:
				if want_reverse:
					if speed_fwd > -REVERSE_MAX:
						long_f -= engine_force * 0.5 * brake_in / driven
				elif speed_fwd < top:
					long_f += engine_force * gear_mult * throttle / driven
			if brake_in > 0.0 and not want_reverse:
				var bf := 4.0 * mass * 9.8 * 0.25 * data.brake * mod_brake * brake_in
				long_f -= signf(long_v) * minf(bf, absf(long_v) * mass * 0.25 / dt)
			if handbrake and not w.front:
				long_f -= signf(long_v) * minf(mass * 9.8 * 0.25 * 0.9, absf(long_v) * mass * 0.25 / dt)
			if throttle < 0.05 and brake_in < 0.05:
				long_f -= signf(long_v) * minf(mass * 0.25 * 0.6, absf(long_v) * mass * 0.25 / dt)  # engine braking
			var max_f := mu * load
			var fv := Vector2(long_f, lat_f)
			if fv.length() > max_f:
				fv = fv.normalized() * max_f
				skid = maxf(skid, absf(lat_v) * 0.2)
			if absf(lat_v) > 4.0:
				skid = maxf(skid, (absf(lat_v) - 4.0) * 0.25)
			apply_force(wf * fv.x + lat * fv.y, contact - global_position)
		w.y = lerpf(w.y, wheel_local_y, clampf(dt * 25.0, 0, 1))
	# aero drag and downforce
	apply_central_force(-linear_velocity * linear_velocity.length() * drag_c * 0.8)
	if grounded_wheels > 0:
		apply_central_force(-up * speed * speed * mass * 0.004)
	else:
		# light air control + self-levelling
		var right := basis.x
		apply_torque(-right * steer_in * 0.0 + up.cross(Vector3.UP) * mass * 3.0)
	# low-speed yaw help & stability
	if grounded_wheels >= 2:
		var yaw_rate := angular_velocity.dot(up)
		var desired := -steer_smooth * clampf(speed_fwd / 8.0, -1.0, 1.0) * 1.6
		if not handbrake:
			apply_torque(up * (desired - yaw_rate) * mass * 0.6 * clampf(speed / 6.0, 0.0, 1.0) * (0.5 if absf(speed_fwd) > 20 else 1.0))
	# motorbikes stay upright (with visual lean)
	if data.body in ["motorbike", "scooter"]:
		var roll := basis.x.dot(Vector3.UP)
		apply_torque(fwd * roll * mass * 25.0 - fwd * angular_velocity.dot(fwd) * mass * 3.0)
		lean = lerpf(lean, -steer_smooth * clampf(speed / 20.0, 0, 1) * 0.5, dt * 5.0)
	# fuel
	if has_power and Game.settings.fuel_enabled and driver != null:
		fuel = maxf(0.0, fuel - (0.002 + throttle * 0.012) * dt * (data.mass / 1300.0))
	# water
	var city: CityLayout = Game.city
	if city and global_position.y < city.water_level() - 0.2 and city.in_river(Vector2(global_position.x, global_position.z)):
		if not in_water:
			in_water = true
			AudioManager.play_3d("splash", global_position)
		apply_central_force(Vector3.UP * mass * 6.0)
		linear_velocity *= 0.98
		health = maxf(0.0, health - dt * 60.0)
	else:
		in_water = false
	# upside down
	if up.y < 0.3 and speed < 2.0:
		upside_t += dt
		if upside_t > 4.0 and driver == null and ai == null:
			pass
	else:
		upside_t = 0.0
	_update_visual_wheels(dt, true)

func flip_upright() -> void:
	var yaw := global_rotation.y
	global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3(0, 1.2, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _crash_cd > 0.0:
		return
	var biggest := 0.0
	var bpos := Vector3.ZERO
	var other = null
	for i in state.get_contact_count():
		var imp := state.get_contact_impulse(i).length()
		if imp > biggest:
			biggest = imp
			bpos = state.get_contact_collider_position(i)
			other = state.get_contact_collider_object(i)
	var threshold := mass * 2.2
	if biggest > threshold:
		_crash_cd = 0.25
		var severity := (biggest - threshold) / mass
		var dmg := severity * 55.0
		apply_damage(dmg, to_local(bpos), severity)
		crashed.emit(biggest, other)
		AudioManager.play_3d("crash", bpos, clampf(severity * 0.3, 0.3, 1.0))

func apply_damage(dmg: float, local_pos: Vector3 = Vector3.ZERO, severity: float = 1.0) -> void:
	if display:
		return
	var was := health
	dmg *= 1.0 - 0.18 * int(mods.get("armour", 0))   # armour plating mod: up to 54% less damage
	health = maxf(0.0, health - dmg)
	if local_pos != Vector3.ZERO:
		deform(local_pos, clampf(severity * 0.06, 0.02, 0.22))
	if health < 350.0:
		smoke.emitting = true
	if was > 0.0 and health <= 0.0:
		engine_on = false
		wrecked.emit()

func deform(local_p: Vector3, amount: float) -> void:
	if body_arrays.is_empty():
		return
	var verts: PackedVector3Array = body_arrays[Mesh.ARRAY_VERTEX]
	var center := Vector3(0, local_p.y, 0)
	var radius := 0.9
	var changed := false
	for i in verts.size():
		var v := verts[i]
		var dd := v.distance_to(local_p)
		if dd < radius:
			var push := (center - v)
			push.y = 0
			var f := (1.0 - dd / radius) * amount
			var nv := v + push.normalized() * f + Vector3(Game.rng.randf_range(-0.01, 0.01), -f * 0.2, 0)
			if nv.distance_to(orig_verts[i]) < 0.32:
				verts[i] = nv
				changed = true
	if changed:
		body_arrays[Mesh.ARRAY_VERTEX] = verts
		var am: ArrayMesh = body_mi.mesh
		am.clear_surfaces()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body_arrays)

func repair() -> void:
	health = 1000.0
	smoke.emitting = false
	if not body_arrays.is_empty():
		body_arrays[Mesh.ARRAY_VERTEX] = orig_verts.duplicate()
		var am: ArrayMesh = body_mi.mesh
		am.clear_surfaces()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body_arrays)

func condition() -> float:
	return health / 1000.0

func _update_visual_wheels(dt: float, active: bool) -> void:
	_wheel_rot += speed_fwd / maxf(0.2, data.wheel_radius) * dt
	for w in wheels:
		var node: Node3D = w.node
		node.position.y = w.y
		var yaw := -data.steer_angle * steer_smooth if w.front else 0.0
		node.rotation = Vector3(0, yaw, 0)
		w.mesh.rotation.x = _wheel_rot
	if data.body in ["motorbike", "scooter"]:
		body_mi.rotation.z = lean
	for side in door_nodes.keys():
		door_open[side] = move_toward(door_open[side], door_target[side], dt * 3.5)
		var sgn := 1.0 if side == "l" else -1.0
		door_nodes[side].rotation.y = sgn * door_open[side] * 1.1
	_blink += dt
	var blink_on := fmod(_blink, 0.7) < 0.35
	var night := TimeManager.night_factor() > 0.3 or WeatherManager.fog_density > 0.004
	var lights := (lights_on or (night and (driver != null or ai != null))) and health > 0
	head_mi.material_override = Game.lamp_mats["headlight"] if lights else Game.lamp_mats["off"]
	if brake_in > 0.1 and (driver != null or ai != null):
		tail_mi.material_override = Game.lamp_mats["brake"]
	else:
		tail_mi.material_override = tail_dim_mat if lights else Game.lamp_mats["off"]
	var il := indicator == -1 or indicator == 2
	var ir := indicator == 1 or indicator == 2
	ind_l_mi.material_override = Game.lamp_mats["indicator"] if (il and blink_on) else Game.lamp_mats["off"]
	ind_r_mi.material_override = Game.lamp_mats["indicator"] if (ir and blink_on) else Game.lamp_mats["off"]
	if siren_on:
		var ph := fmod(_blink, 0.4) < 0.2
		beacon_a.material_override = Game.lamp_mats["blue"] if ph else Game.lamp_mats["off"]
		beacon_b.material_override = Game.lamp_mats["off"] if ph else Game.lamp_mats["blue"]
	else:
		beacon_a.material_override = Game.lamp_mats["off"]
		beacon_b.material_override = Game.lamp_mats["off"]
	if driver != null and driver is Node and lights and headlight_l == null and Game.settings.quality > 0:
		headlight_l = SpotLight3D.new()
		headlight_l.spot_range = 40.0
		headlight_l.spot_angle = 35.0
		headlight_l.light_energy = 2.0
		headlight_l.light_color = Color(1, 0.96, 0.85)
		headlight_l.position = Vector3(0, data.wheel_radius + 0.4, data.length * 0.5 + 0.2)
		headlight_l.rotation = Vector3(-0.08, PI, 0)
		add_child(headlight_l)
	if headlight_l:
		headlight_l.visible = lights and driver != null and driver is Node

func set_driver_inputs(t: float, b: float, s: float, hb: bool) -> void:
	throttle = t
	brake_in = b
	steer_in = s
	handbrake = hb
	if t > 0.0 or b > 0.0 or absf(s) > 0.0:
		sleeping = false

func occupied() -> bool:
	return driver != null or npc_driver != null or ai != null

func valuation() -> int:
	return int(data.price * (0.35 + 0.65 * condition()))

func to_save() -> Dictionary:
	return {"id": data.id, "paint": paint.to_html(), "mods": mods, "health": health, "fuel": fuel, "plate": plate, "boot": boot}
