class_name Combat
extends RefCounted
## Shared combat helpers used by the player, NPCs and police: hitscan shots,
## melee sweeps and "damageable" dispatch. Anything with take_damage() can be hit.

const FISTS := {"id": "fists", "weapon_kind": "fists", "damage": 9.0, "range_m": 1.6, "fire_rate": 2.6}

static func is_firearm(kind: String) -> bool:
	return kind in ["pistol", "smg", "shotgun"]

## Hitscan shot. `shooter` is excluded. Returns {hit, pos, collider}.
static func shoot(shooter: Node3D, from: Vector3, to: Vector3, dmg: float, spread: float = 0.0, pellets: int = 1) -> Dictionary:
	var space := shooter.get_world_3d().direct_space_state
	var result := {"hit": false}
	var dir := (to - from).normalized()
	var length := from.distance_to(to)
	for i in pellets:
		var d := dir
		if spread > 0.0:
			d = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
		var q := PhysicsRayQueryParameters3D.create(from, from + d * length, CityPhysics.L_WORLD | CityPhysics.L_VEHICLE | CityPhysics.L_CHAR)
		var ex: Array[RID] = []
		if shooter is CollisionObject3D:
			ex.append(shooter.get_rid())
		var sv = shooter.get("vehicle")
		if sv is CollisionObject3D:
			ex.append(sv.get_rid())
		q.exclude = ex
		var hit := space.intersect_ray(q)
		var end := from + d * length
		if not hit.is_empty():
			end = hit.position
			var target = hit.collider
			result = {"hit": true, "pos": hit.position, "collider": target}
			_apply(target, dmg, shooter, d * 3.0, hit.position, "bullet")
			AudioManager.play_3d("bullet_hit", hit.position, 0.5)
		_tracer(shooter, from, end)
	# witnesses hear gunfire
	CrimeManager.on_gunfire(shooter, from)
	return result

static func _apply(target, dmg: float, source, impulse: Vector3, pos: Vector3, kind: String) -> void:
	if target == null:
		return
	if target.has_method("take_damage"):
		target.take_damage(dmg, source, impulse, kind)
	elif target is VehicleController:
		target.apply_damage(dmg * 1.6, target.to_local(pos), 0.2)
		if source == Game.player and not target.owned:
			CrimeManager.report("vandalism", pos, source)

## Melee sweep in front of attacker. Returns number of things hit.
static func melee(attacker: Node3D, center: Vector3, fwd: Vector3, dmg: float, reach: float = 1.6) -> int:
	var hits := 0
	for c in PedestrianManager.characters_near(center, reach + 0.6):
		if c == attacker or not is_instance_valid(c):
			continue
		var to: Vector3 = c.global_position - center
		to.y = 0
		if to.length() < reach + 0.4 and (to.length() < 0.5 or to.normalized().dot(fwd) > 0.35):
			_apply(c, dmg, attacker, fwd * 4.0 + Vector3.UP * 1.5, c.global_position + Vector3.UP, "melee")
			hits += 1
	if attacker != Game.player and Game.player and is_instance_valid(Game.player) and Game.player.vehicle == null:
		var tp: Vector3 = Game.player.global_position - center
		tp.y = 0
		if tp.length() < reach + 0.4 and tp.normalized().dot(fwd) > 0.35:
			Game.player.take_damage(dmg, attacker, fwd * 4.0, "melee")
			hits += 1
	# vehicles / props in reach
	var space := attacker.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(center, center + fwd * reach, CityPhysics.L_VEHICLE)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.collider is VehicleController:
		hit.collider.apply_damage(dmg * 0.6, hit.collider.to_local(hit.position), 0.15)
		hits += 1
	if hits > 0:
		AudioManager.play_3d("punch", center + fwd, 0.7)
	return hits

static func _tracer(shooter: Node3D, a: Vector3, b: Vector3) -> void:
	if a.distance_to(b) < 1.0:
		return
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	im.surface_end()
	mi.mesh = im
	mi.material_override = Game.lamp_mats["amber"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shooter.get_tree().current_scene.add_child(mi)
	mi.top_level = true
	shooter.get_tree().create_timer(0.05).timeout.connect(mi.queue_free)

## Muzzle flash light at a position (pooled via short timer).
static func flash(node: Node3D, pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.8, 0.4)
	l.light_energy = 3.0
	l.omni_range = 5.0
	node.get_tree().current_scene.add_child(l)
	l.global_position = pos
	node.get_tree().create_timer(0.05).timeout.connect(l.queue_free)
