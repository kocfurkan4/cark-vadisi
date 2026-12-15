class_name Progress
extends RefCounted
## Oyuncu ilerlemesi: seviye (1-100), günlük ödül takvimi, günlük ve haftalık görevler,
## 28 günlük sezon yolu, hızlandırıcılar ve başarımlar. Gerçek parayla satış yok.

signal leveled(lv: int, reward: Dictionary)
signal achieved(a: Dictionary)

const MAX_LV := 100
const SP_PER_TIER := 30 # 28 günlük sezon için; uzun sezonda orantılı artar
const SEASON_TIERS := 40
# Sezonlar: ilki 15 Aralık 2026 - 15 Mart 2027 (3 ay), sonra her ayın 15'inden 15'ine
const SEASON0 := [2026, 12, 15]
const SEASON1 := [2027, 3, 15]
const BOOST_SECS := 900.0
const THEMES := ["Demir Kış", "Demir Kış", "Cam Bahar", "Cam Bahar", "Cam Bahar", "Bakır Yaz", "Bakır Yaz", "Bakır Yaz", "Kömür Güz", "Kömür Güz", "Kömür Güz", "Demir Kış"]
const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
const UNLOCK_DAILY := 3
const UNLOCK_SEASON := 5

var level := 1
var xp := 0.0
var stats := {} # sayaçlar: built, tiers, quests, cal, d:<ürün>
var cal_step := 0 # takvimde sıradaki gün (0-6)
var cal_last := -1 # son alınan gün numarası
var q_day := -1
var daily := []
var q_week := -1
var weekly := []
var reroll_day := -1
var season := -1
var sp := 0
var s_claimed := {} # kademe -> true
var boosts := {"prod": 0, "coin": 0}
var boost_end := {"prod": 0.0, "coin": 0.0}
var ach := {} # id -> true
var title := ""
var max_seen := 0.0
var fake_now := 0.0 # testler için
var pm := 1.0 # üretim çarpanı (her adımda güncellenir)
var cm := 1.0 # Çark çarpanı
var _sim: WeakRef
var _ach_t := 0.0


func _init(s = null) -> void:
	if s:
		_sim = weakref(s)


func sim() -> Sim:
	return _sim.get_ref() if _sim else null


func reset() -> void:
	level = 1
	xp = 0.0
	stats = {}
	cal_step = 0
	cal_last = -1
	q_day = -1
	daily = []
	q_week = -1
	weekly = []
	reroll_day = -1
	season = -1
	sp = 0
	s_claimed = {}
	boosts = {"prod": 0, "coin": 0}
	boost_end = {"prod": 0.0, "coin": 0.0}
	ach = {}
	title = ""
	max_seen = 0.0


# ================= Zaman =================

func now() -> float:
	return fake_now if fake_now > 0.0 else Time.get_unix_time_from_system()


## Yerel gün numarası (gece yarısı değişir)
func day() -> int:
	var bias := 0
	if fake_now <= 0.0:
		bias = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return int(floor((now() + bias) / 86400.0))


## Yerel gece yarısına kalan saniye
func secs_to_midnight() -> float:
	var bias := 0
	if fake_now <= 0.0:
		bias = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return (day() + 1) * 86400.0 - (now() + bias)


## Pazartesi başlayan hafta numarası
func week() -> int:
	return int(floor((day() + 3) / 7.0))


## Saat geri alındıysa ödül verilmez (ileri alınıp geri dönülünce de yakalanır)
func clock_ok() -> bool:
	return now() >= max_seen - 600.0


# ================= Seviye =================

static func need_xp(lv: int) -> int:
	return int(30 + 12 * pow(lv - 1, 2.3))


func add_xp(n: float) -> void:
	if level >= MAX_LV:
		return
	xp += n
	while level < MAX_LV and xp >= need_xp(level):
		xp -= need_xp(level)
		level += 1
		var r := level_reward(level)
		_give(r)
		leveled.emit(level, r)
	if level >= MAX_LV:
		xp = 0.0


func xp_frac() -> float:
	return 1.0 if level >= MAX_LV else clampf(xp / need_xp(level), 0.0, 1.0)


