extends RefCounted
## Shared look: palette, fonts, icons, baked 3D art, panel styles, number formatting.

const ICONS = preload("res://scripts/icons_data.gd")

const INK := Color("eef3ff")
const MUT := Color("8d97b5")
const DIM := Color("4b5573")
const BG := Color("05070d")
const PANEL := Color(0.055, 0.07, 0.105, 0.86)
const PANEL2 := Color(0.1, 0.12, 0.175, 0.92)
const LINE := Color(1, 1, 1, 0.09)
const AC := Color("36f1dc")
const AC2 := Color("8a63ff")
const GOLD := Color("ffcc4d")
const BAD := Color("ff5470")
const GOOD := Color("4cf0a0")

const SUFFIX := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]

const GLYPHS := {
	"drill": "drill", "ring": "circle-dot", "teeth": "sword", "spin": "refresh-cw", "star": "star", "bomb": "bomb",
	"bolt": "zap", "crack": "hammer", "fork": "git-fork", "gem": "gem", "clock": "clock", "flame": "flame",
	"coin": "coins", "eye": "eye", "arrow": "trending-up", "skull": "skull", "flask": "flask-conical", "drone": "orbit",
	"rack": "server", "book": "book-open", "battery": "battery-charging", "cell": "battery-plus", "snow": "snowflake",
	"wave": "activity", "grid": "layout-grid", "boulder": "mountain", "capsule": "pill", "magnet": "magnet",
	"heart": "heart", "tree": "network", "anvil": "anvil", "reactor": "atom", "gear": "settings", "pause": "pause",
}

static var _icons := {}
static var _tex := {}
static var _fonts := {}
static var _grads := {}


# ---------------- fonts ----------------

static func font(kind: String = "body") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var path := "res://assets/fonts/Unbounded.ttf" if kind == "display" else "res://assets/fonts/Outfit.ttf"
	var base: FontFile = load(path)
	var fv := FontVariation.new()
	fv.base_font = base
	var w := {"body": 500, "semi": 600, "bold": 700, "display": 700, "light": 400}
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w.get(kind, 500)}
	if kind == "display":
		fv.spacing_glyph = 1
	_fonts[kind] = fv
	return fv


# ---------------- textures ----------------

static func icon(name: String) -> Texture2D:
	var n: String = GLYPHS.get(name, name)
	if not ICONS.SVG.has(n):
		n = "circle-dot"
	if _icons.has(n):
		return _icons[n]
	var img := Image.new()
	img.load_svg_from_string(ICONS.SVG[n], 4.0)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_icons[n] = t
	return t


static func art(path: String) -> Texture2D:
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex[path] = t
	return t


static func res_tex(id: String) -> Texture2D:
	return art("res://art/ui/res_%s.png" % id)


static func rock_tex(type: String, v: int) -> Texture2D:
	var t := art("res://art/rocks/%s_%d.png" % [type, v])
	if t == null:
		t = art("res://art/rocks/%s_0.png" % type)
	return t


static func boss_tex(kind: String) -> Texture2D:
	return art("res://art/bosses/%s.png" % kind)


## Soft round glow (white centre fading to clear). Tint it when drawing.
static func glow() -> Texture2D:
	if _tex.has("_glow"):
		return _tex["_glow"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.55))
	g.add_point(0.6, Color(1, 1, 1, 0.12))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	_tex["_glow"] = gt
	return gt


# ---------------- styles ----------------

static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 18, bw: int = 0, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.75
	sb.content_margin_bottom = pad * 0.75
	sb.anti_aliasing = true
	sb.corner_detail = 12
	return sb


## Frosted glass card: translucent fill, hairline border, soft shadow.
static func glass(radius: int = 28, pad: int = 18, alpha: float = 0.86, border: Color = LINE) -> StyleBoxFlat:
	var sb := box(Color(PANEL, alpha), border, radius, 2, pad)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	return sb


## Rounded gradient pill texture (left colour to right colour, glossy top).
static func grad_tex(a: Color, b: Color, radius: int = 44, outline: float = 0.22) -> ImageTexture:
	var key := "%s|%s|%d|%.2f" % [a.to_html(), b.to_html(), radius, outline]
	if _grads.has(key):
		return _grads[key]
	var w := radius * 2 + 64
	var h := radius * 2 + 8
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := float(radius)
	for y in h:
		for x in w:
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var qx := maxf(absf(px - w * 0.5) - (w * 0.5 - r - 1.0), 0.0)
			var qy := maxf(absf(py - h * 0.5) - (h * 0.5 - r - 1.0), 0.0)
			var d := sqrt(qx * qx + qy * qy) - r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var c := a.lerp(b, clampf(float(x) / w, 0.0, 1.0))
			var gloss := clampf(1.0 - py / (h * 0.55), 0.0, 1.0)
			c = c.lerp(Color.WHITE, gloss * 0.16)
			var edge := clampf(1.0 - absf(d + 1.6) / 1.4, 0.0, 1.0)
			c = c.lerp(Color.WHITE, edge * outline)
			c.a = cov * a.a
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	_grads[key] = t
	return t


static func grad_box(a: Color, b: Color, radius: int = 44, pad: int = 16) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = grad_tex(a, b, radius)
	sb.texture_margin_left = radius + 2
	sb.texture_margin_right = radius + 2
	sb.texture_margin_top = radius + 2
	sb.texture_margin_bottom = radius + 2
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	return sb


