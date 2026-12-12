extends Node
## All UI, built in code: main menu, loading screen, HUD, pause menu,
## settings/controls, full map, the smartphone (the main economy interface:
## contracts, jobs, races, bank, vehicles, market, property, businesses,
## gangs, skills, stats, settings, save) and every shop/service window.
## No placeholder screens: every button does something.

signal waypoint_set(pos: Vector3)

var layer: CanvasLayer
var hud: HUD
var root: Control
var windows: Array = []          # [{panel, title, builder}]
var phone: PanelContainer
var phone_box: VBoxContainer
var phone_title: Label
var phone_open := false
var phone_app := ""
var map_panel: Control
var map_view: MapView
var menu: Control
var loading: Control
var loading_bar: ProgressBar
var loading_l: Label
var fade_rect: ColorRect
var blips := {}
var hud_hidden := false
var _blip_t := 0.0
var theme: Theme
var touch: TouchControls
var map_hint: Label
var touch_mode := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	theme = _make_theme()
	root.theme = theme
	hud = HUD.new()
	root.add_child(hud)
	_build_phone()
	_build_map()
	touch = TouchControls.new()
	root.add_child(touch)
	var tc := int(Game.settings.get("touch_controls", 0))
	set_touch_mode(tc == 1 or (tc == 0 and DisplayServer.is_touchscreen_available()))
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.07, 0.08, 0.1, 0.94)
	panel.border_color = Color(0.85, 0.7, 0.25)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(6)
	panel.set_content_margin_all(14)
	t.set_stylebox("panel", "PanelContainer", panel)
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.18, 0.2, 0.24)
	btn.set_corner_radius_all(4)
	btn.set_content_margin_all(8)
	var btn_h := btn.duplicate()
	btn_h.bg_color = Color(0.85, 0.7, 0.25)
	var btn_d := btn.duplicate()
	btn_d.bg_color = Color(0.12, 0.12, 0.13)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_h)
	t.set_stylebox("focus", "Button", btn_h)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_color("font_hover_color", "Button", Color(0.05, 0.05, 0.05))
	t.set_color("font_focus_color", "Button", Color(0.05, 0.05, 0.05))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.45))
	return t

func set_touch_mode(on: bool) -> void:
	touch_mode = on
	touch.enabled = on
	if not on:
		touch.release_all()
	Game.set_touch_bindings(on)
	hud.set_touch_layout(on)
	if map_hint:
		map_hint.text = ("Drag to pan • Pinch or +/− to zoom • Tap to set waypoint" if on else "Drag to pan • Wheel to zoom • Click to set waypoint • M / Esc to close")
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func any_window_blocking() -> bool:
	return windows.size() > 0 or (menu != null and is_instance_valid(menu))

func any_window() -> bool:
	return windows.size() > 0 or map_panel.visible or (menu != null and is_instance_valid(menu))

func _update_mouse() -> void:
	var need := any_window() or phone_open or not Game.is_playing
	if need:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not OS.has_feature("web") and not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# On web, pointer lock needs a user gesture: captured on next click in _input.
	Game.paused_by_ui = any_window() or phone_open
	get_tree().paused = Game.is_playing and any_window()

# ================================================================ input
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Game.is_playing and not any_window() and not phone_open and not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not Game.is_playing:
		return
	if event.is_action_pressed("pause"):
		if windows.size() > 0:
			close_top()
		elif map_panel.visible:
			toggle_map()
		elif phone_open:
			toggle_phone()
		else:
			open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("phone") and windows.is_empty() and not map_panel.visible:
		toggle_phone()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map") and windows.is_empty():
		toggle_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_save"):
		SaveManager.save_game()

# ================================================================ HUD helpers
func show_banner(text: String, col: Color = Color.WHITE) -> void:
	hud.banner(text, col)

func show_report(title: String, lines: Array) -> void:
	_open(title, func(box):
		for l in lines:
			if str(l) != "":
				_text(box, str(l))
		_button(box, "OK", close_top))

func fade(cb: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.4)
	tw.tween_callback(cb)
	tw.tween_interval(0.3)
	tw.tween_property(fade_rect, "color:a", 0.0, 0.5)

func confirm(text: String, cb: Callable) -> void:
	_open("Confirm", func(box):
		_text(box, text)
		var h := HBoxContainer.new()
		box.add_child(h)
		_button(h, "Yes", func():
			close_top()
			cb.call())
		_button(h, "No", close_top))

# ---------------------------------------------------------------- blips
func add_blip(id: String, target, icon: String = "", col: Color = Color.WHITE, life: float = 0.0) -> void:
	blips[id] = {"target": target, "icon": icon, "color": col, "life": life}

func remove_blip(id: String) -> void:
	blips.erase(id)

func blip_pos(b: Dictionary) -> Vector3:
	var t = b.target
	if t is Vector3:
		return t
	if t is Node3D and is_instance_valid(t):
		return t.global_position
	return Vector3.INF

func set_waypoint(p: Vector3) -> void:
	add_blip("waypoint", p, "waypoint", Color(0.9, 0.3, 0.9))
	waypoint_set.emit(p)
	Game.toast("Waypoint set", "info")

func _process(delta: float) -> void:
	_blip_t -= delta
	if _blip_t <= 0.0:
		_blip_t = 1.0
		for id in blips.keys():
			var b: Dictionary = blips[id]
			if b.target is Node3D and not is_instance_valid(b.target):
				blips.erase(id)
				continue
			if b.life > 0.0:
				b.life -= 1.0
				if b.life <= 0.0:
					blips.erase(id)
		if blips.has("waypoint") and Game.flat_dist(Game.player_pos(), blips.waypoint.target) < 15.0:
			blips.erase("waypoint")
	if phone_open and phone_app != "" and Engine.get_process_frames() % 30 == 0 and phone_app in ["bank", "stats"]:
		_phone_show(phone_app)

# ================================================================ windows
func _open(title: String, builder: Callable, width: float = 760.0) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 200)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var tl := Label.new()
	tl.text = title
	tl.add_theme_font_size_override("font_size", 30)
	tl.add_theme_color_override("font_color", Color(0.95, 0.8, 0.3))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var close := Button.new()
	close.text = " X "
	close.pressed.connect(close_top)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width - 30, 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	root.add_child(panel)
	var w := {"panel": panel, "title": title, "builder": builder, "box": box, "scroll": scroll}
	windows.append(w)
	_rebuild(w)
	_update_mouse()
	AudioManager.play("ui_click", 0.4)

