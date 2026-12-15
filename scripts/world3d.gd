class_name Dunya3D
extends Node3D
## 3B dünya: parça parça arazi, su, tepeler, madenler, ağaçlar, binalar (geçici kutular),
## bant üstü ürünler, hayalet önizleme ve eğik, döndürülebilir dik (ortografik) kamera.
## 1 kare = 1 birim. Kare (x, y) -> 3B (x + 0.5, yükseklik, y + 0.5).

const CHUNK := 16
const PITCH := 55.0
const CAM_DIST := 40.0
const BASE_SIZE := 26.0
const WATER_BED := -0.3
const WATER_TOP := -0.07

# eski 2B görünümle aynı alanlar (main.gd bunları kullanır)
var sim: Sim
var t := 0.0
var selected := Vector2i(-999, -999)
var flash := {}
var hub_pulse := 0.0
var ghost := [] # [çapa, tür, yön, uygun_mu, giriş_yönü]
var del_preview := {}
var sel_rect := Rect2i()

var zoom := 0.8
var yaw_step := 0 # 0..3, her biri 90 derece
var target := Vector3.ZERO

var cam: Camera3D
var sun: DirectionalLight3D
var hill_h := PackedFloat32Array()
var chunks := {} # Vector2i -> MeshInstance3D
var _fog_lv := -1
var _rv := -1
var _bver := -1
var _bnodes := {} # çapa -> Node3D
var _bmesh := {} # tür -> ArrayMesh
var items_mm: MultiMeshInstance3D
var belt_mm: MultiMeshInstance3D
var corner_mm: MultiMeshInstance3D
const BELT_STRAIGHT := "res://assets/kenney/conveyor-sides.glb"
const BELT_CORNER := "res://assets/kenney/conveyor-corner.glb"
var ghost_pool := []
var mat_ghost_ok: StandardMaterial3D
var mat_ghost_bad: StandardMaterial3D
var mat_sel: StandardMaterial3D
var mat_del: StandardMaterial3D
var hub_gear: Node3D

const C_GRASS := Color("8ea36c")
const C_GRASS2 := Color("97ab74")
const C_DIRT := Color("b39a72")
const C_BED := Color("3e5f6e")
const C_HILL := Color("8a8378")
const C_HILL_TOP := Color("9a9388")
const C_ROCK := Color("6c6862")
const C_ROCK_TOP := Color("8b8781")
const C_SNOW := Color("e9ebec")
const C_FOG := Color("2b2e30")
const ORE_COL := {
	"ore_iron": "7a4a3a", "ore_copper": "3f8a6a", "coal": "2b2b2d", "sand": "d8c28f", "limestone": "ddd6c4",
	"ore_tin": "4b3f38", "quartz": "e4e6ea", "bauxite": "a0573a", "oil": "141416", "sulfur": "c9b33a",
	"ore_gold": "d4a73a", "lithium": "d8bfc0",
}
const B_COL := {
	"belt": "3a3d40", "drill": "c9a03a", "splitter": "6f8189", "tunnel": "9a9388",
	"furnace": "9e4f3a", "workshop": "7d8f84", "assembler": "b9ae98", "factory": "c4bdb0",
}


func _ready() -> void:
	_setup_env()
	_compute_hills()
	_build_terrain()
	_build_nature()
	_build_hub()
	_setup_items()
	_setup_ghost()
	focus(Vector2(Data.HUB) + Vector2(0.5, 1.5))


# ================= ortam, ışık, kamera =================

func _setup_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2a2c2e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfe3e6")
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_color = Color("fff7ec")
	sun.light_energy = 0.82
	sun.light_specular = 0.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 1.0
	cam.far = 200.0
	add_child(cam)
	cam.make_current()


func _cam_update() -> void:
	target.x = clampf(target.x, 0.0, Data.MAP_W)
	target.z = clampf(target.z, 0.0, Data.MAP_H)
	cam.size = BASE_SIZE / zoom
	var yaw := deg_to_rad(45.0 + 90.0 * yaw_step)
	var pitch := deg_to_rad(PITCH)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	cam.position = target + back * CAM_DIST
	cam.look_at(target, Vector3.UP)
	sun.directional_shadow_max_distance = CAM_DIST + cam.size * 1.3


func focus(cell: Vector2) -> void:
	target = Vector3(cell.x, 0.0, cell.y)
	_cam_update()


func rotate_cam(dir := 1) -> void:
	var mid := get_viewport().get_visible_rect().size * 0.5
	var before := pick_world(mid)
	yaw_step = posmod(yaw_step + dir, 4)
	_cam_update()
	target += Vector3(before.x, 0, before.y) - _v3(pick_world(mid))
	_cam_update()


func pan(prev: Vector2, now: Vector2) -> void:
	var a := pick_world(prev)
	var b := pick_world(now)
	target += Vector3(a.x - b.x, 0.0, a.y - b.y)
	_cam_update()


func set_zoom(z: float, screen_pos: Vector2) -> void:
	var before := pick_world(screen_pos)
	zoom = clampf(z, 0.4, 2.4)
	_cam_update()
	var after := pick_world(screen_pos)
	target += Vector3(before.x - after.x, 0.0, before.y - after.y)
	_cam_update()


static func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## Ekran noktasının zemindeki yeri (kare biriminde, kesirli)
func pick_world(screen_pos: Vector2) -> Vector2:
	var o := cam.project_ray_origin(screen_pos)
	var n := cam.project_ray_normal(screen_pos)
	if absf(n.y) < 0.0001:
		return Vector2(o.x, o.z)
	var k := -o.y / n.y
	var p := o + n * k
	return Vector2(p.x, p.z)


