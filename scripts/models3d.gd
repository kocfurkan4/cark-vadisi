class_name Modeller
extends RefCounted
## Binaların özgün 3B modelleri (14 Aralık 2026'da onaylanan taslaklardan).
## Model, tabanı y=0 ve merkezi orijinde olacak şekilde kurulur; ön yüz +z'dedir.
## Oyunda yön 0 = +x olduğu için mesh sonunda 90° çevrilir (ön yüz +x'e bakar).

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var _ctr := Vector3(0, 0.3, 0)

static var _cache := {}


static func C(h: String) -> Color:
	return Color(h)


func _tri(a: Vector3, b: Vector3, d: Vector3, col: Color, center: Vector3) -> void:
	var nn := (b - a).cross(d - a)
	if nn.length_squared() < 1e-12:
		return
	nn = nn.normalized()
	if nn.dot((a + b + d) / 3.0 - center) < 0.0:
		nn = -nn
	for p in [a, b, d]:
		v.append(p)
		n.append(nn)
		c.append(col)


func _poly(pts: Array, col: Color, center: Vector3) -> void:
	# düzlemsel çokgeni üçgenle (içbükey olabilir: dişli, kemer)
	if pts.size() < 3:
		return
	var nrm := Vector3.ZERO
	for i in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		nrm += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	var ax := 0
	var an := nrm.abs()
	if an.y >= an.x and an.y >= an.z:
		ax = 1
	elif an.z >= an.x:
		ax = 2
	var p2 := PackedVector2Array()
	for p in pts:
		var q: Vector3 = p
		p2.append(Vector2(q.y, q.z) if ax == 0 else (Vector2(q.x, q.z) if ax == 1 else Vector2(q.x, q.y)))
	var idx := Geometry2D.triangulate_polygon(p2)
	if idx.is_empty():
		p2.reverse()
		var rp := pts.duplicate()
		rp.reverse()
		idx = Geometry2D.triangulate_polygon(p2)
		pts = rp
	for i in range(0, idx.size(), 3):
		_tri(pts[idx[i]], pts[idx[i + 1]], pts[idx[i + 2]], col, center)


## 2B çokgeni bir eksen boyunca uzatır. plane: "xz" (yukarı), "xy" (z boyunca), "zy" (x boyunca)
func extrude(poly: Array, plane: String, a0: float, a1: float, col: Color, top := Color(0, 0, 0, 0), side := Color(0, 0, 0, 0), off := Vector3.ZERO) -> void:
	var P := func(u: float, w: float, a: float) -> Vector3:
		var p: Vector3
		match plane:
			"xz":
				p = Vector3(u, a, w)
			"xy":
				p = Vector3(u, w, a)
			_:
				p = Vector3(a, w, u)
		return p + off
	var tc := top if top.a > 0.0 else col
	var sc := side if side.a > 0.0 else col
	var cap0 := []
	var cap1 := []
	var allc := Vector3.ZERO
	for q in poly:
		cap0.append(P.call(q.x, q.y, a0))
		cap1.append(P.call(q.x, q.y, a1))
	for p in cap0 + cap1:
		allc += p
	allc /= float(cap0.size() * 2)
	_poly(cap1, tc, allc)
	_poly(cap0, tc if plane != "xz" else col.darkened(0.3), allc)
	for i in poly.size():
		var j := (i + 1) % poly.size()
		var s := sc
		_tri(cap0[i], cap0[j], cap1[j], s, allc)
		_tri(cap0[i], cap1[j], cap1[i], s, allc)


func box(x: float, y: float, z: float, sx: float, sy: float, sz: float, col: Color, top := Color(0, 0, 0, 0)) -> void:
	var poly := [Vector2(x - sx / 2, z - sz / 2), Vector2(x + sx / 2, z - sz / 2), Vector2(x + sx / 2, z + sz / 2), Vector2(x - sx / 2, z + sz / 2)]
	extrude(poly, "xz", y, y + sy, col, top if top.a > 0.0 else col.lightened(0.07))