func _rebuild(w: Dictionary) -> void:
	var box: VBoxContainer = w.box
	for c in box.get_children():
		c.queue_free()
	w.builder.call(box)
	await get_tree().process_frame
	if not is_instance_valid(box):
		return
	var h := minf(box.get_combined_minimum_size().y + 10, 760.0)
	w.scroll.custom_minimum_size.y = h
	var panel: PanelContainer = w.panel
	panel.reset_size()
	panel.position = (Vector2(1920, 1080) - panel.size) * 0.5

func refresh() -> void:
	if windows.size() > 0:
		_rebuild(windows[-1])

func close_top() -> void:
	if windows.is_empty():
		return
	var w: Dictionary = windows.pop_back()
	w.panel.queue_free()
	AudioManager.play("ui_back", 0.4)
	_update_mouse()

func close_all() -> void:
	while windows.size() > 0:
		close_top()

func _text(box: Control, t: String, size: int = 20, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 600
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)
	return l

func _button(box: Control, t: String, cb: Callable, enabled: bool = true) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = not enabled
	b.pressed.connect(func():
		AudioManager.play("ui_click", 0.4)
		cb.call())
	box.add_child(b)
	return b

func _row(box: Control, t: String, buttons: Array, col: Color = Color.WHITE) -> void:
	var h := HBoxContainer.new()
	box.add_child(h)
	var l := Label.new()
	l.text = t
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 340
	l.add_theme_color_override("font_color", col)
	h.add_child(l)
	for bd in buttons:
		_button(h, bd[0], bd[1], bd[2] if bd.size() > 2 else true)

func _slider(box: Control, label: String, val: float, mn: float, mx: float, cb: Callable, step: float = 0.05) -> void:
	var h := HBoxContainer.new()
	box.add_child(h)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 300
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.custom_minimum_size.x = 300
	s.value_changed.connect(cb)
	h.add_child(s)

func _check(box: Control, label: String, val: bool, cb: Callable) -> void:
	var c := CheckButton.new()
	c.text = label
	c.button_pressed = val
	c.toggled.connect(cb)
	box.add_child(c)

# ================================================================ shops
func _shop_items(kind: String) -> Array:
	var out := []
	for it in InventoryManager.db.values():
		if it.shops.has(kind):
			out.append(it)
	out.sort_custom(func(a, b): return a.price < b.price)
	return out

func open_shop(kind: String) -> void:
	var titles := {"corner_shop": "Locali Express", "hardware": "Hardware Store", "gunsmith": "Under the Counter", "clothes": "Clothes Shop", "pub": "Bar"}
	_open(titles.get(kind, "Shop"), func(box):
		_text(box, "Cash: %s" % Game.money_str(EconomyManager.cash + EconomyManager.bank), 18, Color(0.6, 1, 0.6))
		for it in _shop_items(kind):
			var price := int(it.price * (1.0 - SkillManager.haggle()))
			_row(box, "%s — %s\n%s" % [it.display_name, Game.money_str(price), it.description], [["Buy", func():
				if EconomyManager.spend(price, it.display_name):
					if InventoryManager.add_item(it.id, 1 if it.kind != "ammo" else it.stack):
						if it.kind == "weapon" and Game.player:
							Game.player.mag[it.id] = it.mag_size
					else:
						EconomyManager.add(price, "Refund")
				refresh()]])
		if InventoryManager.items.size() > 0:
			_text(box, "Sell items", 22, Color(0.95, 0.8, 0.3))
			for id in InventoryManager.items.keys():
				var it2: ItemData = InventoryManager.item(id)
				if it2 and it2.kind in ["valuable"] or (it2 and kind == "gunsmith" and it2.kind == "weapon"):
					var val := int(it2.price * 0.5)
					_row(box, "%s x%d — %s each" % [it2.display_name, InventoryManager.count(id), Game.money_str(val)], [["Sell", func():
						if InventoryManager.remove_item(id, 1):
							EconomyManager.add(val, "Sold " + it2.display_name, it2.illegal)
						refresh()]]))

func open_bank() -> void:
	_open("Sterling & Crowe", func(box): _bank_contents(box))

func _bank_contents(box: Control) -> void:
	_text(box, "Cash %s   •   Bank %s   •   Dirty %s" % [Game.money_str(EconomyManager.cash), Game.money_str(EconomyManager.bank), Game.money_str(EconomyManager.dirty)], 22)
	var h := HBoxContainer.new()
	box.add_child(h)
	for amt in [100, 1000, 10000]:
		_button(h, "Deposit %s" % Game.money_str(amt), func():
			EconomyManager.deposit(amt)
			_refresh_any())
	_button(h, "Deposit all", func():
		EconomyManager.deposit(EconomyManager.cash)
		_refresh_any())
	var h2 := HBoxContainer.new()
	box.add_child(h2)
	for amt in [100, 1000, 10000]:
		_button(h2, "Withdraw %s" % Game.money_str(amt), func():
			EconomyManager.withdraw(amt)
			_refresh_any())
	_text(box, "Cash is partly lost when you're hospitalised or arrested. The bank is safe. Dirty money must be laundered through a business.", 16, Color(0.7, 0.7, 0.7))
	_text(box, "Recent transactions", 20, Color(0.95, 0.8, 0.3))
	for e in EconomyManager.log.slice(0, 12):
		_text(box, "%s   %s   %s" % [e.t, ("+" if e.amount >= 0 else "") + Game.money_str(e.amount), e.reason], 16, Color(0.6, 1, 0.6) if e.amount >= 0 else Color(1, 0.6, 0.6))

func _refresh_any() -> void:
	if windows.size() > 0:
		refresh()
	elif phone_open:
		_phone_show(phone_app)

