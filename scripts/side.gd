extends SubViewportContainer
## The side-on fight: two mechs on a stage seen from the side - a cargo yard
## at dusk with girders to jump up on and containers to hide behind. They run,
## jump, fly on their thrusters, dash, and shoot at any angle; blades swing.
## Its own fight (not the 3D one): gravity, platforms, its own pilots, the
## parts' numbers. Drawn in pixels.

const Data = preload("res://scripts/data.gd")
const SideArt = preload("res://scripts/side_art.gd")
const LW := 1200.0  # the stage
const LH := 300.0
const GROUND := 270.0
const GRAV := 620.0
const M := 6.0  # pixels for a metre (the parts' ranges and speeds)
const INK := Color(0.06, 0.06, 0.1)
const LASER_CHARGE := 0.65
## Girders: up on from below, down through (one-way).
const GIRDERS := [Rect2(180, 196, 110, 6), Rect2(400, 166, 130, 6), Rect2(620, 128, 120, 6), Rect2(770, 186, 110, 6),
	Rect2(960, 158, 130, 6), Rect2(300, 108, 90, 6), Rect2(870, 94, 90, 6)]
## Containers and barriers: solid, to hide behind or stand on.
const BLOCKS := [Rect2(146, 244, 26, 26), Rect2(330, 236, 34, 34), Rect2(560, 226, 24, 44), Rect2(650, 240, 40, 30),
	Rect2(880, 232, 34, 38), Rect2(880, 198, 34, 34), Rect2(1040, 240, 30, 30)]
const WALL := 14.0  # (the hangar doors at each end)

var main
var vp: SubViewport
var stage: Node2D
var fx: Node2D
var cam2: Camera2D
var me
var foe
var bots: Array = []
var shots: Array = []  # {pos, vel, kind, def, owner, life, trail}
var beams: Array = []  # [from, to, colour, life]
var bits: Array = []  # [pos, vel, colour, life, size, gravity]
var booms: Array = []  # [pos, size, life, length]
var flashes: Array = []  # [pos, colour, life]
var t := 0.0
var over := false
var end_t := 0.0
var look := Vector2.ZERO
var rng := RandomNumberGenerator.new()
static var _layers := {}  # (the painted stage and sky: painted once)


class Bot extends RefCounted:
	var build_data: Dictionary
	var art
	var cols: Array = []
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var face := 1
	var hp := 1.0
	var max_hp := 1.0
	var energy := 100.0
	var max_energy := 100.0
	var alive := true
	var visible := true
	var grounded := false
	var drop_t := 0.0
	var guns: Array = []
	var target
	var legs: Dictionary
	var chip: Dictionary
	var aim_k := 1.0
	var w := 16.0
	var h := 42.0
	var flash := 0.0
	var step := 0.0
	var boosting := false
	var dash_t := 0.0
	var dash_dir := 1
	var dash_cd := 0.0
	var think_t := 0.0
	var strafe := 1.0
	var strafe_t := 0.0
	var hiding := false
	var hide_x := 0.0
	var land_t := 0.0
	var swing_g = null  # (the blade swinging, and how far through)
	var swing := 0.0
	var swung := false
	var bodies := {}  # pose -> [texture, shoulder]
	var arms := {}
	var pauldron: Texture2D
	var node: Node2D
	var phase := 0.0

	func rect() -> Rect2:
		return Rect2(pos.x - w * 0.5, pos.y - h, w, h)

	func center() -> Vector2:
		return pos + Vector2(0, -h * 0.55)


func _init(m) -> void:
	main = m


func _ready() -> void:
	rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	stretch_shrink = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vp = SubViewport.new()
	vp.disable_3d = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.snap_2d_transforms_to_pixel = true
	vp.snap_2d_vertices_to_pixel = true
	add_child(vp)
	_paint_layers()
	stage = Node2D.new()
	stage.draw.connect(_draw_stage)
	vp.add_child(stage)
	cam2 = Camera2D.new()
	vp.add_child(cam2)


## Start: you against a rival (paint it differently to you).
func begin(mine: Dictionary, rival: Dictionary) -> void:
	if int(rival.scheme) == int(mine.get("scheme", 0)):
		rival.scheme = (int(rival.scheme) + 3) % Data.SCHEMES.size()
	me = _bot(mine, Vector2(500, GROUND), 1)
	foe = _bot(rival, Vector2(710, GROUND), -1)
	me.target = foe
	foe.target = me
	bots = [me, foe]
	fx = Node2D.new()
	fx.draw.connect(_draw_fx)
	vp.add_child(fx)
	look = (me.center() + foe.center()) * 0.5
	cam2.position = look.round()


func _bot(b: Dictionary, at: Vector2, face: int):
	var m := Bot.new()
	m.build_data = b
	m.art = SideArt.painter(b)
	var sch: Array = Data.SCHEMES[int(b.scheme)]
	m.cols = [Color(sch[0]), Color(sch[1]), Color(sch[2])]
	m.pos = at
	m.face = face
	m.legs = Data.LEGS[b.legs]
	m.chip = Data.CHIPS[b.get("chip", "skirmish")]
	m.aim_k = Data.HEADS[b.head].aim
	m.max_hp = Data.stats(b).armour
	m.hp = m.max_hp
	m.max_energy = Data.ENERGY[b.core]
	m.energy = m.max_energy
	m.h = 36.0 if b.legs == "tread" else 42.0
	m.phase = rng.randf() * 7.0
	m.strafe = 1.0 if rng.randf() < 0.5 else -1.0
	if b.right == "halberd":
		m.guns.append(_gun("right", "halberd", Data.HAND.halberd))
		m.guns.append(_gun("right", "wave", Data.WAVE))
	else:
		for slot in ["right", "left"]:
			m.guns.append(_gun(slot, b[slot], Data.HAND[b[slot]]))
	if b.shoulder != "none":
		m.guns.append(_gun("shoulder", b.shoulder, Data.SHOULDER[b.shoulder]))
	for pose in [["stand", 0], ["run", 0], ["run", 1], ["run", 2], ["run", 3], ["jump", 0], ["fall", 0], ["boost", 0], ["land", 0]]:
		var im: Image = m.art.body(pose[0], pose[1])
		m.bodies["%s%d" % pose] = [ImageTexture.create_from_image(im), m.art.shoulder]
	m.pauldron = ImageTexture.create_from_image(m.art.pauldron())
	var node := Node2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = _flash_shader()
	node.material = mat
	node.draw.connect(_draw_bot.bind(m))
	vp.add_child(node)
	m.node = node
	return m


