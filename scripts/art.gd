class_name Art
## Çizimler: 3B görünümlü bloklar (üst yüz + ön yüz + gölge), poster renkleri, kalın mürekkep kontur.

const INK := Color("1b1433")
const CREAM := Color("fff3d6")
const SHADOW := Color(0.05, 0.08, 0.02, 0.28)
const DIRS := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]


static func poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	ci.draw_colored_polygon(pts, col)
	if w > 0.0:
		var o := pts.duplicate()
		o.append(pts[0])
		ci.draw_polyline(o, INK, w, true)


static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	if w > 0.0:
		ci.draw_circle(c, r, INK)
	ci.draw_circle(c, maxf(0.5, r - w), col)


static func ring(c: Vector2, n: int, r1: float, r2: float, a0 := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := a0 + TAU * i / (n * 2)
		pts.append(c + Vector2(cos(a), sin(a)) * (r1 if i % 2 == 0 else r2))
	return pts


static func gear_pts(c: Vector2, teeth: int, r: float, a0: float, sy := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in teeth:
		var a := a0 + TAU * i / teeth
		var s := TAU / teeth
		for q in [[-0.32, 0.78], [-0.18, 1.0], [0.18, 1.0], [0.32, 0.78]]:
			var v: Vector2 = Vector2.from_angle(a + s * q[0]) * r * q[1]
			pts.append(c + Vector2(v.x, v.y * sy))
	return pts


static func box(ci: CanvasItem, r: Rect2, col: Color, w: float, shadow := true) -> void:
	if shadow:
		ci.draw_rect(Rect2(r.position + Vector2(w, w) * 1.6, r.size), SHADOW)
	ci.draw_rect(r, col)
	if w > 0.0:
		ci.draw_rect(r, INK, false, w)


## 3B blok: zemin dikdörtgeni g, yükseklik H. Üst yüzün dikdörtgenini döndürür.
static func block(ci: CanvasItem, g: Rect2, H: float, top: Color, w: float, side := Color(0, 0, 0, 0), shadow := true) -> Rect2:
	if side.a == 0.0:
		side = top.darkened(0.32)
	if shadow:
		var sh := PackedVector2Array([g.position + Vector2(g.size.x, -H), g.end + Vector2(H * 0.7, -H * 0.35),
			g.end + Vector2(H * 0.7, H * 0.25), g.position + Vector2(H * 0.3, g.size.y + H * 0.25), g.position + Vector2(0, g.size.y)])
		ci.draw_colored_polygon(sh, SHADOW)
	var front := Rect2(g.position.x, g.end.y - H, g.size.x, H)
	var top_r := Rect2(g.position - Vector2(0, H), g.size)
	ci.draw_rect(front, side)
	ci.draw_rect(top_r, top)
	# üst kenar parıltısı
	ci.draw_line(top_r.position + Vector2(w, w * 1.2), Vector2(top_r.end.x - w, top_r.position.y + w * 1.2), top.lightened(0.35), w)
	if w > 0.0:
		ci.draw_rect(front, INK, false, w)
		ci.draw_rect(top_r, INK, false, w)
	return top_r


# ================= Ürünler =================

static func draw_item(ci: CanvasItem, c: Vector2, id: String, sz: float, dark := 0.0) -> void:
	if not Data.ITEMS.has(id):
		return
	var it: Dictionary = Data.ITEMS[id]
	var col := Color(it["color"]).darkened(dark)
	var r := sz * 0.5
	var w := maxf(1.5, sz * 0.09)
	var hi := Color(1, 1, 1, 0.65 * (1.0 - dark))
	match it["shape"]:
		"rock":
			poly(ci, PackedVector2Array([c + Vector2(-r, -0.15 * r), c + Vector2(-0.45 * r, -0.85 * r),
				c + Vector2(0.45 * r, -0.8 * r), c + Vector2(r, 0.05 * r), c + Vector2(0.5 * r, 0.85 * r),
				c + Vector2(-0.6 * r, 0.8 * r)]), col, w)
			ci.draw_line(c + Vector2(-0.5 * r, -0.3 * r), c + Vector2(-0.1 * r, -0.55 * r), hi, w)
		"bar":
			poly(ci, PackedVector2Array([c + Vector2(-0.65 * r, -0.45 * r), c + Vector2(0.65 * r, -0.45 * r),
				c + Vector2(r, 0.5 * r), c + Vector2(-r, 0.5 * r)]), col, w)
			ci.draw_line(c + Vector2(-0.45 * r, -0.2 * r), c + Vector2(0.2 * r, -0.2 * r), hi, w)
		"diamond":
			poly(ci, PackedVector2Array([c + Vector2(0, -r), c + Vector2(0.8 * r, 0), c + Vector2(0, r),
				c + Vector2(-0.8 * r, 0)]), col, w)
			ci.draw_line(c + Vector2(-0.3 * r, -0.2 * r), c + Vector2(0, -0.55 * r), hi, w)
		"gear":
			poly(ci, gear_pts(c, 8, r, 0.0), col, w)
			disc(ci, c, r * 0.32, INK, 0.0)
		"coil":
			disc(ci, c, r * 0.95, col, w)
			ci.draw_arc(c, r * 0.55, 0, TAU, 20, INK, w)
			ci.draw_circle(c, r * 0.2, INK)
		"circle":
			disc(ci, c, r * 0.95, col, w)
			ci.draw_rect(Rect2(c - Vector2(r * 0.5, r * 0.13), Vector2(r, r * 0.26)), INK)
			ci.draw_circle(c + Vector2(-0.35 * r, -0.4 * r), r * 0.15, hi)
		"bulb":
			disc(ci, c + Vector2(0, -0.12 * r), r * 0.78, col, w)
			ci.draw_rect(Rect2(c + Vector2(-0.3 * r, 0.55 * r), Vector2(0.6 * r, 0.42 * r)), INK)
			ci.draw_circle(c + Vector2(-0.28 * r, -0.38 * r), r * 0.15, hi)
		"lens":
			disc(ci, c, r * 0.95, col, w)
			ci.draw_arc(c, r * 0.6, -2.6, -1.2, 8, hi, w)
		"battery":
			ci.draw_rect(Rect2(c + Vector2(-0.2 * r, -r), Vector2(0.4 * r, 0.3 * r)), INK)
			ci.draw_rect(Rect2(c + Vector2(-0.55 * r, -0.75 * r), Vector2(1.1 * r, 1.7 * r)), col)
			ci.draw_rect(Rect2(c + Vector2(-0.55 * r, 0.2 * r), Vector2(1.1 * r, 0.75 * r)), col.darkened(0.3))
			ci.draw_rect(Rect2(c + Vector2(-0.55 * r, -0.75 * r), Vector2(1.1 * r, 1.7 * r)), INK, false, w)
		"eye":
			poly(ci, PackedVector2Array([c + Vector2(-r, 0), c + Vector2(-0.4 * r, -0.65 * r), c + Vector2(0.4 * r, -0.65 * r),
				c + Vector2(r, 0), c + Vector2(0.4 * r, 0.65 * r), c + Vector2(-0.4 * r, 0.65 * r)]), col, w)
			disc(ci, c, r * 0.38, INK, 0.0)
			ci.draw_circle(c + Vector2(-0.1, -0.12) * r, r * 0.12, Color.WHITE)
		"drone":
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				ci.draw_line(c, c + d * r * 0.62, INK, w * 1.4)
				disc(ci, c + d * r * 0.62, r * 0.32, Color(1, 1, 1, 0.85), w * 0.8)
			disc(ci, c, r * 0.42, col, w)
		"square":
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), col)
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), INK, false, w)
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.35, Vector2(r, r) * 0.7), INK, false, w)
		"star":
			poly(ci, ring(c, 5, r, r * 0.45, -PI / 2), col, w)
		_:
			disc(ci, c, r, col, w)


