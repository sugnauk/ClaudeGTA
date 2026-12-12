class_name BuildingGen
extends RefCounted
## Generates voxel building meshes in a local frame: X along the street, +Z is the
## front facade (facing the road), origin at the footprint centre on the ground.

const BRICK_STOCK := Color(0.66, 0.57, 0.42)
const BRICK_RED := Color(0.56, 0.27, 0.19)
const BRICK_BROWN := Color(0.42, 0.29, 0.22)
const BRICK_DARK := Color(0.33, 0.24, 0.2)
const STUCCO := Color(0.9, 0.88, 0.83)
const PORTLAND := Color(0.82, 0.79, 0.7)
const CONCRETE := Color(0.58, 0.57, 0.54)
const SLATE := Color(0.26, 0.28, 0.32)
const TILE_RED := Color(0.48, 0.24, 0.18)
const FRAME := Color(0.92, 0.92, 0.9)
const GLASS := Color(0.12, 0.15, 0.2, 0.8)
const GLASS_DARK := Color(0.1, 0.12, 0.16, 1.0)
const BLACK := Color(0.08, 0.08, 0.09)
const DOOR_COLS := [Color(0.1, 0.12, 0.3), Color(0.5, 0.08, 0.1), Color(0.08, 0.3, 0.15), Color(0.08, 0.08, 0.08), Color(0.85, 0.75, 0.2), Color(0.3, 0.55, 0.65), Color(0.95, 0.95, 0.95)]
const SHOP_COLS := [Color(0.1, 0.35, 0.2), Color(0.6, 0.1, 0.1), Color(0.1, 0.2, 0.5), Color(0.9, 0.5, 0.05), Color(0.15, 0.15, 0.15), Color(0.5, 0.1, 0.45), Color(0.0, 0.5, 0.55)]
const PANEL_COLS := [Color(0.75, 0.3, 0.2), Color(0.2, 0.45, 0.6), Color(0.85, 0.7, 0.25), Color(0.4, 0.55, 0.3), Color(0.9, 0.9, 0.88)]
const SHOP_NAMES := ["Locali", "Greggors", "Costalot", "Pret-a-Go", "Bootle's", "Dixy Wings", "Lucky Lad Bets", "Cash Kings", "Sainsfield's", "Kebabish", "Fone Doctor", "Wonderwash", "Oxfamily", "Mr Cod", "Halal Hub", "Vape Stop", "Nail Bar", "Superdrug-ish", "Turkish Barber", "Off Licence", "Jerk Shack", "Pie & Mash", "Polski Sklep", "Bagel Bake"]
const PUB_NAMES := ["The Crown & Anchor", "The Red Lion", "The King's Head", "The Rose & Crown", "The Prince Albert", "The White Hart", "The Old Bell", "The Black Dog", "The Lord Nelson", "The George"]

var rng := RandomNumberGenerator.new()
var labels: Array = []   # [{text, pos (local), yaw_off, size, color}]

func _brick() -> Color:
	var r := rng.randf()
	if r < 0.4: return BRICK_STOCK
	if r < 0.7: return BRICK_RED
	if r < 0.9: return BRICK_BROWN
	return BRICK_DARK

func build(b: Dictionary, lod: bool = false) -> VoxelBuilder:
	rng.seed = b.seed
	labels = []
	var vb := VoxelBuilder.new(b.seed)
	var W: float = b.w
	var D: float = b.d
	var H: float = b.h
	if lod:
		vb.jitter = 0.0
		_lod(vb, b, W, D, H)
		return vb
	match b.style:
		"terrace": _terrace(vb, W, D, b.floors, b.fh, false)
		"terrace_shop": _terrace(vb, W, D, b.floors, b.fh, true)
		"victorian_shop": _victorian_shop(vb, W, D, b.floors, b.fh)
		"council_block": _council_block(vb, W, D, b.floors, b.fh)
		"council_tower": _council_tower(vb, W, D, b.floors, b.fh)
		"townhouse": _townhouse(vb, W, D, b.floors, b.fh)
		"mansion": _mansion(vb, W, D, b.floors, b.fh)
		"office": _office(vb, W, D, b.floors, b.fh, false)
		"office_tall", "office_site": _office(vb, W, D, b.floors, b.fh, true)
		"pub": _pub(vb, W, D, b.floors, b.fh)
		"warehouse", "warehouse_site": _warehouse(vb, W, D, b.floors, b.fh)
		"industrial": _industrial(vb, W, D, b.fh)
		"glass_tower", "tower_lobby": _glass_tower(vb, W, D, b.floors, b.fh)
		"skyscraper": _skyscraper(vb, W, D, b.floors, b.fh)
		"apartment": _apartment(vb, W, D, b.floors, b.fh)
		"modern_flats": _modern_flats(vb, W, D, b.floors, b.fh)
		"church": _church(vb, W, D)
		_: _office(vb, W, D, b.floors, b.fh, false)
	return vb

