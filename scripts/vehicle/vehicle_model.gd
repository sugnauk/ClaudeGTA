class_name VehicleModel
extends RefCounted
## Builds voxel meshes for a vehicle from its VehicleData + paint/mod options.
## Local frame: +Z forward, -X is the driver's (right-hand drive) side, y=0 ground.

const GLASS := Color(0.15, 0.2, 0.26, 1.0)
const TRIM := Color(0.08, 0.08, 0.09)
const CHROME := Color(0.75, 0.76, 0.78)
const TYRE := Color(0.07, 0.07, 0.07)

var d: VehicleData
var paint := Color.WHITE
var mods := {}
var L := 4.0
var W := 1.8
var H := 1.45
var r := 0.33
var out := {}

static var _cache := {}

static func wheel_positions(data: VehicleData) -> Array:
	var wb := data.length * 0.62
	var tw := data.width * 0.5 - data.wheel_radius * 0.45
	if data.body == "motorbike" or data.body == "scooter":
		tw = 0.22
		wb = data.length * 0.7
	if data.body == "bus_dd" or data.body == "lorry" or data.body == "fire":
		wb = data.length * 0.6
	return [Vector3(tw, data.wheel_radius, wb * 0.5), Vector3(-tw, data.wheel_radius, wb * 0.5),
		Vector3(tw, data.wheel_radius, -wb * 0.5), Vector3(-tw, data.wheel_radius, -wb * 0.5)]

func build(data: VehicleData, col: Color, m: Dictionary) -> Dictionary:
	d = data
	paint = col
	mods = m
	L = d.length
	W = d.width
	H = d.height
	r = d.wheel_radius
	var key := "%s_%s_%s" % [d.id, col.to_html(), JSON.stringify(m)]
	if _cache.has(key):
		return _cache[key]
	var body := VoxelBuilder.new(hash(d.id))
	body.jitter = 0.0
	var glass := VoxelBuilder.new(1)
	glass.jitter = 0.0
	var head := VoxelBuilder.new(2)
	var tail := VoxelBuilder.new(3)
	var ind_l := VoxelBuilder.new(4)
	var ind_r := VoxelBuilder.new(5)
	var beacon_a := VoxelBuilder.new(6)
	var beacon_b := VoxelBuilder.new(7)
	var door_l := VoxelBuilder.new(8)
	var door_r := VoxelBuilder.new(9)
	for vb in [head, tail, ind_l, ind_r, beacon_a, beacon_b]:
		vb.jitter = 0.0
	var door_info := {}
	match d.body:
		"motorbike", "scooter":
			_bike(body, head, tail)
		"bus_dd":
			_bus(body, glass, head, tail, ind_l, ind_r)
		_:
			door_info = _car(body, glass, head, tail, ind_l, ind_r, beacon_a, beacon_b, door_l, door_r)
	out = {
		"body": body.build(), "glass": glass.build(), "head": head.build(), "tail": tail.build(),
		"ind_l": ind_l.build(), "ind_r": ind_r.build(), "beacon_a": beacon_a.build(), "beacon_b": beacon_b.build(),
		"door_l": door_l.build() if door_l.vertex_count() > 0 else null, "door_r": door_r.build() if door_r.vertex_count() > 0 else null,
		"door_info": door_info, "wheel": wheel_mesh(r, d.width * 0.12 + 0.08, mods.get("wheels", 0), mods.get("rim_color", -1)),
		"body_verts": body.verts.duplicate(),
	}
	if _cache.size() > 80:
		_cache.clear()
	_cache[key] = out
	return out

