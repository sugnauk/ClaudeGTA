class_name MissionTemplate
extends Resource
## Reusable contract template. Procedural variants are generated from it by
## MissionManager; handcrafted missions set `handcrafted` and fixed `steps`.
@export var id := ""
@export var display_name := ""
@export_enum("transport", "collect", "deliver", "retrieve", "pursue", "race", "protect", "escape", "investigate", "combat", "steal_vehicle", "rob", "heist") var kind := "deliver"
@export var faction := ""
@export var contact := ""
@export var legal := false
@export var min_rep := 0
@export var difficulty := 1             # 1..5
@export var base_reward := 500
@export var rep_reward := 10
@export var time_limit := 0.0           # seconds, 0 = none
@export var police_chance := 0.2        # chance of police attention per objective
@export var wanted_on_fail := 0
@export var complication_chance := 0.2
@export var vehicle_requirement := ""   # category or id
@export var required_items: PackedStringArray = PackedStringArray()
@export var item_given := ""            # item handed to player on start
@export var handcrafted := false
@export var steps: Array[Dictionary] = []   # for handcrafted missions
@export var briefing := ""
@export var success_text := ""
@export var repeatable := true
