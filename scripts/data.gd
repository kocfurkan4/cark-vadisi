class_name Data
## Oyunun sabit verileri: ürünler, binalar, tarifler, teknoloji ağacı, siparişler.

const TILE := 48
const MAP_W := 192
const MAP_H := 192
const HUB := Vector2i(96, 96) # Çark Kulesi 3x3, ortası burası
const SAVE_VERSION := 4
const START_COINS := 150

# v: Merkeze teslimde verdiği Çark (para)
const ITEMS := {
	"ore_iron": {"name": "Demir Cevheri", "color": "9fb4e0", "shape": "rock", "v": 1},
	"ore_copper": {"name": "Bakır Cevheri", "color": "ff8a3d", "shape": "rock", "v": 1},
	"coal": {"name": "Kömür", "color": "4a4458", "shape": "rock", "v": 1},
	"sand": {"name": "Kum", "color": "ffe08a", "shape": "rock", "v": 1},
	"limestone": {"name": "Kireçtaşı", "color": "d3cbb6", "shape": "rock", "v": 1},
	"ore_tin": {"name": "Kalay Cevheri", "color": "5a4d45", "shape": "rock", "v": 2},
	"quartz": {"name": "Kuvars", "color": "e4e6ea", "shape": "diamond", "v": 2},
	"bauxite": {"name": "Boksit", "color": "a0573a", "shape": "rock", "v": 3},
	"oil": {"name": "Petrol", "color": "1d1d20", "shape": "circle", "v": 3},
	"sulfur": {"name": "Kükürt", "color": "c9b33a", "shape": "rock", "v": 3},
	"ore_gold": {"name": "Altın Cevheri", "color": "d4a73a", "shape": "rock", "v": 5},
	"lithium": {"name": "Lityum Cevheri", "color": "cdb8b4", "shape": "diamond", "v": 5},
	"iron": {"name": "Demir Külçe", "color": "dfe8ff", "shape": "bar", "v": 2},
	"copper": {"name": "Bakır Külçe", "color": "ff9f5a", "shape": "bar", "v": 2},
	"glass": {"name": "Cam", "color": "8ff4ff", "shape": "diamond", "v": 3},
	"gear": {"name": "Dişli", "color": "c3cff0", "shape": "gear", "v": 5},
	"wire": {"name": "Tel", "color": "ffbe3d", "shape": "coil", "v": 2},
	"steel": {"name": "Çelik", "color": "6f86c9", "shape": "bar", "v": 8},
	"lens": {"name": "Mercek", "color": "b8f7ff", "shape": "lens", "v": 8},
	"motor": {"name": "Motor", "color": "ff4d6d", "shape": "circle", "v": 22},
	"bulb": {"name": "Ampul", "color": "fff04d", "shape": "bulb", "v": 12},
	"battery": {"name": "Pil", "color": "7dff8a", "shape": "battery", "v": 12},
	"chip": {"name": "Devre", "color": "3ddc84", "shape": "square", "v": 30},
	"frame": {"name": "Kafes", "color": "8c7bff", "shape": "square", "v": 25},
	"sensor": {"name": "Sensör", "color": "4de1ff", "shape": "eye", "v": 60},
	"robot": {"name": "Robot", "color": "ff5cf0", "shape": "star", "v": 150},
	"drone": {"name": "Drone", "color": "ffd23f", "shape": "drone", "v": 320},
}

const RESOURCES := ["ore_iron", "ore_copper", "coal", "sand", "limestone", "ore_tin", "quartz", "bauxite",
	"oil", "sulfur", "ore_gold", "lithium"]

