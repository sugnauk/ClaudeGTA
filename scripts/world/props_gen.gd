class_name PropsGen
extends RefCounted
## Voxel street furniture templates (built once, appended into chunk meshes).

static var _cache := {}

static func get_template(t: String, variant: int = 0) -> VoxelBuilder:
	var key := t + str(variant)
	if _cache.has(key):
		return _cache[key]
	var vb := VoxelBuilder.new(hash(key))
	match t:
		"lamp": _lamp(vb)
		"tree": _tree(vb, variant, false)
		"tree_big": _tree(vb, variant, true)
		"phone_box": _phone_box(vb)
		"post_box": _post_box(vb)
		"bin": _bin(vb)
		"bench": _bench(vb)
		"bus_stop": _bus_stop(vb)
		"bollard": _bollard(vb)
		"belisha": _belisha(vb)
		"signal": _signal(vb)
		"cone": _cone(vb)
		"barrier": _barrier(vb)
		"container": _container(vb, variant)
	_cache[key] = vb
	return vb

static func _lamp(vb: VoxelBuilder) -> void:
	var pole := Color(0.18, 0.22, 0.2)
	vb.box(Vector3(0, 0.3, 0), Vector3(0.32, 0.6, 0.32), pole)
	vb.box(Vector3(0, 3.2, 0), Vector3(0.16, 6.4, 0.16), pole)
	vb.box(Vector3(0, 6.35, -0.6), Vector3(0.12, 0.12, 1.3), pole)
	vb.box(Vector3(0, 6.2, -1.2), Vector3(0.45, 0.25, 0.6), pole)
	vb.box(Vector3(0, 6.04, -1.2), Vector3(0.38, 0.08, 0.5), Color(1.0, 0.85, 0.55, 0.65))

static func _tree(vb: VoxelBuilder, variant: int, big: bool) -> void:
	var s := 1.5 if big else 1.0
	var trunk := Color(0.32, 0.24, 0.17)
	vb.box(Vector3(0, 1.6 * s, 0), Vector3(0.35 * s, 3.2 * s, 0.35 * s), trunk)
	var greens := [Color(0.22, 0.38, 0.16), Color(0.28, 0.44, 0.18), Color(0.18, 0.33, 0.15), Color(0.35, 0.45, 0.2)]
	var r := RandomNumberGenerator.new()
	r.seed = variant * 31 + (7 if big else 3)
	vb.box(Vector3(0, 4.2 * s, 0), Vector3(2.6 * s, 2.2 * s, 2.6 * s), greens[variant % 4])
	for i in 6:
		var o := Vector3(r.randf_range(-1.2, 1.2), r.randf_range(-0.6, 1.4), r.randf_range(-1.2, 1.2)) * s
		vb.box(Vector3(0, 4.2 * s, 0) + o, Vector3(r.randf_range(1.0, 1.8), r.randf_range(0.8, 1.4), r.randf_range(1.0, 1.8)) * s, greens[(variant + i) % 4])
	# tree pit
	vb.box(Vector3(0, 0.02, 0), Vector3(1.2, 0.04, 1.2), Color(0.25, 0.2, 0.15))

static func _phone_box(vb: VoxelBuilder) -> void:
	var red := Color(0.75, 0.06, 0.05)
	vb.box(Vector3(0, 0.1, 0), Vector3(1.1, 0.2, 1.1), red.darkened(0.2))
	vb.box(Vector3(0, 1.3, 0), Vector3(1.0, 2.2, 1.0), red)
	for side in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var sz := Vector3(0.75, 1.5, 0.05) if side.x == 0 else Vector3(0.05, 1.5, 0.75)
		vb.box(Vector3(0, 1.3, 0) + side * 0.51, sz, Color(0.75, 0.8, 0.75, 0.7))
		var bz := Vector3(0.8, 0.2, 0.05) if side.x == 0 else Vector3(0.05, 0.2, 0.8)
		vb.box(Vector3(0, 2.25, 0) + side * 0.52, bz, Color(0.95, 0.95, 0.9, 0.55))  # TELEPHONE sign
	vb.box(Vector3(0, 2.5, 0), Vector3(1.1, 0.2, 1.1), red)
	vb.box(Vector3(0, 2.65, 0), Vector3(0.8, 0.15, 0.8), red)
	vb.box(Vector3(0, 2.78, 0), Vector3(0.3, 0.12, 0.3), red.lightened(0.1))

static func _post_box(vb: VoxelBuilder) -> void:
	var red := Color(0.78, 0.07, 0.05)
	vb.box(Vector3(0, 0.75, 0), Vector3(0.55, 1.5, 0.55), red)
	vb.box(Vector3(0, 0.75, 0), Vector3(0.45, 1.5, 0.65), red)
	vb.box(Vector3(0, 0.75, 0), Vector3(0.65, 1.5, 0.45), red)
	vb.box(Vector3(0, 1.55, 0), Vector3(0.6, 0.12, 0.6), BuildingGen.BLACK)
	vb.box(Vector3(0, 1.25, 0.34), Vector3(0.3, 0.06, 0.03), BuildingGen.BLACK)
	vb.box(Vector3(0, 0.05, 0), Vector3(0.6, 0.1, 0.6), BuildingGen.BLACK)