func _gun(slot: String, id: String, def: Dictionary) -> Dictionary:
	return {"slot": slot, "id": id, "def": def, "cd": rng.randf_range(0.3, 1.2), "left": def.get("burst", 0), "charging": 0.0}


static var _shader: Shader
static func _flash_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = "shader_type canvas_item;\nuniform float flash = 0.0;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV) * COLOR;\n\tCOLOR = vec4(mix(c.rgb, vec3(1.0), flash), c.a);\n}\n"
	return _shader


# ── The stage ────────────────────────────────────────────────────────────────

func _solid(p: Vector2) -> bool:
	if p.x < WALL or p.x > LW - WALL or p.y >= GROUND:
		return true
	for r in BLOCKS:
		if r.has_point(p):
			return true
	return false


## Is the way clear from a to b (nothing solid)?
func clear(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 4.0)
	for i in range(1, n):
		if _solid(a.lerp(b, float(i) / n)):
			return false
	return true


## The sky, the far city, the yard: painted once.
func _paint_layers() -> void:
	if not _layers.is_empty():
		return
	var sky := Image.create(700, 420, false, Image.FORMAT_RGBA8)
	var bands := [Color(0.1, 0.09, 0.22), Color(0.16, 0.12, 0.3), Color(0.27, 0.15, 0.36), Color(0.45, 0.2, 0.38),
		Color(0.68, 0.3, 0.35), Color(0.88, 0.45, 0.32), Color(0.98, 0.66, 0.38)]
	var bh := 300 / bands.size()
	for i in bands.size():
		sky.fill_rect(Rect2i(0, 120 + i * bh, 700, bh), bands[i])
		if i > 0:  # dithered where the bands meet
			for x in range(0, 700, 2):
				sky.set_pixel(x + (1 if i % 2 == 0 else 0), 120 + i * bh, bands[i - 1])
				sky.set_pixel(x + (0 if i % 2 == 0 else 1), 120 + i * bh - 1, bands[i])
	sky.fill_rect(Rect2i(0, 0, 700, 121), bands[0])
	sky.fill_rect(Rect2i(0, 420 - 30, 700, 30), bands[-1])
	var sun := Vector2(470, 330)
	for y in range(-22, 23):  # a big sun low down
		for x in range(-22, 23):
			if x * x + y * y < 22 * 22 and (y < 8 or (y + 30) % 5 > 1):
				sky.set_pixel(int(sun.x) + x, int(sun.y) + y, Color(1.0, 0.85, 0.55))
	var r2 := RandomNumberGenerator.new()
	r2.seed = 11
	var x2 := 0
	while x2 < 700:  # the far city
		var bw := r2.randi_range(14, 34)
		var top := r2.randi_range(290, 345)
		sky.fill_rect(Rect2i(x2, top, mini(bw, 700 - x2), 420 - top), Color(0.3, 0.14, 0.3))
		for wy in range(top + 4, 400, 6):
			for wx in range(x2 + 3, mini(x2 + bw - 3, 699), 5):
				if r2.randf() < 0.25:
					sky.set_pixel(wx, wy, Color(1.0, 0.75, 0.45))
		x2 += bw + r2.randi_range(0, 6)
	_layers.sky = ImageTexture.create_from_image(sky)
	var mid := Image.create(1100, 300, false, Image.FORMAT_RGBA8)
	var dark := Color(0.17, 0.1, 0.2)
	x2 = 0
	while x2 < 1100:  # cranes and sheds, nearer
		if r2.randf() < 0.35:  # a crane
			var ch := r2.randi_range(120, 170)
			mid.fill_rect(Rect2i(x2 + 10, 300 - ch, 6, ch), dark)
			for k in range(300 - ch, 300, 8):
				mid.fill_rect(Rect2i(x2 + 8, k, 10, 1), dark)
			mid.fill_rect(Rect2i(x2 - 30, 300 - ch, 90, 5), dark)
			mid.fill_rect(Rect2i(x2 + 40, 300 - ch + 5, 1, r2.randi_range(30, 60)), dark)
			if x2 + 13 < 1100:
				mid.set_pixel(x2 + 13, 300 - ch - 1, Color(1.0, 0.3, 0.25))
			x2 += 80
		else:  # a shed
			var sw := r2.randi_range(50, 110)
			var sh := r2.randi_range(40, 80)
			mid.fill_rect(Rect2i(x2, 300 - sh, sw, sh), dark)
			for k in range(0, sw, 4):
				mid.fill_rect(Rect2i(x2 + k, 300 - sh - (k % 8) / 4, 4, 1), dark)
			x2 += sw + r2.randi_range(10, 40)
	_layers.mid = ImageTexture.create_from_image(mid)
	_layers.yard = ImageTexture.create_from_image(_paint_yard())


