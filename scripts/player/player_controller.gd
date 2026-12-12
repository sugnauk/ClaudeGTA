class_name PlayerController
extends CharacterBody3D
## The player: third-person movement (walk/run/sprint/crouch/jump/vault/climb/
## ladder/swim), melee + firearms with aim and cover, surrender, vehicle
## enter/exit (right-hand drive), carjacking, lock picking, passenger seats,
## ragdoll knockdowns, health/armour and stamina.

signal died
signal health_changed(hp: float, armour: float)

const WALK := 2.4
const RUN := 4.8
const SPRINT := 7.4
const CROUCH := 1.7
const SWIM := 2.2
const JUMP := 4.9
const GRAVITY := 18.0

var model: CharacterModel
var cam: CameraController
var health := 100.0
var max_health := 100.0
var armour := 0.0
var stamina := 100.0
var dead := false
var vehicle: VehicleController = null
var seat := -1
var state := "normal"        # normal, vault, climb, ladder, swim, ragdoll, enter_vehicle, cover, busted, cutscene
var crouching := false
var aiming := false
var weapon_id := ""          # "" = fists
var mag := {}                # weapon id -> rounds in mag
var _fire_cd := 0.0
var _reload_t := 0.0
var _punch_t := 0.0
var _combo := 0
var _dodge_t := 0.0
var _rag_t := 0.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_t := 0.0
var _vault_len := 0.4
var _enter_t := 0.0
var _enter_target: VehicleController = null
var _enter_seat := 0
var _enter_mode := ""         # "", "pick", "smash", "jack"
var ladder := {}
var cover_normal := Vector3.ZERO
var surrendering := false
var carrying := ""
var last_combat := 0.0
var noise := 0.0              # how loud the player is (stealth)
var _step_acc := 0.0
var _bail_cd := 0.0
var input_locked := false
var appearance := {}
var _air_t := 0.0
var _last_ground_y := 0.0

func _ready() -> void:
	name = "Player"
	collision_layer = CityPhysics.L_CHAR
	collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.78
	cs.shape = cap
	cs.position.y = 0.89
	cs.name = "Shape"
	add_child(cs)
	model = CharacterModel.new()
	add_child(model)
	if appearance.is_empty():
		appearance = CharacterModel.random_appearance(Game.rng, "")
		appearance.top = 1
		appearance.top_col = 0
		appearance.hat = 0
	model.setup(appearance)
	cam = CameraController.new()
	get_parent().add_child.call_deferred(cam)
	cam.target = self
	cam.yaw = rotation.y + PI
	Game.player = self

func set_appearance(app: Dictionary) -> void:
	appearance = app.duplicate()
	if model:
		model.queue_free()
	model = CharacterModel.new()
	add_child(model)
	model.setup(appearance)
	model.set_held(_held_kind())

# ================================================================ input
func _unhandled_input(event: InputEvent) -> void:
	if dead or input_locked or Game.paused_by_ui:
		return
	if event.is_action_pressed("interact"):
		if vehicle:
			exit_vehicle()
		elif state == "ladder":
			_leave_ladder()
		else:
			InteractionManager.interact(self)
	elif event.is_action_pressed("passenger") and vehicle == null:
		var v = VehicleManager.nearest_vehicle(global_position, 5.0, func(x): return x.data.seats > 1 and not x.display)
		if v:
			_begin_enter(v, 1)
	elif vehicle:
		_vehicle_input(event)
	else:
		if event.is_action_pressed("next_weapon"):
			cycle_weapon(1)
		elif event.is_action_pressed("prev_weapon"):
			cycle_weapon(-1)
		elif event.is_action_pressed("reload"):
			reload()
		elif event.is_action_pressed("crouch"):
			crouching = not crouching
		elif event.is_action_pressed("cover"):
			toggle_cover()
		elif event.is_action_pressed("surrender"):
			surrendering = not surrendering
			if surrendering:
				PoliceManager.player_surrendered()
		elif event.is_action_pressed("dodge") and is_on_floor() and _dodge_t <= 0.0 and stamina > 15:
			_dodge_t = 0.45
			stamina -= 15

