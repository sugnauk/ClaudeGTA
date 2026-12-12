class_name PrisonBuilder
extends RefCounted
## HMP Wandle — a compact, playable prison compound.

const RECT := Rect2(-700, 290, 120, 120)
var root: Node3D
var body: StaticBody3D
var main_gate: StaticBody3D
var maint_gate: StaticBody3D
var markers := {}
var vb: VoxelBuilder

const WALL := Color(0.62, 0.6, 0.56)
const FLOOR := Color(0.55, 0.56, 0.55)
const INNER := Color(0.78, 0.8, 0.76)
const BARS := Color(0.3, 0.32, 0.35)

func build(parent: Node3D) -> Node3D:
	root = Node3D.new()
	root.name = "HMP_Wandle"
	parent.add_child(root)
	body = StaticBody3D.new()
	body.collision_layer = CityPhysics.L_WORLD
	root.add_child(body)
	vb = VoxelBuilder.new(777)
	var x0 := RECT.position.x + 4
	var x1 := RECT.end.x - 4
	var z0 := RECT.position.y + 4
	var z1 := RECT.end.y - 4
	var cx := (x0 + x1) * 0.5
	# ground
	vb.box(Vector3(cx, 0.03, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.06, z1 - z0), Color(0.45, 0.45, 0.44))
	# outer wall with main gate on north side
	var gx := -640.0
	_solid(Vector3((x0 + gx - 4) * 0.5, 3.5, z0), Vector3(gx - 4 - x0, 7, 1.0), WALL)
	_solid(Vector3((gx + 4 + x1) * 0.5, 3.5, z0), Vector3(x1 - gx - 4, 7, 1.0), WALL)
	_solid(Vector3(cx, 3.5, z1), Vector3(x1 - x0, 7, 1.0), WALL)
	_solid(Vector3(x0, 3.5, (z0 + z1) * 0.5), Vector3(1.0, 7, z1 - z0), WALL)
	_solid(Vector3(x1, 3.5, (z0 + z1) * 0.5), Vector3(1.0, 7, z1 - z0), WALL)
	for x in range(int(x0), int(x1), 2):
		vb.box(Vector3(x, 7.2, z1), Vector3(0.1, 0.5, 1.2), Color(0.6, 0.6, 0.62))  # razor wire posts
	main_gate = _gate(Vector3(gx, 2.5, z0), Vector3(8, 5, 0.6))
	vb.box(Vector3(gx, 6.5, z0), Vector3(9, 1.0, 1.2), Color(0.2, 0.2, 0.25))
	var sign := Label3D.new()
	sign.text = "HMP WANDLE"
	sign.font_size = 96
	sign.pixel_size = 0.012
	sign.position = Vector3(gx, 6.5, z0 - 0.7)
	sign.rotation.y = PI
	root.add_child(sign)
	# guard towers
	for p in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		_solid(Vector3(p.x, 5, p.y), Vector3(3, 10, 3), WALL.darkened(0.1))
		vb.box(Vector3(p.x, 11, p.y), Vector3(4, 2, 4), Color(0.2, 0.25, 0.3, 0.8))
		vb.box(Vector3(p.x, 12.2, p.y), Vector3(4.4, 0.4, 4.4), WALL.darkened(0.2))
	# cell block (x -690..-650, z 300..322)
	_building(Rect2(-690, 300, 40, 22), 4.0, Vector2(-650, 311), "cells")
	var cz := 311.0
	for i in 8:
		var x := -688.0 + i * 5.0
		for s in [-1.0, 1.0]:
			var back = cz + s * 10.6
			var front = cz + s * 2.6
			# side walls between cells
			_solid(Vector3(x - 0.05, 2, (back + front) * 0.5), Vector3(0.2, 4, absf(back - front)), INNER)
			# bars with a gap (cell door left open)
			for k in 7:
				var bx := x + 0.4 + k * 0.45
				if k >= 4: continue
				vb.box(Vector3(bx, 1.6, front), Vector3(0.06, 3.2, 0.06), BARS)
			_solid_invisible(Vector3(x + 1.2, 1.6, front), Vector3(1.8, 3.2, 0.1))
			# bunk & toilet
			vb.box(Vector3(x + 3.6, 0.45, back - s * 1.4), Vector3(1.6, 0.4, 2.2) if false else Vector3(1.2, 0.5, 2.0), Color(0.7, 0.72, 0.75))
			vb.box(Vector3(x + 3.6, 0.72, back - s * 1.4), Vector3(1.1, 0.12, 1.9), Color(0.85, 0.6, 0.3))
			vb.box(Vector3(x + 0.8, 0.35, back - s * 0.6), Vector3(0.5, 0.7, 0.6), Color(0.85, 0.87, 0.88))
			if i == 0 and s > 0:
				markers["cell"] = Vector3(x + 2.5, 0.2, (back + front) * 0.5)
				markers["cell_bed"] = Vector3(x + 3.6, 0.2, back - s * 2.6)
	# cafeteria (x -645..-615, z 300..320)
	_building(Rect2(-645, 300, 30, 20), 4.0, Vector2(-630, 320), "cafeteria")
	for tx in range(-641, -617, 5):
		for tz in [306.0, 312.0]:
			vb.box(Vector3(tx, 0.75, tz), Vector3(3.0, 0.08, 1.4), Color(0.75, 0.75, 0.72))
			vb.box(Vector3(tx, 0.4, tz - 1.0), Vector3(3.0, 0.08, 0.4), Color(0.6, 0.6, 0.62))
			vb.box(Vector3(tx, 0.4, tz + 1.0), Vector3(3.0, 0.08, 0.4), Color(0.6, 0.6, 0.62))
	_solid(Vector3(-630, 0.55, 301.6), Vector3(14, 1.1, 0.8), Color(0.7, 0.72, 0.74))
	markers["food"] = Vector3(-630, 0.2, 303.0)
	# rec room (x -612..-590, z 300..320)
	_building(Rect2(-612, 300, 22, 20), 4.0, Vector2(-601, 320), "rec")
	vb.box(Vector3(-601, 0.45, 308), Vector3(2.4, 0.9, 1.3), Color(0.15, 0.45, 0.2))  # pool table
	vb.box(Vector3(-601, 1.6, 300.6), Vector3(2.0, 1.2, 0.1), Color(0.1, 0.12, 0.2, 0.5))  # tv
	markers["rec"] = Vector3(-601, 0.2, 312)
	markers["phone"] = Vector3(-609, 0.2, 302)
	vb.box(Vector3(-610.5, 1.4, 300.9), Vector3(0.6, 0.8, 0.3), Color(0.2, 0.2, 0.25))
	# laundry (work) (x -612..-590, z 326..346)
	_building(Rect2(-612, 326, 22, 20), 4.0, Vector2(-612, 336), "laundry")
	for i in 4:
		vb.box(Vector3(-592.5, 0.6, 330 + i * 3.6), Vector3(1.2, 1.2, 1.2), Color(0.85, 0.87, 0.9))
		vb.box(Vector3(-593.1, 0.7, 330 + i * 3.6), Vector3(0.05, 0.6, 0.6), Color(0.2, 0.3, 0.4, 0.6))
	vb.box(Vector3(-608, 0.5, 343), Vector3(2.0, 1.0, 1.4), Color(0.3, 0.35, 0.6))  # laundry carts
	markers["laundry_pick"] = Vector3(-608, 0.2, 341.5)
	markers["laundry_drop"] = Vector3(-594.5, 0.2, 335)
	# yard (x -690..-600, z 335..400) with inner fence
	var yz0 := 335.0
	var yz1 := 400.0
	vb.box(Vector3(-645, 0.07, (yz0 + yz1) * 0.5), Vector3(90, 0.04, yz1 - yz0), Color(0.5, 0.5, 0.48))
	_fence(Vector3(-690, 0, yz0), Vector3(-690, 0, yz1))
	_fence(Vector3(-600, 0, yz0 + 12), Vector3(-600, 0, yz1))
	_fence(Vector3(-690, 0, yz1), Vector3(-644, 0, yz1))
	_fence(Vector3(-636, 0, yz1), Vector3(-600, 0, yz1))
	maint_gate = _gate(Vector3(-640, 1.75, yz1), Vector3(8, 3.5, 0.3))
	vb.box(Vector3(-640, 3.7, yz1), Vector3(8.2, 0.3, 0.3), Color(0.8, 0.6, 0.1))
	markers["maint_gate"] = Vector3(-640, 0.2, yz1 - 1.5)
	# yard furniture
	vb.box(Vector3(-670, 0.08, 370), Vector3(14, 0.02, 24), Color(0.6, 0.35, 0.25))  # court
	vb.box(Vector3(-670, 2.0, 358.5), Vector3(0.2, 4, 0.2), Color(0.3, 0.3, 0.3))
	vb.box(Vector3(-670, 3.6, 359), Vector3(1.8, 1.2, 0.1), Color(0.95, 0.95, 0.95))
	vb.box(Vector3(-620, 0.4, 360), Vector3(2.4, 0.2, 0.8), Color(0.2, 0.2, 0.2))  # weights bench
	vb.box(Vector3(-620, 1.1, 360), Vector3(2.0, 0.08, 0.08), Color(0.6, 0.6, 0.6))
	markers["weights"] = Vector3(-620, 0.2, 362)
	for i in 4:
		vb.box(Vector3(-650 + i * 6, 0.45, 395), Vector3(2.0, 0.1, 0.6), Color(0.45, 0.3, 0.2))
	markers["yard"] = Vector3(-650, 0.2, 370)
	markers["inmate_contact"] = Vector3(-625, 0.2, 385)
	markers["inmate_fixer"] = Vector3(-680, 0.2, 345)
	markers["guard_desk"] = Vector3(-640, 0.2, 297)
	_solid(Vector3(-640, 0.55, 296), Vector3(4, 1.1, 0.8), Color(0.2, 0.25, 0.4))
	# escape ladder on the south wall (inside the service corridor)
	var lx := -660.0
	for k in 14:
		vb.box(Vector3(lx, 0.25 + k * 0.5, z1 - 0.6), Vector3(0.8, 0.06, 0.1), Color(0.55, 0.55, 0.58))
	for s in [-0.4, 0.4]:
		vb.box(Vector3(lx + s, 3.5, z1 - 0.6), Vector3(0.08, 7, 0.08), Color(0.55, 0.55, 0.58))
	markers["ladder"] = Vector3(lx, 0.0, z1 - 1.0)
	markers["ladder_top"] = Vector3(lx, 7.4, z1)
	markers["outside_drop"] = Vector3(lx, 0.3, z1 + 3.0)
	markers["release"] = Vector3(gx, 0.3, z0 - 6.0)
	markers["gate"] = Vector3(gx, 0.3, z0)
	markers["corridor_center"] = Vector3(-645, 0.2, (yz1 + z1) * 0.5)
	markers["patrol"] = [Vector3(-680, 0.2, 340), Vector3(-610, 0.2, 340), Vector3(-610, 0.2, 395), Vector3(-680, 0.2, 395), Vector3(-645, 0.2, 403), Vector3(-645, 0.2, 326)]
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat
	mi.visibility_range_end = 700
	root.add_child(mi)
	var lt := OmniLight3D.new()
	lt.position = Vector3(-645, 12, 350)
	lt.omni_range = 70
	lt.light_energy = 0.0
	lt.name = "Floodlight"
	root.add_child(lt)
	return root

