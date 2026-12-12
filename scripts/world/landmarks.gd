class_name Landmarks
extends RefCounted
## Hand-built London-inspired landmarks (fictionalised) plus the railway viaduct,
## multi-storey car park, container port and race circuit.

var city: CityLayout
var phys: CityPhysics
var parent: Node3D
var circuit_points: Array[Vector3] = []
var circuit_entry := Vector3.ZERO

class Spinner extends Node3D:
	var speed := 0.05
	func _process(delta: float) -> void:
		rotate_object_local(Vector3.FORWARD, speed * delta)

class Train extends Node3D:
	var path: PackedVector2Array
	var t := 0.0
	var dir := 1.0
	var speed := 16.0
	var total := 0.0
	var height := 7.6
	func _ready() -> void:
		for i in path.size() - 1:
			total += path[i].distance_to(path[i + 1])
	func _process(delta: float) -> void:
		t += dir * speed * delta
		if t > total:
			t = total; dir = -1.0
		elif t < 0:
			t = 0; dir = 1.0
		var d := t
		for i in path.size() - 1:
			var l := path[i].distance_to(path[i + 1])
			if d <= l:
				var p := path[i].lerp(path[i + 1], d / l)
				var f := (path[i + 1] - path[i]).normalized() * dir
				position = Vector3(p.x, height, p.y)
				rotation.y = atan2(f.x, f.y)
				return
			d -= l

func _init(c: CityLayout, p: CityPhysics, par: Node3D) -> void:
	city = c
	phys = p
	parent = par

func _zone(id: String) -> Rect2:
	for z in city.zones:
		if z.id == id:
			return z.rect
	return Rect2()

func _node(n: String, vb: VoxelBuilder, vis_range: float = 2000.0) -> Node3D:
	var root := Node3D.new()
	root.name = n
	var mi := MeshInstance3D.new()
	mi.mesh = vb.build()
	mi.material_override = Game.voxel_mat
	mi.visibility_range_end = vis_range
	root.add_child(mi)
	parent.add_child(root)
	return root

func _col(c: Vector3, s: Vector3, yaw: float = 0.0) -> void:
	phys.add_box(Transform3D(Basis(Vector3.UP, yaw), c), s)

func build_all() -> void:
	_parliament()
	_cathedral()
	_square()
	_stadium()
	_power_station()
	_spire()
	_pickle()
	_wharf_tower()
	_port()
	_car_park()
	_wheel()
	_circuit()
	_viaduct()

func _parliament() -> void:
	var r := _zone("parliament")
	var vb := VoxelBuilder.new(11)
	var stone := Color(0.78, 0.7, 0.52)
	var x0 := r.position.x + 5
	var x1 := r.end.x - 14
	var cz := r.position.y + 30
	var w := x1 - x0
	var cx := (x0 + x1) * 0.5
	vb.box(Vector3(cx, 9, cz), Vector3(w, 18, 26), stone, VoxelBuilder.F_NO_BOTTOM)
	vb.stepped_roof(Vector3(cx, 18, cz), w, 26, 4.0, Color(0.3, 0.33, 0.3), true, 0.5)
	# gothic window bays & pinnacles
	var x := x0 + 2.0
	while x < x1 - 1:
		for side in [1.0, -1.0]:
			for f in 3:
				vb.box(Vector3(x, 3 + f * 5, cz + side * 13.05), Vector3(1.2, 3.2, 0.1), Color(0.15, 0.17, 0.22, 0.8))
			vb.box(Vector3(x + 1.5, 9.5, cz + side * 13.2), Vector3(0.5, 19, 0.5), stone.lightened(0.05))
			vb.box(Vector3(x + 1.5, 20.0, cz + side * 13.2), Vector3(0.35, 2.0, 0.35), stone.lightened(0.05))
		x += 3.0
	# central tower
	vb.box(Vector3(cx, 22, cz), Vector3(10, 44, 10), stone)
	vb.box(Vector3(cx, 46, cz), Vector3(6, 4, 6), stone.darkened(0.1))
	_spire_steps(vb, Vector3(cx, 48, cz), 6.0, 10.0, Color(0.3, 0.33, 0.3))
	# Victoria-style tower at west end
	vb.box(Vector3(x0 + 6, 30, cz), Vector3(14, 60, 14), stone)
	vb.box(Vector3(x0 + 6, 61, cz), Vector3(15, 2, 15), stone.darkened(0.1))
	# clock tower ("The Kingsway Clock")
	var ct := Vector3(r.end.x - 7, 0, cz + 6)
	vb.box(ct + Vector3(0, 25, 0), Vector3(9, 50, 9), stone)
	for k in 10:
		vb.box(ct + Vector3(0, 4 + k * 4.6, 4.52), Vector3(1.0, 2.8, 0.06), Color(0.15, 0.17, 0.22, 0.8))
	vb.box(ct + Vector3(0, 55, 0), Vector3(10.5, 10, 10.5), stone.lightened(0.05))
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var fs := Vector3(7, 7, 0.1) if d.x == 0 else Vector3(0.1, 7, 7)
		vb.box(ct + Vector3(0, 55, 0) + d * 5.3, fs, Color(0.95, 0.92, 0.8, 0.5))  # glowing clock face
		var hs := Vector3(0.4, 3.0, 0.1) if d.x == 0 else Vector3(0.1, 3.0, 0.4)
		vb.box(ct + Vector3(0, 56.2, 0) + d * 5.4, hs, Color(0.05, 0.05, 0.05))
		var hs2 := Vector3(2.4, 0.4, 0.1) if d.x == 0 else Vector3(0.1, 0.4, 2.4)
		vb.box(ct + Vector3(0.8 if d.x == 0 else 0.0, 55, 0.8 if d.x != 0 else 0.0) + d * 5.4, hs2, Color(0.05, 0.05, 0.05))
	vb.box(ct + Vector3(0, 62, 0), Vector3(9, 4, 9), Color(0.3, 0.33, 0.3))
	_spire_steps(vb, ct + Vector3(0, 64, 0), 8.0, 16.0, Color(0.3, 0.33, 0.3))
	_node("Parliament", vb)
	_col(Vector3(cx, 9, cz), Vector3(w, 18, 26))
	_col(ct + Vector3(0, 33, 0), Vector3(9, 66, 9))
	_col(Vector3(x0 + 6, 30, cz), Vector3(14, 60, 14))