func _vehicle_input(event: InputEvent) -> void:
	if seat != 0:
		if event.is_action_pressed("radio_next"):
			AudioManager.change_station(1)
		return
	if event.is_action_pressed("headlights"):
		if vehicle.is_police or vehicle.data.siren:
			vehicle.siren_on = not vehicle.siren_on
			vehicle.lights_on = vehicle.siren_on or vehicle.lights_on
		else:
			vehicle.lights_on = not vehicle.lights_on
	elif event.is_action_pressed("indicator_left"):
		vehicle.indicator = 0 if vehicle.indicator == -1 else -1
	elif event.is_action_pressed("indicator_right"):
		vehicle.indicator = 0 if vehicle.indicator == 1 else 1
	elif event.is_action_pressed("radio_next"):
		AudioManager.change_station(1)
	elif event.is_action_pressed("radio_prev"):
		AudioManager.change_station(-1)
	elif event.is_action_pressed("flip_vehicle"):
		if vehicle.global_basis.y.y < 0.5 and vehicle.speed < 3.0:
			vehicle.flip_upright()
	elif event.is_action_pressed("horn"):
		AudioManager.play_3d("horn_truck" if vehicle.data.mass > 3500 else "horn", vehicle.global_position, 0.8)
		vehicle.horn_on = true
		TrafficManager.horn_at(vehicle)

# ================================================================ main loop
func _physics_process(delta: float) -> void:
	if dead:
		_follow_ragdoll()
		return
	last_combat += delta
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_bail_cd = maxf(0.0, _bail_cd - delta)
	if health < max_health * 0.5 and last_combat > 8.0:
		health = minf(max_health * 0.5, health + delta * 2.0)
	if vehicle:
		_drive(delta)
		return
	match state:
		"ragdoll":
			_rag_t -= delta
			_follow_ragdoll()
			if _rag_t <= 0.0:
				_get_up()
			return
		"vault", "climb":
			_vault_t += delta / _vault_len
			var t := clampf(_vault_t, 0.0, 1.0)
			var arc := sin(t * PI) * (0.5 if state == "vault" else 0.2)
			var mid := _vault_from.lerp(_vault_to, t)
			if state == "climb":
				mid = Vector3(lerpf(_vault_from.x, _vault_to.x, maxf(0, t * 2 - 1)), lerpf(_vault_from.y, _vault_to.y, minf(1, t * 1.6)), lerpf(_vault_from.z, _vault_to.z, maxf(0, t * 2 - 1)))
			global_position = mid + Vector3.UP * arc
			model.anim.climb = state == "climb"
			model.animate(delta)
			if t >= 1.0:
				state = "normal"
				model.anim.climb = false
				velocity = Vector3.ZERO
			return
		"ladder":
			_ladder_move(delta)
			return
		"enter_vehicle":
			_enter_t -= delta
			model.animate(delta)
			if _enter_target == null or not is_instance_valid(_enter_target):
				state = "normal"
				return
			if _enter_t <= 0.0:
				_finish_enter()
			return
		"busted", "cutscene":
			velocity = Vector3.ZERO
			model.anim.speed = 0.0
			model.animate(delta)
			return
	_move(delta)
	_combat(delta)
	model.animate(delta)