static func level_reward(lv: int) -> Dictionary:
	var r := {"coins": 40 * lv + 10 * lv * lv / 4}
	if lv % 5 == 0:
		r["coins"] *= 3
		r["prod"] = 1
		r["coin"] = 1
	elif lv % 3 == 0:
		r["prod" if lv % 2 == 0 else "coin"] = 1
	return r


## Seviyeyle açılan içerik (yoksa "")
static func lv_unlock(lv: int) -> String:
	match lv:
		UNLOCK_DAILY:
			return "Günlük görevler açıldı"
		UNLOCK_SEASON:
			return "Sezon yolu açıldı"
		15:
			return "Kademe 4 açıldı"
		30:
			return "Kademe 5 açıldı"
	return ""


func _give(r: Dictionary) -> void:
	var s := sim()
	if s and r.has("coins"):
		s.coins += int(r["coins"])
	for k in ["prod", "coin"]:
		if r.has(k):
			boosts[k] += int(r[k])
	if r.has("xp"):
		add_xp(float(r["xp"]))
	if r.has("sp"):
		add_sp(int(r["sp"]))


static func reward_text(r: Dictionary) -> String:
	var p := []
	if r.has("coins"):
		p.append("%d Çark" % r["coins"])
	if r.has("xp"):
		p.append("%d TP" % r["xp"])
	if r.has("sp"):
		p.append("%d sezon puanı" % r["sp"])
	if r.has("prod"):
		p.append("%d Üretim x2" % r["prod"])
	if r.has("coin"):
		p.append("%d Çark x2" % r["coin"])
	return ", ".join(p)


# ================= Olaylar (Sim çağırır) =================

func on_deliver(item: String, value: int, earned: int) -> void:
	add_xp(value * 0.1)
	var k := "d:" + item
	stats[k] = stats.get(k, 0) + 1
	_quest("dl", item, 1)
	_quest("coins", "", earned)


func on_built(n := 1) -> void:
	stats["built"] = stats.get("built", 0) + n
	_quest("build", "", n)


func on_tier(n := 1) -> void:
	stats["tiers"] = stats.get("tiers", 0) + n
	_quest("tier", "", n)


func on_goal(idx: int) -> void:
	add_xp(mini(50 + 50 * idx, 500))
	add_sp(15)
	_quest("goal", "", 1)


func on_tech() -> void:
	add_xp(100)


func add_sp(n: int) -> void:
	if level >= UNLOCK_SEASON:
		_roll_season()
		sp = mini(sp + n, SEASON_TIERS * sp_per_tier())


## Her simülasyon adımında: süreler, çarpanlar, gün değişimi, başarımlar
func tick(dt: float) -> void:
	var t := now()
	pm = 2.0 if boost_end["prod"] > t else 1.0
	cm = 2.0 if boost_end["coin"] > t else 1.0
	if clock_ok():
		max_seen = maxf(max_seen, t)
	_ach_t += dt
	if _ach_t >= 2.0:
		_ach_t = 0.0
		roll()
		check_ach()


# ================= Hızlandırıcılar =================

func use_boost(k: String) -> bool:
	if boosts.get(k, 0) <= 0:
		return false
	boosts[k] -= 1
	boost_end[k] = maxf(now(), boost_end[k]) + BOOST_SECS
	tick(0.0)
	return true


func boost_left(k: String) -> float:
	return maxf(0.0, boost_end[k] - now())


# ================= Takvim =================

func cal_ready() -> bool:
	return clock_ok() and day() > cal_last


static func cal_reward(step: int, lv: int) -> Dictionary:
	var c := int((80 + 40 * step) * (1.0 + lv / 8.0))
	match step:
		2:
			return {"coins": c, "prod": 1}
		5:
			return {"coins": c, "coin": 1}
		6:
			return {"coins": c * 3, "prod": 2, "coin": 1, "sp": 30}
	return {"coins": c}


func claim_cal() -> Dictionary:
	if not cal_ready():
		return {}
	# bir gün kaçarsa seri sıfırlanmaz, bir gün geri gider
	if cal_last >= 0 and day() - cal_last > 1:
		cal_step = maxi(0, cal_step - 1)
	var r := cal_reward(cal_step, level)
	_give(r)
	cal_last = day()
	cal_step = (cal_step + 1) % 7
	stats["cal"] = stats.get("cal", 0) + 1
	return r


# ================= Görevler =================