static func wheel_mesh(rad: float, width: float, style: int, rim_col: int) -> ArrayMesh:
	var vb := VoxelBuilder.new(11)
	vb.jitter = 0.0
	var rim := CHROME
	var rim_cols := [CHROME, Color(0.1, 0.1, 0.1), Color(0.85, 0.7, 0.2), Color(0.8, 0.1, 0.1), Color(0.95, 0.95, 0.95), Color(0.2, 0.4, 0.8)]
	if rim_col >= 0:
		rim = rim_cols[rim_col % rim_cols.size()]
	for i in 8:
		var a := TAU * i / 8.0
		vb.box_t(Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO), Vector3(width, rad * 0.78, rad * 2.0), TYRE)
	var spokes = [5, 6, 10, 3, 8, 12][style % 6]
	for i in spokes:
		var a = TAU * i / spokes
		vb.box_t(Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, 0, 0)), Vector3(width + 0.02, rad * 0.12, rad * 1.3), rim)
	vb.box(Vector3.ZERO, Vector3(width + 0.03, rad * 0.35, rad * 0.35), rim.darkened(0.2))
	return vb.build()

func _plates(body: VoxelBuilder, z_front: float, z_rear: float, y: float) -> void:
	body.box(Vector3(0, y, z_front + 0.01), Vector3(0.52, 0.12, 0.03), Color(0.95, 0.95, 0.95))
	body.box(Vector3(0, y, z_rear - 0.01), Vector3(0.52, 0.12, 0.03), Color(0.98, 0.82, 0.1))

