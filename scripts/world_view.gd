class_name WorldView
extends Node2D
## Haritayı çizer: arazi dokusu, süsler, kaynaklar, sis, Merkez, bantlar, ürünler, binalar, hayalet önizleme.

const PX := 5 # arazi dokusunda kare başına piksel

var sim: Sim
var t := 0.0
var selected := Vector2i(-999, -999)
var flash := {} # kare -> kalan süre
var hub_pulse := 0.0
var font: Font
var ground: ImageTexture
var ghost: Array = [] # [kare, tip, yön, geçerli mi, cin]
var del_preview := {} # silinecek kareler
var fog_tex: ImageTexture
var sel_rect := Rect2i() # şablon seçimi
var ghost_layer: Node2D
var _fog_lv := -1


func _ready() -> void:
	font = ThemeDB.fallback_font
	ghost_layer = GhostLayer.new()
	ghost_layer.view = self
	ghost_layer.modulate = Color(1, 1, 1, 0.7)
	add_child(ghost_layer)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var t0 := Time.get_ticks_msec()
	build_ground()
	print("Zemin hazır: %d ms" % (Time.get_ticks_msec() - t0))


func build_ground() -> void:
	var W := Data.MAP_W
	var H := Data.MAP_H
	var img := Image.create(W * PX, H * PX, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.12
	var wob := FastNoiseLite.new()
	wob.seed = 11
	wob.frequency = 0.35
	var grass := Color("79c95c")
	var grass2 := Color("93d86c")
	var dirt := Color("d9a066")
	var water := Color("3aa8e6")
	var deep := Color("2f8fd0")
	var shore := Color("f2d48a")
	var inv := 1.0 / PX
	for py in H * PX:
		for px in W * PX:
			var fx := (px + 0.5) * inv
			var fy := (py + 0.5) * inv
			# kenarları dalgalandır: örnekleme noktasını gürültüyle kaydır
			var ox := wob.get_noise_2d(fx * 3.0, fy * 3.0) * 0.42
			var oy := wob.get_noise_2d(fx * 3.0 + 50.0, fy * 3.0) * 0.42
			var p := Vector2i(clampi(floori(fx + ox), 0, W - 1), clampi(floori(fy + oy), 0, H - 1))
			var tt := sim.terrain_at(p)
			var n := noise.get_noise_2d(fx, fy)
			var col: Color
			match tt:
				1:
					var lx := fx + ox - p.x
					var ly := fy + oy - p.y
					var edge := 9.0
					if sim.terrain_at(p + Vector2i(-1, 0)) != 1 and sim.in_bounds(p + Vector2i(-1, 0)):
						edge = minf(edge, lx)
					if sim.terrain_at(p + Vector2i(1, 0)) != 1 and sim.in_bounds(p + Vector2i(1, 0)):
						edge = minf(edge, 1.0 - lx)
					if sim.terrain_at(p + Vector2i(0, -1)) != 1 and sim.in_bounds(p + Vector2i(0, -1)):
						edge = minf(edge, ly)
					if sim.terrain_at(p + Vector2i(0, 1)) != 1 and sim.in_bounds(p + Vector2i(0, 1)):
						edge = minf(edge, 1.0 - ly)
					if edge < 0.2:
						col = shore
					elif edge < 0.55:
						col = water
					else:
						col = deep.lerp(water, clampf(0.4 + n, 0.0, 1.0))
				2:
					col = dirt.lerp(dirt.darkened(0.12), clampf(0.5 + n, 0.0, 1.0))
				3:
					col = Color("8a8378").lerp(Color("a39c90"), clampf(0.5 + n * 1.5, 0.0, 1.0))
				_:
					col = grass.lerp(grass2, clampf(0.5 + n * 1.2, 0.0, 1.0))
			img.set_pixel(px, py, col)
	ground = ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	t += delta
	hub_pulse = maxf(0.0, hub_pulse - delta * 2.5)
	for k in flash.keys():
		flash[k] -= delta
		if flash[k] <= 0.0:
			flash.erase(k)
	queue_redraw()


func _draw() -> void:
	var T := Data.TILE
	var inv := get_canvas_transform().affine_inverse()
	var vr := get_viewport_rect()
	var tl := inv * vr.position
	var br := inv * vr.end
	var x0 := clampi(floori(tl.x / T) - 2, 0, Data.MAP_W - 1)
	var y0 := clampi(floori(tl.y / T) - 2, 0, Data.MAP_H - 1)
	var x1 := clampi(floori(br.x / T) + 1, 0, Data.MAP_W - 1)
	var y1 := clampi(floori(br.y / T) + 1, 0, Data.MAP_H - 1)

	draw_rect(Rect2(-T * 40, -T * 40, Data.MAP_W * T + T * 80, Data.MAP_H * T + T * 80), Color("1b1433"))
	draw_texture_rect(ground, Rect2(0, 0, Data.MAP_W * T, Data.MAP_H * T), false)
	# hafif ızgara
	var gcol := Color(0, 0.1, 0, 0.07)
	for x in range(x0, x1 + 2):
		draw_line(Vector2(x * T, y0 * T), Vector2(x * T, (y1 + 1) * T), gcol, 1.5)
	for y in range(y0, y1 + 2):
		draw_line(Vector2(x0 * T, y * T), Vector2((x1 + 1) * T, y * T), gcol, 1.5)

	var bs := sim.belt_speed()
	var BH := T * 0.12
	# 1) bantlar (yassı)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] == "belt":
				var b: Dictionary = sim.s[p]
				Art.draw_belt(self, (Vector2(p) + Vector2(0.5, 0.5)) * T, T, b["r"], b["cin"], t, bs)
	# 2) bant üstü ürünler
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] == "belt" and sim.s[p]["it"] != "":
				var b: Dictionary = sim.s[p]
				var c := Art.belt_point((Vector2(p) + Vector2(0.5, 0.5)) * T - Vector2(0, BH), T, b["r"], b["cin"], b["p"])
				Art.draw_item3d(self, c, b["it"], T * 0.5, T * 0.08)
	# 3) yüksek şeyler, satır satır (aşağıdakiler yukarıdakilerin önüne çizilir)
	for y in range(y0 - 1, y1 + 3):
		for x in range(x0 - 1, x1 + 2):
			var p := Vector2i(x, y)
			if not sim.in_bounds(p):
				continue
			if not sim.occ.has(p):
				var o := Vector2(x * T, y * T)
				var hsh := absi((x * 73856093) ^ (y * 19349663))
				var res: String = sim.resources.get(p, "")
				if res != "":
					var off := Vector2(float(hsh % 9) - 4.0, float((hsh >> 4) % 9) - 4.0)
					Art.draw_item3d(self, o + Vector2(T * 0.36, T * 0.42) + off * 0.6, res, T * 0.48, T * 0.12)
					Art.draw_item3d(self, o + Vector2(T * 0.7, T * 0.72) - off * 0.5, res, T * 0.32, T * 0.08)
				elif sim.decor.has(p):
					Art.draw_decor(self, o, T, sim.decor[p], hsh)
			# bu satırda biten binalar
			for n in [1, 2]:
				var a := p - Vector2i(0, n - 1)
				if sim.s.has(a) and Data.size_of(sim.s[a]["t"]) == n and sim.s[a]["t"] != "belt":
					_draw_building_at(a, sim.s[a])
		if y == Data.HUB.y + 1:
			_draw_hub()

	_draw_fog(x0, y0, x1, y1)

	for k in flash:
		var al: float = flash[k] / 0.35
		draw_rect(Rect2(Vector2(k) * T, Vector2(T, T)), Color(1, 1, 1, 0.5 * al))

	if sim.s.has(selected):
		var n := Data.size_of(sim.s[selected]["t"])
		var r := Rect2(Vector2(selected) * T - Vector2(4, 4), Vector2(T * n + 8, T * n + 8))
		draw_rect(r, Color("fff04d"), false, 5.0 + sin(t * 6.0) * 1.5)

	for p in del_preview:
		draw_rect(Rect2(Vector2(p) * T, Vector2(T, T)), Color(1, 0.2, 0.3, 0.45))
		draw_rect(Rect2(Vector2(p) * T, Vector2(T, T)), Color("ff4d6d"), false, 3.0)
	if sel_rect.size != Vector2i.ZERO:
		var rr := Rect2(Vector2(sel_rect.position) * T, Vector2(sel_rect.size) * T)
		draw_rect(rr, Color(0.3, 0.88, 1.0, 0.18))
		draw_rect(rr, Color("4de1ff"), false, 4.0)
	ghost_layer.queue_redraw()


