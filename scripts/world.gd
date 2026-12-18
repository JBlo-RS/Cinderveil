extends RefCounted
## The world: endless tile grid generated from a seed in rings around the hearth.
## Each cell has a ground id and a block id (D.GROUNDS / D.BLOCKS).
## Player edits are kept in `mods` and re-applied whenever a chunk is generated.

const D = preload("res://scripts/data.gd")
const CH := 16

signal cell_changed(cell: Vector2i)

var seed := 1
var chunks := {} # Vector2i -> {"g": PackedInt32Array, "b": PackedInt32Array}
var mods := {} # Vector2i chunk -> {int idx: Vector2i(g, b)}
var meta := {} # Vector2i cell -> Dictionary (chests, planters, waystones)
var seen := {} # Vector2i chunk -> PackedByteArray(256)
var seen_dirty := {}
var dmg := {} # Vector2i cell -> damage dealt so far (not saved)
var arenas: Array = [] # [{"c": Vector2i, "ring": int, "idx": int}]

var n_cave := FastNoiseLite.new()
var n_tun := FastNoiseLite.new()
var n_warp := FastNoiseLite.new()
var n_ore := FastNoiseLite.new()
var n_liq := FastNoiseLite.new()

var AIR := 0
var B_HEARTH := 0
var B_HPART := 0
var G_HEARTH := 0
var G_ARENA := 0
var ring_wall: Array = []
var ring_ore: Array = []
var ring_ore2: Array = []
var ring_gem: Array = []
var ring_veil: Array = []
var ring_floor: Array = []
var ring_food: Array = []
var ring_rock: Array = []
var ring_liq: Array = []
var B_ROOTS := 0
var B_FIBER := 0
var B_POT := 0
var B_CACHE := 0


func setup(s: int) -> void:
	seed = s
	n_cave.seed = s
	n_cave.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_cave.frequency = 0.055
	n_cave.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_cave.fractal_octaves = 3
	n_tun.seed = s + 11
	n_tun.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_tun.frequency = 0.018
	n_tun.fractal_octaves = 2
	n_warp.seed = s + 23
	n_warp.frequency = 0.012
	n_ore.seed = s + 37
	n_ore.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_ore.frequency = 0.11
	n_ore.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_liq.seed = s + 51
	n_liq.frequency = 0.035
	n_liq.fractal_octaves = 2
	AIR = D.bid("air")
	B_HEARTH = D.bid("hearth")
	B_HPART = D.bid("hearth_part")
	G_HEARTH = D.gid("hearthstone")
	G_ARENA = D.gid("arena")
	B_ROOTS = D.bid("roots")
	B_FIBER = D.bid("fiberweed")
	B_POT = D.bid("pot")
	B_CACHE = D.bid("cache")
	ring_wall.clear()
	for r in D.BIOMES.size():
		var B: Dictionary = D.BIOMES[r]
		ring_wall.append(D.bid("w_" + B["wall"]))
		ring_ore.append(D.bid("o_" + B["ore"]))
		ring_ore2.append(D.bid("o2_%d" % r))
		ring_gem.append(D.bid("g_" + B["gem"]))
		ring_veil.append(D.bid("veil_%d" % r) if r > 0 else 0)
		ring_floor.append(D.gid(B["floor"]))
		ring_food.append(D.bid("plant_" + B["food"]))
		ring_rock.append(D.bid("rock_" + B["id"]))
		ring_liq.append(D.gid(B["liquid"]) if B["liquid"] != "" else -1)
	_place_arenas()


func _place_arenas() -> void:
	arenas.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 31 + 7
	var r0 := 0.0
	for r in D.BIOMES.size() - 1:
		var r1: float = D.BIOMES[r]["r"]
		var a := rng.randf() * TAU
		var rad := lerpf(r0, r1, 0.62) if r > 0 else 44.0
		arenas.append({"c": Vector2i(roundi(cos(a) * rad), roundi(sin(a) * rad)), "ring": r, "idx": r})
		r0 = r1
	# echo altars out in the Beyond: three per band, forever (generated on demand up to a sane distance)
	var band := 0
	var rb: float = D.BIOMES[D.BIOMES.size() - 2]["r"] + 70.0
	while band < 30:
		for i in 3:
			var a := rng.randf() * TAU
			arenas.append({"c": Vector2i(roundi(cos(a) * rb), roundi(sin(a) * rb)), "ring": D.BIOMES.size() - 1, "idx": 100 + band * 3 + i})
		rb += 140.0
		band += 1


# ---------------- generation ----------------

static func h01(x: int, y: int, s: int) -> float:
	var n := x * 374761393 + y * 668265263 + s * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / 16777216.0