func pick_cell(screen_pos: Vector2) -> Vector2i:
	var w := pick_world(screen_pos)
	return Vector2i(floori(w.x), floori(w.y))


## Kare koordinatındaki (kesirli) noktanın ekrandaki yeri
func cell_to_screen(c: Vector2) -> Vector2:
	return cam.unproject_position(Vector3(c.x, 0.0, c.y))


# ================= arazi =================

func _compute_hills() -> void:
	var n := Data.MAP_W * Data.MAP_H
	hill_h.resize(n)
	var dist := PackedInt32Array()
	dist.resize(n)
	var q := []
	for y in Data.MAP_H:
		for x in Data.MAP_W:
			var i := y * Data.MAP_W + x
			var tt := sim.terrain[i]
			if tt == 3 or tt == 4:
				dist[i] = 999
				var edge := false
				for d in Sim.DIRS:
					var nb: Vector2i = Vector2i(x, y) + d
					if not sim.in_bounds(nb) or sim.terrain[sim.idx(nb)] != tt:
						edge = true
				if edge:
					dist[i] = 1
					q.append(Vector2i(x, y))
			else:
				dist[i] = 0
	var k := 0
	while k < q.size():
		var p: Vector2i = q[k]
		k += 1
		var dp := dist[sim.idx(p)]
		for d in Sim.DIRS:
			var nb: Vector2i = p + d
			if sim.in_bounds(nb) and dist[sim.idx(nb)] > dp + 1 and sim.terrain[sim.idx(nb)] == sim.terrain[sim.idx(p)]:
				dist[sim.idx(nb)] = dp + 1
				q.append(nb)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.2
	for i in n:
		if dist[i] > 0:
			var x := i % Data.MAP_W
			var y := i / Data.MAP_W
			if sim.terrain[i] == 4:
				# dağ: yamaçtan içeri hızla yükselir, 3-6 birim
				hill_h[i] = snappedf(minf(1.1 + 0.75 * dist[i] + noise.get_noise_2d(x, y) * 0.5, 6.0), 0.2)
			else:
				hill_h[i] = snappedf(minf(0.35 + 0.32 * dist[i] + noise.get_noise_2d(x, y) * 0.25, 2.6), 0.15)


func height_at(p: Vector2i) -> float:
	if not sim.in_bounds(p):
		return WATER_BED
	match sim.terrain[sim.idx(p)]:
		1:
			return WATER_BED
		3, 4:
			return hill_h[sim.idx(p)]
	return 0.0


func _top_color(p: Vector2i, n: float) -> Color:
	match sim.terrain[sim.idx(p)]:
		1:
			return C_BED
		2:
			return C_DIRT.lerp(C_DIRT.darkened(0.1), n)
		3:
			return C_HILL.lerp(C_HILL_TOP, clampf(hill_h[sim.idx(p)] / 2.0 + n * 0.3, 0.0, 1.0))
		4:
			var hh: float = hill_h[sim.idx(p)]
			if hh + n * 0.8 > 4.4:
				return C_SNOW.lerp(C_SNOW.darkened(0.06), n)
			return C_ROCK.lerp(C_ROCK_TOP, clampf(hh / 4.5 + n * 0.25, 0.0, 1.0))
	return C_GRASS.lerp(C_GRASS2, n)


