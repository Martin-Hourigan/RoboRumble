extends RefCounted
## A mech in pixel art, painted from its parts: a front view (facing down
## and right, towards you) and a back view (facing up and right, away), each
## standing and in two strides; flipped, they face the other two ways.

const Data = preload("res://scripts/data.gd")
const SW := 48
const SH := 52
const FOOT := Vector2i(24, 49)  # where it stands, in the picture
const INK := Color(0.07, 0.07, 0.12)
const STEEL := Color(0.62, 0.66, 0.72)
const DARK := Color(0.22, 0.23, 0.28)

var img: Image
var b: Dictionary
var main: Color
var second: Color
var glow: Color
var back := false
var frame := 0


## All of them: {"se", "sw", "ne", "nw"} -> [3 frames], and the same with
## "_w" on the end in plain white (a hit flashing).
static func make(build: Dictionary) -> Dictionary:
	var out := {}
	for view in ["front", "back"]:
		var normal := []
		var flipped := []
		var white := []
		var white_flipped := []
		for f in 3:
			var p = load("res://scripts/pixel_mech.gd").new()
			p.b = build
			var sch: Array = Data.SCHEMES[int(build.get("scheme", 0))]
			p.main = Color(sch[0])
			p.second = Color(sch[1])
			p.glow = Color(sch[2])
			p.back = view == "back"
			p.frame = f
			var im: Image = p.paint()
			var fl := im.duplicate()
			fl.flip_x()
			normal.append(ImageTexture.create_from_image(im))
			flipped.append(ImageTexture.create_from_image(fl))
			white.append(ImageTexture.create_from_image(_white(im)))
			white_flipped.append(ImageTexture.create_from_image(_white(fl)))
		var a := "se" if view == "front" else "ne"
		var c := "sw" if view == "front" else "nw"
		out[a] = normal
		out[c] = flipped
		out[a + "_w"] = white
		out[c + "_w"] = white_flipped
	return out


static func _white(im: Image) -> Image:
	var w := im.duplicate()
	for y in w.get_height():
		for x in w.get_width():
			if w.get_pixel(x, y).a > 0.0:
				w.set_pixel(x, y, Color(1, 1, 1, 1))
	return w


# ── Painting ─────────────────────────────────────────────────────────────────

func px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < SW and y < SH:
		img.set_pixel(x, y, c)


## A block, lit from the top left: its top row lighter, right side darker.
func rect(x: int, y: int, w: int, h: int, c: Color, shade := true) -> void:
	for j in h:
		for i in w:
			var col := c
			if shade:
				if j == 0 and h > 1:
					col = c.lightened(0.22)
				elif i == w - 1 and w > 2:
					col = c.darkened(0.28)
				elif i == 0 and w > 2:
					col = c.lightened(0.08)
				elif j == h - 1 and h > 2:
					col = c.darkened(0.15)
			px(x + i, y + j, col)


## Rows from w0 wide at the top to w1 at the bottom, centred on cx.
func trap(cx: int, y: int, w0: int, w1: int, h: int, c: Color) -> void:
	for j in h:
		var w := roundi(lerpf(w0, w1, float(j) / maxf(1.0, h - 1)))
		var x0 := cx - w / 2
		for i in w:
			var col := c
			if j == 0:
				col = c.lightened(0.22)
			elif i >= w - 2:
				col = c.darkened(0.28)
			elif i == 0:
				col = c.lightened(0.08)
			px(x0 + i, y + j, col)


func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		px(x0, y0, c)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


## A dark line round the whole of it.
func outline() -> void:
	var src := img.duplicate()
	for y in SH:
		for x in SW:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < SW and q.y < SH and src.get_pixel(q.x, q.y).a > 0.0:
					img.set_pixel(x, y, INK)
					break


func paint() -> Image:
	img = Image.create(SW, SH, false, Image.FORMAT_RGBA8)
	var cx := FOOT.x
	var hip := 37 if b.legs == "skate" else 40
	var core: Array = {"light": [10, 7], "medium": [12, 8], "heavy": [15, 9]}[b.core]
	var w: int = core[0]
	var h: int = core[1]
	var x0 := cx - w / 2
	var y0 := hip - h
	if back:
		_weapons(cx, x0, y0, w)  # (behind it, seen from the back)
	_legs(cx, hip)
	rect(cx - 3, hip, 6, 2, DARK)  # the hips
	_core(cx, x0, y0, w, h)
	_head(cx, y0)
	_arms(x0, y0, w)
	_shoulder(x0, y0, w)
	if not back:
		_weapons(cx, x0, y0, w)
	outline()
	return img


