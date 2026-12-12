extends Node
## Owned vehicles: purchase records, persistent position on the street,
## garages (property slots), impound, recovery service, insurance and the
## "last vehicle" used. Resprayed stolen cars can be kept with fake plates.

signal owned_changed

var owned: Array = []          # [{vid, id, paint, mods, plate, health, fuel, loc, pos, yaw, insured}]
var spawned := {}              # vid -> VehicleController
var _last: VehicleController = null
var _sync_t := 0.0
var _counter := 0

func last_vehicle() -> VehicleController:
	return _last if is_instance_valid(_last) else null

func on_player_entered(v: VehicleController) -> void:
	_last = v
	if v.owned:
		var r := record(v.vid)
		if r:
			r.loc = "street"

func record(vid: String) -> Dictionary:
	for r in owned:
		if r.vid == vid:
			return r
	return {}

func new_vid() -> String:
	_counter += 1
	return "V%d_%d" % [Time.get_unix_time_from_system(), _counter]

func add_owned(id: String, paint: Color, mods: Dictionary, plate: String, at: Transform3D, spawn_now: bool = true) -> VehicleController:
	var r := {"vid": new_vid(), "id": id, "paint": paint.to_html(), "mods": mods.duplicate(), "plate": plate, "health": 1000.0,
		"fuel": VehicleManager.get_data(id).fuel_capacity, "loc": "street", "pos": [at.origin.x, at.origin.y, at.origin.z], "yaw": at.basis.get_euler().y, "insured": true}
	owned.append(r)
	owned_changed.emit()
	if spawn_now:
		return _spawn(r)
	return null

func _spawn(r: Dictionary) -> VehicleController:
	if spawned.has(r.vid) and is_instance_valid(spawned[r.vid]):
		return spawned[r.vid]
	var pos := Vector3(r.pos[0], r.pos[1] + 0.3, r.pos[2])
	var v := VehicleManager.spawn_vehicle(r.id, Transform3D(Basis(Vector3.UP, r.yaw), pos),
		{"paint": Color(r.paint), "mods": r.mods, "plate": r.plate, "owned": true, "vid": r.vid, "health": r.health, "fuel": r.fuel})
	if v:
		v.handbrake = true
		spawned[r.vid] = v
	return v

## Keep a stolen vehicle (after respray, in a garage). It becomes owned.
func claim_vehicle(v: VehicleController) -> void:
	if v.owned:
		return
	var r := {"vid": new_vid(), "id": v.data.id, "paint": v.paint.to_html(), "mods": v.mods.duplicate(), "plate": v.plate, "health": v.health,
		"fuel": v.fuel, "loc": "street", "pos": [v.global_position.x, v.global_position.y, v.global_position.z], "yaw": v.global_rotation.y, "insured": false}
	owned.append(r)
	v.owned = true
	v.vid = r.vid
	v.stolen = false
	v.hot = false
	spawned[r.vid] = v
	owned_changed.emit()
	Game.toast("Added %s to your vehicles" % v.data.display_name, "success")

func remove_owned(vid: String) -> void:
	for r in owned.duplicate():
		if r.vid == vid:
			owned.erase(r)
	if spawned.has(vid):
		if is_instance_valid(spawned[vid]):
			VehicleManager.despawn(spawned[vid])
		spawned.erase(vid)
	owned_changed.emit()

func _store_state(r: Dictionary, v: VehicleController) -> void:
	r.health = v.health
	r.fuel = v.fuel
	r.mods = v.mods.duplicate()
	r.paint = v.paint.to_html()
	r.plate = v.plate
	r.pos = [v.global_position.x, v.global_position.y, v.global_position.z]
	r.yaw = v.global_rotation.y

func impound(v: VehicleController) -> void:
	var r := record(v.vid)
	if r.is_empty():
		return
	_store_state(r, v)
	r.loc = "impound"
	VehicleManager.despawn(v)
	spawned.erase(r.vid)
	owned_changed.emit()

func impound_fee(r: Dictionary) -> int:
	var d: VehicleData = VehicleManager.get_data(r.id)
	return 250 + int(d.price * 0.02)

func release_from_impound(vid: String, at: Transform3D) -> bool:
	var r := record(vid)
	if r.is_empty() or r.loc != "impound":
		return false
	if not EconomyManager.spend(impound_fee(r), "Impound release"):
		return false
	r.loc = "street"
	r.pos = [at.origin.x, at.origin.y, at.origin.z]
	r.yaw = at.basis.get_euler().y
	_spawn(r)
	return true