static func circle(r: float, k := 16, a0 := 0.0) -> Array:
	var out := []
	for i in k:
		var a := a0 + i * TAU / k
		out.append(Vector2(r * cos(a), r * sin(a)))
	return out


func cyl(x: float, y: float, z: float, r: float, h: float, col: Color, k := 16, top := Color(0, 0, 0, 0)) -> void:
	var poly := []
	for q in circle(r, k):
		poly.append(Vector2(x, z) + q)
	extrude(poly, "xz", y, y + h, col, top if top.a > 0.0 else col.lightened(0.07))


func hcyl_x(x0: float, x1: float, y: float, z: float, r: float, col: Color, k := 14) -> void:
	var poly := []
	for q in circle(r, k):
		poly.append(Vector2(z + q.x, y + q.y))
	extrude(poly, "zy", x0, x1, col)


func cone(x: float, y: float, z: float, r: float, h: float, col: Color, k := 14, down := false) -> void:
	var ap := Vector3(x, y - h if down else y + h, z)
	var base := []
	for q in circle(r, k):
		base.append(Vector3(x + q.x, y, z + q.y))
	var ce := (ap + Vector3(x, y, z)) * 0.5
	_poly(base, col.darkened(0.2), ce)
	for i in k:
		_tri(base[i], base[(i + 1) % k], ap, col.lightened(0.04 * (i % 2)), ce)


static func gear_poly(r: float, teeth := 10, ri := 0.78) -> Array:
	var out := []
	for i in teeth * 4:
		var a := i * TAU / (teeth * 4)
		var rr := r if (i % 4) in [1, 2] else r * ri
		out.append(Vector2(rr * cos(a), rr * sin(a)))
	return out


## Düz yüz (önceden bir yüzeyin üstüne yapışık)
func flat(pts: Array, col: Color) -> void:
	_poly(pts, col, _ctr)


func mesh(rot_front := true) -> ArrayMesh:
	if rot_front:
		var b := Basis(Vector3.UP, PI * 0.5)
		for i in v.size():
			v[i] = b * v[i]
			n[i] = b * n[i]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, Dunya3D.vc_mat())
	return m


# ================= modeller =================

static func build(t: String, k := 1) -> ArrayMesh:
	var key := "%s:%d" % [t, k]
	if _cache.has(key):
		return _cache[key]
	var m := Modeller.new()
	match t:
		"drill":
			m._drill()
		"splitter":
			m._splitter()
		"tunnel":
			m._tunnel()
		"furnace":
			m._furnace()
		"workshop":
			m._workshop()
		"assembler":
			m._assembler()
		"factory":
			m._factory()
		"relay":
			m._relay()
		"bench":
			m._bench()
		"lamp":
			m._lamp()
		"garden":
			m._garden()
		"flag":
			m._flag()
		"statue":
			m._statue()
		"fountain":
			m._fountain()
		_:
			m.box(0, 0, 0, 0.9, 0.5, 0.9, C("8a9096"))
	if k > 1:
		m._tier(t, k)
	var out := m.mesh()
	_cache[key] = out
	return out


func _drill() -> void:
	var y := C("c9a03a")
	var k := C("45484c")
	for sx in [-0.38, 0.38]:
		for sz in [-0.38, 0.38]:
			box(sx, 0, sz, 0.12, 0.5, 0.12, k)
	box(0, 0.5, 0, 0.92, 0.2, 0.92, y, C("d4ad4c"))
	box(0, 0.7, 0, 0.5, 0.36, 0.5, C("8a9096"))
	cone(0, 0.5, 0, 0.18, 0.4, C("b4b9be"), 12, true)
	for d in [Vector2(0.25, -0.3), Vector2(-0.3, 0.2), Vector2(-0.1, -0.32)]:
		box(d.x, 0, d.y, 0.1, 0.08, 0.1, C("7a7166"))
	# çıkış oluğu (ön): yönü belli etsin
	box(0, 0.38, 0.44, 0.3, 0.1, 0.16, C("45484c"), C("55595e"))


