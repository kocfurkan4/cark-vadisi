extends Node2D
## Çark Vadisi: oyun döngüsü, dokunmatik kontrol, arayüz, kayıt.

const SAVE_PATH := "user://save.json"
const LS_KEY := "cark_vadisi_save"
const STEP := 1.0 / 30.0
const INK := Color("1b1433")
const CREAM := Color("fff3d6")
const YELLOW := Color("ffcc33")
const PINK := Color("ff5e9c")
const PURPLE := Color("3a2f66")
const GREEN := Color("7dff8a")

var sim := Sim.new()
var view: WorldView
var cam: Camera2D
var sfx: Sfx
var tool := "pan"
var tool_rot := 0
var last_building := "drill"
var cur_template := {}
var acc := 0.0
var save_t := 0.0
var ui_t := 0.0
var undo_stack := []
var offline_gain := {}
var offline_secs := 0.0
var fresh_reset := false
var settings := {"music": 0.6, "sfx": 0.8}

# dokunma
var touches := {}
var g_mode := "" # pan, belt, ghost, delete, pinch, tap, tsel, tplace
var g_moved := false
var g_start := Vector2.ZERO
var g_cell := Vector2i.ZERO
var g_axis := -1
var g_cur := Vector2i.ZERO
var pinch_d0 := 0.0
var pinch_z0 := 1.0
var pinch_mid := Vector2.ZERO
var mouse_pan := false

# arayüz
var root: Control
var coin_label: Label
var rate_label: Label
var goal_title: Label
var goal_box: HBoxContainer
var goal_bar: ProgressBar
var hint_panel: PanelContainer
var hint_label: Label
var ctx_label: Label
var ctx_cost: HBoxContainer
var rot_btn: Button
var rot_icon: IconView
var undo_btn: Button
var tool_buttons := {}
var slot_icon: IconView
var slot_label: Label
var info_panel: PanelContainer
var info_status: Label
var info_inputs: HBoxContainer
var info_pos := Vector2i(-999, -999)
var overlay: Control
var overlay_refresh: Callable
var tech_detail: VBoxContainer
var toast: Label
var toast_t := 0.0
var reset_armed := false
var _seen_machine_tip := false


func _ready() -> void:
	load_game()
	sim.goal_completed.connect(_on_goal_completed)
	sfx = Sfx.new()
	sfx.music_vol = settings["music"]
	sfx.sfx_vol = settings["sfx"]
	add_child(sfx)
	view = WorldView.new()
	view.sim = sim
	add_child(view)
	cam = Camera2D.new()
	add_child(cam)
	cam.position = (Vector2(Data.HUB) + Vector2(0.5, 1.5)) * Data.TILE
	cam.zoom = Vector2(1.1, 1.1)
	cam.make_current()
	build_ui()
	refresh_tools()
	refresh_goal(true)
	refresh_top()
	if not offline_gain.is_empty():
		show_offline()
	elif sim.delivered == 0 and sim.s.is_empty():
		if fresh_reset:
			show_toast("Büyük güncelleme! Yeni sürüm için oyun baştan başladı.", 4.0)
		show_hint()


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
		refresh_top()
		refresh_ctx()
		if info_panel.visible:
			refresh_info_status()
		if overlay and overlay_refresh.is_valid():
			overlay_refresh.call()
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
		toast.visible = toast_t > 0.0
	var sel = sim.anchor_at(info_pos) if info_panel.visible else null
	view.selected = sel if sel != null else Vector2i(-999, -999)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if sim and view:
			save_game()


# ================= KAYIT =================

func save_game() -> void:
	var d := sim.to_dict()
	d["set"] = settings
	var txt := JSON.stringify(d)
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
	if not d is Dictionary:
		return
	if d.has("set") and d["set"] is Dictionary:
		for k in d["set"]:
			settings[k] = float(d["set"][k])
	if not sim.from_dict(d):
		fresh_reset = true
		return
	var now := Time.get_unix_time_from_system()
	offline_secs = now - float(d.get("at", now))
	var coins0 := sim.coins
	offline_gain = sim.apply_offline(offline_secs)
	if not offline_gain.is_empty():
		offline_gain["_coins"] = sim.coins - coins0


# ================= GİRDİ =================

