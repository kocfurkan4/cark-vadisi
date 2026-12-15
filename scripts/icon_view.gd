class_name IconView
extends Control
## Arayüzde ürün ya da bina simgesi: oyundaki 3B modelden bir kez çizilen resim.
## Modeli olmayan özel simgeler (dükkân, şablon...) eski 2B çizimle kalır.

var item := ""
var building := ""
var rot := 0
var tier := 1
var col := Color("1b1433")
var animate := false
var _t := 0.0
var _frames := 0

const MODEL_TYPES := ["belt", "drill", "splitter", "tunnel", "furnace", "workshop", "assembler", "factory", "relay", "bench", "lamp", "garden", "flag", "statue", "fountain"]
static var _tex := {}


static func make_item(id: String, sz := 36.0) -> IconView:
	var v := IconView.new()
	v.item = id
	v.custom_minimum_size = Vector2(sz, sz)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func make_building(t: String, sz := 52.0, r := 0, k := 1) -> IconView:
	var v := IconView.new()
	v.building = t
	v.rot = r
	v.tier = k
	v.custom_minimum_size = Vector2(sz, sz)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


## 3B modelden simge: ayrı bir dünyada küçük bir görüntü alanı bir kez çizer
static func texture_for(kind: String, id: String, k := 1) -> Texture2D:
	var key := "%s:%s:%d" % [kind, id, k]
	if _tex.has(key):
		return _tex[key]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or DisplayServer.get_name() == "headless":
		return null
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfe3e6")
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 0.85
	sun.light_specular = 0.0
	vp.add_child(sun)
	var mi := MeshInstance3D.new()
	var fit := 1.6
	var cy := 0.45
	if kind == "b":
		mi.mesh = Modeller.build(id, k) if id != "belt" else _belt_mesh()
		mi.rotation.y = -PI * 0.5
		var n := Data.size_of(id)
		fit = 1.55 if n == 1 else 2.9
		cy = 0.45 if n == 1 else 0.75
	else:
		mi.mesh = Dunya3D._item_mesh(id)
		fit = 0.62
		cy = 0.13
	vp.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = fit
	var yaw := deg_to_rad(-35.0)
	var pitch := deg_to_rad(-38.0)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	cam.transform = Transform3D(b, Vector3(0, cy, 0) + b.z * 10.0)
	vp.add_child(cam)
	tree.root.add_child.call_deferred(vp)
	var tx := vp.get_texture()
	_tex[key] = tx
	return tx


static func _belt_mesh() -> Mesh:
	var m := Dunya3D._glb_mesh("res://assets/kenney/conveyor-sides.glb")
	return m


func _process(delta: float) -> void:
	if animate:
		_t += delta
		queue_redraw()
	elif _frames < 6:
		_frames += 1
		queue_redraw()


func _draw() -> void:
	var m := minf(size.x, size.y)
	var tx: Texture2D = null
	if item != "" and Data.ITEMS.has(item):
		tx = texture_for("i", item)
	elif building in MODEL_TYPES:
		tx = texture_for("b", building, tier)
	if tx:
		var r := Rect2((size - Vector2(m, m)) * 0.5, Vector2(m, m))
		draw_texture_rect(tx, r, false)
		return
	if item != "":
		Art.draw_item(self, size * 0.5, item, m * 0.86)
	elif building != "":
		var n := Data.size_of(building)
		var T := m * 0.84 / n
		Art.draw_building(self, size * 0.5, building, rot, T, _t, {"col": col, "active": animate})
