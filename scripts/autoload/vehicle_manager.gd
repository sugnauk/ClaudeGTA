extends Node
## Vehicle database, spawning, pooling of traffic/parked cars and a registry of
## active vehicles (used by police, traffic, missions and theft systems).

var db := {}                 # id -> VehicleData
var active: Array = []       # VehicleController
const MAX_ACTIVE := 60

func _ready() -> void:
	db = DataDB.load_dir("vehicles")

func get_data(id: String) -> VehicleData:
	return db.get(id)

func all_ids() -> Array:
	return db.keys()

func by_category(cat: String) -> Array:
	var out := []
	for d in db.values():
		if d.category == cat:
			out.append(d)
	return out

func dealer_stock(site_id: String) -> Array:
	var out := []
	for d in db.values():
		if d.dealer == site_id and d.price > 0:
			out.append(d.id)
	out.sort_custom(func(a, b): return db[a].price < db[b].price)
	return out

func spawn_vehicle(id_or_data, xform: Transform3D, opts: Dictionary = {}) -> VehicleController:
	var d: VehicleData = id_or_data if id_or_data is VehicleData else db.get(id_or_data)
	if d == null or Game.world_root == null:
		return null
	_prune()
	var v := VehicleController.new()
	var col: Color = opts.get("paint", d.colors[Game.rng.randi() % d.colors.size()] if d.colors.size() > 0 else Color.WHITE)
	if opts.has("paint") and opts.paint is String:
		col = Color(opts.paint)
	Game.world_root.add_child(v)
	v.global_transform = xform
	v.setup(d, col, opts.get("mods", {}), opts)
	active.append(v)
	v.tree_exited.connect(func(): active.erase(v))
	return v

func _prune() -> void:
	active = active.filter(func(v): return is_instance_valid(v))

## Weighted random vehicle for traffic in a district.
func random_traffic(district: String, rng: RandomNumberGenerator, allow_special := true) -> VehicleData:
	var pool := []
	var total := 0.0
	for d in db.values():
		if d.spawn_weight <= 0.0:
			continue
		if d.category in ["police", "emergency"] and not allow_special:
			continue
		var w: float = d.spawn_weight
		if d.districts.size() > 0 and not d.districts.has(district):
			w *= 0.1
		if district in ["west", "canary"] and d.price > 30000:
			w *= 3.0
		if district in ["docklands"] and d.category in ["van", "lorry"]:
			w *= 3.0
		pool.append([d, w])
		total += w
	var r := rng.randf() * total
	for p in pool:
		r -= p[1]
		if r <= 0.0:
			return p[0]
	return pool[0][0]

func vehicles_near(pos: Vector3, radius: float) -> Array:
	var out := []
	for v in active:
		if is_instance_valid(v) and v.global_position.distance_to(pos) < radius:
			out.append(v)
	return out

func nearest_vehicle(pos: Vector3, radius: float, filter: Callable = Callable()) -> VehicleController:
	var best: VehicleController = null
	var bd := radius
	for v in active:
		if not is_instance_valid(v):
			continue
		var d = v.global_position.distance_to(pos)
		if d < bd and (not filter.is_valid() or filter.call(v)):
			bd = d
			best = v
	return best

func despawn(v: VehicleController) -> void:
	if is_instance_valid(v):
		active.erase(v)
		v.queue_free()
