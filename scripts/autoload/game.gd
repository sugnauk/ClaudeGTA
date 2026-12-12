extends Node
## Core game singleton: shared references, materials, global signals, input map,
## settings and small utility helpers. Systems communicate through signals here
## (or their own signals) to stay decoupled.

signal game_started
signal player_spawned(player)
signal player_entered_vehicle(vehicle)
signal player_exited_vehicle(vehicle)
signal notify(text: String, kind: String)
signal subtitle(speaker: String, text: String)
signal player_died
signal player_respawned
signal world_ready

const VERSION := "0.1.0"
const START_POS := Vector3(-118, 0.2, 168)

var is_playing := false
var paused_by_ui := false
var world: Node3D = null
var world_root: Node3D = null      # dynamic objects parent
var city = null                     # CityLayout
var player = null                   # PlayerController
var camera_rig = null
var rng := RandomNumberGenerator.new()

var voxel_mat: ShaderMaterial
var voxel_mat_fine: ShaderMaterial  # vehicles/characters (finer grain)
var glass_mat: StandardMaterial3D
var water_mat: ShaderMaterial
var lamp_mats := {}

var settings := {
	"fuel_enabled": true,
	"master_volume": 0.8,
	"music_volume": 0.7,
	"sfx_volume": 0.9,
	"mouse_sensitivity": 0.25,
	"invert_y": false,
	"quality": 1,          # 0 low, 1 medium, 2 high
	"tts_enabled": true,
	"subtitles": true,
	"traffic_density": 1.0,
	"ped_density": 1.0,
	"show_fps": false,
	"colorblind_hud": false,
	"touch_controls": 0,   # 0 auto (on when a touchscreen is used), 1 always on, 2 off
}

func _ready() -> void:
	rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_materials()
	_setup_input()
	_load_settings()

