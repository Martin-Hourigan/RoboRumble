extends Node3D
## ROBO RUMBLE: build a mech in the garage (cycle its parts: legs, core,
## head, a gun in each hand, the shoulder, its paint), then send it into the
## arena against a rival built at random. They fight it out on their own;
## you watch. Shots really fly - shells, machine-gun bursts, laser beams,
## homing missiles, cannon rounds - and a mech that's had enough blows apart
## into its pieces.

const Data = preload("res://scripts/data.gd")
const Mech = preload("res://scripts/mech.gd")
const UI = preload("res://scripts/ui.gd")
const Update = preload("res://scripts/update.gd")
const PixelView = preload("res://scripts/pixel_view.gd")
const PixelMech = preload("res://scripts/pixel_mech.gd")
const Side = preload("res://scripts/side.gd")
const SideArt = preload("res://scripts/side_art.gd")
const SAVE := "user://roborumble.json"
const W := 960.0
const H := 540.0
const GARAGE_AT := Vector3(400, 0, 0)  # (the hangar: well away from the arena)
const HALF := 63.0  # the arena: this far from the middle each way (3 x 3 the first one)

var rng := RandomNumberGenerator.new()
var mode := "garage"  # garage, fight, result
var build: Dictionary = {}
var wins := 0
var losses := 0
var me  # (mechs)
var foe
var shots: Array = []  # {node, pos, vel, def, owner, life, homing}
var bits: Array = []  # [node, vel, life] - sparks, flashes
var beams: Array = []  # [node, life]
var arcs: Array = []  # [node, material, life] - where a blade went
var debris: Array = []
var turn := 0.0
var covers: Array = []
var env_res: Environment  # (the haze: off in the iso view)  # the pillars and towers: [where, half its width]
var tab := 0  # (the garage: which part we're looking at)
var cam: Camera3D
var ui: Control
var fast := false
var orient := "auto"  # auto (as it's held), portrait, landscape - the settings
var settings_open := false
var cam_look := Vector3.ZERO  # (where the camera's looking, smoothed)
var cam_mode := "pixel"  # orbit (round the fight), iso (high, flat, isometric), pixel (isometric pixel art), behind (over your mech's shoulder)
const CAM_MODES := ["orbit", "iso", "pixel", "behind"]
var pix = null  # (the pixel-art view, while it's on)
var arena_mode := "side"  # side (the side-on fight, 2D) or arena (the 3D one)
var side = null  # (the side-on fight, while it's on)
var side_prev: Texture2D
var update_then_get := false  # (UPDATE tapped: check for the newest, then get it)
var pix_layer: CanvasLayer
var preview: Control  # (the garage: your mech in pixels)
var prev_key := ""
var prev_sprites := {}
var fight_t := 0.0
var result := ""
var end_wait := 0.0
var _font: Font
var _mats := {}
# updates
var http: HTTPRequest
var download: HTTPRequest
var update_state := ""
var update_tag := ""
var update_url := ""
var update_page := ""
var update_asked := false
var update_note := 0.0


func _ready() -> void:
	rng.randomize()
	_world()
	_hangar()
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved every frame itself)
	add_child(cam)
	cam.make_current()
	pix_layer = CanvasLayer.new()
	pix_layer.layer = 0
	add_child(pix_layer)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	ui = UI.new()
	ui.paint = _draw_ui
	layer.add_child(ui)
	preview = UI.new()
	preview.paint = _draw_preview
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_child(preview)
	_load()
	_apply_orientation()
	_garage()
	if FileAccess.file_exists(Update.APK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Update.APK))
	if OS.has_feature("mobile"):
		_check_update()
	if "--fight" in OS.get_cmdline_args():  # (screenshots: straight into one)
		_fight()
	if "--faces" in OS.get_cmdline_args():  # (screenshots: every kind of eyes, face on)
		_clear_fight()
		mode = "faces"
		var kinds := Data.EYES.keys()
		for i in kinds.size():
			var bb := Data.default_build()
			bb.eyes = kinds[i]
			bb.head = ["visor", "crest", "dome", "wedge", "visor"][i % 5]
			var m = _spawn(bb, Vector3(-6.0 + i * 3.0, 0.05, 0))
			m.freeze = true
			debris.append(m)
		cam.position = Vector3(0, 3.6, -7.5)
		cam.look_at(Vector3(0, 3.3, 0), Vector3.UP)


## The arena: a floor with a grid, a low wall round it, pillars to hide
## behind, a sky, the sun.
func _world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	# a sky (soft, a gradient) - it lights the scene and the metal reflects it
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.45, 0.68)
	sm.sky_horizon_color = Color(0.72, 0.76, 0.8)
	sm.ground_horizon_color = Color(0.55, 0.55, 0.58)
	sm.ground_bottom_color = Color(0.22, 0.22, 0.26)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.92
	e.glow_enabled = true  # (the shots, visors, thrusters: a soft glow)
	e.glow_intensity = 0.6
	e.glow_bloom = 0.05
	e.glow_hdr_threshold = 0.9
	e.fog_enabled = true
	e.fog_light_color = Color(0.5, 0.6, 0.75)
	e.fog_density = 0.004
	env.environment = e
	env_res = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(35), 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)  # (a warm sun; the sky fills the shadows cool)
	sun.shadow_enabled = true
	# (sharp, soft-edged shadows: only near the camera, in near and far bands,
	# a little blur - the whole arena in one shadow map made them jaggy)
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_blur = 1.5
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 2.5
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = Vector3(HALF * 2 + 20, 1, HALF * 2 + 20)
	cs.shape = shp
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	add_child(floor_body)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(HALF * 2 + 20, HALF * 2 + 20)
	fm.mesh = plane
	var sh := ShaderMaterial.new()
	var code := Shader.new()
	code.code = "shader_type spatial;\nrender_mode diffuse_lambert;\nvarying vec3 wp;\nvoid vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment(){\n vec2 g = abs(fract(wp.xz / 3.0) - 0.5);\n float line = step(0.485, max(g.x, g.y));\n float inside = step(max(abs(wp.x), abs(wp.z)), 63.0);\n vec3 base = mix(vec3(0.30, 0.31, 0.36), vec3(0.36, 0.37, 0.42), inside);\n vec2 cell = floor(wp.xz / 3.0);\n float tile = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);\n float grit = fract(sin(dot(floor(wp.xz * 6.0), vec2(39.3, 11.7))) * 9341.7);\n base *= 0.9 + 0.12 * tile + 0.05 * grit;\n ALBEDO = mix(base, vec3(0.55, 0.85, 0.8), line * inside * 0.3);\n METALLIC = 0.08;\n ROUGHNESS = 0.7 + 0.2 * grit;\n}"
	sh.shader = code
	fm.material_override = sh
	add_child(fm)
	for side in 4:  # the walls round it
		var wall := StaticBody3D.new()
		var wcs := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		var along := side < 2
		ws.size = Vector3(HALF * 2 + 2, 3, 1) if along else Vector3(1, 3, HALF * 2 + 2)
		wcs.shape = ws
		wall.add_child(wcs)
		wall.position = Vector3(0, 1.5, (HALF + 0.5) * (1 if side == 0 else -1)) if along else Vector3((HALF + 0.5) * (1 if side == 2 else -1), 1.5, 0)
		add_child(wall)
		var wm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(ws.size.x, 1.2, ws.size.z)
		wm.mesh = bm
		wm.material_override = _mat(Color(0.75, 0.55, 0.2))
		wm.position = Vector3(0, -0.9, 0)
		wall.add_child(wm)
	var spots := [Vector3(-8, 0, -6), Vector3(8, 0, 6), Vector3(-9, 0, 9), Vector3(9, 0, -9)]
	var prng := RandomNumberGenerator.new()
	prng.seed = 7
	for gx in range(-3, 4):
		for gz in range(-3, 4):
			if absi(gx) <= 1 and absi(gz) <= 1:
				continue
			spots.append(Vector3(gx * 17.0 + prng.randf_range(-4, 4), 0, gz * 17.0 + prng.randf_range(-4, 4)))
	for i in spots.size():
		var p: Vector3 = spots[i]
		var tall := i >= 4 and i % 5 == 0  # (some towers, to fly round)
		var pillar := StaticBody3D.new()
		var pcs := CollisionShape3D.new()
		var ps := BoxShape3D.new()
		ps.size = Vector3(2.2, 5, 2.2) if not tall else Vector3(4.0, 14.0, 4.0)
		pcs.shape = ps
		pillar.add_child(pcs)
		pillar.position = p + Vector3(0, ps.size.y * 0.5, 0)
		covers.append([Vector3(p.x, 0, p.z), ps.size.x * 0.5])
		var pm := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = ps.size
		pm.mesh = pb
		pm.material_override = _mat(Color(0.5, 0.52, 0.6))
		pillar.add_child(pm)
		var cap := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(ps.size.x + 0.4, 0.4, ps.size.z + 0.4)
		cap.mesh = cb
		cap.material_override = _mat(Color(0.85, 0.35, 0.25))
		cap.position = Vector3(0, ps.size.y * 0.5 + 0.1, 0)
		pillar.add_child(cap)
		add_child(pillar)


