class_name SiteNode
extends Node3D
## A hand-specified location (shop, pub, police station, dealership, property...).
## Collision + interaction points exist from load; the voxel visual is streamed in
## by WorldStreamingManager when the player is near. Interiors are real, walkable
## spaces inside the building shell (no loading screens).

var site: Dictionary
var kind: String
var W := 12.0
var D := 12.0
var H := 9.0
var GF := 3.8                     # ground floor height (interior)
var visual: Node3D = null
var static_body: StaticBody3D
var interact_points: Array = []   # [{id, local, prompt}]
var npc_spots: Array = []         # [{local:Vector3, yaw, role}]
var display_spots: Array = []     # local transforms for display vehicles
var spawned_npcs: Array = []
var drive_in := false
var interior := false
var rng := RandomNumberGenerator.new()

const INTERIOR_KINDS := ["flat", "corner_shop", "clothes", "hardware", "pub", "nightclub", "bank", "jewellers", "police", "hospital", "hangout", "house", "apartment", "restaurant", "hotel", "office_site", "tower_lobby", "mansion"]
const YARD_KINDS := ["customs", "respray", "dealer", "chop", "scrap", "impound", "depot", "warehouse_site", "garage_site", "lockup"]

func setup(s: Dictionary, b: Dictionary) -> void:
	site = s
	kind = s.kind
	name = "Site_" + s.id
	W = s.w
	D = s.d
	H = b.h
	rng.seed = hash(s.id)
	transform = ChunkBuilder.building_xform(b)
	interior = kind in INTERIOR_KINDS
	drive_in = kind in YARD_KINDS
	if kind in ["dealer", "customs", "respray", "chop", "scrap", "impound", "depot", "garage_site", "warehouse_site"]:
		GF = 5.0
	static_body = StaticBody3D.new()
	static_body.collision_layer = CityPhysics.L_WORLD
	static_body.collision_mask = 0
	add_child(static_body)
	_define_layout()
	_build_collision()

func world_point(local: Vector3) -> Vector3:
	return global_transform * local

