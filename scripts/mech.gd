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
var strafe_t := 0.0
var dash_t := 2.0
var phase := 0.0
var aim_k := 1.0
var cols: Array = []
var _mats := {}
var rng := RandomNumberGenerator.new()


func setup(b: Dictionary, seed_value: int) -> void:
	build_data = b
	rng.seed = seed_value
	var legs: Dictionary = Data.LEGS[b.legs]
	var core: Dictionary = Data.CORES[b.core]
	max_hp = (core.hp + legs.armour) * 2.5  # (long enough to watch)
	hp = max_hp
	aim_k = Data.HEADS[b.head].aim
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

func _mat(c: Color, glow := false) -> StandardMaterial3D:
	var key := c.to_html() + ("g" if glow else "")
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		if glow:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 1.6
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


func box(parent: Node3D, size: Vector3, at: Vector3, c: Color, rot := Vector3.ZERO, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, glow)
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


func cyl(parent: Node3D, r: float, h: float, at: Vector3, c: Color, rot := Vector3.ZERO, glow := false, segs := 6) -> MeshInstance3D:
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
				box(hipj, Vector3(0.36, 0.8, 0.42), Vector3(0, -0.4, 0), a)  # thigh
				var knee := Node3D.new()
				knee.position = Vector3(0, -0.8, 0)
				hipj.add_child(knee)
				box(knee, Vector3(0.44, 0.75, 0.55), Vector3(0, -0.36, 0.05), a.darkened(0.08))  # shin
				box(knee, Vector3(0.3, 0.3, 0.22), Vector3(0, -0.2, 0.38), b)  # a booster on the calf
				var fl := cyl(knee, 0.08, 0.35, Vector3(0, -0.2, 0.62), cols[2], Vector3(PI * 0.5, 0, 0), true)
				flames.append(fl)
				wedge(knee, Vector3(0.32, 0.22, 0.95), Vector3(0, -0.78, -0.2), dark, Vector3(-PI * 0.5, 0, 0))  # the pointed foot
				leg_pivots.append([hipj, knee, side])
			return 1.8
		"tread":
			box(visual, Vector3(1.3, 0.6, 1.5), Vector3(0, 0.85, 0), b)  # the hull
			for side in [-1, 1]:
				box(visual, Vector3(0.45, 0.75, 2.1), Vector3(0.85 * side, 0.42, 0), dark)  # the treads
				for k in 3:
					cyl(visual, 0.26, 0.47, Vector3(0.85 * side, 0.36, -0.65 + k * 0.65), Color(0.32, 0.32, 0.36), Vector3(0, 0, PI * 0.5))
				box(visual, Vector3(0.5, 0.12, 2.15), Vector3(0.85 * side, 0.85, 0), a)  # the track guards
			return 1.15
		_:  # a hover skirt on thrusters
			box(visual, Vector3(1.6, 0.45, 1.7), Vector3(0, 0.8, 0), b)
			wedge(visual, Vector3(1.8, 0.4, 1.8), Vector3(0, 0.45, 0), a, Vector3(PI, 0, 0))
			for k in 3:
				var g := cyl(visual, 0.22, 0.08, Vector3(-0.55 + k * 0.55, 0.22, 0.1 * (k % 2)), cols[2], Vector3.ZERO, true, 8)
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
	box(visual, Vector3(w, h, 1.0), Vector3(0, cy, 0), a)  # the chest
	box(visual, Vector3(w * 0.55, h * 0.45, 0.12), Vector3(0, cy + h * 0.1, -0.52), c2)  # a chest plate
	box(visual, Vector3(w * 0.3, 0.12, 0.14), Vector3(0, cy - h * 0.25, -0.52), cols[2], Vector3.ZERO, true)  # a vent glowing
	if b.core == "heavy":
		box(visual, Vector3(w + 0.2, 0.3, 1.1), Vector3(0, cy + h * 0.45, 0), c2)
	wedge(visual, Vector3(w * 0.9, 0.35, 0.9), Vector3(0, cy - h * 0.5 - 0.1, 0), c2, Vector3(PI, 0, 0))  # the waist
	# shoulders and arms
	for side in [-1, 1]:
		var sx: float = (w * 0.5 + 0.32) * side
		box(visual, Vector3(0.6, 0.5, 0.75), Vector3(sx, cy + h * 0.32, 0), c2)  # the shoulder block
		box(visual, Vector3(0.32, 0.65, 0.34), Vector3(sx, cy - 0.12, 0), a.darkened(0.12))  # upper arm
		var hand := Vector3(sx, cy - 0.45, -0.35)
		box(visual, Vector3(0.38, 0.38, 0.7), hand + Vector3(0, 0, 0.1), a)  # forearm (forward)
		var slot := "right" if side > 0 else "left"
		_gun(slot, b[slot], hand + Vector3(0, -0.05, -0.45))
	# the head
	var hy := cy + h * 0.5 + 0.3
	box(visual, Vector3(0.35, 0.2, 0.35), Vector3(0, hy - 0.15, 0), Color(0.2, 0.2, 0.24))  # neck
	match b.head:
		"visor":
			box(visual, Vector3(0.55, 0.45, 0.55), Vector3(0, hy + 0.1, 0), a)
			box(visual, Vector3(0.5, 0.1, 0.06), Vector3(0, hy + 0.12, -0.29), cols[2], Vector3.ZERO, true)
		"crest":
			box(visual, Vector3(0.5, 0.45, 0.55), Vector3(0, hy + 0.1, 0), a)
			wedge(visual, Vector3(0.08, 0.6, 0.45), Vector3(0, hy + 0.55, 0.05), c2)  # the crest blade
			box(visual, Vector3(0.12, 0.08, 0.06), Vector3(-0.12, hy + 0.12, -0.29), cols[2], Vector3.ZERO, true)
			box(visual, Vector3(0.12, 0.08, 0.06), Vector3(0.12, hy + 0.12, -0.29), cols[2], Vector3.ZERO, true)
		_:
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.36
			sm.height = 0.62
			sm.radial_segments = 8
			sm.rings = 4
			dome.mesh = sm
			dome.material_override = _mat(a)
			dome.position = Vector3(0, hy + 0.12, 0)
			visual.add_child(dome)
			box(visual, Vector3(0.14, 0.14, 0.06), Vector3(0, hy + 0.12, -0.35), cols[2], Vector3.ZERO, true)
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


