extends Node2D
## Çark Vadisi: oyun döngüsü, dokunmatik kontrol, arayüz, kayıt.

const SAVE_PATH := "user://save.json"
const LS_KEY := "cark_vadisi_save"
const STEP := 1.0 / 30.0
# Minimal palet (15 Aralık 2026): koyu antrasit panel, krem yazı, tek pirinç vurgu
const TEXT := Color("f2f0eb")
const MUTED := Color("9e9a92")
const PANEL := Color(0.11, 0.118, 0.129, 0.92)
const PANEL2 := Color("2c2f33")
const LINE := Color("42464b")
const BRASS := Color("d4a73a")
const OKG := Color("76a062")
const BAD := Color("be503e")
const BADT := Color("e08a78")
# eski adlar (yeni karşılıkları)
const INK := TEXT
const CREAM := PANEL2
const YELLOW := BRASS
const PINK := BRASS
const PURPLE := PANEL
const GREEN := OKG

var sim := Sim.new()
var view: Dunya3D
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
# ilk açılışta sesler kısık başlar (telefon sessizdeyken web'de yine çalabilir)
var settings := {"music": 0.35, "sfx": 0.6, "amb": 0.15, "music_on": 1.0, "sfx_on": 1.0, "amb_on": 1.0, "mute": 0.0}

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
var last_pan_pos := Vector2.ZERO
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
var undo_btn: Button
var tool_buttons := {}
var drawer: PanelContainer
var build_bar: VBoxContainer
var fab_row: Control
var up_sel := {}
var up_step := 1
var up_redraw: Callable
var copy_rec := ""
var copy_t := ""
var recent := []
var recent_row: HBoxContainer
var g_t0 := 0.0
var long_copy := false
var info_recipes := false
var saved_cam := []
var lv_badge: LevelBadge
var boost_label: Label
var quest_dot: Control
var q_tab := "gun"
var q_body: VBoxContainer
const LONG_PRESS := 0.45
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
	sim.prog.leveled.connect(_on_level_up)
	sim.prog.achieved.connect(_on_achieved)
	sfx = Sfx.new()
	add_child(sfx)
	_apply_audio()
	view = Dunya3D.new()
	view.sim = sim
	add_child(view)
	if saved_cam.size() == 4:
		# kaldığın yerden: kamera konumu, yakınlık ve yön
		view.yaw_step = int(saved_cam[3]) % 4
		view.zoom = clampf(float(saved_cam[2]), 0.4, 2.4)
		view.focus(Vector2(float(saved_cam[0]), float(saved_cam[1])))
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
	_check_long_press()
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
	if view:
		d["cam"] = [view.target.x, view.target.z, view.zoom, view.yaw_step]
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
	if d.has("cam") and d["cam"] is Array and d["cam"].size() == 4:
		saved_cam = d["cam"]
	var now := Time.get_unix_time_from_system()
	offline_secs = now - float(d.get("at", now))
	var coins0 := sim.coins
	offline_gain = sim.apply_offline(offline_secs)
	if not offline_gain.is_empty():
		offline_gain["_coins"] = sim.coins - coins0


# ================= GİRDİ =================

## Ekran noktasının zemindeki yeri (eski 2B birimiyle: kare * TILE)
func screen_to_world(pos: Vector2) -> Vector2:
	return view.pick_world(pos) * Data.TILE


func screen_to_cell(pos: Vector2) -> Vector2i:
	return view.pick_cell(pos)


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
					_set_zoom(view.zoom * 1.12, e.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_set_zoom(view.zoom / 1.12, e.position)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if mouse_pan:
			_pan_screen(e.position - e.relative, e.position)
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
			g_t0 = Time.get_ticks_msec() / 1000.0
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
				"land":
					g_mode = "land"
					view.del_preview = {}
					_mark_land(g_cell)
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
			pinch_z0 = view.zoom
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
		"land":
			_commit_land()
		"tsel":
			_commit_template_select()
		"tplace":
			_commit_template_place()
	_cancel_gesture()


func _cancel_gesture() -> void:
	g_mode = ""
	long_copy = false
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
		_pan_screen(pinch_mid, mid)
		pinch_mid = mid
		_set_zoom(pinch_z0 * d / pinch_d0, mid)
		return
	if not g_moved and pos.distance_to(g_start) > 12.0:
		g_moved = true
	match g_mode:
		"pan":
			if g_moved:
				_pan_screen(pos - rel, pos)
		"tap":
			if g_moved:
				g_mode = "pan"
				_pan_screen(pos - rel, pos)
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
		"land":
			var c2 := screen_to_cell(pos)
			while g_cur != c2:
				g_cur = _step_toward(g_cur, c2)
				_mark_land(g_cur)


func _pan_screen(prev: Vector2, now: Vector2) -> void:
	view.pan(prev, now)


func _set_zoom(z: float, screen_pos: Vector2) -> void:
	view.set_zoom(z, screen_pos)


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
	view.ghost = _build_row(pos)


## Basılan yerden parmağa kadar, baskın eksende yan yana bina dizisi (tek dokunuşta tek bina)
func _build_row(pos: Vector2) -> Array:
	var n := Data.size_of(tool)
	var a0 := center_anchor(g_start, n, n)
	var a1 := center_anchor(pos, n, n)
	var d := a1 - a0
	var cells := []
	# başlangıç uygun değilse sıra kurulmaz, hayalet parmağı izler (yer ayarlama)
	var row_ok := sim.can_place(tool, a0, false) == "" and not long_copy
	if not g_moved or not row_ok or (absi(d.x) < n and absi(d.y) < n):
		cells.append(a1 if g_moved else a0)
	elif absi(d.x) >= absi(d.y):
		for k in range(0, absi(d.x) / n + 1):
			cells.append(a0 + Vector2i(signi(d.x) * k * n, 0))
	else:
		for k in range(0, absi(d.y) / n + 1):
			cells.append(a0 + Vector2i(0, signi(d.y) * k * n))
	var out := []
	var budget := sim.coins
	var cost := sim.building_cost(tool)
	for a in cells:
		var r := _auto_rot(tool, a)
		var ok: bool = sim.can_place(tool, a, false) == "" and budget >= cost
		if ok:
			budget -= cost
		out.append([a, tool, r, ok, r])
	return out


## Matkap: yanında bant varsa ona döner (bant matkaba doğru akmıyorsa)
func _auto_rot(t: String, a: Vector2i) -> int:
	if t != "drill":
		return tool_rot
	var order := [tool_rot, (tool_rot + 1) % 4, (tool_rot + 3) % 4, (tool_rot + 2) % 4]
	for r in order:
		var q: Vector2i = a + Sim.DIRS[r]
		var qa = sim.anchor_at(q)
		if qa != null and sim.s[qa]["t"] == "belt" and sim.s[qa]["r"] != (r + 2) % 4:
			return r
	return tool_rot


func _commit_build() -> void:
	if view.ghost.is_empty():
		return
	var ops := []
	var last_err := ""
	for g in view.ghost:
		var a: Vector2i = g[0]
		var err := sim.place(tool, a, g[2])
		if err != "":
			last_err = err
			continue
		ops.append(["place", a])
		if copy_rec != "" and tool == copy_t and tool in Sim.MACHINES:
			sim.set_recipe(a, copy_rec)
		for c in sim.cells_of(a, tool):
			view.flash[c] = 0.35
	if ops.is_empty():
		if not long_copy:
			show_toast(last_err)
			sfx.play("error")
		return
	undo_stack.append(ops)
	_trim_undo()
	sfx.play("place")
	if ops.size() > 1:
		show_toast("%d %s kuruldu" % [ops.size(), Data.info(tool)["name"]], 1.2)
	elif tool in Sim.MACHINES and copy_rec == "" and not _seen_machine_tip:
		_seen_machine_tip = true
		show_toast("Tarif, ilk gelen malzemeye göre seçilir. Değiştirmek için binaya dokun.", 4.0)
	save_game()


# --------- kopyalama ---------

## Binanın türünü, yönünü ve tarifini alıp kurma moduna geçer
func copy_building(p: Vector2i) -> void:
	var a = sim.anchor_at(p)
	if a == null:
		return
	var b: Dictionary = sim.s[a]
	_select_tool(b["t"])
	tool_rot = b["r"]
	copy_t = b["t"]
	copy_rec = b["rec"]
	update_ctx()
	sfx.play("click")
	var extra := (" · " + Data.item_name(copy_rec)) if copy_rec != "" else ""
	show_toast("Kopya: %s%s" % [Data.info(b["t"])["name"], extra], 1.4)


func _check_long_press() -> void:
	if touches.size() != 1 or g_moved or not (g_mode in ["pan", "tap"]):
		return
	if Time.get_ticks_msec() / 1000.0 - g_t0 < LONG_PRESS:
		return
	if sim.anchor_at(g_cell) == null or sim.s[sim.anchor_at(g_cell)]["t"] == "belt":
		return
	copy_building(g_cell)
	# parmak kalkınca kurulsun: hayalet parmağın altında
	g_mode = "ghost"
	g_moved = true
	long_copy = true
	g_start = touches.values()[0]
	view.ghost = []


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


var _land_err := ""


func _mark_land(p: Vector2i) -> void:
	var e := sim.land_err(p)
	if e == "" or e.begins_with("Yetersiz"):
		view.del_preview[p] = true
	elif _land_err == "":
		_land_err = e
	refresh_ctx()


## Seçilen karelerde ağaç keser, kaya kırar, göl kurutur, tepe düzler (geri alınmaz)
func _commit_land() -> void:
	var n := 0
	var spent := 0
	var err := _land_err
	_land_err = ""
	for p in view.del_preview.keys():
		var c0 := sim.coins
		var e := sim.landscape(p)
		if e == "":
			n += 1
			spent += c0 - sim.coins
			view.flash[p] = 0.35
		elif err == "":
			err = e
	if n > 0:
		sfx.play("delete")
		show_toast("%d kare düzenlendi · %s Çark" % [n, _fmt(spent)], 1.6)
		save_game()
	elif err != "":
		sfx.play("error")
		show_toast(err, 1.8)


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
					# kademe: Çark yettiği kadar geri yüklenir (eksiye düşmez)
					var k: int = info.get("k", 1)
					var got := 1
					for j in range(2, k + 1):
						var cst := sim.tier_cost(info["t"], j)
						if sim.coins < cst:
							break
						sim.coins -= cst
						got = j
					sim.s[info["a"]]["k"] = got
					if got < k:
						show_toast("Çark yetmedi: kademe %d olarak geri geldi" % got, 2.5)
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
	sb.border_color = LINE
	sb.set_border_width_all(0)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	if false and shadow:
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
	th.set_stylebox("disabled", "Button", _sb(Color("24272a"), 14, 3, 6.0, false))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(k, "Button", INK)
	th.set_color("font_disabled_color", "Button", Color("6e6a64"))
	th.set_color("font_color", "Label", INK)
	th.set_stylebox("panel", "PanelContainer", _sb(CREAM, 18, 4, 12.0))
	th.set_stylebox("background", "ProgressBar", _sb(Color("3a3d41"), 6, 2, 0.0, false))
	th.set_stylebox("fill", "ProgressBar", _sb(PINK, 6, 2, 0.0, false))
	var sl := _sb(Color("3a3d41"), 8, 2, 0.0, false)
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


func _round_button(kind: String, cb: Callable, sz := 64.0, bg := PANEL, icol := TEXT) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st := _sb(bg, int(sz / 2.0), 0, 0.0)
	for k in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(k, st if k != "focus" else StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", _sb(bg.lightened(0.15), int(sz / 2.0), 0, 0.0))
	b.add_theme_stylebox_override("hover_pressed", _sb(bg.lightened(0.15), int(sz / 2.0), 0, 0.0))
	b.add_theme_stylebox_override("disabled", _sb(Color(bg, bg.a * 0.55), int(sz / 2.0), 0, 0.0))
	b.pressed.connect(cb)
	var g := Glyph.new(kind, icol)
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := sz * 0.24
	g.offset_left = m
	g.offset_top = m
	g.offset_right = -m
	g.offset_bottom = -m
	b.add_child(g)
	return b


func _chip(text: String, kind: String, cb: Callable, bg := PANEL2, fg := TEXT) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 54)
	for k in ["normal", "hover"]:
		b.add_theme_stylebox_override(k, _sb(bg, 27, 0, 8.0))
	b.add_theme_stylebox_override("pressed", _sb(bg.lightened(0.12), 27, 0, 8.0))
	b.add_theme_stylebox_override("disabled", _sb(Color("24272a"), 27, 0, 8.0))
	b.pressed.connect(cb)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -16
	b.add_child(h)
	if kind != "":
		var g := Glyph.new(kind, fg)
		g.custom_minimum_size = Vector2(28, 28)
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(g)
	if text != "":
		var l := _label(text, 20, fg)
		l.name = "L"
		h.add_child(l)
	var fit := func() -> void: b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, h.get_combined_minimum_size().x + 32)
	h.minimum_size_changed.connect(fit)
	b.ready.connect(fit)
	return b