func _legs(cx: int, hip: int) -> void:
	var ground := FOOT.y
	match b.legs:
		"skate":
			for k in 2:
				var x := cx - 5 + k * 6
				var up := (frame == 1 and k == 0) or (frame == 2 and k == 1)
				var lift := 3 if up else 0
				rect(x, hip + 2, 4, 5, main)  # thigh
				rect(x, hip + 7 - lift, 4, 2, second)  # knee
				rect(x + (1 if k == 1 else 0), hip + 9 - lift, 3, ground - hip - 10, main.darkened(0.1))  # shin
				rect(x - 1, ground - 1 - lift, 6, 2, DARK)  # the skate
				px(x - 1 if not back else x + 4, ground - 1 - lift, glow)  # its thruster
		"tread":
			for k in 2:
				var x := cx - 9 + k * 11
				rect(x, hip + 1, 7, ground - hip, DARK)
				for y in range(hip + 2 + (frame % 2), ground, 2):  # the tracks going round
					line(x + 1, y, x + 5, y, DARK.darkened(0.35))
				rect(x, hip + 1, 7, 3, main)  # the plate over it
				px(x + 3, hip + 2, second)
		"hover":
			var bob := 1 if frame == 1 else 0
			trap(cx, hip + 2 - bob, 10, 17, 6, main)
			rect(cx - 7, hip + 4 - bob, 14, 1, second, false)
			var gw := 13 if frame != 2 else 11
			rect(cx - gw / 2, hip + 8 - bob, gw, 1, glow, false)
			rect(cx - gw / 2 + 2, hip + 9 - bob, gw - 4, 1, glow.lightened(0.4), false)


func _core(cx: int, x0: int, y0: int, w: int, h: int) -> void:
	match b.get("plating", "block"):
		"bare":
			rect(x0 + 1, y0, w - 2, h, main.darkened(0.35))
			for j in range(1, h - 1, 2):  # the frame's ribs
				line(x0 + 2, y0 + j, x0 + w - 3, y0 + j, main.darkened(0.1))
			if not back:
				rect(cx - 1, y0 + h / 2 - 1, 2, 2, glow, false)
		"faceted":
			trap(cx, y0, w, w - 4, h, main)
			if not back:  # the chest's point
				line(x0 + 2, y0 + 1, cx - 1, y0 + 4, second)
				line(x0 + w - 3, y0 + 1, cx, y0 + 4, second)
				px(cx, y0 + 5, glow)
		_:
			rect(x0, y0, w, h, main)
			rect(x0 + 1, y0 + h - 3, w - 2, 2, second)
			if not back:
				rect(cx - 1, y0 + 2, 3, 1, glow, false)
	if back:  # the thruster pack
		rect(cx - 4, y0 + 1, 8, h - 2, second)
		rect(cx - 3, y0 + h - 1, 2, 1, glow, false)
		rect(cx + 1, y0 + h - 1, 2, 1, glow, false)
	rect(cx - 2, y0 - 1, 4, 1, DARK, false)  # the collar


func _head(cx: int, y0: int) -> void:
	var lean := 0 if back else 1  # (turned a little, towards you)
	var hw := 7 if b.head in ["dome", "wedge"] else 6
	var hx := cx - hw / 2 + lean
	var hy := y0 - 6
	match b.head:
		"dome":
			rect(hx, hy, hw, 5, main)
			px(hx, hy, Color(0, 0, 0, 0))
			px(hx + hw - 1, hy, Color(0, 0, 0, 0))
			rect(hx + 1, hy - 1, hw - 2, 1, main.lightened(0.2), false)
		"wedge":
			trap(hx + hw / 2, hy, hw, 3, 6, main)
		_:
			rect(hx, hy, hw, 5, main)
	if b.head == "crest":  # a fin up the middle
		line(hx + hw / 2, hy - 1, hx + hw / 2 + 1, hy - 4, second)
		px(hx + hw / 2, hy - 2, second)
	if back:
		rect(hx + 1, hy + 1, hw - 2, 1, second, false)
		return
	var ey := hy + 2
	var e := glow.lightened(0.3)
	match b.get("eyes", "bar"):
		"bar":
			rect(hx + 1, ey - 1, hw - 2, 1, DARK, false)
			line(hx + 1, ey, hx + hw - 2, ey, e)
		"mono":
			rect(hx + hw / 2, ey, 2, 1, e, false)
			px(hx + hw / 2 - 1, ey, glow.darkened(0.3))
		"twin":
			px(hx + 1, ey, e)
			px(hx + hw - 2, ey, e)
			px(hx + 1, ey - 1, DARK)  # the brows, angled in
			px(hx + 2, ey - 1, DARK)
			px(hx + hw - 2, ey - 1, DARK)
			px(hx + hw - 3, ey - 1, DARK)
		"cluster":
			rect(hx + 1, ey - 1, 2, 2, e, false)
			px(hx + 4, ey - 1, e)
			px(hx + 4, ey + 1, e)
			px(hx + 5, ey, e)
		"odd":
			rect(hx + 1, ey - 1, 2, 2, e, false)
			px(hx + 4, ey, e)


