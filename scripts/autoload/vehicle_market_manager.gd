extends Node
## Vehicle trade: chop shop (stolen cars, wanted-list bonuses, daily limit to
## stop farming), scrapyard, dealership buy/sell, Kwik Fix respray & repair
## (clears "hot" and low wanted levels), and Torque Lab performance/visual mods.

signal wanted_list_changed

var wanted_list: Array = []      # [{id, mult}]
var sold_today := 0
const DAILY_LIMIT := 6
const MOD_SLOTS := {
	"engine": {"name": "Engine tune", "max": 4, "price": 0.06},
	"transmission": {"name": "Transmission", "max": 3, "price": 0.04},
	"brakes": {"name": "Brakes", "max": 3, "price": 0.03},
	"suspension": {"name": "Suspension", "max": 3, "price": 0.03},
	"tyres": {"name": "Tyres", "max": 3, "price": 0.025},
	"armour": {"name": "Armour plating", "max": 3, "price": 0.05},
	"spoiler": {"name": "Spoiler", "max": 2, "price": 0.015},
	"bodykit": {"name": "Body kit", "max": 2, "price": 0.02},
	"exhaust": {"name": "Exhaust", "max": 2, "price": 0.01},
	"wheels": {"name": "Wheels", "max": 4, "price": 0.015},
	"tint": {"name": "Window tint", "max": 2, "price": 0.008},
	"interior": {"name": "Interior trim", "max": 2, "price": 0.01},
}
const PAINTS := ["#101010", "#f2f2f2", "#8a0f0f", "#0f2e8a", "#1d5c2a", "#c9a227", "#5a5f66", "#e06a00", "#5a1a6a", "#a8c8e8", "#ff3fa4", "#2a2a2a"]

func _ready() -> void:
	TimeManager.day_changed.connect(func(_d):
		sold_today = 0
		refresh_wanted())
	refresh_wanted()

func refresh_wanted() -> void:
	wanted_list.clear()
	var pool := []
	for id in VehicleManager.all_ids():
		var d: VehicleData = VehicleManager.get_data(id)
		if d.category not in ["police", "emergency", "bus", "lorry", "taxi"] and d.spawn_weight > 0.0:
			pool.append(id)
	pool.shuffle()
	for i in mini(3, pool.size()):
		wanted_list.append({"id": pool[i], "mult": [2.0, 1.6, 1.4][i]})
	wanted_list_changed.emit()

func wanted_mult(id: String) -> float:
	for w in wanted_list:
		if w.id == id:
			return w.mult
	return 1.0

func chop_value(v: VehicleController) -> int:
	var d := v.data
	var base := d.price * 0.16 * EconomyManager.vehicle_demand(d.id)
	base *= 0.3 + 0.7 * v.condition()
	base *= wanted_mult(d.id)
	base *= 1.0 + SkillManager.haggle()
	return clampi(int(base), 80, 60000)

func can_chop(v: VehicleController) -> String:
	if v.owned:
		return "We don't take cars with your name on the logbook. Try the scrapyard."
	if MissionManager.is_mission_vehicle(v):
		return "That one's spoken for."
	if v.data.category in ["police", "emergency"]:
		return "Are you mental? Get that out of here."
	if sold_today >= DAILY_LIMIT:
		return "We're full up today. Come back tomorrow."
	if v.has_meta("sold"):
		return "Already done."
	return ""

func chop(v: VehicleController) -> void:
	var why := can_chop(v)
	if why != "":
		Game.say("Fence", why, 0.85)
		return
	var val := chop_value(v)
	var mult := wanted_mult(v.data.id)
	v.set_meta("sold", true)
	sold_today += 1
	if Game.player.vehicle == v:
		Game.player.exit_vehicle(true)
	EconomyManager.add(val, "Chop shop: " + v.data.display_name)
	StatsManager.inc("cars_sold")
	ReputationManager.add(3 + int(mult * 2), "Sold a hot motor")
	GangManager.change("motor_club", 2)
	MissionManager.on_event("vehicle_sold", {"model": v.data.id, "value": val})
	if mult > 1.0:
		for w in wanted_list.duplicate():
			if w.id == v.data.id:
				wanted_list.erase(w)
		wanted_list_changed.emit()
	VehicleManager.despawn(v)
	Game.toast("Sold for %s cash" % Game.money_str(val), "money")

