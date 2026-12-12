class_name ItemData
extends Resource
## Inventory item definition. Illegal items are confiscated on arrest.
@export var id := ""
@export var display_name := ""
@export_enum("consumable", "weapon", "ammo", "tool", "contraband", "valuable", "clothing", "misc", "armour") var kind := "misc"
@export var price := 10
@export var illegal := false
@export var stack := 10
@export var weapon_kind := ""          # pistol, smg, shotgun, bat, crowbar, knife, fists
@export var damage := 0.0
@export var fire_rate := 0.0
@export var mag_size := 0
@export var ammo_id := ""
@export var recoil := 0.0
@export var spread := 0.0
@export var range_m := 0.0
@export var heal := 0.0
@export var shops: PackedStringArray = PackedStringArray()   # corner_shop, hardware, gunsmith, clothes, pub
@export var description := ""
