extends RigidBody3D
## A mech: a physical body (kept upright; it turns to face its enemy) built
## from its parts - legs, a core, a head, a gun in each hand, maybe something
## on the shoulder - all drawn as big angular flat-coloured shapes. In a fight
## it drives itself: keeps to the range its guns like, circles, (on skates)
## dashes aside, and fires whatever's ready.

const Data = preload("res://scripts/data.gd")

var build_data: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var alive := true
var target  # the other mech
var arena  # (main: for shots)
var visual: Node3D
var guns: Array = []  # {slot, def, cd, left (in the burst), muzzle}
var leg_pivots: Array = []  # (skating legs: they stride)
var glows: Array = []  # (thrusters, flames: they flicker)
var flames: Array = []
var strafe := 1.0
var hiding := false  # (behind cover)
var hide_at := Vector3.INF
var cover_t := 0.0
var strafe_t := 0.0
var dash_t := 2.0
var phase := 0.0
var aim_k := 1.0
var rng_phase := 0.0
const LASER_CHARGE := 0.65  # (how long a laser charges before it fires)
var energy := 100.0
var max_energy := 100.0
var flying := false
var alt_want := 6.0
var fly_t := 3.0
var dash_cd := 0.0
var thrust := 0.3  # (the flames: how hard the thrusters are going)
var flare := 0.0  # (a dash: a burst of flame)
var cols: Array = []
var _mats := {}
var rng := RandomNumberGenerator.new()


func setup(b: Dictionary, seed_value: int) -> void:
	build_data = b
	rng.seed = seed_value
	var legs: Dictionary = Data.LEGS[b.legs]
	var core: Dictionary = Data.CORES[b.core]
	max_hp = (core.hp * Data.PLATING[b.get("plating", "block")].armour + legs.armour) * 2.5  # (long enough to watch)
	hp = max_hp
	aim_k = Data.HEADS[b.head].aim
	rng_phase = rng.randf() * 7.0
	max_energy = Data.ENERGY[b.core]
	energy = max_energy
	mass = 40.0 * legs.mass * core.mass
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	angular_damp = 4.0
	linear_damp = 0.4
	var mat := PhysicsMaterial.new()
	mat.friction = 1.0 if b.legs == "tread" else 0.15
	physics_material_override = mat
	var sch: Array = Data.SCHEMES[int(b.scheme) % Data.SCHEMES.size()]
	cols = [Color(sch[0]), Color(sch[1]), Color(sch[2])]
	visual = Node3D.new()
	visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (posed every frame, not on the physics steps)
	add_child(visual)
	var hip := _build_legs(b.legs)
	var top := _build_core(b, hip)
	var cs := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = Vector3(core.w + 0.4, top, 1.3)
	cs.shape = shp
	cs.position = Vector3(0, top * 0.5, 0)
	add_child(cs)


# ── Its shape ────────────────────────────────────────────────────────────────

const METAL = preload("res://scripts/metal.gdshader")


## Painted metal for the parts (a sheen, faint wear, darker underneath); the
## glowing bits: flat light.
func _mat(c: Color, glow := false) -> Material:
	var key := c.to_html() + ("g" if glow else "")
	if not _mats.has(key):
		if glow:
			var g := StandardMaterial3D.new()
			g.albedo_color = c
			g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mats[key] = g
		else:
			var m := ShaderMaterial.new()
			m.shader = METAL
			m.set_shader_parameter("base", c)
			var dark := c.get_luminance() < 0.3  # (the dark frame and guns: more bare metal)
			m.set_shader_parameter("metal", 0.75 if dark else 0.45)
			m.set_shader_parameter("rough", 0.42 if dark else 0.5)
			_mats[key] = m
	return _mats[key]