func _move(delta: float) -> void:
	var city: CityLayout = Game.city
	var in_water := false
	if city:
		var p2 := Vector2(global_position.x, global_position.z)
		in_water = city.in_river(p2) and global_position.y < city.water_level() - 0.9
	if in_water and state != "swim":
		state = "swim"
		AudioManager.play_3d("splash", global_position, 0.6)
	elif not in_water and state == "swim":
		state = "normal"
	var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_locked or Game.paused_by_ui:
		raw = Vector2.ZERO
	var fwd := cam.forward_flat() if cam else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	var dir := (right * raw.x - fwd * raw.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sprint := Input.is_action_pressed("sprint") and stamina > 1.0 and not crouching and not aiming
	var spd := RUN
	if raw.length() < 0.5:
		spd = WALK
	if crouching:
		spd = CROUCH
	if sprint and raw.length() > 0.3:
		spd = SPRINT * (1.0 + SkillManager.level("stamina") * 0.02)
		stamina = maxf(0.0, stamina - delta * (14.0 - SkillManager.level("stamina")))
		SkillManager.add_xp("stamina", delta * 0.6)
	else:
		stamina = minf(100.0, stamina + delta * 12.0)
	if aiming:
		spd = minf(spd, WALK)
	if carrying != "":
		spd = minf(spd, RUN * 0.8)
	if surrendering:
		spd = 0.0
	if state == "cover":
		spd = CROUCH
		dir = dir - cover_normal * dir.dot(cover_normal)
		if dir.dot(-cover_normal) > 0.2:
			dir = Vector3.ZERO
	if state == "swim":
		spd = SWIM * (1.4 if sprint else 1.0)
		stamina = maxf(0.0, stamina - delta * 3.0)
		var surface := city.water_level() - 1.25
		velocity.y = lerpf(velocity.y, (surface - global_position.y) * 4.0, delta * 5.0)
		if stamina <= 0.0:
			take_damage(delta * 6.0, null, Vector3.ZERO, "drown")
	var target_v := dir * spd
	var accel := 14.0 if is_on_floor() else 3.0
	if _dodge_t > 0.0:
		_dodge_t -= delta
		target_v = (dir if dir.length() > 0.1 else -global_basis.z * -1.0) * 9.0
		model.anim.dodge = _dodge_t
	velocity.x = move_toward(velocity.x, target_v.x, accel * delta * maxf(spd, 4.0))
	velocity.z = move_toward(velocity.z, target_v.z, accel * delta * maxf(spd, 4.0))
	if state != "swim":
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
			_air_t += delta
		else:
			if _air_t > 0.6:
				var fall := _last_ground_y - global_position.y
				if fall > 5.0:
					take_damage((fall - 5.0) * 9.0, null, Vector3.ZERO, "fall")
				if fall > 8.0:
					ragdoll(Vector3(0, -2, 0), 2.0)
			_air_t = 0.0
			_last_ground_y = global_position.y
		if Input.is_action_just_pressed("jump") and not input_locked and not Game.paused_by_ui and not surrendering:
			if not _try_vault(dir if dir.length() > 0.1 else -cam.forward_flat() * -1.0) and is_on_floor():
				velocity.y = JUMP
				crouching = false
	# facing
	var face_dir := Vector3.ZERO
	if aiming or state == "cover" and aiming:
		face_dir = fwd
	elif Vector2(velocity.x, velocity.z).length() > 0.5:
		face_dir = Vector3(velocity.x, 0, velocity.z).normalized()
	if face_dir != Vector3.ZERO:
		var yaw := atan2(face_dir.x, face_dir.z)
		rotation.y = lerp_angle(rotation.y, yaw, delta * (20.0 if aiming else 11.0))
	move_and_slide()
	# push into vehicles collisions handled by physics; footsteps
	var hs := Vector2(velocity.x, velocity.z).length()
	noise = hs / SPRINT * (0.3 if crouching else 1.0)
	if is_on_floor() and hs > 1.0:
		_step_acc += hs * delta
		if _step_acc > 1.6:
			_step_acc = 0.0
			AudioManager.footstep(global_position, 0.12 if crouching else 0.28)
	model.anim.speed = hs
	model.anim.ground = is_on_floor() or state == "swim"
	model.anim.crouch = crouching or state == "cover"
	model.anim.swim = state == "swim"
	model.anim.hands_up = surrendering
	model.anim.carry = carrying != ""
	model.anim.umbrella_ok = weapon_id == "" and not aiming and carrying == ""
	# fell through world safety
	if global_position.y < -30.0:
		global_position = Game.START_POS + Vector3.UP
		velocity = Vector3.ZERO

func _try_vault(dir: Vector3) -> bool:
	if dir.length() < 0.1:
		return false
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var space := get_world_3d().direct_space_state
	var base := global_position
	var q := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 0.5, base + Vector3.UP * 0.5 + dir * 1.1, CityPhysics.L_WORLD | CityPhysics.L_VEHICLE)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	# find top of the obstacle
	for h in [1.0, 1.5, 2.0, 2.5]:
		var hq := PhysicsRayQueryParameters3D.create(base + Vector3.UP * h, base + Vector3.UP * h + dir * 1.1, CityPhysics.L_WORLD | CityPhysics.L_VEHICLE)
		hq.exclude = [get_rid()]
		if space.intersect_ray(hq).is_empty():
			var top_from: Vector3 = hit.position + dir * 0.45 + Vector3.UP * (h + 0.5)
			var dq := PhysicsRayQueryParameters3D.create(top_from, top_from + Vector3.DOWN * (h + 1.0), CityPhysics.L_WORLD | CityPhysics.L_VEHICLE)
			var top := space.intersect_ray(dq)
			if top.is_empty():
				return false
			var top_y: float = top.position.y
			var rel := top_y - base.y
			if rel < 0.35:
				return false
			# thin obstacle -> vault over; thick/tall -> climb on top
			var far_from: Vector3 = hit.position + dir * 1.3 + Vector3.UP * (rel + 0.3)
			var fq := PhysicsRayQueryParameters3D.create(far_from, far_from + Vector3.DOWN * (rel + 1.5), CityPhysics.L_WORLD | CityPhysics.L_VEHICLE)
			var far := space.intersect_ray(fq)
			_vault_from = base
			if rel < 1.3 and not far.is_empty() and far.position.y < top_y - 0.4:
				state = "vault"
				_vault_to = Vector3(far.position.x, far.position.y, far.position.z)
				_vault_len = 0.45
			else:
				state = "climb"
				_vault_to = Vector3(top.position.x, top_y + 0.02, top.position.z)
				_vault_len = 0.35 + rel * 0.3
				stamina -= 10
			_vault_t = 0.0
			velocity = Vector3.ZERO
			return true
	return false

