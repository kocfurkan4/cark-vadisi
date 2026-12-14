class_name Sim
extends RefCounted
## Fabrika simülasyonu: arazi, binalar (1x1 ve 2x2), ürün akışı, siparişler,
## maliyet, araştırma, sis ve çevrimdışı üretim.

signal goal_completed(idx: int, goal: Dictionary)

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MACHINES := ["furnace", "workshop", "assembler", "factory"]
const OUT_CAP := 4
const TUNNEL_RANGE := 6
const START_GIFT := {"iron": 30}

# arazi: 0 çimen, 1 su, 2 toprak (kaynak çevresi)
var terrain := PackedByteArray()
var decor := {} # Vector2i -> 1 ağaç, 2 çalı, 3 çiçek, 4 taş
var resources := {} # Vector2i -> kaynak id

var s := {} # bina çapası (sol üst) -> bina sözlüğü
var occ := {} # kare -> çapa
var goal_index := 0
var goal_progress := {}
var inventory := {}
var unlocked := {}
var research := {}
var delivered := 0
var rates := {} # ürün -> teslim/sn (çevrimdışı hesap için)
var _rate_acc := {}
var _rate_t := 0.0


func _init() -> void:
	gen_map()
	reset_progress()


func reset_progress() -> void:
	s.clear()
	occ.clear()
	goal_index = 0
	goal_progress = {}
	inventory = START_GIFT.duplicate()
	unlocked = {"belt": true, "drill": true}
	research = {}
	for k in Data.RESEARCH_ORDER:
		research[k] = 0
	delivered = 0
	rates = {}
	_rate_acc = {}
	_rate_t = 0.0


# ================= Harita =================

func idx(p: Vector2i) -> int:
	return p.y * Data.MAP_W + p.x


func terrain_at(p: Vector2i) -> int:
	return terrain[idx(p)] if in_bounds(p) else 1


func gen_map() -> void:
	resources.clear()
	decor.clear()
	terrain = PackedByteArray()
	terrain.resize(Data.MAP_W * Data.MAP_H)
	var rng := RandomNumberGenerator.new()
	rng.seed = 731205
	var water := FastNoiseLite.new()
	water.seed = 4242
	water.frequency = 0.045
	var forest := FastNoiseLite.new()
	forest.seed = 99
	forest.frequency = 0.08
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			var d := Vector2(p - Data.HUB).length()
			var w := water.get_noise_2d(x, y)
			terrain[idx(p)] = 1 if (w > 0.32 and d > 10.0) else 0
	# kaynak damarları: [kaynak, uzaklık, açı]
	var plan := [
		["ore_iron", 6.0, 0.3], ["ore_copper", 8.0, 2.2], ["coal", 10.0, 4.0], ["sand", 10.0, 5.3],
		["ore_iron", 15.0, 3.2], ["ore_copper", 16.0, 0.9], ["coal", 17.0, 1.7], ["sand", 18.0, 2.9],
		["ore_iron", 22.0, 4.8], ["ore_copper", 23.0, 3.9], ["coal", 24.0, 5.9], ["sand", 25.0, 0.2],
	]
	for p in plan:
		var c := Data.HUB + Vector2i(roundi(cos(p[2]) * p[1]), roundi(sin(p[2]) * p[1]))
		_blob(p[0], c, rng.randf_range(2.3, 3.3) + p[1] * 0.04, rng)
	for i in 20:
		var a := rng.randf() * TAU
		var d := rng.randf_range(27.0, 37.0)
		var c := Data.HUB + Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
		_blob(Data.RESOURCES[i % 4], c, rng.randf_range(2.5, 4.2), rng)
	# kaynak çevresi toprak
	for p in resources:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q: Vector2i = p + Vector2i(dx, dy)
				if in_bounds(q) and terrain[idx(q)] == 0:
					terrain[idx(q)] = 2
	# süsler
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var p := Vector2i(x, y)
			if terrain[idx(p)] != 0 or resources.has(p) or _hub_dist(p) <= 3:
				continue
			var f := forest.get_noise_2d(x, y)
			var r := rng.randf()
			if f > 0.25 and r < 0.55:
				decor[p] = 1
			elif f > 0.1 and r < 0.18:
				decor[p] = 2
			elif r < 0.07:
				decor[p] = 3
			elif r < 0.09:
				decor[p] = 4


func _blob(t: String, c: Vector2i, r: float, rng: RandomNumberGenerator) -> void:
	var ri := ceili(r) + 1
	for y in range(-ri, ri + 1):
		for x in range(-ri, ri + 1):
			var p := c + Vector2i(x, y)
			var d := Vector2(x, y).length() + rng.randf() * 0.9
			if d <= r and in_bounds(p) and _hub_dist(p) > 2:
				resources[p] = t
				terrain[idx(p)] = 2


func _hub_dist(p: Vector2i) -> int:
	return maxi(absi(p.x - Data.HUB.x), absi(p.y - Data.HUB.y))


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < Data.MAP_W and p.y < Data.MAP_H


func is_hub(p: Vector2i) -> bool:
	return _hub_dist(p) <= 1