## Kalınlığı olan ürün (cevher yığınları, bant üstü ürünler)
static func draw_item3d(ci: CanvasItem, c: Vector2, id: String, sz: float, h: float) -> void:
	ci.draw_circle(c + Vector2(h * 0.6, h * 0.5), sz * 0.36, SHADOW)
	draw_item(ci, c + Vector2(0, h * 0.5), id, sz, 0.4)
	draw_item(ci, c - Vector2(0, h * 0.5), id, sz)


# ================= Bant =================

static func belt_point(c: Vector2, T: float, r: int, cin: int, f: float) -> Vector2:
	if cin == r or cin == (r + 2) % 4:
		return c + DIRS[r] * (f - 0.5) * T
	var entry: Vector2 = c - DIRS[cin] * T * 0.5
	var exitp: Vector2 = c + DIRS[r] * T * 0.5
	var pivot: Vector2 = c + (DIRS[r] - DIRS[cin]) * T * 0.5
	var a0 := (entry - pivot).angle()
	var a1 := (exitp - pivot).angle()
	return pivot + Vector2.from_angle(lerp_angle(a0, a1, f)) * T * 0.5


static func draw_belt(ci: CanvasItem, c: Vector2, T: float, r: int, cin: int, time: float, speed: float, alpha := 1.0) -> void:
	var H := T * 0.12
	var base := Color("4a3f80", alpha)
	var side := Color("2b2350", alpha)
	var rail := Color("8d86b5", alpha)
	var ink := Color(INK, alpha)
	var chev := Color("ffcc33", alpha)
	var w := maxf(2.0, T * 0.06)
	var straight := cin == r or cin == (r + 2) % 4
	var top := c - Vector2(0, H)
	if straight:
		var horiz := r % 2 == 0
		var g := Rect2(c - Vector2(T * 0.5, T * 0.42), Vector2(T, T * 0.84)) if horiz else Rect2(c - Vector2(T * 0.42, T * 0.5), Vector2(T * 0.84, T))
		ci.draw_rect(Rect2(g.position + Vector2(H * 0.6, H * 0.6), g.size), Color(SHADOW, SHADOW.a * alpha))
		ci.draw_rect(Rect2(g.position.x, g.end.y - H, g.size.x, H), side)
		var tr := Rect2(g.position - Vector2(0, H), g.size)
		ci.draw_rect(tr, base)
		if horiz:
			ci.draw_rect(Rect2(tr.position, Vector2(T, T * 0.09)), rail)
			ci.draw_rect(Rect2(tr.position + Vector2(0, tr.size.y - T * 0.09), Vector2(T, T * 0.09)), rail)
			ci.draw_line(tr.position, tr.position + Vector2(T, 0), ink, w)
			ci.draw_line(tr.position + Vector2(0, tr.size.y), tr.end, ink, w)
			ci.draw_line(Vector2(g.position.x, g.end.y), g.end, ink, w)
		else:
			ci.draw_rect(Rect2(tr.position, Vector2(T * 0.09, T)), rail)
			ci.draw_rect(Rect2(tr.position + Vector2(tr.size.x - T * 0.09, 0), Vector2(T * 0.09, T)), rail)
			ci.draw_line(tr.position, tr.position + Vector2(0, T), ink, w)
			ci.draw_line(tr.position + Vector2(tr.size.x, 0), tr.end, ink, w)
	else:
		var pivot: Vector2 = c + (DIRS[r] - DIRS[cin]) * T * 0.5
		var entry: Vector2 = c - DIRS[cin] * T * 0.5
		var exitp: Vector2 = c + DIRS[r] * T * 0.5
		var a0 := (entry - pivot).angle()
		var a1 := a0 + angle_difference(a0, (exitp - pivot).angle())
		var lo := minf(a0, a1)
		var hi := maxf(a0, a1)
		ci.draw_arc(pivot + Vector2(H * 0.6, H * 0.6), T * 0.5, lo, hi, 10, Color(SHADOW, SHADOW.a * alpha), T * 0.84)
		ci.draw_arc(pivot, T * 0.5, lo, hi, 10, side, T * 0.84)
		var pt := pivot - Vector2(0, H)
		ci.draw_arc(pt, T * 0.5, lo, hi, 10, base, T * 0.84)
		ci.draw_arc(pt, T * 0.13, lo, hi, 6, rail, T * 0.09)
		ci.draw_arc(pt, T * 0.87, lo, hi, 10, rail, T * 0.09)
		ci.draw_arc(pt, T * 0.08, lo, hi, 6, ink, w)
		ci.draw_arc(pt, T * 0.92, lo, hi, 12, ink, w)
	for k in 2:
		var f := fposmod(time * speed * 0.5 + k * 0.5, 1.0)
		var p := belt_point(top, T, r, cin, f)
		var p2 := belt_point(top, T, r, cin, minf(1.0, f + 0.05))
		var dir: Vector2 = (p2 - p).normalized() if p2 != p else DIRS[r]
		var nrm := Vector2(-dir.y, dir.x)
		var a := T * 0.12
		ci.draw_polyline(PackedVector2Array([p - dir * a + nrm * a * 1.2, p + dir * a * 0.6, p - dir * a - nrm * a * 1.2]),
			chev, w * 1.1)


