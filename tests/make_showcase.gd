extends SceneTree
## Bina vitrini kaydı: her tür ve 5 kademe yan yana. godot --headless -s tests/make_showcase.gd -- <çıktı.json>

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var sim := Sim.new()
	sim.coins = 99999
	sim.goal_index = 12
	for tid in ["explore1", "explore2", "explore3", "explore4"]:
		sim._apply_tech(tid)
	for t in Data.BUILDINGS:
		sim.unlocked[t] = true
	var base := Data.HUB + Vector2i(3, 2)
	# temizle: vitrin alanındaki kaynak ve süsleri kaldır
	for y in range(-2, 12):
		for x in range(-2, 16):
			var p := base + Vector2i(x, y)
			sim.resources.erase(p)
			sim.decor.erase(p)
			sim.terrain[sim.idx(p)] = 0
	var row := 0
	for t in ["furnace", "workshop", "assembler", "factory"]:
		for k in range(1, 6):
			var a := base + Vector2i((k - 1) * 3, row * 3)
			var e := sim.place(t, a, 1, false)
			if e == "":
				sim.s[a]["k"] = k
			else:
				print(t, a, e)
		row += 1
	for i in 5:
		var a := base + Vector2i(i * 3, -2)
		var t: String = ["drill", "splitter", "tunnel", "drill", "drill"][i]
		var e2 := sim.place(t, a, 1, false)
		if e2 == "" and t == "drill":
			sim.s[a]["k"] = [1, 1, 1, 3, 5][i]
	var d := sim.to_dict()
	# kamera: istenirse en yakın dağa (-- <çıktı> dag)
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[1] == "dag":
		var best := Vector2i.ZERO
		var bd := 1e9
		var hs := []
		for y in Data.MAP_H:
			for x in Data.MAP_W:
				var p := Vector2i(x, y)
				if sim.terrain_at(p) == 4 and Vector2(p - Data.HUB).length() < bd:
					bd = Vector2(p - Data.HUB).length()
					best = p
		d["cam"] = [best.x + 3.0, best.y + 3.0, 0.75, 0]
		print("dağ ", best, " uzaklık ", bd)
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	print("tamam ", sim.s.size())
	quit()