# ================================================================ ladders
func start_ladder(l: Dictionary) -> void:
	ladder = l
	state = "ladder"
	global_position = Vector3(l.bottom.x, maxf(global_position.y, l.bottom.y), l.bottom.z)
	velocity = Vector3.ZERO

func _ladder_move(delta: float) -> void:
	var v := Input.get_axis("move_back", "move_forward")
	global_position.y += v * 2.2 * delta
	model.anim.climb = true
	model.anim.speed = absf(v) * 2.0
	model.animate(delta)
	if global_position.y >= ladder.top.y - 0.1:
		global_position = ladder.top + (ladder.get("exit_dir", Vector3.ZERO) as Vector3)
		_leave_ladder()
	elif global_position.y < ladder.bottom.y - 0.05:
		_leave_ladder()

func _leave_ladder() -> void:
	state = "normal"
	model.anim.climb = false

# ================================================================ combat
func _held_kind() -> String:
	if carrying != "":
		return "package"
	if weapon_id == "":
		return ""
	var it: ItemData = InventoryManager.item(weapon_id)
	return it.weapon_kind if it else ""

func cycle_weapon(dir: int) -> void:
	var list: Array = [""] + InventoryManager.weapons()
	var i := list.find(weapon_id)
	weapon_id = list[posmod(i + dir, list.size())]
	model.set_held(_held_kind())
	var nm := "Fists" if weapon_id == "" else InventoryManager.item(weapon_id).display_name
	Game.toast(nm, "weapon")

