class_name CharacterModel
extends Node3D
## Voxel humanoid with procedural animation and a simple multi-body ragdoll.
## Appearance is a Dictionary so it can be saved and randomised.

const SKIN := [Color(0.98, 0.82, 0.7), Color(0.92, 0.72, 0.58), Color(0.78, 0.56, 0.4), Color(0.6, 0.4, 0.28), Color(0.42, 0.28, 0.2), Color(0.3, 0.2, 0.15)]
const HAIR_COLS := [Color(0.08, 0.06, 0.05), Color(0.3, 0.18, 0.1), Color(0.55, 0.35, 0.18), Color(0.85, 0.7, 0.4), Color(0.6, 0.2, 0.08), Color(0.7, 0.7, 0.7), Color(0.9, 0.3, 0.6)]
const CLOTH := [Color(0.1, 0.1, 0.12), Color(0.9, 0.9, 0.9), Color(0.15, 0.2, 0.45), Color(0.55, 0.1, 0.1), Color(0.2, 0.4, 0.25), Color(0.5, 0.5, 0.52), Color(0.85, 0.7, 0.2), Color(0.35, 0.25, 0.18), Color(0.95, 0.5, 0.1), Color(0.4, 0.2, 0.5), Color(0.2, 0.5, 0.75), Color(0.7, 0.55, 0.45)]
const TOPS := ["tshirt", "hoodie", "jacket", "suit", "tracksuit", "puffer", "hivis", "shirt", "police", "prison", "nurse", "polo"]
const LEGS := ["jeans", "trackies", "smart", "shorts", "skirt", "cargo"]
const SHOES := ["trainers", "boots", "smart", "hightops"]
const HAIRS := ["short", "buzz", "long", "bun", "afro", "mohawk", "bald", "fringe", "braids"]
const HATS := ["none", "cap", "beanie", "flatcap", "police_hat", "hardhat", "bucket"]
const ACCS := ["none", "glasses", "sunglasses", "earring"]
const JEWEL := ["none", "chain", "watch", "chain_watch"]

var appearance := {}
var hips: Node3D
var torso: MeshInstance3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var held: MeshInstance3D
var umbrella: MeshInstance3D
var phase := 0.0
var ragdolled := false
var rag_bodies: Array = []
var anim := {"speed": 0.0, "ground": true, "crouch": false, "aim": false, "punch": 0.0, "sit": false,
	"swim": false, "climb": false, "hands_up": false, "dance": false, "block": false, "dodge": 0.0, "carry": false, "lean": 0.0}

static var _mesh_cache := {}

static func random_appearance(rng: RandomNumberGenerator, role: String = "") -> Dictionary:
	var a := {
		"skin": rng.randi() % SKIN.size(), "hair": rng.randi() % HAIRS.size(), "hair_col": rng.randi() % HAIR_COLS.size(),
		"top": rng.randi() % 8, "top_col": rng.randi() % CLOTH.size(), "legs": rng.randi() % 4, "legs_col": rng.randi() % CLOTH.size(),
		"shoes": rng.randi() % SHOES.size(), "shoes_col": rng.randi() % CLOTH.size(), "hat": 0 if rng.randf() < 0.75 else rng.randi_range(1, 3),
		"hat_col": rng.randi() % CLOTH.size(), "acc": 0 if rng.randf() < 0.8 else rng.randi_range(1, 3), "jewel": 0 if rng.randf() < 0.85 else rng.randi_range(1, 3),
		"build": rng.randf_range(0.9, 1.15), "height": rng.randf_range(0.93, 1.06), "beard": rng.randf() < 0.2,
	}
	match role:
		"police", "police_desk":
			a.top = TOPS.find("police"); a.legs = 2; a.legs_col = 0; a.hat = HATS.find("police_hat"); a.shoes = 2; a.shoes_col = 0
		"prisoner":
			a.top = TOPS.find("prison"); a.legs = 1; a.legs_col = 5
		"guard":
			a.top = TOPS.find("shirt"); a.top_col = 2; a.legs = 2; a.legs_col = 0; a.hat = 0
		"nurse":
			a.top = TOPS.find("nurse"); a.legs = 2; a.legs_col = 2
		"mechanic", "foreman":
			a.top = TOPS.find("hivis"); a.legs = 5; a.legs_col = 2; a.hat = HATS.find("hardhat") if rng.randf() < 0.5 else 0
		"dealer", "teller", "contact":
			a.top = TOPS.find("suit"); a.top_col = rng.randi() % 3; a.legs = 2; a.legs_col = 0; a.shoes = 2
		"goon":
			a.top = [1, 4, 5][rng.randi() % 3]; a.top_col = 0; a.hat = 0 if rng.randf() < 0.5 else 2
	return a

