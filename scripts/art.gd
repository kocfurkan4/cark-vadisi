class_name Art
## Ürün, bant ve bina çizimleri (poster tarzı: canlı renk, kalın mürekkep kontur, gölge).

const INK := Color("1b1433")
const CREAM := Color("fff3d6")
const SHADOW := Color(0.05, 0.03, 0.12, 0.35)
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


static func gear_pts(c: Vector2, teeth: int, r: float, a0: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in teeth:
		var a := a0 + TAU * i / teeth
		var s := TAU / teeth
		pts.append(c + Vector2.from_angle(a - s * 0.32) * r * 0.78)
		pts.append(c + Vector2.from_angle(a - s * 0.18) * r)
		pts.append(c + Vector2.from_angle(a + s * 0.18) * r)
		pts.append(c + Vector2.from_angle(a + s * 0.32) * r * 0.78)
	return pts


static func box(ci: CanvasItem, r: Rect2, col: Color, w: float, shadow := true) -> void:
	if shadow:
		ci.draw_rect(Rect2(r.position + Vector2(w, w) * 1.6, r.size), SHADOW)
	ci.draw_rect(r, col)
	if w > 0.0:
		ci.draw_rect(r, INK, false, w)


# ================= Ürünler =================

static func draw_item(ci: CanvasItem, c: Vector2, id: String, sz: float) -> void:
	if not Data.ITEMS.has(id):
		return
	var it: Dictionary = Data.ITEMS[id]
	var col := Color(it["color"])
	var r := sz * 0.5
	var w := maxf(1.5, sz * 0.09)
	var hi := Color(1, 1, 1, 0.65)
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
			ci.draw_arc(c, r * 0.6, -2.6, -1.2, 8, Color(1, 1, 1, 0.9), w)
		"battery":
			ci.draw_rect(Rect2(c + Vector2(-0.2 * r, -r), Vector2(0.4 * r, 0.3 * r)), INK)
			box(ci, Rect2(c + Vector2(-0.55 * r, -0.75 * r), Vector2(1.1 * r, 1.7 * r)), col, w, false)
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
			box(ci, Rect2(c - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), col, w, false)
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.35, Vector2(r, r) * 0.7), INK, false, w)
		"star":
			poly(ci, ring(c, 5, r, r * 0.45, -PI / 2), col, w)
		_:
			disc(ci, c, r, col, w)


# ================= Bant =================

## cin: ürünün banda girerken hareket yönü. r'ye eşitse düz, dikse kıvrım.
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
	var base := Color("4a3f80", alpha)
	var rail := Color("2b2350", alpha)
	var chev := Color("ffcc33", alpha)
	var w := maxf(2.0, T * 0.06)
	var straight := cin == r or cin == (r + 2) % 4
	if straight:
		ci.draw_set_transform(c, r * PI / 2)
		ci.draw_rect(Rect2(-T * 0.5, -T * 0.42, T, T * 0.84), base)
		ci.draw_rect(Rect2(-T * 0.5, -T * 0.42, T, T * 0.1), rail)
		ci.draw_rect(Rect2(-T * 0.5, T * 0.32, T, T * 0.1), rail)
		ci.draw_line(Vector2(-T * 0.5, -T * 0.42), Vector2(T * 0.5, -T * 0.42), Color(INK, alpha), w)
		ci.draw_line(Vector2(-T * 0.5, T * 0.42), Vector2(T * 0.5, T * 0.42), Color(INK, alpha), w)
		ci.draw_set_transform(Vector2.ZERO)
	else:
		var pivot: Vector2 = c + (DIRS[r] - DIRS[cin]) * T * 0.5
		var entry: Vector2 = c - DIRS[cin] * T * 0.5
		var exitp: Vector2 = c + DIRS[r] * T * 0.5
		var a0 := (entry - pivot).angle()
		var a1 := a0 + angle_difference(a0, (exitp - pivot).angle())
		var lo := minf(a0, a1)
		var hi := maxf(a0, a1)
		ci.draw_arc(pivot, T * 0.5, lo, hi, 10, base, T * 0.84)
		ci.draw_arc(pivot, T * 0.13, lo, hi, 6, rail, T * 0.1)
		ci.draw_arc(pivot, T * 0.87, lo, hi, 10, rail, T * 0.1)
		ci.draw_arc(pivot, T * 0.08, lo, hi, 6, Color(INK, alpha), w)
		ci.draw_arc(pivot, T * 0.92, lo, hi, 12, Color(INK, alpha), w)
	# akan oklar
	for k in 2:
		var f := fposmod(time * speed * 0.5 + k * 0.5, 1.0)
		var p := belt_point(c, T, r, cin, f)
		var p2 := belt_point(c, T, r, cin, minf(1.0, f + 0.05))
		var dir: Vector2 = (p2 - p).normalized() if p2 != p else DIRS[r]
		var nrm := Vector2(-dir.y, dir.x)
		var a := T * 0.14
		ci.draw_polyline(PackedVector2Array([p - dir * a + nrm * a * 1.3, p + dir * a * 0.6, p - dir * a - nrm * a * 1.3]),
			chev, w * 1.2)