func open_wardrobe(is_shop: bool) -> void:
	var p = Game.player
	var app: Dictionary = p.appearance.duplicate()
	var parts := [["top", "Top", CharacterModel.TOPS.size() - 4], ["top_col", "Top colour", CharacterModel.CLOTH.size()], ["legs", "Legs", CharacterModel.LEGS.size()],
		["legs_col", "Legs colour", CharacterModel.CLOTH.size()], ["shoes", "Shoes", CharacterModel.SHOES.size()], ["shoes_col", "Shoe colour", CharacterModel.CLOTH.size()],
		["hat", "Hat", 4], ["hat_col", "Hat colour", CharacterModel.CLOTH.size()], ["hair", "Hair", CharacterModel.HAIRS.size()], ["hair_col", "Hair colour", CharacterModel.HAIR_COLS.size()],
		["acc", "Accessory", CharacterModel.ACCS.size()], ["jewel", "Jewellery", CharacterModel.JEWEL.size()], ["skin", "Skin tone", CharacterModel.SKIN.size()]]
	var price_each := 45 if is_shop else 0
	_open("Clothes shop" if is_shop else "Wardrobe", func(box):
		_text(box, "Changing your look helps after a crime — witnesses describe your clothes." if is_shop else "Change into anything you own.", 16, Color(0.7, 0.7, 0.7))
		for part in parts:
			if not is_shop and part[0] in ["skin"]:
				pass
			var key: String = part[0]
			var cur := int(app.get(key, 0))
			_row(box, "%s: %d" % [part[1], cur + 1], [["<", func():
				app[key] = posmod(cur - 1, part[2])
				p.set_appearance(app)
				refresh()], [">", func():
				app[key] = posmod(cur + 1, part[2])
				p.set_appearance(app)
				refresh()]])
		if is_shop:
			_button(box, "Buy outfit (%s)" % Game.money_str(price_each * 3), func():
				if EconomyManager.spend(price_each * 3, "Clothes"):
					InventoryManager.owned_clothes.append(app.duplicate())
					WantedManager.unseen_t += 6.0
					Game.toast("New look!", "success")
					close_top())
		else:
			_button(box, "Done", close_top)
			if InventoryManager.owned_clothes.size() > 0:
				_text(box, "Saved outfits", 20, Color(0.95, 0.8, 0.3))
				for i in InventoryManager.owned_clothes.size():
					_button(box, "Outfit %d" % (i + 1), func():
						p.set_appearance(InventoryManager.owned_clothes[i])
						close_top()))

func open_property(id: String) -> void:
	var pd: PropertyData = PropertyManager.db[id]
	_open(pd.display_name, func(box):
		_text(box, pd.description)
		_text(box, "Price: %s   Garage: %d   Stash: %d   Rent income: %s/day%s" % [Game.money_str(pd.price), pd.garage_slots, pd.stash_slots, Game.money_str(pd.rent_income), "   Heist planning board" if pd.planning else ""], 18)
		if PropertyManager.owns(id):
			_text(box, "You own this.", 20, Color(0.5, 1, 0.5))
			if id != "wendover_flat":
				_button(box, "Sell for %s" % Game.money_str(int(pd.price * 0.6)), func():
					PropertyManager.sell(id)
					close_top())
		else:
			_button(box, "Buy", func():
				if PropertyManager.buy(id):
					close_top(), EconomyManager.can_afford(pd.price)))

func open_stash(id: String) -> void:
	_open("Stash", func(box):
		_text(box, "Carried", 22, Color(0.95, 0.8, 0.3))
		for item in InventoryManager.items.keys():
			_row(box, "%s x%d" % [InventoryManager.item(item).display_name, InventoryManager.count(item)], [["Store", func():
				PropertyManager.stash_put(id, item)
				refresh()]])
		_text(box, "In stash", 22, Color(0.95, 0.8, 0.3))
		var st := PropertyManager.stash_of(id)
		for item in st.keys():
			_row(box, "%s x%d" % [InventoryManager.item(item).display_name, int(st[item])], [["Take", func():
				PropertyManager.stash_take(id, item)
				refresh()]]))

func open_boot(v: VehicleController) -> void:
	_open("Boot — %s" % v.data.display_name, func(box):
		_text(box, "%d / %d slots" % [v.boot.size(), v.data.boot_slots], 18)
		for i in v.boot.size():
			var id: String = v.boot[i]
			_row(box, InventoryManager.item(id).display_name, [["Take", func():
				if InventoryManager.add_item(id, 1, true):
					v.boot.remove_at(i)
				refresh()]])
		_text(box, "Your items", 20, Color(0.95, 0.8, 0.3))
		for item in InventoryManager.items.keys():
			_row(box, "%s x%d" % [InventoryManager.item(item).display_name, InventoryManager.count(item)], [["Put in boot", func():
				if v.boot.size() < v.data.boot_slots and InventoryManager.remove_item(item, 1):
					v.boot.append(item)
				refresh()]]))

func open_planning() -> void:
	_open("Planning Board", func(box):
		_text(box, "Heists need reputation and the right contacts. Approach a faction to start one.", 18)
		for t in MissionManager.db.values():
			if t.kind == "heist":
				var done := MissionManager.completed.has(t.id)
				var f: FactionData = GangManager.faction(t.faction)
				var why := MissionManager.can_start(t)
				_row(box, "%s (%s)\n%s\nPayout up to %s — needs %d rep%s" % [t.display_name, f.display_name if f else "", t.briefing, Game.money_str(t.base_reward), t.min_rep, "  ✔ DONE" if done else ""],
					[["Start", func():
						close_top()
						MissionManager.start_handcrafted(t.id), why == "" and not done]], Color(0.6, 1, 0.6) if done else Color.WHITE))

func open_contact(fid: String) -> void:
	var f: FactionData = GangManager.faction(fid)
	GangManager.met[fid] = true
	_open(f.display_name, func(box):
		_text(box, "%s — %s" % [f.leader, f.description], 18)
		_text(box, "Standing: %d (%s)   Specialities: %s" % [GangManager.get_standing(fid), GangManager.tier_name(fid), ", ".join(f.specialities)], 18, f.color.lightened(0.3))
		if GangManager.hostile(fid):
			_text(box, "They want nothing to do with you.", 20, Color(1, 0.4, 0.4))
			return
		_text(box, "Story contracts", 22, Color(0.95, 0.8, 0.3))
		for t in MissionManager.handcrafted_for(fid):
			var why := MissionManager.can_start(t)
			_row(box, "%s — %s\n%s" % [t.display_name, Game.money_str(t.base_reward), t.briefing if why == "" else why], [["Accept", func():
				close_top()
				MissionManager.start_handcrafted(t.id), why == ""]])
		_text(box, "Work available", 22, Color(0.95, 0.8, 0.3))
		var offs := MissionManager.offers_for(fid)
		if offs.is_empty():
			_text(box, "Nothing right now. Check back later.", 18)
		for o in offs:
			_row(box, "%s — %s  (difficulty %d)\n%s" % [o.title, Game.money_str(o.reward), o.difficulty, o.briefing], [["Accept", func():
				close_top()
				MissionManager.start_offer(o.uid)]])
		if fid == "independents" and EconomyManager.dirty > 0:
			_button(box, "Launder %s through Ray (30%% cut)" % Game.money_str(EconomyManager.dirty), func():
				var c := EconomyManager.launder(EconomyManager.dirty, 0.3)
				Game.toast("Ray cleaned %s for you" % Game.money_str(c), "money")
				refresh()))

