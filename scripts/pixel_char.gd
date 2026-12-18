extends RefCounted
## The player, drawn pixel by pixel from hand-made templates and recoloured from the
## chosen look. Big head, dot eyes, small body: a chibi delver.
##
## Template letters:
##   S skin   E eye   W eye glint   R blush   H hair   C shirt   c sleeve (shirt in shadow)
##   L belt   G buckle   P trousers   B boots   . nothing (layers: keep what is below)

const W := 18
const H := 24

# ---------------- bodies ----------------

const HEAD_DOWN := [
	"..................",
	"..................",
	"..................",
	"....SSSSSSSSSS....",
	"...SSSSSSSSSSSS...",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSEWSSSSSSEWSS..",
	"..SSEESSSSSSEESS..",
	"...RSSSSSSSSSSR...",
	"....SSSSSSSSSS....",
]

const HEAD_UP := [
	"..................",
	"..................",
	"..................",
	"....SSSSSSSSSS....",
	"...SSSSSSSSSSSS...",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"..SSSSSSSSSSSSSS..",
	"...SSSSSSSSSSSS...",
	"....SSSSSSSSSS....",
]

const HEAD_SIDE := [
	"..................",
	"..................",
	"..................",
	".....SSSSSSSSS....",
	"....SSSSSSSSSSS...",
	"...SSSSSSSSSSSSS..",
	"...SSSSSSSSSSSSSS.",
	"...SSSSSSSSSSSSSS.",
	"...SSSSSSSSSSSSSS.",
	"...SSSSSSSSSSSSSS.",
	"...SSSSSSSSSSEWSS.",
	"...SSSSSSSSSSEESS.",
	"....SSSSSSSSSRSS..",
	".....SSSSSSSSSS...",
]

# torso + legs, rows 14..23, one list per walk frame
const BODY_DOWN := [
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...ccCCCCCCCCcc...",
		"...SSCCCCCCCCSS...",
		"....LLLLGLLLLL....",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....BBB..BBB.....",
		"..................",
		"..................",
	],
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...SSCCCCCCCCcc...",
		"....LLLLGLLLLSS...",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....BBB..PPP.....",
		"..........BBB.....",
		"..................",
		"..................",
	],
	[],
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...ccCCCCCCCCSS...",
		"...SSLLLGLLLLL....",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....PPP..BBB.....",
		".....BBB..........",
		"..................",
		"..................",
	],
]

const BODY_UP := [
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...ccCCCCCCCCcc...",
		"...SSCCCCCCCCSS...",
		"....LLLLLLLLLL....",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....BBB..BBB.....",
		"..................",
		"..................",
	],
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...ccCCCCCCCCSS...",
		"...SSLLLLLLLLL....",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....PPP..BBB.....",
		".....BBB..........",
		"..................",
		"..................",
	],
	[],
	[
		".....CCCCCCCC.....",
		"...ccCCCCCCCCcc...",
		"...SSCCCCCCCCcc...",
		"....LLLLLLLLLSS...",
		".....PPPPPPPP.....",
		".....PPP..PPP.....",
		".....BBB..PPP.....",
		"..........BBB.....",
		"..................",
		"..................",
	],
]

const BODY_SIDE := [
	[
		"......CCCCCC......",
		".....CCCCCCCC.....",
		".....CCccCCCC.....",
		".....CCSSCCCC.....",
		".....LLLLLLLL.....",
		"......PPPPPP......",
		"......PPPPP.......",
		"......BBBBBBB.....",
		"..................",
		"..................",
	],
	[
		"......CCCCCC......",
		".....CCCCCCcc.....",
		".....CCCCCCccS....",
		".....CCCCCCCSS....",
		".....LLLLLLLL.....",
		".....PPPPPPPP.....",
		"....PPP....PPP....",
		"...BBB......BBB...",
		"..................",
		"..................",
	],
	[],
	[
		"......CCCCCC......",
		"....ccCCCCCCC.....",
		"...SccCCCCCCC.....",
		"...SSCCCCCCCC.....",
		".....LLLLLLLL.....",
		".....PPPPPPPP.....",
		"....PPP....PPP....",
		"...BBB......BBB...",
		"..................",
		"..................",
	],
]