func screen_to_world(pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * pos


func screen_to_cell(pos: Vector2) -> Vector2i:
	var w := screen_to_world(pos)
	return Vector2i(floori(w.x / Data.TILE), floori(w.y / Data.TILE))


## Büyük şeyde parmak ortada olsun
func center_anchor(pos: Vector2, w: int, h: int) -> Vector2i:
	if w == 1 and h == 1:
		return screen_to_cell(pos)
	var p := screen_to_world(pos) / Data.TILE
	return Vector2i(roundi(p.x - w * 0.5), roundi(p.y - h * 0.5))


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
					_set_zoom(cam.zoom.x * 1.12, e.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_set_zoom(cam.zoom.x / 1.12, e.position)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if mouse_pan:
			_pan(e.relative)
		elif touches.has(0) and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(0, e.position, e.relative)


func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		touches[idx] = pos
		if touches.size() == 1:
			g_moved = false
			g_start = pos
			g_cell = screen_to_cell(pos)
			g_cur = g_cell
			g_axis = -1
			match tool:
				"pan":
					g_mode = "pan"
				"belt":
					g_mode = "belt"
					_update_belt_ghost()
				"delete":
					g_mode = "delete"
					view.del_preview = {}
					_mark_delete(g_cell)
				"template":
					if cur_template.is_empty():
						g_mode = "tsel"
						view.sel_rect = Rect2i(g_cell, Vector2i.ONE)
					else:
						g_mode = "tplace"
						_update_template_ghost(pos)
				_:
					if sim.anchor_at(g_cell) != null:
						g_mode = "tap"
					else:
						g_mode = "ghost"
						_update_build_ghost(pos)
		else:
			_cancel_gesture()
			g_mode = "pinch"
			var ps := touches.values()
			pinch_d0 = maxf(1.0, ps[0].distance_to(ps[1]))
			pinch_z0 = cam.zoom.x
			pinch_mid = (ps[0] + ps[1]) * 0.5
		return
	touches.erase(idx)
	if touches.size() > 0:
		return
	match g_mode:
		"pan", "tap":
			if not g_moved:
				_tap_select(pos)
		"belt":
			_commit_belt()
		"ghost":
			_commit_build()
		"delete":
			_commit_delete()
		"tsel":
			_commit_template_select()
		"tplace":
			_commit_template_place()
	_cancel_gesture()


func _cancel_gesture() -> void:
	g_mode = ""
	view.ghost = []
	view.del_preview = {}
	view.sel_rect = Rect2i()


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
	if not g_moved and pos.distance_to(g_start) > 12.0:
		g_moved = true
	match g_mode:
		"pan":
			if g_moved:
				_pan(rel)
		"tap":
			if g_moved:
				g_mode = "pan"
				_pan(rel)
		"belt":
			var c := screen_to_cell(pos)
			if c != g_cur:
				g_cur = c
				if g_axis < 0:
					var dd := c - g_cell
					g_axis = 0 if absi(dd.x) >= absi(dd.y) else 1
				_update_belt_ghost()
		"ghost":
			_update_build_ghost(pos)
		"tplace":
			_update_template_ghost(pos)
		"tsel":
			var c := screen_to_cell(pos)
			var lo := Vector2i(mini(c.x, g_cell.x), mini(c.y, g_cell.y))
			var hi := Vector2i(maxi(c.x, g_cell.x), maxi(c.y, g_cell.y))
			view.sel_rect = Rect2i(lo, hi - lo + Vector2i.ONE)
		"delete":
			var c := screen_to_cell(pos)
			while g_cur != c:
				g_cur = _step_toward(g_cur, c)
				_mark_delete(g_cur)


func _pan(rel: Vector2) -> void:
	cam.position -= rel / cam.zoom.x
	_clamp_cam()


func _set_zoom(z: float, screen_pos: Vector2) -> void:
	var before := screen_to_world(screen_pos)
	z = clampf(z, 0.4, 2.4)
	cam.zoom = Vector2(z, z)
	cam.force_update_scroll()
	var after := screen_to_world(screen_pos)
	cam.position += before - after
	_clamp_cam()


func _clamp_cam() -> void:
	cam.position = cam.position.clamp(Vector2.ZERO, Vector2(Data.MAP_W, Data.MAP_H) * Data.TILE)


func _step_toward(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if absi(d.x) >= absi(d.y):
		return a + Vector2i(signi(d.x), 0)
	return a + Vector2i(0, signi(d.y))


# --------- bant çizme (L yolu) ---------

func _belt_path() -> Array:
	var cells := [g_cell]
	var p := g_cell
	var corner := Vector2i(g_cur.x, p.y) if g_axis != 1 else Vector2i(p.x, g_cur.y)
	for goal in [corner, g_cur]:
		while p != goal:
			p += Vector2i(signi(goal.x - p.x), signi(goal.y - p.y))
			cells.append(p)
	var out := []
	for i in cells.size():
		var r := tool_rot
		if i + 1 < cells.size():
			r = Sim.DIRS.find(cells[i + 1] - cells[i])
		elif i > 0:
			r = Sim.DIRS.find(cells[i] - cells[i - 1])
		out.append([cells[i], r])
	return out


func _update_belt_ghost() -> void:
	var path := _belt_path()
	var g := []
	var budget := sim.coins
	for i in path.size():
		var p: Vector2i = path[i][0]
		var r: int = path[i][1]
		var cin: int = path[i - 1][1] if i > 0 else r
		var a = sim.anchor_at(p)
		var ok: bool
		if a != null:
			if sim.s[a]["t"] != "belt":
				continue
			ok = true
		else:
			ok = sim.can_place("belt", p, false) == "" and budget >= 1
			if ok:
				budget -= 1
		g.append([p, "belt", r, ok, cin])
	view.ghost = g


func _commit_belt() -> void:
	var path := _belt_path()
	if path.size() == 1:
		var p: Vector2i = path[0][0]
		var a = sim.anchor_at(p)
		if a != null:
			if sim.s[a]["t"] == "belt":
				undo_stack.append([["rot", a, sim.s[a]["r"]]])
				_trim_undo()
				sim.rotate_at(p)
				view.flash[p] = 0.35
				sfx.play("click")
			else:
				open_info(p)
				return
		else:
			_place_with_undo("belt", p, tool_rot)
		save_game()
		return
	var ops := []
	var last_err := ""
	for e in path:
		var p: Vector2i = e[0]
		var r: int = e[1]
		var a = sim.anchor_at(p)
		if a != null:
			if sim.s[a]["t"] == "belt" and sim.s[a]["r"] != r:
				ops.append(["rot", a, sim.s[a]["r"]])
				sim.rotate_at(p, r)
			continue
		var err := sim.place("belt", p, r)
		if err == "":
			ops.append(["place", p])
			view.flash[p] = 0.35
		else:
			last_err = err
	tool_rot = path[-1][1]
	update_ctx()
	if not ops.is_empty():
		undo_stack.append(ops)
		_trim_undo()
		sfx.play("place")
	if last_err != "":
		show_toast("Bazı kareler atlandı: " + last_err)
	save_game()


# --------- bina kurma (hayalet) ---------

func _update_build_ghost(pos: Vector2) -> void:
	var n := Data.size_of(tool)
	var a := center_anchor(pos, n, n)
	view.ghost = [[a, tool, tool_rot, sim.can_place(tool, a) == "", tool_rot]]


func _commit_build() -> void:
	if view.ghost.is_empty():
		return
	var a: Vector2i = view.ghost[0][0]
	var err := sim.can_place(tool, a)
	if err != "":
		show_toast(err)
		return
	_place_with_undo(tool, a, tool_rot)
	if tool in Sim.MACHINES and not _seen_machine_tip:
		_seen_machine_tip = true
		show_toast("Tarif, ilk gelen malzemeye göre seçilir. Değiştirmek için binaya dokun.", 4.0)
	save_game()


func _place_with_undo(t: String, a: Vector2i, r: int) -> void:
	var err := sim.place(t, a, r)
	if err != "":
		show_toast(err)
		return
	for c in sim.cells_of(a, t):
		view.flash[c] = 0.35
	undo_stack.append([["place", a]])
	_trim_undo()
	sfx.play("place")


# --------- şablon ---------

func _commit_template_select() -> void:
	var r := view.sel_rect
	if r.size == Vector2i.ZERO:
		return
	var tp := sim.capture(r)
	if tp["cells"].is_empty():
		show_toast("Seçilen alanda bina yok")
		return
	tp["name"] = "Şablon %d" % (sim.templates.size() + 1)
	sim.templates.append(tp)
	cur_template = tp
	save_game()
	sfx.play("coin")
	show_toast("%s kaydedildi (%d bina). Şimdi parmağınla yerleştir." % [tp["name"], tp["cells"].size()], 3.5)
	update_ctx()


func _update_template_ghost(pos: Vector2) -> void:
	var a := center_anchor(pos, cur_template["w"], cur_template["h"])
	var g := []
	for e in sim.template_preview(cur_template, a):
		g.append([e[0], e[1], e[2], e[3], e[2]])
	view.ghost = g


func _commit_template_place() -> void:
	if view.ghost.is_empty():
		return
	var any_ok := false
	for g in view.ghost:
		if g[3]:
			any_ok = true
	if not any_ok:
		show_toast("Buraya kurulamaz (yer ya da Çark yetmiyor)")
		return
	var a: Vector2i = view.ghost[0][0] - Vector2i(int(cur_template["cells"][0][0]), int(cur_template["cells"][0][1]))
	var placed := sim.place_template(cur_template, a)
	var ops := []
	for p in placed:
		ops.append(["place", p])
		view.flash[p] = 0.35
	if not ops.is_empty():
		undo_stack.append(ops)
		_trim_undo()
		sfx.play("place")
	if placed.size() < cur_template["cells"].size():
		show_toast("%d/%d bina kuruldu" % [placed.size(), cur_template["cells"].size()])
	save_game()


# --------- silme ---------

func _mark_delete(p: Vector2i) -> void:
	var a = sim.anchor_at(p)
	if a == null:
		return
	for c in sim.cells_of(a, sim.s[a]["t"]):
		view.del_preview[c] = true


func _commit_delete() -> void:
	var ops := []
	for p in view.del_preview.keys():
		var info := sim.remove_at(p)
		if not info.is_empty():
			ops.append(["remove", info])
			view.flash[p] = 0.35
	if not ops.is_empty():
		undo_stack.append(ops)
		_trim_undo()
		sfx.play("delete")
		if info_panel.visible and sim.anchor_at(info_pos) == null:
			close_info()
		save_game()


# --------- geri al ---------

func _trim_undo() -> void:
	while undo_stack.size() > 40:
		undo_stack.pop_front()
	if undo_btn:
		undo_btn.disabled = undo_stack.is_empty()


func undo() -> void:
	if undo_stack.is_empty():
		return
	var ops: Array = undo_stack.pop_back()
	ops.reverse()
	for op in ops:
		match op[0]:
			"place":
				sim.remove_at(op[1])
			"rot":
				if sim.s.has(op[1]):
					sim.rotate_at(op[1], op[2])
			"remove":
				var info: Dictionary = op[1]
				if sim.place(info["t"], info["a"], info["r"]) == "":
					sim.s[info["a"]]["rec"] = info["rec"]
	_trim_undo()
	close_info()
	sfx.play("delete")
	show_toast("Geri alındı", 1.0)
	save_game()


func _tap_select(pos: Vector2) -> void:
	var c := screen_to_cell(pos)
	if sim.anchor_at(c) != null:
		open_info(c)
		sfx.play("click")
	else:
		close_info()


# ================= ARAYÜZ =================

func _sb(bg: Color, radius := 16, bw := 4, margin := 10.0, shadow := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = INK
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_offset = Vector2(3, 4)
		sb.shadow_size = 1
	return sb


func _make_theme() -> Theme:
	var th := Theme.new()
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.7
	th.default_font = fv
	th.default_font_size = 24
	th.set_stylebox("normal", "Button", _sb(CREAM, 14, 3, 6.0))
	th.set_stylebox("hover", "Button", _sb(CREAM, 14, 3, 6.0))
	th.set_stylebox("pressed", "Button", _sb(YELLOW, 14, 3, 6.0))
	th.set_stylebox("hover_pressed", "Button", _sb(YELLOW, 14, 3, 6.0))
	th.set_stylebox("disabled", "Button", _sb(Color("b8ae9b"), 14, 3, 6.0, false))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(k, "Button", INK)
	th.set_color("font_disabled_color", "Button", Color("5b5277"))
	th.set_color("font_color", "Label", INK)
	th.set_stylebox("panel", "PanelContainer", _sb(CREAM, 18, 4, 12.0))
	th.set_stylebox("background", "ProgressBar", _sb(Color("d9cfb8"), 6, 2, 0.0, false))
	th.set_stylebox("fill", "ProgressBar", _sb(PINK, 6, 2, 0.0, false))
	var sl := _sb(Color("d9cfb8"), 8, 2, 0.0, false)
	sl.content_margin_top = 8
	sl.content_margin_bottom = 8
	th.set_stylebox("slider", "HSlider", sl)
	th.set_stylebox("grabber_area", "HSlider", _sb(PINK, 8, 2, 0.0, false))
	th.set_stylebox("grabber_area_highlight", "HSlider", _sb(PINK, 8, 2, 0.0, false))
	return th


func _label(text: String, size := 24, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, cb: Callable, min_w := 0.0, h := 60.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, h)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _icon_button(icon: Control, cb: Callable, sz := 64.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.pressed.connect(cb)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 10
	icon.offset_top = 10
	icon.offset_right = -10
	icon.offset_bottom = -10
	b.add_child(icon)
	return b


func _icon_of(spec: String, sz: float) -> Control:
	var k := spec.substr(2)
	match spec.substr(0, 2):
		"b:":
			return IconView.make_building(k, sz)
		"i:":
			return IconView.make_item(k, sz)
	var g := Glyph.new(k)
	g.custom_minimum_size = Vector2(sz, sz)
	return g


func _coin_row(n: int, size := 20, col := INK) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 2)
	var g := Glyph.new("coin")
	g.custom_minimum_size = Vector2(size + 8, size + 8)
	h.add_child(g)
	h.add_child(_label(str(n), size, col))
	return h


func _tool_button(icon: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 88)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	b.add_child(v)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.custom_minimum_size = Vector2(54, 54)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(icon)
	var l := _label(text, 17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.name = "L"
	v.add_child(l)
	return b


func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	layer.add_child(root)

	# --- Üst: para + düğmeler, altında sipariş kartı ---
	var topv := VBoxContainer.new()
	topv.set_anchors_preset(Control.PRESET_TOP_WIDE)
	topv.offset_left = 10
	topv.offset_right = -10
	topv.offset_top = 12
	topv.offset_bottom = 12
	topv.add_theme_constant_override("separation", 8)
	topv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(topv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topv.add_child(top)
	var coin := PanelContainer.new()
	coin.add_theme_stylebox_override("panel", _sb(INK, 30, 3, 8.0))
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(coin)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	coin.add_child(ch)
	var cg := Glyph.new("coin")
	cg.custom_minimum_size = Vector2(50, 50)
	ch.add_child(cg)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", -6)
	ch.add_child(cv)
	coin_label = _label("0", 30, YELLOW)
	cv.add_child(coin_label)
	rate_label = _label("", 16, Color("c9bfe8"))
	cv.add_child(rate_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	top.add_child(_icon_button(Glyph.new("flask"), open_tech, 78))
	top.add_child(_icon_button(Glyph.new("menu"), open_menu, 78))

	var gb := Button.new()
	gb.custom_minimum_size = Vector2(0, 74)
	gb.add_theme_stylebox_override("pressed", _sb(CREAM, 14, 3, 6.0))
	gb.pressed.connect(toggle_hint)
	topv.add_child(gb)
	var gv := VBoxContainer.new()
	gv.set_anchors_preset(Control.PRESET_FULL_RECT)
	gv.offset_left = 12
	gv.offset_right = -12
	gv.offset_top = 6
	gv.offset_bottom = -6
	gv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gv.add_theme_constant_override("separation", 2)
	gb.add_child(gv)
	var gh := HBoxContainer.new()
	gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gv.add_child(gh)
	goal_title = _label("SİPARİŞ 1", 18, Color("b0306a"))
	gh.add_child(goal_title)
	goal_bar = ProgressBar.new()
	goal_bar.custom_minimum_size = Vector2(0, 12)
	goal_bar.show_percentage = false
	goal_bar.max_value = 1.0
	goal_bar.step = 0.0
	goal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gh.add_child(goal_bar)
	goal_box = HBoxContainer.new()
	goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_box.add_theme_constant_override("separation", 12)
	gv.add_child(goal_box)

	hint_panel = PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", _sb(INK, 16, 3, 12.0))
	hint_panel.visible = false
	topv.add_child(hint_panel)
	var hv := HBoxContainer.new()
	hv.add_theme_constant_override("separation", 10)
	hint_panel.add_child(hv)
	hint_label = _label("", 20, CREAM)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(hint_label)
	var ok := _button("Tamam", toggle_hint, 100, 50)
	ok.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hv.add_child(ok)

	# --- Alt ---
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 8
	bottom.offset_right = -8
	bottom.offset_top = -26
	bottom.offset_bottom = -26
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)

	info_panel = PanelContainer.new()
	info_panel.visible = false
	bottom.add_child(info_panel)

	var fl := HBoxContainer.new()
	fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.alignment = BoxContainer.ALIGNMENT_END
	fl.add_theme_constant_override("separation", 10)
	bottom.add_child(fl)
	undo_btn = _icon_button(Glyph.new("undo"), undo, 80)
	undo_btn.disabled = true
	fl.add_child(undo_btn)
	rot_icon = IconView.make_building("belt", 40.0)
	rot_btn = _icon_button(rot_icon, _rotate_tool, 80)
	fl.add_child(rot_btn)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _sb(PURPLE, 20, 4, 8.0))
	bottom.add_child(bar)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bar.add_child(bv)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 6)
	bv.add_child(cr)
	ctx_label = _label("", 18, CREAM)
	ctx_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctx_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cr.add_child(ctx_label)
	ctx_cost = HBoxContainer.new()
	cr.add_child(ctx_cost)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	bv.add_child(h)
	for spec in [["pan", "Gez"], ["belt", "Bant"], ["slot", ""], ["shop", "Yapılar"], ["template", "Şablon"], ["delete", "Sil"]]:
		var t: String = spec[0]
		var ic: Control
		if t == "slot":
			slot_icon = IconView.make_building(last_building, 54.0)
			ic = slot_icon
		else:
			ic = IconView.make_building(t, 54.0)
		var b := _tool_button(ic, spec[1], _tool_pressed.bind(t))
		if t == "slot":
			slot_label = b.get_child(0).get_node("L")
		h.add_child(b)
		tool_buttons[t] = b

	toast = _label("", 23, YELLOW)
	toast.set_anchors_preset(Control.PRESET_CENTER)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.custom_minimum_size = Vector2(560, 0)
	toast.offset_left = -280
	toast.offset_right = 280
	toast.add_theme_stylebox_override("normal", _sb(INK, 16, 3, 14.0))
	toast.visible = false
	root.add_child(toast)
	update_ctx()


func show_toast(text: String, dur := 2.2) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	toast_t = dur
	await get_tree().process_frame
	toast.offset_top = -toast.size.y * 0.5 - 140
	toast.offset_bottom = toast.offset_top + toast.size.y


func show_hint() -> void:
	hint_label.text = Data.goal(sim.goal_index)["text"]
	hint_panel.visible = true


func toggle_hint() -> void:
	if hint_panel.visible:
		hint_panel.visible = false
	else:
		show_hint()


func _tool_pressed(t: String) -> void:
	sfx.play("click")
	match t:
		"shop":
			tool_buttons["shop"].set_pressed_no_signal(false)
			open_shop()
		"slot":
			_select_tool(last_building)
		"template":
			_select_tool("template")
			open_templates()
		_:
			_select_tool(t)


func _select_tool(t: String) -> void:
	tool = t
	if Data.BUILDINGS.has(t) and t != "belt":
		last_building = t
		slot_icon.building = t
		slot_icon.queue_redraw()
		slot_label.text = Data.BUILDINGS[t]["name"]
	if t != "template":
		cur_template = {}
	for k in tool_buttons:
		var on: bool = k == t or (k == "slot" and Data.BUILDINGS.has(t) and t != "belt")
		tool_buttons[k].set_pressed_no_signal(on)
	if t != "pan":
		close_info()
	update_ctx()


func _rotate_tool() -> void:
	sfx.play("click")
	if tool == "template" and not cur_template.is_empty():
		cur_template = Sim.rotate_template(cur_template)
		show_toast("Şablon döndürüldü", 1.0)
		return
	tool_rot = (tool_rot + 1) % 4
	update_ctx()


func update_ctx() -> void:
	if not ctx_label:
		return
	match tool:
		"pan":
			ctx_label.text = "Kaydır, iki parmakla yakınlaştır. Binaya dokun: ayarlar."
		"delete":
			ctx_label.text = "Dokun ya da sürükle: kırmızılar silinir, Çark geri gelir."
		"template":
			if cur_template.is_empty():
				ctx_label.text = "Şablon: kopyalamak istediğin bölgeyi parmağınla çerçevele."
			else:
				ctx_label.text = "%s: sürükleyip bırak, kurulur. Döndür ile çevir." % cur_template["name"]
		_:
			ctx_label.text = "%s: %s" % [Data.BUILDINGS[tool]["name"], Data.BUILDINGS[tool]["desc"]]
	rot_btn.visible = Data.BUILDINGS.has(tool) or (tool == "template" and not cur_template.is_empty())
	rot_icon.building = tool if Data.BUILDINGS.has(tool) else "template"
	rot_icon.rot = tool_rot
	rot_icon.queue_redraw()
	refresh_ctx()


func refresh_ctx() -> void:
	for c in ctx_cost.get_children():
		c.queue_free()
	var cost := -1
	if Data.BUILDINGS.has(tool):
		cost = sim.building_cost(tool)
	elif tool == "template" and not cur_template.is_empty():
		cost = cur_template["cost"]
	if cost >= 0:
		ctx_cost.add_child(_coin_row(cost, 20, GREEN if sim.coins >= cost else Color("ff8fa3")))


func refresh_tools() -> void:
	if not sim.unlocked.get(last_building, false):
		last_building = "drill"
	slot_icon.building = last_building
	slot_label.text = Data.BUILDINGS[last_building]["name"]
	if Data.BUILDINGS.has(tool) and not sim.unlocked.get(tool, false):
		tool = "pan"
	_select_tool(tool)


func refresh_top() -> void:
	coin_label.text = _fmt(sim.coins)
	var income := 0.0
	for k in sim.rates:
		income += sim.rates[k] * Data.item_value(k)
	rate_label.text = "+%s/dk" % _fmt(roundi(income * 60.0)) if income > 0.0 else "Çark"


func _fmt(n: int) -> String:
	if n >= 100000:
		return "%.1fB" % (n / 1000.0)
	var s := str(n)
	if n >= 1000:
		s = s.substr(0, s.length() - 3) + "." + s.substr(s.length() - 3)
	return s


func refresh_goal(force := false) -> void:
	var g := Data.goal(sim.goal_index)
	goal_title.text = "SİPARİŞ %d  " % (sim.goal_index + 1)
	var need: Dictionary = g["need"]
	if force or goal_box.get_meta("gi", -1) != sim.goal_index:
		for c in goal_box.get_children():
			c.queue_free()
		goal_box.set_meta("gi", sim.goal_index)
		for k in need:
			var h := HBoxContainer.new()
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 2)
			h.add_child(IconView.make_item(k, 36.0))
			var l := _label("", 21)
			l.name = "L"
			h.add_child(l)
			h.set_meta("item", k)
			goal_box.add_child(h)
		var rw := _coin_row(g.get("reward", 0), 18, Color("1f8a4c"))
		goal_box.add_child(rw)
		hint_label.text = g["text"]
	for h in goal_box.get_children():
		if h.is_queued_for_deletion() or not h.has_meta("item"):
			continue
		var k: String = h.get_meta("item")
		var l: Label = h.get_node("L")
		l.text = "%d/%d" % [sim.goal_progress.get(k, 0), need[k]]
	goal_bar.value = sim.goal_fraction()


func _on_goal_completed(idx: int, g: Dictionary) -> void:
	if view:
		view.hub_pulse = 1.0
	if root == null:
		return
	root.add_child(Confetti.new())
	sfx.play("fanfare")
	show_toast("SİPARİŞ %d TAMAM!\nÖdül: %d Çark" % [idx + 1, g.get("reward", 0)], 4.5)
	refresh_goal(true)
	show_hint()
	save_game()


# --------- Bina bilgi paneli ---------

func open_info(p: Vector2i) -> void:
	var a = sim.anchor_at(p)
	if a == null:
		return
	info_pos = a
	for c in info_panel.get_children():
		c.queue_free()
	var b: Dictionary = sim.s[a]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	info_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(IconView.make_building(b["t"], 52.0, b["r"]))
	var title := _label(Data.BUILDINGS[b["t"]]["name"], 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	info_inputs = HBoxContainer.new()
	info_inputs.add_theme_constant_override("separation", 2)
	head.add_child(info_inputs)
	info_status = _label("", 19, Color("4a3d70"))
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
			v.add_child(_label("Bu bina için açık tarif yok: teknoloji ağacına bak.", 19))
		for r in recs:
			grid.add_child(_recipe_button(a, r, b["rec"] == r))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for spec in [["Döndür", _info_rotate.bind(a)], ["Kaldır", _info_delete.bind(a)], ["Kapat", close_info]]:
		var bt := _button(spec[0], spec[1], 0, 56)
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bt)
	info_panel.visible = true
	refresh_info_status()


func _info_rotate(a: Vector2i) -> void:
	undo_stack.append([["rot", a, sim.s[a]["r"]]])
	_trim_undo()
	sim.rotate_at(a)
	sfx.play("click")
	open_info(a)
	save_game()


func _info_delete(a: Vector2i) -> void:
	var info := sim.remove_at(a)
	if not info.is_empty():
		undo_stack.append([["remove", info]])
		_trim_undo()
		sfx.play("delete")
	close_info()
	save_game()


func _info_recipe(a: Vector2i, r: String) -> void:
	sim.set_recipe(a, r)
	sfx.play("click")
	open_info(a)
	save_game()


func _recipe_button(a: Vector2i, r: String, active: bool) -> Button:
	var rec: Dictionary = Data.RECIPES[r]
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = active
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_info_recipe.bind(a, r))
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 0)
	b.add_child(h)
	for k in rec["in"]:
		if rec["in"][k] > 1:
			h.add_child(_label("%d" % rec["in"][k], 18))
		h.add_child(IconView.make_item(k, 30.0))
	h.add_child(_label(" = ", 20))
	if rec["n"] > 1:
		h.add_child(_label("%d" % rec["n"], 18))
	h.add_child(IconView.make_item(r, 38.0))
	return b


func refresh_info_status() -> void:
	if not sim.s.has(info_pos):
		close_info()
		return
	var b: Dictionary = sim.s[info_pos]
	var txt := ""
	for c in info_inputs.get_children():
		c.queue_free()
	match b["t"]:
		"belt":
			txt = "Hız: %.1f kare/sn." % sim.belt_speed()
		"drill":
			if sim.resources.has(info_pos):
				txt = "%s kazıyor: %.1f adet/dk" % [Data.item_name(sim.resources[info_pos]), 60.0 / sim.drill_period()]
			else:
				txt = "Kaynak yok."
		"splitter":
			txt = "Gelen ürünü öne, sağa ve sola sırayla dağıtır."
		"tunnel":
			if b["pt"] != null:
				txt = "Giriş: ürünler %d kare ilerideki tünelden çıkar." % roundi(Vector2(b["pt"] - info_pos).length())
			else:
				txt = "Çıkış ya da eşini bekliyor: aynı yöne bakan ikinci tüneli en fazla 6 kare ileriye koy."
		_:
			if b["rec"] == "":
				txt = "Tarif seçilmedi: aşağıdan seç ya da malzeme gönder."
			else:
				var rec: Dictionary = Data.RECIPES[b["rec"]]
				var per_min: float = 60.0 / rec["t"] * sim.machine_mult() * rec["n"]
				txt = "Üretiyor: %s (en fazla %.0f/dk). Bekleyen: %d" % [Data.item_name(b["rec"]), per_min, b["out"].size()]
				for k in rec["in"]:
					info_inputs.add_child(IconView.make_item(k, 30.0))
					var ok: bool = b["in"].get(k, 0) >= rec["in"][k]
					info_inputs.add_child(_label("%d/%d " % [b["in"].get(k, 0), rec["in"][k]], 18,
						Color("1f8a4c") if ok else Color("c0392b")))
	info_status.text = txt


func close_info() -> void:
	if info_panel:
		info_panel.visible = false
	info_pos = Vector2i(-999, -999)


# --------- Tam ekran pencereler ---------

func _open_overlay(title: String, icon: Control = null) -> VBoxContainer:
	close_overlay()
	overlay = ColorRect.new()
	overlay.color = Color(0.05, 0.03, 0.12, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pc.offset_left = 14
	pc.offset_right = -14
	pc.offset_top = 46
	pc.offset_bottom = -36
	pc.add_theme_stylebox_override("panel", _sb(CREAM, 22, 4, 0.0))
	overlay.add_child(pc)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	pc.add_child(outer)
	var hb := PanelContainer.new()
	var hs := _sb(PINK, 18, 4, 10.0, false)
	hs.corner_radius_bottom_left = 0
	hs.corner_radius_bottom_right = 0
	hb.add_theme_stylebox_override("panel", hs)
	outer.add_child(hb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	hb.add_child(head)
	if icon:
		icon.custom_minimum_size = Vector2(52, 52)
		head.add_child(icon)
	var t := _label(title, 32, CREAM)
	t.add_theme_constant_override("outline_size", 8)
	t.add_theme_color_override("font_outline_color", INK)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	head.add_child(_button("Kapat", close_overlay, 120, 56))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	return v


func close_overlay() -> void:
	if overlay:
		overlay.queue_free()
	overlay = null
	overlay_refresh = Callable()
	reset_armed = false


# --- Yapı dükkânı ---

func open_shop() -> void:
	var v := _open_overlay("Yapılar", IconView.make_building("shop", 52.0))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	var btns := {}
	for t in Data.SHOP_ORDER:
		var unlocked: bool = sim.unlocked.get(t, false)
		var b := Button.new()
		b.custom_minimum_size = Vector2(318, 250)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", _sb(Color("fffaf0") if unlocked else Color("e3dacb"), 16, 3, 8.0))
		b.pressed.connect(_shop_pick.bind(t))
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 10
		cv.offset_right = -10
		cv.offset_top = 8
		cv.offset_bottom = -8
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 2)
		b.add_child(cv)
		cv.add_child(_label(Data.BUILDINGS[t]["name"].to_upper(), 22))
		var ic := IconView.make_building(t, 110.0, 1)
		ic.animate = true
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if not unlocked:
			ic.modulate = Color(1, 1, 1, 0.35)
		cv.add_child(ic)
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _sb(YELLOW if unlocked else Color("cfc5b3"), 12, 3, 4.0, false))
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(pill)
		var ph := HBoxContainer.new()
		ph.alignment = BoxContainer.ALIGNMENT_CENTER
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(ph)
		if unlocked:
			ph.add_child(_coin_row(sim.building_cost(t), 22))
		else:
			var lg := Glyph.new("lock")
			lg.custom_minimum_size = Vector2(30, 30)
			ph.add_child(lg)
			ph.add_child(_label("Ağaçtan aç", 19))
		grid.add_child(b)
		btns[t] = b


func _shop_pick(t: String) -> void:
	if not sim.unlocked.get(t, false):
		show_toast("Kilitli: teknoloji ağacından aç")
		return
	sfx.play("click")
	close_overlay()
	_select_tool(t)


# --- Teknoloji ağacı ---

func open_tech() -> void:
	sfx.play("click")
	var v := _open_overlay("Teknoloji", Glyph.new("flask"))
	tech_detail = VBoxContainer.new()
	tech_detail.add_theme_constant_override("separation", 6)
	v.add_child(tech_detail)
	_show_tech_detail("")
	var tv := TechView.new()
	tv.sim = sim
	var maxr := 0
	for id in Data.TECH:
		maxr = maxi(maxr, Data.TECH[id]["pos"][1])
	tv.custom_minimum_size = Vector2(7 * TechView.CW + 20, (maxr + 1) * TechView.RH + 20)
	v.add_child(tv)
	for id in Data.TECH:
		var st := sim.tech_state(id)
		var b := Button.new()
		b.position = TechView.node_pos(id)
		b.size = Vector2(TechView.NS, TechView.NS)
		var col := Color("9dea8c") if st == "done" else (YELLOW if sim.can_unlock(id) else (CREAM if st == "open" else Color("d6ccba")))
		b.add_theme_stylebox_override("normal", _sb(col, 14, 3, 4.0, st != "locked"))
		b.add_theme_stylebox_override("hover", _sb(col, 14, 3, 4.0, st != "locked"))
		b.add_theme_stylebox_override("pressed", _sb(PINK, 14, 3, 4.0))
		b.pressed.connect(_show_tech_detail.bind(id))
		var ic := _icon_of(Data.TECH[id]["icon"], 60.0)
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 10
		ic.offset_top = 10
		ic.offset_right = -10
		ic.offset_bottom = -10
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if st == "locked":
			ic.modulate = Color(1, 1, 1, 0.3)
		b.add_child(ic)
		if st == "locked":
			var lg := Glyph.new("lock")
			lg.position = Vector2(48, 48)
			lg.size = Vector2(28, 28)
			b.add_child(lg)
		tv.add_child(b)
	var first := ""
	for id in Data.TECH:
		if sim.tech_state(id) == "open":
			first = id
			break
	_show_tech_detail(first)


func _show_tech_detail(id: String) -> void:
	for c in tech_detail.get_children():
		c.queue_free()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(Color("ffe2a8"), 16, 3, 12.0, false))
	tech_detail.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	if id == "":
		cv.add_child(_label("Bir düğüme dokun. Açmak için Kuleye teslim ettiğin ürünler harcanır.", 19))
		return
	var tdata: Dictionary = Data.TECH[id]
	var h := HBoxContainer.new()
	cv.add_child(h)
	h.add_child(_icon_of(tdata["icon"], 50.0))
	var nm := _label(tdata["name"], 26)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	var st := sim.tech_state(id)
	cv.add_child(_label(Data.tech_desc(id), 19, Color("4a3d70")))
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 6)
	cv.add_child(h2)
	var costs := HBoxContainer.new()
	costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(costs)
	for i in tdata["cost"]:
		costs.add_child(IconView.make_item(i, 32.0))
		var have: int = sim.inventory.get(i, 0)
		costs.add_child(_label("%d/%d " % [have, tdata["cost"][i]], 19, Color("1f8a4c") if have >= tdata["cost"][i] else Color("c0392b")))
	match st:
		"done":
			h2.add_child(_label("AÇIK", 22, Color("1f8a4c")))
		"locked":
			var names := []
			for p in tdata["parents"]:
				if not sim.tech.has(p):
					names.append(Data.TECH[p]["name"])
			h2.add_child(_label("Önce: " + ", ".join(names), 17, Color("c0392b")))
		_:
			var b := _button("Aç", _unlock_tech.bind(id), 120, 54)
			b.disabled = not sim.can_unlock(id)
			h2.add_child(b)


