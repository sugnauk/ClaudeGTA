extends Node
## Property: safehouses (spawn, sleep/save, wardrobe, stash), garages and
## lock-ups (vehicle slots), warehouses, and commercial lets (rent income).
## The Wendover Estate flat is owned from the start.

signal properties_changed

var db := {}
var owned: Array = ["wendover_flat"]
var stash := {}            # property id -> {item: count}
var primary := "wendover_flat"

func _ready() -> void:
	db = DataDB.load_dir("properties")
	TimeManager.day_changed.connect(func(_d): _collect_rent())

func reset() -> void:
	owned = ["wendover_flat"]
	stash = {}
	primary = "wendover_flat"

func owns(id: String) -> bool:
	return owned.has(id)

func property_for_site(site_id: String) -> PropertyData:
	for p in db.values():
		if p.site == site_id:
			return p
	return null

func buy(id: String) -> bool:
	var p: PropertyData = db.get(id)
	if p == null or owns(id):
		return false
	if not EconomyManager.spend(p.price, "Bought " + p.display_name):
		return false
	owned.append(id)
	if p.safehouse and p.price > (db[primary].price if db.has(primary) else 0):
		primary = id
	ReputationManager.add(int(clampf(p.price / 5000.0, 5, 120)), "Property owner")
	properties_changed.emit()
	Game.toast("You now own %s" % p.display_name, "success")
	MissionManager.on_event("property_bought", {"id": id})
	return true

func sell(id: String) -> void:
	if id == "wendover_flat" or not owns(id):
		return
	var p: PropertyData = db[id]
	owned.erase(id)
	EconomyManager.add(int(p.price * 0.6), "Sold " + p.display_name)
	if primary == id:
		primary = "wendover_flat"
	properties_changed.emit()

func primary_garage() -> String:
	var best := ""
	var slots := 0
	for id in owned:
		var p: PropertyData = db[id]
		if p.garage_slots > slots:
			slots = p.garage_slots
			best = id
	return best

func spawn_point() -> Transform3D:
	var p: PropertyData = db.get(primary)
	var s: SiteNode = Game.world.site(p.site) if p else null
	if s == null:
		return Transform3D(Basis(), Game.START_POS)
	if s.interior:
		return Transform3D(Basis(Vector3.UP, s.global_rotation.y), s.world_point(Vector3(0, 0.15, 0)))
	return Transform3D(Basis(Vector3.UP, s.global_rotation.y), s.world_point(Vector3(0, 0.15, s.D * 0.5 + 2.0)))

func sleep(id: String) -> void:
	UIManager.fade(func():
		var h := TimeManager.hour()
		var to_morning := (8 - h + 24) % 24
		if to_morning < 4:
			to_morning += 8
		TimeManager.skip_hours(to_morning)
		Game.player.heal(999)
		primary = id
		SaveManager.save_game()
		Game.toast("Rested and saved.", "success"))

func stash_of(id: String) -> Dictionary:
	if not stash.has(id):
		stash[id] = {}
	return stash[id]

func stash_put(id: String, item: String, n: int = 1) -> void:
	var p: PropertyData = db[id]
	var s := stash_of(id)
	if s.size() >= p.stash_slots and not s.has(item):
		Game.toast("Stash full", "error")
		return
	if InventoryManager.remove_item(item, n):
		s[item] = int(s.get(item, 0)) + n

func stash_take(id: String, item: String, n: int = 1) -> void:
	var s := stash_of(id)
	if int(s.get(item, 0)) >= n and InventoryManager.add_item(item, n, true):
		s[item] = int(s[item]) - n
		if s[item] <= 0:
			s.erase(item)

func _collect_rent() -> void:
	var total := 0
	for id in owned:
		total += db[id].rent_income
	if total > 0:
		EconomyManager.bank += total
		EconomyManager._log(total, "Rental income", "bank")
		EconomyManager._emit()
		Game.toast("Rent collected: %s" % Game.money_str(total), "money")

func to_dict() -> Dictionary:
	return {"owned": owned, "stash": stash, "primary": primary}

func from_dict(d: Dictionary) -> void:
	owned = []
	for id in d.get("owned", ["wendover_flat"]):
		if db.has(id):
			owned.append(id)
	if not owned.has("wendover_flat"):
		owned.append("wendover_flat")
	stash = d.get("stash", {})
	primary = d.get("primary", "wendover_flat")
	if not owned.has(primary):
		primary = "wendover_flat"
	properties_changed.emit()