func _paint_yard() -> Image:
	var im := Image.create(int(LW), int(LH) + 60, false, Image.FORMAT_RGBA8)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 5
	# the fence at the back, and the girders' columns (behind everything)
	for x in range(int(WALL), int(LW - WALL), 3):
		im.fill_rect(Rect2i(x, int(GROUND) - 36, 1, 36), Color(0.2, 0.17, 0.27))
	im.fill_rect(Rect2i(int(WALL), int(GROUND) - 37, int(LW - WALL * 2), 2), Color(0.24, 0.2, 0.31))
	for g in GIRDERS:
		for cx in [g.position.x + 8, g.end.x - 10]:
			im.fill_rect(Rect2i(int(cx), int(g.end.y), 3, int(GROUND - g.end.y)), Color(0.22, 0.2, 0.3))
			for y in range(int(g.end.y) + 4, int(GROUND), 10):
				im.fill_rect(Rect2i(int(cx) - 1, y, 5, 1), Color(0.26, 0.24, 0.34))
	for lx in [90, 470, 760, 1120]:  # lamps, lighting the yard
		im.fill_rect(Rect2i(lx, int(GROUND) - 90, 2, 90), Color(0.15, 0.15, 0.2))
		im.fill_rect(Rect2i(lx - 4, int(GROUND) - 92, 10, 3), Color(0.15, 0.15, 0.2))
		im.fill_rect(Rect2i(lx - 3, int(GROUND) - 89, 8, 1), Color(1.0, 0.9, 0.6))
		for y in range(0, 88):
			var hw := int(y * 0.35)
			for x in range(-hw, hw + 1):
				if (x + y) % 3 == 0:
					var p := Vector2i(lx + 1 + x, int(GROUND) - 88 + y)
					var c0 := im.get_pixelv(p)
					im.set_pixelv(p, c0.lerp(Color(1.0, 0.9, 0.6), 0.12) if c0.a > 0 else Color(1.0, 0.9, 0.6, 0.1))
	# the ground: concrete slabs
	var gy := int(GROUND)
	im.fill_rect(Rect2i(0, gy, int(LW), int(LH) + 60 - gy), Color(0.3, 0.3, 0.37))
	im.fill_rect(Rect2i(0, gy, int(LW), 1), Color(0.62, 0.62, 0.68))
	im.fill_rect(Rect2i(0, gy + 1, int(LW), 2), Color(0.46, 0.46, 0.53))
	im.fill_rect(Rect2i(0, gy + 14, int(LW), 80), Color(0.2, 0.2, 0.26))
	for x in range(0, int(LW), 42):
		im.fill_rect(Rect2i(x, gy + 3, 1, 11), Color(0.22, 0.22, 0.28))
	for i in 140:
		im.set_pixel(r2.randi_range(0, int(LW) - 1), r2.randi_range(gy + 3, gy + 13), Color(0.25, 0.25, 0.31))
	for x in range(0, int(LW), 8):  # a hazard stripe along the edge
		im.fill_rect(Rect2i(x, gy + 5, 4, 2), Color(0.85, 0.65, 0.15))
		im.fill_rect(Rect2i(x + 4, gy + 5, 4, 2), Color(0.12, 0.12, 0.14))
	# the girders: I-beams, striped at the ends
	for g in GIRDERS:
		var x := int(g.position.x)
		var y := int(g.position.y)
		var w := int(g.size.x)
		im.fill_rect(Rect2i(x - 1, y - 1, w + 2, 8), INK)
		im.fill_rect(Rect2i(x, y, w, 2), Color(0.62, 0.64, 0.72))
		im.fill_rect(Rect2i(x, y, w, 1), Color(0.8, 0.82, 0.88))
		im.fill_rect(Rect2i(x + 1, y + 2, w - 2, 2), Color(0.32, 0.34, 0.42))
		for k in range(x + 4, x + w - 4, 7):
			im.set_pixel(k, y + 2, Color(0.15, 0.15, 0.2))
		im.fill_rect(Rect2i(x, y + 4, w, 2), Color(0.48, 0.5, 0.58))
		for k in 2:
			var ex := x if k == 0 else x + w - 6
			for j in 6:
				im.fill_rect(Rect2i(ex + j, y, 1, 6), Color(0.85, 0.65, 0.15) if (j / 2) % 2 == 0 else Color(0.12, 0.12, 0.14))
	# containers and barriers
	var paints := [Color(0.62, 0.26, 0.18), Color(0.16, 0.45, 0.48), Color(0.76, 0.56, 0.16), Color(0.36, 0.4, 0.56), Color(0.62, 0.26, 0.18), Color(0.3, 0.5, 0.3), Color(0.16, 0.45, 0.48)]
	for i in BLOCKS.size():
		var r: Rect2 = BLOCKS[i]
		var x := int(r.position.x)
		var y := int(r.position.y)
		var w := int(r.size.x)
		var hh := int(r.size.y)
		im.fill_rect(Rect2i(x - 1, y - 1, w + 2, hh + 1), INK)
		if r.size.x < 28 and r.size.y > 40:  # a concrete barrier
			im.fill_rect(Rect2i(x, y, w, hh), Color(0.55, 0.55, 0.6))
			im.fill_rect(Rect2i(x, y, w, 1), Color(0.75, 0.75, 0.8))
			im.fill_rect(Rect2i(x + w - 2, y, 2, hh), Color(0.4, 0.4, 0.46))
			for j in range(0, w, 6):
				im.fill_rect(Rect2i(x + j, y + 8, 3, 4), Color(0.85, 0.65, 0.15))
				im.fill_rect(Rect2i(x + j + 3, y + 8, 3, 4), Color(0.12, 0.12, 0.14))
			continue
		var c: Color = paints[i % paints.size()]
		im.fill_rect(Rect2i(x, y, w, hh), c)
		im.fill_rect(Rect2i(x, y, w, 1), c.lightened(0.3))
		im.fill_rect(Rect2i(x, y + hh - 2, w, 2), c.darkened(0.35))
		im.fill_rect(Rect2i(x + w - 2, y, 2, hh), c.darkened(0.25))
		for k in range(x + 2, x + w - 2, 3):  # the ribs
			im.fill_rect(Rect2i(k, y + 2, 1, hh - 4), c.darkened(0.18))
		im.fill_rect(Rect2i(x + w / 2, y + 3, 1, hh - 6), INK)  # the doors' join
		im.fill_rect(Rect2i(x + w / 2 - 4, y + hh / 2, 3, 1), Color(0.75, 0.75, 0.8))
		im.fill_rect(Rect2i(x + 3, y + 3, 6, 3), Color(0.9, 0.9, 0.85))  # a label
	# the hangar doors, each end
	for k in 2:
		var x := 0 if k == 0 else int(LW - WALL)
		im.fill_rect(Rect2i(x, 0, int(WALL), gy), Color(0.28, 0.29, 0.36))
		for y in range(0, gy, 12):
			im.fill_rect(Rect2i(x, y, int(WALL), 1), Color(0.18, 0.18, 0.24))
		im.fill_rect(Rect2i(x + (int(WALL) - 1 if k == 0 else 0), 0, 1, gy), INK)
		for y in range(gy - 30, gy, 6):
			im.fill_rect(Rect2i(x, y, int(WALL), 3), Color(0.85, 0.65, 0.15))
	return im