# ================= Binalar =================

static func arrow(ci: CanvasItem, tip: Vector2, d: Vector2, s: float, col := INK) -> void:
	var pp := Vector2(-d.y, d.x)
	var base := tip - d * s
	ci.draw_colored_polygon(PackedVector2Array([tip, base + pp * s * 0.75, base - pp * s * 0.75]), col)


## c: kaplanan alanın (zemin) merkezi, T: kare boyu (piksel).
## o: {rec, active, prog, res (kaynak rengi), col, flat}
static func draw_building(ci: CanvasItem, c: Vector2, t: String, r: int, T: float, time: float, o := {}) -> void:
	var n := Data.size_of(t)
	var h := T * n * 0.5
	var w := maxf(2.0, T * 0.06)
	var active: bool = o.get("active", false)
	var d: Vector2 = DIRS[r]
	var pp := Vector2(-d.y, d.x)
	match t:
		"belt":
			draw_belt(ci, c, T, r, o.get("cin", r), time, o.get("speed", 2.0))
		"drill":
			var res_col: Color = o.get("res", Color("9fb4e0"))
			var top := block(ci, Rect2(c - Vector2(h, h) * 0.86, Vector2(h, h) * 1.72), T * 0.16, Color("5b5f8a"), w)
			var tc := top.get_center()
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				ci.draw_circle(tc + q * h * 0.6, h * 0.09, Color("ffb627"))
			var top2 := block(ci, Rect2(tc - Vector2(h, h) * 0.5, Vector2(h, h)), T * 0.18, Color("ffb627"), w, Color(0, 0, 0, 0), false)
			var bc := top2.get_center()
			var ang := time * 7.0 if active else 0.0
			poly(ci, ring(bc, 4, h * 0.42, h * 0.16, ang), CREAM, w * 0.8)
			ci.draw_circle(bc, h * 0.1, INK)
			if active:
				for i in 3:
					var ph := fposmod(time * 2.2 + i * 0.33, 1.0)
					var dv := Vector2.from_angle(i * 2.1 + floorf(time * 2.2 + i * 0.33) * 1.7)
					ci.draw_circle(c + dv * h * (0.5 + ph * 0.5) - Vector2(0, ph * h * 0.6), h * 0.1 * (1.0 - ph), res_col)
			arrow(ci, c + d * h * 1.05 - Vector2(0, T * 0.08), d, h * 0.3)
		"splitter":
			var top := block(ci, Rect2(c - Vector2(h, h) * 0.84, Vector2(h, h) * 1.68), T * 0.2, Color("ff7eb6"), w)
			var tc := top.get_center()
			for dd in [d, pp, -pp]:
				ci.draw_line(tc, tc + dd * h * 0.5, CREAM, w * 1.3)
				arrow(ci, tc + dd * h * 0.78, dd, h * 0.28, CREAM)
			disc(ci, tc, h * 0.2, CREAM, w)
			if o.has("item"):
				draw_item(ci, tc, o["item"], T * 0.38)
		"tunnel":
			var top := block(ci, Rect2(c - Vector2(h, h) * 0.86, Vector2(h, h) * 1.72), T * 0.32, Color("a1887f"), w)
			var tc := top.get_center()
			for i in 2:
				ci.draw_line(top.position + Vector2(0, top.size.y * (0.33 + i * 0.33)), top.position + Vector2(top.size.x, top.size.y * (0.33 + i * 0.33)), Color("8d6e63"), w * 0.7)
			ci.draw_set_transform(tc, r * PI / 2)
			ci.draw_circle(Vector2(h * 0.05, 0), h * 0.45, INK)
			ci.draw_rect(Rect2(h * 0.05, -h * 0.45, h * 0.8, h * 0.9), INK)
			ci.draw_set_transform(Vector2.ZERO)
			arrow(ci, tc + d * h * 0.4, d, h * 0.28, Color("ffcc33"))
		"pan":
			for i in 4:
				arrow(ci, c + DIRS[i] * h * 0.95, DIRS[i], h * 0.36, o.get("col", INK))
			ci.draw_circle(c, h * 0.2, o.get("col", INK))
		"delete":
			ci.draw_line(c - Vector2(h, h) * 0.6, c + Vector2(h, h) * 0.6, Color("ff4d6d"), w * 2.6)
			ci.draw_line(c + Vector2(-h, h) * 0.6, c + Vector2(h, -h) * 0.6, Color("ff4d6d"), w * 2.6)
		"shop":
			for i in 2:
				for j in 2:
					block(ci, Rect2(c + Vector2(-h * 0.8 + i * h * 0.85, -h * 0.6 + j * h * 0.8), Vector2(h * 0.7, h * 0.55)), h * 0.2,
						[Color("ff5e5b"), Color("2ec4b6"), Color("b15eff"), Color("ffcc33")][i * 2 + j], w * 0.8, Color(0, 0, 0, 0), false)
		"template":
			ci.draw_rect(Rect2(c - Vector2(h, h) * 0.75, Vector2(h, h) * 1.5), Color("4de1ff"), false, w * 1.4)
			for i in 3:
				ci.draw_rect(Rect2(c + Vector2(-h * 0.55 + i * h * 0.38, -h * 0.2), Vector2(h * 0.3, h * 0.3)), Color("4de1ff"))
			ci.draw_line(c + Vector2(-h * 0.5, h * 0.45), c + Vector2(h * 0.5, h * 0.45), Color("4de1ff"), w)
		_:
			_machine(ci, c, t, r, T, h, w, time, o)