# ---------------- hair (layers over the head) ----------------

const HAIR_DOWN := [
	".................."
	, ".................."
	, "......HHHHHH......"
	, "....HHHHHHHHHH...."
	, "..HHHHHHHHHHHHHH.."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHH.HHH..HHH.HHH."
	, ".HH............HH."
	, ".HH............HH."
	, "..H............H.."
]

const HAIR_UP := [
	".................."
	, ".................."
	, "......HHHHHH......"
	, "....HHHHHHHHHH...."
	, "..HHHHHHHHHHHHHH.."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, ".HHHHHHHHHHHHHHHH."
	, "..HHHHHHHHHHHHHH.."
	, "...HHHHHHHHHHHH..."
]

const HAIR_SIDE := [
	".................."
	, ".................."
	, ".......HHHHHH....."
	, ".....HHHHHHHHHH..."
	, "...HHHHHHHHHHHHH.."
	, "..HHHHHHHHHHHHHHH."
	, "..HHHHHHHHHHHHHHH."
	, "..HHHHHHHHHHHHHHH."
	, "..HHHHHHHHH.HH..H."
	, "..HHHHHHHH........"
	, "..HHHHHHH........."
	, "..HHHHHHH........."
	, "...HHHHH.........."
]

# extra hair per style: [down, up, side]
const LONG := [
	[
		"..", "..", "..", "..", "..", "..", "..", "..", "..",
		".HH............HH.",
		".HH............HH.",
		".HH............HH.",
		".HH............HH.",
		".HHH..........HHH.",
		"..HH..........HH..",
		"..HH..........HH..",
		"..HH..........HH..",
		"...H..........H...",
	],
	[
		"..", "..", "..", "..", "..", "..", "..", "..", "..", "..", "..", "..",
		"..HHHHHHHHHHHHHH..",
		"..HHHHHHHHHHHHHH..",
		"...HHHHHHHHHHHH...",
		"...HHHHHHHHHHHH...",
		"...HHHHHHHHHHHH...",
		"....HHHHHHHHHH....",
		".....HHHHHHHH.....",
	],
	[
		"..", "..", "..", "..", "..", "..", "..", "..", "..",
		"..HHHHHHHH........",
		"..HHHHHHHH........",
		"..HHHHHHHH........",
		"..HHHHHHH.........",
		"..HHHHHH..........",
		"..HHHHH...........",
		"...HHHH...........",
		"...HHH............",
		"....H.............",
	],
]

const BUN := [
	[
		"......HHHHHH......",
		".....HHHHHHHH.....",
		"......HHHHHH......",
	],
	[
		"......HHHHHH......",
		".....HHHHHHHH.....",
		"......HHHHHH......",
	],
	[
		"..HHHHH...........",
		".HHHHHHH..........",
		"..HHHHHHHHHH......",
	],
]

const SPIKES := [
	[
		"...H....H....H....",
		"...HH..HHH..HH....",
		"..HHHHHHHHHHHHH...",
		"..HHHHHHHHHHHHHH..",
	],
	[
		"...H....H....H....",
		"...HH..HHH..HH....",
		"..HHHHHHHHHHHHH...",
		"..HHHHHHHHHHHHHH..",
	],
	[
		"....H....H...H....",
		"....HH..HHH.HH....",
		"...HHHHHHHHHHHH...",
		"..HHHHHHHHHHHHHH..",
	],
]

const OUTLINE := Color("1c1218")
const EYE := Color("1a1016")
const BOOT := Color("4a3022")
const BELT := Color("5a3a22")
const BUCKLE := Color("e8c060")


static func _put(grid: Array, rows: Array, y0: int) -> void:
	for j in rows.size():
		var row: String = rows[j]
		var y := y0 + j
		if y < 0 or y >= H:
			continue
		for i in mini(row.length(), W):
			var ch := row[i]
			if ch != ".":
				grid[y][i] = ch


