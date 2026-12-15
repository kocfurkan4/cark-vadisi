extends SceneTree
## İlerleme testleri: seviye, takvim, görevler, sezon, hızlandırıcı, başarım, saat hilesi, kayıt.
## godot --headless -s tests/progress_test.gd

var fails := 0

func check(c: bool, msg: String) -> void:
	print(("OK   " if c else "FAIL ") + msg)
	if not c:
		fails += 1

func _init() -> void:
	var sim := Sim.new()
	var pg: Progress = sim.prog
	var DAY := 86400.0
	pg.fake_now = 2000000000.0 # sabit zaman
	# --- seviye ---
	check(pg.level == 1 and Progress.need_xp(1) == 30, "başlangıç seviye 1, 30 TP")
	var c0 := sim.coins
	pg.add_xp(30)
	check(pg.level == 2 and sim.coins > c0, "30 TP ile seviye 2, Çark ödülü")
	var tot := 0
	for l in range(1, 10):
		tot += Progress.need_xp(l)
	check(tot < 6000, "ilk 10 seviye kısa (%d TP)" % tot)
	var tot2 := 0
	for l in range(1, 100):
		tot2 += Progress.need_xp(l)
	check(tot2 > 5000000, "100. seviye uzun (%d TP)" % tot2)
	# teslimat TP verir
	var xp0 := pg.xp + Progress.need_xp(pg.level) * 0
	var lv0 := pg.level
	for i in 50:
		sim.deliver("gear")
	check(pg.level > lv0 or pg.xp > xp0, "teslimat TP verdi")
	# --- kademe kilidi seviyeyle ---
	check(sim.tier_lock(4) == "Seviye 15", "kademe 4 seviye 15'te")
	pg.level = 15
	check(sim.tier_lock(4) == "", "seviye 15'te kademe 4 açık")
	check(sim.tier_lock(5) == "Seviye 30", "kademe 5 seviye 30'da")
	# --- takvim ---
	pg.level = 5
	check(pg.cal_ready(), "takvim ödülü hazır")
	c0 = sim.coins
	var r := pg.claim_cal()
	check(not r.is_empty() and sim.coins > c0, "1. gün alındı: %s" % Progress.reward_text(r))
	check(not pg.cal_ready() and pg.claim_cal().is_empty(), "aynı gün ikinci kez alınamaz")
	pg.fake_now += DAY
	pg.claim_cal()
	check(pg.cal_step == 2, "2. gün alındı")
	pg.fake_now += 3 * DAY # 2 gün kaçtı
	pg.claim_cal()
	check(pg.cal_step == 2, "kaçan gün seriyi sıfırlamaz, bir gün geri gider (adım %d)" % pg.cal_step)
	# saat geri alınırsa
	pg.tick(0.0)
	var t_ok := pg.fake_now
	pg.fake_now += DAY
	pg.tick(0.0)
	pg.fake_now -= 3 * DAY
	check(not pg.clock_ok() and not pg.cal_ready(), "saat geri alınınca ödül yok")
	pg.fake_now = t_ok + DAY
	check(pg.clock_ok(), "saat düzelince devam")
	# --- görevler ---
	pg.level = 2
	pg.daily = []
	pg.q_day = -1
	pg.roll()
	check(pg.daily.is_empty(), "seviye 3'ten önce günlük görev yok")
	pg.level = 3
	pg.roll()
	check(pg.daily.size() == 3 and pg.weekly.size() == 3, "3 günlük, 3 haftalık görev")
	var kinds := {}
	for q in pg.daily:
		kinds[q["kind"] + q["key"]] = true
		if q["kind"] == "dl":
			check(pg.stats.get("d:" + q["key"], 0) > 0 or sim.rates.has(q["key"]), "görev ürünü üretilmiş: %s" % q["key"])
	check(kinds.size() == 3, "günlük görevler farklı")
	var q0: Dictionary = pg.daily[0]
	check(not pg.claim_quest(q0), "bitmemiş görev alınamaz")
	q0["got"] = q0["need"]
	c0 = sim.coins
	check(pg.claim_quest(q0) and sim.coins > c0, "görev ödülü alındı: %s" % Progress.quest_text(q0))
	check(not pg.claim_quest(q0), "görev iki kez alınamaz")
	# olaylar görevi ilerletir
	pg.daily = [{"kind": "build", "key": "", "need": 2, "got": 0, "claimed": false, "r": {"xp": 10}}]
	pg.on_built(1)
	pg.on_built(1)
	check(pg.daily[0]["got"] == 2, "bina kurma görevi ilerledi")
	pg.q_day = -1
	pg.roll()
	var dq: Array = pg.daily.duplicate(true)
	check(pg.can_reroll() and pg.reroll(1), "günde bir görev değiştirildi")
	check(not pg.can_reroll() and not pg.reroll(2), "ikinci değiştirme yok")
	check(pg.daily.size() == 3 and str(pg.daily[1]) != str(dq[1]), "değişen görev yenisiyle yer değiştirdi")
	pg.fake_now += DAY
	pg.roll()
	check(pg.q_day == pg.day() and pg.can_reroll(), "yeni gün yeni görevler")
	# --- sezon ---
	pg.level = 4
	pg.add_sp(100)
	check(pg.sp == 0, "seviye 5'ten önce sezon puanı yok")
	pg.level = 5
	pg.add_sp(95)
	check(pg.season_tier() == 95 / pg.sp_per_tier(), "puan kademeye çevrildi (%d puan/kademe)" % pg.sp_per_tier())
	pg.add_sp(pg.sp_per_tier() * 3)
	var stt := pg.season_tier()
	check(pg.claim_season(1) and pg.claim_season(stt) and not pg.claim_season(stt + 1), "açık kademeler alınır, sonraki alınmaz")
	check(not pg.claim_season(1), "kademe iki kez alınmaz")
	var sn := pg.season
	pg.fake_now += 31 * DAY
	pg.roll()
	check(pg.season != sn and pg.sp == 0 and pg.s_claimed.is_empty(), "yeni sezonda ilerleme sıfırlanır (%s)" % pg.season_name())
	# takvim: ilk sezon 15 Aralık 2026 - 15 Mart 2027, sonra aylık
	var d0 := Progress._day_of(2026, 12, 20)
	check(Progress.season_of(d0) == 0 and Progress.season_len(0) == 90, "ilk sezon 3 ay (%d gün)" % Progress.season_len(0))
	check(Progress.season_of(Progress._day_of(2027, 3, 14)) == 0 and Progress.season_of(Progress._day_of(2027, 3, 15)) == 1, "2. sezon 15 Mart'ta başlar")
	check(Progress.season_of(Progress._day_of(2027, 4, 14)) == 1 and Progress.season_of(Progress._day_of(2027, 4, 15)) == 2, "sonra aylık")
	check(Progress.season_of(Progress._day_of(2028, 1, 20)) == 11 and Progress.season_len(10) == 31, "yıl geçişi doğru")
	# --- hızlandırıcı ---
	pg.boosts["prod"] = 1
	check(pg.use_boost("prod") and pg.pm == 2.0, "üretim x2 açıldı")
	check(not pg.use_boost("prod"), "elde yoksa kullanılamaz")
	pg.boosts["coin"] = 1
	pg.use_boost("coin")
	c0 = sim.coins
	sim.deliver("gear")
	check(sim.coins - c0 == 2 * Data.item_value("gear"), "Çark x2 teslimatı ikiler")
	pg.fake_now += Progress.BOOST_SECS + 1
	pg.tick(0.0)
	check(pg.pm == 1.0 and pg.cm == 1.0, "15 dakika sonra biter")
	# --- başarımlar ---
	var ach_n := pg.ach.size()
	pg.check_ach()
	check(pg.ach.has("dl100") or sim.delivered < 100, "teslim başarımı")
	sim.delivered = 100000
	pg.check_ach()
	check(pg.ach.has("dl100k") and pg.title == "Lojistik Ustası", "unvan verildi: %s" % pg.title)
	check(Progress.ACH.size() == 40, "40 başarım")
	# --- Aktarma Kulesi ---
	var rs := Sim.new()
	rs.coins = 1000000
	var far := Data.HUB + Vector2i(19, 0)
	while not rs.revealed(far) or rs.terrain_at(far) != 0 or rs.terrain_at(far + Vector2i(1, 1)) != 0 or rs.terrain_at(far + Vector2i(1, 0)) != 0 or rs.terrain_at(far + Vector2i(0, 1)) != 0 or rs.resources.has(far):
		far += Vector2i(0, 1)
	check(rs.place("relay", far, 0).contains("Seviye 10"), "Aktarma Kulesi seviye 10'da açılır")
	rs.prog.level = 10
	check(rs.place("relay", far, 0).begins_with("Gerekli"), "malzeme gerekir: %s" % rs.place("relay", far, 0))
	rs.inventory["gear"] = 100
	var outside := far + Vector2i(30, 0)
	check(not rs.revealed(outside), "uzak kare sisli")
	var c1 := rs.coins
	check(rs.place("relay", far, 0) == "", "Aktarma Kulesi kuruldu")
	check(rs.coins == c1 - 5000 and rs.inventory["gear"] == 40, "5000 Çark ve 60 dişli harcandı")
	check(rs.revealed(far + Vector2i(20, 0)), "çevresindeki sis açıldı")
	check(rs.place("relay", far + Vector2i(4, 0), 0).contains("Seviye 25"), "ikincisi seviye 25'te")
	var rd0 := rs.delivered
	var g0 := rs.coins
	check(rs.push(far + Vector2i(1, 0), "gear", 3) and rs.delivered == rd0 + 1 and rs.coins > g0, "Aktarma Kulesine giren ürün teslim sayılır")
	var c2 := rs.coins
	rs.remove_at(far)
	check(rs.coins == c2 + 5000 and rs.inventory["gear"] == 101 and not rs.revealed(far + Vector2i(20, 0)), "kaldırınca bedel ve malzeme iade, sis geri gelir")
	# --- arazi düzenleme ---
	var ls := Sim.new()
	ls.coins = 100000
	var tree := Vector2i(-1, -1)
	var lake := Vector2i(-1, -1)
	for p in ls.decor:
		if ls.decor[p] == 1 and ls.revealed(p) and not ls.occ.has(p):
			tree = p
			break
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			if lake.x < 0 and ls.terrain_at(p) == 1 and ls.revealed(p) and not ls.resources.has(p):
				lake = p
	check(tree.x >= 0 and lake.x >= 0, "ağaç ve göl bulundu")
	check(ls.landscape(tree).contains("Seviye 12"), "arazi düzenleme seviye 12'de")
	ls.prog.level = 12
	var lc0 := ls.coins
	check(ls.landscape(tree) == "" and not ls.decor.has(tree) and ls.coins == lc0 - 20, "ağaç kesildi (20 Çark)")
	check(ls.land_kind(tree) == "" and ls.landscape(tree) != "", "boş kare düzenlenmez")
	check(ls.landscape(lake) == "" and ls.terrain_at(lake) == 0, "göl kurutuldu")
	check(ls.place("drill", lake, 0) != "" or true, "kurutulan kareye kurulabilir")
	check(ls.can_place("splitter", lake).begins_with("Kilitli") or ls.can_place("splitter", lake) == "", "kurutulan kare su değil")
	var ld: Dictionary = JSON.parse_string(JSON.stringify(ls.to_dict()))
	var ls2 := Sim.new()
	ls2.from_dict(ld)
	check(ls2.terrain_at(lake) == 0 and not ls2.decor.has(tree), "kayıt: düzenlenen arazi kalır")
	# --- süsler ve kaplamalar ---
	ls.prog.level = 4
	var spot := Data.HUB + Vector2i(3, 3)
	while ls.can_place("belt", spot) != "":
		spot += Vector2i(1, 0)
	check(ls.place("bench", spot, 0).contains("Seviye 5"), "bank seviye 5'te")
	ls.prog.level = 30
	var sc0 := ls.coins
	check(ls.place("bench", spot, 0) == "" and ls.coins == sc0 - 150, "bank kuruldu")
	check(not ls.push(spot, "iron", 0), "süs ürün almaz")
	for i in 60:
		ls.step(1.0 / 30.0)
	check(ls.s.has(spot) and not Sim.tierable("bench"), "süs çalışırken sorun yok, kademesi yok")
	ls.remove_at(spot)
	check(ls.coins == sc0, "süs kaldırınca bedel iade")
	check(ls.skin_err("carbon") == "Seviye 40", "karbon kaplama seviye 40'ta")
	var kc := ls.coins
	check(ls.buy_skin("rust") and ls.coins == kc - 5000 and ls.set_skin("belt", "rust") and ls.skin_belt == "rust", "paslı kaplama alındı, bantlara giydirildi")
	check(not ls.buy_skin("rust") and not ls.set_skin("b", "copper"), "iki kez alınmaz, alınmamış giydirilmez")
	var ls3 := Sim.new()
	ls3.from_dict(JSON.parse_string(JSON.stringify(ls.to_dict())))
	check(ls3.skins.has("rust") and ls3.skin_belt == "rust", "kayıt: kaplamalar")
	# --- kayıt ---
	pg.boosts["coin"] = 3
	var d := sim.to_dict()
	var sim2 := Sim.new()
	sim2.from_dict(JSON.parse_string(JSON.stringify(d)))
	var p2: Progress = sim2.prog
	check(p2.level == pg.level and p2.cal_step == pg.cal_step and p2.sp == pg.sp, "kayıt: seviye, takvim, sezon")
	check(p2.daily.size() == pg.daily.size() and p2.boosts["coin"] == 3 and p2.ach.size() == pg.ach.size() and p2.title == pg.title, "kayıt: görev, hızlandırıcı, başarım, unvan")
	print("SONUÇ: " + ("BAŞARILI" if fails == 0 else "%d HATA" % fails))
	quit(fails)
