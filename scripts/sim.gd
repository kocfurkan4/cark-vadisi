class_name Sim
extends RefCounted
## Fabrika simülasyonu: harita, binalar, ürün akışı, siparişler, araştırma.

signal goal_completed(idx: int, unlocks: Array)

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MACHINES := ["furnace", "workshop", "assembler"]
const OUT_CAP := 4

var resources := {} # Vector2i -> kaynak id
var s := {} # Vector2i -> bina sözlüğü
var goal_index := 0
var goal_progress := {}
var inventory := {}
var unlocked := {}
var research := {"drill": 0, "belt": 0, "machine": 0}
var delivered := 0


func _init() -> void:
	gen_map()
	reset_progress()


func reset_progress() -> void:
	s.clear()
	goal_index = 0
	goal_progress = {}
	inventory = {}
	unlocked = {"belt": true, "drill": true}
	research = {"drill": 0, "belt": 0, "machine": 0}
	delivered = 0


# ---------- Harita ----------

func gen_map() -> void:
	resources.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 731205
	# Merkeze yakın garantili damarlar: [kaynak, uzaklık, açı]
	var plan := [
		["ore_iron", 6.0, 0.3], ["ore_copper", 8.0, 2.2], ["coal", 10.0, 4.0], ["sand", 10.0, 5.3],
		["ore_iron", 13.0, 3.2], ["ore_copper", 14.0, 0.9], ["coal", 16.0, 1.7], ["sand", 17.0, 2.9],
		["ore_iron", 19.0, 4.8], ["ore_copper", 20.0, 3.9], ["coal", 22.0, 5.9], ["sand", 23.0, 0.2],
	]
	for p in plan:
		var c := Data.HUB + Vector2i(roundi(cos(p[2]) * p[1]), roundi(sin(p[2]) * p[1]))
		_blob(p[0], c, rng.randf_range(2.2, 3.2), rng)
	for i in 18:
		var a := rng.randf() * TAU
		var d := rng.randf_range(24.0, 33.0)
		var c := Data.HUB + Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
		_blob(Data.RESOURCES[i % 4], c, rng.randf_range(2.0, 3.8), rng)


func _blob(t: String, c: Vector2i, r: float, rng: RandomNumberGenerator) -> void:
	var ri := ceili(r) + 1
	for y in range(-ri, ri + 1):
		for x in range(-ri, ri + 1):
			var p := c + Vector2i(x, y)
			var d := Vector2(x, y).length() + rng.randf() * 0.9
			if d <= r and in_bounds(p) and not is_hub(p) and _hub_dist(p) > 2:
				resources[p] = t


func _hub_dist(p: Vector2i) -> int:
	return maxi(absi(p.x - Data.HUB.x), absi(p.y - Data.HUB.y))


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < Data.MAP_W and p.y < Data.MAP_H


func is_hub(p: Vector2i) -> bool:
	return _hub_dist(p) <= 1


# ---------- Hızlar ----------

func belt_speed() -> float:
	return 2.0 + 0.6 * research["belt"]


func drill_period() -> float:
	return 1.5 / (1.0 + 0.3 * research["drill"])


func machine_mult() -> float:
	return 1.0 + 0.25 * research["machine"]


# ---------- Yapı işlemleri ----------

func can_place(t: String, p: Vector2i) -> String:
	if not in_bounds(p):
		return "Harita dışı"
	if is_hub(p):
		return "Merkezin üstüne kurulamaz"
	if not unlocked.get(t, false):
		return "Henüz kilitli"
	if t == "drill" and not resources.has(p):
		return "Matkap yalnızca kaynak karesine kurulur"
	return ""


func place(t: String, p: Vector2i, rot: int) -> String:
	var err := can_place(t, p)
	if err != "":
		return err
	s[p] = {"t": t, "r": rot % 4, "rec": "", "it": "", "p": 0.0, "tm": 0.0, "c": false, "in": {}, "out": []}
	return ""


func remove(p: Vector2i) -> void:
	s.erase(p)


func rotate(p: Vector2i, rot := -1) -> void:
	if s.has(p):
		s[p]["r"] = (s[p]["r"] + 1) % 4 if rot < 0 else rot % 4