func _bordered(bg: Color, border: Color, radius := 16, bw := 3) -> StyleBoxFlat:
	var st := _sb(bg, radius, 0, 4.0)
	if border.a > 0.0:
		st.border_color = border
		st.set_border_width_all(bw)
	return st


func _card_sb(on: bool, bg := PANEL2) -> StyleBoxFlat:
	var st := _sb(Color("40392b") if on else bg, 20, 0, 10.0)
	if on:
		st.border_color = BRASS
		st.set_border_width_all(3)
	return st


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

	# --- Üst sol: Çark kapsülü, altında sipariş şeridi; üst sağ: yuvarlak düğmeler ---
	var topv := VBoxContainer.new()
	topv.set_anchors_preset(Control.PRESET_TOP_WIDE)
	topv.offset_left = 12
	topv.offset_right = -12
	topv.offset_top = 34
	topv.offset_bottom = 34
	topv.add_theme_constant_override("separation", 8)
	topv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(topv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topv.add_child(top)
	var coin := PanelContainer.new()
	var cs := _sb(PANEL, 30, 0, 8.0)
	cs.content_margin_left = 14
	cs.content_margin_right = 18
	coin.add_theme_stylebox_override("panel", cs)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(coin)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 8)
	coin.add_child(ch)
	lv_badge = LevelBadge.new(46.0)
	lv_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(lv_badge)
	var cg := Glyph.new("coin")
	cg.custom_minimum_size = Vector2(30, 30)
	cg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(cg)
	coin_label = _label("0", 28, TEXT)
	ch.add_child(coin_label)
	rate_label = _label("", 18, OKG)
	rate_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(rate_label)
	boost_label = _label("", 18, BRASS)
	boost_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	boost_label.visible = false
	ch.add_child(boost_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	var qb := _round_button("gift", open_quests, 60)
	quest_dot = Panel.new()
	quest_dot.add_theme_stylebox_override("panel", _sb(BAD, 8, 0, 0.0, false))
	quest_dot.position = Vector2(42, 2)
	quest_dot.size = Vector2(16, 16)
	quest_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_dot.visible = false
	qb.add_child(quest_dot)
	top.add_child(qb)
	top.add_child(_round_button("list", open_stats, 60))
	top.add_child(_round_button("flask", open_tech, 60))
	top.add_child(_round_button("menu", open_menu, 60))

	var gl := HBoxContainer.new()
	gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topv.add_child(gl)
	var gb := Button.new()
	gb.custom_minimum_size = Vector2(0, 48)
	gb.add_theme_stylebox_override("normal", _sb(PANEL, 24, 0, 6.0))
	gb.add_theme_stylebox_override("hover", _sb(PANEL, 24, 0, 6.0))
	gb.add_theme_stylebox_override("pressed", _sb(PANEL, 24, 0, 6.0))
	gb.pressed.connect(toggle_hint)
	gl.add_child(gb)
	var gh := HBoxContainer.new()
	gh.set_anchors_preset(Control.PRESET_FULL_RECT)
	gh.offset_left = 16
	gh.offset_right = -16
	gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gh.add_theme_constant_override("separation", 10)
	gb.add_child(gh)
	goal_title = _label("Sipariş 1", 19, BRASS)
	goal_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gh.add_child(goal_title)
	goal_bar = ProgressBar.new()
	goal_bar.custom_minimum_size = Vector2(90, 8)
	goal_bar.show_percentage = false
	goal_bar.max_value = 1.0
	goal_bar.step = 0.0
	goal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gh.add_child(goal_bar)
	goal_box = HBoxContainer.new()
	goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_box.add_theme_constant_override("separation", 8)
	gh.add_child(goal_box)
	# düğme genişliği içeriğe göre
	gh.resized.connect(func(): gb.custom_minimum_size.x = gh.get_combined_minimum_size().x + 32)

	hint_panel = PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", _sb(PANEL, 20, 0, 14.0))
	hint_panel.visible = false
	topv.add_child(hint_panel)
	var hv := HBoxContainer.new()
	hv.add_theme_constant_override("separation", 10)
	hint_panel.add_child(hv)
	hint_label = _label("", 20, TEXT)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(hint_label)
	var ok := _button("Tamam", toggle_hint, 100, 50)
	ok.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hv.add_child(ok)

	# --- Alt: bilgi paneli / çekmece / kurma çubuğu / + düğmesi ---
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
	info_panel.add_theme_stylebox_override("panel", _sb(PANEL, 30, 0, 18.0))
	info_panel.visible = false
	bottom.add_child(info_panel)

	drawer = PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", _sb(PANEL, 30, 0, 14.0))
	drawer.visible = false
	bottom.add_child(drawer)

	# kurma modu: ipucu satırı + düğmeler
	build_bar = VBoxContainer.new()
	build_bar.add_theme_constant_override("separation", 12)
	build_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_bar.visible = false
	bottom.add_child(build_bar)
	recent_row = HBoxContainer.new()
	recent_row.alignment = BoxContainer.ALIGNMENT_CENTER
	recent_row.add_theme_constant_override("separation", 10)
	recent_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_bar.add_child(recent_row)
	var ctxp := PanelContainer.new()
	ctxp.add_theme_stylebox_override("panel", _sb(PANEL, 26, 0, 10.0))
	ctxp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ctxp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_bar.add_child(ctxp)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 10)
	ctxp.add_child(cr)
	ctx_label = _label("", 20, TEXT)
	ctx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cr.add_child(ctx_label)
	ctx_cost = HBoxContainer.new()
	cr.add_child(ctx_cost)
	var br := HBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	br.add_theme_constant_override("separation", 40)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_bar.add_child(br)
	undo_btn = _round_button("undo", undo, 80)
	undo_btn.disabled = true
	br.add_child(undo_btn)
	var done_btn := _round_button("check", _build_done, 108, OKG)
	br.add_child(done_btn)
	rot_btn = _round_button("rot", _rotate_tool, 80)
	br.add_child(rot_btn)

	# ana ekran: + ortada, kamera sağda
	fab_row = Control.new()
	fab_row.custom_minimum_size = Vector2(0, 124)
	fab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(fab_row)
	var fab := _round_button("plus", open_drawer, 120, BRASS, PANEL2)
	fab.set_anchors_preset(Control.PRESET_CENTER_TOP)
	fab.offset_left = -60
	fab.offset_right = 60
	fab_row.add_child(fab)
	var camb := _round_button("cam", _rotate_camera, 64)
	camb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	camb.offset_left = -70
	camb.offset_right = -6
	camb.offset_top = 40
	fab_row.add_child(camb)
	_build_drawer()

	toast = _label("", 23, YELLOW)
	toast.set_anchors_preset(Control.PRESET_CENTER)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.custom_minimum_size = Vector2(560, 0)
	toast.offset_left = -280
	toast.offset_right = 280
	toast.add_theme_stylebox_override("normal", _sb(PANEL, 16, 3, 14.0))
	toast.visible = false
	root.add_child(toast)
	update_ctx()