func open_business(id: String) -> void:
	var b: BusinessData = BusinessManager.db[id]
	_open(b.display_name, func(box):
		_text(box, b.description, 18)
		if not BusinessManager.owns(id):
			_text(box, "Price %s. Requires 'Established Operator' status." % Game.money_str(b.price), 20)
			_button(box, "Buy business", func():
				BusinessManager.buy(id)
				refresh(), EconomyManager.can_afford(b.price))
			return
		var o: Dictionary = BusinessManager.owned[id]
		_text(box, "Till: %s   Lifetime profit: %s   Est. hourly: %s" % [Game.money_str(o.till), Game.money_str(o.total), Game.money_str(BusinessManager.hourly_profit(id))], 20, Color(0.6, 1, 0.6))
		_row(box, "Staff: %d / %d (wage %s/h)" % [int(o.staff), b.max_employees, Game.money_str(b.employee_wage)], [["Hire", func():
			BusinessManager.hire(id, 1)
			refresh()], ["Fire", func():
			BusinessManager.hire(id, -1)
			refresh()]])
		_row(box, "Stock: %d units (%s each)" % [int(o.stock), Game.money_str(b.stock_cost)], [["+50", func():
			BusinessManager.buy_stock(id, 50)
			refresh()], ["+200", func():
			BusinessManager.buy_stock(id, 200)
			refresh()]])
		_row(box, "Price level: %d%%" % int(o.price * 100), [["-", func():
			BusinessManager.set_price(id, o.price - 0.1)
			refresh()], ["+", func():
			BusinessManager.set_price(id, o.price + 0.1)
			refresh()]])
		for u in b.upgrades:
			var has: bool = o.upgrades.has(u)
			_row(box, "Upgrade: %s%s" % [u, " ✔" if has else ""], [["Buy %s" % Game.money_str(int(b.price * 0.12)), func():
				BusinessManager.upgrade(id, u)
				refresh(), not has]])
		var h := HBoxContainer.new()
		box.add_child(h)
		_button(h, "Collect takings", func():
			BusinessManager.collect(id)
			refresh())
		_button(h, "Launder dirty money", func():
			BusinessManager.launder(id)
			refresh(), EconomyManager.dirty > 0))

func open_customs(v: VehicleController) -> void:
	_open("Torque Lab — %s %s" % [v.data.make, v.data.display_name], func(box):
		_text(box, "Cash: %s" % Game.money_str(EconomyManager.total()), 18, Color(0.6, 1, 0.6))
		for slot in VehicleMarketManager.MOD_SLOTS.keys():
			var info: Dictionary = VehicleMarketManager.MOD_SLOTS[slot]
			var cur := int(v.mods.get(slot, 0))
			var btns := []
			for lv in range(0, info.max + 1):
				var label := "Stock" if lv == 0 else "L%d" % lv
				if lv > cur:
					label += " %s" % Game.money_str(VehicleMarketManager.mod_price(v, slot, lv - cur))
				btns.append([label, func():
					VehicleMarketManager.apply_mod(v, slot, lv)
					refresh(), lv != cur])
			_row(box, "%s (%s)" % [info.name, "stock" if cur == 0 else "L%d" % cur], btns)
		_text(box, "Rim colour / paint are at Kwik Fix. Custom plate:", 18)
		var le := LineEdit.new()
		le.placeholder_text = v.plate
		le.max_length = 8
		box.add_child(le)
		_button(box, "Set plate (£400)", func():
			if le.text.strip_edges() != "" and EconomyManager.spend(400, "Custom plate"):
				var m := v.mods.duplicate()
				m["plate_text"] = le.text.strip_edges().to_upper()
				v.reapply_mods(m)
				refresh()), 900.0)

func open_respray(v: VehicleController) -> void:
	_open("Kwik Fix — %s" % v.data.display_name, func(box):
		var rc := VehicleMarketManager.repair_cost(v)
		_text(box, "Condition %d%%%s" % [int(v.condition() * 100), "   — REPORTED STOLEN" if v.hot else ""], 20)
		_button(box, "Repair (%s)" % Game.money_str(rc), func():
			VehicleMarketManager.repair(v)
			refresh(), rc > 0)
		_text(box, "Respray (%s) — clears 'hot' status and low wanted levels if unseen." % Game.money_str(VehicleMarketManager.respray_cost(v)), 18)
		var grid := GridContainer.new()
		grid.columns = 6
		box.add_child(grid)
		for hexc in VehicleMarketManager.PAINTS:
			var b := Button.new()
			b.custom_minimum_size = Vector2(80, 44)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(hexc)
			b.add_theme_stylebox_override("normal", sb)
			b.pressed.connect(func():
				VehicleMarketManager.respray(v, Color(hexc))
				refresh())
			grid.add_child(b)
		_text(box, "Rim colour (£150)", 18)
		var grid2 := GridContainer.new()
		grid2.columns = 6
		box.add_child(grid2)
		for hexc in ["#c0c0c0", "#101010", "#c9a227", "#8a0f0f", "#f2f2f2", "#0f2e8a"]:
			var b2 := Button.new()
			b2.custom_minimum_size = Vector2(80, 36)
			var sb2 := StyleBoxFlat.new()
			sb2.bg_color = Color(hexc)
			b2.add_theme_stylebox_override("normal", sb2)
			b2.pressed.connect(func():
				if EconomyManager.spend(150, "Rim paint"):
					var m := v.mods.duplicate()
					m["rim_color"] = hexc
					v.reapply_mods(m))
			grid2.add_child(b2))

