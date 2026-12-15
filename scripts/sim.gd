class_name Sim
extends RefCounted
## Fabrika simülasyonu: arazi, binalar (1x1 ve 2x2), ürün akışı, siparişler,
## maliyet, araştırma, sis ve çevrimdışı üretim.

signal goal_completed(idx: int, goal: Dictionary)

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MACHINES := ["furnace", "workshop", "assembler", "factory"]
const OUT_CAP := 4
const TUNNEL_RANGE := 6
const MOUNT_FREQ := 0.016
const MOUNT_TH := 0.44
const MOUNT_MIN_DIST := 32.0

# arazi: 0 çimen, 1 su, 2 toprak (kaynak çevresi)
var terrain := PackedByteArray()
var decor := {} # Vector2i -> 1 ağaç, 2 çalı, 3 çiçek, 4 taş
var resources := {} # Vector2i -> kaynak id
var rich := {} # Vector2i -> true: zengin damar karesi (matkap daha hızlı)
var deposits := [] # {t, c, r, first}
var version := 0 # binalar her değiştiğinde artar (görünüm yeniden kurar)

var s := {} # bina çapası (sol üst) -> bina sözlüğü
var occ := {} # kare -> çapa
var goal_index := 0
var goal_progress := {}
var inventory := {}
var unlocked := {}
var research := {}
var delivered := 0
var coins := 0
var coins_total := 0
var tech := {} # açılmış düğümler
var templates := [] # kayıtlı şablonlar
var rates := {} # ürün -> teslim/sn (çevrimdışı hesap için)
var _rate_acc := {}
var _rate_t := 0.0
var prog: Progress
var relays := [] # [merkez Vector2, yarıçap]
var reveal_ver := 0 # açılan alan değişince artar
var decor_changed := []
var edits := {} # arazi düzenlenen kareler (kayda girer)
var skins := {"none": true} # alınmış kaplamalar
var skin_b := "none" # bina kaplaması
var skin_belt := "none" # bant kaplaması
var skin_ver := 0 # bina kurulunca temizlenen ağaç/kaya kareleri (görünüm yeniler)


func _init() -> void:
	prog = Progress.new(self)
	gen_map()
	reset_progress()


func reset_progress() -> void:
	s.clear()
	occ.clear()
	goal_index = 0
	goal_progress = {}
	inventory = {}
	unlocked = {}
	research = {}
	for k in Data.UPGRADES:
		research[k] = 0
	tech = {}
	delivered = 0
	coins = Data.START_COINS
	coins_total = 0
	_apply_tech("start")
	rates = {}
	_rate_acc = {}
	_rate_t = 0.0
	prog.reset()
	unlocked["relay"] = true
	for t in Data.DECOS:
		unlocked[t] = true
	if not edits.is_empty():
		gen_map()
		reveal_ver += 1
	edits = {}
	skins = {"none": true}
	skin_b = "none"
	skin_belt = "none"
	skin_ver += 1
	_sync_relays()


# ================= Harita =================

func idx(p: Vector2i) -> int:
	return p.y * Data.MAP_W + p.x


func terrain_at(p: Vector2i) -> int:
	return terrain[idx(p)] if in_bounds(p) else 1