func _car(body: VoxelBuilder, glass: VoxelBuilder, head: VoxelBuilder, tail: VoxelBuilder, ind_l: VoxelBuilder, ind_r: VoxelBuilder, ba: VoxelBuilder, bb: VoxelBuilder, door_l: VoxelBuilder, door_r: VoxelBuilder) -> Dictionary:
	var sill := r * 0.75
	var belt := H * 0.6
	var cab_front := L * 0.5 - L * 0.32
	var cab_rear := -L * 0.5 + L * 0.12
	var roof_w := W - 0.22
	var bodycol := paint
	match d.body:
		"saloon": cab_front = L * 0.5 - L * 0.33; cab_rear = -L * 0.5 + L * 0.26
		"estate": cab_front = L * 0.5 - L * 0.32; cab_rear = -L * 0.5 + 0.12
		"suv": cab_front = L * 0.5 - L * 0.3; cab_rear = -L * 0.5 + 0.1; belt = H * 0.58
		"sports": cab_front = L * 0.5 - L * 0.42; cab_rear = -L * 0.5 + L * 0.25; belt = H * 0.58
		"super": cab_front = L * 0.5 - L * 0.36; cab_rear = -L * 0.5 + L * 0.32; belt = H * 0.55
		"classic_mini": cab_front = L * 0.5 - L * 0.3; cab_rear = -L * 0.5 + L * 0.12
		"classic_coupe": cab_front = L * 0.5 - L * 0.5; cab_rear = -L * 0.5 + L * 0.18
		"van", "ambulance": cab_front = L * 0.5 - L * 0.16; cab_rear = -L * 0.5 + 0.05; belt = H * 0.5
		"lorry", "fire": cab_front = L * 0.5 - 0.3; cab_rear = L * 0.5 - 2.2; belt = H * 0.55
		"taxi": cab_front = L * 0.5 - L * 0.3; cab_rear = -L * 0.5 + 0.35; belt = H * 0.55
	var low = mods.get("suspension", 0) * 0.03
	sill -= low
	belt -= low
	var top = H - low
	# lower body
	body.box(Vector3(0, (sill + belt) * 0.5, 0), Vector3(W, belt - sill, L), bodycol)
	# tapered nose/tail steps
	body.box(Vector3(0, sill - 0.06, L * 0.5 - 0.15), Vector3(W - 0.1, 0.12, 0.3), TRIM)  # front bumper lower
	body.box(Vector3(0, sill + 0.08, L * 0.5 + 0.03), Vector3(W - 0.04, 0.2, 0.08), TRIM if d.body != "classic_mini" else CHROME)
	body.box(Vector3(0, sill + 0.08, -L * 0.5 - 0.03), Vector3(W - 0.04, 0.2, 0.08), TRIM if d.body != "classic_mini" else CHROME)
	# wheel arches (dark)
	for wp in wheel_positions(d):
		var sx := signf(wp.x)
		body.box(Vector3(sx * (W * 0.5 + 0.005), r + 0.05, wp.z), Vector3(0.02, r * 1.2, r * 2.3), TRIM)
	# cabin / greenhouse
	var cab_len := cab_front - cab_rear
	var cab_mid := (cab_front + cab_rear) * 0.5
	if d.body in ["lorry", "fire"]:
		body.box(Vector3(0, (belt + top) * 0.5, cab_mid), Vector3(W, top - belt, cab_len), bodycol)
		glass.box(Vector3(0, belt + (top - belt) * 0.55, cab_front + 0.01), Vector3(W - 0.3, (top - belt) * 0.5, 0.04), GLASS)
		for s in [-1.0, 1.0]:
			glass.box(Vector3(s * (W * 0.5 + 0.01), belt + (top - belt) * 0.55, cab_mid + 0.3), Vector3(0.04, (top - belt) * 0.4, cab_len * 0.5), GLASS)
		# box body / equipment behind cab
		var bx_len := L - cab_len - 0.4
		var bx_mid := cab_rear - 0.2 - bx_len * 0.5
		var box_col := Color(0.92, 0.92, 0.9) if d.body == "lorry" else bodycol
		var box_top = top + 0.4 if d.body == "lorry" else top - 0.4
		body.box(Vector3(0, (belt * 0.6 + box_top) * 0.5, bx_mid), Vector3(W, box_top - belt * 0.6, bx_len), box_col)
		if d.body == "fire":
			body.box(Vector3(0, box_top + 0.15, bx_mid), Vector3(0.6, 0.15, bx_len), CHROME)
			for k in int(bx_len / 0.4):
				body.box(Vector3(0, box_top + 0.25, bx_mid - bx_len * 0.5 + k * 0.4), Vector3(0.6, 0.04, 0.05), CHROME)
			_battenburg(body, Color(0.95, 0.85, 0.1), Color(0.9, 0.15, 0.1), sill + 0.1, bx_mid, bx_len)
		_beacons(ba, bb, top + 0.12, cab_mid, d.siren)
	else:
		var roof_len := cab_len * 0.78
		if d.body in ["van", "ambulance", "suv", "estate", "taxi"]:
			roof_len = cab_len * 0.92
		var steps := 4
		for i in steps:
			var t := float(i + 1) / steps
			var y0 = belt + (top - belt) * (float(i) / steps)
			var y1 = belt + (top - belt) * t
			var ll := lerpf(cab_len, roof_len, t)
			var ww := lerpf(W - 0.04, roof_w, t)
			var mz := cab_mid + (cab_len - ll) * 0.5 * (-0.4 if d.body in ["sports", "super"] else 0.25)
			if i < steps - 1:
				glass.box(Vector3(0, (y0 + y1) * 0.5, mz), Vector3(ww, y1 - y0, ll), GLASS)
				# pillars in body colour
				for s in [-1.0, 1.0]:
					body.box(Vector3(s * ww * 0.5, (y0 + y1) * 0.5, mz + ll * 0.5 - 0.04), Vector3(0.06, y1 - y0, 0.1), bodycol)
					body.box(Vector3(s * ww * 0.5, (y0 + y1) * 0.5, mz - ll * 0.5 + 0.05), Vector3(0.06, y1 - y0, 0.12), bodycol)
					body.box(Vector3(s * ww * 0.5, (y0 + y1) * 0.5, mz), Vector3(0.05, y1 - y0, 0.08), bodycol)
			else:
				var roof_col := bodycol
				if d.body == "classic_mini":
					roof_col = Color(0.95, 0.95, 0.93)
				body.box(Vector3(0, (y0 + y1) * 0.5, mz), Vector3(ww, y1 - y0, ll), roof_col)
		if d.body == "taxi":
			body.box(Vector3(0, top + 0.08, cab_mid + 0.3), Vector3(0.45, 0.14, 0.2), TRIM)
			head.box(Vector3(0, top + 0.12, cab_mid + 0.41), Vector3(0.38, 0.1, 0.02), Color(1.0, 0.65, 0.1))
		if d.category == "police" or d.body == "ambulance":
			_beacons(ba, bb, top + 0.1, cab_mid, true)
			if d.body == "ambulance":
				_battenburg(body, Color(0.95, 0.9, 0.1), Color(0.1, 0.6, 0.25), sill + 0.05, 0.0, L * 0.9)
			else:
				_battenburg(body, Color(0.95, 0.9, 0.1), Color(0.1, 0.25, 0.75), sill + 0.05, 0.0, L * 0.9)
		if d.body in ["van", "ambulance"]:
			body.box(Vector3(0, top + 0.05, cab_mid - 0.4), Vector3(W - 0.3, 0.1, cab_len * 0.7), bodycol.darkened(0.05))
	# bonnet/boot tops already part of lower body; add bonnet crease & grille
	if d.body not in ["lorry", "fire", "van", "ambulance"]:
		body.box(Vector3(0, belt + 0.01, (cab_front + L * 0.5) * 0.5), Vector3(W - 0.5, 0.02, (L * 0.5 - cab_front) * 0.8), bodycol.darkened(0.06))
	body.box(Vector3(0, sill + 0.28, L * 0.5 + 0.01), Vector3(W * 0.45, 0.16, 0.04), TRIM if d.body != "taxi" else CHROME)
	# headlights / taillights / indicators
	var hy := sill + 0.32
	for s in [-1.0, 1.0]:
		head.box(Vector3(s * (W * 0.5 - 0.22), hy, L * 0.5 + 0.02), Vector3(0.3, 0.12, 0.04), Color(1, 1, 0.92))
		tail.box(Vector3(s * (W * 0.5 - 0.2), hy, -L * 0.5 - 0.02), Vector3(0.28, 0.14, 0.04), Color(1, 0.1, 0.08))
	ind_l.box(Vector3(W * 0.5 - 0.05, hy, L * 0.5 + 0.02), Vector3(0.1, 0.1, 0.05), Color(1, 0.6, 0.0))
	ind_l.box(Vector3(W * 0.5 - 0.05, hy, -L * 0.5 - 0.02), Vector3(0.1, 0.1, 0.05), Color(1, 0.6, 0.0))
	ind_r.box(Vector3(-W * 0.5 + 0.05, hy, L * 0.5 + 0.02), Vector3(0.1, 0.1, 0.05), Color(1, 0.6, 0.0))
	ind_r.box(Vector3(-W * 0.5 + 0.05, hy, -L * 0.5 - 0.02), Vector3(0.1, 0.1, 0.05), Color(1, 0.6, 0.0))
	_plates(body, L * 0.5 + 0.04, -L * 0.5 - 0.04, sill + 0.12)
	# mirrors
	for s in [-1.0, 1.0]:
		body.box(Vector3(s * (W * 0.5 + 0.08), belt + 0.1, cab_front - 0.15), Vector3(0.14, 0.1, 0.08), bodycol)
	# interior: seats + steering wheel (right-hand drive)
	var seat_col = [Color(0.1, 0.1, 0.1), Color(0.45, 0.25, 0.15), Color(0.6, 0.1, 0.1), Color(0.85, 0.82, 0.75)][int(mods.get("interior", 0)) % 4]
	if d.body not in ["lorry", "fire"]:
		for s in [-1.0, 1.0]:
			body.box(Vector3(s * W * 0.22, belt - 0.1, cab_mid + 0.1), Vector3(0.45, 0.5, 0.45), seat_col)
			body.box(Vector3(s * W * 0.22, belt + 0.25, cab_mid - 0.15), Vector3(0.45, 0.6, 0.1), seat_col)
		body.box(Vector3(-W * 0.22, belt + 0.12, cab_front - 0.35), Vector3(0.35, 0.35, 0.05), TRIM)
	# exhaust
	var ex := int(mods.get("exhaust", 0))
	for k in (2 if ex >= 2 else 1):
		var exs := 0.08 + ex * 0.025
		body.box(Vector3(W * 0.3 - k * 0.2, sill, -L * 0.5 - 0.06), Vector3(exs, exs, 0.15), CHROME)
	# body kit / spoiler
	var kit := int(mods.get("bodykit", 0))
	if kit >= 1:
		for s in [-1.0, 1.0]:
			body.box(Vector3(s * (W * 0.5 + 0.02), sill - 0.02, 0), Vector3(0.06, 0.1, L * 0.55), TRIM)
		body.box(Vector3(0, sill - 0.12, L * 0.5 - 0.1), Vector3(W - 0.1, 0.05, 0.25), TRIM)
	if kit >= 2 or int(mods.get("spoiler", 0)) > 0:
		var sy := belt + 0.25
		body.box(Vector3(0, sy, -L * 0.5 + 0.2), Vector3(W - 0.2, 0.05, 0.32), TRIM if kit < 3 else bodycol)
		for s in [-1.0, 1.0]:
			body.box(Vector3(s * (W * 0.35), sy - 0.12, -L * 0.5 + 0.22), Vector3(0.05, 0.22, 0.12), TRIM)
	# doors (driver = -X side)
	var dz0 := cab_front - 0.05
	var dz1 := cab_front - minf(1.15, cab_len * 0.55)
	if d.body in ["lorry", "fire"]:
		dz0 = cab_front - 0.25
		dz1 = cab_rear + 0.25
	var door_h := belt - sill + 0.02
	for s in [-1.0, 1.0]:
		var dv: VoxelBuilder = door_r if s < 0 else door_l
		dv.jitter = 0.0
		var hinge := Vector3(s * (W * 0.5 + 0.03), 0, dz0)
		var dl := dz0 - dz1
		dv.box(Vector3(0, (sill + belt) * 0.5, -dl * 0.5), Vector3(0.04, door_h, dl), bodycol)
		dv.box(Vector3(s * 0.01, belt - 0.12, -dl * 0.75), Vector3(0.02, 0.03, 0.12), CHROME)
	# window tint colours glass material via vertex colour
	var tint := int(mods.get("tint", 0))
	if tint > 0:
		for i in glass.cols.size():
			glass.cols[i] = VoxelBuilder.lin(Color(0.05, 0.06, 0.07).lerp(GLASS, 1.0 - tint * 0.3))
	return {"l_hinge": Vector3(W * 0.5 + 0.03, 0, dz0), "r_hinge": Vector3(-W * 0.5 - 0.03, 0, dz0)}