## Maden yerleşim kuralları: ilk damarın kuleye uzaklığı [en az, en çok], hangi Keşif seviyesinde
## görünür olduğu ve haritaya serpiştirilecek ek damar sayısı.
const ORE_RULES := {
	"ore_iron": {"first": [8.0, 10.0], "lv": 0, "extra": 5},
	"ore_copper": {"first": [16.0, 18.0], "lv": 0, "extra": 5},
	"coal": {"first": [27.0, 31.0], "lv": 1, "extra": 4},
	"sand": {"first": [27.0, 31.0], "lv": 1, "extra": 3},
	"limestone": {"first": [27.0, 31.0], "lv": 1, "extra": 3},
	"ore_tin": {"first": [40.0, 44.0], "lv": 2, "extra": 3},
	"quartz": {"first": [40.0, 44.0], "lv": 2, "extra": 3},
	"bauxite": {"first": [55.0, 61.0], "lv": 3, "extra": 3},
	"oil": {"first": [55.0, 61.0], "lv": 3, "extra": 3},
	"sulfur": {"first": [55.0, 61.0], "lv": 3, "extra": 3},
	"ore_gold": {"first": [70.0, 82.0], "lv": 4, "extra": 3},
	"lithium": {"first": [70.0, 82.0], "lv": 4, "extra": 3},
}
const SAME_GAP := 22.0 # aynı tür iki damarın kenarları arası en az
const DIFF_GAP := 10.0 # farklı türler arası en az
const RICH_DIST := 40.0 # bundan uzak damarlar zengin
const RICH_MULT := 1.5 # zengin karede matkap hızı
const REVEAL := [22.0, 34.0, 46.0, 64.0, 96.0]

# size: kare boyu. cost: Çark (para), kaldırınca geri verilir. h: 3B yükseklik (kare oranı)
const BUILDINGS := {
	"belt": {"name": "Bant", "size": 1, "cost": 1, "color": "4a3f80", "h": 0.12,
		"desc": "Sürükle: yol çizilir, bırakınca kurulur."},
	"drill": {"name": "Matkap", "size": 1, "cost": 10, "color": "ffb627", "h": 0.45,
		"desc": "Kaynak karesine kur. Ok yönüne verir."},
	"splitter": {"name": "Ayırıcı", "size": 1, "cost": 8, "color": "ff7eb6", "h": 0.25,
		"desc": "Gelen ürünü öne, sağa ve sola sırayla dağıtır."},
	"tunnel": {"name": "Tünel", "size": 1, "cost": 15, "color": "a1887f", "h": 0.4,
		"desc": "Aynı yöne bakan iki tünel arası (6 kare) yer altından geçer."},
	"furnace": {"name": "Fırın", "size": 2, "cost": 30, "color": "ff5e5b", "h": 0.7,
		"desc": "Cevheri eritir: külçe ve cam."},
	"workshop": {"name": "Atölye", "size": 2, "cost": 60, "color": "2ec4b6", "h": 0.6,
		"desc": "Tek malzemeyi işler: dişli, tel, mercek, kafes."},
	"assembler": {"name": "Montaj", "size": 2, "cost": 150, "color": "b15eff", "h": 0.65,
		"desc": "İki malzemeyi birleştirir."},
	"factory": {"name": "Fabrika", "size": 2, "cost": 400, "color": "ffcc33", "h": 0.8,
		"desc": "Üç-dört malzemeli ileri ürünler."},
	"relay": {"name": "Aktarma Kulesi", "size": 2, "cost": 0, "color": "d4a73a", "h": 1.0,
		"desc": "Ek merkez: teslim edilen ürün ana kuleye sayılır, çevresindeki sisi açar."},
}

# Süs yapıları: akışa katılmaz, seviyeyle açılır (bedel kaldırınca iade)
const DECOS := {
	"bench": {"name": "Bank", "size": 1, "cost": 150, "lv": 5, "h": 0.3, "desc": "Ahşap oturak."},
	"lamp": {"name": "Sokak Lambası", "size": 1, "cost": 250, "lv": 8, "h": 1.0, "desc": "Sıcak ışıklı demir direk."},
	"garden": {"name": "Bahçe", "size": 1, "cost": 400, "lv": 12, "h": 0.4, "desc": "Taş saksıda çalı ve çiçek."},
	"flag": {"name": "Bayrak", "size": 1, "cost": 800, "lv": 15, "h": 1.2, "desc": "Pirinç renkli Çark Vadisi bayrağı."},
	"statue": {"name": "Heykel", "size": 1, "cost": 3000, "lv": 20, "h": 1.2, "desc": "Taş kaide üstünde çark tutan işçi."},
	"fountain": {"name": "Çeşme", "size": 2, "cost": 8000, "lv": 30, "h": 0.6, "desc": "Taş havuzlu fıskiye."},
}
const DECO_ORDER := ["bench", "lamp", "garden", "flag", "statue", "fountain"]

