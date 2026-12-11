extends SceneTree
## A sheet of the side-on mechs: godot --headless --path . --script res://tools/side_sheet.gd
const Data = preload("res://scripts/data.gd")
func _initialize() -> void:
	var SA = load("res://scripts/side_art.gd")
	var builds := []
	var a := Data.default_build()
	builds.append(a)
	var b2 := a.duplicate(); b2.legs = "tread"; b2.core = "heavy"; b2.plating = "block"; b2.head = "dome"; b2.eyes = "mono"; b2.arms = "block"; b2.right = "mg"; b2.shoulder = "cannon"; b2.scheme = 1
	builds.append(b2)
	var b3 := a.duplicate(); b3.legs = "hover"; b3.core = "light"; b3.plating = "bare"; b3.head = "crest"; b3.eyes = "twin"; b3.arms = "layered"; b3.right = "sword"; b3.scheme = 3
	builds.append(b3)
	var b4 := a.duplicate(); b4.head = "wedge"; b4.eyes = "cluster"; b4.right = "halberd"; b4.left = "halberd"; b4.scheme = 2
	builds.append(b4)
	var b5 := a.duplicate(); b5.right = "lance"; b5.left = "laser"; b5.eyes = "odd"; b5.scheme = 5; b5.arms = "swept"
	builds.append(b5)
	var S: int = SA.S
	var sheet := Image.create(S * 8, S * builds.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.35, 0.38, 0.48))
	for r in builds.size():
		var p = SA.painter(builds[r])
		var poses := [["stand", 0], ["run", 0], ["run", 1], ["run", 2], ["run", 3], ["jump", 0], ["boost", 0], ["fall", 0]]
		for c in poses.size():
			var body: Image = p.body(poses[c][0], poses[c][1])
			var sh: Vector2i = p.shoulder
			var ang: float = [0.0, 0.3, -0.4, 0.8, -1.0, 0.2, 0.0, 1.2][c]
			var far: Image = p.arm(builds[r].left if builds[r].left != "halberd" else "grip", ang, true)
			var near: Image = p.arm(builds[r].right, ang, false)
			var pd: Image = p.pauldron()
			var cell := Image.create(S, S, false, Image.FORMAT_RGBA8)
			cell.blend_rect(far, Rect2i(0, 0, S, S), sh - SA.PIVOT + Vector2i(-4, 0))
			cell.blend_rect(body, Rect2i(0, 0, S, S), Vector2i.ZERO)
			cell.blend_rect(near, Rect2i(0, 0, S, S), sh - SA.PIVOT)
			cell.blend_rect(pd, Rect2i(0, 0, S, S), sh - SA.PIVOT)
			sheet.blend_rect(cell, Rect2i(0, 0, S, S), Vector2i(c * S, r * S))
	sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
	sheet.save_png("res://shots/side_sheet.png")
	print("ok")
	quit()