func _solid(c: Vector3, s: Vector3, col: Color) -> void:
	vb.box(c, s, col)
	_solid_invisible(c, s)

func _solid_invisible(c: Vector3, s: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	cs.position = c
	body.add_child(cs)

func _gate(c: Vector3, s: Vector3) -> StaticBody3D:
	var g := StaticBody3D.new()
	g.collision_layer = CityPhysics.L_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	g.add_child(cs)
	g.position = c
	var gvb := VoxelBuilder.new(5)
	var n := int(s.x / 0.3)
	for i in n:
		gvb.box(Vector3(-s.x * 0.5 + (i + 0.5) * s.x / n, 0, 0), Vector3(0.08, s.y, 0.08), BARS)
	gvb.box(Vector3(0, s.y * 0.45, 0), Vector3(s.x, 0.15, 0.12), BARS)
	gvb.box(Vector3(0, -s.y * 0.45, 0), Vector3(s.x, 0.15, 0.12), BARS)
	var mi := MeshInstance3D.new()
	mi.mesh = gvb.build()
	mi.material_override = Game.voxel_mat
	g.add_child(mi)
	root.add_child(g)
	return g

func set_gate_open(g: StaticBody3D, open: bool) -> void:
	g.get_child(0).disabled = open
	g.get_child(1).visible = not open

func _fence(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var L := d.length()
	var mid := (a + b) * 0.5
	var yaw := atan2(d.x, d.z)
	var basis := Basis(Vector3.UP, yaw)
	vb.box_t(Transform3D(basis, mid + Vector3(0, 1.75, 0)), Vector3(0.05, 3.5, L), Color(0.6, 0.62, 0.62, 1.0))
	var t := 0.0
	while t <= L:
		var p := a + d.normalized() * t
		vb.box(p + Vector3(0, 1.9, 0), Vector3(0.12, 3.8, 0.12), BARS)
		t += 3.0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.2, 3.6, L)
	cs.shape = sh
	cs.transform = Transform3D(basis, mid + Vector3(0, 1.8, 0))
	body.add_child(cs)

func _building(r: Rect2, h: float, door: Vector2, _id: String) -> void:
	var c := r.get_center()
	var t := 0.4
	vb.box(Vector3(c.x, 0.06, c.y), Vector3(r.size.x, 0.06, r.size.y), FLOOR)
	vb.box(Vector3(c.x, h + 0.2, c.y), Vector3(r.size.x, 0.4, r.size.y), WALL.darkened(0.1))
	_solid_invisible(Vector3(c.x, h + 0.2, c.y), Vector3(r.size.x, 0.4, r.size.y))
	# walls with a 2.4m door gap at `door`
	var walls := [[Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y)],
		[Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y)]]
	for w in walls:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var t0 := Geometry2D.get_closest_point_to_segment(door, a, b)
		if t0.distance_to(door) < 0.5:
			var dir := (b - a).normalized()
			var gap_a := door - dir * 1.2
			var gap_b := door + dir * 1.2
			_wall_seg(a, gap_a, h, t)
			_wall_seg(gap_b, b, h, t)
			_wall_seg(gap_a, gap_b, h, t, 2.6)
		else:
			_wall_seg(a, b, h, t)

func _wall_seg(a: Vector2, b: Vector2, h: float, t: float, from_y: float = 0.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.05:
		return
	var mid := (a + b) * 0.5
	var basis := Basis(Vector3.UP, atan2(d.x, d.y))
	var hh := h - from_y
	var xf := Transform3D(basis, Vector3(mid.x, from_y + hh * 0.5, mid.y))
	vb.box_t(xf, Vector3(t, hh, L), WALL)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(t, hh, L)
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)
	if from_y == 0.0:
		for k in int(L / 4.0):
			var p := a.lerp(b, (k + 0.5) / int(L / 4.0))
			vb.box_t(Transform3D(basis, Vector3(p.x, h - 1.0, p.y)), Vector3(t + 0.04, 0.6, 1.0), Color(0.2, 0.22, 0.25, 0.8))
