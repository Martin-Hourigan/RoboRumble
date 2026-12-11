extends RefCounted
## The side-on mechs, painted in pixels: a body (legs, waist, chest, head,
## backpack, the far shoulder) in its poses, and each arm with what it holds
## pointed at any angle - painted fresh at that angle, never a picture turned.
## Facing right; flipped, they face left.
##
## Shapes: a small head, a broad chest jutting forward, a narrow waist with
## skirt armour, long legs - knee guards, shins flaring to big feet - big
## shoulder armour, a thruster pack on its back.

const Data = preload("res://scripts/data.gd")
const S := 72  # (pictures are S x S)
const FOOT := Vector2i(36, 66)  # where it stands, in the body picture
const PIVOT := Vector2i(36, 36)  # the shoulder, in an arm picture
const INK := Color(0.06, 0.06, 0.1)
const JOINT := Color(0.2, 0.21, 0.26)
const STEEL := Color(0.68, 0.72, 0.78)
const ANGLES := 32

var img: Image
var b: Dictionary
var main: Color
var second: Color
var glow: Color
var shoulder := Vector2i.ZERO  # (where the near arm hangs from, in the body picture)


static func painter(build: Dictionary):
	var p = load("res://scripts/side_art.gd").new()
	p.b = build
	var sch: Array = Data.SCHEMES[int(build.get("scheme", 0))]
	p.main = Color(sch[0])
	p.second = Color(sch[1])
	p.glow = Color(sch[2])
	return p


# ── Painting ─────────────────────────────────────────────────────────────────

func px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < S and y < S:
		img.set_pixel(x, y, c)


func _inside(p: Vector2, pts: Array) -> bool:
	var c := false
	var j := pts.size() - 1
	for i in pts.size():
		var a: Vector2 = pts[i]
		var bb: Vector2 = pts[j]
		if (a.y > p.y) != (bb.y > p.y) and p.x < (bb.x - a.x) * (p.y - a.y) / (bb.y - a.y) + a.x:
			c = not c
		j = i
	return c


## A piece of armour: filled, lit from the top left (its top edge bright,
## its underside and back darker).
func part(pts: Array, c: Color, flat := false) -> void:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var mask := {}
	for y in range(floori(lo.y), ceili(hi.y) + 1):
		for x in range(floori(lo.x), ceili(hi.x) + 1):
			if _inside(Vector2(x + 0.5, y + 0.5), pts):
				mask[Vector2i(x, y)] = true
	for q in mask:
		var col := c
		if not flat:
			if not mask.has(q + Vector2i(0, -1)):
				col = c.lightened(0.3)
			elif not mask.has(q + Vector2i(-1, 0)):
				col = c.lightened(0.12)
			elif not mask.has(q + Vector2i(0, 1)):
				col = c.darkened(0.38)
			elif not mask.has(q + Vector2i(1, 0)):
				col = c.darkened(0.2)
		px(q.x, q.y, col)


## A limb or a barrel: from a to b, w0 wide at a, w1 at b.
func seg(a: Vector2, bb: Vector2, w0: float, w1: float, c: Color, flat := false) -> void:
	var d := (bb - a).normalized()
	var n := Vector2(-d.y, d.x)
	part([a + n * w0 * 0.5, bb + n * w1 * 0.5, bb - n * w1 * 0.5, a - n * w0 * 0.5], c, flat)


func box(x: int, y: int, w: int, h: int, c: Color) -> void:
	part([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)], c)


func line(a: Vector2, bb: Vector2, c: Color) -> void:
	var n := int(maxf(absf(bb.x - a.x), absf(bb.y - a.y)))
	for i in n + 1:
		var p := a.lerp(bb, float(i) / maxf(1.0, n))
		px(floori(p.x), floori(p.y), c)


func outline() -> void:
	var src := img.duplicate()
	for y in S:
		for x in S:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < S and q.y < S and src.get_pixel(q.x, q.y).a > 0.0:
					img.set_pixel(x, y, INK)
					break


func _fresh() -> void:
	img = Image.create(S, S, false, Image.FORMAT_RGBA8)


# ── The body ─────────────────────────────────────────────────────────────────

