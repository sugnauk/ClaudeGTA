class_name CityPhysics
extends RefCounted
## Simplified static collision for the whole city, created directly through
## PhysicsServer3D (one static body per chunk, box shapes only). This avoids
## thousands of scene nodes while keeping collisions available everywhere
## traffic and police simulate.

const L_WORLD := 1
const L_VEHICLE := 2
const L_CHAR := 4
const L_DEBRIS := 8
const L_AREA := 16

var city: CityLayout
var space: RID
var bodies := {}   # chunk -> RID
var shapes: Array[RID] = []
var all_bodies: Array[RID] = []

func _init(c: CityLayout, sp: RID) -> void:
	city = c
	space = sp

func _body(ch: Vector2i) -> RID:
	if bodies.has(ch):
		return bodies[ch]
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(b, space)
	PhysicsServer3D.body_set_collision_layer(b, L_WORLD)
	PhysicsServer3D.body_set_collision_mask(b, 0)
	PhysicsServer3D.body_set_param(b, PhysicsServer3D.BODY_PARAM_FRICTION, 0.9)
	bodies[ch] = b
	all_bodies.append(b)
	return b

func add_box(xf: Transform3D, size: Vector3) -> void:
	var s := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(s, size * 0.5)
	shapes.append(s)
	var b := _body(CityLayout.chunk_of(xf.origin))
	PhysicsServer3D.body_add_shape(b, s, xf)

func build_all(builder: ChunkBuilder) -> void:
	var cr := ChunkBuilder.chunk_range()
	for cx in range(cr.position.x, cr.end.x):
		for cz in range(cr.position.y, cr.end.y):
			_ground(Vector2i(cx, cz))
	# outer boundary walls (invisible) so nothing falls off the map
	var cx2 := (CityLayout.MIN_X + CityLayout.MAX_X) * 0.5
	var cz2 := (CityLayout.MIN_Z + CityLayout.MAX_Z) * 0.5
	var wx := CityLayout.MAX_X - CityLayout.MIN_X
	var wz := CityLayout.MAX_Z - CityLayout.MIN_Z
	add_box(Transform3D(Basis(), Vector3(CityLayout.MIN_X - 1, 20, cz2)), Vector3(2, 60, wz))
	add_box(Transform3D(Basis(), Vector3(CityLayout.MAX_X + 1, 20, cz2)), Vector3(2, 60, wz))
	add_box(Transform3D(Basis(), Vector3(cx2, 20, CityLayout.MIN_Z - 1)), Vector3(wx, 60, 2))
	add_box(Transform3D(Basis(), Vector3(cx2, 20, CityLayout.MAX_Z + 1)), Vector3(wx, 60, 2))
	for b in city.buildings:
		if b.site != "":
			continue
		var xf := ChunkBuilder.building_xform(b)
		add_box(xf * Transform3D(Basis(), Vector3(0, b.h * 0.5, 0)), Vector3(b.w, b.h, b.d))
		if b.style == "council_block":
			add_box(xf * Transform3D(Basis(), Vector3(b.w * 0.5 + 1.4, b.h * 0.5, -0.5)), Vector3(2.8, b.h, 4.0))
		elif b.style == "townhouse":
			add_box(xf * Transform3D(Basis(), Vector3(-b.w * 0.5 + 1.6, 1.5, b.d * 0.5 + 2.2)), Vector3(2.4, 3.0, 0.4))
	for ei in city.edges.size():
		var e: Dictionary = city.edges[ei]
		var a: Vector2 = city.nodes[e.a]
		var dir := city.edge_dir(ei)
		var L: float = e.len
		var ra: float = city.node_info[e.a].radius
		var rb: float = city.node_info[e.b].radius
		var perp := Vector2(-dir.y, dir.x)
		var yaw := atan2(dir.x, dir.y)
		var basis := Basis(Vector3.UP, yaw)
		var n := maxi(1, int(ceil(L / 25.0)))
		for k in n:
			var s0 := maxf(L * k / n, ra)
			var s1 := minf(L * (k + 1) / n, L - rb)
			if s1 <= s0:
				continue
			var m := a + dir * ((s0 + s1) * 0.5)
			var len := s1 - s0
			if e.bridge:
				add_box(Transform3D(basis, Vector3(m.x, -0.7, m.y)), Vector3(e.w + 4.8, 1.4, len + 0.5))
				for sd in [1.0, -1.0]:
					var o: Vector2 = perp * sd * (e.w * 0.5 + 2.3)
					add_box(Transform3D(basis, Vector3(m.x + o.x, 0.65, m.y + o.y)), Vector3(0.4, 1.3, len))
			else:
				for sd in [1.0, -1.0]:
					var o: Vector2 = perp * sd * (e.w * 0.5 + CityLayout.PAVE * 0.5)
					add_box(Transform3D(basis, Vector3(m.x + o.x, ChunkBuilder.PAVE_H * 0.5, m.y + o.y)), Vector3(len, ChunkBuilder.PAVE_H, CityLayout.PAVE))
	# bridge nodes need deck under the junction disc too
	for i in city.nodes.size():
		for ei in city.node_edges[i]:
			if city.edges[ei].bridge and city.in_river(city.nodes[i], 12.0):
				var c: Vector2 = city.nodes[i]
				add_box(Transform3D(Basis(), Vector3(c.x, -0.7, c.y)), Vector3(city.node_info[i].radius * 2.0, 1.4, city.node_info[i].radius * 2.0))
				break
	for p in city.props:
		match p.t:
			"lamp", "bollard", "belisha":
				add_box(Transform3D(Basis(), p.p + Vector3(0, 1.5, 0)), Vector3(0.25, 3.0, 0.25))
			"tree":
				add_box(Transform3D(Basis(), p.p + Vector3(0, 2.0, 0)), Vector3(0.45, 4.0, 0.45) * (1.5 if p.get("big", false) else 1.0))
			"phone_box", "post_box":
				add_box(Transform3D(Basis(Vector3.UP, p.r), p.p + Vector3(0, 1.3, 0)), Vector3(1.0, 2.6, 1.0) if p.t == "phone_box" else Vector3(0.6, 1.5, 0.6))
			"bus_stop":
				add_box(Transform3D(Basis(Vector3.UP, p.r), p.p + Vector3(0, 1.25, -0.6)), Vector3(3.0, 2.5, 0.1))