func _lod(vb: VoxelBuilder, b: Dictionary, W: float, D: float, H: float) -> void:
	var c := CONCRETE
	match b.style:
		"terrace", "terrace_shop", "council_block", "pub", "victorian_shop": c = BRICK_STOCK.lerp(BRICK_RED, 0.5)
		"townhouse", "mansion": c = STUCCO
		"office", "office_tall", "church": c = PORTLAND
		"glass_tower", "skyscraper", "tower_lobby": c = Color(0.3, 0.4, 0.48)
		"warehouse", "industrial": c = BRICK_BROWN
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W - 0.3, H, D - 0.3), c, VoxelBuilder.F_NO_BOTTOM)
	if b.style in ["glass_tower", "skyscraper", "tower_lobby", "office_tall", "council_tower", "apartment"]:
		# lit window bands visible from distance at night
		var f: int = b.floors
		for i in range(1, f, 3):
			vb.box(Vector3(0, i * b.fh + 1.4, 0), Vector3(W - 0.1, 1.0, D - 0.1), Color(0.15, 0.2, 0.25, 0.8), VoxelBuilder.F_XP | VoxelBuilder.F_XN | VoxelBuilder.F_ZP | VoxelBuilder.F_ZN)
	if b.style in ["terrace", "terrace_shop"]:
		vb.stepped_roof(Vector3(0, H, 0), W - 0.3, D - 0.3, 2.5, SLATE, true, 0.5)

# ---------------------------------------------------------------- helpers
## Window on the front (+Z) or back (-Z) face. face_z = z of the wall plane.
func _win(vb: VoxelBuilder, x: float, y: float, face_z: float, w: float, h: float, dirz: float, frame: Color = FRAME, lit_ok: bool = true) -> void:
	var glass := GLASS if lit_ok else GLASS_DARK
	vb.box(Vector3(x, y + h * 0.5, face_z + dirz * 0.03), Vector3(w, h, 0.12), glass, VoxelBuilder.F_ZP if dirz > 0 else VoxelBuilder.F_ZN)
	vb.box(Vector3(x, y - 0.06, face_z + dirz * 0.1), Vector3(w + 0.3, 0.12, 0.25), frame)  # sill
	vb.box(Vector3(x, y + h + 0.08, face_z + dirz * 0.06), Vector3(w + 0.2, 0.16, 0.14), frame)  # lintel
	vb.box(Vector3(x, y + h * 0.5, face_z + dirz * 0.07), Vector3(0.08, h, 0.08), frame, VoxelBuilder.F_ZP | VoxelBuilder.F_ZN)  # mullion

func _side_win(vb: VoxelBuilder, z: float, y: float, face_x: float, w: float, h: float, dirx: float) -> void:
	vb.box(Vector3(face_x + dirx * 0.03, y + h * 0.5, z), Vector3(0.12, h, w), GLASS, VoxelBuilder.F_XP if dirx > 0 else VoxelBuilder.F_XN)

func _window_rows(vb: VoxelBuilder, W: float, D: float, f0: int, f1: int, fh: float, ww: float, wh: float, spacing: float, frame: Color, back: bool = true) -> void:
	var n := maxi(1, int((W - 0.6) / spacing))
	var start := -((n - 1) * spacing) * 0.5
	for fl in range(f0, f1):
		var y := fl * fh + (fh - wh) * 0.55
		for i in n:
			var x := start + i * spacing
			_win(vb, x, y, D * 0.5, ww, wh, 1.0, frame)
			if back:
				_win(vb, x, y, -D * 0.5, ww, wh, -1.0, frame)

func _door(vb: VoxelBuilder, x: float, D: float, col: Color, w: float = 1.0, h: float = 2.2) -> void:
	vb.box(Vector3(x, h * 0.5 + 0.15, D * 0.5 + 0.03), Vector3(w, h, 0.1), col)
	vb.box(Vector3(x, h + 0.35, D * 0.5 + 0.04), Vector3(w, 0.35, 0.08), Color(0.2, 0.25, 0.3, 0.8))  # fanlight
	vb.box(Vector3(x, 0.08, D * 0.5 + 0.35), Vector3(w + 0.4, 0.16, 0.7), Color(0.75, 0.74, 0.7))   # step

func _chimney(vb: VoxelBuilder, x: float, z: float, y: float, brick: Color) -> void:
	vb.box(Vector3(x, y + 0.9, z), Vector3(0.9, 1.8, 0.7), brick)
	vb.box(Vector3(x, y + 1.85, z), Vector3(1.0, 0.12, 0.8), brick.darkened(0.2))
	for k in [-0.22, 0.22]:
		vb.box(Vector3(x + k, y + 2.1, z), Vector3(0.18, 0.4, 0.18), TILE_RED)

func _parapet(vb: VoxelBuilder, W: float, D: float, y: float, col: Color, h: float = 0.6) -> void:
	vb.box(Vector3(0, y + h * 0.5, D * 0.5 - 0.15), Vector3(W, h, 0.3), col)
	vb.box(Vector3(0, y + h * 0.5, -D * 0.5 + 0.15), Vector3(W, h, 0.3), col)
	vb.box(Vector3(W * 0.5 - 0.15, y + h * 0.5, 0), Vector3(0.3, h, D), col)
	vb.box(Vector3(-W * 0.5 + 0.15, y + h * 0.5, 0), Vector3(0.3, h, D), col)