## The legs' angles for a pose: [near thigh, near bend, far thigh, far bend]
## (radians; thigh forward of straight down is +, bend folds the shin back).
func _leg_pose(pose: String, frame: int) -> Array:
	match pose:
		"run":
			var th := [0.65, 0.25, -0.45, 0.05]
			var bd := [0.35, 0.9, 0.35, 1.3]
			var o := (frame + 2) % 4
			return [th[frame], bd[frame], th[o], bd[o]]
		"jump":
			return [0.9, 1.6, 0.5, 1.2]
		"fall":
			return [0.25, 0.35, -0.15, 0.5]
		"boost":
			return [-0.1, 0.5, -0.35, 0.7]
		"land":
			return [0.55, 1.2, 0.2, 1.0]
	return [0.18, 0.3, -0.12, 0.2]


## The body in a pose: stand, run (frames 0-3), jump, fall, boost, land.
func body(pose: String, frame: int) -> Image:
	_fresh()
	var heavy := 1.0 if b.core == "medium" else (0.86 if b.core == "light" else 1.18)
	var hip := Vector2(FOOT.x - 1, 44)
	var legs: String = b.legs
	var lp := _leg_pose(pose, frame)
	var feet: Array = []
	if legs == "tread":
		hip.y = 47.0
	elif legs == "hover":
		hip.y = 42.0 + (1.0 if frame % 2 == 1 else 0.0)
	else:  # (the lowest foot on the ground, standing or running)
		var thigh := 11.0
		var shin := 11.0
		var low := 0.0
		for k in 2:
			var a1: float = lp[k * 2]
			var a2: float = a1 - lp[k * 2 + 1]
			low = maxf(low, cos(a1) * thigh + cos(a2) * shin)
		if pose in ["stand", "run", "land"]:
			hip.y = FOOT.y - 3 - low
	# the far leg, the backpack and the far shoulder: behind
	if legs == "skate" or legs == "hover":
		feet.append(_leg(hip + Vector2(-1, 0), lp[2], lp[3], true))
	_backpack(hip, heavy)
	_far_shoulder(hip, heavy)
	match legs:
		"tread":
			_treads(hip, frame)
		"hover":
			feet.append(_leg(hip + Vector2(1, 0), lp[0], lp[1], false))
			_hover_pods(feet, frame)
		_:
			feet.append(_leg(hip + Vector2(1, 0), lp[0], lp[1], false))
	_waist(hip, heavy)
	_chest(hip, heavy)
	_head(hip, heavy)
	_shoulder_gun(hip, heavy)
	outline()
	return img


## A leg: thigh, knee guard, shin flaring to the foot, the foot. Returns
## where its foot is.
func _leg(h: Vector2, a1: float, bend: float, far: bool) -> Vector2:
	var c := main.darkened(0.22) if far else main
	var a2 := a1 - bend
	var knee := h + Vector2(sin(a1), cos(a1)) * 11.0
	var ankle := knee + Vector2(sin(a2), cos(a2)) * 11.0
	seg(h, knee, 5, 5, JOINT.lightened(0.1) if not far else JOINT)  # thigh
	seg(h + Vector2(0, 1), knee - Vector2(sin(a1), cos(a1)) * 3.0, 6, 5, c)  # its armour
	seg(knee, ankle, 6, 9, c)  # the shin, flaring
	var dn := Vector2(sin(a2), cos(a2))
	var fw := Vector2(cos(a2), -sin(a2))  # (forward, along the shin's front)
	line(knee + fw * 2.0 + dn * 3.0, knee + fw * 2.5 + dn * 8.0, c.darkened(0.35))  # a panel line
	part([knee + fw * 1.0 + dn * -2.0, knee + fw * 4.5 + dn * 0.5, knee + fw * 3.5 + dn * 4.0, knee + fw * 0.5 + dn * 3.0], second.darkened(0.2) if far else second)  # knee guard
	if b.legs == "skate":
		part([ankle + Vector2(-5, -1), ankle + Vector2(4, -1), ankle + Vector2(9, 2), ankle + Vector2(9, 4), ankle + Vector2(-6, 4)], c.darkened(0.1))  # the foot
		box(int(ankle.x) - 4, int(ankle.y) + 4, 11, 1, JOINT)  # the skate
		px(int(ankle.x) - 5, int(ankle.y) + 3, glow)
	elif b.legs == "hover":
		pass
	return ankle


