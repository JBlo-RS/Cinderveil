extends Node
## Paints the terrain as 16x16 pixel art: floors, wall tops, wall faces, ore and gem
## overlays, and small floor details. Writes PNGs to res://art/tiles/.
## Run headless: godot --headless --path . res://tools/pixel_tiles.tscn

const D = preload("res://scripts/data.gd")
const N := 16

# floor id: [base colour, style, accent colour]
const FLOORS := {
	"ash": ["6a4f3e", "dirt", "c07040"],
	"moss": ["3e5a30", "moss", "8ad05a"],
	"basalt": ["3a2e30", "basalt", "ff6a20"],
	"sand": ["8a7a5e", "sand", "8ae0ff"],
	"tiles": ["7a6a4a", "slab", "ffd060"],
	"snow": ["b8cadc", "snow", "ffffff"],
	"veilfloor": ["3a2a4e", "glow", "c080ff"],
	"star": ["22264a", "star", "e8eeff"],
	"hearthstone": ["8a6450", "slab", "ffb060"],
	"arena": ["5a2c34", "slab", "ff4a5a"],
	"floor_flag": ["7c7a78", "slab", "000000"],
	"floor_planks": ["8a5e3a", "planks", "000000"],
	"lava": ["e8641a", "lava", "fff0a0"],
	"water": ["24609a", "water", "a8e0ff"],
	"ice": ["7eaed0", "ice", "ffffff"],
}

# wall key: [base colour, style, accent colour]
const WALLS := {
	"cinder": ["7a5a44", "rock", "c06a3a"],
	"mossrock": ["4e6a40", "mossrock", "9af07a"],
	"obsidian": ["3a2c34", "rock", "ff5a1a"],
	"glassrock": ["5a7c96", "crystal", "9ae8ff"],
	"bastion": ["8a7a56", "brick", "ffd060"],
	"rime": ["a8c4da", "rock", "e8fbff"],
	"veilstone": ["46305e", "rock", "c080ff"],
	"starrock": ["30365a", "rock", "e8eeff"],
	"veil": ["2c1e3c", "veil", "ff3a7a"],
	"wall_wood": ["8a5e3a", "wood", "000000"],
	"wall_brick": ["8c8884", "brick", "000000"],
}

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var count := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/tiles"))
	for id in FLOORS:
		for v in 4:
			_save(floor_tile(id, v), "g_%s_%d" % [id, v])
		for v in 3:
			_save(decal(id, v), "d_%s_%d" % [id, v])
	for id in WALLS:
		for v in 3:
			_save(wall_top(id, v), "w_%s_%d" % [id, v])
		_save(wall_face(id), "f_%s" % id)
	for r in D.METALS.size():
		var M: Dictionary = D.METALS[r]
		_save(ore(M["id"], Color(M["c"]), false), "ore_" + M["id"])
	for r in D.GEMS.size():
		var G: Dictionary = D.GEMS[r]
		_save(ore(G["id"], Color(G["c"]), true), "ore_" + G["id"])
	print("PIXEL TILES DONE ", count)
	get_tree().quit()


func _save(img: Image, name: String) -> void:
	img.save_png("res://art/tiles/%s.png" % name)
	count += 1


# ---------------- palette ----------------

## Five-step ramp: [shadow2, shadow1, base, light1, light2]. Shadows lean cool, lights lean warm.
func ramp(base: Color) -> Array:
	var cool := Color("1c1430")
	var warm := Color("fff0c8")
	return [
		base.darkened(0.48).lerp(cool, 0.25),
		base.darkened(0.24).lerp(cool, 0.1),
		base,
		base.lightened(0.16).lerp(warm, 0.08),
		base.lightened(0.36).lerp(warm, 0.18),
	]


func px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


func blank(w: int = N, h: int = N) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


func pebble(img: Image, x: int, y: int, R: Array, w: int = 2, h: int = 2) -> void:
	for j in h:
		for i in w:
			px(img, x + i, y + j, R[3] if (i == 0 or j == 0) else R[2])
	px(img, x, y, R[4])
	for i in w:
		px(img, x + i, y + h, R[0])
	for j in h:
		px(img, x + w, y + j, R[1])


