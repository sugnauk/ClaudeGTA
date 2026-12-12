class_name CityLayout
extends RefCounted
## Deterministic layout of the condensed London map.
## Hybrid approach: arterial roads, bridges, the Thames, landmarks and key sites
## are hand-authored; local streets are generated per-district as jittered,
## partially-connected street patterns that are then planarised (intersections
## split), de-duplicated and cleaned. Building plots are placed as frontages
## along every road so blocks are irregular, not an American grid.

const MIN_X := -700.0
const MAX_X := 700.0
const MIN_Z := -500.0
const MAX_Z := 500.0
const CHUNK := 100.0
const RIVER_W := 62.0
const PAVE := 3.5

var seed_value := 1337
var rng := RandomNumberGenerator.new()

# Road graph ---------------------------------------------------------------
var nodes: Array[Vector2] = []
var node_edges: Array = []          # Array[Array[int]]
var node_info: Array = []           # Array[Dictionary] {roundabout, radius, lights, name}
var edges: Array = []               # Array[Dictionary]
var edge_grid := {}                 # Vector2i -> Array[int]
const EGRID := 50.0

# River ----------------------------------------------------------------------
var river := PackedVector2Array([
	Vector2(-760, -40), Vector2(-560, -70), Vector2(-420, -40), Vector2(-300, 10),
	Vector2(-180, 30), Vector2(-60, 12), Vector2(60, -20), Vector2(180, -30),
	Vector2(300, -22), Vector2(395, 8), Vector2(448, 78), Vector2(458, 180),
	Vector2(500, 252), Vector2(580, 278), Vector2(650, 242), Vector2(760, 150)])

# Content ----------------------------------------------------------------------
var buildings: Array = []           # Array[Dictionary]
var bgrid := {}                     # Vector2i -> Array[int]
var props: Array = []               # Array[Dictionary] {t, p:Vector3, r}
var sites := {}                     # id -> Dictionary
var zones: Array = []               # exclusion/landmark zones {id, rect:Rect2, kind}
var parks: Array = []               # Rect2 list w/ names
var viaduct := PackedVector2Array([Vector2(205, -128), Vector2(330, -122), Vector2(470, -118), Vector2(700, -126)])
var bus_route: Array = []           # node indices
var junction_lights: Array = []     # node indices with signals

const DISTRICTS := {
	"south": {"name": "South London", "ground": Color(0.32, 0.38, 0.27)},
	"central": {"name": "Central London", "ground": Color(0.42, 0.41, 0.39)},
	"west": {"name": "West London", "ground": Color(0.33, 0.4, 0.28)},
	"north": {"name": "North London", "ground": Color(0.33, 0.39, 0.28)},
	"east": {"name": "East London", "ground": Color(0.38, 0.37, 0.35)},
	"canary": {"name": "Canary Wharf", "ground": Color(0.45, 0.45, 0.46)},
	"docklands": {"name": "Docklands", "ground": Color(0.36, 0.35, 0.33)},
}

const STREET_A := ["Albany", "Wendover", "Camberwell", "Lambeth", "Kennington", "Brixton", "Stockwell", "Vauxhall", "Walworth", "Bermondsey", "Rotherhithe", "Peckham", "Denmark", "Coldharbour", "Electric", "Acre", "Atlantic", "Railton", "Shakespeare", "Milkwood", "Lordship", "Grove", "Cobourg", "Trafalgar", "Kingsway", "Strand", "Holborn", "Fleet", "Ludgate", "Cheapside", "Poultry", "Threadneedle", "Lombard", "Moorgate", "Aldgate", "Whitechapel", "Bethnal", "Hackney", "Columbia", "Brick", "Fournier", "Commercial", "Cable", "Shadwell", "Limehouse", "Poplar", "Millwall", "Cubitt", "Westferry", "Marsh", "Kensington", "Holland", "Ladbroke", "Portobello", "Notting", "Pembridge", "Chepstow", "Belgrave", "Eaton", "Chester", "Sloane", "Cadogan", "Pimlico", "Camden", "Kentish", "Holloway", "Highbury", "Islington", "Pentonville", "Caledonian", "Tufnell", "Archway", "Hornsey", "Crouch", "Muswell", "Tottenham", "Seven Sisters", "Silvertown", "Custom House", "Royal Victoria", "Beckton", "Canning", "Thames"]
const STREET_B := ["Road", "Street", "Lane", "Grove", "Place", "Terrace", "Gardens", "Row", "Walk", "Crescent", "Square", "Mews", "Way", "Hill", "Rise", "Parade", "Close", "Yard"]

func _init(s: int = 1337) -> void:
	seed_value = s
	rng.seed = s

# ============================================================== public API
func generate() -> void:
	_define_zones()
	_build_arterials()
	_build_local_streets()
	_planarize()
	_merge_close_nodes(13.0)
	_snap_nodes_to_edges(11.0)
	_merge_close_nodes(9.0)
	_remove_overlapping_streets()
	_remove_short_edges(7.0)
	_remove_river_crossings()
	_keep_largest_component()
	_finalize_nodes()
	_build_edge_grid()
	_name_streets()
	_reserve_sites()
	_place_buildings()
	_place_props()
	_build_bus_route()

static func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))

static func chunk_of2(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))

func river_z_at(x: float) -> float:
	# z of river centreline at x (for the west-east part; loop handled via dist)
	for i in river.size() - 1:
		var a := river[i]; var b := river[i + 1]
		if x >= a.x and x <= b.x and absf(b.x - a.x) > 0.01:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return river[river.size() - 1].y

func river_dist(p: Vector2) -> float:
	var best := 1e9
	for i in river.size() - 1:
		best = minf(best, _seg_dist(p, river[i], river[i + 1]))
	return best

func in_river(p: Vector2, margin: float = 0.0) -> bool:
	return river_dist(p) < RIVER_W * 0.5 + margin

func water_level() -> float:
	return -1.6

func district_at(p: Vector3) -> String:
	return district_at2(Vector2(p.x, p.z))

func district_at2(p: Vector2) -> String:
	if p.x >= 470 and p.y >= -60 and p.y <= 236:
		return "canary"
	if p.x >= 300 and p.y > 30:
		return "docklands"
	var north := p.y < river_z_at(p.x)
	if p.x > 455 and p.y > 236:
		return "docklands"
	if not north:
		return "south"
	if p.x >= 200:
		return "east"
	if p.x < -260:
		return "west"
	if p.y < -330:
		return "north"
	return "central"

func district_name(p: Vector3) -> String:
	return DISTRICTS[district_at(p)].name

