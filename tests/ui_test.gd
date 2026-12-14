extends SceneTree
## Penceresiz arayüz/dokunma testi: godot --headless -s tests/ui_test.gd

var fails := 0
var main

func check(c: bool, msg: String) -> void:
	print(("OK   " if c else "FAIL ") + msg)
	if not c:
		fails += 1

func scr(cell: Vector2i) -> Vector2:
	return main.get_canvas_transform() * ((Vector2(cell) + Vector2(0.5, 0.5)) * Data.TILE)

func touch(pos: Vector2, pressed: bool, idx := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	root.push_input(e, true)

func drag(pos: Vector2, rel: Vector2, idx := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	root.push_input(e, true)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _init() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	var sim: Sim = main.sim
	check(sim.s.is_empty(), "boş oyunla başladı")
	# en yakın demir damarı, merkezin solunda/sağında
	var ore := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		if sim.resources[p] == "ore_iron" and p.y == Data.HUB.y + 1:
			var d := absf(p.x - Data.HUB.x)
			if d < bd:
				bd = d
				ore = p
	print("damar ", ore)
	main._select_tool("drill")
	main.tool_rot = 2 if ore.x > Data.HUB.x else 0
	main.cam.position = (Vector2(ore + Data.HUB) * 0.5) * Data.TILE
	await frames(2)
	var sp := scr(ore)
	touch(sp, true); await frames(1); touch(sp, false); await frames(1)
	check(sim.s.has(ore) and sim.s[ore]["t"] == "drill", "dokunarak matkap kuruldu")
	# bant sürükle: matkabın önünden merkeze
	main._select_tool("belt")
	var step := -1 if ore.x > Data.HUB.x else 1
	var a: Vector2i = ore + Vector2i(step, 0)
	var b := Vector2i(Data.HUB.x + 2 * (1 if ore.x > Data.HUB.x else -1), ore.y)
	touch(scr(a), true); await frames(1)
	var cur := scr(a)
	var target := scr(b)
	for i in 12:
		var nxt := cur.lerp(target, 1.0 / (12 - i))
		drag(nxt, nxt - cur); cur = nxt
		await frames(1)
	touch(cur, false); await frames(1)
	var belts := 0
	for p in sim.s:
		if sim.s[p]["t"] == "belt":
			belts += 1
			check(sim.s[p]["r"] == main.tool_rot, "bant yönü doğru %s" % p)
	check(belts >= 1, "sürükleyerek %d bant çekildi" % belts)
	# ürün akışı
	for i in 30 * 35:
		sim.step(1.0 / 30.0)
	await frames(2)
	check(sim.goal_index >= 1, "sipariş 1 dokunmatikle tamamlandı (teslim %d)" % sim.delivered)
	check(main.tool_buttons["furnace"].visible, "fırın düğmesi açıldı")
	# iki parmak yakınlaştırma
	var z0: float = main.cam.zoom.x
	touch(Vector2(300, 600), true, 0); touch(Vector2(400, 600), true, 1); await frames(1)
	drag(Vector2(250, 600), Vector2(-50, 0), 0); drag(Vector2(450, 600), Vector2(50, 0), 1); await frames(1)
	touch(Vector2(250, 600), false, 0); touch(Vector2(450, 600), false, 1); await frames(1)
	check(main.cam.zoom.x > z0, "iki parmakla yakınlaştı %.2f -> %.2f" % [z0, main.cam.zoom.x])
	check(sim.s.size() == belts + 1, "yakınlaştırma bina eklemedi")
	# paneller
	main._select_tool("pan")
	main.cam.position = (Vector2(ore) + Vector2(0.5, 0.5)) * Data.TILE
	await frames(2)
	touch(scr(ore), true); await frames(1); touch(scr(ore), false); await frames(2)
	check(main.info_panel.visible, "matkaba dokununca bilgi paneli açıldı")
	main.open_research(); await frames(3)
	check(main.overlay != null, "araştırma ekranı açıldı")
	main.open_menu(); await frames(3)
	main.close_overlay(); await frames(2)
	# kayıt
	main.save_game()
	check(FileAccess.file_exists("user://save.json"), "kayıt dosyası yazıldı")
	var main2 = load("res://main.tscn").instantiate()
	root.add_child(main2)
	await frames(2)
	check(main2.sim.s.size() == sim.s.size() and main2.sim.goal_index == sim.goal_index, "yeniden açınca ilerleme geri geldi")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
