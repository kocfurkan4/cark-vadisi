extends Node2D
## Çark Vadisi: oyun döngüsü, dokunmatik kontrol, arayüz, kayıt.

const SAVE_PATH := "user://save.json"
const LS_KEY := "cark_vadisi_save"
const STEP := 1.0 / 30.0
const INK := Color("1b1433")
const CREAM := Color("fff3d6")
const YELLOW := Color("ffcc33")
const PINK := Color("ff5e9c")

var sim := Sim.new()
var view: WorldView
var cam: Camera2D
var tool := "pan"
var tool_rot := 0
var selected := Vector2i(-999, -999)
var acc := 0.0
var save_t := 0.0
var ui_t := 0.0
var dirty := false

# dokunma
var touches := {}
var g_active := false
var g_moved := false
var g_start := Vector2.ZERO
var g_last_cell := Vector2i.ZERO
var g_started_cell := false
var pinch_d0 := 0.0
var pinch_z0 := 1.0
var pinch_mid := Vector2.ZERO
var mouse_pan := false

# arayüz
var font_main: FontVariation
var root: Control
var goal_title: Label
var goal_box: HBoxContainer
var goal_bar: ProgressBar
var hint_label: Label
var tool_label: Label
var rot_icon: IconView
var tool_buttons := {}
var tool_row: HBoxContainer
var info_panel: PanelContainer
var info_status: Label
var info_pos := Vector2i(-999, -999)
var overlay: Control
var overlay_refresh: Callable
var toast: Label
var toast_t := 0.0
var reset_armed := false


func _ready() -> void:
	load_game()
	sim.goal_completed.connect(_on_goal_completed)
	view = WorldView.new()
	view.sim = sim
	add_child(view)
	cam = Camera2D.new()
	add_child(cam)
	cam.position = (Vector2(Data.HUB) + Vector2(0.5, 0.5)) * Data.TILE
	cam.zoom = Vector2(1.1, 1.1)
	cam.make_current()
	build_ui()
	refresh_tools()
	refresh_goal()
	if sim.delivered == 0 and sim.s.is_empty():
		show_toast("Hoş geldin! Önce Matkap seç.", 4.0)


func _process(delta: float) -> void:
	acc += minf(delta, 0.25)
	while acc >= STEP:
		sim.step(STEP)
		acc -= STEP
	save_t += delta
	if save_t > 6.0:
		save_t = 0.0
		save_game()
	ui_t += delta
	if ui_t > 0.25:
		ui_t = 0.0
		refresh_goal()
		if info_panel.visible:
			refresh_info_status()
		if overlay and overlay_refresh.is_valid():
			overlay_refresh.call()
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
		toast.visible = toast_t > 0.0
	view.selected = info_pos if info_panel.visible else Vector2i(-999, -999)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if sim:
			save_game()


# ================= KAYIT =================

func save_game() -> void:
	var txt := JSON.stringify(sim.to_dict())
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(txt)
		f.close()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.setItem('%s', %s)}catch(e){}" % [LS_KEY, JSON.stringify(txt)], true)


func load_game() -> void:
	var txt := ""
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("localStorage.getItem('%s') || ''" % LS_KEY, true)
		if v is String:
			txt = v
	if txt == "" and FileAccess.file_exists(SAVE_PATH):
		txt = FileAccess.get_file_as_string(SAVE_PATH)
	if txt == "":
		return
	var d = JSON.parse_string(txt)
	if d is Dictionary:
		sim.from_dict(d)


# ================= GİRDİ =================

