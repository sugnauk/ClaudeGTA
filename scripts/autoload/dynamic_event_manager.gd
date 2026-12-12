extends Node
## Dynamic world events near the player: muggings (help or ignore), gang
## fights, NPC police chases, car crashes, street-race challenges, armoured
## van runs (robbable), drunk brawls outside pubs, market stalls / buskers,
## and stolen-car tip-offs. Events are lightweight and clean up on distance.

signal event_started(kind: String, pos: Vector3)

const KINDS := ["mugging", "gang_fight", "police_chase", "crash", "race_challenge", "armoured_van", "pub_brawl", "busker", "tipoff", "rare_vehicle", "road_closure", "football_crowd"]

var current := {}
var _t := 60.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()

func _process(delta: float) -> void:
	if not Game.is_playing or Game.city == null or PrisonManager.in_prison:
		return
	if not current.is_empty():
		_update(delta)
		return
	_t -= delta
	if _t <= 0.0:
		_t = rng.randf_range(70.0, 150.0)
		if MissionManager.active.is_empty() and not RacingManager.is_racing() and WantedManager.stars == 0:
			trigger(KINDS[rng.randi() % KINDS.size()])

func _point(min_d: float, max_d: float) -> Vector3:
	var pp := Game.player_pos()
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), min_d, max_d, rng)
	if rp.is_empty():
		return Vector3.INF
	var pt: Vector2 = rp.point
	return Vector3(pt.x, 0.12, pt.y)

