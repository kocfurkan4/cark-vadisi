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
		"undo":
			draw_arc(c + Vector2(0.04, 0.06) * s, s * 0.3, -PI * 0.95, PI * 0.5, 16, ink, w * 1.2)
			var tip := c + Vector2(-0.26, -0.16) * s
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.16, 0.0) * s, tip + Vector2(0.16, -0.1) * s,
				tip + Vector2(0.06, 0.2) * s]), ink)
