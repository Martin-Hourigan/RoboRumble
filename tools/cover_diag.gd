extends SceneTree
## How much the mechs hide, and fights still end: godot --headless --path . --script res://tools/cover_diag.gd
func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func(): quit(1))
	_go.call_deferred()

func _go() -> void:
	var g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	for chip in ["marksman", "brawler", "skirmish"]:
		g.build.chip = chip
		g._fight()
		g.foe.build_data.chip = "bulwark"
		Engine.time_scale = 8.0
		Engine.physics_ticks_per_second = 480
		Engine.max_physics_steps_per_frame = 64
		var t := 0.0
		var hid := [0, 0]
		var n := 0
		while g.mode == "fight" and t < 90.0:
			await physics_frame
			t += 1.0 / 60.0
			n += 1
			hid[0] += 1 if g.me.hiding else 0
			hid[1] += 1 if g.foe.hiding else 0
		print("%s vs bulwark: ended %s in %.0f s; hiding %d%% / %d%%" % [chip, g.mode, t, 100 * hid[0] / max(1, n), 100 * hid[1] / max(1, n)])
		g._garage()
	quit(0)
