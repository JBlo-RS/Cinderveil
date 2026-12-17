extends RefCounted
## Tile light map around the player. Light spreads cell to cell and fades faster
## through walls, so caves stay dark and light pours around corners.
## The result is a small RGB image drawn over the world with multiply blending.

const D = preload("res://scripts/data.gd")
const CH := 16
const STEP := 0.105
const STEP_SOLID := 0.42

var w := 0
var h := 0
var org := Vector2i.ZERO
var R := PackedFloat32Array()
var G := PackedFloat32Array()
var B := PackedFloat32Array()
var att := PackedFloat32Array()
var img: Image
var tex: ImageTexture
var bl_solid := PackedByteArray()
var bl_light := PackedFloat32Array()
var bl_col := PackedColorArray()
var gr_light := PackedFloat32Array()
var gr_col := PackedColorArray()
const GAIN := 255.0 * 1.45
var ambient := 0.045
var lut := PackedInt32Array()


func _init() -> void:
	for b in D.BLOCKS:
		var s := 1 if b["solid"] and b["kind"] in ["wall", "ore", "veil", "built"] else 0
		bl_solid.append(s)
		bl_light.append(float(b["light"]))
		bl_col.append(Color(b["lc"]))
	for g in D.GROUNDS:
		var l := 0.0
		var c := Color.WHITE
		if g["id"] == "lava":
			l = 0.55
			c = Color("ff6a20")
		elif g["id"] == "arena":
			l = 0.0
		gr_light.append(l)
		gr_col.append(c)


func resize(nw: int, nh: int) -> void:
	if nw == w and nh == h:
		return
	w = nw
	h = nh
	var n := w * h
	R.resize(n)
	G.resize(n)
	B.resize(n)
	att.resize(n)
	img = Image.create(w, h, false, Image.FORMAT_RGB8)
	tex = ImageTexture.create_from_image(img)


func idx(cell: Vector2i) -> int:
	var x := cell.x - org.x
	var y := cell.y - org.y
	if x < 0 or y < 0 or x >= w or y >= h:
		return -1
	return y * w + x


func value_at(cell: Vector2i) -> float:
	var i := idx(cell)
	if i < 0:
		return 0.0
	return maxf(R[i], maxf(G[i], B[i]))


func _seed(i: int, c: Color, v: float) -> void:
	if i < 0:
		return
	R[i] = maxf(R[i], c.r * v)
	G[i] = maxf(G[i], c.g * v)
	B[i] = maxf(B[i], c.b * v)


var data := PackedByteArray()


## Main thread: copy walls and light sources out of the world. Then call solve()
## (safe on a worker thread) and finally apply() back on the main thread.
func compute(world, center: Vector2i, sources: Array) -> void:
	gather(world, center, sources)
	solve()
	apply()


## sources: Array of [Vector2 tile position (fractional), Color, radius in tiles]
func gather(world, center: Vector2i, sources: Array) -> void:
	org = center - Vector2i(w / 2, h / 2)
	R.fill(0.0)
	G.fill(0.0)
	B.fill(0.0)
	# gather walls and emitters straight from chunk arrays
	var cc0 := Vector2i(floori(org.x / float(CH)), floori(org.y / float(CH)))
	var cc1 := Vector2i(floori((org.x + w - 1) / float(CH)), floori((org.y + h - 1) / float(CH)))
	for cy in range(cc0.y, cc1.y + 1):
		for cx in range(cc0.x, cc1.x + 1):
			var c: Dictionary = world.chunk(Vector2i(cx, cy))
			var gs: PackedInt32Array = c["g"]
			var bs: PackedInt32Array = c["b"]
			var j0 := maxi(0, org.y - cy * CH)
			var j1 := mini(CH, org.y + h - cy * CH)
			var i0 := maxi(0, org.x - cx * CH)
			var i1 := mini(CH, org.x + w - cx * CH)
			for j in range(j0, j1):
				var row := (cy * CH + j - org.y) * w + cx * CH - org.x
				for i in range(i0, i1):
					var k := row + i
					var b := bs[j * CH + i]
					att[k] = STEP_SOLID if bl_solid[b] == 1 else STEP
					var bl := bl_light[b]
					if bl > 0.0:
						_seed(k, bl_col[b], bl)
					var g := gs[j * CH + i]
					if gr_light[g] > 0.0:
						_seed(k, gr_col[g], gr_light[g])
	for s in sources:
		var p: Vector2 = s[0]
		var col: Color = s[1]
		var rad: float = s[2]
		var base := Vector2i(floori(p.x), floori(p.y))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var cell := base + Vector2i(dx, dy)
				var d := (Vector2(cell) + Vector2(0.5, 0.5) - p).length()
				_seed(idx(cell), col, rad * STEP - d * STEP)