# --------- Çekmece ve modlar ---------

func _build_drawer() -> void:
	for c in drawer.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	drawer.add_child(v)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	v.add_child(top_row)
	var rsc := ScrollContainer.new()
	rsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	rsc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rsc.custom_minimum_size = Vector2(0, 58)
	top_row.add_child(rsc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	rsc.add_child(row)
	row.add_child(_chip("Sil", "del", _drawer_tool.bind("delete")))
	row.add_child(_chip("Şablon", "copy", _drawer_tool.bind("template")))
	row.add_child(_chip("Geliştir", "up", open_upgrades))
	var lc := _chip("Arazi", "shovel", _drawer_tool.bind("land"), PANEL2, TEXT if sim.prog.level >= Data.LAND_LV else MUTED)
	lc.name = "LandChip"
	row.add_child(lc)
	row.add_child(_chip("Süs", "leaf", open_decor))
	top_row.add_child(_round_button("x", close_drawer, 54, PANEL2))
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, 216)
	v.add_child(sc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	sc.add_child(h)
	for t in Data.SHOP_ORDER:
		var unlocked: bool = sim.unlocked.get(t, false) and (t != "relay" or sim.relay_lock() == "")
		var b := Button.new()
		b.custom_minimum_size = Vector2(134, 210)
		var on: bool = t == last_building and unlocked
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(k, _card_sb(on))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_drawer_pick.bind(t))
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_top = 8
		cv.offset_bottom = -10
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 4)
		b.add_child(cv)
		var ic := IconView.make_building(t, 100.0, 1)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not unlocked:
			ic.modulate = Color(1, 1, 1, 0.3)
		cv.add_child(ic)
		var nl := _label(Data.info(t)["name"], 22, TEXT if unlocked else MUTED)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nl)
		var ph := HBoxContainer.new()
		ph.alignment = BoxContainer.ALIGNMENT_CENTER
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ph)
		if unlocked:
			ph.add_child(_coin_row(sim.building_cost(t), 20, TEXT))
		else:
			var lg := Glyph.new("lock", MUTED)
			lg.custom_minimum_size = Vector2(26, 26)
			ph.add_child(lg)
			ph.add_child(_label(sim.relay_lock() if t == "relay" else "Kilitli", 18, MUTED))
		h.add_child(b)


## Kurma çubuğunda son kullanılan yapılar: tek dokunuşla geçiş
func _refresh_recent() -> void:
	if not recent_row:
		return
	for c in recent_row.get_children():
		c.queue_free()
	for t in recent:
		if not sim.unlocked.get(t, false):
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(76, 76)
		var on: bool = t == tool
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			var st := _sb(Color("40392b") if on else PANEL, 38, 0, 0.0)
			if on:
				st.border_color = BRASS
				st.set_border_width_all(3)
			b.add_theme_stylebox_override(k, st)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(func(): sfx.play("click"); _select_tool(t))
		var ic := IconView.make_building(t, 52.0, 1)
		ic.set_anchors_preset(Control.PRESET_CENTER)
		ic.offset_left = -26
		ic.offset_top = -26
		ic.offset_right = 26
		ic.offset_bottom = 26
		b.add_child(ic)
		recent_row.add_child(b)
	var more := _round_button("plus", open_drawer, 76)
	recent_row.add_child(more)


func open_drawer() -> void:
	sfx.play("click")
	close_info()
	_build_drawer()
	drawer.visible = true
	_refresh_modes()


func close_drawer() -> void:
	drawer.visible = false
	_refresh_modes()


func _drawer_pick(t: String) -> void:
	if not sim.unlocked.get(t, false):
		show_toast("Kilitli: teknoloji ağacından aç")
		return
	sfx.play("click")
	drawer.visible = false
	_select_tool(t)


func _drawer_tool(t: String) -> void:
	if t == "land" and sim.prog.level < Data.LAND_LV:
		sfx.play("error")
		show_toast("Arazi düzenleme %d. seviyede açılır" % Data.LAND_LV, 2.0)
		return
	sfx.play("click")
	drawer.visible = false
	_select_tool(t)
	if t == "template":
		open_templates()


func _build_done() -> void:
	sfx.play("click")
	_select_tool("pan")


## Hangi alt öğe görünür: + düğmesi (gezinme), kurma çubuğu ya da çekmece/bilgi paneli
func _refresh_modes() -> void:
	if not fab_row:
		return
	var busy := drawer.visible or info_panel.visible
	build_bar.visible = tool != "pan" and not busy
	fab_row.visible = tool == "pan" and not busy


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
	if t != copy_t:
		copy_t = ""
		copy_rec = ""
	if Data.is_buildable(t):
		recent.erase(t)
		recent.push_front(t)
		if recent.size() > 5:
			recent.pop_back()
		_refresh_recent()
	if Data.is_buildable(t) and t != "belt":
		last_building = t
	if t != "template":
		cur_template = {}
	if t != "pan":
		close_info()
		if drawer:
			drawer.visible = false
	update_ctx()
	_refresh_modes()


func _rotate_tool() -> void:
	sfx.play("click")
	if tool == "template" and not cur_template.is_empty():
		cur_template = Sim.rotate_template(cur_template)
		show_toast("Şablon döndürüldü", 1.0)
		return
	tool_rot = (tool_rot + 1) % 4
	update_ctx()


func _rotate_camera() -> void:
	sfx.play("click")
	view.rotate_cam()


func update_ctx() -> void:
	if not ctx_label:
		return
	match tool:
		"pan":
			ctx_label.text = ""
		"delete":
			ctx_label.text = "Sil: dokun ya da sürükle"
		"land":
			ctx_label.text = "Arazi · ağaç, kaya, göl, tepe · geri alınmaz"
		"template":
			if cur_template.is_empty():
				ctx_label.text = "Şablon: bölgeyi çerçevele"
			else:
				ctx_label.text = "%s: sürükle, bırak" % cur_template["name"]
		"belt":
			ctx_label.text = "Bant · sürükleyerek çiz"
		_:
			if copy_t == tool and copy_rec != "":
				ctx_label.text = "%s kopyası · %s" % [Data.info(tool)["name"], Data.item_name(copy_rec)]
			else:
				ctx_label.text = "%s · dokun ya da sürükleyip sıra kur" % Data.info(tool)["name"]
	rot_btn.visible = Data.is_buildable(tool) or (tool == "template" and not cur_template.is_empty())
	refresh_ctx()


func refresh_ctx() -> void:
	for c in ctx_cost.get_children():
		c.queue_free()
	var cost := -1
	if Data.is_buildable(tool):
		cost = sim.building_cost(tool)
	elif tool == "template" and not cur_template.is_empty():
		cost = cur_template["cost"]
	elif tool == "land" and view and not view.del_preview.is_empty():
		cost = 0
		for p in view.del_preview:
			cost += sim.land_cost(sim.land_kind(p))
	if cost >= 0:
		ctx_cost.add_child(_coin_row(cost, 20, GREEN if sim.coins >= cost else Color("e08a78")))


func refresh_tools() -> void:
	if not sim.unlocked.get(last_building, false):
		last_building = "drill"
	if Data.is_buildable(tool) and not sim.unlocked.get(tool, false):
		tool = "pan"
	_select_tool(tool)


