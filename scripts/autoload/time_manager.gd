extends Node
## Game clock. 1 in-game day = DAY_REAL_SECONDS real seconds (default 48 min).

signal hour_changed(hour: int)
signal day_changed(day: int)

const DAY_REAL_SECONDS := 2880.0
const WEEKDAYS := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

var day := 1
var minutes := 8.0 * 60.0   # minutes since midnight
var time_scale := 1.0
var _last_hour := -1

func _process(delta: float) -> void:
	if not Game.is_playing or get_tree().paused:
		return
	advance(delta * 1440.0 / DAY_REAL_SECONDS * time_scale)

func advance(game_minutes: float) -> void:
	minutes += game_minutes
	while minutes >= 1440.0:
		minutes -= 1440.0
		day += 1
		day_changed.emit(day)
	var h := hour()
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)

func skip_hours(h: float) -> void:
	# advance in hourly steps so hourly systems (business income, rent) tick
	var remaining := h * 60.0
	while remaining > 0.0:
		var step := minf(60.0, remaining)
		advance(step)
		remaining -= step

func hour() -> int:
	return int(minutes / 60.0)

func weekday() -> String:
	return WEEKDAYS[(day - 1) % 7]

func is_weekend() -> bool:
	return (day - 1) % 7 >= 5

func clock_string() -> String:
	return "%02d:%02d" % [int(minutes / 60.0), int(fmod(minutes, 60.0))]

## 0 at day, 1 at deep night, smooth at dusk/dawn.
func night_factor() -> float:
	var h := minutes / 60.0
	if h >= 7.0 and h <= 18.5:
		return 0.0
	if h > 18.5 and h < 20.5:
		return (h - 18.5) / 2.0
	if h > 5.0 and h < 7.0:
		return 1.0 - (h - 5.0) / 2.0
	return 1.0

func is_night() -> bool:
	return night_factor() > 0.5

func sun_elevation() -> float:
	# degrees; peaks ~55 at 13:00, below horizon at night
	var h := minutes / 60.0
	return sin((h - 6.5) / 13.0 * PI) * 55.0

func to_dict() -> Dictionary:
	return {"day": day, "minutes": minutes}

func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	minutes = float(d.get("minutes", 480.0))