func open_dealer(s) -> void:
	var stock := VehicleManager.dealer_stock(s.site.id)
	_open("Dealership", func(box):
		_text(box, "Cash + bank: %s" % Game.money_str(EconomyManager.total()), 18, Color(0.6, 1, 0.6))
		for id in stock:
			var d: VehicleData = VehicleManager.get_data(id)
			var price := VehicleMarketManager.dealer_price(d, s.site.district)
			_row(box, "%s %s — %s\n%s  •  %d mph  •  %s  •  %d seats" % [d.make, d.display_name, Game.money_str(price), d.description, int(d.top_speed * 2.237), d.drive, d.seats], [["Buy", func():
				var col: Color = d.colors[randi() % d.colors.size()] if d.colors.size() > 0 else Color.WHITE
				if VehicleMarketManager.buy(d, col, s):
					close_top(), EconomyManager.can_afford(price)]])
		var v = Game.player_vehicle()
		if v and v.owned:
			_button(box, "Sell your %s (%s)" % [v.data.display_name, Game.money_str(int(v.valuation() * 0.55))], func():
				Game.player.exit_vehicle(true)
				VehicleMarketManager.sell_owned(v)
				close_top()), 900.0)

func open_impound(s) -> void:
	_open("Police Impound", func(box):
		var list := VehicleOwnershipManager.owned.filter(func(r): return r.loc in ["impound", "wrecked"])
		if list.is_empty():
			_text(box, "None of your vehicles are here.")
		for r in list:
			var d: VehicleData = VehicleManager.get_data(r.id)
			if r.loc == "wrecked":
				_row(box, "%s — written off" % d.display_name, [["Insurance claim", func():
					VehicleOwnershipManager.insurance_claim(r.vid)
					refresh()]])
				continue
			var fee := VehicleOwnershipManager.impound_fee(r)
			_row(box, "%s %s — release fee %s" % [d.make, d.display_name, Game.money_str(fee)], [["Release", func():
				var at := Transform3D(s.global_basis, s.world_point(Vector3(0, 0.3, s.D * 0.5 + 4.0)))
				if VehicleOwnershipManager.release_from_impound(r.vid, at):
					close_top(), EconomyManager.can_afford(fee)]]))

func open_jobs(depot: String) -> void:
	_open("Job board", func(box):
		if JobManager.on_shift():
			_text(box, "On shift: %s. Earned so far %s." % [JobManager.JOBS[JobManager.job].name, Game.money_str(JobManager.earned)])
			_button(box, "Clock off", func():
				JobManager.stop("Clocked off.")
				close_top())
			return
		for id in JobManager.jobs_at(depot):
			var j: Dictionary = JobManager.JOBS[id]
			_row(box, "%s — from %s per task\n%s" % [j.name, Game.money_str(j.pay), j.desc], [["Start shift", func():
				close_top()
				JobManager.start(id)]]))

func open_garage(pid: String, s) -> void:
	_open("Garage", func(box):
		var list := VehicleOwnershipManager.garage_list(pid)
		var pd: PropertyData = PropertyManager.db[pid]
		_text(box, "%d / %d slots used. Drive a vehicle in to store it." % [list.size(), pd.garage_slots])
		for r in list:
			var d: VehicleData = VehicleManager.get_data(r.id)
			_row(box, "%s %s (%d%%)" % [d.make, d.display_name, int(float(r.health) / 10.0)], [["Take out", func():
				var at := Transform3D(s.global_basis, s.world_point(Vector3(0, 0.3, s.D * 0.5 + 3.5)))
				var v := VehicleOwnershipManager.take_from_garage(r.vid, at)
				close_top()
				if v:
					Game.player.enter_vehicle(v, 0)]]))

# ================================================================ phone
func _build_phone() -> void:
	phone = PanelContainer.new()
	phone.position = Vector2(1380, 140)
	phone.custom_minimum_size = Vector2(500, 820)
	phone.visible = false
	root.add_child(phone)
	var v := VBoxContainer.new()
	phone.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	phone_title = Label.new()
	phone_title.add_theme_font_size_override("font_size", 26)
	phone_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(phone_title)
	var back := Button.new()
	back.text = "Home"
	back.pressed.connect(func(): _phone_show(""))
	head.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(470, 740)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	phone_box = VBoxContainer.new()
	phone_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(phone_box)

func toggle_phone() -> void:
	phone_open = not phone_open
	phone.visible = phone_open
	if phone_open:
		_phone_show("")
		AudioManager.play("phone_notify", 0.4)
	_update_mouse()

const APPS := [["contracts", "Contracts"], ["jobs", "Jobs"], ["races", "Races"], ["map", "Map"], ["bank", "Bank"], ["vehicles", "My Vehicles"],
	["market", "Motor Market"], ["property", "Property"], ["business", "Businesses"], ["gangs", "Contacts"], ["inventory", "Inventory"],
	["skills", "Skills"], ["stats", "Stats"], ["settings", "Settings"], ["save", "Save Game"]]

