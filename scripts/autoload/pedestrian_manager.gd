extends Node
## Pedestrian simulation: spawns ambient walkers on pavements around the player
## (density by district, time of day and weather), keeps static site NPCs
## (shopkeepers, contacts...), resolves vehicle-vs-pedestrian hits by distance,
## and provides spatial queries for witnesses and combat.

const SPAWN_MIN := 35.0
const SPAWN_MAX := 110.0
const DESPAWN := 150.0

var city: CityLayout
var ambient: Array = []
var statics: Array = []
var extra: Array = []      # mission / police / gang NPCs managed elsewhere but queryable
var rng := RandomNumberGenerator.new()
var _spawn_t := 0.0
var _hit_t := 0.0
var enabled := true

func setup(c: CityLayout) -> void:
	city = c
	rng.randomize()

func target_count() -> int:
	if city == null:
		return 0
	var d := city.district_at(Game.player_pos())
	var base := {"central": 34, "south": 26, "east": 26, "west": 22, "north": 24, "canary": 22, "docklands": 12}.get(d, 18) as int
	var h := TimeManager.hour()
	var tod := 1.0
	if h >= 1 and h < 6:
		tod = 0.25
	elif h >= 22 or h < 1:
		tod = 0.6
	if WeatherManager.is_raining():
		tod *= 0.6
	var q: float = [0.5, 0.8, 1.0][clampi(Game.settings.quality, 0, 2)]
	return int(base * tod * float(Game.settings.ped_density) * q)

func spawn_npc(pos: Vector3, role: String = "civilian", app: Dictionary = {}) -> NPC:
	var n := NPC.new()
	n.setup(role, app)
	Game.spawn(n, pos)
	return n

func spawn_static_npc(pos: Vector3, yaw: float, role: String, s = null) -> NPC:
	if Game.world_root == null:
		return null
	var n := spawn_npc(pos + Vector3.UP * 0.05, role)
	n.rotation.y = yaw
	n.home_yaw = yaw
	n.static_npc = true
	n.site = s
	n.state = "dance" if role == "dancer" else "idle"
	if role == "punter":
		n.state = "idle"
	statics.append(n)
	n.tree_exiting.connect(func(): statics.erase(n))
	return n

func register(n: Node3D) -> void:
	extra.append(n)
	n.tree_exiting.connect(func(): extra.erase(n))

func characters_near(p: Vector3, r: float) -> Array:
	var out := []
	var r2 := r * r
	for list in [ambient, statics, extra]:
		for n in list:
			if is_instance_valid(n) and n.state != "dead" and n.global_position.distance_squared_to(p) < r2:
				out.append(n)
	return out

func all_alive() -> Array:
	var out := []
	for list in [ambient, statics, extra]:
		for n in list:
			if is_instance_valid(n) and n.state != "dead":
				out.append(n)
	return out

func scare(p: Vector3, r: float, src: Node3D) -> void:
	for n in characters_near(p, r):
		if n.role == "civilian" and n.state in ["wander", "idle"]:
			n.flee_from(src)

func clear_all() -> void:
	for n in ambient:
		if is_instance_valid(n):
			n.queue_free()
	ambient.clear()

func _physics_process(delta: float) -> void:
	if city == null or not Game.is_playing:
		return
	var pp := Game.player_pos()
	_spawn_t -= delta
	if _spawn_t <= 0.0 and enabled:
		_spawn_t = 0.25
		# despawn far / long-dead
		for i in range(ambient.size() - 1, -1, -1):
			var n = ambient[i]
			if not is_instance_valid(n):
				ambient.remove_at(i)
				continue
			var d := Game.flat_dist(n.global_position, pp)
			if d > DESPAWN or (n.state == "dead" and n.dead_t > 40.0 and d > 30.0):
				n.queue_free()
				ambient.remove_at(i)
		if ambient.size() < target_count():
			var rp := city.random_road_point(Vector2(pp.x, pp.z), SPAWN_MIN, SPAWN_MAX, rng)
			if not rp.is_empty():
				var e: Dictionary = city.edges[rp.edge]
				if e.kind != "bridge" or rng.randf() < 0.3:
					var pt: Vector2 = rp.point
					var n := spawn_npc(Vector3(pt.x, 0.12, pt.y), "civilian")
					n.set_wander(rp.edge, rp.t)
					ambient.append(n)
					# some step out of a building onto the pavement instead of appearing on it
					if rng.randf() < 0.25 and e.kind != "bridge":
						var dir2: Vector2 = (city.nodes[e.b] - city.nodes[e.a]).normalized() * n._dir
						var side := Vector2(dir2.y, -dir2.x)
						var door: Vector2 = pt + side * (e.w * 0.5 + CityLayout.PAVE + 1.5)
						n.global_position = Vector3(door.x, 0.12, door.y)
						var pave: Vector2 = pt + side * (e.w * 0.5 + CityLayout.PAVE * 0.5)
						var edge_i: int = rp.edge
						var et: float = rp.t
						var wdir: int = n._dir
						n.go_to(Vector3(pave.x, 0.12, pave.y), func():
							n.set_wander(edge_i, et)
							n._dir = wdir)
	# vehicle-pedestrian hits (vehicles don't physically collide with characters)
	_hit_t -= delta
	if _hit_t <= 0.0:
		_hit_t = 0.05
		for v in VehicleManager.active:
			if not is_instance_valid(v) or v.speed < 3.0 or v.display:
				continue
			var vp: Vector3 = v.global_position
			if vp.distance_to(pp) > 120.0:
				continue
			var hl: float = v.data.length * 0.5 + 0.3
			var hw: float = v.data.width * 0.5 + 0.3
			for n in characters_near(vp, hl + 1.0):
				var local: Vector3 = v.global_transform.affine_inverse() * n.global_position
				if absf(local.x) < hw and absf(local.z) < hl and local.y > -0.5 and local.y < 2.5:
					n.hit_by_vehicle(v)
					if v.driver == Game.player:
						CrimeManager.report("hit_and_run", n.global_position, Game.player, n)
			# player on foot
			var pl = Game.player
			if pl and is_instance_valid(pl) and pl.vehicle == null and not pl.dead and pl.state != "ragdoll" and v.driver != pl:
				var lp: Vector3 = v.global_transform.affine_inverse() * pl.global_position
				if absf(lp.x) < hw and absf(lp.z) < hl and lp.y > -0.5 and lp.y < 2.5:
					pl.take_damage(v.speed * v.speed * 0.12, v, v.linear_velocity * 0.8 + Vector3.UP * 4.0, "vehicle")
					pl.ragdoll(v.linear_velocity * 0.8 + Vector3.UP * 4.0, 2.5)