func _rooftop_kit(vb: VoxelBuilder, W: float, D: float, y: float) -> void:
	# air-con units, water tanks, lift housing
	for i in rng.randi_range(1, 3):
		var s := Vector3(rng.randf_range(1.2, 3.0), rng.randf_range(0.8, 2.0), rng.randf_range(1.2, 3.0))
		var p := Vector3(rng.randf_range(-W * 0.3, W * 0.3), y + s.y * 0.5, rng.randf_range(-D * 0.3, D * 0.3))
		vb.box(p, s, Color(0.55, 0.56, 0.58) if rng.randf() < 0.6 else Color(0.35, 0.36, 0.38))

func _shopfront(vb: VoxelBuilder, W: float, D: float, fh: float, name: String = "") -> void:
	var col: Color = SHOP_COLS[rng.randi() % SHOP_COLS.size()]
	# pilasters
	vb.box(Vector3(-W * 0.5 + 0.25, fh * 0.5, D * 0.5 + 0.1), Vector3(0.5, fh, 0.3), col.darkened(0.3))
	vb.box(Vector3(W * 0.5 - 0.25, fh * 0.5, D * 0.5 + 0.1), Vector3(0.5, fh, 0.3), col.darkened(0.3))
	# big glass
	vb.box(Vector3(-0.6, 1.5, D * 0.5 + 0.04), Vector3(W - 2.6, 2.0, 0.1), Color(0.2, 0.25, 0.28, 0.65), VoxelBuilder.F_ZP)
	vb.box(Vector3(-0.6, 0.3, D * 0.5 + 0.08), Vector3(W - 2.6, 0.6, 0.18), col)  # stallriser
	# door
	vb.box(Vector3(W * 0.5 - 1.1, 1.2, D * 0.5 + 0.04), Vector3(1.0, 2.3, 0.1), Color(0.18, 0.22, 0.25, 0.65))
	# fascia sign: some are neon-lit (always emissive)
	var neon := rng.randf() < 0.45
	var fc := col
	if neon:
		fc = Color(col.r * 0.6 + 0.4, col.g * 0.6 + 0.2, col.b * 0.6 + 0.3, 0.4)
	vb.box(Vector3(0, fh - 0.45, D * 0.5 + 0.2), Vector3(W, 0.8, 0.35), fc)
	vb.box(Vector3(0, fh - 0.02, D * 0.5 + 0.25), Vector3(W + 0.1, 0.12, 0.45), col.darkened(0.4))
	if rng.randf() < 0.4:
		# striped awning
		var n := int(W / 0.5)
		for i in n:
			var c2 := col if i % 2 == 0 else Color(0.92, 0.9, 0.85)
			vb.box_t(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(-W * 0.5 + 0.25 + i * 0.5, fh - 1.1, D * 0.5 + 0.9)), Vector3(0.5, 0.06, 1.5), c2)
	if name == "":
		name = SHOP_NAMES[rng.randi() % SHOP_NAMES.size()]
	labels.append({"text": name, "pos": Vector3(0, fh - 0.45, D * 0.5 + 0.39), "size": 0.55, "color": Color(1, 1, 0.95)})

# ---------------------------------------------------------------- styles
func _terrace(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float, shop: bool) -> void:
	var brick := _brick()
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), brick, VoxelBuilder.F_NO_BOTTOM)
	# stone string course between floors
	for f in range(1, floors):
		vb.box(Vector3(0, f * fh, D * 0.5 + 0.05), Vector3(W, 0.15, 0.12), FRAME.darkened(0.1))
	var door_x := -W * 0.5 + 1.0
	var fstart := 0
	if shop:
		_shopfront(vb, W, D, fh)
		fstart = 1
	else:
		_door(vb, door_x, D, DOOR_COLS[rng.randi() % DOOR_COLS.size()])
		if rng.randf() < 0.6 and W > 4.5:
			# canted bay window
			var bx := 0.8
			vb.box(Vector3(bx, fh * 0.5, D * 0.5 + 0.45), Vector3(2.6, fh - 0.3, 0.9), FRAME.darkened(0.05))
			vb.box(Vector3(bx, fh * 0.5 + 0.2, D * 0.5 + 0.92), Vector3(2.0, 1.5, 0.08), GLASS, VoxelBuilder.F_ZP)
			vb.box(Vector3(bx, fh - 0.1, D * 0.5 + 0.5), Vector3(2.8, 0.2, 1.1), SLATE)
		else:
			_win(vb, 1.0, 0.9, D * 0.5, 1.4, 1.5, 1.0)
		# low front wall + gate pier
		vb.box(Vector3(0.6, 0.35, D * 0.5 + 1.6), Vector3(W - 1.6, 0.7, 0.25), brick.darkened(0.1))
		fstart = 1
		_win(vb, 1.0, 0.9, -D * 0.5, 1.2, 1.4, -1.0)
	for f in range(fstart, floors):
		var y := f * fh + 0.8
		_win(vb, door_x + 0.1, y, D * 0.5, 0.9, 1.5, 1.0)
		_win(vb, 1.0, y, D * 0.5, 1.4, 1.5, 1.0)
		_win(vb, 0.0, y, -D * 0.5, 1.2, 1.4, -1.0)
	# roof
	if rng.randf() < 0.8:
		vb.stepped_roof(Vector3(0, H, 0), W + 0.1, D + 0.3, 2.6, SLATE if rng.randf() < 0.8 else TILE_RED, true, 0.25)
		_chimney(vb, W * 0.5 - 0.45, 0, H + 1.2, brick)
	else:
		_parapet(vb, W, D, H, brick)
	# rear extension
	if rng.randf() < 0.5:
		vb.box(Vector3(-W * 0.25, fh * 0.5, -D * 0.5 - 1.5), Vector3(W * 0.5, fh, 3.0), brick.darkened(0.08), VoxelBuilder.F_NO_BOTTOM)