func specks(img: Image, R: Array, dark: float, light: float) -> void:
	for y in N:
		for x in N:
			var r := rng.randf()
			if r < dark:
				px(img, x, y, R[1])
			elif r < dark + light:
				px(img, x, y, R[3])


func blotches(img: Image, R: Array, seed: int, idx: int, thr: float) -> void:
	noise.seed = seed
	noise.frequency = 0.2
	noise.fractal_octaves = 2
	for y in N:
		for x in N:
			if noise.get_noise_2d(x, y) > thr:
				px(img, x, y, R[idx])


# ---------------- floors ----------------

func floor_tile(id: String, v: int) -> Image:
	rng.seed = hash(id) * 31 + v
	var p: Array = FLOORS[id]
	var R := ramp(Color(p[0]))
	var acc := Color(p[2])
	var img := blank()
	img.fill(R[2])
	match p[1]:
		"dirt", "basalt":
			blotches(img, R, rng.randi(), 1, 0.3)
			specks(img, R, 0.08, 0.05)
			for i in rng.randi_range(1, 3):
				pebble(img, rng.randi_range(1, 12), rng.randi_range(1, 12), R, rng.randi_range(2, 3), 2)
			if p[1] == "basalt":
				for i in rng.randi_range(2, 4):
					var x := rng.randi_range(1, 14)
					var y := rng.randi_range(1, 14)
					px(img, x, y, acc)
					px(img, x + 1, y, acc.darkened(0.35))
			if rng.randf() < 0.5:
				_crack(img, R[0])
		"moss":
			blotches(img, R, rng.randi(), 1, 0.25)
			for i in 14:
				var x := rng.randi_range(0, 15)
				var y := rng.randi_range(1, 15)
				px(img, x, y, R[3])
				px(img, x, y - 1, R[4] if rng.randf() < 0.5 else R[3])
			for i in 2:
				var x := rng.randi_range(1, 14)
				var y := rng.randi_range(1, 14)
				px(img, x, y, Color("5a4630"))
				px(img, x + 1, y, Color("4a3826"))
			if rng.randf() < 0.4:
				px(img, rng.randi_range(2, 13), rng.randi_range(2, 13), acc)
		"sand":
			specks(img, R, 0.06, 0.06)
			var off := rng.randi_range(0, 4)
			for row in [3, 8, 13]:
				for x in N:
					var y: int = row + int(round(sin((x + off) * 0.7)))
					if (x + off) % 7 < 5:
						px(img, x, y, R[3])
						px(img, x, y + 1, R[1])
			if rng.randf() < 0.3:
				pebble(img, rng.randi_range(2, 12), rng.randi_range(2, 12), ramp(Color("7a7a86")))
		"snow":
			specks(img, R, 0.07, 0.04)
			for i in 4:
				px(img, rng.randi_range(0, 15), rng.randi_range(0, 15), Color.WHITE)
			if rng.randf() < 0.4:
				pebble(img, rng.randi_range(2, 12), rng.randi_range(2, 12), ramp(Color("8a96a8")))
		"glow":
			blotches(img, R, rng.randi(), 1, 0.25)
			specks(img, R, 0.06, 0.04)
			for i in rng.randi_range(2, 4):
				var x := rng.randi_range(1, 14)
				var y := rng.randi_range(1, 14)
				px(img, x, y, acc)
				px(img, x, y + 1, acc.darkened(0.4))
			if rng.randf() < 0.5:
				_crack(img, R[0])
		"star":
			blotches(img, R, rng.randi(), 1, 0.3)
			for i in rng.randi_range(3, 6):
				px(img, rng.randi_range(0, 15), rng.randi_range(0, 15), acc if rng.randf() < 0.6 else Color("b8a0ff"))
		"slab":
			var half := 16 if id in ["hearthstone", "arena"] else 8
			var cnt := N / half
			for sy in cnt:
				var shift := 4 if sy == 1 and id == "tiles" else 0
				for sx in cnt + 1:
					var x0 := sx * half - shift
					var y0 := sy * half
					var shade: Color = R[2] if rng.randf() < 0.6 else (R[1].lerp(R[2], 0.5) if rng.randf() < 0.5 else R[3].lerp(R[2], 0.5))
					for y in range(y0, y0 + half):
						for x in range(x0, x0 + half):
							if x < 0 or x >= N:
								continue
							var c: Color = shade
							if x == x0 + half - 1 or y == y0 + half - 1:
								c = R[0] if half == 8 else R[1]
							elif x == x0 or y == y0:
								c = R[3]
							elif rng.randf() < (0.08 if half == 8 else 0.05):
								c = R[1]
							elif half == 16 and rng.randf() < 0.05:
								c = R[3]
							px(img, x, y, c)
			if id == "arena" and v == 0 and false:
				for t in 12:
					var a := TAU * t / 12.0
					px(img, 8 + int(round(cos(a) * 4.5)), 8 + int(round(sin(a) * 4.5)), acc)
			if id == "hearthstone":
				for i in 2:
					px(img, rng.randi_range(1, 14), rng.randi_range(1, 14), acc.darkened(0.2))
		"planks":
			var cols := [R[2], R[2].darkened(0.06), R[2].lightened(0.05), R[2].darkened(0.1)]
			for b in 4:
				var base: Color = cols[(b + v) % 4]
				var seam := rng.randi_range(3, 12)
				for y in range(b * 4, b * 4 + 4):
					for x in N:
						var c: Color = base
						var ly := y - b * 4
						if ly == 0:
							c = base.lightened(0.12)
						elif ly == 3:
							c = R[0]
						elif rng.randf() < 0.12:
							c = base.darkened(0.15)
						if x == seam and ly < 3:
							c = R[0]
						px(img, x, y, c)
				px(img, 1, b * 4 + 1, Color("c8c0b0"))
				px(img, 14, b * 4 + 1, Color("c8c0b0"))
		"lava":
			noise.seed = rng.randi()
			noise.frequency = 0.18
			for y in N:
				for x in N:
					var n := noise.get_noise_2d(x, y)
					var c: Color = R[2]
					if n > 0.45:
						c = Color("fff4b0")
					elif n > 0.2:
						c = Color("ffc040")
					elif n < -0.45:
						c = Color("4a1a10")
					elif n < -0.3:
						c = R[0]
					px(img, x, y, c)
		"water":
			specks(img, R, 0.1, 0.0)
			for i in 5:
				var x := rng.randi_range(0, 12)
				var y := rng.randi_range(1, 14)
				for k in rng.randi_range(2, 4):
					px(img, x + k, y, R[3])
				px(img, x + 1, y - 1, acc if rng.randf() < 0.3 else R[3])
		"ice":
			specks(img, R, 0.05, 0.06)
			for i in 2:
				var x := rng.randi_range(0, 15)
				var y := rng.randi_range(0, 15)
				for k in rng.randi_range(4, 8):
					px(img, x, y, Color("e8f6ff"))
					x += 1 if rng.randf() < 0.6 else 0
					y += 1 if rng.randf() < 0.6 else -1
			px(img, rng.randi_range(1, 14), rng.randi_range(1, 14), Color.WHITE)
	return img