func gen_map() -> void:
	resources.clear()
	rich.clear()
	decor.clear()
	deposits.clear()
	terrain = PackedByteArray()
	terrain.resize(Data.MAP_W * Data.MAP_H)
	var rng := RandomNumberGenerator.new()
	rng.seed = 731205
	# 1) Maden damarları: önce her türün ilk damarı (sabit uzaklık bandında), sonra ekler
	for t in Data.RESOURCES:
		var rule: Dictionary = Data.ORE_RULES[t]
		var r := rng.randf_range(2.3, 2.6) if rule["lv"] <= 1 else rng.randf_range(2.6, 3.0)
		var lim := Data.reveal_radius(rule["lv"]) - r - 1.0
		var dmin: float = rule["first"][0]
		var dmax: float = minf(rule["first"][1], lim)
		for tries in 4000:
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(dmin, maxf(dmin, dmax))
			var c := Vector2(Data.HUB) + Vector2.from_angle(ang) * dist
			if _deposit_ok(t, c, r):
				deposits.append({"t": t, "c": c, "r": r, "first": true})
				break
	var edge := 7.0
	for round in 60:
		for t in Data.RESOURCES:
			var rule: Dictionary = Data.ORE_RULES[t]
			var have := 0
			for d in deposits:
				if d["t"] == t:
					have += 1
			if have > rule["extra"]:
				continue
			var dmin: float = rule["first"][0] + 6.0
			for tries in 40:
				var c := Vector2(rng.randf_range(edge, Data.MAP_W - edge), rng.randf_range(edge, Data.MAP_H - edge))
				var dist := c.distance_to(Vector2(Data.HUB))
				if dist < dmin:
					continue
				var r := lerpf(2.3, 3.5, clampf((dist - 20.0) / 70.0, 0.0, 1.0)) * rng.randf_range(0.9, 1.1)
				if _deposit_ok(t, c, r):
					deposits.append({"t": t, "c": c, "r": r, "first": false})
					break
	var keep := PackedByteArray() # damar çevresi: göl/tepe gelmez
	keep.resize(Data.MAP_W * Data.MAP_H)
	for d in deposits:
		_blob(d["t"], d["c"], d["r"], rng, d["c"].distance_to(Vector2(Data.HUB)) > Data.RICH_DIST)
		var rr: float = d["r"] + 2.0
		for y in range(floori(d["c"].y - rr), ceili(d["c"].y + rr) + 1):
			for x in range(floori(d["c"].x - rr), ceili(d["c"].x + rr) + 1):
				if in_bounds(Vector2i(x, y)) and Vector2(x, y).distance_to(d["c"]) <= rr:
					keep[idx(Vector2i(x, y))] = 1
	# 2) Göller ve tepeler: kuleye ve damarlara değmez
	var water := FastNoiseLite.new()
	water.seed = 4242
	water.frequency = 0.03
	var hill := FastNoiseLite.new()
	hill.seed = 777
	hill.frequency = 0.035
	# dağlar: dış bölgelerde sırt gürültüsüyle sıradağlar (15 Aralık 2026)
	var mount := FastNoiseLite.new()
	mount.seed = 9091
	mount.frequency = MOUNT_FREQ
	mount.fractal_type = FastNoiseLite.FRACTAL_FBM
	mount.fractal_octaves = 3
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			if resources.has(p):
				continue
			if keep[idx(p)] == 1:
				continue
			var hd := Vector2(p - Data.HUB).length()
			if hd > MOUNT_MIN_DIST and mount.get_noise_2d(x, y) > MOUNT_TH:
				terrain[idx(p)] = 4
			elif water.get_noise_2d(x, y) > 0.33 and hd > 14.0:
				terrain[idx(p)] = 1
			elif hill.get_noise_2d(x, y) > 0.36 and hd > 16.0:
				terrain[idx(p)] = 3
	# 3) Kuleden her damara karadan yol olsun: yoksa düz bir toprak geçit aç
	var reach := _reachable()
	for d in deposits:
		var target := Vector2i(roundi(d["c"].x), roundi(d["c"].y))
		if reach.has(target):
			continue
		var steps := int(d["c"].distance_to(Vector2(Data.HUB))) * 2
		for i in steps + 1:
			var q := Vector2(Data.HUB).lerp(d["c"], float(i) / steps)
			for o in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)]:
				var c: Vector2i = Vector2i(roundi(q.x), roundi(q.y)) + o
				if in_bounds(c) and terrain[idx(c)] != 0 and terrain[idx(c)] != 2:
					terrain[idx(c)] = 2
		reach = _reachable()
	# kaynak çevresi toprak
	for p in resources:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q: Vector2i = p + Vector2i(dx, dy)
				if in_bounds(q) and terrain[idx(q)] == 0:
					terrain[idx(q)] = 2
	# süsler
	var forest := FastNoiseLite.new()
	forest.seed = 99
	forest.frequency = 0.06
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			if terrain[idx(p)] != 0 or resources.has(p) or _hub_dist(p) <= 3:
				continue
			var f := forest.get_noise_2d(x, y)
			var r := rng.randf()
			# sade: orman öbekleri, çok seyrek kaya; dağ eteğinde düşmüş kayalar
			var foot := false
			for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				if terrain_at(p + d) == 4:
					foot = true
					break
			if foot and r < 0.22:
				decor[p] = 4
			elif f > 0.32 and r < 0.42:
				decor[p] = 1
			elif r < 0.004:
				decor[p] = 4


## Yeni damar kurallara uyuyor mu: harita içinde, kuleden uzak, diğer damarlarla arası yeterli
func _deposit_ok(t: String, c: Vector2, r: float) -> bool:
	if c.x < r + 3 or c.y < r + 3 or c.x > Data.MAP_W - r - 3 or c.y > Data.MAP_H - r - 3:
		return false
	if c.distance_to(Vector2(Data.HUB)) < r + 4.0:
		return false
	for d in deposits:
		var gap: float = c.distance_to(d["c"]) - r - d["r"]
		if gap < (Data.SAME_GAP if d["t"] == t else Data.DIFF_GAP):
			return false
	return true


## Kuleden karadan (su ve tepe dışı) ulaşılabilen kareler
func _reachable() -> Dictionary:
	var seen := {Data.HUB: true}
	var q := [Data.HUB]
	var i := 0
	while i < q.size():
		var p: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = p + d
			if in_bounds(n) and not seen.has(n) and terrain[idx(n)] != 1 and terrain[idx(n)] != 3 and terrain[idx(n)] != 4:
				seen[n] = true
				q.append(n)
	return seen