func screen_to_cell(pos: Vector2) -> Vector2i:
	var w := get_canvas_transform().affine_inverse() * pos
	return Vector2i(floori(w.x / Data.TILE), floori(w.y / Data.TILE))


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_touch(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_touch(0, e.position, e.pressed)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				mouse_pan = e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed:
					_zoom_at(e.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_zoom_at(e.position, 1.0 / 1.12)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if mouse_pan:
			_pan(e.relative)
		elif touches.has(0) and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(0, e.position, e.relative)


func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		touches[idx] = pos
		if touches.size() == 1:
			g_active = true
			g_moved = false
			g_start = pos
			g_last_cell = screen_to_cell(pos)
			g_started_cell = false
		else:
			g_active = false
			var ps := touches.values()
			pinch_d0 = maxf(1.0, ps[0].distance_to(ps[1]))
			pinch_z0 = cam.zoom.x
			pinch_mid = (ps[0] + ps[1]) * 0.5
	else:
		touches.erase(idx)
		if g_active and not g_moved:
			_tap(pos)
		if g_active and g_moved and dirty:
			save_game()
			dirty = false
		g_active = false


func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if not touches.has(idx):
		return
	touches[idx] = pos
	if touches.size() >= 2:
		var ps := touches.values()
		var d := maxf(1.0, ps[0].distance_to(ps[1]))
		var mid: Vector2 = (ps[0] + ps[1]) * 0.5
		_pan(mid - pinch_mid)
		pinch_mid = mid
		_set_zoom(pinch_z0 * d / pinch_d0, mid)
		return
	if not g_active:
		return
	if not g_moved and pos.distance_to(g_start) > 14.0:
		g_moved = true
	if not g_moved:
		return
	if tool == "belt" or tool == "delete":
		_stroke(screen_to_cell(pos))
	else:
		_pan(rel)


func _pan(rel: Vector2) -> void:
	cam.position -= rel / cam.zoom.x
	_clamp_cam()


func _zoom_at(screen_pos: Vector2, f: float) -> void:
	_set_zoom(cam.zoom.x * f, screen_pos)


func _set_zoom(z: float, screen_pos: Vector2) -> void:
	var before := get_canvas_transform().affine_inverse() * screen_pos
	z = clampf(z, 0.45, 2.6)
	cam.zoom = Vector2(z, z)
	cam.force_update_scroll()
	var after := get_canvas_transform().affine_inverse() * screen_pos
	cam.position += before - after
	_clamp_cam()


func _clamp_cam() -> void:
	var T := Data.TILE
	cam.position = cam.position.clamp(Vector2.ZERO, Vector2(Data.MAP_W, Data.MAP_H) * T)


## Sürükleyerek bant çekme / silme
func _stroke(cell: Vector2i) -> void:
	if tool == "delete":
		if not g_started_cell:
			g_started_cell = true
			_delete_at(g_last_cell)
		var a := g_last_cell
		while a != cell:
			a = _step_toward(a, cell)
			_delete_at(a)
		g_last_cell = cell
		return
	var a := g_last_cell
	while a != cell:
		var b := _step_toward(a, cell)
		var d := Sim.DIRS.find(b - a)
		if not g_started_cell:
			g_started_cell = true
			_place_belt(a, d)
		elif sim.s.has(a) and sim.s[a]["t"] == "belt":
			sim.rotate(a, d)
		_place_belt(b, d)
		tool_rot = d
		a = b
	g_last_cell = cell
	update_tool_label()


func _step_toward(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if absi(d.x) >= absi(d.y):
		return a + Vector2i(signi(d.x), 0)
	return a + Vector2i(0, signi(d.y))


func _place_belt(p: Vector2i, d: int) -> void:
	if sim.s.has(p):
		if sim.s[p]["t"] == "belt":
			sim.rotate(p, d)
			dirty = true
		return
	if sim.place("belt", p, d) == "":
		view.flash[p] = 0.35
		dirty = true


func _delete_at(p: Vector2i) -> void:
	if sim.s.has(p):
		sim.remove(p)
		view.flash[p] = 0.35
		dirty = true
		if p == info_pos:
			close_info()


func _tap(pos: Vector2) -> void:
	var c := screen_to_cell(pos)
	var has := sim.s.has(c)
	match tool:
		"pan":
			if has:
				open_info(c)
			else:
				close_info()
		"delete":
			_delete_at(c)
		"belt":
			if has and sim.s[c]["t"] == "belt":
				sim.rotate(c)
				view.flash[c] = 0.35
			elif has:
				open_info(c)
				return
			else:
				var err := sim.place("belt", c, tool_rot)
				if err != "":
					show_toast(err)
				else:
					view.flash[c] = 0.35
		_:
			if has and sim.s[c]["t"] == tool:
				open_info(c)
				return
			if has and sim.s[c]["t"] != "belt":
				open_info(c)
				return
			var err := sim.place(tool, c, tool_rot)
			if err != "":
				show_toast(err)
			else:
				view.flash[c] = 0.35
				if tool != "drill" and not _seen_machine_tip:
					_seen_machine_tip = true
					show_toast("Tarif ilk gelen malzemeye göre seçilir. Değiştirmek için makineye dokun.", 4.0)
	save_game()

var _seen_machine_tip := false


# ================= ARAYÜZ =================

func _sb(bg: Color, radius := 16, bw := 4, margin := 10.0, shadow := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = INK
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_offset = Vector2(4, 5)
		sb.shadow_size = 1
	return sb


func _make_theme() -> Theme:
	var th := Theme.new()
	font_main = FontVariation.new()
	font_main.base_font = ThemeDB.fallback_font
	font_main.variation_embolden = 0.7
	th.default_font = font_main
	th.default_font_size = 24
	th.set_stylebox("normal", "Button", _sb(CREAM, 14, 3, 8.0))
	th.set_stylebox("hover", "Button", _sb(CREAM.lightened(0.3), 14, 3, 8.0))
	th.set_stylebox("pressed", "Button", _sb(YELLOW, 14, 3, 8.0))
	th.set_stylebox("hover_pressed", "Button", _sb(YELLOW, 14, 3, 8.0))
	th.set_stylebox("disabled", "Button", _sb(Color("b8a98f"), 14, 3, 8.0, false))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(k, "Button", INK)
	th.set_color("font_disabled_color", "Button", Color("6b6080"))
	th.set_color("font_color", "Label", INK)
	th.set_stylebox("panel", "PanelContainer", _sb(CREAM, 20, 4, 14.0))
	var bg := _sb(Color("3a2f66"), 8, 3, 0.0, false)
	var fill := _sb(PINK, 8, 3, 0.0, false)
	th.set_stylebox("background", "ProgressBar", bg)
	th.set_stylebox("fill", "ProgressBar", fill)
	return th


func _label(text: String, size := 24, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(text: String, cb: Callable, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 60)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	layer.add_child(root)

	# --- Üst: sipariş kartı ---
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 14
	top.offset_bottom = 14
	root.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	top.add_child(tv)
	var row := HBoxContainer.new()
	tv.add_child(row)
	goal_title = _label("SİPARİŞ 1", 30)
	goal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(goal_title)
	row.add_child(_button("Araştırma", open_research, 150))
	row.add_child(_button("Menü", open_menu, 96))
	goal_box = HBoxContainer.new()
	goal_box.add_theme_constant_override("separation", 14)
	tv.add_child(goal_box)
	goal_bar = ProgressBar.new()
	goal_bar.custom_minimum_size = Vector2(0, 18)
	goal_bar.show_percentage = false
	goal_bar.max_value = 1.0
	goal_bar.step = 0.0
	tv.add_child(goal_bar)
	hint_label = _label("", 19, Color("4a3d70"))
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(hint_label)

	# --- Alt: makine bilgisi + araç çubuğu ---
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 10
	bottom.offset_right = -10
	bottom.offset_top = -30
	bottom.offset_bottom = -30
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)

	info_panel = PanelContainer.new()
	info_panel.visible = false
	bottom.add_child(info_panel)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _sb(Color("3a2f66"), 20, 4, 10.0))
	bottom.add_child(bar)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	bar.add_child(bv)
	var r2 := HBoxContainer.new()
	bv.add_child(r2)
	tool_label = _label("", 22, CREAM)
	tool_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tool_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r2.add_child(tool_label)
	var rb := Button.new()
	rb.custom_minimum_size = Vector2(150, 60)
	rb.pressed.connect(_rotate_tool)
	var rh := HBoxContainer.new()
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.set_anchors_preset(Control.PRESET_FULL_RECT)
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rb.add_child(rh)
	rot_icon = IconView.make_building("belt", 40.0, 0)
	rh.add_child(rot_icon)
	var rl := _label("Döndür", 22)
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(rl)
	r2.add_child(rb)

	tool_row = HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 6)
	tool_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_child(tool_row)
	for t in Data.TOOL_ORDER:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(88, 98)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_tool.bind(t))
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		b.add_child(v)
		var ic := IconView.make_building(t if t != "pan" else "pan", 54.0, 0)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if t == "pan":
			ic.modulate = INK
		v.add_child(ic)
		var nm: String = "Gez" if t == "pan" else ("Sil" if t == "delete" else Data.BUILDINGS[t]["name"])
		var l := _label(nm, 18)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		tool_row.add_child(b)
		tool_buttons[t] = b

	toast = _label("", 26, CREAM)
	toast.set_anchors_preset(Control.PRESET_CENTER)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.custom_minimum_size = Vector2(560, 0)
	toast.offset_left = -280
	toast.offset_right = 280
	toast.add_theme_stylebox_override("normal", _sb(INK, 16, 4, 14.0))
	toast.add_theme_color_override("font_color", YELLOW)
	toast.visible = false
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)
	update_tool_label()