func setup(app: Dictionary) -> void:
	appearance = app
	for c in get_children():
		c.queue_free()
	_build()

func _col(key: String, arr: Array) -> Color:
	return arr[clampi(int(appearance.get(key, 0)), 0, arr.size() - 1)]

func _cached(key: String, fn: Callable) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var vb := VoxelBuilder.new(hash(key))
	vb.jitter = 0.02
	fn.call(vb)
	var m := vb.build()
	if _mesh_cache.size() > 600:
		_mesh_cache.clear()
	_mesh_cache[key] = m
	return m

func _mi(mesh: Mesh, parent: Node3D, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Game.voxel_mat_fine
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build() -> void:
	var b: float = appearance.get("build", 1.0)
	var hgt: float = appearance.get("height", 1.0)
	scale = Vector3(hgt, hgt, hgt)
	var skin := _col("skin", SKIN)
	var top_style: String = TOPS[int(appearance.get("top", 0)) % TOPS.size()]
	var top_col := _col("top_col", CLOTH)
	var legs_style: String = LEGS[int(appearance.get("legs", 0)) % LEGS.size()]
	var legs_col := _col("legs_col", CLOTH)
	if legs_style == "jeans" and int(appearance.get("legs_col", 0)) % 3 == 0:
		legs_col = Color(0.22, 0.3, 0.48)
	var shoe_style: String = SHOES[int(appearance.get("shoes", 0)) % SHOES.size()]
	var shoe_col := _col("shoes_col", CLOTH)
	if top_style == "police":
		top_col = Color(0.08, 0.09, 0.12)
	elif top_style == "prison":
		top_col = Color(0.85, 0.45, 0.1)
	elif top_style == "hivis":
		top_col = Color(0.95, 0.85, 0.1)
	elif top_style == "nurse":
		top_col = Color(0.2, 0.35, 0.65)
	hips = Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0, 0.92, 0)
	add_child(hips)
	var tkey := "torso_%s_%s_%s_%.2f_%d" % [top_style, top_col.to_html(), skin.to_html(), b, int(appearance.get("jewel", 0))]
	torso = _mi(_cached(tkey, func(vb: VoxelBuilder): _torso(vb, top_style, top_col, skin, b, int(appearance.get("jewel", 0)))), hips)
	head = Node3D.new()
	head.position = Vector3(0, 0.62, 0)
	hips.add_child(head)
	var hkey := "head_%s_%d_%s_%d_%s_%d_%s" % [skin.to_html(), int(appearance.get("hair", 0)), _col("hair_col", HAIR_COLS).to_html(), int(appearance.get("hat", 0)), _col("hat_col", CLOTH).to_html(), int(appearance.get("acc", 0)), str(appearance.get("beard", false))]
	_mi(_cached(hkey, func(vb: VoxelBuilder): _head(vb, skin)), head)
	for s in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(s * (0.25 * b), 0.55, 0)
		hips.add_child(arm)
		var akey := "arm_%s_%s_%s_%.2f_%d_%d" % [top_style, top_col.to_html(), skin.to_html(), b, s, int(appearance.get("jewel", 0))]
		_mi(_cached(akey, func(vb: VoxelBuilder): _arm(vb, top_style, top_col, skin, b, s, int(appearance.get("jewel", 0)))), arm)
		if s < 0: arm_l = arm
		else: arm_r = arm
		var leg := Node3D.new()
		leg.position = Vector3(s * 0.1 * b, 0.92, 0)
		add_child(leg)
		var lkey := "leg_%s_%s_%s_%s_%s_%.2f" % [legs_style, legs_col.to_html(), shoe_style, shoe_col.to_html(), skin.to_html(), b]
		_mi(_cached(lkey, func(vb: VoxelBuilder): _leg(vb, legs_style, legs_col, shoe_style, shoe_col, skin, b)), leg)
		if s < 0: leg_l = leg
		else: leg_r = leg
	held = MeshInstance3D.new()
	held.material_override = Game.voxel_mat_fine
	held.position = Vector3(0, -0.62, 0.05)
	arm_r.add_child(held)
	umbrella = MeshInstance3D.new()
	umbrella.mesh = _cached("umbrella", func(vb: VoxelBuilder):
		vb.box(Vector3(0, 0.5, 0), Vector3(0.03, 1.0, 0.03), Color(0.1, 0.1, 0.1))
		for i in 4:
			var w := 1.1 - i * 0.22
			vb.box(Vector3(0, 1.0 + i * 0.06, 0), Vector3(w, 0.06, w), Color(0.08, 0.08, 0.1)))
	umbrella.material_override = Game.voxel_mat_fine
	umbrella.position = Vector3(0, -0.55, 0.1)
	umbrella.visible = false
	arm_l.add_child(umbrella)