func _unlock_tech(id: String) -> void:
	if sim.unlock_tech(id):
		sfx.play("fanfare")
		root.add_child(Confetti.new())
		show_toast("%s açıldı!\n%s" % [Data.TECH[id]["name"], Data.tech_desc(id)], 3.0)
		refresh_tools()
		save_game()
		open_tech()


# --- Şablonlar ---

func open_templates() -> void:
	var v := _open_overlay("Şablonlar", IconView.make_building("template", 52.0))
	v.add_child(_label("Kurduğun bir düzeni kaydet, başka yere tek hamlede kopyala. Bedeli Çark ile ödenir.", 19, Color("4a3d70")))
	var nb := _button("+ Yeni şablon: haritada alan seç", _new_template_select, 0, 64)
	v.add_child(nb)
	if sim.templates.is_empty():
		v.add_child(_label("Henüz şablon yok.", 20))
	for i in sim.templates.size():
		var tp: Dictionary = sim.templates[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _sb(Color("fffaf0"), 16, 3, 10.0, false))
		v.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		card.add_child(h)
		var pv := TemplatePreview.new()
		pv.tp = tp
		pv.custom_minimum_size = Vector2(110, 110)
		h.add_child(pv)
		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(cv)
		cv.add_child(_label("%s  (%dx%d)" % [tp["name"], tp["w"], tp["h"]], 22))
		var counts := {}
		for c in tp["cells"]:
			counts[c[2]] = counts.get(c[2], 0) + 1
		var ch := HBoxContainer.new()
		cv.add_child(ch)
		for k in counts:
			ch.add_child(IconView.make_building(k, 30.0))
			ch.add_child(_label("%d " % counts[k], 18))
		var bh := HBoxContainer.new()
		bh.add_theme_constant_override("separation", 6)
		cv.add_child(bh)
		bh.add_child(_coin_row(tp["cost"], 20))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(sp)
		bh.add_child(_button("İnşa et", _use_template.bind(i), 110, 52))
		bh.add_child(_button("Sil", _delete_template.bind(i), 70, 52))


