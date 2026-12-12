class_name RaceData
extends Resource
@export var id := ""
@export var display_name := ""
@export_enum("street", "circuit", "point_to_point", "time_trial", "drag", "drift", "motorcycle", "championship") var kind := "street"
@export var legal := true
@export var vehicle_class := ""        # category restriction ("" any)
@export var entry_fee := 200
@export var prize := 1500
@export var laps := 1
@export var opponents := 3
@export var checkpoints: PackedVector3Array = PackedVector3Array()
@export var use_circuit := false
@export var time_target := 0.0
@export var championship_races: PackedStringArray = PackedStringArray()
@export var unlock_reward := ""
@export var description := ""
