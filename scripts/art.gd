class_name Art
## Ürün ve bina çizimleri (poster tarzı: canlı renk, kalın mürekkep kontur).

const INK := Color("1b1433")
const CREAM := Color("fff3d6")
const DIRS := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]


static func _poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	ci.draw_colored_polygon(pts, col)
	var o := pts.duplicate()
	o.append(pts[0])
	ci.draw_polyline(o, INK, w, true)


static func _disc(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	ci.draw_circle(c, r, INK)
	ci.draw_circle(c, maxf(0.5, r - w), col)


static func _ring(c: Vector2, n: int, r1: float, r2: float, a0 := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := a0 + TAU * i / (n * 2)
		pts.append(c + Vector2(cos(a), sin(a)) * (r1 if i % 2 == 0 else r2))
	return pts


static func draw_item(ci: CanvasItem, c: Vector2, id: String, sz: float) -> void:
	if not Data.ITEMS.has(id):
		return
	var it: Dictionary = Data.ITEMS[id]
	var col := Color(it["color"])
	var r := sz * 0.5
	var w := maxf(1.5, sz * 0.09)
	match it["shape"]:
		"rock":
			_poly(ci, PackedVector2Array([c + Vector2(-r, -0.15 * r), c + Vector2(-0.45 * r, -0.85 * r),
				c + Vector2(0.45 * r, -0.8 * r), c + Vector2(r, 0.05 * r), c + Vector2(0.5 * r, 0.85 * r),
				c + Vector2(-0.6 * r, 0.8 * r)]), col, w)
		"bar":
			_poly(ci, PackedVector2Array([c + Vector2(-0.65 * r, -0.45 * r), c + Vector2(0.65 * r, -0.45 * r),
				c + Vector2(r, 0.5 * r), c + Vector2(-r, 0.5 * r)]), col, w)
			ci.draw_line(c + Vector2(-0.45 * r, -0.2 * r), c + Vector2(0.2 * r, -0.2 * r), Color(1, 1, 1, 0.6), w)
		"diamond":
			_poly(ci, PackedVector2Array([c + Vector2(0, -r), c + Vector2(0.8 * r, 0), c + Vector2(0, r),
				c + Vector2(-0.8 * r, 0)]), col, w)
			ci.draw_line(c + Vector2(-0.3 * r, -0.2 * r), c + Vector2(0, -0.55 * r), Color(1, 1, 1, 0.7), w)
		"gear":
			_poly(ci, _ring(c, 8, r, r * 0.72), col, w)
			_disc(ci, c, r * 0.3, INK, w)
		"coil":
			_disc(ci, c, r * 0.95, col, w)
			ci.draw_arc(c, r * 0.55, 0, TAU, 20, INK, w)
			ci.draw_circle(c, r * 0.2, INK)
		"circle":
			_disc(ci, c, r * 0.95, col, w)
			ci.draw_rect(Rect2(c - Vector2(r * 0.45, r * 0.12), Vector2(r * 0.9, r * 0.24)), INK)
			ci.draw_circle(c + Vector2(-0.35 * r, -0.4 * r), r * 0.15, Color(1, 1, 1, 0.6))
		"bulb":
			_disc(ci, c + Vector2(0, -0.12 * r), r * 0.78, col, w)
			ci.draw_rect(Rect2(c + Vector2(-0.3 * r, 0.55 * r), Vector2(0.6 * r, 0.42 * r)), INK)
			ci.draw_circle(c + Vector2(-0.28 * r, -0.38 * r), r * 0.15, Color(1, 1, 1, 0.75))
		"square":
			_poly(ci, PackedVector2Array([c + Vector2(-0.85 * r, -0.85 * r), c + Vector2(0.85 * r, -0.85 * r),
				c + Vector2(0.85 * r, 0.85 * r), c + Vector2(-0.85 * r, 0.85 * r)]), col, w)
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.35, Vector2(r, r) * 0.7), INK, false, w)
		"star":
			_poly(ci, _ring(c, 5, r, r * 0.45, -PI / 2), col, w)
		_:
			_disc(ci, c, r, col, w)


static func arrow(ci: CanvasItem, c: Vector2, rot: int, half: float, col := INK) -> void:
	var d: Vector2 = DIRS[rot]
	var pp := Vector2(-d.y, d.x)
	var tip := c + d * half * 0.98
	var base := c + d * half * 0.62
	ci.draw_colored_polygon(PackedVector2Array([tip, base + pp * half * 0.32, base - pp * half * 0.32]), col)