func _build_terrain() -> void:
	for c in chunks.values():
		c.queue_free()
	chunks.clear()
	_fog_lv = sim.research.get("explore", 0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("cloud_tex", _noise_tex(3, 0.012, 256))
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/water.gdshader")
	wmat.set_shader_parameter("ripple_tex", _noise_tex(8, 0.05, 128))
	var noise := FastNoiseLite.new()
	noise.seed = 21
	noise.frequency = 0.15
	var R := Data.reveal_radius(_fog_lv)
	for cy in ceili(float(Data.MAP_H) / CHUNK):
		for cx in ceili(float(Data.MAP_W) / CHUNK):
			var v := PackedVector3Array()
			var nr := PackedVector3Array()
			var col := PackedColorArray()
			var wv := PackedVector3Array()
			var wn := PackedVector3Array()
			var wc := PackedColorArray()
			for y in range(cy * CHUNK, mini((cy + 1) * CHUNK, Data.MAP_H)):
				for x in range(cx * CHUNK, mini((cx + 1) * CHUNK, Data.MAP_W)):
					var p := Vector2i(x, y)
					var h := height_at(p)
					var nn := clampf(0.5 + noise.get_noise_2d(x, y) * 0.9, 0.0, 1.0)
					var fogk := clampf(sim.fog_dist(p) / 2.5, 0.0, 1.0) * 0.78
					var top := _top_color(p, nn).lerp(C_FOG, fogk)
					_quad(v, nr, col, Vector3(x, h, y), Vector3(x + 1, h, y), Vector3(x + 1, h, y + 1), Vector3(x, h, y + 1), Vector3.UP, top)
					# yan yüzler: komşu daha alçaksa
					var side := top.darkened(0.22)
					var hs := [height_at(p + Vector2i(1, 0)), height_at(p + Vector2i(0, 1)), height_at(p + Vector2i(-1, 0)), height_at(p + Vector2i(0, -1))]
					if hs[0] < h:
						_quad(v, nr, col, Vector3(x + 1, h, y), Vector3(x + 1, hs[0], y), Vector3(x + 1, hs[0], y + 1), Vector3(x + 1, h, y + 1), Vector3.RIGHT, side)
					if hs[1] < h:
						_quad(v, nr, col, Vector3(x, h, y + 1), Vector3(x + 1, h, y + 1), Vector3(x + 1, hs[1], y + 1), Vector3(x, hs[1], y + 1), Vector3.BACK, side)
					if hs[2] < h:
						_quad(v, nr, col, Vector3(x, h, y), Vector3(x, h, y + 1), Vector3(x, hs[2], y + 1), Vector3(x, hs[2], y), Vector3.LEFT, side)
					if hs[3] < h:
						_quad(v, nr, col, Vector3(x, h, y), Vector3(x, hs[3], y), Vector3(x + 1, hs[3], y), Vector3(x + 1, h, y), Vector3.FORWARD, side)
					if sim.terrain[sim.idx(p)] == 1:
						var wcol := Color(1, 1, 1).lerp(C_FOG * 2.0, fogk)
						_quad(wv, wn, wc, Vector3(x, WATER_TOP, y), Vector3(x + 1, WATER_TOP, y), Vector3(x + 1, WATER_TOP, y + 1), Vector3(x, WATER_TOP, y + 1), Vector3.UP, wcol)
			var mi := MeshInstance3D.new()
			mi.mesh = _mesh(v, nr, col, mat)
			if wv.size() > 0:
				var wm := MeshInstance3D.new()
				wm.mesh = _mesh(wv, wn, wc, wmat)
				wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.add_child(wm)
			add_child(mi)
			chunks[Vector2i(cx, cy)] = mi


static var _ntex := {}


## Döşenebilir gürültü dokusu (bulut gölgesi, su pırıltısı)
static func _noise_tex(seed: int, freq: float, size: int) -> NoiseTexture2D:
	var key := "%d:%f:%d" % [seed, freq, size]
	if _ntex.has(key):
		return _ntex[key]
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = freq
	var tx := NoiseTexture2D.new()
	tx.noise = nz
	tx.width = size
	tx.height = size
	tx.seamless = true
	_ntex[key] = tx
	return tx


static func _quad(v: PackedVector3Array, nr: PackedVector3Array, col: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, cl: Color) -> void:
	for p in [a, b, c, a, c, d]:
		v.append(p)
		nr.append(n)
		col.append(cl)


static func _mesh(v: PackedVector3Array, nr: PackedVector3Array, col: PackedColorArray, mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	return m


# ================= basit şekil yardımcıları (düz gölgeli) =================

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, center: Vector3) -> void:
		var nn := (b - a).cross(d - a).normalized()
		if nn.dot((a + b + d) / 3.0 - center) < 0.0:
			nn = -nn
		for p in [a, b, d]:
			v.append(p)
			n.append(nn)
			c.append(col)

	func box(ctr: Vector3, size: Vector3, col: Color, top: Color = Color(0, 0, 0, 0)) -> void:
		var h := size * 0.5
		var tc := top if top.a > 0.0 else col.lightened(0.08)
		var P := func(sx: float, sy: float, sz: float) -> Vector3: return ctr + Vector3(h.x * sx, h.y * sy, h.z * sz)
		var faces := [
			[Vector3.UP, [P.call(-1, 1, -1), P.call(1, 1, -1), P.call(1, 1, 1), P.call(-1, 1, 1)], tc],
			[Vector3.DOWN, [P.call(-1, -1, -1), P.call(1, -1, -1), P.call(1, -1, 1), P.call(-1, -1, 1)], col.darkened(0.3)],
			[Vector3.RIGHT, [P.call(1, -1, -1), P.call(1, 1, -1), P.call(1, 1, 1), P.call(1, -1, 1)], col],
			[Vector3.LEFT, [P.call(-1, -1, -1), P.call(-1, 1, -1), P.call(-1, 1, 1), P.call(-1, -1, 1)], col],
			[Vector3.BACK, [P.call(-1, -1, 1), P.call(1, -1, 1), P.call(1, 1, 1), P.call(-1, 1, 1)], col],
			[Vector3.FORWARD, [P.call(-1, -1, -1), P.call(1, -1, -1), P.call(1, 1, -1), P.call(-1, 1, -1)], col],
		]
		for f in faces:
			var q: Array = f[1]
			for p in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				v.append(p)
				n.append(f[0])
				c.append(f[2])

	func cyl(ctr: Vector3, r: float, hgt: float, col: Color, seg := 10) -> void:
		var center := ctr + Vector3(0, hgt * 0.5, 0)
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := ctr + Vector3(cos(a0) * r, 0, sin(a0) * r)
			var p1 := ctr + Vector3(cos(a1) * r, 0, sin(a1) * r)
			var u := Vector3(0, hgt, 0)
			tri(p0, p1, p1 + u, col, center)
			tri(p0, p1 + u, p0 + u, col, center)
			tri(ctr + u, p0 + u, p1 + u, col.lightened(0.08), center)

	func cone(ctr: Vector3, r: float, hgt: float, col: Color, seg := 7) -> void:
		var apex := ctr + Vector3(0, hgt, 0)
		var center := ctr + Vector3(0, hgt * 0.3, 0)
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := ctr + Vector3(cos(a0) * r, 0, sin(a0) * r)
			var p1 := ctr + Vector3(cos(a1) * r, 0, sin(a1) * r)
			tri(p0, p1, apex, col.lightened(0.04 * (i % 2)), center)
			tri(p0, p1, ctr, col.darkened(0.3), center + Vector3(0, 1, 0))

	func rock(ctr: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
		var pts := []
		for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, -0.7)]:
			pts.append(ctr + d * r * rng.randf_range(0.75, 1.15) + Vector3(0, rng.randf_range(0.0, 0.08) * r, 0))
		var top := ctr + Vector3(rng.randf_range(-0.2, 0.2) * r, r * rng.randf_range(0.7, 1.0), rng.randf_range(-0.2, 0.2) * r)
		# kenar sırası: açıya göre
		pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.z - ctr.z, a.x - ctr.x) < atan2(b.z - ctr.z, b.x - ctr.x))
		var center := ctr + Vector3(0, r * 0.3, 0)
		for i in pts.size():
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[(i + 1) % pts.size()]
			tri(a, b, top, col.lightened(rng.randf_range(-0.06, 0.1)), center)

	func crystal(ctr: Vector3, r: float, hgt: float, tilt: Vector3, col: Color) -> void:
		var basis := Basis.from_euler(tilt)
		var seg := 6
		var center := ctr + basis * Vector3(0, hgt * 0.5, 0)
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := ctr + basis * Vector3(cos(a0) * r, 0, sin(a0) * r)
			var p1 := ctr + basis * Vector3(cos(a1) * r, 0, sin(a1) * r)
			var m0 := ctr + basis * Vector3(cos(a0) * r, hgt * 0.75, sin(a0) * r)
			var m1 := ctr + basis * Vector3(cos(a1) * r, hgt * 0.75, sin(a1) * r)
			var tip := ctr + basis * Vector3(0, hgt, 0)
			var k := 0.94 + 0.08 * (i % 2)
			tri(p0, p1, m1, col * k, center)
			tri(p0, m1, m0, col * k, center)
			tri(m0, m1, tip, col.lightened(0.12), center)

	func mesh(mat: Material = null) -> ArrayMesh:
		return Dunya3D._mesh(v, n, c, mat if mat else Dunya3D.vc_mat())