static func _machine(ci: CanvasItem, c: Vector2, t: String, r: int, T: float, h: float, w: float, time: float, o: Dictionary) -> void:
	var col := Color(Data.BUILDINGS.get(t, {"color": "8a8478"})["color"])
	var active: bool = o.get("active", false)
	var d: Vector2 = DIRS[r]
	var hh := h * 0.9
	var H := T * Data.height_of(t)
	var g := Rect2(c - Vector2(hh, hh), Vector2(hh, hh) * 2)
	# çıkış okları (zeminde, ön yüzdeki her kare için)
	var n := Data.size_of(t)
	var pp := Vector2(-d.y, d.x)
	for i in n:
		var off := (i - (n - 1) * 0.5) * T
		arrow(ci, c + d * (h + T * 0.22) + pp * off, d, T * 0.2, Color(INK, 0.75))
	var top := block(ci, g, H, col, w)
	var tc := top.get_center()
	var front := Rect2(g.position.x, g.end.y - H, g.size.x, H)
	match t:
		"furnace":
			# ön yüzde tuğla + ağız
			for y in 2:
				for x in 5:
					ci.draw_rect(Rect2(front.position + Vector2(x * front.size.x / 5 + (y % 2) * 6 + 2, y * front.size.y / 2 + 2),
						Vector2(front.size.x / 5 - 6, front.size.y / 2 - 4)), col.darkened(0.42))
			var glow := Color("ffcc33").lerp(Color("ff7b39"), 0.5 + 0.5 * sin(time * 9.0)) if active else Color("4a2a2a")
			var m := Rect2(front.get_center() - Vector2(hh * 0.4, front.size.y * 0.42), Vector2(hh * 0.8, front.size.y * 0.84))
			ci.draw_rect(m, INK)
			ci.draw_rect(m.grow(-w), glow)
			# üstte kubbe benzeri ocak + baca
			disc(ci, tc + Vector2(-hh * 0.2, hh * 0.1), hh * 0.5, col.lightened(0.15), w)
			disc(ci, tc + Vector2(-hh * 0.2, hh * 0.1), hh * 0.22, glow, w * 0.7)
			var chg := Rect2(top.position + Vector2(hh * 1.25, hh * 0.2), Vector2(hh * 0.45, hh * 0.45))
			var cht := block(ci, chg, H * 0.6, Color("7a3b3b"), w, Color(0, 0, 0, 0), false)
			ci.draw_rect(cht.grow(-w * 1.5), INK)
			if active:
				_smoke(ci, cht.get_center(), hh, time)
		"workshop":
			# testere dişli çatı
			for i in 3:
				var x0 := top.position.x + i * top.size.x / 3
				poly(ci, PackedVector2Array([Vector2(x0, top.end.y - w), Vector2(x0 + top.size.x / 3, top.end.y - w),
					Vector2(x0 + top.size.x / 3, top.position.y + top.size.y * 0.35)]), col.lightened(0.2), w * 0.7)
				ci.draw_line(Vector2(x0 + top.size.x / 3 - w, top.position.y + top.size.y * 0.4), Vector2(x0 + top.size.x / 3 - w, top.end.y - w), Color("8ff4ff"), w * 1.5)
			var ga := time * 2.2 if active else 0.3
			var gc := tc + Vector2(-hh * 0.1, -hh * 0.35)
			ci.draw_circle(gc + Vector2(4, 6), hh * 0.5, SHADOW)
			poly(ci, gear_pts(gc, 9, hh * 0.52, ga), CREAM, w)
			disc(ci, gc, hh * 0.16, col, w)
			ci.draw_rect(Rect2(front.get_center() - Vector2(hh * 0.35, front.size.y * 0.4), Vector2(hh * 0.7, front.size.y * 0.8)), INK)
		"assembler":
			var win := Rect2(top.position + top.size * 0.12, top.size * 0.76)
			box(ci, win, Color("2b2350"), w, false)
			for i in 3:
				ci.draw_line(win.position + Vector2(0, win.size.y * (i + 1) / 4), win.position + Vector2(win.size.x, win.size.y * (i + 1) / 4), Color("4a3f80"), w)
			var sw := sin(time * 4.0) if active else 0.0
			var base := win.position + Vector2(win.size.x * 0.5, win.size.y * 0.8)
			var j1 := base + Vector2.from_angle(-PI / 2 + sw * 0.6) * hh * 0.5 - Vector2(0, H * 0.3)
			var j2 := j1 + Vector2.from_angle(-sw * 1.2) * hh * 0.42
			ci.draw_line(base, j1, INK, w * 3.2)
			ci.draw_line(base, j1, Color("ffcc33"), w * 1.8)
			ci.draw_line(j1, j2, INK, w * 2.8)
			ci.draw_line(j1, j2, Color("ffcc33"), w * 1.5)
			disc(ci, base, hh * 0.13, CREAM, w * 0.6)
			disc(ci, j1, hh * 0.1, CREAM, w * 0.6)
			disc(ci, j2, hh * 0.09, Color("ff5e9c"), w * 0.6)
			if active and fposmod(time * 4.0, 1.0) < 0.3:
				ci.draw_circle(j2, hh * 0.2, Color(1, 1, 0.6, 0.6))
		"factory":
			# ön yüzde ikaz şeritleri ve kapı
			for i in 8:
				var x := front.position.x + i * front.size.x / 8
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, front.position.y), Vector2(x + front.size.x / 16, front.position.y),
					Vector2(x + front.size.x / 16 - 6, front.end.y), Vector2(x - 6, front.end.y)]), INK)
			var door := Rect2(front.get_center() - Vector2(hh * 0.35, front.size.y * 0.5), Vector2(hh * 0.7, front.size.y))
			ci.draw_rect(door, Color("2b2350"))
			ci.draw_rect(door, INK, false, w)
			# üstte iki baca + çatı penceresi
			box(ci, Rect2(top.position + Vector2(hh * 0.15, hh * 0.85), Vector2(hh * 1.1, hh * 0.8)), Color("8ff4ff"), w, false)
			for k in 2:
				var chg := Rect2(top.position + Vector2(hh * (1.35 + k * 0.0), hh * (0.2 + k * 0.85)), Vector2(hh * 0.45, hh * 0.45))
				var cht := block(ci, chg, H * 0.7, Color("8a8aa3"), w, Color(0, 0, 0, 0), false)
				ci.draw_rect(cht.grow(-w * 1.5), INK)
				if active:
					_smoke(ci, cht.get_center(), hh, time + k * 0.4)
	# tarif rozeti
	var rec: String = o.get("rec", "")
	if rec != "":
		var bc := top.position + Vector2(hh * 0.42, hh * 0.42)
		disc(ci, bc, hh * 0.34, CREAM, w)
		draw_item(ci, bc, rec, hh * 0.46)
	# ilerleme çubuğu (ön yüzün üstünde)
	var prog: float = o.get("prog", 0.0)
	if active and prog > 0.0:
		var pb := Rect2(top.position + Vector2(hh * 0.15, top.size.y - hh * 0.2), Vector2(top.size.x - hh * 0.3, hh * 0.12))
		ci.draw_rect(pb, INK)
		ci.draw_rect(Rect2(pb.position, Vector2(pb.size.x * prog, pb.size.y)), Color("7dff8a"))