func _victorian_shop(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var brick := _brick() if rng.randf() < 0.6 else PORTLAND
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), brick, VoxelBuilder.F_NO_BOTTOM)
	_shopfront(vb, W, D, fh)
	_window_rows(vb, W, D, 1, floors, fh, 1.1, 1.8, 2.4, PORTLAND.lightened(0.1))
	vb.box(Vector3(0, H - 0.3, D * 0.5 + 0.2), Vector3(W + 0.2, 0.5, 0.5), PORTLAND)  # cornice
	if rng.randf() < 0.5:
		# mansard with dormers
		vb.box(Vector3(0, H + 1.2, -0.3), Vector3(W - 0.4, 2.4, D - 1.5), SLATE, VoxelBuilder.F_NO_BOTTOM)
		var n := maxi(1, int(W / 3.0))
		for i in n:
			var x := -W * 0.5 + (i + 0.5) * W / n
			vb.box(Vector3(x, H + 1.2, D * 0.5 - 1.0), Vector3(1.3, 1.6, 1.0), SLATE.lightened(0.1))
			_win(vb, x, H + 0.6, D * 0.5 - 0.5, 0.8, 1.0, 1.0)
	else:
		_parapet(vb, W, D, H, brick)
		_chimney(vb, -W * 0.5 + 0.6, -D * 0.25, H, brick)

func _council_block(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var main := CONCRETE if rng.randf() < 0.5 else BRICK_BROWN
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, -0.8), Vector3(W, H, D - 1.6), main, VoxelBuilder.F_NO_BOTTOM)
	# deck access galleries on front
	for f in range(1, floors):
		var y := f * fh
		vb.box(Vector3(0, y - 0.1, D * 0.5 - 0.8), Vector3(W, 0.25, 1.6), CONCRETE.lightened(0.1))
		vb.box(Vector3(0, y + 0.55, D * 0.5 - 0.05), Vector3(W, 0.9, 0.12), CONCRETE.darkened(0.1) if rng.randf() < 0.7 else Color(0.2, 0.3, 0.45))
	# flats: door + window per bay
	var bay := 4.2
	var n := int(W / bay)
	for f in floors:
		for i in n:
			var x := -W * 0.5 + (i + 0.5) * W / n
			var dc: Color = DOOR_COLS[(i + f * 3) % DOOR_COLS.size()]
			vb.box(Vector3(x - 1.0, f * fh + 1.1, D * 0.5 - 1.58), Vector3(0.9, 2.1, 0.1), dc)
			_win(vb, x + 0.7, f * fh + 1.0, D * 0.5 - 1.6, 1.4, 1.2, 1.0, Color(0.85, 0.85, 0.85))
			_win(vb, x, f * fh + 0.9, -D * 0.5, 2.0, 1.4, -1.0, Color(0.85, 0.85, 0.85))
	# stair core
	vb.box(Vector3(W * 0.5 + 1.4, (H + 2) * 0.5, -0.5), Vector3(2.8, H + 2, 4.0), main.darkened(0.15), VoxelBuilder.F_NO_BOTTOM)
	for f in floors:
		vb.box(Vector3(W * 0.5 + 1.4, f * fh + 1.5, 1.52), Vector3(0.6, 1.4, 0.05), GLASS)
	vb.box(Vector3(0, H + 0.4, -0.8), Vector3(W, 0.8, D - 1.6), main.darkened(0.1))
	_rooftop_kit(vb, W, D - 2, H + 0.8)

func _council_tower(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var main := CONCRETE.lightened(rng.randf_range(-0.1, 0.1))
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), main, VoxelBuilder.F_NO_BOTTOM)
	var panel: Color = PANEL_COLS[rng.randi() % PANEL_COLS.size()]
	for f in range(1, floors):
		var y := f * fh
		for side in [1.0, -1.0]:
			for i in 3:
				var x := -W * 0.5 + (i + 0.5) * W / 3.0
				_win(vb, x, y + 0.8, side * D * 0.5, 2.2, 1.4, side, Color(0.8, 0.8, 0.8))
				if i == 1:
					vb.box(Vector3(x, y + 0.45, side * (D * 0.5 + 0.6)), Vector3(3.0, 0.9, 1.2), panel)
			for i in 3:
				_side_win(vb, -D * 0.5 + (i + 0.5) * D / 3.0, y + 0.8, side * W * 0.5, 1.6, 1.4, side)
	# entrance canopy
	vb.box(Vector3(0, 2.6, D * 0.5 + 1.2), Vector3(4, 0.3, 2.4), CONCRETE.darkened(0.2))
	vb.box(Vector3(0, 1.2, D * 0.5 + 0.03), Vector3(2.0, 2.4, 0.1), Color(0.2, 0.25, 0.3, 0.7))
	vb.box(Vector3(0, H + 1.5, 0), Vector3(W * 0.4, 3.0, D * 0.4), main.darkened(0.15))
	_rooftop_kit(vb, W, D, H)