func _phone_show(app: String) -> void:
	phone_app = app
	for c in phone_box.get_children():
		c.queue_free()
	var box := phone_box
	phone_title.text = "%s   %s" % [TimeManager.clock_string(), "Phone" if app == "" else app.capitalize()]
	match app:
		"":
			var grid := GridContainer.new()
			grid.columns = 3
			box.add_child(grid)
			for a in APPS:
				var b := Button.new()
				b.text = a[1]
				b.custom_minimum_size = Vector2(148, 90)
				b.pressed.connect(func():
					AudioManager.play("ui_click", 0.4)
					if a[0] == "map":
						toggle_phone()
						toggle_map()
					else:
						_phone_show(a[0]))
				grid.add_child(b)
			if MissionManager.active.size() > 0:
				_text(box, "Active: " + MissionManager.active.title, 18, Color(1, 0.9, 0.4)).custom_minimum_size.x = 440
				_button(box, "Abandon contract", func():
					MissionManager.abandon()
					_phone_show(""))
		"contracts":
			_text(box, "Contracts from your contacts. Illegal work pays in cash (sometimes dirty).", 16, Color(0.7, 0.7, 0.7)).custom_minimum_size.x = 440
			for o in MissionManager.offers:
				var f: FactionData = GangManager.faction(o.faction)
				var t: MissionTemplate = MissionManager.db[o.template]
				var why := MissionManager.can_start(t)
				_text(box, "%s — %s\n%s • difficulty %d\n%s" % [o.title, Game.money_str(o.reward), f.display_name if f else "", o.difficulty, o.briefing if why == "" else why], 17).custom_minimum_size.x = 440
				_button(box, "Accept", func():
					toggle_phone()
					MissionManager.start_offer(o.uid), why == "")
			_text(box, "Story contracts are offered in person by faction leaders (Contacts app shows where).", 16, Color(0.7, 0.7, 0.7)).custom_minimum_size.x = 440
		"jobs":
			if JobManager.on_shift():
				_text(box, "On shift: %s — %s earned" % [JobManager.JOBS[JobManager.job].name, Game.money_str(JobManager.earned)], 18)
				_button(box, "Clock off", func():
					JobManager.stop("Clocked off.")
					_phone_show("jobs"))
			for id in JobManager.JOBS.keys():
				var j: Dictionary = JobManager.JOBS[id]
				_text(box, "%s (%s)\n%s" % [j.name, j.depot.replace("_", " ").capitalize(), j.desc], 17).custom_minimum_size.x = 440
				_button(box, "Mark depot on map", func():
					set_waypoint(MissionManager._site_pos(j.depot)))
		"races":
			for r in RacingManager.db.values():
				if r.kind == "championship":
					continue
				var board: Array = RacingManager.leaderboards.get(r.id, [])
				var best := ""
				for e in board.slice(0, 3):
					best += "  %s %s" % [e.name, RacingManager._fmt(e.time)]
				_text(box, "%s (%s%s)\nEntry %s • Prize %s\nBest:%s" % [r.display_name, r.kind.replace("_", " "), "" if r.legal else ", illegal", Game.money_str(r.entry_fee), Game.money_str(r.prize), best], 16).custom_minimum_size.x = 440
				_button(box, "Set waypoint to start", func():
					var pts := RacingManager.checkpoints_for(r)
					if pts.size() > 0:
						set_waypoint(Game.world.landmarks.circuit_entry if r.use_circuit else pts[0]))
		"bank":
			_bank_contents(box)
		"vehicles":
			if VehicleOwnershipManager.owned.is_empty():
				_text(box, "You don't own any vehicles yet. Buy one at a dealership, or keep a resprayed stolen car in a garage.", 17).custom_minimum_size.x = 440
			for r in VehicleOwnershipManager.owned:
				var d: VehicleData = VehicleManager.get_data(r.id)
				_text(box, "%s %s  [%s]  %d%%\nPlate %s%s" % [d.make, d.display_name, r.loc, int(float(r.health) / 10.0), r.plate, "  insured" if r.insured else ""], 17).custom_minimum_size.x = 440
				var h := HBoxContainer.new()
				box.add_child(h)
				if r.loc == "street":
					_button(h, "Call recovery (£120)", func():
						VehicleOwnershipManager.request_recovery(r.vid)
						_phone_show("vehicles"))
				elif r.loc == "wrecked":
					_button(h, "Insurance claim", func():
						VehicleOwnershipManager.insurance_claim(r.vid)
						_phone_show("vehicles"))
				elif r.loc == "impound":
					_button(h, "Locate impound", func(): set_waypoint(MissionManager._site_pos("impound")))
		"market":
			_text(box, "Arch 42 Salvage — wanted list (bonus):", 18, Color(1, 0.7, 0.3))
			for w in VehicleMarketManager.wanted_list:
				var d2: VehicleData = VehicleManager.get_data(w.id)
				_text(box, "%s %s  x%.1f  (~%s)" % [d2.make, d2.display_name, w.mult, Game.money_str(int(d2.price * 0.16 * w.mult))], 17)
			_text(box, "Sold today: %d / %d" % [VehicleMarketManager.sold_today, VehicleMarketManager.DAILY_LIMIT], 16)
			_button(box, "Mark chop shop", func(): set_waypoint(MissionManager._site_pos("chop_shop")))
			_text(box, "Dealer prices today:", 18, Color(0.6, 0.9, 1))
			for id in VehicleManager.all_ids():
				var d3: VehicleData = VehicleManager.get_data(id)
				if d3.dealer != "":
					_text(box, "%s %s — %s (%d%%)" % [d3.make, d3.display_name, Game.money_str(VehicleMarketManager.dealer_price(d3, "south")), int(EconomyManager.vehicle_demand(id) * 100)], 15)
		"property":
			for pd in PropertyManager.db.values():
				var own := PropertyManager.owns(pd.id)
				_text(box, "%s — %s%s\n%s" % [pd.display_name, Game.money_str(pd.price), "  (OWNED)" if own else "", pd.description], 16, Color(0.6, 1, 0.6) if own else Color.WHITE).custom_minimum_size.x = 440
				var h2 := HBoxContainer.new()
				box.add_child(h2)
				_button(h2, "Locate", func(): set_waypoint(MissionManager._site_pos(pd.site)))
				if not own:
					_button(h2, "Buy remotely", func():
						PropertyManager.buy(pd.id)
						_phone_show("property"), EconomyManager.can_afford(pd.price))
		"business":
			for bd in BusinessManager.db.values():
				var own2 := BusinessManager.owns(bd.id)
				var extra := ""
				if own2:
					extra = "  Till %s" % Game.money_str(BusinessManager.owned[bd.id].till)
				_text(box, "%s — %s%s\n%s" % [bd.display_name, Game.money_str(bd.price), extra, bd.description], 16, Color(0.6, 1, 0.6) if own2 else Color.WHITE).custom_minimum_size.x = 440
				var h3 := HBoxContainer.new()
				box.add_child(h3)
				_button(h3, "Locate", func(): set_waypoint(MissionManager._site_pos(bd.site)))
				if own2:
					_button(h3, "Collect", func():
						BusinessManager.collect(bd.id)
						_phone_show("business"))
		"gangs":
			for f in GangManager.db.values():
				var turf := []
				for d in GangManager.territory.keys():
					if GangManager.territory[d] == f.id:
						turf.append(CityLayout.DISTRICTS[d].name if CityLayout.DISTRICTS.has(d) else d)
				_text(box, "%s — %s\nStanding %d (%s)\nTurf: %s" % [f.display_name, f.leader, GangManager.get_standing(f.id), GangManager.tier_name(f.id), ", ".join(turf)], 16, f.color.lightened(0.3)).custom_minimum_size.x = 440
				_button(box, "Locate contact", func(): set_waypoint(MissionManager._site_pos(f.contact_site)))
		"inventory":
			_text(box, "Slots %d / %d" % [InventoryManager.slots_used(), InventoryManager.max_slots], 16)
			for id in InventoryManager.items.keys():
				var it: ItemData = InventoryManager.item(id)
				var h4 := HBoxContainer.new()
				box.add_child(h4)
				var l := Label.new()
				l.text = "%s x%d%s" % [it.display_name, InventoryManager.count(id), " (illegal)" if it.illegal else ""]
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				h4.add_child(l)
				if it.kind in ["consumable", "weapon", "tool"]:
					_button(h4, "Use" if it.kind != "weapon" else "Equip", func():
						InventoryManager.use_item(id)
						_phone_show("inventory"))
				_button(h4, "Drop", func():
					InventoryManager.remove_item(id, 1)
					_phone_show("inventory"))
		"skills":
			for k in SkillManager.SKILLS.keys():
				_text(box, "%s  %d/10  (%d%%)" % [SkillManager.SKILLS[k], SkillManager.level(k), int(SkillManager.progress(k) * 100)], 18)
			_text(box, "Status: %s — %d rep, net worth %s. Next: %d rep or %s" % [ReputationManager.stage_name(), ReputationManager.rep, Game.money_str(ReputationManager.net_worth()), ReputationManager.next_stage_rep(), Game.money_str(ReputationManager.next_stage_worth())], 18, Color(1, 0.8, 0.4)).custom_minimum_size.x = 440
			for s in ReputationManager.STAGES:
				_text(box, "%s (%d rep / %s): %s" % [s.name, s.rep, Game.money_str(s.worth), s.unlock], 15, Color(0.7, 0.7, 0.7)).custom_minimum_size.x = 440
		"stats":
			for k in StatsManager.LABELS.keys():
				var v: float = StatsManager.get_stat(k)
				var shown := Game.money_str(v) if k == "money_earned" else (str(snappedf(v, 0.1)) if k.begins_with("distance") else str(int(v)))
				_text(box, "%s: %s" % [StatsManager.LABELS[k], shown], 16)
		"settings":
			_settings_contents(box)
		"save":
			var why := SaveManager.can_save()
			if why != "":
				_text(box, why, 18, Color(1, 0.5, 0.5))
			for s in range(1, SaveManager.SLOTS + 1):
				var info := SaveManager.slot_info(s)
				var desc := "Empty" if info.is_empty() else "%s • Day %d • %s" % [info.saved_at, int(info.day), Game.money_str(info.cash)]
				_text(box, "Slot %d: %s" % [s, desc], 16)
				_button(box, "Save to slot %d" % s, func():
					SaveManager.save_game(s)
					_phone_show("save"), why == "")

