extends SubViewportContainer
## The fight in pixel art: the same fight, seen from above at an angle
## (isometric), drawn at half the screen's size in sharp pixels. The mechs
## face the four ways - down-right, down-left, up-right, up-left - only;
## shots, beams and blades go any way.

const PixelMech = preload("res://scripts/pixel_mech.gd")
const A := 5.0  # pixels across for a metre along the ground
const B := 6.0  # pixels up for a metre up
const TILE := 6.0  # the floor's tiles, in metres
const INK := Color(0.07, 0.07, 0.12)

var main
var vp: SubViewport
var canvas: Node2D
var cam2: Camera2D
var look := Vector2.ZERO  # (where the camera's on, smoothed)
var sprites := {}  # mech -> its pictures
var state := {}  # mech -> {hp, flash, step, dir}
var trails := {}  # missile -> where it's been


func _init(m) -> void:
	main = m


func _ready() -> void:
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
	canvas = Node2D.new()
	canvas.draw.connect(_paint)
	vp.add_child(canvas)
	cam2 = Camera2D.new()
	vp.add_child(cam2)
	look = _mid()
	cam2.position = look.round()


## Where a spot in the arena comes out on the screen.
func iso(p: Vector3) -> Vector2:
	return Vector2((p.x - p.z) * A, (p.x + p.z) * A * 0.5 - p.y * B)


func iso_r(p: Vector3) -> Vector2:
	return iso(p).round()


## Big pixels while they're close; a step out (smaller pixels) when they're
## too far apart to both fit - whole steps only, so the pixels stay sharp.
func _zoom() -> void:
	if not (is_instance_valid(main.me) and is_instance_valid(main.foe)):
		return
	var d := (iso(main.me.global_position) - iso(main.foe.global_position)).abs()
	var near := size / 3.0
	if stretch_shrink == 3 and (d.x > near.x * 0.8 or d.y > near.y * 0.7):
		stretch_shrink = 2
	elif stretch_shrink == 2 and d.x < near.x * 0.6 and d.y < near.y * 0.5:
		stretch_shrink = 3


func _mid() -> Vector2:
	var pts := []
	for m in [main.me, main.foe]:
		if m != null and is_instance_valid(m):
			var p: Vector3 = m.get_global_transform_interpolated().origin
			pts.append(iso(Vector3(p.x, minf(p.y, 4.0), p.z)))
	if pts.is_empty():
		return look
	var s := Vector2.ZERO
	for p in pts:
		s += p
	return s / pts.size() + Vector2(0, -10)


func _process(dt: float) -> void:
	for m in sprites.keys():  # (gone: a new fight)
		if not is_instance_valid(m) or not (m == main.me or m == main.foe):
			sprites.erase(m)
			state.erase(m)
	for m in [main.me, main.foe]:
		if m == null or not is_instance_valid(m):
			continue
		if not sprites.has(m):
			sprites[m] = PixelMech.make(m.build_data)
			state[m] = {"hp": m.hp, "flash": 0.0, "step": 0.0, "dir": "se"}
		var st: Dictionary = state[m]
		if m.hp < st.hp - 0.5:  # hit: it flashes
			st.flash = 0.09
		st.hp = m.hp
		st.flash = maxf(0.0, st.flash - dt)
		var v := Vector3(m.linear_velocity.x, 0, m.linear_velocity.z)
		st.step += dt * v.length() * 0.45
		var f: Vector3 = -m.global_transform.basis.z
		if absf(f.x) > absf(f.z) * 1.15 or (absf(f.x) * 1.15 > absf(f.z) and st.dir in ["se", "nw"]):  # (it holds a way a while)
			st.dir = "se" if f.x > 0.0 else "nw"
		else:
			st.dir = "sw" if f.z > 0.0 else "ne"
	_zoom()
	look = look.lerp(_mid(), minf(1.0, dt * 3.0))
	cam2.position = look.round()
	canvas.queue_redraw()


# ── Drawing ──────────────────────────────────────────────────────────────────

func quad(ci: CanvasItem, pts: Array, c: Color) -> void:
	var pv := PackedVector2Array()
	for p in pts:
		pv.append((p as Vector2).round())
	var cs := PackedColorArray()
	for k in pv.size():
		cs.append(c)
	ci.draw_primitive(pv, cs, PackedVector2Array())


