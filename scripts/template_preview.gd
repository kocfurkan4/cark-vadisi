class_name TemplatePreview
extends Control
## Şablonun küçük kuşbakışı resmi.

var tp := {}


func _draw() -> void:
	if tp.is_empty():
		return
	var w: int = maxi(1, tp["w"])
	var h: int = maxi(1, tp["h"])
	var s := minf(size.x / w, size.y / h)
	var o := (size - Vector2(w, h) * s) * 0.5
	draw_rect(Rect2(o, Vector2(w, h) * s), Color("e8dcc2"))
	for c in tp["cells"]:
		var n := Data.size_of(c[2])
		var r := Rect2(o + Vector2(c[0], c[1]) * s + Vector2(1, 1), Vector2(n, n) * s - Vector2(2, 2))
		draw_rect(r, Color(Data.BUILDINGS.get(c[2], {"color": "8a8478"})["color"]))
	draw_rect(Rect2(o, Vector2(w, h) * s), Art.INK, false, 2.0)