# ================= Binalar =================

static func arrow(ci: CanvasItem, tip: Vector2, d: Vector2, s: float, col := INK) -> void:
	var pp := Vector2(-d.y, d.x)
	var base := tip - d * s
	ci.draw_colored_polygon(PackedVector2Array([tip, base + pp * s * 0.75, base - pp * s * 0.75]), col)


## c: kaplanan alanın merkezi, T: kare boyu (piksel).
## o: {rec, active, prog, res (kaynak rengi), alpha}
static func draw_building(ci: CanvasItem, c: Vector2, t: String, r: int, T: float, time: float, o := {}) -> void:
	var n := Data.size_of(t)
	var h := T * n * 0.5
	var w := maxf(2.0, T * 0.065)
	var active: bool = o.get("active", false)
	var d: Vector2 = DIRS[r]
	var pp := Vector2(-d.y, d.x)
	match t:
		"belt":
			draw_belt(ci, c, T, r, o.get("cin", r), time, o.get("speed", 2.0))
		"drill":
			var res_col: Color = o.get("res", Color("9fb4e0"))
			box(ci, Rect2(c - Vector2(h, h) * 0.9, Vector2(h, h) * 1.8), Color("5b5f8a"), w)
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				ci.draw_circle(c + q * h * 0.62, h * 0.1, Color("ffb627"))
			var ang := time * 7.0 if active else 0.0
			poly(ci, ring(c, 4, h * 0.62, h * 0.26, ang), Color("ffb627"), w)
			disc(ci, c, h * 0.2, CREAM, w * 0.8)
			if active:
				for i in 3:
					var ph := fposmod(time * 2.2 + i * 0.33, 1.0)
					var dv := Vector2.from_angle(i * 2.1 + floorf(time * 2.2 + i * 0.33) * 1.7)
					ci.draw_circle(c + dv * h * (0.3 + ph * 0.6), h * 0.1 * (1.0 - ph), res_col)
			arrow(ci, c + d * h * 1.02, d, h * 0.32)
		"splitter":
			box(ci, Rect2(c - Vector2(h, h) * 0.86, Vector2(h, h) * 1.72), Color("ff7eb6"), w)
			for dd in [d, pp, -pp]:
				ci.draw_line(c, c + dd * h * 0.55, CREAM, w * 1.4)
				arrow(ci, c + dd * h * 0.82, dd, h * 0.3, CREAM)
			disc(ci, c, h * 0.22, CREAM, w)
		"tunnel":
			box(ci, Rect2(c - Vector2(h, h) * 0.86, Vector2(h, h) * 1.72), Color("8d6e63"), w)
			for i in 3:
				ci.draw_line(c + Vector2(-h * 0.86, -h * 0.3 + i * h * 0.45), c + Vector2(h * 0.86, -h * 0.3 + i * h * 0.45),
					Color("6d4c41"), w * 0.7)
			ci.draw_set_transform(c, r * PI / 2)
			ci.draw_circle(Vector2(h * 0.1, 0), h * 0.5, INK)
			ci.draw_rect(Rect2(h * 0.1, -h * 0.5, h * 0.78, h), INK)
			ci.draw_set_transform(Vector2.ZERO)
			arrow(ci, c + d * h * 0.45, d, h * 0.3, Color("ffcc33"))
		"pan":
			for i in 4:
				arrow(ci, c + DIRS[i] * h * 0.95, DIRS[i], h * 0.36, o.get("col", INK))
			ci.draw_circle(c, h * 0.2, o.get("col", INK))
		"delete":
			ci.draw_line(c - Vector2(h, h) * 0.6, c + Vector2(h, h) * 0.6, Color("ff4d6d"), w * 2.6)
			ci.draw_line(c + Vector2(-h, h) * 0.6, c + Vector2(h, -h) * 0.6, Color("ff4d6d"), w * 2.6)
		_:
			_machine(ci, c, t, r, T, h, w, time, o)