func _paint() -> void:
	var ci := canvas
	var view := Rect2(cam2.position - vp.size * 0.5, vp.size)
	ci.draw_rect(view.grow(4), Color(0.12, 0.13, 0.18))
	_floor(ci, view)
	_shadows(ci)
	var things := []  # (drawn back to front)
	for c in main.covers:
		things.append([c[0].x + c[0].z, "pillar", c])
	for m in [main.me, main.foe]:
		if m != null and is_instance_valid(m) and m.visible:
			var p: Vector3 = m.get_global_transform_interpolated().origin
			things.append([p.x + p.z, "mech", m])
	for d in main.debris:
		if is_instance_valid(d) and d is RigidBody3D:
			things.append([d.global_position.x + d.global_position.z, "bit", d])
	things.sort_custom(func(a, b): return a[0] < b[0])
	for t in things:
		match t[1]:
			"pillar":
				_pillar(ci, t[2], view)
			"mech":
				_mech(ci, t[2])
			"bit":
				_debris(ci, t[2])
	_fx(ci)


func _floor(ci: CanvasItem, view: Rect2) -> void:
	var half: float = main.HALF
	var n := int(ceil(half * 2.0 / TILE))
	for i in n:
		for j in n:
			var x := -half + i * TILE
			var z := -half + j * TILE
			var c := iso(Vector3(x + TILE * 0.5, 0, z + TILE * 0.5))
			if not view.grow(40).has_point(c):
				continue
			var col := Color(0.62, 0.66, 0.76) if (i + j) % 2 == 0 else Color(0.58, 0.62, 0.72)
			quad(ci, [iso(Vector3(x, 0, z)), iso(Vector3(x + TILE, 0, z)), iso(Vector3(x + TILE, 0, z + TILE)), iso(Vector3(x, 0, z + TILE))], col)
			var h := (i * 73 + j * 151) % 7  # a few marks on it
			var s := iso_r(Vector3(x + 1.0 + h * 0.6, 0, z + 2.0 + (h * 3 % 5) * 0.7))
			ci.draw_rect(Rect2(s, Vector2(2, 1)), col.darkened(0.1))
			ci.draw_line(iso_r(Vector3(x, 0, z)), iso_r(Vector3(x + TILE, 0, z)), col.lightened(0.08))
	# the low wall round it (the far sides; the near ones are drawn the same, low)
	var wall := Color(0.75, 0.55, 0.2)
	for side in 4:
		var a: Vector3
		var b2: Vector3
		match side:
			0:
				a = Vector3(-half, 0, -half)
				b2 = Vector3(half, 0, -half)
			1:
				a = Vector3(-half, 0, -half)
				b2 = Vector3(-half, 0, half)
			2:
				a = Vector3(-half, 0, half)
				b2 = Vector3(half, 0, half)
			_:
				a = Vector3(half, 0, -half)
				b2 = Vector3(half, 0, half)
		var up := Vector3(0, 1.2, 0)
		quad(ci, [iso(a), iso(b2), iso(b2 + up), iso(a + up)], wall.darkened(0.25 if side < 2 else 0.0))
		ci.draw_line(iso_r(a + up), iso_r(b2 + up), wall.lightened(0.3))


func _shadows(ci: CanvasItem) -> void:
	var sh := Color(0.1, 0.12, 0.2, 0.28)
	for c in main.covers:  # long shadows off to the right
		var p: Vector3 = c[0]
		var h: float = c[1]
		var ht := 5.0 if h < 1.5 else 14.0
		var off := Vector3(0.45, 0, -0.2) * ht
		quad(ci, [iso(p + Vector3(h, 0, -h)), iso(p + Vector3(h, 0, -h) + off), iso(p + Vector3(h, 0, h) + off), iso(p + Vector3(h, 0, h))], sh)
	for m in [main.me, main.foe]:
		if m != null and is_instance_valid(m) and m.visible:
			var p: Vector3 = m.get_global_transform_interpolated().origin
			var c := iso_r(Vector3(p.x, 0, p.z))
			var r := 9.0 - clampf(p.y, 0.0, 10.0) * 0.4
			ci.draw_rect(Rect2(c + Vector2(-r, -2), Vector2(r * 2, 4)), sh)
			ci.draw_rect(Rect2(c + Vector2(-r + 2, -3), Vector2(r * 2 - 4, 6)), sh)
	for s in main.shots:  # a dot under each shot (how high it is)
		ci.draw_rect(Rect2(iso_r(Vector3(s.pos.x, 0, s.pos.z)), Vector2(1, 1)), Color(0.1, 0.12, 0.2, 0.5))