func _battenburg(body: VoxelBuilder, a: Color, b: Color, y: float, zmid: float, length: float) -> void:
	var n := int(length / 0.42)
	for s in [-1.0, 1.0]:
		for row in 2:
			for i in n:
				var c := a if (i + row) % 2 == 0 else b
				body.box(Vector3(s * (W * 0.5 + 0.012), y + 0.12 + row * 0.22, zmid - length * 0.5 + (i + 0.5) * length / n), Vector3(0.02, 0.22, length / n), c)

func _beacons(ba: VoxelBuilder, bb: VoxelBuilder, y: float, z: float, blue: bool) -> void:
	var c := Color(0.15, 0.35, 1.0) if blue else Color(1.0, 0.6, 0.0)
	ba.box(Vector3(0.35, y, z), Vector3(0.4, 0.12, 0.25), c)
	bb.box(Vector3(-0.35, y, z), Vector3(0.4, 0.12, 0.25), c)
	ba.box(Vector3(0, y - 0.02, z), Vector3(0.3, 0.06, 0.2), Color(0.9, 0.9, 0.9))

func _bus(body: VoxelBuilder, glass: VoxelBuilder, head: VoxelBuilder, tail: VoxelBuilder, ind_l: VoxelBuilder, ind_r: VoxelBuilder) -> void:
	var red := Color(0.78, 0.07, 0.06)
	var sill := 0.35
	body.box(Vector3(0, (sill + H) * 0.5, 0), Vector3(W, H - sill, L), red)
	for deck in 2:
		var y := 1.55 + deck * 1.75
		for s in [-1.0, 1.0]:
			glass.box(Vector3(s * (W * 0.5 + 0.01), y, -0.2), Vector3(0.04, 0.85, L - 1.2), GLASS)
			var n := 6
			for i in n + 1:
				body.box(Vector3(s * (W * 0.5 + 0.02), y, -0.2 - (L - 1.2) * 0.5 + i * (L - 1.2) / n), Vector3(0.03, 0.9, 0.1), red)
		glass.box(Vector3(0, y, L * 0.5 + 0.01), Vector3(W - 0.3, 0.85, 0.04), GLASS)
	body.box(Vector3(0, 2.45, 0), Vector3(W + 0.02, 0.18, L + 0.02), Color(0.9, 0.85, 0.75))  # cream band
	body.box(Vector3(0, H + 0.03, 0), Vector3(W - 0.1, 0.06, L - 0.2), red.darkened(0.15))
	body.box(Vector3(0, 3.95, L * 0.5 + 0.02), Vector3(1.4, 0.25, 0.04), Color(0.05, 0.05, 0.05))
	head.box(Vector3(0, 3.95, L * 0.5 + 0.04), Vector3(1.3, 0.2, 0.02), Color(1.0, 0.7, 0.1))  # destination blind
	body.box(Vector3(W * 0.5 + 0.02, 1.2, L * 0.5 - 1.5), Vector3(0.03, 1.8, 1.0), Color(0.3, 0.3, 0.32))  # door (nearside)
	for s in [-1.0, 1.0]:
		head.box(Vector3(s * (W * 0.5 - 0.25), 0.6, L * 0.5 + 0.02), Vector3(0.3, 0.2, 0.04), Color(1, 1, 0.92))
		tail.box(Vector3(s * (W * 0.5 - 0.25), 0.6, -L * 0.5 - 0.02), Vector3(0.25, 0.3, 0.04), Color(1, 0.1, 0.08))
	ind_l.box(Vector3(W * 0.5 - 0.05, 0.85, L * 0.5 + 0.02), Vector3(0.12, 0.12, 0.05), Color(1, 0.6, 0.0))
	ind_r.box(Vector3(-W * 0.5 + 0.05, 0.85, L * 0.5 + 0.02), Vector3(0.12, 0.12, 0.05), Color(1, 0.6, 0.0))
	for wp in wheel_positions(d):
		body.box(Vector3(signf(wp.x) * (W * 0.5 + 0.005), r + 0.05, wp.z), Vector3(0.02, r * 1.2, r * 2.3), TRIM)
	_plates(body, L * 0.5 + 0.04, -L * 0.5 - 0.04, 0.45)