func refresh_top() -> void:
	coin_label.text = _fmt(sim.coins)
	var income := 0.0
	for k in sim.rates:
		income += sim.rates[k] * Data.item_value(k)
	rate_label.text = "+%s/dk" % _fmt(roundi(income * 60.0 * sim.prog.cm)) if income > 0.0 else "Çark"
	var pg := sim.prog
	lv_badge.set_value(pg.level, pg.xp_frac())
	quest_dot.visible = pg.pending()
	var bl := maxf(pg.boost_left("prod"), pg.boost_left("coin"))
	boost_label.visible = bl > 0.0
	if bl > 0.0:
		boost_label.text = "x2 %d:%02d" % [int(bl) / 60, int(bl) % 60]


func _fmt(n: int) -> String:
	if n >= 1000000:
		return ("%.1f" % (n / 1000000.0)).replace(".0", "").replace(".", ",") + " Mn"
	if n >= 100000:
		return "%dB" % (n / 1000)
	var s := str(n)
	if n >= 1000:
		s = s.substr(0, s.length() - 3) + "." + s.substr(s.length() - 3)
	return s


func refresh_goal(force := false) -> void:
	var g := Data.goal(sim.goal_index)
	goal_title.text = "Sipariş %d" % (sim.goal_index + 1)
	var need: Dictionary = g["need"]
	if force or goal_box.get_meta("gi", -1) != sim.goal_index:
		for c in goal_box.get_children():
			c.queue_free()
		goal_box.set_meta("gi", sim.goal_index)
		for k in need:
			var h := HBoxContainer.new()
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 2)
			h.add_child(IconView.make_item(k, 28.0))
			var l := _label("", 18, MUTED)
			l.name = "L"
			h.add_child(l)
			h.set_meta("item", k)
			goal_box.add_child(h)
		hint_label.text = g["text"]
	for h in goal_box.get_children():
		if h.is_queued_for_deletion() or not h.has_meta("item"):
			continue
		var k: String = h.get_meta("item")
		var l: Label = h.get_node("L")
		l.text = "%d/%d" % [sim.goal_progress.get(k, 0), need[k]]
	goal_bar.value = sim.goal_fraction()


func _on_level_up(lv: int, r: Dictionary) -> void:
	if root == null:
		return
	sfx.play("fanfare")
	root.add_child(Confetti.new())
	root.add_child(Burst.new(lv_badge.get_global_rect().get_center()))
	var t := "SEVİYE %d!\n%s" % [lv, Progress.reward_text(r)]
	var u := Progress.lv_unlock(lv)
	if u != "":
		t += "\n" + u
	show_toast(t, 4.0)
	refresh_top()


func _on_achieved(a: Dictionary) -> void:
	if root == null:
		return
	sfx.play("coin")
	var t := "Başarım: %s" % a["name"]
	if a["xp"] > 0:
		t += " (+%d TP)" % a["xp"]
	if a["title"] != "":
		t += "\nUnvan: %s" % a["title"]
	show_toast(t, 3.5)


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

func open_info(p: Vector2i, recipes := false) -> void:
	var a = sim.anchor_at(p)
	if a == null:
		return
	info_pos = a
	info_recipes = recipes
	if drawer:
		drawer.visible = false
	for c in info_panel.get_children():
		c.queue_free()
	var b: Dictionary = sim.s[a]
	var t: String = b["t"]
	var nm: String = Data.info(t)["name"]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	info_panel.add_child(v)
	# başlık
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	if recipes:
		head.add_child(_round_button("back", open_info.bind(a, false), 54, PANEL2))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tv)
	tv.add_child(_label("Tarif seç" if recipes else nm, 32, TEXT))
	var sub := ""
	if recipes:
		sub = nm + " · bir tarif seç"
	elif Sim.tierable(t):
		sub = "Kademe %d · tüm %s: %d" % [sim.tier_of(a), nm, sim.count_of(t)]
	if sub != "":
		tv.add_child(_label(sub, 19, MUTED))
	if not recipes:
		if t != "belt":
			head.add_child(_round_button("copy", _info_copy.bind(a), 54, BRASS, PANEL2))
		head.add_child(_round_button("rot", _info_rotate.bind(a), 54, PANEL2))
	head.add_child(_round_button("x", close_info, 54, PANEL2))
	if recipes:
		var recs := sim.recipes_for(t)
		if recs.is_empty():
			v.add_child(_label("Bu bina için açık tarif yok: teknoloji ağacına bak.", 19, MUTED))
		for r in recs:
			v.add_child(_recipe_card(a, r, b["rec"] == r))
		info_panel.visible = true
		_refresh_modes()
		return
	# durum kartı
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(PANEL2, 22, 0, 14.0))
	v.add_child(card)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 12)
	card.add_child(ch)
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 6)
	ch.add_child(cv)
	info_inputs = HBoxContainer.new()
	info_inputs.add_theme_constant_override("separation", 4)
	cv.add_child(info_inputs)
	info_status = _label("", 19, MUTED)
	info_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(info_status)
	if t in Sim.MACHINES:
		var cb := _chip("Değiştir" if b["rec"] != "" else "Tarif seç", "", open_info.bind(a, true), PANEL)
		cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ch.add_child(cb)
	# kademeler
	if Sim.tierable(t):
		var th := HBoxContainer.new()
		v.add_child(th)
		var tl := _label("Kademe", 24, TEXT)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		th.add_child(tl)
		th.add_child(_label("tek tek ya da toplu", 18, MUTED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var cur := sim.tier_of(a)
		for k in range(1, Sim.TIER_MAX + 1):
			row.add_child(_tier_card(a, t, k, cur))
	# alt satır
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 10)
	v.add_child(br)
	if Sim.tierable(t):
		var to := mini(sim.min_tier(t) + 1, Sim.TIER_MAX)
		var plan := sim.bulk_plan(t, to)
		var bb := _chip("Hepsi: Kademe %d" % to, "up", _bulk_one.bind(t, to, a))
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.disabled = plan["n"] == 0 or sim.tier_lock(to) != ""
		br.add_child(bb)
	else:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		br.add_child(sp)
	br.add_child(_chip("Kaldır", "del", _info_delete.bind(a), BAD))
	info_panel.visible = true
	_refresh_modes()
	refresh_info_status()


func _tier_card(a: Vector2i, t: String, k: int, cur: int) -> Control:
	var st := "done" if k < cur else ("cur" if k == cur else ("next" if k == cur + 1 else "far"))
	var lock := sim.tier_lock(k) if k > cur else ""
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _card_sb(st == "cur"))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	pc.add_child(cv)
	var ic := IconView.make_building(t, 76.0, 1, k)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if lock != "":
		ic.modulate = Color(1, 1, 1, 0.35)
	cv.add_child(ic)
	var l1 := _label("Kademe %d" % k, 17, TEXT if lock == "" else MUTED)
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l1)
	var l2 := _label("%%%d hız" % roundi(Sim.TIER_SPEED[k - 1] * 100), 16, OKG if lock == "" else MUTED)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l2)
	match st:
		"done":
			var g := Glyph.new("check", MUTED)
			g.custom_minimum_size = Vector2(30, 34)
			g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			cv.add_child(g)
		"cur":
			var l3 := _label("Şu an", 17, BRASS)
			l3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l3.custom_minimum_size = Vector2(0, 34)
			cv.add_child(l3)
		_:
			if lock != "":
				var l4 := _label(lock, 14, MUTED)
				l4.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l4.custom_minimum_size = Vector2(0, 34)
				cv.add_child(l4)
			elif st == "next":
				var cost := sim.tier_cost(t, k)
				var b := Button.new()
				b.custom_minimum_size = Vector2(0, 36)
				for s2 in ["normal", "hover"]:
					b.add_theme_stylebox_override(s2, _sb(BRASS if sim.coins >= cost else Color("5a4e30"), 18, 0, 2.0))
				b.add_theme_stylebox_override("pressed", _sb(BRASS.lightened(0.15), 18, 0, 2.0))
				b.pressed.connect(_tier_up.bind(a))
				var hh := _coin_row(cost, 16, PANEL2)
				hh.alignment = BoxContainer.ALIGNMENT_CENTER
				hh.set_anchors_preset(Control.PRESET_FULL_RECT)
				b.add_child(hh)
				b.name = "TierUp"
				cv.add_child(b)
			else:
				var l5 := _label("", 14, MUTED)
				l5.custom_minimum_size = Vector2(0, 34)
				cv.add_child(l5)
	return pc


func _tier_up(a: Vector2i) -> void:
	var why := sim.can_tier_up(a)
	if why != "":
		show_toast(why)
		sfx.play("error")
		return
	sim.tier_up(a)
	sfx.play("fanfare")
	show_toast("Kademe %d!" % sim.tier_of(a), 1.2)
	open_info(a)
	save_game()


func _bulk_one(t: String, to: int, a: Vector2i) -> void:
	var n := sim.bulk_tier_up(t, to)
	if n == 0:
		show_toast("Çark yetmiyor" if sim.tier_lock(to) == "" else sim.tier_lock(to))
		sfx.play("error")
	else:
		sfx.play("fanfare")
		show_toast("%d %s yükseltildi" % [n, Data.info(t)["name"]], 1.6)
		save_game()
	open_info(a)