func _torso(vb: VoxelBuilder, style: String, col: Color, skin: Color, b: float, jewel: int) -> void:
	var w := 0.4 * b
	var bulk := 0.0
	if style in ["puffer", "hoodie", "jacket"]:
		bulk = 0.03
	vb.box(Vector3(0, 0.3, 0), Vector3(w + bulk * 2, 0.6, 0.22 + bulk * 2), col)
	vb.box(Vector3(0, 0.6, 0), Vector3(0.12, 0.08, 0.12), skin)  # neck
	match style:
		"suit":
			vb.box(Vector3(0, 0.38, 0.115), Vector3(0.12, 0.44, 0.02), Color(0.95, 0.95, 0.95))
			vb.box(Vector3(0, 0.36, 0.125), Vector3(0.04, 0.38, 0.02), Color(0.6, 0.1, 0.1))
		"hoodie":
			vb.box(Vector3(0, 0.57, -0.12), Vector3(0.3, 0.14, 0.08), col.darkened(0.15))
			vb.box(Vector3(0, 0.15, 0.125), Vector3(0.24, 0.12, 0.02), col.darkened(0.1))
		"tracksuit":
			for s in [-1.0, 1.0]:
				vb.box(Vector3(s * (w * 0.5 + 0.005), 0.3, 0), Vector3(0.02, 0.6, 0.06), Color(0.95, 0.95, 0.95))
			vb.box(Vector3(0, 0.3, 0.115), Vector3(0.02, 0.58, 0.02), Color(0.7, 0.7, 0.7))
		"puffer":
			for i in 4:
				vb.box(Vector3(0, 0.08 + i * 0.15, 0), Vector3(w + 0.08, 0.04, 0.3), col.darkened(0.12))
		"hivis":
			vb.box(Vector3(0, 0.25, 0.115), Vector3(w + 0.01, 0.04, 0.02), Color(0.8, 0.8, 0.8, 0.6))
			vb.box(Vector3(0, 0.25, -0.115), Vector3(w + 0.01, 0.04, 0.02), Color(0.8, 0.8, 0.8, 0.6))
		"police":
			vb.box(Vector3(0, 0.32, 0), Vector3(w + 0.05, 0.34, 0.27), Color(0.85, 0.9, 0.1))  # hi-vis stab vest
			vb.box(Vector3(0, 0.4, 0.14), Vector3(0.22, 0.06, 0.01), Color(0.9, 0.9, 0.9))
			vb.box(Vector3(0.1, 0.5, 0.14), Vector3(0.05, 0.08, 0.02), Color(0.1, 0.1, 0.1))  # radio
		"prison":
			vb.box(Vector3(0, 0.45, 0.115), Vector3(0.1, 0.06, 0.02), Color(0.1, 0.1, 0.1))
		"shirt", "polo":
			vb.box(Vector3(0, 0.57, 0.06), Vector3(0.2, 0.05, 0.12), col.lightened(0.2))
	vb.box(Vector3(0, 0.02, 0), Vector3(w + 0.01, 0.05, 0.23), Color(0.12, 0.1, 0.08))  # belt
	if jewel == 1 or jewel == 3:
		vb.box(Vector3(0, 0.5, 0.12), Vector3(0.14, 0.02, 0.02), Color(1.0, 0.8, 0.2, 0.55))
		vb.box(Vector3(0, 0.45, 0.125), Vector3(0.04, 0.05, 0.02), Color(1.0, 0.8, 0.2, 0.55))

