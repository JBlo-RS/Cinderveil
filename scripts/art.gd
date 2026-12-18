extends RefCounted
## Looks up baked art (res://art/...) with caching. Returns null when an image is missing,
## and callers draw a plain shape instead.

const D = preload("res://scripts/data.gd")
const PCHAR = preload("res://scripts/pixel_char.gd")

static var _c := {}
static var _wall_key := {}


static func tex(path: String) -> Texture2D:
	if _c.has(path):
		return _c[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_c[path] = t
	return t


static func _h(x: int, y: int) -> int:
	var n := x * 73856093 ^ y * 19349663
	return absi(n)


static func ground(g: int, x: int, y: int) -> Texture2D:
	var id: String = D.GROUNDS[g]["id"]
	var t := tex("res://art/tiles/g_%s_%d.png" % [id, _h(x, y) % 4])
	if t == null:
		t = tex("res://art/tiles/g_%s_0.png" % id)
	return t


static func decal(g: int, n: int) -> Texture2D:
	var id: String = D.GROUNDS[g]["id"]
	return tex("res://art/tiles/d_%s_%d.png" % [id, n % 3])


static func wall_key(B: Dictionary) -> String:
	var id: String = B["id"]
	if _wall_key.has(id):
		return _wall_key[id]
	var k := ""
	match B["kind"]:
		"veil":
			k = "veil"
		"built":
			k = id
		_:
			k = D.BIOMES[int(B.get("ring", 0))]["wall"]
	_wall_key[id] = k
	return k


static func wall_top(B: Dictionary, x: int, y: int) -> Texture2D:
	var k := wall_key(B)
	var t := tex("res://art/tiles/w_%s_%d.png" % [k, _h(x, y) % 3])
	if t == null:
		t = tex("res://art/tiles/w_%s_0.png" % k)
	return t


static func wall_face(B: Dictionary) -> Texture2D:
	return tex("res://art/tiles/f_%s.png" % wall_key(B))


static func ore_overlay(B: Dictionary) -> Texture2D:
	var id: String = B["id"]
	return tex("res://art/tiles/ore_%s.png" % B.get("art", id.substr(2)))


static func obj(id: String, x: int = 0, y: int = 0) -> Texture2D:
	var t := tex("res://art/obj/%s.png" % id)
	return t


static func item(id: String) -> Texture2D:
	var t := tex("res://art/items/%s.png" % id)
	if t == null:
		t = tex("res://art/obj/%s.png" % id)
	if t == null and id.begins_with("floor_"):
		t = ground(D.gid(id), 0, 0)
	return t


static func mob(id: String) -> Texture2D:
	return tex("res://art/mobs/%s.png" % id)


static func boss(id: String) -> Texture2D:
	return tex("res://art/bosses/%s.png" % id)


## Default look for the player when a save has none.
const LOOK := {"hair": 0, "skin": "f0c8a0", "hc": "6a3a20", "shirt": "3a7ab8", "pants": "4a4038"}


## Player sprite for a look, direction ("down", "up", "side") and walk frame 0-3.
## The baked frames are grey shading plus a region mask; this recolours them once and caches.
static func player(look: Dictionary, dir: String, f: int) -> Texture2D:
	var key := "pl|%s|%s|%s|%s|%s|%s|%d" % [look.get("hair", 0), look.get("skin", ""), look.get("hc", ""), look.get("shirt", ""), look.get("pants", ""), dir, f]
	if _c.has(key):
		return _c[key]
	var l := LOOK.duplicate()
	l.merge(look, true)
	var t := ImageTexture.create_from_image(PCHAR.build(l, dir, f))
	_c[key] = t
	return t


static func _ov(g: float, c: float) -> float:
	return clampf(2.0 * g * c if g < 0.5 else 1.0 - 2.0 * (1.0 - g) * (1.0 - c), 0.0, 1.0)


static func edge_shadow() -> Texture2D:
	if _c.has("_edge"):
		return _c["_edge"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 8
	gt.height = 32
	_c["_edge"] = gt
	return gt


static func glow() -> Texture2D:
	if _c.has("_glow"):
		return _c["_glow"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.3, Color(1, 1, 1, 0.5))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_c["_glow"] = gt
	return gt


## Familiar sprite: a small floating flame spirit, hand-placed pixels, tinted per tome.
const MINION := [
	"....o...",
	"...oLo..",
	"..oLCLo.",
	".oLCCCLo",
	".oCEhEDo",
	".oCCCCDo",
	"..oDCDo.",
	"..oD.Do.",
	"...o.o..",
]


static func minion(col: Color) -> Texture2D:
	var key := "mn|" + col.to_html()
	if _c.has(key):
		return _c[key]
	var img := Image.create(MINION[0].length(), MINION.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in MINION.size():
		var row: String = MINION[y]
		for x in row.length():
			var ch := row[x]
			var c := Color(0, 0, 0, 0)
			match ch:
				"o":
					c = Color("1c1218")
				"C":
					c = col
				"L":
					c = col.lerp(Color(1, 0.97, 0.85), 0.45)
				"D":
					c = col.darkened(0.35)
				"E":
					c = Color("1a1016")
				"h":
					c = col.lerp(Color(1, 1, 1), 0.7)
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	_c[key] = t
	return t


# ---------------- the great hearth ----------------
# Socket pixels on the seven shard stones (in the base picture), first boss first.
const HEARTH_SOCKETS := [Vector2(43, 72), Vector2(14, 68), Vector2(7, 60), Vector2(27, 53), Vector2(59, 53), Vector2(79, 60), Vector2(72, 68)]
const HEARTH_MID := Vector2(44, 84) # middle of the dais in the base picture


## Draws the great hearth with its dais centred on `at`. k = screen pixels per art pixel.
## level = shards returned: each one lights a stone and the ember above the fire grows brighter.
static func draw_hearth(ci: CanvasItem, at: Vector2, k: float, t: float, level: int, title: bool) -> void:
	var base := tex("res://art/obj/hearth.png")
	if base == null:
		return
	var o := (at - HEARTH_MID * k).round()
	var gl := glow()
	var fire_c := o + Vector2(44, 10) * k
	var pulse := 1.0 + sin(t * 2.1) * 0.05 + sin(t * 6.7) * 0.02
	var heat := 0.5 + 0.07 * level
	if not title:
		ci.draw_texture_rect(gl, Rect2(fire_c - Vector2(64, 64) * k * pulse, Vector2(128, 128) * k * pulse), false, Color(1.0, 0.5, 0.2, 0.22 + 0.03 * level))
	ci.draw_texture_rect(base, Rect2(o, Vector2(base.get_width(), base.get_height()) * k), false)
	# shards set in the stones
	for i in mini(level, HEARTH_SOCKETS.size()):
		var gc := Color(D.GEMS[i]["c"])
		var sp: Vector2 = o + HEARTH_SOCKETS[i] * k
		var gp := 1.0 + sin(t * 3.0 + i) * 0.15
		ci.draw_texture_rect(gl, Rect2(sp + Vector2(1.5, 1.5) * k - Vector2(11, 11) * k * gp, Vector2(22, 22) * k * gp), false, Color(gc, 0.6))
		ci.draw_rect(Rect2(sp, Vector2(3, 3) * k), gc)
		ci.draw_rect(Rect2(sp + Vector2(0, 2) * k, Vector2(3, 1) * k), gc.darkened(0.3))
		ci.draw_rect(Rect2(sp, Vector2(k, k)), gc.lightened(0.7))
	# the fire grows as shards come home; with all seven it becomes the white-gold Sunfire
	var fi := int(t * 9.0) % 6
	var sun := level >= 7
	var f: Texture2D
	if sun:
		f = tex("res://art/obj/hearth_sun_%d.png" % fi)
	else:
		f = tex("res://art/obj/hearth_fire_%d_%d.png" % [0 if level < 2 else (1 if level < 5 else 2), fi])
	if sun:
		# a pillar of light rising out of the bowl
		for j in 6:
			var w := (16.0 - j * 2.0) * k
			var a := (0.05 + 0.025 * j) * (0.85 + 0.15 * sin(t * 2.0))
			ci.draw_rect(Rect2(Vector2(fire_c.x - w * 0.5, o.y - 400.0 * k), Vector2(w, 400.0 * k + 36.0 * k)), Color(1.0, 0.92, 0.7, a))
	if f:
		var fg := Color(1.0, 0.92, 0.7, 0.55) if sun else Color(1.0, 0.75, 0.35, heat * 0.5)
		ci.draw_texture_rect(gl, Rect2(fire_c - Vector2(34, 36) * k * pulse, Vector2(68, 72) * k * pulse), false, fg)
		ci.draw_texture_rect(f, Rect2(o + Vector2(13, -28) * k, Vector2(f.get_width(), f.get_height()) * k), false)
	var fr := tex("res://art/obj/hearth_front.png")
	if fr:
		ci.draw_texture_rect(fr, Rect2(o, Vector2(fr.get_width(), fr.get_height()) * k), false)
	# sparks drifting up out of the fire
	for i in (18 if level >= 2 else 8):
		var ph := fmod(t * (0.3 + 0.04 * (i % 5)) + i * 0.137, 1.0)
		var sx := 44.0 + sin(i * 2.4) * 17.0 * (1.0 - ph * 0.5) + sin(t * 1.3 + i) * 4.0 * ph
		var sy := 30.0 - ph * 80.0
		var a := (1.0 - ph) * (0.6 + 0.4 * sin(t * 9.0 + i))
		ci.draw_rect(Rect2(o + Vector2(sx, sy).round() * k, Vector2(k, k)), Color(1.0, 0.75 - ph * 0.4, 0.3, a))
	# the sun-ember, hovering over the flames once the first shard is home
	if level > 0:
		var e := tex("res://art/obj/hearth_ember.png")
		if e:
			var bob := roundf(sin(t * 1.6) * 2.0)
			var ep := o + Vector2(37, -48 + bob) * k
			var ec := ep + Vector2(7.5, 9) * k
			var eg := 0.35 + 0.08 * level
			ci.draw_texture_rect(gl, Rect2(ec - Vector2(18, 18) * k * pulse, Vector2(36, 36) * k * pulse), false, Color(1.0, 0.85, 0.5, eg))
			ci.draw_texture_rect(e, Rect2(ep, Vector2(e.get_width(), e.get_height()) * k), false)