func _splitter() -> void:
	var p := C("6f8189")
	box(0, 0, 0, 0.9, 0.38, 0.9, p, C("82939a"))
	box(-0.47, 0.06, 0, 0.06, 0.24, 0.4, C("2a2c2e"))
	box(0.47, 0.06, 0, 0.06, 0.24, 0.4, C("2a2c2e"))
	box(0, 0.06, 0.47, 0.4, 0.24, 0.06, C("2a2c2e"))
	var w := C("dcd8cf")
	var yy := 0.382
	flat([Vector3(-0.3, yy, 0), Vector3(-0.12, yy, -0.12), Vector3(-0.12, yy, 0.12)], w)
	flat([Vector3(0.3, yy, 0), Vector3(0.12, yy, -0.12), Vector3(0.12, yy, 0.12)], w)
	flat([Vector3(0, yy, 0.3), Vector3(-0.12, yy, 0.12), Vector3(0.12, yy, 0.12)], w)
	cyl(0, 0.38, 0, 0.1, 0.06, w)


func _tunnel() -> void:
	var st := C("9a9388")
	var outer := [Vector2(-0.46, 0.0), Vector2(0.46, 0.0)]
	for i in range(13):
		var a := i * PI / 12.0
		outer.append(Vector2(0.46 * cos(a), 0.35 + 0.42 * sin(a)))
	extrude(outer, "xy", -0.4, 0.4, st)
	var inner := [Vector2(-0.26, 0.0), Vector2(0.26, 0.0)]
	for i in range(1, 10):
		var a := i * PI / 10.0
		inner.append(Vector2(0.26 * cos(a), 0.35 + 0.24 * sin(a)))
	var ip := []
	for q in inner:
		ip.append(Vector3(q.x, q.y, 0.402))
	flat(ip, C("2a2c2e"))
	for a in [0.5, 1.2, 1.95, 2.65]:
		var x := 0.36 * cos(a)
		var y := 0.35 + 0.33 * sin(a)
		flat([Vector3(x - 0.05, y - 0.04, 0.403), Vector3(x + 0.05, y - 0.04, 0.403), Vector3(x + 0.05, y + 0.04, 0.403), Vector3(x - 0.05, y + 0.04, 0.403)], C("7d766b"))
	flat([Vector3(-0.12, 0.003, 0.4), Vector3(0.12, 0.003, 0.4), Vector3(0.12, 0.003, 0.6), Vector3(-0.12, 0.003, 0.6)], C("3a3d40"))


# ---------- süsler ----------

func _bench() -> void:
	var w := C("8a6a48")
	var iron := C("3f4246")
	for sx in [-0.3, 0.3]:
		box(sx, 0, 0, 0.05, 0.2, 0.3, iron)
		box(sx, 0.2, -0.13, 0.05, 0.28, 0.05, iron)
	box(0, 0.2, 0.0, 0.78, 0.05, 0.32, w, C("9a7a56"))
	box(0, 0.32, -0.14, 0.78, 0.07, 0.04, w)
	box(0, 0.42, -0.14, 0.78, 0.07, 0.04, w)


func _lamp() -> void:
	var iron := C("3a3d40")
	cyl(0, 0, 0, 0.1, 0.08, iron, 10)
	cyl(0, 0.08, 0, 0.035, 0.95, iron, 8)
	box(0, 1.0, 0.1, 0.04, 0.04, 0.22, iron)
	box(0, 0.94, 0.2, 0.14, 0.08, 0.14, C("f1dfa9"), C("3a3d40"))
	box(0, 1.02, 0.2, 0.18, 0.03, 0.18, iron)


func _garden() -> void:
	var stone := C("a39d93")
	box(0, 0, 0, 0.84, 0.18, 0.84, stone, C("b1aba1"))
	box(0, 0.18, 0, 0.72, 0.02, 0.72, C("5b4634"))
	for e in [[-0.2, -0.18, 0.2], [0.18, -0.15, 0.17], [0.0, 0.17, 0.22], [-0.24, 0.2, 0.14], [0.24, 0.22, 0.13]]:
		cyl(e[0], 0.2, e[1], e[2] * 0.75, e[2] * 1.2, C("4f7a45"), 8, C("5d8a50"))
	for e in [[-0.06, 0.0, "d9c27a"], [0.26, 0.02, "c9786a"], [-0.3, 0.0, "e6e1d3"], [0.08, -0.3, "c9786a"]]:
		box(e[0], 0.2, e[1], 0.06, 0.16, 0.06, C(e[2]))


