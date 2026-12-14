class_name WorldView
extends Node2D
## Haritayı, binaları ve bantlardaki ürünleri çizer (yalnızca ekranda görünen kısmı).

var sim: Sim
var t := 0.0
var selected := Vector2i(-999, -999)
var flash := {} # Vector2i -> kalan süre (yeni kurulan kare parlaması)
var hub_pulse := 0.0
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font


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
	var x0 := clampi(floori(tl.x / T) - 1, 0, Data.MAP_W - 1)
	var y0 := clampi(floori(tl.y / T) - 1, 0, Data.MAP_H - 1)
	var x1 := clampi(floori(br.x / T) + 1, 0, Data.MAP_W - 1)
	var y1 := clampi(floori(br.y / T) + 1, 0, Data.MAP_H - 1)

	draw_rect(Rect2(-4, -4, Data.MAP_W * T + 8, Data.MAP_H * T + 8), Color("ff5e9c"))
	draw_rect(Rect2(0, 0, Data.MAP_W * T, Data.MAP_H * T), Color("2b2250"))

	# zemin + kaynaklar
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			var o := Vector2(x * T, y * T)
			if (x + y) % 2 == 0:
				draw_rect(Rect2(o, Vector2(T, T)), Color("31285c"))
			var res: String = sim.resources.get(p, "")
			if res != "":
				var col := Color(Data.ITEMS[res]["color"])
				draw_rect(Rect2(o + Vector2(2, 2), Vector2(T - 4, T - 4)), col.darkened(0.55))
				var hsh := (x * 73856093) ^ (y * 19349663)
				var off := Vector2(float(hsh % 9) - 4.0, float((hsh >> 4) % 9) - 4.0)
				Art.draw_item(self, o + Vector2(T * 0.36, T * 0.38) + off * 0.6, res, T * 0.36)
				Art.draw_item(self, o + Vector2(T * 0.68, T * 0.68) - off * 0.5, res, T * 0.26)

	_draw_hub()

	# bantlar
	var bs := sim.belt_speed()
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] == "belt":
				Art.draw_building(self, Vector2(x + 0.5, y + 0.5) * T, "belt", sim.s[p]["r"], T, t, "", bs)
	# bant üstü ürünler
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p):
				var b: Dictionary = sim.s[p]
				if b["t"] == "belt" and b["it"] != "":
					var c: Vector2 = (Vector2(x + 0.5, y + 0.5) + Vector2(Sim.DIRS[b["r"]]) * (b["p"] - 0.5)) * T
					Art.draw_item(self, c, b["it"], T * 0.46)
	# diğer binalar
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y)
			if sim.s.has(p) and sim.s[p]["t"] != "belt":
				var b: Dictionary = sim.s[p]
				var c := Vector2(x + 0.5, y + 0.5) * T
				var spin := t if (b["t"] != "drill" or sim.resources.has(p)) else 0.0
				Art.draw_building(self, c, b["t"], b["r"], T, spin, b["rec"])
				if b["c"] and b["rec"] != "":
					var rec: Dictionary = Data.RECIPES[b["rec"]]
					var f: float = 1.0 - b["tm"] / rec["t"]
					draw_rect(Rect2(c + Vector2(-T * 0.38, T * 0.3), Vector2(T * 0.76 * f, T * 0.08)), Color("fff04d"))

	for k in flash:
		var a: float = flash[k] / 0.35
		draw_rect(Rect2(Vector2(k) * T, Vector2(T, T)), Color(1, 1, 1, 0.45 * a))

	if sim.s.has(selected):
		var r := Rect2(Vector2(selected) * T - Vector2(3, 3), Vector2(T + 6, T + 6))
		draw_rect(r, Color("fff04d"), false, 4.0 + sin(t * 6.0) * 1.5)


func _draw_hub() -> void:
	var T := Data.TILE
	var o := Vector2(Data.HUB - Vector2i(1, 1)) * T
	var sz := T * 3.0
	var grow := hub_pulse * 6.0
	draw_rect(Rect2(o + Vector2(6, 8), Vector2(sz, sz)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(o - Vector2(grow, grow), Vector2(sz, sz) + Vector2(grow, grow) * 2), Color("ffcc33"))
	draw_rect(Rect2(o + Vector2(8, 8), Vector2(sz - 16, sz - 16)), Color("ff5e9c"))
	draw_rect(Rect2(o + Vector2(16, 16), Vector2(sz - 32, sz - 32)), Color("ffcc33"))
	draw_rect(Rect2(o, Vector2(sz, sz)), Art.INK, false, 4.0)
	# dönen yıldız
	draw_set_transform(o + Vector2(sz * 0.5, sz * 0.42), t * 0.6)
	Art._poly(self, Art._ring(Vector2.ZERO, 8, sz * 0.28, sz * 0.17), Color("fff3d6"), 3.0)
	draw_set_transform(Vector2.ZERO)
	draw_string(font, o + Vector2(0, sz - 12), "MERKEZ", HORIZONTAL_ALIGNMENT_CENTER, sz, 22, Art.INK)