func _recipe_card(a: Vector2i, r: String, active: bool) -> Button:
	var rec: Dictionary = Data.RECIPES[r]
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 104)
	for k in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(k, _card_sb(active))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_info_recipe.bind(a, r))
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -16
	h.add_theme_constant_override("separation", 12)
	b.add_child(h)
	h.add_child(IconView.make_item(r, 72.0))
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(cv)
	var nm := Data.item_name(r) + ("  x%d" % rec["n"] if rec["n"] > 1 else "")
	cv.add_child(_label(nm, 24, TEXT))
	var ins := HBoxContainer.new()
	ins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins.add_theme_constant_override("separation", 4)
	cv.add_child(ins)
	ins.add_child(_label("Girdi", 17, MUTED))
	for k in rec["in"]:
		ins.add_child(IconView.make_item(k, 30.0))
		ins.add_child(_label("x%d" % rec["in"][k], 18, TEXT))
	ins.add_child(_label("  %s sn" % str(rec["t"]), 17, MUTED))
	if active:
		h.add_child(_label("Seçili", 19, BRASS))
	return b


func _info_copy(a: Vector2i) -> void:
	close_info()
	copy_building(a)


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
	open_info(a, false)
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
	if info_recipes or info_status == null or not is_instance_valid(info_status):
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
				txt = "%s kazıyor: %.1f adet/dk" % [Data.item_name(sim.resources[info_pos]), 60.0 / sim.drill_period() * sim.tier_mult(b)]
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
				txt = "Tarif seçilmedi. İlk gelen malzemeye göre kendisi seçer."
			else:
				var rec: Dictionary = Data.RECIPES[b["rec"]]
				var per_min: float = 60.0 / rec["t"] * sim.machine_mult() * sim.tier_mult(b) * rec["n"]
				txt = "Üretiyor: %s (en fazla %.0f/dk). Bekleyen: %d" % [Data.item_name(b["rec"]), per_min, b["out"].size()]
				for k in rec["in"]:
					info_inputs.add_child(IconView.make_item(k, 30.0))
					var ok: bool = b["in"].get(k, 0) >= rec["in"][k]
					info_inputs.add_child(_label("%d/%d " % [b["in"].get(k, 0), rec["in"][k]], 18,
						OKG if ok else BADT))
	info_status.text = txt


func close_info() -> void:
	if info_panel:
		info_panel.visible = false
	info_pos = Vector2i(-999, -999)
	_refresh_modes()


# --------- Tam ekran pencereler ---------

func _open_overlay(title: String, icon: Control = null) -> VBoxContainer:
	close_overlay()
	overlay = ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.45)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pc.offset_left = 14
	pc.offset_right = -14
	pc.offset_top = 46
	pc.offset_bottom = -36
	pc.add_theme_stylebox_override("panel", _sb(PANEL, 30, 0, 0.0))
	overlay.add_child(pc)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	pc.add_child(outer)
	var hb := PanelContainer.new()
	var hs := _sb(Color(0, 0, 0, 0), 18, 0, 14.0, false)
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
	var t := _label(title, 34, TEXT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	head.add_child(_round_button("x", close_overlay, 56, PANEL2))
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


# --- Görevler: günlük, haftalık, sezon, takvim, başarımlar ---

func open_quests(tab := "") -> void:
	sfx.play("click")
	if tab != "":
		q_tab = tab
	var pg := sim.prog
	pg.roll()
	var v := _open_overlay("Görevler", Glyph.new("gift"))
	# seviye kartı
	var lc := PanelContainer.new()
	lc.add_theme_stylebox_override("panel", _sb(PANEL2, 20, 0, 14.0, false))
	v.add_child(lc)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 14)
	lc.add_child(lh)
	var bd := LevelBadge.new(84.0)
	bd.set_value(pg.level, pg.xp_frac())
	lh.add_child(bd)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lh.add_child(lv)
	lv.add_child(_label("Seviye %d" % pg.level + ("  ·  " + pg.title if pg.title != "" else ""), 26, TEXT))
	var xb := ProgressBar.new()
	xb.custom_minimum_size = Vector2(0, 10)
	xb.show_percentage = false
	xb.max_value = 1.0
	xb.step = 0.0
	xb.value = pg.xp_frac()
	lv.add_child(xb)
	lv.add_child(_label("%d / %d TP" % [int(pg.xp), Progress.need_xp(pg.level)] if pg.level < Progress.MAX_LV else "En yüksek seviye", 18, MUTED))
	# hızlandırıcılar
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 10)
	v.add_child(br)
	for spec in [["prod", "Üretim x2"], ["coin", "Çark x2"]]:
		var k: String = spec[0]
		var left := pg.boost_left(k)
		var txt: String = spec[1] + ("  %d:%02d" % [int(left) / 60, int(left) % 60] if left > 0.0 else "") + "  (%d)" % pg.boosts[k]
		var b := _chip(txt, "bolt", _use_boost.bind(k), PANEL2, BRASS if left > 0.0 else TEXT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = pg.boosts[k] <= 0
		br.add_child(b)
	# sekmeler
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 6)
	v.add_child(tr)
	for spec in [["gun", "Günlük"], ["hafta", "Haftalık"], ["sezon", "Sezon"], ["takvim", "Takvim"], ["basarim", "Başarım"]]:
		var on: bool = q_tab == spec[0]
		var b := _chip(spec[1], "", _quest_tab.bind(spec[0]), Color("40392b") if on else PANEL2, BRASS if on else TEXT)
		b.custom_minimum_size.y = 50
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _tab_pending(spec[0]):
			var dot := Panel.new()
			dot.add_theme_stylebox_override("panel", _sb(BAD, 6, 0, 0.0, false))
			dot.size = Vector2(12, 12)
			dot.position = Vector2(4, 4)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(dot)
		tr.add_child(b)
	q_body = VBoxContainer.new()
	q_body.add_theme_constant_override("separation", 10)
	v.add_child(q_body)
	match q_tab:
		"gun":
			_quest_list(pg.daily, Progress.UNLOCK_DAILY, true)
		"hafta":
			_quest_list(pg.weekly, Progress.UNLOCK_DAILY, false)
		"sezon":
			_season_tab()
		"takvim":
			_cal_tab()
		_:
			_ach_tab()


func _tab_pending(tab: String) -> bool:
	var pg := sim.prog
	match tab:
		"gun", "hafta":
			for q in (pg.daily if tab == "gun" else pg.weekly):
				if not q["claimed"] and q["got"] >= q["need"]:
					return true
		"sezon":
			for t in range(1, pg.season_tier() + 1):
				if not pg.s_claimed.has(t):
					return true
		"takvim":
			return pg.cal_ready()
	return false


func _quest_tab(t: String) -> void:
	open_quests(t)


## Ödül alınınca: basılan yerden halka ve kıvılcım
func _celebrate() -> void:
	var at := get_viewport().get_mouse_position()
	var b := get_viewport().gui_get_focus_owner()
	if b is Control:
		at = (b as Control).get_global_rect().get_center()
	root.add_child(Burst.new(at))


func _use_boost(k: String) -> void:
	if sim.prog.use_boost(k):
		sfx.play("coin")
		show_toast(("Üretim" if k == "prod" else "Çark") + " x2: 15 dakika", 2.0)
	refresh_top()
	open_quests()


func _note(text: String, size := 18, col := MUTED) -> Label:
	var l := _label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	return l


func _locked_note(lv: int) -> void:
	var l := _label("Seviye %d'te açılır. Şu an seviye %d." % [lv, sim.prog.level], 21, MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q_body.add_child(l)


func _reward_card(title: String, sub: String, frac: float, state: String, cb: Callable, extra: Control = null) -> void:
	# state: ready, done, wait, lock
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _card_sb(state == "ready"))
	q_body.add_child(pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	pc.add_child(h)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 4)
	h.add_child(tv)
	var tl := _label(title, 21, TEXT if state != "lock" else MUTED)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(tl)
	if frac >= 0.0:
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 8)
		pb.show_percentage = false
		pb.max_value = 1.0
		pb.step = 0.0
		pb.value = frac
		tv.add_child(pb)
	var sl := _label(sub, 17, MUTED)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(sl)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 6)
	h.add_child(bv)
	match state:
		"ready":
			var b := _chip("Al", "check", cb, BRASS, Color("1c1e21"))
			b.name = "Claim"
			bv.add_child(b)
		"done":
			var g := Glyph.new("check", OKG)
			g.custom_minimum_size = Vector2(40, 40)
			bv.add_child(g)
		"lock":
			var g2 := Glyph.new("lock", MUTED)
			g2.custom_minimum_size = Vector2(36, 36)
			bv.add_child(g2)
	if extra:
		bv.add_child(extra)


func _quest_list(list: Array, need_lv: int, daily: bool) -> void:
	var pg := sim.prog
	if pg.level < need_lv:
		_locked_note(need_lv)
		return
	var hrs := ceili(pg.secs_to_midnight() / 3600.0)
	var days := 7 - posmod(pg.day() + 3, 7)
	q_body.add_child(_note(("Yenilenmeye %d saat" % hrs) if daily else ("Haftanın bitmesine %d gün" % days), 18, MUTED))
	for i in list.size():
		var q: Dictionary = list[i]
		var st := "done" if q["claimed"] else ("ready" if q["got"] >= q["need"] else "wait")
		var extra: Control = null
		if daily and st == "wait" and pg.can_reroll():
			extra = _chip("Değiştir", "rot", _reroll.bind(i), PANEL, MUTED)
			extra.name = "Reroll"
		_reward_card(Progress.quest_text(q), "%s / %s   ·   %s" % [_fmt(q["got"]), _fmt(q["need"]), Progress.reward_text(q["r"])],
			float(q["got"]) / maxf(1.0, q["need"]), st, _claim_quest.bind(q), extra)