func equip(id: String) -> void:
	weapon_id = id
	model.set_held(_held_kind())

func reload() -> void:
	if weapon_id == "":
		return
	var it: ItemData = InventoryManager.item(weapon_id)
	if not Combat.is_firearm(it.weapon_kind):
		return
	var have := InventoryManager.count(it.ammo_id)
	var cur: int = mag.get(weapon_id, 0)
	var need := it.mag_size - cur
	if need <= 0 or have <= 0:
		return
	var take := mini(need, have)
	InventoryManager.remove_item(it.ammo_id, take)
	mag[weapon_id] = cur + take
	_reload_t = 1.2
	AudioManager.play_3d("gun_empty", global_position, 0.5, 0.7)

func _combat(delta: float) -> void:
	_reload_t = maxf(0.0, _reload_t - delta)
	_punch_t = maxf(0.0, _punch_t - delta)
	model.anim.punch = _punch_t
	var can_act := not input_locked and not Game.paused_by_ui and not surrendering and state in ["normal", "cover", "swim"] and not UIManager.phone_open
	aiming = can_act and Input.is_action_pressed("aim") and state != "swim"
	model.anim.aim = aiming and weapon_id != ""
	model.anim.block = can_act and Input.is_action_pressed("block") and weapon_id == ""
	if cam:
		cam.mode = "aim" if aiming else ("cover" if state == "cover" else "foot")
		model.anim.aim_pitch = cam.pitch
	if not can_act or _reload_t > 0.0:
		return
	var it: ItemData = InventoryManager.item(weapon_id) if weapon_id != "" else null
	var kind := it.weapon_kind if it else "fists"
	if Combat.is_firearm(kind):
		var auto := kind == "smg"
		var pressed := Input.is_action_pressed("attack") if auto else Input.is_action_just_pressed("attack")
		if pressed and _fire_cd <= 0.0 and aiming:
			_fire(it)
	elif Input.is_action_just_pressed("attack") and _punch_t <= 0.0:
		var dmg := (it.damage if it else Combat.FISTS.damage) * (1.0 + SkillManager.level("strength") * 0.06)
		var reach := it.range_m if it else 1.6
		_combo = (_combo + 1) % 3
		if _combo == 2:
			dmg *= 1.5
		_punch_t = 0.35
		var fwd := global_basis.z
		var hits := Combat.melee(self, global_position + Vector3.UP * 1.1, fwd, dmg, reach)
		if hits > 0:
			SkillManager.add_xp("strength", 2.0)
			last_combat = 0.0
		InteractionManager.melee_at(global_position + fwd * 1.2 + Vector3.UP, self)

func _fire(it: ItemData) -> void:
	var rounds: int = mag.get(weapon_id, 0)
	if rounds <= 0:
		AudioManager.play_3d("gun_empty", global_position, 0.6)
		_fire_cd = 0.3
		reload()
		return
	mag[weapon_id] = rounds - 1
	_fire_cd = 1.0 / maxf(0.5, it.fire_rate)
	var ray := cam.aim_ray(it.range_m)
	var muzzle := global_position + Vector3.UP * 1.4 + global_basis.z * 0.6
	# aim target: where the camera ray hits, then shoot from the muzzle
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(ray[0], ray[1], CityPhysics.L_WORLD | CityPhysics.L_VEHICLE | CityPhysics.L_CHAR)
	q.exclude = [get_rid()]
	var h := space.intersect_ray(q)
	var target: Vector3 = h.position if not h.is_empty() else ray[1]
	var spread := it.spread * (1.0 - SkillManager.level("shooting") * 0.07) * (0.6 if crouching else 1.0)
	var pellets := 7 if it.weapon_kind == "shotgun" else 1
	Combat.shoot(self, muzzle, muzzle + (target - muzzle).normalized() * it.range_m, it.damage, spread, pellets)
	Combat.flash(self, muzzle)
	AudioManager.play_3d("gun_" + it.weapon_kind, muzzle, 1.0)
	cam.pitch = clampf(cam.pitch + it.recoil * 0.02, -1.35, 0.9)
	cam.add_shake(it.recoil * 0.05)
	SkillManager.add_xp("shooting", 0.5)
	last_combat = 0.0
	CrimeManager.report("gunfire", global_position, self)
	InteractionManager.shot_fired(self, target)

