extends Control
class_name TouchControls
## On-screen controls for phones and tablets (web build on mobile).
## Multi-touch: a floating left stick (walk / steer), drag anywhere free to look,
## and context buttons that change between on-foot and driving. Buttons inject
## real InputEventActions, so every system reacts exactly as it does to a key or pad.

const STICK_R := 120.0

var enabled := false
var touches := {}          # index -> {kind, id, start, pos}
var stick := Vector2.ZERO  # -1..1
var stick_base := Vector2.ZERO
var held := {}             # button id -> true
var aim_toggle := false
var _pressed_actions := {} # action -> strength currently applied by us
var _was_vehicle := false

# id, label, action, mode (hold/tap/toggle), context (foot/car/sys), anchor offset from bottom-right (or top-left for sys), radius
const BUTTONS := [
	["attack", "HIT", "attack", "hold", "foot", Vector2(-180, -210), 92.0],
	["jump", "JUMP", "jump", "hold", "foot", Vector2(-380, -130), 72.0],
	["aim", "AIM", "aim", "toggle", "foot", Vector2(-180, -420), 66.0],
	["sprint", "RUN", "sprint", "hold", "foot", Vector2(-390, -320), 62.0],
	["use", "USE", "interact", "tap", "foot", Vector2(-580, -150), 64.0],
	["crouch", "DUCK", "crouch", "tap", "foot", Vector2(-120, -590), 48.0],
	["reload", "RLD", "reload", "tap", "foot", Vector2(-260, -560), 48.0],
	["swap", "SWAP", "next_weapon", "tap", "foot", Vector2(-410, -500), 48.0],
	["dodge", "ROLL", "dodge", "tap", "foot", Vector2(-570, -340), 52.0],
	["block", "BLOCK", "block", "hold", "foot", Vector2(-560, -500), 46.0],
	["ride", "RIDE", "passenger", "tap", "foot", Vector2(-730, -150), 46.0],
	["gas", "GAS", "", "hold", "car", Vector2(-180, -230), 100.0],
	["brake", "BRAKE", "", "hold", "car", Vector2(-410, -150), 80.0],
	["handbrake", "DRIFT", "handbrake", "hold", "car", Vector2(-400, -360), 64.0],
	["exit", "EXIT", "interact", "tap", "car", Vector2(-160, -480), 56.0],
	["horn", "HORN", "horn", "hold", "car", Vector2(-600, -150), 52.0],
	["lights", "LIGHT", "headlights", "tap", "car", Vector2(-300, -560), 44.0],
	["radio", "RADIO", "radio_next", "tap", "car", Vector2(-430, -540), 44.0],
	["behind", "BACK", "look_behind", "hold", "car", Vector2(-590, -340), 46.0],
	["flip", "FLIP", "flip_vehicle", "tap", "car", Vector2(-570, -500), 42.0],
	["fire", "FIRE", "", "hold", "car", Vector2(-760, -200), 54.0],
	["phone", "PHONE", "phone", "tap", "sys", Vector2(70, 150), 42.0],
	["map", "MAP", "map", "tap", "sys", Vector2(170, 150), 42.0],
	["pause", "II", "pause", "tap", "sys", Vector2(270, 150), 42.0],
	["full", "FULL", "", "tap", "sys", Vector2(370, 150), 42.0],
]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS

## Visible canvas size (with 'expand' stretch this is wider than 1920 on phones).
func _vs() -> Vector2:
	return get_viewport_rect().size

func _ctx() -> String:
	return "car" if Game.player and is_instance_valid(Game.player) and Game.player.vehicle else "foot"

func _gameplay_visible() -> bool:
	return not UIManager.phone_open and not UIManager.map_panel.visible

func _btn_pos(b: Array) -> Vector2:
	if b[4] == "sys":
		return b[5]
	return _vs() + b[5]

func _button_shown(b: Array) -> bool:
	if b[0] == "full":
		return OS.has_feature("web") and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN
	if b[4] == "sys":
		return true
	if not _gameplay_visible() or b[4] != _ctx():
		return false
	if b[0] == "fire":
		return Game.player.weapon_id != ""
	return true

func _button_at(p: Vector2) -> Array:
	for b in BUTTONS:
		if _button_shown(b) and p.distance_to(_btn_pos(b)) <= b[6] * 1.15:
			return b
	return []

func _stick_zone(p: Vector2) -> bool:
	return _gameplay_visible() and p.x < _vs().x * 0.42 and p.y > _vs().y * 0.42

# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not enabled and int(Game.settings.get("touch_controls", 0)) == 0:
		UIManager.set_touch_mode(true)   # auto-detect on first real touch
	if not enabled or not visible:
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = make_input_local(event).position
		if event.pressed:
			var b := _button_at(p)
			if not b.is_empty():
				touches[event.index] = {"kind": "btn", "id": b[0], "pos": p}
				_press_button(b)
				get_viewport().set_input_as_handled()
			elif _stick_zone(p):
				touches[event.index] = {"kind": "stick", "pos": p}
				stick_base = p
				stick = Vector2.ZERO
				get_viewport().set_input_as_handled()
			elif _gameplay_visible():
				touches[event.index] = {"kind": "look", "pos": p}
		else:
			var t = touches.get(event.index)
			if t:
				if t.kind == "btn":
					_release_button(t.id)
				elif t.kind == "stick":
					stick = Vector2.ZERO
				touches.erase(event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var t = touches.get(event.index)
		if t == null:
			return
		var ev: InputEventScreenDrag = make_input_local(event)
		t.pos = ev.position
		match t.kind:
			"stick":
				var off: Vector2 = ev.position - stick_base
				if off.length() > STICK_R:
					# floating stick: drag the base along so direction changes stay responsive
					stick_base = ev.position - off.limit_length(STICK_R)
					off = off.limit_length(STICK_R)
				stick = off / STICK_R
			"look":
				var cam = Game.camera_rig
				if cam and is_instance_valid(cam):
					var sens: float = 0.002 + float(Game.settings.mouse_sensitivity) * 0.012
					cam.yaw -= ev.relative.x * sens
					cam.pitch = clampf(cam.pitch - ev.relative.y * sens * 0.8 * (-1.0 if Game.settings.invert_y else 1.0), -1.35, 0.9)
					cam._idle_look = 0.0
		queue_redraw()

func _find(id: String) -> Array:
	for b in BUTTONS:
		if b[0] == id:
			return b
	return []

func _send(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(e)

func _press_button(b: Array) -> void:
	held[b[0]] = true
	match b[3]:
		"hold":
			if b[2] != "":
				_send(b[2], true)
		"tap":
			if b[0] == "full":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			else:
				_send(b[2], true)
		"toggle":
			aim_toggle = not aim_toggle
			_send(b[2], aim_toggle)

func _release_button(id: String) -> void:
	held.erase(id)
	var b := _find(id)
	if b.is_empty():
		return
	match b[3]:
		"hold":
			if b[2] != "":
				_send(b[2], false)
		"tap":
			if b[2] != "":
				_send(b[2], false)

func _apply(action: String, strength: float) -> void:
	if strength > 0.05:
		Input.action_press(action, clampf(strength, 0.0, 1.0))
		_pressed_actions[action] = strength
	elif _pressed_actions.has(action):
		Input.action_release(action)
		_pressed_actions.erase(action)

func release_all() -> void:
	for id in held.keys():
		_release_button(id)
	held.clear()
	touches.clear()
	stick = Vector2.ZERO
	for a in _pressed_actions.keys():
		Input.action_release(a)
	_pressed_actions.clear()
	if aim_toggle:
		aim_toggle = false
		_send("aim", false)

# ------------------------------------------------------------------ per frame
func _process(_delta: float) -> void:
	var show := enabled and Game.is_playing and Game.player != null and not UIManager.any_window_blocking()
	if show != visible:
		visible = show
		if not show:
			release_all()
	if not visible:
		return
	var in_car := _ctx() == "car"
	if in_car != _was_vehicle:
		_was_vehicle = in_car
		release_all()
	var s := stick if stick.length() > 0.12 else Vector2.ZERO
	if in_car:
		_apply("steer_left", -s.x)
		_apply("steer_right", s.x)
		_apply("accelerate", 1.0 if held.has("gas") else 0.0)
		_apply("brake", 1.0 if held.has("brake") else 0.0)
		var firing := held.has("fire")
		_apply("aim", 1.0 if firing else 0.0)
		_apply("attack", 1.0 if firing else 0.0)
	else:
		_apply("move_left", -s.x)
		_apply("move_right", s.x)
		_apply("move_forward", -s.y)
		_apply("move_back", s.y)
	queue_redraw()

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	if not visible:
		return
	var font := ThemeDB.fallback_font
	# stick
	if _gameplay_visible():
		var base := stick_base if _has_stick_touch() else Vector2(250, _vs().y - 250)
		draw_circle(base, STICK_R, Color(0, 0, 0, 0.22))
		draw_arc(base, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
		draw_circle(base + stick * STICK_R, 52, Color(1, 1, 1, 0.45 if _has_stick_touch() else 0.25))
	var prompt := UIManager.hud.prompt_l.text != "" if UIManager.hud else false
	for b in BUTTONS:
		if not _button_shown(b):
			continue
		var p := _btn_pos(b)
		var r: float = b[6]
		var on: bool = held.has(b[0]) or (b[0] == "aim" and aim_toggle)
		var col := Color(0.05, 0.05, 0.08, 0.5)
		if on:
			col = Color(0.95, 0.75, 0.2, 0.7)
		elif b[0] in ["use", "exit"] and prompt:
			col = Color(0.15, 0.5, 0.2, 0.65)
		draw_circle(p, r, col)
		draw_arc(p, r, 0, TAU, 40, Color(1, 1, 1, 0.55), 3.0)
		var fs := int(clampf(r * 0.42, 18, 34))
		draw_string(font, p + Vector2(-r, fs * 0.35), b[1], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(1, 1, 1, 0.92))

func _has_stick_touch() -> bool:
	for t in touches.values():
		if t.kind == "stick":
			return true
	return false