# ================================================================ map
func _build_map() -> void:
	map_panel = Control.new()
	map_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_panel.visible = false
	root.add_child(map_panel)
	map_view = MapView.new()
	map_view.follow = false
	map_view.rotate_with_cam = false
	map_view.position = Vector2(60, 60)
	map_view.size = Vector2(1800, 960)
	map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	map_panel.add_child(map_view)
	map_hint = Label.new()
	map_hint.text = "Drag to pan • Wheel to zoom • Click to set waypoint • M / Esc to close"
	map_hint.position = Vector2(70, 1025)
	map_panel.add_child(map_hint)
	var zb := HBoxContainer.new()
	zb.position = Vector2(1560, 1000)
	map_panel.add_child(zb)
	for spec in [["  +  ", 1.3], ["  −  ", 1.0 / 1.3]]:
		var b := Button.new()
		b.text = spec[0]
		b.add_theme_font_size_override("font_size", 30)
		var f: float = spec[1]
		b.pressed.connect(func(): map_view._zoom(f, map_view.size * 0.5))
		zb.add_child(b)
	var cb := Button.new()
	cb.text = "  Close  "
	cb.add_theme_font_size_override("font_size", 30)
	cb.pressed.connect(toggle_map)
	zb.add_child(cb)

func toggle_map() -> void:
	map_panel.visible = not map_panel.visible
	if map_panel.visible:
		var pp := Game.player_pos()
		map_view.center = Vector2(pp.x, pp.z)
		map_view.scale_px = 0.9
	_update_mouse()

# ================================================================ menus
func _clear_menu() -> void:
	if menu and is_instance_valid(menu):
		menu.queue_free()
	menu = null

func _menu_panel(title: String, subtitle: String = "") -> VBoxContainer:
	_clear_menu()
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.75 if Game.is_playing else 0.35)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var v := VBoxContainer.new()
	v.position = Vector2(140, 200)
	v.custom_minimum_size = Vector2(620, 0)
	v.add_theme_constant_override("separation", 12)
	menu.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 88)
	t.add_theme_color_override("font_color", Color(0.95, 0.8, 0.3))
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	t.add_theme_constant_override("outline_size", 12)
	v.add_child(t)
	if subtitle != "":
		_text(v, subtitle, 22, Color(0.85, 0.85, 0.85))
	_update_mouse()
	return v

func open_main_menu(main: Node) -> void:
	var v := _menu_panel("THE BIG SMOKE", "A London crime sandbox • v" + Game.VERSION)
	AudioManager.set_music("music_menu")
	var cont := SaveManager.has_any_save()
	if cont:
		_button(v, "Continue", func():
			var best := 1
			var latest := ""
			for s in range(1, SaveManager.SLOTS + 1):
				var info := SaveManager.slot_info(s)
				if not info.is_empty() and info.saved_at > latest:
					latest = info.saved_at
					best = s
			_clear_menu()
			main.start_game(best))
	_button(v, "New Game", func():
		if cont:
			confirm_menu("Start a new game? (Existing saves are kept until you save over them.)", func():
				_clear_menu()
				main.start_game(0), main)
		else:
			_clear_menu()
			main.start_game(0))
	if cont:
		_button(v, "Load Game", func(): _load_menu(main))
	_button(v, "Settings", func(): _settings_menu(func(): open_main_menu(main)))
	_button(v, "Controls", func(): _controls_menu(func(): open_main_menu(main)))
	_button(v, "Credits", func(): _credits_menu(func(): open_main_menu(main)))
	if OS.get_name() != "Web":
		_button(v, "Quit", func(): get_tree().quit())

func confirm_menu(text: String, yes: Callable, main: Node) -> void:
	var v := _menu_panel("Are you sure?")
	_text(v, text)
	_button(v, "Yes", yes)
	_button(v, "No", func(): open_main_menu(main))

func _load_menu(main: Node) -> void:
	var v := _menu_panel("Load Game")
	for s in range(1, SaveManager.SLOTS + 1):
		var info := SaveManager.slot_info(s)
		if info.is_empty():
			_text(v, "Slot %d — empty" % s)
			continue
		var h := HBoxContainer.new()
		v.add_child(h)
		_button(h, "Slot %d — %s, Day %d, %s, %d rep" % [s, info.saved_at, int(info.day), Game.money_str(info.cash), int(info.rep)], func():
			_clear_menu()
			main.start_game(s))
		_button(h, "Delete", func():
			SaveManager.delete_slot(s)
			_load_menu(main))
	_button(v, "Back", func(): open_main_menu(main))

