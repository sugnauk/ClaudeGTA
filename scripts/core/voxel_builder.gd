class_name VoxelBuilder
extends RefCounted
## Accumulates voxel-style boxes/quads into a single vertex-coloured ArrayMesh.
## All voxel assets (buildings, vehicles, characters, props) are generated through
## this class so the art style (resolution, palette treatment, emission encoding)
## stays consistent. Hidden-face removal is done for boxes that request it.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
var jitter := 0.04
var rng := RandomNumberGenerator.new()

const FACE_NORMALS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
# face bit flags
const F_XP := 1
const F_XN := 2
const F_YP := 4
const F_YN := 8
const F_ZP := 16
const F_ZN := 32
const F_ALL := 63
const F_NO_BOTTOM := 55

func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value

func clear() -> void:
	verts.clear(); norms.clear(); cols.clear(); idx.clear()

func vertex_count() -> int:
	return verts.size()

static func lin(c: Color) -> Color:
	var l := c.srgb_to_linear()
	l.a = c.a
	return l

func _vary(c: Color) -> Color:
	if jitter <= 0.0:
		return lin(c)
	var v := 1.0 + rng.randf_range(-jitter, jitter)
	return lin(Color(clampf(c.r * v, 0, 1), clampf(c.g * v, 0, 1), clampf(c.b * v, 0, 1), c.a))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var i := verts.size()
	verts.append(a); verts.append(b); verts.append(c); verts.append(d)
	for k in 4:
		norms.append(n)
		cols.append(col)
	# Godot uses clockwise winding for front faces.
	idx.append(i); idx.append(i + 1); idx.append(i + 2)
	idx.append(i); idx.append(i + 2); idx.append(i + 3)

## Axis-aligned box centred at `c` with full size `s`.
func box(c: Vector3, s: Vector3, col: Color, faces: int = F_ALL) -> void:
	var h := s * 0.5
	var x0 := c.x - h.x; var x1 := c.x + h.x
	var y0 := c.y - h.y; var y1 := c.y + h.y
	var z0 := c.z - h.z; var z1 := c.z + h.z
	var cc := _vary(col)
	if faces & F_XP:
		_quad(Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.RIGHT, cc)
	if faces & F_XN:
		_quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, cc)
	if faces & F_YP:
		_quad(Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3.UP, cc)
	if faces & F_YN:
		_quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3.DOWN, cc)
	if faces & F_ZP:
		_quad(Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.BACK, cc)
	if faces & F_ZN:
		_quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.FORWARD, cc)

## Box from min corner.
func box_min(mn: Vector3, s: Vector3, col: Color, faces: int = F_ALL) -> void:
	box(mn + s * 0.5, s, col, faces)

## Oriented box: `xf` places the box centre; size in local axes.
func box_t(xf: Transform3D, s: Vector3, col: Color, faces: int = F_ALL) -> void:
	var start := verts.size()
	box(Vector3.ZERO, s, col, faces)
	for i in range(start, verts.size()):
		verts[i] = xf * verts[i]
		norms[i] = (xf.basis * norms[i]).normalized()

## Flat quad on the XZ plane given 4 points (any winding); y taken from points.
func flat_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var cc := _vary(col)
	var n := (b - a).cross(c - a)
	if n.y > 0.0:
		_quad(a, d, c, b, Vector3.UP, cc)
	else:
		_quad(a, b, c, d, Vector3.UP, cc)

## Upward-facing convex polygon (triangle fan).
func flat_poly(pts: PackedVector3Array, col: Color) -> void:
	if pts.size() < 3:
		return
	var cc := _vary(col)
	var i0 := verts.size()
	for p in pts:
		verts.append(p); norms.append(Vector3.UP); cols.append(cc)
	# determine winding
	var area := 0.0
	for i in pts.size():
		var p1 := pts[i]; var p2 := pts[(i + 1) % pts.size()]
		area += p1.x * p2.z - p2.x * p1.z
	for i in range(1, pts.size() - 1):
		if area > 0.0:
			idx.append(i0); idx.append(i0 + i); idx.append(i0 + i + 1)
		else:
			idx.append(i0); idx.append(i0 + i + 1); idx.append(i0 + i)

## Segment strip on ground: thick line from a to b of width w (XZ), at height y.
func strip(a: Vector3, b: Vector3, w: float, col: Color, y: float = -9999.0) -> void:
	var d := b - a
	d.y = 0
	if d.length_squared() < 0.0001:
		return
	var r := d.normalized().cross(Vector3.UP) * (w * 0.5)
	var ya := a.y if y < -9000 else y
	var yb := b.y if y < -9000 else y
	flat_quad(Vector3(a.x, ya, a.z) - r, Vector3(a.x, ya, a.z) + r, Vector3(b.x, yb, b.z) + r, Vector3(b.x, yb, b.z) - r, col)

## Oriented wall/box between two ground points with height & thickness.
func wall(a: Vector3, b: Vector3, height: float, thick: float, col: Color, base_y: float = 0.0) -> void:
	var d := b - a
	d.y = 0
	var l := d.length()
	if l < 0.01:
		return
	var mid := (a + b) * 0.5
	mid.y = base_y + height * 0.5
	var basis := Basis(Vector3.UP, atan2(-d.z, d.x))
	box_t(Transform3D(basis, mid), Vector3(l, height, thick), col)

## Stepped (voxel) pitched roof. Ridge runs along X if along_x else Z.
func stepped_roof(c: Vector3, w: float, d: float, h: float, col: Color, along_x: bool = true, step: float = 0.25) -> void:
	var steps := maxi(1, int(round(h / step)))
	var span := d if along_x else w
	for i in steps:
		var t := float(i) / steps
		var cur := span * (1.0 - t)
		if cur < step:
			break
		var y := c.y + i * step + step * 0.5
		if along_x:
			box(Vector3(c.x, y, c.z), Vector3(w, step, cur), col, F_NO_BOTTOM)
		else:
			box(Vector3(c.x, y, c.z), Vector3(cur, step, d), col, F_NO_BOTTOM)

## Append another builder's geometry transformed by xf.
func append(other: VoxelBuilder, xf: Transform3D = Transform3D.IDENTITY) -> void:
	var base := verts.size()
	for i in other.verts.size():
		verts.append(xf * other.verts[i])
		norms.append((xf.basis * other.norms[i]).normalized())
		cols.append(other.cols[i])
	for i in other.idx:
		idx.append(base + i)

func build(mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func build_instance(material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = build()
	mi.material_override = material if material else Game.voxel_mat
	return mi