func _draw_stage() -> void:
	var view := Rect2(cam2.position - vp.size * 0.5, vp.size)
	var ci := stage
	ci.draw_rect(view.grow(2), Color(0.1, 0.09, 0.22))
	var sky: Texture2D = _layers.sky
	var sx := view.position.x * 0.85 - 120.0  # (far off: it hardly moves)
	ci.draw_texture(sky, Vector2(roundf(sx + view.position.x * 0.0), GROUND - 330.0 + view.position.y * 0.0).round())
	var mid: Texture2D = _layers.mid
	ci.draw_texture(mid, Vector2(roundf(view.position.x * 0.5 - 60.0), GROUND - 300.0 + 30.0))
	ci.draw_texture(_layers.yard, Vector2.ZERO)


# ── The fight ────────────────────────────────────────────────────────────────

func _physics_process(dt: float) -> void:
	if bots.is_empty():
		return
	t += dt
	for m in bots:
		if m.alive:
			_think(m, dt)
		_move(m, dt)
	_shots(dt)
	for b in beams:
		b[3] -= dt
	beams = beams.filter(func(b): return b[3] > 0.0)
	for b in bits:
		b[3] -= dt
		b[1].y += b[5] * dt
		b[0] += b[1] * dt
		if b[0].y > GROUND and b[1].y > 0.0 and b[5] > 0.0:  # (pieces bounce, then lie there)
			b[0].y = GROUND
			b[1] *= Vector2(0.6, -0.35)
	bits = bits.filter(func(b): return b[3] > 0.0)
	for b in booms:
		b[2] -= dt
	booms = booms.filter(func(b): return b[2] > 0.0)
	for f in flashes:
		f[2] -= dt
	flashes = flashes.filter(func(f): return f[2] > 0.0)
	if not over:
		for m in bots:
			if m.hp <= 0.0 and m.alive:
				_blow_up(m)
		if t > 90.0:  # (on time: whoever's taken less)
			var loser = me if me.hp / me.max_hp < foe.hp / foe.max_hp else foe
			loser.hp = 0.0
	else:
		end_t -= dt
		if end_t <= 0.0 and main.mode == "fight":
			main.side_over(main_result)


var main_result := ""


func _move(m, dt: float) -> void:
	m.flash = maxf(0.0, m.flash - dt)
	m.land_t = maxf(0.0, m.land_t - dt)
	m.drop_t = maxf(0.0, m.drop_t - dt)
	m.dash_cd = maxf(0.0, m.dash_cd - dt)
	var g := GRAV * (0.72 if m.build_data.legs == "hover" else 1.0)
	if m.boosting and m.energy > 0.0:
		m.vel.y -= 1150.0 * dt
		m.vel.y = maxf(m.vel.y, -170.0)
		m.energy -= Data.COST.fly * 1.5 * dt
	if m.dash_t > 0.0:
		m.dash_t -= dt
		m.vel.x = m.dash_dir * 330.0
		m.vel.y = minf(m.vel.y, 30.0)
	else:
		m.vel.y += g * dt
	m.vel.y = minf(m.vel.y, 420.0)
	if not m.boosting and m.dash_t <= 0.0:
		m.energy = minf(m.max_energy, m.energy + Data.RECHARGE * (1.0 if m.grounded else 0.4) * dt)
	# across, then stopped by anything solid
	var nx: float = m.pos.x + m.vel.x * dt
	var half: float = m.w * 0.5
	var r := Rect2(nx - half, m.pos.y - m.h + 2, m.w, m.h - 4)
	if nx - half < WALL:
		nx = WALL + half
		m.vel.x = 0.0
	elif nx + half > LW - WALL:
		nx = LW - WALL - half
		m.vel.x = 0.0
	for b in BLOCKS:
		if r.intersects(b):
			nx = b.position.x - half - 0.01 if m.pos.x < b.get_center().x else b.end.x + half + 0.01
			m.vel.x = 0.0
			r.position.x = nx - half
	m.pos.x = nx
	# up and down: onto the ground, a block's top, a girder (from above)
	var was_y: float = m.pos.y
	var ny: float = m.pos.y + m.vel.y * dt
	var landed := false
	if m.vel.y >= 0.0:
		var floors := [GROUND]
		for b in BLOCKS:
			if m.pos.x + half > b.position.x + 1 and m.pos.x - half < b.end.x - 1:
				floors.append(b.position.y)
		if m.drop_t <= 0.0:
			for gd in GIRDERS:
				if m.pos.x > gd.position.x - 3 and m.pos.x < gd.end.x + 3:
					floors.append(gd.position.y)
		for fy in floors:
			if was_y <= fy + 0.5 and ny >= fy:
				ny = fy
				landed = true
	else:
		for b in BLOCKS:  # (a head under a block: only the stacked one)
			if m.pos.x + half > b.position.x and m.pos.x - half < b.end.x and was_y - m.h >= b.end.y and ny - m.h < b.end.y:
				ny = b.end.y + m.h
				m.vel.y = 0.0
	if landed:
		if not m.grounded and m.vel.y > 150.0:
			m.land_t = 0.12
			for k in 6:
				bits.append([Vector2(m.pos.x + rng.randf_range(-8, 8), ny - 1), Vector2(rng.randf_range(-40, 40), rng.randf_range(-30, -5)), Color(0.7, 0.68, 0.65, 0.8), 0.35, 2, 60.0])
		m.vel.y = 0.0
		m.grounded = true
		m.boosting = false
	else:
		m.grounded = false
	m.pos.y = ny
	if m.grounded:
		m.vel.x = move_toward(m.vel.x, 0.0, 400.0 * dt) if not m.alive else m.vel.x
		m.step += absf(m.vel.x) * dt * 0.09