func in_zone(p: Vector2, margin: float = 0.0) -> Dictionary:
	for z in zones:
		if z.rect.grow(margin).has_point(p):
			return z
	return {}

func in_park(p: Vector2) -> bool:
	for pk in parks:
		if pk.rect.has_point(p):
			return true
	return false

# ============================================================== zones
func _define_zones() -> void:
	# landmark / special areas where no generic buildings are placed
	_zone("prison", Rect2(-700, 290, 120, 120), "prison")
	_zone("parliament", Rect2(-240, -100, 120, 60), "landmark")
	_zone("cathedral", Rect2(30, -160, 80, 70), "landmark")
	_zone("admirals_square", Rect2(-120, -185, 80, 55), "landmark")
	_zone("stadium", Rect2(20, -400, 110, 62), "landmark")
	_zone("power_station", Rect2(-610, 2, 90, 80), "landmark")
	_zone("spire", Rect2(125, 40, 34, 34), "landmark")
	_zone("pickle", Rect2(215, -175, 30, 30), "landmark")
	_zone("wharf_tower", Rect2(565, 15, 50, 50), "landmark")
	_zone("container_port", Rect2(590, 330, 110, 170), "docks")
	_zone("car_park", Rect2(-40, 120, 44, 34), "landmark")
	_zone("riverwheel", Rect2(-128, 46, 30, 16), "landmark")
	_zone("race_circuit", Rect2(300, 330, 150, 120), "circuit")
	parks.append({"name": "Kensington Gardens", "rect": Rect2(-520, -240, 140, 100)})
	parks.append({"name": "Hampstead Heath", "rect": Rect2(-230, -495, 150, 110)})
	parks.append({"name": "Kennington Common", "rect": Rect2(-330, 120, 90, 80)})
	parks.append({"name": "Victoria Park", "rect": Rect2(420, -400, 120, 90)})
	parks.append({"name": "Burgess Fields", "rect": Rect2(150, 300, 70, 70)})

func _zone(id: String, r: Rect2, kind: String) -> void:
	zones.append({"id": id, "rect": r, "kind": kind})

# ============================================================== roads
func _add_node(p: Vector2) -> int:
	nodes.append(p)
	node_edges.append([])
	return nodes.size() - 1

func _add_edge(a: int, b: int, kind: String, props_d: Dictionary = {}) -> int:
	if a == b:
		return -1
	var w := 8.0
	var lanes := 1
	match kind:
		"main": w = 13.0; lanes = 2
		"bridge": w = 13.0; lanes = 2
		"street": w = 8.0; lanes = 1
		"lane": w = 6.5; lanes = 1
	var e := {"a": a, "b": b, "kind": kind, "w": w, "lanes": lanes, "name": "", "bridge": kind == "bridge", "bus_lane": false}
	e.merge(props_d, true)
	edges.append(e)
	return edges.size() - 1

func _polyline(pts: Array, kind: String, extra: Dictionary = {}) -> void:
	var prev := -1
	for p in pts:
		var n := _add_node(p)
		if prev >= 0:
			_add_edge(prev, n, kind, extra)
		prev = n

func _build_arterials() -> void:
	var emb_n := [Vector2(-690, -104), Vector2(-560, -118), Vector2(-420, -92), Vector2(-300, -44), Vector2(-180, -20), Vector2(-60, -38), Vector2(60, -68), Vector2(180, -78), Vector2(300, -70), Vector2(395, -46)]
	_polyline(emb_n, "main", {"name": "Victoria Embankment"})
	var emb_s := [Vector2(-690, 16), Vector2(-560, -24), Vector2(-420, 8), Vector2(-300, 60), Vector2(-180, 80), Vector2(-60, 62), Vector2(60, 30), Vector2(180, 20), Vector2(300, 30), Vector2(372, 62), Vector2(402, 120), Vector2(408, 200), Vector2(452, 300), Vector2(580, 328), Vector2(690, 300)]
	_polyline(emb_s, "main", {"name": "Albert Embankment"})
	_polyline([Vector2(-690, -262), Vector2(-540, -280), Vector2(-380, -250), Vector2(-260, -232), Vector2(-120, -212), Vector2(-40, -212), Vector2(60, -222), Vector2(160, -202), Vector2(250, -192), Vector2(380, -212), Vector2(520, -192), Vector2(690, -202)], "main", {"name": "Oxford Row"})
	_polyline([Vector2(-690, -440), Vector2(-400, -430), Vector2(-150, -446), Vector2(100, -432), Vector2(350, -442), Vector2(690, -432)], "main", {"name": "Northern Way"})
	_polyline([Vector2(-570, 262), Vector2(-440, 242), Vector2(-300, 272), Vector2(-170, 252), Vector2(-40, 262), Vector2(80, 272), Vector2(220, 248), Vector2(300, 242)], "main", {"name": "Old Kent Road", "bus_lane": true})
	_polyline([Vector2(-570, 432), Vector2(-420, 422), Vector2(-150, 442), Vector2(100, 422), Vector2(290, 432), Vector2(450, 470), Vector2(690, 470)], "main", {"name": "Peckham High Street"})
	# north-south
	_polyline([Vector2(-560, -118), Vector2(-540, -280), Vector2(-560, -440)], "main", {"name": "Earls Court Road"})
	_polyline([Vector2(-300, -44), Vector2(-262, -232), Vector2(-300, -440)], "main", {"name": "Edgware Road"})
	_polyline([Vector2(-60, -38), Vector2(-40, -212), Vector2(-60, -330), Vector2(-50, -446)], "main", {"name": "Charing Way"})
	_polyline([Vector2(180, -78), Vector2(160, -202), Vector2(150, -330), Vector2(160, -432)], "main", {"name": "Bishopsgate"})
	_polyline([Vector2(395, -46), Vector2(380, -212), Vector2(400, -442)], "main", {"name": "Kingsland Road"})
	_polyline([Vector2(520, -192), Vector2(560, -80), Vector2(585, 40), Vector2(600, 150), Vector2(545, 205)], "main", {"name": "Westferry Road"})
	_polyline([Vector2(-420, 8), Vector2(-440, 242), Vector2(-420, 422)], "main", {"name": "Clapham Road"})
	_polyline([Vector2(-180, 80), Vector2(-170, 252), Vector2(-150, 442)], "main", {"name": "Brixton Road", "bus_lane": true})
	_polyline([Vector2(60, 30), Vector2(80, 272), Vector2(100, 422)], "main", {"name": "Walworth Road"})
	_polyline([Vector2(180, 20), Vector2(220, 130), Vector2(300, 242), Vector2(290, 432)], "main", {"name": "Tower Bridge Road"})
	_polyline([Vector2(545, 322), Vector2(560, 470)], "main", {"name": "Silvertown Way"})
	_polyline([Vector2(-570, 262), Vector2(-640, 276)], "street", {"name": "Wandle Approach"})
	# bridges
	_polyline([Vector2(-420, -92), Vector2(-420, 8)], "bridge", {"name": "Hammer Bridge"})
	_polyline([Vector2(-180, -20), Vector2(-180, 80)], "bridge", {"name": "Kingsway Bridge"})
	_polyline([Vector2(180, -78), Vector2(180, 20)], "bridge", {"name": "Bascule Bridge"})
	_polyline([Vector2(545, 205), Vector2(545, 322)], "bridge", {"name": "Isle Bridge"})
	# a curved West London crescent
	var cres := []
	for i in 9:
		var a := lerpf(PI * 0.15, PI * 0.85, i / 8.0)
		cres.append(Vector2(-610, -340) + Vector2(cos(a) * 70, -sin(a) * 45))
	_polyline(cres, "street", {"name": "Royal Crescent"})