static func vc_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ================= doğa ve madenler =================

var _nat := {} # parça -> doğa ağı


## Doğayı çizer; only verilirse yalnızca o parçaları yeniden kurar
func _build_nature(only := {}) -> void:
	var rng := RandomNumberGenerator.new()
	# madenler: tür başına tek bir ağ (her kare 2-3 parça), arazi parçasına göre bölünür
	var per_chunk := {} # Vector2i -> Geo
	for k in only:
		per_chunk[k] = Geo.new()
	for p in sim.resources:
		var key := Vector2i(p.x / CHUNK, p.y / CHUNK)
		if not only.is_empty() and not only.has(key):
			continue
		rng.seed = p.x * 73856093 + p.y * 19349663
		if not per_chunk.has(key):
			per_chunk[key] = Geo.new()
		var g: Geo = per_chunk[key]
		var t2: String = sim.resources[p]
		var col := Color(ORE_COL[t2])
		var c := Vector3(p.x + 0.5, 0.0, p.y + 0.5)
		match t2:
			"oil":
				var pts := []
				for i in 8:
					var a := TAU * i / 8.0
					pts.append(c + Vector3(cos(a) * rng.randf_range(0.42, 0.5), 0.02, sin(a) * rng.randf_range(0.42, 0.5)))
				for i in 8:
					g.tri(c + Vector3(0, 0.02, 0), pts[i], pts[(i + 1) % 8], col, c - Vector3(0, 1, 0))
			"quartz", "lithium":
				g.rock(c, 0.3, Color("8b8781"), rng)
				for k in 3:
					g.crystal(c + Vector3(rng.randf_range(-0.18, 0.18), 0.05, rng.randf_range(-0.18, 0.18)), 0.06, rng.randf_range(0.3, 0.5),
						Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)), col)
			"sand":
				g.rock(c, 0.42, col, rng)
			_:
				for k in 3:
					var host := k == 2 and t2 in ["ore_copper", "ore_tin", "sulfur", "ore_gold"]
					g.rock(c + Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25)), rng.randf_range(0.16, 0.24),
						Color("8b8781") if host else col, rng)
	# ağaçlar, çalılar, kayalar
	for p in sim.decor:
		var key := Vector2i(p.x / CHUNK, p.y / CHUNK)
		if not only.is_empty() and not only.has(key):
			continue
		rng.seed = p.x * 83492791 + p.y * 2971215073
		if not per_chunk.has(key):
			per_chunk[key] = Geo.new()
		var g: Geo = per_chunk[key]
		var c := Vector3(p.x + 0.5 + rng.randf_range(-0.2, 0.2), 0.0, p.y + 0.5 + rng.randf_range(-0.2, 0.2))
		match sim.decor[p]:
			1:
				var s := rng.randf_range(0.8, 1.15)
				g.cyl(c, 0.06 * s, 0.25 * s, Color("6b4a33"), 5)
				g.cone(c + Vector3(0, 0.2 * s, 0), 0.36 * s, 0.55 * s, Color("3c6638"))
				g.cone(c + Vector3(0, 0.5 * s, 0), 0.26 * s, 0.45 * s, Color("4a7843"))
			2:
				g.rock(c, 0.2, Color("56804a"), rng)
			4:
				g.rock(c, 0.16, Color("8f8b84"), rng)
	var mat := vc_mat()
	for key in per_chunk:
		if _nat.has(key) and is_instance_valid(_nat[key]):
			_nat[key].queue_free()
		_nat.erase(key)
		if per_chunk[key].v.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = per_chunk[key].mesh(mat)
		chunks[key].add_child(mi)
		_nat[key] = mi


# ================= Çark Kulesi (geçici) =================

