extends Node
## Player inventory: stackable items by id (data/items), weapons, ammo,
## armour, clothing owned, and vehicle boot transfers. Illegal items can be
## confiscated on arrest. Capacity is limited by slots.

signal changed

var db := {}
var items := {}            # id -> count
var owned_clothes: Array = []   # outfit dictionaries saved from the wardrobe
var max_slots := 16

func _ready() -> void:
	db = DataDB.load_dir("items")

func item(id: String) -> ItemData:
	return db.get(id)

func count(id: String) -> int:
	return int(items.get(id, 0))

func has_item(id: String, n: int = 1) -> bool:
	return count(id) >= n

func slots_used() -> int:
	var s := 0
	for id in items.keys():
		var it: ItemData = db.get(id)
		var st: int = it.stack if it else 10
		s += int(ceil(float(items[id]) / maxf(1, st)))
	return s

func add_item(id: String, n: int = 1, quiet: bool = false) -> bool:
	var it: ItemData = db.get(id)
	if it == null:
		push_warning("Unknown item " + id)
		return false
	if it.kind == "armour":
		if Game.player:
			Game.player.armour = minf(100.0, Game.player.armour + 50.0 * n)
			Game.player.health_changed.emit(Game.player.health, Game.player.armour)
		return true
	var before := slots_used()
	items[id] = count(id) + n
	if slots_used() > max_slots and slots_used() > before:
		items[id] = count(id) - n
		if items[id] <= 0:
			items.erase(id)
		Game.toast("Inventory full", "error")
		return false
	if it.kind == "weapon" and Game.player and Game.player.weapon_id == "":
		Game.player.mag[id] = it.mag_size
	if not quiet:
		Game.toast("+%d %s" % [n, it.display_name], "item")
	changed.emit()
	return true

func remove_item(id: String, n: int = 1) -> bool:
	if count(id) < n:
		return false
	items[id] = count(id) - n
	if items[id] <= 0:
		items.erase(id)
	changed.emit()
	return true

func weapons() -> Array:
	var out := []
	for id in items.keys():
		var it: ItemData = db.get(id)
		if it and it.kind == "weapon":
			out.append(id)
	out.sort()
	return out

func use_item(id: String) -> void:
	var it: ItemData = db.get(id)
	if it == null or count(id) <= 0:
		return
	match it.kind:
		"consumable":
			if Game.player:
				Game.player.heal(it.heal)
				Game.player.stamina = 100.0
			remove_item(id)
			Game.toast("Used " + it.display_name, "item")
		"weapon":
			if Game.player:
				Game.player.equip(id)
		"tool":
			if id == "repair_kit" and Game.player:
				var v = Game.player.vehicle if Game.player.vehicle else VehicleManager.nearest_vehicle(Game.player.global_position, 5.0)
				if v:
					v.health = minf(1000.0, v.health + 400.0)
					remove_item(id)
					Game.toast("Patched up the vehicle", "item")
			elif id == "fuel_can" and Game.player:
				var v2 = Game.player.vehicle if Game.player.vehicle else VehicleManager.nearest_vehicle(Game.player.global_position, 5.0)
				if v2:
					v2.fuel = minf(v2.data.fuel_capacity, v2.fuel + 15.0)
					remove_item(id)
					Game.toast("Refuelled 15 L", "item")
		_:
			Game.toast(it.description, "info")

## Confiscate illegal items (arrest). Returns list of names taken.
func confiscate_illegal() -> Array:
	var taken := []
	for id in items.keys().duplicate():
		var it: ItemData = db.get(id)
		if it and it.illegal:
			taken.append(it.display_name)
			items.erase(id)
	if Game.player:
		Game.player.weapon_id = ""
		Game.player.mag.clear()
		Game.player.model.set_held("")
	changed.emit()
	return taken

func has_illegal() -> bool:
	for id in items.keys():
		var it: ItemData = db.get(id)
		if it and it.illegal:
			return true
	return false

func to_dict() -> Dictionary:
	return {"items": items, "clothes": owned_clothes, "mag": Game.player.mag if Game.player else {}}

func from_dict(d: Dictionary) -> void:
	items = {}
	var src: Dictionary = d.get("items", {})
	for k in src.keys():
		if db.has(k):
			items[k] = int(src[k])
	owned_clothes = d.get("clothes", [])
	if Game.player:
		Game.player.mag = d.get("mag", {})
	changed.emit()
