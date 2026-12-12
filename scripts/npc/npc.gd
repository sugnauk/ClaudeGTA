class_name NPC
extends CharacterBody3D
## A pedestrian / character. Cheap kinematic walking along pavements when calm,
## full physics movement when fleeing, fighting or chasing. Roles drive behaviour:
## civilians wander and witness crime, police chase and arrest, gang members
## defend turf, shopkeepers can be robbed, guards protect sites.

signal killed(npc)

var role := "civilian"
var faction := ""
var state := "idle"     # idle, wander, flee, cower, fight, chase, call, follow, goto, dead, ragdoll, sit, dance, arrest
var model: CharacterModel
var health := 100.0
var armed := ""          # weapon kind for fights
var target: Node3D = null
var home: Vector3
var home_yaw := 0.0
var site: Node = null
var speed := 1.4
var static_npc := false
var hostile := false
var _edge := -1
var _dir := 1
var _t := 0.0
var _leaving := 0.0   # >0: walking into a building, freed when it reaches 0
var _side := 1.0
var _think := 0.0
var _rag_t := 0.0
var _fire_cd := 0.0
var _call_t := 0.0
var _witnessed := {}
var goto_pos := Vector3.ZERO
var on_arrive: Callable
var mission_tag := ""
var dead_t := 0.0
var _nav_stuck := 0.0
var _last_pos := Vector3.ZERO
var player_hit_count := 0
var name_tag := ""

func setup(r: String, app: Dictionary = {}) -> void:
	role = r
	collision_layer = CityPhysics.L_CHAR
	collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.88
	cs.name = "Shape"
	add_child(cs)
	model = CharacterModel.new()
	add_child(model)
	model.setup(app if not app.is_empty() else CharacterModel.random_appearance(Game.rng, r))
	speed = Game.rng.randf_range(1.1, 1.6)
	model.anim["umbrella_ok"] = r == "civilian" and Game.rng.randf() < 0.6
	_side = 1.0 if Game.rng.randf() < 0.5 else -1.0
	match role:
		"police":
			armed = "pistol" if WantedManager.stars >= 3 else ""
			health = 120.0
			model.set_held("")
		"armed_police":
			armed = "smg"
			health = 160.0
			model.set_held("smg")
		"guard", "prison_guard":
			armed = "bat" if role == "prison_guard" else "pistol"
		"goon", "gang":
			armed = ["", "bat", "knife", "pistol"][Game.rng.randi() % 4]
			health = 110.0
	if armed != "" and role in ["goon", "gang", "guard", "prison_guard"]:
		model.set_held(armed if armed in ["bat", "knife"] else "")

func _ready() -> void:
	home = global_position
	_last_pos = global_position

# ================================================================ damage
func take_damage(dmg: float, source = null, impulse: Vector3 = Vector3.ZERO, kind: String = "") -> void:
	if state == "dead":
		return
	health -= dmg
	if source == Game.player:
		player_hit_count += 1
		CrimeManager.report("murder" if health <= 0 else "assault", global_position, source, self)
		if role in ["police", "armed_police"]:
			WantedManager.add_heat(40.0 if health > 0 else 120.0, global_position, "Assaulting an officer")
	if health <= 0.0:
		_die(impulse)
		return
	if impulse.length() > 6.0 or (kind == "melee" and dmg > 14.0):
		_ragdoll(impulse, 2.0)
	# reactions — morale: badly hurt hired muscle may break and run or give up (non-lethal resolution)
	if source and source is Node3D:
		if role in ["goon", "gang", "guard"] and health < 35.0 and Game.rng.randf() < 0.55:
			if Game.rng.randf() < 0.5:
				flee_from(source)
			else:
				target = null
				state = "cower"
				Game.say(role.capitalize(), ["Alright, alright! I'm done!", "Leave it, mate, I give up!", "Enough! You win!"][Game.rng.randi() % 3], 0.9)
			return
		if role in ["police", "armed_police", "guard", "goon", "gang", "prison_guard"] or (role == "civilian" and Game.rng.randf() < 0.15):
			attack(source)
		else:
			flee_from(source)

