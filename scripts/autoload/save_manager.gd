extends Node
## Persistent local saves (user:// — IndexedDB in browsers). Versioned JSON
## with a checksum, rotating backups (3), migration hook for old versions,
## autosave on safe events, and anti-duplication rules: no saving while wanted,
## in prison, mid-contract or mid-race; a save counter detects stale copies.
## Wanted level and active pursuits are never stored, so they can't reappear.

signal saved(slot: int)
signal loaded(slot: int)

const VERSION := 3
const SALT := "big-smoke-v3"
const SLOTS := 3
var slot := 1
var save_counter := 0
var _autosave_t := 300.0
var play_time := 0.0

func _path(s: int, backup: int = 0) -> String:
	return "user://saves/slot%d%s.json" % [s, "" if backup == 0 else ".bak%d" % backup]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://saves")
	MissionManager.mission_ended.connect(func(_m, ok): if ok: autosave())
	PropertyManager.properties_changed.connect(autosave)

func can_save() -> String:
	if not Game.is_playing or Game.player == null:
		return "Not in game"
	if WantedManager.stars > 0:
		return "Can't save while wanted"
	if PrisonManager.in_prison:
		return "Can't save in prison"
	if not MissionManager.active.is_empty():
		return "Can't save during a contract"
	if RacingManager.is_racing():
		return "Can't save during a race"
	if Game.player.dead:
		return "Can't save now"
	return ""

func autosave() -> void:
	if can_save() == "":
		save_game(slot, true)

func _process(delta: float) -> void:
	if not Game.is_playing:
		return
	play_time += delta
	_autosave_t -= delta
	if _autosave_t <= 0.0:
		_autosave_t = 300.0
		autosave()

func build_data() -> Dictionary:
	var p = Game.player
	return {
		"version": VERSION, "game_version": Game.VERSION, "counter": save_counter, "saved_at": Time.get_datetime_string_from_system(),
		"play_time": play_time,
		"player": {"appearance": p.appearance, "health": p.health, "armour": p.armour, "weapon": p.weapon_id,
			"pos": [p.global_position.x, p.global_position.y, p.global_position.z] if p.vehicle == null else [], "yaw": p.rotation.y},
		"time": TimeManager.to_dict(), "weather": WeatherManager.to_dict(),
		"economy": EconomyManager.to_dict(), "inventory": InventoryManager.to_dict(), "skills": SkillManager.to_dict(),
		"stats": StatsManager.to_dict(), "rep": ReputationManager.to_dict(), "gangs": GangManager.to_dict(),
		"vehicles": VehicleOwnershipManager.to_dict(), "market": VehicleMarketManager.to_dict(), "missions": MissionManager.to_dict(),
		"properties": PropertyManager.to_dict(), "businesses": BusinessManager.to_dict(), "racing": RacingManager.to_dict(),
		"settings_snapshot": {"fuel": Game.settings.fuel_enabled},
	}

static func checksum(json: String) -> String:
	return (SALT + json).sha256_text()

func save_game(s: int = -1, quiet: bool = false) -> bool:
	if s < 1:
		s = slot
	var why := can_save()
	if why != "":
		if not quiet:
			Game.toast(why, "error")
		return false
	save_counter += 1
	var data := build_data()
	var json := JSON.stringify(data)
	var wrapper := {"json": json, "sum": checksum(json)}
	# rotate backups
	for i in range(3, 0, -1):
		var src := _path(s, i - 1) if i > 1 else _path(s)
		if FileAccess.file_exists(src):
			var txt := FileAccess.get_file_as_string(src)
			var f := FileAccess.open(_path(s, i), FileAccess.WRITE)
			if f:
				f.store_string(txt)
				f.close()
	var out := FileAccess.open(_path(s), FileAccess.WRITE)
	if out == null:
		Game.toast("Save failed!", "error")
		return false
	out.store_string(JSON.stringify(wrapper))
	out.close()
	slot = s
	saved.emit(s)
	if not quiet:
		Game.toast("Game saved", "success")
	else:
		Game.toast("Autosaved", "info")
	return true

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.has("json") or not parsed.has("sum"):
		return {}
	if checksum(str(parsed.json)) != str(parsed.sum):
		push_warning("Checksum mismatch: " + path)
		return {}
	var data = JSON.parse_string(str(parsed.json))
	if not data is Dictionary:
		return {}
	return _migrate(data)

func _migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 1))
	if v < 2:
		d["racing"] = {}
	if v < 3:
		d["market"] = {}
	d.version = VERSION
	return d

func slot_info(s: int) -> Dictionary:
	var d := _read(_path(s))
	if d.is_empty():
		for b in range(1, 4):
			d = _read(_path(s, b))
			if not d.is_empty():
				break
	if d.is_empty():
		return {}
	return {"saved_at": d.get("saved_at", ""), "cash": d.economy.get("cash", 0) + d.economy.get("bank", 0), "day": d.time.get("day", 1),
		"rep": d.rep.get("rep", 0), "play_time": d.get("play_time", 0.0)}

func has_any_save() -> bool:
	for s in range(1, SLOTS + 1):
		if not slot_info(s).is_empty():
			return true
	return false

## Load into the running game (world already built, player spawned).
func load_game(s: int) -> bool:
	var d := _read(_path(s))
	var used_backup := false
	if d.is_empty():
		for b in range(1, 4):
			d = _read(_path(s, b))
			if not d.is_empty():
				used_backup = true
				break
	if d.is_empty():
		Game.toast("No valid save in slot %d" % s, "error")
		return false
	slot = s
	save_counter = int(d.get("counter", 0))
	play_time = float(d.get("play_time", 0.0))
	TimeManager.from_dict(d.get("time", {}))
	WeatherManager.from_dict(d.get("weather", {}))
	EconomyManager.from_dict(d.get("economy", {}))
	SkillManager.from_dict(d.get("skills", {}))
	StatsManager.from_dict(d.get("stats", {}))
	ReputationManager.from_dict(d.get("rep", {}))
	GangManager.from_dict(d.get("gangs", {}))
	VehicleMarketManager.from_dict(d.get("market", {}))
	MissionManager.from_dict(d.get("missions", {}))
	PropertyManager.from_dict(d.get("properties", {}))
	BusinessManager.from_dict(d.get("businesses", {}))
	RacingManager.from_dict(d.get("racing", {}))
	var p = Game.player
	var pd: Dictionary = d.get("player", {})
	if pd.has("appearance") and pd.appearance is Dictionary and not pd.appearance.is_empty():
		var app := {}
		for k in pd.appearance.keys():
			var val = pd.appearance[k]
			app[k] = int(val) if val is float and k not in ["build", "height"] else val
		p.set_appearance(app)
	InventoryManager.from_dict(d.get("inventory", {}))
	p.health = clampf(float(pd.get("health", 100.0)), 30.0, 100.0)
	p.armour = float(pd.get("armour", 0.0))
	p.weapon_id = ""
	VehicleOwnershipManager.from_dict(d.get("vehicles", {}))
	# never restore wanted level / pursuits
	WantedManager.clear()
	var spawn := PropertyManager.spawn_point()
	p.teleport(spawn.origin, spawn.basis.get_euler().y)
	loaded.emit(s)
	Game.toast("Loaded slot %d%s" % [s, " (from backup)" if used_backup else ""], "success")
	return true

func delete_slot(s: int) -> void:
	for b in range(0, 4):
		if FileAccess.file_exists(_path(s, b)):
			DirAccess.remove_absolute(_path(s, b))