func ring_at(x: float, y: float) -> int:
	var dd := sqrt(x * x + y * y) + n_warp.get_noise_2d(x, y) * 20.0
	for r in D.BIOMES.size():
		if dd < D.BIOMES[r]["r"]:
			return r
	return D.BIOMES.size() - 1


func depth_at(x: float, y: float) -> float:
	return sqrt(x * x + y * y) + n_warp.get_noise_2d(x, y) * 20.0


func arena_near(x: int, y: int, reach: float) -> Dictionary:
	for a in arenas:
		var c: Vector2i = a["c"]
		if absi(c.x - x) <= reach and absi(c.y - y) <= reach:
			if Vector2(x - c.x, y - c.y).length() <= reach:
				return a
	return {}


## The 5x2 cells the great hearth stands on, apart from the hearth cell itself.
static func is_hearth_cell(x: int, y: int) -> bool:
	return absi(x) <= 2 and (y == 0 or y == 1) and not (x == 0 and y == 0)


func gen_cell(x: int, y: int) -> Vector2i:
	var fx := float(x)
	var fy := float(y)
	var d := sqrt(fx * fx + fy * fy)
	if d < 7.5:
		if x == 0 and y == 0:
			return Vector2i(G_HEARTH, B_HEARTH)
		if is_hearth_cell(x, y):
			return Vector2i(G_HEARTH, B_HPART)
		var hb := AIR
		var hh := h01(x, y, seed + 5)
		if d > 4.0 and hh < 0.12:
			hb = B_ROOTS if hh < 0.06 else B_FIBER
		return Vector2i(G_HEARTH, hb)
	var dd := d + n_warp.get_noise_2d(fx, fy) * 20.0
	var r := D.BIOMES.size() - 1
	for i in D.BIOMES.size():
		if dd < D.BIOMES[i]["r"]:
			r = i
			break
	var g: int = ring_floor[r]
	# boss arenas
	if d > 30.0:
		var a := arena_near(x, y, 11.0)
		if not a.is_empty():
			var ac: Vector2i = a["c"]
			if ac.x == x and ac.y == y:
				return Vector2i(G_ARENA, D.bid("altar_%d" % a["ring"]))
			var ad := Vector2(x - ac.x, y - ac.y).length()
			if ad < 9.5:
				return Vector2i(G_ARENA if ad < 8.6 else g, AIR)
			return Vector2i(g, ring_wall[a["ring"]])
	# veil walls between rings
	if r < D.BIOMES.size() - 1 and dd > D.BIOMES[r]["r"] - 3.5:
		return Vector2i(g, ring_veil[r + 1])
	var c := n_cave.get_noise_2d(fx, fy)
	var open: float = D.BIOMES[r]["open"]
	var is_open := c > 0.2 - open or absf(n_tun.get_noise_2d(fx, fy)) < 0.03
	if d < 20.0:
		is_open = is_open or c > 0.05 - (20.0 - d) * 0.03
	if is_open:
		var lq: int = ring_liq[r]
		if lq >= 0 and d > 25.0 and n_liq.get_noise_2d(fx, fy) > 0.42:
			return Vector2i(lq, AIR)
		var h := h01(x, y, seed)
		if h < 0.03:
			return Vector2i(g, B_ROOTS)
		if h < 0.055:
			return Vector2i(g, B_FIBER)
		if h < 0.075:
			return Vector2i(g, ring_food[r])
		if h < 0.09:
			return Vector2i(g, ring_rock[r])
		if h < 0.098:
			return Vector2i(g, B_POT)
		if h < 0.0993 and d > 15.0:
			return Vector2i(g, B_CACHE)
		return Vector2i(g, AIR)
	var o := n_ore.get_noise_2d(fx, fy)
	if o > 0.74:
		return Vector2i(g, ring_ore[r])
	if n_ore.get_noise_2d(fx + 731.0, fy - 517.0) > 0.74:
		return Vector2i(g, ring_ore2[r])
	if h01(x, y, seed + 99) < 0.0035:
		return Vector2i(g, ring_gem[r])
	return Vector2i(g, ring_wall[r])


func chunk(cc: Vector2i) -> Dictionary:
	if chunks.has(cc):
		return chunks[cc]
	var gs := PackedInt32Array()
	var bs := PackedInt32Array()
	gs.resize(CH * CH)
	bs.resize(CH * CH)
	var ox := cc.x * CH
	var oy := cc.y * CH
	for j in CH:
		for i in CH:
			var v := gen_cell(ox + i, oy + j)
			gs[j * CH + i] = v.x
			bs[j * CH + i] = v.y
	if mods.has(cc):
		var m: Dictionary = mods[cc]
		for k in m:
			var v: Vector2i = m[k]
			gs[k] = v.x
			bs[k] = v.y
			# older saves may have edited the ground the great hearth now stands on
			var hx: int = ox + k % CH
			var hy: int = oy + k / CH
			if bs[k] == AIR and is_hearth_cell(hx, hy):
				bs[k] = B_HPART
	var c := {"g": gs, "b": bs}
	chunks[cc] = c
	return c


