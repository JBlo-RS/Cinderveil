extends Node
## Builds low-poly 3D models of every tile, object, item, creature and boss,
## lights them and renders each into a PNG under res://art/.
## Run with a window (not headless) using the Forward+ renderer:
##   godot --path . res://tools/bake.tscn --rendering-method forward_plus
## Add "-- only=<prefix>[,<prefix>]" to bake only files whose name starts with a prefix.

const D = preload("res://scripts/data.gd")
const ROCK_SH = preload("res://tools/rock3d.gdshader")
const GEM_SH = preload("res://tools/gem3d.gdshader")

var vp: SubViewport
var stage: Node3D
var cam: Camera3D
var key: DirectionalLight3D
var front: DirectionalLight3D
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var only := ""
const SS := 4
var id_pass := false
var made: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	vp = SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	stage = Node3D.new()
	vp.add_child(stage)

	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.44, 0.52)
	env.ambient_light_energy = 0.6
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.6, 0.6, 0.75)
	sm.sky_horizon_color = Color(0.9, 0.78, 0.65)
	sm.ground_bottom_color = Color(0.12, 0.1, 0.1)
	sm.ground_horizon_color = Color(0.5, 0.42, 0.38)
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.ssao_radius = 0.6
	cam.environment = env
	vp.add_child(cam)

	key = _light(Vector3(-4, 7, -2.5), Color(1.0, 0.92, 0.82), 1.6, true)
	_light(Vector3(5, 2.5, 4), Color(0.55, 0.6, 1.0), 0.45, false)
	_light(Vector3(0.5, 1.2, -6), Color(1.0, 0.85, 0.7), 1.2, false)
	front = _light(Vector3(-2, 3, 8), Color(1.0, 0.9, 0.8), 0.0, false)

	for d in ["tiles", "obj", "items", "mobs", "bosses"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/" + d))
	await _bake_all()
	await _contact_sheet()
	print("BAKE DONE ", made.size(), " images")
	get_tree().quit()


func _light(at: Vector3, col: Color, e: float, shadow: bool) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.light_color = col
	l.light_energy = e
	l.shadow_enabled = shadow
	vp.add_child(l)
	l.position = at
	l.look_at_from_position(at, Vector3.ZERO)
	return l


# ---------------- rendering ----------------

## mode: "side" (3/4 view from the front), "top" (straight down), "face" (straight on, wide strip)
func shot(node: Node3D, path: String, px: int, size: float = 2.6, mode: String = "side", py: int = -1) -> void:
	var name := path.get_file()
	if only != "" and not Array(only.split(",")).any(func(o): return name.begins_with(o)):
		node.free()
		return
	if py < 0:
		py = px
	var pixel := mode in ["side", "char", "mob"]
	vp.size = Vector2i(px, py) * (SS if pixel else 1)
	cam.size = size
	cam.keep_aspect = Camera3D.KEEP_WIDTH if mode == "face" else Camera3D.KEEP_HEIGHT
	match mode:
		"top":
			cam.look_at_from_position(Vector3(0, 10, 0.001), Vector3.ZERO, Vector3(0, 0, -1))
		"face":
			cam.look_at_from_position(Vector3(0, 0, 10), Vector3.ZERO)
		"char":
			cam.look_at_from_position(Vector3(0, 3.2, 8.8), Vector3.ZERO)
		"mob":
			cam.look_at_from_position(Vector3(0, 5.6, 7.0), Vector3.ZERO)
		_:
			cam.look_at_from_position(Vector3(0, 8.0, 4.6), Vector3.ZERO)
	front.light_energy = 1.5 if mode == "face" else 0.0
	stage.add_child(node)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if mode == "top" or mode == "face":
		_opaque(img)
	elif id_pass:
		img = pixelize_ids(img, SS)
	else:
		img = pixelize(img, SS)
	img.save_png(path)
	made.append(path)
	stage.remove_child(node)
	node.free()


## Viewport output is premultiplied; undo it so edges are not dark.
## Turns a supersampled render into pixel art: box-filter each SSxSS block, hard alpha,
## a gentle colour boost, then a dark outline coloured from the pixel it surrounds.
func pixelize(src: Image, ss: int) -> Image:
	var w := src.get_width() / ss
	var h := src.get_height() / ss
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var n := float(ss * ss)
	for y in h:
		for x in w:
			var r := 0.0
			var g := 0.0
			var b := 0.0
			var a := 0.0
			for j in ss:
				for i in ss:
					var c := src.get_pixel(x * ss + i, y * ss + j)
					r += c.r
					g += c.g
					b += c.b
					a += c.a
			if a / n < 0.42:
				continue
			var col := Color(minf(r / a, 1.0), minf(g / a, 1.0), minf(b / a, 1.0), 1.0)
			# more saturation and contrast, then snap to a coarse palette
			var hsv_s := minf(col.s * 1.18, 1.0)
			var hsv_v := clampf((col.v - 0.5) * 1.12 + 0.52, 0.0, 1.0)
			col = Color.from_hsv(col.h, hsv_s, hsv_v)
			col = Color(snappedf(col.r, 1.0 / 24.0), snappedf(col.g, 1.0 / 24.0), snappedf(col.b, 1.0 / 24.0), 1.0)
			out.set_pixel(x, y, col)
	var res := out.duplicate()
	for y in h:
		for x in w:
			if out.get_pixel(x, y).a > 0.0:
				continue
			var best := Color(0, 0, 0, 0)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
					continue
				var c := out.get_pixel(q.x, q.y)
				if c.a > 0.0:
					best = c
					break
			if best.a > 0.0:
				var o := best.darkened(0.72).lerp(Color("120a10"), 0.5)
				o.a = 1.0
				res.set_pixel(x, y, o)
	return res


## Colour-region mask for recolourable sprites: each pixel takes the region most of its
## samples belong to. Regions: red skin, green hair, blue shirt, yellow trousers, magenta fixed.
func pixelize_ids(src: Image, ss: int) -> Image:
	var w := src.get_width() / ss
	var h := src.get_height() / ss
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var pal := [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1), Color(1, 1, 0), Color(1, 0, 1)]
	var n := float(ss * ss)
	for y in h:
		for x in w:
			var votes := [0, 0, 0, 0, 0]
			var a := 0.0
			for j in ss:
				for i in ss:
					var c := src.get_pixel(x * ss + i, y * ss + j)
					a += c.a
					if c.a < 0.5:
						continue
					var cr := c.r / c.a
					var cg := c.g / c.a
					var cb := c.b / c.a
					var k := 4
					if cr > 0.35 and cg > 0.35 and cb < 0.3:
						k = 3
					elif cr > 0.35 and cb > 0.35 and cg < 0.3:
						k = 4
					elif cr > cg and cr > cb:
						k = 0
					elif cg > cr and cg > cb:
						k = 1
					elif cb > cr and cb > cg:
						k = 2
					votes[k] += 1
			if a / n < 0.42:
				continue
			var best := 4
			for k in 5:
				if votes[k] > votes[best]:
					best = k
			out.set_pixel(x, y, pal[best])
	return out


func _fix_alpha(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0 and c.a < 1.0:
				img.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))