func _build_local_streets() -> void:
	# per-district organic street patterns
	var specs := [
		{"d": "south", "rect": Rect2(-690, 60, 990, 430), "sp": Vector2(72, 60), "rot": 0.21, "jit": 12.0, "p": 0.86},
		{"d": "central", "rect": Rect2(-255, -325, 450, 300), "sp": Vector2(58, 52), "rot": -0.14, "jit": 10.0, "p": 0.9},
		{"d": "west", "rect": Rect2(-690, -495, 430, 400), "sp": Vector2(92, 76), "rot": 0.08, "jit": 12.0, "p": 0.75},
		{"d": "north", "rect": Rect2(-255, -495, 450, 165), "sp": Vector2(84, 70), "rot": 0.3, "jit": 14.0, "p": 0.78},
		{"d": "east", "rect": Rect2(200, -495, 495, 420), "sp": Vector2(70, 62), "rot": -0.26, "jit": 12.0, "p": 0.8},
		{"d": "canary", "rect": Rect2(478, -55, 200, 280), "sp": Vector2(78, 70), "rot": 0.0, "jit": 3.0, "p": 0.85},
		{"d": "docklands", "rect": Rect2(310, 70, 385, 425), "sp": Vector2(104, 92), "rot": 0.05, "jit": 10.0, "p": 0.7},
	]
	for s in specs:
		var r: Rect2 = s.rect
		var sp: Vector2 = s.sp
		var basis := Transform2D(s.rot, Vector2.ZERO)
		var c := r.get_center()
		var span := maxf(r.size.x, r.size.y) * 0.75
		var nx := int(span * 2.0 / sp.x) + 1
		var nz := int(span * 2.0 / sp.y) + 1
		var grid := {}
		for i in nx:
			for j in nz:
				var lp := Vector2(-span + i * sp.x, -span + j * sp.y)
				var jit: float = s.jit
				var p: Vector2 = c + basis * lp + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * jit
				if not r.has_point(p):
					continue
				if district_at2(p) != s.d:
					continue
				if in_river(p, 8.0) or in_park(p) or not in_zone(p, 6.0).is_empty():
					continue
				grid[Vector2i(i, j)] = _add_node(p)
		for k in grid.keys():
			var n: int = grid[k]
			for off in [Vector2i(1, 0), Vector2i(0, 1)]:
				var k2: Vector2i = k + off
				if grid.has(k2) and rng.randf() < s.p:
					var kind := "street" if rng.randf() < 0.85 else "lane"
					_add_edge(n, grid[k2], kind, {"district": s.d})
			# occasional diagonal for irregularity
			var kd: Vector2i = k + Vector2i(1, 1)
			if grid.has(kd) and rng.randf() < 0.08:
				_add_edge(n, grid[kd], "lane", {"district": s.d})

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _seg_t(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return 0.0
	return clampf((p - a).dot(ab) / l2, 0.0, 1.0)

func _planarize() -> void:
	var splits := {}  # edge index -> Array of [t, node]
	var n := edges.size()
	for i in n:
		var ei: Dictionary = edges[i]
		var a1: Vector2 = nodes[ei.a]; var b1: Vector2 = nodes[ei.b]
		var mn1 := Vector2(minf(a1.x, b1.x), minf(a1.y, b1.y))
		var mx1 := Vector2(maxf(a1.x, b1.x), maxf(a1.y, b1.y))
		for j in range(i + 1, n):
			var ej: Dictionary = edges[j]
			if ej.a == ei.a or ej.a == ei.b or ej.b == ei.a or ej.b == ei.b:
				continue
			var a2: Vector2 = nodes[ej.a]; var b2: Vector2 = nodes[ej.b]
			if maxf(a2.x, b2.x) < mn1.x or minf(a2.x, b2.x) > mx1.x or maxf(a2.y, b2.y) < mn1.y or minf(a2.y, b2.y) > mx1.y:
				continue
			var hit = Geometry2D.segment_intersects_segment(a1, b1, a2, b2)
			if hit == null:
				continue
			var hp: Vector2 = hit
			if ei.bridge != ej.bridge:
				continue  # bridges pass over embankment intersections cleanly at ends only
			var nn := _add_node(hp)
			if not splits.has(i): splits[i] = []
			if not splits.has(j): splits[j] = []
			splits[i].append([_seg_t(hp, a1, b1), nn])
			splits[j].append([_seg_t(hp, a2, b2), nn])
	var new_edges := []
	for i in n:
		var e: Dictionary = edges[i]
		if not splits.has(i):
			new_edges.append(e)
			continue
		var lst: Array = splits[i]
		lst.sort_custom(func(x, y): return x[0] < y[0])
		var prev: int = e.a
		for s in lst:
			var ne := e.duplicate()
			ne.a = prev; ne.b = s[1]
			new_edges.append(ne)
			prev = s[1]
		var last := e.duplicate()
		last.a = prev; last.b = e.b
		new_edges.append(last)
	edges = new_edges

func _priority(n: int) -> int:
	# arterial nodes win merges
	var p := 0
	for e in edges:
		if e.a == n or e.b == n:
			if e.kind == "main" or e.kind == "bridge":
				p = 2
			elif p == 0:
				p = 1
	return p

func _merge_close_nodes(dist: float) -> void:
	var parent := range(nodes.size())
	var prio := []
	prio.resize(nodes.size())
	prio.fill(0)
	for e in edges:
		var pv := 2 if (e.kind == "main" or e.kind == "bridge") else 1
		prio[e.a] = maxi(prio[e.a], pv)
		prio[e.b] = maxi(prio[e.b], pv)
	var cell := {}
	for i in nodes.size():
		var k := Vector2i(floori(nodes[i].x / dist), floori(nodes[i].y / dist))
		if not cell.has(k): cell[k] = []
		cell[k].append(i)
	var find := func(x: int) -> int:
		while parent[x] != x:
			x = parent[x]
		return x
	for i in nodes.size():
		var k := Vector2i(floori(nodes[i].x / dist), floori(nodes[i].y / dist))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var kk := k + Vector2i(dx, dz)
				if not cell.has(kk):
					continue
				for j in cell[kk]:
					if j <= i:
						continue
					if nodes[i].distance_to(nodes[j]) < dist:
						var ri: int = find.call(i)
						var rj: int = find.call(j)
						if ri == rj:
							continue
						if prio[rj] > prio[ri]:
							parent[ri] = rj
						else:
							parent[rj] = ri
	var out := []
	var seen := {}
	for e in edges:
		var a: int = find.call(e.a)
		var b: int = find.call(e.b)
		if a == b:
			continue
		var key := Vector2i(mini(a, b), maxi(a, b))
		if seen.has(key):
			var prev: Dictionary = out[seen[key]]
			if e.kind == "main" and prev.kind != "main" and prev.kind != "bridge":
				out[seen[key]] = e
				e.a = a; e.b = b
			continue
		e.a = a; e.b = b
		seen[key] = out.size()
		out.append(e)
	edges = out

func _snap_nodes_to_edges(max_d: float) -> void:
	# T-junctions: move a node lying close to another edge's interior onto it
	# and split that edge, so streets join arterials instead of stopping short.
	var deg := {}
	for e in edges:
		deg[e.a] = deg.get(e.a, 0) + 1
		deg[e.b] = deg.get(e.b, 0) + 1
	for n in deg.keys():
		var p: Vector2 = nodes[n]
		var best := -1
		var bd := max_d
		var bt := 0.0
		for i in edges.size():
			var e: Dictionary = edges[i]
			if e.a == n or e.b == n or e.bridge:
				continue
			var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
			var t := _seg_t(p, a, b)
			if t < 0.08 or t > 0.92:
				continue
			var ew: float = e.w
			var d := p.distance_to(a.lerp(b, t)) - ew * 0.5
			if d < bd:
				bd = d; best = i; bt = t
		if best < 0:
			continue
		var e2: Dictionary = edges[best]
		nodes[n] = nodes[e2.a].lerp(nodes[e2.b], bt)
		var ne: Dictionary = e2.duplicate()
		ne.a = n
		e2.b = n
		edges.append(ne)

func _remove_overlapping_streets() -> void:
	# drop local streets running nearly parallel and very close to another road
	var keep := []
	for i in edges.size():
		var e: Dictionary = edges[i]
		if e.kind == "main" or e.kind == "bridge":
			keep.append(e)
			continue
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var mid := (a + b) * 0.5
		var dir := (b - a).normalized()
		var bad := false
		for j in edges.size():
			if j == i:
				continue
			var o: Dictionary = edges[j]
			if o.a == e.a or o.a == e.b or o.b == e.a or o.b == e.b:
				# share node: reject if almost same direction (duplicated spur)
				var oa: Vector2 = nodes[o.a]; var ob: Vector2 = nodes[o.b]
				var od := (ob - oa).normalized()
				if absf(dir.dot(od)) > 0.97 and o.a != e.a and o.b != e.b and false:
					bad = true
				continue
			var oa2: Vector2 = nodes[o.a]; var ob2: Vector2 = nodes[o.b]
			var dd := _seg_dist(mid, oa2, ob2)
			if dd < (o.w + e.w) * 0.5 + 16.0:
				var od2 := (ob2 - oa2).normalized()
				if absf(dir.dot(od2)) > 0.85:
					bad = true
					break
			if _seg_dist(a, oa2, ob2) < (o.w * 0.5 + 3.0) or _seg_dist(b, oa2, ob2) < (o.w * 0.5 + 3.0):
				bad = true
				break
		if not bad:
			keep.append(e)
	edges = keep

func _remove_short_edges(min_len: float) -> void:
	var out := []
	for e in edges:
		if nodes[e.a].distance_to(nodes[e.b]) >= min_len or e.kind == "bridge":
			out.append(e)
	edges = out

func _remove_river_crossings() -> void:
	var out := []
	for e in edges:
		if e.bridge:
			out.append(e)
			continue
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var ok := true
		for k in 11:
			var p := a.lerp(b, k / 10.0)
			if in_river(p, e.w * 0.5 + 2.0):
				ok = false
				break
			var z := in_zone(p, e.w * 0.5)
			if not z.is_empty() and e.kind != "main":
				ok = false
				break
		if ok:
			out.append(e)
	edges = out

func _keep_largest_component() -> void:
	var adj := {}
	for i in edges.size():
		var e: Dictionary = edges[i]
		if not adj.has(e.a): adj[e.a] = []
		if not adj.has(e.b): adj[e.b] = []
		adj[e.a].append(e.b)
		adj[e.b].append(e.a)
	var comp := {}
	var best_id := -1
	var best_size := 0
	var cid := 0
	for start in adj.keys():
		if comp.has(start):
			continue
		var stack := [start]
		comp[start] = cid
		var size := 0
		while not stack.is_empty():
			var x = stack.pop_back()
			size += 1
			for y in adj[x]:
				if not comp.has(y):
					comp[y] = cid
					stack.append(y)
		if size > best_size:
			best_size = size
			best_id = cid
		cid += 1
	var out := []
	for e in edges:
		if comp.get(e.a, -1) == best_id:
			out.append(e)
	edges = out

func _finalize_nodes() -> void:
	# compact node list
	var used := {}
	for e in edges:
		used[e.a] = true
		used[e.b] = true
	var remap := {}
	var new_nodes: Array[Vector2] = []
	for i in nodes.size():
		if used.has(i):
			remap[i] = new_nodes.size()
			new_nodes.append(nodes[i])
	nodes = new_nodes
	node_edges = []
	node_info = []
	for i in nodes.size():
		node_edges.append([])
		node_info.append({"roundabout": false, "radius": 6.0, "lights": false, "name": ""})
	for i in edges.size():
		var e: Dictionary = edges[i]
		e.a = remap[e.a]; e.b = remap[e.b]
		e["len"] = nodes[e.a].distance_to(nodes[e.b])
		node_edges[e.a].append(i)
		node_edges[e.b].append(i)
	for i in nodes.size():
		var r := 4.0
		var mains := 0
		for ei in node_edges[i]:
			r = maxf(r, edges[ei].w * 0.5 + 2.0)
			if edges[ei].kind == "main":
				mains += 1
		node_info[i].radius = r
		var deg: int = node_edges[i].size()
		if deg >= 3 and mains >= 2:
			node_info[i].lights = true
		elif deg >= 4:
			node_info[i].lights = true
	# roundabouts at chosen locations
	for want in [Vector2(-170, 252), Vector2(380, -212), Vector2(-540, -280), Vector2(585, 40)]:
		var n := nearest_node(want)
		if n >= 0 and nodes[n].distance_to(want) < 30 and node_edges[n].size() >= 3:
			node_info[n].roundabout = true
			node_info[n].lights = false
			node_info[n].radius = 17.0
			node_info[n].name = "Roundabout"
	for i in nodes.size():
		if node_info[i].lights:
			junction_lights.append(i)

func nearest_node(p: Vector2) -> int:
	var best := -1
	var bd := 1e9
	for i in nodes.size():
		var d := nodes[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best

func _build_edge_grid() -> void:
	edge_grid.clear()
	for i in edges.size():
		var e: Dictionary = edges[i]
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var steps := int(ceil(a.distance_to(b) / (EGRID * 0.5))) + 1
		var seen := {}
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			var kk := Vector2i(floori(p.x / EGRID), floori(p.y / EGRID))
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var c := kk + Vector2i(dx, dz)
					if seen.has(c):
						continue
					seen[c] = true
					if not edge_grid.has(c): edge_grid[c] = []
					edge_grid[c].append(i)

func edges_near(p: Vector2) -> Array:
	return edge_grid.get(Vector2i(floori(p.x / EGRID), floori(p.y / EGRID)), [])

## Nearest road edge info: {edge, t, point:Vector2, dist}
func nearest_road(p: Vector2) -> Dictionary:
	var best := {"edge": -1, "dist": 1e9, "t": 0.0, "point": p}
	var cand := edges_near(p)
	if cand.is_empty():
		cand = range(edges.size())
	for i in cand:
		var e: Dictionary = edges[i]
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var t := _seg_t(p, a, b)
		var q := a.lerp(b, t)
		var d := q.distance_to(p)
		if d < best.dist:
			best = {"edge": i, "dist": d, "t": t, "point": q}
	return best

func road_clearance(p: Vector2, ignore_edge: int = -1) -> float:
	## distance from p to nearest road surface edge (negative if on road)
	var best := 1e9
	for i in edges_near(p):
		if i == ignore_edge:
			continue
		var e: Dictionary = edges[i]
		best = minf(best, _seg_dist(p, nodes[e.a], nodes[e.b]) - e.w * 0.5)
	for n in _nodes_near(p, 40.0):
		best = minf(best, p.distance_to(nodes[n]) - node_info[n].radius)
	return best

func _nodes_near(p: Vector2, r: float) -> Array:
	var out := []
	for i in edges_near(p):
		var e: Dictionary = edges[i]
		if nodes[e.a].distance_to(p) < r: out.append(e.a)
		if nodes[e.b].distance_to(p) < r: out.append(e.b)
	return out

func _name_streets() -> void:
	# group main roads keep names; streets get random London-style names
	var used := {}
	for e in edges:
		if e.name == "":
			var nm := ""
			for _t in 6:
				nm = STREET_A[rng.randi() % STREET_A.size()] + " " + STREET_B[rng.randi() % STREET_B.size()]
				if not used.has(nm):
					break
			used[nm] = true
			e.name = nm

func street_name_at(p: Vector3) -> String:
	var r := nearest_road(Vector2(p.x, p.z))
	if r.edge >= 0 and r.dist < 30:
		return edges[r.edge].name
	return ""

# ============================================================== sites
func _reserve_sites() -> void:
	# id, desired pos, width, depth, kind, district-specific style
	var list := [
		["player_flat", Vector2(-112, 186), 16, 12, "flat"],
		["shop_south", Vector2(-60, 300), 12, 12, "corner_shop"],
		["shop_east", Vector2(300, -260), 12, 12, "corner_shop"],
		["shop_north", Vector2(-120, -360), 12, 12, "corner_shop"],
		["shop_west", Vector2(-450, -310), 12, 12, "corner_shop"],
		["clothes_shop", Vector2(-10, -260), 14, 12, "clothes"],
		["hardware_shop", Vector2(-250, 330), 12, 12, "hardware"],
		["pub_south", Vector2(-230, 200), 14, 12, "pub"],
		["pub_central", Vector2(40, -270), 14, 12, "pub"],
		["nightclub", Vector2(300, -160), 22, 18, "nightclub"],
		["bank", Vector2(-80, -250), 22, 16, "bank"],
		["jewellers", Vector2(90, -235), 14, 12, "jewellers"],
		["police_south", Vector2(-20, 220), 26, 18, "police"],
		["police_central", Vector2(-160, -270), 26, 18, "police"],
		["hospital", Vector2(-330, -110), 34, 22, "hospital"],
		["torque_lab", Vector2(-300, 280), 22, 18, "customs"],
		["kwik_fix", Vector2(350, -330), 18, 16, "respray"],
		["dealer_south", Vector2(-380, 360), 30, 20, "dealer"],
		["dealer_west", Vector2(-620, -200), 30, 20, "dealer"],
		["dealer_docks", Vector2(420, 200), 30, 20, "dealer"],
		["chop_shop", Vector2(470, -150), 18, 16, "chop"],
		["scrapyard", Vector2(380, 420), 40, 30, "scrap"],
		["impound", Vector2(470, 380), 34, 26, "impound"],
		["gang_borough", Vector2(-80, 380), 20, 16, "hangout"],
		["gang_docklands", Vector2(520, 420), 30, 22, "warehouse_site"],
		["gang_motorclub", Vector2(260, -380), 22, 18, "garage_site"],
		["gang_night", Vector2(380, -280), 16, 14, "hangout"],
		["gang_consortium", Vector2(640, -10), 24, 20, "tower_lobby"],
		["gang_independent", Vector2(-190, -150), 14, 12, "pub"],
		["taxi_rank", Vector2(20, -170), 22, 14, "depot"],
		["bus_depot", Vector2(-480, 180), 34, 24, "depot"],
		["parcel_depot", Vector2(330, 130), 30, 22, "depot"],
		["haulage_yard", Vector2(650, 300), 34, 24, "depot"],
		["recovery_depot", Vector2(150, 360), 26, 20, "depot"],
		["security_firm", Vector2(520, -90), 18, 14, "office_site"],
		["gunsmith", Vector2(250, -60), 12, 10, "hangout"],
		["restaurant", Vector2(-330, -300), 14, 12, "restaurant"],
		["hotel", Vector2(-20, -100), 22, 18, "hotel"],
		["warehouse_east", Vector2(330, -440), 30, 22, "warehouse_site"],
		["lockup_south", Vector2(-180, 330), 14, 10, "lockup"],
		["lockup_north", Vector2(60, -380), 14, 10, "lockup"],
		["flat_north", Vector2(-20, -470), 14, 12, "flat"],
		["house_south", Vector2(-560, 200), 12, 12, "house"],
		["house_north", Vector2(110, -470), 12, 12, "house"],
		["lux_apartment", Vector2(-400, -400), 20, 16, "apartment"],
		["penthouse", Vector2(520, 110), 24, 22, "apartment"],
		["mansion", Vector2(-650, -460), 26, 22, "mansion"],
		["commercial_tower", Vector2(620, 180), 26, 24, "office_site"],
		["clothes_shop_west", Vector2(-480, -100), 14, 12, "clothes"],
		["shop_docks", Vector2(380, 300), 12, 12, "corner_shop"],
	]
	for s in list:
		_reserve(s[0], s[1], s[2], s[3], s[4])

func _reserve(id: String, want: Vector2, w: float, d: float, kind: String) -> void:
	for probe in [Vector2.ZERO, Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40), Vector2(60, 60), Vector2(-60, -60), Vector2(60, -60), Vector2(-60, 60)]:
		if _reserve_try(id, want + probe, w, d, kind):
			return
	push_warning("Could not reserve site " + id)

func _reserve_try(id: String, want: Vector2, w: float, d: float, kind: String) -> bool:
	var r := nearest_road(want)
	if r.edge < 0:
		return false
	var e: Dictionary = edges[r.edge]
	if e.bridge:
		return false
	var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
	var dir := (b - a).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var side := 1.0 if (want - r.point).dot(perp) >= 0 else -1.0
	var L: float = e.len
	var t0: float = r.t * L
	var setback: float = e.w * 0.5 + PAVE + 0.6
	for attempt in 24:
		var off := (attempt / 2) * 6.0 * (1 if attempt % 2 == 0 else -1)
		for sd in [side, -side]:
			var t := clampf(t0 + off, node_info[e.a].radius + w * 0.5 + 4, L - node_info[e.b].radius - w * 0.5 - 4)
			var pp: Vector2 = sd * perp
			if t < node_info[e.a].radius + w * 0.5 + 3.0 or t > L - node_info[e.b].radius - w * 0.5 - 3.0:
				continue
			var c := a + dir * t + pp * (setback + d * 0.5)
			if _plot_ok(c, w, d, dir, pp, r.edge):
				var front := -pp
				var bld := _make_building(c, w, d, front, kind, district_at2(c))
				bld.site = id
				buildings.append(bld)
				_bgrid_add(buildings.size() - 1)
				var door := c + front * (d * 0.5 + 1.2)
				sites[id] = {"id": id, "kind": kind, "pos": Vector3(c.x, 0, c.y), "door": Vector3(door.x, 0.12, door.y),
					"front": Vector3(front.x, 0, front.y), "yaw": atan2(front.x, front.y), "w": w, "d": d,
					"building": buildings.size() - 1, "street": e.name, "district": district_at2(c),
					"curb": Vector3(c.x + front.x * (d * 0.5 + PAVE + 2.2), 0.3, c.y + front.y * (d * 0.5 + PAVE + 2.2))}
				return true
	return false

# ============================================================== buildings
func _obb_overlap(c1: Vector2, h1: Vector2, ax1: Vector2, c2: Vector2, h2: Vector2, ax2: Vector2) -> bool:
	# 2D separating axis test, ax = unit x-axis of each box; y-axis perpendicular
	var axes := [ax1, Vector2(-ax1.y, ax1.x), ax2, Vector2(-ax2.y, ax2.x)]
	var d := c2 - c1
	var a1x := ax1 * h1.x; var a1y := Vector2(-ax1.y, ax1.x) * h1.y
	var a2x := ax2 * h2.x; var a2y := Vector2(-ax2.y, ax2.x) * h2.y
	for ax in axes:
		var r1 := absf(a1x.dot(ax)) + absf(a1y.dot(ax))
		var r2 := absf(a2x.dot(ax)) + absf(a2y.dot(ax))
		if absf(d.dot(ax)) > r1 + r2:
			return false
	return true

func _bgrid_add(i: int) -> void:
	var b: Dictionary = buildings[i]
	var r := maxf(b.w, b.d) * 0.75
	var c: Vector2 = b.p
	for x in range(floori((c.x - r) / 40.0), floori((c.x + r) / 40.0) + 1):
		for z in range(floori((c.y - r) / 40.0), floori((c.y + r) / 40.0) + 1):
			var k := Vector2i(x, z)
			if not bgrid.has(k): bgrid[k] = []
			bgrid[k].append(i)

func _plot_ok(c: Vector2, w: float, d: float, dir: Vector2, perp: Vector2, own_edge: int) -> bool:
	var hw := w * 0.5; var hd := d * 0.5
	var pts := [c, c + dir * hw + perp * hd, c - dir * hw + perp * hd, c + dir * hw - perp * hd, c - dir * hw - perp * hd,
		c + perp * hd, c - perp * hd, c + dir * hw, c - dir * hw]
	for p in pts:
		if p.x < MIN_X + 5 or p.x > MAX_X - 5 or p.y < MIN_Z + 5 or p.y > MAX_Z - 5:
			return false
		if in_river(p, 6.0) or in_park(p):
			return false
		if not in_zone(p, 3.0).is_empty():
			return false
		if road_clearance(p) < PAVE + 0.3:
			return false
		if _seg_poly_dist(p, viaduct) < 9.0:
			return false
	var k := Vector2i(floori(c.x / 40.0), floori(c.y / 40.0))
	var checked := {}
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for bi in bgrid.get(k + Vector2i(dx, dz), []):
				if checked.has(bi):
					continue
				checked[bi] = true
				var o: Dictionary = buildings[bi]
				var oax := Vector2(o.front.y, -o.front.x)
				if _obb_overlap(c, Vector2(hw + 0.3, hd + 0.3), dir, o.p, Vector2(o.w * 0.5, o.d * 0.5), oax):
					return false
	return true

func _seg_poly_dist(p: Vector2, poly: PackedVector2Array) -> float:
	var best := 1e9
	for i in poly.size() - 1:
		best = minf(best, _seg_dist(p, poly[i], poly[i + 1]))
	return best

func _make_building(c: Vector2, w: float, d: float, front: Vector2, style: String, district: String) -> Dictionary:
	var floors := 3
	var fh := 3.0
	match style:
		"terrace": floors = rng.randi_range(2, 3)
		"terrace_shop", "victorian_shop": floors = rng.randi_range(3, 4)
		"council_block": floors = rng.randi_range(5, 8)
		"council_tower": floors = rng.randi_range(12, 20)
		"townhouse": floors = rng.randi_range(4, 5)
		"mansion": floors = 3
		"office": floors = rng.randi_range(5, 8); fh = 3.4
		"office_tall": floors = rng.randi_range(9, 16); fh = 3.4
		"pub": floors = 3
		"warehouse", "warehouse_site", "scrap", "impound", "depot", "garage_site": floors = 2; fh = 4.0
		"glass_tower": floors = rng.randi_range(14, 28); fh = 3.6
		"skyscraper": floors = rng.randi_range(30, 50); fh = 3.6
		"apartment": floors = rng.randi_range(8, 14)
		"modern_flats": floors = rng.randi_range(5, 9)
		"industrial": floors = 1; fh = 7.0
		"church": floors = 3; fh = 4.0
		"tower_lobby": floors = 34; fh = 3.6
		"office_site": floors = 10; fh = 3.4
		"hotel": floors = 7
		"police": floors = 3
		"hospital": floors = 5
		"bank": floors = 4; fh = 3.6
		"flat": floors = 4
		"house": floors = 2
		"nightclub": floors = 2; fh = 4.0
		"dealer", "customs", "respray", "chop": floors = 1; fh = 6.0
		"lockup": floors = 1; fh = 3.2
		_: floors = 2
	return {"p": c, "w": w, "d": d, "front": front, "style": style, "district": district,
		"floors": floors, "fh": fh, "h": floors * fh, "seed": rng.randi(), "site": "",
		"chunk": chunk_of2(c)}

func _pick_style(district: String, kind: String) -> Array:
	# returns [style, width_min, width_max, depth_min, depth_max, gap]
	var r := rng.randf()
	match district:
		"south":
			if kind == "main":
				if r < 0.55: return ["terrace_shop", 6.0, 8.0, 10.0, 13.0, 0.0]
				if r < 0.8: return ["council_block", 24.0, 36.0, 11.0, 14.0, 6.0]
				return ["pub", 12.0, 14.0, 11.0, 13.0, 2.0] if r < 0.85 else ["council_tower", 16.0, 20.0, 16.0, 20.0, 8.0]
			if r < 0.7: return ["terrace", 5.0, 6.0, 9.0, 11.0, 0.0]
			if r < 0.9: return ["council_block", 22.0, 34.0, 11.0, 13.0, 6.0]
			return ["council_tower", 16.0, 20.0, 16.0, 20.0, 10.0]
		"central":
			if kind == "main":
				if r < 0.5: return ["victorian_shop", 8.0, 12.0, 12.0, 16.0, 0.0]
				if r < 0.85: return ["office", 18.0, 28.0, 14.0, 20.0, 0.0]
				return ["office_tall", 20.0, 26.0, 18.0, 22.0, 4.0]
			if r < 0.45: return ["victorian_shop", 7.0, 10.0, 11.0, 14.0, 0.0]
			if r < 0.85: return ["office", 14.0, 22.0, 12.0, 18.0, 0.0]
			return ["church", 14.0, 16.0, 22.0, 26.0, 4.0] if r < 0.88 else ["pub", 12.0, 14.0, 11.0, 13.0, 1.0]
		"west":
			if kind == "main":
				if r < 0.6: return ["townhouse", 7.0, 9.0, 12.0, 15.0, 0.0]
				return ["victorian_shop", 8.0, 11.0, 12.0, 14.0, 0.0]
			if r < 0.8: return ["townhouse", 7.0, 9.0, 12.0, 15.0, 0.0]
			return ["mansion", 18.0, 24.0, 16.0, 20.0, 8.0]
		"north":
			if kind == "main":
				if r < 0.6: return ["terrace_shop", 6.0, 8.0, 10.0, 13.0, 0.0]
				return ["modern_flats", 20.0, 30.0, 12.0, 16.0, 4.0]
			if r < 0.8: return ["terrace", 5.5, 6.5, 9.0, 12.0, 0.0]
			return ["modern_flats", 18.0, 26.0, 12.0, 15.0, 6.0]
		"east":
			if kind == "main":
				if r < 0.45: return ["terrace_shop", 6.0, 9.0, 10.0, 13.0, 0.0]
				if r < 0.8: return ["warehouse", 20.0, 32.0, 18.0, 26.0, 3.0]
				return ["council_tower", 16.0, 20.0, 16.0, 20.0, 8.0]
			if r < 0.4: return ["terrace", 5.0, 6.0, 9.0, 11.0, 0.0]
			if r < 0.75: return ["warehouse", 18.0, 28.0, 16.0, 24.0, 3.0]
			return ["modern_flats", 18.0, 26.0, 12.0, 15.0, 5.0]
		"canary":
			if r < 0.55: return ["glass_tower", 24.0, 32.0, 22.0, 30.0, 8.0]
			if r < 0.85: return ["skyscraper", 26.0, 32.0, 26.0, 32.0, 10.0]
			return ["apartment", 22.0, 28.0, 18.0, 22.0, 6.0]
		"docklands":
			if r < 0.55: return ["warehouse", 26.0, 40.0, 20.0, 30.0, 5.0]
			if r < 0.8: return ["industrial", 26.0, 38.0, 22.0, 30.0, 6.0]
			return ["modern_flats", 20.0, 28.0, 14.0, 18.0, 6.0]
	return ["terrace", 5.0, 6.0, 9.0, 11.0, 0.0]

func _place_buildings() -> void:
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		if e.bridge:
			continue
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var L: float = e.len
		var dir := (b - a) / L
		for side in [1.0, -1.0]:
			var perp: Vector2 = Vector2(-dir.y, dir.x) * side
			var t: float = node_info[e.a].radius + PAVE + 1.0
			var t_end: float = L - node_info[e.b].radius - PAVE - 1.0
			var dist := district_at2(a.lerp(b, 0.5) + perp * 20.0)
			var setback: float = e.w * 0.5 + PAVE + 0.4
			var guard := 0
			while t < t_end and guard < 60:
				guard += 1
				var st := _pick_style(dist, e.kind)
				var w := rng.randf_range(st[1], st[2])
				var d := rng.randf_range(st[3], st[4])
				if t + w > t_end:
					if t_end - t > 5.0 and (st[0] == "terrace" or st[0] == "terrace_shop" or st[0] == "victorian_shop" or st[0] == "townhouse"):
						w = t_end - t
					else:
						break
				var placed := false
				for shrink in [1.0, 0.7, 0.5]:
					var dd: float = maxf(6.0, d * shrink)
					var c := a + dir * (t + w * 0.5) + perp * (setback + dd * 0.5)
					if _plot_ok(c, w, dd, dir, perp, ei):
						var bld := _make_building(c, w, dd, -perp, st[0], dist)
						buildings.append(bld)
						_bgrid_add(buildings.size() - 1)
						t += w + st[5]
						placed = true
						break
				if not placed:
					t += 2.0

# ============================================================== props
func _prop(t: String, p: Vector3, r: float = 0.0, extra: Dictionary = {}) -> void:
	var d := {"t": t, "p": p, "r": r, "chunk": chunk_of(p)}
	d.merge(extra)
	props.append(d)

func _place_props() -> void:
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		var a: Vector2 = nodes[e.a]; var b: Vector2 = nodes[e.b]
		var L: float = e.len
		var dir := (b - a) / L
		var perp := Vector2(-dir.y, dir.x)
		var yaw := atan2(dir.x, dir.y)
		if e.bridge:
			var lamp_t := 10.0
			while lamp_t < L - 5:
				for s in [1.0, -1.0]:
					var lp: Vector2 = a + dir * lamp_t + perp * s * (e.w * 0.5 + 1.0)
					_prop("lamp", Vector3(lp.x, 0.0, lp.y), atan2(perp.x * s, perp.y * s))
				lamp_t += 22.0
			continue
		var t: float = node_info[e.a].radius + 6.0
		var t_end: float = L - node_info[e.b].radius - 4.0
		var spacing := 26.0 if e.kind == "main" else 34.0
		var dist := district_at2(a.lerp(b, 0.5))
		var k := 0
		while t < t_end:
			for s in [1.0, -1.0]:
				var pp: Vector2 = perp * s
				var kerb_off: float = e.w * 0.5 + 0.6
				var p: Vector2 = a + dir * t + pp * kerb_off
				var p3 := Vector3(p.x, 0.12, p.y)
				var face := atan2(pp.x, pp.y)
				if road_clearance(p, ei) < 0.5:
					continue
				if (k + (1 if s > 0 else 0)) % 2 == 0:
					_prop("lamp", p3, face)
				else:
					var r := rng.randf()
					var inner: Vector2 = a + dir * (t + 4.0) + pp * (e.w * 0.5 + PAVE - 0.8)
					var i3 := Vector3(inner.x, 0.12, inner.y)
					if road_clearance(inner, ei) < 0.5:
						continue
					if dist in ["west", "north", "south"] and r < 0.45:
						_prop("tree", i3, rng.randf() * TAU)
					elif r < 0.53:
						_prop("phone_box", i3, face)
					elif r < 0.62:
						_prop("post_box", i3, face)
					elif r < 0.72:
						_prop("bin", i3, face)
					elif r < 0.8:
						_prop("bench", i3, face + PI)
					elif r < 0.86 and e.kind == "main":
						_prop("bus_stop", i3, face + PI)
					elif r < 0.9:
						_prop("bollard", p3, face)
			t += spacing
			k += 1
		# zebra crossing mid-street on some streets
		if e.kind != "main" and L > 60 and rng.randf() < 0.18:
			var zc := a + dir * (L * 0.5)
			_prop("zebra", Vector3(zc.x, 0.04, zc.y), yaw, {"w": e.w})
			for s in [1.0, -1.0]:
				var bp: Vector2 = zc + perp * s * (e.w * 0.5 + 0.5)
				_prop("belisha", Vector3(bp.x, 0.12, bp.y), yaw)
	# park content
	for pk in parks:
		var r: Rect2 = pk.rect
		for i in int(r.get_area() / 260.0):
			var p := Vector2(rng.randf_range(r.position.x + 4, r.end.x - 4), rng.randf_range(r.position.y + 4, r.end.y - 4))
			if road_clearance(p) > 2.0 and not in_river(p, 4):
				_prop("tree", Vector3(p.x, 0.05, p.y), rng.randf() * TAU, {"big": true})
		for i in 6:
			var p := Vector2(rng.randf_range(r.position.x + 6, r.end.x - 6), rng.randf_range(r.position.y + 6, r.end.y - 6))
			if road_clearance(p) > 2.0:
				_prop("bench", Vector3(p.x, 0.05, p.y), rng.randf() * TAU)

func _build_bus_route() -> void:
	# a loop through South & Central using main roads: pick nodes nearest waypoints
	var wps := [Vector2(-170, 252), Vector2(-180, 80), Vector2(-180, -20), Vector2(-60, -38), Vector2(-40, -212), Vector2(160, -202), Vector2(180, -78), Vector2(180, 20), Vector2(80, 272)]
	bus_route.clear()
	for w in wps:
		bus_route.append(nearest_node(w))

## Ground y at XZ (0 on land, river bed in river).
func ground_y(p: Vector2) -> float:
	if in_river(p):
		return -4.0
	return 0.0

## A random point on a road near `center` within radius range (for spawning).
func random_road_point(center: Vector2, rmin: float, rmax: float, rr: RandomNumberGenerator) -> Dictionary:
	for _i in 20:
		var a := rr.randf() * TAU
		var d := rr.randf_range(rmin, rmax)
		var p := center + Vector2(cos(a), sin(a)) * d
		var nr := nearest_road(p)
		if nr.edge >= 0 and nr.dist < 40:
			var e: Dictionary = edges[nr.edge]
			if e.bridge:
				continue
			var q: Vector2 = nr.point
			if q.distance_to(center) >= rmin * 0.8:
				return {"edge": nr.edge, "t": nr.t, "point": q}
	return {}

func edge_dir(ei: int) -> Vector2:
	var e: Dictionary = edges[ei]
	return (nodes[e.b] - nodes[e.a]).normalized()