func _claim_quest(q: Dictionary) -> void:
	if sim.prog.claim_quest(q):
		sfx.play("fanfare")
		_celebrate()
		show_toast("Görev ödülü: " + Progress.reward_text(q["r"]), 2.5)
		save_game()
	open_quests()


func _reroll(i: int) -> void:
	if sim.prog.reroll(i):
		sfx.play("click")
	open_quests()


func _season_tab() -> void:
	var pg := sim.prog
	if pg.level < Progress.UNLOCK_SEASON:
		_locked_note(Progress.UNLOCK_SEASON)
		return
	var t := pg.season_tier()
	q_body.add_child(_note("%s sezonu  ·  %d gün kaldı" % [pg.season_name(), pg.season_days_left()], 22, BRASS))
	var into := pg.sp - t * pg.sp_per_tier()
	q_body.add_child(_note("Kademe %d / %d   ·   sonraki: %d / %d puan" % [t, Progress.SEASON_TIERS, into, pg.sp_per_tier()] if t < Progress.SEASON_TIERS else "Sezon tamamlandı", 18, MUTED))
	q_body.add_child(_note("Puan: günlük görev 10, haftalık 40, sipariş 15, takvimin 7. günü 30.", 16, MUTED))
	for k in range(1, Progress.SEASON_TIERS + 1):
		var st := "done" if pg.s_claimed.has(k) else ("ready" if k <= t else "lock")
		_reward_card("Kademe %d" % k, Progress.reward_text(Progress.season_reward(k)), -1.0, st, _claim_season.bind(k))


func _claim_season(k: int) -> void:
	if sim.prog.claim_season(k):
		sfx.play("fanfare")
		_celebrate()
		show_toast("Sezon ödülü: " + Progress.reward_text(Progress.season_reward(k)), 2.5)
		save_game()
	open_quests()


func _cal_tab() -> void:
	var pg := sim.prog
	q_body.add_child(_note("Her gün gir, ödülünü al. Bir gün kaçırırsan seri sıfırlanmaz, bir gün geri gider.", 18, MUTED))
	if not pg.clock_ok():
		q_body.add_child(_note("Cihaz saati geri alınmış görünüyor. Saat düzelince ödüller gelir.", 18, BADT))
	var step := pg.cal_step
	if pg.cal_ready() and pg.cal_last >= 0 and pg.day() - pg.cal_last > 1:
		step = maxi(0, step - 1)
	for i in 7:
		var st := "wait"
		if i < step:
			st = "done"
		elif i == step:
			st = "ready" if pg.cal_ready() else "wait"
		var sub := Progress.reward_text(Progress.cal_reward(i, pg.level))
		if i == step and not pg.cal_ready():
			sub += "   ·   yarın"
		_reward_card("%d. gün" % (i + 1) + ("  (büyük ödül)" if i == 6 else ""), sub, -1.0, st, _claim_cal)


func _claim_cal() -> void:
	var r := sim.prog.claim_cal()
	if not r.is_empty():
		sfx.play("fanfare")
		_celebrate()
		show_toast("Günlük ödül: " + Progress.reward_text(r), 2.5)
		save_game()
	open_quests()


func _ach_tab() -> void:
	var pg := sim.prog
	q_body.add_child(_note("%d / %d başarım" % [pg.ach.size(), Progress.ACH.size()], 20, BRASS))
	for a in Progress.ACH:
		var have := pg.ach.has(a[0])
		var val := mini(pg.ach_value(a[2]), a[3])
		var sub := "%s / %s" % [_fmt(val), _fmt(a[3])]
		if a[4] > 0:
			sub += "   ·   %d TP" % a[4]
		if a[5] != "":
			sub += "   ·   unvan: %s" % a[5]
		_reward_card(a[1], sub, -1.0 if have else float(val) / a[3], "done" if have else "wait", Callable())


# --- Süs dükkânı: süs yapıları ve kaplamalar ---

func open_decor() -> void:
	sfx.play("click")
	close_drawer()
	var v := _open_overlay("Süs Dükkânı", Glyph.new("leaf"))
	v.add_child(_note("Süsler akışa katılmaz, yalnızca güzel görünür. Kaldırınca bedeli geri gelir.", 18, MUTED))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for t in Data.DECO_ORDER:
		var d: Dictionary = Data.DECOS[t]
		var open: bool = sim.prog.level >= d["lv"]
		var b := Button.new()
		b.name = "Deco_" + t
		b.custom_minimum_size = Vector2(0, 200)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(k, _card_sb(false))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_decor_pick.bind(t))
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_top = 8
		cv.offset_bottom = -8
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 4)
		b.add_child(cv)
		var ic := IconView.make_building(t, 96.0, 1)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not open:
			ic.modulate = Color(1, 1, 1, 0.3)
		cv.add_child(ic)
		var nl := _label(d["name"], 19, TEXT if open else MUTED)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nl)
		var ph := HBoxContainer.new()
		ph.alignment = BoxContainer.ALIGNMENT_CENTER
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ph)
		if open:
			ph.add_child(_coin_row(d["cost"], 18, TEXT))
		else:
			var lg := Glyph.new("lock", MUTED)
			lg.custom_minimum_size = Vector2(22, 22)
			ph.add_child(lg)
			ph.add_child(_label("Seviye %d" % d["lv"], 17, MUTED))
		grid.add_child(b)
	v.add_child(_label("Kaplamalar", 26, TEXT))
	v.add_child(_note("Bir kez al, istediğin zaman binalara ya da bantlara giydir.", 18, MUTED))
	for id in Data.SKIN_ORDER:
		var sk: Dictionary = Data.SKINS[id]
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _card_sb(sim.skin_b == id or sim.skin_belt == id))
		v.add_child(pc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		pc.add_child(h)
		var sw := Panel.new()
		var ss := _sb(Color(sk["tint"]), 12, 0, 0.0, false)
		ss.border_color = LINE
		ss.set_border_width_all(2)
		sw.add_theme_stylebox_override("panel", ss)
		sw.custom_minimum_size = Vector2(52, 52)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sw)
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(nv)
		nv.add_child(_label(sk["name"], 22, TEXT))
		var where := []
		if sim.skin_b == id:
			where.append("binalarda")
		if sim.skin_belt == id:
			where.append("bantlarda")
		if not where.is_empty():
			nv.add_child(_label("Şu an " + " ve ".join(where), 16, BRASS))
		if sim.skins.has(id):
			var bb := _chip("Bina", "", _skin_set.bind("b", id), BRASS if sim.skin_b == id else PANEL, Color("1c1e21") if sim.skin_b == id else TEXT)
			bb.name = "SkinB_" + id
			h.add_child(bb)
			var bt := _chip("Bant", "", _skin_set.bind("belt", id), BRASS if sim.skin_belt == id else PANEL, Color("1c1e21") if sim.skin_belt == id else TEXT)
			bt.name = "SkinT_" + id
			h.add_child(bt)
		else:
			var err := sim.skin_err(id)
			var buy := _chip(_fmt(sk["cost"]) + " Çark" if err == "" or err == "Çark yetmiyor" else err, "coin" if err == "" else "lock", _skin_buy.bind(id), BRASS if err == "" else PANEL, Color("1c1e21") if err == "" else MUTED)
			buy.name = "SkinBuy_" + id
			buy.disabled = err != ""
			h.add_child(buy)


func _decor_pick(t: String) -> void:
	if sim.prog.level < Data.DECOS[t]["lv"]:
		sfx.play("error")
		show_toast("%s %d. seviyede açılır" % [Data.DECOS[t]["name"], Data.DECOS[t]["lv"]], 1.8)
		return
	close_overlay()
	_select_tool(t)
	sfx.play("click")


func _skin_buy(id: String) -> void:
	if sim.buy_skin(id):
		sfx.play("fanfare")
		root.add_child(Confetti.new())
		sim.set_skin("b", id)
		show_toast("%s kaplama alındı, binalara giydirildi" % Data.SKINS[id]["name"], 2.2)
		save_game()
	open_decor()


func _skin_set(slot: String, id: String) -> void:
	sim.set_skin(slot, id)
	sfx.play("click")
	save_game()
	open_decor()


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
		b.add_theme_stylebox_override("normal", _sb(Color("2c2f33") if unlocked else Color("24272a"), 16, 3, 8.0))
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
		cv.add_child(_label(Data.info(t)["name"].to_upper(), 22))
		var ic := IconView.make_building(t, 110.0, 1)
		ic.animate = true
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if not unlocked:
			ic.modulate = Color(1, 1, 1, 0.35)
		cv.add_child(ic)
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _sb(YELLOW if unlocked else Color("3a3d41"), 12, 3, 4.0, false))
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


# --- Toplu geliştirme ---