func _opaque(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 1.0:
				var a := maxf(c.a, 0.001)
				img.set_pixel(x, y, Color(minf(c.r / a, 1.0), minf(c.g / a, 1.0), minf(c.b / a, 1.0), 1.0))


func _contact_sheet() -> void:
	var cell := 96
	var cols := 16
	var rows := ceili(made.size() / float(cols))
	var sheet := Image.create(cols * cell, rows * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("10131c"))
	for i in made.size():
		var img := Image.load_from_file(ProjectSettings.globalize_path(made[i]))
		var w := cell
		var h := int(cell * img.get_height() / float(img.get_width()))
		img.resize(w, h, Image.INTERPOLATE_NEAREST)
		sheet.blend_rect(img, Rect2i(0, 0, w, h), Vector2i((i % cols) * cell, (i / cols) * cell + (cell - h) / 2))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	sheet.save_png("res://build/art_sheet.png")


# ---------------- geometry ----------------

func ico(sub: int) -> Dictionary:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for i in v.size():
		v[i] = v[i].normalized()
	for s in sub:
		var cache := {}
		var nf := []
		for tri in f:
			var m := []
			for e in 3:
				var a: int = tri[e]
				var b: int = tri[(e + 1) % 3]
				var k := Vector2i(mini(a, b), maxi(a, b))
				if not cache.has(k):
					cache[k] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m.append(cache[k])
			nf.append([tri[0], m[0], m[2]])
			nf.append([tri[1], m[1], m[0]])
			nf.append([tri[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		f = nf
	return {"v": v, "f": f}


## Faceted mesh: every triangle gets its own normal, pointing away from center.
func flat_mesh(v: Array, f: Array, center: Vector3 = Vector3.ZERO) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in f:
		var a: Vector3 = v[tri[0]]
		var b: Vector3 = v[tri[1]]
		var c: Vector3 = v[tri[2]]
		var n := (b - a).cross(c - a)
		var out := (a + b + c) / 3.0 - center
		if n.dot(out) > 0.0:
			var tmp := b
			b = c
			c = tmp
		n = (b - a).cross(c - a).normalized() * -1.0
		for p in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(p)
	return st.commit()


func rock_mesh(seed: int, sub: int, amp: float, scale: Vector3, cube: float = 0.0, freq: float = 0.9) -> ArrayMesh:
	var d := ico(sub)
	noise.seed = seed
	noise.frequency = freq
	noise.fractal_octaves = 3
	var v: Array = d["v"]
	for i in v.size():
		var p: Vector3 = v[i]
		if cube > 0.0:
			var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
			p = p.lerp(p / m * 0.82, cube)
		var n := noise.get_noise_3dv(p * 1.7)
		v[i] = p * (1.0 + amp * n) * scale
	return flat_mesh(v, d["f"])


func prism(sides: int, r: float, h: float, tip: float, r_top: float = -1.0) -> ArrayMesh:
	if r_top < 0.0:
		r_top = r
	var v := []
	var f := []
	var o := rng.randf() * TAU
	for i in sides:
		var a := o + TAU * i / sides
		v.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for i in sides:
		var a := o + TAU * i / sides
		v.append(Vector3(cos(a) * r_top, h, sin(a) * r_top))
	var top := v.size()
	v.append(Vector3(0, h + tip, 0))
	var bot := v.size()
	v.append(Vector3.ZERO)
	for i in sides:
		var j := (i + 1) % sides
		f.append([i, j, sides + j])
		f.append([i, sides + j, sides + i])
		f.append([sides + i, sides + j, top])
		f.append([i, bot, j])
	return flat_mesh(v, f, Vector3(0, h * 0.45, 0))


func mi(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, up: Vector3 = Vector3.UP, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	var b := Basis(Quaternion(Vector3.UP, up.normalized())) if up.normalized() != Vector3.UP else Basis()
	m.transform = Transform3D(b.scaled_local(sc), pos)
	return m


# ---------------- materials ----------------

func rock_mat(a: String, b: String, vein: String = "000000", vamt: float = 0.0, vemit: float = 0.0, metal: float = 0.0, vmetal: float = 0.0, rough: float = 0.85, nscale: float = 2.6) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ROCK_SH
	m.set_shader_parameter("col_a", Color(a))
	m.set_shader_parameter("col_b", Color(b))
	m.set_shader_parameter("vein_col", Color(vein))
	m.set_shader_parameter("vein_amt", vamt)
	m.set_shader_parameter("vein_emit", vemit)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("vein_metal", vmetal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("nscale", nscale)
	m.set_shader_parameter("seed", rng.randf() * 10.0)
	return m


func gem_mat(a: String, b: String, emit: float = 0.5, rough: float = 0.12, metal: float = 0.25) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GEM_SH
	m.set_shader_parameter("col", Color(a))
	m.set_shader_parameter("col2", Color(b))
	m.set_shader_parameter("emit", emit)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	return m


func std(col: String, metal: float = 0.9, rough: float = 0.35, emit: String = "", ee: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.metallic = metal
	m.roughness = rough
	m.metallic_specular = 0.7
	if emit != "":
		m.emission_enabled = true
		m.emission = Color(emit)
		m.emission_energy_multiplier = ee
	return m


# ---------------- model parts ----------------

func surface_pt(up_bias: float = 0.4) -> Vector3:
	var p := Vector3(rng.randf_range(-1, 1), rng.randf_range(up_bias - 0.3, 1.0), rng.randf_range(-1, 1))
	return p.normalized()


func nuggets(root: Node3D, mat: Material, n: int, r: float, at: float, s0: float, s1: float) -> void:
	for i in n:
		var p := surface_pt(0.2) * at
		var s := rng.randf_range(s0, s1)
		root.add_child(mi(rock_mesh(rng.randi(), 1, 0.35, Vector3.ONE * s * r), mat, p))


func crystals(root: Node3D, mat: Material, n: int, base: Vector3, spread: float, h0: float, h1: float, r0: float, r1: float, sides: int = 6, up_bias: float = 1.0) -> void:
	for i in n:
		var dir := Vector3(rng.randf_range(-spread, spread), up_bias, rng.randf_range(-spread, spread)).normalized()
		var h := rng.randf_range(h0, h1)
		var r := rng.randf_range(r0, r1)
		var off := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25)) * spread
		root.add_child(mi(prism(sides, r, h, r * 1.6, r * 0.92), mat, base + off, dir))


func columns(root: Node3D, mat: Material, n: int, r: float, h0: float, h1: float, spread: float) -> void:
	for i in n:
		var a := TAU * i / n + rng.randf() * 0.5
		var d := 0.0 if i == 0 else spread
		var p := Vector3(cos(a) * d, -0.55, sin(a) * d)
		var tilt := Vector3(rng.randf_range(-0.15, 0.15), 1, rng.randf_range(-0.15, 0.15))
		root.add_child(mi(prism(6, r, rng.randf_range(h0, h1), 0.0, r * 0.97), mat, p, tilt))


func eye(root: Node3D, col: String, at: Vector3, r: float) -> void:
	var face := Vector3(0, 0.85, 0.53)
	root.add_child(mi(torus(r * 0.95, r * 1.35), std("15161e", 0.8, 0.25), at, face))
	root.add_child(mi(SphereMesh.new(), std(col, 0.0, 0.25, col, 6.0), at, Vector3.UP, Vector3.ONE * r * 1.9))


func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 48
	t.ring_segments = 16
	return t


func cyl(top: float, bottom: float, h: float, seg: int = 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	return c



# ---------------- extra geometry ----------------

## Square height-field covering [-size/2, size/2] in x and z.
func grid_mesh(n: int, amp: float, seed: int, freq: float = 2.0, size: float = 2.0, edge_drop: float = 0.0) -> ArrayMesh:
	noise.seed = seed
	noise.frequency = freq
	noise.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in n + 1:
		for i in n + 1:
			var x := -size * 0.5 + size * i / float(n)
			var z := -size * 0.5 + size * j / float(n)
			var h := noise.get_noise_2d(x * 10.0, z * 10.0) * amp
			if edge_drop > 0.0:
				var e := minf(minf(i, n - i), minf(j, n - j)) / float(n)
				h -= edge_drop * clampf(1.0 - e * 10.0, 0.0, 1.0)
			pts.append(Vector3(x, h, z))
	for j in n:
		for i in n:
			var a: Vector3 = pts[j * (n + 1) + i]
			var b: Vector3 = pts[j * (n + 1) + i + 1]
			var c: Vector3 = pts[(j + 1) * (n + 1) + i]
			var d: Vector3 = pts[(j + 1) * (n + 1) + i + 1]
			for p in [a, b, c, b, d, c]:
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## Vertical wall strip facing +Z: width 2, height h, bumpy in z.
func face_mesh(h: float, amp: float, seed: int) -> ArrayMesh:
	noise.seed = seed
	noise.frequency = 2.0
	noise.fractal_octaves = 3
	var n := 24
	var m := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in m + 1:
		for i in n + 1:
			var x := -1.0 + 2.0 * i / float(n)
			var y := h * 0.5 - h * j / float(m)
			pts.append(Vector3(x, y, noise.get_noise_2d(x * 9.0, y * 9.0) * amp + (j / float(m)) * 0.08))
	for j in m:
		for i in n:
			var a: Vector3 = pts[j * (n + 1) + i]
			var b: Vector3 = pts[j * (n + 1) + i + 1]
			var c: Vector3 = pts[(j + 1) * (n + 1) + i]
			var d: Vector3 = pts[(j + 1) * (n + 1) + i + 1]
			for p in [a, b, c, b, d, c]:
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


func box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


func sph(seg: int = 24) -> SphereMesh:
	var s := SphereMesh.new()
	s.radial_segments = seg
	s.rings = seg / 2
	return s


func flame(root: Node3D, at: Vector3, s: float, col: String = "ffb04a") -> void:
	root.add_child(mi(sph(16), std("fff4d0", 0.0, 0.3, "ffd890", 6.0), at + Vector3(0, s * 0.15, 0), Vector3.UP, Vector3(0.45, 0.7, 0.45) * s))
	root.add_child(mi(prism(7, 0.32 * s, 0.35 * s, 0.55 * s, 0.22 * s), std(col, 0.0, 0.4, col, 4.0), at - Vector3(0, s * 0.15, 0)))


# ---------------- palettes ----------------

const GROUND := {
	"ash": ["6e584a", "3c2c24", "a05a30", 0.15, 0.3],
	"moss": ["4e6e3a", "2a3c20", "a0f070", 0.2, 0.6],
	"basalt": ["3c3234", "1c1719", "ff5a1a", 0.14, 1.4],
	"sand": ["8c8a7e", "5c5e5e", "8ae0ff", 0.1, 0.6],
	"tiles": ["6e664e", "463e2c", "ffd060", 0.06, 0.3],
	"snow": ["cfdde8", "8ea2b6", "ffffff", 0.0, 0.0],
	"veilfloor": ["3c2a50", "1c1430", "b07aff", 0.25, 1.4],
	"star": ["282c48", "12142a", "d0dcff", 0.25, 1.8],
	"hearthstone": ["8a6a52", "54402f", "ffb060", 0.08, 0.6],
	"arena": ["5a3038", "2a161a", "ff4a5a", 0.18, 1.2],
	"floor_flag": ["8a8680", "5a5652", "000000", 0.0, 0.0],
}

const WALLS := {
	"cinder": ["5c4538", "2c1f18", "c06a3a", 0.1, 0.2],
	"mossrock": ["40553a", "1c281a", "9af07a", 0.12, 0.7],
	"obsidian": ["2c2228", "0c080c", "ff5a1a", 0.14, 1.6],
	"glassrock": ["4a6a82", "1e3040", "9ae8ff", 0.16, 1.0],
	"bastion": ["7e7052", "403826", "ffd060", 0.0, 0.0],
	"rime": ["aac6da", "587288", "e8fbff", 0.1, 0.4],
	"veilstone": ["3c2a52", "160c24", "b87aff", 0.2, 1.4],
	"starrock": ["2c304e", "0e1028", "e8eeff", 0.2, 1.8],
	"veil": ["261c32", "0a0610", "ff3a6a", 0.22, 1.2],
	"wall_wood": ["8a6040", "4a3020", "000000", 0.0, 0.0],
	"wall_brick": ["8a8680", "4c4844", "000000", 0.0, 0.0],
}


func gmat(p: Array, nscale: float = 2.6) -> ShaderMaterial:
	return rock_mat(p[0], p[1], p[2], p[3], p[4], 0.0, 0.0, 0.85, nscale)


# ---------------- tiles ----------------

func ground_tile(id: String, v: int) -> Node3D:
	rng.seed = hash(id) + v * 101
	var R := Node3D.new()
	var s := rng.randi()
	match id:
		"lava":
			R.add_child(mi(grid_mesh(24, 0.05, s, 1.4), rock_mat("ff8a1a", "7a1a06", "fff070", 0.5, 3.0, 0.0, 0.0, 0.4, 1.6)))
			var m := rock_mat("ff6a10", "a02a08", "ffd060", 0.0, 0.0)
			m.set_shader_parameter("emit_col", Color("ff5a10"))
			m.set_shader_parameter("emit", 1.6)
			R.get_child(0).material_override = m
			for i in 5:
				R.add_child(mi(rock_mesh(s + i, 1, 0.3, Vector3(0.28, 0.06, 0.22)), rock_mat("2a1a14", "120a08"), Vector3(rng.randf_range(-0.8, 0.8), 0.04, rng.randf_range(-0.8, 0.8))))
		"water":
			R.add_child(mi(grid_mesh(24, 0.03, s, 1.0), gem_mat("2a6a9a", "0c2a50", 0.2, 0.05, 0.2)))
		"ice":
			R.add_child(mi(grid_mesh(16, 0.02, s, 0.8), gem_mat("7a9ab4", "2a4a6a", 0.06, 0.1, 0.2)))
			for i in 3:
				var a := rng.randf() * PI
				R.add_child(mi(box(1.6, 0.01, 0.02), std("ffffff", 0.0, 0.2, "ffffff", 0.4), Vector3(rng.randf_range(-0.5, 0.5), 0.03, rng.randf_range(-0.5, 0.5)), Vector3.UP, Vector3.ONE).duplicate())
				R.get_child(R.get_child_count() - 1).rotation.y = a
		"floor_planks":
			var cols := ["9a7048", "8a6040", "a47a50", "7e5838"]
			for i in 4:
				var z := -0.75 + i * 0.5
				var m := rock_mat(cols[(i + v) % 4], "5a3a22", "3a2414", 0.15, 0.0, 0.0, 0.0, 0.8, 5.0)
				R.add_child(mi(box(2.0, 0.1, 0.46), m, Vector3(0, -0.05, z)))
				for x in [-0.8, 0.8]:
					R.add_child(mi(sph(8), std("c8c0b0", 0.9, 0.3), Vector3(x, 0.01, z), Vector3.UP, Vector3(0.05, 0.02, 0.05)))
			R.add_child(mi(box(2.2, 0.02, 2.2), std("2a1a10", 0.0, 1.0), Vector3(0, -0.12, 0)))
		"tiles", "floor_flag", "hearthstone", "arena":
			var p: Array = GROUND[id]
			R.add_child(mi(box(2.2, 0.02, 2.2), std("120e0c", 0.0, 1.0), Vector3(0, -0.12, 0)))
			var n := 2 if id == "tiles" else 1
			for j in n:
				for i in n:
					var off := 0.0 if id != "tiles" else (0.25 if j % 2 == 1 else 0.0)
					var c := Vector3((-0.5 + i + off) if n == 2 else 0.0, rng.randf_range(-0.03, 0.0), (-0.5 + j) if n == 2 else 0.0)
					var m := rock_mat(p[0], p[1], p[2], p[3], p[4], 0.0, 0.0, 0.85, 3.0)
					R.add_child(mi(rock_mesh(rng.randi(), 2, 0.03, Vector3(0.47, 0.08, 0.47) * (1.0 if n == 2 else 2.55), 0.95), m, c))
					if off > 0.0 and i == 0:
						R.add_child(mi(rock_mesh(rng.randi(), 2, 0.03, Vector3(0.47, 0.08, 0.47), 0.95), m, c - Vector3(1.0, 0, 0)))
			if id == "arena" and v == 0:
				R.add_child(mi(torus(0.3, 0.36), std("ff4a5a", 0.0, 0.4, "ff4a5a", 2.0), Vector3(0, 0.05, 0)))
		_:
			var p: Array = GROUND.get(id, GROUND["ash"])
			R.add_child(mi(grid_mesh(28, 0.07, s, 1.6, 2.0), gmat([Color(p[0]).darkened(0.32).to_html(false), Color(p[1]).darkened(0.3).to_html(false), p[2], p[3], p[4]])))
			for i in 7:
				var sc := rng.randf_range(0.06, 0.14)
				R.add_child(mi(rock_mesh(rng.randi(), 1, 0.3, Vector3(sc, sc * 0.6, sc)), gmat([Color(p[0]).lightened(0.12).to_html(false), p[1], "000000", 0.0, 0.0]), Vector3(rng.randf_range(-0.9, 0.9), 0.02, rng.randf_range(-0.9, 0.9))))
	return R


func wall_top(id: String, v: int) -> Node3D:
	rng.seed = hash(id) * 3 + v
	var R := Node3D.new()
	var p: Array = WALLS[id]
	var dark := [Color(p[0]).lightened(0.22).to_html(false), Color(p[1]).lightened(0.12).to_html(false), p[2], p[3], p[4]]
	if id in ["bastion", "wall_brick"]:
		R.add_child(mi(box(2.2, 0.02, 2.2), std("0e0c0a", 0.0, 1.0), Vector3(0, -0.15, 0)))
		for j in 4:
			var off := 0.25 if j % 2 == 1 else 0.0
			for i in 3:
				var c := Vector3(-0.75 + i * 0.75 + off, 0, -0.75 + j * 0.5)
				R.add_child(mi(rock_mesh(rng.randi(), 2, 0.04, Vector3(0.36, 0.1, 0.23), 0.95), gmat(dark, 4.0), c))
		return R
	if id == "wall_wood":
		for i in 5:
			R.add_child(mi(box(0.38, 0.12, 2.0), rock_mat(["8a6040", "7a5436", "946848"][i % 3], "4a2e1a", "2a1a0e", 0.15, 0.0, 0.0, 0.0, 0.8, 5.0), Vector3(-0.8 + i * 0.4, 0, 0)))
		for z in [-0.6, 0.6]:
			R.add_child(mi(box(2.0, 0.14, 0.12), std("3a2a1a", 0.6, 0.5), Vector3(0, 0.02, z)))
		return R
	R.add_child(mi(grid_mesh(26, 0.16, rng.randi(), 2.2, 2.0), gmat(dark, 3.2)))
	return R


func wall_face(id: String) -> Node3D:
	rng.seed = hash(id) * 7
	var R := Node3D.new()
	var p: Array = WALLS[id]
	var lite := [Color(p[0]).lightened(0.05).to_html(false), p[1], p[2], p[3], p[4]]
	if id in ["bastion", "wall_brick"]:
		R.add_child(mi(box(2.2, 0.8, 0.05), std("0e0c0a", 0.0, 1.0), Vector3(0, 0, -0.1)))
		for j in 2:
			var off := 0.25 if j == 1 else 0.0
			for i in 4:
				R.add_child(mi(box(0.46, 0.3, 0.2), gmat(lite, 4.0), Vector3(-1.0 + i * 0.5 + off, 0.17 - j * 0.34, 0)))
		return R
	if id == "wall_wood":
		for i in 5:
			R.add_child(mi(box(0.38, 0.8, 0.12), rock_mat(["8a6040", "7a5436", "946848"][i % 3], "4a2e1a", "2a1a0e", 0.15, 0.0, 0.0, 0.0, 0.8, 5.0), Vector3(-0.8 + i * 0.4, 0, 0)))
		return R
	R.add_child(mi(face_mesh(0.8, 0.08, rng.randi()), gmat(lite, 3.2)))
	return R


func ore_overlay(id: String, col: String, gem: bool) -> Node3D:
	rng.seed = hash(id)
	var R := Node3D.new()
	if gem:
		crystals(R, gem_mat(Color(col).lightened(0.4).to_html(false), col, 0.9, 0.05, 0.3), 5, Vector3(0, -0.4, 0), 0.9, 0.6, 1.1, 0.12, 0.2, 6, 0.9)
	else:
		var m := std(col, 0.95, 0.28, col, 0.35)
		for i in 6:
			var p := Vector3(rng.randf_range(-0.65, 0.65), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.55, 0.55))
			var sc := rng.randf_range(0.18, 0.3)
			R.add_child(mi(rock_mesh(rng.randi(), 1, 0.35, Vector3.ONE * sc), m, p))
	return R


func decal(id: String, v: int) -> Node3D:
	rng.seed = hash(id) + v * 13
	var R := Node3D.new()
	var p: Array = GROUND.get(id, GROUND["ash"])
	match v:
		0:
			for i in 4:
				var sc := rng.randf_range(0.12, 0.25)
				R.add_child(mi(rock_mesh(rng.randi(), 1, 0.3, Vector3(sc, sc * 0.6, sc)), gmat([Color(p[0]).lightened(0.15).to_html(false), p[1], "000000", 0.0, 0.0]), Vector3(rng.randf_range(-0.6, 0.6), -0.4, rng.randf_range(-0.5, 0.5))))
		1:
			var col := Color(p[2]) if p[4] > 0.0 else Color(p[0]).lightened(0.3)
			for i in 9:
				var dir := Vector3(rng.randf_range(-0.5, 0.5), 1, rng.randf_range(-0.5, 0.5))
				R.add_child(mi(prism(4, 0.04, rng.randf_range(0.4, 0.8), 0.15, 0.01), std(col.darkened(0.3).to_html(false), 0.0, 0.6, col.to_html(false), 0.3), Vector3(rng.randf_range(-0.3, 0.3), -0.6, rng.randf_range(-0.3, 0.3)), dir))
		_:
			for i in 3:
				var at := Vector3(rng.randf_range(-0.5, 0.5), -0.6, rng.randf_range(-0.4, 0.4))
				var sc := rng.randf_range(0.5, 0.9)
				R.add_child(mi(cyl(0.05 * sc, 0.07 * sc, 0.4 * sc, 10), std("e6dcc0", 0.0, 0.8), at + Vector3(0, 0.2 * sc, 0)))
				var cap := sph(14)
				cap.is_hemisphere = true
				R.add_child(mi(cap, std(p[2] if p[4] > 0.0 else "c08a5a", 0.0, 0.5, p[2] if p[4] > 0.0 else "", 1.2), at + Vector3(0, 0.4 * sc, 0), Vector3.UP, Vector3(0.22, 0.14, 0.22) * sc))
	return R


# ---------------- objects ----------------

func obj(id: String) -> Node3D:
	rng.seed = hash(id)
	var R := Node3D.new()
	var s := rng.randi()
	var wood := rock_mat("8a6040", "4e3220", "2a1a0e", 0.12, 0.0, 0.0, 0.0, 0.8, 5.0)
	var iron := std("8a8e96", 0.95, 0.35)
	var stone := rock_mat("8a8278", "4e4842", "000000", 0.0, 0.0, 0.0, 0.0, 0.9, 3.0)
	match id:
		"torch":
			R.add_child(mi(cyl(0.06, 0.08, 1.1, 10), wood, Vector3(0, -0.35, 0)))
			R.add_child(mi(cyl(0.13, 0.1, 0.2, 12), iron, Vector3(0, 0.2, 0)))
			flame(R, Vector3(0, 0.48, 0), 0.75)
		"lamp":
			R.add_child(mi(cyl(0.07, 0.1, 1.6, 12), iron, Vector3(0, -0.3, 0)))
			R.add_child(mi(cyl(0.3, 0.3, 0.08, 16), iron, Vector3(0, -1.1, 0)))
			R.add_child(mi(cyl(0.22, 0.28, 0.5, 6), gem_mat("fff2c0", "ffc060", 2.0, 0.1, 0.0), Vector3(0, 0.75, 0)))
			R.add_child(mi(cyl(0.05, 0.32, 0.18, 6), iron, Vector3(0, 1.08, 0)))
		"workbench":
			R.add_child(mi(box(1.8, 0.16, 1.0), wood, Vector3(0, 0.1, 0)))
			for x in [-0.75, 0.75]:
				for z in [-0.38, 0.38]:
					R.add_child(mi(box(0.14, 0.7, 0.14), wood, Vector3(x, -0.35, z)))
			R.add_child(mi(box(0.5, 0.08, 0.12), iron, Vector3(-0.3, 0.24, 0.1), Vector3.UP, Vector3.ONE))
			R.add_child(mi(cyl(0.04, 0.04, 0.6, 8), wood, Vector3(0.35, 0.22, -0.1), Vector3(1, 0.1, 0.4)))
			R.add_child(mi(box(0.22, 0.16, 0.14), iron, Vector3(0.6, 0.25, -0.2)))
		"furnace":
			R.add_child(mi(rock_mesh(s, 2, 0.08, Vector3(0.85, 0.75, 0.75), 0.9), stone))
			R.add_child(mi(cyl(0.35, 0.42, 0.3, 16), stone, Vector3(0, 0.75, -0.1)))
			R.add_child(mi(box(0.6, 0.45, 0.1), std("ff8a2a", 0.0, 0.5, "ff6a10", 5.0), Vector3(0, -0.15, 0.72)))
			flame(R, Vector3(0, 0.95, -0.1), 0.5)
		"anvil":
			R.add_child(mi(box(0.6, 0.5, 0.5), stone, Vector3(0, -0.5, 0)))
			R.add_child(mi(box(0.4, 0.3, 0.3), iron, Vector3(0, -0.1, 0)))
			R.add_child(mi(box(1.3, 0.3, 0.5), std("6a6e78", 0.95, 0.3), Vector3(0, 0.15, 0)))
			R.add_child(mi(prism(4, 0.25, 0.5, 0.0, 0.05), std("6a6e78", 0.95, 0.3), Vector3(0.65, 0.15, 0), Vector3(1, 0, 0)))
		"cookpot":
			for i in 5:
				var a := TAU * i / 5.0
				R.add_child(mi(rock_mesh(s + i, 1, 0.3, Vector3.ONE * 0.22), stone, Vector3(cos(a) * 0.6, -0.65, sin(a) * 0.6)))
			flame(R, Vector3(0, -0.5, 0), 0.6)
			R.add_child(mi(sph(20), std("3a3a40", 0.9, 0.35), Vector3(0, 0.1, 0), Vector3.UP, Vector3(1.1, 0.8, 1.1)))
			R.add_child(mi(cyl(0.42, 0.42, 0.06, 20), std("c0e070", 0.0, 0.3, "a0d060", 0.6), Vector3(0, 0.42, 0)))
			R.add_child(mi(torus(0.4, 0.48), std("3a3a40", 0.9, 0.35), Vector3(0, 0.44, 0)))
		"alchemy":
			R.add_child(mi(box(1.6, 0.14, 0.9), wood, Vector3(0, -0.1, 0)))
			for x in [-0.65, 0.65]:
				R.add_child(mi(box(0.14, 0.6, 0.7), wood, Vector3(x, -0.45, 0)))
			var cols := ["a8e060", "ff6aa0", "6ac8ff"]
			for i in 3:
				var at := Vector3(-0.45 + i * 0.45, 0.2, rng.randf_range(-0.15, 0.15))
				R.add_child(mi(sph(16), gem_mat(cols[i], Color(cols[i]).darkened(0.5).to_html(false), 1.2, 0.05, 0.0), at, Vector3.UP, Vector3.ONE * 0.3))
				R.add_child(mi(cyl(0.05, 0.06, 0.25, 8), gem_mat("e8f4ff", "8aa0b0", 0.2, 0.05, 0.0), at + Vector3(0, 0.25, 0)))
		"arcane":
			R.add_child(mi(rock_mesh(s, 2, 0.08, Vector3(0.9, 0.5, 0.8), 0.9), rock_mat("3a2a50", "160c26", "b87aff", 0.3, 1.5), Vector3(0, -0.45, 0)))
			crystals(R, gem_mat("e0c8ff", "6a3ac0", 1.2, 0.05, 0.3), 5, Vector3(0, 0.0, 0), 0.6, 0.6, 1.1, 0.12, 0.2)
			R.add_child(mi(torus(0.6, 0.7), std("ffd060", 1.0, 0.2, "ffd060", 0.6), Vector3(0, 0.3, 0), Vector3(0.3, 1, 0.4)))
		"chest":
			R.add_child(mi(box(1.4, 0.7, 0.9), wood, Vector3(0, -0.25, 0)))
			R.add_child(mi(cyl(0.45, 0.45, 1.4, 16), wood, Vector3(0, 0.1, 0), Vector3(1, 0, 0), Vector3(1, 1, 1)))
			for x in [-0.5, 0.5]:
				R.add_child(mi(box(0.12, 1.1, 0.95), iron, Vector3(x, -0.05, 0)))
			R.add_child(mi(box(0.22, 0.26, 0.1), std("ffcc4d", 1.0, 0.25), Vector3(0, 0.05, 0.5)))
		"cache":
			var gold := std("ffcc4d", 1.0, 0.22, "ffa020", 0.3)
			R.add_child(mi(box(1.4, 0.7, 0.9), rock_mat("6a3a2a", "3a1a12", "000000", 0.0, 0.0, 0.0, 0.0, 0.7, 5.0), Vector3(0, -0.25, 0)))
			R.add_child(mi(cyl(0.45, 0.45, 1.4, 16), rock_mat("7a4430", "3a1a12", "000000", 0.0, 0.0, 0.0, 0.0, 0.7, 5.0), Vector3(0, 0.1, 0), Vector3(1, 0, 0)))
			for x in [-0.5, 0.0, 0.5]:
				R.add_child(mi(box(0.1, 1.1, 0.95), gold, Vector3(x, -0.05, 0)))
			R.add_child(mi(sph(12), gem_mat("ff5a6a", "8a1a2a", 1.0, 0.05, 0.3), Vector3(0, 0.05, 0.5), Vector3.UP, Vector3.ONE * 0.2))
		"planter":
			R.add_child(mi(box(1.4, 0.4, 1.4), wood, Vector3(0, -0.45, 0)))
			R.add_child(mi(box(1.2, 0.1, 1.2), rock_mat("3a2a1a", "1e140c", "000000", 0.0, 0.0, 0.0, 0.0, 1.0, 6.0), Vector3(0, -0.22, 0)))
		"waystone":
			R.add_child(mi(rock_mesh(s, 2, 0.06, Vector3(0.45, 1.2, 0.4), 0.9), stone, Vector3(0, 0.05, 0)))
			R.add_child(mi(rock_mesh(s + 1, 1, 0.2, Vector3(0.7, 0.2, 0.6)), stone, Vector3(0, -1.05, 0)))
			R.add_child(mi(torus(0.18, 0.26), std("8ae0ff", 0.0, 0.3, "8ae0ff", 5.0), Vector3(0, 0.3, 0.38), Vector3(0, 0.3, 1)))
			R.add_child(mi(sph(12), std("dff8ff", 0.0, 0.2, "8ae0ff", 6.0), Vector3(0, 1.25, 0), Vector3.UP, Vector3.ONE * 0.2))
		"door":
			R.add_child(mi(box(1.4, 1.6, 0.2), wood, Vector3(0, 0, 0)))
			for y in [-0.5, 0.5]:
				R.add_child(mi(box(1.45, 0.14, 0.24), iron, Vector3(0, y, 0)))
			R.add_child(mi(torus(0.08, 0.13), std("ffcc4d", 1.0, 0.25), Vector3(0.45, 0, 0.14), Vector3(0, 0, 1)))
		"pot":
			R.add_child(mi(sph(20), rock_mat("b07a50", "6a4228", "e0c090", 0.1, 0.0, 0.0, 0.0, 0.7, 3.0), Vector3(0, -0.25, 0), Vector3.UP, Vector3(1.0, 1.0, 1.0)))
			R.add_child(mi(cyl(0.26, 0.32, 0.3, 16), rock_mat("a06a44", "5a3a22"), Vector3(0, 0.35, 0)))
			R.add_child(mi(torus(0.24, 0.34), rock_mat("a06a44", "5a3a22"), Vector3(0, 0.5, 0)))
		"roots":
			for i in 6:
				var a := TAU * i / 6.0 + rng.randf() * 0.4
				var dir := Vector3(cos(a) * 0.6, 1.0, sin(a) * 0.6)
				R.add_child(mi(prism(6, 0.12, rng.randf_range(0.6, 1.1), 0.25, 0.05), rock_mat("8a6040", "4a2e1a", "c08a5a", 0.2, 0.0, 0.0, 0.0, 0.8, 4.0), Vector3(cos(a) * 0.3, -0.75, sin(a) * 0.3), dir))
			R.add_child(mi(rock_mesh(s, 1, 0.3, Vector3(0.5, 0.2, 0.45)), rock_mat("5a3e28", "2e1e12"), Vector3(0, -0.75, 0)))
		"fiberweed":
			for i in 14:
				var dir := Vector3(rng.randf_range(-0.6, 0.6), 1, rng.randf_range(-0.6, 0.6))
				R.add_child(mi(prism(4, 0.04, rng.randf_range(0.7, 1.3), 0.2, 0.01), std("a0b860", 0.0, 0.6, "6a8a30", 0.15), Vector3(rng.randf_range(-0.25, 0.25), -0.8, rng.randf_range(-0.25, 0.25)), dir))
		"hearth":
			for i in 10:
				var a := TAU * i / 10.0
				R.add_child(mi(rock_mesh(s + i, 2, 0.12, Vector3(0.34, 0.3, 0.3), 0.8), rock_mat("8a6a52", "4e3a2a", "ffb060", 0.15, 1.0), Vector3(cos(a) * 0.82, -0.55, sin(a) * 0.82)))
			R.add_child(mi(cyl(0.75, 0.8, 0.2, 24), rock_mat("2a1a12", "120a06", "ff8a2a", 0.6, 2.5), Vector3(0, -0.6, 0)))
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				R.add_child(mi(cyl(0.08, 0.1, 1.0, 8), wood, Vector3(cos(a) * 0.25, -0.35, sin(a) * 0.25), Vector3(-cos(a), 1.6, -sin(a))))
			flame(R, Vector3(0, 0.0, 0), 1.6, "ff8a2a")
			flame(R, Vector3(0.25, -0.1, 0.15), 0.8, "ffb04a")
			flame(R, Vector3(-0.25, -0.15, -0.1), 0.7, "ffb04a")
		"wick":
			flame(R, Vector3(0, -0.4, 0), 2.6, "ff8a2a")
			for x in [-0.25, 0.25]:
				R.add_child(mi(sph(12), std("2a1206", 0.0, 0.3), Vector3(x, 0.05, 0.42), Vector3.UP, Vector3(0.16, 0.22, 0.1)))
				R.add_child(mi(sph(8), std("ffffff", 0.0, 0.2, "ffffff", 2.0), Vector3(x + 0.04, 0.1, 0.47), Vector3.UP, Vector3.ONE * 0.05))
		_:
			if id.begins_with("altar_"):
				var r := int(id.substr(6))
				var gc: String = D.GEMS[mini(r, D.GEMS.size() - 1)]["c"]
				R.add_child(mi(cyl(0.9, 1.0, 0.25, 8), stone, Vector3(0, -0.75, 0)))
				R.add_child(mi(cyl(0.55, 0.7, 0.5, 8), stone, Vector3(0, -0.4, 0)))
				for i in 4:
					var a := TAU * i / 4.0 + 0.78
					R.add_child(mi(prism(4, 0.12, 0.9, 0.3, 0.06), rock_mat("4a3a3a", "1e1414", "ff3a5a", 0.3, 1.2), Vector3(cos(a) * 0.75, -0.7, sin(a) * 0.75)))
				R.add_child(mi(prism(6, 0.22, 0.6, 0.35, 0.16), gem_mat(Color(gc).lightened(0.3).to_html(false), gc, 1.4, 0.04, 0.3), Vector3(0, -0.12, 0)))
				R.add_child(mi(torus(0.5, 0.56), std("ff4a5a", 0.0, 0.3, "ff4a5a", 3.0), Vector3(0, 0.25, 0), Vector3(0.2, 1, 0.3)))
			elif id.begins_with("plant_"):
				return plant(id.substr(6))
			elif id.begins_with("rock_"):
				var b := id.substr(5)
				for B in D.BIOMES:
					if B["id"] == b:
						var p: Array = WALLS[B["wall"]]
						R.add_child(mi(rock_mesh(s, 2, 0.3, Vector3(0.75, 0.6, 0.7)), gmat([Color(p[0]).lightened(0.1).to_html(false), p[1], p[2], p[3], p[4]]), Vector3(0, -0.35, 0)))
						R.add_child(mi(rock_mesh(s + 1, 1, 0.3, Vector3(0.35, 0.3, 0.3)), gmat(p), Vector3(0.55, -0.6, 0.3)))
	return R


func plant(food: String) -> Node3D:
	rng.seed = hash(food) + 5
	var R := Node3D.new()
	var col: String = D.FOODS[food][1]
	var c := Color(col)
	var glow := std(col, 0.0, 0.45, col, 1.4)
	match food:
		"glowcap", "sporecap":
			for i in 3:
				var at := Vector3(rng.randf_range(-0.4, 0.4), -0.8, rng.randf_range(-0.3, 0.3)) if i > 0 else Vector3(0, -0.8, 0)
				var sz := 1.0 if i == 0 else rng.randf_range(0.5, 0.7)
				R.add_child(mi(cyl(0.08 * sz, 0.12 * sz, 0.8 * sz, 10), std("e8e0c8", 0.0, 0.7), at + Vector3(0, 0.4 * sz, 0)))
				var cap := sph(18)
				cap.is_hemisphere = true
				R.add_child(mi(cap, std(col, 0.0, 0.35, col, 1.8 if food == "glowcap" else 0.6), at + Vector3(0, 0.78 * sz, 0), Vector3.UP, Vector3(0.55, 0.38, 0.55) * sz))
		"firebloom", "duskbloom", "starpetal":
			R.add_child(mi(cyl(0.04, 0.06, 1.0, 8), std("3a6a2a", 0.0, 0.7), Vector3(0, -0.4, 0)))
			for i in 6:
				var a := TAU * i / 6.0
				var dir := Vector3(cos(a), 0.6, sin(a))
				R.add_child(mi(sph(12), std(col, 0.0, 0.4, col, 1.6), Vector3(0, 0.12, 0) + dir * 0.25, dir, Vector3(0.2, 0.08, 0.42)))
			R.add_child(mi(sph(12), std("fff4c0", 0.0, 0.3, "ffe080", 3.0), Vector3(0, 0.15, 0), Vector3.UP, Vector3.ONE * 0.16))
			for i in 2:
				R.add_child(mi(sph(10), std("4a8a3a", 0.0, 0.6), Vector3(0.12 - i * 0.24, -0.55, 0), Vector3(1 - i * 2, 1, 0), Vector3(0.12, 0.04, 0.3)))
		"lakereed":
			for i in 7:
				var dir := Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3))
				var at := Vector3(rng.randf_range(-0.3, 0.3), -0.85, rng.randf_range(-0.2, 0.2))
				R.add_child(mi(cyl(0.025, 0.04, rng.randf_range(1.0, 1.5), 6), std("4a9a6a", 0.0, 0.6), at + dir * 0.6, dir))
				if i % 2 == 0:
					R.add_child(mi(cyl(0.07, 0.07, 0.3, 8), std("8a5a3a", 0.0, 0.7, col, 0.3), at + dir * 1.15, dir))
		"goldmoss":
			for i in 6:
				var at := Vector3(rng.randf_range(-0.45, 0.45), -0.7, rng.randf_range(-0.35, 0.35))
				R.add_child(mi(rock_mesh(rng.randi(), 1, 0.25, Vector3(0.3, 0.18, 0.3)), rock_mat(col, "8a6a20", "fff0a0", 0.3, 1.0, 0.0, 0.0, 0.7, 6.0), at))
		"frostberry":
			R.add_child(mi(rock_mesh(rng.randi(), 1, 0.3, Vector3(0.6, 0.35, 0.55)), std("3a6a5a", 0.0, 0.7), Vector3(0, -0.6, 0)))
			for i in 7:
				var p := surface_pt(0.4) * 0.5 + Vector3(0, -0.45, 0)
				R.add_child(mi(sph(12), gem_mat(c.lightened(0.3).to_html(false), col, 0.8, 0.1, 0.0), p, Vector3.UP, Vector3.ONE * 0.2))
	return R


# ---------------- items ----------------

func ingot(col: String) -> Node3D:
	var R := Node3D.new()
	var m := std(col, 1.0, 0.25, col, 0.1)
	for i in 2:
		var b := box(1.1, 0.32, 0.5)
		var n := mi(b, m, Vector3(-0.1 + i * 0.2, -0.2 + i * 0.36, 0.05 - i * 0.1))
		n.rotation.y = 0.3 + i * 0.15
		R.add_child(n)
	return R


func tool_pick(col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var head := std(col, 0.95, 0.3, col, 0.12 if t < 3 else 0.4)
	var handle := rock_mat("8a6040", "4e3220", "2a1a0e", 0.12, 0.0, 0.0, 0.0, 0.8, 5.0)
	var root := Node3D.new()
	root.add_child(mi(cyl(0.07, 0.08, 1.8, 10), handle, Vector3(0, -0.1, 0)))
	root.add_child(mi(prism(4, 0.14, 0.75, 0.25, 0.04), head, Vector3(0.08, 0.75, 0), Vector3(1, 0.25, 0)))
	root.add_child(mi(prism(4, 0.14, 0.75, 0.25, 0.04), head, Vector3(-0.08, 0.75, 0), Vector3(-1, 0.25, 0)))
	root.add_child(mi(box(0.3, 0.3, 0.3), head, Vector3(0, 0.75, 0)))
	if t >= 5:
		root.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, col, 4.0), Vector3(0, 0.75, 0.16), Vector3.UP, Vector3.ONE * 0.12))
	root.rotation = Vector3(-1.05, 0, -0.7)
	R.add_child(root)
	return R


func tool_sword(col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var root := Node3D.new()
	var blade := std(col, 0.95, 0.22, col, 0.1 if t < 3 else 0.5)
	if t == 0:
		root.add_child(mi(rock_mesh(rng.randi(), 1, 0.25, Vector3(0.22, 0.9, 0.22)), rock_mat("8a6040", "4e3220"), Vector3(0, 0.3, 0)))
		root.add_child(mi(cyl(0.06, 0.07, 0.6, 8), rock_mat("6a4a30", "3a2414"), Vector3(0, -0.7, 0)))
	else:
		root.add_child(mi(prism(4, 0.16, 1.5, 0.3, 0.1), blade, Vector3(0, -0.1, 0), Vector3.UP, Vector3(1.0, 1.0, 0.3)))
		root.add_child(mi(box(0.7, 0.1, 0.14), std("3a3028", 0.9, 0.35) if t < 5 else std("ffcc4d", 1.0, 0.25), Vector3(0, -0.15, 0)))
		root.add_child(mi(cyl(0.06, 0.06, 0.45, 8), rock_mat("5a3a24", "2a1a0e"), Vector3(0, -0.42, 0)))
		root.add_child(mi(sph(10), std(col, 0.95, 0.3), Vector3(0, -0.68, 0), Vector3.UP, Vector3.ONE * 0.14))
	root.rotation = Vector3(-1.05, 0, -0.75)
	R.add_child(root)
	return R


func tool_ranged(col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var root := Node3D.new()
	var wood := rock_mat("8a6040", "4e3220", "2a1a0e", 0.12, 0.0, 0.0, 0.0, 0.8, 5.0)
	var metal := std(col, 0.95, 0.3, col, 0.3)
	if t == 1:
		root.add_child(mi(cyl(0.06, 0.07, 0.9, 8), wood, Vector3(0, -0.4, 0)))
		for x in [-0.25, 0.25]:
			root.add_child(mi(cyl(0.05, 0.06, 0.7, 8), wood, Vector3(x, 0.3, 0), Vector3(x * 2.0, 1, 0)))
		root.add_child(mi(box(0.6, 0.06, 0.04), std("6a4a2a", 0.0, 0.8), Vector3(0, 0.55, 0)))
	elif t >= 7:
		root.add_child(mi(cyl(0.06, 0.08, 1.8, 10), metal, Vector3(0, -0.2, 0)))
		root.add_child(mi(sph(18), gem_mat(Color(col).lightened(0.4).to_html(false), col, 1.4, 0.04, 0.3), Vector3(0, 0.85, 0), Vector3.UP, Vector3.ONE * 0.45))
		root.add_child(mi(torus(0.28, 0.34), metal, Vector3(0, 0.85, 0), Vector3(1, 0.2, 0)))
	else:
		var arc := torus(0.95, 1.08)
		var bow := mi(arc, wood if t < 4 else metal, Vector3(-0.2, 0, 0), Vector3(0, 0, 1), Vector3(1, 1, 0.6))
		R.add_child(bow)
		var cut := mi(box(1.2, 2.4, 1.0), std("000000"), Vector3(-0.85, 0, 0))
		cut.visible = false
		root.add_child(mi(cyl(0.045, 0.045, 1.9, 4), std("e8e0c8", 0.0, 0.5), Vector3(-0.55, 0, 0)))
		root.add_child(mi(cyl(0.07, 0.07, 1.5, 6), wood, Vector3(0.05, 0, 0), Vector3(1, 0, 0)))
		root.add_child(mi(prism(4, 0.08, 0.2, 0.15, 0.01), metal, Vector3(0.8, 0, 0), Vector3(1, 0, 0)))
		# keep only the right half of the bow arc
		R.remove_child(bow)
		bow.free()
		for i in 9:
			var a := -1.2 + i * 0.3
			root.add_child(mi(sph(8), wood if t < 4 else metal, Vector3(cos(a) * 0.45 - 0.55, sin(a) * 0.95, 0), Vector3.UP, Vector3(0.2, 0.28, 0.2)))
	root.rotation = Vector3(-1.05, 0, -0.7)
	R.add_child(root)
	return R


func tool_staff(col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var root := Node3D.new()
	var wood := rock_mat("6a4a30", "3a2414", "2a1a0e", 0.12, 0.0, 0.0, 0.0, 0.8, 5.0)
	var metal := std(col, 0.95, 0.3, col, 0.3)
	var orb := gem_mat(Color(col).lightened(0.45).to_html(false), col, 1.8, 0.04, 0.3)
	var long: bool = t % 2 == 1 and t > 1
	var h: float = 1.9 if long else 1.3
	root.add_child(mi(cyl(0.06, 0.08, h, 10), wood if t < 5 else metal, Vector3(0, -0.2, 0)))
	root.add_child(mi(sph(18), orb, Vector3(0, h * 0.5 - 0.05, 0), Vector3.UP, Vector3.ONE * (0.5 if long else 0.4)))
	if t >= 3:
		root.add_child(mi(torus(0.24, 0.31), metal, Vector3(0, h * 0.5 - 0.05, 0), Vector3(1, 0.3, 0)))
	if t >= 5:
		for i in 3:
			var a := TAU * i / 3.0
			var dir := Vector3(cos(a), 0.8, sin(a)).normalized()
			root.add_child(mi(prism(4, 0.06, 0.4, 0.25, 0.01), metal, Vector3(0, h * 0.5 - 0.3, 0) + dir * 0.18, dir))
	root.add_child(mi(torus(0.07, 0.11), metal, Vector3(0, h * 0.5 - 0.4, 0)))
	root.rotation = Vector3(-1.05, 0, -0.7)
	R.add_child(root)
	return R


func tool_rod(col: String) -> Node3D:
	var R := Node3D.new()
	var root := Node3D.new()
	var shaft: Material = rock_mat("8a6040", "4e3220", "2a1a0e", 0.12, 0.0, 0.0, 0.0, 0.8, 5.0) if col == "a0704a" else std(col, 0.9, 0.35, col, 0.15)
	root.add_child(mi(cyl(0.035, 0.07, 2.1, 8), shaft, Vector3(0, 0, 0)))
	root.add_child(mi(cyl(0.09, 0.09, 0.5, 10), std("3a2a20", 0.0, 0.8), Vector3(0, -0.8, 0)))
	root.add_child(mi(cyl(0.18, 0.18, 0.12, 16), std("c8c0b0", 0.9, 0.3), Vector3(0.14, -0.5, 0), Vector3(1, 0, 0)))
	root.add_child(mi(cyl(0.012, 0.012, 1.2, 4), std("f0f0e8", 0.0, 0.4), Vector3(0.32, 0.5, 0), Vector3(-0.35, 1, 0)))
	root.add_child(mi(sph(10), std("e9473f", 0.1, 0.4), Vector3(0.5, -0.05, 0), Vector3.UP, Vector3.ONE * 0.16))
	root.rotation = Vector3(-1.05, 0, -0.6)
	R.add_child(root)
	return R


func tome(col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var cover := std(Color(col).darkened(0.35).to_html(false), 0.2, 0.6)
	R.add_child(mi(box(1.25, 1.55, 0.4), cover))
	R.add_child(mi(box(1.15, 1.45, 0.3), std("efe2c4", 0.0, 0.9), Vector3(0.06, 0, 0)))
	R.add_child(mi(box(0.12, 1.6, 0.44), std("3a2a20", 0.4, 0.6), Vector3(-0.62, 0, 0)))
	R.add_child(mi(sph(14), gem_mat(Color(col).lightened(0.4).to_html(false), col, 2.2, 0.04, 0.2), Vector3(0.05, 0.05, 0.24), Vector3.UP, Vector3(0.38, 0.38, 0.18)))
	R.add_child(mi(torus(0.24, 0.3), std("ffcc4d", 1.0, 0.25), Vector3(0.05, 0.05, 0.22), Vector3(0, 0, 1)))
	R.rotation = Vector3(-0.35, 0.45, 0.1)
	return R


func fish_body(col: String, belly: String, id: String) -> Node3D:
	var R := Node3D.new()
	var skin := gem_mat(Color(col).lightened(0.15).to_html(false), col, 0.35 if id.ends_with("eel") or id.ends_with("jelly") else 0.15, 0.25, 0.2)
	var root := Node3D.new()
	if id.ends_with("jelly"):
		var dome := sph(24)
		dome.is_hemisphere = true
		root.add_child(mi(dome, gem_mat(Color(col).lightened(0.4).to_html(false), col, 1.2, 0.1, 0.0), Vector3(0, 0.1, 0), Vector3.UP, Vector3(1.1, 0.9, 1.1)))
		for i in 5:
			root.add_child(mi(cyl(0.04, 0.02, 0.9, 6), std(belly, 0.0, 0.4, belly, 0.8), Vector3(-0.5 + i * 0.25, -0.35, 0), Vector3(0.15 * (i - 2), 1, 0)))
		R.add_child(root)
		return R
	var eel: bool = id.ends_with("eel")
	var len: float = 2.2 if eel else 1.5
	var tall: float = 0.38 if eel else (0.85 if id.ends_with("ray") else 0.7)
	root.add_child(mi(sph(24), skin, Vector3.ZERO, Vector3.UP, Vector3(len, tall, 0.5)))
	root.add_child(mi(sph(18), std(belly, 0.1, 0.5), Vector3(0.05, -tall * 0.18, 0.06), Vector3.UP, Vector3(len * 0.8, tall * 0.55, 0.46)))
	root.add_child(mi(prism(3, 0.42, 0.55, 0.3, 0.02), skin, Vector3(-len * 0.5 - 0.05, 0, 0), Vector3(-1, 0, 0), Vector3(1, 1, 0.25)))
	root.add_child(mi(prism(3, 0.22, 0.45, 0.25, 0.02), skin, Vector3(0, tall * 0.45, 0), Vector3(-0.4, 1, 0), Vector3(1, 1, 0.2)))
	root.add_child(mi(sph(10), std("101010", 0.5, 0.2), Vector3(len * 0.33, tall * 0.1, 0.2), Vector3.UP, Vector3.ONE * 0.13))
	root.add_child(mi(sph(8), std("ffffff", 0.0, 0.2, "ffffff", 0.6), Vector3(len * 0.35, tall * 0.14, 0.27), Vector3.UP, Vector3.ONE * 0.05))
	root.rotation = Vector3(-1.1, 0, 0.35)
	R.add_child(root)
	return R


func armour(slot: String, col: String, t: int) -> Node3D:
	var R := Node3D.new()
	var m := std(col, 0.95, 0.3, col, 0.08 if t < 4 else 0.25)
	var trim := std("3a3028", 0.9, 0.4) if t < 5 else std("ffcc4d", 1.0, 0.25)
	match slot:
		"helm":
			var dome := sph(24)
			dome.is_hemisphere = true
			R.add_child(mi(dome, m, Vector3(0, -0.25, 0), Vector3.UP, Vector3(0.85, 0.95, 0.85)))
			R.add_child(mi(torus(0.78, 0.9), trim, Vector3(0, -0.22, 0)))
			R.add_child(mi(box(0.12, 0.55, 0.12), trim, Vector3(0, -0.35, 0.8)))
			if t >= 3:
				R.add_child(mi(prism(4, 0.1, 0.5, 0.3, 0.02), m, Vector3(0, 0.6, 0)))
		"chest":
			R.add_child(mi(rock_mesh(rng.randi(), 2, 0.04, Vector3(0.75, 0.85, 0.5), 0.8), m, Vector3(0, -0.1, 0)))
			for x in [-0.75, 0.75]:
				R.add_child(mi(sph(16), m, Vector3(x, 0.45, 0), Vector3.UP, Vector3(0.6, 0.45, 0.6)))
			R.add_child(mi(box(1.0, 0.14, 0.55), trim, Vector3(0, -0.6, 0.05)))
			R.add_child(mi(sph(10), gem_mat(Color(col).lightened(0.4).to_html(false), col, 1.0, 0.05, 0.3), Vector3(0, 0.2, 0.5), Vector3.UP, Vector3.ONE * 0.2))
		"boots":
			for x in [-0.4, 0.4]:
				R.add_child(mi(cyl(0.22, 0.25, 0.7, 12), m, Vector3(x, 0.05, -0.1)))
				R.add_child(mi(box(0.42, 0.22, 0.7), m, Vector3(x, -0.4, 0.1)))
				R.add_child(mi(torus(0.2, 0.28), trim, Vector3(x, 0.38, -0.1)))
	R.rotation.y = 0.3
	return R


func item(id: String) -> Node3D:
	rng.seed = hash(id) + 77
	var R := Node3D.new()
	var I: Dictionary = D.ITEMS[id]
	var col: String = I["c"]
	var k: String = I["k"]
	if id.ends_with("_bar"):
		return ingot(col)
	if id.ends_with("_ore"):
		R.add_child(mi(rock_mesh(rng.randi(), 2, 0.3, Vector3(0.75, 0.6, 0.7)), rock_mat("6a6058", "3a3430", col, 0.35, 0.5, 0.0, 0.9)))
		nuggets(R, std(col, 0.95, 0.3, col, 0.2), 5, 0.75, 0.62, 0.16, 0.26)
		return R
	if id.ends_with("_charm"):
		var g: String = id.substr(0, id.length() - 6)
		R.add_child(mi(torus(0.42, 0.56), std("ffcc4d", 1.0, 0.22), Vector3(0, -0.1, 0), Vector3(0, 0.4, 1)))
		R.add_child(mi(prism(8, 0.28, 0.3, 0.25, 0.2), gem_mat(Color(col).lightened(0.35).to_html(false), col, 1.0, 0.04, 0.3), Vector3(0, 0.45, 0.1)))
		R.add_child(mi(cyl(0.02, 0.02, 0.6, 4), std("e8e0c8", 0.8, 0.4), Vector3(0, 0.85, 0)))
		return R
	if k in ["pick"]:
		return tool_pick(col, int(I["tier"]))
	if k == "sword":
		if id == "rootbreaker":
			var root := Node3D.new()
			root.add_child(mi(cyl(0.07, 0.08, 1.6, 10), rock_mat("6a4a30", "3a2414"), Vector3(0, -0.2, 0)))
			root.add_child(mi(rock_mesh(rng.randi(), 2, 0.25, Vector3(0.55, 0.4, 0.4)), rock_mat("8a5a3a", "3a2414", "ffb060", 0.3, 0.8), Vector3(0, 0.7, 0)))
			root.rotation = Vector3(-1.05, 0, -0.75)
			R.add_child(root)
			return R
		return tool_sword(col, int(I["tier"]))
	if k == "ranged" and I.get("magic", false):
		return tool_staff(col, int(I["tier"]))
	if k == "ranged":
		return tool_ranged(col, int(I["tier"]))
	if I.get("fish", false):
		return fish_body(col, I["c2"], id)
	if k == "rod":
		return tool_rod(col)
	if k == "tome":
		return tome(col, int(I["tier"]))
	if id == "blast_charge":
		for i in 3:
			R.add_child(mi(cyl(0.2, 0.2, 1.2, 14), std("c83a2a", 0.2, 0.6), Vector3(-0.38 + i * 0.38, -0.1, 0)))
		R.add_child(mi(torus(0.62, 0.72), std("3a3028", 0.6, 0.5), Vector3(0, -0.1, 0), Vector3(0, 0, 1), Vector3(1, 1, 0.5)))
		R.add_child(mi(cyl(0.03, 0.03, 0.5, 6), std("c0a070", 0.0, 0.8), Vector3(0.1, 0.65, 0), Vector3(0.4, 1, 0)))
		flame(R, Vector3(0.25, 0.92, 0), 0.32)
		R.rotation = Vector3(0.2, 0.3, 0)
		return R
	if id == "fire_flask":
		R.add_child(mi(sph(24), gem_mat("ffd060", "ff6a1a", 2.2, 0.05, 0.1), Vector3(0, -0.3, 0), Vector3.UP, Vector3.ONE * 1.1))
		R.add_child(mi(cyl(0.16, 0.2, 0.5, 12), gem_mat("e8f4ff", "8aa0b0", 0.2, 0.05, 0.0), Vector3(0, 0.45, 0)))
		R.add_child(mi(cyl(0.03, 0.03, 0.4, 6), std("e8e0c8", 0.0, 0.8), Vector3(0, 0.85, 0)))
		flame(R, Vector3(0, 1.05, 0), 0.3)
		return R
	if k in ["helm", "chest", "boots"]:
		return armour(k, col, int(I["tier"]))
	if k == "lantern":
		R.add_child(mi(cyl(0.38, 0.42, 0.9, 6), gem_mat(Color(col).lightened(0.5).to_html(false), col, 2.0, 0.1, 0.0)))
		R.add_child(mi(cyl(0.1, 0.46, 0.25, 6), std("3a3a40", 0.9, 0.3), Vector3(0, 0.55, 0)))
		R.add_child(mi(cyl(0.46, 0.46, 0.1, 6), std("3a3a40", 0.9, 0.3), Vector3(0, -0.5, 0)))
		R.add_child(mi(torus(0.16, 0.22), std("3a3a40", 0.9, 0.3), Vector3(0, 0.82, 0), Vector3(0, 0, 1)))
		return R
	match id:
		"wood":
			for i in 3:
				var n := mi(cyl(0.22, 0.22, 1.5, 12), rock_mat("8a6040", "4e3220", "c09060", 0.1, 0.0, 0.0, 0.0, 0.8, 4.0), Vector3(-0.25 + (i % 2) * 0.5, -0.25 + (i / 2) * 0.38, 0), Vector3(1, 0, 0.3))
				R.add_child(n)
		"fiber":
			for i in 12:
				R.add_child(mi(cyl(0.025, 0.025, 1.5, 4), std("b8c070", 0.0, 0.7), Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.1, 0.1), 0), Vector3(1, rng.randf_range(-0.15, 0.15), 0.3)))
			R.add_child(mi(torus(0.14, 0.2), std("8a6a3a", 0.0, 0.8), Vector3.ZERO, Vector3(1, 0, 0.3)))
		"stone":
			R.add_child(mi(rock_mesh(rng.randi(), 2, 0.3, Vector3(0.6, 0.45, 0.55)), rock_mat("8a8278", "4e4842"), Vector3(-0.2, 0, 0)))
			R.add_child(mi(rock_mesh(rng.randi(), 1, 0.3, Vector3(0.35, 0.3, 0.3)), rock_mat("7a7268", "4e4842"), Vector3(0.45, -0.2, 0.2)))
		"torch":
			return obj("torch")
		"return_rune":
			R.add_child(mi(rock_mesh(rng.randi(), 2, 0.05, Vector3(0.6, 0.8, 0.2), 0.9), rock_mat("6a6470", "3a3640")))
			R.add_child(mi(torus(0.25, 0.32), std("ffb04a", 0.0, 0.3, "ffb04a", 4.0), Vector3(0, 0, 0.2), Vector3(0, 0, 1)))
			R.add_child(mi(box(0.06, 0.4, 0.05), std("ffb04a", 0.0, 0.3, "ffb04a", 4.0), Vector3(0, 0, 0.22)))
		"bomb":
			R.add_child(mi(sph(24), std("2a2a30", 0.7, 0.35), Vector3(0, -0.1, 0), Vector3.UP, Vector3.ONE * 1.3))
			R.add_child(mi(cyl(0.12, 0.14, 0.2, 10), std("6a6a70", 0.9, 0.3), Vector3(0, 0.6, 0)))
			R.add_child(mi(cyl(0.03, 0.03, 0.35, 6), std("c0a070", 0.0, 0.8), Vector3(0.1, 0.8, 0), Vector3(0.4, 1, 0)))
			flame(R, Vector3(0.2, 1.0, 0), 0.35)
		"wall_wood":
			R.add_child(mi(box(1.3, 1.0, 1.0), rock_mat("8a6040", "4a3020", "2a1a0e", 0.15, 0.0, 0.0, 0.0, 0.8, 5.0)))
		"wall_brick":
			R.add_child(mi(box(1.3, 1.0, 1.0), rock_mat("8a8680", "4c4844", "000000", 0.0, 0.0, 0.0, 0.0, 0.9, 4.0)))
		_:
			if k == "food" and D.FOODS.has(id):
				return food(id)
			if k == "food":
				# meal in a bowl
				R.add_child(mi(sph(24), rock_mat("c08a5a", "7a5232"), Vector3(0, -0.3, 0), Vector3.UP, Vector3(1.6, 0.9, 1.6)))
				R.add_child(mi(cyl(0.72, 0.72, 0.08, 24), std(col, 0.0, 0.3, col, 0.5), Vector3(0, 0.08, 0)))
				R.add_child(mi(torus(0.7, 0.82), rock_mat("c08a5a", "7a5232"), Vector3(0, 0.1, 0)))
				for i in 4:
					R.add_child(mi(sph(10), std(Color(col).darkened(0.2).to_html(false), 0.0, 0.5), Vector3(rng.randf_range(-0.4, 0.4), 0.15, rng.randf_range(-0.4, 0.4)), Vector3.UP, Vector3.ONE * 0.22))
				return R
			if k == "potion":
				R.add_child(mi(sph(24), gem_mat(Color(col).lightened(0.3).to_html(false), col, 1.0, 0.05, 0.1), Vector3(0, -0.3, 0), Vector3.UP, Vector3.ONE * 1.1))
				R.add_child(mi(cyl(0.16, 0.2, 0.5, 12), gem_mat("e8f4ff", "8aa0b0", 0.2, 0.05, 0.0), Vector3(0, 0.45, 0)))
				R.add_child(mi(cyl(0.18, 0.16, 0.18, 12), rock_mat("8a6040", "4e3220"), Vector3(0, 0.75, 0)))
				return R
			if D.GEMS.any(func(g): return g["id"] == id):
				crystals(R, gem_mat(Color(col).lightened(0.35).to_html(false), col, 0.9, 0.04, 0.3), 3, Vector3(0, -0.6, 0), 0.6, 0.9, 1.4, 0.18, 0.28, 6, 1.0)
				return R
			if D.MATS.has(id):
				return mat_item(id, col)
			R.add_child(mi(sph(16), std(col, 0.3, 0.4)))
	return R


func food(id: String) -> Node3D:
	var R := Node3D.new()
	var col: String = D.FOODS[id][1]
	match id:
		"glowcap", "sporecap":
			R.add_child(mi(cyl(0.18, 0.24, 0.8, 12), std("e8e0c8", 0.0, 0.7), Vector3(0, -0.35, 0)))
			var cap := sph(24)
			cap.is_hemisphere = true
			R.add_child(mi(cap, std(col, 0.0, 0.35, col, 1.6 if id == "glowcap" else 0.5), Vector3(0, 0.05, 0), Vector3.UP, Vector3(1.0, 0.7, 1.0)))
			for i in 5:
				var a := TAU * i / 5.0
				R.add_child(mi(sph(8), std("ffffff", 0.0, 0.4, "ffffff", 0.5), Vector3(cos(a) * 0.45, 0.45, sin(a) * 0.45), Vector3.UP, Vector3.ONE * 0.1))
		"frostberry":
			for i in 5:
				R.add_child(mi(sph(16), gem_mat(Color(col).lightened(0.3).to_html(false), col, 0.7, 0.1, 0.0), Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.2)), Vector3.UP, Vector3.ONE * 0.55))
			R.add_child(mi(sph(10), std("3a7a4a", 0.0, 0.6), Vector3(0, 0.5, 0), Vector3(0.3, 1, 0), Vector3(0.3, 0.06, 0.5)))
		"goldmoss":
			for i in 5:
				R.add_child(mi(rock_mesh(rng.randi(), 1, 0.3, Vector3(0.45, 0.3, 0.45)), rock_mat(col, "8a6a20", "fff0a0", 0.3, 1.0, 0.0, 0.0, 0.7, 6.0), Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.3, 0.2), 0)))
		"lakereed":
			for i in 4:
				R.add_child(mi(cyl(0.05, 0.06, 1.6, 8), std("4a9a6a", 0.0, 0.6), Vector3(-0.15 + i * 0.1, 0, 0), Vector3(0.3 - i * 0.2, 1, 0)))
			R.add_child(mi(cyl(0.12, 0.12, 0.45, 10), std("8a5a3a", 0.0, 0.7), Vector3(0.1, 0.55, 0), Vector3(0.1, 1, 0)))
		_:
			var p := plant(id)
			p.position = Vector3(0, 0.3, 0)
			p.scale = Vector3.ONE * 1.2
			R.add_child(p)
	return R


