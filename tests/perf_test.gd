extends SceneTree
## Performans: büyük fabrikada simülasyon adımı ve 3B sahne kurulumu süresi.
## godot --headless -s tests/perf_test.gd

func _init() -> void:
	var sim := Sim.new()
	for t in Data.BUILDINGS:
		sim.unlocked[t] = true
	sim.coins = 10000000
	for k in Data.UPGRADES:
		sim.research[k] = 4
	# kuleye bağlı uzun bant hatları ve matkaplar: her kaynak karesine matkap, yanına kuleye giden bant yok;
	# yük için: açık alanda 40 sıra x 60 bant (dolu akış) + tüm görünür kaynaklara matkap
	var belts := 0
	for row in 40:
		var y := Data.HUB.y - 40 + row * 2
		for x in range(Data.HUB.x - 70, Data.HUB.x - 10):
			if sim.place("belt", Vector2i(x, y), 0, false) == "":
				belts += 1
	var drills := 0
	for p in sim.resources:
		if sim.revealed(p) and sim.place("drill", p, 0, false) == "":
			drills += 1
	var machines := 0
	for i in 150:
		var a := Data.HUB + Vector2i(12 + (i % 15) * 3, -30 + (i / 15) * 3)
		if sim.place(["furnace", "workshop", "assembler", "factory"][i % 4], a, 0, false) == "":
			machines += 1
	# bantları ürünle doldur
	for a in sim.s:
		if sim.s[a]["t"] == "belt":
			sim.s[a]["it"] = "iron"
	print("bina: %d (bant %d, matkap %d, makine %d)" % [sim.s.size(), belts, drills, machines])
	var t0 := Time.get_ticks_usec()
	var N := 300
	for i in N:
		sim.step(1.0 / 30.0)
	var per := (Time.get_ticks_usec() - t0) / 1000.0 / N
	print("simülasyon adımı: %.2f ms (bütçe 33 ms'de 30 adım/sn için)" % per)
	# 3B sahne kurulumu
	var view := Dunya3D.new()
	view.sim = sim
	t0 = Time.get_ticks_usec()
	root.add_child(view)
	print("3B sahne kurulumu: %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	await process_frame
	t0 = Time.get_ticks_usec()
	view._process(1.0 / 60.0)
	print("ilk kare (binalar kurulur): %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	for part in ["_animate", "_update_items", "_update_arrows"]:
		if not view.has_method(part):
			continue
		t0 = Time.get_ticks_usec()
		for i in 60:
			if part == "_update_items":
				view.call(part)
			else:
				view.call(part, 1.0 / 60.0) if part == "_animate" else view.call(part)
		print("  %s: %.2f ms" % [part, (Time.get_ticks_usec() - t0) / 1000.0 / 60.0])
	t0 = Time.get_ticks_usec()
	for i in 60:
		view._process(1.0 / 60.0)
	print("3B kare güncellemesi (CPU, kararlı): %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0 / 60.0))
	t0 = Time.get_ticks_usec()
	var d := JSON.stringify(sim.to_dict())
	print("kayıt: %d ms, %d KB" % [(Time.get_ticks_usec() - t0) / 1000, d.length() / 1024])
	t0 = Time.get_ticks_usec()
	var s2 := Sim.new()
	s2.from_dict(JSON.parse_string(d))
	print("yükleme: %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	quit()
