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
var _fog_lv := -1


func _ready() -> void:
	font = ThemeDB.fallback_font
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

	# kaynaklar ve süsler
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.occ.has(p):
				continue
			var o := Vector2(x * T, y * T)
			var res: String = sim.resources.get(p, "")
			var hsh := absi((x * 73856093) ^ (y * 19349663))
			if res != "":
				var off := Vector2(float(hsh % 9) - 4.0, float((hsh >> 4) % 9) - 4.0)
				draw_circle(o + Vector2(T, T) * 0.5, T * 0.44, Color(0, 0, 0, 0.12))
				Art.draw_item(self, o + Vector2(T * 0.38, T * 0.4) + off * 0.6, res, T * 0.46)
				Art.draw_item(self, o + Vector2(T * 0.7, T * 0.7) - off * 0.5, res, T * 0.3)
			elif sim.decor.has(p):
				Art.draw_decor(self, o, T, sim.decor[p], hsh)

	_draw_hub()

	var bs := sim.belt_speed()
	# bantlar
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] == "belt":
				var b: Dictionary = sim.s[p]
				Art.draw_belt(self, (Vector2(p) + Vector2(0.5, 0.5)) * T, T, b["r"], b["cin"], t, bs)
	# bant üstü ürünler
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] == "belt" and sim.s[p]["it"] != "":
				var b: Dictionary = sim.s[p]
				var c := Art.belt_point((Vector2(p) + Vector2(0.5, 0.5)) * T, T, b["r"], b["cin"], b["p"])
				draw_circle(c + Vector2(2, 3), T * 0.22, Color(0, 0, 0, 0.25))
				Art.draw_item(self, c, b["it"], T * 0.5)
	# diğer binalar (2x2'ler kenarda da çizilsin diye bir kare taşarak)
	for y in range(y0 - 1, y1 + 1):
		for x in range(x0 - 1, x1 + 1):
			var p := Vector2i(x, y)
			if not sim.s.has(p):
				continue
			var b: Dictionary = sim.s[p]
			if b["t"] == "belt":
				continue
			var n := Data.size_of(b["t"])
			var c := (Vector2(p) + Vector2(n, n) * 0.5) * T
			var o := {"rec": b["rec"]}
			match b["t"]:
				"drill":
					o["active"] = sim.resources.has(p) and b["out"].is_empty()
					if sim.resources.has(p):
						o["res"] = Color(Data.ITEMS[sim.resources[p]]["color"])
				"splitter", "tunnel":
					pass
				_:
					o["active"] = b["c"]
					if b["c"] and b["rec"] != "":
						o["prog"] = 1.0 - b["tm"] / Data.RECIPES[b["rec"]]["t"]
			Art.draw_building(self, c, b["t"], b["r"], T, t, o)
			if b["t"] == "splitter" and b["it"] != "":
				Art.draw_item(self, c, b["it"], T * 0.42)
			if b["t"] == "tunnel" and b["pt"] != null:
				var e: Vector2 = (Vector2(b["pt"]) + Vector2(0.5, 0.5)) * T
				draw_dashed_line(c, e, Color(0.1, 0.05, 0.2, 0.45), 4.0, 10.0)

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

	for g in ghost:
		var p: Vector2i = g[0]
		var tp: String = g[1]
		var n := Data.size_of(tp)
		var rc := Rect2(Vector2(p) * T, Vector2(T, T) * n)
		if tp == "belt":
			Art.draw_belt(self, rc.get_center(), T, g[2], g[4], t, bs, 0.8)
		else:
			Art.draw_building(self, rc.get_center(), tp, g[2], T, t, {})
		draw_rect(rc, Color(0.3, 1, 0.5, 0.22) if g[3] else Color(1, 0.2, 0.3, 0.35))
		draw_rect(rc, Color("7dff8a") if g[3] else Color("ff4d6d"), false, 3.0)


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
	var body := Rect2(o + Vector2(6, T * 0.8) - Vector2(g, g), Vector2(sz - 12, sz - T * 0.8 - 4) + Vector2(g, g) * 2)
	Art.box(self, body, Color("ff5e9c"), 4.0)
	var roof := PackedVector2Array([o + Vector2(-4, T * 0.95), o + Vector2(sz * 0.5, -T * 0.2), o + Vector2(sz + 4, T * 0.95)])
	Art.poly(self, roof, Color("ffcc33"), 4.0)
	Art.box(self, Rect2(o + Vector2(sz * 0.36, sz * 0.6), Vector2(sz * 0.28, sz * 0.38)), Color("2b2350"), 3.0, false)
	for i in 2:
		Art.box(self, Rect2(o + Vector2(sz * (0.13 + i * 0.6), sz * 0.45), Vector2(sz * 0.14, sz * 0.14)), Color("8ff4ff"), 3.0, false)
	var sc := o + Vector2(sz * 0.5, T * 0.5)
	Art.poly(self, Art.ring(sc, 6, T * 0.36, T * 0.17, t * 0.8), Color("fff3d6"), 3.0)
	var fp := o + Vector2(sz * 0.5, -T * 0.2)
	draw_line(fp, fp + Vector2(0, -T * 0.7), Art.INK, 3.0)
	var wv := sin(t * 5.0) * 4.0
	draw_colored_polygon(PackedVector2Array([fp + Vector2(0, -T * 0.7), fp + Vector2(T * 0.55, -T * 0.58 + wv),
		fp + Vector2(0, -T * 0.44)]), Color("7dff8a"))
	draw_string_outline(font, o + Vector2(0, sz + 24), "MERKEZ", HORIZONTAL_ALIGNMENT_CENTER, sz, 22, 6, Art.INK)
	draw_string(font, o + Vector2(0, sz + 24), "MERKEZ", HORIZONTAL_ALIGNMENT_CENTER, sz, 22, Art.CREAM)