func mat_item(id: String, col: String) -> Node3D:
	var R := Node3D.new()
	var s := rng.randi()
	match id:
		"chitin":
			for i in 3:
				var sh := sph(18)
				sh.is_hemisphere = true
				R.add_child(mi(sh, rock_mat(col, "6a4a2a", "f0d0a0", 0.2, 0.0, 0.0, 0.0, 0.4, 4.0), Vector3(-0.3 + i * 0.3, -0.2 + i * 0.15, 0), Vector3(0.3, 1, 0.4), Vector3(0.6, 0.35, 0.8)))
		"spore_sac":
			R.add_child(mi(sph(24), gem_mat(col, "3a6a1a", 0.9, 0.15, 0.0), Vector3.ZERO, Vector3.UP, Vector3.ONE * 1.3))
			for i in 6:
				var p := surface_pt(0.0) * 0.62
				R.add_child(mi(sph(8), std("f0ffa0", 0.0, 0.3, "e0ff80", 2.0), p, Vector3.UP, Vector3.ONE * 0.12))
		"cinder_core":
			R.add_child(mi(rock_mesh(s, 2, 0.25, Vector3(0.75, 0.7, 0.7)), rock_mat("2e1a12", "120806", "ff7a2a", 1.0, 2.6)))
		"shell_plate":
			R.add_child(mi(sph(24), gem_mat(col, "2a6a80", 0.4, 0.2, 0.3), Vector3.ZERO, Vector3(0.3, 1, 0.5), Vector3(1.5, 0.3, 1.2)))
			for i in 4:
				R.add_child(mi(torus(0.3 + i * 0.12, 0.34 + i * 0.12), std("e8fbff", 0.4, 0.3), Vector3(0, 0.12, 0), Vector3(0.3, 1, 0.5)))
		"brass_cog":
			var brass := std("d4a63a", 1.0, 0.3)
			R.add_child(mi(cyl(0.62, 0.62, 0.3, 32), brass, Vector3.ZERO, Vector3(0, 1, 0.9)))
			for i in 10:
				var a := TAU * i / 10.0
				var dir := Vector3(cos(a), sin(a) * 0.74, sin(a) * -0.67)
				R.add_child(mi(box(0.2, 0.26, 0.32), brass, dir * 0.7, dir))
			R.add_child(mi(cyl(0.2, 0.2, 0.4, 24), std("3a3228", 0.9, 0.4), Vector3.ZERO, Vector3(0, 1, 0.9)))
		"hoarhide":
			R.add_child(mi(rock_mesh(s, 2, 0.2, Vector3(1.0, 0.3, 0.8)), rock_mat("eef4fa", "a8b8c8", "ffffff", 0.1, 0.0, 0.0, 0.0, 1.0, 8.0)))
			R.add_child(mi(torus(0.2, 0.3), std("6a4a2a", 0.0, 0.8), Vector3(0, 0.15, 0), Vector3(1, 0.2, 0)))
		"veil_silk":
			for i in 3:
				R.add_child(mi(torus(0.35 - i * 0.08, 0.6 - i * 0.08), gem_mat(col, "3a1a6a", 0.9, 0.3, 0.0), Vector3(0, -0.2 + i * 0.2, 0), Vector3(0.2 * i, 1, 0.3)))
		"star_mote":
			R.add_child(mi(sph(16), std("ffffff", 0.0, 0.2, col, 5.0), Vector3.ZERO, Vector3.UP, Vector3.ONE * 0.6))
			for i in 6:
				var a := TAU * i / 6.0
				var dir := Vector3(cos(a), sin(a), 0.3)
				R.add_child(mi(prism(4, 0.1, 0.5, 0.3, 0.01), gem_mat("fff8d0", col, 1.6, 0.04, 0.0), dir * 0.2, dir))
	return R


