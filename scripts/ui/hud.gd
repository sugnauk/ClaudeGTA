class_name HUD
extends Control
## In-game HUD: money, reputation, clock/weather, wanted stars + search meter,
## minimap, health/armour/stamina, weapon/ammo, vehicle panel (speed, gear,
## fuel, damage, radio), interaction prompt, objective, guide tip, toasts,
## subtitles, banners, progress bars (hold/arrest), race & job info, crosshair.

var money_l: Label
var rep_l: Label
var clock_l: Label
var stars_l: Label
var search_bar: ProgressBar
var minimap: MapView
var hp_bar: ProgressBar
var ar_bar: ProgressBar
var st_bar: ProgressBar
var weapon_l: Label
var veh_panel: PanelContainer
var veh_l: Label
var prompt_l: Label
var objective_l: Label
var guide_l: Label
var toasts: VBoxContainer
var subtitle_l: Label
var banner_l: Label
var progress: ProgressBar
var progress_l: Label
var race_l: Label
var job_l: Label
var crosshair: Label
var fps_l: Label
var click_l: Label
var district_l: Label
var _banner_t := 0.0
var _sub_t := 0.0
var _district := ""
var _district_t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	money_l = _label(Vector2(30, 24), 30, HORIZONTAL_ALIGNMENT_LEFT)
	rep_l = _label(Vector2(30, 64), 18, HORIZONTAL_ALIGNMENT_LEFT)
	clock_l = _label(Vector2(1490, 24), 26, HORIZONTAL_ALIGNMENT_RIGHT, 400)
	stars_l = _label(Vector2(1490, 62), 40, HORIZONTAL_ALIGNMENT_RIGHT, 400)
	stars_l.add_theme_color_override("font_color", Color(1, 0.85, 0.2))
	search_bar = ProgressBar.new()
	search_bar.position = Vector2(1690, 116)
	search_bar.size = Vector2(200, 10)
	search_bar.show_percentage = false
	add_child(search_bar)
	district_l = _label(Vector2(560, 950), 34, HORIZONTAL_ALIGNMENT_CENTER, 800)
	minimap = MapView.new()
	minimap.follow = true
	minimap.position = Vector2(30, 760)
	minimap.size = Vector2(290, 290)
	add_child(minimap)
	hp_bar = _bar(Vector2(30, 1056), Color(0.3, 0.85, 0.35))
	ar_bar = _bar(Vector2(30, 1066), Color(0.4, 0.6, 1.0))
	st_bar = _bar(Vector2(30, 1076), Color(0.95, 0.85, 0.3))
	hp_bar.size.x = 290
	ar_bar.size.x = 290
	st_bar.size.x = 290
	weapon_l = _label(Vector2(1490, 990), 24, HORIZONTAL_ALIGNMENT_RIGHT, 400)
	veh_panel = PanelContainer.new()
	veh_panel.position = Vector2(1580, 820)
	veh_panel.custom_minimum_size = Vector2(310, 150)
	add_child(veh_panel)
	veh_l = Label.new()
	veh_l.add_theme_font_size_override("font_size", 20)
	veh_panel.add_child(veh_l)
	prompt_l = _label(Vector2(560, 760), 26, HORIZONTAL_ALIGNMENT_CENTER, 800)
	objective_l = _label(Vector2(410, 30), 26, HORIZONTAL_ALIGNMENT_CENTER, 1100)
	objective_l.add_theme_color_override("font_color", Color(1, 0.9, 0.45))
	guide_l = _label(Vector2(410, 70), 19, HORIZONTAL_ALIGNMENT_CENTER, 1100)
	guide_l.add_theme_color_override("font_color", Color(0.7, 0.95, 1.0))
	toasts = VBoxContainer.new()
	toasts.position = Vector2(1430, 160)
	toasts.size = Vector2(460, 500)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)
	subtitle_l = _label(Vector2(360, 880), 26, HORIZONTAL_ALIGNMENT_CENTER, 1200)
	banner_l = _label(Vector2(260, 380), 96, HORIZONTAL_ALIGNMENT_CENTER, 1400)
	banner_l.add_theme_constant_override("outline_size", 16)
	progress = ProgressBar.new()
	progress.position = Vector2(760, 700)
	progress.size = Vector2(400, 22)
	progress.max_value = 1.0
	progress.show_percentage = false
	add_child(progress)
	progress_l = _label(Vector2(560, 664), 22, HORIZONTAL_ALIGNMENT_CENTER, 800)
	race_l = _label(Vector2(30, 140), 26, HORIZONTAL_ALIGNMENT_LEFT, 500)
	job_l = _label(Vector2(410, 104), 20, HORIZONTAL_ALIGNMENT_CENTER, 1100)
	job_l.add_theme_color_override("font_color", Color(0.5, 1, 1))
	crosshair = _label(Vector2(940, 520), 32, HORIZONTAL_ALIGNMENT_CENTER, 40)
	crosshair.text = "+"
	fps_l = _label(Vector2(30, 100), 16, HORIZONTAL_ALIGNMENT_LEFT)
	click_l = _label(Vector2(560, 600), 22, HORIZONTAL_ALIGNMENT_CENTER, 800)
	click_l.text = "Click to control the camera"
	click_l.visible = false
	Game.notify.connect(_on_toast)
	Game.subtitle.connect(_on_subtitle)
	MissionManager.objective_changed.connect(func(t): objective_l.text = t)
	JobManager.job_changed.connect(func(t): job_l.text = t)
	InteractionManager.prompt_changed.connect(func(t): prompt_l.text = (("[USE]  " if UIManager.touch_mode else "[F]  ") + t) if t != "" else "")