func scrap_value(v: VehicleController) -> int:
	return int(v.data.mass * 0.12 + v.data.price * 0.02)

func scrap(v: VehicleController) -> void:
	if MissionManager.is_mission_vehicle(v) or v.data.category in ["police"]:
		Game.say("Scrap dealer", "Not touching that.", 0.9)
		return
	var val := scrap_value(v)
	if v.owned:
		VehicleOwnershipManager.remove_owned(v.vid)
	else:
		if Game.player.vehicle == v:
			Game.player.exit_vehicle(true)
		VehicleManager.despawn(v)
	EconomyManager.add(val, "Scrapyard")
	Game.toast("Scrapped for %s" % Game.money_str(val), "money")

func dealer_price(d: VehicleData, district: String) -> int:
	return int(d.price * EconomyManager.price_mult(district) * EconomyManager.vehicle_demand(d.id) * (1.0 - SkillManager.haggle()))

func buy(d: VehicleData, paint: Color, site: SiteNode) -> VehicleController:
	var price := dealer_price(d, site.site.district)
	if not EconomyManager.spend(price, "Bought " + d.display_name):
		return null
	var at := Transform3D(site.global_basis, site.world_point(Vector3(0, 0.3, site.D * 0.5 + 4.0)))
	var v := VehicleOwnershipManager.add_owned(d.id, paint, {}, "", at)
	Game.toast("You bought a %s %s!" % [d.make, d.display_name], "success")
	MissionManager.on_event("vehicle_bought", {"model": d.id})
	ReputationManager.add(int(clampf(d.price / 4000.0, 2, 60)), "New wheels")
	return v

func sell_owned(v: VehicleController) -> void:
	var val := int(v.valuation() * 0.55)
	VehicleOwnershipManager.remove_owned(v.vid)
	EconomyManager.add(val, "Sold vehicle")

func repair_cost(v: VehicleController) -> int:
	return int((1000.0 - v.health) * 0.6 * (1.0 + v.data.price / 100000.0) * (1.0 - SkillManager.level("mechanics") * 0.04))

func respray_cost(v: VehicleController) -> int:
	return 300 + int(v.data.price * 0.004)

func respray(v: VehicleController, col: Color) -> bool:
	if not EconomyManager.spend(respray_cost(v), "Respray"):
		return false
	v.paint = col
	var m := v.mods.duplicate()
	m["paint"] = col.to_html()
	if not v.owned:
		v.plate = ""
		m["plate_text"] = ""
	v.reapply_mods(m)
	v.hot = false
	if WantedManager.stars > 0 and WantedManager.stars <= 2 and not WantedManager.seen:
		WantedManager.clear(true)
	Game.toast("Fresh paint, new plates. Nobody'll recognise it.", "success")
	return true

func repair(v: VehicleController) -> bool:
	var c := repair_cost(v)
	if c <= 0:
		return true
	if not EconomyManager.spend(c, "Vehicle repair"):
		return false
	v.repair()
	return true

func mod_price(v: VehicleController, slot: String, level: int) -> int:
	var info: Dictionary = MOD_SLOTS[slot]
	return int(maxf(250.0, v.data.price * info.price + 400.0) * level)

func apply_mod(v: VehicleController, slot: String, level: int) -> bool:
	var cur := int(v.mods.get(slot, 0))
	if level <= cur:
		var m := v.mods.duplicate()
		m[slot] = level
		v.reapply_mods(m)
		return true
	var price := mod_price(v, slot, level - cur)
	if not EconomyManager.spend(price, "Mod: " + MOD_SLOTS[slot].name):
		return false
	var m2 := v.mods.duplicate()
	m2[slot] = level
	v.reapply_mods(m2)
	SkillManager.add_xp("mechanics", 4.0)
	return true

func to_dict() -> Dictionary:
	return {"wanted": wanted_list, "sold_today": sold_today}

func from_dict(d: Dictionary) -> void:
	wanted_list = d.get("wanted", wanted_list)
	sold_today = int(d.get("sold_today", 0))
	wanted_list_changed.emit()