## Builds the letter grid for a hair style (0-3), direction and walk frame (0-3).
static func grid(style: int, dir: String, f: int) -> Array:
	var g := []
	for y in H:
		var r := []
		r.resize(W)
		r.fill(".")
		g.append(r)
	var di := {"down": 0, "up": 1, "side": 2}[dir] as int
	var head: Array = [HEAD_DOWN, HEAD_UP, HEAD_SIDE][di]
	var bodies: Array = [BODY_DOWN, BODY_UP, BODY_SIDE][di]
	var body: Array = bodies[f % 4]
	if body.is_empty():
		body = bodies[0]
	_put(g, head, 0)
	_put(g, body, 14)
	if style == 1:
		_put(g, LONG[di], 0)
	_put(g, [HAIR_DOWN, HAIR_UP, HAIR_SIDE][di], 0)
	if style == 2:
		_put(g, BUN[di], 0)
	elif style == 3:
		_put(g, SPIKES[di], 0)
	return g


## Paints a sprite for a look: hand-picked shading per region, then a dark outline.
static func build(look: Dictionary, dir: String, f: int) -> Image:
	var g := grid(int(look.get("hair", 0)), dir, f)
	var skin := Color(str(look.get("skin", "f0c8a0")))
	var hair := Color(str(look.get("hc", "6a3a20")))
	var shirt := Color(str(look.get("shirt", "3a7ab8")))
	var pants := Color(str(look.get("pants", "4a4038")))
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var at := func(x: int, y: int) -> String:
		if x < 0 or y < 0 or x >= W or y >= H:
			return "."
		return g[y][x]
	for y in H:
		for x in W:
			var ch: String = g[y][x]
			if ch == ".":
				continue
			var up: String = at.call(x, y - 1)
			var dn: String = at.call(x, y + 1)
			var lf: String = at.call(x - 1, y)
			var rt: String = at.call(x + 1, y)
			var c := Color.MAGENTA
			match ch:
				"S", "R":
					c = skin
					if ch == "R":
						c = skin.lerp(Color("ff7a8a"), 0.35)
					elif up == "H":
						c = _shade(skin) # shadow cast by the fringe
					elif rt == "." or dn == ".":
						c = _shade(skin)
					elif lf == "." and up == ".":
						c = _light(skin)
				"W":
					c = Color("fff8f0") # a glint so the eyes read as eyes
				"E":
					c = EYE
				"H":
					c = hair
					if dn != "H" and dn != ".":
						c = _shade(hair)
					elif rt == "." or (dn == "." and y > 6):
						c = _shade(hair)
					elif up == "." and x < W / 2 + 2:
						c = _light(hair)
					elif (y == 4 and x >= 5 and x <= 8) or (y == 5 and x >= 4 and x <= 6):
						c = _light(hair) # shine
				"C", "c":
					c = shirt if ch == "C" else _shade(shirt)
					if ch == "C" and (rt == "c" or rt == "." or dn == "L"):
						c = _shade(shirt)
					elif ch == "C" and up == ".":
						c = _light(shirt)
				"L":
					c = BELT
				"G":
					c = BUCKLE
				"P":
					c = pants
					if rt == "." or dn == "B":
						c = _shade(pants)
				"B":
					c = BOOT if up != "." else BOOT.lightened(0.2)
			img.set_pixel(x, y, c)
	# dark outline around the silhouette
	var out := img.duplicate()
	for y in H:
		for x in W:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < W and q.y < H and img.get_pixel(q.x, q.y).a > 0.0:
					out.set_pixel(x, y, OUTLINE)
					break
	return out


static func _shade(c: Color) -> Color:
	var s := c * Color(0.68, 0.64, 0.74)
	s.a = 1.0
	return Color.from_hsv(fposmod(s.h - 0.02, 1.0), minf(s.s * 1.1, 1.0), s.v)


static func _light(c: Color) -> Color:
	return c.lerp(Color(1.0, 0.97, 0.86), 0.28)