func trigger(kind: String) -> void:
	var p := _point(60.0, 140.0)
	if p == Vector3.INF:
		return
	current = {"kind": kind, "pos": p, "t": 0.0, "nodes": []}
	match kind:
		"mugging":
			var victim := PedestrianManager.spawn_npc(p, "civilian")
			var mugger := PedestrianManager.spawn_npc(p + Vector3(1.2, 0, 0), "goon")
			mugger.armed = "knife"
			mugger.model.set_held("knife")
			victim.state = "cower"
			mugger.state = "idle"
			for n in [victim, mugger]:
				PedestrianManager.register(n)
			current.nodes = [victim, mugger]
			current["mugger"] = mugger
			Game.toast("Someone's being mugged nearby!", "event")
		"gang_fight":
			var ids := GangManager.db.keys()
			for i in 6:
				var n := PedestrianManager.spawn_npc(p + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6)), "gang")
				n.faction = ids[i % 2]
				PedestrianManager.register(n)
				current.nodes.append(n)
			for i in 6:
				var a = current.nodes[i]
				a.attack(current.nodes[(i + 3) % 6])
			Game.toast("Gang fight kicking off nearby", "event")
		"police_chase":
			var thief := VehicleManager.spawn_vehicle(VehicleManager.random_traffic("south", rng, false), Transform3D(Basis(), p + Vector3.UP * 0.4), {"locked": true})
			var cop := VehicleManager.spawn_vehicle("police_3er", Transform3D(Basis(), p + Vector3(0, 0.4, 14)), {"locked": true})
			if thief and cop:
				for v in [thief, cop]:
					var ai := VehicleAI.new(v)
					v.add_child(ai)
					v.ai = ai
					v.set_npc_driver(true)
				thief.ai.set_flee(cop)
				cop.ai.set_chase(thief)
				cop.siren_on = true
				current.nodes = [thief, cop]
		"crash":
			for i in 2:
				var v2 := VehicleManager.spawn_vehicle(VehicleManager.random_traffic("central", rng, false), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(i * 3.5, 0.4, i * 1.5)), {"locked": false})
				if v2:
					v2.health = 300.0
					v2.smoke.emitting = true
					v2.indicator = 2
					current.nodes.append(v2)
			var amb := VehicleManager.spawn_vehicle("ambulance", Transform3D(Basis(), _point(120, 200) + Vector3.UP * 0.4), {"locked": true})
			if amb:
				var ai2 := VehicleAI.new(amb)
				amb.add_child(ai2)
				amb.ai = ai2
				amb.set_npc_driver(true)
				amb.siren_on = true
				ai2.set_goto(p)
				current.nodes.append(amb)
		"race_challenge":
			var rv := VehicleManager.spawn_vehicle("golfer_gti", Transform3D(Basis(), p + Vector3.UP * 0.4), {"locked": true, "mods": {"spoiler": 1, "exhaust": 1, "wheels": 2}})
			if rv:
				rv.set_npc_driver(true)
				rv.ai = null
				current.nodes = [rv]
				InteractionManager.add_point("event_race", p, "Accept street race challenge", func():
					InteractionManager.remove_point("event_race")
					RacingManager.start_race("south_sprint", false), 12.0)
				UIManager.add_blip("event", p, "race", Color(1, 0.4, 0.9), 120.0)
				Game.toast("A boy racer wants a race. Drive up to accept.", "event")
		"armoured_van":
			var van := VehicleManager.spawn_vehicle("sprinto", Transform3D(Basis(), p + Vector3.UP * 0.4), {"locked": true, "paint": Color(0.75, 0.75, 0.72)})
			if van:
				van.health = 2200.0
				var ai3 := VehicleAI.new(van)
				van.add_child(ai3)
				van.ai = ai3
				van.set_npc_driver(true)
				var nr = Game.city.nearest_road(Vector2(p.x, p.z))
				ai3.place_on_edge(nr.edge, clampf(nr.t, 0.1, 0.9), true)
				ai3.max_speed_mult = 0.8
				current.nodes = [van]
				UIManager.add_blip("event", van, "target", Color(1, 0.8, 0.2), 180.0)
				Game.toast("An armoured cash van is doing its rounds nearby...", "event")
		"pub_brawl":
			var s: SiteNode = Game.world.site("pub_south" if Game.city.district_at(Game.player_pos()) == "south" else "pub_central")
			var at := s.world_point(Vector3(0, 0.12, s.D * 0.5 + 3.0))
			if Game.flat_dist(at, Game.player_pos()) > 300.0:
				current = {}
				return
			var a := PedestrianManager.spawn_npc(at, "civilian")
			var b := PedestrianManager.spawn_npc(at + Vector3(1.5, 0, 0), "civilian")
			a.attack(b)
			b.attack(a)
			current.nodes = [a, b]
			current.pos = at
		"busker":
			var bk := PedestrianManager.spawn_npc(p, "civilian")
			bk.state = "dance"
			bk.static_npc = true
			PedestrianManager.register(bk)
			current.nodes = [bk]
			InteractionManager.add_point("event_busker", p, "Tip the busker (£2)", func():
				if EconomyManager.spend(2, "Tip"):
					SkillManager.add_xp("charisma", 3.0)
					Game.say("Busker", "Cheers, mate! Have a good one.", 1.1)
					InteractionManager.remove_point("event_busker"), 3.0)
		"tipoff":
			var model: String = VehicleMarketManager.wanted_list[0].id if VehicleMarketManager.wanted_list.size() > 0 else "golfer_gti"
			var tv := VehicleManager.spawn_vehicle(model, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _point(150, 260) + Vector3.UP * 0.3), {"locked": true, "parked": true})
			if tv:
				current.nodes = [tv]
				UIManager.add_blip("event", tv, "car", Color(1, 0.6, 0.1), 240.0)
				Game.toast("Tip-off: a %s on the chop shop's wanted list is parked nearby." % tv.data.display_name, "phone")
		"rare_vehicle":
			var best: VehicleData = null
			for d in VehicleManager.db.values():
				if d.category in ["police", "emergency", "bus"]:
					continue
				if best == null or d.rarity + rng.randf() * 0.25 > best.rarity:
					best = d
			if best:
				var rv2 := VehicleManager.spawn_vehicle(best, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _point(120, 240) + Vector3.UP * 0.3), {"locked": true, "parked": true})
				if rv2:
					current.nodes = [rv2]
					UIManager.add_blip("event", rv2, "car", Color(1, 0.85, 0.2), 240.0)
					Game.toast("Rare sighting: a %s has been left parked nearby. Collectors pay big." % best.display_name, "event")
		"road_closure":
			var props := Node3D.new()
			props.position = p
			props.rotation.y = rng.randf() * TAU
			Game.world_root.add_child(props)
			for i in 5:
				var b := StaticBody3D.new()
				b.collision_layer = CityPhysics.L_WORLD
				b.position = Vector3(-4.0 + i * 2.0, 0.5, 0)
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(1.8, 1.0, 0.3)
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.9, 0.1, 0.1) if i % 2 == 0 else Color(0.95, 0.95, 0.95)
				mat.emission_enabled = true
				mat.emission = mat.albedo_color * 0.25
				bm.material = mat
				mi.mesh = bm
				b.add_child(mi)
				var cs := CollisionShape3D.new()
				var sh := BoxShape3D.new()
				sh.size = bm.size
				cs.shape = sh
				b.add_child(cs)
				props.add_child(b)
			current["props"] = props
			var pv := VehicleManager.spawn_vehicle("police_van", Transform3D(Basis(Vector3.UP, props.rotation.y), p + props.basis.z * 5.0 + Vector3.UP * 0.4), {"locked": true, "parked": true})
			if pv:
				pv.siren_on = true
				current.nodes.append(pv)
			var cop2 := PedestrianManager.spawn_npc(p + props.basis.z * 2.0, "police")
			cop2.static_npc = true
			PedestrianManager.register(cop2)
			current.nodes.append(cop2)
			Game.toast("Road closed ahead — police incident. Find another way round.", "event")
		"football_crowd":
			var stadium := Vector3.ZERO
			for z in Game.city.zones:
				if z.id == "stadium":
					stadium = Vector3(z.rect.get_center().x, 0.12, z.rect.get_center().y)
			for i in 12:
				var kit := CharacterModel.random_appearance(rng)
				kit.top = CharacterModel.TOPS.find("tshirt")
				kit.top_col = 3 if i % 3 else 1   # club red / away white
				var fan := PedestrianManager.spawn_npc(p + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5)), "civilian", kit)
				PedestrianManager.register(fan)
				fan.go_to(stadium if stadium != Vector3.ZERO else p + Vector3(200, 0, 0))
				current.nodes.append(fan)
			Game.say("Fans", "Come on you Reds! Here we go, here we go, here we go!", 1.0)
			Game.toast("Match day — football crowds are heading for the ground.", "event")
	event_started.emit(kind, current.get("pos", p))