func _flag() -> void:
	cyl(0, 0, 0, 0.16, 0.1, C("948d82"), 10)
	cyl(0, 0.1, 0, 0.03, 1.4, C("8a9096"), 8)
	box(0.0, 1.12, 0.23, 0.015, 0.3, 0.44, C("b38b3a"))
	box(0.0, 1.24, 0.23, 0.017, 0.05, 0.44, C("6f5a2a"))


func _statue() -> void:
	var stone := C("8f8a82")
	box(0, 0, 0, 0.8, 0.22, 0.8, stone, C("a19c93"))
	box(0, 0.22, 0, 0.56, 0.3, 0.56, C("9a958d"))
	var br := C("6e5a3a")
	# figür: gövde, baş, kaldırılmış kollar ve tepede çark
	box(0, 0.52, 0, 0.22, 0.42, 0.16, br)
	cyl(0, 0.94, 0, 0.08, 0.14, br, 10)
	box(-0.14, 0.82, 0, 0.06, 0.32, 0.06, br)
	box(0.14, 0.82, 0, 0.06, 0.32, 0.06, br)
	var gp := []
	for q in gear_poly(0.18, 8):
		gp.append(q)
	extrude(gp, "xy", -0.03, 0.03, C("8a6b3c"), C("8a6b3c"), C("7a5e34"), Vector3(0, 1.26, 0))


func _fountain() -> void:
	var stone := C("a39d93")
	var poly := []
	for q in circle(0.92, 20):
		poly.append(q)
	extrude(poly, "xz", 0, 0.3, stone, C("b5afa5"))
	var inner := []
	for q in circle(0.78, 20):
		inner.append(Vector3(q.x, 0.305, q.y))
	_poly(inner, C("6f97a6"), Vector3(0, 1, 0))
	cyl(0, 0.3, 0, 0.14, 0.42, stone, 12)
	cyl(0, 0.72, 0, 0.32, 0.08, stone, 16, C("b5afa5"))
	cyl(0, 0.8, 0, 0.06, 0.18, stone, 10)


## Aktarma Kulesi: ana kulenin küçük kardeşi (beton kaide, krem gövde, pencereler, tepede pirinç çark)
func _relay() -> void:
	box(0, 0, 0, 1.86, 0.32, 1.86, C("948d82"), C("a39d93"))
	box(0, 0.32, 0, 1.5, 0.1, 1.5, C("807a71"))
	box(0, 0.42, 0, 0.92, 1.05, 0.92, C("d6cfc0"), C("e2dccf"))
	for side in 4:
		var R := Basis(Vector3.UP, side * PI * 0.5)
		for row in 2:
			for i in 2:
				var x := -0.18 + i * 0.36
				var y := 0.62 + row * 0.38
				var q := [Vector3(x - 0.1, y, 0.462), Vector3(x + 0.1, y, 0.462), Vector3(x + 0.1, y + 0.2, 0.462), Vector3(x - 0.1, y + 0.2, 0.462)]
				var qq := []
				for v in q:
					qq.append(R * v)
				flat(qq, C("4b5257"))
	box(0, 1.47, 0, 1.04, 0.08, 1.04, C("807a71"))
	box(0, 1.55, 0, 0.16, 0.12, 0.16, C("6f6a63"))
	# kapı ve iki bayrak direği
	flat([Vector3(-0.14, 0.42, 0.463), Vector3(0.14, 0.42, 0.463), Vector3(0.14, 0.72, 0.463), Vector3(-0.14, 0.72, 0.463)], C("5a4632"))
	for sx in [-0.78, 0.78]:
		box(sx, 0.32, 0.78, 0.04, 0.8, 0.04, C("8a9096"))
		box(sx + 0.09, 0.96, 0.78, 0.18, 0.12, 0.012, C("b38b3a"))