func _blob(t: String, c: Vector2, r: float, rng: RandomNumberGenerator, is_rich := false) -> void:
	var ri := ceili(r) + 1
	var ci := Vector2i(roundi(c.x), roundi(c.y))
	for y in range(-ri, ri + 1):
		for x in range(-ri, ri + 1):
			var p := ci + Vector2i(x, y)
			var dd := (Vector2(p) - c).length() + rng.randf() * 0.9
			if dd <= r and in_bounds(p) and _hub_dist(p) > 2:
				resources[p] = t
				terrain[idx(p)] = 2
				if is_rich:
					rich[p] = true


func _hub_dist(p: Vector2i) -> int:
	return maxi(absi(p.x - Data.HUB.x), absi(p.y - Data.HUB.y))


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < Data.MAP_W and p.y < Data.MAP_H


func is_hub(p: Vector2i) -> bool:
	return _hub_dist(p) <= 1


func revealed(p: Vector2i) -> bool:
	return fog_dist(p) <= 0.0


## Açık alanın kenarına uzaklık (içerideyse eksi): ana kule ve Aktarma Kuleleri
func fog_dist(p: Vector2i) -> float:
	var d := Vector2(p - Data.HUB).length() - Data.reveal_radius(research.get("explore", 0))
	for r in relays:
		d = minf(d, (Vector2(p) + Vector2(0.5, 0.5)).distance_to(r[0]) - r[1])
	return d


# ================= Arazi düzenleme =================

func land_kind(p: Vector2i) -> String:
	if not in_bounds(p) or resources.has(p):
		return ""
	match terrain_at(p):
		1:
			return "water"
		3:
			return "hill"
		4:
			return ""
	match decor.get(p, 0):
		1:
			return "tree"
		4:
			return "rock"
	return ""


## Büyüdükçe pahalanır: her 100 düzenleme fiyatı bir kat artırır
func land_cost(kind: String) -> int:
	return int(Data.LAND_COST.get(kind, 0) * (1.0 + edits.size() / 100.0))


func land_err(p: Vector2i) -> String:
	if prog.level < Data.LAND_LV:
		return "Arazi düzenleme: Seviye %d" % Data.LAND_LV
	if not revealed(p):
		return "Sisli bölge"
	if occ.has(p) or is_hub(p):
		return "Burası dolu"
	var k := land_kind(p)
	if k == "":
		return "Düzenlenecek bir şey yok" if terrain_at(p) != 4 else "Dağ düzlenemez"
	if coins < land_cost(k):
		return "Yetersiz Çark: %d gerekli" % land_cost(k)
	return ""


## Ağaç keser, kaya kırar, gölü kurutur ya da tepeyi düzler
func landscape(p: Vector2i) -> String:
	var err := land_err(p)
	if err != "":
		return err
	var k := land_kind(p)
	coins -= land_cost(k)
	_apply_edit(p)
	edits[p] = true
	return ""


func _apply_edit(p: Vector2i) -> void:
	if decor.has(p):
		decor.erase(p)
		decor_changed.append(p)
	var t := terrain_at(p)
	if t == 1 or t == 3:
		terrain[idx(p)] = 0
		reveal_ver += 1


# ================= Süs ve kaplama =================

func skin_err(id: String) -> String:
	if not Data.SKINS.has(id):
		return "Yok"
	if skins.has(id):
		return ""
	if prog.level < Data.SKINS[id]["lv"]:
		return "Seviye %d" % Data.SKINS[id]["lv"]
	if coins < Data.SKINS[id]["cost"]:
		return "Çark yetmiyor"
	return ""


func buy_skin(id: String) -> bool:
	if skins.has(id) or skin_err(id) != "":
		return false
	coins -= int(Data.SKINS[id]["cost"])
	skins[id] = true
	return true


func set_skin(slot: String, id: String) -> bool:
	if not skins.has(id):
		return false
	if slot == "belt":
		skin_belt = id
	else:
		skin_b = id
	skin_ver += 1
	version += 1
	return true


func relay_count() -> int:
	var n := 0
	for a in s:
		if s[a]["t"] == "relay":
			n += 1
	return n


## Aktarma Kulesi kurulamıyorsa sebebi
func relay_lock() -> String:
	var n := relay_count()
	if n >= Data.RELAY_LV.size():
		return "Hepsi kuruldu"
	if prog.level < Data.RELAY_LV[n]:
		return "Seviye %d" % Data.RELAY_LV[n]
	return ""


func relay_mats(n := -1) -> Dictionary:
	if n < 0:
		n = relay_count()
	return Data.RELAY_COST[mini(n, Data.RELAY_COST.size() - 1)][1]


func _sync_relays() -> void:
	var out := []
	for a in s:
		if s[a]["t"] == "relay":
			out.append([Vector2(a) + Vector2(1, 1), Data.RELAY_R + 4.0 * (int(s[a].get("k", 1)) - 1)])
	if str(out) != str(relays):
		relays = out
		reveal_ver += 1


