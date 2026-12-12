extends Node
## Lifetime statistics (shown in the phone's Stats app).

var stats := {}

const LABELS := {
	"cars_stolen": "Vehicles stolen", "cars_sold": "Vehicles sold to chop shops", "distance_driven": "Distance driven (km)",
	"distance_walked": "Distance on foot (km)", "arrests": "Times arrested", "deaths": "Times hospitalised", "kills": "People killed",
	"cops_killed": "Officers killed", "money_earned": "Money earned", "missions_done": "Contracts completed", "missions_failed": "Contracts failed",
	"jobs_done": "Legal jobs completed", "races_won": "Races won", "robberies": "Robberies", "escapes": "Prison escapes", "max_stars": "Highest wanted level",
	"evaded": "Police evaded", "days_in_prison": "Days in prison", "crimes": "Crimes committed"}

func inc(key: String, n: float = 1.0) -> void:
	stats[key] = stats.get(key, 0.0) + n

func set_max(key: String, v: float) -> void:
	stats[key] = maxf(stats.get(key, 0.0), v)

func get_stat(key: String) -> float:
	return stats.get(key, 0.0)

var _last_pos := Vector3.INF

func _process(_d: float) -> void:
	if not Game.is_playing or Game.player == null or not is_instance_valid(Game.player):
		return
	var p: Vector3 = Game.player.global_position
	if _last_pos != Vector3.INF:
		var dd := Game.flat_dist(p, _last_pos)
		if dd < 50.0:
			inc("distance_driven" if Game.player.vehicle else "distance_walked", dd / 1000.0)
	_last_pos = p

func to_dict() -> Dictionary:
	return stats.duplicate()

func from_dict(d: Dictionary) -> void:
	stats = d.duplicate()