func _furnace() -> void:
	box(0, 0, 0, 1.8, 0.75, 1.8, C("86432f"), C("93503b"))
	for row in 4:
		var yy := 0.12 + row * 0.17
		flat([Vector3(-0.9, yy, 0.902), Vector3(0.9, yy, 0.902), Vector3(0.9, yy + 0.015, 0.902), Vector3(-0.9, yy + 0.015, 0.902)], C("7e3f2e"))
	var y0 := 0.75
	for e in [[0.62, 0.18], [0.52, 0.16], [0.38, 0.14], [0.22, 0.1]]:
		cyl(-0.15, y0, 0.05, e[0], e[1], C("8e867b"), 16, C("9d958a"))
		y0 += e[1]
	var mouth := [Vector3(-0.47, 0.08, 0.904), Vector3(0.17, 0.08, 0.904)]
	for i in range(11):
		var a := i * PI / 10.0
		mouth.append(Vector3(0.32 * cos(a) - 0.15, 0.3 + 0.24 * sin(a), 0.904))
	flat(mouth, C("d9822e"))
	var inner := []
	for q in mouth:
		inner.append(Vector3((q.x + 0.15) * 0.6 - 0.15, q.y * 0.8 + 0.02, 0.906))
	flat(inner, C("f5b85a"))
	box(0.62, 0.75, -0.55, 0.34, 0.95, 0.34, C("6a6662"), C("7f7b76"))
	box(0.62, 1.7, -0.55, 0.42, 0.1, 0.42, C("4c4946"))


func _workshop() -> void:
	box(0, 0, 0, 1.8, 0.7, 1.8, C("7d8f84"), C("8fa196"))
	for i in 3:
		var z0 := -0.9 + i * 0.6
		extrude([Vector2(z0, 0.7), Vector2(z0 + 0.6, 0.7), Vector2(z0 + 0.6, 1.15)], "zy", -0.9, 0.9, C("5c6a62"))
		if i < 2:
			var zz := z0 + 0.6 + 0.003
			flat([Vector3(-0.85, 0.72, zz), Vector3(0.85, 0.72, zz), Vector3(0.85, 1.12, zz), Vector3(-0.85, 1.12, zz)], C("a7bfc8"))
	flat([Vector3(-0.25, 0, 0.903), Vector3(0.25, 0, 0.903), Vector3(0.25, 0.5, 0.903), Vector3(-0.25, 0.5, 0.903)], C("34373a"))
	# büyük dişli ayrı parçadır (part "ws_gear"), burada yalnız mili
	var hp := []
	for q in circle(0.08, 10):
		hp.append(Vector2(q.x, q.y + 0.75))
	extrude(hp, "zy", -1.0, -0.9, C("6a6662"))


func _assembler() -> void:
	box(0, 0, 0, 1.8, 0.55, 1.8, C("b9ae98"), C("c7bda9"))
	box(0, 0.55, 0, 1.5, 0.5, 1.5, C("7f969e"), C("8ea5ad"))
	var y := C("c9a03a")
	cyl(0.2, 1.05, 0.1, 0.22, 0.12, y)
	box(0.2, 1.17, 0.1, 0.14, 0.5, 0.14, y)
	box(-0.05, 1.6, 0.1, 0.6, 0.12, 0.14, y)
	box(-0.32, 1.38, 0.1, 0.1, 0.28, 0.1, C("45484c"))
	cyl(-0.32, 1.32, 0.1, 0.1, 0.06, C("8f3f30"))
	for i in 3:
		var x := -0.5 + i * 0.25
		var col: Color = [C("6b9a5a"), C("c9a03a"), C("8f3f30")][i]
		flat([Vector3(x, 0.2, 0.903), Vector3(x + 0.14, 0.2, 0.903), Vector3(x + 0.14, 0.34, 0.903), Vector3(x, 0.34, 0.903)], col)