# ================= Hızlar =================

func belt_speed() -> float:
	return 2.0 + 0.6 * research["belt"]


func drill_period() -> float:
	return 1.5 / (1.0 + 0.3 * research["drill"])


func machine_mult() -> float:
	return 1.0 + 0.25 * research["machine"]


# ================= Kademeler =================

const TIER_SPEED := [1.0, 1.5, 2.0, 2.5, 3.0]
const TIER_MAX := 5
## Kademe 4 ve 5 için gereken sipariş sırası (oyuncu seviyesi gelene kadar)
const TIER_GATE := {4: 15, 5: 30} # oyuncu seviyesi


static func tierable(t: String) -> bool:
	return not (t in ["belt", "splitter", "tunnel"]) and not Data.DECOS.has(t)


func tier_of(a: Vector2i) -> int:
	return int(s[a].get("k", 1)) if s.has(a) else 1


func tier_mult(b: Dictionary) -> float:
	return TIER_SPEED[clampi(int(b.get("k", 1)), 1, TIER_MAX) - 1]


## to kademesine çıkmanın bedeli (bir önceki kademeden)
func tier_cost(t: String, to: int) -> int:
	var base := 3000.0 if t == "relay" else maxf(50.0, building_cost(t) * 5.0)
	return int(round(base * pow(2.5, to - 2) / 10.0)) * 10


## Kademe kilitliyse sebebi, değilse ""
func tier_lock(to: int) -> String:
	if to > TIER_MAX:
		return "En yüksek kademe"
	if TIER_GATE.has(to) and prog.level < TIER_GATE[to]:
		return "Seviye %d" % TIER_GATE[to]
	return ""


func can_tier_up(a: Vector2i) -> String:
	if not s.has(a) or not tierable(s[a]["t"]):
		return "Geliştirilemez"
	var to := tier_of(a) + 1
	var l := tier_lock(to)
	if l != "":
		return l
	if coins < tier_cost(s[a]["t"], to):
		return "Çark yetmiyor"
	return ""


func tier_up(a: Vector2i) -> bool:
	if can_tier_up(a) != "":
		return false
	var to := tier_of(a) + 1
	coins -= tier_cost(s[a]["t"], to)
	s[a]["k"] = to
	version += 1
	_sync_relays()
	prog.on_tier(1)
	return true


## Bir türün bütün binalarını "to" kademesine çıkarmanın toplam bedeli ve kaç bina değişeceği
func bulk_plan(t: String, to: int) -> Dictionary:
	var cost := 0
	var n := 0
	for a in s:
		if s[a]["t"] != t:
			continue
		var k: int = s[a].get("k", 1)
		if k >= to:
			continue
		n += 1
		for j in range(k + 1, to + 1):
			cost += tier_cost(t, j)
	return {"cost": cost, "n": n}


func count_of(t: String) -> int:
	var n := 0
	for a in s:
		if s[a]["t"] == t:
			n += 1
	return n


func min_tier(t: String) -> int:
	var m := 99
	for a in s:
		if s[a]["t"] == t:
			m = mini(m, int(s[a].get("k", 1)))
	return 1 if m == 99 else m


## Türün en düşük kademedeki binalarını sırayla bir kademe yükseltir; yükseltilen sayısını döndürür.
func bulk_tier_up(t: String, to: int) -> int:
	if tier_lock(to) != "":
		return 0
	var done := 0
	var keys := s.keys()
	keys.sort_custom(func(x, y): return int(s[x].get("k", 1)) < int(s[y].get("k", 1)))
	for a in keys:
		if s[a]["t"] != t:
			continue
		while int(s[a].get("k", 1)) < to and coins >= tier_cost(t, int(s[a].get("k", 1)) + 1):
			coins -= tier_cost(t, int(s[a].get("k", 1)) + 1)
			s[a]["k"] = int(s[a].get("k", 1)) + 1
			done += 1
	if done > 0:
		version += 1
		_sync_relays()
		prog.on_tier(done)
	return done


# ================= Yapı işlemleri =================

func cells_of(a: Vector2i, t: String) -> Array:
	var n := Data.size_of(t)
	var out := []
	for y in n:
		for x in n:
			out.append(a + Vector2i(x, y))
	return out


func anchor_at(p: Vector2i) -> Variant:
	return occ.get(p)


func building_at(p: Vector2i) -> Dictionary:
	var a = occ.get(p)
	return s[a] if a != null else {}


func building_cost(t: String) -> int:
	if t == "relay":
		return Data.RELAY_COST[mini(relay_count(), Data.RELAY_COST.size() - 1)][0]
	return int(Data.info(t)["cost"])


func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if inventory.get(k, 0) < cost[k]:
			return false
	return true


func cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost:
		parts.append("%d %s" % [cost[k], Data.item_name(k)])
	return ", ".join(parts)


