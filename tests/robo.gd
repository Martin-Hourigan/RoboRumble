extends "res://tests/suite.gd"
## ROBO RUMBLE checks: godot --headless --path . --script res://tests/robo.gd [-- parts,fight]

const Data = preload("res://scripts/data.gd")
const SECTIONS := ["parts", "fight", "pixel", "side"]
var g


func _initialize() -> void:
	start(150.0)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	_go.call_deferred()


func _go() -> void:
	await process_frame
	await run_sections("robo", SECTIONS)


## Every part fits: a mech of each, built and standing.
func _parts() -> void:
	var ok := true
	for slot in Data.SLOTS:
		for id in Data.options(slot):
			var b := Data.default_build()
			b[slot] = id
			var m = load("res://scripts/mech.gd").new()
			m.setup(b, 1)
			ok = ok and m.max_hp > 0 and not m.guns.is_empty()
			m.free()
	check(ok, "every part builds into a mech with guns")
	g.cycle("legs", 1)
	check(g.build.legs == "tread", "the garage: < > cycles a part", str(g.build.legs))
	g.build.right = "laser"
	while g.build.right != "halberd":
		g.cycle("right", 1)
	check(g.build.left == "halberd", "  the halberd takes both hands")
	g.cycle("right", 1)
	check(g.build.left != "halberd", "  ...and gives the other hand back", str(g.build.left))


## A fight to the end (sped up): one of them blown apart.
func _fight() -> void:
	g.build.right = "sword"
	g.build.left = "rifle"
	g.arena_mode = "arena"
	g._fight()
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	var t := 0.0
	while g.mode == "fight" and t < 120.0:
		await physics_frame
		t += 1.0 / 60.0
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	check(g.mode == "result" and g.result in ["win", "lose"], "a fight ends with one blown apart (%.0f s)" % t, g.result)
	check(not g.debris.is_empty(), "  in pieces", str(g.debris.size()))


## The pixel view: every part paints, all four ways; a fight in it runs.
func _pixel() -> void:
	var PM = load("res://scripts/pixel_mech.gd")
	var ok := true
	for slot in Data.SLOTS:
		for id in Data.options(slot):
			var b := Data.default_build()
			b[slot] = id
			if id is String and id == "halberd":
				b.left = "halberd"
			var s: Dictionary = PM.make(b)
			for k in ["se", "sw", "ne", "nw", "se_w"]:
				ok = ok and s.has(k) and s[k].size() == 3 and s[k][0].get_width() == PM.SW
	check(ok, "every part paints in pixels, all four ways")
	g._garage()
	g.cam_mode = "pixel"
	g.arena_mode = "arena"
	g._fight()
	Engine.time_scale = 4.0
	var t := 0.0
	while t < 2.0:
		await process_frame
		t += get_root().get_process_delta_time() if false else 1.0 / 60.0
	Engine.time_scale = 1.0
	check(g.pix != null and g.pix.sprites.size() == 2, "a fight in the pixel view: both mechs drawn", str(g.pix.sprites.size()) if g.pix else "none")
	check(g.get_viewport().disable_3d, "  the 3D off under it")
	g._garage()
	await process_frame
	check(g.pix == null and not g.get_viewport().disable_3d, "  back in the garage: 3D again")


## The side-on fight: every part paints; a fight runs to the end.
func _side() -> void:
	var SA = load("res://scripts/side_art.gd")
	var ok := true
	for slot in Data.SLOTS:
		for id in Data.options(slot):
			var b := Data.default_build()
			b[slot] = id
			var p = SA.painter(b)
			for pose in ["stand", "run", "jump", "boost"]:
				ok = ok and p.body(pose, 1).get_width() == SA.S
			ok = ok and p.arm(str(b.right), 0.4, false).get_width() == SA.S and p.pauldron() != null
	check(ok, "every part paints side-on")
	g._garage()
	g.arena_mode = "side"
	g.build.right = "rifle"
	g._fight()
	check(g.side != null and g.mode == "fight", "a side-on fight starts")
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	var t := 0.0
	var shot := false
	while g.mode == "fight" and t < 100.0:
		await physics_frame
		t += 1.0 / 60.0
		shot = shot or not g.side.shots.is_empty() or not g.side.beams.is_empty()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	check(shot, "  they shoot")
	check(g.mode == "result" and g.result in ["win", "lose"], "  it ends with one blown up (%.0f s)" % t, g.result)
	g._garage()
	await process_frame
	await process_frame
	check(g.side == null and not g.get_viewport().disable_3d, "  back to the garage")
