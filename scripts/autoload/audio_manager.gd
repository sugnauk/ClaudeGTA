extends Node
## Audio: pooled 2D/3D one-shots, attached loops (engines, sirens, alarms),
## five original procedurally-composed radio stations with TTS DJ links,
## city/weather ambience, hourly clock bongs, tension music while wanted,
## and British text-to-speech for characters (Web Speech API in browsers).

const STATIONS := [
	{"id": "radio_bigsmoke", "name": "Big Smoke FM", "dj": ["You're locked on to Big Smoke FM, the sound of the city.", "Traffic's murder on the Embankment again. Stay patient, people.", "Big Smoke FM. More hits, fewer adverts, no apologies."]},
	{"id": "radio_garage", "name": "Garage Nation 97.3", "dj": ["Garage Nation, keeping it two-step all night long.", "Big shout out to everyone stuck on the Old Kent Road.", "Rewind selecta! Nah, we're keeping it moving."]},
	{"id": "radio_grime", "name": "Roadman Radio", "dj": ["Roadman Radio. East side, south side, every side.", "If the feds are on your back, this is your soundtrack.", "Sending this one out to the Docklands massive."]},
	{"id": "radio_jungle", "name": "Pirate 172", "dj": ["Pirate one seven two, broadcasting illegally from a tower block near you.", "Big up the Wandle crew, holding it down inside.", "Ofcom can't catch us, bruv."]},
	{"id": "radio_classical", "name": "Thames Classical", "dj": ["This is Thames Classical. Do take a moment to breathe.", "Coming up, more music to commute calmly by.", "Thames Classical, civilised listening for an uncivilised city."]},
]

var streams := {}
var pool2d: Array[AudioStreamPlayer] = []
var pool3d: Array[AudioStreamPlayer3D] = []
var radio: AudioStreamPlayer
var station := 0
var radio_on := true
var ambience: AudioStreamPlayer
var rain_p: AudioStreamPlayer
var wind_p: AudioStreamPlayer
var music: AudioStreamPlayer
var music_track := ""
var _dj_t := 40.0
var _voice_id := ""
var _last_hour := -1
var _bongs := 0
var _bong_t := 0.0
var _footstep_cd := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["SFX", "Music", "Voice"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")
	_load_streams()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool2d.append(p)
	for i in 24:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 8.0
		p3.max_distance = 120.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		pool3d.append(p3)
	radio = _mk_player("Music")
	ambience = _mk_player("SFX")
	rain_p = _mk_player("SFX")
	wind_p = _mk_player("SFX")
	music = _mk_player("Music")
	_pick_voice()
	apply_volumes()
	TimeManager.hour_changed.connect(_on_hour)
	WeatherManager.lightning.connect(func(): get_tree().create_timer(randf_range(0.4, 2.0)).timeout.connect(func(): play("thunder", 0.9)))

func _mk_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

func _load_streams() -> void:
	for f in ResourceLoader.list_directory("res://audio/"):
		var fn := f.trim_suffix(".import").trim_suffix(".remap")
		if not fn.ends_with(".ogg"):
			continue
		var key := fn.get_basename()
		if streams.has(key):
			continue
		var s = load("res://audio/" + fn)
		if s:
			if key.begins_with("radio_") or key.begins_with("music_") or key in ["engine_car", "engine_sport", "engine_heavy", "engine_bike", "siren_wail", "siren_twotone", "car_alarm", "shop_alarm", "rain", "city_ambience", "wind", "helicopter", "skid", "train", "crowd", "drill"]:
				s.loop = true
			streams[key] = s

func apply_volumes() -> void:
	var st: Dictionary = Game.settings
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(maxf(0.0001, st.master_volume)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, st.sfx_volume)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, st.music_volume)))

# ---------------------------------------------------------------- one-shots
func play(sname: String, vol: float = 1.0, pitch: float = 1.0) -> void:
	if not streams.has(sname):
		return
	for p in pool2d:
		if not p.playing:
			p.stream = streams[sname]
			p.volume_db = linear_to_db(maxf(0.001, vol))
			p.pitch_scale = pitch
			p.play()
			return

func play_3d(sname: String, pos: Vector3, vol: float = 1.0, pitch: float = 1.0) -> void:
	if not streams.has(sname):
		return
	if Game.camera_rig and Game.camera_rig.cam.global_position.distance_to(pos) > 140.0:
		return
	var best: AudioStreamPlayer3D = null
	for p in pool3d:
		if not p.playing:
			best = p
			break
	if best == null:
		best = pool3d[0]
		pool3d.push_back(pool3d.pop_front())
	best.stream = streams[sname]
	best.global_position = pos
	best.volume_db = linear_to_db(maxf(0.001, vol))
	best.pitch_scale = pitch * randf_range(0.95, 1.05)
	best.play()

