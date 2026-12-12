extends Node
## Chunk-based streaming of detailed voxel meshes around the camera/player.
## LOD meshes for every chunk stay resident; detail chunks are generated within
## DETAIL_RADIUS (spread over frames with a time budget) and freed beyond
## UNLOAD_RADIUS. Also streams site visuals and a small pool of real street lights.

const DETAIL_RADIUS := 230.0
const UNLOAD_RADIUS := 320.0
const SITE_RADIUS := 170.0
const FRAME_BUDGET_MS := 9

var world = null
var loaded := {}          # chunk -> Node3D
var focus_override := Vector3.INF
var lamp_lights: Array[OmniLight3D] = []
var lamp_grid := {}
var _lamp_t := 0.0
var _site_t := 0.0
var stats_built := 0

func setup(w) -> void:
	world = w
	loaded.clear()
	lamp_grid.clear()
	for p in w.city.props:
		if p.t == "lamp":
			var k := Vector2i(floori(p.p.x / 40.0), floori(p.p.z / 40.0))
			if not lamp_grid.has(k): lamp_grid[k] = []
			lamp_grid[k].append(p.p)
	for l in lamp_lights:
		if is_instance_valid(l):
			l.queue_free()
	lamp_lights.clear()
	for i in 6:
		var l := OmniLight3D.new()
		l.omni_range = 16.0
		l.light_energy = 0.0
		l.light_color = Color(1.0, 0.78, 0.5)
		l.shadow_enabled = false
		w.add_child(l)
		lamp_lights.append(l)

func focus() -> Vector3:
	if focus_override != Vector3.INF:
		return focus_override
	var cam := get_viewport().get_camera_3d()
	if Game.player and is_instance_valid(Game.player):
		return Game.player_node_3d().global_position
	if cam:
		return cam.global_position
	return Game.START_POS

func _process(delta: float) -> void:
	if world == null or not world.ready_done:
		return
	update_streaming(false)
	_site_t -= delta
	if _site_t <= 0.0:
		_site_t = 0.5
		_update_sites()
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 0.4
		_update_lamps()

## Build all needed chunks immediately when `blocking` (used during loading).
func update_streaming(blocking: bool) -> void:
	var f := focus()
	var fc := Vector2(f.x, f.z)
	var want := []
	var cr := ChunkBuilder.chunk_range()
	var r := int(ceil(DETAIL_RADIUS / CityLayout.CHUNK)) + 1
	var cc := CityLayout.chunk_of(f)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var ch := cc + Vector2i(dx, dz)
			if not cr.has_point(ch):
				continue
			var center := Vector2((ch.x + 0.5) * CityLayout.CHUNK, (ch.y + 0.5) * CityLayout.CHUNK)
			var d := center.distance_to(fc) - CityLayout.CHUNK * 0.5
			if d < DETAIL_RADIUS and not loaded.has(ch):
				want.append([d, ch])
	want.sort_custom(func(a, b): return a[0] < b[0])
	var t0 := Time.get_ticks_msec()
	for w in want:
		_load_chunk(w[1])
		if not blocking and Time.get_ticks_msec() - t0 > FRAME_BUDGET_MS:
			break
	for ch in loaded.keys():
		var center := Vector2((ch.x + 0.5) * CityLayout.CHUNK, (ch.y + 0.5) * CityLayout.CHUNK)
		if center.distance_to(fc) - CityLayout.CHUNK * 0.5 > UNLOAD_RADIUS:
			_unload_chunk(ch)

func _load_chunk(ch: Vector2i) -> void:
	var node: Node3D = world.builder.build_chunk(ch)
	world.chunk_root.add_child(node)
	loaded[ch] = node
	stats_built += 1
	if world.lod_nodes.has(ch):
		world.lod_nodes[ch].visible = false

func _unload_chunk(ch: Vector2i) -> void:
	var n: Node3D = loaded[ch]
	n.queue_free()
	loaded.erase(ch)
	if world.lod_nodes.has(ch):
		world.lod_nodes[ch].visible = true

func _update_sites() -> void:
	var f := focus()
	for id in world.sites.keys():
		var s: SiteNode = world.sites[id]
		var d := Game.flat_dist(s.global_position, f)
		if d < SITE_RADIUS:
			s.build_visual()
		elif d > SITE_RADIUS + 60.0 and s.visual:
			s.free_visual()

func _update_lamps() -> void:
	var nf := TimeManager.night_factor()
	var f := focus()
	var near := []
	if nf > 0.05:
		var k := Vector2i(floori(f.x / 40.0), floori(f.z / 40.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for p in lamp_grid.get(k + Vector2i(dx, dz), []):
					near.append(p)
		near.sort_custom(func(a, b): return a.distance_squared_to(f) < b.distance_squared_to(f))
	for i in lamp_lights.size():
		var l := lamp_lights[i]
		if i < near.size() and Game.settings.quality > 0:
			l.global_position = near[i] + Vector3(0, 5.6, 0)
			l.light_energy = nf * 1.6
			l.visible = true
		else:
			l.visible = false

func is_loaded(p: Vector3) -> bool:
	return loaded.has(CityLayout.chunk_of(p))

## Dev tool: regenerate the voxel blocks around a point.
func rebuild_near(p: Vector3) -> void:
	var cc := CityLayout.chunk_of(p)
	for ch in loaded.keys():
		if absi(ch.x - cc.x) <= 1 and absi(ch.y - cc.y) <= 1:
			_unload_chunk(ch)
	update_streaming(true)