static func _machine(ci: CanvasItem, c: Vector2, t: String, r: int, T: float, h: float, w: float, time: float, o: Dictionary) -> void:
	var col := Color(Data.BUILDINGS[t]["color"])
	var active: bool = o.get("active", false)
	var d: Vector2 = DIRS[r]
	var hh := h * 0.92
	var body := Rect2(c - Vector2(hh, hh), Vector2(hh, hh) * 2)
	box(ci, body, col, w)
	# çatı bandı
	ci.draw_rect(Rect2(body.position + Vector2(w, w) * 0.5, Vector2(body.size.x - w, hh * 0.32)), col.darkened(0.22))
	ci.draw_line(body.position + Vector2(0, hh * 0.32), body.position + Vector2(body.size.x, hh * 0.32), INK, w * 0.8)
	match t:
		"furnace":
			# tuğlalar
			for y in 3:
				for x in 3:
					var bx := body.position + Vector2(hh * (0.2 + x * 0.6 + (y % 2) * 0.3), hh * (0.55 + y * 0.42))
					ci.draw_rect(Rect2(bx, Vector2(hh * 0.45, hh * 0.28)), col.darkened(0.12))
			# baca + duman
			var ch := body.position + Vector2(hh * 1.35, -hh * 0.35)
			box(ci, Rect2(ch, Vector2(hh * 0.36, hh * 0.6)), Color("7a3b3b"), w, false)
			if active:
				_smoke(ci, ch + Vector2(hh * 0.18, -hh * 0.05), hh, time)
			# ağız
			var glow := Color("ffcc33").lerp(Color("ff7b39"), 0.5 + 0.5 * sin(time * 9.0)) if active else Color("4a2a2a")
			var m := c + Vector2(0, hh * 0.25)
			ci.draw_circle(m, hh * 0.42, INK)
			ci.draw_circle(m, hh * 0.42 - w, glow)
			ci.draw_rect(Rect2(m + Vector2(-hh * 0.42 + w, 0), Vector2(hh * 0.84 - 2 * w, hh * 0.42 - w)), glow)
			ci.draw_line(m + Vector2(-hh * 0.42, hh * 0.42), m + Vector2(hh * 0.42, hh * 0.42), INK, w)
		"workshop":
			var ga := time * 2.2 if active else 0.3
			poly(ci, gear_pts(c + Vector2(-hh * 0.22, hh * 0.2), 9, hh * 0.58, ga), CREAM, w)
			disc(ci, c + Vector2(-hh * 0.22, hh * 0.2), hh * 0.18, col, w)
			poly(ci, gear_pts(c + Vector2(hh * 0.55, hh * 0.62), 7, hh * 0.32, -ga * 1.6), Color("ffcc33"), w)
		"assembler":
			var win := Rect2(c + Vector2(-hh * 0.75, -hh * 0.2), Vector2(hh * 1.5, hh * 0.95))
			box(ci, win, Color("2b2350"), w, false)
			var sw := sin(time * 4.0) if active else 0.0
			var base := win.position + Vector2(win.size.x * 0.5, win.size.y - w)
			var j1 := base + Vector2.from_angle(-PI / 2 + sw * 0.6) * hh * 0.45
			var j2 := j1 + Vector2.from_angle(-sw * 1.2) * hh * 0.4
			ci.draw_line(base, j1, Color("ffcc33"), w * 2.2)
			ci.draw_line(j1, j2, Color("ffcc33"), w * 1.8)
			disc(ci, j1, hh * 0.1, CREAM, w * 0.6)
			disc(ci, j2, hh * 0.09, Color("ff5e9c"), w * 0.6)
			if active and fposmod(time * 4.0, 1.0) < 0.3:
				ci.draw_circle(j2, hh * 0.18, Color(1, 1, 0.6, 0.6))
		"factory":
			for i in 6:
				var x := body.position.x + i * hh * 0.34
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, body.position.y + w), Vector2(x + hh * 0.17, body.position.y + w),
					Vector2(x + hh * 0.17 - hh * 0.12, body.position.y + hh * 0.32), Vector2(x - hh * 0.12, body.position.y + hh * 0.32)]), INK)
			for k in 2:
				var ch := body.position + Vector2(hh * (0.25 + k * 1.05), -hh * 0.4)
				box(ci, Rect2(ch, Vector2(hh * 0.32, hh * 0.6)), Color("8a8aa3"), w, false)
				if active:
					_smoke(ci, ch + Vector2(hh * 0.16, -hh * 0.05), hh, time + k * 0.4)
			var dr := Rect2(c + Vector2(-hh * 0.5, hh * 0.1), Vector2(hh, hh * 0.8))
			box(ci, dr, Color("2b2350"), w, false)
			for i in 3:
				ci.draw_line(dr.position + Vector2(0, (i + 1) * dr.size.y / 4), dr.position + Vector2(dr.size.x, (i + 1) * dr.size.y / 4),
					Color("4a3f80"), w)
	# tarif rozeti
	var rec: String = o.get("rec", "")
	var bc := body.position + Vector2(body.size.x - hh * 0.32, hh * 0.32)
	if rec != "":
		disc(ci, bc, hh * 0.36, CREAM, w)
		draw_item(ci, bc, rec, hh * 0.48)
	# ilerleme çubuğu
	var prog: float = o.get("prog", 0.0)
	if active and prog > 0.0:
		var pb := Rect2(body.position + Vector2(hh * 0.15, body.size.y - hh * 0.22), Vector2(body.size.x - hh * 0.3, hh * 0.12))
		ci.draw_rect(pb, INK)
		ci.draw_rect(Rect2(pb.position, Vector2(pb.size.x * prog, pb.size.y)), Color("7dff8a"))
	# çıkış okları (ön yüzdeki her kare için)
	var n := Data.size_of(t)
	var pp := Vector2(-d.y, d.x)
	for i in n:
		var off := (i - (n - 1) * 0.5) * T
		arrow(ci, c + d * (hh + T * 0.12) + pp * off, d, T * 0.2)


