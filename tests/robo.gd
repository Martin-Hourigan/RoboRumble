extends "res://tests/suite.gd"
## ROBO RUMBLE checks: godot --headless --path . --script res://tests/robo.gd [-- parts,fight]

const Data = preload("res://scripts/data.gd")
const SECTIONS := ["parts", "fight"]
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