func toggle_cover() -> void:
	if state == "cover":
		state = "normal"
		return
	var space := get_world_3d().direct_space_state
	var best := {}
	for i in 8:
		var d := Vector3(sin(i * TAU / 8), 0, cos(i * TAU / 8))
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.7, global_position + Vector3.UP * 0.7 + d * 1.6, CityPhysics.L_WORLD | CityPhysics.L_VEHICLE)
		q.exclude = [get_rid()]
		var h := space.intersect_ray(q)
		if not h.is_empty() and (best.is_empty() or global_position.distance_to(h.position) < global_position.distance_to(best.position)):
			best = h
	if best.is_empty():
		return
	cover_normal = Vector3(best.normal.x, 0, best.normal.z).normalized()
	global_position = Vector3(best.position.x, global_position.y, best.position.z) + cover_normal * 0.4
	rotation.y = atan2(-cover_normal.x, -cover_normal.z) + PI
	state = "cover"

# ================================================================ damage
func take_damage(dmg: float, source = null, impulse: Vector3 = Vector3.ZERO, kind: String = "") -> void:
	if dead or Game.paused_by_ui and kind != "drown":
		return
	if model.anim.block and kind == "melee":
		dmg *= 0.25
	if state == "cover" and kind == "bullet":
		dmg *= 0.4
	if vehicle and kind == "bullet":
		dmg *= 0.5
	if armour > 0.0 and kind in ["bullet", "melee"]:
		var absorbed := minf(armour, dmg * 0.7)
		armour -= absorbed
		dmg -= absorbed
	health -= dmg
	last_combat = 0.0
	if cam:
		cam.add_shake(clampf(dmg * 0.02, 0.05, 0.4))
	health_changed.emit(health, armour)
	if source and source != self and source is Node and source.has_method("on_hit_player"):
		source.on_hit_player()
	if health <= 0.0:
		die(impulse)
	elif impulse.length() > 7.0 and vehicle == null:
		ragdoll(impulse, 2.2)

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	health_changed.emit(health, armour)

func ragdoll(impulse: Vector3, secs: float) -> void:
	if vehicle or state == "ragdoll":
		return
	state = "ragdoll"
	_rag_t = secs
	$Shape.disabled = true
	model.start_ragdoll(impulse)
	velocity = Vector3.ZERO

func _follow_ragdoll() -> void:
	if model.ragdolled:
		var c := model.ragdoll_center()
		global_position = Vector3(c.x, c.y - 0.6, c.z)
		model.global_position = global_position  # rag bodies are top-level

func _get_up() -> void:
	var c := global_position
	model.end_ragdoll()
	$Shape.disabled = false
	state = "normal"
	global_position = c + Vector3.UP * 0.4
	# make sure we're not inside geometry
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 3.0, global_position + Vector3.DOWN * 3.0, CityPhysics.L_WORLD)
	var h := space.intersect_ray(q)
	if not h.is_empty():
		global_position.y = h.position.y + 0.05

func die(impulse: Vector3 = Vector3.ZERO) -> void:
	if dead:
		return
	if vehicle:
		exit_vehicle(true)
	dead = true
	health = 0.0
	surrendering = false
	$Shape.disabled = true
	model.start_ragdoll(impulse + Vector3.UP)
	StatsManager.inc("deaths")
	died.emit()
	Game.player_died.emit()

func revive(pos: Vector3, yaw: float = 0.0) -> void:
	dead = false
	model.end_ragdoll()
	$Shape.disabled = false
	state = "normal"
	health = max_health
	stamina = 100.0
	surrendering = false
	carrying = ""
	model.set_held(_held_kind())
	teleport(pos, yaw)
	Game.player_respawned.emit()