func _pillar(ci: CanvasItem, c: Array, view: Rect2) -> void:
	var p: Vector3 = c[0]
	var h: float = c[1]
	var ht := 5.0 if h < 1.5 else 14.0
	if not view.grow(120).has_point(iso(p)):
		return
	var up := Vector3(0, ht, 0)
	var w := p + Vector3(-h, 0, h)
	var s := p + Vector3(h, 0, h)
	var e := p + Vector3(h, 0, -h)
	var n := p + Vector3(-h, 0, -h)
	var stone := Color(0.55, 0.57, 0.66)
	quad(ci, [iso(w), iso(s), iso(s + up), iso(w + up)], stone)
	quad(ci, [iso(s), iso(e), iso(e + up), iso(s + up)], stone.darkened(0.3))
	for k in range(1, int(ht / 3.0) + 1):  # seams
		var y := Vector3(0, k * 3.0, 0)
		if y.y < ht - 0.5:
			ci.draw_line(iso_r(w + y), iso_r(s + y), stone.darkened(0.15))
			ci.draw_line(iso_r(s + y), iso_r(e + y), stone.darkened(0.42))
	ci.draw_line(iso_r(s), iso_r(s + up), stone.lightened(0.25))  # the near edge, catching the light
	var cap := Color(0.85, 0.35, 0.25)
	var g := 0.25
	var cu := Vector3(0, ht + 0.45, 0)
	var w2 := p + Vector3(-h - g, 0, h + g)
	var s2 := p + Vector3(h + g, 0, h + g)
	var e2 := p + Vector3(h + g, 0, -h - g)
	var n2 := p + Vector3(-h - g, 0, -h - g)
	quad(ci, [iso(w2 + up), iso(s2 + up), iso(s2 + cu), iso(w2 + cu)], cap.darkened(0.15))
	quad(ci, [iso(s2 + up), iso(e2 + up), iso(e2 + cu), iso(s2 + cu)], cap.darkened(0.4))
	quad(ci, [iso(n2 + cu), iso(e2 + cu), iso(s2 + cu), iso(w2 + cu)], cap.lightened(0.12))
	var outline := [iso_r(n2 + cu), iso_r(e2 + cu), iso_r(e2 + up), iso_r(e + up), iso_r(e), iso_r(s), iso_r(w), iso_r(w + up), iso_r(w2 + up), iso_r(w2 + cu), iso_r(n2 + cu)]
	for k in outline.size() - 1:
		ci.draw_line(outline[k], outline[k + 1], INK)


func _mech(ci: CanvasItem, m) -> void:
	if not sprites.has(m):
		return
	var st: Dictionary = state[m]
	var p: Vector3 = m.get_global_transform_interpolated().origin
	var moving: bool = Vector2(m.linear_velocity.x, m.linear_velocity.z).length() > 1.5 and not m.flying
	var f := 0 if not moving else 1 + int(st.step) % 2
	var key: String = st.dir + ("_w" if st.flash > 0.0 else "")
	var tex: Texture2D = sprites[m][key][f]
	var at := iso_r(p) - Vector2(PixelMech.FOOT)
	ci.draw_texture(tex, at)
	if m.thrust > 0.6 or m.flare > 0.0:  # the thrusters going: flames under it
		var foot := iso_r(p)
		var n := 2 + int(m.flare * 4.0) + (randi() % 3)
		for k in [-4, 3]:
			ci.draw_rect(Rect2(foot + Vector2(k, 1), Vector2(2, n)), m.cols[2])
			ci.draw_rect(Rect2(foot + Vector2(k, 1), Vector2(2, maxi(1, n - 2))), Color(1, 1, 0.85))
	for g in m.guns:  # a laser charging: a ball of light growing at its muzzle
		var left: float = g.get("charging", 0.0)
		if left > 0.0 and is_instance_valid(g.muzzle):
			var k: float = 1.0 - left / m.LASER_CHARGE
			var c := iso_r(g.muzzle.global_position)
			var r := roundf(1.0 + k * 4.0)
			ci.draw_circle(c, r + 1, Color(m.cols[2], 0.5))
			ci.draw_circle(c, r, m.cols[2].lightened(0.3))
			ci.draw_circle(c, maxf(1.0, r - 2), Color(1, 1, 1))