## The pilot: where to be, when to jump and fly, when to shoot.
func _think(m, dt: float) -> void:
	var tg = m.target
	var me_c: Vector2 = m.center()
	var to: Vector2 = tg.center() - me_c
	var dist := absf(to.x)
	if m.swing_g == null:
		m.face = 1 if to.x > 0.0 else -1
	var speed: float = m.legs.speed * 7.0
	var chip: Dictionary = m.chip
	var liked := _liked(m)
	m.think_t -= dt
	if m.think_t <= 0.0:
		m.think_t = 0.25
		m.strafe_t -= 0.25
		if m.strafe_t <= 0.0:
			m.strafe_t = rng.randf_range(1.0, 2.5) / chip.strafe
			m.strafe = -m.strafe
		# cover: reloading, low, hurt or shot at - get a container between them
		var reloading := true
		for g in m.guns:
			if g.def.kind != "melee" and g.cd < 1.0:
				reloading = false
		var pressed: bool = m.hp < m.max_hp * 0.7 and _incoming(m)
		var want_cover: bool = rng.randf() < chip.get("cover", 0.5) and (reloading or m.energy < m.max_energy * 0.3 or m.hp < m.max_hp * 0.4 or pressed)
		m.hiding = false
		if want_cover:
			var best := 1e9
			for b in BLOCKS:
				if b.end.y < GROUND - 1.0:
					continue
				var spot: float = b.position.x - 10.0 if tg.pos.x > b.get_center().x else b.end.x + 10.0
				var d := absf(spot - m.pos.x)
				if d < 180.0 and d < best and absf(tg.pos.x - spot) > 40.0:
					best = d
					m.hide_x = spot
					m.hiding = true
		if m.grounded:
			var ahead := Rect2(m.pos.x + m.face * (m.w * 0.5 + 1.0) - 3.0, m.pos.y - 22.0, 6.0, 20.0)
			var walled := false
			for b in BLOCKS:
				if ahead.intersects(b):
					walled = true
			var jump: float = {"skate": 330.0, "hover": 300.0, "tread": 230.0}[m.build_data.legs]
			if not m.hiding and (to.y < -40.0 and rng.randf() < 0.55 or walled and absf(m.vel.x) < 20.0 or rng.randf() < 0.07 * chip.dash):
				m.vel.y = -jump
				m.grounded = false
			elif to.y > 40.0 and m.pos.y < GROUND - 1.0 and rng.randf() < 0.5:  # down off a girder
				m.drop_t = 0.3
		if _incoming(m) and rng.randf() < 0.45 * chip.dash:  # a dodge
			if m.legs.dash and m.energy > Data.COST.dash and m.dash_cd <= 0.0:
				m.dash_t = 0.18
				m.dash_dir = 1 if rng.randf() < 0.5 else -1
				m.energy -= Data.COST.dash
				m.dash_cd = 0.9
				flashes.append([m.pos + Vector2(-m.dash_dir * 8, -16), m.cols[2], 0.1])
			elif m.grounded:
				m.vel.y = -260.0
				m.grounded = false
	# across: in or out to the range it likes, weaving; or to its cover
	var want: float
	if m.hiding:
		var gap: float = m.hide_x - m.pos.x
		want = signf(gap) * speed * clampf(absf(gap) / 12.0, 0.0, 1.0)
	else:
		var gap := dist - liked
		want = signf(to.x) * clampf(gap / 25.0, -1.0, 1.0) * speed + m.strafe * speed * 0.35
		if not clear(me_c, tg.center()) and m.grounded:  # (something in the way: go round it)
			want += m.strafe * speed * 0.6
	var accel: float = m.legs.accel * 30.0 * (1.0 if m.grounded else 0.55)
	if m.dash_t <= 0.0:
		m.vel.x = move_toward(m.vel.x, clampf(want, -speed, speed), accel * dt)
	# up: thrusters, if its legs have them - to get up to them, or because it likes it up there
	m.boosting = false
	if m.legs.fly > 0.0 and m.energy > 12.0 and not m.grounded:
		var high_want: bool = to.y < -30.0 or (chip.fly > 0.5 and m.energy > m.max_energy * 0.45 and m.pos.y > 120.0)
		if high_want and m.vel.y > -60.0:
			m.boosting = true
	if chip.fly > 0.5 and m.grounded and m.energy > m.max_energy * 0.6 and rng.randf() < dt * 0.8:
		m.vel.y = -300.0
		m.grounded = false
	_fire(m, dt, dist)


func _liked(m) -> float:
	var reach := 0.0
	var r := 0.0
	var n := 0
	for g in m.guns:
		if g.def.kind == "melee":
			reach = maxf(reach, _reach(g))
		elif g.def.kind != "wave":
			r += g.def.range * M
			n += 1
	if reach > 0.0 and (n == 0 or m.energy > m.max_energy * 0.3):
		return reach * 0.6
	var k: float = m.chip.range
	if m.chip.get("swing", false):
		k *= 0.6 if fmod(t + m.phase, 7.0) < 3.0 else 1.2
	if m.chip.get("cautious", false) and m.hp < m.max_hp * 0.5:
		k *= 1.4
	return (r / maxf(1.0, n) * 0.6 if n > 0 else 30.0) * k


func _reach(g: Dictionary) -> float:
	return g.def.reach * M + 12.0


## Something of theirs coming at m, in the next half second?
func _incoming(m) -> bool:
	for s in shots:
		if s.owner == m.target:
			var ahead: Vector2 = s.pos + s.vel * 0.5
			if m.rect().grow(10).intersects(Rect2(s.pos, Vector2.ZERO).expand(ahead)):
				return true
	return false


## Where an arm hangs from (world), its angle at the target, the muzzle.
func shoulder_at(m, far: bool) -> Vector2:
	var key := _pose_key(m)
	var sh: Vector2i = m.bodies[key][1]
	var off := Vector2(sh - SideArt.FOOT) + (Vector2(-4, 0) if far else Vector2.ZERO)
	return m.pos + Vector2(off.x * m.face, off.y)


## An angle at the target, as the mech facing right sees it (forward 0, down +).
func local_aim(m, from: Vector2) -> float:
	var to: Vector2 = m.target.center() - from
	var a := atan2(to.y, to.x * m.face)
	return clampf(a, -1.5, 1.5)


func world_dir(m, local: float) -> Vector2:
	return Vector2(cos(local) * m.face, sin(local))