func _spire_steps(vb: VoxelBuilder, base: Vector3, width: float, height: float, col: Color) -> void:
	var steps := int(height / 0.75)
	for i in steps:
		var s := width * (1.0 - float(i) / steps)
		vb.box(base + Vector3(0, i * 0.75 + 0.375, 0), Vector3(s, 0.75, s), col)

func _cathedral() -> void:
	var r := _zone("cathedral")
	var vb := VoxelBuilder.new(12)
	var stone := Color(0.84, 0.82, 0.76)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	vb.box(c + Vector3(0, 11, 0), Vector3(60, 22, 20), stone, VoxelBuilder.F_NO_BOTTOM)
	vb.box(c + Vector3(0, 11, 0), Vector3(20, 22, 50), stone, VoxelBuilder.F_NO_BOTTOM)
	vb.box(c + Vector3(0, 23, 0), Vector3(22, 4, 22), stone.darkened(0.05))
	vb.box(c + Vector3(0, 28, 0), Vector3(18, 6, 18), stone)
	for i in 12:
		vb.box(c + Vector3(0, 28, 0) + Vector3(cos(TAU * i / 12) * 9.3, 0, sin(TAU * i / 12) * 9.3), Vector3(0.8, 6, 0.8), stone.lightened(0.05))
	# stepped dome
	var dome := Color(0.42, 0.5, 0.48)
	for i in 12:
		var a := float(i) / 12 * PI * 0.5
		var rad := cos(a) * 9.5
		vb.box(c + Vector3(0, 31 + sin(a) * 10, 0), Vector3(rad * 2, 1.0, rad * 2), dome)
		vb.box(c + Vector3(0, 31 + sin(a) * 10, 0), Vector3(rad * 1.7, 1.0, rad * 2.2), dome)
		vb.box(c + Vector3(0, 31 + sin(a) * 10, 0), Vector3(rad * 2.2, 1.0, rad * 1.7), dome)
	vb.box(c + Vector3(0, 44, 0), Vector3(3, 5, 3), stone)
	vb.box(c + Vector3(0, 47.5, 0), Vector3(1.2, 2, 1.2), Color(0.85, 0.7, 0.2))
	# west front towers
	for s in [-1.0, 1.0]:
		vb.box(c + Vector3(-30, 17, s * 8), Vector3(7, 34, 7), stone)
		_spire_steps(vb, c + Vector3(-30, 34, s * 8), 5.0, 6.0, dome)
	for i in 6:
		vb.box(c + Vector3(-30.5, 6, -5 + i * 2), Vector3(1.0, 12, 0.9), stone.lightened(0.08))  # portico columns
	_node("Cathedral", vb)
	_col(c + Vector3(0, 11, 0), Vector3(60, 22, 20))
	_col(c + Vector3(0, 11, 0), Vector3(20, 22, 50))
	for s in [-1.0, 1.0]:
		_col(c + Vector3(-30, 17, s * 8), Vector3(7, 34, 7))