func _debris(ci: CanvasItem, d) -> void:
	if not d.has_meta("pcol"):
		var col := Color(0.6, 0.6, 0.65)
		for mi in d.find_children("*", "MeshInstance3D", true, false):
			var mat = mi.material_override
			if mat is ShaderMaterial:
				col = mat.get_shader_parameter("base")
			elif mat is StandardMaterial3D:
				col = mat.albedo_color
			break
		d.set_meta("pcol", col)
	var c := iso_r(d.global_position)
	var col2: Color = d.get_meta("pcol")
	ci.draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), INK)
	ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), col2)


func _fx(ci: CanvasItem) -> void:
	for a in main.arcs:  # a blade's sweep
		var mi: MeshInstance3D = a[0]
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var col: Color = a[1].albedo_color
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var gt := mi.global_transform
		for k in range(0, verts.size() - 2, 3):
			quad(ci, [iso(gt * verts[k]), iso(gt * verts[k + 1]), iso(gt * verts[k + 2])], col)
	for b in main.beams:  # lasers
		var mi: MeshInstance3D = b[0]
		if not is_instance_valid(mi):
			continue
		var len: float = (mi.mesh as BoxMesh).size.z
		var z := mi.global_transform.basis.z * len * 0.5
		var a1 := iso_r(mi.global_position + z)
		var a2 := iso_r(mi.global_position - z)
		var col: Color = (mi.material_override as StandardMaterial3D).albedo_color if mi.material_override is StandardMaterial3D else Color(1, 1, 1)
		ci.draw_line(a1, a2, Color(col, 0.55), 5.0)
		ci.draw_line(a1, a2, col, 3.0)
		ci.draw_line(a1, a2, Color(1, 1, 1), 1.0)
	var alive := {}
	for s in main.shots:
		var col: Color = s.owner.cols[2] if is_instance_valid(s.owner) else Color(1, 1, 1)
		var c := iso_r(s.pos)
		match s.def.kind:
			"missile":
				var id: int = s.node.get_instance_id()
				alive[id] = true
				var tr: Array = trails.get(id, [])
				tr.append(c)
				if tr.size() > 12:
					tr.pop_front()
				trails[id] = tr
				for k in tr.size():
					var fade := float(k) / tr.size()
					ci.draw_rect(Rect2(tr[k], Vector2(2, 2)), Color(0.85, 0.85, 0.9, fade * 0.6))
				ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), INK)
				ci.draw_rect(Rect2(c, Vector2(2, 2)), Color(1, 1, 1))
				ci.draw_rect(Rect2(c, Vector2(1, 1)), Color(1.0, 0.6, 0.2))
			"cannon":
				ci.draw_rect(Rect2(c - Vector2(2, 2), Vector2(5, 5)), INK)
				ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), Color(1.0, 0.75, 0.35))
				ci.draw_rect(Rect2(c, Vector2(1, 1)), Color(1, 1, 0.9))
			"wave":  # a slash of energy, wide across the way it's going
				var across := Vector3(-s.vel.z, 0, s.vel.x).normalized() * 1.3
				ci.draw_line(iso_r(s.pos - across), iso_r(s.pos + across), col, 3.0)
				ci.draw_line(iso_r(s.pos - across * 0.7), iso_r(s.pos + across * 0.7), Color(1, 1, 1), 1.0)
			_:  # a round: a streak of light
				var tail := iso_r(s.pos - s.vel.normalized() * 1.4)
				ci.draw_line(tail, c, col, 2.0)
				ci.draw_rect(Rect2(c, Vector2(1, 1)), Color(1, 1, 1))
	for id in trails.keys():
		if not alive.has(id):
			trails.erase(id)
	for b in main.bits:
		var mi: MeshInstance3D = b[0]
		if not is_instance_valid(mi):
			continue
		var c := iso_r(mi.position)
		if b[3] > 0.0:  # a flash: rings of light
			var r := roundf(mi.scale.x * A * 0.55)
			var col := Color(1.0, 0.8, 0.4)
			if mi.material_override is StandardMaterial3D:
				col = mi.material_override.albedo_color
			ci.draw_circle(c, r + 1, Color(INK, 0.4))
			ci.draw_circle(c, r, Color(col, 1.0))
			ci.draw_circle(c, maxf(1.0, roundf(r * 0.55)), Color(1, 1, 0.9))
		else:  # a spark
			var col2 := Color(1, 1, 1)
			if mi.material_override is StandardMaterial3D:
				col2 = mi.material_override.albedo_color
			ci.draw_rect(Rect2(c, Vector2(1, 1) * (2 if b[2] > 0.4 else 1)), col2)