func _fire(m, dt: float, dist: float) -> void:
	var tg = m.target
	for g in m.guns:
		g.cd -= dt
		if g.charging > 0.0:  # a laser charging: it goes off when it's full
			g.charging -= dt
			if g.charging <= 0.0:
				_laser(m, g)
				g.cd = g.def.cool * rng.randf_range(0.95, 1.15)
			continue
		if g.cd > 0.0:
			continue
		var kind: String = g.def.kind
		if kind == "melee":
			if m.swing_g == null and dist < _reach(g) + 4.0 and absf(tg.center().y - m.center().y) < 34.0:
				m.swing_g = g
				m.swing = 0.0
				m.swung = false
				g.cd = g.def.cool
				if g.def.get("charge", false):  # the lance: a lunge
					m.vel.x = m.face * 300.0
			elif g.def.get("charge", false) and dist < _reach(g) * 2.6 and m.legs.dash and m.energy > Data.COST.dash and m.dash_cd <= 0.0:
				m.dash_t = 0.2
				m.dash_dir = m.face
				m.energy -= Data.COST.dash
				m.dash_cd = 1.2
			continue
		if dist > g.def.range * M * 1.1:
			continue
		var from := _muzzle(m, g)
		if kind != "missile" and not clear(from, tg.center()):  # (in the way: hold fire - missiles go over)
			continue
		if kind == "beam":
			if m.energy < Data.COST.laser:
				continue
			m.energy -= Data.COST.laser
			g.charging = LASER_CHARGE
			continue
		_shoot(m, g, from)
		if g.def.has("burst"):
			g.left -= 1
			if g.left <= 0:
				g.left = g.def.burst
				g.cd = g.def.reload
			else:
				g.cd = g.def.cool
		else:
			g.cd = g.def.cool * rng.randf_range(0.95, 1.15)
	if m.swing_g != null:  # a blade swinging: it lands halfway through
		m.swing += dt / 0.3
		if m.swing >= 0.5 and not m.swung:
			m.swung = true
			var c: Vector2 = tg.center()
			var sh := shoulder_at(m, false)
			if sh.distance_to(c) < _reach(m.swing_g) + 8.0 and (c.x - sh.x) * m.face > -8.0:
				_hit(tg, m.swing_g.def.damage, Vector2(m.face * 260.0, -140.0), c, m.cols[2])
				for k in 10:
					bits.append([c, Vector2(m.face * rng.randf_range(40, 160), rng.randf_range(-120, 20)), m.cols[2].lightened(0.3), 0.4, 1, 300.0])
		if m.swing >= 1.0:
			m.swing_g = null


func _muzzle(m, g: Dictionary) -> Vector2:
	if g.slot == "shoulder":
		var sh := shoulder_at(m, false)
		return sh + Vector2((-10.0 if g.id == "missiles" else 14.0) * m.face, -12.0)
	var far: bool = g.slot == "left"
	var sh2 := shoulder_at(m, far)
	var a := local_aim(m, sh2)
	var md: Vector2 = SideArt.muzzle(g.id if g.id != "wave" else "halberd", a)
	return sh2 + Vector2(md.x * m.face, md.y)


func _shoot(m, g: Dictionary, from: Vector2) -> void:
	var d: Dictionary = g.def
	var tg = m.target
	var err: float = d.get("spread", 0.03) / m.aim_k * 1.6
	var aim: Vector2 = tg.center() - from
	match d.kind:
		"missile":
			for k in d.salvo:
				var v := Vector2(m.face * rng.randf_range(-20, 40), rng.randf_range(-280, -220))
				shots.append({"pos": from + Vector2(rng.randf_range(-3, 3), 0), "vel": v, "kind": "missile", "def": d, "owner": m, "life": 4.5, "trail": []})
		"cannon":
			var travel: float = aim.length() / (d.speed * M)
			var dir: Vector2 = (aim - Vector2(0, 0.5 * GRAV * 0.5 * travel * travel)).normalized().rotated(rng.randfn(0.0, err))
			shots.append({"pos": from, "vel": dir * d.speed * M, "kind": "cannon", "def": d, "owner": m, "life": 2.5, "trail": []})
		"wave":
			shots.append({"pos": from, "vel": aim.normalized().rotated(rng.randfn(0.0, err)) * d.speed * M, "kind": "wave", "def": d, "owner": m, "life": 1.2, "trail": []})
		_:
			var lead: Vector2 = aim + tg.vel * (aim.length() / (d.speed * M)) * 0.7
			shots.append({"pos": from, "vel": lead.normalized().rotated(rng.randfn(0.0, err)) * d.speed * M, "kind": "shell", "def": d, "owner": m, "life": 1.5, "trail": []})
	flashes.append([from, m.cols[2].lightened(0.4), 0.06 if d.kind != "cannon" else 0.12])


func _laser(m, g: Dictionary) -> void:
	var from := _muzzle(m, g)
	var dir: Vector2 = (m.target.center() - from).normalized().rotated(rng.randfn(0.0, g.def.spread / m.aim_k))
	var to := from
	var hit = null
	var range_px: float = g.def.range * M
	var s := 0.0
	while s < range_px:
		s += 2.0
		to = from + dir * s
		if _solid(to):
			break
		if m.target.rect().has_point(to):
			hit = m.target
			break
	beams.append([from, to, m.cols[2], 0.16])
	if hit != null:
		_hit(hit, g.def.damage, dir * 80.0, to, m.cols[2])
	else:
		_sparks(to, m.cols[2], 5)