# Kaplamalar: binalara ve bantlara renk; bir kez alınır, istenince değiştirilir
const SKINS := {
	"none": {"name": "Doğal", "tint": "ffffff", "cost": 0, "lv": 1},
	"rust": {"name": "Paslı", "tint": "dcae96", "cost": 5000, "lv": 10},
	"paint": {"name": "Boyalı", "tint": "b3c4b8", "cost": 8000, "lv": 15},
	"copper": {"name": "Bakır", "tint": "eebc94", "cost": 20000, "lv": 25},
	"carbon": {"name": "Karbon", "tint": "77797c", "cost": 50000, "lv": 40},
}
const SKIN_ORDER := ["none", "rust", "paint", "copper", "carbon"]

# Arazi düzenleme: 12. seviyede açılır
const LAND_LV := 12
const LAND_COST := {"tree": 20, "rock": 30, "water": 150, "hill": 250}
const LAND_NAME := {"tree": "Ağaç kes", "rock": "Kaya kır", "water": "Gölü kurut", "hill": "Tepeyi düzle"}

# Aktarma Kulesi: oyuncu seviyesiyle açılan hak, her biri için Çark ve malzeme
const RELAY_LV := [10, 25, 45, 70]
const RELAY_COST := [[5000, {"gear": 60}], [40000, {"motor": 40}], [150000, {"chip": 40}], [400000, {"robot": 20}]]
const RELAY_R := 22.0 # keşif yarıçapı (kademe başına +4)

const SHOP_ORDER := ["belt", "drill", "splitter", "tunnel", "furnace", "workshop", "assembler", "factory", "relay"]

# Tarif anahtarı = çıktı ürünü
const RECIPES := {
	"iron": {"m": "furnace", "in": {"ore_iron": 1}, "n": 1, "t": 1.2},
	"copper": {"m": "furnace", "in": {"ore_copper": 1}, "n": 1, "t": 1.2},
	"glass": {"m": "furnace", "in": {"sand": 2}, "n": 1, "t": 1.6},
	"gear": {"m": "workshop", "in": {"iron": 2}, "n": 1, "t": 1.6},
	"wire": {"m": "workshop", "in": {"copper": 1}, "n": 2, "t": 1.2},
	"lens": {"m": "workshop", "in": {"glass": 2}, "n": 1, "t": 2.0},
	"frame": {"m": "workshop", "in": {"steel": 2}, "n": 1, "t": 2.4},
	"steel": {"m": "assembler", "in": {"iron": 2, "coal": 1}, "n": 1, "t": 2.0},
	"motor": {"m": "assembler", "in": {"gear": 2, "wire": 2}, "n": 1, "t": 3.0},
	"bulb": {"m": "assembler", "in": {"glass": 1, "wire": 1}, "n": 1, "t": 2.0},
	"battery": {"m": "assembler", "in": {"copper": 1, "coal": 2}, "n": 1, "t": 2.5},
	"chip": {"m": "assembler", "in": {"wire": 3, "steel": 1}, "n": 1, "t": 3.0},
	"sensor": {"m": "assembler", "in": {"lens": 1, "chip": 1}, "n": 1, "t": 3.0},
	"robot": {"m": "factory", "in": {"motor": 1, "chip": 1, "frame": 1}, "n": 1, "t": 4.0},
	"drone": {"m": "factory", "in": {"motor": 1, "sensor": 1, "frame": 1, "battery": 2}, "n": 1, "t": 5.0},
}