func _die(impulse: Vector3) -> void:
	state = "dead"
	health = 0.0
	$Shape.disabled = true
	model.start_ragdoll(impulse + Vector3.UP * 0.5)
	dead_t = 0.0
	if site and site.spawned_npcs.has(self):
		site.spawned_npcs.erase(self)
	killed.emit(self)
	StatsManager.inc("kills")
	# drop cash
	if role not in ["prisoner"] and Game.rng.randf() < 0.6:
		InteractionManager.spawn_pickup("cash", global_position + Vector3.UP * 0.3, Game.rng.randi_range(5, 60) * (3 if role in ["goon", "gang"] else 1))
	if role in ["police", "armed_police"]:
		StatsManager.inc("cops_killed")

func _ragdoll(impulse: Vector3, secs: float) -> void:
	if state == "ragdoll":
		return
	state = "ragdoll"
	_rag_t = secs
	$Shape.disabled = true
	model.start_ragdoll(impulse)

func hit_by_vehicle(v: VehicleController) -> void:
	if state in ["dead", "ragdoll"]:
		return
	var imp := v.linear_velocity * 0.8 + Vector3.UP * 3.0
	var dmg := v.speed * v.speed * 0.25
	take_damage(dmg, v.driver, imp, "vehicle")
	if state != "dead":
		_ragdoll(imp, 2.5)
	AudioManager.play_3d("punch", global_position, 0.8, 0.7)

# ================================================================ behaviours
func flee_from(src: Node3D) -> void:
	if state in ["dead", "ragdoll"] or static_npc and role in ["shopkeeper", "teller", "barkeep"]:
		if static_npc and state not in ["dead", "ragdoll"]:
			state = "cower"
		return
	target = src
	state = "flee"
	speed = Game.rng.randf_range(4.5, 6.0)

func attack(t: Node3D) -> void:
	if state in ["dead", "ragdoll"]:
		return
	target = t
	state = "fight"
	speed = 4.8
	if armed in ["bat", "knife"]:
		model.set_held(armed)

func chase(t: Node3D) -> void:
	target = t
	state = "chase"
	speed = 5.2

func witness(crime: String, pos: Vector3, perp: Node3D) -> void:
	if state in ["dead", "ragdoll", "call"] or role in ["goon", "gang", "prisoner", "fence"]:
		return
	if role in ["police", "armed_police"]:
		return
	if _witnessed.has(crime):
		return
	_witnessed[crime] = true
	if Game.rng.randf() < 0.65 and role == "civilian":
		state = "call"
		_call_t = Game.rng.randf_range(4.0, 7.0)
		model.set_held("phone")
		target = perp
	else:
		flee_from(perp)

func go_to(p: Vector3, cb: Callable = Callable(), run: bool = false) -> void:
	goto_pos = p
	on_arrive = cb
	state = "goto"
	speed = 4.5 if run else 1.5

func set_wander(edge: int, t: float) -> void:
	_edge = edge
	_t = t
	_dir = 1 if Game.rng.randf() < 0.5 else -1
	state = "wander"

