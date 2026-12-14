class_name GhostLayer
extends Node2D
## Kurulmadan önceki yarı saydam önizleme (bina, bant yolu, şablon).

var view: WorldView


func _draw() -> void:
	if view == null:
		return
	var T := Data.TILE
	var bs := view.sim.belt_speed()
	for g in view.ghost:
		var p: Vector2i = g[0]
		var tp: String = g[1]
		var n := Data.size_of(tp)
		var rc := Rect2(Vector2(p) * T, Vector2(T, T) * n)
		draw_rect(rc, Color(0.3, 1, 0.5, 0.3) if g[3] else Color(1, 0.2, 0.3, 0.45))
		if tp == "belt":
			Art.draw_belt(self, rc.get_center(), T, g[2], g[4] if g.size() > 4 else g[2], view.t, bs)
		else:
			Art.draw_building(self, rc.get_center(), tp, g[2], T, view.t, {})
		draw_rect(rc, Color("7dff8a") if g[3] else Color("ff4d6d"), false, 3.0)