func _townhouse(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var H := floors * fh
	var main := STUCCO if rng.randf() < 0.75 else Color(0.85, 0.82, 0.7)
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), main, VoxelBuilder.F_NO_BOTTOM)
	# rusticated ground floor lines
	for k in 4:
		vb.box(Vector3(0, 0.6 + k * 0.7, D * 0.5 + 0.03), Vector3(W, 0.06, 0.06), main.darkened(0.15))
	# portico with columns
	var dx := -W * 0.5 + 1.6
	vb.box(Vector3(dx, fh - 0.1, D * 0.5 + 1.2), Vector3(2.4, 0.3, 2.4), main)
	for cx in [dx - 1.0, dx + 1.0]:
		vb.box(Vector3(cx, (fh - 0.25) * 0.5, D * 0.5 + 2.2), Vector3(0.35, fh - 0.25, 0.35), main.lightened(0.05))
	_door(vb, dx, D, BLACK if rng.randf() < 0.6 else DOOR_COLS[rng.randi() % DOOR_COLS.size()], 1.1, 2.5)
	# railings
	var rz := D * 0.5 + 3.0
	vb.box(Vector3(0.5, 0.05, rz), Vector3(W - 2.6, 0.1, 0.08), BLACK)
	vb.box(Vector3(0.5, 1.0, rz), Vector3(W - 2.6, 0.06, 0.06), BLACK)
	var rx := dx + 1.4
	while rx < W * 0.5 - 0.1:
		vb.box(Vector3(rx, 0.55, rz), Vector3(0.05, 1.1, 0.05), BLACK)
		rx += 0.25
	# windows tall on piano nobile, balcony
	for f in range(0, floors):
		var wh := 2.2 if f == 1 else 1.6
		for i in 2:
			var x := -W * 0.5 + 3.3 + i * (W - 4.0) * 0.6 if f == 0 else -W * 0.5 + 1.6 + i * (W - 3.2)
			if f == 0 and i == 0:
				continue
			_win(vb, x, f * fh + 0.6, D * 0.5, 1.1, wh, 1.0, main.lightened(0.05))
			_win(vb, x, f * fh + 0.6, -D * 0.5, 1.1, wh, -1.0, main.lightened(0.05))
		if f == 1:
			vb.box(Vector3(0, f * fh + 0.05, D * 0.5 + 0.5), Vector3(W, 0.12, 1.0), main)
			vb.box(Vector3(0, f * fh + 0.6, D * 0.5 + 0.98), Vector3(W, 0.06, 0.06), BLACK)
	vb.box(Vector3(0, H - 0.25, D * 0.5 + 0.2), Vector3(W + 0.1, 0.5, 0.45), main.lightened(0.05))
	vb.box(Vector3(0, H + 1.0, -0.4), Vector3(W - 0.2, 2.0, D - 1.6), SLATE, VoxelBuilder.F_NO_BOTTOM)
	_win(vb, 0, H + 0.4, D * 0.5 - 1.2, 0.9, 1.0, 1.0)
	_chimney(vb, W * 0.5 - 0.5, -1.0, H + 2.0, main.darkened(0.1))