func _new_template_select() -> void:
	cur_template = {}
	close_overlay()
	_select_tool("template")


func _use_template(i: int) -> void:
	cur_template = sim.templates[i].duplicate(true)
	close_overlay()
	tool = "template"
	for k in tool_buttons:
		tool_buttons[k].set_pressed_no_signal(k == "template")
	update_ctx()
	show_toast("Parmağınla yerleştir, bırakınca kurulur.", 2.5)


func _delete_template(i: int) -> void:
	sim.templates.remove_at(i)
	save_game()
	open_templates()


# --- Menü, istatistik, ayarlar ---

func open_menu() -> void:
	sfx.play("click")
	var v := _open_overlay("Ayarlar", Glyph.new("menu"))
	for spec in [["Müzik", "music"], ["Ses efektleri", "sfx"]]:
		v.add_child(_label(spec[0], 24))
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = settings[spec[1]]
		sl.custom_minimum_size = Vector2(0, 44)
		sl.value_changed.connect(_vol_changed.bind(spec[1]))
		v.add_child(sl)
	v.add_child(_button("Üretim İstatistikleri", open_stats, 0, 64))
	v.add_child(_button("Kuleye git", _go_hub, 0, 64))
	var help := _label(
		"- Gez: tek parmakla kaydır, iki parmakla yakınlaştır.\n" +
		"- Bant: sürükle, L şeklinde yol çizilir; bırakınca kurulur.\n" +
		"- Yapılar: binayı seç, haritada sürükleyip bırak. Yeşil = uygun.\n" +
		"- Binalar ürünü her yandan alır, ok yönüne verir.\n" +
		"- Kuleye teslim edilen her ürün Çark kazandırır; binalar Çark ile alınır.\n" +
		"- Teknoloji ağacı (şişe) yeni bina, tarif ve hız açar.\n" +
		"- Oyun kapalıyken de fabrika çalışır.", 19)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	var rb := _button("Oyunu sıfırla", Callable(), 0, 60)
	rb.pressed.connect(_reset_pressed.bind(rb))
	v.add_child(rb)