## Touch layout moves the minimap, bars and vehicle panel to the top-left so the
## bottom corners are free for the virtual stick and buttons.
func set_touch_layout(on: bool) -> void:
	if on:
		minimap.position = Vector2(30, 205)
		minimap.size = Vector2(230, 230)
		for i in 3:
			var b: ProgressBar = [hp_bar, ar_bar, st_bar][i]
			b.position = Vector2(30, 440 + i * 10)
			b.size.x = 230
		veh_panel.position = Vector2(280, 205)
		weapon_l.position = Vector2(1490, 128)
		toasts.position = Vector2(1430, 180)
	else:
		minimap.position = Vector2(30, 760)
		minimap.size = Vector2(290, 290)
		for i in 3:
			var b: ProgressBar = [hp_bar, ar_bar, st_bar][i]
			b.position = Vector2(30, 1056 + i * 10)
			b.size.x = 290
		veh_panel.position = Vector2(1580, 820)
		weapon_l.position = Vector2(1490, 990)
		toasts.position = Vector2(1430, 160)

func _label(pos: Vector2, fs: int, align: int, w: float = 600) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(w, fs + 10)
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > 700 else TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _bar(pos: Vector2, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.position = pos
	b.size = Vector2(200, 8)
	b.show_percentage = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	b.add_theme_stylebox_override("fill", sb)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	b.add_theme_stylebox_override("background", bg)
	add_child(b)
	return b

func _on_toast(text: String, kind: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	var cols := {"error": Color(1, 0.45, 0.45), "police": Color(0.55, 0.7, 1.0), "money": Color(0.5, 1.0, 0.55), "success": Color(0.6, 1.0, 0.6),
		"rep": Color(1.0, 0.8, 0.4), "danger": Color(1, 0.4, 0.2), "guide": Color(0.7, 0.95, 1.0), "event": Color(1, 0.7, 1), "phone": Color(0.8, 0.9, 1)}
	var col: Color = cols.get(kind, Color.WHITE)
	if Game.settings.colorblind_hud and kind in ["error", "danger"]:
		col = Color(1, 0.6, 0.0)
	l.add_theme_color_override("font_color", col)
	toasts.add_child(l)
	if toasts.get_child_count() > 6:
		toasts.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

func _on_subtitle(speaker: String, text: String) -> void:
	if not Game.settings.subtitles:
		return
	subtitle_l.text = "%s: %s" % [speaker, text] if speaker != "" else text
	_sub_t = 3.0 + text.length() * 0.05

func banner(text: String, col: Color) -> void:
	banner_l.text = text
	banner_l.add_theme_color_override("font_color", col)
	banner_l.modulate.a = 1.0
	_banner_t = 2.2

func _process(delta: float) -> void:
	var p = Game.player
	visible = Game.is_playing and not UIManager.hud_hidden
	if not visible or p == null or not is_instance_valid(p):
		return
	click_l.visible = not UIManager.touch_mode and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not UIManager.any_window() and not UIManager.phone_open
	money_l.text = Game.money_str(EconomyManager.cash) + ("   bank " + Game.money_str(EconomyManager.bank) if EconomyManager.bank > 0 else "") + ("   dirty " + Game.money_str(EconomyManager.dirty) if EconomyManager.dirty > 0 else "")
	rep_l.text = "%s  •  %d rep" % [ReputationManager.stage_name(), ReputationManager.rep]
	clock_l.text = "%s  Day %d  %s  •  %s" % [TimeManager.weekday(), TimeManager.day, TimeManager.clock_string(), WeatherManager.display_name()]
	var s := WantedManager.stars
	stars_l.text = "★".repeat(s) + "☆".repeat(5 - s) if s > 0 else ""
	stars_l.modulate.a = 1.0 if WantedManager.seen or fmod(Time.get_ticks_msec() / 400.0, 2.0) < 1.3 else 0.35
	search_bar.visible = s > 0 and not WantedManager.seen
	search_bar.value = WantedManager.search_progress() * 100.0
	if PrisonManager.in_prison:
		stars_l.text = "HMP Wandle — %s left" % PrisonManager.sentence_left_str()
		stars_l.add_theme_font_size_override("font_size", 24)
	else:
		stars_l.add_theme_font_size_override("font_size", 40)
	hp_bar.value = p.health
	ar_bar.value = p.armour
	ar_bar.visible = p.armour > 0.0
	st_bar.value = p.stamina
	st_bar.visible = p.stamina < 99.0
	# weapon
	if p.weapon_id != "":
		var it: ItemData = InventoryManager.item(p.weapon_id)
		var ammo := ""
		if it and Combat.is_firearm(it.weapon_kind):
			ammo = "  %d / %d" % [p.mag.get(p.weapon_id, 0), InventoryManager.count(it.ammo_id)]
		weapon_l.text = (it.display_name if it else "") + ammo
	else:
		weapon_l.text = "Fists" if p.vehicle == null else ""
	crosshair.visible = p.aiming and p.weapon_id != ""
	# vehicle
	var v = p.vehicle
	veh_panel.visible = v != null
	if not UIManager.touch_mode:
		weapon_l.position.y = 780 if v else 990
	if v:
		var mph: float = absf(v.speed_fwd) * 2.237
		var lines := "%d mph   G%s\n" % [int(mph), "R" if v.speed_fwd < -0.5 else str(v.gear)]
		lines += "Fuel %d%%   Condition %d%%\n" % [int(v.fuel / v.data.fuel_capacity * 100.0) if Game.settings.fuel_enabled else 100, int(v.condition() * 100)]
		lines += "%s\n" % AudioManager.radio_station_name()
		lines += "%s %s%s" % [v.data.make, v.data.display_name, "  [HOT]" if v.hot else ""]
		veh_l.text = lines
	# district banner on change
	if Game.city:
		var d = Game.city.district_name(p.global_position)
		if d != _district:
			_district = d
			_district_t = 3.0
			district_l.text = d + "\n" + Game.city.street_name_at(p.global_position)
	_district_t -= delta
	district_l.modulate.a = clampf(_district_t, 0.0, 1.0)
	guide_l.text = MissionManager.guide_text()
	# progress
	var prog := InteractionManager.hold_progress()
	var label := InteractionManager.hold.get("label", "") as String
	if PoliceManager.arrest_progress() > 0.0:
		prog = PoliceManager.arrest_progress()
		label = "BEING ARRESTED"
	progress.visible = prog > 0.0
	progress_l.visible = prog > 0.0
	progress.value = prog
	progress_l.text = label
	# race
	if RacingManager.is_racing():
		var a: Dictionary = RacingManager.active
		race_l.text = "Pos %d/%d\nLap %d/%d   CP %d/%d\n%s" % [RacingManager.position_now(), a.opps.size() + 1, mini(a.lap, a.laps), a.laps, (a.cp - 1) % a.pts.size() + 1, a.pts.size(), RacingManager._fmt(a.t)]
		if a.kind == "drift":
			race_l.text += "\nDrift %d" % int(a.score)
	else:
		race_l.text = ""
	_banner_t -= delta
	banner_l.modulate.a = clampf(_banner_t, 0.0, 1.0)
	_sub_t -= delta
	if _sub_t <= 0.0:
		subtitle_l.text = ""
	fps_l.visible = Game.settings.show_fps
	if fps_l.visible:
		fps_l.text = "%d FPS  chunks %d  veh %d  peds %d" % [Engine.get_frames_per_second(), WorldStreamingManager.stats_built, VehicleManager.active.size(), PedestrianManager.ambient.size()]