func _physics_process(delta: float) -> void:
	if _leaving > 0.0:
		_leaving -= delta
		if _leaving <= 0.0 and state == "goto":
			queue_free()
			return
	if state == "dead":
		dead_t += delta
		return
	if state == "ragdoll":
		_rag_t -= delta
		var c := model.ragdoll_center()
		global_position = Vector3(c.x, maxf(0.0, c.y - 0.6), c.z)
		if _rag_t <= 0.0:
			model.end_ragdoll()
			$Shape.disabled = false
			global_position.y = maxf(global_position.y, 0.0)
			state = "flee" if role == "civilian" else ("fight" if target else "idle")
		return
	_fire_cd = maxf(0.0, _fire_cd - delta)
	var dist_to_player := Game.flat_dist(global_position, Game.player_pos())
	# LOD: far NPCs update less
	_think -= delta
	match state:
		"idle", "sit", "dance":
			model.anim.speed = 0.0
			model.anim.dance = state == "dance"
			if role in ["shopkeeper", "teller", "barkeep"] and Game.player and _is_threatened():
				state = "cower"
		"cower":
			model.anim.hands_up = true
			model.anim.speed = 0.0
			_face(Game.player_pos(), delta)
			if not _is_threatened() and _think <= 0.0:
				_think = 3.0
				if Game.rng.randf() < 0.3:
					model.anim.hands_up = false
					state = "idle"
					if role in ["shopkeeper", "teller", "barkeep"]:
						CrimeManager.report("robbery", global_position, Game.player, self, 0.5)
		"wander":
			_wander(delta)
		"flee":
			if target and is_instance_valid(target):
				var away := global_position - target.global_position
				away.y = 0
				_move_dir(away.normalized(), delta)
				if away.length() > 45.0:
					state = "wander" if _edge >= 0 else "idle"
					speed = 1.4
			else:
				state = "idle"
		"call":
			model.anim.speed = 0.0
			_call_t -= delta
			if target and is_instance_valid(target):
				_face(target.global_position, delta)
			if _call_t <= 0.0:
				model.set_held("")
				if target == Game.player or (target and target == Game.player_vehicle()):
					CrimeManager.witness_called(global_position)
				state = "flee"
				speed = 4.0
		"fight":
			_fight(delta)
		"chase":
			_chase(delta)
		"goto":
			var to := goto_pos - global_position
			to.y = 0
			if to.length() < 0.8:
				state = "idle"
				model.anim.speed = 0.0
				if on_arrive.is_valid():
					on_arrive.call()
			else:
				_move_dir(to.normalized(), delta)
		"follow":
			if target and is_instance_valid(target):
				var tf := target.global_position - global_position
				tf.y = 0
				if tf.length() > 2.2:
					speed = 5.0 if tf.length() > 6 else 2.0
					_move_dir(tf.normalized(), delta)
				else:
					model.anim.speed = 0.0
					velocity = Vector3.ZERO
	if dist_to_player < 60.0:
		model.animate(delta)

func _is_threatened() -> bool:
	var p = Game.player
	if p == null or not is_instance_valid(p) or p.vehicle:
		return false
	return p.aiming and p.weapon_id != "" and Game.flat_dist(p.global_position, global_position) < 9.0 and (global_position - p.global_position).normalized().dot(p.cam.forward_flat() if p.cam else p.global_basis.z) > 0.8

func _face(p: Vector3, delta: float) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), delta * 8.0)

func _move_dir(dir: Vector3, delta: float, use_physics: bool = true) -> void:
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if use_physics:
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		else:
			velocity.y = -0.5
		move_and_slide()
		# stuck detection -> sidestep
		_nav_stuck += delta
		if _nav_stuck > 0.6:
			if global_position.distance_to(_last_pos) < 0.3 * speed * 0.6:
				velocity = dir.rotated(Vector3.UP, 1.3 * _side) * speed
				move_and_slide()
			_last_pos = global_position
			_nav_stuck = 0.0
	else:
		global_position += Vector3(velocity.x, 0, velocity.z) * delta
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), delta * 10.0)
	model.anim.speed = speed
	if global_position.y < -20:
		global_position = home

func _wander(delta: float) -> void:
	var city: CityLayout = Game.city
	if _edge < 0 or city == null:
		state = "idle"
		return
	var e: Dictionary = city.edges[_edge]
	var a: Vector2 = city.nodes[e.a]
	var b: Vector2 = city.nodes[e.b]
	var L: float = e.len
	_t += _dir * speed * delta / maxf(L, 1.0)
	if _t > 1.0 or _t < 0.0:
		# street life at the corner: cross the road, or pop into a shop/home
		if role == "civilian" and not static_npc and e.kind != "bridge":
			var d2 := (b - a).normalized() * _dir
			var side := Vector2(d2.y, -d2.x)
			var here := (b if _t > 1.0 else a) - d2 * 6.0
			var off2: float = e.w * 0.5 + CityLayout.PAVE * 0.5
			var roll := Game.rng.randf()
			if roll < 0.12:
				_t = clampf(_t, 0.0, 1.0) - 6.0 / maxf(L, 1.0) * _dir
				var far := here - side * off2
				go_to(Vector3(far.x, 0.12, far.y), func():
					_dir = -_dir
					state = "wander")
				speed = 1.8
				return
			elif roll < 0.17 and TimeManager.hour() >= 7 and TimeManager.hour() < 22 and Game.flat_dist(global_position, Game.player_pos()) > 12.0:
				var door: Vector2 = a.lerp(b, clampf(_t, 0.0, 1.0)) - d2 * 8.0 + side * (e.w * 0.5 + CityLayout.PAVE + 2.0)
				go_to(Vector3(door.x, 0.12, door.y))
				_leaving = 5.0
				return
		var node: int = e.b if _t > 1.0 else e.a
		var opts: Array = city.node_edges[node]
		var nxt: int = opts[Game.rng.randi() % opts.size()]
		if opts.size() > 1 and nxt == _edge:
			nxt = opts[(opts.find(nxt) + 1) % opts.size()]
		_edge = nxt
		var ne: Dictionary = city.edges[_edge]
		if ne.a == node:
			_dir = 1
			_t = 0.0
		else:
			_dir = -1
			_t = 1.0
		return
	var dir2 := (b - a).normalized() * _dir
	var perp := Vector2(dir2.y, -dir2.x)  # left side of travel (UK: keep left)
	var off: float = e.w * 0.5 + CityLayout.PAVE * 0.5
	var p := a.lerp(b, _t) + perp * off
	var target_pos := Vector3(p.x, 0.12, p.y)
	var mv := target_pos - global_position
	mv.y = 0
	global_position = Vector3(global_position.x, 0.12, global_position.z) + mv.limit_length(speed * delta * 1.5)
	if dir2.length() > 0:
		rotation.y = lerp_angle(rotation.y, atan2(dir2.x, dir2.y), delta * 6.0)
	model.anim.speed = speed

