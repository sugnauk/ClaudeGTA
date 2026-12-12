extends RefCounted
func run(_root):
	var t0 = Time.get_ticks_msec()
	var c = load("res://scripts/world/city_layout.gd").new(1337)
	c.generate()
	print("layout ms: ", Time.get_ticks_msec() - t0, " nodes ", c.nodes.size(), " edges ", c.edges.size(), " buildings ", c.buildings.size(), " props ", c.props.size(), " sites ", c.sites.size())
	var img = Image.create(1400, 1000, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2,0.25,0.2))
	for x in range(0,1400,4):
		for z in range(0,1000,4):
			var p = Vector2(x-700, z-500)
			if c.in_river(p): img.fill_rect(Rect2i(x,z,4,4), Color(0.2,0.3,0.5))
	for e in c.edges:
		var a = c.nodes[e.a]; var b = c.nodes[e.b]
		var n = int(a.distance_to(b))+1
		for k in n:
			var p = a.lerp(b, float(k)/n)
			var w = int(e.w/2)
			img.fill_rect(Rect2i(int(p.x+700)-w/2, int(p.y+500)-w/2, max(1,w), max(1,w)), Color(1,1,0) if e.bridge else (Color(0.9,0.9,0.9) if e.kind=="main" else Color(0.6,0.6,0.6)))
	for b in c.buildings:
		var col = Color(0.8,0.4,0.3) if b.site=="" else Color(1,0,1)
		var ax = Vector2(b.front.y, -b.front.x)
		for i in range(-int(b.w/2), int(b.w/2)):
			for j in range(-int(b.d/2), int(b.d/2)):
				var p = b.p + ax*i + b.front*j
				img.set_pixel(clamp(int(p.x+700),0,1399), clamp(int(p.y+500),0,999), col)
	for i in c.nodes.size():
		if c.node_info[i].roundabout:
			img.fill_rect(Rect2i(int(c.nodes[i].x+700)-6, int(c.nodes[i].y+500)-6, 12, 12), Color(0,1,1))
	img.save_png("/tmp/claude-0/s/487801737889/scratchpad/layout.png")
	var missing = []
	for s in ["player_flat","shop_south","shop_east","shop_north","shop_west","clothes_shop","hardware_shop","pub_south","pub_central","nightclub","bank","jewellers","police_south","police_central","hospital","torque_lab","kwik_fix","dealer_south","dealer_west","dealer_docks","chop_shop","scrapyard","impound","gang_borough","gang_docklands","gang_motorclub","gang_night","gang_consortium","gang_independent","taxi_rank","bus_depot","parcel_depot","haulage_yard","recovery_depot","security_firm","gunsmith","restaurant","hotel","warehouse_east","lockup_south","lockup_north","flat_north","house_south","house_north","lux_apartment","penthouse","mansion","commercial_tower","clothes_shop_west","shop_docks"]:
		if not c.sites.has(s): missing.append(s)
	print("missing sites: ", missing)
	return 0