func _square() -> void:
	var r := _zone("admirals_square")
	var vb := VoxelBuilder.new(13)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	vb.box(c + Vector3(0, 0.05, 0), Vector3(r.size.x, 0.1, r.size.y), Color(0.72, 0.68, 0.6))
	for s in [-1.0, 1.0]:
		var f := c + Vector3(s * 18, 0, 6)
		vb.box(f + Vector3(0, 0.4, 0), Vector3(10, 0.8, 7), Color(0.6, 0.58, 0.55))
		vb.box(f + Vector3(0, 0.75, 0), Vector3(9, 0.1, 6), Color(0.3, 0.45, 0.55, 0.85))
		vb.box(f + Vector3(0, 2.0, 0), Vector3(1.2, 3.0, 1.2), Color(0.55, 0.55, 0.52))
	# column with statue
	vb.box(c + Vector3(0, 2, -4), Vector3(8, 4, 8), Color(0.62, 0.6, 0.55))
	vb.box(c + Vector3(0, 26, -4), Vector3(2.4, 44, 2.4), Color(0.82, 0.8, 0.72))
	vb.box(c + Vector3(0, 49, -4), Vector3(3.4, 2, 3.4), Color(0.4, 0.45, 0.4))
	vb.box(c + Vector3(0, 51.5, -4), Vector3(0.9, 3, 0.9), Color(0.3, 0.32, 0.3))
	for d in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		var lp = c + Vector3(0, 0, -4) + d * 6.5
		vb.box(lp + Vector3(0, 0.75, 0), Vector3(2.0, 1.5, 4.0), Color(0.6, 0.58, 0.55))
		vb.box(lp + Vector3(0, 2.2, 0), Vector3(1.4, 1.4, 3.2), Color(0.2, 0.2, 0.18))  # bronze lion
		vb.box(lp + Vector3(0, 2.9, 1.2), Vector3(1.4, 1.4, 1.2), Color(0.2, 0.2, 0.18))
	_node("AdmiralsSquare", vb)
	_col(c + Vector3(0, 2, -4), Vector3(8, 4, 8))
	_col(c + Vector3(0, 26, -4), Vector3(2.4, 48, 2.4))
	for s in [-1.0, 1.0]:
		_col(c + Vector3(s * 18, 0.4, 6), Vector3(10, 0.8, 7))

func _stadium() -> void:
	var r := _zone("stadium")
	var vb := VoxelBuilder.new(14)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var pw := r.size.x - 34.0
	var pd := r.size.y - 26.0
	vb.box(c + Vector3(0, 0.05, 0), Vector3(pw, 0.1, pd), Color(0.2, 0.5, 0.2))
	for i in 10:
		if i % 2 == 0:
			vb.box(c + Vector3(-pw * 0.5 + (i + 0.5) * pw / 10, 0.11, 0), Vector3(pw / 10, 0.02, pd), Color(0.24, 0.55, 0.24))
	vb.box(c + Vector3(0, 0.12, 0), Vector3(0.2, 0.02, pd), Color(0.95, 0.95, 0.95))
	var stand := Color(0.6, 0.1, 0.1)
	for tier in 6:
		var y := 1.0 + tier * 1.6
		var o := 2.0 + tier * 2.0
		vb.box(c + Vector3(0, y, pd * 0.5 + o), Vector3(pw + o * 2, 1.6, 2.0), stand if tier % 2 == 0 else Color(0.85, 0.85, 0.85))
		vb.box(c + Vector3(0, y, -pd * 0.5 - o), Vector3(pw + o * 2, 1.6, 2.0), stand if tier % 2 == 0 else Color(0.85, 0.85, 0.85))
		vb.box(c + Vector3(pw * 0.5 + o, y, 0), Vector3(2.0, 1.6, pd + o * 2), stand if tier % 2 == 0 else Color(0.85, 0.85, 0.85))
		vb.box(c + Vector3(-pw * 0.5 - o, y, 0), Vector3(2.0, 1.6, pd + o * 2), stand if tier % 2 == 0 else Color(0.85, 0.85, 0.85))
	var outer := Vector3(pw + 28, 14, pd + 28)
	for s in [-1.0, 1.0]:
		vb.box(c + Vector3(0, 7, s * outer.z * 0.5), Vector3(outer.x, 14, 1.0), Color(0.75, 0.75, 0.78))
		vb.box(c + Vector3(s * outer.x * 0.5, 7, 0), Vector3(1.0, 14, outer.z), Color(0.75, 0.75, 0.78))
		_col(c + Vector3(0, 7, s * outer.z * 0.5), Vector3(outer.x, 14, 1.0))
		_col(c + Vector3(s * outer.x * 0.5, 7, 0), Vector3(1.0, 14, outer.z))
	vb.box(c + Vector3(0, 14.2, 0), Vector3(outer.x, 0.4, outer.z), Color(0.85, 0.85, 0.88), VoxelBuilder.F_YP | VoxelBuilder.F_YN)
	for d in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		var fp := c + Vector3(d.x * outer.x * 0.5, 0, d.z * outer.z * 0.5)
		vb.box(fp + Vector3(0, 13, 0), Vector3(1.2, 26, 1.2), Color(0.6, 0.6, 0.62))
		vb.box(fp + Vector3(0, 26, 0), Vector3(4.0, 2.0, 1.0), Color(1, 1, 0.95, 0.65))
	var root := _node("Stadium", vb)
	var l := Label3D.new()
	l.text = "HOLLOWAY GROUND"
	l.font_size = 96
	l.pixel_size = 0.03
	l.position = c + Vector3(0, 11, outer.z * 0.5 + 0.6)
	root.add_child(l)

