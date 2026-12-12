extends Node
## Money in pounds sterling. Cash (lost partly on death/arrest), bank (safe) and
## dirty money (from crime; must be laundered through owned businesses before
## big purchases). Every transaction is logged for the phone's banking app and
## the dev economy inspector. Prices get a small district/demand multiplier.

signal money_changed(cash: int, bank: int, dirty: int)
signal transaction(amount: int, reason: String)

const START_CASH := 500

var cash := START_CASH
var bank := 0
var dirty := 0
var log: Array = []          # [{t, amount, reason, account}]
var earned_total := 0
var spent_total := 0
var demand := {}             # vehicle id -> multiplier drift

func reset() -> void:
	cash = START_CASH
	bank = 0
	dirty = 0
	log.clear()
	earned_total = 0
	spent_total = 0
	_emit()

func _emit() -> void:
	money_changed.emit(cash, bank, dirty)

func _log(amount: int, reason: String, account: String) -> void:
	log.push_front({"t": TimeManager.clock_string() + " D" + str(TimeManager.day), "amount": amount, "reason": reason, "account": account})
	if log.size() > 80:
		log.pop_back()
	transaction.emit(amount, reason)

func add(amount: int, reason: String = "", is_dirty: bool = false) -> void:
	if amount <= 0:
		return
	if is_dirty:
		dirty += amount
		_log(amount, reason, "dirty")
	else:
		cash += amount
		_log(amount, reason, "cash")
	earned_total += amount
	StatsManager.inc("money_earned", amount)
	AudioManager.play("cash", 0.5)
	_emit()

func total() -> int:
	return cash + bank

func can_afford(amount: int) -> bool:
	return cash + bank >= amount

## Spend from cash first, then bank. Returns false (and spends nothing) if short.
func spend(amount: int, reason: String = "") -> bool:
	if amount <= 0:
		return true
	if not can_afford(amount):
		Game.toast("Not enough money (%s needed)" % Game.money_str(amount), "error")
		return false
	var from_cash := mini(cash, amount)
	cash -= from_cash
	bank -= amount - from_cash
	spent_total += amount
	_log(-amount, reason, "cash" if from_cash == amount else "bank")
	_emit()
	return true

## Forced charge (fees/fines): can take cash then bank down to zero.
func charge(amount: int, reason: String) -> int:
	var take := mini(amount, cash + bank)
	var from_cash := mini(cash, take)
	cash -= from_cash
	bank -= take - from_cash
	_log(-take, reason, "fee")
	_emit()
	return take

func deposit(amount: int) -> void:
	amount = mini(amount, cash)
	cash -= amount
	bank += amount
	_log(amount, "Deposit", "bank")
	_emit()

func withdraw(amount: int) -> void:
	amount = mini(amount, bank)
	bank -= amount
	cash += amount
	_log(amount, "Withdrawal", "cash")
	_emit()

## Launder dirty money (fee depends on business type), into the bank.
func launder(amount: int, fee: float = 0.2) -> int:
	amount = mini(amount, dirty)
	var clean := int(amount * (1.0 - fee))
	dirty -= amount
	bank += clean
	_log(clean, "Laundered funds", "bank")
	_emit()
	return clean

## Lose a share of cash (death / arrest). Returns amount lost.
func lose_cash_share(share: float, reason: String) -> int:
	var lost := int(cash * share)
	cash -= lost
	var dl := int(dirty * share * 1.5)
	dirty = maxi(0, dirty - dl)
	if lost > 0:
		_log(-lost, reason, "cash")
	_emit()
	return lost

func price_mult(district: String) -> float:
	return {"west": 1.25, "canary": 1.2, "central": 1.15, "north": 1.0, "south": 0.95, "east": 0.95, "docklands": 0.9}.get(district, 1.0)

func vehicle_demand(id: String) -> float:
	return demand.get(id, 1.0)

func on_day() -> void:
	# drift market demand slightly each day
	for id in VehicleManager.all_ids():
		var d: float = demand.get(id, 1.0)
		demand[id] = clampf(d + randf_range(-0.06, 0.06), 0.75, 1.3)

func _ready() -> void:
	TimeManager.day_changed.connect(func(_d): on_day())

func to_dict() -> Dictionary:
	return {"cash": cash, "bank": bank, "dirty": dirty, "earned": earned_total, "spent": spent_total, "demand": demand, "log": log.slice(0, 30)}

func from_dict(d: Dictionary) -> void:
	cash = int(d.get("cash", START_CASH))
	bank = int(d.get("bank", 0))
	dirty = int(d.get("dirty", 0))
	earned_total = int(d.get("earned", 0))
	spent_total = int(d.get("spent", 0))
	demand = d.get("demand", {})
	log = d.get("log", [])
	_emit()
