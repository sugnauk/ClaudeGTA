class_name ChunkBuilder
extends RefCounted
## Builds the visual content of one 100 m chunk (roads, pavements, junctions,
## ground, river embankments, buildings, props, signs, traffic signals) and the
## matching low-detail LOD mesh. Collision is handled by CityPhysics.

const ASPHALT := Color(0.16, 0.16, 0.17)
const ASPHALT_MAIN := Color(0.14, 0.14, 0.15)
const PAVEMENT := Color(0.56, 0.55, 0.52)
const KERB := Color(0.68, 0.67, 0.64)
const WHITE := Color(0.92, 0.92, 0.9)
const YELLOW := Color(0.92, 0.75, 0.1)
const BUS_RED := Color(0.45, 0.12, 0.1)
const PAVE_H := 0.12
const ROAD_Y := 0.02

var city: CityLayout
var pieces := {}       # chunk -> Array[[edge, t0, t1]]
var chunk_nodes := {}  # chunk -> Array[node]
var chunk_buildings := {}
var chunk_props := {}
var bgen := BuildingGen.new()

func _init(c: CityLayout) -> void:
	city = c
	_index()

func _index() -> void:
	for ei in city.edges.size():
		var e: Dictionary = city.edges[ei]
		var L: float = e.len
		var a: Vector2 = city.nodes[e.a]
		var dir := city.edge_dir(ei)
		var n := maxi(1, int(ceil(L / 25.0)))
		for k in n:
			var t0 := L * k / n
			var t1 := L * (k + 1) / n
			var mid := a + dir * ((t0 + t1) * 0.5)
			var ch := CityLayout.chunk_of2(mid)
			if not pieces.has(ch): pieces[ch] = []
			pieces[ch].append([ei, t0, t1])
	for i in city.nodes.size():
		var ch := CityLayout.chunk_of2(city.nodes[i])
		if not chunk_nodes.has(ch): chunk_nodes[ch] = []
		chunk_nodes[ch].append(i)
	for i in city.buildings.size():
		var b: Dictionary = city.buildings[i]
		if not chunk_buildings.has(b.chunk): chunk_buildings[b.chunk] = []
		chunk_buildings[b.chunk].append(i)
	for p in city.props:
		if not chunk_props.has(p.chunk): chunk_props[p.chunk] = []
		chunk_props[p.chunk].append(p)

static func chunk_range() -> Rect2i:
	return Rect2i(floori(CityLayout.MIN_X / CityLayout.CHUNK), floori(CityLayout.MIN_Z / CityLayout.CHUNK),
		int((CityLayout.MAX_X - CityLayout.MIN_X) / CityLayout.CHUNK), int((CityLayout.MAX_Z - CityLayout.MIN_Z) / CityLayout.CHUNK))

# ============================================================== detail
func build_chunk(ch: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [ch.x, ch.y]
	var vb := VoxelBuilder.new(ch.x * 7919 + ch.y)
	vb.jitter = 0.03
	_ground(vb, ch)
	for pc in pieces.get(ch, []):
		_road_piece(vb, pc[0], pc[1], pc[2])
	for n in chunk_nodes.get(ch, []):
		_junction(vb, n, root)
	for bi in chunk_buildings.get(ch, []):
		var b: Dictionary = city.buildings[bi]
		if b.site != "":
			continue
		var lb := bgen.build(b)
		var xf := building_xform(b)
		vb.append(lb, xf)
		for l in bgen.labels:
			_label(root, xf * l.pos, xf.basis.get_euler().y, l.text, l.size, l.color)
	for p in chunk_props.get(ch, []):
		_prop(vb, p)
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat
	mi.name = "Detail"
	root.add_child(mi)
	return root

static func building_xform(b: Dictionary) -> Transform3D:
	var f: Vector2 = b.front
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.y)), Vector3(b.p.x, 0, b.p.y))