static func cc_of(x: int, y: int) -> Vector2i:
	return Vector2i(floori(x / float(CH)), floori(y / float(CH)))


func block(x: int, y: int) -> int:
	var cc := Vector2i(floori(x / float(CH)), floori(y / float(CH)))
	var c: Dictionary = chunks[cc] if chunks.has(cc) else chunk(cc)
	return c["b"][(y - cc.y * CH) * CH + (x - cc.x * CH)]


func ground(x: int, y: int) -> int:
	var cc := Vector2i(floori(x / float(CH)), floori(y / float(CH)))
	var c: Dictionary = chunks[cc] if chunks.has(cc) else chunk(cc)
	return c["g"][(y - cc.y * CH) * CH + (x - cc.x * CH)]


func bdef(x: int, y: int) -> Dictionary:
	return D.BLOCKS[block(x, y)]


func solid(x: int, y: int) -> bool:
	return D.BLOCKS[block(x, y)]["solid"]


## Walkable for creatures: not solid, not a door.
func open_for_mobs(x: int, y: int) -> bool:
	var b: Dictionary = D.BLOCKS[block(x, y)]
	return not b["solid"] and b["kind"] != "door"


func set_cell(x: int, y: int, g: int, b: int) -> void:
	var cc := cc_of(x, y)
	var c := chunk(cc)
	var idx := (y - cc.y * CH) * CH + (x - cc.x * CH)
	c["g"][idx] = g
	c["b"][idx] = b
	if not mods.has(cc):
		mods[cc] = {}
	mods[cc][idx] = Vector2i(g, b)
	dmg.erase(Vector2i(x, y))
	cell_changed.emit(Vector2i(x, y))


func set_block(x: int, y: int, b: int) -> void:
	set_cell(x, y, ground(x, y), b)


func set_ground(x: int, y: int, g: int) -> void:
	set_cell(x, y, g, block(x, y))


func drop_far(center: Vector2i, keep: int) -> void:
	for cc in chunks.keys():
		if absi(cc.x - center.x) > keep or absi(cc.y - center.y) > keep:
			chunks.erase(cc)


# ---------------- exploration ----------------

func mark_seen(x: int, y: int) -> bool:
	var cc := cc_of(x, y)
	if not seen.has(cc):
		var p := PackedByteArray()
		p.resize(CH * CH)
		seen[cc] = p
	var idx := (y - cc.y * CH) * CH + (x - cc.x * CH)
	if seen[cc][idx] == 0:
		seen[cc][idx] = 1
		seen_dirty[cc] = true
		return true
	return false


func was_seen(x: int, y: int) -> bool:
	var cc := cc_of(x, y)
	if not seen.has(cc):
		return false
	return seen[cc][(y - cc.y * CH) * CH + (x - cc.x * CH)] != 0


# ---------------- save ----------------

static func _k(v: Vector2i) -> String:
	return "%d,%d" % [v.x, v.y]


static func _v(k: String) -> Vector2i:
	var p := k.split(",")
	return Vector2i(int(p[0]), int(p[1]))


func to_save() -> Dictionary:
	var m := {}
	for cc in mods:
		var e := []
		var d: Dictionary = mods[cc]
		for idx in d:
			var v: Vector2i = d[idx]
			e.append_array([idx, v.x, v.y])
		m[_k(cc)] = e
	var me := {}
	for cell in meta:
		me[_k(cell)] = meta[cell]
	var se := {}
	for cc in seen:
		se[_k(cc)] = Marshalls.raw_to_base64(seen[cc])
	return {"mods": m, "meta": me, "seen": se}


func from_save(d: Dictionary) -> void:
	mods.clear()
	meta.clear()
	seen.clear()
	chunks.clear()
	var m: Dictionary = d.get("mods", {})
	for k in m:
		var e: Array = m[k]
		var dd := {}
		for i in range(0, e.size() - 2, 3):
			dd[int(e[i])] = Vector2i(int(e[i + 1]), int(e[i + 2]))
		mods[_v(k)] = dd
	var me: Dictionary = d.get("meta", {})
	for k in me:
		meta[_v(k)] = me[k]
	var se: Dictionary = d.get("seen", {})
	for k in se:
		seen[_v(k)] = Marshalls.base64_to_raw(se[k])