## Notch and system-bar insets in viewport units: x = top, y = bottom.
static func safe(ci: Control) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var ws := DisplayServer.window_get_size()
	var sa := DisplayServer.get_display_safe_area()
	var vp := ci.get_viewport_rect().size
	var k := vp.y / maxf(1.0, float(ws.y))
	return Vector2(maxf(0.0, float(sa.position.y) * k), maxf(0.0, float(ws.y - sa.end.y) * k))


## Notch and system-bar insets for landscape, in viewport units: x = left, y = right.
static func safe_lr(ci: CanvasItem) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var ws := DisplayServer.window_get_size()
	var sa := DisplayServer.get_display_safe_area()
	var vp := ci.get_viewport_rect().size
	var k := vp.x / maxf(1.0, float(ws.x))
	return Vector2(maxf(0.0, float(sa.position.x) * k), maxf(0.0, float(ws.x - sa.end.x) * k))


# ---------------- drawing ----------------

static func ring(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float = 2.0) -> void:
	ci.draw_arc(c, r, 0.0, TAU, maxi(24, int(r * 1.4)), col, w, true)


static func draw_icon(ci: CanvasItem, name: String, c: Vector2, size: float, col: Color) -> void:
	ci.draw_texture_rect(icon(name), Rect2(c - Vector2(size, size) * 0.5, Vector2(size, size)), false, col)


## Resource icon (baked 3D). s is roughly the icon's radius.
static func draw_res(ci: CanvasItem, id: String, c: Vector2, s: float, _col: Color = Color.WHITE) -> void:
	var t := res_tex(id)
	if t == null:
		ci.draw_circle(c, s * 0.7, _col)
		return
	var h := s * 1.45
	ci.draw_texture_rect(t, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), false)


## Line icon. s is half the icon size (kept from the old glyph API).
static func draw_glyph(ci: CanvasItem, g: String, c: Vector2, s: float, col: Color) -> void:
	draw_icon(ci, g, c, s * 2.0, col)


static func text_c(ci: CanvasItem, f: Font, t: String, center: Vector2, sz: int, col: Color, outline: int = 0, ocol: Color = Color(0, 0, 0, 0.6)) -> void:
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var p := Vector2(center.x - w / 2.0, center.y + sz * 0.36)
	if outline > 0:
		ci.draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, outline, ocol)
	ci.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


# ---------------- numbers ----------------

static func fmt(n: float) -> String:
	if is_nan(n) or is_inf(n):
		return "∞"
	if n < 0.0:
		return "-" + fmt(-n)
	if n < 10.0 and absf(n - roundf(n)) > 0.05:
		return "%.1f" % n
	if n < 1000.0:
		return str(int(floorf(n)))
	var i := 0
	while n >= 1000.0 and i < SUFFIX.size() - 1:
		n /= 1000.0
		i += 1
	if n >= 1000.0:
		var e := int(floorf(log(n) / log(10.0)))
		return "%.2fe%d" % [n / pow(10.0, e), e + i * 3]
	if n < 10.0:
		return "%.2f%s" % [n, SUFFIX[i]]
	if n < 100.0:
		return "%.1f%s" % [n, SUFFIX[i]]
	return "%d%s" % [int(n), SUFFIX[i]]


static func fmt_time(sec: float) -> String:
	var s := int(sec)
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm %ds" % [s / 60, s % 60]
	return "%dh %dm" % [s / 3600, (s % 3600) / 60]


const STAT_NAMES := {
	"dmg": "Damage", "rad": "Drill radius", "speed": "Hits per second", "bat": "Battery", "drain": "Drain growth",
	"res": "Resource gain", "spawn": "Rocks per second", "cap": "Max rocks", "crit": "Critical chance",
	"critm": "Critical damage", "chain": "Arc damage", "chain_n": "Arc targets", "cell": "Cell chance",
	"cellsec": "Seconds per cell", "cellmax": "Cells per dig", "drones": "Drones", "drone_dmg": "Drone damage",
	"burn": "Burn damage", "burn_t": "Burn time", "pierce": "Armour pierce", "luck": "Rich rock bonus",
	"big": "Boulder chance", "power": "Power-up chance", "pdur": "Power-up duration", "pull": "Pull strength",
	"combo": "Combo bonus cap", "boss": "Boss damage", "slots": "Module slots", "offline": "Auto-Miner level",
	"offline_x": "Auto-Miner rate", "bounty": "Boss rewards", "seismic": "Seismic power", "od_t": "Overdrive time",
	"ion_n": "Ion strikes", "stasis": "Stasis time", "refine": "Refining cost",
}


static func stat_text(k: String, v: float) -> String:
	if k == "drain":
		return "x%.2f" % (v / 0.02)
	if k in ["crit", "chain", "cell", "big", "power", "luck", "combo", "pierce", "burn", "drone_dmg"]:
		return fmt(v) + "%"
	if k in ["res", "boss", "bounty", "seismic", "pdur", "refine", "offline_x"]:
		return "x" + ("%.2f" % v if v < 100.0 else fmt(v))
	if k in ["bat", "cellsec", "od_t", "burn_t", "stasis"]:
		return fmt(v) + "s"
	if k == "speed":
		return "%.1f" % v
	return fmt(v)