func _factory() -> void:
	box(0, 0, 0, 1.85, 0.95, 1.85, C("c4bdb0"), C("d0cabe"))
	var roof := []
	for i in range(13):
		var a := i * PI / 12.0
		roof.append(Vector2(0.9 * cos(a), 0.95 + 0.45 * sin(a)))
	extrude(roof, "zy", -0.92, 0.92, C("7c8389"))
	flat([Vector3(-0.35, 0.18, 0.929), Vector3(0.35, 0.18, 0.929), Vector3(0.35, 0.75, 0.929), Vector3(-0.35, 0.75, 0.929)], C("6c7177"))
	for i in 4:
		var yy := 0.28 + i * 0.12
		flat([Vector3(-0.33, yy, 0.931), Vector3(0.33, yy, 0.931), Vector3(0.33, yy + 0.02, 0.931), Vector3(-0.33, yy + 0.02, 0.931)], C("53585d"))
	for bx in [-0.55, 0.55]:
		cyl(bx, 0.95, -0.55, 0.16, 1.1, C("7f7b76"), 14, C("53585d"))
		cyl(bx, 1.75, -0.55, 0.17, 0.1, C("9e4f3a"), 14)


## Kademe eklentileri: 2 çelik kaide, 3 pirinç kuşak, 4 bakır boru, 5 tepe lambası
func _tier(t: String, k: int) -> void:
	var s := 0.98 if Data.size_of(t) == 1 else 1.96
	var h := 0.75
	match t:
		"drill":
			h = 0.7
		"furnace":
			h = 0.75
		"workshop":
			h = 0.7
		"assembler":
			h = 0.55
		"factory":
			h = 0.95
		"splitter":
			h = 0.38
		"tunnel":
			h = 0.3
	if k >= 2:
		# çelik kaide: tabanda koyu çelik çerçeve
		for e in [[0, s / 2], [0, -s / 2]]:
			box(0, 0, e[1], s, 0.07, 0.06, C("55595e"))
		for e in [[s / 2, 0], [-s / 2, 0]]:
			box(e[0], 0, 0, 0.06, 0.07, s, C("55595e"))
	if k >= 3:
		# pirinç kuşak, üst kenarın hemen altında
		var hh := h - 0.08
		box(0, hh, s / 2 - 0.04, s - 0.06, 0.05, 0.03, C("b8892e"))
		box(s / 2 - 0.04, hh, 0, 0.03, 0.05, s - 0.06, C("b8892e"))
		box(-s / 2 + 0.04, hh, 0, 0.03, 0.05, s - 0.06, C("b8892e"))
	if k >= 4:
		# bakır boru: ön sol köşede yükselip çatıyı aşan baca borusu
		var px := s / 2 - 0.08
		var pz := s / 2 - 0.08
		var top_h := h + 0.45
		cyl(px, 0, pz, 0.065, top_h, C("b46d3c"), 10)
		cyl(px, top_h, pz, 0.09, 0.07, C("8a5530"), 10)
		cyl(px, h * 0.5, pz, 0.08, 0.05, C("8a5530"), 10)
	if k >= 5:
		# pirinç tepe lambası ve sıcak ışıklı fener
		var lx := -s / 2 + 0.12
		var lz := s / 2 - 0.12
		var lt := h + 0.55
		cyl(lx, 0, lz, 0.035, lt, C("8a6d2a"), 8)
		box(lx, lt, lz, 0.16, 0.14, 0.16, C("f0d58a"), C("fff0c0"))
		box(lx, lt + 0.14, lz, 0.2, 0.04, 0.2, C("8a6d2a"))


# ================= hareketli parçalar =================
## Döner: [mesh, modeldeki konum, dönme ekseni (model koordinatı)]

