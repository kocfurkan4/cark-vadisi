extends SceneTree
## Arayüzü rastgele kullanan test: dokunma, sürükleme, uzun basma, menüler, kademe, geri alma.
## Hata yakalama: çıktıda "SCRIPT ERROR" aranır; ayrıca simülasyon tutarlılığı denetlenir.
## godot --headless -s tests/ui_fuzz.gd

var fails := 0
var main
var rng := RandomNumberGenerator.new()

func check(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		print("FAIL " + msg)

func frames(n: int) -> void:
	for i in n:
		await process_frame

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

func rand_pos() -> Vector2:
	var vs: Vector2 = root.get_visible_rect().size
	if rng.randf() < 0.75:
		# kulenin çevresindeki bir kare (çoğu ekranda)
		var c := Vector2(Data.HUB) + Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9))
		var sp: Vector2 = main.view.cell_to_screen(c)
		if sp.x > 10 and sp.y > 10 and sp.x < vs.x - 10 and sp.y < vs.y - 10:
			return sp
	return Vector2(rng.randf_range(10, vs.x - 10), rng.randf_range(10, vs.y - 10))

func _init() -> void:
	rng.seed = 777
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	var sim: Sim = main.sim
	for t in Data.BUILDINGS:
		sim.unlocked[t] = true
	for r in Data.RECIPES:
		sim.unlocked["r:" + r] = true
	sim.coins = 50000
	sim.goal_index = 10
	for k in Data.ITEMS:
		sim.inventory[k] = 300
	var types: Array = Data.SHOP_ORDER
	var max_b := 0
	var placed_ever := 0
	main.hint_panel.visible = false
	for step in 900:
		if step % 60 == 0:
			main.view.zoom = 1.0
			main.view.focus(Vector2(Data.HUB) + Vector2(0.5, 0.5))
		var op := rng.randi_range(0, 19)
		match op:
			0, 1, 2:
				# dokun
				var p := rand_pos()
				touch(p, true); await frames(1); touch(p, false); await frames(1)
			3, 4:
				# sürükle
				var a := rand_pos()
				var b := a + Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300))
				touch(a, true); await frames(1)
				var cur := a
				for i in 6:
					var nx := a.lerp(b, (i + 1) / 6.0)
					drag(nx, nx - cur)
					cur = nx
					await frames(1)
				touch(b, false); await frames(1)
			5:
				# uzun bas
				var lp := rand_pos()
				touch(lp, true)
				await create_timer(0.55).timeout
				await frames(1)
				touch(lp, false); await frames(1)
			6:
				main.open_drawer(); await frames(1)
			7:
				main._drawer_pick(types[rng.randi_range(0, types.size() - 1)]); await frames(1)
			8:
				main._build_done(); await frames(1)
			9:
				main.undo(); await frames(1)
			10:
				main._rotate_camera(); await frames(1)
			11:
				main._rotate_tool(); await frames(1)
			12:
				var keys: Array = sim.s.keys()
				if not keys.is_empty():
					var a2: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
					main.open_info(a2, rng.randf() < 0.3); await frames(1)
					var tb = main.info_panel.find_child("TierUp", true, false)
					if tb and rng.randf() < 0.6:
						tb.pressed.emit(); await frames(1)
			13:
				main.open_upgrades(); await frames(1)
				if rng.randf() < 0.5:
					main._upgrade_afford()
				else:
					main._upgrade_selected()
				await frames(1)
				main.close_overlay(); await frames(1)
			14:
				[main.open_tech, main.open_stats, main.open_menu, main.open_templates, main.open_shop, main.open_quests, main.open_decor][rng.randi_range(0, 6)].call()
				await frames(2)
				main.close_overlay(); await frames(1)
			15:
				var keys2: Array = sim.s.keys()
				if not keys2.is_empty():
					main.copy_building(keys2[rng.randi_range(0, keys2.size() - 1)]); await frames(1)
			16:
				main._drawer_tool(["delete", "template"][rng.randi_range(0, 1)]); await frames(1)
				main.close_overlay(); await frames(1)
			17:
				main._set_zoom(rng.randf_range(0.4, 2.4), rand_pos()); await frames(1)
			18:
				main.close_info(); main.close_drawer(); await frames(1)
			_:
				for i in 20:
					sim.step(1.0 / 30.0)
				await frames(1)
		max_b = maxi(max_b, sim.s.size())
		if sim.coins < 1000:
			sim.coins += 20000
		# tutarlılık
		if step % 30 == 0:
			check(sim.coins >= 0, "Çark eksi (%d)" % sim.coins)
			for p in sim.occ:
				check(sim.s.has(sim.occ[p]), "boşta doluluk %s" % p)
			# görünür modlar çakışmasın
			check(not (main.fab_row.visible and main.build_bar.visible), "+ ve kurma çubuğu aynı anda görünür")
			check(not (main.drawer.visible and main.info_panel.visible), "çekmece ve panel aynı anda açık")
			if main.tool == "pan":
				check(not main.build_bar.visible, "gezinmede kurma çubuğu görünüyor")
	main.save_game()
	print("adım bitti, bina %d (en çok %d), undo %d" % [sim.s.size(), max_b, main.undo_stack.size()])
	check(max_b >= 10, "test gerçekten bina kurdu (%d)" % max_b)
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