func _label(root: Node3D, pos: Vector3, yaw: float, text: String, size: float, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = 0.006 * size
	l.font_size = 64
	l.outline_size = 8
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.position = pos
	l.rotation.y = yaw
	l.visibility_range_end = 120.0
	l.double_sided = false
	root.add_child(l)

func _ground(vb: VoxelBuilder, ch: Vector2i) -> void:
	var x0 := ch.x * CityLayout.CHUNK
	var z0 := ch.y * CityLayout.CHUNK
	var S := CityLayout.CHUNK
	var center := Vector2(x0 + S * 0.5, z0 + S * 0.5)
	var dcol: Color = CityLayout.DISTRICTS[city.district_at2(center)].ground
	var near_river := city.river_dist(center) < CityLayout.RIVER_W * 0.5 + S * 0.75
	if not near_river:
		vb.flat_quad(Vector3(x0, 0, z0), Vector3(x0 + S, 0, z0), Vector3(x0 + S, 0, z0 + S), Vector3(x0, 0, z0 + S), dcol)
	else:
		var C := 5.0
		var n := int(S / C)
		var water := []
		for j in n:
			var row := []
			for i in n:
				row.append(city.in_river(Vector2(x0 + (i + 0.5) * C, z0 + (j + 0.5) * C)))
			water.append(row)
		for j in n:
			var i := 0
			while i < n:
				var w: bool = water[j][i]
				var k := i
				while k < n and water[j][k] == w:
					k += 1
				var y := -4.0 if w else 0.0
				var col := Color(0.2, 0.18, 0.14) if w else dcol
				vb.flat_quad(Vector3(x0 + i * C, y, z0 + j * C), Vector3(x0 + k * C, y, z0 + j * C), Vector3(x0 + k * C, y, z0 + (j + 1) * C), Vector3(x0 + i * C, y, z0 + (j + 1) * C), col)
				i = k
		# embankment walls + parapet
		var stone := Color(0.55, 0.52, 0.46)
		for j in n:
			for i in n:
				if water[j][i]:
					continue
				var cx := x0 + (i + 0.5) * C
				var cz := z0 + (j + 0.5) * C
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var ii: int = i + d.x
					var jj: int = j + d.y
					var wet := false
					if ii >= 0 and ii < n and jj >= 0 and jj < n:
						wet = water[jj][ii]
					else:
						wet = city.in_river(Vector2(cx + d.x * C, cz + d.y * C))
					if wet:
						var wc := Vector3(cx + d.x * C * 0.5, -2.0, cz + d.y * C * 0.5)
						var sz := Vector3(0.6, 4.0, C) if d.x != 0 else Vector3(C, 4.0, 0.6)
						vb.box(wc, sz, stone)
						if city.road_clearance(Vector2(wc.x, wc.z)) > 1.5:
							var pc := Vector3(wc.x - d.x * 0.3, 0.5, wc.z - d.y * 0.3)
							vb.box(pc, Vector3(0.5, 1.0, C) if d.x != 0 else Vector3(C, 1.0, 0.5), stone.lightened(0.08))
	# parks overlay
	var crect := Rect2(x0, z0, S, S)
	for pk in city.parks:
		var r: Rect2 = pk.rect.intersection(crect)
		if r.has_area():
			vb.flat_quad(Vector3(r.position.x, 0.01, r.position.y), Vector3(r.end.x, 0.01, r.position.y), Vector3(r.end.x, 0.01, r.end.y), Vector3(r.position.x, 0.01, r.end.y), Color(0.25, 0.42, 0.18))
			# gravel path cross
			var c: Vector2 = pk.rect.get_center()
			if c.x > r.position.x and c.x < r.end.x:
				vb.flat_quad(Vector3(c.x - 1.5, 0.02, r.position.y), Vector3(c.x + 1.5, 0.02, r.position.y), Vector3(c.x + 1.5, 0.02, r.end.y), Vector3(c.x - 1.5, 0.02, r.end.y), Color(0.7, 0.65, 0.5))
			if c.y > r.position.y and c.y < r.end.y:
				vb.flat_quad(Vector3(r.position.x, 0.02, c.y - 1.5), Vector3(r.end.x, 0.02, c.y - 1.5), Vector3(r.end.x, 0.02, c.y + 1.5), Vector3(r.position.x, 0.02, c.y + 1.5), Color(0.7, 0.65, 0.5))

func _road_piece(vb: VoxelBuilder, ei: int, t0: float, t1: float) -> void:
	var e: Dictionary = city.edges[ei]
	var a: Vector2 = city.nodes[e.a]
	var dir := city.edge_dir(ei)
	var L: float = e.len
	var ra: float = city.node_info[e.a].radius
	var rb: float = city.node_info[e.b].radius
	var s0 := maxf(t0, ra)
	var s1 := minf(t1, L - rb)
	if s1 <= s0:
		return
	var w: float = e.w
	var perp := Vector2(-dir.y, dir.x)
	var left := Vector2(dir.y, -dir.x)    # left of travel direction a->b (UK lane side)
	var p0 := a + dir * s0
	var p1 := a + dir * s1
	var P0 := Vector3(p0.x, ROAD_Y, p0.y)
	var P1 := Vector3(p1.x, ROAD_Y, p1.y)
	var yaw := atan2(dir.x, dir.y)
	var seg_len := s1 - s0
	var mid := (P0 + P1) * 0.5
	var basis := Basis(Vector3.UP, yaw)
	vb.strip(P0, P1, w, ASPHALT_MAIN if e.kind == "main" or e.bridge else ASPHALT)
	var y2 := ROAD_Y + 0.01
	# centre line
	var lane_w = w * 0.5 / e.lanes
	var t := s0 + fmod(s0, 9.0) * 0.0
	if e.kind == "main" or e.bridge:
		# hatched-ish double centre line + lane dividers
		for off in [-0.15, 0.15]:
			vb.strip(Vector3(p0.x, y2, p0.y) + Vector3(perp.x, 0, perp.y) * off, Vector3(p1.x, y2, p1.y) + Vector3(perp.x, 0, perp.y) * off, 0.12, WHITE)
		_dashes(vb, a, dir, s0, s1, perp * lane_w, 2.0, 5.0, 0.12)
		_dashes(vb, a, dir, s0, s1, -perp * lane_w, 2.0, 5.0, 0.12)
		if e.bus_lane:
			for sd in [1.0, -1.0]:
				var o: Vector2 = perp * sd * (w * 0.5 - lane_w * 0.5)
				vb.strip(Vector3(p0.x + o.x, ROAD_Y + 0.005, p0.y + o.y), Vector3(p1.x + o.x, ROAD_Y + 0.005, p1.y + o.y), lane_w - 0.2, BUS_RED)
				var o2: Vector2 = perp * sd * (w * 0.5 - lane_w)
				vb.strip(Vector3(p0.x + o2.x, y2, p0.y + o2.y), Vector3(p1.x + o2.x, y2, p1.y + o2.y), 0.25, WHITE)
	else:
		_dashes(vb, a, dir, s0, s1, Vector2.ZERO, 3.0, 6.0, 0.1)
	# double yellow lines at kerbs (not on bridges)
	if not e.bridge:
		for sd in [1.0, -1.0]:
			for off in [0.35, 0.6]:
				var o: Vector2 = perp * sd * (w * 0.5 - off)
				vb.strip(Vector3(p0.x + o.x, y2, p0.y + o.y), Vector3(p1.x + o.x, y2, p1.y + o.y), 0.1, YELLOW)
	# junction approach lines (give way dashes, or solid stop line at signals)
	if t1 >= L - rb - 0.1:
		_approach_line(vb, a + dir * (L - rb - 0.3), left, w, city.node_info[e.b].lights, yaw)
	if t0 <= ra + 0.1:
		_approach_line(vb, a + dir * (ra + 0.3), -left, w, city.node_info[e.a].lights, yaw)
	if e.bridge:
		var deck := Color(0.5, 0.48, 0.44) if e.name != "Bascule Bridge" else Color(0.3, 0.38, 0.45)
		vb.box_t(Transform3D(basis, mid + Vector3(0, -0.7, 0)), Vector3(w + 3.2, 1.4, seg_len), deck)
		for sd in [1.0, -1.0]:
			var o: Vector2 = perp * sd * (w * 0.5 + 1.2)
			vb.box_t(Transform3D(basis, mid + Vector3(o.x, 0.1, o.y)), Vector3(2.4, 0.2, seg_len), PAVEMENT)
			vb.box_t(Transform3D(basis, mid + Vector3(o.x * (w * 0.5 + 2.3) / (w * 0.5 + 1.2), 0.65, o.y * (w * 0.5 + 2.3) / (w * 0.5 + 1.2))), Vector3(0.4, 1.1, seg_len), deck.lightened(0.1))
		# river piers every 30 m
		var pt := ceilf(s0 / 30.0) * 30.0
		while pt < s1:
			var pp := a + dir * pt
			if city.in_river(pp):
				vb.box_t(Transform3D(basis, Vector3(pp.x, -2.6, pp.y)), Vector3(w + 2.0, 4.0, 3.0), deck.darkened(0.15))
			pt += 30.0
	else:
		# pavements with kerbs
		for sd in [1.0, -1.0]:
			var o: Vector2 = perp * sd * (w * 0.5 + CityLayout.PAVE * 0.5)
			vb.box_t(Transform3D(basis, Vector3(mid.x + o.x, PAVE_H * 0.5, mid.z + o.y)), Vector3(seg_len, PAVE_H, CityLayout.PAVE), PAVEMENT, VoxelBuilder.F_NO_BOTTOM)
			var k: Vector2 = perp * sd * (w * 0.5 + 0.1)
			vb.box_t(Transform3D(basis, Vector3(mid.x + k.x, (PAVE_H + 0.02) * 0.5, mid.z + k.y)), Vector3(seg_len, PAVE_H + 0.02, 0.2), KERB, VoxelBuilder.F_NO_BOTTOM)

func _dashes(vb: VoxelBuilder, a: Vector2, dir: Vector2, s0: float, s1: float, off: Vector2, dash: float, gap: float, width: float) -> void:
	var period := dash + gap
	var t := ceilf(s0 / period) * period
	var y := ROAD_Y + 0.01
	while t + dash < s1:
		var p := a + dir * t + off
		var q := a + dir * (t + dash) + off
		vb.strip(Vector3(p.x, y, p.y), Vector3(q.x, y, q.y), width, WHITE)
		t += period

func _approach_line(vb: VoxelBuilder, p: Vector2, left: Vector2, w: float, solid: bool, _yaw: float) -> void:
	var y := ROAD_Y + 0.012
	var a := p
	var b := p + left * (w * 0.5 - 0.2)
	if solid:
		vb.strip(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), 0.4, WHITE)
	else:
		var n := int((w * 0.5) / 0.9)
		for i in n:
			var s := a.lerp(b, (i + 0.1) / n)
			var e := a.lerp(b, (i + 0.6) / n)
			vb.strip(Vector3(s.x, y, s.y), Vector3(e.x, y, e.y), 0.25, WHITE)