func _ground(ch: Vector2i) -> void:
	var x0 := ch.x * CityLayout.CHUNK
	var z0 := ch.y * CityLayout.CHUNK
	var S := CityLayout.CHUNK
	var center := Vector2(x0 + S * 0.5, z0 + S * 0.5)
	if city.river_dist(center) > CityLayout.RIVER_W * 0.5 + S * 0.75:
		add_box(Transform3D(Basis(), Vector3(center.x, -3.0, center.y)), Vector3(S, 6.0, S))
		return
	var C := 5.0
	var n := int(S / C)
	for j in n:
		var i := 0
		while i < n:
			var w := city.in_river(Vector2(x0 + (i + 0.5) * C, z0 + (j + 0.5) * C))
			var k := i
			while k < n and city.in_river(Vector2(x0 + (k + 0.5) * C, z0 + (j + 0.5) * C)) == w:
				k += 1
			var cx := x0 + (i + k) * 0.5 * C
			var cz := z0 + (j + 0.5) * C
			if w:
				add_box(Transform3D(Basis(), Vector3(cx, -5.0, cz)), Vector3((k - i) * C, 2.0, C))
			else:
				add_box(Transform3D(Basis(), Vector3(cx, -3.0, cz)), Vector3((k - i) * C, 6.0, C))
			i = k

func free_all() -> void:
	for b in all_bodies:
		PhysicsServer3D.free_rid(b)
	for s in shapes:
		PhysicsServer3D.free_rid(s)
	all_bodies.clear()
	shapes.clear()
	bodies.clear()