func teleport(pos: Vector3, yaw: float = 0.0) -> void:
	if vehicle:
		vehicle.global_position = pos + Vector3.UP * 0.5
		vehicle.rotation = Vector3(0, yaw, 0)
		vehicle.linear_velocity = Vector3.ZERO
	else:
		global_position = pos
		rotation.y = yaw
		velocity = Vector3.ZERO
	if cam:
		cam.yaw = yaw + PI
		cam._pos = Vector3.ZERO
	WorldStreamingManager.update_streaming(true)

# ================================================================ vehicles
## Called by InteractionManager when F is pressed next to a vehicle.
func try_enter(v: VehicleController) -> void:
	if v.display:
		Game.toast("Display model — buy it at the counter.", "info")
		return
	_begin_enter(v, 0)

func _begin_enter(v: VehicleController, want_seat: int) -> void:
	if state != "normal" or v.driver != null and want_seat == 0:
		return
	_enter_target = v
	_enter_seat = want_seat
	_enter_mode = ""
	var t := 0.6
	if want_seat == 0:
		if v.npc_driver != null or (v.ai != null and v.ai.has_driver()):
			_enter_mode = "jack"
			t = 1.4
		elif v.locked and not v.owned and not MissionManager.is_mission_vehicle(v):
			if InventoryManager.count("lockpick") > 0 or SkillManager.level("lockpicking") >= 3:
				_enter_mode = "pick"
				t = maxf(1.2, 4.0 - SkillManager.level("lockpicking") * 0.3)
				AudioManager.play_3d("lockpick", v.global_position, 0.6)
				Game.toast("Picking the lock...", "info")
			else:
				_enter_mode = "smash"
				t = 1.0
	elif v.npc_driver == null and v.ai == null and v.locked and not v.owned and not MissionManager.is_mission_vehicle(v):
		Game.toast("It's locked.", "info")
		_enter_target = null
		return
	state = "enter_vehicle"
	_enter_t = t
	var dp := v.door_world_pos("r" if want_seat in [0, 2] else "l")
	global_position = Vector3(dp.x, global_position.y, dp.z)
	look_at(Vector3(v.global_position.x, global_position.y, v.global_position.z), Vector3.UP, true)
	v.open_door("r" if want_seat in [0, 2] else "l", true)
	velocity = Vector3.ZERO

func _finish_enter() -> void:
	var v := _enter_target
	_enter_target = null
	state = "normal"
	match _enter_mode:
		"jack":
			if v.ai and v.ai.has_method("eject_driver"):
				v.ai.eject_driver(self)
			v.set_npc_driver(false)
			CrimeManager.report("carjack", v.global_position, self, v)
			v.stolen = true
		"pick":
			v.locked = false
			v.stolen = true
			SkillManager.add_xp("lockpicking", 8.0)
			CrimeManager.report("vehicle_theft", v.global_position, self, v, 0.4)
		"smash":
			v.locked = false
			v.stolen = true
			v.alarm = true
			AudioManager.play_3d("crash", v.global_position, 0.4, 1.8)
			CrimeManager.report("vehicle_theft", v.global_position, self, v, 1.0)
		_:
			if not v.owned and not MissionManager.is_mission_vehicle(v) and _enter_seat == 0 and not v.stolen:
				v.stolen = true
				CrimeManager.report("vehicle_theft", v.global_position, self, v, 0.6)
	enter_vehicle(v, _enter_seat)