func can_place(t: String, a: Vector2i, check_cost := true) -> String:
	if not unlocked.get(t, false):
		return "Kilitli: Teknoloji ağacından aç"
	for p in cells_of(a, t):
		if not in_bounds(p):
			return "Harita dışı"
		if not revealed(p):
			return "Sisli bölge: Araştırma > Keşif"
		if is_hub(p):
			return "Merkezin üstüne kurulamaz"
		if terrain_at(p) == 1:
			return "Suya kurulamaz (Tünel kullan)"
		if terrain_at(p) == 3:
			return "Tepeye kurulamaz (Tünel kullan)"
		if terrain_at(p) == 4:
			return "Dağa kurulamaz (geçitten dolaş)"
		if occ.has(p):
			return "Burası dolu"
	if t == "drill" and not resources.has(a):
		return "Matkap yalnızca kaynak karesine kurulur"
	if Data.DECOS.has(t) and prog.level < Data.DECOS[t]["lv"]:
		return "%s: Seviye %d" % [Data.DECOS[t]["name"], Data.DECOS[t]["lv"]]
	if t == "relay":
		var rl := relay_lock()
		if rl != "":
			return "Aktarma Kulesi: " + rl
		if check_cost and not can_afford(relay_mats()):
			var need := []
			for k in relay_mats():
				need.append("%d %s" % [relay_mats()[k], Data.item_name(k)])
			return "Gerekli: " + ", ".join(need)
	if check_cost and coins < building_cost(t):
		return "Yetersiz Çark: %d gerekli" % building_cost(t)
	return ""


func place(t: String, a: Vector2i, rot: int, check_cost := true) -> String:
	var err := can_place(t, a, check_cost)
	if err != "":
		return err
	if check_cost:
		if t == "relay":
			var mats := relay_mats()
			for k in mats:
				inventory[k] -= mats[k]
		coins -= building_cost(t)
		prog.on_built(1)
	s[a] = {"t": t, "r": rot % 4, "rec": "", "it": "", "p": 0.0, "tm": 0.0, "c": false,
		"in": {}, "out": [], "oi": 0, "cin": rot % 4, "tq": [], "pt": null}
	for p in cells_of(a, t):
		occ[p] = a
		if decor.has(p):
			# kurulan bina ağacı ve kayayı temizler
			decor.erase(p)
			decor_changed.append(p)
	update_topology()
	return ""


## Kaldırır, bedeli iade eder. Kaldırılan binanın kopyasını döndürür.
func remove_at(p: Vector2i) -> Dictionary:
	var a = occ.get(p)
	if a == null:
		return {}
	var b: Dictionary = s[a]
	for c in cells_of(a, b["t"]):
		occ.erase(c)
	s.erase(a)
	coins += building_cost(b["t"])
	if b["t"] == "relay":
		var mats := relay_mats()
		for k in mats:
			inventory[k] = inventory.get(k, 0) + mats[k]
	var k: int = b.get("k", 1)
	for j in range(2, k + 1):
		coins += tier_cost(b["t"], j)
	update_topology()
	return {"a": a, "t": b["t"], "r": b["r"], "rec": b["rec"], "k": k}


func rotate_at(p: Vector2i, rot := -1) -> void:
	var a = occ.get(p)
	if a == null:
		return
	s[a]["r"] = (s[a]["r"] + 1) % 4 if rot < 0 else rot % 4
	update_topology()


func set_recipe(p: Vector2i, rec: String) -> void:
	var a = occ.get(p)
	if a == null:
		return
	var b: Dictionary = s[a]
	if b["rec"] == rec:
		return
	# içerdeki malzemeyi kaybetme: Merkeze iade et
	for k in b["in"]:
		inventory[k] = inventory.get(k, 0) + b["in"][k]
	b["rec"] = rec
	b["in"] = {}
	b["c"] = false
	b["tm"] = 0.0


func recipes_for(m: String) -> Array:
	var out := []
	for k in Data.RECIPES:
		if Data.RECIPES[k]["m"] == m and unlocked.get("r:" + k, false):
			out.append(k)
	return out


## Bantların kıvrım yönünü ve tünel eşlerini hesaplar.
func update_topology() -> void:
	version += 1
	_sync_relays()
	for a in s:
		var b: Dictionary = s[a]
		if b["t"] == "belt":
			b["cin"] = _belt_in(a, b["r"])
		elif b["t"] == "tunnel":
			b["pt"] = null
			for i in range(1, TUNNEL_RANGE + 2):
				var q: Vector2i = a + DIRS[b["r"]] * i
				var o = occ.get(q)
				if o != null and s[o]["t"] == "tunnel" and s[o]["r"] == b["r"]:
					b["pt"] = o
					break


func _feeds(from: Vector2i, d: int) -> bool:
	var a = occ.get(from)
	if a == null:
		return false
	var b: Dictionary = s[a]
	match b["t"]:
		"belt", "drill", "tunnel":
			return b["r"] == d
		"splitter":
			return b["r"] != (d + 2) % 4
	return b["r"] == d # makine