func _build_hub() -> void:
	var c := Vector3(Data.HUB.x + 0.5, 0.0, Data.HUB.y + 0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = Modeller.hub_body()
	mi.position = c
	add_child(mi)
	hub_gear = MeshInstance3D.new()
	hub_gear.mesh = Modeller.hub_gear()
	hub_gear.position = c + Vector3(0, 3.2, 0)
	add_child(hub_gear)


# ================= binalar (geçici kutular) =================

func _building_mesh(tp: String) -> ArrayMesh:
	if _bmesh.has(tp):
		return _bmesh[tp]
	var g := Geo.new()
	var n := Data.size_of(tp)
	var col := Color(B_COL.get(tp, "8a9096"))
	var c := Vector3(n * 0.5, 0, n * 0.5)
	if tp == "belt":
		g.box(c + Vector3(0, 0.06, 0), Vector3(1.0, 0.12, 0.86), col, Color("45484c"))
		g.box(c + Vector3(0, 0.14, 0.43), Vector3(1.0, 0.05, 0.06), Color("8f969c"))
		g.box(c + Vector3(0, 0.14, -0.43), Vector3(1.0, 0.05, 0.06), Color("8f969c"))
		var y := 0.125
		g.tri(c + Vector3(0.22, y, 0), c + Vector3(-0.12, y, -0.2), c + Vector3(-0.12, y, 0.2), Color("6a6f74"), c)
	else:
		var hgt: float = Data.height_of(tp) * 1.6
		g.box(c + Vector3(0, hgt * 0.5, 0), Vector3(n * 0.88, hgt, n * 0.88), col)
		var y2 := hgt + 0.01
		var s := 0.22 * n
		g.tri(c + Vector3(s, y2, 0), c + Vector3(-s * 0.6, y2, -s * 0.7), c + Vector3(-s * 0.6, y2, s * 0.7), Color("2a2c2e"), c)
	_bmesh[tp] = g.mesh()
	return _bmesh[tp]


## Kenney modelinden ilk ağı alır (dönüşümüyle birlikte)
static func _glb_mesh(path: String) -> Mesh:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var found: Mesh = null
	var stack := [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			found = (n as MeshInstance3D).mesh
			break
		stack.append_array(n.get_children())
	root.free()
	return found


func _belt_layer(path: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var m := _glb_mesh(path)
	if m == null:
		m = _building_mesh("belt")
	mm.mesh = m
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	return mi


## Bantlar tek tek düğüm değil, iki çoklu ağ (düz ve köşe): binlerce bantta da hızlı
func _sync_belts() -> void:
	if belt_mm == null:
		belt_mm = _belt_layer(BELT_STRAIGHT)
		corner_mm = _belt_layer(BELT_CORNER)
	var st := []
	var co := []
	_straight = []
	_belt_cells = []
	for a in sim.s:
		var b: Dictionary = sim.s[a]
		if b["t"] != "belt":
			continue
		_belt_cells.append(a)
		var pos := Vector3(a.x + 0.5, 0.0, a.y + 0.5)
		var r: int = b["r"]
		var cin: int = b["cin"]
		if cin == r or cin == (r + 2) % 4:
			st.append(Transform3D(Basis(Vector3.UP, -PI * 0.5 * r), pos))
			_straight.append([pos, r])
		else:
			# model, ekranda bakıldığında +z ve -x kenarlarını bağlıyor: bu yüzden eşleşmeye 180° eklenir
			var want := [(cin + 2) % 4, r]
			for k in 4:
				var e := [(3 + k) % 4, k % 4]
				if (e[0] == want[0] and e[1] == want[1]) or (e[0] == want[1] and e[1] == want[0]):
					co.append(Transform3D(Basis(Vector3.UP, -PI * 0.5 * (k + 2)), pos))
					break
	for pair in [[belt_mm, st], [corner_mm, co]]:
		var mm: MultiMesh = pair[0].multimesh
		var arr: Array = pair[1]
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])


var _skin_v := -1
var _smat: Material = null


## Bina kaplaması: köşe renklerini kaplama rengiyle çarpar
func _skin_mat() -> Material:
	if _smat == null:
		var m := vc_mat()
		m.albedo_color = Color(Data.SKINS.get(sim.skin_b, Data.SKINS["none"])["tint"])
		_smat = m
	return _smat


func _apply_skins() -> void:
	_skin_v = sim.skin_ver
	_smat = null
	for a in _bnodes:
		if sim.s.has(a) and not Data.DECOS.has(sim.s[a]["t"]) and sim.s[a]["t"] != "relay":
			_bnodes[a].material_override = _skin_mat()
	if belt_mm:
		var tint := Color(Data.SKINS.get(sim.skin_belt, Data.SKINS["none"])["tint"])
		for mi in [belt_mm, corner_mm]:
			var src: Material = mi.multimesh.mesh.surface_get_material(0)
			if src is BaseMaterial3D:
				var d: BaseMaterial3D = src.duplicate()
				d.albedo_color = tint
				mi.material_override = d


func _sync_buildings() -> void:
	_sync_belts()
	if sim.skin_ver != _skin_v:
		_apply_skins()
	for a in _bnodes.keys():
		if not sim.s.has(a) or _bnodes[a].get_meta("t") != "%s:%d" % [sim.s[a]["t"], sim.s[a].get("k", 1)]:
			_bnodes[a].queue_free()
			_bnodes.erase(a)
	for a in sim.s:
		var b: Dictionary = sim.s[a]
		if b["t"] == "belt":
			continue
		var node: MeshInstance3D = _bnodes.get(a)
		if node == null:
			node = MeshInstance3D.new()
			node.mesh = Modeller.build(b["t"], int(b.get("k", 1)))
			if not Data.DECOS.has(b["t"]) and b["t"] != "relay":
				node.material_override = _skin_mat()
			node.set_meta("t", "%s:%d" % [b["t"], b.get("k", 1)])
			add_child(node)
			_bnodes[a] = node
			_add_parts(node, b["t"])
		var n := Data.size_of(b["t"])
		var c := Vector3(a.x + n * 0.5, 0, a.y + n * 0.5)
		node.basis = Basis(Vector3.UP, -PI * 0.5 * b["r"])
		node.position = c


## Dönen/hareketli parçalar: binanın çocuk düğümleri
func _add_parts(node: MeshInstance3D, t: String) -> void:
	var names := []
	match t:
		"drill":
			names = ["drill_top"]
		"workshop":
			names = ["ws_gear"]
		"furnace":
			names = ["puff", "puff", "puff"]
		"relay":
			names = ["relay_gear"]
		"fountain":
			names = ["spray"]
	var parts := []
	for i in names.size():
		var pd: Array = Modeller.part(names[i])
		var mi := MeshInstance3D.new()
		mi.mesh = pd[0]
		mi.position = pd[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if names[i] == "puff" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.set_meta("axis", pd[2])
		mi.set_meta("base", pd[1])
		mi.set_meta("kind", names[i])
		mi.set_meta("ph", float(i) / maxf(1.0, names.size()))
		node.add_child(mi)
		parts.append(mi)
	node.set_meta("parts", parts)
	# uyarı tabelası (duran makine): kırmızı yuvarlak üstünde "!"
	if t in ["drill", "furnace", "workshop", "assembler", "factory"]:
		var lb := Label3D.new()
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = false
		lb.pixel_size = 0.006
		lb.font_size = 64
		lb.outline_size = 0
		lb.modulate = Color("f2f0eb")
		lb.text = "!"
		var n := Data.size_of(t)
		lb.position = Vector3(0, Data.height_of(t) * 1.6 + 0.9 + (0.4 if n == 2 else 0.2), 0)
		var disc := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.4
		sm.radial_segments = 12
		sm.rings = 6
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color("be503e")
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.no_depth_test = true
		dm.render_priority = 1
		sm.material = dm
		disc.mesh = sm
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lb.render_priority = 2
		var warn := Node3D.new()
		warn.position = lb.position
		lb.position = Vector3.ZERO
		warn.add_child(disc)
		warn.add_child(lb)
		warn.visible = false
		node.add_child(warn)
		node.set_meta("warn", warn)


var _idle := {}
var _anim_r := 30.0


## Parçaları canlandırır; uzun süre duran makinenin üstünde uyarı gösterir
func _animate(delta: float) -> void:
	_anim_r = cam.size * 1.35 + 3.0
	for a in _bnodes:
		if not sim.s.has(a):
			continue
		var b: Dictionary = sim.s[a]
		var node: MeshInstance3D = _bnodes[a]
		var active := false
		var stalled := false
		match b["t"]:
			"drill":
				active = sim.resources.has(a) and b["out"].is_empty()
				stalled = sim.resources.has(a) and not b["out"].is_empty()
			"furnace", "workshop", "assembler", "factory":
				active = b["c"]
				stalled = b["rec"] != "" and not b["c"]
		if stalled:
			_idle[a] = _idle.get(a, 0.0) + delta
		else:
			_idle.erase(a)
		var w: Node3D = node.get_meta("warn") if node.has_meta("warn") else null
		if w:
			(w as Node3D).visible = _idle.get(a, 0.0) > 6.0
			if (w as Node3D).visible:
				(w as Node3D).position.y += sin(t * 4.0) * 0.002
		if absf(a.x - target.x) > _anim_r or absf(a.y - target.z) > _anim_r:
			continue
		for p in node.get_meta("parts", []):
			var mi: MeshInstance3D = p
			match mi.get_meta("kind"):
				"drill_top":
					if active:
						mi.rotate(mi.get_meta("axis"), delta * 6.0)
				"relay_gear":
					mi.rotate(mi.get_meta("axis"), delta * 0.8)
				"spray":
					mi.scale = Vector3(1, 1.0 + 0.25 * sin(t * 5.0), 1)
				"ws_gear":
					if active:
						mi.rotate(mi.get_meta("axis"), delta * 1.5)
				"puff":
					# duman yalnız çalışırken: yükselir, büyür, kaybolur
					var ph: float = fposmod(t * 0.45 + float(mi.get_meta("ph")), 1.0)
					mi.visible = active
					var base: Vector3 = mi.get_meta("base")
					mi.position = base + Vector3(ph * 0.15, ph * 0.9, 0)
					mi.scale = Vector3.ONE * (0.6 + ph * 0.9) * (1.0 - ph * 0.5)


# ================= bant üstü ürünler =================

## Ürünlerin gerçekçi renkleri (Data'daki eski canlı renklerin yerine)
const ITEM_COL := {
	"iron": "8a9096", "copper": "c07a4a", "glass": "a9c9cf", "gear": "7f868c", "wire": "b46d3c",
	"steel": "5f646a", "lens": "c6dde0", "motor": "4a4f55", "bulb": "e8dcaa", "battery": "3a3d40",
	"chip": "2f5e3f", "frame": "7d8288", "sensor": "3f4448", "robot": "b9ae98", "drone": "55595e",
}
var item_mms := {}
var arrow_mm: MultiMeshInstance3D
var _straight := [] # [konum, yön] düz bantlar: akan oklar için


func _setup_items() -> void:
	items_mm = null


static func item_color(id: String) -> Color:
	if ORE_COL.has(id):
		return Color(ORE_COL[id])
	return Color(ITEM_COL.get(id, "8a9096"))


## Ürün başına küçük, düz gölgeli 3B şekil (taban y=0, ~0.3 birim)
static func _item_mesh(id: String) -> ArrayMesh:
	var g := Geo.new()
	var col := item_color(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var o := Vector3.ZERO
	var shape: String = Data.ITEMS[id].get("shape", "rock")
	match id:
		"oil":
			g.cyl(o, 0.12, 0.26, Color("2b2e31"), 10)
			g.cyl(o + Vector3(0, 0.08, 0), 0.125, 0.025, Color("8a6d2a"), 10)
			g.cyl(o + Vector3(0, 0.18, 0), 0.125, 0.025, Color("8a6d2a"), 10)
		"iron", "copper", "steel":
			g.box(o + Vector3(0, 0.05, 0), Vector3(0.3, 0.1, 0.16), col, col.lightened(0.18))
			g.box(o + Vector3(0, 0.13, 0), Vector3(0.24, 0.06, 0.12), col, col.lightened(0.24))
		"glass":
			g.box(o + Vector3(0, 0.03, 0), Vector3(0.3, 0.05, 0.24), col, col.lightened(0.25))
		"gear":
			g.cyl(o, 0.11, 0.07, col, 12)
			for k in 8:
				var a := TAU * k / 8.0
				g.box(o + Vector3(cos(a) * 0.13, 0.035, sin(a) * 0.13), Vector3(0.05, 0.07, 0.05), col)
			g.cyl(o + Vector3(0, 0.07, 0), 0.035, 0.01, Color("2b2e31"), 8)
		"wire":
			g.cyl(o, 0.13, 0.03, Color("6b5a44"), 10)
			g.cyl(o + Vector3(0, 0.03, 0), 0.1, 0.14, col, 10)
			g.cyl(o + Vector3(0, 0.17, 0), 0.13, 0.03, Color("6b5a44"), 10)
		"lens":
			g.cyl(o, 0.12, 0.04, Color("8a9096"), 12)
			g.cyl(o + Vector3(0, 0.04, 0), 0.1, 0.03, col, 12)
		"motor":
			g.box(o + Vector3(0, 0.1, 0), Vector3(0.22, 0.2, 0.2), col, col.lightened(0.1))
			g.box(o + Vector3(0.14, 0.1, 0), Vector3(0.06, 0.08, 0.08), Color("c07a4a"))
		"bulb":
			g.cyl(o, 0.06, 0.08, Color("8a9096"), 8)
			g.cyl(o + Vector3(0, 0.08, 0), 0.1, 0.1, col, 10)
			g.cone(o + Vector3(0, 0.18, 0), 0.1, 0.08, col, 10)
		"battery":
			g.cyl(o, 0.08, 0.24, col, 10)
			g.cyl(o + Vector3(0, 0.24, 0), 0.04, 0.04, Color("b8892e"), 8)
			g.cyl(o + Vector3(0, 0.15, 0), 0.082, 0.04, Color("b8892e"), 10)
		"chip":
			g.box(o + Vector3(0, 0.02, 0), Vector3(0.28, 0.03, 0.22), col, col.lightened(0.1))
			g.box(o + Vector3(0, 0.05, 0), Vector3(0.1, 0.03, 0.1), Color("2b2e31"))
		"frame":
			for sx in [-1, 1]:
				g.box(o + Vector3(sx * 0.12, 0.12, 0), Vector3(0.04, 0.24, 0.24), col)
				g.box(o + Vector3(0, 0.12, sx * 0.12), Vector3(0.24, 0.24, 0.04), col)
		"sensor":
			g.box(o + Vector3(0, 0.08, 0), Vector3(0.2, 0.16, 0.2), col, col.lightened(0.12))
			g.cyl(o + Vector3(0, 0.16, 0), 0.05, 0.02, Color("a9c9cf"), 8)
		"robot":
			g.box(o + Vector3(0, 0.09, 0), Vector3(0.2, 0.18, 0.16), col)
			g.box(o + Vector3(0, 0.22, 0), Vector3(0.12, 0.08, 0.12), Color("8a9096"))
		"drone":
			g.box(o + Vector3(0, 0.05, 0), Vector3(0.14, 0.06, 0.14), col)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					g.cyl(o + Vector3(sx * 0.11, 0.06, sz * 0.11), 0.06, 0.015, Color("2b2e31"), 8)
		_:
			if shape == "diamond":
				g.crystal(o, 0.07, 0.26, Vector3(0.15, 0, 0.1), col)
				g.crystal(o + Vector3(0.07, 0, 0.04), 0.05, 0.16, Vector3(-0.2, 0, 0.3), col)
			else:
				g.rock(o + Vector3(0, 0.0, 0), 0.15, col, rng)
				g.rock(o + Vector3(0.06, 0.0, 0.05), 0.09, col.darkened(0.08), rng)
	return g.mesh()


func _item_layer(id: String) -> MultiMesh:
	if item_mms.has(id):
		return item_mms[id].multimesh
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _item_mesh(id)
	mm.instance_count = 256
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	item_mms[id] = mi
	return mm


func _item_pos(a: Vector2i, b: Dictionary) -> Vector3:
	var c := Vector2(a) + Vector2(0.5, 0.5)
	var out_d := Vector2(Sim.DIRS[b["r"]])
	var in_d := Vector2(Sim.DIRS[b["cin"]])
	var f: float = b["p"]
	var p: Vector2
	if b["cin"] == b["r"]:
		p = c + out_d * (f - 0.5)
	else:
		var s := c - in_d * 0.5
		var e := c + out_d * 0.5
		p = s.lerp(c, f).lerp(c.lerp(e, f), f)
	return Vector3(p.x, 0.36, p.y)


## Düz bantların üstünde banda göre akan ince oklar (bant hareketini gösterir)
func _update_arrows() -> void:
	if arrow_mm == null:
		var g := Geo.new()
		var c := Color("2a2c2e")
		g.tri(Vector3(0.12, 0, 0), Vector3(-0.06, 0, -0.16), Vector3(-0.02, 0, 0), c, Vector3(0, -1, 0))
		g.tri(Vector3(0.12, 0, 0), Vector3(-0.02, 0, 0), Vector3(-0.06, 0, 0.16), c, Vector3(0, -1, 0))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g.mesh()
		arrow_mm = MultiMeshInstance3D.new()
		arrow_mm.multimesh = mm
		arrow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(arrow_mm)
	var mm2 := arrow_mm.multimesh
	if mm2.instance_count != _straight.size():
		mm2.instance_count = _straight.size()
	var f := fposmod(t * sim.belt_speed() * 0.5, 1.0) - 0.5
	for i in _straight.size():
		var e: Array = _straight[i]
		var d := Vector2(Sim.DIRS[e[1]])
		var pos: Vector3 = e[0] + Vector3(d.x * f * 0.8, 0.405, d.y * f * 0.8)
		mm2.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -PI * 0.5 * e[1]), pos))