func open_pause() -> void:
	var v := _menu_panel("PAUSED", "%s • Day %d • %s" % [TimeManager.clock_string(), TimeManager.day, Game.city.district_name(Game.player_pos()) if Game.city else ""])
	get_tree().paused = true
	Game.paused_by_ui = true
	_button(v, "Resume", close_pause)
	var why := SaveManager.can_save()
	_button(v, "Save Game" + ("" if why == "" else " (%s)" % why), func():
		SaveManager.save_game()
		close_pause(), why == "")
	_button(v, "Settings", func(): _settings_menu(open_pause))
	_button(v, "Controls", func(): _controls_menu(open_pause))
	_button(v, "Quit to Main Menu", func():
		_clear_menu()
		get_tree().paused = false
		get_tree().reload_current_scene())

func close_pause() -> void:
	_clear_menu()
	get_tree().paused = false
	_update_mouse()

func _settings_menu(back: Callable) -> void:
	var v := _menu_panel("Settings")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(900, 620)
	v.add_child(scroll)
	var box := VBoxContainer.new()
	scroll.add_child(box)
	_settings_contents(box)
	_button(v, "Back", func():
		Game.save_settings()
		back.call())

func _settings_contents(box: Control) -> void:
	var st: Dictionary = Game.settings
	var setter := func(k: String): return func(val):
		st[k] = val
		Game.save_settings()
	_slider(box, "Master volume", st.master_volume, 0, 1, setter.call("master_volume"))
	_slider(box, "Music & radio volume", st.music_volume, 0, 1, setter.call("music_volume"))
	_slider(box, "Effects volume", st.sfx_volume, 0, 1, setter.call("sfx_volume"))
	_slider(box, "Mouse sensitivity", st.mouse_sensitivity, 0.05, 1.0, setter.call("mouse_sensitivity"), 0.01)
	_check(box, "Invert look Y", st.invert_y, setter.call("invert_y"))
	_slider(box, "Graphics quality (0 low – 2 high)", st.quality, 0, 2, func(val):
		st.quality = int(val)
		Game.save_settings()
		if Game.world:
			Game.world.apply_quality(), 1)
	_slider(box, "Traffic density", st.traffic_density, 0.2, 1.5, setter.call("traffic_density"))
	_slider(box, "Pedestrian density", st.ped_density, 0.2, 1.5, setter.call("ped_density"))
	_check(box, "Fuel consumption", st.fuel_enabled, setter.call("fuel_enabled"))
	_check(box, "Character voices (text-to-speech)", st.tts_enabled, setter.call("tts_enabled"))
	_check(box, "Subtitles", st.subtitles, setter.call("subtitles"))
	_check(box, "Show FPS / debug stats", st.show_fps, setter.call("show_fps"))
	_check(box, "Colour-blind friendly HUD", st.colorblind_hud, setter.call("colorblind_hud"))
	_slider(box, "Touch controls (0 auto, 1 on, 2 off)", st.touch_controls, 0, 2, func(val):
		st.touch_controls = int(val)
		Game.save_settings()
		set_touch_mode(st.touch_controls == 1 or (st.touch_controls == 0 and DisplayServer.is_touchscreen_available())), 1)

func _controls_menu(back: Callable) -> void:
	var v := _menu_panel("Controls")
	var lines := [
		"ON FOOT: WASD move • Shift sprint • Space jump/vault/climb • C crouch • F interact/enter • G enter as passenger",
		"COMBAT: Right mouse aim • Left mouse attack/fire • R reload • Q block • Alt dodge • V cover • Mouse wheel / 1-2 switch weapon • H hands up",
		"DRIVING: W accelerate • S brake/reverse • A/D steer • Space handbrake • H horn • L lights (siren in emergency vehicles) • [ ] indicators • , . radio • B look behind • T flip • F exit",
		"UI: Tab / Up phone • M map • Esc pause • F5 quick save • ` dev console (dev builds)",
		"CONTROLLER: Left stick move • Right stick look • A jump • X interact • Y enter vehicle • RT accelerate/fire • LT brake/aim • RB handbrake • Back phone • Start pause"]
	for l in lines:
		_text(v, l, 20).custom_minimum_size.x = 1500
	_button(v, "Back", back)

func _credits_menu(back: Callable) -> void:
	var v := _menu_panel("Credits")
	_text(v, "The Big Smoke — a voxel London crime sandbox prototype built in Godot %s." % Engine.get_version_info().string, 20).custom_minimum_size.x = 1400
	_text(v, "All art is procedurally generated voxels. All music and sound effects are original, synthesised by tools/gen_audio.py. Character voices use your system's text-to-speech. All brands, places and people are fictional parodies.", 20).custom_minimum_size.x = 1400
	_button(v, "Back", back)

func show_loading(on: bool) -> void:
	if on:
		_clear_menu()
		loading = Control.new()
		loading.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(loading)
		var bg := ColorRect.new()
		bg.color = Color(0.03, 0.03, 0.05)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		loading.add_child(bg)
		var t := Label.new()
		t.text = "THE BIG SMOKE"
		t.position = Vector2(140, 380)
		t.add_theme_font_size_override("font_size", 96)
		t.add_theme_color_override("font_color", Color(0.95, 0.8, 0.3))
		loading.add_child(t)
		loading_bar = ProgressBar.new()
		loading_bar.position = Vector2(140, 560)
		loading_bar.size = Vector2(1640, 24)
		loading_bar.show_percentage = false
		loading.add_child(loading_bar)
		loading_l = Label.new()
		loading_l.position = Vector2(140, 600)
		loading.add_child(loading_l)
		var tip := Label.new()
		tip.position = Vector2(140, 900)
		tip.text = ["Tip: Police lose interest if you stay out of sight long enough.", "Tip: Bank your cash — you lose some when hospitalised or arrested.", "Tip: A respray clears a car's 'reported stolen' status.", "Tip: Witnesses take a few seconds to call 999.", "Tip: The chop shop's wanted list pays double."][randi() % 5]
		tip.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		loading.add_child(tip)
	elif loading and is_instance_valid(loading):
		loading.queue_free()
		loading = null

func set_loading(pct: float, text: String) -> void:
	if loading_bar:
		loading_bar.value = pct * 100.0
		loading_l.text = text