func _power_station() -> void:
	var r := _zone("power_station")
	var vb := VoxelBuilder.new(15)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var brick := Color(0.5, 0.3, 0.22)
	vb.box(c + Vector3(0, 14, 0), Vector3(70, 28, 36), brick, VoxelBuilder.F_NO_BOTTOM)
	vb.box(c + Vector3(0, 30, 0), Vector3(40, 4, 30), brick.darkened(0.1))
	for x in range(-30, 31, 4):
		vb.box(c + Vector3(x, 14, 18.05), Vector3(0.8, 26, 0.1), brick.darkened(0.2))
		vb.box(c + Vector3(x + 2, 14, 18.05), Vector3(1.2, 16, 0.1), Color(0.15, 0.17, 0.2, 0.8))
	for d in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		var cp := c + Vector3(d.x * 32, 0, d.z * 15)
		vb.box(cp + Vector3(0, 6, 0), Vector3(7, 12, 7), brick.lightened(0.05))
		for k in 22:
			var s := 5.6 - k * 0.08
			vb.box(cp + Vector3(0, 14 + k * 2.0, 0), Vector3(s, 2.0, s), Color(0.95, 0.94, 0.9))
		vb.box(cp + Vector3(0, 57, 0), Vector3(4.4, 1.0, 4.4), Color(0.3, 0.3, 0.3))
		_col(cp + Vector3(0, 30, 0), Vector3(6, 60, 6))
	_node("PowerStation", vb)
	_col(c + Vector3(0, 14, 0), Vector3(70, 28, 36))
	var l := Label3D.new()
	l.text = "WANDLE POWER STATION"
	l.font_size = 96
	l.pixel_size = 0.025
	l.position = c + Vector3(0, 24, 18.2)
	parent.get_node("PowerStation").add_child(l)

func _spire() -> void:
	var r := _zone("spire")
	var vb := VoxelBuilder.new(16)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var levels := 60
	for i in levels:
		var t := float(i) / levels
		var s := lerpf(30.0, 3.0, t)
		vb.box(c + Vector3(0, i * 2.6 + 1.3, 0), Vector3(s, 2.6, s), Color(0.55, 0.65, 0.72, 0.8) if i % 4 != 0 else Color(0.75, 0.8, 0.82))
	for k in 4:
		vb.box(c + Vector3(1.2 if k % 2 == 0 else -1.2, 160 + k * 2, 0), Vector3(0.3, 8, 0.3), Color(0.75, 0.8, 0.82))
	_node("TheSpire", vb, 3000)
	for i in 6:
		var s := lerpf(30.0, 3.0, i / 6.0)
		_col(c + Vector3(0, i * 26 + 13, 0), Vector3(s, 26, s))