var _belt_cells := []
var _belt_bases := []


func _update_items() -> void:
	_update_arrows()
	var groups := {}
	if _belt_bases.is_empty():
		for r in 4:
			_belt_bases.append(Basis(Vector3.UP, -PI * 0.5 * r).scaled(Vector3.ONE * 1.3))
	# yalnızca ekrana yakın bantlar (büyük fabrikada kare süresini düşürür)
	var tx := target.x
	var tz := target.z
	var rr := cam.size * 1.35 + 2.0
	for a in _belt_cells:
		if absf(a.x - tx) > rr or absf(a.y - tz) > rr:
			continue
		var b = sim.s.get(a)
		if b == null or b["it"] == "":
			continue
		if not groups.has(b["it"]):
			groups[b["it"]] = []
		groups[b["it"]].append(Transform3D(_belt_bases[b["r"]], _item_pos(a, b) + Vector3(0, 0.04, 0)))
	for id in item_mms:
		if not groups.has(id):
			item_mms[id].multimesh.visible_instance_count = 0
	for id in groups:
		var mm := _item_layer(id)
		var arr: Array = groups[id]
		if arr.size() > mm.instance_count:
			mm.instance_count = nexthigher(arr.size())
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		mm.visible_instance_count = arr.size()


static func nexthigher(n: int) -> int:
	var k := 256
	while k < n:
		k *= 2
	return k


