extends SceneTree
## Penceresiz simülasyon testi: godot --headless -s tests/sim_test.gd

var fails := 0

func check(c: bool, msg: String) -> void:
	print(("OK   " if c else "FAIL ") + msg)
	if not c:
		fails += 1

func run(sim: Sim, sec: float) -> void:
	for i in int(sec * 30):
		sim.step(1.0 / 30.0)

## düz bant hattı: from'dan d yönünde n kare
func line(sim: Sim, from: Vector2i, d: int, n: int) -> void:
	for i in n:
		var p: Vector2i = from + Sim.DIRS[d] * i
		if sim.anchor_at(p) == null:
			sim.place("belt", p, d)

## boş, sisli olmayan bir alan bul (w x h), su/kaynak yok
func free_area(sim: Sim, w: int, h: int, near: Vector2i) -> Vector2i:
	for r in range(4, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var a := near + Vector2i(dx, dy)
				var ok := true
				for y in h:
					for x in w:
						var p := a + Vector2i(x, y)
						if not sim.in_bounds(p) or sim.terrain_at(p) == 1 or sim.resources.has(p) or sim.is_hub(p) \
								or sim.occ.has(p) or not sim.revealed(p):
							ok = false
				if ok:
					return a
	return Vector2i(-1, -1)

func _init() -> void:
	var sim := Sim.new()
	check(sim.resources.size() > 300, "kaynak karesi %d" % sim.resources.size())
	var water := 0
	for i in sim.terrain.size():
		if sim.terrain[i] == 1:
			water += 1
	check(water > 50, "su karesi %d" % water)
	check(sim.decor.size() > 100, "süs %d" % sim.decor.size())
	for r in Data.RESOURCES:
		var best := 999.0
		for p in sim.resources:
			if sim.resources[p] == r:
				best = minf(best, Vector2(p - Data.HUB).length())
		check(best < Data.reveal_radius(0) - 1.0, "%s sisin içinde değil (%.1f)" % [r, best])
	# merkezle kaynak arası yol suya kesilmemeli: hub çevresi r<=10 kuru
	var wet := 0
	for p in sim.resources:
		if Vector2(p - Data.HUB).length() < 11 and sim.terrain_at(p) == 1:
			wet += 1
	check(wet == 0, "yakın kaynaklar kuru")

	var done := []
	sim.goal_completed.connect(func(i, g): done.append(i))

	# --- Sipariş 1: Merkezin hemen yanında demir varsa: yapay kur ---
	# test için yakın bir boş şeritte kaynak yerine geçecek şekilde kurmak yerine gerçek damarı kullan
	var ore := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		if sim.resources[p] == "ore_iron":
			var d := Vector2(p - Data.HUB).length()
			if d < bd:
				bd = d
				ore = p
	print("demir ", ore)
	var inv0: int = sim.inventory["iron"]
	check(sim.place("furnace", ore + Vector2i(0, 4), 0) == "Henüz kilitli", "fırın kilitli")
	# matkaptan merkeze: önce x, sonra y
	var path := []
	var p := ore
	var tgt := Data.HUB
	while not sim.is_hub(p):
		var d := Vector2i(signi(tgt.x - p.x), 0) if p.x != tgt.x else Vector2i(0, signi(tgt.y - p.y))
		path.append([p, Sim.DIRS.find(d)])
		p += d
	check(sim.place("drill", ore, path[0][1]) == "", "matkap kuruldu")
	check(sim.inventory["iron"] == inv0 - 2, "matkap 2 demir külçe tuttu")
	for i in range(1, path.size()):
		var q: Vector2i = path[i][0]
		if sim.anchor_at(q) == null:
			sim.place("belt", q, path[i][1])
	run(sim, 40.0)
	check(done.has(0), "sipariş 1 (teslim %d)" % sim.delivered)
	check(sim.inventory["iron"] >= 20, "ödül geldi")

	# --- Bant kıvrımı ---
	var a := free_area(sim, 3, 3, Data.HUB + Vector2i(-6, -6))
	sim.place("belt", a, 0)
	sim.place("belt", a + Vector2i(1, 0), 1)
	check(sim.s[a + Vector2i(1, 0)]["cin"] == 0, "sağdan gelip aşağı dönen bant kıvrık")
	sim.remove_at(a)
	sim.remove_at(a + Vector2i(1, 0))

	# --- 2x2 Fırın ---
	var fa := free_area(sim, 2, 2, Data.HUB + Vector2i(6, 6))
	check(sim.place("furnace", fa, 0) == "", "fırın kuruldu %s" % fa)
	check(sim.anchor_at(fa + Vector2i(1, 1)) == fa, "2x2 tüm kareleri kaplıyor")
	check(sim.place("belt", fa + Vector2i(1, 0), 0) != "", "fırının üstüne bant konmaz")
	check(not sim.push(fa + Vector2i(1, 0), "ore_iron", 2), "ön yüzden ürün almaz")
	check(sim.push(fa, "ore_iron", 0), "arkadan alır")
	check(sim.push(fa + Vector2i(0, 1), "ore_iron", 3), "alttan alır, tarif: " + sim.s[fa]["rec"])
	run(sim, 3.0)
	check(sim.s[fa]["out"].size() >= 1, "fırın külçe üretti")
	var out := sim.out_cells(fa, sim.s[fa])
	check(out.has(fa + Vector2i(2, 0)) and out.has(fa + Vector2i(2, 1)), "çıkış kareleri sağda")
	var iron_before: int = sim.inventory["iron"]
	sim.remove_at(fa + Vector2i(1, 1))
	check(sim.inventory["iron"] == iron_before + 6, "kaldırınca bedel iade")
	check(sim.anchor_at(fa) == null, "kareler boşaldı")

	# --- Ayırıcı ---
	sim.unlocked["splitter"] = true
	var sa := free_area(sim, 3, 3, Data.HUB + Vector2i(-8, 8))
	var c := sa + Vector2i(1, 1)
	sim.place("splitter", c, 0)
	sim.place("belt", c + Vector2i(1, 0), 0)
	sim.place("belt", c + Vector2i(0, 1), 1)
	sim.place("belt", c + Vector2i(0, -1), 3)
	var got := {}
	for i in 3:
		check(sim.push(c, "iron", 0), "ayırıcı aldı %d" % i)
		sim.step(0.05)
		for q in [c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]:
			if sim.s[q]["it"] != "":
				got[q] = true
				sim.s[q]["it"] = ""
	check(got.size() == 3, "ayırıcı üç yöne dağıttı (%d)" % got.size())
	for q in [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]:
		sim.remove_at(q)

	# --- Tünel ---
	sim.unlocked["tunnel"] = true
	sim.inventory["gear"] = 10
	var ta := free_area(sim, 7, 1, Data.HUB + Vector2i(-10, -3))
	sim.place("tunnel", ta, 0)
	sim.place("tunnel", ta + Vector2i(5, 0), 0)
	sim.place("belt", ta + Vector2i(6, 0), 0)
	check(sim.s[ta]["pt"] == ta + Vector2i(5, 0), "tünel eşini buldu")
	check(sim.push(ta, "iron", 0), "tünel girişi aldı")
	run(sim, 4.0)
	var came: bool = sim.s[ta + Vector2i(6, 0)]["it"] == "iron"
	check(came, "ürün tünelin öbür ucundan banda geçti")

	# --- Maliyet yetmezse ---
	sim.unlocked["factory"] = true
	sim.inventory.erase("steel")
	var fa2 := free_area(sim, 2, 2, Data.HUB + Vector2i(8, -8))
	check(sim.place("factory", fa2, 0).begins_with("Yetersiz"), "bedel yoksa kurulmaz")

	# --- Sis ---
	var far := Data.HUB + Vector2i(30, 0)
	check(not sim.revealed(far), "uzak kare sisli")
	sim.research["explore"] = 3
	check(sim.revealed(far), "keşif sonrası açık")
	sim.research["explore"] = 0

	# --- Çevrimdışı ---
	sim.rates = {"ore_iron": 0.5}
	var inv_before: int = sim.inventory.get("ore_iron", 0)
	var g := sim.apply_offline(3600.0)
	check(g.get("ore_iron", 0) == int(0.5 * 3600 * Data.offline_eff(0)), "çevrimdışı 1 sa: +%d" % g.get("ore_iron", 0))
	check(sim.inventory["ore_iron"] == inv_before + g["ore_iron"], "depoya eklendi")
	check(sim.apply_offline(30.0).is_empty(), "1 dakikadan kısa sayılmaz")

	# --- Kayıt ---
	var txt := JSON.stringify(sim.to_dict())
	var sim2 := Sim.new()
	check(sim2.from_dict(JSON.parse_string(txt)), "kayıt yüklendi")
	check(sim2.s.size() == sim.s.size() and sim2.occ.size() == sim.occ.size(), "kayıt: %d bina" % sim2.s.size())
	check(sim2.goal_index == sim.goal_index, "kayıt: sipariş")
	check(not sim2.from_dict({"v": 1}), "eski sürüm kaydı reddedilir")

	for k in Data.RECIPES:
		check(Data.ITEMS.has(k) and Data.BUILDINGS.has(Data.RECIPES[k]["m"]), "tarif geçerli: " + k)
		for i in Data.RECIPES[k]["in"]:
			if not Data.ITEMS.has(i):
				check(false, "tanımsız girdi " + i)
		if Data.RECIPES[k]["m"] == "assembler":
			check(Data.RECIPES[k]["in"].size() <= 2, "montaj en çok 2 girdi: " + k)
	var unlocked_r := {}
	for gg in Data.GOALS:
		for k in gg["need"]:
			if k in Data.RESOURCES:
				continue
			check(unlocked_r.has("r:" + k), "sipariş ürünü önceden açık: " + k)
		for u in gg["unlock"]:
			unlocked_r[u] = true
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