func _mansion(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var H := floors * fh
	var main := BRICK_RED if rng.randf() < 0.5 else STUCCO
	var w2 := W - 4.0
	var d2 := D - 4.0
	vb.box(Vector3(0, H * 0.5, 0), Vector3(w2, H, d2), main, VoxelBuilder.F_NO_BOTTOM)
	vb.box(Vector3(0, H * 0.5, d2 * 0.5 + 0.8), Vector3(5, H, 1.6), main.lightened(0.05), VoxelBuilder.F_NO_BOTTOM)
	_door(vb, 0, d2 + 1.6, Color(0.15, 0.1, 0.05), 1.6, 2.8)
	for f in floors:
		for i in 4:
			var x := -w2 * 0.5 + 1.3 + i * (w2 - 2.6) / 3.0
			if absf(x) < 3.0: continue
			_win(vb, x, f * fh + 0.7, d2 * 0.5, 1.2, 1.8, 1.0)
			_win(vb, x, f * fh + 0.7, -d2 * 0.5, 1.2, 1.8, -1.0)
	vb.stepped_roof(Vector3(0, H, 0), w2 + 0.6, d2 + 0.6, 3.5, SLATE, true, 0.35)
	_chimney(vb, -w2 * 0.5 + 1, 0, H + 1.5, main.darkened(0.2))
	_chimney(vb, w2 * 0.5 - 1, 0, H + 1.5, main.darkened(0.2))
	# garden walls & gate piers
	for s in [-1.0, 1.0]:
		vb.box(Vector3(s * (W * 0.5 - 0.2), 0.9, 0), Vector3(0.4, 1.8, D), BRICK_RED.darkened(0.2))
		vb.box(Vector3(s * (W * 0.25 + 1.2), 0.9, D * 0.5 - 0.2), Vector3(W * 0.5 - 2.4, 1.8, 0.4), BRICK_RED.darkened(0.2))
		vb.box(Vector3(s * 2.2, 1.3, D * 0.5 - 0.2), Vector3(0.7, 2.6, 0.7), PORTLAND)
	vb.box(Vector3(0, 0.03, D * 0.5 - 1.8), Vector3(3.6, 0.06, 3.2), Color(0.7, 0.66, 0.58))

func _office(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float, tall: bool) -> void:
	var main := PORTLAND if rng.randf() < 0.6 else (CONCRETE if rng.randf() < 0.5 else BRICK_RED)
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), main, VoxelBuilder.F_NO_BOTTOM)
	vb.box(Vector3(0, fh * 0.5, D * 0.5 + 0.05), Vector3(W, fh, 0.15), main.darkened(0.25))
	vb.box(Vector3(0, 1.4, D * 0.5 + 0.14), Vector3(W * 0.6, 2.6, 0.06), Color(0.2, 0.24, 0.28, 0.65), VoxelBuilder.F_ZP)
	var spacing := 1.8 if tall else 2.2
	_window_rows(vb, W, D, 1, floors, fh, 1.2, fh * 0.6, spacing, main.lightened(0.08))
	# side windows
	var ns := maxi(1, int(D / spacing) - 1)
	for f in range(1, floors):
		for i in ns:
			var z := -D * 0.5 + (i + 1) * D / (ns + 1)
			_side_win(vb, z, f * fh + fh * 0.2, W * 0.5, 1.1, fh * 0.6, 1.0)
			_side_win(vb, z, f * fh + fh * 0.2, -W * 0.5, 1.1, fh * 0.6, -1.0)
	vb.box(Vector3(0, H - 0.2, 0), Vector3(W + 0.4, 0.4, D + 0.4), main.lightened(0.05))
	_parapet(vb, W, D, H, main)
	_rooftop_kit(vb, W, D, H)
	if rng.randf() < 0.3:
		vb.box(Vector3(0, H + 0.6, 0), Vector3(0.15, 6.0, 0.15), Color(0.7, 0.7, 0.7))

func _pub(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float, name: String = "") -> void:
	var brick := _brick()
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), brick, VoxelBuilder.F_NO_BOTTOM)
	var paint: Color = [Color(0.08, 0.22, 0.14), Color(0.35, 0.05, 0.08), Color(0.06, 0.08, 0.2), Color(0.1, 0.1, 0.1)][rng.randi() % 4]
	vb.box(Vector3(0, fh * 0.5, D * 0.5 + 0.12), Vector3(W + 0.1, fh, 0.25), paint)
	for i in 3:
		var x := -W * 0.5 + (i + 0.5) * W / 3.0
		if i == 1:
			vb.box(Vector3(x, 1.2, D * 0.5 + 0.26), Vector3(1.2, 2.3, 0.06), Color(0.3, 0.2, 0.1))
		else:
			vb.box(Vector3(x, 1.6, D * 0.5 + 0.26), Vector3(W / 3.0 - 1.0, 1.8, 0.06), Color(0.55, 0.42, 0.2, 0.7))
	vb.box(Vector3(0, fh - 0.4, D * 0.5 + 0.35), Vector3(W + 0.2, 0.7, 0.3), Color(0.75, 0.6, 0.2, 0.5))  # gold fascia
	_window_rows(vb, W, D, 1, floors, fh, 1.0, 1.6, 2.6, FRAME)
	# hanging sign
	vb.box(Vector3(W * 0.5 - 0.6, fh + 0.9, D * 0.5 + 0.6), Vector3(0.1, 0.1, 1.2), BLACK)
	vb.box(Vector3(W * 0.5 - 0.6, fh + 0.3, D * 0.5 + 1.0), Vector3(0.1, 1.0, 0.8), Color(0.6, 0.15, 0.1))
	vb.stepped_roof(Vector3(0, H, 0), W + 0.2, D + 0.2, 2.2, SLATE, true, 0.3)
	_chimney(vb, -W * 0.5 + 0.6, 0, H + 1.0, brick)
	if name == "":
		name = PUB_NAMES[rng.randi() % PUB_NAMES.size()]
	labels.append({"text": name, "pos": Vector3(0, fh - 0.4, D * 0.5 + 0.52), "size": 0.5, "color": Color(1, 0.9, 0.5)})