func _pickle() -> void:
	var r := _zone("pickle")
	var vb := VoxelBuilder.new(17)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	for i in 45:
		var t := float(i) / 45.0
		var rad := 9.0 * sin(clampf(t * 1.15 + 0.12, 0, PI * 0.95) * PI / (PI * 0.95)) + 2.0
		rad = 11.0 * sqrt(maxf(0.0, 1.0 - pow(t * 1.25 - 0.4, 2.0))) + 1.0
		var col := Color(0.25, 0.35, 0.4, 0.8) if (i / 3) % 2 == 0 else Color(0.35, 0.45, 0.45, 0.8)
		vb.box(c + Vector3(0, i * 3.0 + 1.5, 0), Vector3(rad * 2, 3.0, rad * 1.4), col)
		vb.box(c + Vector3(0, i * 3.0 + 1.5, 0), Vector3(rad * 1.4, 3.0, rad * 2), col)
	_node("ThePickle", vb, 3000)
	_col(c + Vector3(0, 67, 0), Vector3(20, 135, 20))

func _wharf_tower() -> void:
	var r := _zone("wharf_tower")
	var vb := VoxelBuilder.new(18)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var s := 36.0
	var h := 150.0
	vb.box(c + Vector3(0, h * 0.5, 0), Vector3(s, h, s), Color(0.6, 0.65, 0.7, 0.8), VoxelBuilder.F_NO_BOTTOM)
	for f in int(h / 3.6):
		vb.box(c + Vector3(0, f * 3.6, 0), Vector3(s + 0.3, 0.4, s + 0.3), Color(0.8, 0.82, 0.85), VoxelBuilder.F_XP | VoxelBuilder.F_XN | VoxelBuilder.F_ZP | VoxelBuilder.F_ZN)
	_spire_steps(vb, c + Vector3(0, h, 0), s, 18.0, Color(0.75, 0.78, 0.8))
	vb.box(c + Vector3(0, h + 19.5, 0), Vector3(1.2, 1.2, 1.2), Color(1, 0.1, 0.1, 0.2))
	_node("WharfTower", vb, 3000)
	_col(c + Vector3(0, h * 0.5, 0), Vector3(s, h, s))

func _port() -> void:
	var r := _zone("container_port")
	var vb := VoxelBuilder.new(19)
	vb.box(Vector3(r.get_center().x, 0.04, r.get_center().y), Vector3(r.size.x, 0.08, r.size.y), Color(0.42, 0.42, 0.4))
	var rr := RandomNumberGenerator.new()
	rr.seed = 99
	for row in 7:
		for col in 3:
			var stack := rr.randi_range(1, 4)
			var p := Vector3(r.position.x + 18 + col * 34, 0, r.position.y + 30 + row * 18)
			for k in stack:
				vb.append(PropsGen.get_template("container", rr.randi() % 6), Transform3D(Basis(), p + Vector3(0, k * 2.6, 0)))
			_col(p + Vector3(0, stack * 1.3, 0), Vector3(12, stack * 2.6, 2.5))
			if rr.randf() < 0.6:
				var p2 := p + Vector3(0, 0, 3.2)
				vb.append(PropsGen.get_template("container", rr.randi() % 6), Transform3D(Basis(), p2))
				_col(p2 + Vector3(0, 1.3, 0), Vector3(12, 2.6, 2.5))
	# gantry cranes
	for i in 3:
		var cp := Vector3(r.position.x + 20 + i * 36, 0, r.position.y + 10)
		var yellow := Color(0.9, 0.65, 0.1)
		for s in [-1.0, 1.0]:
			vb.box(cp + Vector3(s * 7, 18, 0), Vector3(1.2, 36, 1.2), yellow)
			vb.box(cp + Vector3(s * 7, 18, 12), Vector3(1.2, 36, 1.2), yellow)
			_col(cp + Vector3(s * 7, 18, 0), Vector3(1.2, 36, 1.2))
			_col(cp + Vector3(s * 7, 18, 12), Vector3(1.2, 36, 1.2))
		vb.box(cp + Vector3(0, 36, 6), Vector3(16, 2, 14), yellow)
		vb.box(cp + Vector3(0, 37, -12), Vector3(3, 2, 50), yellow)
		vb.box(cp + Vector3(0, 33, 2), Vector3(3, 3, 4), Color(0.85, 0.85, 0.85))
	_node("ContainerPort", vb)

