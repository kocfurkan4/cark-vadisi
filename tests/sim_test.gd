extends SceneTree
## Penceresiz simülasyon testi: godot --headless -s tests/sim_test.gd

var fails := 0

func check(c: bool, msg: String) -> void:
	if c:
		print("OK   ", msg)
	else:
		print("FAIL ", msg)
		fails += 1

func run(sim: Sim, sec: float) -> void:
	var n := int(sec * 30)
	for i in n:
		sim.step(1.0 / 30.0)

func find_res(sim: Sim, t: String) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		if sim.resources[p] == t:
			var d := Vector2(p - Data.HUB).length()
			if d < bd:
				bd = d
				best = p
	return best

## p'den merkeze L şeklinde bant çeker (önce x, sonra y). Başlangıç karesi hariç.
func belt_path(sim: Sim, from: Vector2i, dir_first: int) -> Vector2i:
	var a: Vector2i = from + Sim.DIRS[dir_first]
	return a

func lay(sim: Sim, a: Vector2i, target: Vector2i) -> void:
	# a'dan target'a (merkez kenarına) bant
	var p := a
	var guard := 0
	while not sim.is_hub(p) and guard < 200:
		guard += 1
		var d := Vector2i.ZERO
		if p.x != target.x:
			d = Vector2i(signi(target.x - p.x), 0)
		else:
			d = Vector2i(0, signi(target.y - p.y))
		var r := Sim.DIRS.find(d)
		if not sim.s.has(p) or sim.s[p]["t"] == "belt":
			sim.s.erase(p)
			sim.place("belt", p, r)
		p += d

func _init() -> void:
	var sim := Sim.new()
	check(sim.resources.size() > 200, "harita kaynak sayısı %d" % sim.resources.size())
	for r in Data.RESOURCES:
		check(find_res(sim, r) != Vector2i(-1, -1), "kaynak var: " + r)
	var done := []
	sim.goal_completed.connect(func(i, u): done.append(i))

	# Sipariş 1: matkap -> bant -> merkez
	var ore := find_res(sim, "ore_iron")
	print("demir damarı ", ore, " merkez ", Data.HUB)
	check(sim.place("furnace", ore + Vector2i(0, 5), 0) != "", "fırın başta kilitli")
	check(sim.place("drill", Vector2i(1, 1), 0) != "" or sim.resources.has(Vector2i(1, 1)), "matkap boş kareye kurulmaz")
	check(sim.place("belt", Data.HUB, 0) != "", "merkeze bina kurulmaz")
	# matkap çıkışı merkeze doğru
	var to_hub := Data.HUB - ore
	var r0 := Sim.DIRS.find(Vector2i(signi(to_hub.x), 0)) if to_hub.x != 0 else Sim.DIRS.find(Vector2i(0, signi(to_hub.y)))
	check(sim.place("drill", ore, r0) == "", "matkap kuruldu")
	lay(sim, ore + Sim.DIRS[r0], Data.HUB)
	run(sim, 40.0)
	check(done.has(0), "sipariş 1 tamamlandı (demir cevheri %d)" % sim.inventory.get("ore_iron", 0))
	check(sim.unlocked.get("furnace", false), "fırın açıldı")

	# Sipariş 2: matkap -> fırın -> bant -> merkez. Bandın ilk karesine fırın koy.
	var f: Vector2i = ore + Sim.DIRS[r0]
	sim.s.erase(f)
	check(sim.place("furnace", f, r0) == "", "fırın kuruldu")
	run(sim, 2.0)
	check(sim.s[f]["rec"] == "iron", "fırın tarifi otomatik seçildi: " + sim.s[f]["rec"])
	run(sim, 60.0)
	check(done.has(1), "sipariş 2 tamamlandı (külçe %d)" % sim.inventory.get("iron", 0))
	check(sim.unlocked.get("workshop", false), "atölye açıldı")

	# makine çıkış yüzünden girdi almamalı
	var m := Vector2i(5, 5)
	sim.place("workshop", m, 0)
	check(not sim.push(m, "iron", 2), "makine çıkış yüzünden ürün almaz")
	check(sim.push(m, "iron", 0), "makine arkadan ürün alır")
	check(not sim.push(m, "ore_coal", 0), "makine tarif dışı ürünü almaz")

	# Araştırma
	sim.inventory["iron"] = 100
	var before := sim.belt_speed()
	check(sim.do_research("belt"), "bant araştırması yapıldı")
	check(sim.belt_speed() > before, "bant hızlandı")

	# Kayıt / yükleme
	var txt := JSON.stringify(sim.to_dict())
	var sim2 := Sim.new()
	sim2.from_dict(JSON.parse_string(txt))
	check(sim2.s.size() == sim.s.size(), "kayıt: bina sayısı %d" % sim2.s.size())
	check(sim2.goal_index == sim.goal_index, "kayıt: sipariş %d" % sim2.goal_index)
	check(sim2.research["belt"] == 1, "kayıt: araştırma")
	check(sim2.unlocked.get("workshop", false), "kayıt: kilitler")

	# Tüm tarifler tanımlı ürünlere işaret ediyor mu
	for k in Data.RECIPES:
		check(Data.ITEMS.has(k), "tarif çıktısı ürün: " + k)
		for i in Data.RECIPES[k]["in"]:
			if not Data.ITEMS.has(i):
				check(false, "tarif girdisi tanımsız: " + i)
	for g in Data.GOALS:
		for u in g["unlock"]:
			if u.begins_with("r:"):
				check(Data.RECIPES.has(u.substr(2)), "kilit tarifi var: " + u)

	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
