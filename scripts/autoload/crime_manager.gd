extends Node
## Crime detection. Crimes the player commits are seen by police directly or
## by civilian witnesses, who take a few seconds to phone it in (and can be
## scared off). Heat is passed to WantedManager. Stolen vehicles become "hot"
## once the owner reports them, so police patrols recognise them.

signal crime_committed(kind: String, pos: Vector3)

const HEAT := {
	"vehicle_theft": 25.0, "carjack": 45.0, "assault": 30.0, "murder": 120.0, "robbery": 70.0, "gunfire": 35.0,
	"hit_and_run": 40.0, "vandalism": 12.0, "trespass": 20.0, "bank_robbery": 260.0, "jewel_robbery": 160.0,
	"prison_escape": 300.0, "armed_robbery_van": 200.0, "speeding": 5.0, "contraband": 30.0, "dangerous_driving": 10.0}
const NAMES := {
	"vehicle_theft": "Vehicle theft", "carjack": "Carjacking", "assault": "Assault", "murder": "Murder", "robbery": "Robbery",
	"gunfire": "Discharging a firearm", "hit_and_run": "Hit and run", "vandalism": "Criminal damage", "trespass": "Trespassing",
	"bank_robbery": "Bank robbery", "jewel_robbery": "Jewellery robbery", "prison_escape": "Escaping custody",
	"armed_robbery_van": "Armed robbery", "speeding": "Speeding", "contraband": "Possession of contraband", "dangerous_driving": "Dangerous driving"}

var record: Array = []       # crimes this wanted session (for sentencing)
var _cooldowns := {}
var _hot_queue: Array = []   # [vehicle, time_left]

func report(kind: String, pos: Vector3, perp, victim = null, intensity: float = 1.0) -> void:
	if perp != Game.player or perp == null:
		return
	if PrisonManager.in_prison and kind not in ["assault", "murder", "prison_escape"]:
		return
	var key := kind + str(victim.get_instance_id() if victim and is_instance_valid(victim) else 0)
	if _cooldowns.get(key, 0.0) > 0.0:
		return
	_cooldowns[key] = 4.0
	crime_committed.emit(kind, pos)
	StatsManager.inc("crimes")
	if kind in ["vehicle_theft", "carjack"] and victim is VehicleController:
		StatsManager.inc("cars_stolen")
		MissionManager.on_event("vehicle_stolen", {"model": victim.data.id})
		_hot_queue.append([victim, randf_range(25.0, 70.0) if kind == "vehicle_theft" else 6.0])
		if victim.alarm:
			AudioManager.play_3d("car_alarm", pos, 0.6)
	var heat: float = HEAT.get(kind, 20.0) * intensity
	# police see it directly?
	if PoliceManager.any_officer_sees(pos):
		WantedManager.add_heat(heat * 1.2, pos, NAMES.get(kind, kind))
		record.append(kind)
		return
	# civilians witness
	var witnesses := 0
	for n in PedestrianManager.characters_near(pos, 28.0):
		if n.role in ["police", "armed_police"]:
			continue
		if n.can_see(pos + Vector3.UP, 28.0):
			n.witness(kind, pos, Game.player)
			witnesses += 1
			n.set_meta("pending_heat", heat)
			n.set_meta("pending_kind", kind)
	# serious crimes in shops/banks trip alarms regardless
	if kind in ["robbery", "bank_robbery", "jewel_robbery", "armed_robbery_van", "prison_escape"]:
		WantedManager.add_heat(heat, pos, NAMES.get(kind, kind))
		record.append(kind)
	elif witnesses == 0 and kind in ["murder", "gunfire"] and randf() < 0.5:
		# someone heard it from inside a building
		get_tree().create_timer(randf_range(8.0, 15.0)).timeout.connect(func(): WantedManager.add_heat(heat * 0.6, pos, NAMES.get(kind, kind)))
		record.append(kind)
	elif witnesses > 0:
		record.append(kind)

## A witness finished their 999 call.
func witness_called(pos: Vector3) -> void:
	var heat := 25.0
	WantedManager.add_heat(heat, pos, "Reported by a witness")
	if WantedManager.stars > 0:
		Game.toast("A witness called the police", "police")

func on_gunfire(shooter, pos: Vector3) -> void:
	PedestrianManager.scare(pos, 45.0, shooter)

func clear_record() -> void:
	record.clear()

func severity() -> int:
	var s := 0
	for k in record:
		s += int(HEAT.get(k, 20.0) / 20.0)
	return s

func _process(delta: float) -> void:
	for k in _cooldowns.keys():
		_cooldowns[k] -= delta
		if _cooldowns[k] <= 0.0:
			_cooldowns.erase(k)
	for i in range(_hot_queue.size() - 1, -1, -1):
		var e: Array = _hot_queue[i]
		e[1] -= delta
		if e[1] <= 0.0:
			if is_instance_valid(e[0]):
				e[0].hot = true
				if e[0] == Game.player_vehicle():
					Game.toast("The owner reported this vehicle stolen", "police")
			_hot_queue.remove_at(i)