func _treads(hip: Vector2, frame: int) -> void:
	var y := FOOT.y - 13
	seg(hip, Vector2(hip.x - 3, y + 2), 6, 6, JOINT)  # struts down to it
	seg(hip + Vector2(4, 0), Vector2(hip.x + 6, y + 2), 5, 5, JOINT)
	part([Vector2(FOOT.x - 15, y + 2), Vector2(FOOT.x + 14, y + 2), Vector2(FOOT.x + 17, y + 8), Vector2(FOOT.x + 13, FOOT.y), Vector2(FOOT.x - 14, FOOT.y), Vector2(FOOT.x - 17, y + 8)], JOINT.darkened(0.2))
	for i in 5:  # the wheels
		var cx := FOOT.x - 12 + i * 6
		part([Vector2(cx - 2, y + 6), Vector2(cx + 2, y + 6), Vector2(cx + 3, y + 9), Vector2(cx + 2, y + 12), Vector2(cx - 2, y + 12), Vector2(cx - 3, y + 9)], JOINT.lightened(0.15))
	for i in range(-16 + (frame % 2) * 2, 16, 4):  # track links
		px(FOOT.x + i, FOOT.y - 1, JOINT.lightened(0.3))
		px(FOOT.x + i, y + 3, JOINT.lightened(0.3))
	part([Vector2(FOOT.x - 16, y - 1), Vector2(FOOT.x + 15, y - 1), Vector2(FOOT.x + 18, y + 4), Vector2(FOOT.x - 17, y + 4)], main)  # the side skirt over it
	line(Vector2(FOOT.x - 12, y + 2), Vector2(FOOT.x + 13, y + 2), second)


func _hover_pods(feet: Array, frame: int) -> void:
	for k in feet.size():
		var f: Vector2 = feet[k]
		var c := main.darkened(0.22) if k == 0 else main
		part([f + Vector2(-6, -2), f + Vector2(6, -2), f + Vector2(8, 3), f + Vector2(-8, 3)], c)
		box(int(f.x) - 6, int(f.y) + 3, 12, 1, JOINT)
		var gw := 10 if frame % 2 == 0 else 8
		for i in gw:
			px(int(f.x) - gw / 2 + i, int(f.y) + 5, glow)
		for i in gw - 4:
			px(int(f.x) - gw / 2 + 2 + i, int(f.y) + 6, glow.lightened(0.4))


func _waist(hip: Vector2, k: float) -> void:
	box(int(hip.x - 4 * k), int(hip.y - 6), int(8 * k), 5, JOINT)  # the narrow middle
	line(Vector2(hip.x - 3 * k, hip.y - 4), Vector2(hip.x + 3 * k, hip.y - 4), JOINT.lightened(0.2))
	part([hip + Vector2(-6 * k, -2), hip + Vector2(5 * k, -2), hip + Vector2(6 * k, 2), hip + Vector2(-6 * k, 2)], main.darkened(0.1))  # hips
	# skirt armour: a front plate and a side plate hanging off the hips
	part([hip + Vector2(3 * k, -1), hip + Vector2(8 * k, 0), hip + Vector2(7 * k, 7), hip + Vector2(3 * k, 6)], main)
	part([hip + Vector2(-5 * k, -1), hip + Vector2(2 * k, -1), hip + Vector2(2 * k, 6), hip + Vector2(-4 * k, 7)], main.darkened(0.08))
	line(hip + Vector2(-4 * k, 3), hip + Vector2(1 * k, 3), second)
	part([hip + Vector2(-9 * k, -1), hip + Vector2(-5 * k, -1), hip + Vector2(-5 * k, 5), hip + Vector2(-10 * k, 4)], main.darkened(0.25))


