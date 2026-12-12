class_name VehicleData
extends Resource
## Configurable vehicle definition (data-driven; see data/vehicles/*.tres).

@export var id := ""
@export var display_name := ""
@export var make := ""
@export_enum("hatchback", "saloon", "suv", "sports", "supercar", "classic", "motorcycle", "van", "lorry", "taxi", "bus", "police", "emergency") var category := "hatchback"
@export var body := "hatch"          # model template
@export var price := 5000
@export var mass := 1200.0
@export var power := 9000.0          # peak drive force (N)
@export var top_speed := 50.0        # m/s
@export var grip := 1.0
@export var brake := 1.0
@export var steer_angle := 0.6       # radians
@export var drift := 0.4             # rear grip multiplier under handbrake
@export_enum("FWD", "RWD", "AWD") var drive := "FWD"
@export var length := 4.0
@export var width := 1.8
@export var height := 1.45
@export var wheel_radius := 0.33
@export var seats := 4
@export var rarity := 0.2            # 0 common .. 1 very rare
@export var gears := 5
@export var engine_pitch := 1.0
@export var fuel_capacity := 45.0
@export var boot_slots := 4
@export var colors: PackedColorArray = PackedColorArray()
@export var dealer := ""             # dealership site id selling it ("" = not sold)
@export var spawn_weight := 1.0      # traffic frequency
@export var districts: PackedStringArray = PackedStringArray()  # where it appears (empty = anywhere)
@export var siren := false
@export var description := ""