# ---------------- creatures ----------------

func creature(id: String) -> Node3D:
	rng.seed = hash(id) + 3
	var R := Node3D.new()
	var d: Dictionary = D.ENEMIES[id] if D.ENEMIES.has(id) else {"c": "e8c8a0"}
	var col: String = d["c"]
	var c := Color(col)
	var dark := c.darkened(0.45).to_html(false)
	var body := rock_mat(col, dark, c.lightened(0.4).to_html(false), 0.15, 0.4, 0.0, 0.0, 0.6, 3.0)
	var s := rng.randi()
	match id:
		"player":
			var cloak := rock_mat("2e5a6a", "16303a", "36f1dc", 0.06, 0.4, 0.0, 0.0, 0.8, 5.0)
			R.add_child(mi(cyl(0.2, 0.62, 1.05, 16), cloak, Vector3(0, -0.4, 0)))
			R.add_child(mi(sph(24), std("e8c8a8", 0.0, 0.6), Vector3(0, 0.38, 0.05), Vector3.UP, Vector3.ONE * 0.78))
			var hood := sph(24)
			hood.is_hemisphere = true
			R.add_child(mi(hood, cloak, Vector3(0, 0.42, -0.04), Vector3(0, 1, -0.35), Vector3(0.9, 0.95, 0.9)))
			for x in [-0.15, 0.15]:
				R.add_child(mi(sph(10), std("1a1410", 0.0, 0.3), Vector3(x, 0.4, 0.42), Vector3.UP, Vector3(0.09, 0.13, 0.06)))
			R.add_child(mi(torus(0.24, 0.36), rock_mat("ffb04a", "c0701a"), Vector3(0, 0.08, 0), Vector3(0, 1, 0.2)))
			R.add_child(mi(box(0.55, 0.6, 0.3), rock_mat("8a6040", "4e3220"), Vector3(0, -0.25, -0.45)))
			R.add_child(mi(cyl(0.1, 0.12, 0.22, 6), gem_mat("fff0c0", "ffb04a", 2.0, 0.1, 0.0), Vector3(0.45, -0.45, 0.2)))
			for x in [-0.22, 0.22]:
				R.add_child(mi(sph(10), std("3a2a1a", 0.0, 0.7), Vector3(x, -0.95, 0.12), Vector3.UP, Vector3(0.22, 0.14, 0.3)))
		"grub", "crawler", "slug":
			for i in 4:
				var t := i / 3.0
				R.add_child(mi(sph(18), body, Vector3(-0.6 + t * 1.2, -0.45 + sin(t * PI) * 0.12, -0.1 * i), Vector3.UP, Vector3.ONE * (0.62 + 0.18 * sin(t * PI))))
			eye(R, "ffe070" if id == "grub" else ("e0ff6a" if id == "crawler" else "fff0a0"), Vector3(0.6, -0.2, 0.28), 0.1)
			eye(R, "ffe070" if id == "grub" else ("e0ff6a" if id == "crawler" else "fff0a0"), Vector3(0.38, -0.15, 0.32), 0.09)
			if id == "crawler":
				for i in 6:
					var p := Vector3(rng.randf_range(-0.6, 0.6), -0.05, rng.randf_range(-0.2, 0.1))
					R.add_child(mi(sph(10), std("8ae06a", 0.0, 0.5, "aaff7a", 0.8), p, Vector3.UP, Vector3.ONE * 0.16))
			if id == "slug":
				R.get_child(0).material_override = rock_mat("ff8a40", "6a1a06", "fff070", 0.6, 2.0)
				for i in R.get_child_count():
					R.get_child(i).material_override = rock_mat("ff7a30", "5a1806", "fff070", 0.5, 1.8, 0.0, 0.0, 0.5, 3.0) if i < 4 else R.get_child(i).material_override
		"mite", "hound", "shade", "voidling":
			R.add_child(mi(rock_mesh(s, 2, 0.15, Vector3(0.6, 0.45, 0.5)), body, Vector3(0, -0.2, 0)))
			R.add_child(mi(sph(16), body, Vector3(0.48, -0.05, 0.1), Vector3.UP, Vector3.ONE * 0.55))
			var ec: String = {"mite": "ff7a3a", "hound": "ff4a4a", "shade": "c080ff", "voidling": "e0a0ff"}[id]
			eye(R, ec, Vector3(0.62, 0.02, 0.28), 0.08)
			eye(R, ec, Vector3(0.45, 0.04, 0.33), 0.07)
			for i in 4:
				var x := -0.35 + (i % 2) * 0.55
				var z := 0.22 if i < 2 else -0.22
				R.add_child(mi(cyl(0.04, 0.05, 0.55, 6), std(dark, 0.2, 0.6), Vector3(x, -0.55, z), Vector3(0, 1, z * 2.0)))
			if id == "hound":
				R.add_child(mi(prism(4, 0.06, 0.3, 0.1, 0.01), std("efe6d2", 0.0, 0.6), Vector3(0.75, -0.15, 0.18), Vector3(1, -0.2, 0)))
			if id in ["shade", "voidling"]:
				R.add_child(mi(sph(16), std(col, 0.0, 0.3, col, 1.5), Vector3(0, -0.2, 0), Vector3.UP, Vector3(1.0, 0.7, 0.8)))
		"husk", "wight", "cultist", "wraith":
			var robe := rock_mat(col, dark, c.lightened(0.3).to_html(false), 0.08, 0.3, 0.0, 0.0, 0.8, 5.0)
			R.add_child(mi(cyl(0.18, 0.58, 1.3, 14), robe, Vector3(0, -0.35, 0)))
			var hood := sph(20)
			hood.is_hemisphere = true
			R.add_child(mi(sph(20), std("0c0a0e", 0.0, 0.6), Vector3(0, 0.42, 0.08), Vector3.UP, Vector3.ONE * 0.62))
			R.add_child(mi(hood, robe, Vector3(0, 0.45, -0.02), Vector3(0, 1, -0.4), Vector3(0.75, 0.85, 0.75)))
			var ec: String = {"husk": "ffb04a", "wight": "8ae8ff", "cultist": "c080ff", "wraith": "ff8a4a"}[id]
			for x in [-0.12, 0.12]:
				R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, ec, 5.0), Vector3(x, 0.42, 0.36), Vector3.UP, Vector3.ONE * 0.1))
			if id in ["wight", "cultist"]:
				R.add_child(mi(cyl(0.04, 0.05, 1.6, 8), std("4a3a2a", 0.0, 0.7), Vector3(0.5, -0.1, 0.1)))
				R.add_child(mi(sph(14), std("ffffff", 0.0, 0.2, ec, 4.0), Vector3(0.5, 0.75, 0.1), Vector3.UP, Vector3.ONE * 0.25))
		"spitter", "shroom":
			var big := id == "shroom"
			R.add_child(mi(cyl(0.32 if big else 0.22, 0.42 if big else 0.3, 0.9, 14), std("e8dcc0", 0.0, 0.7), Vector3(0, -0.5, 0)))
			var cap := sph(24)
			cap.is_hemisphere = true
			R.add_child(mi(cap, rock_mat(col, dark, "fff0c0", 0.25, 0.5, 0.0, 0.0, 0.5, 3.0), Vector3(0, -0.05, 0), Vector3.UP, Vector3(1.0, 0.7, 1.0) * (1.25 if big else 1.0)))
			for i in 6:
				var a := TAU * i / 6.0
				R.add_child(mi(sph(8), std("fff8e0", 0.0, 0.4), Vector3(cos(a) * 0.5, 0.42, sin(a) * 0.5) * (1.2 if big else 1.0), Vector3.UP, Vector3.ONE * 0.13))
			for x in [-0.12, 0.12]:
				R.add_child(mi(sph(10), std("1a120a", 0.0, 0.4, "ffd060" if big else "a8ff60", 2.0), Vector3(x, -0.35, 0.3), Vector3.UP, Vector3.ONE * 0.1))
			if not big:
				R.add_child(mi(cyl(0.12, 0.08, 0.3, 10), std("c0e070", 0.0, 0.5), Vector3(0, -0.5, 0.35), Vector3(0, 0.2, 1)))
		"imp":
			R.add_child(mi(sph(20), rock_mat("ff6a30", "6a1a06", "fff070", 0.5, 1.8), Vector3(0, -0.2, 0), Vector3.UP, Vector3(0.9, 1.0, 0.85)))
			for x in [-0.3, 0.3]:
				R.add_child(mi(prism(4, 0.08, 0.45, 0.2, 0.01), std("2a1206", 0.5, 0.5), Vector3(x, 0.25, 0), Vector3(x * 1.5, 1, 0)))
				R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, "fff070", 5.0), Vector3(x * 0.5, 0.0, 0.4), Vector3.UP, Vector3.ONE * 0.12))
			flame(R, Vector3(0, 0.45, -0.1), 0.6)
		"crab", "beetle":
			var shell := sph(24)
			shell.is_hemisphere = true
			var sm := gem_mat(col, dark, 0.35, 0.2, 0.3) if id == "crab" else rock_mat(col, dark, "e8fbff", 0.2, 0.5, 0.3, 0.0, 0.4, 3.0)
			R.add_child(mi(shell, sm, Vector3(0, -0.4, 0), Vector3.UP, Vector3(1.3, 0.85, 1.05)))
			for i in 6:
				var side := -1.0 if i < 3 else 1.0
				var z := -0.35 + (i % 3) * 0.35
				R.add_child(mi(cyl(0.04, 0.06, 0.6, 6), std(dark, 0.4, 0.5), Vector3(side * 0.62, -0.55, z), Vector3(side, -0.4, 0)))
			if id == "crab":
				for x in [-0.45, 0.45]:
					R.add_child(mi(sph(12), sm, Vector3(x, -0.3, 0.7), Vector3.UP, Vector3(0.35, 0.25, 0.4)))
				crystals(R, gem_mat("e8fbff", col, 0.8, 0.04, 0.3), 4, Vector3(0, -0.05, -0.1), 0.6, 0.35, 0.6, 0.08, 0.12, 6, 1.0)
			else:
				for x in [-0.2, 0.2]:
					R.add_child(prism_node(Vector3(x, -0.25, 0.65), Vector3(x, 0.4, 1), std("e8f4ff", 0.6, 0.3)))
			for x in [-0.18, 0.18]:
				R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, "8ae8ff" if id == "beetle" else "ffe060", 4.0), Vector3(x, -0.25, 0.62), Vector3.UP, Vector3.ONE * 0.1))
		"wisp", "eye":
			R.add_child(mi(sph(24), gem_mat(c.lightened(0.3).to_html(false), col, 1.2 if id == "wisp" else 0.5, 0.05, 0.2), Vector3(0, -0.1, 0), Vector3.UP, Vector3.ONE * (0.85 if id == "wisp" else 1.2)))
			if id == "eye":
				R.add_child(mi(sph(20), std("fff0f4", 0.0, 0.3), Vector3(0, -0.05, 0.42), Vector3.UP, Vector3(0.6, 0.6, 0.3)))
				R.add_child(mi(sph(16), std("1a0a10", 0.0, 0.2, "ff2a6a", 2.0), Vector3(0, -0.05, 0.56), Vector3.UP, Vector3(0.26, 0.3, 0.12)))
				for i in 6:
					var a := TAU * i / 6.0
					var dir := Vector3(cos(a), sin(a) * 0.5 - 0.5, -0.4)
					R.add_child(mi(cyl(0.03, 0.06, 0.7, 6), std(dark, 0.0, 0.6), dir * 0.6, dir))
			else:
				crystals(R, gem_mat("ffffff", col, 1.5, 0.03, 0.2), 6, Vector3(0, -0.1, 0), 1.6, 0.3, 0.55, 0.05, 0.09, 4, 0.2)
				for x in [-0.14, 0.14]:
					R.add_child(mi(sph(10), std("0a1a2a", 0.0, 0.3), Vector3(x, 0.0, 0.36), Vector3.UP, Vector3(0.08, 0.12, 0.05)))
		"eel":
			for i in 6:
				var t := i / 5.0
				R.add_child(mi(sph(16), gem_mat(c.lightened(0.2).to_html(false), dark, 0.5 + t * 0.4, 0.12, 0.3), Vector3(-0.8 + t * 1.6, -0.4 + sin(t * 6.0) * 0.15, cos(t * 5.0) * 0.15), Vector3.UP, Vector3.ONE * (0.3 + 0.22 * sin(t * PI))))
			eye(R, "e8ff6a", Vector3(0.75, -0.25, 0.2), 0.1)
			R.add_child(mi(prism(3, 0.25, 0.5, 0.0, 0.02), gem_mat("e8fbff", col, 0.6, 0.1, 0.0), Vector3(0, -0.15, 0), Vector3(0, 1, 0), Vector3(1.6, 1, 0.3)))
		"sentry":
			var brass := std("d4a63a", 1.0, 0.3)
			R.add_child(mi(cyl(0.5, 0.6, 0.4, 8), brass, Vector3(0, -0.75, 0)))
			R.add_child(mi(cyl(0.18, 0.22, 0.7, 10), std("6a5a40", 0.95, 0.35), Vector3(0, -0.3, 0)))
			R.add_child(mi(sph(20), brass, Vector3(0, 0.2, 0), Vector3.UP, Vector3.ONE * 0.9))
			R.add_child(mi(sph(14), std("ffffff", 0.0, 0.2, "ffd060", 5.0), Vector3(0, 0.22, 0.4), Vector3.UP, Vector3(0.3, 0.3, 0.15)))
			R.add_child(mi(torus(0.42, 0.5), std("6a5a40", 0.95, 0.35), Vector3(0, 0.2, 0), Vector3(1, 0, 0)))
		"hoarbeast":
			R.add_child(mi(rock_mesh(s, 2, 0.18, Vector3(0.9, 0.7, 0.75)), rock_mat("eef4fa", "98a8b8", "ffffff", 0.1, 0.0, 0.0, 0.0, 1.0, 8.0), Vector3(0, -0.2, 0)))
			R.add_child(mi(sph(18), rock_mat("dce6ee", "8898a8", "ffffff", 0.1, 0.0, 0.0, 0.0, 1.0, 8.0), Vector3(0.55, 0.1, 0.3), Vector3.UP, Vector3.ONE * 0.6))
			for x in [0.35, 0.75]:
				R.add_child(mi(prism(5, 0.07, 0.5, 0.2, 0.01), std("e8e0c8", 0.0, 0.5), Vector3(x, 0.4, 0.3), Vector3(x - 0.55, 1, 0)))
			eye(R, "6ad8ff", Vector3(0.7, 0.15, 0.55), 0.08)
			for i in 4:
				var x := -0.45 + (i % 2) * 0.75
				var z := 0.3 if i < 2 else -0.3
				R.add_child(mi(cyl(0.12, 0.14, 0.5, 8), rock_mat("c8d4e0", "8898a8"), Vector3(x, -0.75, z)))
		"stalker":
			R.add_child(mi(cyl(0.12, 0.38, 1.3, 10), rock_mat("3a2a5a", "120a22", "c080ff", 0.3, 1.5, 0.0, 0.0, 0.5, 4.0), Vector3(0, -0.35, 0)))
			R.add_child(mi(sph(18), std("0a0612", 0.0, 0.4), Vector3(0, 0.45, 0.05), Vector3.UP, Vector3.ONE * 0.55))
			R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, "c080ff", 6.0), Vector3(0, 0.45, 0.3), Vector3.UP, Vector3(0.3, 0.08, 0.05)))
			for side in [-1.0, 1.0]:
				R.add_child(mi(prism(4, 0.05, 0.9, 0.35, 0.01), std("2a1a4a", 0.5, 0.4, "8a4aff", 0.5), Vector3(side * 0.35, -0.1, 0.2), Vector3(side, -0.5, 0.4)))
		"adder":
			for i in 8:
				var t := i / 7.0
				R.add_child(mi(sph(16), body, Vector3(-0.85 + t * 1.6, -0.6 + (0.25 if i == 7 else 0.0), sin(t * 7.0) * 0.28), Vector3.UP, Vector3.ONE * (0.22 + 0.12 * sin(t * PI * 0.9))))
			R.add_child(mi(sph(16), body, Vector3(0.82, -0.3, 0.05), Vector3.UP, Vector3(0.42, 0.3, 0.36)))
			eye(R, "ffe040", Vector3(0.95, -0.22, 0.2), 0.06)
			R.add_child(mi(cyl(0.01, 0.02, 0.25, 4), std("ff3a5a", 0.0, 0.4), Vector3(1.12, -0.36, 0.08), Vector3(1, 0, 0)))
		"salamander", "croc", "basilisk", "drake", "dragon":
			_lizard(R, id, col, dark, body)
		"cow":
			var hide := rock_mat("f0e8dc", "b8aca0", "000000", 0.0, 0.0, 0.0, 0.0, 0.9, 3.0)
			R.add_child(mi(sph(24), hide, Vector3(-0.05, -0.25, 0), Vector3.UP, Vector3(1.0, 0.62, 0.62)))
			for p in [Vector3(-0.3, -0.05, 0.4), Vector3(0.25, -0.35, 0.45), Vector3(-0.45, -0.3, -0.4)]:
				R.add_child(mi(sph(14), body, p, Vector3.UP, Vector3(0.3, 0.25, 0.12)))
			R.add_child(mi(sph(20), hide, Vector3(0.72, -0.08, 0.1), Vector3.UP, Vector3(0.38, 0.36, 0.34)))
			R.add_child(mi(sph(16), std("e8a8a0", 0.0, 0.6), Vector3(0.95, -0.18, 0.15), Vector3.UP, Vector3(0.22, 0.18, 0.24)))
			for z in [-0.1, 0.3]:
				R.add_child(mi(prism(5, 0.04, 0.22, 0.1, 0.01), std("e8e0c8", 0.0, 0.5), Vector3(0.7, 0.2, z), Vector3(0.2, 1, z - 0.1)))
			eye(R, "1a1410", Vector3(0.88, 0.0, 0.35), 0.05)
			for i in 4:
				var x := -0.5 + (i % 2) * 0.85
				var z := 0.28 if i < 2 else -0.28
				R.add_child(mi(cyl(0.1, 0.1, 0.45, 8), hide, Vector3(x, -0.72, z)))
				R.add_child(mi(cyl(0.11, 0.11, 0.1, 8), std("3a2a20", 0.0, 0.6), Vector3(x, -0.95, z)))
		"hen":
			var fea := rock_mat("f4eee0", "c8bca8", "000000", 0.0, 0.0, 0.0, 0.0, 0.9, 4.0)
			R.add_child(mi(sph(20), fea, Vector3(0, -0.35, 0), Vector3.UP, Vector3(0.62, 0.55, 0.5)))
			R.add_child(mi(sph(16), fea, Vector3(0.35, 0.05, 0.05), Vector3.UP, Vector3.ONE * 0.34))
			R.add_child(mi(prism(4, 0.08, 0.2, 0.0, 0.01), std("ffb030", 0.0, 0.5), Vector3(0.6, 0.02, 0.05), Vector3(1, 0, 0)))
			R.add_child(mi(sph(10), std("e8302a", 0.0, 0.5), Vector3(0.38, 0.28, 0.05), Vector3.UP, Vector3(0.14, 0.12, 0.06)))
			R.add_child(mi(sph(10), std("e8302a", 0.0, 0.5), Vector3(0.52, -0.12, 0.05), Vector3.UP, Vector3(0.06, 0.1, 0.05)))
			R.add_child(mi(prism(4, 0.2, 0.4, 0.0, 0.01), fea, Vector3(-0.45, -0.1, 0), Vector3(-1, 1.2, 0)))
			eye(R, "1a1410", Vector3(0.48, 0.1, 0.22), 0.045)
			for z in [-0.12, 0.12]:
				R.add_child(mi(cyl(0.03, 0.03, 0.3, 6), std("ffb030", 0.0, 0.5), Vector3(0, -0.8, z)))
		"merchant":
			var coat := rock_mat("7a3a5a", "3a1a2a", "ffd060", 0.05, 0.2, 0.0, 0.0, 0.8, 5.0)
			R.add_child(mi(cyl(0.22, 0.6, 1.05, 16), coat, Vector3(0, -0.4, 0)))
			R.add_child(mi(sph(24), std("d8a880", 0.0, 0.6), Vector3(0, 0.38, 0.05), Vector3.UP, Vector3.ONE * 0.72))
			R.add_child(mi(cyl(0.5, 0.5, 0.06, 20), rock_mat("4a3a2a", "2a1e14"), Vector3(0, 0.66, 0)))
			R.add_child(mi(cyl(0.26, 0.3, 0.32, 16), rock_mat("4a3a2a", "2a1e14"), Vector3(0, 0.84, 0)))
			R.add_child(mi(cyl(0.31, 0.31, 0.07, 16), std("ffd060", 0.8, 0.3), Vector3(0, 0.72, 0)))
			for x in [-0.14, 0.14]:
				R.add_child(mi(sph(10), std("1a1410", 0.0, 0.3), Vector3(x, 0.4, 0.38), Vector3.UP, Vector3(0.08, 0.11, 0.05)))
			R.add_child(mi(sph(14), std("e8e0d0", 0.0, 0.7), Vector3(0, 0.18, 0.3), Vector3.UP, Vector3(0.3, 0.2, 0.15)))
			# a big pack piled with wares
			R.add_child(mi(box(0.8, 0.9, 0.45), rock_mat("9a6a40", "5a3a20"), Vector3(0, -0.15, -0.5)))
			R.add_child(mi(cyl(0.18, 0.18, 0.9, 12), rock_mat("c84a4a", "6a2020"), Vector3(0, 0.38, -0.5), Vector3(1, 0, 0)))
			R.add_child(mi(cyl(0.05, 0.05, 1.6, 6), rock_mat("8a6040", "4e3220"), Vector3(0.5, -0.3, 0.25)))
			R.add_child(mi(sph(12), gem_mat("8ae0ff", "2a6aa0", 1.5, 0.05, 0.1), Vector3(0.5, 0.52, 0.25), Vector3.UP, Vector3.ONE * 0.18))
	R.rotation.y = 0.35
	return R