func _gun(slot: String, id: String, at: Vector3) -> void:
	var d: Dictionary = Data.HAND[id]
	var dark := Color(0.22, 0.22, 0.27)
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


# ── In a fight ───────────────────────────────────────────────────────────────

## How far it likes to be: between its guns' ranges.
func liked_range() -> float:
	var r := 0.0
	for g in guns:
		r += g.def.range
	return r / maxf(1.0, guns.size()) * 0.7


func think(dt: float) -> void:
	if not alive or target == null or not is_instance_valid(target):
		return
	var legs: Dictionary = Data.LEGS[build_data.legs]
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var fwd := to / maxf(0.01, dist)
	var side := Vector3(-fwd.z, 0, fwd.x)
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe_t = rng.randf_range(1.2, 3.0)
		strafe = -strafe if rng.randf() < 0.6 else strafe
	var want: Vector3 = side * strafe * legs.speed * 0.8
	var gap := dist - liked_range()
	want += fwd * clampf(gap * 0.6, -1.0, 1.0) * legs.speed
	var p := global_position
	if absf(p.x) > 19.0 or absf(p.z) > 19.0:  # (back from the walls)
		want += -Vector3(p.x, 0, p.z).normalized() * legs.speed
	if want.length() > legs.speed:
		want = want.normalized() * legs.speed
	var v := Vector3(linear_velocity.x, 0, linear_velocity.z)
	var push: Vector3 = (want - v) * legs.accel * mass * (0.6 if build_data.legs == "hover" else 1.0)
	apply_central_force(push)
	if legs.dash:  # skaters: a boost aside now and then
		dash_t -= dt
		if dash_t <= 0.0:
			dash_t = rng.randf_range(1.8, 3.5)
			apply_central_impulse(side * strafe * 9.0 * mass)
	# face them
	var yaw := atan2(-fwd.x, -fwd.z)
	var e := wrapf(yaw - rotation.y, -PI, PI)
	angular_velocity.y = e * 6.0
	# fire what's ready
	for g in guns:
		g.cd -= dt
		if g.cd <= 0.0 and dist < g.def.range * 1.15:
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
	for lp in leg_pivots:  # skating legs: stride and push
		var s: float = sin(phase + (0.0 if lp[2] < 0 else PI))
		lp[0].rotation.x = s * 0.35 * minf(1.0, speed / 6.0) - 0.15
		lp[1].rotation.x = 0.3 + maxf(0.0, -s) * 0.4 * minf(1.0, speed / 6.0)
	var t := Time.get_ticks_msec() / 1000.0
	for g in glows:
		g.scale = Vector3.ONE * (1.0 + 0.15 * sin(t * 30.0 + g.position.x * 5.0))
	if build_data.get("legs", "") == "hover":
		visual.position.y = 0.12 + sin(t * 3.0) * 0.06
	for f in flames:
		f.scale = Vector3(1, 1.0 + 0.5 * sin(t * 40.0), 1)
