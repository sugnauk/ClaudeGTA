extends Node
## Dynamic weather: clear, cloudy, overcast, drizzle, rain, thunderstorm, fog.
## Drives fog, sky tint, rain particles, global wetness (road reflections),
## vehicle grip, pedestrian behaviour and ambient audio.

signal weather_changed(state: String)
signal lightning

const STATES := {
	"clear": {"cloud": 0.1, "rain": 0.0, "fog": 0.0006, "next": {"cloudy": 0.6, "clear": 0.4}},
	"cloudy": {"cloud": 0.5, "rain": 0.0, "fog": 0.0009, "next": {"clear": 0.3, "overcast": 0.45, "cloudy": 0.25}},
	"overcast": {"cloud": 0.85, "rain": 0.0, "fog": 0.0013, "next": {"drizzle": 0.4, "cloudy": 0.3, "fog": 0.15, "rain": 0.15}},
	"drizzle": {"cloud": 0.9, "rain": 0.35, "fog": 0.0016, "next": {"rain": 0.35, "overcast": 0.45, "drizzle": 0.2}},
	"rain": {"cloud": 1.0, "rain": 0.75, "fog": 0.002, "next": {"drizzle": 0.4, "thunderstorm": 0.25, "overcast": 0.35}},
	"thunderstorm": {"cloud": 1.0, "rain": 1.0, "fog": 0.0026, "next": {"rain": 0.7, "overcast": 0.3}},
	"fog": {"cloud": 0.7, "rain": 0.0, "fog": 0.009, "next": {"overcast": 0.6, "cloudy": 0.4}},
}

var state := "cloudy"
var cloud := 0.5
var rain := 0.0
var fog_density := 0.001
var wetness := 0.0
var _timer := 240.0
var _lightning_t := 10.0
var flash := 0.0
var forced := false

func _process(delta: float) -> void:
	if not Game.is_playing:
		return
	var target: Dictionary = STATES[state]
	cloud = move_toward(cloud, target.cloud, delta * 0.02)
	rain = move_toward(rain, target.rain, delta * 0.03)
	fog_density = lerpf(fog_density, target.fog, delta * 0.05)
	if rain > 0.05:
		wetness = minf(1.0, wetness + rain * delta * 0.02)
	else:
		wetness = maxf(0.0, wetness - delta * 0.004)
	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("night_factor", TimeManager.night_factor())
	if not forced:
		_timer -= delta * TimeManager.time_scale
		if _timer <= 0.0:
			_timer = Game.rng.randf_range(180.0, 420.0)
			_pick_next()
	if state == "thunderstorm":
		_lightning_t -= delta
		if _lightning_t <= 0.0:
			_lightning_t = Game.rng.randf_range(6.0, 20.0)
			flash = 1.0
			lightning.emit()
	flash = maxf(0.0, flash - delta * 3.0)

func _pick_next() -> void:
	var opts: Dictionary = STATES[state].next
	var r := Game.rng.randf()
	var acc := 0.0
	for k in opts.keys():
		acc += opts[k]
		if r <= acc:
			set_weather(k)
			return

func set_weather(s: String, force: bool = false) -> void:
	if not STATES.has(s):
		return
	forced = force
	if s != state:
		state = s
		weather_changed.emit(s)

func is_raining() -> bool:
	return rain > 0.2

func grip_factor() -> float:
	return 1.0 - wetness * 0.22 - (0.05 if state == "fog" else 0.0)

func display_name() -> String:
	return {"clear": "Sunny", "cloudy": "Cloudy", "overcast": "Overcast", "drizzle": "Drizzle", "rain": "Rain", "thunderstorm": "Thunderstorm", "fog": "Fog"}[state]

func to_dict() -> Dictionary:
	return {"state": state, "wetness": wetness}

func from_dict(d: Dictionary) -> void:
	state = d.get("state", "cloudy")
	wetness = float(d.get("wetness", 0.0))
	var t: Dictionary = STATES[state]
	cloud = t.cloud
	rain = t.rain