func footstep(pos: Vector3, vol: float = 0.35) -> void:
	play_3d("footstep", pos, vol, randf_range(0.85, 1.15))

## Creates a looping 3D emitter parented to `node` (engine, siren, alarm).
func attach_loop(node: Node3D, sname: String, vol: float = 0.7, max_dist: float = 80.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = streams.get(sname)
	p.volume_db = linear_to_db(vol)
	p.unit_size = 6.0
	p.max_distance = max_dist
	p.name = "Loop_" + sname
	node.add_child(p)
	if p.stream:
		p.play()
	return p

# ---------------------------------------------------------------- radio
func radio_station_name() -> String:
	return STATIONS[station].name if radio_on else "Radio Off"

func change_station(dir: int) -> void:
	# cycle: off -> station 0 .. N-1 -> off
	var idx := station if radio_on else -1
	idx += dir
	if idx >= STATIONS.size():
		idx = -1
	elif idx < -1:
		idx = STATIONS.size() - 1
	radio_on = idx >= 0
	if radio_on:
		station = idx
	_update_radio(true)
	Game.toast(radio_station_name(), "radio")

func _update_radio(force: bool = false) -> void:
	var v = Game.player_vehicle()
	var want = radio_on and v != null and v.data.category not in ["bike"] and not Game.paused_by_ui
	if want:
		var s = streams.get(STATIONS[station].id)
		if radio.stream != s or force or not radio.playing:
			if radio.stream != s:
				radio.stream = s
				radio.play(randf() * maxf(0.1, s.get_length() - 1.0) if s else 0.0)
			elif not radio.playing:
				radio.play()
		radio.volume_db = -4.0
	elif radio.playing:
		radio.stop()

# ---------------------------------------------------------------- TTS
var _voice_tried := false

func _pick_voice() -> void:
	if _voice_tried or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	_voice_tried = true
	var voices: Array[Dictionary] = DisplayServer.tts_get_voices()
	var fallback := ""
	for v in voices:
		var lang := str(v.get("language", "")).to_lower().replace("_", "-")
		if lang.begins_with("en-gb"):
			_voice_id = str(v.get("id", ""))
			return
		if fallback == "" and lang.begins_with("en"):
			fallback = str(v.get("id", ""))
	_voice_id = fallback

func speak(text: String, pitch: float = 1.0) -> void:
	if not Game.settings.tts_enabled or text == "":
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	if _voice_id == "":
		if OS.has_feature("web"):
			_voice_tried = false   # browsers load voices asynchronously
		_pick_voice()
		if _voice_id == "":
			return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, _voice_id, int(Game.settings.sfx_volume * 100), pitch, 1.05)

# ---------------------------------------------------------------- ambience
func set_music(track: String) -> void:
	if track == music_track:
		return
	music_track = track
	if track == "":
		music.stop()
	else:
		music.stream = streams.get(track)
		music.volume_db = -8.0
		music.play()

func _on_hour(h: int) -> void:
	_bongs = (h % 12) if h % 12 != 0 else 12
	_bong_t = 0.5
	if Game.city and Game.player_pos().distance_to(Vector3(-40, 0, -40)) < 260:
		play("clock_chime", 0.5)
		_bong_t = 6.0
	else:
		_bongs = 0

func _process(delta: float) -> void:
	_update_radio()
	if not Game.is_playing:
		if ambience.playing:
			ambience.stop()
			rain_p.stop()
			wind_p.stop()
		return
	if _bongs > 0:
		_bong_t -= delta
		if _bong_t <= 0.0:
			play("clock_bong", 0.45)
			_bongs -= 1
			_bong_t = 2.6
	if not ambience.playing and streams.has("city_ambience"):
		ambience.stream = streams.city_ambience
		ambience.play()
	ambience.volume_db = linear_to_db(0.35 * (0.5 if TimeManager.is_night() else 1.0))
	var r: float = WeatherManager.rain
	if r > 0.05:
		if not rain_p.playing and streams.has("rain"):
			rain_p.stream = streams.rain
			rain_p.play()
		rain_p.volume_db = linear_to_db(maxf(0.001, r * 0.6))
	elif rain_p.playing:
		rain_p.stop()
	var high := Game.player_pos().y > 25.0
	if high and not wind_p.playing and streams.has("wind"):
		wind_p.stream = streams.wind
		wind_p.play()
	elif not high and wind_p.playing:
		wind_p.stop()
	# wanted music
	var stars: int = WantedManager.stars if "stars" in WantedManager else 0
	set_music("music_tension" if stars >= 2 and not radio.playing else "")
	# DJ links
	if radio.playing:
		_dj_t -= delta
		if _dj_t <= 0.0:
			_dj_t = randf_range(70.0, 140.0)
			var lines: Array = STATIONS[station].dj
			var line: String = lines[randi() % lines.size()]
			Game.subtitle.emit(STATIONS[station].name, line)
			speak(line, 1.1)