func _chest(hip: Vector2, k: float) -> void:
	var t := hip + Vector2(0, -6)  # (the chest's bottom middle)
	var hgt := 13.0 * (1.0 if k <= 1.0 else 1.12)
	var top := t.y - hgt
	shoulder = Vector2i(int(t.x + 0), int(top + 4))
	match b.get("plating", "block"):
		"bare":  # the frame, open: struts and a glowing core
			part([Vector2(t.x - 8 * k, top + 1), Vector2(t.x + 7 * k, top + 1), Vector2(t.x + 7 * k, t.y), Vector2(t.x - 7 * k, t.y)], JOINT.lightened(0.15))
			for i in 3:
				line(Vector2(t.x - 7 * k, top + 3 + i * 4), Vector2(t.x + 6 * k, top + 3 + i * 4), main.darkened(0.2))
			line(Vector2(t.x - 7 * k, top + 2), Vector2(t.x + 6 * k, t.y - 1), main)
			box(int(t.x + 1), int(top + 5), 3, 3, glow)
			part([Vector2(t.x + 2 * k, top), Vector2(t.x + 9 * k, top + 2), Vector2(t.x + 8 * k, top + 6), Vector2(t.x + 2 * k, top + 5)], main)  # a collar plate
		"faceted":  # angled plates, the chest jutting to a point in front
			part([Vector2(t.x - 9 * k, top + 2), Vector2(t.x + 4 * k, top), Vector2(t.x + 11 * k, top + 5), Vector2(t.x + 9 * k, top + hgt * 0.7), Vector2(t.x + 4 * k, t.y), Vector2(t.x - 7 * k, t.y), Vector2(t.x - 10 * k, top + hgt * 0.5)], main)
			part([Vector2(t.x + 2 * k, top + 3), Vector2(t.x + 10 * k, top + 6), Vector2(t.x + 8 * k, top + hgt * 0.65), Vector2(t.x + 3 * k, top + hgt * 0.6)], second)  # the chest plate
			for i in 3:  # vents
				line(Vector2(t.x + 4 * k + i * 2, top + hgt * 0.72), Vector2(t.x + 4 * k + i * 2, top + hgt * 0.72 + 2), glow)
			line(Vector2(t.x - 8 * k, top + hgt * 0.55), Vector2(t.x + 2 * k, top + hgt * 0.62), main.darkened(0.35))
		_:  # block: a boxy chest
			part([Vector2(t.x - 9 * k, top + 1), Vector2(t.x + 9 * k, top + 1), Vector2(t.x + 10 * k, top + hgt * 0.7), Vector2(t.x + 6 * k, t.y), Vector2(t.x - 8 * k, t.y)], main)
			box(int(t.x + 3 * k), int(top + 3), int(6 * k), 5, second)  # the hatch
			line(Vector2(t.x + 3 * k, top + 9), Vector2(t.x + 9 * k, top + 9), glow)
			line(Vector2(t.x - 8 * k, top + hgt * 0.6), Vector2(t.x + 2 * k, top + hgt * 0.6), main.darkened(0.35))


func _head(hip: Vector2, k: float) -> void:
	var top := hip.y - 6 - 13.0 * (1.0 if k <= 1.0 else 1.12)
	var c := Vector2(hip.x + 3, top - 4)  # (the head's middle)
	box(int(c.x - 2), int(c.y + 2), 4, 3, JOINT)  # the neck
	var e := glow.lightened(0.35)
	match b.head:
		"dome":
			part([c + Vector2(-4, -3), c + Vector2(-1, -5), c + Vector2(3, -5), c + Vector2(5, -2), c + Vector2(5, 2), c + Vector2(-4, 2)], main)
			line(c + Vector2(0, -1), c + Vector2(5, -1), JOINT)  # the eye's track
		"wedge":  # a pointed snout
			part([c + Vector2(-4, -4), c + Vector2(2, -5), c + Vector2(8, 0), c + Vector2(2, 3), c + Vector2(-4, 2)], main)
			line(c + Vector2(1, -2), c + Vector2(6, 0), JOINT)
		_:  # visor, crest: a helmet with a brow and a chin
			part([c + Vector2(-4, -4), c + Vector2(3, -5), c + Vector2(5, -2), c + Vector2(5, 2), c + Vector2(1, 3), c + Vector2(-4, 2)], main)
			part([c + Vector2(2, -5), c + Vector2(6, -3), c + Vector2(5, -2), c + Vector2(2, -3)], second)  # the brow
	if b.head == "crest":  # a blade swept up and back off the forehead
		part([c + Vector2(2, -4), c + Vector2(-2, -10), c + Vector2(-5, -12), c + Vector2(-1, -5)], second)
	match b.get("eyes", "bar"):
		"bar":
			line(c + Vector2(1, -1), c + Vector2(5, -1), e)
		"mono":
			px(int(c.x + 3 + (1 if b.head == "dome" else 0)), int(c.y - 1), e)
			px(int(c.x + 2), int(c.y - 1), glow.darkened(0.3))
		"twin":
			px(int(c.x + 4), int(c.y - 1), e)
			px(int(c.x + 2), int(c.y - 1), e)
			line(c + Vector2(1, -2), c + Vector2(5, -3), JOINT)  # the brow, angled
		"cluster":
			box(int(c.x + 2), int(c.y - 2), 2, 2, e)
			px(int(c.x + 5), int(c.y - 2), e)
			px(int(c.x + 5), int(c.y), e)
		"odd":
			box(int(c.x + 2), int(c.y - 2), 2, 2, e)
			px(int(c.x + 5), int(c.y), e)
	px(int(c.x - 2), int(c.y), second)  # a mark on the side