func solve() -> void:
	_sweep()
	_write()


func apply() -> void:
	img.set_data(w, h, false, Image.FORMAT_RGB8, data)
	tex.update(img)


func _sweep() -> void:
	var dg := 1.414
	for y in h:
		var row := y * w
		for x in w:
			var i := row + x
			var a := att[i]
			var r := R[i]
			var g := G[i]
			var b := B[i]
			if x > 0:
				r = maxf(r, R[i - 1] - a)
				g = maxf(g, G[i - 1] - a)
				b = maxf(b, B[i - 1] - a)
			if y > 0:
				var u := i - w
				r = maxf(r, R[u] - a)
				g = maxf(g, G[u] - a)
				b = maxf(b, B[u] - a)
				if x > 0:
					r = maxf(r, R[u - 1] - a * dg)
					g = maxf(g, G[u - 1] - a * dg)
					b = maxf(b, B[u - 1] - a * dg)
				if x < w - 1:
					r = maxf(r, R[u + 1] - a * dg)
					g = maxf(g, G[u + 1] - a * dg)
					b = maxf(b, B[u + 1] - a * dg)
			R[i] = r
			G[i] = g
			B[i] = b
	for y in range(h - 1, -1, -1):
		var row := y * w
		for x in range(w - 1, -1, -1):
			var i := row + x
			var a := att[i]
			var r := R[i]
			var g := G[i]
			var b := B[i]
			if x < w - 1:
				r = maxf(r, R[i + 1] - a)
				g = maxf(g, G[i + 1] - a)
				b = maxf(b, B[i + 1] - a)
			if y < h - 1:
				var d := i + w
				r = maxf(r, R[d] - a)
				g = maxf(g, G[d] - a)
				b = maxf(b, B[d] - a)
				if x > 0:
					r = maxf(r, R[d - 1] - a * dg)
					g = maxf(g, G[d - 1] - a * dg)
					b = maxf(b, B[d - 1] - a * dg)
				if x < w - 1:
					r = maxf(r, R[d + 1] - a * dg)
					g = maxf(g, G[d + 1] - a * dg)
					b = maxf(b, B[d + 1] - a * dg)
			R[i] = r
			G[i] = g
			B[i] = b
	# second forward pass so light wraps around corners in both directions
	for y in h:
		var row := y * w
		for x in w:
			var i := row + x
			var a := att[i]
			if x > 0:
				R[i] = maxf(R[i], R[i - 1] - a)
				G[i] = maxf(G[i], G[i - 1] - a)
				B[i] = maxf(B[i], B[i - 1] - a)
			if y > 0:
				R[i] = maxf(R[i], R[i - w] - a)
				G[i] = maxf(G[i], G[i - w] - a)
				B[i] = maxf(B[i], B[i - w] - a)


## Marks every lit cell in the light region as explored. Returns how many were new.
func mark_seen(world, th: float) -> int:
	var newly := 0
	var cc0 := Vector2i(floori(org.x / float(CH)), floori(org.y / float(CH)))
	var cc1 := Vector2i(floori((org.x + w - 1) / float(CH)), floori((org.y + h - 1) / float(CH)))
	for cy in range(cc0.y, cc1.y + 1):
		for cx in range(cc0.x, cc1.x + 1):
			var cc := Vector2i(cx, cy)
			if not world.seen.has(cc):
				var p := PackedByteArray()
				p.resize(CH * CH)
				world.seen[cc] = p
			var s: PackedByteArray = world.seen[cc]
			var changed := false
			var j0 := maxi(0, org.y - cy * CH)
			var j1 := mini(CH, org.y + h - cy * CH)
			var i0 := maxi(0, org.x - cx * CH)
			var i1 := mini(CH, org.x + w - cx * CH)
			for j in range(j0, j1):
				var row := (cy * CH + j - org.y) * w + cx * CH - org.x
				for i in range(i0, i1):
					var k := row + i
					if s[j * CH + i] == 0 and (R[k] > th or G[k] > th or B[k] > th):
						s[j * CH + i] = 1
						newly += 1
						changed = true
			if changed:
				world.seen[cc] = s
				world.seen_dirty[cc] = true
	return newly


func _write() -> void:
	data.resize(w * h * 3)
	if lut.is_empty():
		for i in 256:
			lut.append(int(clampf(1.0 - pow(1.0 - i / 255.0, 2.2) + ambient, 0.0, 1.0) * 255.0))
	var k := 0
	for i in w * h:
		data[k] = lut[clampi(int(R[i] * GAIN), 0, 255)]
		data[k + 1] = lut[clampi(int(G[i] * GAIN), 0, 255)]
		data[k + 2] = lut[clampi(int(B[i] * GAIN), 0, 255)]
		k += 3