func _shots(dt: float) -> void:
	for s in shots.duplicate():
		match s.kind:
			"missile":  # up, slowing, then turning over and diving onto them
				if s.life > 3.95:
					s.vel.y += 500.0 * dt
				elif s.owner.target != null:
					var want: Vector2 = (s.owner.target.center() - s.pos).normalized() * s.def.speed * M * 1.4
					s.vel = s.vel.lerp(want, minf(1.0, dt * 2.6))
				s.trail.append(s.pos)
				if s.trail.size() > 10:
					s.trail.pop_front()
			"cannon":
				s.vel.y += GRAV * 0.5 * dt
				s.trail.append(s.pos)
				if s.trail.size() > 4:
					s.trail.pop_front()
		var nxt: Vector2 = s.pos + s.vel * dt
		s.life -= dt
		var done: bool = s.life <= 0.0
		var tg = s.owner.target
		var steps := maxi(1, int(s.pos.distance_to(nxt) / 3.0))
		for i in steps:
			var p: Vector2 = s.pos.lerp(nxt, float(i + 1) / steps)
			if tg != null and tg.visible and tg.rect().has_point(p):
				_hit(tg, s.def.damage, s.vel.normalized() * s.def.damage * 1.2, p, s.owner.cols[2])
				if s.kind == "cannon" or s.kind == "missile":
					_blast(p, s)
				done = true
				break
			if _solid(p):
				if s.kind == "cannon" or s.kind == "missile":
					_blast(p, s)
				else:
					_sparks(p, Color(0.9, 0.85, 0.7), 4)
				done = true
				break
		if done:
			shots.erase(s)
		else:
			s.pos = nxt


func _blast(p: Vector2, s: Dictionary) -> void:
	booms.append([p, 7.0 if s.kind == "missile" else 12.0, 0.28, 0.28])
	_sparks(p, Color(1.0, 0.7, 0.3), 8)
	if s.kind == "cannon":
		for m in bots:
			if m != s.owner and m.center().distance_to(p) < s.def.splash * M + 10.0:
				_hit(m, s.def.damage * 0.4, (m.center() - p).normalized() * 160.0, m.center(), Color(1.0, 0.7, 0.3))


func _hit(m, dmg: float, push: Vector2, at: Vector2, col: Color) -> void:
	if not m.alive:
		return
	m.hp -= dmg
	m.flash = 0.08
	m.vel += push.limit_length(320.0)
	_sparks(at, col.lightened(0.3), 4 + int(dmg / 15.0))


func _sparks(at: Vector2, col: Color, n: int) -> void:
	for k in n:
		bits.append([at, Vector2(rng.randf_range(-1, 1), rng.randf_range(-1.4, 0.4)) * rng.randf_range(40, 140), col, rng.randf_range(0.15, 0.4), 1, 300.0])


## In pieces: blasts all over it, its parts flying off.
func _blow_up(m) -> void:
	m.alive = false
	over = true
	end_t = 1.8
	main_result = "win" if m == foe else "lose"
	var c: Vector2 = m.center()
	for k in 6:
		booms.append([c + Vector2(rng.randf_range(-14, 14), rng.randf_range(-18, 14)), rng.randf_range(8, 18), 0.3 + k * 0.09, 0.3])  # (one after another)
	var pal: Array = [m.cols[0], m.cols[0], m.cols[1], SideArt.JOINT, m.cols[0].darkened(0.3)]
	for k in 26:
		bits.append([c + Vector2(rng.randf_range(-8, 8), rng.randf_range(-16, 16)), Vector2(rng.randf_range(-170, 170), rng.randf_range(-320, -60)),
			pal[k % pal.size()], rng.randf_range(2.5, 4.0), rng.randi_range(2, 4), GRAV])
	_sparks(c, m.cols[2], 30)
	m.visible = false
	m.node.visible = false


# ── Drawing ──────────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	if bots.is_empty():
		return
	_zoom()
	var mid: Vector2 = (me.center() + foe.center()) * 0.5 if me.visible and foe.visible else (me.center() if me.visible else foe.center())
	look = look.lerp(mid, minf(1.0, dt * 3.5))
	var half := Vector2(vp.size) * 0.5
	var c := look
	c.x = clampf(c.x, half.x, LW - half.x)
	c.y = minf(c.y, LH - half.y)
	cam2.position = c.round()
	stage.queue_redraw()
	fx.queue_redraw()
	for m in bots:
		m.node.queue_redraw()
		(m.node.material as ShaderMaterial).set_shader_parameter("flash", 1.0 if m.flash > 0.0 else 0.0)


## Big pixels while they're close; a step out when they're too far apart.
func _zoom() -> void:
	var d: Vector2 = (me.center() - foe.center()).abs()
	var near := size / 3.0
	if stretch_shrink == 3 and (d.x > near.x * 0.78 or d.y > near.y * 0.7):
		stretch_shrink = 2
	elif stretch_shrink == 2 and d.x < near.x * 0.6 and d.y < near.y * 0.5:
		stretch_shrink = 3


func _pose_key(m) -> String:
	if not m.grounded:
		if m.boosting:
			return "boost0"
		return "jump0" if m.vel.y < 0.0 else "fall0"
	if m.land_t > 0.0:
		return "land0"
	if absf(m.vel.x) > 14.0:
		return "run%d" % (int(m.step) % 4)
	return "stand0"


func _arm_tex(m, id: String, local: float, far: bool) -> Texture2D:
	var i := roundi(local / TAU * SideArt.ANGLES)
	var key := "%s%d%s" % [id, i, "f" if far else ""]
	if not m.arms.has(key):
		m.arms[key] = ImageTexture.create_from_image(m.art.arm(id, i * TAU / SideArt.ANGLES, far))
	return m.arms[key]