func _head(vb: VoxelBuilder, skin: Color) -> void:
	var hs := 0.26
	vb.box(Vector3(0, 0.14, 0), Vector3(hs, 0.28, hs), skin)
	vb.box(Vector3(-0.055, 0.17, 0.131), Vector3(0.04, 0.035, 0.01), Color(0.95, 0.95, 0.95))
	vb.box(Vector3(0.055, 0.17, 0.131), Vector3(0.04, 0.035, 0.01), Color(0.95, 0.95, 0.95))
	vb.box(Vector3(-0.055, 0.17, 0.136), Vector3(0.02, 0.03, 0.01), Color(0.1, 0.12, 0.15))
	vb.box(Vector3(0.055, 0.17, 0.136), Vector3(0.02, 0.03, 0.01), Color(0.1, 0.12, 0.15))
	vb.box(Vector3(0, 0.12, 0.14), Vector3(0.035, 0.05, 0.03), skin.darkened(0.08))
	vb.box(Vector3(0, 0.06, 0.132), Vector3(0.08, 0.015, 0.01), skin.darkened(0.35))
	vb.box(Vector3(-0.135, 0.14, 0), Vector3(0.02, 0.06, 0.04), skin)
	vb.box(Vector3(0.135, 0.14, 0), Vector3(0.02, 0.06, 0.04), skin)
	var hc := _col("hair_col", HAIR_COLS)
	var hair: String = HAIRS[int(appearance.get("hair", 0)) % HAIRS.size()]
	if appearance.get("beard", false):
		vb.box(Vector3(0, 0.03, 0.12), Vector3(0.24, 0.07, 0.03), hc)
		vb.box(Vector3(0, 0.085, 0.137), Vector3(0.1, 0.02, 0.01), hc)
	match hair:
		"short":
			vb.box(Vector3(0, 0.29, -0.01), Vector3(0.28, 0.04, 0.28), hc)
			vb.box(Vector3(0, 0.22, -0.12), Vector3(0.28, 0.16, 0.04), hc)
		"buzz":
			vb.box(Vector3(0, 0.285, 0), Vector3(0.27, 0.02, 0.27), hc)
		"long":
			vb.box(Vector3(0, 0.29, -0.01), Vector3(0.28, 0.04, 0.28), hc)
			vb.box(Vector3(0, 0.08, -0.13), Vector3(0.28, 0.42, 0.05), hc)
			for s in [-1.0, 1.0]:
				vb.box(Vector3(s * 0.14, 0.12, -0.04), Vector3(0.03, 0.34, 0.14), hc)
		"bun":
			vb.box(Vector3(0, 0.29, -0.01), Vector3(0.28, 0.04, 0.28), hc)
			vb.box(Vector3(0, 0.33, -0.1), Vector3(0.12, 0.1, 0.1), hc)
		"afro":
			vb.box(Vector3(0, 0.3, -0.02), Vector3(0.36, 0.16, 0.34), hc)
		"mohawk":
			vb.box(Vector3(0, 0.33, 0), Vector3(0.06, 0.1, 0.28), hc)
		"fringe":
			vb.box(Vector3(0, 0.29, -0.01), Vector3(0.28, 0.04, 0.28), hc)
			vb.box(Vector3(0, 0.25, 0.13), Vector3(0.26, 0.06, 0.03), hc)
		"braids":
			vb.box(Vector3(0, 0.29, -0.01), Vector3(0.28, 0.04, 0.28), hc)
			for i in 5:
				vb.box(Vector3(-0.1 + i * 0.05, 0.05, -0.14), Vector3(0.03, 0.35, 0.03), hc)
	var hat: String = HATS[int(appearance.get("hat", 0)) % HATS.size()]
	var hcol := _col("hat_col", CLOTH)
	match hat:
		"cap":
			vb.box(Vector3(0, 0.31, 0), Vector3(0.29, 0.08, 0.29), hcol)
			vb.box(Vector3(0, 0.285, 0.18), Vector3(0.24, 0.02, 0.12), hcol)
		"beanie":
			vb.box(Vector3(0, 0.3, 0), Vector3(0.29, 0.12, 0.29), hcol)
		"flatcap":
			vb.box(Vector3(0, 0.3, 0.02), Vector3(0.3, 0.05, 0.32), Color(0.4, 0.35, 0.28))
		"police_hat":
			vb.box(Vector3(0, 0.36, 0), Vector3(0.24, 0.22, 0.28), Color(0.05, 0.06, 0.1))
			vb.box(Vector3(0, 0.38, 0.145), Vector3(0.06, 0.07, 0.01), Color(0.85, 0.85, 0.9, 0.6))
		"hardhat":
			vb.box(Vector3(0, 0.31, 0), Vector3(0.32, 0.1, 0.32), Color(0.95, 0.85, 0.1))
		"bucket":
			vb.box(Vector3(0, 0.31, 0), Vector3(0.28, 0.1, 0.28), hcol)
			vb.box(Vector3(0, 0.27, 0), Vector3(0.36, 0.02, 0.36), hcol)
	var acc: String = ACCS[int(appearance.get("acc", 0)) % ACCS.size()]
	match acc:
		"glasses":
			vb.box(Vector3(0, 0.17, 0.137), Vector3(0.2, 0.05, 0.01), Color(0.1, 0.1, 0.1))
		"sunglasses":
			vb.box(Vector3(0, 0.17, 0.138), Vector3(0.22, 0.06, 0.012), Color(0.03, 0.03, 0.04))
		"earring":
			vb.box(Vector3(0.14, 0.1, 0.01), Vector3(0.02, 0.02, 0.02), Color(1.0, 0.85, 0.3, 0.55))