func box(parent: Node3D, size: Vector3, at: Vector3, c: Color, rot := Vector3.ZERO, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, glow)
	if glow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func wedge(parent: Node3D, size: Vector3, at: Vector3, c: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = _mat(c)
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func cyl(parent: Node3D, r: float, h: float, at: Vector3, c: Color, rot := Vector3.ZERO, glow := false, segs := 4) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(c, glow)
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## A lofted solid: a polygon at the bottom (y0) to another at the top (y1),
## each a ring of (x, z) points, the same count - flat-faced, so a chest can
## narrow to the waist, come to a point at the front, flare at the shoulders.
func loft(parent: Node3D, low: Array, high: Array, y0: float, y1: float, c: Color, at := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := low.size()
	var a := []
	var b := []
	for i in n:
		a.append(Vector3(low[i].x, y0, low[i].y))
		b.append(Vector3(high[i].x, y1, high[i].y))
	var tri := func(p0: Vector3, p1: Vector3, p2: Vector3):
		var nn := (p1 - p0).cross(p2 - p0).normalized()
		for p in [p0, p1, p2]:
			st.set_normal(nn)
			st.add_vertex(p)
	for i in n:
		var j := (i + 1) % n
		tri.call(a[i], b[i], b[j])
		tri.call(a[i], b[j], a[j])
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for i in n:
		ca += a[i] / n
		cb += b[i] / n
	for i in n:  # the caps
		var j := (i + 1) % n
		tri.call(ca, a[j], a[i])
		tri.call(cb, b[i], b[j])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(c)  # (drawn both sides: whichever way round the points went)
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func ring(pts: Array, sx: float, sz: float) -> Array:
	var out := []
	for p in pts:
		out.append(Vector2(p.x * sx, p.y * sz))
	return out


## A joint: a small diamond connecting two parts (an octahedron - angular).
func joint(parent: Node3D, r: float, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 4
	sm.rings = 2
	mi.mesh = sm
	mi.material_override = _mat(Color(0.28, 0.28, 0.33))
	mi.position = at
	mi.rotation.y = PI * 0.25
	parent.add_child(mi)
	return mi


## A pyramid (four-sided): thrusters, and the fire out of them.
func pyr(parent: Node3D, r: float, h: float, at: Vector3, c: Color, rot := Vector3.ZERO, glow := false, tip_up := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0 if tip_up else r
	cm.bottom_radius = r if tip_up else 0.0
	cm.height = h
	cm.radial_segments = 4
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(c, glow)
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## A thruster: a pyramid nozzle pointing back (along +z, tipped by tilt), fire
## coming out of it.
func thruster(parent: Node3D, at: Vector3, size: float, tilt: float) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation = Vector3(PI * 0.5 + tilt, 0, 0)  # (its axis: back, and down by tilt)
	parent.add_child(holder)
	pyr(holder, size * 0.5, size, Vector3(0, size * 0.1, 0), Color(0.25, 0.25, 0.3), Vector3.ZERO, false, false)  # the nozzle, wide end out the back
	var fire := Node3D.new()
	fire.position = Vector3(0, size * 0.6, 0)
	holder.add_child(fire)
	pyr(fire, size * 0.42, size * 1.4, Vector3(0, size * 0.7, 0), Color(1.0, 0.55, 0.15), Vector3.ZERO, true)
	pyr(fire, size * 0.25, size * 0.9, Vector3(0, size * 0.45, 0), Color(1.0, 0.95, 0.6), Vector3.ZERO, true)
	flames.append(fire)


## The legs (or treads, or a hover skirt); where the core sits on them.
func _build_legs(kind: String) -> float:
	var a: Color = cols[0]
	var b: Color = cols[1]
	var dark := Color(0.16, 0.16, 0.2)
	match kind:
		"skate":
			box(visual, Vector3(0.9, 0.35, 0.6), Vector3(0, 1.65, 0), b)  # hips
			for side in [-1, 1]:
				var hipj := Node3D.new()
				hipj.position = Vector3(0.38 * side, 1.55, 0)
				visual.add_child(hipj)
				var thigh := MeshInstance3D.new()  # the thigh: a squared-off taper
				var tm := CylinderMesh.new()
				tm.top_radius = 0.3
				tm.bottom_radius = 0.22
				tm.height = 0.8
				tm.radial_segments = 4
				tm.rings = 1
				thigh.mesh = tm
				thigh.material_override = _mat(a)
				thigh.position = Vector3(0, -0.4, 0)
				thigh.rotation.y = PI * 0.25
				hipj.add_child(thigh)
				joint(hipj, 0.2, Vector3.ZERO)  # the hip joint
				var knee := Node3D.new()
				knee.position = Vector3(0, -0.8, 0)
				hipj.add_child(knee)
				joint(knee, 0.18, Vector3.ZERO)  # the knee
				box(hipj, Vector3(0.36, 0.5, 0.1), Vector3(0, -0.35, -0.27), a.lightened(0.05), Vector3(-0.15, 0, 0))  # a thigh plate, angled
				pyr(knee, 0.2, 0.35, Vector3(0, 0.05, -0.22), b, Vector3(-PI * 0.5, PI * 0.25, 0))  # the knee guard, pointing forward
				box(knee, Vector3(0.3, 0.55, 0.08), Vector3(0, -0.35, -0.2), b.darkened(0.1), Vector3(0.18, 0, 0))  # a shin plate
				var shin := MeshInstance3D.new()  # the shin: slimming down to a narrow tip (no foot - they skate on it)
				var sm := CylinderMesh.new()
				sm.top_radius = 0.27
				sm.bottom_radius = 0.07
				sm.height = 0.95
				sm.radial_segments = 4
				sm.rings = 1
				shin.mesh = sm
				shin.material_override = _mat(a.darkened(0.08))
				shin.position = Vector3(0, -0.47, 0)
				shin.rotation.y = PI * 0.25
				knee.add_child(shin)
				box(knee, Vector3(0.3, 0.22, 0.2), Vector3(0, -0.1, 0.25), b)  # the thruster mount
				thruster(knee, Vector3(0, -0.15, 0.36), 0.3, 0.6)
				leg_pivots.append([hipj, knee, side])
			return 1.8
		"tread":
			box(visual, Vector3(1.3, 0.6, 1.5), Vector3(0, 0.85, 0), b)  # the hull
			for side in [-1, 1]:
				box(visual, Vector3(0.45, 0.75, 2.1), Vector3(0.85 * side, 0.42, 0), dark)  # the treads
				for k in 3:
					cyl(visual, 0.26, 0.47, Vector3(0.85 * side, 0.36, -0.65 + k * 0.65), Color(0.32, 0.32, 0.36), Vector3(0, 0, PI * 0.5), false, 6)
				box(visual, Vector3(0.5, 0.12, 2.15), Vector3(0.85 * side, 0.85, 0), a)  # the track guards
			return 1.15
		_:  # a hover skirt on thrusters
			box(visual, Vector3(1.6, 0.45, 1.7), Vector3(0, 0.8, 0), b)
			wedge(visual, Vector3(1.8, 0.4, 1.8), Vector3(0, 0.45, 0), a, Vector3(PI, 0, 0))
			for k in 3:
				var g := cyl(visual, 0.22, 0.08, Vector3(-0.55 + k * 0.55, 0.22, 0.1 * (k % 2)), cols[2], Vector3.ZERO, true, 6)
				glows.append(g)
			return 1.05


## The core, shoulders, arms with their guns, the head, anything on the
## shoulder; how tall it all is.
func _build_core(b: Dictionary, hip: float) -> float:
	var core: Dictionary = Data.CORES[b.core]
	var w: float = core.w
	var h: float = core.h
	var a: Color = cols[0]
	var c2: Color = cols[1]
	var cy := hip + h * 0.5
	# the frame (its size from the core) - tapering to the waist - and the
	# plating over it: broad at the shoulders, narrow at the waist, the
	# front angled out to a ridge or a point (never a plain box)
	var frame_c := Color(0.22, 0.22, 0.27)
	var hw := w * 0.5
	var y0 := cy - h * 0.5
	var y1 := cy + h * 0.5
	var oct := [Vector2(-hw, 0.4), Vector2(-hw, -0.15), Vector2(-hw * 0.55, -0.45), Vector2(hw * 0.55, -0.45), Vector2(hw, -0.15), Vector2(hw, 0.4), Vector2(hw * 0.5, 0.5), Vector2(-hw * 0.5, 0.5)]
	loft(visual, ring(oct, 0.5, 0.75), ring(oct, 0.8, 0.85), y0, y1 - 0.05, frame_c)  # the frame
	match b.get("plating", "block"):
		"bare":  # a few angled plates, the frame showing between
			loft(visual, ring(oct, 0.6, 0.9), ring(oct, 0.78, 1.0), cy + h * 0.05, y1 - 0.08, a)  # a breastplate
			for side in [-1, 1]:
				box(visual, Vector3(w * 0.18, 0.08, 0.86), Vector3(w * 0.22 * side, cy - h * 0.22, 0), c2, Vector3(0, 0, 0.25 * side))  # ribs
			box(visual, Vector3(w * 0.25, 0.1, 0.1), Vector3(0, cy - h * 0.05, -0.47), cols[2], Vector3.ZERO, true)
		"faceted":  # a chevron chest: the front comes to a point, wide at the shoulders
			var chev := [Vector2(-hw, 0.45), Vector2(-hw * 1.05, -0.05), Vector2(-hw * 0.45, -0.45), Vector2(0, -0.78), Vector2(hw * 0.45, -0.45), Vector2(hw * 1.05, -0.05), Vector2(hw, 0.45), Vector2(0, 0.55)]
			loft(visual, ring(chev, 0.62, 0.8), chev, y0 + h * 0.15, y1, a)  # the chest: flaring out to the top
			loft(visual, ring(chev, 0.5, 0.55), ring(chev, 0.62, 0.65), y0 + h * 0.45, y1 - 0.02, c2, Vector3(0, 0.0, -0.12))  # the front plate, on the point
			box(visual, Vector3(w * 0.22, 0.08, 0.1), Vector3(0, cy - h * 0.18, -0.66), cols[2], Vector3(0.3, 0, 0), true)  # a vent below the point
			for side in [-1, 1]:  # the collar plates, sloping up to the neck
				box(visual, Vector3(hw * 0.75, 0.14, 0.6), Vector3(hw * 0.42 * side, y1 + 0.02, -0.05), c2, Vector3(0, 0, -0.32 * side))
		_:  # block: a tapered slab, wider at the top
			var slab := [Vector2(-hw, 0.5), Vector2(-hw, -0.5), Vector2(hw, -0.5), Vector2(hw, 0.5)]
			loft(visual, ring(slab, 0.72, 0.85), slab, y0 + h * 0.1, y1, a)
			box(visual, Vector3(w * 0.55, h * 0.4, 0.12), Vector3(0, cy + h * 0.15, -0.5), c2, Vector3(-0.12, 0, 0))  # a chest plate, leaning
			box(visual, Vector3(w * 0.3, 0.12, 0.14), Vector3(0, cy - h * 0.2, -0.46), cols[2], Vector3.ZERO, true)  # a vent glowing
			if b.core == "heavy":
				box(visual, Vector3(w + 0.2, 0.3, 1.1), Vector3(0, cy + h * 0.45, 0), c2)
	# a narrow waist under it (a waist of plates, not a block)
	var waist := [Vector2(-0.3, 0.3), Vector2(-0.38, 0), Vector2(-0.3, -0.32), Vector2(0.3, -0.32), Vector2(0.38, 0), Vector2(0.3, 0.3)]
	loft(visual, ring(waist, 1.0, 1.0), ring(waist, 1.25, 1.2), y0 - 0.32, y0 + h * 0.15, frame_c.lightened(0.1))
	if b.legs == "skate":  # skirt armour: a front plate and side plates, angled out
		box(visual, Vector3(0.6, 0.55, 0.1), Vector3(0, y0 - 0.28, -0.42), c2, Vector3(0.3, 0, 0))
		for side in [-1, 1]:
			box(visual, Vector3(0.1, 0.55, 0.55), Vector3(0.48 * side, y0 - 0.26, 0), c2.darkened(0.08), Vector3(0, 0, 0.3 * side))

	# the thrusters on its back
	box(visual, Vector3(w * 0.7, h * 0.5, 0.3), Vector3(0, cy + h * 0.1, 0.62), c2)  # the backpack
	for side in [-1, 1]:
		thruster(visual, Vector3(w * 0.22 * side, cy + h * 0.05, 0.85), 0.45, 0.35)
	# shoulders and arms
	var frame: String = b.get("arms", "block")
	var hands := []
	for side in [-1, 1]:
		var sx: float = (w * 0.5 + 0.32) * side
		var hand := Vector3(sx, cy - 0.45, -0.35)
		match frame:
			"swept":  # shoulders angled up and out, the arms angling down and out
				box(visual, Vector3(0.5, 0.45, 0.7), Vector3(sx, cy + h * 0.28, 0), c2.darkened(0.1))  # the joint
				box(visual, Vector3(0.85, 0.22, 0.8), Vector3(sx + 0.18 * side, cy + h * 0.45, 0), c2, Vector3(0, 0, 0.5 * side))  # the swept plate
				box(visual, Vector3(0.55, 0.16, 0.6), Vector3(sx + 0.38 * side, cy + h * 0.62, 0), a, Vector3(0, 0, 0.75 * side))  # its upper edge
				box(visual, Vector3(0.3, 0.72, 0.32), Vector3(sx + 0.17 * side, cy - 0.12, 0), a.darkened(0.12), Vector3(0, 0, 0.35 * side))  # upper arm, slanting out
				hand = Vector3(sx + 0.36 * side, cy - 0.5, -0.35)
				box(visual, Vector3(0.38, 0.36, 0.72), hand + Vector3(0, 0, 0.1), a, Vector3(0.1, 0, 0.15 * side))  # forearm
				wedge(visual, Vector3(0.38, 0.3, 0.5), hand + Vector3(0.18 * side, 0.05, 0.15), c2, Vector3(0, 0, -PI * 0.5 * side))  # a fin on the forearm
			"layered":  # stacked angled plates over the shoulder
				box(visual, Vector3(0.5, 0.45, 0.7), Vector3(sx, cy + h * 0.28, 0), a.darkened(0.1))
				for k in 3:
					box(visual, Vector3(0.75 - k * 0.12, 0.14, 0.85 - k * 0.1), Vector3(sx + (0.1 + k * 0.08) * side, cy + h * 0.42 - k * 0.2, 0), c2 if k % 2 == 0 else a, Vector3(0, 0, (0.35 + k * 0.12) * side))
				box(visual, Vector3(0.32, 0.65, 0.34), Vector3(sx, cy - 0.12, 0), a.darkened(0.12))
				box(visual, Vector3(0.4, 0.4, 0.7), hand + Vector3(0, 0, 0.1), a)
			_:  # block: square shoulders, arms straight down
				box(visual, Vector3(0.6, 0.5, 0.75), Vector3(sx, cy + h * 0.32, 0), c2)  # the shoulder block
				box(visual, Vector3(0.32, 0.65, 0.34), Vector3(sx, cy - 0.12, 0), a.darkened(0.12))  # upper arm
				box(visual, Vector3(0.38, 0.38, 0.7), hand + Vector3(0, 0, 0.1), a)  # forearm (forward)
		joint(visual, 0.22, Vector3((w * 0.5 + 0.04) * side, cy + h * 0.28, 0))  # the shoulder joint
		joint(visual, 0.18, Vector3(hand.x, cy - 0.45, 0.05))  # the elbow
		var slot := "right" if side > 0 else "left"
		if b.right == "halberd" or b.left == "halberd":  # (two hands on it, whichever was picked)
			hands.append(hand)
		else:
			_gun(slot, b[slot], hand + Vector3(0, -0.05, -0.45))
	if hands.size() == 2:  # the halberd, two-handed: held across the body in front of the chest
		_halberd((hands[0] + hands[1]) * 0.5 + Vector3(0, 0.25, -0.5))
	# the head
	var hy := cy + h * 0.5 + 0.3
	box(visual, Vector3(0.35, 0.2, 0.35), Vector3(0, hy - 0.15, 0), Color(0.2, 0.2, 0.24))  # neck
	match b.head:
		"visor":
			box(visual, Vector3(0.55, 0.45, 0.55), Vector3(0, hy + 0.1, 0), a)
			_eyes(b, Vector3(0, hy + 0.12, -0.28), 0.5, 0.0)
		"crest":
			box(visual, Vector3(0.5, 0.45, 0.55), Vector3(0, hy + 0.1, 0), a)
			wedge(visual, Vector3(0.08, 0.6, 0.45), Vector3(0, hy + 0.55, 0.05), c2)  # the crest blade
			_eyes(b, Vector3(0, hy + 0.12, -0.28), 0.46, 0.0)
		"wedge":  # a slanted, angular face
			box(visual, Vector3(0.55, 0.42, 0.45), Vector3(0, hy + 0.08, 0.08), a)
			wedge(visual, Vector3(0.55, 0.42, 0.3), Vector3(0, hy + 0.08, -0.28), a.darkened(0.1), Vector3(-PI * 0.5, 0, 0))
			_eyes(b, Vector3(0, hy + 0.06, -0.32), 0.46, 0.45)
			box(visual, Vector3(0.1, 0.32, 0.5), Vector3(0, hy + 0.38, 0.05), c2)  # a ridge over the top
		_:  # the dome: faceted - six-sided, a bevelled top
			cyl(visual, 0.34, 0.34, Vector3(0, hy + 0.02, 0), a, Vector3(0, PI / 6.0, 0))
			var top := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.18
			cm.bottom_radius = 0.34
			cm.height = 0.22
			cm.radial_segments = 6
			cm.rings = 1
			top.mesh = cm
			top.material_override = _mat(a)
			top.position = Vector3(0, hy + 0.3, 0)
			top.rotation.y = PI / 6.0
			visual.add_child(top)
			_eyes(b, Vector3(0, hy + 0.06, -0.3), 0.4, 0.0)
	# on the shoulder
	var sh: Dictionary = Data.SHOULDER[b.shoulder]
	var top := hy + 0.6
	if sh.kind != "none":
		var at := Vector3(w * 0.5 + 0.32, cy + h * 0.32 + 0.45, 0.1)
		var muzzle := Node3D.new()
		visual.add_child(muzzle)
		if b.shoulder == "missiles":
			box(visual, Vector3(0.65, 0.5, 0.8), at, c2)
			for k in 4:
				box(visual, Vector3(0.14, 0.14, 0.05), at + Vector3(-0.15 + (k % 2) * 0.3, -0.1 + (k / 2) * 0.2, -0.42), Color(0.1, 0.1, 0.12))
			muzzle.position = at + Vector3(0, 0, -0.5)
		else:
			box(visual, Vector3(0.45, 0.4, 0.7), at, c2)
			cyl(visual, 0.12, 1.8, at + Vector3(0, 0.05, -1.0), Color(0.25, 0.25, 0.3), Vector3(PI * 0.5, 0, 0))
			muzzle.position = at + Vector3(0, 0.05, -1.9)
		guns.append({"slot": "shoulder", "def": sh, "cd": rng.randf_range(1.0, 2.5), "left": sh.get("salvo", 1), "muzzle": muzzle})
		top = maxf(top, at.y + 0.3)
	return top


## Its eyes on the face (centre c, the face this wide, leaning back by tilt).
func _eyes(b: Dictionary, c: Vector3, fw: float, tilt: float) -> void:
	var glow: Color = cols[2]
	var dark := Color(0.08, 0.08, 0.1)
	var rot := Vector3(tilt, 0, 0)
	var face := Node3D.new()  # (everything on the face leans with it)
	face.position = c
	face.rotation = rot
	visual.add_child(face)
	match b.get("eyes", "bar"):
		"mono":  # one eye in the middle, in a dark track it could slide along
			box(face, Vector3(fw * 0.85, 0.13, 0.04), Vector3(0, 0, 0.01), dark)
			cyl(face, 0.085, 0.06, Vector3(0, 0, -0.02), glow, Vector3(PI * 0.5, 0, 0), true, 6)
		"twin":  # two angular eyes under hard brows
			for side in [-1, 1]:
				box(face, Vector3(0.13, 0.06, 0.05), Vector3(fw * 0.22 * side, -0.01, -0.01), glow, Vector3(0, 0, -0.3 * side), true)
				box(face, Vector3(0.18, 0.05, 0.08), Vector3(fw * 0.22 * side, 0.07, -0.02), dark, Vector3(0, 0, 0.45 * side))  # the brow
			box(face, Vector3(0.06, 0.12, 0.06), Vector3(0, 0.08, -0.02), dark)  # between them
		"cluster":  # a big eye one side, three small the other
			cyl(face, 0.08, 0.05, Vector3(-fw * 0.2, 0, -0.01), glow, Vector3(PI * 0.5, 0, 0), true, 6)
			for k in 3:
				box(face, Vector3(0.05, 0.05, 0.05), Vector3(fw * 0.14 + (k % 2) * 0.08, 0.05 - k * 0.05, -0.01), glow, Vector3.ZERO, true)
		"odd":  # a big eye and a small one
			cyl(face, 0.075, 0.05, Vector3(-fw * 0.2, 0.01, -0.01), glow, Vector3(PI * 0.5, 0, 0), true, 6)
			cyl(face, 0.04, 0.05, Vector3(fw * 0.22, -0.01, -0.01), glow, Vector3(PI * 0.5, 0, 0), true, 6)
		_:  # a visor bar straight across
			box(face, Vector3(fw * 0.92, 0.09, 0.05), Vector3.ZERO, glow, Vector3.ZERO, true)


func _gun(slot: String, id: String, at: Vector3) -> void:
	var d: Dictionary = Data.HAND[id]
	var dark := Color(0.22, 0.22, 0.27)
	if d.kind == "melee":
		_blade(slot, id, at)
		return
	var muzzle := Node3D.new()
	visual.add_child(muzzle)
	match id:
		"rifle":
			box(visual, Vector3(0.18, 0.26, 0.9), at, dark)
			cyl(visual, 0.05, 0.7, at + Vector3(0, 0.04, -0.75), dark, Vector3(PI * 0.5, 0, 0))
			muzzle.position = at + Vector3(0, 0.04, -1.1)
		"mg":
			box(visual, Vector3(0.22, 0.24, 0.7), at, dark)
			cyl(visual, 0.16, 0.18, at + Vector3(0, -0.2, 0.05), cols[1], Vector3(0, 0, PI * 0.5), false, 8)  # the drum
			cyl(visual, 0.07, 0.4, at + Vector3(0, 0.02, -0.55), dark, Vector3(PI * 0.5, 0, 0))
			muzzle.position = at + Vector3(0, 0.02, -0.78)
		_:  # laser
			box(visual, Vector3(0.16, 0.2, 1.3), at + Vector3(0, 0, -0.2), Color(0.85, 0.86, 0.9))
			box(visual, Vector3(0.1, 0.1, 0.12), at + Vector3(0, 0, -0.9), cols[2], Vector3.ZERO, true)
			muzzle.position = at + Vector3(0, 0, -0.98)
	guns.append({"slot": slot, "def": d, "cd": rng.randf_range(0.2, 1.2), "left": d.get("burst", 1), "muzzle": muzzle})


## A sword or a lance in a hand, on a pivot at the hand (it swings, it thrusts).
func _blade(slot: String, id: String, at: Vector3) -> void:
	var piv := Node3D.new()
	piv.position = at + Vector3(0, 0, 0.3)
	visual.add_child(piv)
	var steel := Color(0.85, 0.87, 0.92)
	if id == "sword":
		box(piv, Vector3(0.12, 0.14, 0.4), Vector3(0, 0, 0), Color(0.25, 0.22, 0.2))  # the grip
		box(piv, Vector3(0.5, 0.1, 0.12), Vector3(0, 0, -0.22), cols[1])  # the guard
		box(piv, Vector3(0.1, 0.22, 1.9), Vector3(0, 0, -1.2), steel)  # the blade
		wedge(piv, Vector3(0.1, 0.22, 0.3), Vector3(0, 0, -2.3), steel, Vector3(-PI * 0.5, 0, 0))  # its point
		box(piv, Vector3(0.04, 0.05, 1.8), Vector3(0, 0.06, -1.2), cols[2], Vector3.ZERO, true)  # an edge glowing
	else:  # the lance: a long faceted cone, a guard
		cyl(piv, 0.08, 0.5, Vector3(0, 0, 0.05), Color(0.25, 0.22, 0.2), Vector3(PI * 0.5, 0, 0))
		var guard := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 0.08
		gm.bottom_radius = 0.3
		gm.height = 0.35
		gm.radial_segments = 4
		guard.mesh = gm
		guard.material_override = _mat(cols[1])
		guard.position = Vector3(0, 0, -0.3)
		guard.rotation.x = PI * 0.5
		piv.add_child(guard)
		var shaft := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.0
		sm.bottom_radius = 0.24
		sm.height = 4.8
		sm.radial_segments = 4  # (a tall four-sided pyramid)
		shaft.mesh = sm
		shaft.material_override = _mat(steel)
		shaft.position = Vector3(0, 0, -2.85)
		shaft.rotation.x = -PI * 0.5
		piv.add_child(shaft)
	var rest := 0.75 if id == "sword" else 0.0  # (a sword carried raised; a lance couched level)
	piv.rotation.x = rest
	guns.append({"slot": slot, "def": Data.HAND[id], "cd": rng.randf_range(0.5, 1.2), "left": 1, "muzzle": piv, "pivot": piv, "swing": 0.0, "base": piv.position, "rest": rest})


## The halberd, held in both hands across the body (diagonal, its head up by
## the right shoulder): a long shaft, a broad axe blade one side, a hooked
## spike the other, a spear point on top - and a glowing edge it can fling a
## slash of energy off. It swipes forward and down.
func _halberd(at: Vector3) -> void:
	var piv := Node3D.new()
	piv.position = at
	visual.add_child(piv)
	var steel := Color(0.85, 0.87, 0.92)
	var shaft := Node3D.new()  # (the weapon itself, along its own up)
	shaft.rotation = Vector3(0, 0, -0.75)  # (slanting across the body, the head to the right)
	piv.add_child(shaft)
	cyl(shaft, 0.06, 4.2, Vector3(0, 0.3, 0), Color(0.3, 0.26, 0.22))  # the shaft
	cyl(shaft, 0.09, 0.25, Vector3(0, 2.0, 0), cols[1])  # a collar under the head
	# the axe blade: broad, its edge wider than where it meets the shaft
	var blade := MeshInstance3D.new()
	var bm := ArrayMesh.new()
	var pts := PackedVector3Array([Vector3(0.05, 2.55, 0), Vector3(0.05, 2.05, 0), Vector3(0.75, 1.75, 0), Vector3(0.85, 2.85, 0)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zz in [-0.05, 0.05]:  # (a flat plate, two faces)
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in (tri if zz > 0 else [tri[0], tri[2], tri[1]]):
				st.set_normal(Vector3(0, 0, sign(zz)))
				st.add_vertex(pts[k] + Vector3(0, 0, zz))
	for e in 4:  # its edges
		var p0: Vector3 = pts[e]
		var p1: Vector3 = pts[(e + 1) % 4]
		var n := (p1 - p0).cross(Vector3.FORWARD).normalized()
		for v in [p0 + Vector3(0, 0, -0.05), p1 + Vector3(0, 0, -0.05), p1 + Vector3(0, 0, 0.05), p0 + Vector3(0, 0, -0.05), p1 + Vector3(0, 0, 0.05), p0 + Vector3(0, 0, 0.05)]:
			st.set_normal(n)
			st.add_vertex(v)
	bm = st.commit()
	blade.mesh = bm
	blade.material_override = _mat(steel)
	shaft.add_child(blade)
	box(shaft, Vector3(0.06, 1.05, 0.12), Vector3(0.82, 2.3, 0), cols[2], Vector3(0, 0, 0.09), true)  # the glowing edge
	wedge(shaft, Vector3(0.1, 0.55, 0.1), Vector3(-0.3, 2.35, 0), steel, Vector3(0, 0, PI * 0.5))  # the hooked back spike
	wedge(shaft, Vector3(0.16, 0.7, 0.12), Vector3(0, 3.05, 0), steel)  # the spear point on top
	var tip := Node3D.new()
	tip.position = Vector3(0.8, 2.3, 0)
	shaft.add_child(tip)
	piv.rotation.x = -0.25
	guns.append({"slot": "right", "def": Data.HAND.halberd, "cd": rng.randf_range(0.5, 1.2), "left": 1, "muzzle": tip, "pivot": piv, "swing": 0.0, "base": piv.position, "rest": -0.25})
	guns.append({"slot": "left", "def": Data.WAVE, "cd": rng.randf_range(1.0, 2.0), "left": 1, "muzzle": tip})


# ── In a fight ───────────────────────────────────────────────────────────────

## How far it likes to be: between its guns' ranges.
func liked_range() -> float:
	var r := 0.0
	var n := 0
	var reach := 0.0
	for g in guns:
		if g.def.kind == "melee":
			reach = maxf(reach, g.def.reach)
		else:
			r += g.def.range
			n += 1
	if reach > 0.0 and (n == 0 or energy > max_energy * 0.3):  # (close in to cut them - while there's the energy to)
		return reach * 0.6
	var chip: Dictionary = Data.CHIPS[build_data.get("chip", "skirmish")]
	var k: float = chip.range
	if chip.get("swing", false):  # (skirmish: in close to fire, then back out, in turns)
		k *= 0.55 if fmod(Time.get_ticks_msec() / 1000.0 + rng_phase, 7.0) < 3.0 else 1.25
	if chip.get("cautious", false) and hp < max_hp * 0.5:
		k *= 1.4
	return (r / maxf(1.0, n) * 0.7 if n > 0 else reach * 0.6) * k


func melee_reach() -> float:
	var reach := 0.0
	for g in guns:
		if g.def.kind == "melee":
			reach = maxf(reach, g.def.reach)
	return reach


func think(dt: float) -> void:
	if not alive or target == null or not is_instance_valid(target):
		return
	var legs: Dictionary = Data.LEGS[build_data.legs]
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var fwd := to / maxf(0.01, dist)
	var side := Vector3(-fwd.z, 0, fwd.x)
	var chip: Dictionary = Data.CHIPS[build_data.get("chip", "skirmish")]
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe_t = rng.randf_range(1.2, 3.0) / chip.strafe
		strafe = -strafe if rng.randf() < 0.6 else strafe
	var want: Vector3 = side * strafe * legs.speed * 0.8
	var gap := dist - liked_range()
	want += fwd * clampf(gap * 0.6, -1.0, 1.0) * legs.speed
	# cover: reloading, low, hurt or under fire - get a pillar between them and
	# wait; ready again - slide out (sideways) for a clear shot
	cover_t -= dt
	if cover_t <= 0.0:
		cover_t = 0.5
		var reloading := true
		for g in guns:
			if g.def.kind != "melee" and g.cd < 1.3:
				reloading = false
		var hurt: bool = hp < max_hp * 0.4
		var pressed: bool = arena != null and hp < max_hp * 0.7 and arena.incoming(self)  # (under fire, and it has hurt)
		hiding = (not flying and rng.randf() < chip.get("cover", 0.5)
			and (reloading or energy < max_energy * 0.3 or hurt or pressed))
		hide_at = arena.cover_point(self) if hiding and arena != null else Vector3.INF
		if hide_at == Vector3.INF:
			hiding = false
	if hiding:
		var to_spot := Vector3(hide_at.x - global_position.x, 0, hide_at.z - global_position.z)
		want = to_spot.normalized() * legs.speed * minf(1.0, to_spot.length() / 2.0)
	elif arena != null and arena.blocked(self) and not flying:  # (they're behind something: slide out to see them)
		want = side * strafe * legs.speed + fwd * legs.speed * 0.2
	var p := global_position
	var edge: float = (arena.HALF if arena != null else 21.0) - 4.0
	if absf(p.x) > edge or absf(p.z) > edge:  # (back from the walls)
		want += -Vector3(p.x, 0, p.z).normalized() * legs.speed
	if want.length() > legs.speed:
		want = want.normalized() * legs.speed
	var v := Vector3(linear_velocity.x, 0, linear_velocity.z)
	var push: Vector3 = (want - v) * legs.accel * mass * (0.6 if build_data.legs == "hover" else 1.0) * (0.7 if flying else 1.0)
	apply_central_force(push)
	# energy: charging back (faster on the ground, not while flying)
	var grounded := global_position.y < 0.6
	if not flying:
		energy = minf(max_energy, energy + Data.RECHARGE * (1.3 if grounded else 0.7) * dt)
	# up into the air (skates, hover): while there's energy; down when it's low
	# flying - for a reason: they're behind cover (go over it), something heavy
	# is coming (get up out of it), or they're down on treads (stay above them).
	# Not for a melee charge. Down when the reason's gone or the energy's low.
	fly_t -= dt
	var blocked: bool = arena != null and arena.blocked(self)
	var heavy: bool = arena != null and arena.incoming(self, true)
	var over_tank: bool = target.build_data.get("legs", "") == "tread"
	var closing_in: bool = melee_reach() > 0.0 and liked_range() < 4.0
	var keen: bool = chip.fly > 0.5 and energy > max_energy * 0.45  # (a sky ace: up whenever it can)
	var reason: bool = blocked or heavy or (over_tank and not closing_in and chip.fly > -0.4) or keen
	if legs.fly > 0.0:
		if not flying and reason and energy > max_energy * 0.35 and fly_t <= 0.0:
			flying = true
			fly_t = 2.0  # (stays up at least this long)
			alt_want = (11.0 if blocked else rng.randf_range(4.0, 8.0)) * legs.fly
			apply_central_impulse(Vector3.UP * (8.0 if heavy else 6.0) * mass)
		if flying:
			energy -= Data.COST.fly * dt
			var lift: float = (9.8 + (alt_want - global_position.y) * 3.0 - linear_velocity.y * 2.5) * mass
			apply_central_force(Vector3(0, maxf(0.0, lift), 0))
			if energy < max_energy * 0.15 or (not reason and fly_t <= 0.0):
				flying = false
				fly_t = rng.randf_range(1.0, 2.5)
	elif grounded and (heavy or blocked) and fly_t <= 0.0 and energy > Data.COST.jump * 2.0:  # treads: a hop out of it
		fly_t = rng.randf_range(1.5, 3.0)
		energy -= Data.COST.jump
		apply_central_impulse(Vector3.UP * 6.0 * mass)
	thrust = 1.0 if flying else (0.55 if grounded and v.length() > 3.0 else 0.3)
	# dodging: something of theirs coming at it - a dash aside (or now and then anyway)
	dash_cd = maxf(0.0, dash_cd - dt)
	flare = maxf(0.0, flare - dt)
	if legs.dash and dash_cd <= 0.0 and energy > Data.COST.dash:
		var incoming: bool = arena != null and arena.incoming(self)
		dash_t -= dt
		var charge_in: bool = melee_reach() > 0.0 and liked_range() < 4.0 and dist > melee_reach() * 1.8
		if incoming or dash_t <= 0.0 or charge_in:
			dash_t = rng.randf_range(2.5, 5.0) / chip.dash
			dash_cd = 0.8
			energy -= Data.COST.dash
			flare = 0.3
			var way: Vector3 = fwd if charge_in and not incoming else side * strafe  # (a melee mech: boost straight at them)
			apply_central_impulse((way + Vector3(0, 0.1, 0)) * 10.0 * mass)
	# face them
	var yaw := atan2(-fwd.x, -fwd.z)
	var e := wrapf(yaw - rotation.y, -PI, PI)
	angular_velocity.y = e * 6.0
	# fire what's ready
	for g in guns:
		g.cd -= dt
		if g.get("charging", 0.0) > 0.0:  # a laser charging: it goes off when it's full
			g.charging -= dt
			if g.charging <= 0.0 and is_instance_valid(target):
				arena.fire(self, g)
				g.cd = g.def.cool * rng.randf_range(0.95, 1.15)
			continue
		if g.def.kind == "melee":  # a blade: swing (or charge) when they're in reach
			var reach_now: float = g.def.reach + (2.5 if g.def.get("charge", false) else 0.0)
			if g.cd <= 0.0 and dist < reach_now:
				g.cd = g.def.cool
				g.swing = 0.45
				if g.def.get("charge", false):  # the lance: a boosting lunge first
					apply_central_impulse(fwd * 9.0 * mass)
					flare = 0.4
				arena.melee(self, g)
			continue
		if g.cd <= 0.0 and dist < g.def.range * 1.15:
			if g.def.kind != "missile" and arena.blocked(self):  # (something in the way: hold fire - missiles go over)
				continue
			if g.def.kind == "beam":  # (a laser draws on the energy - and charges first)
				if energy < Data.COST.laser:
					continue
				energy -= Data.COST.laser
				g.charging = LASER_CHARGE
				arena.charge_fx(self, g, LASER_CHARGE)
				continue
			arena.fire(self, g)
			if g.def.has("burst"):
				g.left -= 1
				g.cd = g.def.cool if g.left > 0 else g.def.reload
				if g.left <= 0:
					g.left = g.def.burst
			else:
				g.cd = g.def.cool * rng.randf_range(0.95, 1.15)


func hurt(dmg: float, push: Vector3) -> void:
	if not alive:
		return
	hp -= dmg
	apply_central_impulse(push * mass * 0.1)
	if hp <= 0.0:
		hp = 0.0
		alive = false


func _process(dt: float) -> void:
	if visual == null:
		return
	var speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	phase += dt * (2.0 + speed * 0.8)
	# no running: gliding, one knee held up and the other leg trailing (which
	# one swaps when it changes direction); still, both a little bent; flying,
	# both hanging back
	var gliding := speed > 2.0
	var k := minf(1.0, dt * 6.0)
	for lp in leg_pivots:
		var hip_want := 0.1
		var knee_want := -0.2
		if flying:
			hip_want = -0.35
			knee_want = -0.5
		elif gliding:
			var raised: bool = (lp[2] > 0) == (strafe > 0)
			hip_want = 1.0 if raised else -0.25
			knee_want = -1.4 if raised else -0.1
		lp[0].rotation.x = lerpf(lp[0].rotation.x, hip_want, k)
		lp[1].rotation.x = lerpf(lp[1].rotation.x, knee_want, k)
	# the blades: a slash (raised, then down across), a thrust, a chop
	for g in guns:
		if not g.has("pivot"):
			continue
		g.swing = maxf(0.0, g.swing - dt)
		var u: float = 1.0 - g.swing / 0.45 if g.swing > 0.0 else 1.0  # (0 at the start of it, 1 done)
		var piv: Node3D = g.pivot
		match g.def.name:
			"LANCE":
				piv.position.z = lerpf(piv.position.z, g.base.z + (-0.9 if g.swing > 0.0 and u < 0.5 else 0.0), minf(1.0, dt * 14.0))
			_:
				var want_x: float = g.rest
				if g.swing > 0.0:
					if g.def.name.begins_with("HALBERD"):  # the swipe: the head swept forward and down through them
						want_x = lerpf(g.rest + 0.3, g.rest - 1.3, clampf(u * 1.6, 0.0, 1.0))
					else:  # a sword: raised up and back, then down and forward through them
						want_x = lerpf(g.rest + 0.5, g.rest - 1.5, clampf(u * 1.6, 0.0, 1.0))
				piv.rotation.x = lerpf(piv.rotation.x, want_x, minf(1.0, dt * 18.0))
	# the body leans into where it's going (forward, back, to the side)
	var local := global_transform.basis.inverse() * linear_velocity
	var lean_k: float = {"skate": 0.035, "hover": 0.04, "tread": 0.015}.get(build_data.get("legs", "skate"), 0.03)
	var lean := Vector3(clampf(local.z * lean_k, -0.35, 0.35), 0.0, clampf(-local.x * lean_k, -0.3, 0.3))
	visual.rotation = visual.rotation.lerp(lean, minf(1.0, dt * 5.0))
	var t := Time.get_ticks_msec() / 1000.0
	for g in glows:
		g.scale = Vector3.ONE * (1.0 + 0.15 * sin(t * 30.0 + g.position.x * 5.0))
	if build_data.get("legs", "") == "hover":
		visual.position.y = 0.12 + sin(t * 3.0) * 0.06
	var power := thrust + flare * 3.0
	for f in flames:  # the fire out of the thrusters: as hard as they're going, flickering
		var fl := power * (0.85 + 0.3 * sin(t * 45.0 + f.get_instance_id() % 7))
		f.scale = Vector3(0.6 + power * 0.4, fl, 0.6 + power * 0.4)
