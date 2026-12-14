class_name Data
## Oyunun sabit verileri: ürünler, binalar, tarifler, siparişler, araştırmalar.

const TILE := 48
const MAP_W := 72
const MAP_H := 72
const HUB := Vector2i(36, 36) # Merkez 3x3, ortası burası

const INK := "1b1433"
const CREAM := "fff3d6"

# shape: rock, bar, diamond, gear, coil, circle, square, star, bulb
const ITEMS := {
	"ore_iron": {"name": "Demir Cevheri", "color": "8fa6d6", "shape": "rock"},
	"ore_copper": {"name": "Bakır Cevheri", "color": "ff8a3d", "shape": "rock"},
	"coal": {"name": "Kömür", "color": "4a4458", "shape": "rock"},
	"sand": {"name": "Kum", "color": "ffd66b", "shape": "rock"},
	"iron": {"name": "Demir Külçe", "color": "d7e3ff", "shape": "bar"},
	"copper": {"name": "Bakır Külçe", "color": "ff9f5a", "shape": "bar"},
	"glass": {"name": "Cam", "color": "7ff0ff", "shape": "diamond"},
	"gear": {"name": "Dişli", "color": "b9c6e8", "shape": "gear"},
	"wire": {"name": "Tel", "color": "ffbe3d", "shape": "coil"},
	"steel": {"name": "Çelik", "color": "6f86c9", "shape": "bar"},
	"motor": {"name": "Motor", "color": "ff4d6d", "shape": "circle"},
	"bulb": {"name": "Ampul", "color": "fff04d", "shape": "bulb"},
	"chip": {"name": "Devre", "color": "3ddc84", "shape": "square"},
	"frame": {"name": "Kafes", "color": "8c7bff", "shape": "square"},
	"robot": {"name": "Robot", "color": "ff5cf0", "shape": "star"},
}

const RESOURCES := ["ore_iron", "ore_copper", "coal", "sand"]

const BUILDINGS := {
	"belt": {"name": "Bant", "color": "463b78", "desc": "Parmağını sürükleyerek bant çek. Ürünleri taşır."},
	"drill": {"name": "Matkap", "color": "ffb627", "desc": "Kaynak karesine kur. Cevheri okun yönüne verir."},
	"furnace": {"name": "Fırın", "color": "ff5e5b", "desc": "Cevheri eritir: külçe ve cam yapar."},
	"workshop": {"name": "Atölye", "color": "2ec4b6", "desc": "Tek malzemeyi işler: dişli, tel, kafes."},
	"assembler": {"name": "Montaj", "color": "b15eff", "desc": "Birden çok malzemeyi birleştirir."},
}

const TOOL_ORDER := ["pan", "belt", "drill", "furnace", "workshop", "assembler", "delete"]

# Tarif anahtarı = çıktı ürünü
const RECIPES := {
	"iron": {"m": "furnace", "in": {"ore_iron": 1}, "n": 1, "t": 1.2},
	"copper": {"m": "furnace", "in": {"ore_copper": 1}, "n": 1, "t": 1.2},
	"glass": {"m": "furnace", "in": {"sand": 2}, "n": 1, "t": 1.6},
	"gear": {"m": "workshop", "in": {"iron": 2}, "n": 1, "t": 1.6},
	"wire": {"m": "workshop", "in": {"copper": 1}, "n": 2, "t": 1.2},
	"frame": {"m": "workshop", "in": {"steel": 2}, "n": 1, "t": 2.4},
	"steel": {"m": "assembler", "in": {"iron": 2, "coal": 1}, "n": 1, "t": 2.0},
	"motor": {"m": "assembler", "in": {"gear": 2, "wire": 2}, "n": 1, "t": 3.0},
	"bulb": {"m": "assembler", "in": {"glass": 1, "wire": 1}, "n": 1, "t": 2.0},
	"chip": {"m": "assembler", "in": {"wire": 3, "steel": 1}, "n": 1, "t": 3.0},
	"robot": {"m": "assembler", "in": {"motor": 1, "chip": 1, "frame": 1}, "n": 1, "t": 4.0},
}

const GOALS := [
	{"need": {"ore_iron": 15}, "unlock": ["furnace", "r:iron"],
		"text": "Mavi-gri taşlar demir cevheri. Üstüne Matkap kur, oku Merkeze baksın; sonra Bant çekip Merkeze bağla."},
	{"need": {"iron": 20}, "unlock": ["workshop", "r:gear", "r:copper"],
		"text": "Matkap > Bant > Fırın > Bant > Merkez. Fırın cevheri demir külçeye çevirir."},
	{"need": {"gear": 20, "copper": 20}, "unlock": ["r:wire"],
		"text": "Atölye 2 demir külçeden dişli yapar. Turuncu taşlar bakır: onu da fırında erit."},
	{"need": {"wire": 40, "gear": 20}, "unlock": ["assembler", "r:motor", "r:glass"],
		"text": "Atölyeye bakır külçe ver, tel çıksın. Tarifi değiştirmek için makineye dokun."},
	{"need": {"motor": 15, "glass": 30}, "unlock": ["r:bulb", "r:steel"],
		"text": "Montaj birden çok malzeme alır: 2 dişli + 2 tel = Motor. Sarı kum fırında cama döner."},
	{"need": {"bulb": 20, "steel": 30}, "unlock": ["r:chip", "r:frame"],
		"text": "Çelik için Montaja demir külçe ve kömür (koyu taşlar) getir."},
	{"need": {"chip": 20, "frame": 20}, "unlock": ["r:robot"],
		"text": "Devre: 3 tel + 1 çelik. Kafes: Atölyede 2 çelik."},
	{"need": {"robot": 10}, "unlock": [],
		"text": "Son büyük sipariş: Motor + Devre + Kafes = Robot!"},
]

const RESEARCH_ORDER := ["drill", "belt", "machine"]
const RESEARCH := {
	"drill": {"name": "Matkap Hızı", "desc": "Matkaplar %30 daha hızlı kazar.",
		"costs": [{"ore_iron": 30}, {"iron": 40}, {"gear": 40, "copper": 40}, {"motor": 20}, {"chip": 20}, {"robot": 10}]},
	"belt": {"name": "Bant Hızı", "desc": "Bantlar daha hızlı akar.",
		"costs": [{"iron": 25}, {"gear": 30}, {"wire": 60}, {"steel": 40}, {"bulb": 40}, {"robot": 10}]},
	"machine": {"name": "Makine Hızı", "desc": "Fırın, Atölye ve Montaj %25 daha hızlı.",
		"costs": [{"iron": 40}, {"gear": 40, "wire": 40}, {"motor": 25}, {"bulb": 30, "steel": 30}, {"frame": 25}, {"robot": 15}]},
}


static func item_name(id: String) -> String:
	return ITEMS[id]["name"] if ITEMS.has(id) else id


static func goal(idx: int) -> Dictionary:
	if idx < GOALS.size():
		return GOALS[idx]
	var k := idx - GOALS.size() + 1
	return {"need": {"robot": 10 + 5 * k, "bulb": 20 + 10 * k}, "unlock": [],
		"text": "Ek sipariş %d. Fabrikanı büyüt, hızı araştır!" % k}
