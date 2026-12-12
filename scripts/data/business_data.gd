class_name BusinessData
extends Resource
@export var id := ""
@export var display_name := ""
@export_enum("corner_shop", "garage", "restaurant", "pub", "nightclub", "taxi_company", "haulage", "dealership", "salvage", "warehouse", "hotel") var category := "corner_shop"
@export var site := ""
@export var price := 150000
@export var base_revenue := 400       # per in-game hour at full stock/staff
@export var base_costs := 120
@export var max_employees := 4
@export var employee_wage := 40       # per hour
@export var stock_cost := 2.0         # cost per stock unit
@export var stock_per_hour := 5.0
@export var upgrades: PackedStringArray = PackedStringArray()
@export var uses_vehicles := false
@export var description := ""