func _junction(vb: VoxelBuilder, n: int, root: Node3D) -> void:
	var c: Vector2 = city.nodes[n]
	var info: Dictionary = city.node_info[n]
	var r: float = info.radius
	var pts := PackedVector3Array()
	var seg := 20
	for k in seg:
		var ang := TAU * k / seg
		pts.append(Vector3(c.x + cos(ang) * r, ROAD_Y + 0.004, c.y + sin(ang) * r))
	vb.flat_poly(pts, ASPHALT_MAIN)
	# incident edge directions
	var dirs := []
	for ei in city.node_edges[n]:
		var e: Dictionary = city.edges[ei]
		var other: int = e.b if e.a == n else e.a
		var u: Vector2 = (city.nodes[other] - c).normalized()
		dirs.append([atan2(u.y, u.x), atan2(e.w * 0.5 + 0.6, r), ei, u])
	var bridge_node := false
	for ei in city.node_edges[n]:
		if city.edges[ei].bridge:
			bridge_node = true
	if info.roundabout:
		var ir := r - 8.0
		var ipts := PackedVector3Array()
		for k in seg:
			var ang := TAU * k / seg
			ipts.append(Vector3(c.x + cos(ang) * ir, 0.25, c.y + sin(ang) * ir))
		vb.box(Vector3(c.x, 0.12, c.y), Vector3(ir * 1.55, 0.24, ir * 1.55), KERB)
		vb.flat_poly(ipts, Color(0.28, 0.45, 0.2))
		var tmpl := PropsGen.get_template("tree_big", n % 4)
		vb.append(tmpl, Transform3D(Basis(), Vector3(c.x, 0.25, c.y)))
		# give-way triangles / ring white circle
		for k in seg:
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 0.5) / seg
			var p0 := c + Vector2(cos(a0), sin(a0)) * (ir + 0.5)
			var p1 := c + Vector2(cos(a1), sin(a1)) * (ir + 0.5)
			vb.strip(Vector3(p0.x, ROAD_Y + 0.015, p0.y), Vector3(p1.x, ROAD_Y + 0.015, p1.y), 0.15, WHITE)
	# pavement ring around junction with gaps for roads
	if not bridge_node:
		var ring := 24
		for k in ring:
			var ang := TAU * (k + 0.5) / ring
			var half := PI / ring
			var blocked := false
			for d in dirs:
				var diff := absf(angle_difference(ang, d[0]))
				if diff < d[1] + half * 0.9:
					blocked = true
					break
			if blocked:
				continue
			var rr := r + CityLayout.PAVE * 0.5
			var pc := c + Vector2(cos(ang), sin(ang)) * rr
			var seg_len := TAU * (r + CityLayout.PAVE) / ring * 1.05
			var basis := Basis(Vector3.UP, -ang)
			vb.box_t(Transform3D(basis, Vector3(pc.x, PAVE_H * 0.5, pc.y)), Vector3(CityLayout.PAVE, PAVE_H, seg_len), PAVEMENT, VoxelBuilder.F_NO_BOTTOM)
	# traffic signals (UK: on the nearside/left of each approach)
	if info.lights:
		for d in dirs:
			var e: Dictionary = city.edges[d[2]]
			var u: Vector2 = d[3]
			var left_in := Vector2(-u.y, u.x)
			var pp: Vector2 = c + u * (r + 0.8) + left_in * (e.w * 0.5 + 0.5)
			var yaw := atan2(u.x, u.y)
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(pp.x, PAVE_H, pp.y))
			vb.append(PropsGen.get_template("signal"), xf)
			var lamps := []
			for li in 3:
				var m := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.22, 0.22, 0.06)
				m.mesh = bm
				m.transform = xf * Transform3D(Basis(), Vector3(0, 3.48 - li * 0.36, 0.22))
				m.material_override = Game.lamp_mats["off"]
				m.visibility_range_end = 180.0
				root.add_child(m)
				lamps.append(m)
			TrafficManager.register_signal_lamps(n, d[2], lamps)