func open_upgrades() -> void:
	sfx.play("click")
	if drawer:
		drawer.visible = false
	_refresh_modes()
	var v := _open_overlay("Geliştir")
	v.add_child(_label("Bina türlerini toplu yükselt", 19, MUTED))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	v.add_child(list)
	var types := []
	for t in Data.SHOP_ORDER:
		if Sim.tierable(t) and sim.count_of(t) > 0:
			types.append(t)
	if types.is_empty():
		v.add_child(_label("Henüz geliştirilecek bina yok. Önce Matkap ya da Fırın kur.", 20, MUTED))
		return
	for t in types:
		if not up_sel.has(t):
			up_sel[t] = true
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 8)
	var total_btn := _chip("Seçilileri yükselt", "up", _upgrade_selected, BRASS, PANEL2)
	total_btn.custom_minimum_size = Vector2(0, 76)
	var draw_list := func() -> void:
		for c in list.get_children():
			c.queue_free()
		var total := 0
		for t in types:
			var cur := sim.min_tier(t)
			var to := mini(cur + up_step, Sim.TIER_MAX)
			while to > cur and sim.tier_lock(to) != "":
				to -= 1
			var plan := sim.bulk_plan(t, to)
			if up_sel[t]:
				total += plan["cost"]
			var row := Button.new()
			row.custom_minimum_size = Vector2(0, 104)
			for k in ["normal", "hover", "pressed", "hover_pressed"]:
				row.add_theme_stylebox_override(k, _sb(PANEL2, 22, 0, 10.0))
			row.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			row.pressed.connect(func(): up_sel[t] = not up_sel[t]; sfx.play("click"); up_redraw.call())
			var h := HBoxContainer.new()
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.set_anchors_preset(Control.PRESET_FULL_RECT)
			h.offset_left = 16
			h.offset_right = -18
			h.add_theme_constant_override("separation", 14)
			row.add_child(h)
			var box := PanelContainer.new()
			var bs := _sb(BRASS if up_sel[t] else Color(0, 0, 0, 0), 10, 0, 0.0)
			bs.border_color = BRASS if up_sel[t] else MUTED
			bs.set_border_width_all(3)
			box.add_theme_stylebox_override("panel", bs)
			box.custom_minimum_size = Vector2(44, 44)
			box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if up_sel[t]:
				box.add_child(Glyph.new("check", PANEL2))
			h.add_child(box)
			h.add_child(IconView.make_building(t, 80.0, 1))
			var cv := VBoxContainer.new()
			cv.alignment = BoxContainer.ALIGNMENT_CENTER
			cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(cv)
			cv.add_child(_label(Data.info(t)["name"], 25, TEXT))
			var sub := "%d adet · Kademe %d" % [sim.count_of(t), cur]
			if to > cur:
				sub += " › %d" % to
			elif cur >= Sim.TIER_MAX:
				sub += " (en yüksek)"
			else:
				sub += " · " + sim.tier_lock(cur + 1)
			cv.add_child(_label(sub, 18, MUTED))
			if plan["cost"] > 0:
				var cr := _coin_row(plan["cost"], 22, TEXT if sim.coins >= plan["cost"] else BADT)
				cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.add_child(cr)
			list.add_child(row)
		for i in steps.get_child_count():
			var sb2: Button = steps.get_child(i)
			var on: bool = [1, 5, 99, -1][i] == up_step
			sb2.add_theme_stylebox_override("normal", _sb(TEXT if on else PANEL2, 27, 0, 8.0))
			var sl: Label = sb2.get_child(0).get_node("L")
			sl.add_theme_color_override("font_color", PANEL2 if on else TEXT)
		var tl: Label = total_btn.get_child(0).get_node("L")
		tl.text = "Seçilileri yükselt   %s Çark" % _fmt(total)
		tl.add_theme_font_size_override("font_size", 26)
		total_btn.disabled = total == 0
	for spec in [["+1", 1], ["+5", 5], ["En çok", 99]]:
		var b := _chip(spec[0], "", func(): up_step = spec[1]; sfx.play("click"); up_redraw.call())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(b)
	var afford := _chip("Çark yettiği kadar", "", _upgrade_afford)
	afford.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steps.add_child(afford)
	v.add_child(steps)
	v.add_child(total_btn)
	up_redraw = draw_list
	draw_list.call()


## Seçili türleri up_step kadar yükseltir (en ucuz türden başlayarak, Çark yettiğince)
func _upgrade_selected() -> void:
	var n := 0
	for t in up_sel:
		if not up_sel[t] or sim.count_of(t) == 0:
			continue
		var to := mini(sim.min_tier(t) + up_step, Sim.TIER_MAX)
		while to > 1 and sim.tier_lock(to) != "":
			to -= 1
		n += sim.bulk_tier_up(t, to)
	_after_bulk(n)


## Çark bitene kadar en ucuz yükseltmeyi tekrar tekrar yapar (seçili türlerde)
func _upgrade_afford() -> void:
	var n := 0
	while true:
		var best := Vector2i(-999, -999)
		var best_cost := 1 << 40
		for a in sim.s:
			var t: String = sim.s[a]["t"]
			if not up_sel.get(t, false) or not Sim.tierable(t):
				continue
			var to := sim.tier_of(a) + 1
			if sim.tier_lock(to) != "":
				continue
			var c := sim.tier_cost(t, to)
			if c < best_cost:
				best_cost = c
				best = a
		if best.x == -999 or sim.coins < best_cost:
			break
		sim.tier_up(best)
		n += 1
	_after_bulk(n)


func _after_bulk(n: int) -> void:
	if n == 0:
		show_toast("Çark yetmiyor ya da yükseltilecek bina yok")
		sfx.play("error")
	else:
		sfx.play("fanfare")
		show_toast("%d bina yükseltildi" % n, 1.6)
		save_game()
	if up_redraw.is_valid() and overlay:
		up_redraw.call()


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
		var ready := sim.can_unlock(id)
		var bg := PANEL2 if st != "locked" else Color("1f2124")
		var bc := OKG if st == "done" else (BRASS if ready else (LINE if st == "open" else Color(0, 0, 0, 0)))
		if ready:
			bg = Color("40392b")
		b.name = "Tech_" + id
		b.add_theme_stylebox_override("normal", _bordered(bg, bc, 18))
		b.add_theme_stylebox_override("hover", _bordered(bg, bc, 18))
		b.add_theme_stylebox_override("pressed", _bordered(bg.lightened(0.12), BRASS, 18))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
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
	card.add_theme_stylebox_override("panel", _sb(PANEL2, 20, 0, 14.0, false))
	tech_detail.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	if id == "":
		cv.add_child(_note("Bir düğüme dokun. Açmak için kuleye teslim ettiğin ürünler harcanır.", 19, MUTED))
		return
	var tdata: Dictionary = Data.TECH[id]
	var h := HBoxContainer.new()
	cv.add_child(h)
	h.add_child(_icon_of(tdata["icon"], 50.0))
	var nm := _label(tdata["name"], 26)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	var st := sim.tech_state(id)
	cv.add_child(_note(Data.tech_desc(id), 19, MUTED))
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 6)
	cv.add_child(h2)
	var costs := HBoxContainer.new()
	costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(costs)
	for i in tdata["cost"]:
		costs.add_child(IconView.make_item(i, 32.0))
		var have: int = sim.inventory.get(i, 0)
		costs.add_child(_label("%s/%s " % [_fmt(have), _fmt(tdata["cost"][i])], 19, OKG if have >= tdata["cost"][i] else BADT))
	match st:
		"done":
			h2.add_child(_label("Açık", 21, OKG))
		"locked":
			var names := []
			for p in tdata["parents"]:
				if not sim.tech.has(p):
					names.append(Data.TECH[p]["name"])
			h2.add_child(_label("Önce: " + ", ".join(names), 17, BADT))
		_:
			var ok := sim.can_unlock(id)
			var b := _chip("Aç", "check", _unlock_tech.bind(id), BRASS if ok else PANEL, Color("1c1e21") if ok else MUTED)
			b.name = "TechOpen"
			b.disabled = not ok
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
	v.add_child(_note("Kurduğun bir düzeni kaydet, başka yere tek hamlede kopyala. Bedeli Çark ile ödenir.", 19, MUTED))
	var nb := _chip("Yeni şablon: haritada alan seç", "plus", _new_template_select, BRASS, Color("1c1e21"))
	nb.custom_minimum_size.y = 62
	v.add_child(nb)
	if sim.templates.is_empty():
		v.add_child(_note("Henüz şablon yok.", 20, MUTED))
	for i in sim.templates.size():
		var tp: Dictionary = sim.templates[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _sb(PANEL2, 20, 0, 12.0, false))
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
		bh.add_child(_chip("Kur", "check", _use_template.bind(i), BRASS, Color("1c1e21")))
		bh.add_child(_chip("", "del", _delete_template.bind(i), PANEL, MUTED))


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

func _apply_audio() -> void:
	sfx.set_levels(settings["music"] * settings["music_on"], settings["sfx"] * settings["sfx_on"],
		settings["amb"] * settings["amb_on"], settings["mute"] > 0.5)