## Gün ve hafta değiştiyse görevleri yenile
func roll() -> void:
	if not clock_ok():
		return
	if level >= UNLOCK_DAILY and q_day != day():
		q_day = day()
		daily = _make_quests(3, false, q_day)
	if level >= UNLOCK_DAILY and q_week != week():
		q_week = week()
		weekly = _make_quests(3, true, q_week * 7 + 3)
	_roll_season()


func _roll_season() -> void:
	var sn := season_of(day())
	if sn != season and clock_ok():
		season = sn
		sp = 0
		s_claimed = {}


static func _day_of(y: int, m: int, d: int) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 0, "minute": 0, "second": 0}) / 86400)


## Sezonun başladığı ay (yıl, ay); 0. sezon Aralık 2026
static func _season_month(n: int) -> Array:
	if n <= 0:
		return [SEASON0[0], SEASON0[1]]
	var m: int = SEASON1[1] + n - 1
	return [SEASON1[0] + (m - 1) / 12, (m - 1) % 12 + 1]


static func season_start(n: int) -> int:
	var ym := _season_month(n)
	return _day_of(ym[0], ym[1], 15)


static func season_of(d: int) -> int:
	if d < season_start(1):
		return 0
	var dt := Time.get_date_dict_from_unix_time(d * 86400)
	return (dt["year"] - SEASON1[0]) * 12 + (dt["month"] - SEASON1[1]) - (1 if dt["day"] < 15 else 0) + 1


static func season_len(n: int) -> int:
	return season_start(n + 1) - season_start(n)


func sp_per_tier() -> int:
	return roundi(SP_PER_TIER * season_len(maxi(season, 0)) / 28.0)


func season_name() -> String:
	var ym := _season_month(season)
	if season <= 0:
		return "Demir Kış · ilk sezon"
	return "%s · %s" % [THEMES[ym[1] - 1], MONTHS[ym[1] - 1]]


func season_days_left() -> int:
	return season_start(maxi(season, 0) + 1) - day()


func _coin_rate() -> float:
	var s := sim()
	var r := 0.0
	if s:
		for k in s.rates:
			r += s.rates[k] * Data.item_value(k)
	return r