func _define_layout() -> void:
	var fz := D * 0.5
	match kind:
		"corner_shop", "hardware":
			interact_points.append({"id": "counter", "local": Vector3(-W * 0.5 + 2.6, 0, -D * 0.5 + 3.2), "prompt": "Shop counter"})
			interact_points.append({"id": "rob", "local": Vector3(-W * 0.5 + 2.6, 0, -D * 0.5 + 3.2), "prompt": "Rob till (aim weapon)"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 1.2, 0, -D * 0.5 + 2.0), "yaw": 0.6, "role": "shopkeeper"})
		"clothes":
			interact_points.append({"id": "wardrobe", "local": Vector3(W * 0.5 - 2.0, 0, -D * 0.5 + 2.0), "prompt": "Try on clothes"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 1.5, 0, -D * 0.5 + 2.0), "yaw": 0.6, "role": "shopkeeper"})
		"pub":
			interact_points.append({"id": "bar", "local": Vector3(0, 0, -D * 0.5 + 3.4), "prompt": "Order a pint"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 1.6), "yaw": 0.0, "role": "barkeep"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.2, 0, 1.0), "yaw": 1.6, "role": "punter"})
			npc_spots.append({"local": Vector3(W * 0.5 - 2.2, 0, 0.0), "yaw": -1.6, "role": "punter"})
		"nightclub":
			interact_points.append({"id": "bar", "local": Vector3(-W * 0.5 + 3.0, 0, -D * 0.5 + 3.0), "prompt": "Buy a drink"})
			interact_points.append({"id": "dance", "local": Vector3(2.0, 0, 0), "prompt": "Dance"})
			for i in 6:
				npc_spots.append({"local": Vector3(rng.randf_range(-2, 5), 0, rng.randf_range(-3, 3)), "yaw": rng.randf() * TAU, "role": "dancer"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 1.5, 0, -D * 0.5 + 1.5), "yaw": 0.6, "role": "barkeep"})
		"bank":
			interact_points.append({"id": "counter", "local": Vector3(0, 0, -D * 0.5 + 4.6), "prompt": "Bank counter"})
			interact_points.append({"id": "vault", "local": Vector3(W * 0.5 - 3.0, 0, -D * 0.5 + 1.8), "prompt": "Vault door"})
			npc_spots.append({"local": Vector3(-2.5, 0, -D * 0.5 + 3.2), "yaw": 0.0, "role": "teller"})
			npc_spots.append({"local": Vector3(2.5, 0, -D * 0.5 + 3.2), "yaw": 0.0, "role": "teller"})
			npc_spots.append({"local": Vector3(W * 0.5 - 1.5, 0, D * 0.5 - 2.0), "yaw": -2.4, "role": "guard"})
		"jewellers":
			interact_points.append({"id": "cases", "local": Vector3(0, 0, -0.5), "prompt": "Display cases"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 1.5), "yaw": 0.0, "role": "shopkeeper"})
		"police":
			interact_points.append({"id": "desk", "local": Vector3(0, 0, -D * 0.5 + 4.2), "prompt": "Front desk"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 2.6), "yaw": 0.0, "role": "police_desk"})
		"hospital":
			interact_points.append({"id": "reception", "local": Vector3(0, 0, -D * 0.5 + 4.0), "prompt": "A&E reception"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 2.4), "yaw": 0.0, "role": "nurse"})
		"flat", "house", "apartment", "mansion":
			interact_points.append({"id": "door", "local": Vector3(0, 0, fz + 0.6), "prompt": "Property"})
			interact_points.append({"id": "bed", "local": Vector3(-W * 0.5 + 2.0, 0, -D * 0.5 + 2.2), "prompt": "Sleep / Save"})
			interact_points.append({"id": "stash", "local": Vector3(W * 0.5 - 1.5, 0, -D * 0.5 + 1.2), "prompt": "Stash"})
			interact_points.append({"id": "wardrobe", "local": Vector3(-W * 0.5 + 1.2, 0, 0.5), "prompt": "Wardrobe"})
			interact_points.append({"id": "planning", "local": Vector3(W * 0.5 - 1.6, 0, 1.0), "prompt": "Planning board"})
		"hangout", "tower_lobby", "office_site":
			interact_points.append({"id": "contact", "local": Vector3(0, 0, -D * 0.5 + 3.0), "prompt": "Talk"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 1.8), "yaw": 0.0, "role": "contact"})
			npc_spots.append({"local": Vector3(-2.5, 0, -1.0), "yaw": 0.8, "role": "goon"})
			npc_spots.append({"local": Vector3(2.5, 0, -1.5), "yaw": -0.8, "role": "goon"})
		"restaurant", "hotel":
			interact_points.append({"id": "business", "local": Vector3(0, 0, -D * 0.5 + 3.4), "prompt": "Manager"})
			npc_spots.append({"local": Vector3(0, 0, -D * 0.5 + 2.0), "yaw": 0.0, "role": "shopkeeper"})
			npc_spots.append({"local": Vector3(-W * 0.3, 0, 0.5), "yaw": 1.2, "role": "punter"})
		"customs":
			interact_points.append({"id": "customs", "local": Vector3(0, 0, -1.0), "prompt": "Torque Lab — modify vehicle", "radius": 5.0})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.0, 0, -D * 0.5 + 2.0), "yaw": 0.8, "role": "mechanic"})
		"respray":
			interact_points.append({"id": "respray", "local": Vector3(0, 0, -1.0), "prompt": "Kwik Fix — respray & repair", "radius": 5.0})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.0, 0, -D * 0.5 + 2.0), "yaw": 0.8, "role": "mechanic"})
		"dealer":
			interact_points.append({"id": "dealer", "local": Vector3(-W * 0.5 + 3.0, 0, -D * 0.5 + 3.0), "prompt": "Browse vehicles"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.0, 0, -D * 0.5 + 1.8), "yaw": 0.5, "role": "dealer"})
			for i in 3:
				display_spots.append(Transform3D(Basis(Vector3.UP, 0.4), Vector3(-W * 0.5 + 8 + i * 7.0, 0.1, -1.0)))
		"chop":
			interact_points.append({"id": "chop", "local": Vector3(0, 0, -1.0), "prompt": "Sell stolen vehicle", "radius": 5.0})
			npc_spots.append({"local": Vector3(W * 0.5 - 2.0, 0, -D * 0.5 + 2.0), "yaw": -0.8, "role": "fence"})
		"scrap":
			interact_points.append({"id": "scrap", "local": Vector3(0, 0, 0), "prompt": "Scrap / sell vehicle", "radius": 7.0})
			npc_spots.append({"local": Vector3(-W * 0.5 + 3.0, 0, -D * 0.5 + 3.0), "yaw": 0.8, "role": "fence"})
		"impound":
			interact_points.append({"id": "impound", "local": Vector3(-W * 0.5 + 3.0, 0, D * 0.5 - 4.0), "prompt": "Impound office"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.0, 0, D * 0.5 - 5.5), "yaw": 0.0, "role": "police_desk"})
		"depot":
			interact_points.append({"id": "job", "local": Vector3(-W * 0.5 + 3.0, 0, D * 0.5 - 4.0), "prompt": "Sign on for work"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 2.0, 0, D * 0.5 - 5.5), "yaw": 0.0, "role": "foreman"})
		"warehouse_site", "garage_site":
			interact_points.append({"id": "contact", "local": Vector3(-W * 0.5 + 3.0, 0, -D * 0.5 + 3.5), "prompt": "Talk"})
			interact_points.append({"id": "garage", "local": Vector3(2, 0, 0), "prompt": "Store vehicle", "radius": 5.0})
			npc_spots.append({"local": Vector3(-W * 0.5 + 3.0, 0, -D * 0.5 + 2.0), "yaw": 0.0, "role": "contact"})
			npc_spots.append({"local": Vector3(-W * 0.5 + 6.0, 0, -D * 0.5 + 3.0), "yaw": -0.6, "role": "goon"})
		"lockup":
			interact_points.append({"id": "garage", "local": Vector3(0, 0, fz + 1.5), "prompt": "Lock-up garage", "radius": 4.0})