## Lizards and dragons share one build: low body, four legs, a tail and a head.
func _lizard(R: Node3D, id: String, col: String, dark: String, body: Material) -> void:
	var big: float = {"salamander": 0.8, "croc": 1.0, "basilisk": 0.9, "drake": 0.9, "dragon": 1.0}[id]
	var long := 1.25 if id == "croc" else 1.0
	var bm: Material = body
	if id == "basilisk":
		bm = std(col, 0.85, 0.35)
	if id == "salamander":
		bm = rock_mat(col, dark, "ffd040", 0.5, 1.4, 0.0, 0.0, 0.6, 3.0)
	R.add_child(mi(sph(24), bm, Vector3(0, -0.45, 0), Vector3.UP, Vector3(0.75 * long, 0.36, 0.42) * big))
	for i in 4:
		var t := (i + 1) / 4.0
		R.add_child(mi(sph(14), bm, Vector3(-0.6 * long - t * 0.45, -0.55 + 0.05 * t, sin(t * 3.0) * 0.12) * big, Vector3.UP, Vector3.ONE * (0.24 - t * 0.04) * big))
	var hx: float = 0.7 * long * big
	R.add_child(mi(sph(18), bm, Vector3(hx, -0.38 * big, 0.05), Vector3.UP, Vector3(0.38 * long, 0.22, 0.26) * big))
	if id == "croc":
		R.add_child(mi(box(0.5, 0.08, 0.2), bm, Vector3(hx + 0.35, -0.44, 0.05)))
		for i in 6:
			R.add_child(mi(prism(4, 0.06, 0.12, 0.0, 0.01), std("e8f4ff", 0.0, 0.3), Vector3(-0.5 + i * 0.22, -0.18, 0.0)))
	eye(R, "ffe040" if id != "drake" else "ff60e0", Vector3(hx + 0.1, -0.28 * big, 0.2), 0.06)
	for i in 4:
		var x: float = (-0.35 + (i % 2) * 0.65) * long * big
		var z := 0.3 if i < 2 else -0.3
		R.add_child(mi(cyl(0.07, 0.08, 0.35, 8), bm, Vector3(x, -0.72 * big, z * big), Vector3(0, 1, z)))
	if id == "basilisk":
		for i in 4:
			R.add_child(mi(prism(4, 0.08, 0.3, 0.0, 0.01), std("ffd060", 0.9, 0.3), Vector3(hx - 0.1 - i * 0.22, -0.1, 0), Vector3(-0.3, 1, 0)))
	if id in ["drake", "dragon"]:
		var wing := gem_mat(Color(col).lightened(0.2).to_html(false), dark, 0.3, 0.3, 0.1)
		for side in [-1.0, 1.0]:
			R.add_child(mi(prism(3, 0.55, 0.05, 0.0, 0.5), wing, Vector3(-0.05, -0.05, side * 0.42) * big, Vector3(0.2, 1, side * 0.9), Vector3(1.4, 1, 0.9) * big))
		for x in [-0.08, 0.1]:
			R.add_child(mi(prism(5, 0.04, 0.25, 0.1, 0.01), std("e8e0c8", 0.0, 0.5), Vector3(hx - 0.05 + x, -0.15, 0.1), Vector3(-0.6, 1, 0)))


