class_name Data
## Oyunun sabit verileri: ürünler, binalar, tarifler, siparişler, araştırmalar.

const TILE := 48
const MAP_W := 80
const MAP_H := 80
const HUB := Vector2i(40, 40) # Merkez 3x3, ortası burası
const SAVE_VERSION := 2

# shape: rock, bar, diamond, gear, coil, circle, square, star, bulb, lens, battery, eye, drone
const ITEMS := {
	"ore_iron": {"name": "Demir Cevheri", "color": "9fb4e0", "shape": "rock"},
	"ore_copper": {"name": "Bakır Cevheri", "color": "ff8a3d", "shape": "rock"},
	"coal": {"name": "Kömür", "color": "4a4458", "shape": "rock"},
	"sand": {"name": "Kum", "color": "ffe08a", "shape": "rock"},
	"iron": {"name": "Demir Külçe", "color": "dfe8ff", "shape": "bar"},
	"copper": {"name": "Bakır Külçe", "color": "ff9f5a", "shape": "bar"},
	"glass": {"name": "Cam", "color": "8ff4ff", "shape": "diamond"},
	"gear": {"name": "Dişli", "color": "c3cff0", "shape": "gear"},
	"wire": {"name": "Tel", "color": "ffbe3d", "shape": "coil"},
	"steel": {"name": "Çelik", "color": "6f86c9", "shape": "bar"},
	"lens": {"name": "Mercek", "color": "b8f7ff", "shape": "lens"},
	"motor": {"name": "Motor", "color": "ff4d6d", "shape": "circle"},
	"bulb": {"name": "Ampul", "color": "fff04d", "shape": "bulb"},
	"battery": {"name": "Pil", "color": "7dff8a", "shape": "battery"},
	"chip": {"name": "Devre", "color": "3ddc84", "shape": "square"},
	"frame": {"name": "Kafes", "color": "8c7bff", "shape": "square"},
	"sensor": {"name": "Sensör", "color": "4de1ff", "shape": "eye"},
	"robot": {"name": "Robot", "color": "ff5cf0", "shape": "star"},
	"drone": {"name": "Drone", "color": "ffd23f", "shape": "drone"},
}

const RESOURCES := ["ore_iron", "ore_copper", "coal", "sand"]

# size: kare boyu (1 ya da 2). cost: Merkez deposundan ödenir, kaldırınca geri verilir.
const BUILDINGS := {
	"belt": {"name": "Bant", "size": 1, "cost": {}, "color": "4a3f80",
		"desc": "Sürükle: yol çizilir, bırakınca kurulur."},
	"drill": {"name": "Matkap", "size": 1, "cost": {"iron": 2}, "color": "ffb627",
		"desc": "Kaynak karesine kur. Ok yönüne verir."},
	"splitter": {"name": "Ayırıcı", "size": 1, "cost": {"iron": 3}, "color": "ff7eb6",
		"desc": "Gelen ürünü öne, sağa ve sola sırayla dağıtır."},
	"tunnel": {"name": "Tünel", "size": 1, "cost": {"gear": 2}, "color": "8d6e63",
		"desc": "Aynı yöne bakan iki tünel arası (6 kare) yer altından geçer. Suyu ve bantları aşar."},
	"furnace": {"name": "Fırın", "size": 2, "cost": {"iron": 6}, "color": "ff5e5b",
		"desc": "Cevheri eritir: külçe ve cam."},
	"workshop": {"name": "Atölye", "size": 2, "cost": {"iron": 10}, "color": "2ec4b6",
		"desc": "Tek malzemeyi işler: dişli, tel, mercek, kafes."},
	"assembler": {"name": "Montaj", "size": 2, "cost": {"gear": 10, "wire": 10}, "color": "b15eff",
		"desc": "İki malzemeyi birleştirir."},
	"factory": {"name": "Fabrika", "size": 2, "cost": {"steel": 15, "motor": 4}, "color": "ffcc33",
		"desc": "Üç-dört malzemeli ileri ürünler."},
}

const TOOL_ROWS := [
	["pan", "belt", "splitter", "tunnel", "delete"],
	["drill", "furnace", "workshop", "assembler", "factory"],
]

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

