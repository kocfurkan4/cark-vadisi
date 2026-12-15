class_name Confetti
extends Control
## Sipariş tamamlanınca düşen renkli kâğıtlar.

var t := 0.0
var parts := []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var cols := [Color("d4a73a"), Color("f2f0eb"), Color("b46d3c"), Color("8a9096"), Color("76a062"), Color("e2c98a")]
	for i in 90:
		parts.append({"x": randf(), "y": -randf() * 0.4, "vx": randf_range(-0.08, 0.08), "vy": randf_range(0.25, 0.5),
			"r": randf() * TAU, "vr": randf_range(-8, 8), "c": cols[i % cols.size()], "s": randf_range(8, 16)})


func _process(delta: float) -> void:
	t += delta
	for p in parts:
		p["x"] += p["vx"] * delta
		p["y"] += p["vy"] * delta
		p["r"] += p["vr"] * delta
	queue_redraw()
	if t > 3.2:
		queue_free()


func _draw() -> void:
	for p in parts:
		draw_set_transform(Vector2(p["x"] * size.x, p["y"] * size.y), p["r"])
		draw_rect(Rect2(-p["s"] * 0.5, -p["s"] * 0.3, p["s"], p["s"] * 0.6), p["c"])
	draw_set_transform(Vector2.ZERO)