func prism_node(at: Vector3, dir: Vector3, m: Material) -> MeshInstance3D:
	return mi(prism(5, 0.08, 0.45, 0.25, 0.01), m, at, dir)


func boss(id: String) -> Node3D:
	rng.seed = hash(id)
	var R := Node3D.new()
	var d: Dictionary = D.BOSSES[id]
	var col: String = d["c"]
	var c := Color(col)
	var dark := c.darkened(0.5).to_html(false)
	var s := rng.randi()
	match id:
		"rootmaw":
			R.add_child(mi(rock_mesh(s, 2, 0.25, Vector3(1.0, 0.75, 0.9)), rock_mat("6a4a30", "2a1a0e", "ffb060", 0.2, 0.8, 0.0, 0.0, 0.8, 3.0), Vector3(0, -0.25, 0)))
			for i in 8:
				var a := TAU * i / 8.0
				var dir := Vector3(cos(a), 0.6, sin(a))
				R.add_child(mi(prism(6, 0.14, rng.randf_range(0.7, 1.2), 0.3, 0.03), rock_mat("8a6040", "3a2414", "c08a5a", 0.2), dir * 0.7 + Vector3(0, -0.2, 0), dir))
			R.add_child(mi(sph(20), std("1a0806", 0.0, 0.8, "ff5a1a", 1.0), Vector3(0, -0.05, 0.62), Vector3.UP, Vector3(0.75, 0.45, 0.3)))
			for i in 8:
				var a := PI * i / 7.0
				R.add_child(mi(prism(4, 0.05, 0.22, 0.12, 0.01), std("f0e6d0", 0.0, 0.5), Vector3(cos(a) * 0.32, -0.05 + (0.18 if i % 2 == 0 else -0.18), 0.75), Vector3(0, -1 if i % 2 == 0 else 1, 0.4)))
			eye(R, "ffb04a", Vector3(-0.35, 0.35, 0.55), 0.12)
			eye(R, "ffb04a", Vector3(0.35, 0.35, 0.55), 0.12)
		"bloomwarden":
			R.add_child(mi(cyl(0.45, 0.7, 1.4, 16), rock_mat("4a6a3a", "1e2e16", "aaff7a", 0.25, 1.0), Vector3(0, -0.4, 0)))
			for i in 8:
				var a := TAU * i / 8.0
				var dir := Vector3(cos(a), 0.4, sin(a))
				R.add_child(mi(sph(14), std("e88ac0", 0.0, 0.4, "ff8ad0", 0.8), Vector3(0, 0.45, 0) + dir * 0.55, dir, Vector3(0.35, 0.12, 0.7)))
			R.add_child(mi(sph(18), std("fff4a0", 0.0, 0.3, "ffe060", 3.0), Vector3(0, 0.5, 0), Vector3.UP, Vector3.ONE * 0.45))
			for side in [-1.0, 1.0]:
				R.add_child(mi(cyl(0.08, 0.14, 1.2, 8), rock_mat("4a7a3a", "1e3016"), Vector3(side * 0.7, -0.2, 0.2), Vector3(side, 0.6, 0.4)))
			eye(R, "f0ff6a", Vector3(-0.2, 0.0, 0.6), 0.1)
			eye(R, "f0ff6a", Vector3(0.2, 0.0, 0.6), 0.1)
		"kilnking":
			R.add_child(mi(rock_mesh(s, 2, 0.15, Vector3(0.85, 0.9, 0.75), 0.6), rock_mat("3a2a24", "120a08", "ff6a10", 0.6, 2.4), Vector3(0, -0.3, 0)))
			for side in [-1.0, 1.0]:
				R.add_child(mi(rock_mesh(s + 3, 1, 0.2, Vector3(0.4, 0.55, 0.4)), rock_mat("3a2a24", "120a08", "ff6a10", 0.5, 2.0), Vector3(side * 0.95, -0.2, 0.1)))
			for i in 5:
				var a := -0.6 + i * 0.3
				R.add_child(mi(prism(4, 0.08, 0.45, 0.25, 0.01), std("ffcc4d", 1.0, 0.2, "ffa020", 0.8), Vector3(sin(a) * 0.45, 0.65, cos(a) * 0.2), Vector3(sin(a), 1, 0)))
			R.add_child(mi(torus(0.4, 0.5), std("ffcc4d", 1.0, 0.2), Vector3(0, 0.6, 0)))
			for x in [-0.22, 0.22]:
				R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, "fff070", 6.0), Vector3(x, 0.25, 0.65), Vector3.UP, Vector3.ONE * 0.13))
			flame(R, Vector3(0, 0.95, 0), 0.8)
		"shoalmirror":
			for i in 7:
				var t := i / 6.0
				R.add_child(mi(sph(18), gem_mat("c8f4ff", "2a6a8a", 0.6 + t * 0.4, 0.04, 0.5), Vector3(-0.9 + t * 1.8, -0.35 + sin(t * 5.0) * 0.2, cos(t * 4.0) * 0.2), Vector3.UP, Vector3.ONE * (0.45 + 0.35 * sin(t * PI))))
			crystals(R, gem_mat("ffffff", col, 1.2, 0.03, 0.4), 6, Vector3(0, -0.1, 0), 1.0, 0.4, 0.8, 0.08, 0.14, 3, 0.8)
			eye(R, "ffffff", Vector3(0.85, -0.15, 0.3), 0.12)
		"brasswarden":
			var brass := std("d4a63a", 1.0, 0.28)
			R.add_child(mi(box(1.1, 1.1, 0.7), brass, Vector3(0, -0.3, 0)))
			R.add_child(mi(box(0.6, 0.5, 0.55), brass, Vector3(0, 0.5, 0.05)))
			R.add_child(mi(box(0.5, 0.1, 0.1), std("ffffff", 0.0, 0.2, "ffd060", 6.0), Vector3(0, 0.52, 0.35)))
			for side in [-1.0, 1.0]:
				R.add_child(mi(sph(16), brass, Vector3(side * 0.7, 0.2, 0), Vector3.UP, Vector3.ONE * 0.55))
				R.add_child(mi(cyl(0.16, 0.2, 0.9, 10), std("6a5a40", 0.95, 0.35), Vector3(side * 0.75, -0.35, 0.1)))
			R.add_child(mi(cyl(0.45, 0.45, 0.08, 6), std("8a1a2a", 0.4, 0.4, "ff3a5a", 0.6), Vector3(0, -0.2, 0.37), Vector3(0, 0, 1)))
			R.add_child(mi(cyl(0.05, 0.05, 1.8, 8), std("6a5a40", 0.95, 0.35), Vector3(1.05, 0.0, 0.2)))
			R.add_child(mi(prism(4, 0.15, 0.5, 0.35, 0.02), brass, Vector3(1.05, 0.95, 0.2)))
		"hoarfang":
			R.add_child(mi(rock_mesh(s, 2, 0.2, Vector3(1.0, 0.7, 0.75)), rock_mat("eef4fa", "98a8b8", "ffffff", 0.1, 0.0, 0.0, 0.0, 1.0, 8.0), Vector3(-0.1, -0.25, 0)))
			R.add_child(mi(rock_mesh(s + 1, 2, 0.15, Vector3(0.55, 0.48, 0.5)), rock_mat("e0e8f0", "8898a8", "ffffff", 0.1, 0.0, 0.0, 0.0, 1.0, 8.0), Vector3(0.7, 0.1, 0.25)))
			for x in [-0.12, 0.12]:
				R.add_child(mi(prism(4, 0.06, 0.4, 0.2, 0.01), std("f4ead4", 0.0, 0.4), Vector3(0.85 + x, -0.2, 0.55), Vector3(0, -1, 0.2)))
			crystals(R, gem_mat("e8fbff", "6ac8f0", 0.8, 0.04, 0.3), 7, Vector3(-0.2, 0.2, -0.1), 0.8, 0.35, 0.7, 0.07, 0.12, 4, 1.0)
			eye(R, "6ad8ff", Vector3(0.85, 0.22, 0.6), 0.1)
			for i in 4:
				var x := -0.55 + (i % 2) * 0.9
				var z := 0.3 if i < 2 else -0.3
				R.add_child(mi(cyl(0.15, 0.18, 0.55, 8), rock_mat("c8d4e0", "8898a8"), Vector3(x, -0.8, z)))
		"veilmother":
			R.add_child(mi(cyl(0.2, 0.8, 1.6, 16), rock_mat("3a2050", "0e0618", "c080ff", 0.3, 1.6, 0.0, 0.0, 0.5, 4.0), Vector3(0, -0.4, 0)))
			R.add_child(mi(sph(20), std("120818", 0.2, 0.3), Vector3(0, 0.55, 0.05), Vector3.UP, Vector3.ONE * 0.6))
			for i in 3:
				R.add_child(mi(sph(10), std("ffffff", 0.0, 0.2, "ff6ad5", 6.0), Vector3(-0.15 + i * 0.15, 0.6 + (0.06 if i == 1 else 0.0), 0.3), Vector3.UP, Vector3.ONE * 0.1))
			for i in 6:
				var a := PI * 0.15 + PI * 0.7 * i / 5.0
				var dir := Vector3(cos(a), 0.4, -0.4)
				R.add_child(mi(prism(4, 0.06, 0.9, 0.3, 0.01), gem_mat("e0b0ff", "5a1a9a", 1.2, 0.05, 0.3), Vector3(0, 0.6, -0.1) + dir * 0.3, dir))
			R.add_child(mi(torus(0.9, 1.0), std("ff6ad5", 0.0, 0.3, "c060ff", 3.0), Vector3(0, -0.2, 0), Vector3(0.2, 1, 0.3)))
	R.rotation.y = 0.3
	return R