func _draw_building_at(a: Vector2i, b: Dictionary) -> void:
	var T := Data.TILE
	var n := Data.size_of(b["t"])
	var c := (Vector2(a) + Vector2(n, n) * 0.5) * T
	var o := {"rec": b["rec"]}
	match b["t"]:
		"drill":
			o["active"] = sim.resources.has(a) and b["out"].is_empty()
			if sim.resources.has(a):
				o["res"] = Color(Data.ITEMS[sim.resources[a]]["color"])
		"splitter":
			if b["it"] != "":
				o["item"] = b["it"]
		"tunnel":
			pass
		_:
			o["active"] = b["c"]
			if b["c"] and b["rec"] != "":
				o["prog"] = 1.0 - b["tm"] / Data.RECIPES[b["rec"]]["t"]
	Art.draw_building(self, c, b["t"], b["r"], T, t, o)
	if b["t"] == "tunnel" and b["pt"] != null:
		var e: Vector2 = (Vector2(b["pt"]) + Vector2(0.5, 0.5)) * T
		draw_dashed_line(c, e, Color(0.1, 0.05, 0.2, 0.45), 4.0, 10.0)


func _draw_fog(_x0: int, _y0: int, _x1: int, _y1: int) -> void:
	var lv: int = sim.research.get("explore", 0)
	if lv != _fog_lv:
		_fog_lv = lv
		var R := Data.reveal_radius(lv)
		var img := Image.create(Data.MAP_W * 2, Data.MAP_H * 2, false, Image.FORMAT_RGBA8)
		for y in Data.MAP_H * 2:
			for x in Data.MAP_W * 2:
				var d := Vector2((x + 0.5) * 0.5 - Data.HUB.x - 0.5, (y + 0.5) * 0.5 - Data.HUB.y - 0.5).length()
				var a := clampf((d - R + 0.3) / 2.2, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.106, 0.078, 0.2, 0.0 if d < R - 0.3 else 0.55 + 0.37 * a))
		fog_tex = ImageTexture.create_from_image(img)
	draw_texture_rect(fog_tex, Rect2(0, 0, Data.MAP_W * Data.TILE, Data.MAP_H * Data.TILE), false)