func _car_park() -> void:
	var r := _zone("car_park")
	var vb := VoxelBuilder.new(20)
	var concrete := Color(0.62, 0.61, 0.58)
	var levels := 3
	var lh := 3.4
	var ramp_w := 7.0
	var x0 := r.position.x
	var z0 := r.position.y
	var w := r.size.x
	var d := r.size.y
	var deck_w := w - ramp_w
	for lv in range(1, levels + 1):
		var y := lv * lh
		var dc := Vector3(x0 + deck_w * 0.5, y - 0.15, z0 + d * 0.5)
		vb.box(dc, Vector3(deck_w, 0.3, d), concrete)
		_col(dc, Vector3(deck_w, 0.3, d))
		# parapets (gap on ramp side)
		vb.box(Vector3(x0 + deck_w * 0.5, y + 0.5, z0 + 0.15), Vector3(deck_w, 1.0, 0.3), concrete.darkened(0.1))
		vb.box(Vector3(x0 + deck_w * 0.5, y + 0.5, z0 + d - 0.15), Vector3(deck_w, 1.0, 0.3), concrete.darkened(0.1))
		vb.box(Vector3(x0 + 0.15, y + 0.5, z0 + d * 0.5), Vector3(0.3, 1.0, d), concrete.darkened(0.1))
		_col(Vector3(x0 + deck_w * 0.5, y + 0.5, z0 + 0.15), Vector3(deck_w, 1.0, 0.3))
		_col(Vector3(x0 + deck_w * 0.5, y + 0.5, z0 + d - 0.15), Vector3(deck_w, 1.0, 0.3))
		_col(Vector3(x0 + 0.15, y + 0.5, z0 + d * 0.5), Vector3(0.3, 1.0, d))
		for k in 6:
			vb.box(Vector3(x0 + 3 + k * 5.5, y + 0.01, z0 + d * 0.5), Vector3(0.12, 0.02, d - 12), Color(0.95, 0.95, 0.95))
	for px in [x0 + 0.5, x0 + deck_w * 0.5, x0 + deck_w - 0.5]:
		for pz in [z0 + 0.5, z0 + d * 0.5, z0 + d - 0.5]:
			vb.box(Vector3(px, levels * lh * 0.5, pz), Vector3(0.6, levels * lh, 0.6), concrete.darkened(0.15))
			_col(Vector3(px, levels * lh * 0.5, pz), Vector3(0.6, levels * lh, 0.6))
	# ramps alternate direction on the ramp strip
	var rx := x0 + deck_w + ramp_w * 0.5
	for lv in levels:
		var ya := lv * lh
		var yb := (lv + 1) * lh
		var run := d - 8.0
		var ang := atan2(lh, run)
		var zc := z0 + d * 0.5
		var tilt := ang if lv % 2 == 0 else -ang
		var xf := Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(rx, (ya + yb) * 0.5 - 0.15, zc))
		var rl := sqrt(run * run + lh * lh)
		vb.box_t(xf, Vector3(ramp_w, 0.3, rl), concrete.lightened(0.05))
		phys.add_box(xf, Vector3(ramp_w, 0.3, rl))
		# landings
		var land_z := z0 + 2.0 if lv % 2 == 0 else z0 + d - 2.0
		var lz := z0 + d - 2.0 if lv % 2 == 0 else z0 + 2.0
		vb.box(Vector3(rx, yb - 0.15, land_z), Vector3(ramp_w, 0.3, 4.0), concrete)
		_col(Vector3(rx, yb - 0.15, land_z), Vector3(ramp_w, 0.3, 4.0))
		if lv > 0:
			vb.box(Vector3(rx, ya - 0.15, lz), Vector3(ramp_w, 0.3, 4.0), concrete)
			_col(Vector3(rx, ya - 0.15, lz), Vector3(ramp_w, 0.3, 4.0))
	vb.box(Vector3(x0 + w - 0.15, levels * lh * 0.5 + 0.5, z0 + d * 0.5), Vector3(0.3, 1.0, d), concrete.darkened(0.1))
	var root := _node("CarPark", vb, 600)
	var l := Label3D.new()
	l.text = "P  NCP-ish Car Park"
	l.font_size = 64
	l.pixel_size = 0.012
	l.modulate = Color(0.3, 0.6, 1.0)
	l.position = Vector3(x0 + w * 0.5, lh + 1.5, z0 + d + 0.3)
	root.add_child(l)

