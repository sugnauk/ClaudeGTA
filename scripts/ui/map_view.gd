class_name MapView
extends Control
## Draws the city map (roads, river, parks, landmarks, sites, blips, player).
## Used as the rotating minimap (follow mode) and the full-screen map with
## pan/zoom and waypoint placement.

var follow := true           # minimap mode
var rotate_with_cam := true
var scale_px := 0.9          # pixels per metre
var center := Vector2.ZERO   # world XZ at view centre
var dragging := false
var _press_at := Vector2.ZERO
var _drag_dist := 0.0
var round_mask := false
var _road_cache: Array = []  # [[a, b, w, kind]]
var _cache_built := false

const COL_BG := Color(0.13, 0.15, 0.13, 0.92)
const COL_ROAD := Color(0.62, 0.62, 0.6)
const COL_MAIN := Color(0.85, 0.78, 0.5)
const COL_WATER := Color(0.2, 0.35, 0.55)
const COL_PARK := Color(0.22, 0.38, 0.2)
const SITE_ICONS := {
	"corner_shop": ["S", Color(0.3, 0.9, 0.4)], "clothes": ["C", Color(0.9, 0.5, 0.9)], "hardware": ["H", Color(0.8, 0.6, 0.3)],
	"pub": ["P", Color(0.9, 0.7, 0.2)], "nightclub": ["N", Color(0.8, 0.3, 1.0)], "bank": ["£", Color(0.4, 0.9, 0.6)],
	"jewellers": ["J", Color(0.4, 0.9, 1.0)], "police": ["⛨", Color(0.3, 0.5, 1.0)], "hospital": ["+", Color(1.0, 0.3, 0.3)],
	"customs": ["T", Color(1.0, 0.6, 0.1)], "respray": ["K", Color(1.0, 0.6, 0.1)], "dealer": ["D", Color(0.3, 0.8, 1.0)],
	"chop": ["X", Color(1.0, 0.4, 0.1)], "scrap": ["Y", Color(0.6, 0.6, 0.6)], "impound": ["I", Color(0.4, 0.5, 1.0)],
	"hangout": ["G", Color(1.0, 0.3, 0.3)], "warehouse_site": ["G", Color(1.0, 0.3, 0.3)], "garage_site": ["G", Color(1.0, 0.3, 0.3)],
	"tower_lobby": ["G", Color(1.0, 0.3, 0.3)], "depot": ["W", Color(0.2, 0.9, 1.0)], "office_site": ["O", Color(0.7, 0.7, 0.9)],
	"flat": ["⌂", Color(1, 1, 1)], "house": ["⌂", Color(1, 1, 1)], "apartment": ["⌂", Color(1, 1, 1)], "mansion": ["⌂", Color(1, 1, 1)],
	"restaurant": ["R", Color(0.9, 0.8, 0.5)], "hotel": ["h", Color(0.9, 0.8, 0.5)], "lockup": ["L", Color(0.8, 0.8, 0.8)]}

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if not follow else Control.MOUSE_FILTER_IGNORE

func _build_cache() -> void:
	var c: CityLayout = Game.city
	if c == null:
		return
	_road_cache.clear()
	for e in c.edges:
		_road_cache.append([c.nodes[e.a], c.nodes[e.b], float(e.w), e.kind])
	_cache_built = true

func world_to_view(p: Vector2) -> Vector2:
	var rel := (p - center) * scale_px
	if follow and rotate_with_cam and Game.camera_rig:
		rel = rel.rotated(Game.camera_rig.yaw - PI)
	return size * 0.5 + rel

func view_to_world(v: Vector2) -> Vector2:
	var rel := (v - size * 0.5) / scale_px
	if follow and rotate_with_cam and Game.camera_rig:
		rel = rel.rotated(-(Game.camera_rig.yaw - PI))
	return center + rel