func _vol_changed(val: float, key: String) -> void:
	settings[key] = val
	if key == "music":
		sfx.set_music_vol(val)
	else:
		sfx.sfx_vol = val
		sfx.play("click")
	save_game()


func open_stats() -> void:
	var v := _open_overlay("İstatistikler", Glyph.new("chart"))
	var income := 0.0
	for k in sim.rates:
		income += sim.rates[k] * Data.item_value(k)
	v.add_child(_label("Gelir: %d Çark/dk   Toplam kazanç: %s" % [roundi(income * 60.0), _fmt(sim.coins_total)], 21))
	v.add_child(_label("Teslim edilen ürün: %s   Bina: %d" % [_fmt(sim.delivered), sim.s.size()], 21))
	var maxr := 0.001
	for k in sim.rates:
		maxr = maxf(maxr, sim.rates[k])
	for k in Data.ITEMS:
		var have: int = sim.inventory.get(k, 0)
		var rate: float = sim.rates.get(k, 0.0)
		if have == 0 and rate == 0.0:
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		h.add_child(IconView.make_item(k, 38.0))
		var nm := _label(Data.item_name(k), 19)
		nm.custom_minimum_size = Vector2(170, 0)
		h.add_child(nm)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = maxr
		bar.value = rate
		bar.custom_minimum_size = Vector2(0, 22)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		h.add_child(_label("%d/dk  (%s)" % [roundi(rate * 60.0), _fmt(have)], 18))
	v.add_child(_label("Hızlar son 30 saniyelik teslimata göre hesaplanır.", 16, Color("4a3d70")))