func _arms(x0: int, y0: int, w: int) -> void:
	for k in 2:
		var ax := x0 - 3 if k == 0 else x0 + w
		rect(ax + 1, y0 + 3, 2, 4, DARK)  # upper arm
		rect(ax, y0 + 7, 3, 5, main)  # forearm
		rect(ax + (1 if k == 0 else 0), y0 + 12, 2, 2, DARK)  # hand
		var px0 := x0 - 4 if k == 0 else x0 + w - 1
		match b.get("arms", "block"):
			"swept":  # pads sweeping up and out
				rect(px0, y0, 5, 3, main)
				rect(px0 + (0 if k == 0 else 3), y0 - 2, 2, 2, main)
				px(px0 + (0 if k == 0 else 4), y0 - 3, main.lightened(0.2))
			"layered":
				rect(px0, y0 - 1, 5, 2, main)
				rect(px0 + (-1 if k == 0 else 1), y0 + 1, 5, 2, second)
			_:
				rect(px0, y0 - 1, 5, 4, main)
				rect(px0, y0 + 2, 5, 1, second, false)


func _shoulder(x0: int, y0: int, w: int) -> void:
	match b.shoulder:
		"missiles":  # a pod on its left shoulder
			var x := x0 + w - 1 if not back else x0 - 6
			rect(x, y0 - 7, 7, 6, second)
			if not back:
				for j in 2:
					for i in 2:
						px(x + 1 + i * 3, y0 - 6 + j * 2, INK)
						px(x + 2 + i * 3, y0 - 6 + j * 2, glow.darkened(0.4))
		"cannon":  # on its right, the barrel out over the shoulder
			var x := x0 - 5 if not back else x0 + w - 1
			rect(x, y0 - 5, 6, 4, second)
			var d := Vector2i(2, 1) if not back else Vector2i(2, -1)
			for t in 2:
				line(x + 3, y0 - 4 + t, x + 3 + d.x * 4, y0 - 4 + t + d.y * 4, DARK.lightened(0.1 * t))


## In its hands. Seen from the front, they point at you (down and right);
## from the back, away (up and right). Its right hand's on the left from the
## front, the right from the back.
func _weapons(cx: int, x0: int, y0: int, w: int) -> void:
	var d := Vector2i(2, 1) if not back else Vector2i(2, -1)
	if b.right == "halberd":  # across the body, in both hands
		var a := Vector2i(x0 - 5, y0 + 17)
		var z := Vector2i(x0 + w + 4, y0 - 6)
		if back:
			a = Vector2i(x0 + w + 4, y0 + 17)
			z = Vector2i(x0 - 5, y0 - 6)
		line(a.x, a.y, z.x, z.y, second.darkened(0.3))
		line(a.x + 1, a.y, z.x + 1, z.y, second.darkened(0.1))
		var s := 1 if not back else -1
		rect(z.x - (0 if not back else 4), z.y + 1, 5, 5, STEEL)  # the axe
		line(z.x + (4 if not back else -4) * 1, z.y + 1, z.x + (4 if not back else -4), z.y + 5, glow)
		line(z.x, z.y, z.x + s * 2, z.y - 3, STEEL)  # the point
		return
	for slot in ["right", "left"]:
		var id: String = b[slot]
		var on_left: bool = (slot == "right") != back
		var hand := Vector2i(x0 - 2 if on_left else x0 + w + 1, y0 + 13)
		match id:
			"rifle":
				for t in 2:
					line(hand.x, hand.y + t, hand.x + d.x * 4, hand.y + t + d.y * 4, DARK.lightened(0.12 * t))
				px(hand.x - 1, hand.y + 1, second)
			"mg":
				for t in 3:
					line(hand.x, hand.y - 1 + t, hand.x + d.x * 3, hand.y - 1 + t + d.y * 3, DARK.lightened(0.1 * t))
				rect(hand.x - 1, hand.y + 2, 3, 3, second)  # the drum
			"laser":
				for t in 2:
					line(hand.x, hand.y + t, hand.x + d.x * 3, hand.y + t + d.y * 3, STEEL.darkened(0.2 * t))
				var tip := hand + d * 3
				rect(tip.x, tip.y, 2, 2, glow, false)
			"sword":  # held up
				rect(hand.x - 1, hand.y - 1, 4, 1, second, false)  # the guard
				rect(hand.x, hand.y - 11, 2, 10, STEEL)
				line(hand.x + 1, hand.y - 11, hand.x + 1, hand.y - 2, glow)
			"lance":  # long, pointed at them, thick at the grip
				for t in 3:
					var length := 7 - t * 2
					line(hand.x, hand.y - 1 + t, hand.x + d.x * length, hand.y - 1 + t + d.y * length, STEEL.darkened(0.15 * t))
				rect(hand.x - 1, hand.y - 2, 3, 5, second)