func _backpack(hip: Vector2, k: float) -> void:
	var top := hip.y - 6 - 13.0 * (1.0 if k <= 1.0 else 1.12)
	var x := hip.x - 9 * k
	part([Vector2(x - 7, top + 1), Vector2(x + 2, top), Vector2(x + 2, top + 13), Vector2(x - 5, top + 14), Vector2(x - 8, top + 8)], main.darkened(0.15))
	line(Vector2(x - 6, top + 5), Vector2(x + 1, top + 5), second.darkened(0.1))
	for i in 2:  # thruster nozzles, pointing down and back
		seg(Vector2(x - 4 + i * 4, top + 13), Vector2(x - 6 + i * 4, top + 17), 3, 4, JOINT)


func _far_shoulder(hip: Vector2, k: float) -> void:
	var top := hip.y - 6 - 13.0 * (1.0 if k <= 1.0 else 1.12)
	var c := Vector2(hip.x - 3, top + 3)
	part([c + Vector2(-5, -3), c + Vector2(4, -4), c + Vector2(5, 3), c + Vector2(-4, 4)], main.darkened(0.3))


func _shoulder_gun(hip: Vector2, k: float) -> void:
	var top := hip.y - 6 - 13.0 * (1.0 if k <= 1.0 else 1.12)
	var x := hip.x - 9 * k
	match b.shoulder:
		"missiles":  # a pod up over the shoulder, its tubes facing forward
			part([Vector2(x - 6, top - 9), Vector2(x + 5, top - 9), Vector2(x + 6, top - 2), Vector2(x - 6, top - 1)], second)
			for j in 2:
				for i in 2:
					px(int(x + 3 + i * 0), int(top - 7 + j * 3), INK)
					px(int(x + 4), int(top - 7 + j * 3), glow.darkened(0.3))
			line(Vector2(x - 5, top - 5), Vector2(x + 1, top - 5), second.darkened(0.35))
		"cannon":  # a long barrel over the shoulder
			part([Vector2(x - 6, top - 6), Vector2(x + 2, top - 7), Vector2(x + 3, top - 1), Vector2(x - 5, top)], second)
			seg(Vector2(x + 2, top - 5), Vector2(x + 22, top - 6), 3, 3, JOINT.lightened(0.15))
			seg(Vector2(x + 18, top - 6), Vector2(x + 23, top - 6), 4, 4, JOINT)


# ── The arms ─────────────────────────────────────────────────────────────────

## The near shoulder's armour, drawn over the arm.
func pauldron() -> Image:
	_fresh()
	var c := Vector2(PIVOT)
	match b.get("arms", "block"):
		"swept":  # sweeping up and back into a fin
			part([c + Vector2(-6, -2), c + Vector2(-2, -6), c + Vector2(4, -5), c + Vector2(6, 1), c + Vector2(4, 5), c + Vector2(-5, 4)], main)
			part([c + Vector2(-6, -2), c + Vector2(-9, -8), c + Vector2(-3, -5)], second)
		"layered":  # plates over plates
			part([c + Vector2(-5, -5), c + Vector2(5, -5), c + Vector2(6, 0), c + Vector2(-6, 0)], main)
			part([c + Vector2(-6, 0), c + Vector2(6, 0), c + Vector2(6, 4), c + Vector2(-6, 4)], second)
			part([c + Vector2(-5, 4), c + Vector2(5, 4), c + Vector2(4, 7), c + Vector2(-4, 7)], main.darkened(0.1))
		_:  # a big block
			part([c + Vector2(-6, -5), c + Vector2(6, -5), c + Vector2(7, 4), c + Vector2(-6, 5)], main)
			line(c + Vector2(-5, 1), c + Vector2(6, 1), second)
	px(int(c.x + 2), int(c.y - 2), glow)
	outline()
	return img


