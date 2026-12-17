extends RefCounted
## Looks up baked art (res://art/...) with caching. Returns null when an image is missing,
## and callers draw a plain shape instead.

const D = preload("res://scripts/data.gd")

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
	var t := tex("res://art/tiles/g_%s_%d.png" % [id, _h(x, y) % 3])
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
	var t := tex("res://art/tiles/w_%s_%d.png" % [k, _h(x, y) % 2])
	if t == null:
		t = tex("res://art/tiles/w_%s_0.png" % k)
	return t


static func wall_face(B: Dictionary) -> Texture2D:
	return tex("res://art/tiles/f_%s.png" % wall_key(B))


static func ore_overlay(B: Dictionary) -> Texture2D:
	var id: String = B["id"]
	return tex("res://art/tiles/ore_%s.png" % id.substr(2))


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