func revealed(p: Vector2i) -> bool:
	return Vector2(p - Data.HUB).length() <= Data.reveal_radius(research.get("explore", 0))


# ================= Hızlar =================

func belt_speed() -> float:
	return 2.0 + 0.6 * research["belt"]


func drill_period() -> float:
	return 1.5 / (1.0 + 0.3 * research["drill"])


func machine_mult() -> float:
	return 1.0 + 0.25 * research["machine"]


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
		return "Henüz kilitli"
	for p in cells_of(a, t):
		if not in_bounds(p):
			return "Harita dışı"
		if not revealed(p):
			return "Sisli bölge: Araştırma > Keşif"
		if is_hub(p):
			return "Merkezin üstüne kurulamaz"
		if terrain_at(p) == 1:
			return "Suya kurulamaz (Tünel kullan)"
		if occ.has(p):
			return "Burası dolu"
	if t == "drill" and not resources.has(a):
		return "Matkap yalnızca kaynak karesine kurulur"
	if check_cost and not can_afford(Data.BUILDINGS[t]["cost"]):
		return "Yetersiz: " + cost_text(Data.BUILDINGS[t]["cost"])
	return ""


func place(t: String, a: Vector2i, rot: int, check_cost := true) -> String:
	var err := can_place(t, a, check_cost)
	if err != "":
		return err
	var cost: Dictionary = Data.BUILDINGS[t]["cost"]
	if check_cost:
		for k in cost:
			inventory[k] -= cost[k]
	s[a] = {"t": t, "r": rot % 4, "rec": "", "it": "", "p": 0.0, "tm": 0.0, "c": false,
		"in": {}, "out": [], "oi": 0, "cin": rot % 4, "tq": [], "pt": null}
	for p in cells_of(a, t):
		occ[p] = a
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
	var cost: Dictionary = Data.BUILDINGS[b["t"]]["cost"]
	for k in cost:
		inventory[k] = inventory.get(k, 0) + cost[k]
	update_topology()
	return {"a": a, "t": b["t"], "r": b["r"], "rec": b["rec"]}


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
	var mm := machine_mult()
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
					b["tm"] = minf(dp, b["tm"] + dt)
					if b["out"].is_empty() and b["tm"] >= dp:
						b["out"].append(resources[a])
						b["tm"] = 0.0
				if not b["out"].is_empty() and push(a + DIRS[b["r"]], b["out"][0], b["r"]):
					b["out"].pop_front()
			"splitter":
				_splitter(a, b)
			"tunnel":
				_tunnel(a, b, dt, bs)
			_:
				_machine(b, dt * mm)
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
	inventory[item] = inventory.get(item, 0) + 1
	if track:
		_rate_acc[item] = _rate_acc.get(item, 0) + 1
	var g := Data.goal(goal_index)
	var need: Dictionary = g["need"]
	if need.has(item) and goal_progress.get(item, 0) < need[item]:
		goal_progress[item] = goal_progress.get(item, 0) + 1
		if goal_done():
			for u in g["unlock"]:
				unlocked[u] = true
			for k in g.get("reward", {}):
				inventory[k] = inventory.get(k, 0) + g["reward"][k]
			goal_index += 1
			goal_progress = {}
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


# ================= Araştırma =================

func research_cost(k: String) -> Dictionary:
	var costs: Array = Data.RESEARCH[k]["costs"]
	var lv: int = research[k]
	return costs[lv] if lv < costs.size() else {}


func can_research(k: String) -> bool:
	var c := research_cost(k)
	return not c.is_empty() and can_afford(c)


func do_research(k: String) -> bool:
	if not can_research(k):
		return false
	var c := research_cost(k)
	for i in c:
		inventory[i] -= c[i]
	research[k] += 1
	return true


# ================= Kayıt =================

func to_dict() -> Dictionary:
	var arr := []
	for a in s:
		var b: Dictionary = s[a]
		arr.append([a.x, a.y, b["t"], b["r"], b["rec"], b["it"], b["in"], b["out"]])
	return {"v": Data.SAVE_VERSION, "s": arr, "gi": goal_index, "gp": goal_progress, "inv": inventory,
		"un": unlocked.keys(), "rs": research, "dl": delivered, "rt": rates,
		"at": Time.get_unix_time_from_system()}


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
	for k in d.get("un", []):
		unlocked[k] = true
	for k in d.get("rs", {}):
		research[k] = int(d["rs"][k])
	for k in d.get("rt", {}):
		rates[k] = float(d["rt"][k])
	delivered = int(d.get("dl", 0))
	for e in d.get("s", []):
		var a := Vector2i(int(e[0]), int(e[1]))
		var t := str(e[2])
		if not Data.BUILDINGS.has(t):
			continue
		var inb := {}
		for k in e[6]:
			inb[k] = int(e[6][k])
		var outb := []
		for k in e[7]:
			outb.append(str(k))
		s[a] = {"t": t, "r": int(e[3]), "rec": str(e[4]), "it": str(e[5]), "p": 0.0, "tm": 0.0,
			"c": false, "in": inb, "out": outb, "oi": 0, "cin": int(e[3]), "tq": [], "pt": null}
		for p in cells_of(a, t):
			occ[p] = a
	update_topology()
	return true
