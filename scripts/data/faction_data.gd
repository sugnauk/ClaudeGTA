class_name FactionData
extends Resource
@export var id := ""
@export var display_name := ""
@export var leader := ""
@export var contact_site := ""
@export var color := Color.WHITE
@export var territory: PackedStringArray = PackedStringArray()   # district ids
@export var specialities: PackedStringArray = PackedStringArray()
@export var rivals: PackedStringArray = PackedStringArray()
@export var vehicles: PackedStringArray = PackedStringArray()
@export var outfit_top := 1
@export var outfit_color := 0
@export var mission_templates: PackedStringArray = PackedStringArray()
@export var tier_names: PackedStringArray = PackedStringArray(["Outsider", "Associate", "Trusted", "Lieutenant", "Inner Circle"])
@export var tier_rewards: PackedStringArray = PackedStringArray()
@export var description := ""