# Teknoloji ağacı. pos: [sütun, satır]. cost: Merkez deposundaki ürünler.
# give: "b:bina", "r:tarif", "u:yükseltme" (seviye +1)
const TECH := {
	"start": {"name": "Çark Kulesi", "icon": "b:drill", "pos": [3, 0], "parents": [], "cost": {}, "give": ["b:belt", "b:drill"]},
	"furnace": {"name": "Fırın", "icon": "b:furnace", "pos": [3, 1], "parents": ["start"], "cost": {"ore_iron": 10}, "give": ["b:furnace", "r:iron"]},
	"copper": {"name": "Bakır Eritme", "icon": "i:copper", "pos": [1, 2], "parents": ["furnace"], "cost": {"ore_copper": 10}, "give": ["r:copper"]},
	"workshop": {"name": "Atölye", "icon": "b:workshop", "pos": [3, 2], "parents": ["furnace"], "cost": {"iron": 20}, "give": ["b:workshop", "r:gear"]},
	"glass": {"name": "Cam", "icon": "i:glass", "pos": [5, 2], "parents": ["furnace"], "cost": {"sand": 20}, "give": ["r:glass"]},
	"splitter": {"name": "Ayırıcı", "icon": "b:splitter", "pos": [0, 3], "parents": ["copper"], "cost": {"iron": 15}, "give": ["b:splitter"]},
	"wire": {"name": "Tel", "icon": "i:wire", "pos": [2, 3], "parents": ["copper", "workshop"], "cost": {"copper": 20}, "give": ["r:wire"]},
	"lens": {"name": "Mercek", "icon": "i:lens", "pos": [5, 3], "parents": ["glass", "workshop"], "cost": {"glass": 20}, "give": ["r:lens"]},
	"belt1": {"name": "Hızlı Bant I", "icon": "b:belt", "pos": [6, 1], "parents": ["start"], "cost": {"iron": 25}, "give": ["u:belt"]},
	"drill1": {"name": "Matkap Hızı I", "icon": "b:drill", "pos": [0, 1], "parents": ["start"], "cost": {"ore_iron": 30}, "give": ["u:drill"]},
	"explore1": {"name": "Keşif I", "icon": "g:eye", "pos": [6, 2], "parents": ["belt1"], "cost": {"iron": 40, "ore_copper": 20}, "give": ["u:explore"]},
	"tunnel": {"name": "Tünel", "icon": "b:tunnel", "pos": [0, 4], "parents": ["splitter"], "cost": {"gear": 15}, "give": ["b:tunnel"]},
	"assembler": {"name": "Montaj", "icon": "b:assembler", "pos": [2, 4], "parents": ["wire"], "cost": {"gear": 30, "wire": 30}, "give": ["b:assembler", "r:motor"]},
	"bulb": {"name": "Ampul", "icon": "i:bulb", "pos": [4, 4], "parents": ["assembler", "lens"], "cost": {"glass": 30, "wire": 30}, "give": ["r:bulb"]},
	"machine1": {"name": "Makine Hızı I", "icon": "g:gear", "pos": [3, 4], "parents": ["workshop"], "cost": {"gear": 40}, "give": ["u:machine"]},
	"night1": {"name": "Gece Vardiyası I", "icon": "g:moon", "pos": [6, 3], "parents": ["explore1"], "cost": {"wire": 40}, "give": ["u:night"]},
	"steel": {"name": "Çelik", "icon": "i:steel", "pos": [1, 5], "parents": ["assembler"], "cost": {"iron": 60, "coal": 30}, "give": ["r:steel"]},
	"battery": {"name": "Pil", "icon": "i:battery", "pos": [3, 5], "parents": ["assembler"], "cost": {"copper": 50, "coal": 40}, "give": ["r:battery"]},
	"belt2": {"name": "Hızlı Bant II", "icon": "b:belt", "pos": [5, 5], "parents": ["bulb"], "cost": {"gear": 50, "bulb": 20}, "give": ["u:belt"]},
	"explore2": {"name": "Keşif II", "icon": "g:eye", "pos": [6, 4], "parents": ["night1"], "cost": {"gear": 50, "glass": 40}, "give": ["u:explore"]},
	"drill2": {"name": "Matkap Hızı II", "icon": "b:drill", "pos": [0, 5], "parents": ["tunnel"], "cost": {"gear": 40, "copper": 40}, "give": ["u:drill"]},
	"chip": {"name": "Devre", "icon": "i:chip", "pos": [1, 6], "parents": ["steel"], "cost": {"steel": 30, "wire": 60}, "give": ["r:chip"]},
	"frame": {"name": "Kafes", "icon": "i:frame", "pos": [2, 6], "parents": ["steel"], "cost": {"steel": 40}, "give": ["r:frame"]},
	"machine2": {"name": "Makine Hızı II", "icon": "g:gear", "pos": [3, 6], "parents": ["machine1", "battery"], "cost": {"motor": 25}, "give": ["u:machine"]},
	"night2": {"name": "Gece Vardiyası II", "icon": "g:moon", "pos": [6, 5], "parents": ["explore2"], "cost": {"motor": 20}, "give": ["u:night"]},
	"factory": {"name": "Fabrika", "icon": "b:factory", "pos": [1, 7], "parents": ["chip", "frame"], "cost": {"chip": 20, "frame": 20, "motor": 15}, "give": ["b:factory", "r:robot"]},
	"sensor": {"name": "Sensör", "icon": "i:sensor", "pos": [4, 7], "parents": ["chip", "bulb"], "cost": {"lens": 30, "chip": 20}, "give": ["r:sensor"]},
	"explore3": {"name": "Keşif III", "icon": "g:eye", "pos": [6, 6], "parents": ["explore2"], "cost": {"motor": 30, "steel": 40}, "give": ["u:explore"]},
	"belt3": {"name": "Hızlı Bant III", "icon": "b:belt", "pos": [5, 7], "parents": ["belt2", "sensor"], "cost": {"chip": 30, "steel": 50}, "give": ["u:belt"]},
	"drill3": {"name": "Matkap Hızı III", "icon": "b:drill", "pos": [0, 7], "parents": ["drill2"], "cost": {"motor": 30, "chip": 15}, "give": ["u:drill"]},
	"drone": {"name": "Drone", "icon": "i:drone", "pos": [3, 8], "parents": ["factory", "sensor"], "cost": {"robot": 10, "sensor": 20, "battery": 30}, "give": ["r:drone"]},
	"machine3": {"name": "Makine Hızı III", "icon": "g:gear", "pos": [2, 8], "parents": ["factory"], "cost": {"robot": 15}, "give": ["u:machine"]},
	"night3": {"name": "Gece Vardiyası III", "icon": "g:moon", "pos": [6, 7], "parents": ["night2"], "cost": {"robot": 10}, "give": ["u:night"]},
	"explore4": {"name": "Keşif IV", "icon": "g:eye", "pos": [6, 8], "parents": ["explore3"], "cost": {"robot": 10, "battery": 40}, "give": ["u:explore"]},
	"drill4": {"name": "Matkap Hızı IV", "icon": "b:drill", "pos": [0, 8], "parents": ["drill3"], "cost": {"robot": 10}, "give": ["u:drill"]},
	"belt4": {"name": "Hızlı Bant IV", "icon": "b:belt", "pos": [5, 9], "parents": ["belt3", "drone"], "cost": {"drone": 5}, "give": ["u:belt"]},
	"machine4": {"name": "Makine Hızı IV", "icon": "g:gear", "pos": [2, 9], "parents": ["machine3", "drone"], "cost": {"drone": 5}, "give": ["u:machine"]},
}

