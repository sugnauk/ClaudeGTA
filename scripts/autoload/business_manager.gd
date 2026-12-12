extends Node
## Businesses: buy, hire staff, buy stock, upgrade, set prices and collect
## income every game hour. Revenue depends on staff, stock, upgrades, price
## level, district and time of day. Businesses also launder dirty money and
## can be raided by rivals if your standing with the local gang is poor.

signal business_changed(id: String)

var db := {}
var owned := {}     # id -> {staff, stock, upgrades: [], price: 1.0, till, total, hours}

func _ready() -> void:
	db = DataDB.load_dir("businesses")
	TimeManager.hour_changed.connect(_on_hour)

func business_for_site(site_id: String) -> BusinessData:
	for b in db.values():
		if b.site == site_id:
			return b
	return null

func owns(id: String) -> bool:
	return owned.has(id)

func buy(id: String) -> bool:
	var b: BusinessData = db.get(id)
	if b == null or owns(id):
		return false
	if ReputationManager.stage() < 2:
		Game.toast("You need to be 'Established Operator' to buy a business.", "error")
		return false
	if not EconomyManager.spend(b.price, "Bought " + b.display_name):
		return false
	owned[id] = {"staff": 1, "stock": 50.0, "upgrades": [], "price": 1.0, "till": 0, "total": 0, "hours": 0}
	ReputationManager.add(40, "Business owner")
	business_changed.emit(id)
	return true

func hire(id: String, delta: int) -> void:
	var o: Dictionary = owned[id]
	o.staff = clampi(int(o.staff) + delta, 0, db[id].max_employees)
	business_changed.emit(id)

func buy_stock(id: String, units: int) -> void:
	var b: BusinessData = db[id]
	if EconomyManager.spend(int(units * b.stock_cost), "Stock for " + b.display_name):
		owned[id].stock = float(owned[id].stock) + units
		business_changed.emit(id)

func upgrade(id: String, name: String) -> void:
	var b: BusinessData = db[id]
	var o: Dictionary = owned[id]
	if o.upgrades.has(name):
		return
	var cost := int(b.price * 0.12)
	if EconomyManager.spend(cost, "Upgrade: " + name):
		o.upgrades.append(name)
		business_changed.emit(id)

func set_price(id: String, level: float) -> void:
	owned[id].price = clampf(level, 0.7, 1.5)
	business_changed.emit(id)

func collect(id: String) -> void:
	var o: Dictionary = owned[id]
	var amt := int(o.till)
	if amt > 0:
		o.till = 0
		EconomyManager.bank += amt
		EconomyManager._log(amt, db[id].display_name + " takings", "bank")
		EconomyManager._emit()
		Game.toast("Collected %s" % Game.money_str(amt), "money")
	business_changed.emit(id)

func launder(id: String) -> void:
	var cap = 2000 + 1000 * owned[id].upgrades.size()
	var amt := mini(EconomyManager.dirty, cap)
	if amt <= 0:
		Game.toast("No dirty money to clean.", "info")
		return
	var clean := EconomyManager.launder(amt, 0.15)
	Game.toast("Laundered %s through the books" % Game.money_str(clean), "money")

func hourly_profit(id: String) -> float:
	var b: BusinessData = db[id]
	var o: Dictionary = owned[id]
	var staff_f := clampf(float(o.staff) / maxf(1.0, b.max_employees), 0.0, 1.0)
	var stock_f := 1.0 if float(o.stock) >= b.stock_per_hour else float(o.stock) / b.stock_per_hour
	var up = 1.0 + o.upgrades.size() * 0.15
	var price: float = o.price
	var demand := 1.0 / pow(price, 1.6)
	var h := TimeManager.hour()
	var tod := 1.0
	if b.category in ["pub", "nightclub"]:
		tod = 1.6 if (h >= 19 or h < 2) else 0.4
	elif b.category in ["restaurant"]:
		tod = 1.4 if (h >= 12 and h < 14) or (h >= 18 and h < 22) else 0.6
	var rev = b.base_revenue * staff_f * stock_f * up * price * demand * tod
	var cost = b.base_costs + o.staff * b.employee_wage
	return rev - cost

func _on_hour(_h: int) -> void:
	for id in owned.keys():
		var b: BusinessData = db[id]
		var o: Dictionary = owned[id]
		var p := hourly_profit(id)
		o.till = maxi(0, int(o.till + p))
		o.total = int(o.total + p)
		o.hours = int(o.hours) + 1
		o.stock = maxf(0.0, float(o.stock) - b.stock_per_hour * (float(o.staff) / maxf(1, b.max_employees)))
		# raids when local gang dislikes you
		var site: SiteNode = Game.world.site(b.site) if Game.world else null
		if site:
			var fid := GangManager.owner_of(site.site.district)
			if fid != "" and GangManager.get_standing(fid) < -20 and randf() < 0.04:
				var lost := int(o.till * 0.5)
				o.till -= lost
				Game.toast("%s was raided by the %s! Lost %s" % [b.display_name, GangManager.faction(fid).display_name, Game.money_str(lost)], "danger")
	if not owned.is_empty():
		business_changed.emit("")

func to_dict() -> Dictionary:
	return {"owned": owned}

func from_dict(d: Dictionary) -> void:
	owned = {}
	var src: Dictionary = d.get("owned", {})
	for k in src.keys():
		if db.has(k):
			owned[k] = src[k]