func _warehouse(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var brick := BRICK_BROWN if rng.randf() < 0.6 else BRICK_STOCK
	var H := floors * fh
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), brick, VoxelBuilder.F_NO_BOTTOM)
	var n := maxi(2, int(W / 4.0))
	for i in n:
		var x := -W * 0.5 + (i + 0.5) * W / n
		for f in floors:
			# arched-head windows (stepped)
			_win(vb, x, f * fh + 1.0, D * 0.5, 1.6, 2.0, 1.0, brick.darkened(0.25), f > 0)
			vb.box(Vector3(x, f * fh + 3.15, D * 0.5 + 0.04), Vector3(1.0, 0.25, 0.1), GLASS_DARK)
		vb.box(Vector3(x + W / n * 0.5, H * 0.5, D * 0.5 + 0.12), Vector3(0.5, H, 0.25), brick.darkened(0.1))  # pilaster
	# loading door
	vb.box(Vector3(0, 2.0, D * 0.5 + 0.05), Vector3(4.0, 4.0, 0.1), Color(0.3, 0.32, 0.3))
	for k in 8:
		vb.box(Vector3(0, 0.25 + k * 0.5, D * 0.5 + 0.11), Vector3(4.0, 0.05, 0.04), Color(0.22, 0.24, 0.22))
	# sawtooth roof
	var teeth := maxi(2, int(D / 5.0))
	for i in teeth:
		var z := -D * 0.5 + (i + 0.5) * D / teeth
		vb.box_t(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, H + 1.0, z)), Vector3(W, 0.2, D / teeth * 1.1), SLATE.lightened(0.05))
		vb.box(Vector3(0, H + 1.0, z + D / teeth * 0.5 - 0.1), Vector3(W, 2.0, 0.15), GLASS_DARK)
	_parapet(vb, W, D, H, brick, 0.8)
	if rng.randf() < 0.5:
		var x2 := rng.randf_range(-W * 0.3, W * 0.3)
		vb.box(Vector3(x2, H + 4.0, -D * 0.3), Vector3(1.4, 8.0, 1.4), brick.darkened(0.2))  # chimney stack

func _industrial(vb: VoxelBuilder, W: float, D: float, fh: float) -> void:
	var col: Color = [Color(0.55, 0.6, 0.62), Color(0.35, 0.45, 0.55), Color(0.6, 0.55, 0.45), Color(0.3, 0.38, 0.3)][rng.randi() % 4]
	vb.box(Vector3(0, fh * 0.5, 0), Vector3(W, fh, D), col, VoxelBuilder.F_NO_BOTTOM)
	# corrugation ribs
	var x := -W * 0.5
	while x < W * 0.5:
		vb.box(Vector3(x, fh * 0.5, D * 0.5 + 0.04), Vector3(0.12, fh, 0.08), col.darkened(0.12), VoxelBuilder.F_ZP | VoxelBuilder.F_XP | VoxelBuilder.F_XN)
		x += 0.75
	for i in 2:
		var dx := -W * 0.25 + i * W * 0.5
		vb.box(Vector3(dx, 2.5, D * 0.5 + 0.1), Vector3(5.0, 5.0, 0.1), Color(0.7, 0.7, 0.68))
	vb.stepped_roof(Vector3(0, fh, 0), W + 0.4, D + 0.4, 2.0, col.darkened(0.2), true, 0.5)
	vb.box(Vector3(0, fh - 0.6, D * 0.5 + 0.3), Vector3(W * 0.5, 1.0, 0.2), Color(0.9, 0.9, 0.9))
	labels.append({"text": ["Thames Freight", "Royal Docks Ltd", "Barking Haulage", "Silvertown Steel", "E16 Logistics", "PortCo"][rng.randi() % 6], "pos": Vector3(0, fh - 0.6, D * 0.5 + 0.42), "size": 0.8, "color": Color(0.1, 0.1, 0.15)})

func _glass_tower(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var H := floors * fh
	var tint: Color = [Color(0.25, 0.4, 0.5), Color(0.3, 0.35, 0.4), Color(0.2, 0.32, 0.36), Color(0.35, 0.42, 0.48)][rng.randi() % 4]
	var frame := Color(0.75, 0.77, 0.8)
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W - 0.3, H, D - 0.3), Color(tint.r, tint.g, tint.b, 0.8), VoxelBuilder.F_NO_BOTTOM)
	for f in floors:
		vb.box(Vector3(0, f * fh, 0), Vector3(W, 0.35, D), frame, VoxelBuilder.F_XP | VoxelBuilder.F_XN | VoxelBuilder.F_ZP | VoxelBuilder.F_ZN)
	var n := int(W / 3.0)
	for i in n + 1:
		var x := -W * 0.5 + i * W / n
		vb.box(Vector3(x, H * 0.5, D * 0.5), Vector3(0.2, H, 0.2), frame)
		vb.box(Vector3(x, H * 0.5, -D * 0.5), Vector3(0.2, H, 0.2), frame)
	vb.box(Vector3(0, 2.0, D * 0.5 + 2.0), Vector3(W * 0.6, 0.3, 4.0), frame)
	vb.box(Vector3(0, H + 2.0, 0), Vector3(W * 0.6, 4.0, D * 0.6), frame.darkened(0.3))
	if rng.randf() < 0.5:
		vb.box(Vector3(0, H + 8.0, 0), Vector3(0.3, 8.0, 0.3), Color(0.8, 0.1, 0.1, 0.3))

