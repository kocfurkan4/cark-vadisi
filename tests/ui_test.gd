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

func swipe(a: Vector2, b: Vector2, steps := 10) -> void:
	touch(a, true)
	await frames(1)
	var cur := a
	for i in steps:
		var nxt := a.lerp(b, float(i + 1) / steps)
		drag(nxt, nxt - cur)
		cur = nxt
		await frames(1)
	touch(b, false)
	await frames(1)

func _init() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	var sim: Sim = main.sim
	check(sim.s.is_empty(), "boş oyun")
	check(main.hint_panel.visible, "ilk ipucu görünüyor")
	var ore := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		if sim.resources[p] == "ore_iron":
			var d := Vector2(p - Data.HUB).length()
			if d < bd:
				bd = d
				ore = p
	print("damar ", ore)
	main.cam.position = (Vector2(ore + Data.HUB) * 0.5 + Vector2(0.5, 0.5)) * Data.TILE
	await frames(2)
	# Matkap: sürükleyip bırak (hayalet)
	main._select_tool("drill")
	var dir := Vector2i(signi(Data.HUB.x - ore.x), 0) if ore.x != Data.HUB.x else Vector2i(0, signi(Data.HUB.y - ore.y))
	main.tool_rot = Sim.DIRS.find(dir)
	var start := scr(ore + Vector2i(0, 2))
	touch(start, true); await frames(1)
	check(main.view.ghost.size() == 1, "dokununca hayalet çıktı")
	var cur := start
	for i in 6:
		var nxt := start.lerp(scr(ore), (i + 1) / 6.0)
		drag(nxt, nxt - cur); cur = nxt
		await frames(1)
	check(main.view.ghost[0][0] == ore and main.view.ghost[0][3], "hayalet damarın üstünde ve yeşil")
	touch(cur, false); await frames(1)
	check(sim.s.has(ore) and sim.s[ore]["t"] == "drill", "bırakınca matkap kuruldu")
	check(main.view.ghost.is_empty(), "hayalet temizlendi")
	# Bant: matkabın önünden merkeze L yolu
	main._select_tool("belt")
	var a: Vector2i = ore + dir
	var b: Vector2i = Data.HUB - dir * 2 if false else Data.HUB
	# merkez kenarına kadar
	var target := a
	while not sim.is_hub(target + dir):
		target += dir
	await swipe(scr(a), scr(target))
	var belts := 0
	for p in sim.s:
		if sim.s[p]["t"] == "belt":
			belts += 1
	check(belts >= 1 and sim.anchor_at(target) != null, "sürükleyerek %d bant" % belts)
	check(main.view.ghost.is_empty(), "bant hayaleti temizlendi")
	for i in 30 * 40:
		sim.step(1.0 / 30.0)
	await frames(2)
	check(sim.goal_index >= 1, "sipariş 1 tamam (teslim %d)" % sim.delivered)
	check(sim.coins > Data.START_COINS, "Çark kazanıldı (%d)" % sim.coins)
	main.open_tech(); await frames(3)
	check(main.overlay != null, "teknoloji ağacı açıldı")
	main._unlock_tech("furnace"); await frames(2)
	check(sim.unlocked.get("furnace", false), "ağaçtan fırın açıldı")
	main.close_overlay(); await frames(1)
	main.open_shop(); await frames(3)
	check(main.overlay != null, "yapı dükkânı açıldı")
	main._shop_pick("furnace"); await frames(1)
	check(main.tool == "furnace" and main.overlay == null, "dükkândan fırın seçildi")
	# Geri al
	var n0: int = sim.s.size()
	main.undo(); await frames(1)
	check(sim.s.size() < n0, "geri al bantları kaldırdı (%d -> %d)" % [n0, sim.s.size()])
	main.undo(); await frames(1)
	check(not sim.s.has(ore), "geri al matkabı kaldırdı")
	check(main.undo_btn.disabled, "geri al yığını boş")
	# 2x2 fırını hayaletle kur
	main._select_tool("furnace")
	var fa := Data.HUB + Vector2i(3, 3)
	var center: Vector2 = main.get_canvas_transform() * (Vector2(fa + Vector2i(1, 1)) * Data.TILE)
	touch(center, true); await frames(1); touch(center, false); await frames(1)
	check(sim.anchor_at(fa) != null and sim.s[sim.anchor_at(fa)]["t"] == "furnace", "dokunuşla 2x2 fırın kuruldu (%s)" % [sim.anchor_at(fa)])
	# Sil: sürükle
	# şablon: fırının çevresini seç, kaydet, başka yere kur
	sim.coins = 5000
	main._select_tool("template")
	var p0: Vector2 = main.get_canvas_transform() * (Vector2(fa) * Data.TILE + Vector2(4, 4))
	var p1: Vector2 = main.get_canvas_transform() * (Vector2(fa + Vector2i(2, 2)) * Data.TILE - Vector2(4, 4))
	await swipe(p0, p1, 4)
	check(sim.templates.size() == 1 and not main.cur_template.is_empty(), "şablon kaydedildi")
	var dst := fa + Vector2i(0, 4)
	var dc: Vector2 = main.get_canvas_transform() * (Vector2(dst + Vector2i(1, 1)) * Data.TILE)
	touch(dc, true); await frames(1); touch(dc, false); await frames(1)
	check(sim.anchor_at(dst) != null and sim.s[sim.anchor_at(dst)]["t"] == "furnace", "şablon dokunuşla kuruldu")
	main.undo(); await frames(1)
	check(sim.anchor_at(dst) == null, "şablon geri alındı")
	main._select_tool("delete")
	await swipe(center, center + Vector2(5, 5), 2)
	check(sim.anchor_at(fa) == null, "sil aracıyla fırın kaldırıldı")
	# iki parmak
	var z0: float = main.cam.zoom.x
	touch(Vector2(300, 600), true, 0); touch(Vector2(400, 600), true, 1); await frames(1)
	drag(Vector2(250, 600), Vector2(-50, 0), 0); drag(Vector2(450, 600), Vector2(50, 0), 1); await frames(1)
	touch(Vector2(250, 600), false, 0); touch(Vector2(450, 600), false, 1); await frames(1)
	check(main.cam.zoom.x > z0, "yakınlaştı %.2f -> %.2f" % [z0, main.cam.zoom.x])
	# bilgi paneli
	main._select_tool("pan")
	sim.inventory["iron"] = 50
	sim.place("drill", ore, 0)
	await frames(1)
	touch(scr(ore), true); await frames(1); touch(scr(ore), false); await frames(2)
	check(main.info_panel.visible, "binaya dokununca panel açıldı")
	main.open_stats(); await frames(3)
	check(main.overlay != null, "istatistik açıldı")
	main.open_templates(); await frames(2)
	main.open_menu(); await frames(2)
	main.close_overlay(); await frames(2)
	# kayıt + çevrimdışı
	sim.rates = {"iron": 1.0}
	main.save_game()
	var f := FileAccess.open("user://save.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	d["at"] = float(d["at"]) - 7200.0
	f = FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var main2 = load("res://main.tscn").instantiate()
	root.add_child(main2)
	await frames(3)
	check(main2.sim.s.size() == sim.s.size(), "yeniden açınca binalar geri geldi")
	check(main2.overlay != null, "çevrimdışı özet açıldı")
	check(main2.sim.inventory.get("iron", 0) >= sim.inventory.get("iron", 0) + 2000, "2 saatlik kazanç eklendi")
	check(main2.sim.coins > sim.coins + 4000, "çevrimdışı Çark eklendi")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