func _arm(vb: VoxelBuilder, style: String, col: Color, skin: Color, b: float, s: int, jewel: int) -> void:
	var w := 0.1 * b
	var sleeve_long := style in ["hoodie", "jacket", "suit", "tracksuit", "puffer", "police", "shirt", "prison", "nurse"]
	if style == "police":
		col = Color(0.08, 0.09, 0.12)
	vb.box(Vector3(0, -0.12, 0), Vector3(w + 0.02, 0.26, w + 0.02), col)
	if sleeve_long:
		vb.box(Vector3(0, -0.38, 0), Vector3(w, 0.28, w), col)
	else:
		vb.box(Vector3(0, -0.38, 0), Vector3(w - 0.01, 0.28, w - 0.01), skin)
	vb.box(Vector3(0, -0.57, 0.0), Vector3(w - 0.005, 0.1, w + 0.01), skin)  # hand
	if (jewel == 2 or jewel == 3) and s < 0:
		vb.box(Vector3(0, -0.5, 0), Vector3(w + 0.02, 0.03, w + 0.02), Color(0.9, 0.85, 0.7, 0.55))

func _leg(vb: VoxelBuilder, style: String, col: Color, shoe: String, shoe_col: Color, skin: Color, b: float) -> void:
	var w := 0.14 * b
	match style:
		"shorts":
			vb.box(Vector3(0, -0.2, 0), Vector3(w + 0.01, 0.36, w + 0.01), col)
			vb.box(Vector3(0, -0.6, 0), Vector3(w - 0.02, 0.48, w - 0.02), skin)
		"skirt":
			vb.box(Vector3(0, -0.18, 0), Vector3(w + 0.05, 0.34, w + 0.04), col)
			vb.box(Vector3(0, -0.58, 0), Vector3(w - 0.03, 0.52, w - 0.03), skin.darkened(0.1))
		_:
			vb.box(Vector3(0, -0.4, 0), Vector3(w, 0.8, w), col)
			if style == "trackies":
				vb.box(Vector3(w * 0.5, -0.4, 0), Vector3(0.012, 0.8, 0.04), Color(0.95, 0.95, 0.95))
			if style == "cargo":
				vb.box(Vector3(w * 0.5 + 0.01, -0.45, 0), Vector3(0.03, 0.12, 0.1), col.darkened(0.15))
	var sc := shoe_col
	if shoe == "smart":
		sc = Color(0.06, 0.05, 0.05)
	var sh := 0.1 if shoe != "boots" and shoe != "hightops" else 0.16
	vb.box(Vector3(0, -0.88 + sh * 0.5 - 0.02, 0.04), Vector3(w + 0.02, sh, 0.26), sc)
	if shoe == "trainers" or shoe == "hightops":
		vb.box(Vector3(0, -0.89, 0.04), Vector3(w + 0.03, 0.03, 0.27), Color(0.95, 0.95, 0.95))