# ================= hayalet, seçim, silme önizlemesi =================

func _setup_ghost() -> void:
	mat_ghost_ok = _flat_mat(Color(0.45, 0.85, 0.45, 0.45))
	mat_ghost_bad = _flat_mat(Color(0.9, 0.3, 0.25, 0.45))
	mat_sel = _flat_mat(Color(0.83, 0.65, 0.23, 0.35))
	mat_del = _flat_mat(Color(0.85, 0.25, 0.2, 0.5))


static func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	return m


func _ghost_box(i: int, pos: Vector3, size: Vector3, mat: Material) -> void:
	while ghost_pool.size() <= i:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		ghost_pool.append(mi)
	var g: MeshInstance3D = ghost_pool[i]
	g.visible = true
	(g.mesh as BoxMesh).size = size
	g.material_override = mat
	g.position = pos


func _update_ghost() -> void:
	var i := 0
	for e in ghost:
		var a: Vector2i = e[0]
		var n := Data.size_of(e[1])
		var hgt: float = 0.16 if e[1] == "belt" else Data.height_of(e[1]) * 1.6
		_ghost_box(i, Vector3(a.x + n * 0.5, hgt * 0.5, a.y + n * 0.5), Vector3(n * 0.92, hgt, n * 0.92), mat_ghost_ok if e[3] else mat_ghost_bad)
		i += 1
	for p in del_preview:
		_ghost_box(i, Vector3(p.x + 0.5, 0.3, p.y + 0.5), Vector3(0.96, 0.6, 0.96), mat_del)
		i += 1
	if sel_rect.size != Vector2i.ZERO:
		var r := sel_rect
		_ghost_box(i, Vector3(r.position.x + r.size.x * 0.5, 0.05, r.position.y + r.size.y * 0.5), Vector3(r.size.x, 0.1, r.size.y), mat_sel)
		i += 1
	if sim.s.has(selected):
		var n := Data.size_of(sim.s[selected]["t"])
		_ghost_box(i, Vector3(selected.x + n * 0.5, 0.04, selected.y + n * 0.5), Vector3(n + 0.2, 0.08, n + 0.2), mat_sel)
		i += 1
	for k in range(i, ghost_pool.size()):
		ghost_pool[k].visible = false


# ================= kare döngüsü =================

func _process(delta: float) -> void:
	t += delta
	hub_pulse = maxf(0.0, hub_pulse - delta * 2.5)
	for k in flash.keys():
		flash[k] -= delta
		if flash[k] <= 0.0:
			flash.erase(k)
	if hub_gear:
		hub_gear.rotation.z = -t * (0.6 + hub_pulse * 4.0)
	if sim.research.get("explore", 0) != _fog_lv or sim.reveal_ver != _rv:
		_rv = sim.reveal_ver
		_build_terrain()
		_build_nature()
	if not sim.decor_changed.is_empty():
		var keys := {}
		for p in sim.decor_changed:
			keys[Vector2i(p.x / CHUNK, p.y / CHUNK)] = true
		sim.decor_changed.clear()
		_build_nature(keys)
	if sim.version != _bver:
		_bver = sim.version
		_sync_buildings()
	_animate(delta)
	_update_items()
	_update_ghost()