func show_toast(text: String, dur := 2.2) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	toast_t = dur
	await get_tree().process_frame
	toast.offset_top = -toast.size.y * 0.5 - 120
	toast.offset_bottom = toast.offset_top + toast.size.y


func _select_tool(t: String) -> void:
	tool = t
	for k in tool_buttons:
		tool_buttons[k].set_pressed_no_signal(k == t)
	update_tool_label()


func _rotate_tool() -> void:
	tool_rot = (tool_rot + 1) % 4
	update_tool_label()


func update_tool_label() -> void:
	if not tool_label:
		return
	var txt := ""
	match tool:
		"pan":
			txt = "Gez: sürükle, iki parmakla yakınlaştır. Binaya dokun."
		"delete":
			txt = "Sil: dokun ya da sürükle."
		_:
			txt = Data.BUILDINGS[tool]["desc"]
	tool_label.text = txt
	rot_icon.building = tool if tool in ["belt", "drill", "furnace", "workshop", "assembler"] else "belt"
	rot_icon.rot = tool_rot
	rot_icon.queue_redraw()


func refresh_tools() -> void:
	for t in tool_buttons:
		var ok: bool = t == "pan" or t == "delete" or sim.unlocked.get(t, false)
		tool_buttons[t].visible = ok
	_select_tool(tool if tool_buttons[tool].visible else "pan")


