extends Node
## Skills improve by doing: driving, shooting, strength, stamina, stealth,
## lockpicking, mechanics, charisma (negotiation), hacking. Level 0..10.

signal level_up(skill: String, level: int)

const SKILLS := {
	"driving": "Driving", "shooting": "Shooting", "strength": "Strength", "stamina": "Stamina",
	"stealth": "Stealth", "lockpicking": "Lockpicking", "mechanics": "Mechanics", "charisma": "Charisma", "hacking": "Hacking"}
var xp := {}

func _ready() -> void:
	for k in SKILLS.keys():
		xp[k] = 0.0

static func xp_for(level: int) -> float:
	return 40.0 * level * (level + 1) * 0.5

func level(skill: String) -> int:
	var x: float = xp.get(skill, 0.0)
	var l := 0
	while l < 10 and x >= xp_for(l + 1):
		l += 1
	return l

func progress(skill: String) -> float:
	var l := level(skill)
	if l >= 10:
		return 1.0
	var a := xp_for(l)
	var b := xp_for(l + 1)
	return (xp.get(skill, 0.0) - a) / (b - a)

func add_xp(skill: String, amount: float) -> void:
	var before := level(skill)
	xp[skill] = xp.get(skill, 0.0) + amount
	var after := level(skill)
	if after > before:
		level_up.emit(skill, after)
		Game.toast("%s skill increased to %d" % [SKILLS[skill], after], "skill")
		AudioManager.play("level_up", 0.6)

## A 0..1 "discount" for charisma based negotiations.
func haggle() -> float:
	return level("charisma") * 0.015

func to_dict() -> Dictionary:
	return xp.duplicate()

func from_dict(d: Dictionary) -> void:
	for k in SKILLS.keys():
		xp[k] = float(d.get(k, 0.0))
