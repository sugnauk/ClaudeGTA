class_name PropertyData
extends Resource
@export var id := ""
@export var display_name := ""
@export_enum("flat", "house", "apartment", "penthouse", "mansion", "garage", "warehouse", "commercial") var kind := "flat"
@export var site := ""
@export var price := 25000
@export var garage_slots := 0
@export var stash_slots := 10
@export var rent_income := 0          # per in-game day
@export var safehouse := true
@export var planning := false         # heist planning board
@export var description := ""