func _belt_in(p: Vector2i, r: int) -> int:
	if _feeds(p - DIRS[r], r):
		return r
	var right := (r + 1) % 4
	var left := (r + 3) % 4
	var fr := _feeds(p - DIRS[right], right)
	var fl := _feeds(p - DIRS[left], left)
	if fr and not fl:
		return right
	if fl and not fr:
		return left
	return r


# ================= Simülasyon =================

func step(dt: float) -> void:
	var bs := belt_speed()
	var dp := drill_period()
	prog.tick(dt)
	var mm := machine_mult() * prog.pm
	for a in s.keys():
		if not s.has(a):
			continue
		var b: Dictionary = s[a]
		match b["t"]:
			"belt":
				if b["it"] != "":
					b["p"] = minf(1.0, b["p"] + bs * dt)
					if b["p"] >= 1.0 and push(a + DIRS[b["r"]], b["it"], b["r"]):
						b["it"] = ""
						b["p"] = 0.0
			"drill":
				if resources.has(a):
					b["tm"] = minf(dp, b["tm"] + dt * tier_mult(b) * prog.pm * (Data.RICH_MULT if rich.has(a) else 1.0))
					if b["out"].is_empty() and b["tm"] >= dp:
						b["out"].append(resources[a])
						b["tm"] = 0.0
				if not b["out"].is_empty() and push(a + DIRS[b["r"]], b["out"][0], b["r"]):
					b["out"].pop_front()
			"splitter":
				_splitter(a, b)
			"tunnel":
				_tunnel(a, b, dt, bs)
			"relay", "bench", "lamp", "garden", "flag", "statue", "fountain":
				pass
			_:
				_machine(b, dt * mm * tier_mult(b))
				_machine_out(a, b)
	_rate_t += dt
	if _rate_t >= 30.0:
		for k in _rate_acc.keys() + rates.keys():
			var now: float = _rate_acc.get(k, 0) / _rate_t
			rates[k] = lerpf(rates.get(k, now), now, 0.5)
			if rates[k] < 0.001:
				rates.erase(k)
		_rate_acc = {}
		_rate_t = 0.0


func _splitter(a: Vector2i, b: Dictionary) -> void:
	if b["it"] == "":
		return
	var back: int = (int(b["p"]) + 2) % 4 # p = giriş yönü (hareket)
	var order := [b["r"], (b["r"] + 1) % 4, (b["r"] + 3) % 4]
	for i in 3:
		var d: int = order[(b["oi"] + i) % 3]
		if d == back:
			continue
		if push(a + DIRS[d], b["it"], d):
			b["it"] = ""
			b["oi"] = (b["oi"] + i + 1) % 3
			return


func _tunnel(a: Vector2i, b: Dictionary, dt: float, bs: float) -> void:
	# çıkış: out tamponunu ileri ver
	if not b["out"].is_empty() and push(a + DIRS[b["r"]], b["out"][0], b["r"]):
		b["out"].pop_front()
	if b["pt"] == null or not s.has(b["pt"]):
		return
	var exit_b: Dictionary = s[b["pt"]]
	for q in b["tq"]:
		q[1] -= dt
	while not b["tq"].is_empty() and b["tq"][0][1] <= 0.0 and exit_b["out"].size() < OUT_CAP:
		exit_b["out"].append(b["tq"][0][0])
		b["tq"].pop_front()


func _machine(b: Dictionary, dt: float) -> void:
	if b["rec"] == "":
		return
	var rec: Dictionary = Data.RECIPES[b["rec"]]
	if b["c"]:
		b["tm"] -= dt
		if b["tm"] <= 0.0:
			for i in rec["n"]:
				b["out"].append(b["rec"])
			b["c"] = false
			b["tm"] = 0.0
		return
	if b["out"].size() + rec["n"] > OUT_CAP:
		return
	for k in rec["in"]:
		if b["in"].get(k, 0) < rec["in"][k]:
			return
	for k in rec["in"]:
		b["in"][k] -= rec["in"][k]
	b["c"] = true
	b["tm"] = rec["t"]


## 2x2 makinenin ön yüzündeki iki çıkış karesi
func out_cells(a: Vector2i, b: Dictionary) -> Array:
	var n := Data.size_of(b["t"])
	var r: int = b["r"]
	var out := []
	for i in n:
		match r:
			0: out.append(a + Vector2i(n, i))
			1: out.append(a + Vector2i(i, n))
			2: out.append(a + Vector2i(-1, i))
			3: out.append(a + Vector2i(i, -1))
	return out


func _machine_out(a: Vector2i, b: Dictionary) -> void:
	if b["out"].is_empty():
		return
	var cells := out_cells(a, b)
	for i in cells.size():
		var k: int = (b["oi"] + i) % cells.size()
		if push(cells[k], b["out"][0], b["r"]):
			b["out"].pop_front()
			b["oi"] = (k + 1) % cells.size()
			return