func _wheel() -> void:
	var r := _zone("riverwheel")
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var vb := VoxelBuilder.new(21)
	var white := Color(0.92, 0.92, 0.94)
	# A-frame legs
	for s in [-1.0, 1.0]:
		vb.box_t(Transform3D(Basis(Vector3.FORWARD, s * 0.35), c + Vector3(s * 6, 11, 0)), Vector3(1.2, 24, 1.2), white)
		_col(c + Vector3(s * 6, 11, 0), Vector3(1.5, 22, 1.5))
	vb.box(c + Vector3(0, 0.5, 0), Vector3(18, 1, 6), Color(0.6, 0.6, 0.6))
	var root := _node("Riverwheel", vb)
	var spin := Spinner.new()
	spin.position = c + Vector3(0, 23, 0)
	spin.speed = 0.04
	var wb := VoxelBuilder.new(22)
	var rad := 20.0
	for i in 48:
		var a := TAU * i / 48.0
		wb.box_t(Transform3D(Basis(Vector3.FORWARD, a), Vector3(cos(a), sin(a), 0) * rad), Vector3(0.5, 2.7, 0.5), white)
		if i % 2 == 0:
			wb.box_t(Transform3D(Basis(Vector3.FORWARD, a), Vector3(cos(a), sin(a), 0) * rad * 0.5), Vector3(0.12, rad, 0.12), white.darkened(0.1))
	for i in 16:
		var a := TAU * i / 16.0
		wb.box(Vector3(cos(a), sin(a), 0) * (rad + 1.2), Vector3(1.6, 1.6, 2.6), Color(0.75, 0.85, 0.9, 0.7))
	wb.box(Vector3.ZERO, Vector3(2, 2, 3), white)
	var mi := MeshInstance3D.new()
	mi.mesh = wb.build()
	mi.material_override = Game.voxel_mat
	spin.add_child(mi)
	spin.rotation.y = PI * 0.5 - 0.3
	root.add_child(spin)