func set_held(kind: String) -> void:
	if held == null:
		return
	if kind == "":
		held.mesh = null
		return
	held.mesh = _cached("held_" + kind, func(vb: VoxelBuilder):
		match kind:
			"pistol":
				vb.box(Vector3(0, -0.02, 0.08), Vector3(0.04, 0.06, 0.2), Color(0.1, 0.1, 0.1))
				vb.box(Vector3(0, -0.06, 0.02), Vector3(0.035, 0.1, 0.04), Color(0.15, 0.12, 0.1))
			"smg":
				vb.box(Vector3(0, -0.02, 0.14), Vector3(0.05, 0.08, 0.36), Color(0.12, 0.12, 0.12))
				vb.box(Vector3(0, -0.1, 0.12), Vector3(0.04, 0.14, 0.05), Color(0.1, 0.1, 0.1))
			"shotgun":
				vb.box(Vector3(0, -0.02, 0.25), Vector3(0.05, 0.07, 0.75), Color(0.2, 0.15, 0.1))
				vb.box(Vector3(0, 0.0, 0.4), Vector3(0.035, 0.04, 0.5), Color(0.15, 0.15, 0.15))
			"bat":
				vb.box(Vector3(0, -0.05, 0.38), Vector3(0.06, 0.06, 0.8), Color(0.65, 0.5, 0.3))
			"crowbar":
				vb.box(Vector3(0, -0.04, 0.3), Vector3(0.03, 0.03, 0.65), Color(0.6, 0.1, 0.1))
			"knife":
				vb.box(Vector3(0, -0.03, 0.12), Vector3(0.02, 0.04, 0.2), Color(0.8, 0.8, 0.85))
			"package":
				vb.box(Vector3(0, 0.0, 0.18), Vector3(0.25, 0.2, 0.3), Color(0.6, 0.45, 0.25))
			"phone":
				vb.box(Vector3(0, 0.0, 0.05), Vector3(0.06, 0.12, 0.01), Color(0.05, 0.05, 0.07))
			"laundry":
				vb.box(Vector3(0, 0.0, 0.2), Vector3(0.4, 0.3, 0.3), Color(0.9, 0.9, 0.95))
	)

# ---------------------------------------------------------------- animation
func animate(delta: float) -> void:
	if ragdolled or hips == null:
		return
	var a := anim
	var speed: float = a.speed
	var freq := 1.6 + speed * 1.15
	phase += delta * freq * (1.0 if a.ground else 0.3)
	var swing := clampf(speed / 6.5, 0.0, 1.0) * 0.9
	var s := sin(phase * TAU * 0.5)
	var target_hips_y := 0.92
	var lx := s * swing
	var rx := -s * swing
	var al := -s * swing * 0.8
	var ar := s * swing * 0.8
	var lean := clampf(speed / 7.0, 0.0, 1.0) * 0.18
	var torso_x := lean
	var head_x := -lean * 0.5
	var arm_r_z := 0.0
	var arm_l_z := 0.0
	if a.crouch:
		target_hips_y = 0.62
		lx = 0.9 + lx * 0.5
		rx = 0.9 + rx * 0.5
		torso_x = 0.35
	if not a.ground and not a.swim and not a.climb:
		lx = 0.5; rx = -0.3; al = -0.6; ar = -0.6
	if a.sit:
		target_hips_y = 0.5
		lx = 1.5; rx = 1.5; al = 0.9; ar = 0.9
		torso_x = -0.05
	if a.swim:
		target_hips_y = 0.3
		torso_x = 1.3
		lx = sin(phase * 4.0) * 0.4 - 0.2
		rx = -sin(phase * 4.0) * 0.4 - 0.2
		al = 2.8 + sin(phase * 3.0) * 0.6
		ar = 2.8 - sin(phase * 3.0) * 0.6
	if a.climb:
		lx = 0.6 + s * 0.4; rx = 0.6 - s * 0.4
		al = 2.6 - s * 0.4; ar = 2.6 + s * 0.4
		torso_x = 0.0
	if a.hands_up:
		al = PI - 0.15; ar = PI - 0.15
		arm_l_z = -0.25; arm_r_z = 0.25
	if a.dance:
		var t := phase * 2.0
		target_hips_y = 0.9 + sin(t * 2.0) * 0.05
		al = 2.2 + sin(t) * 0.8; ar = 2.2 - sin(t) * 0.8
		torso_x = sin(t * 0.5) * 0.15
		lx = sin(t) * 0.3; rx = -sin(t) * 0.3
	if a.carry:
		al = 1.2; ar = 1.2
	if a.aim:
		ar = PI * 0.5 + a.get("aim_pitch", 0.0)
		al = PI * 0.45 + a.get("aim_pitch", 0.0)
		arm_l_z = 0.45
		torso_x = 0.0
	if a.block:
		al = 2.2; ar = 2.2
		arm_l_z = 0.6; arm_r_z = -0.6
	var p: float = a.punch
	if p > 0.0:
		var k := sin(p * PI)
		ar = lerpf(ar, PI * 0.5, k)
		torso_x += k * 0.1
		hips.rotation.y = -k * 0.35
	else:
		hips.rotation.y = lerp_angle(hips.rotation.y, 0.0, delta * 10.0)
	if a.dodge > 0.0:
		torso_x = 1.2
		target_hips_y = 0.5
	var r := clampf(delta * 14.0, 0.0, 1.0)
	hips.position.y = lerpf(hips.position.y, target_hips_y + absf(s) * swing * 0.04, r)
	hips.rotation.x = lerpf(hips.rotation.x, torso_x, r)
	hips.rotation.z = lerpf(hips.rotation.z, a.lean, r)
	head.rotation.x = lerpf(head.rotation.x, head_x, r)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, -lx, r)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, -rx, r)
	leg_l.position.y = hips.position.y
	leg_r.position.y = hips.position.y
	arm_l.rotation.x = lerpf(arm_l.rotation.x, -al, r)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, -ar, r)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, arm_l_z, r)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, arm_r_z, r)
	umbrella.visible = WeatherManager.is_raining() and not a.aim and a.get("umbrella_ok", false) and not a.sit

