extends Node
## Six factions with standing (-100..100), tiers, territory control by
## district, rivalries and contacts. Members spawn in their turf; hostile ones
## attack the player. Working for one faction annoys its rivals.

signal standing_changed(faction: String, value: int)

var db := {}                 # id -> FactionData
var standing := {}           # id -> int
var territory := {}          # district -> faction id
var met := {}                # faction id -> true when contact met
var _spawn_t := 5.0
var members: Array = []

func _ready() -> void:
	db = DataDB.load_dir("factions")
	reset()

func reset() -> void:
	territory.clear()
	for id in db.keys():
		standing[id] = 0
		var f: FactionData = db[id]
		for d in f.territory:
			territory[d] = id
	met.clear()

func faction(id: String) -> FactionData:
	return db.get(id)

func get_standing(id: String) -> int:
	return int(standing.get(id, 0))

func tier(id: String) -> int:
	var s := get_standing(id)
	if s < 10: return 0
	if s < 30: return 1
	if s < 55: return 2
	if s < 80: return 3
	return 4

func tier_name(id: String) -> String:
	var f: FactionData = db.get(id)
	return f.tier_names[tier(id)] if f else ""

func change(id: String, delta: int, cascade: bool = true) -> void:
	if not db.has(id):
		return
	standing[id] = clampi(get_standing(id) + delta, -100, 100)
	standing_changed.emit(id, standing[id])
	if cascade and delta > 0:
		for r in db[id].rivals:
			change(r, -int(ceil(delta * 0.4)), false)

func hostile(id: String) -> bool:
	return get_standing(id) <= -30

func owner_of(district: String) -> String:
	return territory.get(district, "")

func _physics_process(delta: float) -> void:
	if not Game.is_playing or Game.city == null:
		return
	_spawn_t -= delta
	if _spawn_t > 0.0:
		return
	_spawn_t = 4.0
	members = members.filter(func(m): return is_instance_valid(m))
	var pp := Game.player_pos()
	for m in members.duplicate():
		if Game.flat_dist(m.global_position, pp) > 160.0:
			m.queue_free()
			members.erase(m)
	var fid := owner_of(Game.city.district_at(pp))
	if fid == "" or members.size() >= 4 or randf() > 0.35:
		return
	var rp = Game.city.random_road_point(Vector2(pp.x, pp.z), 40.0, 90.0, Game.rng)
	if rp.is_empty():
		return
	var f: FactionData = db[fid]
	var pt: Vector2 = rp.point
	var app := CharacterModel.random_appearance(Game.rng, "gang")
	app.top = f.outfit_top
	app.top_col = f.outfit_color
	var n := PedestrianManager.spawn_npc(Vector3(pt.x, 0.12, pt.y), "gang", app)
	n.faction = fid
	n.set_wander(rp.edge, rp.t)
	n.speed = 1.2
	PedestrianManager.register(n)
	members.append(n)
	if hostile(fid) and Game.player and not Game.player.dead:
		n.attack(Game.player)

func to_dict() -> Dictionary:
	return {"standing": standing, "territory": territory, "met": met}

func from_dict(d: Dictionary) -> void:
	reset()
	var s: Dictionary = d.get("standing", {})
	for k in s.keys():
		standing[k] = int(s[k])
	var t: Dictionary = d.get("territory", {})
	for k in t.keys():
		territory[k] = t[k]
	met = d.get("met", {})