## c: kare merkezi, sz: kare boyu. info: bina sözlüğü (yoksa önizleme).
static func draw_building(ci: CanvasItem, c: Vector2, t: String, rot: int, sz: float, time: float,
		rec := "", belt_speed := 2.0) -> void:
	var h := sz * 0.5
	var w := maxf(2.0, sz * 0.06)
	match t:
		"belt":
			ci.draw_rect(Rect2(c - Vector2(h, h) + Vector2(1, 1), Vector2(sz - 2, sz - 2)), Color("463b78"))
			ci.draw_set_transform(c, rot * PI / 2)
			ci.draw_line(Vector2(-h, -h * 0.78), Vector2(h, -h * 0.78), INK, w)
			ci.draw_line(Vector2(-h, h * 0.78), Vector2(h, h * 0.78), INK, w)
			for k in 2:
				var x := fposmod(time * belt_speed * sz * 0.5 + k * sz * 0.5, sz) - h
				var a := sz * 0.16
				ci.draw_polyline(PackedVector2Array([Vector2(x - a, -a * 1.4), Vector2(x + a * 0.6, 0),
					Vector2(x - a, a * 1.4)]), Color("ffcc33"), w * 1.3)
			ci.draw_set_transform(Vector2.ZERO)
		"drill":
			_shadow_box(ci, c, h * 0.86, Color("ffb627"), w)
			ci.draw_set_transform(c, time * 5.0)
			_poly(ci, _ring(Vector2.ZERO, 3, h * 0.55, h * 0.18), Color("fff3d6"), w)
			ci.draw_set_transform(Vector2.ZERO)
			ci.draw_circle(c, h * 0.12, INK)
			arrow(ci, c, rot, h)
		"pan":
			for i in 4:
				arrow(ci, c, i, h * 0.95, Color("fff3d6"))
			ci.draw_circle(c, h * 0.22, Color("fff3d6"))
		"delete":
			ci.draw_line(c - Vector2(h, h) * 0.6, c + Vector2(h, h) * 0.6, Color("ff4d6d"), w * 2.4)
			ci.draw_line(c + Vector2(-h, h) * 0.6, c + Vector2(h, -h) * 0.6, Color("ff4d6d"), w * 2.4)
		_:
			var col := Color(Data.BUILDINGS[t]["color"]) if Data.BUILDINGS.has(t) else Color.GRAY
			_shadow_box(ci, c, h * 0.9, col, w)
			ci.draw_rect(Rect2(c + Vector2(-h * 0.9 + w, -h * 0.9 + w), Vector2(sz * 0.9 - 2 * w, h * 0.3)), col.darkened(0.25))
			_disc(ci, c + Vector2(0, h * 0.08), h * 0.5, CREAM, w)
			if rec != "":
				draw_item(ci, c + Vector2(0, h * 0.08), rec, h * 0.66)
			else:
				_machine_glyph(ci, c + Vector2(0, h * 0.08), t, h * 0.5, w)
			arrow(ci, c, rot, h)


static func _shadow_box(ci: CanvasItem, c: Vector2, hh: float, col: Color, w: float) -> void:
	ci.draw_rect(Rect2(c - Vector2(hh, hh) + Vector2(w, w) * 1.5, Vector2(hh, hh) * 2), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(c - Vector2(hh, hh), Vector2(hh, hh) * 2), col)
	ci.draw_rect(Rect2(c - Vector2(hh, hh), Vector2(hh, hh) * 2), INK, false, w)


static func _machine_glyph(ci: CanvasItem, c: Vector2, t: String, r: float, w: float) -> void:
	match t:
		"furnace":
			_poly(ci, PackedVector2Array([c + Vector2(0, -r * 0.8), c + Vector2(r * 0.5, r * 0.3),
				c + Vector2(0, r * 0.7), c + Vector2(-r * 0.5, r * 0.3)]), Color("ff7b39"), w)
		"workshop":
			_poly(ci, _ring(c, 6, r * 0.7, r * 0.5), Color("2ec4b6"), w)
		"assembler":
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.55, Vector2(r, r) * 0.6), Color("b15eff"))
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.05, Vector2(r, r) * 0.6), Color("ffcc33"))
