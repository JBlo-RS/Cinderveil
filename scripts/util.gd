extends RefCounted
## Shared look: palette, fonts, icons, baked 3D art, panel styles, number formatting.

const ICONS = preload("res://scripts/icons_data.gd")
const PFONT = preload("res://scripts/pixel_font.gd")
const PICON = preload("res://scripts/pixel_icons.gd")

const INK := Color("f6ead6")
const MUT := Color("bba58a")
const DIM := Color("6e5c4b")
const BG := Color("0d0908")
const PANEL := Color("231914")
const PANEL2 := Color("3a2a20")
const LINE := Color("6b4f3a")
const OUT := Color("0e0806") # pixel outline
const AC := Color("ffb347")
const AC2 := Color("7a5cff")
const GOLD := Color("ffd65a")
const BAD := Color("e9473f")
const GOOD := Color("8fe06a")
const PX := 3 # screen pixels per UI art pixel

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

## The game's bitmap font (see pixel_font.gd): "bold", "semi" and "display" use the
## heavy weight, everything else the regular one.
static func font(kind: String = "body") -> Font:
	var bold := kind in ["bold", "semi", "display"]
	var key := "bold" if bold else "reg"
	if not _fonts.has(key):
		_fonts[key] = PFONT.make(bold)
	return _fonts[key]


## Screen pixels per font pixel at a font size (fonts only scale by whole numbers).
static func font_px(sz: int) -> float:
	return maxf(1.0, floorf(sz / float(PFONT.FIXED)))


## Theme for every control: pixel font, drop-shadowed text.
static func theme() -> Theme:
	if _tex.has("_theme"):
		return _tex["_theme"]
	var th := Theme.new()
	th.default_font = font("body")
	th.default_font_size = 16
	for cls in ["Label", "Button", "LineEdit", "RichTextLabel", "CheckBox", "CheckButton", "OptionButton"]:
		th.set_color("font_shadow_color", cls, Color(OUT, 0.85))
		th.set_constant("shadow_offset_x", cls, 2)
		th.set_constant("shadow_offset_y", cls, 2)
		th.set_constant("shadow_outline_size", cls, 0)
		th.set_constant("outline_size", cls, 0)
	_tex["_theme"] = th
	return th


# ---------------- textures ----------------

static func icon(name: String) -> Texture2D:
	var n: String = GLYPHS.get(name, name)
	if PICON.has(n) or PICON.has(name):
		var pk := "px|" + (n if PICON.has(n) else name)
		if not _icons.has(pk):
			var im := PICON.make(n if PICON.has(n) else name)
			im.resize(12 * PX, 12 * PX, Image.INTERPOLATE_NEAREST)
			_icons[pk] = ImageTexture.create_from_image(im)
		return _icons[pk]
	if not ICONS.SVG.has(n):
		n = "circle-dot"
	if _icons.has(n):
		return _icons[n]
	# rasterise small with a thick stroke, snap to hard pixels, then blow up 3x
	var img := Image.new()
	img.load_svg_from_string(ICONS.SVG[n].replace("stroke-width='2'", "stroke-width='2.7'"), 0.75)
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if c.a > 0.42 else 0.0))
	img.resize(img.get_width() * PX, img.get_height() * PX, Image.INTERPOLATE_NEAREST)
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

## Pixel frame texture, drawn at 1x and blown up PX times: dark outline with clipped corners,
## a bevelled border (light top-left, dark bottom-right) and a flat fill.
static func frame_tex(fill: Color, border: Color, chamfer: int = 2, bevel: bool = true, bw: int = 1) -> ImageTexture:
	var key := "fr|%s|%s|%d|%s|%d" % [fill.to_html(), border.to_html(), chamfer, bevel, bw]
	if _grads.has(key):
		return _grads[key]
	var n := 12
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hi := border.lightened(0.28)
	var lo := border.darkened(0.35)
	if border.a <= 0.01:
		hi = Color(fill.lightened(0.18), fill.a)
		lo = Color(fill.darkened(0.3), fill.a)
	for y in n:
		for x in n:
			# distance into the shape from the nearest edge, with chamfered corners
			var dx := mini(x, n - 1 - x)
			var dy := mini(y, n - 1 - y)
			if dx + dy < chamfer:
				continue
			var d := mini(dx, dy)
			if dx + dy == chamfer:
				d = 0
			var c := fill
			if d == 0:
				c = OUT
				c.a = maxf(0.85, fill.a)
			elif d <= bw:
				if bevel:
					c = hi if (y < n / 2 and dy <= dx) or (x < n / 2 and dx < dy) else lo
					if (y < n / 2 and dy <= bw and x >= n / 2) or (x < n / 2 and dx <= bw and y >= n / 2):
						c = border
				else:
					c = border
				if border.a <= 0.01 and not bevel:
					c = fill
			img.set_pixel(x, y, c)
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	var tx := ImageTexture.create_from_image(img)
	_grads[key] = tx
	return tx