func _build_materials() -> void:
	var sh: Shader = load("res://shaders/voxel.gdshader")
	voxel_mat = ShaderMaterial.new()
	voxel_mat.shader = sh
	voxel_mat_fine = ShaderMaterial.new()
	voxel_mat_fine.shader = sh
	voxel_mat_fine.set_shader_parameter("cell_size", 10.0)
	voxel_mat_fine.set_shader_parameter("grain", 0.03)
	voxel_mat_fine.set_shader_parameter("base_rough", 0.45)
	voxel_mat_fine.set_shader_parameter("edge_dark", 0.05)
	glass_mat = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.08, 0.1, 0.13, 0.75)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.05
	glass_mat.metallic = 0.6
	glass_mat.vertex_color_use_as_albedo = true
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	for k in ["red", "amber", "green", "off", "white", "brake", "indicator", "blue", "headlight"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var c := Color(0.15, 0.15, 0.15)
		match k:
			"red": c = Color(1.0, 0.1, 0.05)
			"amber": c = Color(1.0, 0.6, 0.0)
			"green": c = Color(0.1, 1.0, 0.35)
			"white": c = Color(1, 0.97, 0.85)
			"brake": c = Color(1.0, 0.05, 0.05)
			"indicator": c = Color(1.0, 0.55, 0.0)
			"blue": c = Color(0.1, 0.3, 1.0)
			"headlight": c = Color(1, 1, 0.9)
		m.albedo_color = c
		if k != "off":
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 3.0
		lamp_mats[k] = m

# ---------------------------------------------------------------- input
func _key(action: String, keys: Array, joy_buttons: Array = [], joy_axes: Array = [], mouse: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in joy_buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)
	for a in joy_axes:
		var m := InputEventJoypadMotion.new()
		m.axis = a[0]
		m.axis_value = a[1]
		InputMap.action_add_event(action, m)
	for mb in mouse:
		var me := InputEventMouseButton.new()
		me.button_index = mb
		InputMap.action_add_event(action, me)

func _setup_input() -> void:
	_key("move_forward", [KEY_W], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_key("move_back", [KEY_S], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_key("move_left", [KEY_A], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_key("move_right", [KEY_D], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_key("look_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_key("look_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_key("look_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_key("look_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_key("sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK])
	_key("jump", [KEY_SPACE], [JOY_BUTTON_A])
	_key("crouch", [KEY_C], [JOY_BUTTON_RIGHT_STICK])
	_key("interact", [KEY_F, KEY_E], [JOY_BUTTON_Y])
	_key("passenger", [KEY_G], [JOY_BUTTON_X])
	_key("attack", [], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], [MOUSE_BUTTON_LEFT])
	_key("aim", [], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]], [MOUSE_BUTTON_RIGHT])
	_key("block", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_key("dodge", [KEY_ALT], [JOY_BUTTON_B])
	_key("reload", [KEY_R], [JOY_BUTTON_X])
	_key("cover", [KEY_V], [JOY_BUTTON_RIGHT_SHOULDER])
	_key("next_weapon", [KEY_X], [JOY_BUTTON_DPAD_RIGHT], [], [MOUSE_BUTTON_WHEEL_DOWN])
	_key("prev_weapon", [KEY_Z], [JOY_BUTTON_DPAD_LEFT], [], [MOUSE_BUTTON_WHEEL_UP])
	_key("surrender", [KEY_H], [JOY_BUTTON_DPAD_DOWN])
	_key("phone", [KEY_TAB, KEY_UP], [JOY_BUTTON_DPAD_UP])
	_key("map", [KEY_M], [JOY_BUTTON_BACK])
	_key("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	# vehicle
	_key("accelerate", [KEY_W], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_key("brake", [KEY_S], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_key("steer_left", [KEY_A], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_key("steer_right", [KEY_D], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_key("handbrake", [KEY_SPACE], [JOY_BUTTON_A])
	_key("horn", [KEY_H], [JOY_BUTTON_LEFT_STICK])
	_key("headlights", [KEY_L], [JOY_BUTTON_DPAD_DOWN])
	_key("radio_next", [KEY_PERIOD], [JOY_BUTTON_DPAD_RIGHT])
	_key("radio_prev", [KEY_COMMA], [JOY_BUTTON_DPAD_LEFT])
	_key("indicator_left", [KEY_BRACKETLEFT], [])
	_key("indicator_right", [KEY_BRACKETRIGHT], [])
	_key("look_behind", [KEY_B], [JOY_BUTTON_RIGHT_STICK])
	_key("flip_vehicle", [KEY_T], [JOY_BUTTON_BACK])
	_key("dev_console", [KEY_QUOTELEFT, KEY_F1], [])
	_key("quick_save", [KEY_F5], [])
	_key("ui_phone_back", [KEY_BACKSPACE], [JOY_BUTTON_B])

## With on-screen touch controls the emulated mouse clicks that every tap
## generates must not also fire or aim, so mouse buttons are unbound from those.
func set_touch_bindings(touch: bool) -> void:
	for pair in [["attack", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		for e in InputMap.action_get_events(pair[0]):
			if e is InputEventMouseButton:
				InputMap.action_erase_event(pair[0], e)
		if not touch:
			var me := InputEventMouseButton.new()
			me.button_index = pair[1]
			InputMap.action_add_event(pair[0], me)

# ---------------------------------------------------------------- settings
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		for k in settings.keys():
			settings[k] = cfg.get_value("settings", k, settings[k])
	elif OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile"):
		# first run on a phone/tablet: lighter defaults
		settings.quality = 0
		settings.traffic_density = 0.7
		settings.ped_density = 0.6
	apply_settings()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("settings", k, settings[k])
	cfg.save("user://settings.cfg")
	apply_settings()

func apply_settings() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, settings.master_volume)))
	var am := get_node_or_null("/root/AudioManager")
	if am and am.is_node_ready():
		am.apply_volumes()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

# ---------------------------------------------------------------- helpers
func toast(text: String, kind: String = "info") -> void:
	notify.emit(text, kind)

func say(speaker: String, text: String, voice_pitch: float = 1.0) -> void:
	subtitle.emit(speaker, text)
	AudioManager.speak(text, voice_pitch)

func player_pos() -> Vector3:
	if player and is_instance_valid(player):
		return player.global_position
	return START_POS

func player_vehicle():
	if player and is_instance_valid(player):
		return player.vehicle
	return null

func player_node_3d() -> Node3D:
	var v = player_vehicle()
	if v:
		return v
	return player

static func money_str(v: float) -> String:
	var neg := v < 0
	var n := int(absf(round(v)))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-£" if neg else "£") + s + out

static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)

static func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func spawn(node: Node, pos: Vector3 = Vector3.INF) -> Node:
	if world_root == null:
		return node
	world_root.add_child(node)
	if pos != Vector3.INF and node is Node3D:
		node.global_position = pos
	return node

func pause_game(on: bool) -> void:
	paused_by_ui = on
	get_tree().paused = on