func _bike(body: VoxelBuilder, head: VoxelBuilder, tail: VoxelBuilder) -> void:
	var c := paint
	var wb := L * 0.7
	body.box(Vector3(0, r + 0.2, 0.05), Vector3(0.22, 0.25, wb * 0.55), TRIM)       # engine/frame
	body.box(Vector3(0, r + 0.45, 0.2), Vector3(0.3, 0.22, 0.5), c)                # tank
	body.box(Vector3(0, r + 0.45, -0.35), Vector3(0.26, 0.1, 0.6), Color(0.08, 0.08, 0.08))  # seat
	body.box(Vector3(0, r + 0.42, -0.75), Vector3(0.2, 0.15, 0.3), c)              # tail
	body.box(Vector3(0, r + 0.55, wb * 0.5 - 0.05), Vector3(0.06, 0.7, 0.06), CHROME)  # forks
	body.box(Vector3(0, r + 0.92, wb * 0.5 - 0.15), Vector3(0.65, 0.04, 0.04), TRIM)   # bars
	if d.body == "scooter":
		body.box(Vector3(0, r + 0.2, 0.1), Vector3(0.36, 0.08, 0.6), c)  # floorboard
		body.box(Vector3(0, r + 0.55, wb * 0.5 - 0.15), Vector3(0.36, 0.7, 0.12), c)
	body.box(Vector3(0.12, r * 0.6, -0.4), Vector3(0.08, 0.08, 0.6), CHROME)       # exhaust
	head.box(Vector3(0, r + 0.75, wb * 0.5), Vector3(0.16, 0.14, 0.06), Color(1, 1, 0.9))
	tail.box(Vector3(0, r + 0.5, -0.92), Vector3(0.14, 0.06, 0.04), Color(1, 0.1, 0.08))
	body.box(Vector3(0, r + 0.32, -0.95), Vector3(0.24, 0.1, 0.02), Color(0.98, 0.82, 0.1))