func store_in_garage(v: VehicleController, property_id: String) -> bool:
	var pd: PropertyData = PropertyManager.db.get(property_id)
	if pd == null:
		return false
	var used := 0
	for r in owned:
		if r.loc == "garage:" + property_id:
			used += 1
	if used >= pd.garage_slots:
		Game.toast("Garage full (%d slots)" % pd.garage_slots, "error")
		return false
	if not v.owned:
		if v.hot:
			Game.toast("Too hot to keep — respray it first", "error")
			return false
		claim_vehicle(v)
	var r := record(v.vid)
	_store_state(r, v)
	r.loc = "garage:" + property_id
	if Game.player.vehicle == v:
		Game.player.exit_vehicle(true)
	VehicleManager.despawn(v)
	spawned.erase(r.vid)
	owned_changed.emit()
	Game.toast("Vehicle stored", "success")
	return true

func take_from_garage(vid: String, at: Transform3D) -> VehicleController:
	var r := record(vid)
	if r.is_empty():
		return null
	r.loc = "street"
	r.pos = [at.origin.x, at.origin.y, at.origin.z]
	r.yaw = at.basis.get_euler().y
	return _spawn(r)

func garage_list(property_id: String) -> Array:
	return owned.filter(func(r): return r.loc == "garage:" + property_id)

## Phone: recovery truck brings your vehicle near you (fee).
func request_recovery(vid: String) -> void:
	var r := record(vid)
	if r.is_empty() or r.loc == "impound":
		Game.toast("That vehicle is in the impound.", "error")
		return
	if r.loc.begins_with("garage"):
		Game.toast("That vehicle is safe in a garage.", "error")
		return
	if not EconomyManager.spend(120, "Vehicle recovery"):
		return
	if spawned.has(vid) and is_instance_valid(spawned[vid]):
		_store_state(r, spawned[vid])
		VehicleManager.despawn(spawned[vid])
		spawned.erase(vid)
	var pp := Game.player_pos()
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), 12.0, 40.0, Game.rng)
	if rp.is_empty():
		return
	var pt: Vector2 = rp.point
	var dir = Game.city.edge_dir(rp.edge)
	var e: Dictionary = Game.city.edges[rp.edge]
	var p2: Vector2 = pt + Vector2(dir.y, -dir.x) * (e.w * 0.5 - 1.2)
	r.pos = [p2.x, 0.3, p2.y]
	r.yaw = atan2(dir.x, dir.y)
	r.health = maxf(r.health, 600.0)
	_spawn(r)
	Game.toast("Recovery have dropped your %s nearby" % VehicleManager.get_data(r.id).display_name, "success")
	UIManager.add_blip("recovered", Vector3(p2.x, 0, p2.y), "car", Color(0.3, 0.8, 1.0), 60.0)

func insurance_claim(vid: String) -> void:
	var r := record(vid)
	if r.is_empty():
		return
	if not r.insured:
		Game.toast("Not insured — vehicle is a write-off.", "error")
		remove_owned(vid)
		return
	var fee := 300 + int(VehicleManager.get_data(r.id).price * 0.05)
	if not EconomyManager.spend(fee, "Insurance excess"):
		return
	r.health = 1000.0
	r.loc = "garage:" + PropertyManager.primary_garage() if PropertyManager.primary_garage() != "" else "impound"
	if r.loc == "impound":
		Game.toast("Replacement vehicle waiting at the impound (no fee)", "success")
	else:
		Game.toast("Replacement vehicle delivered to your garage", "success")
	owned_changed.emit()

func _physics_process(delta: float) -> void:
	if not Game.is_playing:
		return
	_sync_t -= delta
	if _sync_t > 0.0:
		return
	_sync_t = 1.0
	var pp := Game.player_pos()
	for r in owned:
		if r.loc != "street":
			continue
		var v = spawned.get(r.vid)
		if v and is_instance_valid(v):
			_store_state(r, v)
			if v.health <= 0.0 and not v.has_meta("claimed"):
				v.set_meta("claimed", true)
				Game.toast("Your %s was wrecked. Claim on insurance via the phone." % v.data.display_name, "error")
				r.loc = "wrecked"
			elif Game.flat_dist(v.global_position, pp) > 280.0 and v.driver == null:
				VehicleManager.despawn(v)
				spawned.erase(r.vid)
		else:
			spawned.erase(r.vid)
			if Game.flat_dist(Vector3(r.pos[0], 0, r.pos[2]), pp) < 200.0:
				_spawn(r)

func to_dict() -> Dictionary:
	for r in owned:
		var v = spawned.get(r.vid)
		if v and is_instance_valid(v):
			_store_state(r, v)
	return {"owned": owned.duplicate(true), "counter": _counter}

func from_dict(d: Dictionary) -> void:
	for vid in spawned.keys():
		if is_instance_valid(spawned[vid]):
			VehicleManager.despawn(spawned[vid])
	spawned.clear()
	owned = []
	for r in d.get("owned", []):
		if VehicleManager.get_data(r.get("id", "")) != null:
			owned.append(r)
	_counter = int(d.get("counter", 0))
	owned_changed.emit()