const UPGRADES := ["drill", "belt", "machine", "explore", "night"]

# Siparişler: yol gösterir, Çark ödülü verir
const GOALS := [
	{"need": {"ore_iron": 15}, "reward": 60,
		"text": "Mavi taşlar demir cevheri. Matkabı üstüne kur (oku Kuleye baksın), sonra Bant çekip Çark Kulesine bağla."},
	{"need": {"iron": 20}, "reward": 100,
		"text": "Teknoloji ağacından (şişe düğmesi) Fırını aç. Matkap > Fırın > Kule. Fırın 2x2: ürünü her yandan alır, ok yönüne verir."},
	{"need": {"gear": 20, "copper": 20}, "reward": 200,
		"text": "Ağaçtan Atölye ve Bakır Eritme'yi aç. Atölye 2 demir külçeden dişli yapar."},
	{"need": {"wire": 40, "glass": 20}, "reward": 300,
		"text": "Tel: Atölyeye bakır külçe ver. Cam: Fırına kum ver. Tarifi değiştirmek için binaya dokun."},
	{"need": {"motor": 15, "lens": 20}, "reward": 600,
		"text": "Montajı aç: 2 dişli + 2 tel = Motor. Mercek: Atölyede 2 cam."},
	{"need": {"steel": 30, "bulb": 20}, "reward": 900,
		"text": "Çelik: Montaja demir külçe ve kömür (koyu taşlar) getir."},
	{"need": {"chip": 20, "frame": 20, "battery": 20}, "reward": 1500,
		"text": "Devre, Kafes ve Pil. Sık kullandığın düzeni Şablon olarak kaydedip kopyalayabilirsin."},
	{"need": {"robot": 10, "sensor": 15}, "reward": 3000,
		"text": "Fabrika: Motor + Devre + Kafes = Robot."},
	{"need": {"drone": 10}, "reward": 6000,
		"text": "Büyük final: Motor + Sensör + Kafes + 2 Pil = Drone!"},
]