## dir: ürünün hareket yönü. Hedef kabul ederse true.
func push(target: Vector2i, item: String, dir: int) -> bool:
	if is_hub(target):
		deliver(item)
		return true
	var a = occ.get(target)
	if a == null:
		return false
	var b: Dictionary = s[a]
	var entry_face := (dir + 2) % 4
	match b["t"]:
		"relay":
			deliver(item)
			return true
		"belt":
			if b["it"] == "" and b["r"] != entry_face:
				b["it"] = item
				b["p"] = 0.0
				return true
			return false
		"drill":
			return false
		"splitter":
			if b["it"] == "":
				b["it"] = item
				b["p"] = float(dir)
				return true
			return false
		"tunnel":
			# yalnızca arkadan girer; eşi varsa yer altına, yoksa çıkış gibi davranır
			if dir != b["r"]:
				return false
			if b["pt"] != null and s.has(b["pt"]):
				if b["tq"].size() >= 3:
					return false
				var dist := Vector2(b["pt"] - a).length()
				b["tq"].append([item, dist / belt_speed()])
				return true
			if b["out"].size() < 1:
				b["out"].append(item)
				return true
			return false
	# makine
	if b["r"] == entry_face:
		return false
	if b["rec"] == "":
		for k in recipes_for(b["t"]):
			if Data.RECIPES[k]["in"].has(item):
				b["rec"] = k
				break
		if b["rec"] == "":
			return false
	var need: int = Data.RECIPES[b["rec"]]["in"].get(item, 0)
	if need == 0 or b["in"].get(item, 0) >= need * 2 + 1:
		return false
	b["in"][item] = b["in"].get(item, 0) + 1
	return true


func deliver(item: String, track := true) -> void:
	delivered += 1
	var v := Data.item_value(item)
	var earned := v * (int(prog.cm) if track else 1)
	coins += earned
	coins_total += earned
	prog.on_deliver(item, v, earned)
	inventory[item] = inventory.get(item, 0) + 1
	if track:
		_rate_acc[item] = _rate_acc.get(item, 0) + 1
	var g := Data.goal(goal_index)
	var need: Dictionary = g["need"]
	if need.has(item) and goal_progress.get(item, 0) < need[item]:
		goal_progress[item] = goal_progress.get(item, 0) + 1
		if goal_done():
			coins += int(g.get("reward", 0))
			goal_index += 1
			goal_progress = {}
			prog.on_goal(goal_index - 1)
			goal_completed.emit(goal_index - 1, g)


func goal_done() -> bool:
	var need: Dictionary = Data.goal(goal_index)["need"]
	for k in need:
		if goal_progress.get(k, 0) < need[k]:
			return false
	return true


func goal_fraction() -> float:
	var need: Dictionary = Data.goal(goal_index)["need"]
	var have := 0
	var total := 0
	for k in need:
		total += need[k]
		have += mini(need[k], goal_progress.get(k, 0))
	return float(have) / maxf(1.0, total)


## Kapalıyken geçen süre için üretim ekler. Eklenenleri döndürür.
func apply_offline(seconds: float) -> Dictionary:
	var gained := {}
	seconds = clampf(seconds, 0.0, 8.0 * 3600.0)
	if seconds < 60.0:
		return gained
	var eff := Data.offline_eff(research.get("night", 0))
	for k in rates:
		var n := mini(int(rates[k] * seconds * eff), 30000)
		if n > 0:
			gained[k] = n
			for i in n:
				deliver(k, false)
	return gained


# ================= Teknoloji ağacı =================

func _apply_tech(id: String) -> void:
	tech[id] = true
	for g in Data.TECH[id]["give"]:
		var k: String = g.substr(2)
		match g.substr(0, 2):
			"b:":
				unlocked[k] = true
			"r:":
				unlocked["r:" + k] = true
			"u:":
				research[k] = research.get(k, 0) + 1


func tech_state(id: String) -> String:
	if tech.has(id):
		return "done"
	for p in Data.TECH[id]["parents"]:
		if not tech.has(p):
			return "locked"
	return "open"


func can_unlock(id: String) -> bool:
	return tech_state(id) == "open" and can_afford(Data.TECH[id]["cost"])


func unlock_tech(id: String) -> bool:
	if not can_unlock(id):
		return false
	var c: Dictionary = Data.TECH[id]["cost"]
	for i in c:
		inventory[i] -= c[i]
	_apply_tech(id)
	prog.on_tech()
	return true


# ================= Şablonlar =================

## Dikdörtgen bölgedeki binaları şablon olarak döndürür (çapa bölgenin içindeyse).
func capture(r: Rect2i) -> Dictionary:
	var cells := []
	var cost := 0
	for a in s:
		if r.has_point(a):
			var b: Dictionary = s[a]
			cells.append([a.x - r.position.x, a.y - r.position.y, b["t"], b["r"], b["rec"]])
			cost += building_cost(b["t"])
	return {"name": "", "w": r.size.x, "h": r.size.y, "cells": cells, "cost": cost}