func _skyscraper(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var tint := Color(0.3, 0.38, 0.45, 0.8)
	var frame := Color(0.7, 0.72, 0.75)
	var tiers := 3
	var y := 0.0
	var w := W; var d := D
	for t in tiers:
		var tf := floors / tiers
		var th := tf * fh
		vb.box(Vector3(0, y + th * 0.5, 0), Vector3(w - 0.3, th, d - 0.3), tint, VoxelBuilder.F_NO_BOTTOM)
		for f in tf:
			vb.box(Vector3(0, y + f * fh, 0), Vector3(w, 0.3, d), frame, VoxelBuilder.F_XP | VoxelBuilder.F_XN | VoxelBuilder.F_ZP | VoxelBuilder.F_ZN)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				vb.box(Vector3(cx * w * 0.5, y + th * 0.5, cz * d * 0.5), Vector3(0.6, th, 0.6), frame)
		y += th
		w *= 0.78; d *= 0.78
	vb.box(Vector3(0, y + 3, 0), Vector3(w, 6, d), frame)
	vb.box(Vector3(0, y + 14, 0), Vector3(0.4, 16, 0.4), Color(0.8, 0.1, 0.1, 0.3))

func _apartment(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var H := floors * fh
	var main := Color(0.88, 0.87, 0.84)
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), main, VoxelBuilder.F_NO_BOTTOM)
	for f in range(1, floors):
		for side in [1.0, -1.0]:
			vb.box(Vector3(0, f * fh + 1.25, side * (D * 0.5 + 0.02)), Vector3(W - 1.0, 2.0, 0.1), Color(0.18, 0.25, 0.3, 0.8), VoxelBuilder.F_ZP if side > 0 else VoxelBuilder.F_ZN)
			vb.box(Vector3(0, f * fh + 0.05, side * (D * 0.5 + 0.9)), Vector3(W - 0.5, 0.2, 1.8), main.darkened(0.08))
			vb.box(Vector3(0, f * fh + 0.6, side * (D * 0.5 + 1.78)), Vector3(W - 0.5, 0.9, 0.06), Color(0.5, 0.6, 0.65, 0.95))
	vb.box(Vector3(0, 1.5, D * 0.5 + 0.03), Vector3(W * 0.5, 3.0, 0.1), Color(0.18, 0.22, 0.26, 0.6))
	_rooftop_kit(vb, W, D, H)

func _modern_flats(vb: VoxelBuilder, W: float, D: float, floors: int, fh: float) -> void:
	var H := floors * fh
	var main := BRICK_STOCK if rng.randf() < 0.5 else Color(0.3, 0.3, 0.32)
	vb.box(Vector3(0, H * 0.5, 0), Vector3(W, H, D), main, VoxelBuilder.F_NO_BOTTOM)
	var panel: Color = PANEL_COLS[rng.randi() % PANEL_COLS.size()]
	var n := maxi(2, int(W / 3.5))
	for f in range(0, floors):
		for i in n:
			var x := -W * 0.5 + (i + 0.5) * W / n
			_win(vb, x, f * fh + 0.6, D * 0.5, 1.6, 1.9, 1.0, Color(0.25, 0.25, 0.27))
			_win(vb, x, f * fh + 0.6, -D * 0.5, 1.6, 1.9, -1.0, Color(0.25, 0.25, 0.27))
			if (i + f) % 3 == 0:
				vb.box(Vector3(x, f * fh + 0.5, D * 0.5 + 0.7), Vector3(2.2, 1.0, 1.4), panel)
	_parapet(vb, W, D, H, main.darkened(0.1))

func _church(vb: VoxelBuilder, W: float, D: float) -> void:
	var stone := Color(0.7, 0.67, 0.6)
	vb.box(Vector3(0, 5, -1.5), Vector3(W - 4, 10, D - 3), stone, VoxelBuilder.F_NO_BOTTOM)
	vb.stepped_roof(Vector3(0, 10, -1.5), W - 3.5, D - 2.5, 5.0, SLATE, false, 0.5)
	for i in 4:
		var z := -D * 0.5 + 4 + i * (D - 8) / 3.0
		for s in [-1.0, 1.0]:
			vb.box(Vector3(s * ((W - 4) * 0.5 + 0.05), 4.5, z), Vector3(0.1, 4.5, 1.2), Color(0.35, 0.25, 0.5, 0.75))
	# tower and spire at front
	vb.box(Vector3(0, 9, D * 0.5 - 2.5), Vector3(5, 18, 5), stone, VoxelBuilder.F_NO_BOTTOM)
	vb.box(Vector3(0, 2, D * 0.5), Vector3(1.6, 3.6, 0.1), Color(0.3, 0.18, 0.08))
	var s := 4.6
	var y := 18.0
	while s > 0.4:
		vb.box(Vector3(0, y + 0.5, D * 0.5 - 2.5), Vector3(s, 1.0, s), SLATE)
		s -= 0.45
		y += 1.0
	vb.box(Vector3(0, 14, D * 0.5 + 0.02), Vector3(1.8, 1.8, 0.1), Color(0.95, 0.95, 0.9))  # clock face
