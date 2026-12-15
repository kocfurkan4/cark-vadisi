extends SceneTree
## Penceresiz arayüz/dokunma testi: godot --headless -s tests/ui_test.gd

var fails := 0
var main

func check(c: bool, msg: String) -> void:
	print(("OK   " if c else "FAIL ") + msg)
	if not c:
		fails += 1

func scr(cell: Vector2i) -> Vector2:
	return main.view.cell_to_screen(Vector2(cell) + Vector2(0.5, 0.5))

## kare koordinatındaki (kesirli) noktanın ekran yeri
func scrf(c: Vector2) -> Vector2:
	return main.view.cell_to_screen(c)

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
		if sim.resources[p] == "ore_iron" and (absi(p.x - Data.HUB.x) <= 1 or absi(p.y - Data.HUB.y) <= 1):
			var d := Vector2(p - Data.HUB).length()
			if d < bd:
				bd = d
				ore = p
	print("damar ", ore)
	main.view.focus(Vector2(ore + Data.HUB) * 0.5 + Vector2(0.5, 0.5))
	await frames(2)
	# Matkap: sürükleyip bırak (hayalet)
	main._select_tool("drill")
	var dir := Vector2i(signi(Data.HUB.x - ore.x), 0) if absi(ore.y - Data.HUB.y) <= 1 else Vector2i(0, signi(Data.HUB.y - ore.y))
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
	# sürükleyerek sıra: damarın içinde basılı tutup kaydırınca birden çok matkap
	var row_start := Vector2i(-1, -1)
	for rp in sim.resources:
		if sim.resources[rp] == sim.resources[ore] and rp != ore and sim.resources.has(rp + Vector2i(1, 0)) and sim.resources.has(rp + Vector2i(2, 0)) \
				and sim.anchor_at(rp) == null and sim.anchor_at(rp + Vector2i(1, 0)) == null and sim.anchor_at(rp + Vector2i(2, 0)) == null and sim.revealed(rp):
			row_start = rp
			break
	if row_start.x >= 0:
		main.view.focus(Vector2(row_start) + Vector2(1.5, 0.5)); await frames(1)
		var nb: int = sim.s.size()
		await swipe(scr(row_start), scr(row_start + Vector2i(2, 0)))
		check(sim.s.size() == nb + 3, "sürükleyince 3 matkap sıra kuruldu (%d)" % (sim.s.size() - nb))
		main.undo(); await frames(1)
		check(sim.s.size() == nb, "sıra tek geri almayla kalktı")
		main.view.focus(Vector2(ore + Data.HUB) * 0.5 + Vector2(0.5, 0.5)); await frames(1)
	else:
		print("UYARI: sıra testi için 3'lü damar bulunamadı")
	# Bant: matkabın önünden merkeze L yolu
	main._select_tool("belt")
	var a: Vector2i = ore + dir
	var b: Vector2i = Data.HUB - dir * 2 if false else Data.HUB
	# merkez kenarına kadar
	var target := a
	for k in 60:
		if sim.is_hub(target + dir):
			break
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
	var center: Vector2 = scrf(Vector2(fa + Vector2i(1, 1)))
	touch(center, true); await frames(1); touch(center, false); await frames(1)
	check(sim.anchor_at(fa) != null and sim.s[sim.anchor_at(fa)]["t"] == "furnace", "dokunuşla 2x2 fırın kuruldu (%s)" % [sim.anchor_at(fa)])
	# Sil: sürükle
	# şablon: fırının çevresini seç, kaydet, başka yere kur
	sim.coins = 5000
	main._select_tool("template")
	var p0: Vector2 = scrf(Vector2(fa) + Vector2(0.1, 0.1))
	var p1: Vector2 = scrf(Vector2(fa + Vector2i(2, 2)) - Vector2(0.1, 0.1))
	await swipe(p0, p1, 4)
	check(sim.templates.size() == 1 and not main.cur_template.is_empty(), "şablon kaydedildi")
	var dst := fa + Vector2i(0, 4)
	var dc: Vector2 = scrf(Vector2(dst + Vector2i(1, 1)))
	touch(dc, true); await frames(1); touch(dc, false); await frames(1)
	check(sim.anchor_at(dst) != null and sim.s[sim.anchor_at(dst)]["t"] == "furnace", "şablon dokunuşla kuruldu")
	main.undo(); await frames(1)
	check(sim.anchor_at(dst) == null, "şablon geri alındı")
	main._select_tool("delete")
	await swipe(center, center + Vector2(5, 5), 2)
	check(sim.anchor_at(fa) == null, "sil aracıyla fırın kaldırıldı")
	# iki parmak
	var z0: float = main.view.zoom
	touch(Vector2(300, 600), true, 0); touch(Vector2(400, 600), true, 1); await frames(1)
	drag(Vector2(250, 600), Vector2(-50, 0), 0); drag(Vector2(450, 600), Vector2(50, 0), 1); await frames(1)
	touch(Vector2(250, 600), false, 0); touch(Vector2(450, 600), false, 1); await frames(1)
	check(main.view.zoom > z0, "yakınlaştı %.2f -> %.2f" % [z0, main.view.zoom])
	# 3B kamera: her yönde kare seçimi tutarlı, döndürünce ekran ortası aynı yerde kalır
	for k in 4:
		var mid: Vector2 = main.get_viewport().get_visible_rect().size * 0.5
		var w0: Vector2 = main.view.pick_world(mid)
		main.view.rotate_cam()
		await frames(1)
		var w1: Vector2 = main.view.pick_world(mid)
		check(w0.distance_to(w1) < 0.05, "döndürme %d: orta nokta sabit (%.2f)" % [k + 1, w0.distance_to(w1)])
		var probe := Data.HUB + Vector2i(5, -3)
		check(main.screen_to_cell(scr(probe)) == probe, "döndürme %d: dokunulan kare doğru" % [k + 1])
	# kaydırma: parmağın altındaki nokta parmakla gider
	var g0: Vector2 = main.view.pick_world(Vector2(360, 700))
	main._pan_screen(Vector2(360, 700), Vector2(420, 760))
	var g1: Vector2 = main.view.pick_world(Vector2(420, 760))
	check(g0.distance_to(g1) < 0.05, "kaydırma parmağı izliyor (%.3f)" % g0.distance_to(g1))
	# bilgi paneli
	main._select_tool("pan")
	sim.inventory["iron"] = 50
	sim.place("drill", ore, 0)
	await frames(1)
	touch(scr(ore), true); await frames(1); touch(scr(ore), false); await frames(2)
	check(main.info_panel.visible, "binaya dokununca panel açıldı")
	check(not main.fab_row.visible, "panel açıkken + düğmesi gizli")
	var tb = main.info_panel.find_child("TierUp", true, false)
	check(tb != null, "kademe yükseltme düğmesi var")
	sim.coins += 5000
	var k0: int = sim.tier_of(ore)
	if tb:
		tb.pressed.emit()
	await frames(2)
	check(sim.tier_of(ore) == k0 + 1, "panelden kademe yükseldi")
	main.close_info(); await frames(1)
	check(main.fab_row.visible and not main.build_bar.visible, "gezinmede yalnız + düğmesi")
	main.open_drawer(); await frames(2)
	check(main.drawer.visible and not main.fab_row.visible, "+ çekmeceyi açtı")
	main._drawer_pick("belt"); await frames(1)
	check(main.tool == "belt" and main.build_bar.visible and not main.drawer.visible, "kartla bant moduna geçti")
	main._build_done(); await frames(1)
	check(main.tool == "pan" and main.fab_row.visible, "Bitti gezinmeye döndü")
	main.open_upgrades(); await frames(2)
	check(main.overlay != null, "Geliştir menüsü açıldı")
	var kk: int = sim.tier_of(ore)
	main._upgrade_afford(); await frames(1)
	check(sim.tier_of(ore) > kk or sim.tier_lock(kk + 1) != "", "Çark yettiği kadar yükseltti")
	main.close_overlay(); await frames(1)
	touch(scr(ore), true); await frames(1); touch(scr(ore), false); await frames(2)
	# kopyala düğmesi
	main.close_info(); await frames(1)
	main.copy_building(ore); await frames(1)
	check(main.tool == "drill" and main.build_bar.visible, "kopyala: matkap kurma modu")
	check(main.recent_row.get_child_count() >= 2, "son yapılar şeridi dolu")
	main._select_tool("pan"); await frames(1)
	# uzun basınca kopya modu
	touch(scr(ore), true)
	for i in 40:
		await frames(1)
		if main.tool == "drill":
			break
	await create_timer(0.5).timeout
	await frames(2)
	check(main.tool == "drill", "uzun basınca kopya modu")
	touch(scr(ore), false); await frames(2)
	main._select_tool("pan"); await frames(1)
	touch(scr(ore), true); await frames(1); touch(scr(ore), false); await frames(2)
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
	main2.queue_free()
	await frames(1)
	# geri al: kademeli bina silinip Çark harcandıysa eksiye düşmesin
	main.close_overlay(); main.close_info(); await frames(1)
	if not sim.s.has(ore):
		sim.place("drill", ore, 0, false)
	sim.coins += 10000
	while sim.tier_of(ore) < 3 and sim.tier_up(ore):
		pass
	main._info_delete(ore); await frames(1)
	sim.coins = 12
	main.undo(); await frames(1)
	check(sim.coins >= 0, "geri al Çark'ı eksiye düşürmedi (%d)" % sim.coins)
	check(sim.s.has(ore) and sim.tier_of(ore) == 1, "Çark yetmeyince kademe 1 olarak geri geldi")
	# --- Görevler ekranı ---
	var pg: Progress = sim.prog
	pg.level = 6
	pg.roll()
	check(main.quest_dot.visible or not pg.pending(), "kırmızı nokta ödül durumuna uyar")
	main.refresh_top(); await frames(1)
	check(main.quest_dot.visible == pg.pending(), "kırmızı nokta: %s" % pg.pending())
	main.open_quests("takvim"); await frames(2)
	var cl = main.overlay.find_child("Claim", true, false)
	check(cl != null, "takvimde Al düğmesi")
	var cc := sim.coins
	if cl:
		cl.pressed.emit(); await frames(2)
	check(sim.coins > cc and not pg.cal_ready(), "takvim ödülü alındı")
	pg.daily[0]["got"] = pg.daily[0]["need"]
	main.open_quests("gun"); await frames(2)
	var qc = main.overlay.find_child("Claim", true, false)
	check(qc != null, "biten görevde Al düğmesi")
	if qc:
		qc.pressed.emit(); await frames(2)
	check(pg.daily[0]["claimed"], "görev ödülü alındı")
	var rr = main.overlay.find_child("Reroll", true, false)
	check(rr != null, "Değiştir düğmesi")
	if rr:
		rr.pressed.emit(); await frames(2)
	check(not pg.can_reroll(), "görev değiştirildi")
	for t in ["hafta", "sezon", "basarim"]:
		main.open_quests(t); await frames(2)
		check(main.overlay != null, "%s sekmesi açıldı" % t)
	pg.boosts["prod"] = 1
	main.open_quests(); await frames(1)
	main._use_boost("prod"); await frames(2)
	check(pg.pm == 2.0 and main.boost_label.visible, "hızlandırıcı açık, üstte süre görünür")
	var lv0 := pg.level
	pg.add_xp(Progress.need_xp(pg.level) + 1)
	await frames(1)
	check(pg.level == lv0 + 1 and main.toast.visible and main.toast.text.begins_with("SEVİYE"), "seviye atlayınca bildirim")
	main.close_overlay()
	# --- süs dükkânı ---
	pg.level = 30
	sim.coins = 50000
	main.open_decor(); await frames(2)
	var db = main.overlay.find_child("Deco_lamp", true, false)
	check(db != null, "süs kartı var")
	if db:
		db.pressed.emit(); await frames(2)
	check(main.tool == "lamp" and main.overlay == null, "süs seçilince kurma moduna geçti")
	main._select_tool("pan")
	main.open_decor(); await frames(2)
	var sb = main.overlay.find_child("SkinBuy_rust", true, false)
	if sb:
		sb.pressed.emit(); await frames(2)
	check(sim.skins.has("rust") and sim.skin_b == "rust", "kaplama alınıp binalara giydirildi")
	await frames(2)
	var any_node = main.view._bnodes.values()[0] if not main.view._bnodes.is_empty() else null
	check(any_node == null or any_node.material_override != null, "binalar kaplamayla boyandı")
	main.close_overlay()
	# arazi aracı
	pg.level = 5
	main._drawer_tool("land"); await frames(1)
	check(main.tool != "land", "seviye 12'den önce arazi aracı açılmaz")
	pg.level = 12
	main._drawer_tool("land"); await frames(1)
	check(main.tool == "land", "arazi aracı açıldı")
	var tp := Vector2i(-1, -1)
	for p in sim.decor:
		if sim.decor[p] == 1 and sim.land_err(p) == "":
			tp = p
			break
	if tp.x >= 0:
		main.view.focus(Vector2(tp) + Vector2(0.5, 0.5))
		await frames(1)
	if tp.x >= 0:
		var spp: Vector2 = main.view.cell_to_screen(Vector2(tp) + Vector2(0.5, 0.5))
		touch(spp, true); await frames(1)
		touch(spp, false); await frames(2)
		check(not sim.decor.has(tp), "dokunulan ağaç kesildi")
	else:
		print("not: ekranda kesilecek ağaç yok")
	main._build_done()
	print("SONUÇ: ", "BAŞARILI" if fails == 0 else "%d HATA" % fails)
	quit(fails)