static func _smoke(ci: CanvasItem, p: Vector2, hh: float, time: float) -> void:
	for i in 3:
		var ph := fposmod(time * 0.8 + i / 3.0, 1.0)
		var q := p + Vector2(sin(ph * 5.0 + i) * hh * 0.12, -ph * hh * 0.9)
		ci.draw_circle(q, hh * (0.1 + ph * 0.18), Color(0.95, 0.93, 1.0, 0.75 * (1.0 - ph)))


# ================= Arazi süsleri =================

static func draw_decor(ci: CanvasItem, o: Vector2, T: float, kind: int, seed: int) -> void:
	var j := Vector2(float(seed % 7) - 3.0, float((seed >> 3) % 7) - 3.0) * T * 0.03
	var c := o + Vector2(T, T) * 0.5 + j
	match kind:
		1: # ağaç
			ci.draw_circle(c + Vector2(T * 0.1, T * 0.24), T * 0.36, SHADOW)
			ci.draw_rect(Rect2(c + Vector2(-T * 0.06, T * 0.05), Vector2(T * 0.12, T * 0.3)), Color("6d4c41"))
			disc(ci, c + Vector2(0, -T * 0.05), T * 0.38, Color("3f9b48"), maxf(2.0, T * 0.05))
			ci.draw_circle(c + Vector2(-T * 0.1, -T * 0.15), T * 0.16, Color("6ccf5f"))
		2: # çalı
			disc(ci, c + Vector2(-T * 0.12, T * 0.05), T * 0.2, Color("4fae4a"), maxf(1.5, T * 0.04))
			disc(ci, c + Vector2(T * 0.12, T * 0.08), T * 0.18, Color("4fae4a"), maxf(1.5, T * 0.04))
			ci.draw_circle(c + Vector2(-T * 0.16, 0), T * 0.06, Color("ff5e9c"))
		3: # çiçek
			var cols := [Color("ffffff"), Color("ffd23f"), Color("ff7eb6")]
			for i in 3:
				var q := c + Vector2(cos(i * 2.2 + seed), sin(i * 2.2 + seed)) * T * 0.22
				ci.draw_circle(q, T * 0.07, cols[(seed + i) % 3])
				ci.draw_circle(q, T * 0.025, Color("ff9f1c"))
		4: # taş
			poly(ci, PackedVector2Array([c + Vector2(-T * 0.22, T * 0.12), c + Vector2(-T * 0.1, -T * 0.12),
				c + Vector2(T * 0.18, -T * 0.08), c + Vector2(T * 0.24, T * 0.14)]), Color("b8b3c9"), maxf(1.5, T * 0.04))