func _process(_d: float) -> void:
	if not visible:
		return
	if follow:
		var pp := Game.player_pos()
		center = Vector2(pp.x, pp.z)
		var v = Game.player_vehicle()
		var spd: float = v.speed if v else 0.0
		scale_px = lerpf(scale_px, lerpf(1.3, 0.6, clampf(spd / 40.0, 0, 1)), 0.05)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if follow:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom(1.15, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom(1.0 / 1.15, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if event.pressed:
				_press_at = event.position
				_drag_dist = 0.0
			elif _drag_dist < 14.0:
				# a tap / click without dragging sets the waypoint (works with touch)
				var wt := view_to_world(event.position)
				UIManager.set_waypoint(Vector3(wt.x, 0, wt.y))
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var w := view_to_world(event.position)
			UIManager.set_waypoint(Vector3(w.x, 0, w.y))
	elif event is InputEventMouseMotion and dragging:
		_drag_dist += event.relative.length()
		center -= event.relative / scale_px
	elif event is InputEventMagnifyGesture:
		_zoom(event.factor, event.position)

func _zoom(f: float, at: Vector2) -> void:
	var before := view_to_world(at)
	scale_px = clampf(scale_px * f, 0.3, 4.0)
	var after := view_to_world(at)
	center += before - after

func _draw() -> void:
	var c: CityLayout = Game.city
	if c == null:
		return
	if not _cache_built:
		_build_cache()
	draw_rect(Rect2(Vector2.ZERO, size), COL_BG)
	var view_r := size.length() * 0.5 / scale_px + 30.0
	# parks
	for pk in c.parks:
		var r: Rect2 = pk.rect if pk is Dictionary else pk
		if r.get_center().distance_to(center) - r.size.length() * 0.5 > view_r:
			continue
		_poly_rect(r, COL_PARK)
	# river
	var pts := PackedVector2Array()
	var step := 12.0
	var x := CityLayout.MIN_X
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	while x <= CityLayout.MAX_X:
		var z := c.river_z_at(x)
		top.append(world_to_view(Vector2(x, z - CityLayout.RIVER_W * 0.5)))
		bot.append(world_to_view(Vector2(x, z + CityLayout.RIVER_W * 0.5)))
		x += step
	for i in range(top.size() - 1):
		draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], bot[i + 1], bot[i]]), COL_WATER)
	# roads
	for rd in _road_cache:
		var a: Vector2 = rd[0]
		var b: Vector2 = rd[1]
		if a.distance_to(center) > view_r + 200 and b.distance_to(center) > view_r + 200:
			continue
		var w := maxf(1.5, rd[2] * scale_px * 0.8)
		draw_line(world_to_view(a), world_to_view(b), COL_MAIN if rd[3] == "main" else COL_ROAD, w)
	# district labels (full map)
	if not follow:
		var labels := {"south": Vector2(-150, 300), "central": Vector2(-60, -200), "west": Vector2(-560, -250), "north": Vector2(-60, -430), "east": Vector2(300, -260), "canary": Vector2(560, 60), "docklands": Vector2(500, 380)}
		for k in labels.keys():
			var lp := world_to_view(labels[k])
			draw_string(get_theme_default_font(), lp - Vector2(60, 0), CityLayout.DISTRICTS[k].name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, 0.45))
	# sites
	if Game.world:
		for id in Game.world.sites.keys():
			var s: SiteNode = Game.world.sites[id]
			var p2 := Vector2(s.global_position.x, s.global_position.z)
			if p2.distance_to(center) > view_r:
				continue
			var icon: Array = SITE_ICONS.get(s.kind, ["•", Color.WHITE])
			if s.kind in ["flat", "house", "apartment", "mansion"]:
				var pd := PropertyManager.property_for_site(id)
				if pd == null or not PropertyManager.owns(pd.id):
					if follow:
						continue
					icon = ["⌂", Color(0.6, 0.6, 0.6)]
			_icon(world_to_view(p2), icon[0], icon[1], 9.0 if follow else 11.0)
	# blips
	for b in UIManager.blips.values():
		var bp: Vector3 = UIManager.blip_pos(b)
		if bp == Vector3.INF:
			continue
		var vp := world_to_view(Vector2(bp.x, bp.z))
		if follow:
			vp = vp.clamp(Vector2(8, 8), size - Vector2(8, 8))
		draw_circle(vp, 7.0, Color(0, 0, 0, 0.7))
		draw_circle(vp, 5.5, b.color)
	# police units
	for u in PoliceManager.units:
		if is_instance_valid(u):
			var up := world_to_view(Vector2(u.global_position.x, u.global_position.z))
			var blink := fmod(Time.get_ticks_msec() / 250.0, 2.0) < 1.0
			draw_circle(up, 4.0, Color(1, 0.2, 0.2) if blink else Color(0.2, 0.4, 1))
	# search radius
	if WantedManager.stars > 0 and not WantedManager.seen:
		var lp2 := world_to_view(Vector2(WantedManager.last_seen.x, WantedManager.last_seen.z))
		draw_arc(lp2, WantedManager.search_radius * scale_px, 0, TAU, 48, Color(1, 0.3, 0.3, 0.6), 2.0)
	# player arrow
	var pp := Game.player_pos()
	var pv := world_to_view(Vector2(pp.x, pp.z))
	var yaw := 0.0
	var n3 = Game.player_node_3d()
	if n3:
		yaw = n3.global_rotation.y
	var dir := Vector2(sin(yaw), cos(yaw))
	if follow and rotate_with_cam and Game.camera_rig:
		dir = dir.rotated(Game.camera_rig.yaw - PI)
	var perp := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([pv + dir * 10, pv - dir * 6 + perp * 6, pv - dir * 3, pv - dir * 6 - perp * 6]), Color(1, 1, 1))
	# north marker
	if follow:
		var north := Vector2(0, -1)
		if rotate_with_cam and Game.camera_rig:
			north = north.rotated(Game.camera_rig.yaw - PI)
		var np := (size * 0.5 + north * (size.x * 0.5 - 12)).clamp(Vector2(10, 10), size - Vector2(10, 10))
		draw_circle(np, 9, Color(0, 0, 0, 0.8))
		draw_string(get_theme_default_font(), np + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.4, 0.4))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.9), false, 3.0)

func _poly_rect(r: Rect2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([world_to_view(r.position), world_to_view(Vector2(r.end.x, r.position.y)), world_to_view(r.end), world_to_view(Vector2(r.position.x, r.end.y))]), col)

func _icon(p: Vector2, t: String, col: Color, r: float) -> void:
	draw_circle(p, r, Color(0, 0, 0, 0.75))
	draw_string(get_theme_default_font(), p + Vector2(-r * 0.55, r * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.3), col)
