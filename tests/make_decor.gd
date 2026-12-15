extends SceneTree
## Süs görüntüsü: demo kaydına kule çevresinde süsler ve kaplama ekler.
## godot --headless -s tests/make_decor.gd -- <girdi.json> <çıktı.json> <kaplama>
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sim := Sim.new()
	sim.from_dict(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	sim.prog.level = 40
	sim.coins = 200000
	var n := 0
	var spots := [[Vector2i(-3, 2), "fountain"], [Vector2i(-4, -1), "statue"], [Vector2i(2, -3), "flag"], [Vector2i(3, -3), "flag"],
		[Vector2i(-1, 3), "lamp"], [Vector2i(2, 3), "lamp"], [Vector2i(0, 4), "bench"], [Vector2i(1, 4), "garden"], [Vector2i(-1, -3), "garden"], [Vector2i(-2, -3), "bench"]]
	for sp in spots:
		var a: Vector2i = Data.HUB + sp[0]
		var e := sim.place(sp[1], a, 2)
		if e == "":
			n += 1
		else:
			print(sp[1], " ", a, " ", e)
	if args.size() > 2 and args[2] != "none":
		sim.buy_skin(args[2])
		sim.set_skin("b", args[2])
		sim.buy_skin("copper")
		sim.set_skin("belt", "copper")
	var d := sim.to_dict()
	d["cam"] = [Data.HUB.x + 0.5, Data.HUB.y + 1.0, 1.25, 0]
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	print("süs ", n)
	quit()
