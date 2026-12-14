extends SceneTree
## Görsel kontrol için örnek fabrika kaydı üretir: godot --headless -s tests/make_demo.gd -- <çıktı.json>

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var sim := Sim.new()
	for id in ["furnace", "copper", "workshop", "glass", "wire", "splitter", "tunnel", "assembler", "lens", "belt1", "drill1"]:
		sim._apply_tech(id)
	sim.coins = 5000
	sim.unlocked["factory"] = true
	sim.unlocked["r:robot"] = true
	for k in Data.ITEMS:
		sim.inventory[k] = 500
	sim.goal_index = 3
	var ore := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		if sim.resources[p] == "ore_iron" and Vector2(p - Data.HUB).length() < bd:
			bd = Vector2(p - Data.HUB).length()
			ore = p
	# demir damarındaki tüm karelere matkap, sola akan
	var drills := []
	for p in sim.resources:
		if sim.resources[p] == "ore_iron" and Vector2(p - ore).length() < 2.5:
			drills.append(p)
	print("ore ", ore, " drills ", drills.size())
	# damarın üstünden: matkaplar yukarı verir, üstte sola akan toplayıcı bant
	var top := 99
	var minx := 999
	var maxx := -999
	for p in drills:
		top = mini(top, p.y)
		minx = mini(minx, p.x)
		maxx = maxi(maxx, p.x)
	for p in drills:
		if p.y == top:
			sim.place("drill", p, 3, false)
	var by := top - 1
	for x in range(minx, maxx + 2):
		sim.place("belt", Vector2i(x, by), 0, false)
	var fx := maxx + 2
	print("furnace: ", sim.place("furnace", Vector2i(fx, by - 1), 3, false))
	var p := Vector2i(fx + 1, by - 2)
	while p.x > Data.HUB.x + 1:
		sim.place("belt", p, 2, false)
		p += Vector2i(-1, 0)
	while not sim.is_hub(p):
		print(p, sim.place("belt", p, 1, false))
		p += Vector2i(0, 1)
	# ayırıcı + atölye + montaj vitrini, merkezin altında
	var b := Data.HUB + Vector2i(-6, 4)
	sim.place("splitter", b, 0, false)
	sim.place("workshop", b + Vector2i(1, -2), 0, false)
	sim.place("assembler", b + Vector2i(4, 1), 3, false)
	sim.place("factory", b + Vector2i(1, 3), 0, false)
	sim.place("tunnel", b + Vector2i(-2, 2), 0, false)
	sim.place("tunnel", b + Vector2i(2, 2), 0, false)
	for x in range(-1, 2):
		sim.place("belt", b + Vector2i(x - 1, 0) + Vector2i(-1, 0), 0, false)
	sim.set_recipe(b + Vector2i(1, -2), "gear")
	sim.set_recipe(b + Vector2i(4, 1), "motor")
	sim.set_recipe(b + Vector2i(1, 3), "robot")
	for a in sim.s:
		if sim.s[a]["t"] in Sim.MACHINES:
			sim.s[a]["c"] = true
			sim.s[a]["tm"] = 0.5
	for i in 30 * 25:
		sim.step(1.0 / 30.0)
	for a in sim.s:
		if sim.s[a]["t"] in Sim.MACHINES:
			for k in Data.RECIPES.get(sim.s[a]["rec"], {"in": {}})["in"]:
				sim.s[a]["in"][k] = 9
	var d := sim.to_dict()
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	print("buildings ", sim.s.size(), " delivered ", sim.delivered)
	quit()