## The hangar: where the mech's built - a bay with a hazard-striped floor,
## panelled walls, a gantry and catwalk round it, work lights.
func _hangar() -> void:
	var h := Node3D.new()
	h.position = GARAGE_AT
	add_child(h)
	var dark := Color(0.2, 0.21, 0.25)
	var add_box := func(size: Vector3, at: Vector3, col: Color, glow := false):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = _mat(col, glow)
		mi.position = at
		h.add_child(mi)
	add_box.call(Vector3(18, 0.2, 18), Vector3(0, -0.1, 0), Color(0.26, 0.27, 0.3))  # the floor
	add_box.call(Vector3(5.2, 0.05, 5.2), Vector3(0, 0.02, 0), Color(0.33, 0.34, 0.38))  # the bay pad
	for k in 12:  # hazard stripes round the pad
		var t := float(k) / 12.0 * 4.0
		for side in 4:
			var along := -2.6 + fmod(t * 1.3, 5.2)
			var at := Vector3(along, 0.06, 2.75) if side == 0 else (Vector3(along, 0.06, -2.75) if side == 1 else (Vector3(2.75, 0.06, along) if side == 2 else Vector3(-2.75, 0.06, along)))
			var sz := Vector3(0.35, 0.03, 0.3) if side < 2 else Vector3(0.3, 0.03, 0.35)
			add_box.call(sz, at, Color(0.95, 0.75, 0.15) if k % 2 == 0 else Color(0.1, 0.1, 0.12))
	add_box.call(Vector3(18, 10, 0.4), Vector3(0, 5, 6.5), Color(0.32, 0.34, 0.4))  # back wall
	for k in 5:  # its panels
		add_box.call(Vector3(3.0, 7.5, 0.15), Vector3(-6 + k * 3.0, 4.5, 6.25), Color(0.38, 0.4, 0.46) if k % 2 == 0 else Color(0.35, 0.37, 0.43))
	add_box.call(Vector3(18, 0.5, 0.3), Vector3(0, 8.8, 6.2), Color(0.85, 0.65, 0.15))  # a yellow beam
	for side in [-1, 1]:
		add_box.call(Vector3(0.4, 10, 18), Vector3(8.5 * side, 5, 0), Color(0.3, 0.32, 0.38))  # side walls
		add_box.call(Vector3(0.35, 7, 0.35), Vector3(2.6 * side, 3.5, 1.6), dark)  # gantry uprights
		add_box.call(Vector3(0.35, 7, 0.35), Vector3(2.6 * side, 3.5, 4.0), dark)
		add_box.call(Vector3(0.2, 0.2, 2.4), Vector3(2.6 * side, 5.3, 2.8), Color(0.85, 0.65, 0.15))  # rails
		add_box.call(Vector3(0.06, 0.06, 0.06), Vector3(2.6 * side, 7.1, 1.6), Color(1, 0.4, 0.2), true)  # warning lamps
	add_box.call(Vector3(5.6, 0.25, 2.4), Vector3(0, 5.0, 2.8), dark)  # the catwalk behind it
	add_box.call(Vector3(5.6, 0.35, 0.35), Vector3(0, 7.0, 1.6), dark)  # the gantry top
	add_box.call(Vector3(3.0, 0.12, 0.5), Vector3(0, 9.4, -1.0), Color(0.95, 0.95, 0.85), true)  # a light strip
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 9.0, -2.5)
	lamp.rotation = Vector3(deg_to_rad(-70), 0, 0)
	lamp.spot_range = 16.0
	lamp.spot_angle = 40.0
	lamp.light_energy = 2.2
	lamp.light_color = Color(1.0, 0.95, 0.85)
	h.add_child(lamp)


const METAL = preload("res://scripts/metal.gdshader")


## Concrete and painted steel for the arena (worn); glowing things: flat light.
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
			m.set_shader_parameter("metal", 0.08)
			m.set_shader_parameter("rough", 0.8)
			m.set_shader_parameter("grime", 1.6)
			_mats[key] = m
	return _mats[key]


# ── The garage ───────────────────────────────────────────────────────────────

func _garage() -> void:
	_clear_fight()
	mode = "garage"
	me = _spawn(build, GARAGE_AT + Vector3(0, 0.05, 0))
	me.freeze = true
	me.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (the turntable turns it every frame)
	Engine.time_scale = 1.0


func _spawn(b: Dictionary, at: Vector3):
	var m = Mech.new()
	m.setup(b, rng.randi())
	m.position = at
	add_child(m)
	m.reset_physics_interpolation()
	return m


func cycle(slot: String, step: int) -> void:
	var opts := Data.options(slot)
	var at := opts.find(build[slot])
	choose(slot, opts[(at + step + opts.size()) % opts.size()])


## Fit a part (and rebuild the mech on its stand).
func choose(slot: String, id) -> void:
	var was = build[slot]
	build[slot] = id
	if slot in ["right", "left"]:  # the halberd takes both hands
		var other := "left" if slot == "right" else "right"
		if build[slot] == "halberd":
			build[other] = "halberd"
		elif was == "halberd":
			build[other] = "rifle" if other == "right" else "mg"
	if me != null:
		me.queue_free()
	me = _spawn(build, GARAGE_AT + Vector3(0, 0.05, 0))
	me.freeze = true
	me.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	me.rotation.y = turn
	_save()


# ── A fight ──────────────────────────────────────────────────────────────────

func _fight() -> void:
	if arena_mode == "side":
		_side_fight()
		return
	_clear_fight()
	if me != null:
		me.queue_free()
	var rival := Data.random_build(rng)
	me = _spawn(build, Vector3(0, 0.1, 14))
	foe = _spawn(rival, Vector3(0, 0.1, -14))
	foe.rotation.y = PI
	for m in [me, foe]:
		m.arena = self
	me.target = foe
	foe.target = me
	mode = "fight"
	fight_t = 0.0
	fast = false
	result = ""
	Engine.time_scale = 1.0