func show_offline() -> void:
	var v := _open_overlay("Sen yokken...")
	var hrs := int(offline_secs / 3600.0)
	var mins := int(fmod(offline_secs, 3600.0) / 60.0)
	var dur := ("%d sa %d dk" % [hrs, mins]) if hrs > 0 else ("%d dk" % mins)
	var l := _label("Fabrika %s çalıştı ve Kuleye şunları teslim etti:" % dur, 21)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(_coin_row(offline_gain.get("_coins", 0), 30, Color("1f8a4c")))
	var grid := GridContainer.new()
	grid.columns = 2
	v.add_child(grid)
	for k in offline_gain:
		if k == "_coins":
			continue
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(300, 0)
		h.add_child(IconView.make_item(k, 38.0))
		h.add_child(_label("+%d %s" % [offline_gain[k], Data.item_name(k)], 20))
		grid.add_child(h)
	v.add_child(_label("Verim: %%%d (Teknoloji > Gece Vardiyası)" % roundi(Data.offline_eff(sim.research["night"]) * 100), 18, Color("4a3d70")))
	v.add_child(_button("Topla!", _collect_offline, 0, 64))
	offline_gain = {}


func _collect_offline() -> void:
	sfx.play("coin")
	close_overlay()


func _go_hub() -> void:
	cam.position = (Vector2(Data.HUB) + Vector2(0.5, 1.5)) * Data.TILE
	close_overlay()


func _reset_pressed(rb: Button) -> void:
	if not reset_armed:
		reset_armed = true
		rb.text = "Emin misin? Tekrar bas: her şey silinir"
		return
	sim.reset_progress()
	undo_stack.clear()
	_trim_undo()
	save_game()
	close_overlay()
	close_info()
	refresh_tools()
	refresh_goal(true)
	show_toast("Yeni oyun başladı")
