extends SceneTree
## Harita kuralları testi: godot --headless -s tests/map_test.gd

var fails := 0

func check(c: bool, msg: String) -> void:
	print(("OK   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var sim := Sim.new()
	print("harita üretimi: %d ms" % (Time.get_ticks_msec() - t0))
	var total := Data.MAP_W * Data.MAP_H
	var frac := float(sim.resources.size()) / total
	check(frac > 0.02 and frac < 0.045, "kaynak oranı %%%.1f (%d kare)" % [frac * 100.0, sim.resources.size()])
	var hub := Vector2(Data.HUB)
	# her tür: ilk damar uzaklık bandında ve kendi Keşif seviyesinde tamamen görünür
	for t in Data.RESOURCES:
		var rule: Dictionary = Data.ORE_RULES[t]
		var first := {}
		var n := 0
		for d in sim.deposits:
			if d["t"] == t:
				n += 1
				if d["first"]:
					first = d
		check(not first.is_empty(), "%s: ilk damar var" % t)
		if first.is_empty():
			continue
		var dist: float = first["c"].distance_to(hub)
		check(dist >= rule["first"][0] - 0.01 and dist <= rule["first"][1] + 0.01, "%s: ilk damar %.1f kare (%s)" % [t, dist, rule["first"]])
		var outside := 0
		for p in sim.resources:
			if sim.resources[p] == t and Vector2(p).distance_to(first["c"]) <= first["r"] + 1.0:
				if Vector2(p - Data.HUB).length() > Data.reveal_radius(rule["lv"]):
					outside += 1
		check(outside == 0, "%s: ilk damar Keşif %d ile tamamen görünür" % [t, rule["lv"]])
		check(n >= 4, "%s: haritada %d damar" % [t, n])
		# daha düşük seviyede görünmemeli (iki seviye arası sürpriz olmasın)
		if rule["lv"] > 0:
			var early := 0
			for p in sim.resources:
				if sim.resources[p] == t and Vector2(p - Data.HUB).length() <= Data.reveal_radius(rule["lv"] - 1):
					early += 1
			check(early == 0, "%s: Keşif %d öncesinde görünmüyor" % [t, rule["lv"]])
	# kulenin 14 kare yakınında yalnızca demir
	var near := {}
	for p in sim.resources:
		if Vector2(p - Data.HUB).length() < 14.0:
			near[sim.resources[p]] = near.get(sim.resources[p], 0) + 1
	check(near.keys() == ["ore_iron"], "kule yakınında yalnızca demir: %s" % [near])
	# damar araları
	var bad := 0
	for i in sim.deposits.size():
		for j in range(i + 1, sim.deposits.size()):
			var a: Dictionary = sim.deposits[i]
			var b: Dictionary = sim.deposits[j]
			var gap: float = a["c"].distance_to(b["c"]) - a["r"] - b["r"]
			if gap < (Data.SAME_GAP if a["t"] == b["t"] else Data.DIFF_GAP) - 0.01:
				bad += 1
	check(bad == 0, "damar araları kurala uyuyor (%d damar)" % sim.deposits.size())
	# zenginlik
	var wrong_rich := 0
	for p in sim.rich:
		if Vector2(p - Data.HUB).length() < Data.RICH_DIST - 6.0:
			wrong_rich += 1
	check(sim.rich.size() > 200 and wrong_rich == 0, "zengin kare %d, yakında olan %d" % [sim.rich.size(), wrong_rich])
	# engeller
	var water := 0
	var hills := 0
	var mounts := 0
	var mount_near := 0
	var near_block := 0
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var tt := sim.terrain_at(Vector2i(x, y))
			if tt == 1:
				water += 1
			elif tt == 3:
				hills += 1
			elif tt == 4:
				mounts += 1
				if Vector2(Vector2i(x, y) - Data.HUB).length() < 30.0:
					mount_near += 1
			if (tt == 1 or tt == 3) and Vector2(Vector2i(x, y) - Data.HUB).length() < 14.0:
				near_block += 1
	check(water > total * 0.04, "su %%%.1f" % (100.0 * water / total))
	check(hills > total * 0.02, "tepe %%%.1f" % (100.0 * hills / total))
	check(near_block == 0, "kule çevresi açık")
	check(mounts > total * 0.035 and mounts < total * 0.08, "dağ %%%.1f" % (100.0 * mounts / total))
	check(mount_near == 0, "kuleye 30 kareden yakın dağ yok")
	# her damara karadan yol
	var reach := sim._reachable()
	var cut := 0
	for d in sim.deposits:
		if not reach.has(Vector2i(roundi(d["c"].x), roundi(d["c"].y))):
			cut += 1
	check(cut == 0, "her damara kuleden karadan yol var")
	# zengin karede matkap daha hızlı
	var rp: Vector2i = sim.rich.keys()[0]
	var np := Vector2i(-1, -1)
	for p in sim.resources:
		if not sim.rich.has(p) and sim.resources[p] != "oil":
			np = p
			break
	for p in [rp, np]:
		sim.research["explore"] = 4
		sim.unlocked["drill"] = true
		sim.coins = 1000
		var err := sim.place("drill", p, 0)
		check(err == "", "matkap kuruldu %s %s" % [p, err])
	var cnt := {rp: 0, np: 0}
	for i in 30 * 60:
		sim.step(1.0 / 30.0)
		for p in [rp, np]:
			if not sim.s[p]["out"].is_empty():
				sim.s[p]["out"].clear()
				cnt[p] += 1
	check(cnt[rp] > cnt[np] * 1.3, "zengin damar daha hızlı: %d / %d" % [cnt[rp], cnt[np]])
	print("SONUÇ: " + ("BAŞARILI" if fails == 0 else "%d HATA" % fails))
	quit(1 if fails else 0)
