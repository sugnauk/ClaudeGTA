extends Node
## Temporary 1–5 star wanted level. Heat raises stars; police lose track when
## they can't see you, then search the last known area. Stay unseen outside
## the search radius long enough and the wanted level drops to zero. Wanted is
## never permanent and is never restored from a save.

signal stars_changed(stars: int)
signal evaded
signal seen_changed(seen: bool)

const THRESH := [0.0, 20.0, 70.0, 150.0, 270.0, 430.0]

var heat := 0.0
var stars := 0
var last_seen := Vector3.ZERO
var seen := false
var unseen_t := 0.0
var search_radius := 80.0
var reason := ""
var max_stars_cap := 5
var _decay_hold := 0.0

func add_heat(h: float, pos: Vector3, why: String = "") -> void:
	if Game.player == null or Game.player.dead:
		return
	heat = minf(THRESH[5] + 100.0, heat + h)
	last_seen = pos
	unseen_t = 0.0
	if why != "":
		reason = why
	_update_stars()

func set_stars(s: int, why: String = "") -> void:
	s = clampi(s, 0, 5)
	heat = THRESH[s] + (5.0 if s > 0 else 0.0)
	if s > 0:
		last_seen = Game.player_pos()
		unseen_t = 0.0
	if why != "":
		reason = why
	_update_stars()

func _update_stars() -> void:
	var s := 0
	for i in range(1, 6):
		if heat >= THRESH[i]:
			s = i
	s = mini(s, max_stars_cap)
	if s != stars:
		var up := s > stars
		stars = s
		stars_changed.emit(stars)
		StatsManager.set_max("max_stars", stars)
		if up:
			Game.toast("Wanted level: %s — %s" % ["★".repeat(stars), reason], "police")

func clear(evaded_flag: bool = false) -> void:
	var had := stars > 0
	heat = 0.0
	stars = 0
	seen = false
	unseen_t = 0.0
	stars_changed.emit(0)
	CrimeManager.clear_record()
	if had and evaded_flag:
		evaded.emit()
		StatsManager.inc("evaded")
		Game.toast("You lost the police", "success")
		ReputationManager.add(5 + stars * 3, "Evaded the police")

func evade_time() -> float:
	return 10.0 + stars * 7.0

func search_progress() -> float:
	return clampf(unseen_t / evade_time(), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	if stars == 0 or not Game.is_playing or Game.player == null:
		return
	if PrisonManager.in_prison:
		return
	var pp := Game.player_pos()
	var now_seen: bool = PoliceManager.any_officer_sees(pp, true)
	if now_seen != seen:
		seen = now_seen
		seen_changed.emit(seen)
	if seen:
		last_seen = pp
		unseen_t = 0.0
		search_radius = 60.0 + stars * 25.0
	else:
		search_radius = minf(search_radius + delta * 4.0, 260.0)
		var outside := Game.flat_dist(pp, last_seen) > search_radius * 0.6
		unseen_t += delta * (1.6 if outside else 0.6)
		if Game.player.vehicle and Game.player.vehicle.hot == false and outside:
			unseen_t += delta * 0.4  # swapped into a clean car
		if unseen_t >= evade_time():
			clear(true)