func _fight(delta: float) -> void:
	if target == null or not is_instance_valid(target) or (target == Game.player and Game.player.dead):
		state = "idle" if static_npc else "wander"
		return
	var tp := target.global_position
	if target == Game.player and Game.player.vehicle:
		tp = Game.player.vehicle.global_position
	var to := tp - global_position
	to.y = 0
	var d := to.length()
	if Combat.is_firearm(armed):
		model.anim.aim = true
		model.set_held(armed)
		if d > 18.0:
			_move_dir(to.normalized(), delta)
		else:
			model.anim.speed = 0.0
			_face(tp, delta)
			if _fire_cd <= 0.0 and _los(tp):
				_fire_cd = 0.9 if armed == "pistol" else 0.18
				var muzzle := global_position + Vector3.UP * 1.4 + global_basis.z * 0.5
				var inacc := 0.12 if role == "armed_police" else 0.2
				Combat.shoot(self, muzzle, tp + Vector3.UP * 1.0 + (tp - muzzle).normalized() * 3.0, 9.0 if armed == "pistol" else 6.0, inacc)
				Combat.flash(self, muzzle)
				AudioManager.play_3d("gun_" + armed, muzzle, 0.9)
	else:
		if d > 1.3:
			_move_dir(to.normalized(), delta)
		else:
			model.anim.speed = 0.0
			_face(tp, delta)
			if _fire_cd <= 0.0:
				_fire_cd = 1.0
				model.anim.punch = 0.35
				var dmg := 14.0 if armed in ["bat", "knife"] else 7.0
				Combat.melee(self, global_position + Vector3.UP * 1.1, global_basis.z, dmg, 1.5)
		model.anim.punch = maxf(0.0, model.anim.punch - delta)
	if d > 90.0:
		state = "idle"

func _chase(delta: float) -> void:
	# police on foot: run at the player and arrest when close
	if target == null or not is_instance_valid(target):
		state = "idle"
		return
	var tp := target.global_position
	var to := tp - global_position
	to.y = 0
	var d := to.length()
	if WantedManager.stars == 0:
		state = "wander" if _edge >= 0 else "idle"
		model.anim.aim = false
		return
	if armed != "" and WantedManager.stars >= 3 and d < 25.0 and not (Game.player and Game.player.surrendering):
		_fight(delta)
		return
	if d > 1.4:
		_move_dir(to.normalized(), delta)
	else:
		model.anim.speed = 0.0
		_face(tp, delta)
		PoliceManager.officer_in_arrest_range(self)

func _los(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.5, p + Vector3.UP * 1.2, CityPhysics.L_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func can_see(p: Vector3, max_d: float = 40.0) -> bool:
	var d := global_position.distance_to(p)
	if d > max_d:
		return false
	var fwd := global_basis.z
	var to := (p - global_position).normalized()
	if d > 6.0 and fwd.dot(to) < -0.2:
		return false
	return _los(p)

func on_hit_player() -> void:
	pass