func open_menu() -> void:
	sfx.play("click")
	var v := _open_overlay("Ayarlar", Glyph.new("menu"))
	# --- ses ---
	var sh := HBoxContainer.new()
	v.add_child(sh)
	var st := _label("Ses", 26, TEXT)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(st)
	var all_on: bool = settings["mute"] < 0.5
	var mb := _chip("Tüm sesler: " + ("açık" if all_on else "kapalı"), "", _toggle_setting.bind("mute"), PANEL2 if all_on else Color("40392b"), TEXT if all_on else BRASS)
	mb.name = "MuteAll"
	sh.add_child(mb)
	for spec in [["Müzik", "music"], ["Efektler", "sfx"], ["Ortam sesi", "amb"]]:
		var key: String = spec[1]
		var on: bool = settings[key + "_on"] > 0.5
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _sb(PANEL2, 18, 0, 12.0, false))
		v.add_child(pc)
		var cv := VBoxContainer.new()
		pc.add_child(cv)
		var h := HBoxContainer.new()
		cv.add_child(h)
		var nl := _label(spec[0], 21, TEXT if on else MUTED)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		var tb := _chip("Açık" if on else "Kapalı", "", _toggle_setting.bind(key + "_on"), BRASS if on else PANEL, Color("1c1e21") if on else MUTED)
		tb.name = "Toggle_" + key
		h.add_child(tb)
		var sl := HSlider.new()
		sl.name = "Slider_" + key
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = settings[key]
		sl.custom_minimum_size = Vector2(0, 44)
		sl.editable = on
		sl.value_changed.connect(_vol_changed.bind(key))
		cv.add_child(sl)
	if not sfx.has_audio():
		v.add_child(_note("Ses dosyaları henüz eklenmedi.", 17, BADT))
	# --- oyun ---
	v.add_child(_label("Oyun", 26, TEXT))
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", 10)
	v.add_child(gr)
	gr.add_child(_chip("Kuleye git" if sim.relays.is_empty() else "Sıradaki merkez", "eye", _go_hub, PANEL2, TEXT))
	gr.add_child(_chip("Şablonlar", "copy", open_templates, PANEL2, TEXT))
	v.add_child(_label("Nasıl oynanır", 26, TEXT))
	v.add_child(_note(
		"Gez: tek parmakla kaydır, iki parmakla yakınlaştır.\n" +
		"Kur: + düğmesinden yapıyı seç, dokun ya da sürükleyip sıra kur. Bant sürükleyerek çizilir.\n" +
		"Kopyala: bir binaya uzun bas ya da paneldeki kopya düğmesine dokun.\n" +
		"Binalar ürünü her yandan alır, ok yönüne verir. Kuleye ya da Aktarma Kulesine giren her ürün Çark kazandırır.\n" +
		"Şişe düğmesi teknoloji ağacını, hediye düğmesi görevleri açar. Oyun kapalıyken de fabrika çalışır.", 18, MUTED))
	# --- hakkında ---
	v.add_child(_label("Hakkında", 26, TEXT))
	v.add_child(_note(
		"Çark Vadisi\n" +
		"Müzik: \"Dreamer\" - Kevin MacLeod (incompetech.com), CC BY 4.0\n" +
		"Arayüz sesleri ve bant modelleri: Kenney (kenney.nl), CC0\n" +
		"Fabrika ortam sesi: \"Factory ambiance\", yd (opengameart.org), CC0", 17, MUTED))
	var rb := _button("Oyunu sıfırla", Callable(), 0, 60)
	rb.add_theme_color_override("font_color", BADT)
	rb.pressed.connect(_reset_pressed.bind(rb))
	v.add_child(rb)


func _toggle_setting(key: String) -> void:
	settings[key] = 0.0 if settings[key] > 0.5 else 1.0
	_apply_audio()
	sfx.play("click")
	save_game()
	open_menu()


func _vol_changed(val: float, key: String) -> void:
	settings[key] = val
	_apply_audio()
	if key == "sfx":
		sfx.play("click")
	save_game()


func open_stats() -> void:
	sfx.play("click")
	var v := _open_overlay("İstatistikler", Glyph.new("chart"))
	var income := 0.0
	for k in sim.rates:
		income += sim.rates[k] * Data.item_value(k)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for spec in [["Gelir", "%s Çark/dk" % _fmt(roundi(income * 60.0 * sim.prog.cm))], ["Toplam kazanç", _fmt(sim.coins_total) + " Çark"],
			["Teslim edilen", _fmt(sim.delivered) + " ürün"], ["Bina", str(sim.s.size())]]:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", _sb(PANEL2, 18, 0, 12.0, false))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		pc.add_child(cv)
		cv.add_child(_label(spec[0], 16, MUTED))
		cv.add_child(_label(spec[1], 24, TEXT))
		grid.add_child(pc)
	# duran makineler: uyarı işareti çıkanlar
	var idle := []
	for a in view._idle:
		if view._idle[a] > 6.0 and sim.s.has(a):
			idle.append(a)
	v.add_child(_label("Duran makineler", 24, TEXT if not idle.is_empty() else MUTED))
	if idle.is_empty():
		v.add_child(_note("Şu an duran makine yok.", 18, MUTED))
	for a in idle.slice(0, 8):
		var b: Dictionary = sim.s[a]
		var pc2 := PanelContainer.new()
		pc2.add_theme_stylebox_override("panel", _sb(PANEL2, 18, 0, 10.0, false))
		v.add_child(pc2)
		var h2 := HBoxContainer.new()
		h2.add_theme_constant_override("separation", 10)
		pc2.add_child(h2)
		h2.add_child(IconView.make_building(b["t"], 48.0, 1, int(b.get("k", 1))))
		var why := "Çıkışı dolu" if b["t"] == "drill" else ("Malzeme bekliyor: " + Data.item_name(b["rec"]) if b["rec"] != "" else "Tarif yok")
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(tv)
		tv.add_child(_label(Data.info(b["t"])["name"], 20, TEXT))
		tv.add_child(_label(why, 16, BADT))
		var gb := _chip("Git", "eye", _goto_cell.bind(a), PANEL, TEXT)
		gb.name = "IdleGo"
		h2.add_child(gb)
	if idle.size() > 8:
		v.add_child(_note("ve %d makine daha" % (idle.size() - 8), 17, MUTED))
	v.add_child(_label("Üretim", 24, TEXT))
	var maxr := 0.001
	for k in sim.rates:
		maxr = maxf(maxr, sim.rates[k])
	var shown := 0
	for k in Data.ITEMS:
		var have: int = sim.inventory.get(k, 0)
		var rate: float = sim.rates.get(k, 0.0)
		if rate <= 0.0 and sim.prog.stats.get("d:" + k, 0) == 0:
			continue
		shown += 1
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		h.add_child(IconView.make_item(k, 38.0))
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", 3)
		h.add_child(nv)
		var top := HBoxContainer.new()
		nv.add_child(top)
		var nm := _label(Data.item_name(k), 19, TEXT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		top.add_child(_label("%d/dk" % roundi(rate * 60.0), 19, OKG if rate > 0.0 else MUTED))
		top.add_child(_label("   stok %s" % _fmt(have), 16, MUTED))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = maxr
		bar.value = rate
		bar.custom_minimum_size = Vector2(0, 6)
		nv.add_child(bar)
	if shown == 0:
		v.add_child(_note("Henüz teslimat yok. Kuleye ürün gelince burada görünür.", 18, MUTED))
	v.add_child(_note("Hızlar son 30 saniyelik teslimata göre hesaplanır.", 16, MUTED))


func _goto_cell(a: Vector2i) -> void:
	var n := Data.size_of(sim.s[a]["t"]) if sim.s.has(a) else 1
	view.focus(Vector2(a) + Vector2(n, n) * 0.5)
	close_overlay()
	open_info(a)


func show_offline() -> void:
	var v := _open_overlay("Sen yokken...")
	var hrs := int(offline_secs / 3600.0)
	var mins := int(fmod(offline_secs, 3600.0) / 60.0)
	var dur := ("%d sa %d dk" % [hrs, mins]) if hrs > 0 else ("%d dk" % mins)
	var l := _label("Fabrika %s çalıştı ve Kuleye şunları teslim etti:" % dur, 21)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(_coin_row(offline_gain.get("_coins", 0), 30, OKG))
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
	v.add_child(_note("Verim: %%%d (Teknoloji > Gece Vardiyası)" % roundi(Data.offline_eff(sim.research["night"]) * 100), 18, MUTED))
	var cb := _chip("Topla", "check", _collect_offline, BRASS, Color("1c1e21"))
	cb.custom_minimum_size.y = 62
	v.add_child(cb)
	offline_gain = {}


func _collect_offline() -> void:
	sfx.play("coin")
	close_overlay()


var _hub_i := -1


## Merkezler arasında sırayla gezer: ana kule, sonra Aktarma Kuleleri
func _go_hub() -> void:
	var spots := [Vector2(Data.HUB) + Vector2(0.5, 1.5)]
	for r in sim.relays:
		spots.append(r[0] + Vector2(0, 1))
	_hub_i = (_hub_i + 1) % spots.size()
	view.focus(spots[_hub_i])
	close_overlay()
	if spots.size() > 1:
		show_toast("Ana kule" if _hub_i == 0 else "Aktarma Kulesi %d" % _hub_i, 1.2)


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