static func _smoke(ci: CanvasItem, p: Vector2, hh: float, time: float) -> void:
	for i in 3:
		var ph := fposmod(time * 0.8 + i / 3.0, 1.0)
		var q := p + Vector2(sin(ph * 5.0 + i) * hh * 0.12 + ph * hh * 0.3, -ph * hh * 1.1)
		ci.draw_circle(q, hh * (0.1 + ph * 0.2), Color(0.97, 0.95, 1.0, 0.8 * (1.0 - ph)))


# ================= Arazi süsleri =================

static func draw_decor(ci: CanvasItem, o: Vector2, T: float, kind: int, seed: int) -> void:
	var j := Vector2(float(seed % 7) - 3.0, float((seed >> 3) % 7) - 3.0) * T * 0.03
	var c := o + Vector2(T, T) * 0.5 + j
	var w := maxf(2.0, T * 0.05)
	match kind:
		1: # ağaç: gövde + iki kat yaprak
			var big := 1.0 + float(seed % 3) * 0.1
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-T * 0.1, T * 0.3), c + Vector2(T * 0.55, T * 0.05) * big,
				c + Vector2(T * 0.6, T * 0.3) * big, c + Vector2(T * 0.1, T * 0.42)]), SHADOW)
			ci.draw_rect(Rect2(c + Vector2(-T * 0.07, -T * 0.05), Vector2(T * 0.14, T * 0.38)), Color("6d4c41"))
			ci.draw_rect(Rect2(c + Vector2(-T * 0.07, -T * 0.05), Vector2(T * 0.14, T * 0.38)), INK, false, w * 0.8)
			disc(ci, c + Vector2(0, -T * 0.12), T * 0.4 * big, Color("2f8a3e"), w)
			disc(ci, c + Vector2(-T * 0.02, -T * 0.32), T * 0.3 * big, Color("49b24f"), w)
			ci.draw_circle(c + Vector2(-T * 0.12, -T * 0.42), T * 0.1 * big, Color("7fd96a"))
		2: # çalı
			ci.draw_circle(c + Vector2(T * 0.08, T * 0.18), T * 0.28, SHADOW)
			disc(ci, c + Vector2(-T * 0.12, 0), T * 0.2, Color("3f9b48"), w * 0.8)
			disc(ci, c + Vector2(T * 0.12, T * 0.03), T * 0.18, Color("4fae4a"), w * 0.8)
			ci.draw_circle(c + Vector2(-T * 0.16, -T * 0.06), T * 0.06, Color("ff5e9c"))
			ci.draw_circle(c + Vector2(T * 0.1, -T * 0.04), T * 0.05, Color("fff3d6"))
		3: # çiçek
			var cols := [Color("ffffff"), Color("ffd23f"), Color("ff7eb6")]
			for i in 3:
				var q := c + Vector2(cos(i * 2.2 + seed), sin(i * 2.2 + seed)) * T * 0.22
				ci.draw_circle(q, T * 0.07, cols[(seed + i) % 3])
				ci.draw_circle(q, T * 0.025, Color("ff9f1c"))
		4: # kaya
			ci.draw_circle(c + Vector2(T * 0.08, T * 0.14), T * 0.24, SHADOW)
			poly(ci, PackedVector2Array([c + Vector2(-T * 0.24, T * 0.14), c + Vector2(-T * 0.2, -T * 0.02),
				c + Vector2(T * 0.22, -T * 0.02), c + Vector2(T * 0.26, T * 0.14)]), Color("8f89a6"), w * 0.8)
			poly(ci, PackedVector2Array([c + Vector2(-T * 0.2, -T * 0.02), c + Vector2(-T * 0.1, -T * 0.18),
				c + Vector2(T * 0.16, -T * 0.16), c + Vector2(T * 0.22, -T * 0.02)]), Color("c9c4da"), w * 0.8)