## Şablonu 90 derece saat yönünde döndürür.
static func rotate_template(tp: Dictionary) -> Dictionary:
	var out := tp.duplicate(true)
	var h: int = tp["h"]
	out["w"] = tp["h"]
	out["h"] = tp["w"]
	out["cells"] = []
	for c in tp["cells"]:
		var n := Data.size_of(c[2])
		# (x,y) -> (h - 1 - y - (n-1), x)
		out["cells"].append([h - y_of(c) - n, c[0], c[2], (int(c[3]) + 1) % 4, c[4]])
	return out


static func y_of(c: Array) -> int:
	return int(c[1])


## Her hücre için [çapa, tip, yön, geçerli mi]
func template_preview(tp: Dictionary, at: Vector2i) -> Array:
	var out := []
	var budget := coins
	for c in tp["cells"]:
		var a := at + Vector2i(int(c[0]), int(c[1]))
		var t: String = c[2]
		var ok := can_place(t, a, false) == "" and budget >= building_cost(t)
		if ok:
			budget -= building_cost(t)
		out.append([a, t, int(c[3]), ok])
	return out


func place_template(tp: Dictionary, at: Vector2i) -> Array:
	var placed := []
	for c in tp["cells"]:
		var a := at + Vector2i(int(c[0]), int(c[1]))
		if place(c[2], a, int(c[3])) == "":
			if c[4] != "" and unlocked.get("r:" + str(c[4]), false):
				s[a]["rec"] = c[4]
			placed.append(a)
	return placed


# ================= Kayıt =================

func to_dict() -> Dictionary:
	var arr := []
	for a in s:
		var b: Dictionary = s[a]
		arr.append([a.x, a.y, b["t"], b["r"], b["rec"], b["it"], b["in"], b["out"], int(b.get("k", 1))])
	return {"v": Data.SAVE_VERSION, "s": arr, "gi": goal_index, "gp": goal_progress, "inv": inventory,
		"tech": tech.keys(), "dl": delivered, "rt": rates, "co": coins, "ct": coins_total, "tp": templates,
		"pg": prog.to_dict(), "ed": edits.keys().map(func(p): return [p.x, p.y]),
		"sk": skins.keys(), "skb": skin_b, "skt": skin_belt, "at": Time.get_unix_time_from_system()}


func from_dict(d: Dictionary) -> bool:
	if int(d.get("v", 1)) != Data.SAVE_VERSION:
		return false
	reset_progress()
	goal_index = int(d.get("gi", 0))
	inventory = {}
	for k in d.get("gp", {}):
		goal_progress[k] = int(d["gp"][k])
	for k in d.get("inv", {}):
		inventory[k] = int(d["inv"][k])
	for k in d.get("tech", []):
		if Data.TECH.has(k) and not tech.has(k):
			_apply_tech(k)
	coins = int(d.get("co", Data.START_COINS))
	coins_total = int(d.get("ct", 0))
	templates = d.get("tp", [])
	if d.get("pg") is Dictionary:
		prog.from_dict(d["pg"])
	for e in d.get("ed", []):
		var ep := Vector2i(int(e[0]), int(e[1]))
		if in_bounds(ep):
			edits[ep] = true
			_apply_edit(ep)
	decor_changed.clear()
	for k in d.get("sk", []):
		if Data.SKINS.has(str(k)):
			skins[str(k)] = true
	skin_b = str(d.get("skb", "none")) if skins.has(str(d.get("skb", "none"))) else "none"
	skin_belt = str(d.get("skt", "none")) if skins.has(str(d.get("skt", "none"))) else "none"
	skin_ver += 1
	for k in d.get("rt", {}):
		rates[k] = float(d["rt"][k])
	delivered = int(d.get("dl", 0))
	for e in d.get("s", []):
		var a := Vector2i(int(e[0]), int(e[1]))
		var t := str(e[2])
		if not Data.is_buildable(t):
			continue
		var inb := {}
		for k in e[6]:
			inb[k] = int(e[6][k])
		var outb := []
		for k in e[7]:
			outb.append(str(k))
		s[a] = {"t": t, "r": int(e[3]), "rec": str(e[4]), "it": str(e[5]), "p": 0.0, "tm": 0.0,
			"c": false, "in": inb, "out": outb, "oi": 0, "cin": int(e[3]), "tq": [], "pt": null,
			"k": int(e[8]) if e.size() > 8 else 1}
		for p in cells_of(a, t):
			occ[p] = a
	# binaların altındaki ağaç ve kayalar (harita her açılışta yeniden üretilir)
	for p in occ:
		decor.erase(p)
	decor_changed.clear()
	update_topology()
	return true
