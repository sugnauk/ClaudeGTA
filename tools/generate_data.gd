extends RefCounted
## Generates the game's data Resources (.tres) under res://data/.
## Run: godot --headless res://tests/runner.tscn -- res://tools/generate_data.gd
## Edit the tables here (or the generated .tres in the editor) to rebalance.

func _c(h: String) -> Color:
	return Color(h)

func run(_root) -> int:
	_vehicles()
	_items()
	_factions()
	_properties()
	_businesses()
	_missions()
	_races()
	print("data generated")
	return 0

func _save(res: Resource, dir: String, id: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://data/" + dir)
	var err := ResourceSaver.save(res, "res://data/%s/%s.tres" % [dir, id])
	if err != OK:
		push_error("save failed " + id)

func _vehicles() -> void:
	var common := PackedColorArray([_c("#c8c8c8"), _c("#1a1a1a"), _c("#f2f2f2"), _c("#8a1010"), _c("#1f3a78"), _c("#3a3f44"), _c("#5b6d3a"), _c("#b5a27a"), _c("#d06a12"), _c("#2c6e8a")])
	var sporty := PackedColorArray([_c("#d10f0f"), _c("#f2c200"), _c("#0f0f0f"), _c("#f5f5f5"), _c("#1446c8"), _c("#2e8b57"), _c("#ff6a00"), _c("#7a7f85")])
	# id, name, make, category, body, price, mass, power, top, grip, brake, steer, drift, drive, L, W, H, r, seats, rarity, gears, pitch, dealer, weight, colors
	var V := [
		["corsette", "Corsette", "Vauxford", "hatchback", "hatch", 2500, 1100, 5200, 46, 1.0, 1.0, 0.62, 0.45, "FWD", 3.9, 1.74, 1.45, 0.31, 4, 0.05, 5, 1.15, "dealer_south", 3.0, common],
		["fiestro", "Fiestro", "Fjord", "hatchback", "hatch", 3200, 1120, 5600, 48, 1.02, 1.0, 0.62, 0.45, "FWD", 4.0, 1.74, 1.47, 0.31, 4, 0.05, 5, 1.12, "dealer_south", 3.0, common],
		["cooperton", "Cooperton", "Mini", "hatchback", "hatch", 9000, 1180, 7200, 55, 1.1, 1.05, 0.65, 0.42, "FWD", 3.8, 1.73, 1.42, 0.32, 4, 0.2, 6, 1.2, "dealer_south", 1.2, sporty],
		["golfer_gti", "Golfer GTI", "Volksborg", "hatchback", "hatch", 14000, 1300, 9200, 62, 1.12, 1.1, 0.6, 0.4, "FWD", 4.25, 1.79, 1.45, 0.33, 4, 0.25, 6, 1.05, "dealer_south", 1.0, sporty],
		["bavaria3", "3er", "Bavaria", "saloon", "saloon", 22000, 1500, 9500, 64, 1.08, 1.1, 0.58, 0.38, "RWD", 4.7, 1.82, 1.44, 0.34, 4, 0.25, 6, 0.95, "dealer_west", 1.6, common],
		["audax4", "A4", "Audax", "saloon", "saloon", 24000, 1520, 9400, 63, 1.12, 1.1, 0.58, 0.45, "AWD", 4.75, 1.84, 1.43, 0.34, 4, 0.25, 6, 0.95, "dealer_west", 1.4, common],
		["jagwire_xe", "XE", "Jagwire", "saloon", "saloon", 35000, 1600, 11000, 66, 1.1, 1.15, 0.57, 0.36, "RWD", 4.7, 1.85, 1.42, 0.35, 4, 0.35, 8, 0.9, "dealer_west", 0.8, PackedColorArray([_c("#0b3d2a"), _c("#101010"), _c("#7a0a0a"), _c("#c0c0c0")])],
		["qashquay", "Qashquay", "Nisson", "suv", "suv", 18000, 1450, 7800, 52, 1.0, 1.0, 0.6, 0.45, "FWD", 4.4, 1.84, 1.6, 0.36, 5, 0.1, 6, 1.0, "dealer_south", 2.0, common],
		["range_rogue", "Range Rogue", "Landrover", "suv", "suv", 85000, 2300, 14500, 62, 1.05, 1.1, 0.55, 0.45, "AWD", 5.0, 2.0, 1.85, 0.4, 5, 0.4, 8, 0.85, "dealer_west", 0.6, PackedColorArray([_c("#101010"), _c("#f0f0f0"), _c("#3a3f44"), _c("#2b3a2b")])],
		["elise", "Elyse", "Lotos", "sports", "sports", 45000, 900, 9800, 68, 1.3, 1.25, 0.66, 0.36, "RWD", 3.8, 1.72, 1.15, 0.31, 2, 0.5, 6, 1.25, "dealer_west", 0.3, sporty],
		["nine_eleven", "9-Eleven", "Porsch", "sports", "sports", 95000, 1450, 14500, 80, 1.3, 1.3, 0.62, 0.35, "RWD", 4.5, 1.85, 1.3, 0.34, 2, 0.6, 7, 1.15, "dealer_west", 0.25, sporty],
		["db_vantage", "DB Vantage", "Aston Marten", "sports", "sports", 180000, 1550, 16500, 84, 1.28, 1.3, 0.6, 0.34, "RWD", 4.6, 1.94, 1.27, 0.35, 2, 0.75, 8, 0.9, "dealer_west", 0.12, PackedColorArray([_c("#1d4d3a"), _c("#5f6a72"), _c("#101010"), _c("#e8e8e8")])],
		["mclaurin720", "720", "McLaurin", "supercar", "super", 260000, 1420, 19500, 92, 1.4, 1.4, 0.6, 0.33, "RWD", 4.55, 1.93, 1.2, 0.35, 2, 0.85, 7, 1.3, "dealer_west", 0.06, sporty],
		["ferraro_f8", "F8", "Ferraro", "supercar", "super", 800000, 1440, 21000, 94, 1.42, 1.4, 0.6, 0.33, "RWD", 4.6, 1.98, 1.2, 0.35, 2, 0.9, 7, 1.35, "dealer_west", 0.04, PackedColorArray([_c("#d10000"), _c("#ffd400"), _c("#111111")])],
		["aventa", "Aventa", "Lamborgino", "supercar", "super", 1500000, 1575, 23500, 97, 1.45, 1.45, 0.58, 0.38, "AWD", 4.8, 2.03, 1.14, 0.36, 2, 0.95, 7, 1.4, "dealer_west", 0.02, PackedColorArray([_c("#7ac70c"), _c("#ff8c00"), _c("#111111"), _c("#ffffff")])],
		["chirone", "Chirone", "Bugatto", "supercar", "super", 2500000, 1990, 28000, 105, 1.45, 1.5, 0.56, 0.4, "AWD", 4.55, 2.04, 1.21, 0.37, 2, 1.0, 7, 0.95, "dealer_west", 0.01, PackedColorArray([_c("#0a2a6a"), _c("#111111"), _c("#c0c0c0")])],
		["mini_classic", "Classic 1275", "Mini", "classic", "classic_mini", 12000, 700, 4200, 40, 1.15, 0.9, 0.7, 0.4, "FWD", 3.05, 1.41, 1.35, 0.26, 4, 0.45, 4, 1.4, "dealer_south", 0.4, PackedColorArray([_c("#a80d0d"), _c("#1e4d2b"), _c("#e8e0c8"), _c("#1a2a6a")])],
		["caprio", "Caprio", "Fjord", "classic", "classic_coupe", 15000, 1150, 6800, 52, 0.95, 0.85, 0.6, 0.35, "RWD", 4.3, 1.7, 1.32, 0.33, 4, 0.5, 4, 0.85, "dealer_south", 0.3, PackedColorArray([_c("#d8a400"), _c("#3a6e3a"), _c("#8a1010"), _c("#1a1a1a")])],
		["etype", "E-Type", "Jagwire", "classic", "classic_coupe", 250000, 1250, 9800, 65, 1.0, 0.85, 0.58, 0.35, "RWD", 4.45, 1.66, 1.22, 0.34, 2, 0.95, 4, 0.8, "dealer_west", 0.03, PackedColorArray([_c("#0b3d2a"), _c("#7a0a0a"), _c("#d9d4c5")])],
		["cb125", "CB125", "Hondo", "motorcycle", "motorbike", 2000, 260, 2200, 38, 1.15, 1.0, 0.55, 0.5, "RWD", 2.0, 0.7, 1.1, 0.3, 2, 0.05, 5, 1.6, "dealer_docks", 1.0, common],
		["street_twin", "Street Twin", "Triumf", "motorcycle", "motorbike", 11000, 300, 3600, 58, 1.2, 1.1, 0.55, 0.5, "RWD", 2.1, 0.75, 1.1, 0.32, 2, 0.3, 6, 1.3, "dealer_docks", 0.5, sporty],
		["panigal", "Panigal", "Ducato", "motorcycle", "motorbike", 28000, 280, 5200, 82, 1.3, 1.25, 0.5, 0.45, "RWD", 2.1, 0.75, 1.1, 0.32, 2, 0.6, 6, 1.5, "dealer_docks", 0.2, PackedColorArray([_c("#d10000"), _c("#111111")])],
		["vesper", "Vesper", "Piaggo", "motorcycle", "scooter", 1200, 210, 1500, 27, 1.1, 0.9, 0.6, 0.5, "RWD", 1.8, 0.7, 1.1, 0.26, 2, 0.05, 1, 1.8, "dealer_docks", 1.2, common],
		["transporter", "Transporter", "Fjord", "van", "van", 8000, 1900, 8500, 44, 0.95, 0.95, 0.55, 0.5, "RWD", 5.0, 1.98, 2.0, 0.36, 3, 0.05, 6, 0.8, "dealer_docks", 2.0, PackedColorArray([_c("#f2f2f2"), _c("#1f3a78"), _c("#c8c8c8")])],
		["sprinto", "Sprinto", "Mercer", "van", "van", 15000, 2200, 9500, 44, 0.95, 1.0, 0.52, 0.5, "RWD", 5.9, 2.0, 2.4, 0.37, 3, 0.1, 6, 0.75, "dealer_docks", 1.2, PackedColorArray([_c("#f2f2f2"), _c("#3a3f44"), _c("#ffcc00")])],
		["haulier", "Haulier", "Scanio", "lorry", "lorry", 60000, 9000, 42000, 30, 0.9, 0.9, 0.45, 0.6, "RWD", 9.0, 2.5, 3.6, 0.52, 2, 0.1, 8, 0.55, "dealer_docks", 0.5, PackedColorArray([_c("#c81e1e"), _c("#1f3a78"), _c("#f2f2f2")])],
		["black_cab", "TX Cab", "London Taxi Co.", "taxi", "taxi", 55000, 2000, 8200, 42, 1.0, 1.0, 0.68, 0.5, "RWD", 4.85, 1.94, 1.86, 0.35, 5, 0.1, 6, 0.85, "dealer_south", 1.6, PackedColorArray([_c("#0a0a0a")])],
		["routeliner", "Routeliner DD", "Transport for London", "bus", "bus_dd", 220000, 12000, 52000, 24, 0.9, 0.9, 0.5, 0.7, "RWD", 10.2, 2.5, 4.3, 0.52, 40, 0.1, 4, 0.5, "", 0.5, PackedColorArray([_c("#c40e0e")])],
		["police_3er", "Police 3er Touring", "Bavaria", "police", "estate", 0, 1600, 11000, 66, 1.15, 1.2, 0.58, 0.38, "RWD", 4.7, 1.82, 1.5, 0.34, 4, 0.0, 6, 0.95, "", 0.0, PackedColorArray([_c("#f5f5f5")])],
		["police_arv", "Police ARV", "Landrover", "police", "suv", 0, 2200, 15000, 64, 1.1, 1.2, 0.56, 0.4, "AWD", 4.9, 2.0, 1.8, 0.39, 5, 0.0, 8, 0.85, "", 0.0, PackedColorArray([_c("#f5f5f5")])],
		["police_van", "Police Carrier", "Mercer", "police", "van", 0, 2400, 10500, 46, 1.0, 1.05, 0.52, 0.5, "RWD", 5.9, 2.0, 2.4, 0.37, 6, 0.0, 6, 0.75, "", 0.0, PackedColorArray([_c("#f5f5f5")])],
		["ambulance", "Ambulance", "Fjord", "emergency", "ambulance", 0, 3200, 12000, 44, 1.0, 1.0, 0.52, 0.5, "RWD", 6.2, 2.1, 2.7, 0.38, 4, 0.0, 6, 0.75, "", 0.15, PackedColorArray([_c("#f2e600")])],
		["fire_engine", "Fire Engine", "Scanio", "emergency", "fire", 0, 11000, 48000, 30, 0.9, 0.95, 0.48, 0.6, "RWD", 8.5, 2.5, 3.2, 0.5, 6, 0.0, 6, 0.55, "", 0.08, PackedColorArray([_c("#c40e0e")])],
	]
	for v in V:
		var d := VehicleData.new()
		d.id = v[0]; d.display_name = v[1]; d.make = v[2]; d.category = v[3]; d.body = v[4]
		d.price = v[5]; d.mass = v[6]; d.power = v[7]; d.top_speed = v[8]; d.grip = v[9]; d.brake = v[10]
		d.steer_angle = v[11]; d.drift = v[12]; d.drive = v[13]; d.length = v[14]; d.width = v[15]; d.height = v[16]
		d.wheel_radius = v[17]; d.seats = v[18]; d.rarity = v[19]; d.gears = v[20]; d.engine_pitch = v[21]
		d.dealer = v[22]; d.spawn_weight = v[23]; d.colors = v[24]
		d.siren = d.category in ["police", "emergency"]
		d.fuel_capacity = 12.0 if d.category == "motorcycle" else (200.0 if d.category in ["lorry", "bus"] else 50.0)
		d.boot_slots = 2 if d.category in ["motorcycle", "supercar", "sports"] else (12 if d.category in ["van", "lorry"] else 5)
		match d.id:
			"range_rogue", "nine_eleven", "db_vantage", "mclaurin720", "ferraro_f8", "aventa", "chirone", "etype", "jagwire_xe": d.districts = PackedStringArray(["west", "canary", "central"])
			"corsette", "fiestro", "mini_classic", "caprio", "vesper": d.districts = PackedStringArray(["south", "east", "north", "docklands"])
		d.description = "%s %s — %s, %d mph top speed." % [d.make, d.display_name, d.category, int(d.top_speed * 2.237)]
		_save(d, "vehicles", d.id)

func _items() -> void:
	# id, name, kind, price, illegal, shops, extra dict
	var I := [
		["sandwich", "Meal Deal", "consumable", 4, false, ["corner_shop"], {"heal": 20}],
		["energy_drink", "Lightning Energy Drink", "consumable", 2, false, ["corner_shop"], {"heal": 8}],
		["pint", "Pint of Bitter", "consumable", 5, false, ["pub"], {"heal": 5}],
		["bandage", "First Aid Kit", "consumable", 25, false, ["corner_shop", "hardware"], {"heal": 50}],
		["fuel_can", "Jerry Can (10L)", "tool", 30, false, ["hardware", "corner_shop"], {}],
		["lockpick", "Slim Jim Kit", "tool", 150, false, ["hardware"], {"description": "Speeds up getting into locked vehicles."}],
		["repair_kit", "Repair Kit", "tool", 200, false, ["hardware"], {"description": "Patch up a vehicle anywhere (+30% condition)."}],
		["bat", "Cricket Bat", "weapon", 60, false, ["hardware"], {"weapon_kind": "bat", "damage": 28, "fire_rate": 1.4, "range_m": 1.8}],
		["crowbar", "Crowbar", "weapon", 45, false, ["hardware"], {"weapon_kind": "crowbar", "damage": 24, "fire_rate": 1.6, "range_m": 1.7}],
		["knife", "Kitchen Knife", "weapon", 30, true, ["hardware"], {"weapon_kind": "knife", "damage": 35, "fire_rate": 2.0, "range_m": 1.3}],
		["pistol", "Baretta 9mm", "weapon", 2500, true, ["gunsmith"], {"weapon_kind": "pistol", "damage": 34, "fire_rate": 3.5, "mag_size": 12, "ammo_id": "ammo_9mm", "recoil": 0.05, "spread": 0.012, "range_m": 60}],
		["smg", "Scorpion SMG", "weapon", 9500, true, ["gunsmith"], {"weapon_kind": "smg", "damage": 22, "fire_rate": 11.0, "mag_size": 30, "ammo_id": "ammo_9mm", "recoil": 0.03, "spread": 0.03, "range_m": 45}],
		["shotgun", "Sawn-off Shotgun", "weapon", 6000, true, ["gunsmith"], {"weapon_kind": "shotgun", "damage": 16, "fire_rate": 1.2, "mag_size": 2, "ammo_id": "ammo_shells", "recoil": 0.14, "spread": 0.08, "range_m": 20}],
		["ammo_9mm", "9mm Rounds (x12)", "ammo", 120, true, ["gunsmith"], {"stack": 240}],
		["ammo_shells", "Shotgun Shells (x6)", "ammo", 90, true, ["gunsmith"], {"stack": 60}],
		["armour", "Stab Vest", "armour", 1200, false, ["gunsmith", "hardware"], {"description": "Restores armour to 100."}],
		["package", "Sealed Package", "contraband", 0, true, [], {"stack": 20, "description": "Don't ask what's inside."}],
		["snow_parcel", "Parcel of 'Snowflake'", "contraband", 0, true, [], {"stack": 20, "description": "Fictional contraband for gang contracts."}],
		["stolen_goods", "Stolen Electronics", "contraband", 0, true, [], {"stack": 20}],
		["cash_bag", "Bag of Cash", "valuable", 0, true, [], {"stack": 20}],
		["jewels", "Loose Diamonds", "valuable", 0, true, [], {"stack": 50}],
		["cargo_crate", "Cargo Crate", "misc", 0, false, [], {"stack": 10}],
		["parcel", "Customer Parcel", "misc", 0, false, [], {"stack": 30}],
		["keycard", "Service Keycard", "tool", 0, true, [], {"stack": 1, "description": "Opens the prison maintenance gate."}],
		["contraband_tobacco", "Prison Tobacco", "contraband", 0, true, [], {"stack": 10}],
		["phone_burner", "Burner Phone", "tool", 80, false, ["corner_shop"], {"description": "Lower chance a robbery is reported."}],
		["balaclava", "Balaclava", "clothing", 40, false, ["hardware"], {"description": "Witnesses can't identify you as easily (-25% report chance)."}],
	]
	for it in I:
		var d := ItemData.new()
		d.id = it[0]; d.display_name = it[1]; d.kind = it[2]; d.price = it[3]; d.illegal = it[4]
		d.shops = PackedStringArray(it[5])
		var ex: Dictionary = it[6]
		for k in ex.keys():
			d.set(k, ex[k])
		if d.kind == "weapon":
			d.stack = 1
		_save(d, "items", d.id)

func _factions() -> void:
	var F := [
		["borough_syndicate", "The Borough Syndicate", "Dele 'Big D' Adeyemi", "gang_borough", "#d4a017", ["south"], ["street contracts", "drug drop-offs", "vehicle theft", "local disputes"], ["night_network"], ["golfer_gti", "bavaria3", "qashquay"], 4, 6, ["deliver", "collect", "steal_vehicle", "combat", "rob", "protect"], "South London's street-level outfit, run out of a boxing gym on the estates."],
		["docklands_collective", "Docklands Collective", "Maggie Kerrigan", "gang_docklands", "#2a7ab0", ["docklands", "canary"], ["cargo", "contraband", "warehouses"], ["consortium"], ["transporter", "sprinto", "haulier"], 6, 10, ["transport", "retrieve", "protect", "deliver", "investigate"], "Old dockers' families who still control what comes up the river."],
		["motor_club", "Underground Motor Club", "Kenji 'Clutch' Mori", "gang_motorclub", "#c81e1e", ["east", "north"], ["vehicle acquisition", "street racing", "rare vehicles"], [], ["golfer_gti", "nine_eleven", "street_twin"], 4, 3, ["steal_vehicle", "race", "pursue", "transport"], "Petrolheads under the railway arches who can get you anything with wheels."],
		["night_network", "The Night Network", "Sasha Volkova", "gang_night", "#b026ff", ["east", "central"], ["nightclubs", "nightlife", "commercial fronts"], ["borough_syndicate"], ["range_rogue", "black_cab"], 3, 9, ["deliver", "protect", "investigate", "collect", "combat"], "Promoters, door staff and fixers who own the night from Shoreditch to Soho."],
		["consortium", "The Consortium", "Sir Julian Ashcombe", "gang_consortium", "#9a9a9a", ["canary", "west", "central"], ["high-value contracts", "corporate jobs", "luxury assets"], ["docklands_collective"], ["db_vantage", "range_rogue", "jagwire_xe"], 3, 0, ["heist", "retrieve", "investigate", "escape", "transport"], "Old money and new finance. They only call people who've proven themselves."],
		["independents", "Independent Contractors", "'The Fixer' (Ray)", "gang_independent", "#e0e0e0", [], ["freelance", "mercenary", "miscellaneous"], [], ["corsette", "transporter"], 0, 5, ["deliver", "collect", "transport", "investigate", "protect", "steal_vehicle", "combat", "escape"], "No colours, no loyalty — just work for whoever pays, booked from a pub back room."],
	]
	for f in F:
		var d := FactionData.new()
		d.id = f[0]; d.display_name = f[1]; d.leader = f[2]; d.contact_site = f[3]; d.color = Color(f[4])
		d.territory = PackedStringArray(f[5]); d.specialities = PackedStringArray(f[6]); d.rivals = PackedStringArray(f[7])
		d.vehicles = PackedStringArray(f[8]); d.outfit_top = f[9]; d.outfit_color = f[10]
		d.mission_templates = PackedStringArray(f[11]); d.description = f[12]
		d.tier_rewards = PackedStringArray(["", "Better contracts", "10% discount at contacts", "Backup on request & higher payouts", "Faction heists unlocked"])
		_save(d, "factions", d.id)

func _properties() -> void:
	var P := [
		["wendover_flat", "Flat 3, Wendover House", "flat", "player_flat", 0, 0, 10, 0, false, "Your council flat on the Wendover Estate. Home, such as it is."],
		["holloway_flat", "Top-floor Flat, Holloway", "flat", "flat_north", 25000, 0, 12, 0, false, "One-bed flat above a kebab shop in North London."],
		["clapham_house", "Terraced House, Clapham", "house", "house_south", 145000, 1, 20, 0, true, "Victorian terrace with a lock-up out back."],
		["islington_house", "Townhouse, Islington", "house", "house_north", 320000, 1, 24, 120, true, "Four floors. Rent the top flat out."],
		["kensington_apt", "Kensington Apartment", "apartment", "lux_apartment", 500000, 2, 30, 0, true, "Porter, gym and a view of the Gardens."],
		["wharf_penthouse", "Wharf Penthouse", "penthouse", "penthouse", 2200000, 4, 40, 0, true, "Floor-to-ceiling glass above the Docklands."],
		["holland_mansion", "Holland Park Mansion", "mansion", "mansion", 6500000, 6, 60, 0, true, "Gated, staffed, and absolutely not paid for legitimately."],
		["lockup_south", "Railway Lock-up, Walworth", "garage", "lockup_south", 12000, 2, 10, 0, false, "A damp lock-up for two cars. No questions asked."],
		["lockup_north", "Lock-up, Kentish Town", "garage", "lockup_north", 15000, 2, 10, 0, false, "Two-car garage off a quiet mews."],
		["warehouse_east", "Unit 7, Hackney Wick", "warehouse", "warehouse_east", 420000, 6, 80, 0, true, "Warehouse with heist planning space and room for six vehicles."],
		["riverside_plaza", "One Riverside Plaza", "commercial", "commercial_tower", 5000000, 4, 40, 1400, true, "A whole commercial tower on the Isle. Tenants pay you."],
	]
	for p in P:
		var d := PropertyData.new()
		d.id = p[0]; d.display_name = p[1]; d.kind = p[2]; d.site = p[3]; d.price = p[4]; d.garage_slots = p[5]
		d.stash_slots = p[6]; d.rent_income = p[7]; d.planning = p[8]; d.description = p[9]
		_save(d, "properties", d.id)

func _businesses() -> void:
	var B := [
		["locali_walworth", "Locali Express, Walworth", "corner_shop", "shop_south", 150000, 160, 40, 3, 12, 1.5, 6.0, ["CCTV", "Off-licence", "Lottery Terminal"], false],
		["torque_lab", "Torque Lab Garage", "garage", "torque_lab", 350000, 380, 120, 5, 22, 4.0, 4.0, ["Dyno Bay", "Paint Booth", "Second Lift"], true],
		["bella_napoli", "Bella Napoli Restaurant", "restaurant", "restaurant", 280000, 300, 90, 6, 16, 3.0, 6.0, ["Wood-fired Oven", "Terrace", "Delivery Riders"], true],
		["crown_anchor", "The Crown & Anchor", "pub", "pub_south", 420000, 420, 140, 6, 15, 2.5, 8.0, ["Beer Garden", "Sky Sports", "Quiz Night"], false],
		["fabrik", "FABRIK Nightclub", "nightclub", "nightclub", 1800000, 1400, 420, 10, 25, 4.0, 10.0, ["VIP Area", "Resident DJ", "Light Rig"], false],
		["cab_company", "Southside Minicabs", "taxi_company", "taxi_rank", 650000, 520, 160, 8, 18, 0.0, 0.0, ["Dispatch System", "Airport Contract", "Livery"], true],
		["thames_haulage", "Thames Haulage", "haulage", "haulage_yard", 1200000, 900, 300, 8, 24, 0.0, 0.0, ["Extra Bay", "Cold Storage", "Route Planner"], true],
		["southside_motors", "Southside Motors", "dealership", "dealer_south", 2400000, 1500, 500, 6, 28, 30.0, 2.0, ["Finance Desk", "Detailing", "Online Listings"], true],
		["arch42", "Arch 42 Salvage", "salvage", "chop_shop", 500000, 380, 100, 4, 20, 0.0, 0.0, ["Crusher", "Parts Network", "Fake Plates"], true],
		["unit7_storage", "Hackney Wick Storage", "warehouse", "warehouse_east", 900000, 600, 150, 4, 18, 1.0, 10.0, ["Security", "Racking", "Loading Bay"], true],
		["savoyard", "The Savoyard Hotel", "hotel", "hotel", 4500000, 2600, 900, 12, 22, 5.0, 8.0, ["Spa", "Rooftop Bar", "Concierge"], false],
	]
	for b in B:
		var d := BusinessData.new()
		d.id = b[0]; d.display_name = b[1]; d.category = b[2]; d.site = b[3]; d.price = b[4]
		d.base_revenue = b[5]; d.base_costs = b[6]; d.max_employees = b[7]; d.employee_wage = b[8]
		d.stock_cost = b[9]; d.stock_per_hour = b[10]; d.upgrades = PackedStringArray(b[11]); d.uses_vehicles = b[12]
		_save(d, "businesses", d.id)

func _tmpl(id: String, nm: String, kind: String, faction: String, legal: bool, min_rep: int, diff: int, reward: int, rep: int, tlimit: float, police: float, extra: Dictionary = {}) -> MissionTemplate:
	var t := MissionTemplate.new()
	t.id = id; t.display_name = nm; t.kind = kind; t.faction = faction; t.legal = legal; t.min_rep = min_rep
	t.difficulty = diff; t.base_reward = reward; t.rep_reward = rep; t.time_limit = tlimit; t.police_chance = police
	for k in extra.keys():
		if k == "steps":
			t.steps.assign(extra[k])
		else:
			t.set(k, extra[k])
	return t

func _missions() -> void:
	# --- six+ reusable procedural templates (variants generated at runtime)
	var T := [
		_tmpl("proc_deliver", "Drop-off Run", "deliver", "", false, 0, 1, 600, 8, 240, 0.25, {"item_given": "package", "briefing": "Take this package to the drop and don't open it.", "complication_chance": 0.25}),
		_tmpl("proc_multi_drop", "Multi Drop-off", "deliver", "borough_syndicate", false, 10, 2, 1400, 14, 420, 0.3, {"item_given": "snow_parcel", "briefing": "Three customers, three parcels. Keep moving.", "complication_chance": 0.35}),
		_tmpl("proc_collect", "Collection", "collect", "", false, 0, 1, 700, 8, 300, 0.2, {"briefing": "Pick up a package and bring it back to me.", "complication_chance": 0.3}),
		_tmpl("proc_transport", "Contraband Transport", "transport", "docklands_collective", false, 15, 2, 1800, 15, 360, 0.35, {"vehicle_requirement": "van", "briefing": "Move the van between districts without attracting the Old Bill.", "complication_chance": 0.3}),
		_tmpl("proc_steal", "Vehicle Acquisition", "steal_vehicle", "motor_club", false, 0, 2, 1200, 12, 0, 0.3, {"briefing": "Client wants a specific motor. Find one, bring it in clean.", "complication_chance": 0.2}),
		_tmpl("proc_retrieve", "Cargo Retrieval", "retrieve", "docklands_collective", false, 10, 3, 2200, 16, 360, 0.3, {"briefing": "Some lads nicked our cargo. Get it back.", "complication_chance": 0.5}),
		_tmpl("proc_protect", "Shipment Protection", "protect", "", false, 20, 3, 2600, 18, 0, 0.25, {"briefing": "Follow the shipment and make sure it arrives.", "complication_chance": 0.6}),
		_tmpl("proc_pursue", "Chase Down", "pursue", "motor_club", false, 10, 3, 2000, 16, 180, 0.4, {"briefing": "Someone's legging it in our motor. Ram them till they stop."}),
		_tmpl("proc_combat", "Turf Dispute", "combat", "borough_syndicate", false, 20, 3, 1800, 20, 0, 0.5, {"briefing": "Rivals are on our corner. Move them on.", "complication_chance": 0.0}),
		_tmpl("proc_investigate", "Find the Grass", "investigate", "night_network", false, 15, 2, 1500, 15, 300, 0.1, {"briefing": "Search the area for clues, find who's been talking."}),
		_tmpl("proc_escape", "Hot Extraction", "escape", "independents", false, 25, 4, 3500, 22, 0, 0.0, {"wanted_on_fail": 0, "briefing": "Pick up the package, then lose the police tail."}),
		_tmpl("proc_race", "Street Race Contract", "race", "motor_club", false, 0, 2, 1500, 12, 0, 0.3, {"briefing": "Win this one and the club will notice you."}),
	]
	for t in T:
		_save(t, "missions", t.id)
	# --- ten handcrafted contracts (fixed steps, unique stories)
	var H := [
		_tmpl("h_first_job", "Welcome to the Estate", "deliver", "borough_syndicate", false, 0, 1, 750, 15, 0, 0.0, {"handcrafted": true, "repeatable": false,
			"briefing": "Big D wants to see if you can be trusted. Drop a package at the pub, no detours.",
			"steps": [{"type": "give_item", "item": "package"}, {"type": "goto_site", "site": "pub_south", "text": "Deliver the package to the Crown & Anchor"}, {"type": "take_item", "item": "package"}],
			"success_text": "Nice one. There's more where that came from."}),
		_tmpl("h_hot_wheels", "Hot Wheels", "steal_vehicle", "motor_club", false, 0, 2, 2500, 20, 0, 0.4, {"handcrafted": true, "repeatable": false,
			"briefing": "Clutch wants a Golfer GTI for a client. Find one, nick it, bring it to Arch 42.",
			"steps": [{"type": "steal_model", "model": "golfer_gti", "text": "Steal a Volksborg Golfer GTI (they're common in South London)"}, {"type": "deliver_vehicle", "site": "chop_shop", "text": "Bring it to Arch 42 Salvage"}],
			"success_text": "Clean motor. You've got hands, mate."}),
		_tmpl("h_river_run", "River Run", "transport", "docklands_collective", false, 0, 2, 3000, 20, 300, 0.5, {"handcrafted": true, "repeatable": false, "vehicle_requirement": "van",
			"briefing": "Maggie needs a van of 'imported goods' moved from the Docklands to Hackney Wick before the morning shift.",
			"steps": [{"type": "goto_site", "site": "gang_docklands", "text": "Collect the van at Collective Freight"}, {"type": "spawn_vehicle", "model": "transporter", "site": "gang_docklands", "cargo": true}, {"type": "enter_mission_vehicle", "text": "Get in the van"}, {"type": "deliver_vehicle", "site": "warehouse_east", "text": "Drive the van to Unit 7, Hackney Wick"}],
			"success_text": "Not a scratch on it. Maggie's impressed."}),
		_tmpl("h_corner_shop", "The Corner Shop Job", "rob", "borough_syndicate", false, 10, 2, 0, 25, 0, 1.0, {"handcrafted": true, "repeatable": false,
			"briefing": "The Locali on the High Street isn't paying protection. Rob it and lose the police.",
			"steps": [{"type": "rob_site", "site": "shop_south", "text": "Rob the Locali Express (aim a weapon at the shopkeeper)"}, {"type": "lose_wanted", "text": "Lose the police"}, {"type": "goto_site", "site": "gang_borough", "text": "Bring the cash to the gym"}],
			"success_text": "Message received. Keep half."}),
		_tmpl("h_velvet", "Velvet Rope", "protect", "night_network", false, 0, 2, 2800, 20, 0, 0.1, {"handcrafted": true, "repeatable": false,
			"briefing": "A DJ needs a lift to FABRIK and some rival promoters want him to miss his set.",
			"steps": [{"type": "goto_site", "site": "gang_night", "text": "Pick up the DJ at the Velvet Lounge"}, {"type": "passenger", "text": "Get the DJ in a car"}, {"type": "goto_site", "site": "nightclub", "text": "Drive to FABRIK", "ambush": true}],
			"success_text": "He made his set. Sasha owes you one."}),
		_tmpl("h_diamonds", "Hatton Garden Shine", "heist", "consortium", false, 30, 4, 45000, 40, 0, 1.0, {"handcrafted": true, "repeatable": false,
			"briefing": "The Consortium wants the stones from Hatton Gems. Smash the cases, grab the diamonds, get clean.",
			"steps": [{"type": "goto_site", "site": "jewellers", "text": "Go to Hatton Gems"}, {"type": "smash_cases", "site": "jewellers", "count": 3, "text": "Smash the display cases (attack them)"}, {"type": "lose_wanted", "text": "Escape the police"}, {"type": "goto_site", "site": "gang_consortium", "text": "Deliver the diamonds to Consortium House"}, {"type": "take_item", "item": "jewels"}],
			"success_text": "Exquisite. Sir Julian sends his regards."}),
		_tmpl("h_bank", "Sterling Work", "heist", "consortium", false, 60, 5, 250000, 60, 0, 1.0, {"handcrafted": true, "repeatable": false,
			"briefing": "The big one. Hit Sterling & Crowe's vault. You'll need a fast car and nerves of steel.",
			"steps": [{"type": "goto_site", "site": "bank", "text": "Enter Sterling & Crowe Bank"}, {"type": "hold_site", "site": "bank", "point": "vault", "seconds": 40, "text": "Crack the vault (stay close)", "wanted": 4}, {"type": "lose_wanted", "text": "Escape — lose the police"}, {"type": "goto_site", "site": "warehouse_east", "text": "Lie low at Unit 7"}],
			"success_text": "You're in the papers tomorrow. Anonymously, of course."}),
		_tmpl("h_armoured", "Cash in Transit", "heist", "independents", false, 30, 4, 35000, 30, 0, 0.9, {"handcrafted": true, "repeatable": false,
			"briefing": "An armoured van does its rounds through Central. Ram it until it stops, grab the cash bags.",
			"steps": [{"type": "pursue_target", "model": "sprinto", "text": "Find and disable the armoured van", "armoured": true}, {"type": "collect_drop", "item": "cash_bag", "count": 2, "text": "Grab the cash bags"}, {"type": "lose_wanted", "text": "Lose the police"}, {"type": "goto_site", "site": "gang_independent", "text": "Bring the cash to Ray"}],
			"success_text": "Ray's buying the next round."}),
		_tmpl("h_jailbreak", "Breaking Out", "escape", "independents", false, 20, 4, 8000, 25, 0, 0.0, {"handcrafted": true, "repeatable": false,
			"briefing": "One of Ray's lads is in HMP Wandle. Get arrested on purpose, find him, then break out together.",
			"steps": [{"type": "get_jailed", "text": "Get yourself sent to HMP Wandle (3+ stars and get arrested)"}, {"type": "prison_escape", "text": "Escape from HMP Wandle"}, {"type": "lose_wanted", "text": "Lose the police"}],
			"success_text": "Legend. They'll be talking about that one for years."}),
		_tmpl("h_derby", "Docklands Derby", "race", "motor_club", false, 20, 3, 12000, 30, 0, 0.0, {"handcrafted": true, "repeatable": false,
			"briefing": "The club's championship decider at the Docklands Circuit. Win and you're one of us.",
			"steps": [{"type": "race", "race": "circuit_gp", "text": "Win the Docklands Grand Prix"}],
			"success_text": "Welcome to the club, properly."}),
	]
	for t in H:
		_save(t, "missions", t.id)

func _races() -> void:
	var R := [
		["south_sprint", "Old Kent Road Sprint", "street", false, "", 200, 1800, 1, 3, [Vector3(-440, 0, 242), Vector3(-300, 0, 272), Vector3(-170, 0, 252), Vector3(-40, 0, 262), Vector3(80, 0, 272), Vector3(220, 0, 248)], false, 0.0, "Illegal street race along the Old Kent Road."],
		["embankment_p2p", "Embankment Dash", "point_to_point", false, "", 500, 4000, 1, 3, [Vector3(-560, 0, -118), Vector3(-420, 0, -92), Vector3(-300, 0, -44), Vector3(-180, 0, -20), Vector3(-60, 0, -38), Vector3(60, 0, -68), Vector3(180, 0, -78), Vector3(300, 0, -70)], false, 0.0, "Midnight run along the north bank."],
		["circuit_gp", "Docklands Grand Prix", "circuit", true, "", 1000, 9000, 3, 5, [], true, 0.0, "Three laps of the Docklands Circuit."],
		["circuit_trial", "Circuit Time Trial", "time_trial", true, "", 100, 1500, 1, 0, [], true, 52.0, "Beat the target lap time."],
		["drag_strip", "Silvertown Drag", "drag", false, "", 300, 2500, 1, 1, [Vector3(560, 0, 330), Vector3(560, 0, 470)], false, 0.0, "Quarter-mile, two cars, no excuses."],
		["drift_wharf", "Wharf Drift Session", "drift", true, "", 150, 2000, 1, 0, [], true, 0.0, "Score 15,000 drift points around the circuit."],
		["bike_run", "Northern Line Bike Run", "motorcycle", false, "motorcycle", 250, 3000, 1, 3, [Vector3(-560, 0, -440), Vector3(-400, 0, -430), Vector3(-150, 0, -446), Vector3(100, 0, -432), Vector3(350, 0, -442)], false, 0.0, "Motorcycles only along Northern Way."],
		["hatch_cup", "Hatchback Cup", "circuit", true, "hatchback", 300, 3500, 2, 4, [], true, 0.0, "Hatchbacks only — two laps."],
		["super_series", "Supercar Series", "championship", true, "supercar", 5000, 60000, 1, 4, [], true, 0.0, "Three rounds for the fastest cars in London.", ["circuit_gp", "embankment_p2p", "drag_strip"]],
	]
	for rr in R:
		var d := RaceData.new()
		d.id = rr[0]; d.display_name = rr[1]; d.kind = rr[2]; d.legal = rr[3]; d.vehicle_class = rr[4]
		d.entry_fee = rr[5]; d.prize = rr[6]; d.laps = rr[7]; d.opponents = rr[8]
		d.checkpoints = PackedVector3Array(rr[9]); d.use_circuit = rr[10]; d.time_target = rr[11]; d.description = rr[12]
		if rr.size() > 13:
			d.championship_races = PackedStringArray(rr[13])
		_save(d, "races", d.id)