func set_recipe(p: Vector2i, rec: String) -> void:
	if not s.has(p):
		return
	var b: Dictionary = s[p]
	if b["rec"] == rec:
		return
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


# ---------- Simülasyon ----------

func step(dt: float) -> void:
	var bs := belt_speed()
	var dp := drill_period()
	var mm := machine_mult()
	for pos in s.keys():
		var b: Dictionary = s[pos]
		match b["t"]:
			"belt":
				if b["it"] != "":
					b["p"] = minf(1.0, b["p"] + bs * dt)
					if b["p"] >= 1.0 and push(pos + DIRS[b["r"]], b["it"], b["r"]):
						b["it"] = ""
						b["p"] = 0.0
			"drill":
				if resources.has(pos):
					b["tm"] = minf(dp, b["tm"] + dt)
					if b["out"].is_empty() and b["tm"] >= dp:
						b["out"].append(resources[pos])
						b["tm"] = 0.0
				_output(pos, b)
			_:
				_machine(b, dt * mm)
				_output(pos, b)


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


func _output(pos: Vector2i, b: Dictionary) -> void:
	if not b["out"].is_empty() and push(pos + DIRS[b["r"]], b["out"][0], b["r"]):
		b["out"].pop_front()


## dir: ürünün hareket yönü. Hedef kabul ederse true.
func push(target: Vector2i, item: String, dir: int) -> bool:
	if is_hub(target):
		deliver(item)
		return true
	if not s.has(target):
		return false
	var b: Dictionary = s[target]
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


func deliver(item: String) -> void:
	delivered += 1
	inventory[item] = inventory.get(item, 0) + 1
	var g := Data.goal(goal_index)
	var need: Dictionary = g["need"]
	if need.has(item) and goal_progress.get(item, 0) < need[item]:
		goal_progress[item] = goal_progress.get(item, 0) + 1
		if goal_done():
			for u in g["unlock"]:
				unlocked[u] = true
			goal_index += 1
			goal_progress = {}
			goal_completed.emit(goal_index - 1, g["unlock"])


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


# ---------- Araştırma ----------

func research_cost(k: String) -> Dictionary:
	var costs: Array = Data.RESEARCH[k]["costs"]
	var lv: int = research[k]
	return costs[lv] if lv < costs.size() else {}


func can_research(k: String) -> bool:
	var c := research_cost(k)
	if c.is_empty():
		return false
	for i in c:
		if inventory.get(i, 0) < c[i]:
			return false
	return true


func do_research(k: String) -> bool:
	if not can_research(k):
		return false
	var c := research_cost(k)
	for i in c:
		inventory[i] -= c[i]
	research[k] += 1
	return true


# ---------- Kayıt ----------

func to_dict() -> Dictionary:
	var arr := []
	for p in s:
		var b: Dictionary = s[p]
		arr.append([p.x, p.y, b["t"], b["r"], b["rec"], b["it"], b["in"], b["out"]])
	return {"v": 1, "s": arr, "gi": goal_index, "gp": goal_progress, "inv": inventory,
		"un": unlocked.keys(), "rs": research, "dl": delivered}


func from_dict(d: Dictionary) -> void:
	reset_progress()
	goal_index = int(d.get("gi", 0))
	for k in d.get("gp", {}):
		goal_progress[k] = int(d["gp"][k])
	for k in d.get("inv", {}):
		inventory[k] = int(d["inv"][k])
	for k in d.get("un", []):
		unlocked[k] = true
	for k in d.get("rs", {}):
		research[k] = int(d["rs"][k])
	delivered = int(d.get("dl", 0))
	for e in d.get("s", []):
		var p := Vector2i(int(e[0]), int(e[1]))
		var inb := {}
		for k in e[6]:
			inb[k] = int(e[6][k])
		var outb := []
		for k in e[7]:
			outb.append(str(k))
		s[p] = {"t": str(e[2]), "r": int(e[3]), "rec": str(e[4]), "it": str(e[5]), "p": 0.0,
			"tm": 0.0, "c": false, "in": inb, "out": outb}
