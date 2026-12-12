extends Node
## Street reputation and the five progression stages (spec §23). Reputation is
## earned from contracts, crimes, races and businesses; stages unlock content.

signal rep_changed(rep: int)
signal stage_changed(stage: int)

const STAGES := [
	{"name": "Nobody", "rep": 0, "worth": 0, "unlock": "Car theft, entry-level jobs, small contracts"},
	{"name": "Freelancer", "rep": 120, "worth": 25000, "unlock": "Gang contracts, gunsmith, chauffeur work, better contacts"},
	{"name": "Established Operator", "rep": 450, "worth": 200000, "unlock": "Businesses, robberies, racing series, high-value contracts"},
	{"name": "Kingpin", "rep": 1300, "worth": 1500000, "unlock": "Heists, luxury property, supercar wanted lists"},
	{"name": "London Elite", "rep": 3000, "worth": 8000000, "unlock": "Endgame heists, elite races — London is yours"},
]

var rep := 0
var _stage := 0

func add(n: int, reason: String = "") -> void:
	rep = maxi(0, rep + n)
	if n > 0 and reason != "":
		Game.toast("+%d Rep — %s" % [n, reason], "rep")
	rep_changed.emit(rep)
	_check_stage()

func _check_stage() -> void:
	var s := stage()
	if s != _stage:
		var up := s > _stage
		_stage = s
		stage_changed.emit(s)
		if up:
			Game.toast("New status: %s. Unlocked: %s" % [STAGES[s].name, STAGES[s].unlock], "rep")
			AudioManager.play("level_up", 0.8)

## Status is earned through street reputation OR legitimate wealth (spec §23:
## comparable success via legal or criminal routes) — whichever is higher.
func stage() -> int:
	var s := 0
	var w := net_worth()
	for i in STAGES.size():
		if rep >= STAGES[i].rep or (STAGES[i].worth > 0 and w >= STAGES[i].worth):
			s = i
	return s

func net_worth() -> int:
	var w := EconomyManager.cash + EconomyManager.bank
	for id in PropertyManager.owned:
		var pd = PropertyManager.db.get(id)
		if pd:
			w += int(pd.price)
	for id in BusinessManager.owned:
		var bd = BusinessManager.db.get(id)
		if bd:
			w += int(bd.price)
	for rec in VehicleOwnershipManager.owned:
		var vd = VehicleManager.db.get(rec.get("id", ""))
		if vd:
			w += int(vd.price * 0.6)
	return w

var _check_t := 2.0
func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t <= 0.0 and Game.is_playing:
		_check_t = 2.0
		_check_stage()

func stage_name() -> String:
	return STAGES[stage()].name

func next_stage_worth() -> int:
	return STAGES[mini(stage() + 1, STAGES.size() - 1)].worth

func next_stage_rep() -> int:
	var s := stage()
	return STAGES[mini(s + 1, STAGES.size() - 1)].rep

func to_dict() -> Dictionary:
	return {"rep": rep}

func from_dict(d: Dictionary) -> void:
	rep = int(d.get("rep", 0))
	_stage = stage()
	rep_changed.emit(rep)