const GOALS := [
	{"need": {"ore_iron": 15}, "unlock": ["furnace", "r:iron"], "reward": {"iron": 20},
		"text": "Mavi taşlar demir cevheri. Matkabı üstüne kur (oku Merkeze baksın), sonra Bant çekip Merkeze bağla."},
	{"need": {"iron": 25}, "unlock": ["workshop", "splitter", "r:gear", "r:copper"], "reward": {"iron": 30},
		"text": "Matkap > Fırın > Merkez. Fırın 2x2 büyük bir bina: ürünü her yandan alır, ok yönüne verir."},
	{"need": {"gear": 20, "copper": 20}, "unlock": ["tunnel", "r:wire"], "reward": {"gear": 10, "iron": 20},
		"text": "Atölye 2 demir külçeden dişli yapar. Turuncu taşlar bakır: fırında eritilir."},
	{"need": {"wire": 40, "gear": 30}, "unlock": ["assembler", "r:motor", "r:glass"], "reward": {"iron": 40, "gear": 20, "wire": 20},
		"text": "Atölyeye bakır külçe ver, 2 tel çıksın. Tarif değiştirmek için binaya dokun."},
	{"need": {"motor": 15, "glass": 30}, "unlock": ["r:bulb", "r:steel", "r:lens"], "reward": {"gear": 30, "wire": 30},
		"text": "Montaj: 2 dişli + 2 tel = Motor. Sarı kum fırında cama döner."},
	{"need": {"bulb": 20, "steel": 30}, "unlock": ["factory", "r:chip", "r:frame"], "reward": {"steel": 20, "motor": 5},
		"text": "Çelik için Montaja demir külçe ve kömür (koyu taşlar) getir. Uzak kaynaklar için Araştırma > Keşif."},
	{"need": {"chip": 20, "frame": 20, "lens": 20}, "unlock": ["r:robot", "r:battery"], "reward": {"steel": 30},
		"text": "Devre: 3 tel + 1 çelik. Kafes: Atölyede 2 çelik. Mercek: Atölyede 2 cam."},
	{"need": {"robot": 10, "battery": 30}, "unlock": ["r:sensor"], "reward": {"motor": 10, "chip": 10},
		"text": "Fabrika: Motor + Devre + Kafes = Robot. Pil: bakır külçe + 2 kömür."},
	{"need": {"sensor": 20, "robot": 15}, "unlock": ["r:drone"], "reward": {"frame": 10},
		"text": "Sensör: Mercek + Devre (Montaj)."},
	{"need": {"drone": 10}, "unlock": [], "reward": {},
		"text": "Büyük final: Motor + Sensör + Kafes + 2 Pil = Drone!"},
]

const RESEARCH_ORDER := ["drill", "belt", "machine", "explore", "night"]
const RESEARCH := {
	"drill": {"name": "Matkap Hızı", "desc": "Matkaplar %30 daha hızlı kazar.",
		"costs": [{"ore_iron": 30}, {"iron": 40}, {"gear": 40, "copper": 40}, {"motor": 20}, {"chip": 20}, {"robot": 10}]},
	"belt": {"name": "Bant Hızı", "desc": "Bantlar daha hızlı akar.",
		"costs": [{"iron": 25}, {"gear": 30}, {"wire": 60}, {"steel": 40}, {"bulb": 40}, {"robot": 10}]},
	"machine": {"name": "Makine Hızı", "desc": "Tüm üretim binaları %25 daha hızlı.",
		"costs": [{"iron": 40}, {"gear": 40, "wire": 40}, {"motor": 25}, {"bulb": 30, "steel": 30}, {"frame": 25}, {"drone": 5}]},
	"explore": {"name": "Keşif", "desc": "Sis açılır, haritanın daha büyük kısmı kullanılır.",
		"costs": [{"ore_iron": 40}, {"iron": 60, "copper": 30}, {"gear": 50, "glass": 40}, {"motor": 30, "steel": 40}]},
	"night": {"name": "Gece Vardiyası", "desc": "Oyun kapalıyken fabrika daha verimli çalışır.",
		"costs": [{"iron": 50}, {"wire": 60}, {"motor": 20}, {"chip": 25}, {"robot": 10}]},
}


static func item_name(id: String) -> String:
	return ITEMS[id]["name"] if ITEMS.has(id) else id


static func size_of(t: String) -> int:
	return BUILDINGS[t]["size"] if BUILDINGS.has(t) else 1


static func goal(idx: int) -> Dictionary:
	if idx < GOALS.size():
		return GOALS[idx]
	var k := idx - GOALS.size() + 1
	return {"need": {"drone": 10 + 5 * k, "robot": 10 + 5 * k}, "unlock": [], "reward": {"motor": 10 * k},
		"text": "Ek sipariş %d. Fabrikanı büyüt, hızı araştır!" % k}


static func reveal_radius(lv: int) -> float:
	return 13.5 + 7.0 * lv


static func offline_eff(lv: int) -> float:
	return 0.3 + 0.12 * lv
