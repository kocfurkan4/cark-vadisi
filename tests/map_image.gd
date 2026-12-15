extends SceneTree
## Haritanın tamamını PNG olarak kaydeder: godot --headless -s tests/map_image.gd -- <çıktı.png>

const PX := 5
const COL := {
	"ore_iron": "7a4a3a", "ore_copper": "3f8a6a", "coal": "2b2b2d", "sand": "d8c28f", "limestone": "e8e2d0",
	"ore_tin": "4b3f38", "quartz": "f4f6fa", "bauxite": "b0603a", "oil": "101012", "sulfur": "d9c23a",
	"ore_gold": "e0b440", "lithium": "e3b8c4",
}


func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://map.png"
	var sim := Sim.new()
	var img := Image.create(Data.MAP_W * PX, Data.MAP_H * PX, false, Image.FORMAT_RGB8)
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			var c: Color
			match sim.terrain_at(p):
				1:
					c = Color("4f7f9a")
				2:
					c = Color("b39a72")
				3:
					c = Color("a39d93")
				4:
					c = Color("4a4743")
				_:
					c = Color("8ea36c") if (x + y) % 2 == 0 else Color("89a068")
			if sim.decor.get(p, 0) == 1:
				c = Color("4f7a45")
			img.fill_rect(Rect2i(x * PX, y * PX, PX, PX), c)
			if sim.resources.has(p):
				var rc := Color(COL[sim.resources[p]])
				img.fill_rect(Rect2i(x * PX, y * PX, PX, PX), rc.darkened(0.35))
				img.fill_rect(Rect2i(x * PX + 1, y * PX + 1, PX - 2, PX - 2), rc)
	# Keşif halkaları
	for lv in Data.REVEAL.size():
		var r: float = Data.reveal_radius(lv) * PX
		for i in 1440:
			var a := TAU * i / 1440.0
			var q := (Vector2(Data.HUB) + Vector2(0.5, 0.5)) * PX + Vector2.from_angle(a) * r
			for o in 2:
				var qq := Vector2i(q) + Vector2i(o, 0)
				if qq.x >= 0 and qq.y >= 0 and qq.x < img.get_width() and qq.y < img.get_height():
					img.set_pixelv(qq, Color("fff3d6"))
	# kule
	img.fill_rect(Rect2i((Data.HUB.x - 1) * PX, (Data.HUB.y - 1) * PX, 3 * PX, 3 * PX), Color("c9a03a"))
	img.save_png(out)
	print("kaydedildi: ", out)
	quit()
