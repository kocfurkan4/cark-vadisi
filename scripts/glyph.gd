class_name Glyph
extends Control
## İnce çizgili arayüz simgeleri (krem renk, tek kalınlık).

const CREAM := Color("f2f0eb")
const BRASS := Color("d4a73a")

var kind := ""
var col := CREAM


func _init(k := "", c := CREAM) -> void:
	kind = k
	col = c
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _l(a: Vector2, b: Vector2, w: float) -> void:
	draw_line(a, b, col, w, true)


func _pl(pts: Array, w: float, closed := false) -> void:
	var p := PackedVector2Array(pts)
	if closed:
		p.append(pts[0])
	draw_polyline(p, col, w, true)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var w := maxf(2.0, s * 0.075)
	var P := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * s
	match kind:
		"flask":
			_pl([P.call(-0.1, -0.4), P.call(-0.1, -0.08), P.call(-0.32, 0.36), P.call(0.32, 0.36), P.call(0.1, -0.08), P.call(0.1, -0.4)], w)
			_l(P.call(-0.18, -0.4), P.call(0.18, -0.4), w)
			_l(P.call(-0.2, 0.14), P.call(0.2, 0.14), w * 0.8)
		"menu":
			for i in 3:
				var y := (i - 1) * 0.22
				_l(P.call(-0.32, y), P.call(0.32, y), w)
		"list", "chart":
			for i in 3:
				var y := (i - 1) * 0.25
				_pl([P.call(-0.36, y), P.call(-0.27, y + 0.07), P.call(-0.14, y - 0.08)], w * 0.85)
				_l(P.call(-0.02, y), P.call(0.38, y), w * 0.85)
		"eye":
			_pl([P.call(-0.42, 0), P.call(-0.18, -0.22), P.call(0.18, -0.22), P.call(0.42, 0), P.call(0.18, 0.22), P.call(-0.18, 0.22)], w, true)
			draw_arc(c, s * 0.1, 0, TAU, 16, col, w, true)
		"gear":
			draw_arc(c, s * 0.3, 0, TAU, 24, col, w, true)
			draw_arc(c, s * 0.1, 0, TAU, 16, col, w, true)
			for i in 8:
				var a := i * TAU / 8.0
				_l(c + Vector2(cos(a), sin(a)) * s * 0.3, c + Vector2(cos(a), sin(a)) * s * 0.42, w * 1.2)
		"moon":
			draw_arc(c, s * 0.34, PI * 0.35, PI * 1.85, 24, col, w, true)
			draw_arc(c + Vector2(0.14, -0.1) * s, s * 0.26, PI * 0.45, PI * 1.6, 20, col, w, true)
		"coin":
			draw_circle(c, s * 0.42, BRASS)
			draw_arc(c, s * 0.24, 0, TAU, 20, Color("96701e"), maxf(2.0, s * 0.08), true)
		"lock":
			draw_arc(c - Vector2(0, s * 0.06), s * 0.16, PI, TAU, 12, col, w, true)
			draw_rect(Rect2(c + Vector2(-0.24, -0.06) * s, Vector2(0.48, 0.38) * s), col)
		"cam":
			draw_arc(c, s * 0.32, -PI * 0.1, PI * 1.6, 24, col, w, true)
			var tp := c + Vector2(cos(-PI * 0.1), sin(-PI * 0.1)) * s * 0.32
			_pl([tp + Vector2(-0.12, -0.08) * s, tp, tp + Vector2(0.1, -0.12) * s], w)
			draw_circle(c, s * 0.07, col)
		"undo":
			draw_arc(c + Vector2(0.04, 0.06) * s, s * 0.28, -PI * 0.95, PI * 0.5, 18, col, w, true)
			var tip := c + Vector2(-0.24, -0.04) * s
			_pl([tip + Vector2(-0.04, -0.2) * s, tip, tip + Vector2(0.2, -0.04) * s], w)
		"rot":
			draw_arc(c, s * 0.3, -PI * 0.4, PI * 1.25, 20, col, w, true)
			var tq := c + Vector2(cos(-PI * 0.4), sin(-PI * 0.4)) * s * 0.3
			_pl([tq + Vector2(-0.16, -0.06) * s, tq, tq + Vector2(-0.02, 0.16) * s], w)
		"leaf":
			_pl([P.call(0, 0.4), P.call(0, -0.05)], w)
			_pl([P.call(0, 0.1), P.call(-0.3, -0.05), P.call(-0.28, -0.35), P.call(0, -0.42), P.call(0.28, -0.35), P.call(0.3, -0.05)], w, true)
		"shovel":
			_l(P.call(0.3, -0.38), P.call(-0.05, 0.02), w)
			_l(P.call(0.2, -0.42), P.call(0.38, -0.28), w)
			_pl([P.call(-0.05, 0.02), P.call(-0.3, 0.06), P.call(-0.4, 0.4), P.call(-0.06, 0.3), P.call(0.0, 0.08)], w, true)
		"gift":
			draw_rect(Rect2(c + Vector2(-0.32, -0.08) * s, Vector2(0.64, 0.44) * s), col, false, w)
			draw_rect(Rect2(c + Vector2(-0.38, -0.22) * s, Vector2(0.76, 0.14) * s), col, false, w)
			_l(P.call(0, -0.22), P.call(0, 0.36), w)
			draw_arc(c + Vector2(-0.1, -0.3) * s, s * 0.09, PI * 0.2, PI * 1.9, 12, col, w * 0.85, true)
			draw_arc(c + Vector2(0.1, -0.3) * s, s * 0.09, -PI * 0.9, PI * 0.8, 12, col, w * 0.85, true)
		"bolt":
			_pl([P.call(0.08, -0.42), P.call(-0.2, 0.04), P.call(0.02, 0.04), P.call(-0.08, 0.42), P.call(0.22, -0.06), P.call(0.0, -0.06)], w, true)
		"star":
			var pts := []
			for i in 10:
				var a := -PI * 0.5 + i * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * s * (0.4 if i % 2 == 0 else 0.17))
			_pl(pts, w, true)
		"cal":
			draw_rect(Rect2(c + Vector2(-0.34, -0.26) * s, Vector2(0.68, 0.6) * s), col, false, w)
			_l(P.call(-0.34, -0.08), P.call(0.34, -0.08), w)
			_l(P.call(-0.16, -0.38), P.call(-0.16, -0.18), w)
			_l(P.call(0.16, -0.38), P.call(0.16, -0.18), w)
		"plus":
			_l(P.call(0, -0.3), P.call(0, 0.3), w * 1.4)
			_l(P.call(-0.3, 0), P.call(0.3, 0), w * 1.4)
		"check":
			_pl([P.call(-0.3, 0.0), P.call(-0.08, 0.22), P.call(0.32, -0.22)], w * 1.4)
		"x":
			_l(P.call(-0.24, -0.24), P.call(0.24, 0.24), w)
			_l(P.call(-0.24, 0.24), P.call(0.24, -0.24), w)
		"del":
			_l(P.call(-0.32, -0.22), P.call(0.32, -0.22), w)
			_l(P.call(-0.1, -0.32), P.call(0.1, -0.32), w)
			_pl([P.call(-0.24, -0.22), P.call(-0.18, 0.36), P.call(0.18, 0.36), P.call(0.24, -0.22)], w)
		"copy":
			_pl([P.call(-0.36, -0.18), P.call(0.16, -0.18), P.call(0.16, 0.36), P.call(-0.36, 0.36)], w, true)
			_pl([P.call(-0.16, -0.36), P.call(0.36, -0.36), P.call(0.36, 0.16)], w)
		"up":
			_pl([P.call(-0.26, 0.0), P.call(0.0, -0.28), P.call(0.26, 0.0)], w * 1.2)
			_l(P.call(0, -0.26), P.call(0, 0.32), w * 1.2)
		"back":
			_pl([P.call(0.1, -0.26), P.call(-0.16, 0.0), P.call(0.1, 0.26)], w * 1.2)
