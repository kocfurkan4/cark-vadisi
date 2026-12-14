class_name Glyph
extends Control
## Arayüz simgeleri: araştırma şişesi, menü, geri al.

var kind := ""


func _init(k := "") -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var ink := Art.INK
	var w := s * 0.09
	match kind:
		"flask":
			var pts := PackedVector2Array([c + Vector2(-0.14, -0.45) * s, c + Vector2(0.14, -0.45) * s,
				c + Vector2(0.14, -0.1) * s, c + Vector2(0.42, 0.42) * s, c + Vector2(-0.42, 0.42) * s,
				c + Vector2(-0.14, -0.1) * s])
			Art.poly(self, pts, Color("fff3d6"), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.27, 0.15) * s, c + Vector2(0.27, 0.15) * s,
				c + Vector2(0.38, 0.37) * s, c + Vector2(-0.38, 0.37) * s]), Color("ff5e9c"))
			draw_circle(c + Vector2(0.05, 0.05) * s, s * 0.05, Color("7dff8a"))
			draw_circle(c + Vector2(-0.06, -0.15) * s, s * 0.035, Color("7dff8a"))
		"menu":
			for i in 3:
				var y := (i - 1) * s * 0.28
				draw_line(c + Vector2(-0.36 * s, y), c + Vector2(0.36 * s, y), ink, w * 1.3)
		"eye":
			Art.poly(self, PackedVector2Array([c + Vector2(-0.45, 0) * s, c + Vector2(-0.18, -0.25) * s, c + Vector2(0.18, -0.25) * s,
				c + Vector2(0.45, 0) * s, c + Vector2(0.18, 0.25) * s, c + Vector2(-0.18, 0.25) * s]), Color("4de1ff"), w)
			draw_circle(c, s * 0.12, ink)
		"gear":
			Art.poly(self, Art.gear_pts(c, 8, s * 0.42, 0.0), Color("c3cff0"), w)
			draw_circle(c, s * 0.12, ink)
		"moon":
			draw_circle(c, s * 0.36, ink)
			draw_circle(c, s * 0.36 - w, Color("fff04d"))
			draw_circle(c + Vector2(0.16, -0.1) * s, s * 0.3, Color("3a2f66"))
		"coin":
			Art.poly(self, Art.gear_pts(c, 10, s * 0.46, 0.2), Color("ffcc33"), w)
			draw_circle(c, s * 0.2, Color("ff9f1c"))
			draw_circle(c, s * 0.08, ink)
		"lock":
			draw_arc(c - Vector2(0, s * 0.08), s * 0.18, PI, TAU, 10, ink, w * 1.2)
			draw_rect(Rect2(c + Vector2(-0.26, -0.08) * s, Vector2(0.52, 0.4) * s), ink)
		"chart":
			for i in 3:
				var hh := s * (0.25 + i * 0.2)
				draw_rect(Rect2(c + Vector2(-0.38 + i * 0.28, 0.38) * s - Vector2(0, hh), Vector2(0.2 * s, hh)), [Color("ff5e9c"), Color("ffcc33"), Color("7dff8a")][i])
				draw_rect(Rect2(c + Vector2(-0.38 + i * 0.28, 0.38) * s - Vector2(0, hh), Vector2(0.2 * s, hh)), ink, false, w * 0.6)
		"undo":
			draw_arc(c + Vector2(0.04, 0.06) * s, s * 0.3, -PI * 0.95, PI * 0.5, 16, ink, w * 1.2)
			var tip := c + Vector2(-0.26, -0.16) * s
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.16, 0.0) * s, tip + Vector2(0.16, -0.1) * s,
				tip + Vector2(0.06, 0.2) * s]), ink)