## The side-on fight: its own fight, drawn over everything.
func _side_fight() -> void:
	_clear_fight()
	side = Side.new(self)
	pix_layer.add_child(side)
	side.begin(build.duplicate(true), Data.random_build(rng))
	mode = "fight"
	fight_t = 0.0
	fast = false
	result = ""
	Engine.time_scale = 1.0


## The side-on fight's over: res is win or lose.
func side_over(res: String) -> void:
	result = res
	if res == "win":
		wins += 1
	else:
		losses += 1
	_save()
	mode = "result"
	end_wait = 1.0


func _clear_fight() -> void:
	if side != null:
		side.queue_free()
		side = null
	for s in shots:
		if is_instance_valid(s.node):
			s.node.queue_free()
	shots.clear()
	for b in bits:
		if is_instance_valid(b[0]):
			b[0].queue_free()
	bits.clear()
	for b in beams:
		if is_instance_valid(b[0]):
			b[0].queue_free()
	beams.clear()
	for d in debris:
		if is_instance_valid(d):
			d.queue_free()
	debris.clear()
	for m in [me, foe]:
		if m != null and is_instance_valid(m):
			m.queue_free()
	me = null
	foe = null


## Something of the other one's coming at m (inside a second and a half)?
## heavy: only a cannon round or a missile.
func incoming(m, heavy := false) -> bool:
	for s in shots:
		if s.owner == m:
			continue
		if heavy and not s.def.kind in ["cannon", "missile"]:
			continue
		var to: Vector3 = m.global_position + Vector3(0, 1.5, 0) - s.pos
		var closing: float = to.dot(s.vel.normalized())
		if closing > 0.0 and closing < s.vel.length() * 1.5 and (to - s.vel.normalized() * closing).length() < 2.5:
			return true
	return false


## Somewhere to hide from m's enemy: the far side of the nearest pillar
## (Vector3.INF: nothing near enough).
func cover_point(m) -> Vector3:
	var t = m.target
	if t == null or not is_instance_valid(t):
		return Vector3.INF
	var best := Vector3.INF
	var bd := 26.0
	var from: Vector3 = Vector3(m.global_position.x, 0, m.global_position.z)
	var them: Vector3 = Vector3(t.global_position.x, 0, t.global_position.z)
	for c in covers:
		var away: Vector3 = (c[0] - them).normalized()
		var spot: Vector3 = c[0] + away * (c[1] + 1.8)
		var d := from.distance_to(spot)
		if d < bd and absf(spot.x) < HALF - 3.0 and absf(spot.z) < HALF - 3.0 and them.distance_to(spot) > 6.0:
			bd = d
			best = spot
	return best


