class_name LevelBadge
extends Control
## Seviye rozeti: koyu daire, TP oranı kadar pirinç halka, ortada seviye numarası.

var level := 1
var frac := 0.0


func _init(sz := 44.0) -> void:
	custom_minimum_size = Vector2(sz, sz)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_value(lv: int, f: float) -> void:
	if lv != level or absf(f - frac) > 0.004:
		level = lv
		frac = f
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var r := s * 0.5 - s * 0.06
	draw_circle(c, r, Color("1c1e21"))
	draw_arc(c, r, 0, TAU, 40, Color("3a3d41"), s * 0.1, true)
	if frac > 0.0:
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * frac, 40, Color("d4a73a"), s * 0.1, true)
	var f := get_theme_default_font()
	var fs := int(s * (0.42 if level < 100 else 0.34))
	var txt := str(level)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(c.x - w * 0.5, c.y + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f2f0eb"))
