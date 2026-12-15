extends SceneTree
## Aktarma Kulesi görüntüsü için kayıt: kuleden 19 kare ötede bir Aktarma Kulesi ve bantlı matkaplar.
func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var sim := Sim.new()
	sim.coins = 99999
	sim.prog.level = 12
	sim.inventory["gear"] = 200
	var far := Data.HUB + Vector2i(19, -2)
	while sim.place("relay", far, 0) != "":
		far += Vector2i(0, 1)
	print("aktarma ", far)
	# yakındaki bir damardan matkap + bant
	var best := Vector2i(-1, -1)
	var bd := 1e9
	for p in sim.resources:
		var d := Vector2(p - far).length()
		if d < bd and sim.revealed(p) and sim.resources[p] != "oil":
			bd = d
			best = p
	print("damar ", best, " ", bd)
	var d := {}
	d = sim.to_dict()
	d["cam"] = [far.x + 1.0, far.y + 2.0, 0.6, 0]
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	print("tamam")
	quit()