func _wall(a: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = a
	static_body.add_child(cs)

func _build_collision() -> void:
	var t := 0.3
	if interior:
		var door_w := 1.8
		_wall(Vector3(0, GF * 0.5, -D * 0.5 + t * 0.5), Vector3(W, GF, t))
		_wall(Vector3(-W * 0.5 + t * 0.5, GF * 0.5, 0), Vector3(t, GF, D))
		_wall(Vector3(W * 0.5 - t * 0.5, GF * 0.5, 0), Vector3(t, GF, D))
		var side := (W - door_w) * 0.5
		_wall(Vector3(-W * 0.5 + side * 0.5, GF * 0.5, D * 0.5 - t * 0.5), Vector3(side, GF, t))
		_wall(Vector3(W * 0.5 - side * 0.5, GF * 0.5, D * 0.5 - t * 0.5), Vector3(side, GF, t))
		_wall(Vector3(0, GF + 2.5, D * 0.5 - t * 0.5), Vector3(door_w, 5.0, t))
		_wall(Vector3(0, (H + GF) * 0.5 + 0.1, 0), Vector3(W, H - GF, D))
		_wall(Vector3(0, 0.05, 0), Vector3(W, 0.1, D))
		# counters
		match kind:
			"corner_shop", "hardware", "clothes":
				_wall(Vector3(-W * 0.5 + 2.6, 0.55, -D * 0.5 + 2.6), Vector3(3.0, 1.1, 0.8))
				for i in 2:
					_wall(Vector3(1.0 + i * 2.6, 0.9, -0.5), Vector3(0.8, 1.8, D * 0.5))
			"pub", "bank", "police", "hospital", "jewellers":
				var cz := -D * 0.5 + (3.6 if kind == "bank" else 2.6)
				_wall(Vector3(0, 0.55, cz), Vector3(W - 2.4, 1.1, 0.8))
	elif drive_in:
		# yard walls with a wide gate on the street side, small office at back
		var gate := minf(W - 4.0, 9.0)
		var wh := 2.4
		_wall(Vector3(0, GF * 0.5, -D * 0.5 + 0.2), Vector3(W, GF, 0.4))
		_wall(Vector3(-W * 0.5 + 0.2, wh * 0.5, 0), Vector3(0.4, wh, D))
		_wall(Vector3(W * 0.5 - 0.2, wh * 0.5, 0), Vector3(0.4, wh, D))
		var side := (W - gate) * 0.5
		_wall(Vector3(-W * 0.5 + side * 0.5, wh * 0.5, D * 0.5 - 0.2), Vector3(side, wh, 0.4))
		_wall(Vector3(W * 0.5 - side * 0.5, wh * 0.5, D * 0.5 - 0.2), Vector3(side, wh, 0.4))
		if kind in ["customs", "respray", "dealer", "chop", "lockup"]:
			_wall(Vector3(0, GF + 0.15, -D * 0.25), Vector3(W, 0.3, D * 0.5))  # canopy / roof over bays
	else:
		_wall(Vector3(0, H * 0.5, 0), Vector3(W, H, D))

# ============================================================== visuals
func build_visual() -> void:
	if visual:
		return
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var vb := VoxelBuilder.new(hash(site.id))
	var bgen := BuildingGen.new()
	bgen.rng.seed = hash(site.id)
	if interior:
		_shell(vb, bgen)
		_furnish(vb)
	elif drive_in:
		_yard(vb, bgen)
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat
	visual.add_child(mi)
	_sign()
	_spawn_npcs()
	_spawn_displays()
	# a soft interior light for walkable interiors
	if interior:
		var l := OmniLight3D.new()
		l.position = Vector3(0, GF - 0.6, 0)
		l.omni_range = maxf(W, D) * 0.8
		l.light_energy = 0.8
		l.light_color = Color(1, 0.92, 0.8) if kind != "nightclub" else Color(0.8, 0.2, 1.0)
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 40
		l.distance_fade_length = 20
		visual.add_child(l)

func free_visual() -> void:
	if visual:
		visual.queue_free()
		visual = null
	for n in spawned_npcs:
		if is_instance_valid(n):
			n.queue_free()
	spawned_npcs.clear()

func _main_color(bgen: BuildingGen) -> Color:
	match kind:
		"police": return Color(0.35, 0.37, 0.42)
		"hospital": return Color(0.85, 0.85, 0.82)
		"bank", "jewellers", "hotel", "tower_lobby", "office_site": return BuildingGen.PORTLAND
		"nightclub": return Color(0.15, 0.14, 0.16)
		"apartment", "mansion": return BuildingGen.STUCCO
	return bgen._brick()

func _shell(vb: VoxelBuilder, bgen: BuildingGen) -> void:
	var col := _main_color(bgen)
	var t := 0.3
	var door_w := 1.8
	var side := (W - door_w) * 0.5
	var floor_col := Color(0.55, 0.45, 0.35) if kind in ["pub", "flat", "house", "apartment", "mansion", "restaurant"] else Color(0.7, 0.7, 0.68)
	if kind == "nightclub":
		floor_col = Color(0.1, 0.1, 0.12)
	vb.box(Vector3(0, 0.05, 0), Vector3(W - 0.1, 0.1, D - 0.1), floor_col)
	# interior walls (inner colour) and exterior
	var inner := Color(0.86, 0.83, 0.76) if kind != "nightclub" else Color(0.12, 0.1, 0.16)
	vb.box(Vector3(0, GF * 0.5, -D * 0.5 + t * 0.5), Vector3(W, GF, t), col)
	vb.box(Vector3(0, GF * 0.5, -D * 0.5 + t + 0.02), Vector3(W - 0.6, GF, 0.04), inner)
	for s in [-1.0, 1.0]:
		vb.box(Vector3(s * (W * 0.5 - t * 0.5), GF * 0.5, 0), Vector3(t, GF, D), col)
		vb.box(Vector3(s * (W * 0.5 - t - 0.02), GF * 0.5, 0), Vector3(0.04, GF, D - 0.6), inner)
		vb.box(Vector3(s * (W * 0.5 - side * 0.5), 0.5, D * 0.5 - t * 0.5), Vector3(side, 1.0, t), col)
		vb.box(Vector3(s * (W * 0.5 - side * 0.5), GF - 0.6, D * 0.5 - t * 0.5), Vector3(side, 1.2, t), col)
		# shop window glass (non-solid visual only above stallriser; collision covers it)
		vb.box(Vector3(s * (W * 0.5 - side * 0.5), 1.6, D * 0.5 - t * 0.5), Vector3(side - 0.6, 1.2, 0.06), Color(0.3, 0.38, 0.4, 0.75))
		vb.box(Vector3(s * (W * 0.5 - 0.3), 1.6, D * 0.5 - t * 0.5), Vector3(0.6, 1.2, t), col)
		vb.box(Vector3(s * (door_w * 0.5 + 0.15), 1.6, D * 0.5 - t * 0.5), Vector3(0.3, 1.2, t), col)
	vb.box(Vector3(0, GF - 0.3, D * 0.5 - t * 0.5), Vector3(door_w, 0.6, t), col)
	# ceiling & upper floors
	vb.box(Vector3(0, GF - 0.05, 0), Vector3(W - 0.6, 0.1, D - 0.6), Color(0.92, 0.92, 0.9))
	var upper_h := H - GF
	vb.box(Vector3(0, GF + upper_h * 0.5, 0), Vector3(W, upper_h, D), col, VoxelBuilder.F_ALL & ~VoxelBuilder.F_YN)
	var floors := int(upper_h / 3.0)
	for f in floors:
		var n := maxi(1, int(W / 2.6))
		for i in n:
			var x := -W * 0.5 + (i + 0.5) * W / n
			bgen._win(vb, x, GF + f * 3.0 + 0.8, D * 0.5, 1.1, 1.6, 1.0)
			bgen._win(vb, x, GF + f * 3.0 + 0.8, -D * 0.5, 1.1, 1.6, -1.0)
	bgen._parapet(vb, W, D, H, col)
	# fascia/sign board colour by kind
	var fascia := Color(0.1, 0.3, 0.6, 0.5)
	match kind:
		"police": fascia = Color(0.05, 0.15, 0.55, 0.45)
		"hospital": fascia = Color(0.1, 0.35, 0.75, 0.45)
		"pub": fascia = Color(0.75, 0.6, 0.2, 0.5)
		"nightclub": fascia = Color(0.9, 0.1, 0.8, 0.3)
		"bank": fascia = Color(0.05, 0.25, 0.2, 0.9)
		"jewellers": fascia = Color(0.1, 0.1, 0.1, 0.9)
		"corner_shop": fascia = Color(0.1, 0.6, 0.3, 0.45)
		"clothes": fascia = Color(0.8, 0.3, 0.4, 0.45)
		"flat", "house", "apartment", "mansion": fascia = col.darkened(0.2)
	vb.box(Vector3(0, GF + 0.4, D * 0.5 + 0.15), Vector3(W, 0.8, 0.3), fascia)
	if kind == "police":
		# blue lamp
		vb.box(Vector3(0, GF + 1.4, D * 0.5 + 0.4), Vector3(0.5, 0.6, 0.5), Color(0.2, 0.4, 1.0, 0.3))
	if kind == "bank" or kind == "hotel":
		for x in [-W * 0.35, W * 0.35]:
			vb.box(Vector3(x, (GF + 3) * 0.5, D * 0.5 + 0.6), Vector3(0.7, GF + 3, 0.7), BuildingGen.PORTLAND.lightened(0.05))
		vb.box(Vector3(0, GF + 3.2, D * 0.5 + 0.6), Vector3(W, 0.5, 1.4), BuildingGen.PORTLAND)

func _furnish(vb: VoxelBuilder) -> void:
	var wood := Color(0.45, 0.3, 0.18)
	var dark := Color(0.2, 0.2, 0.22)
	match kind:
		"corner_shop", "hardware":
			vb.box(Vector3(-W * 0.5 + 2.6, 0.55, -D * 0.5 + 2.6), Vector3(3.0, 1.1, 0.8), wood)
			vb.box(Vector3(-W * 0.5 + 2.0, 1.25, -D * 0.5 + 2.6), Vector3(0.6, 0.3, 0.4), dark)  # till
			for i in 2:
				var x := 1.0 + i * 2.6
				vb.box(Vector3(x, 0.9, -0.5), Vector3(0.8, 1.8, D * 0.5), Color(0.75, 0.75, 0.72))
				for sh in 4:
					for k in 6:
						var c := Color.from_hsv(rng.randf(), 0.6, 0.85)
						vb.box(Vector3(x + (0.42 if k % 2 == 0 else -0.42), 0.3 + sh * 0.42, -0.5 - D * 0.22 + k * D * 0.09), Vector3(0.1, 0.3, 0.35), c)
			vb.box(Vector3(W * 0.5 - 0.8, 1.0, -D * 0.5 + 1.0), Vector3(1.2, 2.0, 1.4), Color(0.85, 0.88, 0.9))  # drinks fridge
			vb.box(Vector3(W * 0.5 - 0.8, 1.0, -D * 0.5 + 1.75), Vector3(1.0, 1.8, 0.05), Color(0.6, 0.85, 1.0, 0.4))
		"clothes":
			vb.box(Vector3(-W * 0.5 + 2.6, 0.55, -D * 0.5 + 2.6), Vector3(3.0, 1.1, 0.8), Color(0.9, 0.9, 0.9))
			for i in 3:
				var x := -1.0 + i * 2.2
				vb.box(Vector3(x, 1.5, 0), Vector3(0.06, 0.06, 3.0), Color(0.7, 0.7, 0.7))
				for k in 8:
					vb.box(Vector3(x, 1.05, -1.3 + k * 0.37), Vector3(0.5, 0.85, 0.12), Color.from_hsv(rng.randf(), 0.5, 0.7))
			vb.box(Vector3(W * 0.5 - 2.0, 1.2, -D * 0.5 + 0.6), Vector3(1.6, 2.4, 0.1), Color(0.8, 0.85, 0.9, 0.7))  # mirror
		"pub":
			vb.box(Vector3(0, 0.55, -D * 0.5 + 2.6), Vector3(W - 2.4, 1.1, 0.8), wood.darkened(0.2))
			vb.box(Vector3(0, 1.12, -D * 0.5 + 2.6), Vector3(W - 2.2, 0.06, 1.0), wood)
			for i in 4:
				vb.box(Vector3(-1.5 + i * 1.0, 1.35, -D * 0.5 + 2.4), Vector3(0.1, 0.45, 0.1), Color(0.8, 0.7, 0.3))  # pumps
			vb.box(Vector3(0, 1.8, -D * 0.5 + 0.5), Vector3(W - 1.0, 2.0, 0.4), wood.darkened(0.3))  # back bar
			for i in 12:
				vb.box(Vector3(-W * 0.4 + i * W * 0.07, 2.2, -D * 0.5 + 0.75), Vector3(0.12, 0.35, 0.12), Color.from_hsv(rng.randf(), 0.7, 0.6, 0.85))
			for tx in [-W * 0.3, W * 0.3]:
				for tz in [0.0, 2.5]:
					vb.box(Vector3(tx, 0.75, tz), Vector3(1.2, 0.08, 1.2), wood)
					vb.box(Vector3(tx, 0.37, tz), Vector3(0.15, 0.74, 0.15), dark)
			vb.box(Vector3(W * 0.5 - 0.4, 1.8, 0), Vector3(0.1, 1.0, 1.0), Color(0.2, 0.6, 0.3))  # dartboard-ish
		"nightclub":
			for i in 5:
				for k in 5:
					var c := Color.from_hsv((i * 5 + k) * 0.07, 0.8, 0.9, 0.35 if (i + k) % 2 == 0 else 1.0)
					vb.box(Vector3(2.0 - 2.0 + i * 1.0, 0.11, -2.0 + k * 1.0), Vector3(0.98, 0.02, 0.98), c)
			vb.box(Vector3(-W * 0.5 + 3.0, 0.55, -D * 0.5 + 2.4), Vector3(4.0, 1.1, 0.8), Color(0.2, 0.2, 0.25))
			vb.box(Vector3(W * 0.5 - 2.0, 0.6, -D * 0.5 + 1.5), Vector3(3.0, 1.2, 1.5), dark)  # DJ booth
			for i in 3:
				vb.box(Vector3(-W * 0.3 + i * W * 0.3, GF - 0.3, 0), Vector3(0.4, 0.3, 0.4), Color(0.2, 0.9, 1.0, 0.2))
		"bank":
			vb.box(Vector3(0, 0.55, -D * 0.5 + 3.6), Vector3(W - 2.4, 1.1, 0.8), Color(0.5, 0.35, 0.2))
			vb.box(Vector3(0, 1.6, -D * 0.5 + 3.6), Vector3(W - 2.4, 1.0, 0.05), Color(0.7, 0.8, 0.85, 0.6))
			vb.box(Vector3(W * 0.5 - 3.0, 1.4, -D * 0.5 + 0.35), Vector3(2.4, 2.4, 0.3), Color(0.55, 0.55, 0.58))  # vault door
			vb.box(Vector3(W * 0.5 - 3.0, 1.4, -D * 0.5 + 0.55), Vector3(0.6, 0.6, 0.2), Color(0.8, 0.7, 0.3))
			vb.box(Vector3(0, 0.11, 1.0), Vector3(3.0, 0.02, D * 0.6), Color(0.5, 0.1, 0.12))  # carpet
		"jewellers":
			for i in 3:
				var x := -W * 0.3 + i * W * 0.3
				vb.box(Vector3(x, 0.5, -0.5), Vector3(1.6, 1.0, 0.8), Color(0.15, 0.15, 0.15))
				vb.box(Vector3(x, 1.2, -0.5), Vector3(1.5, 0.4, 0.7), Color(0.8, 0.9, 1.0, 0.6))
				for k in 4:
					vb.box(Vector3(x - 0.5 + k * 0.33, 1.05, -0.5), Vector3(0.12, 0.08, 0.12), Color(1.0, 0.85, 0.3, 0.5))
			vb.box(Vector3(0, 0.55, -D * 0.5 + 2.6), Vector3(W - 2.4, 1.1, 0.8), Color(0.15, 0.15, 0.15))
		"police", "hospital":
			var c := Color(0.25, 0.3, 0.45) if kind == "police" else Color(0.85, 0.88, 0.9)
			vb.box(Vector3(0, 0.55, -D * 0.5 + 2.6), Vector3(W - 2.4, 1.1, 0.8), c)
			for i in 5:
				vb.box(Vector3(-W * 0.35 + i * 1.0, 0.45, D * 0.5 - 2.0), Vector3(0.6, 0.1, 0.6), Color(0.3, 0.3, 0.35))
			vb.box(Vector3(0, 2.4, -D * 0.5 + 0.35), Vector3(3.0, 0.8, 0.05), Color(0.9, 0.9, 0.9, 0.55))
		"flat", "house", "apartment", "mansion":
			# bedroom corner, sofa, tv, kitchen, wardrobe, stash
			vb.box(Vector3(-W * 0.5 + 2.0, 0.35, -D * 0.5 + 1.6), Vector3(2.0, 0.5, 2.6), Color(0.9, 0.9, 0.95))
			vb.box(Vector3(-W * 0.5 + 2.0, 0.65, -D * 0.5 + 0.5), Vector3(2.0, 0.6, 0.3), wood)
			vb.box(Vector3(0, 0.4, 1.5), Vector3(2.6, 0.8, 0.9), Color(0.3, 0.35, 0.5))
			vb.box(Vector3(0, 0.75, 1.95), Vector3(2.6, 0.6, 0.2), Color(0.3, 0.35, 0.5))
			vb.box(Vector3(0, 1.3, -0.6), Vector3(1.8, 1.0, 0.1), Color(0.05, 0.05, 0.05))
			vb.box(Vector3(0, 1.3, -0.55), Vector3(1.6, 0.85, 0.02), Color(0.2, 0.35, 0.6, 0.5))  # TV
			vb.box(Vector3(0, 0.4, -0.6), Vector3(2.0, 0.8, 0.5), wood)
			vb.box(Vector3(W * 0.5 - 1.5, 0.45, -D * 0.5 + 1.2), Vector3(1.0, 0.9, 0.7), Color(0.3, 0.3, 0.3))  # safe
			vb.box(Vector3(-W * 0.5 + 0.7, 1.1, 0.5), Vector3(0.8, 2.2, 1.8), wood.darkened(0.1))  # wardrobe
			vb.box(Vector3(W * 0.5 - 0.6, 0.45, D * 0.5 - 3.0), Vector3(0.9, 0.9, 3.0), Color(0.85, 0.85, 0.85))  # kitchen
			vb.box(Vector3(W * 0.5 - 0.35, 1.5, 1.0), Vector3(0.1, 1.2, 2.0), Color(0.75, 0.7, 0.55))  # planning board
			vb.box(Vector3(0, 0.11, 0.5), Vector3(3.0, 0.02, 2.4), Color(0.6, 0.15, 0.15))  # rug
		"hangout", "tower_lobby", "office_site":
			vb.box(Vector3(0, 0.4, -D * 0.5 + 2.6), Vector3(2.4, 0.8, 1.0), wood.darkened(0.3))
			vb.box(Vector3(-W * 0.3, 0.4, 1.0), Vector3(2.4, 0.8, 0.9), Color(0.4, 0.15, 0.1))
			vb.box(Vector3(W * 0.3, 0.6, 1.0), Vector3(1.2, 1.2, 1.2), Color(0.3, 0.25, 0.2))  # crates
		"restaurant", "hotel":
			vb.box(Vector3(0, 0.55, -D * 0.5 + 2.6), Vector3(4.0, 1.1, 0.8), wood)
			for tx in [-W * 0.3, 0.0, W * 0.3]:
				vb.box(Vector3(tx, 0.75, 1.5), Vector3(1.4, 0.08, 1.0), Color(0.95, 0.95, 0.95))
				vb.box(Vector3(tx, 0.37, 1.5), Vector3(0.15, 0.74, 0.15), dark)

func _yard(vb: VoxelBuilder, bgen: BuildingGen) -> void:
	var col := bgen._brick() if kind != "dealer" else Color(0.85, 0.86, 0.88)
	var gate := minf(W - 4.0, 9.0)
	var side := (W - gate) * 0.5
	var wh := 2.4
	var ground := Color(0.4, 0.4, 0.4) if kind != "dealer" else Color(0.75, 0.75, 0.73)
	vb.box(Vector3(0, 0.03, 0), Vector3(W, 0.06, D), ground)
	vb.box(Vector3(0, GF * 0.5, -D * 0.5 + 0.2), Vector3(W, GF, 0.4), col)
	for s in [-1.0, 1.0]:
		vb.box(Vector3(s * (W * 0.5 - 0.2), wh * 0.5, 0), Vector3(0.4, wh, D), col)
		vb.box(Vector3(s * (W * 0.5 - side * 0.5), wh * 0.5, D * 0.5 - 0.2), Vector3(side, wh, 0.4), col)
		vb.box(Vector3(s * (gate * 0.5 + 0.3), wh * 0.5 + 0.3, D * 0.5 - 0.2), Vector3(0.6, wh + 0.6, 0.6), col.darkened(0.2))
	if kind in ["customs", "respray", "dealer", "chop", "lockup"]:
		vb.box(Vector3(0, GF + 0.15, -D * 0.25), Vector3(W, 0.3, D * 0.5), Color(0.3, 0.32, 0.35))
		for x in [-W * 0.5 + 0.5, W * 0.5 - 0.5]:
			vb.box(Vector3(x, GF * 0.5, 0), Vector3(0.3, GF, 0.3), Color(0.3, 0.32, 0.35))
	# office cabin
	vb.box(Vector3(-W * 0.5 + 2.5, 1.4, -D * 0.5 + 2.0), Vector3(4.0, 2.8, 3.0), Color(0.75, 0.75, 0.72))
	vb.box(Vector3(-W * 0.5 + 2.5, 1.6, -D * 0.5 + 3.52), Vector3(2.0, 1.0, 0.05), Color(0.2, 0.25, 0.3, 0.7))
	match kind:
		"customs", "respray":
			vb.box(Vector3(0, 0.07, -1.0), Vector3(4.0, 0.02, 6.0), Color(0.9, 0.75, 0.1))
			vb.box(Vector3(W * 0.5 - 1.2, 1.0, -2.0), Vector3(1.4, 2.0, 0.6), Color(0.7, 0.1, 0.1))  # tool chest
			if kind == "respray":
				vb.box(Vector3(0, GF - 0.6, -2.0), Vector3(3.0, 0.3, 0.3), Color(0.8, 0.8, 0.8))
		"chop", "scrap":
			for i in 6:
				vb.box(Vector3(W * 0.5 - 3.0, 0.5 + i * 0.9, -D * 0.5 + 3.0 + (i % 2) * 0.3), Vector3(4.0, 0.85, 1.8), Color.from_hsv(rng.randf(), 0.4, 0.4))  # crushed cars
			for i in 8:
				vb.box(Vector3(rng.randf_range(-W * 0.3, W * 0.3), 0.3, rng.randf_range(-D * 0.3, 0)), Vector3(0.6, 0.6, 0.6), Color(0.15, 0.15, 0.15))  # tyres
		"impound":
			for i in 4:
				vb.box(Vector3(-W * 0.3 + i * 4.0, 0.08, 2.0), Vector3(0.15, 0.02, 5.0), Color(0.95, 0.95, 0.95))
		"depot", "warehouse_site", "garage_site":
			for i in 4:
				vb.box(Vector3(W * 0.5 - 2.5, 0.6 + (i % 2) * 1.2, -D * 0.5 + 2 + (i / 2) * 1.4), Vector3(1.2, 1.2, 1.2), Color(0.55, 0.4, 0.25))
		"dealer":
			vb.box(Vector3(0, GF + 1.0, -D * 0.5 + 0.5), Vector3(W * 0.6, 1.2, 0.3), Color(0.1, 0.2, 0.5, 0.5))

func _sign() -> void:
	var names := {
		"corner_shop": "Locali Express", "clothes": "Threads", "hardware": "Graft & Co. Hardware",
		"pub": "The Crown & Anchor" if site.id == "pub_south" else ("The Lamb & Flag" if site.id == "pub_central" else "The Fixer's Arms"),
		"nightclub": "FABRIK", "bank": "Sterling & Crowe Bank", "jewellers": "Hatton Gems",
		"police": "POLICE", "hospital": "St Margaret's Hospital  A&E", "customs": "TORQUE LAB",
		"respray": "Kwik Fix", "chop": "Arch 42 Salvage", "scrap": "Barking Scrap Metal", "impound": "Met Vehicle Pound",
		"restaurant": "Bella Napoli", "hotel": "The Savoyard Hotel", "lockup": "Lock-up",
		"tower_lobby": "Consortium House", "office_site": "Office",
	}
	var text: String = names.get(kind, "")
	match site.id:
		"dealer_south": text = "Southside Motors"
		"dealer_west": text = "Mayfair Prestige"
		"dealer_docks": text = "Wharf Commercial & Bikes"
		"taxi_rank": text = "Black Cab Rank"
		"bus_depot": text = "London Buses — Walworth Garage"
		"parcel_depot": text = "ParcelFox Depot"
		"haulage_yard": text = "Thames Haulage"
		"recovery_depot": text = "AutoRescue Recovery"
		"security_firm": text = "Sentinel Security"
		"gang_motorclub": text = "Underground Motor Club"
		"gang_docklands": text = "Collective Freight"
		"gang_borough": text = "Borough Boxing Gym"
		"gang_night": text = "Velvet Lounge"
		"gunsmith": text = "Repairs"
		"commercial_tower": text = "One Riverside Plaza"
		"warehouse_east": text = "Unit 7"
	if text == "":
		return
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.005
	l.outline_size = 10
	l.modulate = Color(1, 1, 0.92)
	var y := GF + 0.4 if interior else GF + 1.0
	l.position = Vector3(0, y, D * 0.5 + 0.35)
	l.visibility_range_end = 150.0
	visual.add_child(l)

func _spawn_npcs() -> void:
	for spot in npc_spots:
		var npc = PedestrianManager.spawn_static_npc(world_point(spot.local), global_rotation.y + spot.yaw, spot.role, self)
		if npc:
			spawned_npcs.append(npc)

func _spawn_displays() -> void:
	if display_spots.is_empty():
		return
	var list = VehicleManager.dealer_stock(site.id)
	for i in mini(display_spots.size(), list.size()):
		var xf: Transform3D = global_transform * display_spots[i]
		var v = VehicleManager.spawn_vehicle(list[i], xf, {"display": true, "locked": true})
		if v:
			spawned_npcs.append(v)
