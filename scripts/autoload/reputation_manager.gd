extends Node
## Street reputation and the six progression stages (spec §27). Reputation is
## earned from contracts, crimes, races and businesses; stages unlock content.

signal rep_changed(rep: int)
signal stage_changed(stage: int)

const STAGES := [
	{"name": "Nobody", "rep": 0, "unlock": "Car theft, small jobs, corner shops"},
	{"name": "Hustler", "rep": 100, "unlock": "Gang contracts, weapons dealer, lock-ups"},
	{"name": "Known Face", "rep": 300, "unlock": "Robberies, racing series, first property"},
	{"name": "Respected", "rep": 700, "unlock": "Businesses, bank job, prison contacts"},
	{"name": "Feared", "rep": 1400, "unlock": "Heists, luxury property, supercar wanted lists"},
	{"name": "Kingpin", "rep": 2500, "unlock": "Run the city"},
]

var rep := 0
var _stage := 0

func add(n: int, reason: String = "") -> void:
	rep = maxi(0, rep + n)
	if n > 0 and reason != "":
		Game.toast("+%d Rep — %s" % [n, reason], "rep")
	rep_changed.emit(rep)
	var s := stage()
	if s != _stage:
		var up := s > _stage
		_stage = s
		stage_changed.emit(s)
		if up:
			Game.toast("New status: %s. Unlocked: %s" % [STAGES[s].name, STAGES[s].unlock], "rep")
			AudioManager.play("level_up", 0.8)

func stage() -> int:
	var s := 0
	for i in STAGES.size():
		if rep >= STAGES[i].rep:
			s = i
	return s

func stage_name() -> String:
	return STAGES[stage()].name

func next_stage_rep() -> int:
	var s := stage()
	return STAGES[mini(s + 1, STAGES.size() - 1)].rep

func to_dict() -> Dictionary:
	return {"rep": rep}

func from_dict(d: Dictionary) -> void:
	rep = int(d.get("rep", 0))
	_stage = stage()
	rep_changed.emit(rep)