# ---------------- bake list ----------------

## Sprite sizes are in art pixels; 16 art pixels = one tile in game.
func _bake_all() -> void:
	# items, the hearth and buildable objects are hand-drawn by tools/pixel_art.py
	var objs := {"roots": 18, "fiberweed": 16}
	for o in objs:
		await shot(obj(o), "res://art/obj/%s.png" % o, objs[o], 2.6)
	await shot(obj("wick"), "res://art/obj/wick.png", 24, 2.4)
	for r in D.BIOMES.size():
		await shot(obj("altar_%d" % r), "res://art/obj/altar_%d.png" % r, 34, 2.6)
		await shot(obj("plant_" + D.BIOMES[r]["food"]), "res://art/obj/plant_%s.png" % D.BIOMES[r]["food"], 16, 2.4)
		await shot(obj("rock_" + D.BIOMES[r]["id"]), "res://art/obj/rock_%s.png" % D.BIOMES[r]["id"], 18, 2.4)
	await shot(creature("player"), "res://art/mobs/player.png", 20, 2.6)
	await shot(creature("merchant"), "res://art/mobs/merchant.png", 22, 2.6, "mob")
	for id in D.ENEMIES:
		var r: float = D.ENEMIES[id]["r"]
		await shot(creature(id), "res://art/mobs/%s.png" % id, clampi(int(round(r * 16.0 * 2.7 / 2.0)) * 2, 14, 40), 2.6, "mob")
	for id in D.BOSSES:
		var r: float = D.BOSSES[id].get("r", 1.4)
		await shot(boss(id), "res://art/bosses/%s.png" % id, clampi(int(round(r * 16.0 * 2.6 / 2.0)) * 2, 40, 80), 2.9, "mob")