func _update(delta: float) -> void:
	current.t += delta
	var pp := Game.player_pos()
	var far := Game.flat_dist(pp, current.pos) > 260.0
	match current.kind:
		"mugging":
			var m = current.get("mugger")
			if m and is_instance_valid(m) and m.state == "dead" and not current.has("rewarded"):
				current["rewarded"] = true
				EconomyManager.add(60, "Reward from mugging victim")
				ReputationManager.add(3, "Stopped a mugging")
				Game.say("Victim", "Thank you! Here, take this.", 1.2)
			elif m and is_instance_valid(m) and current.t > 6.0 and m.state == "idle":
				m.flee_from(Game.player if Game.player else m)
		"armoured_van":
			var van = current.nodes[0] if current.nodes.size() > 0 else null
			if van and is_instance_valid(van) and van.health < 900.0 and not current.has("robbed"):
				current["robbed"] = true
				if van.ai:
					van.ai.has_npc = false
					van.set_npc_driver(false)
				for i in 2:
					InteractionManager.spawn_pickup("cash", van.global_position + Vector3(randf_range(-2, 2), 0, -van.data.length * 0.6), randi_range(800, 1600))
				CrimeManager.report("armed_robbery_van", van.global_position, Game.player)
				Game.toast("The van's doors burst open — grab the cash!", "event")
	if far or current.t > 240.0:
		_cleanup()

func _cleanup() -> void:
	for n in current.get("nodes", []):
		if is_instance_valid(n) and (n is NPC or (n is VehicleController and n.driver == null and not n.owned)):
			if n is VehicleController:
				VehicleManager.despawn(n)
			else:
				n.queue_free()
	var props = current.get("props")
	if props and is_instance_valid(props):
		props.queue_free()
	InteractionManager.remove_point("event_race")
	InteractionManager.remove_point("event_busker")
	UIManager.remove_blip("event")
	current = {}