func refresh_goal() -> void:
	var g := Data.goal(sim.goal_index)
	goal_title.text = "SİPARİŞ %d" % (sim.goal_index + 1)
	var need: Dictionary = g["need"]
	if goal_box.get_child_count() != need.size() or goal_box.get_meta("gi", -1) != sim.goal_index:
		for c in goal_box.get_children():
			c.queue_free()
		goal_box.set_meta("gi", sim.goal_index)
		for k in need:
			var h := HBoxContainer.new()
			h.add_child(IconView.make_item(k, 40.0))
			var l := _label("", 22)
			l.name = "L"
			h.add_child(l)
			h.set_meta("item", k)
			goal_box.add_child(h)
		hint_label.text = g["text"]
	for h in goal_box.get_children():
		if h.is_queued_for_deletion():
			continue
		var k: String = h.get_meta("item")
		var l: Label = h.get_node("L")
		l.text = "%s %d/%d" % [Data.item_name(k), sim.goal_progress.get(k, 0), need[k]]
	goal_bar.value = sim.goal_fraction()


func _on_goal_completed(idx: int, unlocks: Array) -> void:
	view.hub_pulse = 1.0
	var names := []
	for u in unlocks:
		if u.begins_with("r:"):
			names.append(Data.item_name(u.substr(2)) + " tarifi")
		else:
			names.append(Data.BUILDINGS[u]["name"])
	var msg := "Sipariş %d tamam!" % (idx + 1)
	if not names.is_empty():
		msg += "\nAçıldı: " + ", ".join(names)
	show_toast(msg, 4.5)
	refresh_tools()
	refresh_goal()
	save_game()


# --------- Makine bilgi paneli ---------