static func part(name: String) -> Array:
	var key := "part:" + name
	if _cache.has(key):
		return _cache[key]
	var m := Modeller.new()
	var pos := Vector3.ZERO
	var axis := Vector3.UP
	match name:
		"drill_top":
			m.cyl(0, 0, 0, 0.12, 0.25, C("b4b9be"), 12)
			for i in 3:
				var a := i * TAU / 3.0
				m.box(cos(a) * 0.14, 0.04, sin(a) * 0.14, 0.08, 0.17, 0.08, C("8a9096"))
			m.cyl(0, 0.25, 0, 0.06, 0.06, C("c9a03a"), 8)
			pos = Vector3(0, 1.06, 0)
		"ws_gear":
			var gp := []
			for q in gear_poly(0.5, 12):
				gp.append(q)
			m.extrude(gp, "zy", -0.05, 0.05, C("a8996f"))
			var hp := []
			for q in circle(0.15, 12):
				hp.append(q)
			m.extrude(hp, "zy", -0.08, 0.08, C("6a6662"))
			pos = Vector3(-0.97, 0.75, 0)
			axis = Vector3.RIGHT
		"spray":
			m.cyl(0, 0, 0, 0.05, 0.25, C("cfe2e6"), 8)
			pos = Vector3(0, 0.98, 0)
		"relay_gear":
			m.extrude(gear_poly(0.36, 10), "xy", -0.05, 0.05, C("b38b3a"), C("b38b3a"), C("9a7832"))
			m.extrude(circle(0.13, 12), "xy", -0.07, 0.07, C("948d82"))
			pos = Vector3(0, 1.98, 0)
			axis = Vector3.BACK
		"puff":
			m.box(0, 0, 0, 0.22, 0.2, 0.22, C("d8d6d2"), C("e6e4e0"))
			pos = Vector3(0.62, 1.85, -0.55)
	var R := Basis(Vector3.UP, PI * 0.5)
	var out := [m.mesh(true), R * pos, R * axis]
	_cache[key] = out
	return out


static func hub_body() -> ArrayMesh:
	if _cache.has("hub"):
		return _cache["hub"]
	var m := Modeller.new()
	m.box(0, 0, 0, 2.9, 0.55, 2.9, C("948d82"), C("a39d93"))
	m.box(0, 0.55, 0, 2.3, 0.15, 2.3, C("807a71"))
	m.box(0, 0.7, 0, 1.4, 1.5, 1.4, C("d6cfc0"), C("e2dccf"))
	# dört yüzde iki sıra pencere
	for side in 4:
		var R := Basis(Vector3.UP, side * PI * 0.5)
		for row in 2:
			for i in 3:
				var x := -0.45 + i * 0.45
				var yy := 0.95 + row * 0.45
				var pts := []
				for q in [Vector2(x - 0.12, yy), Vector2(x + 0.12, yy), Vector2(x + 0.12, yy + 0.25), Vector2(x - 0.12, yy + 0.25)]:
					pts.append(R * Vector3(q.x, q.y, 0.703))
				m._poly(pts, C("8ea5ad"), Vector3(0, 1.4, 0))
	m.box(0, 2.2, 0, 1.6, 0.14, 1.6, C("565b5f"))
	m.box(0, 2.34, 0, 0.3, 0.5, 0.3, C("565b5f"))
	for sx in [-1.3, 1.3]:
		for sz in [-1.3, 1.3]:
			m.cyl(sx, 0.55, sz, 0.04, 0.9, C("cfcfcd"), 8)
			var fc := C("8f3f30") if sz > 0 else C("8ea5ad")
			m._poly([Vector3(sx, 1.45, sz), Vector3(sx + 0.35, 1.35, sz), Vector3(sx, 1.22, sz)], fc, Vector3(sx, 1.3, sz - 1.0))
	var out := m.mesh(false)
	_cache["hub"] = out
	return out


## Kulenin dikine dev çarkı: merkez orijinde, xy düzleminde (z ekseni etrafında döner)
static func hub_gear() -> ArrayMesh:
	var m := Modeller.new()
	m.extrude(gear_poly(0.95, 12), "xy", -0.12, 0.12, C("b38b3a"), C("b38b3a"), C("9a7832"))
	m.extrude(circle(0.38, 16), "xy", -0.16, 0.16, C("948d82"))
	var star := []
	for i in 10:
		var a := PI / 2 + i * PI / 5
		var r := 0.26 if i % 2 == 0 else 0.11
		star.append(Vector3(r * cos(a), r * sin(a), 0.165))
	m._poly(star, C("d6cfc0"), Vector3(0, 0, -1))
	var star2 := []
	for q in star:
		star2.append(Vector3(q.x, q.y, -0.165))
	m._poly(star2, C("d6cfc0"), Vector3(0, 0, 1))
	return m.mesh(false)