## An arm pointed at angle (radians, 0 = forward, + = down), holding id;
## far: the arm behind (darker). hold: "" or the halberd's pole for the far arm.
func arm(id: String, angle: float, far: bool) -> Image:
	_fresh()
	var d := Vector2(cos(angle), sin(angle))
	var n := Vector2(-d.y, d.x)
	var o := Vector2(PIVOT)
	var c := main.darkened(0.3) if far else main
	var elbow := o + d * 7.0
	var wrist := elbow + d * 7.0
	seg(o, elbow, 4, 4, JOINT if far else JOINT.lightened(0.1))
	seg(elbow - d, wrist, 5, 6, c)  # the forearm's armour, wider at the wrist
	line(elbow + d * 2.0 + n * 1.0, wrist - d * 1.0 + n * 1.0, c.darkened(0.3))
	var hand := wrist + d * 1.5
	var steel := STEEL.darkened(0.2) if far else STEEL
	match id:
		"rifle":
			seg(hand - d * 3.0 + n * 1.0, hand + d * 6.0 + n * 1.0, 4, 4, JOINT.lightened(0.1))  # the body
			seg(hand + d * 5.0 + n * 0.5, hand + d * 15.0 + n * 0.5, 2, 2, JOINT.lightened(0.25))  # the barrel
			seg(hand - d * 4.0 + n * 3.0, hand - d * 1.0 + n * 3.0, 2, 2, second)  # the stock
			seg(hand + d * 1.0 - n * 2.0, hand + d * 4.0 - n * 2.0, 2, 2, JOINT)  # a sight
		"mg":
			seg(hand - d * 2.0, hand + d * 8.0, 5, 5, JOINT.lightened(0.1))
			seg(hand + d * 7.0, hand + d * 12.0, 3, 3, JOINT.lightened(0.25))
			part([hand + n * 2.0, hand + n * 2.0 + d * 4.0, hand + n * 6.0 + d * 4.0, hand + n * 6.0], second)  # the drum
		"laser":
			seg(hand - d * 3.0, hand + d * 10.0, 4, 3, steel)
			for i in 3:  # cooling fins
				line(hand + d * (1.0 + i * 2.0) - n * 3.0, hand + d * (1.0 + i * 2.0) + n * 3.0, JOINT)
			var tip := hand + d * 11.0
			part([tip - n * 1.5, tip + d * 2.0 - n * 1.5, tip + d * 2.0 + n * 1.5, tip + n * 1.5], glow, true)
		"sword":
			seg(hand - d * 2.0, hand + d * 1.0, 3, 3, second)  # the grip
			line(hand + d * 1.0 - n * 3.0, hand + d * 1.0 + n * 3.0, second)  # the guard
			seg(hand + d * 2.0, hand + d * 19.0, 4, 2, steel)  # the blade
			line(hand + d * 2.0 + n * 1.0, hand + d * 18.0 + n * 0.5, glow)
		"lance":
			seg(hand - d * 3.0, hand + d * 2.0, 3, 3, second)
			part([hand + d * 1.0 - n * 4.0, hand + d * 3.0 - n * 4.0, hand + d * 3.0 + n * 4.0, hand + d * 1.0 + n * 4.0], second)  # the hand guard
			seg(hand + d * 3.0, hand + d * 26.0, 6, 1, steel)  # the cone
			line(hand + d * 4.0 - n * 1.0, hand + d * 22.0, steel.lightened(0.3))
		"halberd":
			seg(hand - d * 8.0, hand + d * 20.0, 2, 2, second.darkened(0.25))  # the pole
			part([hand + d * 13.0 - n * 1.0, hand + d * 18.0 - n * 1.0, hand + d * 19.0 - n * 7.0, hand + d * 12.0 - n * 7.0], steel)  # the axe
			line(hand + d * 12.0 - n * 7.0, hand + d * 19.0 - n * 7.0, glow)
			part([hand + d * 20.0 - n * 1.0, hand + d * 25.0, hand + d * 20.0 + n * 1.0], steel)  # the point
			part([hand + d * 15.0 + n * 1.0, hand + d * 16.0 + n * 4.0, hand + d * 14.0 + n * 1.0], steel)  # the hook
		"grip":  # (the far hand on the halberd's pole)
			pass
	box(int(hand.x - 1), int(hand.y - 1), 3, 3, JOINT)  # the hand
	outline()
	return img


## Where a weapon's muzzle is from the shoulder, at angle (for its shots).
static func muzzle(id: String, angle: float) -> Vector2:
	var d := Vector2(cos(angle), sin(angle))
	var reach := {"rifle": 31.0, "mg": 28.0, "laser": 28.0, "sword": 30.0, "lance": 37.0, "halberd": 36.0}
	return d * float(reach.get(id, 20.0))