func _circuit() -> void:
	var r := _zone("race_circuit")
	var vb := VoxelBuilder.new(23)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	vb.box(c + Vector3(0, 0.02, 0), Vector3(r.size.x, 0.04, r.size.y), Color(0.3, 0.45, 0.22))
	# rounded rectangle track
	var hx := r.size.x * 0.5 - 14.0
	var hz := r.size.y * 0.5 - 14.0
	var rad := 18.0
	var pts: Array[Vector3] = []
	var corners := [Vector2(hx - rad, -hz + rad), Vector2(hx - rad, hz - rad), Vector2(-hx + rad, hz - rad), Vector2(-hx + rad, -hz + rad)]
	var start_ang := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for k in 4:
		for i in 7:
			var a: float = start_ang[k] + PI * 0.5 * i / 6.0
			var cc: Vector2 = corners[k]
			pts.append(c + Vector3(cc.x + cos(a) * rad, 0.06, cc.y + sin(a) * rad))
	# chicane on the back straight
	circuit_points = pts
	var tw := 12.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		vb.strip(a, b, tw, Color(0.17, 0.17, 0.18))
		var d := (b - a).normalized()
		var n := Vector3(-d.z, 0, d.x)
		for s in [-1.0, 1.0]:
			var ka: Vector3 = a + n * s * (tw * 0.5 + 0.4)
			var kb: Vector3 = b + n * s * (tw * 0.5 + 0.4)
			var segs := int(a.distance_to(b) / 2.0) + 1
			for k in segs:
				var p0 := ka.lerp(kb, float(k) / segs)
				var p1 := ka.lerp(kb, float(k + 1) / segs)
				vb.strip(p0 + Vector3(0, 0.01, 0), p1 + Vector3(0, 0.01, 0), 0.8, Color(0.85, 0.1, 0.1) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
		# tyre barrier on outside
		var outer: Vector3 = (a + b) * 0.5 + n * (tw * 0.5 + 5.0) * (1.0 if n.dot((a + b) * 0.5 - c) > 0 else -1.0)
		var len := a.distance_to(b)
		var yaw := atan2(d.x, d.z)
		vb.box_t(Transform3D(Basis(Vector3.UP, yaw), outer + Vector3(0, 0.45, 0)), Vector3(0.9, 0.9, len), Color(0.12, 0.12, 0.12))
		phys.add_box(Transform3D(Basis(Vector3.UP, yaw), outer + Vector3(0, 0.45, 0)), Vector3(0.9, 0.9, len))
	# start/finish gantry & grandstand
	var sf := pts[0]
	vb.box(sf + Vector3(0, 0.02, 0), Vector3(1.0, 0.02, tw), Color(0.95, 0.95, 0.95))
	for s in [-1.0, 1.0]:
		vb.box(sf + Vector3(0, 3.5, s * (tw * 0.5 + 1)), Vector3(0.6, 7, 0.6), Color(0.3, 0.3, 0.3))
	vb.box(sf + Vector3(0, 7, 0), Vector3(1.0, 1.2, tw + 3), Color(0.1, 0.1, 0.1))
	for i in 5:
		vb.box(sf + Vector3(-12 + i * 1.6, 0.8 + i * 0.8, -tw * 0.5 - 8 - i * 1.2), Vector3(26, 0.8, 1.2), Color(0.2, 0.3, 0.6))
	circuit_entry = c + Vector3(0, 0.3, -r.size.y * 0.5 + 4)
	var root := _node("Circuit", vb, 900)
	var l := Label3D.new()
	l.text = "DOCKLANDS CIRCUIT"
	l.font_size = 72
	l.pixel_size = 0.02
	l.position = sf + Vector3(0, 7.0, 0.6)
	l.rotation.y = PI * 0.5
	root.add_child(l)

func _viaduct() -> void:
	var vb := VoxelBuilder.new(24)
	var brick := Color(0.45, 0.28, 0.2)
	var deck_y := 7.0
	var path := city.viaduct
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var d := (b - a).normalized()
		var L := a.distance_to(b)
		var yaw := atan2(d.x, d.y)
		var basis := Basis(Vector3.UP, yaw)
		var mid := (a + b) * 0.5
		vb.box_t(Transform3D(basis, Vector3(mid.x, deck_y - 0.6, mid.y)), Vector3(9, 1.2, L), brick.darkened(0.1))
		phys.add_box(Transform3D(basis, Vector3(mid.x, deck_y - 0.6, mid.y)), Vector3(9, 1.2, L))
		for s in [-1.0, 1.0]:
			var off = Vector2(-d.y, d.x) * s * 4.3
			vb.box_t(Transform3D(basis, Vector3(mid.x + off.x, deck_y + 0.5, mid.y + off.y)), Vector3(0.4, 1.0, L), brick)
		# rails
		for s in [-1.6, -0.9, 0.9, 1.6]:
			var off2 = Vector2(-d.y, d.x) * s
			vb.box_t(Transform3D(basis, Vector3(mid.x + off2.x, deck_y + 0.08, mid.y + off2.y)), Vector3(0.12, 0.15, L), Color(0.5, 0.5, 0.52))
		var t := 0.0
		while t < L:
			var p := a + d * t
			var clear := city.road_clearance(p)
			if clear > 2.5 and not city.in_river(p, 2.0):
				# arch pier with infill (arch units are lock-ups / shops)
				vb.box_t(Transform3D(basis, Vector3(p.x, (deck_y - 1.2) * 0.5, p.y)), Vector3(9, deck_y - 1.2, 1.6), brick)
				phys.add_box(Transform3D(basis, Vector3(p.x, (deck_y - 1.2) * 0.5, p.y)), Vector3(9, deck_y - 1.2, 1.6))
				var q := a + d * (t + 5.0)
				if city.road_clearance(q) > 6.0 and t + 5 < L:
					vb.box_t(Transform3D(basis, Vector3(q.x, 2.0, q.y)), Vector3(8.6, 4.0, 8.4), Color(0.25, 0.25, 0.28) if int(t) % 20 < 10 else Color(0.6, 0.15, 0.1))
					vb.box_t(Transform3D(basis, Vector3(q.x, 4.8, q.y)), Vector3(8.6, 1.6, 7.0), brick.darkened(0.15))
					phys.add_box(Transform3D(basis, Vector3(q.x, 2.4, q.y)), Vector3(8.6, 4.8, 8.4))
			else:
				# steel bridge span over the road
				vb.box_t(Transform3D(basis, Vector3(p.x, deck_y - 1.6, p.y)), Vector3(9.4, 0.8, 1.0), Color(0.25, 0.35, 0.45))
			t += 10.0
	_node("Viaduct", vb)
	var tr := Train.new()
	tr.path = city.viaduct
	tr.height = deck_y
	var tb := VoxelBuilder.new(25)
	for k in 3:
		var z := -k * 21.0
		tb.box(Vector3(0, 2.0, z), Vector3(2.8, 3.2, 20), Color(0.9, 0.9, 0.92))
		tb.box(Vector3(0, 1.0, z), Vector3(2.85, 0.8, 20.1), Color(0.95, 0.45, 0.05))  # Overground orange
		tb.box(Vector3(0, 2.4, z), Vector3(2.9, 1.0, 18), Color(0.15, 0.18, 0.22, 0.8))
		tb.box(Vector3(0, 3.7, z), Vector3(2.4, 0.3, 19.5), Color(0.6, 0.6, 0.62))
	tb.box(Vector3(0, 2.0, 10.05), Vector3(2.6, 1.4, 0.1), Color(0.95, 0.85, 0.2))
	var mi := MeshInstance3D.new()
	mi.mesh = tb.build()
	mi.material_override = Game.voxel_mat_fine
	tr.add_child(mi)
	parent.add_child(tr)