func _crack(img: Image, c: Color) -> void:
	var x := rng.randi_range(2, 13)
	var y := rng.randi_range(2, 13)
	for k in rng.randi_range(3, 6):
		px(img, x, y, c)
		x += rng.randi_range(-1, 1)
		y += 1 if rng.randf() < 0.6 else 0


# ---------------- walls ----------------

func wall_top(id: String, v: int) -> Image:
	rng.seed = hash(id) * 17 + v
	var p: Array = WALLS[id]
	var R := ramp(Color(p[0]))
	var acc := Color(p[2])
	var img := blank()
	match p[1]:
		"wood":
			for b in 4:
				for y in N:
					for x in range(b * 4, b * 4 + 4):
						var lx := x - b * 4
						var c: Color = R[2] if b % 2 == 0 else R[2].darkened(0.06)
						if lx == 0:
							c = c.lightened(0.12)
						elif lx == 3:
							c = R[0]
						elif rng.randf() < 0.1:
							c = c.darkened(0.15)
						px(img, x, y, c)
			for y in [3, 12]:
				for x in N:
					px(img, x, y, R[1])
		"brick":
			for row in 4:
				var shift := 4 if row % 2 == 1 else 0
				for y in range(row * 4, row * 4 + 4):
					for x in N:
						var lx := (x + shift) % 8
						var ly := y - row * 4
						var c: Color = R[2]
						if ly == 3 or lx == 7:
							c = R[0]
						elif ly == 0 or lx == 0:
							c = R[3]
						elif rng.randf() < 0.1:
							c = R[1]
						px(img, x, y, c)
			if acc.r + acc.g + acc.b > 0.1 and v == 0:
				for x in range(5, 11):
					px(img, x, 7, acc.darkened(0.2))
		_:
			img.fill(R[1])
			# rubble: overlapping rounded rocks lit from the top-left
			var rocks := []
			for i in 7:
				rocks.append([Vector2(rng.randf_range(-1, 17), rng.randf_range(-1, 17)), rng.randf_range(2.6, 5.0)])
			for y in N:
				for x in N:
					var best := -1
					var bd := 99.0
					for k in rocks.size():
						var c: Vector2 = rocks[k][0]
						var r: float = rocks[k][1]
						var d := Vector2(x, y).distance_to(c) / r
						if d < 1.0 and d < bd:
							bd = d
							best = k
					if best < 0:
						continue
					var cc: Vector2 = rocks[best][0]
					var rr: float = rocks[best][1]
					var rel := (Vector2(x, y) - cc) / rr
					var lit := -rel.x * 0.6 - rel.y * 0.8
					var col: Color = R[2]
					if bd > 0.78:
						col = R[3] if lit > 0.25 else (R[0] if lit < -0.25 else R[1])
					elif lit > 0.55:
						col = R[4]
					elif lit > 0.15:
						col = R[3]
					elif lit < -0.45:
						col = R[1]
					px(img, x, y, col)
			match p[1]:
				"mossrock":
					for i in 10:
						var x := rng.randi_range(0, 15)
						var y := rng.randi_range(0, 15)
						px(img, x, y, Color("6a9a48"))
						px(img, x + 1, y, Color("4e7a36"))
				"crystal":
					for i in 3:
						var x := rng.randi_range(1, 14)
						var y := rng.randi_range(1, 13)
						px(img, x, y, acc)
						px(img, x, y + 1, acc.darkened(0.3))
				"veil":
					for i in 5:
						var x := rng.randi_range(0, 15)
						var y := rng.randi_range(0, 15)
						px(img, x, y, acc)
				_:
					if acc.get_luminance() > 0.2 and rng.randf() < 0.7:
						for i in 2:
							px(img, rng.randi_range(1, 14), rng.randi_range(1, 14), acc.darkened(0.15))
	return img