## Inventory slot: a sunken well (dark top-left, lit lower-right lip). Gold rim when selected.
static func slot_box(selected: bool, hover: bool = false, tint: Color = Color(0, 0, 0, 0)) -> StyleBoxTexture:
	var key := "slot|%s|%s|%s" % [selected, hover, tint.to_html()]
	if _grads.has(key):
		return _grads[key]
	var n := 12
	var fill := Color("1d1512").lerp(Color(tint, 1.0), tint.a)
	if hover:
		fill = fill.lightened(0.06)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var dx := mini(x, n - 1 - x)
			var dy := mini(y, n - 1 - y)
			if dx + dy < 1:
				continue
			var c := fill
			if dx == 0 or dy == 0:
				c = Color("3e2e24") if not selected else GOLD
			elif selected and (dx == 1 or dy == 1):
				c = GOLD.darkened(0.3)
			elif x == 1 or y == 1:
				c = Color("0c0807")
			elif x == n - 2 or y == n - 2:
				c = Color("4a382b")
			img.set_pixel(x, y, c)
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	for s in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		sb.set_texture_margin(s, 3 * PX)
		sb.set_content_margin(s, 2 * PX)
	_grads[key] = sb
	return sb


static func pixbox(fill: Color, border: Color, chamfer: int = 2, pad: int = 12, bevel: bool = true, bw: int = 1) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = frame_tex(fill, border, chamfer, bevel, bw)
	var m := (chamfer + bw + 1) * PX
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.75
	sb.content_margin_bottom = pad * 0.75
	return sb


## Kept for older call sites: radius picks the corner clip, bw the border thickness.
static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 18, bw: int = 0, pad: int = 12) -> StyleBox:
	var ch := 1 if radius < 10 else 2
	return pixbox(bg, border, ch, pad, true, 2 if bw >= 3 else 1)


## Main panel: warm dark fill, wooden border.
static func glass(_radius: int = 28, pad: int = 18, alpha: float = 0.86, border: Color = LINE) -> StyleBox:
	return pixbox(Color(PANEL, maxf(alpha, 0.94)), border, 2, pad, true, 2)


## Button face in pixel style: flat colour, light top row, dark lower lip.
static func grad_tex(a: Color, b: Color, _radius: int = 44, _outline: float = 0.22) -> ImageTexture:
	var key := "bt|%s|%s" % [a.to_html(), b.to_html()]
	if _grads.has(key):
		return _grads[key]
	var n := 12
	var fill := a.lerp(b, 0.5)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var dx := mini(x, n - 1 - x)
			var dy := mini(y, n - 1 - y)
			if dx + dy < 2:
				continue
			var c := fill
			if dx == 0 or dy == 0 or dx + dy == 2:
				c = OUT
			elif y == 1 or (y == 2 and (x == 1 or x == n - 2)):
				c = fill.lightened(0.35)
			elif y >= n - 3:
				c = fill.darkened(0.32)
			elif x == 1:
				c = fill.lightened(0.15)
			elif x == n - 2:
				c = fill.darkened(0.15)
			c.a = maxf(c.a, a.a) if dx == 0 or dy == 0 else a.a
			img.set_pixel(x, y, c)
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(img)
	_grads[key] = t
	return t


static func grad_box(a: Color, b: Color, _radius: int = 44, pad: int = 16) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = grad_tex(a, b)
	var m := 4 * PX
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6 + PX
	return sb


## Pixel disc: filled circle with outline and a light top-left arc, for round buttons.
static func disc_tex(fill: Color, rad: int) -> ImageTexture:
	var key := "dc|%s|%d" % [fill.to_html(), rad]
	if _grads.has(key):
		return _grads[key]
	var n := rad * 2
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c0 := Vector2(rad - 0.5, rad - 0.5)
	for y in n:
		for x in n:
			var v := Vector2(x, y) - c0
			var d := v.length()
			if d > rad - 0.3:
				continue
			var c := fill
			if d > rad - 1.3:
				c = OUT
				c.a = maxf(0.8, fill.a)
			elif d > rad - 2.3:
				c = fill.lightened(0.3) if v.x + v.y < -rad * 0.4 else (fill.darkened(0.3) if v.x + v.y > rad * 0.4 else fill)
			img.set_pixel(x, y, c)
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(img)
	_grads[key] = t
	return t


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
	var s := size
	var m := col
	if is_pixel_icon(name):
		s = maxf(12.0, roundf(size / 12.0) * 12.0)
		m = icon_mod(col)
	ci.draw_texture_rect(icon(name), Rect2((c - Vector2(s, s) * 0.5).round(), Vector2(s, s)), false, m)


static func is_pixel_icon(name: String) -> bool:
	return PICON.has(GLYPHS.get(name, name)) or PICON.has(name)


## Colour icons keep their own colours; a dark tint just dims them.
static func icon_mod(col: Color) -> Color:
	var v := 1.0 if col.get_luminance() > 0.45 else 0.55
	return Color(v, v, v, col.a)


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
	var p := Vector2(center.x - w / 2.0, center.y + sz * 0.36).round()
	if outline > 0:
		var s := font_px(sz)
		ci.draw_string(f, p + Vector2(s, s), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, ocol)
		if outline >= 8:
			ci.draw_string(f, p + Vector2(0, s), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, ocol)
			ci.draw_string(f, p + Vector2(s, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, ocol)
	ci.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## Right-aligned text whose baseline ends at the given point, with a hard outline.
static func text_r(ci: CanvasItem, f: Font, t: String, end: Vector2, sz: int, col: Color) -> void:
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var p := Vector2(end.x - w, end.y).round()
	var s := font_px(sz)
	ci.draw_string(f, p + Vector2(s, s), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, OUT)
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
