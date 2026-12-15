class_name TechView
extends Control
## Teknoloji ağacı: düğümler arası çizgiler (düğümler bu kontrolün çocukları olan düğmeler).

const CW := 96.0
const RH := 112.0
const NS := 80.0
var sim: Sim


static func node_pos(id: String) -> Vector2:
	var p: Array = Data.TECH[id]["pos"]
	return Vector2(10 + p[0] * CW, 10 + p[1] * RH)


func _draw() -> void:
	for id in Data.TECH:
		var a := node_pos(id) + Vector2(NS, NS) * 0.5
		for par in Data.TECH[id]["parents"]:
			var b := node_pos(par) + Vector2(NS, NS) * 0.5
			var done: bool = sim.tech.has(par)
			var col := Color("b38b3a") if done else Color("42464b")
			var mid := Vector2(a.x, b.y + NS * 0.5 + (RH - NS) * 0.5)
			draw_polyline(PackedVector2Array([b + Vector2(0, NS * 0.5), Vector2(b.x, mid.y), Vector2(a.x, mid.y), a - Vector2(0, NS * 0.5)]), col, 4.0 if done else 3.0)