## Açılmış ve daha önce üretilmiş ürünlerden görev seçer (açılmamış ürün istenmez)
func _make_quests(n: int, big: bool, seed_v: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + (31 if big else 0)
	var s := sim()
	var items := []
	if s:
		for k in Data.ITEMS:
			if stats.get("d:" + k, 0) > 0 or s.rates.has(k):
				items.append(k)
	var span := 3.0 * 3600.0 if big else 900.0
	var kinds := ["dl", "dl", "build", "tier", "coins", "goal"]
	var out := []
	var used := {}
	var guard := 0
	while out.size() < n and guard < 50:
		guard += 1
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		if kind != "dl" and used.has(kind):
			continue
		if kind == "goal" and not big:
			continue
		var q := {"kind": kind, "key": "", "got": 0, "claimed": false}
		match kind:
			"dl":
				if items.is_empty():
					continue
				var it: String = items[rng.randi_range(0, items.size() - 1)]
				if used.has("dl:" + it):
					continue
				used["dl:" + it] = true
				q["key"] = it
				var rate: float = s.rates.get(it, 0.0) if s else 0.0
				q["need"] = maxi(20 if not big else 150, int(snappedf(rate * span, 10)))
			"build":
				q["need"] = 25 if big else 5
			"tier":
				q["need"] = 15 if big else 3
			"coins":
				q["need"] = maxi(2000 if big else 300, int(snappedf(_coin_rate() * span * 0.8, 100)))
			"goal":
				q["need"] = 1
		used[kind] = true
		var mul := 5 if big else 1
		q["r"] = {"xp": (60 + 12 * level) * mul, "coins": maxi(150, int(_coin_rate() * 240.0)) * mul, "sp": (10 if not big else 40)}
		out.append(q)
	return out


static func quest_text(q: Dictionary) -> String:
	match q["kind"]:
		"dl":
			return "%d %s teslim et" % [q["need"], Data.item_name(q["key"])]
		"build":
			return "%d bina kur" % q["need"]
		"tier":
			return "%d kez kademe yükselt" % q["need"]
		"coins":
			return "Teslimattan %d Çark kazan" % q["need"]
		"goal":
			return "%d sipariş tamamla" % q["need"]
	return ""


func _quest(kind: String, key: String, n: int) -> void:
	for list in [daily, weekly]:
		for q in list:
			if q["kind"] == kind and q["key"] == key and q["got"] < q["need"]:
				q["got"] = mini(q["need"], q["got"] + n)


func claim_quest(q: Dictionary) -> bool:
	if q["claimed"] or q["got"] < q["need"]:
		return false
	q["claimed"] = true
	_give(q["r"])
	stats["quests"] = stats.get("quests", 0) + 1
	return true


func can_reroll() -> bool:
	return reroll_day != day()


## Günde bir görevi ücretsiz değiştir
func reroll(i: int) -> bool:
	if not can_reroll() or i < 0 or i >= daily.size() or daily[i]["claimed"]:
		return false
	reroll_day = day()
	var fresh := _make_quests(6, false, day() * 13 + 101)
	for q in fresh:
		var dup := false
		for o in daily:
			if o["kind"] == q["kind"] and o["key"] == q["key"]:
				dup = true
		if not dup:
			daily[i] = q
			return true
	daily[i] = fresh[0]
	return true


# ================= Sezon yolu =================

func season_tier() -> int:
	return mini(SEASON_TIERS, sp / sp_per_tier())


static func season_reward(t: int) -> Dictionary:
	if t == SEASON_TIERS:
		return {"coins": 20000, "prod": 3, "coin": 3}
	if t % 10 == 0:
		return {"coins": 400 * t, "prod": 2}
	match t % 4:
		1:
			return {"coins": 150 * t}
		2:
			return {"prod": 1}
		3:
			return {"coins": 200 * t}
	return {"coin": 1}


func claim_season(t: int) -> bool:
	if s_claimed.has(t) or t > season_tier() or t < 1:
		return false
	s_claimed[t] = true
	_give(season_reward(t))
	return true


# ================= Başarımlar =================

const ACH := [
	["dl100", "İlk Sevkiyat", "total", 100, 50, ""],
	["dl1k", "Bin Paket", "total", 1000, 100, ""],
	["dl10k", "Yük Treni", "total", 10000, 300, ""],
	["dl100k", "Lojistik Ağı", "total", 100000, 800, "Lojistik Ustası"],
	["dl1m", "Milyonluk Hat", "total", 1000000, 2000, ""],
	["iron1k", "İlk 1.000 Külçe", "d:iron", 1000, 150, ""],
	["copper1k", "Bakır Damarı", "d:copper", 1000, 150, ""],
	["steel500", "Çelik Yürek", "d:steel", 500, 250, ""],
	["gear1k", "Dişli Çark", "d:gear", 1000, 250, ""],
	["motor200", "Motor Sesi", "d:motor", 200, 400, ""],
	["chip200", "Devre Kartı", "d:chip", 200, 500, ""],
	["robot100", "Robot Ordusu", "d:robot", 100, 800, ""],
	["drone50", "Gökyüzü", "d:drone", 50, 1000, "Gök Sanayicisi"],
	["drone1k", "Filo", "d:drone", 1000, 3000, ""],
	["b10", "Atölye", "count", 10, 50, ""],
	["b50", "Fabrika", "count", 50, 150, ""],
	["b100", "Sanayi Bölgesi", "count", 100, 400, "Bant Ustası"],
	["b250", "Vadi Dolu", "count", 250, 1000, ""],
	["built500", "Usta İnşaatçı", "built", 500, 600, ""],
	["t1", "İlk Kademe", "tiers", 1, 50, ""],
	["t25", "Yenileme", "tiers", 25, 200, ""],
	["t100", "Modernleşme", "tiers", 100, 600, ""],
	["tmax", "Kademe 5", "maxtier", 5, 500, "Mühendis"],
	["g1", "İlk Sipariş", "goals", 1, 50, ""],
	["g5", "Güvenilir Tedarikçi", "goals", 5, 200, ""],
	["g9", "Drone Teslim", "goals", 9, 800, ""],
	["g15", "Sipariş Makinesi", "goals", 15, 1500, ""],
	["tech5", "Meraklı", "techs", 5, 100, ""],
	["tech15", "Araştırmacı", "techs", 15, 400, ""],
	["techall", "Tüm Ağaç", "techall", 1, 1500, "Mucit"],
	["lv10", "Seviye 10", "lv", 10, 0, ""],
	["lv25", "Seviye 25", "lv", 25, 0, ""],
	["lv50", "Seviye 50", "lv", 50, 0, "Vadi Efendisi"],
	["lv100", "Seviye 100", "lv", 100, 0, "Çark Ustası"],
	["c10k", "Kumbara", "earned", 10000, 100, ""],
	["c1m", "Hazine", "earned", 1000000, 1500, ""],
	["q10", "Görev Adamı", "quests", 10, 200, ""],
	["q100", "Görev Ustası", "quests", 100, 1000, ""],
	["cal7", "Bir Hafta", "cal", 7, 300, ""],
	["season", "Sezon Sonu", "season", SEASON_TIERS, 1500, "Sezon Şampiyonu"],
]


func ach_value(stat: String) -> int:
	var s := sim()
	if s == null:
		return 0
	match stat:
		"total":
			return s.delivered
		"count":
			return s.s.size()
		"maxtier":
			var m := 0
			for a in s.s:
				m = maxi(m, int(s.s[a].get("k", 1)))
			return m
		"goals":
			return s.goal_index
		"techs":
			return s.tech.size()
		"techall":
			return 1 if s.tech.size() >= Data.TECH.size() else 0
		"lv":
			return level
		"earned":
			return s.coins_total
		"season":
			return season_tier()
	return int(stats.get(stat, 0))


func check_ach() -> void:
	for a in ACH:
		if not ach.has(a[0]) and ach_value(a[2]) >= a[3]:
			ach[a[0]] = true
			if a[5] != "":
				title = a[5]
			if a[4] > 0:
				add_xp(a[4])
			achieved.emit({"id": a[0], "name": a[1], "xp": a[4], "title": a[5]})


## Alınmayı bekleyen ödül var mı (kırmızı nokta)
func pending() -> bool:
	if cal_ready():
		return true
	for list in [daily, weekly]:
		for q in list:
			if not q["claimed"] and q["got"] >= q["need"]:
				return true
	for t in range(1, season_tier() + 1):
		if not s_claimed.has(t):
			return true
	return false


# ================= Kayıt =================

func to_dict() -> Dictionary:
	return {"lv": level, "xp": xp, "st": stats, "cs": cal_step, "cl": cal_last, "qd": q_day, "dq": daily,
		"qw": q_week, "wq": weekly, "rr": reroll_day, "sn": season, "sp": sp, "sc": s_claimed.keys(),
		"bo": boosts, "be": boost_end, "ach": ach.keys(), "ti": title, "ms": max_seen}


func from_dict(d: Dictionary) -> void:
	reset()
	level = clampi(int(d.get("lv", 1)), 1, MAX_LV)
	xp = float(d.get("xp", 0.0))
	for k in d.get("st", {}):
		stats[k] = int(d["st"][k])
	cal_step = clampi(int(d.get("cs", 0)), 0, 6)
	cal_last = int(d.get("cl", -1))
	q_day = int(d.get("qd", -1))
	q_week = int(d.get("qw", -1))
	daily = _load_q(d.get("dq", []))
	weekly = _load_q(d.get("wq", []))
	reroll_day = int(d.get("rr", -1))
	season = int(d.get("sn", -1))
	sp = int(d.get("sp", 0))
	for t in d.get("sc", []):
		s_claimed[int(t)] = true
	for k in ["prod", "coin"]:
		boosts[k] = int(d.get("bo", {}).get(k, 0))
		boost_end[k] = float(d.get("be", {}).get(k, 0.0))
	for a in d.get("ach", []):
		ach[str(a)] = true
	title = str(d.get("ti", ""))
	max_seen = float(d.get("ms", 0.0))


static func _load_q(arr) -> Array:
	var out := []
	if not arr is Array:
		return out
	for q in arr:
		if q is Dictionary and q.has("kind") and q.has("need"):
			var r := {}
			for k in q.get("r", {}):
				r[k] = int(q["r"][k])
			out.append({"kind": str(q["kind"]), "key": str(q.get("key", "")), "need": int(q["need"]),
				"got": int(q.get("got", 0)), "claimed": bool(q.get("claimed", false)), "r": r})
	return out
