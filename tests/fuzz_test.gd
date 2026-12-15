extends SceneTree
## Dayanıklılık testi: binlerce rastgele hamleden sonra simülasyonun tutarlı kaldığını denetler.
## godot --headless -s tests/fuzz_test.gd

var fails := 0
var shown := {}

func check(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		if not shown.has(msg.get_slice(" (", 0)):
			shown[msg.get_slice(" (", 0)] = true
			print("FAIL " + msg)

func invariants(sim: Sim, where: String) -> void:
	check(sim.coins >= 0, "Çark eksiye düştü (%s: %d)" % [where, sim.coins])
	for p in sim.occ:
		var a: Vector2i = sim.occ[p]
		check(sim.s.has(a), "boşta kalan doluluk kaydı (%s %s)" % [where, p])
		if sim.s.has(a):
			check(p in sim.cells_of(a, sim.s[a]["t"]), "doluluk yanlış binaya bakıyor (%s %s)" % [where, p])
	for a in sim.s:
		var b: Dictionary = sim.s[a]
		for p in sim.cells_of(a, b["t"]):
			check(sim.occ.get(p) == a, "binanın karesi doluluğa yazılmamış (%s %s)" % [where, a])
		check(b["it"] == "" or Data.ITEMS.has(b["it"]), "geçersiz ürün (%s)" % where)
		check(int(b.get("k", 1)) >= 1 and int(b.get("k", 1)) <= Sim.TIER_MAX, "kademe sınır dışı (%s)" % where)
		check(b["out"].size() <= Sim.OUT_CAP + 2, "çıkış tamponu taştı (%s %s %d)" % [where, b["t"], b["out"].size()])
		if b["rec"] != "":
			check(Data.RECIPES.has(b["rec"]), "geçersiz tarif (%s)" % where)
			for k in b["in"]:
				check(b["in"][k] <= Data.RECIPES[b["rec"]]["in"].get(k, 0) * 2 + 1, "giriş tamponu taştı (%s)" % where)
		if b["t"] == "drill":
			check(sim.resources.has(a), "matkap kaynak dışında (%s)" % where)
		check(b["p"] >= 0.0 and b["p"] <= 4.0, "bant ilerleme sınır dışı (%s %f)" % [where, b["p"]])

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var sim := Sim.new()
	sim.gen_map()
	for t in Data.BUILDINGS:
		sim.unlocked[t] = true
	for r in Data.RECIPES:
		sim.unlocked["r:" + r] = true
	sim.coins = 20000
	sim.goal_index = 10
	var types: Array = Data.BUILDINGS.keys()
	var ores := []
	for p in sim.resources:
		if Vector2(p - Data.HUB).length() < 20:
			ores.append(p)
	var t0 := Time.get_ticks_msec()
	for round in 4000:
		var op := rng.randi_range(0, 9)
		var p := Data.HUB + Vector2i(rng.randi_range(-14, 14), rng.randi_range(-14, 14))
		match op:
			0, 1, 2:
				var t: String = types[rng.randi_range(0, types.size() - 1)]
				if t == "drill" and not ores.is_empty():
					p = ores[rng.randi_range(0, ores.size() - 1)]
				var c0 := sim.coins
				var err := sim.place(t, p, rng.randi_range(0, 3))
				if err == "":
					check(sim.coins == c0 - sim.building_cost(t), "kurma bedeli yanlış")
			3:
				var c1 := sim.coins
				var a = sim.anchor_at(p)
				if a != null:
					var t2: String = sim.s[a]["t"]
					var k: int = sim.s[a].get("k", 1)
					var exp := sim.building_cost(t2)
					for j in range(2, k + 1):
						exp += sim.tier_cost(t2, j)
					var info := sim.remove_at(p)
					check(sim.coins == c1 + exp, "kaldırma iadesi yanlış (%d != %d)" % [sim.coins - c1, exp])
					check(not info.is_empty(), "kaldırma bilgi döndürmedi")
			4:
				sim.rotate_at(p)
			5:
				var a2 = sim.anchor_at(p)
				if a2 != null:
					var c2 := sim.coins
					var k2 := sim.tier_of(a2)
					if sim.tier_up(a2):
						check(sim.tier_of(a2) == k2 + 1 and sim.coins == c2 - sim.tier_cost(sim.s[a2]["t"], k2 + 1), "kademe bedeli/sonucu yanlış")
			6:
				var t3: String = ["drill", "furnace", "workshop", "assembler", "factory"][rng.randi_range(0, 4)]
				var c3 := sim.coins
				var plan := sim.bulk_plan(t3, 3)
				var n := sim.bulk_tier_up(t3, 3)
				if plan["cost"] <= c3:
					check(sim.coins == c3 - plan["cost"], "toplu yükseltme bedeli plana uymuyor (%d != %d)" % [c3 - sim.coins, plan["cost"]])
				check(sim.coins >= 0, "toplu yükseltme eksiye düşürdü")
			7:
				var a3 = sim.anchor_at(p)
				if a3 != null and sim.s[a3]["t"] in Sim.MACHINES:
					var recs := sim.recipes_for(sim.s[a3]["t"])
					if not recs.is_empty():
						sim.set_recipe(a3, recs[rng.randi_range(0, recs.size() - 1)])
			_:
				for i in rng.randi_range(1, 60):
					sim.step(1.0 / 30.0)
		if sim.coins < 500:
			sim.coins += 5000
		if round % 50 == 0:
			invariants(sim, "tur %d" % round)
		if round % 500 == 0:
			var d1 := sim.to_dict()
			var s2 := Sim.new()
			s2.gen_map()
			check(s2.from_dict(JSON.parse_string(JSON.stringify(d1))), "kayıt yüklenemedi")
			var d2 := s2.to_dict()
			d1.erase("at")
			d2.erase("at")
			check(JSON.stringify(d1["s"]).length() == JSON.stringify(d2["s"]).length() and d1["co"] == d2["co"] and d1["gi"] == d2["gi"], "kayıt-yükle sonrası fark (tur %d)" % round)
			check(s2.s.size() == sim.s.size(), "kayıtta bina sayısı değişti")
			for a4 in sim.s:
				check(s2.s.has(a4) and s2.tier_of(a4) == sim.tier_of(a4) and s2.s[a4]["rec"] == sim.s[a4]["rec"], "kayıtta bina farklı")
	invariants(sim, "son")
	# uzun çalışma: 10 dakika oyun zamanı
	for i in 30 * 600:
		sim.step(1.0 / 30.0)
	invariants(sim, "10 dk sonra")
	print("bina %d, teslim %d, süre %d ms" % [sim.s.size(), sim.delivered, Time.get_ticks_msec() - t0])
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