## Is there something in the way between m and its enemy?
func blocked(m) -> bool:
	var t = m.target
	if t == null or not is_instance_valid(t):
		return false
	var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3(0, 2.0, 0), t.global_position + Vector3(0, 2.0, 0))
	q.exclude = [m.get_rid(), t.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Where a blade went: a big glowing arc through the air in front of it (a
## thrust: a long straight streak), fading.
func swing_arc(m, g: Dictionary) -> void:
	var col: Color = m.cols[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reach: float = g.def.reach
	var pts := []
	if g.def.get("charge", false):  # the lance: a straight streak forward
		for k in 2:
			var w := 0.35 - k * 0.3
			pts.append([Vector3(-w, 0, -0.5), Vector3(-w, 0, -reach - 1.0)])
		pts = [[Vector3(-0.3, 0, -0.5), Vector3(0.3, 0, -0.5)], [Vector3(-0.05, 0, -reach - 1.2), Vector3(0.05, 0, -reach - 1.2)]]
	else:  # an arc from up high, over and down through in front
		for k in 13:
			var a := lerpf(1.35, -0.75, k / 12.0)
			var dir := Vector3(0, sin(a), -cos(a))
			pts.append([dir * reach * 0.45, dir * reach * 1.05])
	for k in pts.size() - 1:
		var p0: Array = pts[k]
		var p1: Array = pts[k + 1]
		for v in [p0[0], p0[1], p1[1], p0[0], p1[1], p1[0]]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.lightened(0.3), 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)
	var tilt := 0.0 if g.def.get("charge", false) else (0.55 if g.slot == "right" else -0.55)  # (a diagonal cut)
	mi.global_transform = Transform3D(m.global_transform.basis * Basis(Vector3.FORWARD, tilt), m.global_position + Vector3(0, 2.2, 0))
	arcs.append([mi, mat, 0.35])


## A blade: it lands a moment into the swing, if they're still in reach and
## in front - a heavy blow, a big shove.
func melee(m, g: Dictionary) -> void:
	swing_arc(m, g)
	await get_tree().create_timer(0.18, false).timeout
	if not is_instance_valid(m) or not m.alive or not is_instance_valid(m.target):
		return
	var t = m.target
	var to: Vector3 = t.global_position - m.global_position
	var facing: Vector3 = -m.global_transform.basis.z
	var flat := Vector3(to.x, 0, to.z)
	if to.length() < g.def.reach + 1.2 and flat.normalized().dot(facing) > 0.4:
		t.hurt(g.def.damage, flat.normalized() * 60.0 + Vector3(0, 12, 0))
		_sparks(t.global_position + Vector3(0, 1.8, 0), m.cols[2], 18)
		_flash(t.global_position + Vector3(0, 1.8, 0), Color(1.0, 0.9, 0.6), 0.9)


## A laser charging: a ball of light growing at its muzzle (lighting up round
## it), for as long as the charge takes.
func charge_fx(m, g: Dictionary, time: float) -> void:
	var col: Color = m.cols[2]
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	ball.mesh = sm
	ball.material_override = _mat(col.lightened(0.4), true)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.scale = Vector3.ONE * 0.05
	g.muzzle.add_child(ball)
	var l := _light(ball, col, 2.0, 0.5)
	var t := 0.0
	while t < time and is_instance_valid(ball):
		await get_tree().process_frame
		t += get_process_delta_time() * Engine.time_scale
		var k := clampf(t / time, 0.0, 1.0)
		ball.scale = Vector3.ONE * (0.05 + 0.45 * k * k) * (1.0 + 0.12 * sin(t * 60.0))
		l.light_energy = 0.5 + 4.0 * k
		l.omni_range = 2.0 + 4.0 * k
	if is_instance_valid(ball):
		ball.queue_free()


## A gun goes off: a shell (or a burst round, or a cannon round), a missile
## salvo, a beam.
func fire(m, g: Dictionary) -> void:
	var d: Dictionary = g.def
	var from: Vector3 = g.muzzle.global_position
	var t = m.target
	var aim: Vector3 = t.global_position + Vector3(0, 1.6, 0)
	var err: float = d.get("spread", 0.03) / m.aim_k
	match d.kind:
		"beam":
			var dir: Vector3 = (aim - from).normalized().rotated(Vector3.UP, rng.randfn(0.0, err)).rotated(Vector3.RIGHT, rng.randfn(0.0, err))
			var to: Vector3 = from + dir * d.range
			var hit := _ray(from, to, m)
			var end: Vector3 = hit.position if not hit.is_empty() else to
			_beam(from, end, m.cols[2])
			if not hit.is_empty():
				_impact(hit, d.damage, dir, m.cols[2])
		"missile":
			for k in d.salvo:
				var flat := Vector3(aim.x - from.x, 0, aim.z - from.z).normalized()
				var v: Vector3 = Vector3(0, 1, 0) * rng.randf_range(15.0, 19.0) + flat * d.speed * 0.25 + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
				_shell(m, from, v, d, 4.5, true)
		"wave":  # the halberd's slash of energy: flat and wide, straight at them
			var wdir: Vector3 = (aim - from).normalized().rotated(Vector3.UP, rng.randfn(0.0, err))
			_shell(m, from, wdir * d.speed, d, 1.2, false)
		_:
			var travel: float = from.distance_to(aim) / d.speed
			var lead: Vector3 = aim + t.linear_velocity * travel * 0.8
			var dir2: Vector3 = (lead - from).normalized().rotated(Vector3.UP, rng.randfn(0.0, err)).rotated(Vector3.RIGHT, rng.randfn(0.0, err))
			_shell(m, from, dir2 * d.speed, d, 2.0, false)
	_flash(from, m.cols[2], 0.25 if d.kind != "cannon" else 0.6)


## A shot in the air. Energy rounds: glowing teardrops (a faceted head
## leading, the tail trailing) that light up what they pass and cast no
## shadow; missiles: solid little rockets.
func _shell(owner, from: Vector3, vel: Vector3, d: Dictionary, life: float, homing: bool) -> void:
	var node := Node3D.new()
	var col: Color = owner.cols[2]
	if homing:  # a missile: a body and a pointed nose
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.2, 0.2, 0.45)
		body.mesh = bm
		body.material_override = _mat(Color(0.95, 0.95, 0.9))
		node.add_child(body)
		var nose := _glow_piece(Color(0.95, 0.4, 0.2), 0.1, 0.3, true)
		nose.position = Vector3(0, 0, -0.35)
		node.add_child(nose)
	elif d.kind == "wave":  # the halberd's slash: a wide flat crescent of light
		var wm := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(1.6, 0.12, 0.35)
		wm.mesh = bm2
		wm.material_override = _mat(col.lightened(0.2), true)
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(wm)
		_light(node, col, 6.0, 2.0)
	else:  # a teardrop
		var r := 0.13
		var tail := 0.7
		if d.kind == "cannon":
			r = 0.3
			tail = 1.4
		elif d.get("burst", 0) > 0:
			r = 0.07
			tail = 0.45
		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 6
		sm.rings = 3
		head.mesh = sm
		head.material_override = _mat(col.lightened(0.45), true)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(head)
		var t := _glow_piece(col, r * 0.95, tail, false)
		t.position = Vector3(0, 0, tail * 0.5)
		node.add_child(t)
		if d.get("burst", 0) == 0:  # (the machine gun's many rounds: no light each - too many)
			_light(node, col, 4.5 if d.kind != "cannon" else 7.0, 1.6)
	node.position = from
	add_child(node)
	node.reset_physics_interpolation()
	shots.append({"node": node, "pos": from, "vel": vel, "def": d, "owner": owner, "life": life, "homing": homing})


## A glowing tapered piece along z (the tail of a teardrop, a missile's nose):
## widest at the front, to a point at the back (or the other way).
func _glow_piece(col: Color, r: float, length: float, point_forward: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.x = -PI * 0.5 if point_forward else PI * 0.5  # (its point: along -z forward, or +z behind)
	return mi


## A light in something glowing (it lights what's near; no shadow of its own).
func _light(node: Node3D, col: Color, reach: float, energy: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = reach
	l.light_energy = energy
	l.shadow_enabled = false
	node.add_child(l)
	return l


func _ray(a: Vector3, b: Vector3, owner) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = [owner.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _impact(hit: Dictionary, dmg: float, dir: Vector3, col: Color) -> void:
	var c = hit.collider
	if c != null and c.has_method("hurt"):
		c.hurt(dmg, dir * dmg * 0.35)
	_sparks(hit.position, col, 6 + int(dmg / 10.0))


func _physics_process(dt: float) -> void:
	if mode == "garage" or side != null:
		return
	fight_t += dt
	for m in [me, foe]:
		if m != null and is_instance_valid(m):
			m.think(dt)
	# the shots in the air
	for s in shots.duplicate():
		if s.homing and is_instance_valid(s.owner.target):  # missiles: straight up, slowing, then turning over and diving onto them
			if s.life > 3.85:
				s.vel.y -= 9.0 * dt  # (the climb runs out)
			else:
				var want: Vector3 = (s.owner.target.global_position + Vector3(0, 1.5, 0) - s.pos).normalized() * s.def.speed * 1.3
				s.vel = s.vel.lerp(want, minf(1.0, dt * 2.0))
		elif not s.homing and s.def.kind != "wave":
			s.vel.y -= 2.0 * dt
		var nxt: Vector3 = s.pos + s.vel * dt
		var hit := _ray(s.pos, nxt, s.owner)
		s.life -= dt
		if not hit.is_empty() or s.life <= 0.0 or nxt.y < 0.0:
			if not hit.is_empty():
				_impact(hit, s.def.damage, s.vel.normalized(), s.owner.cols[2])
				if s.def.kind == "cannon":  # a blast: everything near it too
					for m in [me, foe]:
						if is_instance_valid(m) and m != hit.collider and m.global_position.distance_to(hit.position) < s.def.splash:
							m.hurt(s.def.damage * 0.4, (m.global_position - hit.position).normalized() * 30.0)
					_flash(hit.position, Color(1.0, 0.7, 0.3), 1.2)
			elif nxt.y < 0.0:
				_sparks(Vector3(nxt.x, 0.1, nxt.z), Color(0.8, 0.75, 0.6), 4)
			s.node.queue_free()
			shots.erase(s)
			continue
		s.pos = nxt
		s.node.position = nxt
		if s.vel.length() > 0.1:
			s.node.look_at(nxt + s.vel, Vector3.UP)
	# a mech that's had enough: it blows apart
	if mode == "fight":
		for m in [me, foe]:
			if is_instance_valid(m) and not m.alive and not m.has_meta("blown"):
				m.set_meta("blown", true)
				_blow_apart(m)
				result = "win" if m == foe else "lose"
				if result == "win":
					wins += 1
				else:
					losses += 1
				_save()
				mode = "result"
				end_wait = 1.5
		if fight_t > 90.0 and mode == "fight":  # (a draw on time: whoever's taken less)
			var mine: float = me.hp / me.max_hp
			var theirs: float = foe.hp / foe.max_hp
			foe.alive = mine < theirs
			me.alive = not foe.alive
			if not foe.alive:
				foe.hp = 0
			else:
				me.hp = 0


## In pieces: every part of it flies off on its own, burning.
func _blow_apart(m) -> void:
	var at: Vector3 = m.global_position + Vector3(0, 1.5, 0)
	_flash(at, Color(1.0, 0.6, 0.25), 4.5)
	_flash(at + Vector3(0.8, 0.6, 0), Color(1.0, 0.85, 0.4), 3.0)
	_flash(at + Vector3(-0.7, -0.3, 0.5), Color(1.0, 0.4, 0.2), 3.5)
	_sparks(at, m.cols[2], 40)
	var pieces := []
	for n in m.visual.find_children("*", "MeshInstance3D", true, false):
		pieces.append(n)
	for mi in pieces:
		var gt: Transform3D = mi.global_transform
		var body := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var aabb: AABB = mi.get_aabb()
		bs.size = (aabb.size * gt.basis.get_scale()).clamp(Vector3(0.1, 0.1, 0.1), Vector3(3, 3, 3))
		cs.shape = bs
		body.add_child(cs)
		body.mass = 2.0
		add_child(body)
		body.global_transform = Transform3D(gt.basis.orthonormalized(), gt.origin)
		body.reset_physics_interpolation()
		mi.get_parent().remove_child(mi)
		mi.transform = Transform3D(Basis.IDENTITY.scaled(gt.basis.get_scale()), Vector3.ZERO)
		body.add_child(mi)
		var out: Vector3 = (gt.origin - at).normalized()
		body.linear_velocity = m.linear_velocity + (out + Vector3(0, 0.8, 0)) * rng.randf_range(5.0, 12.0)
		body.angular_velocity = Vector3(rng.randf_range(-8, 8), rng.randf_range(-8, 8), rng.randf_range(-8, 8))
		debris.append(body)
	m.visible = false
	m.collision_layer = 0
	m.freeze = true


func _flash(at: Vector3, col: Color, size: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6  # (faceted, the old way)
	sm.rings = 3
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * size
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	if size >= 1.0:  # a blast lights everything round it
		var l := _light(mi, col, 3.0 + size * 2.0, 3.0)
		l.omni_attenuation = 1.5
	bits.append([mi, Vector3.ZERO, 0.18, size])


func _sparks(at: Vector3, col: Color, n: int) -> void:
	for k in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12)
		mi.mesh = bm
		mi.material_override = _mat(col.lightened(rng.randf_range(0.0, 0.4)), true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.position = at
		add_child(mi)
		bits.append([mi, Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.4), rng.randf_range(-1, 1)) * rng.randf_range(3.0, 9.0), rng.randf_range(0.3, 0.7), 0.0])


func _beam(a: Vector3, b: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var len := a.distance_to(b)
	bm.size = Vector3(0.14, 0.14, len)
	mi.mesh = bm
	mi.material_override = _mat(col.lightened(0.3), true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (light, not a thing: no shadow)
	add_child(mi)
	mi.global_position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	for k in 3:  # it lights up all along it
		var l := _light(mi, col, minf(8.0, len * 0.5), 2.5)
		l.position = Vector3(0, 0, (k - 1) * len * 0.33)
	beams.append([mi, 0.15])


func _process(dt: float) -> void:
	update_note -= dt
	end_wait = maxf(0.0, end_wait - dt)
	for b in bits.duplicate():
		b[2] -= dt
		if b[3] > 0.0:  # a flash: swells and goes
			b[0].scale = Vector3.ONE * b[3] * (1.0 + (0.18 - b[2]) * 4.0)
		else:
			b[1].y -= 14.0 * dt
			b[0].position += b[1] * dt
		if b[2] <= 0.0:
			b[0].queue_free()
			bits.erase(b)
	for a in arcs.duplicate():
		a[2] -= dt
		a[1].albedo_color.a = maxf(0.0, a[2] / 0.35) * 0.65
		if a[2] <= 0.0:
			a[0].queue_free()
			arcs.erase(a)
	for b in beams.duplicate():
		b[1] -= dt
		if b[1] <= 0.0:
			b[0].queue_free()
			beams.erase(b)
	_camera(dt)
	_pixel_sync()


## The pixel view: on over a fight when it's picked (and the 3D off under it).
func _pixel_sync() -> void:
	var want := cam_mode == "pixel" and mode in ["fight", "result"] and side == null
	if want and pix == null:
		pix = PixelView.new(self)
		pix_layer.add_child(pix)
	elif not want and pix != null:
		pix.queue_free()
		pix = null
	get_viewport().disable_3d = want or side != null


## The garage, with the pixel view picked: your mech as it'll look, both ways.
func _draw_preview(ci: CanvasItem) -> void:
	if mode != "garage" or settings_open or not (cam_mode == "pixel" or arena_mode == "side"):
		return
	var key := JSON.stringify(build) + arena_mode
	if key != prev_key:
		prev_key = key
		if arena_mode == "side":
			side_prev = _side_preview(build)
		else:
			prev_sprites = PixelMech.make(build)
	var r := preview_rect()
	if arena_mode == "side":  # the side-on mech, standing, twice the size
		var s2 := Vector2(SideArt.S, SideArt.S) * 2.0
		ci.draw_texture_rect(side_prev, Rect2(r.get_center() - s2 * 0.5 + Vector2(0, -6), s2), false)
		return
	var f := int(turn * 3.0) % 3
	var sz := Vector2(PixelMech.SW, PixelMech.SH) * 2.0
	ci.draw_texture_rect(prev_sprites.se[f], Rect2(r.position + Vector2(14, 20), sz), false)
	ci.draw_texture_rect(prev_sprites.ne[f], Rect2(r.position + Vector2(r.size.x - 14 - sz.x, 20), sz), false)


func _side_preview(b: Dictionary) -> Texture2D:
	var p = SideArt.painter(b)
	var body: Image = p.body("stand", 0)
	var sh: Vector2i = p.shoulder
	var far: Image = p.arm(b.left if b.right != "halberd" else "grip", 0.15, true)
	var near: Image = p.arm(b.right, 0.15, false)
	var pd: Image = p.pauldron()
	var S: int = SideArt.S
	var im := Image.create(S, S, false, Image.FORMAT_RGBA8)
	im.blend_rect(far, Rect2i(0, 0, S, S), sh - SideArt.PIVOT + Vector2i(-4, 0))
	im.blend_rect(body, Rect2i(0, 0, S, S), Vector2i.ZERO)
	im.blend_rect(near, Rect2i(0, 0, S, S), sh - SideArt.PIVOT)
	im.blend_rect(pd, Rect2i(0, 0, S, S), sh - SideArt.PIVOT)
	return ImageTexture.create_from_image(im)


func preview_rect() -> Rect2:
	var sr := stats_rect()
	return Rect2(sr.position.x, sr.end.y + 8, sr.size.x, 150 if arena_mode == "side" else 128)


func _camera(dt: float) -> void:
	if mode == "faces":
		return
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if cam_mode == "iso" and mode != "garage" else Camera3D.PROJECTION_PERSPECTIVE
	cam.keep_aspect = Camera3D.KEEP_WIDTH if portrait() else Camera3D.KEEP_HEIGHT
	if env_res != null:
		env_res.fog_enabled = not (cam_mode == "iso" and mode != "garage")  # (seen from far off, the haze washed it all out)
	if mode == "garage":
		turn += dt
		if me != null and is_instance_valid(me):
			me.rotation.y = sin(turn * 0.35) * 0.7
		var slot: String = Data.SLOTS[tab]
		var focus: Array = {"legs": [2.3, 8.2], "core": [2.8, 7.0], "plating": [2.8, 7.0], "head": [3.8, 4.6], "eyes": [3.8, 3.8],
			"arms": [2.9, 7.0], "right": [2.6, 6.6], "left": [2.6, 6.6], "shoulder": [3.4, 6.8]}.get(slot, [2.5, 9.5])
		var look: Vector3 = GARAGE_AT + Vector3(-0.6, focus[0] - 0.6, 0)  # (the mech up and right, clear of the cards)
		if portrait():  # (the mech in the top half, over the tabs)
			look = GARAGE_AT + Vector3(0, focus[0] - 3.2, 0)
		var want: Vector3 = look + Vector3(0.35, 0.18, -1.0).normalized() * float(focus[1])
		cam.position = cam.position.lerp(want, minf(1.0, dt * 4.0))
		cam_look = cam_look.lerp(look, minf(1.0, dt * 4.0))
		cam.look_at(cam_look, Vector3.UP)
		return
	var a: Vector3 = me.get_global_transform_interpolated().origin if is_instance_valid(me) else Vector3.ZERO
	var b: Vector3 = foe.get_global_transform_interpolated().origin if is_instance_valid(foe) else Vector3.ZERO
	var mid := (a + b) * 0.5
	var sep := a.distance_to(b)
	if cam_mode == "iso":  # high and flat: the whole fight, no perspective
		cam.size = clampf(sep * 0.75 + 5.0, 8.0, 60.0)
		cam.position = cam.position.lerp(mid + Vector3(-1.0, 1.15, 1.0).normalized() * 45.0, minf(1.0, dt * 3.0))
		cam.look_at(cam.position - Vector3(-1.0, 1.15, 1.0).normalized(), Vector3.UP)
		return
	var ang := fight_t * 0.12
	var want := mid + Vector3(sin(ang), 0, cos(ang)) * (7.0 + sep * 0.55) + Vector3(0, 3.5 + sep * 0.22, 0)
	var look_at_pt := mid + Vector3(0, 1.5, 0)
	if cam_mode == "behind":  # over your mech's shoulder, looking toward the enemy
		var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		if d.length() < 0.1:
			d = Vector3.FORWARD
		want = a + Vector3(0, 4.2, 0) - d * 8.0 + Vector3(-d.z, 0, d.x) * 1.5
		look_at_pt = a + d * 6.0 + Vector3(0, 2.0, 0)
	# (a pillar in the way: come in front of it)
	var look := look_at_pt
	var q := PhysicsRayQueryParameters3D.create(look, want)
	var ex := []
	for m in [me, foe]:
		if m != null and is_instance_valid(m):
			ex.append(m.get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = hit.position + (look - want).normalized() * 0.8
		if cam_mode == "behind" and want.distance_to(a) < 5.0:  # (pulled in right onto your mech: go up over it instead)
			var d2 := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			want = a + Vector3(0, 8.0, 0) - d2 * 3.5
	var follow := 6.0 if cam_mode == "behind" else 3.0  # (behind: tracks quickly, eased)
	cam.position = cam.position.lerp(want, minf(1.0, dt * follow))
	cam_look = cam_look.lerp(look, minf(1.0, dt * 8.0))
	cam.look_at(cam_look, Vector3.UP)


# ── Taps ─────────────────────────────────────────────────────────────────────

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and not e.pressed):
		return
	get_viewport().set_input_as_handled()
	var p: Vector2 = e.position
	match mode:
		"garage":
			if settings_open:
				for i in ORIENTS.size():
					if orient_rect(i).has_point(p):
						orient = ORIENTS[i]
						_apply_orientation()
						_save()
				if settings_back_rect().has_point(p):
					settings_open = false
				return
			if settings_rect().has_point(p):
				settings_open = true
				return
			for i in Data.SLOTS.size():
				if tab_rect(i).has_point(p):
					tab = i
					return
			var slot: String = Data.SLOTS[tab]
			var opts := Data.options(slot)
			for i in opts.size():
				if card_rect(i, opts.size()).has_point(p):
					choose(slot, opts[i])
					return
			if mode_rect().has_point(p):
				arena_mode = "arena" if arena_mode == "side" else "side"
				_save()
				return
			if fight_rect().has_point(p):
				_fight()
			elif cam_rect().has_point(p):
				_cycle_cam()
			elif update_rect().has_point(p):
				update_tap()
		"fight":
			if cam_rect().has_point(p) and side == null:
				_cycle_cam()
			elif fast_rect().has_point(p):
				fast = not fast
				Engine.time_scale = 2.0 if fast else 1.0
		"result":
			if end_wait <= 0.0:
				_garage()


func _cycle_cam() -> void:
	cam_mode = CAM_MODES[(CAM_MODES.find(cam_mode) + 1) % CAM_MODES.size()]
	_save()


func cam_rect() -> Rect2:
	return Rect2(vs().x - 312, 14, 146, 30) if mode == "garage" else Rect2(vs().x - 240, vs().y - 60, 140, 44)


## The screen's size (it stretches: wider phones get more width, portrait
## more height - at least 960 x 540 always).
func vs() -> Vector2:
	return get_viewport().get_visible_rect().size


func portrait() -> bool:
	return vs().y > vs().x * 1.1


## The garage: landscape - the parts down the left, the choices for the one
## picked as cards along the bottom; portrait - the mech up top, the parts in
## a grid under it, the cards under those, FIGHT along the bottom.
func tab_rect(i: int) -> Rect2:
	if portrait():
		return Rect2(16 + (i % 3) * 312, tabs_top() + (i / 3) * 82, 300, 74)
	return Rect2(14, 62 + i * 40.0, 170, 36)


func tabs_top() -> float:
	return vs().y * 0.45


func card_rect(i: int, n: int) -> Rect2:
	var row := i / 4
	var col := i % 4
	if portrait():
		return Rect2(16 + col * 235, cards_top() + row * 90, 225, 80)
	var y := vs().y - 122.0 if n <= 4 else vs().y - 178.0 + row * 56.0
	return Rect2(198 + col * 124, y, 118, 50)


func cards_top() -> float:
	return tabs_top() + 4 * 82 + 60


func fight_rect() -> Rect2:
	if portrait():
		return Rect2(16, vs().y - 96, vs().x - 32, 76)
	return Rect2(vs().x - 256, vs().y - 70, 242, 56)


## Which fight: the side-on one or the 3D arena.
func mode_rect() -> Rect2:
	var f := fight_rect()
	if portrait():
		return Rect2(f.position.x, f.position.y - 52, f.size.x, 44)
	return Rect2(f.position.x, f.position.y - 42, f.size.x, 34)


func stats_rect() -> Rect2:
	return Rect2(vs().x - 256, 54 if not portrait() else 60, 242, 200)


func update_rect() -> Rect2:
	return Rect2(vs().x - 160, 14, 146, 30)


func settings_rect() -> Rect2:
	return Rect2(vs().x - 464, 14, 146, 30)


func fast_rect() -> Rect2:
	return Rect2(vs().x - 90, vs().y - 60, 74, 44)


## The settings panel (over the garage): orientation.
func orient_rect(i: int) -> Rect2:
	return Rect2(vs().x * 0.5 - 300 + i * 205, vs().y * 0.5 - 20, 190, 56)


func settings_back_rect() -> Rect2:
	return Rect2(vs().x * 0.5 - 90, vs().y * 0.5 + 60, 180, 48)


const ORIENTS := ["auto", "portrait", "landscape"]


## Hold the screen the way the setting says (on a phone; on a computer, the
## window's turned to match, to see it).
func _apply_orientation() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation({"auto": DisplayServer.SCREEN_SENSOR, "portrait": DisplayServer.SCREEN_SENSOR_PORTRAIT,
			"landscape": DisplayServer.SCREEN_SENSOR_LANDSCAPE}[orient])
	elif orient != "auto":
		DisplayServer.window_set_size(Vector2i(540, 960) if orient == "portrait" else Vector2i(960, 540))


# ── The screen ───────────────────────────────────────────────────────────────

func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "sans-serif"])
		sf.font_weight = 800
		_font = sf
	return _font


func txt(ci: CanvasItem, at: Vector2, s: String, col: Color, size := 18, right := false) -> void:
	var x := at.x - (font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if right else 0.0)
	ci.draw_string_outline(font(), Vector2(x, at.y + size * 0.8), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.7))
	ci.draw_string(font(), Vector2(x, at.y + size * 0.8), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func mid(ci: CanvasItem, x: float, y: float, s: String, col: Color, size := 18) -> void:
	txt(ci, Vector2(x - font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, y), s, col, size)


func panel(ci: CanvasItem, r: Rect2, bg: Color, edge: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	ci.draw_style_box(sb, r)


func _draw_ui(ci: CanvasItem) -> void:
	if mode == "faces":
		return
	match mode:
		"garage":
			_draw_garage(ci)
		_:
			_draw_fight(ci)


func _draw_garage(ci: CanvasItem) -> void:
	txt(ci, Vector2(16, 12), "ROBO RUMBLE", Color(1.0, 0.85, 0.3), 26)
	txt(ci, Vector2(250, 18), "HANGAR - %s   W%d  L%d" % [build.get("name", "ROOKIE"), wins, losses], Color(0.9, 0.92, 1.0), 16)
	var names := {"legs": "LEGS", "core": "CORE", "plating": "PLATING", "head": "HEAD", "eyes": "EYES", "arms": "ARMS", "right": "RIGHT HAND",
		"left": "LEFT HAND", "shoulder": "SHOULDER", "scheme": "PAINT", "chip": "PILOT CHIP"}
	for i in Data.SLOTS.size():  # the parts, down the left
		var r := tab_rect(i)
		var on := i == tab
		panel(ci, r, Color(0.72, 0.42, 0.08, 0.95) if on else Color(0.1, 0.11, 0.16, 0.85), Color(1.0, 0.85, 0.4) if on else Color(0.4, 0.45, 0.55))
		var big := portrait()
		txt(ci, r.position + Vector2(12, 6 if big else 3), names[Data.SLOTS[i]], Color(1.0, 0.9, 0.6) if on else Color(0.65, 0.7, 0.8), 17 if big else 12)
		txt(ci, r.position + Vector2(12, 32 if big else 17), Data.part_name(Data.SLOTS[i], build[Data.SLOTS[i]]).replace(" (2 HANDS)", ""), Color(1, 1, 1), 22 if big else 14)
	# the choices for the one picked, as cards
	var slot: String = Data.SLOTS[tab]
	var opts := Data.options(slot)
	var top := card_rect(0, opts.size()).position.y
	var area := Rect2(192, top - 34, 500, vs().y - top + 28)
	if portrait():
		area = Rect2(8, top - 44, vs().x - 16, ceili(opts.size() / 4.0) * 90 + 52)
	panel(ci, area, Color(0.07, 0.08, 0.12, 0.85), Color(0.9, 0.65, 0.2))
	txt(ci, Vector2(area.position.x + 12, top - (40 if portrait() else 30)), names[slot] + "  -  " + _about(slot, build[slot]), Color(1.0, 0.85, 0.4), 20 if portrait() else 15)
	for i in opts.size():
		var r := card_rect(i, opts.size())
		var on: bool = str(opts[i]) == str(build[slot])
		panel(ci, r, Color(0.25, 0.5, 0.5, 0.95) if on else Color(0.15, 0.17, 0.24, 0.95), Color(0.6, 1.0, 0.9) if on else Color(0.4, 0.45, 0.55))
		var nm := Data.part_name(slot, opts[i]).replace(" (2 HANDS)", "").replace(" PLATING", "").replace(" CHIP", "").replace(" HEAD", "").replace(" ARMS", "").replace(" LEGS", "")
		mid(ci, r.get_center().x, r.position.y + (12 if portrait() else 7), nm, Color(1, 1, 1), 21 if portrait() else 14)
		if slot == "scheme":
			var sch: Array = Data.SCHEMES[int(opts[i])]
			var sw := 40.0 if portrait() else 22.0
			for k in 3:
				ci.draw_rect(Rect2(r.get_center().x - sw * 1.6 + k * sw * 1.1, r.position.y + r.size.y * 0.55, sw, r.size.y * 0.3), Color(sch[k]))
	# the numbers, on the right
	var sr := stats_rect()
	if cam_mode == "pixel" or arena_mode == "side":
		panel(ci, preview_rect(), Color(0.12, 0.13, 0.18, 0.92), Color(0.4, 0.8, 0.75))
		txt(ci, preview_rect().position + Vector2(12, 4), "SIDE-ON" if arena_mode == "side" else "PIXEL", Color(0.6, 1.0, 0.9), 12)
	panel(ci, sr, Color(0.07, 0.08, 0.12, 0.85), Color(0.4, 0.8, 0.75))
	var st := Data.stats(build)
	var bars := [["ARMOUR", st.armour / 900.0], ["SPEED", st.speed / 13.0], ["FIREPOWER", st.firepower / 260.0], ["AIM", st.aim / 1.15]]
	for k in bars.size():
		var y := sr.position.y + 10.0 + k * 44.0
		txt(ci, Vector2(sr.position.x + 12, y), bars[k][0], Color(0.8, 0.85, 0.95), 13)
		ci.draw_rect(Rect2(sr.position.x + 12, y + 18, 218, 12), Color(0.1, 0.1, 0.15, 0.9))
		ci.draw_rect(Rect2(sr.position.x + 12, y + 18, 218 * clampf(bars[k][1], 0.04, 1.0), 12), Color(0.45, 0.9, 0.8))
	panel(ci, fight_rect(), Color(0.85, 0.3, 0.2), Color(1.0, 0.8, 0.5))
	mid(ci, fight_rect().get_center().x, fight_rect().position.y + 12, "FIGHT!", Color(1, 1, 1), 28)
	panel(ci, cam_rect(), Color(0.25, 0.25, 0.4, 0.85), Color(0.55, 0.55, 0.8))
	mid(ci, cam_rect().get_center().x, cam_rect().position.y + 7, "CAMERA: " + cam_mode.to_upper(), Color(1, 1, 1), 13)
	panel(ci, update_rect(), Color(0.2, 0.3, 0.5, 0.85), Color(0.5, 0.65, 0.85))
	mid(ci, update_rect().get_center().x, update_rect().position.y + 7, update_label(), Color(1, 1, 1), 13)
	panel(ci, mode_rect(), Color(0.2, 0.32, 0.3, 0.92), Color(0.5, 0.9, 0.8))
	mid(ci, mode_rect().get_center().x, mode_rect().position.y + (8 if portrait() else 7), "MODE: " + ("SIDE-ON" if arena_mode == "side" else "3D ARENA"), Color(1, 1, 1), 18 if portrait() else 15)
	txt(ci, Vector2(vs().x - 16, mode_rect().position.y - 18), "V" + Update.current(), Color(0.85, 0.85, 0.9), 12, true)
	panel(ci, settings_rect(), Color(0.25, 0.25, 0.3, 0.85), Color(0.6, 0.6, 0.7))
	mid(ci, settings_rect().get_center().x, settings_rect().position.y + 7, "SETTINGS", Color(1, 1, 1), 13)
	if settings_open:  # the settings: which way the screen goes
		ci.draw_rect(Rect2(Vector2.ZERO, vs()), Color(0, 0, 0, 0.6))
		panel(ci, Rect2(vs().x * 0.5 - 320, vs().y * 0.5 - 110, 640, 240), Color(0.08, 0.09, 0.14, 0.97), Color(0.9, 0.65, 0.2))
		mid(ci, vs().x * 0.5, vs().y * 0.5 - 96, "SETTINGS", Color(1.0, 0.85, 0.4), 26)
		mid(ci, vs().x * 0.5, vs().y * 0.5 - 52, "SCREEN ORIENTATION", Color(0.85, 0.88, 0.95), 16)
		for i in ORIENTS.size():
			var r := orient_rect(i)
			var on: bool = orient == ORIENTS[i]
			panel(ci, r, Color(0.25, 0.5, 0.5, 0.95) if on else Color(0.15, 0.17, 0.24, 0.95), Color(0.6, 1.0, 0.9) if on else Color(0.4, 0.45, 0.55))
			mid(ci, r.get_center().x, r.position.y + 16, ORIENTS[i].to_upper(), Color(1, 1, 1), 20)
		panel(ci, settings_back_rect(), Color(0.3, 0.3, 0.4), Color(0.6, 0.6, 0.75))
		mid(ci, settings_back_rect().get_center().x, settings_back_rect().position.y + 12, "BACK", Color(1, 1, 1), 20)


## A line about the part fitted.
func _about(slot: String, id) -> String:
	match slot:
		"legs":
			return Data.LEGS[id].about
		"chip":
			return Data.CHIPS[id].about
		"head":
			return "AIM x%.2f" % Data.HEADS[id].aim
		"plating":
			return "ARMOUR x%.2f" % Data.PLATING[id].armour
		"right", "left":
			var d: Dictionary = Data.HAND[id]
			return "MELEE - REACH %.0f" % d.reach if d.kind == "melee" else "%s - RANGE %.0f" % [d.name, d.range]
		"shoulder":
			return "ON THE SHOULDER"
		"scheme":
			return "ITS COLOURS"
	return Data.part_name(slot, id)


func _draw_fight(ci: CanvasItem) -> void:
	var pair := [side.me, side.foe] if side != null else [me, foe]
	for k in 2:
		var m = pair[k]
		if m == null or not is_instance_valid(m):
			continue
		var x := 20.0 if k == 0 else vs().x * 0.5 + 60.0
		var y0 := 12.0
		var bw := vs().x * 0.5 - 80.0
		if portrait():  # (stacked, full width)
			x = 20.0
			y0 = 12.0 + k * 74.0
			bw = vs().x - 40.0
		var nm: String = ("YOU: " if k == 0 else "RIVAL: ") + m.build_data.name
		txt(ci, Vector2(x, y0), nm, m.cols[2].lightened(0.2), 20)
		ci.draw_rect(Rect2(x, y0 + 28, bw, 16), Color(0.1, 0.1, 0.15, 0.85))
		ci.draw_rect(Rect2(x, y0 + 28, bw * clampf(m.hp / m.max_hp, 0.0, 1.0), 16), Color(0.4, 0.9, 0.5) if k == 0 else Color(0.95, 0.45, 0.35))
		ci.draw_rect(Rect2(x, y0 + 48, bw, 8), Color(0.1, 0.1, 0.15, 0.85))  # energy (the fuel cells)
		ci.draw_rect(Rect2(x, y0 + 48, bw * clampf(m.energy / m.max_energy, 0.0, 1.0), 8), Color(0.4, 0.7, 1.0))
	if mode == "fight":
		panel(ci, fast_rect(), Color(0.2, 0.25, 0.35, 0.9), Color(0.5, 0.6, 0.75))
		mid(ci, fast_rect().get_center().x, fast_rect().position.y + 11, "x2" if fast else ">>", Color(1, 1, 1), 22)
		if side == null:
			panel(ci, cam_rect(), Color(0.2, 0.25, 0.35, 0.9), Color(0.5, 0.6, 0.75))
			mid(ci, cam_rect().get_center().x, cam_rect().position.y + 12, cam_mode.to_upper(), Color(1, 1, 1), 18)
	if mode == "result":
		var win := result == "win"
		mid(ci, vs().x * 0.5, vs().y * 0.5 - 70, "VICTORY!" if win else "DESTROYED", Color(0.5, 1.0, 0.6) if win else Color(1.0, 0.45, 0.4), 60)
		if end_wait <= 0.0:
			mid(ci, vs().x * 0.5, vs().y * 0.5 + 10, "TAP TO RETURN TO THE GARAGE", Color(0.9, 0.9, 0.95), 20)


# ── Saving ───────────────────────────────────────────────────────────────────

func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"build": build, "wins": wins, "losses": losses, "camera": cam_mode, "cam_v": 3, "arena": arena_mode, "orient": orient}))


func _load() -> void:
	build = Data.default_build()
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(SAVE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(d) != TYPE_DICTIONARY:
		return
	for k in d.get("build", {}):
		build[k] = d.build[k]
	if not build.has("arms"):
		build.arms = "swept"
	if not build.has("eyes"):
		build.eyes = "bar"
	if not build.has("plating"):
		build.plating = "faceted"
	if not build.has("chip"):
		build.chip = "skirmish"
	build.scheme = int(build.scheme)
	wins = int(d.get("wins", 0))
	cam_mode = str(d.get("camera", "iso"))
	orient = str(d.get("orient", "auto"))
	arena_mode = str(d.get("arena", "side"))
	if not orient in ORIENTS:
		orient = "auto"
	if int(d.get("cam_v", 1)) < 3:  # (the pixel view came in: everyone switched to it once)
		cam_mode = "pixel"
	if not cam_mode in CAM_MODES:
		cam_mode = "pixel"
	if not cam_mode in CAM_MODES:
		cam_mode = "orbit"
	losses = int(d.get("losses", 0))


# ── Updates (phones) ─────────────────────────────────────────────────────────

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and OS.has_feature("mobile") and update_state != "downloading":
		_check_update()  # (back in the game: anything newer since?)


func _check_update() -> void:
	if http == null:
		http = HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(_on_release)
	update_state = "checking"
	if http.request(Update.API, ["User-Agent: RoboRumble", "Accept: application/vnd.github+json"]) != OK:
		update_state = "failed"


func _on_release(result_code: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var rel := {}
	if result_code == HTTPRequest.RESULT_SUCCESS and code == 200:
		rel = Update.read_release(body.get_string_from_utf8())
	if rel.is_empty():
		update_state = "failed"
		return
	update_tag = rel.tag
	update_url = rel.url
	update_page = rel.page
	update_state = "new" if Update.newer(update_tag, Update.current()) else "latest"
	if update_then_get and update_state == "new":
		update_then_get = false
		if OS.get_name() == "Android":
			_download_update()
		else:
			OS.shell_open(update_page)
	update_then_get = false
	if update_state == "latest" and update_asked:
		update_note = 2.0
	update_asked = false


func _download_update() -> void:
	if download == null:
		download = HTTPRequest.new()
		download.use_threads = true
		download.download_file = Update.APK
		add_child(download)
		download.request_completed.connect(_on_downloaded)
	update_state = "downloading"
	if download.request(update_url, ["User-Agent: RoboRumble"]) != OK:
		update_state = "download_failed"


func _on_downloaded(result_code: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(Update.APK):
		update_state = "download_failed"
		return
	update_state = "ready"
	Update.install()


func update_label() -> String:
	match update_state:
		"checking":
			return "CHECKING..."
		"latest":
			return "UP TO DATE" if update_note > 0.0 else "UPDATE"
		"new":
			return "UPDATE TO " + update_tag.to_upper()
		"downloading":
			var size := download.get_body_size()
			if size > 0:
				return "DOWNLOADING %d" % (100 * download.get_downloaded_bytes() / size)
			return "DOWNLOADING..."
		"ready":
			return "INSTALL " + update_tag
		"download_failed":
			return "FAILED. RETRY"
	return "UPDATE"


func update_tap() -> void:
	match update_state:
		"new", "download_failed":  # (check again first: newer ones may have come out since)
			update_then_get = true
			_check_update()
		"ready":
			Update.install()
		"checking", "downloading":
			pass
		_:
			update_asked = true
			_check_update()