func open_info(p: Vector2i) -> void:
	info_pos = p
	for c in info_panel.get_children():
		c.queue_free()
	var b: Dictionary = sim.s[p]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	info_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(IconView.make_building(b["t"], 48.0, b["r"]))
	var title := _label(Data.BUILDINGS[b["t"]]["name"], 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	info_status = _label("", 20, Color("4a3d70"))
	info_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info_status)
	if b["t"] in Sim.MACHINES:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		v.add_child(grid)
		var recs := sim.recipes_for(b["t"])
		if recs.is_empty():
			v.add_child(_label("Bu makine için henüz tarif yok. Siparişleri tamamla.", 20))
		for r in recs:
			grid.add_child(_recipe_button(p, r, b["rec"] == r))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var rb := _button("Döndür", _info_rotate.bind(p))
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rb)
	var db := _button("Kaldır", _info_delete.bind(p))
	db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(db)
	var cb := _button("Kapat", close_info)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cb)
	info_panel.visible = true
	refresh_info_status()


func _info_rotate(p: Vector2i) -> void:
	sim.rotate(p)
	open_info(p)
	save_game()


func _info_delete(p: Vector2i) -> void:
	_delete_at(p)
	close_info()
	save_game()


func _info_recipe(p: Vector2i, r: String) -> void:
	sim.set_recipe(p, r)
	open_info(p)
	save_game()


func _recipe_button(p: Vector2i, r: String, active: bool) -> Button:
	var rec: Dictionary = Data.RECIPES[r]
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = active
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_info_recipe.bind(p, r))
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 2)
	b.add_child(h)
	for k in rec["in"]:
		h.add_child(_label("%d" % rec["in"][k], 20))
		h.add_child(IconView.make_item(k, 34.0))
	h.add_child(_label(" > ", 22))
	if rec["n"] > 1:
		h.add_child(_label("%d" % rec["n"], 20))
	h.add_child(IconView.make_item(r, 40.0))
	return b


func refresh_info_status() -> void:
	if not sim.s.has(info_pos):
		close_info()
		return
	var b: Dictionary = sim.s[info_pos]
	var txt := ""
	match b["t"]:
		"belt":
			txt = "Hız: %.1f kare/sn. Sürükleyerek yön değiştirebilirsin." % sim.belt_speed()
		"drill":
			if sim.resources.has(info_pos):
				txt = "%s kazıyor: %.2f adet/sn" % [Data.item_name(sim.resources[info_pos]), 1.0 / sim.drill_period()]
			else:
				txt = "Kaynak yok."
		_:
			if b["rec"] == "":
				txt = "Tarif seçilmedi: aşağıdan seç ya da malzeme gönder."
			else:
				var rec: Dictionary = Data.RECIPES[b["rec"]]
				var parts := []
				for k in rec["in"]:
					parts.append("%s %d/%d" % [Data.item_name(k), b["in"].get(k, 0), rec["in"][k]])
				txt = "Üretiyor: %s  |  Girdi: %s  |  Çıkış: %d" % [Data.item_name(b["rec"]), ", ".join(parts), b["out"].size()]
	info_status.text = txt


func close_info() -> void:
	info_panel.visible = false
	info_pos = Vector2i(-999, -999)


# --------- Tam ekran pencereler (araştırma, menü) ---------

func _open_overlay(title: String) -> VBoxContainer:
	close_overlay()
	overlay = ColorRect.new()
	overlay.color = Color(0.05, 0.03, 0.12, 0.78)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pc.offset_left = 18
	pc.offset_right = -18
	pc.offset_top = 60
	pc.offset_bottom = -50
	overlay.add_child(pc)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	pc.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var t := _label(title, 34)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_button("Kapat", close_overlay, 120))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	sc.add_child(v)
	return v


func close_overlay() -> void:
	if overlay:
		overlay.queue_free()
	overlay = null
	overlay_refresh = Callable()
	reset_armed = false