func _draw_hub() -> void:
	var T := Data.TILE
	var o := Vector2(Data.HUB - Vector2i(1, 1)) * T
	var sz := T * 3.0
	var g := hub_pulse * 6.0
	# taban
	var base := Art.block(self, Rect2(o + Vector2(4, 4) - Vector2(g, g), Vector2(sz - 8, sz - 8) + Vector2(g, g) * 2), T * 0.35, Color("ff5e9c"), 4.0)
	for q in [Vector2(0.12, 0.12), Vector2(0.88, 0.12), Vector2(0.12, 0.88), Vector2(0.88, 0.88)]:
		var fp: Vector2 = base.position + base.size * q
		draw_line(fp, fp - Vector2(0, T * 0.55), Art.INK, 3.0)
		var wv := sin(t * 5.0 + q.x * 3.0) * 3.0
		draw_colored_polygon(PackedVector2Array([fp - Vector2(0, T * 0.55), fp + Vector2(T * 0.36, -T * 0.46 + wv), fp - Vector2(0, T * 0.36)]),
			Color("7dff8a") if q.y < 0.5 else Color("ffcc33"))
	# kule
	var tw := Rect2(base.get_center() - Vector2(sz * 0.3, sz * 0.25), Vector2(sz * 0.6, sz * 0.5))
	var top := Art.block(self, tw, T * 0.55, Color("fff3d6"), 4.0, Color("d9c7a8"), false)
	# pencereler ön yüzde
	for i in 3:
		Art.box(self, Rect2(Vector2(tw.position.x + tw.size.x * (0.14 + i * 0.28), tw.end.y - T * 0.42), Vector2(tw.size.x * 0.16, T * 0.26)), Color("8ff4ff"), 3.0, false)
	# dev çark
	var gc := top.get_center() - Vector2(0, T * 0.15)
	draw_circle(gc + Vector2(6, 8), T * 0.78, Art.SHADOW)
	Art.poly(self, Art.gear_pts(gc, 10, T * 0.78, t * 0.5), Color("ffcc33"), 4.0)
	Art.disc(self, gc, T * 0.34, Color("ff5e9c"), 4.0)
	Art.poly(self, Art.ring(gc, 5, T * 0.22, T * 0.1, -PI / 2), Color("fff3d6"), 2.0)
	draw_string_outline(font, o + Vector2(0, sz + 26), "ÇARK KULESİ", HORIZONTAL_ALIGNMENT_CENTER, sz, 20, 6, Art.INK)
	draw_string(font, o + Vector2(0, sz + 26), "ÇARK KULESİ", HORIZONTAL_ALIGNMENT_CENTER, sz, 20, Art.CREAM)