static func item_name(id: String) -> String:
	return ITEMS[id]["name"] if ITEMS.has(id) else id


static func item_value(id: String) -> int:
	return ITEMS[id]["v"] if ITEMS.has(id) else 0


static func size_of(t: String) -> int:
	if DECOS.has(t):
		return DECOS[t]["size"]
	return BUILDINGS[t]["size"] if BUILDINGS.has(t) else 1


static func height_of(t: String) -> float:
	if DECOS.has(t):
		return DECOS[t]["h"]
	return BUILDINGS[t]["h"] if BUILDINGS.has(t) else 0.3


static func is_buildable(t: String) -> bool:
	return BUILDINGS.has(t) or DECOS.has(t)


## Bina ya da süs bilgisi (ad, bedel, açıklama)
static func info(t: String) -> Dictionary:
	if DECOS.has(t):
		return DECOS[t]
	return BUILDINGS.get(t, {"name": t, "cost": 0, "desc": ""})


static func goal(idx: int) -> Dictionary:
	if idx < GOALS.size():
		return GOALS[idx]
	var k := idx - GOALS.size() + 1
	return {"need": {"drone": 10 + 5 * k, "robot": 10 + 5 * k}, "reward": 5000 + 2000 * k,
		"text": "Ek sipariş %d. Fabrikanı büyüt!" % k}


static func reveal_radius(lv: int) -> float:
	return REVEAL[clampi(lv, 0, REVEAL.size() - 1)]


static func offline_eff(lv: int) -> float:
	return 0.3 + 0.15 * lv


static func tech_desc(id: String) -> String:
	var parts := []
	for g in TECH[id]["give"]:
		var k: String = g.substr(2)
		match g.substr(0, 2):
			"b:":
				parts.append("Bina: " + BUILDINGS[k]["name"])
			"r:":
				parts.append("Tarif: " + item_name(k))
			"u:":
				parts.append({"drill": "Matkaplar %30 hızlı", "belt": "Bantlar daha hızlı", "machine": "Makineler %25 hızlı",
					"explore": "Sis açılır, harita büyür", "night": "Çevrimdışı verim +%15"}[k])
	return ", ".join(parts)