func wall_face(id: String) -> Image:
	rng.seed = hash(id) * 23
	var p: Array = WALLS[id]
	var R := ramp(Color(p[0]))
	var acc := Color(p[2])
	var h := 8
	var img := blank(N, h)
	for y in h:
		for x in N:
			var c: Color
			if y == 0:
				c = R[3]
			elif y < 3:
				c = R[2].darkened(0.08)
			elif y < 6:
				c = R[1]
			else:
				c = R[0]
			match p[1]:
				"wood":
					if x % 4 == 3:
						c = R[0]
				"brick":
					var shift := 4 if y >= 4 else 0
					if y == 3 or (x + shift) % 8 == 7:
						c = R[0].darkened(0.2)
				_:
					if rng.randf() < 0.1:
						c = c.darkened(0.18)
					elif rng.randf() < 0.05 and y < 5:
						c = c.lightened(0.12)
			px(img, x, y, c)
	if p[1] in ["rock", "crystal", "mossrock", "veil"]:
		for i in 3:
			var x := rng.randi_range(1, 14)
			for y in range(1, rng.randi_range(3, 7)):
				px(img, x, y, R[0])
		if p[1] == "mossrock":
			for x in N:
				if rng.randf() < 0.5:
					px(img, x, 0, Color("6a9a48"))
					if rng.randf() < 0.4:
						px(img, x, 1, Color("4e7a36"))
		if p[1] in ["crystal", "veil"] or acc.get_luminance() > 0.5:
			for i in 2:
				px(img, rng.randi_range(1, 14), rng.randi_range(2, 5), acc)
	return img