# ---------------------------------------------------------------- ragdoll
func start_ragdoll(impulse: Vector3) -> void:
	if ragdolled or hips == null:
		return
	ragdolled = true
	var parts := [[torso, Vector3(0.42, 0.6, 0.24), Vector3(0, 0.3, 0)], [head.get_child(0), Vector3(0.26, 0.28, 0.26), Vector3(0, 0.14, 0)],
		[arm_l.get_child(0), Vector3(0.12, 0.62, 0.12), Vector3(0, -0.3, 0)], [arm_r.get_child(0), Vector3(0.12, 0.62, 0.12), Vector3(0, -0.3, 0)],
		[leg_l.get_child(0), Vector3(0.15, 0.9, 0.15), Vector3(0, -0.45, 0)], [leg_r.get_child(0), Vector3(0.15, 0.9, 0.15), Vector3(0, -0.45, 0)]]
	var bodies := []
	for pinfo in parts:
		var mi: MeshInstance3D = pinfo[0]
		var rb := RigidBody3D.new()
		rb.collision_layer = CityPhysics.L_DEBRIS
		rb.collision_mask = CityPhysics.L_WORLD | CityPhysics.L_VEHICLE | CityPhysics.L_DEBRIS
		rb.mass = 8.0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = pinfo[1] * scale.x
		cs.shape = sh
		cs.position = pinfo[2] * scale.x
		rb.add_child(cs)
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.material_override = mi.material_override
		copy.scale = scale
		rb.add_child(copy)
		var xf := mi.global_transform
		Game.spawn(rb)
		rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		rb.linear_velocity = impulse * Game.rng.randf_range(0.8, 1.1)
		rb.angular_velocity = Vector3(Game.rng.randf_range(-4, 4), Game.rng.randf_range(-4, 4), Game.rng.randf_range(-4, 4))
		bodies.append(rb)
	for i in range(1, bodies.size()):
		var j := PinJoint3D.new()
		Game.spawn(j)
		var anchor: Vector3 = bodies[i].global_position
		if i == 1:
			anchor = head.global_position
		elif i <= 3:
			anchor = (arm_l if i == 2 else arm_r).global_position
		else:
			anchor = (leg_l if i == 4 else leg_r).global_position
		j.global_position = anchor
		j.node_a = bodies[0].get_path()
		j.node_b = bodies[i].get_path()
		bodies.append(j)
	rag_bodies = bodies
	visible = false

func ragdoll_center() -> Vector3:
	if rag_bodies.size() > 0 and is_instance_valid(rag_bodies[0]):
		return rag_bodies[0].global_position
	return global_position

func end_ragdoll() -> void:
	for b in rag_bodies:
		if is_instance_valid(b):
			b.queue_free()
	rag_bodies.clear()
	ragdolled = false
	visible = true

func _exit_tree() -> void:
	for b in rag_bodies:
		if is_instance_valid(b):
			b.queue_free()