func open_research() -> void:
	var v := _open_overlay("Araştırma")
	v.add_child(_label("Merkeze teslim ettiğin ürünlerle makinelerini geliştir.", 20, Color("4a3d70")))
	var rows := {}
	for k in Data.RESEARCH_ORDER:
		var info: Dictionary = Data.RESEARCH[k]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _sb(Color("ffe2a8"), 16, 3, 12.0, false))
		v.add_child(card)
		var cv := VBoxContainer.new()
		card.add_child(cv)
		var h := HBoxContainer.new()
		cv.add_child(h)
		var nm := _label(info["name"], 26)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var lv := _label("", 22)
		h.add_child(lv)
		cv.add_child(_label(info["desc"], 19, Color("4a3d70")))
		var h2 := HBoxContainer.new()
		cv.add_child(h2)
		var costs := HBoxContainer.new()
		costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		costs.add_theme_constant_override("separation", 10)
		h2.add_child(costs)
		var btn := _button("Geliştir", _buy_research.bind(k), 150)
		h2.add_child(btn)
		var c := sim.research_cost(k)
		if c.is_empty():
			costs.add_child(_label("En üst seviye", 20))
		var cost_labels := {}
		for i in c:
			costs.add_child(IconView.make_item(i, 34.0))
			var cl := _label("", 20)
			costs.add_child(cl)
			cost_labels[i] = cl
		rows[k] = {"lv": lv, "btn": btn, "cl": cost_labels, "c": c}

	v.add_child(_label("Depo", 30))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	v.add_child(grid)
	var inv_labels := {}
	for k in Data.ITEMS:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(200, 0)
		h.add_child(IconView.make_item(k, 36.0))
		var l := _label("", 20)
		h.add_child(l)
		grid.add_child(h)
		inv_labels[k] = l

	overlay_refresh = _refresh_research.bind(rows, inv_labels)
	overlay_refresh.call()


func _refresh_research(rows: Dictionary, inv_labels: Dictionary) -> void:
	for k in rows:
		var r: Dictionary = rows[k]
		r["lv"].text = "Sv. %d" % sim.research[k]
		r["btn"].disabled = not sim.can_research(k)
		for i in r["cl"]:
			r["cl"][i].text = "%d/%d" % [sim.inventory.get(i, 0), r["c"][i]]
	for k in inv_labels:
		inv_labels[k].text = "%d" % sim.inventory.get(k, 0)


func open_menu() -> void:
	var v := _open_overlay("Çark Vadisi")
	var help := _label(
		"- Gez: tek parmakla kaydır, iki parmakla yakınlaştır.\n" +
		"- Bant: parmağını sürükleyerek yol çiz. Tek dokunuş bant koyar ya da döndürür.\n" +
		"- Matkap kaynak karesinde kazar, ürünü okun gösterdiği yöne verir.\n" +
		"- Makineler malzemeyi her yandan alır, çıktıyı ok yönüne verir.\n" +
		"- Her şeyi bantla MERKEZE götür. Siparişler yeni makine ve tarif açar.\n" +
		"- İlerleme bu cihazda otomatik kaydedilir.", 21)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	v.add_child(_label("Teslim edilen ürün: %d" % sim.delivered, 22))
	v.add_child(_button("Merkeze git", _go_hub))
	v.add_child(_button("Kaydet", _manual_save))
	var rb := _button("Oyunu sıfırla", Callable())
	rb.pressed.connect(_reset_pressed.bind(rb))
	v.add_child(rb)


func _buy_research(k: String) -> void:
	if sim.do_research(k):
		show_toast("%s Seviye %d!" % [Data.RESEARCH[k]["name"], sim.research[k]])
		save_game()
		open_research()


func _go_hub() -> void:
	cam.position = (Vector2(Data.HUB) + Vector2(0.5, 0.5)) * Data.TILE
	close_overlay()


func _manual_save() -> void:
	save_game()
	show_toast("Kaydedildi")


func _reset_pressed(rb: Button) -> void:
	if not reset_armed:
		reset_armed = true
		rb.text = "Emin misin? Tekrar bas: her şey silinir"
		return
	sim.reset_progress()
	save_game()
	close_overlay()
	close_info()
	refresh_tools()
	refresh_goal()
	show_toast("Yeni oyun başladı")