# ---------------- ore ----------------

func ore(id: String, col: Color, gem: bool) -> Image:
	rng.seed = hash(id) * 7
	var R := ramp(col)
	var img := blank()
	if gem:
		var spots := [Vector2i(4, 4), Vector2i(10, 6), Vector2i(6, 10)]
		for s in spots:
			var hgt := rng.randi_range(4, 6)
			for j in hgt:
				var w := 1 if (j == 0 or j == hgt - 1) else 2
				for i in range(-w, w + 1):
					var c: Color = R[3] if i < 0 else R[2]
					if j == 0:
						c = R[4]
					px(img, s.x + i, s.y + j, c)
			# dark outline
			for j in hgt:
				var w := 1 if (j == 0 or j == hgt - 1) else 2
				px(img, s.x - w - 1, s.y + j, R[0])
				px(img, s.x + w + 1, s.y + j, R[0])
			px(img, s.x, s.y - 1, R[0])
			px(img, s.x, s.y + hgt, R[0])
			px(img, s.x - 1, s.y + 1, Color.WHITE)
	else:
		var spots := [Vector2i(3, 3), Vector2i(10, 4), Vector2i(5, 10), Vector2i(11, 11)]
		for s in spots:
			if rng.randf() < 0.15:
				continue
			var w := rng.randi_range(2, 3)
			var hh := rng.randi_range(2, 3)
			for j in range(-1, hh + 1):
				for i in range(-1, w + 1):
					var edge := i < 0 or j < 0 or i >= w or j >= hh
					var corner := (i < 0 or i >= w) and (j < 0 or j >= hh)
					if corner:
						continue
					px(img, s.x + i, s.y + j, R[0] if edge else (R[3] if (i == 0 or j == 0) else R[2]))
			px(img, s.x, s.y, R[4])
	return img


# ---------------- floor details ----------------

func decal(id: String, v: int) -> Image:
	rng.seed = hash(id) * 13 + v
	var p: Array = FLOORS[id]
	var R := ramp(Color(p[0]))
	var acc := Color(p[2])
	var img := blank()
	if p[1] in ["lava", "water", "ice", "planks", "slab"]:
		if v == 0 and p[1] != "planks":
			pebble(img, 5, 6, ramp(Color(p[0]).lightened(0.1)), 3, 2)
		return img
	match v:
		0:
			var PR := ramp(Color(p[0]).lightened(0.12))
			pebble(img, 3, 8, PR, 3, 2)
			pebble(img, 8, 5, PR, 2, 2)
			pebble(img, 10, 10, PR, 2, 1)
		1:
			# tuft of grass, crystal shards or embers depending on the biome
			var c: Color = acc if p[1] in ["glow", "star", "sand"] else Color(p[0]).lightened(0.3)
			if p[1] == "moss":
				c = Color("7ac050")
			if p[1] == "dirt":
				c = Color("a08048")
			var bc := c.darkened(0.35)
			for i in 6:
				var x := 4 + i * 2 - (i % 2)
				var hgt := rng.randi_range(3, 7)
				for y in hgt:
					px(img, x + (1 if (y > hgt - 3 and i % 3 == 0) else 0), 13 - y, c if y > 1 else bc)
			if p[1] in ["glow", "star"]:
				px(img, 6, 6, Color.WHITE)
		2:
			var capc := acc if p[1] in ["glow", "star", "basalt"] else Color("c08050")
			for k in 2:
				var x := 4 + k * 6
				var y := 7 + k * 2
				var R2 := ramp(capc)
				for i in range(-2, 3):
					px(img, x + i, y, R2[2] if i < 1 else R2[1])
				for i in range(-1, 2):
					px(img, x + i, y - 1, R2[3])
				px(img, x - 1, y - 1, R2[4])
				for i in range(-2, 3):
					px(img, x + i, y + 1, R2[0])
				px(img, x, y + 2, Color("e8dcc0"))
				px(img, x, y + 3, Color("c8b898"))
	return img