func _draw_bot(m) -> void:
	if not m.visible:
		return
	var ci: Node2D = m.node
	var body: Array = m.bodies[_pose_key(m)]
	var sh: Vector2i = body[1]
	ci.draw_set_transform(m.pos.round(), 0.0, Vector2(m.face, 1))
	var foot := Vector2(SideArt.FOOT)
	var piv := Vector2(SideArt.PIVOT)
	var near_id: String = m.build_data.right
	var far_id: String = "grip" if m.build_data.right == "halberd" else m.build_data.left
	var near_a := local_aim(m, shoulder_at(m, false))
	var far_a := local_aim(m, shoulder_at(m, true))
	if m.swing_g != null:  # a blade's swing: from up high, over and down through in front
		var s: float = clampf(m.swing, 0.0, 1.0)
		var k := s * s * (3.0 - 2.0 * s)
		var sw := lerpf(-1.9, 0.8, k)
		if m.swing_g.slot == "left":
			far_a = sw
		else:
			near_a = sw
			if m.build_data.right == "halberd":
				far_a = sw
		if m.swing_g.def.get("charge", false):  # (the lance: straight at them)
			near_a = local_aim(m, shoulder_at(m, false))
	ci.draw_texture(_arm_tex(m, far_id, far_a, true), Vector2(sh) + Vector2(-4, 0) - piv - foot)
	if m.boosting or m.dash_t > 0.0:  # the thrusters: flames out of the pack
		var n := 4 + randi() % 4 + (4 if m.dash_t > 0.0 else 0)
		var base := Vector2(sh) - foot + Vector2(-13, 13)
		for k in 2:
			var p := base + Vector2(k * 4, 0)
			ci.draw_rect(Rect2(p + Vector2(-1, 1), Vector2(3, n)), m.cols[2])
			ci.draw_rect(Rect2(p + Vector2(0, 1), Vector2(1, maxi(1, n - 3))), Color(1, 1, 0.9))
	ci.draw_texture(body[0], -foot)
	ci.draw_texture(_arm_tex(m, near_id, near_a, false), Vector2(sh) - piv - foot)
	ci.draw_texture(m.pauldron, Vector2(sh) - piv - foot)
	for g in m.guns:  # a laser charging: a ball of light growing at its muzzle
		if g.charging > 0.0:
			var k: float = 1.0 - g.charging / LASER_CHARGE
			var far: bool = g.slot == "left"
			var a := far_a if far else near_a
			var md: Vector2 = SideArt.muzzle("laser", a)
			var c := (Vector2(sh) - foot + (Vector2(-4, 0) if far else Vector2.ZERO) + md).round()
			var r := roundf(1.0 + k * 3.0)
			ci.draw_circle(c, r + 1.0, Color(m.cols[2], 0.5))
			ci.draw_circle(c, r, m.cols[2].lightened(0.3))
			ci.draw_circle(c, maxf(1.0, r - 2.0), Color(1, 1, 1))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fx() -> void:
	var ci := fx
	for m in bots:  # a blade's sweep: a trail of light
		if m.swing_g != null and m.visible and not m.swing_g.def.get("charge", false):
			var sh := shoulder_at(m, m.swing_g.slot == "left")
			var s: float = clampf(m.swing, 0.0, 1.0)
			var a0 := -1.9
			var a1 := lerpf(-1.9, 0.8, s * s * (3.0 - 2.0 * s))
			var r := _reach(m.swing_g) - 2.0
			for k in 10:
				var a := lerpf(a0, a1, k / 9.0)
				var p := sh.round() + Vector2(cos(a) * m.face, sin(a)) * r
				ci.draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(m.cols[2].lightened(0.3), 0.3 + 0.07 * k))
	for s in shots:
		var c: Vector2 = s.pos.round()
		var col: Color = s.owner.cols[2]
		match s.kind:
			"missile":
				for k in s.trail.size():
					var f: float = float(k) / s.trail.size()
					ci.draw_rect(Rect2((s.trail[k] as Vector2).round() - Vector2(1, 1), Vector2(2, 2)), Color(0.75, 0.72, 0.75, f * 0.7))
				ci.draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), INK)
				ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), Color(0.95, 0.95, 0.95))
				ci.draw_rect(Rect2(c - s.vel.normalized().round(), Vector2(1, 1)), Color(1.0, 0.55, 0.2))
			"cannon":
				for k in s.trail.size():
					ci.draw_rect(Rect2((s.trail[k] as Vector2).round(), Vector2(2, 2)), Color(1.0, 0.6, 0.25, 0.3))
				ci.draw_rect(Rect2(c - Vector2(2, 2), Vector2(5, 5)), INK)
				ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), Color(1.0, 0.72, 0.32))
				ci.draw_rect(Rect2(c, Vector2(1, 1)), Color(1, 1, 0.9))
			"wave":  # a crescent of energy
				var d: Vector2 = s.vel.normalized()
				var n := Vector2(-d.y, d.x)
				for k in range(-5, 6):
					var p := c + n * k - d * (absf(k) * absf(k) * 0.12)
					ci.draw_rect(Rect2(p.round(), Vector2(2, 2)), col if absi(k) > 1 else Color(1, 1, 1))
			_:  # a round: a streak
				var tail: Vector2 = (s.pos - s.vel.normalized() * (5.0 if s.def.get("burst", 0) > 0 else 8.0)).round()
				ci.draw_line(tail, c, col, 1.0)
				ci.draw_rect(Rect2(c, Vector2(1, 1)), Color(1, 1, 1))
	for b in beams:
		var a: Vector2 = b[0].round()
		var z: Vector2 = b[1].round()
		var f: float = b[3] / 0.16
		ci.draw_line(a, z, Color(b[2], 0.5 * f), 5.0)
		ci.draw_line(a, z, b[2], 3.0)
		ci.draw_line(a, z, Color(1, 1, 1), 1.0)
	for f in flashes:  # muzzle flashes: a little star
		var c: Vector2 = f[0].round()
		ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), Color(1, 1, 0.9))
		ci.draw_rect(Rect2(c - Vector2(3, 0), Vector2(7, 1)), f[1])
		ci.draw_rect(Rect2(c - Vector2(0, 3), Vector2(1, 7)), f[1])
	for b in bits:
		var col: Color = b[2]
		if b[3] < 0.3 and b[4] > 1:
			col.a *= b[3] / 0.3
		ci.draw_rect(Rect2((b[0] as Vector2).round(), Vector2(b[4], b[4])), col)
	for b in booms:  # blasts: a white flash, a fireball, smoke
		if b[2] > b[3]:
			continue
		var k: float = 1.0 - clampf(b[2] / b[3], 0.0, 1.0)
		var c: Vector2 = b[0].round()
		var r := roundf(b[1] * (0.5 + k * 0.7))
		if k < 0.2:
			ci.draw_circle(c, r, Color(1, 1, 0.95))
		elif k < 0.6:
			ci.draw_circle(c, r, Color(1.0, 0.6, 0.2))
			ci.draw_circle(c, roundf(r * 0.6), Color(1.0, 0.9, 0.5))
		else:
			ci.draw_circle(c + Vector2(0, -roundf(k * 6.0)), r, Color(0.3, 0.27, 0.3, 1.0 - k))