func enter_vehicle(v: VehicleController, s: int = 0) -> void:
	vehicle = v
	seat = s
	velocity = Vector3.ZERO
	$Shape.disabled = true
	model.visible = true
	model.anim.sit = true
	model.anim.speed = 0
	model.set_held("")
	remove_child(model)
	v.add_child(model)
	model.position = v.seat_position(s) + Vector3(0, -0.45, -0.1)
	model.rotation = Vector3.ZERO
	if v.data.body in ["motorbike", "scooter"]:
		model.anim.sit = true
	if s == 0:
		v.driver = self
		v.engine_on = true
		if v.ai:
			v.ai.release()
	else:
		v.passengers.append(self)
	v.open_door("r", false)
	v.open_door("l", false)
	v.sleeping = false
	surrendering = false
	if cam:
		cam.target = v
		cam.mode = "vehicle"
	AudioManager.play_3d("door", v.global_position, 0.6)
	VehicleOwnershipManager.on_player_entered(v)
	Game.player_entered_vehicle.emit(v)

func exit_vehicle(force: bool = false) -> void:
	var v := vehicle
	if v == null:
		return
	var bail := v.speed > 8.0
	if v.speed > 3.0 and not force and not bail:
		return
	vehicle = null
	if seat == 0:
		v.driver = null
		v.set_driver_inputs(0, 0, 0, v.speed < 1.0)
		v.handbrake = true
	else:
		v.passengers.erase(self)
	v.remove_child(model)
	add_child(model)
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	model.anim.sit = false
	model.set_held(_held_kind())
	var side := "r" if seat in [0, 2] else "l"
	var p := v.door_world_pos(side)
	# make sure exit point is clear; otherwise use the other side or the roof
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.3
	q.shape = sph
	q.transform = Transform3D(Basis(), p + Vector3.UP * 0.9)
	q.collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE
	if not space.intersect_shape(q, 1).is_empty():
		p = v.door_world_pos("l" if side == "r" else "r")
		q.transform = Transform3D(Basis(), p + Vector3.UP * 0.9)
		if not space.intersect_shape(q, 1).is_empty():
			p = v.global_position + Vector3.UP * (v.data.height + 0.2)
	global_position = p
	rotation.y = v.global_rotation.y
	$Shape.disabled = false
	seat = -1
	if cam:
		cam.target = self
		cam.mode = "foot"
	AudioManager.play_3d("door", v.global_position, 0.6)
	Game.player_exited_vehicle.emit(v)
	if bail:
		velocity = v.linear_velocity * 0.6
		ragdoll(v.linear_velocity * 0.5 + Vector3.UP * 2.0, 2.5)
		take_damage(clampf(v.speed * 0.8, 5, 40), null, Vector3.ZERO, "fall")

func _drive(delta: float) -> void:
	var v := vehicle
	if not is_instance_valid(v):
		vehicle = null
		$Shape.disabled = false
		return
	global_position = v.global_position
	model.animate(delta)
	if v.in_water and v.global_position.y < Game.city.water_level() - 1.0:
		exit_vehicle(true)
		return
	if v.health <= 0.0 and v.has_meta("burning"):
		exit_vehicle(true)
	if seat != 0:
		return
	var blocked := input_locked or Game.paused_by_ui
	var t := 0.0 if blocked else Input.get_action_strength("accelerate")
	var b := 0.0 if blocked else Input.get_action_strength("brake")
	var s := 0.0 if blocked else Input.get_axis("steer_left", "steer_right")
	var hb := false if blocked else Input.is_action_pressed("handbrake")
	v.set_driver_inputs(t, b, s, hb)
	v.horn_on = Input.is_action_pressed("horn") and not blocked
	if cam:
		cam.look_behind = Input.is_action_pressed("look_behind")
	# driving skill xp
	if v.speed > 15.0:
		SkillManager.add_xp("driving", delta * 0.2)
	# drive-by: aim + attack with a one-handed weapon
	if Input.is_action_pressed("aim") and weapon_id != "" and not blocked:
		var it: ItemData = InventoryManager.item(weapon_id)
		if it and it.weapon_kind in ["pistol", "smg"] and Input.is_action_pressed("attack") and _fire_cd <= 0.0:
			_fire(it)
