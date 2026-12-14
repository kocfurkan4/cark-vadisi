class_name IconView
extends Control
## Arayüzde ürün ya da bina simgesi çizen küçük kontrol.

var item := ""
var building := ""
var rot := 0
var col := Color("1b1433")
var animate := false
var _t := 0.0


static func make_item(id: String, sz := 36.0) -> IconView:
	var v := IconView.new()
	v.item = id
	v.custom_minimum_size = Vector2(sz, sz)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func make_building(t: String, sz := 52.0, r := 0) -> IconView:
	var v := IconView.new()
	v.building = t
	v.rot = r
	v.custom_minimum_size = Vector2(sz, sz)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _process(delta: float) -> void:
	if animate:
		_t += delta
		queue_redraw()


func _draw() -> void:
	var m := minf(size.x, size.y)
	if item != "":
		Art.draw_item(self, size * 0.5, item, m * 0.86)
	elif building != "":
		var n := Data.size_of(building)
		var T := m * 0.84 / n
		Art.draw_building(self, size * 0.5, building, rot, T, _t, {"col": col, "active": animate})