static func _bin(vb: VoxelBuilder) -> void:
	vb.box(Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 0.5), Color(0.1, 0.12, 0.1))
	vb.box(Vector3(0, 1.02, 0), Vector3(0.56, 0.06, 0.56), Color(0.7, 0.6, 0.2))

static func _bench(vb: VoxelBuilder) -> void:
	var wood := Color(0.45, 0.3, 0.18)
	var iron := Color(0.1, 0.1, 0.1)
	vb.box(Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.45), wood)
	vb.box(Vector3(0, 0.8, -0.22), Vector3(1.8, 0.4, 0.06), wood)
	for x in [-0.8, 0.8]:
		vb.box(Vector3(x, 0.4, 0), Vector3(0.08, 0.8, 0.5), iron)

static func _bus_stop(vb: VoxelBuilder) -> void:
	var frame := Color(0.25, 0.26, 0.28)
	vb.box(Vector3(0, 1.25, -0.6), Vector3(3.0, 2.5, 0.06), Color(0.6, 0.7, 0.75, 0.8))
	vb.box(Vector3(-1.5, 1.25, 0), Vector3(0.08, 2.5, 1.2), frame)
	vb.box(Vector3(1.5, 1.25, 0), Vector3(0.08, 2.5, 1.2), frame)
	vb.box(Vector3(0, 2.55, 0), Vector3(3.2, 0.1, 1.4), frame)
	vb.box(Vector3(0, 0.5, -0.4), Vector3(2.2, 0.06, 0.3), frame)
	vb.box(Vector3(1.9, 1.5, 0.4), Vector3(0.08, 3.0, 0.08), frame)
	vb.box(Vector3(1.9, 2.9, 0.4), Vector3(0.06, 0.5, 0.5), Color(0.85, 0.1, 0.1, 0.5))  # roundel
	vb.box(Vector3(1.9, 2.9, 0.4), Vector3(0.08, 0.12, 0.6), Color(0.1, 0.15, 0.6, 0.5))

static func _bollard(vb: VoxelBuilder) -> void:
	vb.box(Vector3(0, 0.45, 0), Vector3(0.22, 0.9, 0.22), Color(0.08, 0.08, 0.08))
	vb.box(Vector3(0, 0.75, 0), Vector3(0.24, 0.06, 0.24), Color(0.75, 0.6, 0.2))

static func _belisha(vb: VoxelBuilder) -> void:
	for i in 10:
		vb.box(Vector3(0, 0.12 + i * 0.25, 0), Vector3(0.12, 0.25, 0.12), Color(0.05, 0.05, 0.05) if i % 2 == 0 else Color(0.95, 0.95, 0.95))
	vb.box(Vector3(0, 2.75, 0), Vector3(0.4, 0.4, 0.4), Color(1.0, 0.6, 0.05, 0.3))

static func _signal(vb: VoxelBuilder) -> void:
	var pole := Color(0.12, 0.12, 0.12)
	vb.box(Vector3(0, 1.4, 0), Vector3(0.14, 2.8, 0.14), pole)
	vb.box(Vector3(0, 3.1, 0.05), Vector3(0.4, 1.1, 0.3), pole)
	vb.box(Vector3(0, 3.1, 0.02), Vector3(0.6, 1.3, 0.08), Color(0.9, 0.9, 0.9))  # backboard

static func _cone(vb: VoxelBuilder) -> void:
	vb.box(Vector3(0, 0.03, 0), Vector3(0.45, 0.06, 0.45), Color(0.1, 0.1, 0.1))
	vb.box(Vector3(0, 0.25, 0), Vector3(0.28, 0.4, 0.28), Color(1, 0.4, 0.05))
	vb.box(Vector3(0, 0.35, 0), Vector3(0.3, 0.08, 0.3), Color(0.95, 0.95, 0.95))
	vb.box(Vector3(0, 0.55, 0), Vector3(0.14, 0.2, 0.14), Color(1, 0.4, 0.05))

static func _barrier(vb: VoxelBuilder) -> void:
	for i in 6:
		vb.box(Vector3(-1.25 + i * 0.5, 0.9, 0), Vector3(0.5, 0.25, 0.08), Color(0.9, 0.1, 0.1) if i % 2 == 0 else Color(0.95, 0.95, 0.95))
	for x in [-1.3, 1.3]:
		vb.box(Vector3(x, 0.5, 0), Vector3(0.08, 1.0, 0.6), Color(0.2, 0.2, 0.2))

static func _container(vb: VoxelBuilder, variant: int) -> void:
	var cols := [Color(0.7, 0.15, 0.1), Color(0.1, 0.3, 0.6), Color(0.15, 0.45, 0.2), Color(0.8, 0.55, 0.1), Color(0.5, 0.5, 0.52), Color(0.35, 0.15, 0.4)]
	var c: Color = cols[variant % cols.size()]
	vb.box(Vector3(0, 1.3, 0), Vector3(12.0, 2.6, 2.44), c)
	var x := -5.8
	while x < 6.0:
		vb.box(Vector3(x, 1.3, 0), Vector3(0.1, 2.5, 2.5), c.darkened(0.2))
		x += 0.6