func _prop(vb: VoxelBuilder, p: Dictionary) -> void:
	var t: String = p.t
	var xf := Transform3D(Basis(Vector3.UP, p.r), p.p)
	match t:
		"tree":
			var key := "tree_big" if p.get("big", false) else "tree"
			vb.append(PropsGen.get_template(key, int(absf(p.p.x * 3 + p.p.z)) % 4), xf)
		"zebra":
			var w: float = p.get("w", 8.0)
			var n := int(w / 1.0)
			for i in n:
				var off := -w * 0.5 + (i + 0.5) * w / n
				var b := Basis(Vector3.UP, p.r)
				var c: Vector3 = p.p + b.x * off
				vb.box_t(Transform3D(b, c + Vector3(0, 0.0, 0)), Vector3(0.5, 0.02, 3.0), WHITE)
		_:
			vb.append(PropsGen.get_template(t), xf)

# ============================================================== LOD
func build_lod(ch: Vector2i) -> MeshInstance3D:
	var vb := VoxelBuilder.new(1)
	vb.jitter = 0.0
	for bi in chunk_buildings.get(ch, []):
		var b: Dictionary = city.buildings[bi]
		var lb := bgen.build(b, true)
		vb.append(lb, building_xform(b))
	# ground + roads as flat colour for far view
	var x0 := ch.x * CityLayout.CHUNK
	var z0 := ch.y * CityLayout.CHUNK
	var S := CityLayout.CHUNK
	var center := Vector2(x0 + S * 0.5, z0 + S * 0.5)
	if city.river_dist(center) > CityLayout.RIVER_W * 0.5 + S * 0.75:
		var dcol: Color = CityLayout.DISTRICTS[city.district_at2(center)].ground
		vb.flat_quad(Vector3(x0, -0.02, z0), Vector3(x0 + S, -0.02, z0), Vector3(x0 + S, -0.02, z0 + S), Vector3(x0, -0.02, z0 + S), dcol)
	for pc in pieces.get(ch, []):
		var e: Dictionary = city.edges[pc[0]]
		var a: Vector2 = city.nodes[e.a]
		var dir := city.edge_dir(pc[0])
		var p0 = a + dir * pc[1]
		var p1 = a + dir * pc[2]
		vb.strip(Vector3(p0.x, 0.0, p0.y), Vector3(p1.x, 0.0, p1.y), e.w + 7.0, ASPHALT)
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ============================================================== water
func build_water() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := city.water_level()
	var hw := CityLayout.RIVER_W * 0.5 + 3.0
	var pts := city.river
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		var steps := int(a.distance_to(b) / 10.0) + 1
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			var q := a.lerp(b, float(k + 1) / steps)
			var v1 := Vector3(p.x + n.x * hw, y, p.y + n.y * hw)
			var v2 := Vector3(p.x - n.x * hw, y, p.y - n.y * hw)
			var v3 := Vector3(q.x - n.x * hw, y, q.y - n.y * hw)
			var v4 := Vector3(q.x + n.x * hw, y, q.y + n.y * hw)
			for v in [v1, v2, v3, v1, v3, v4]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		# joint disc to fill bends
		var c := Vector3(b.x, y, b.y)
		for k in 12:
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			for v in [c, c + Vector3(cos(a1), 0, sin(a1)) * hw, c + Vector3(cos(a0), 0, sin(a0)) * hw]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Game.water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Thames"
	return mi
