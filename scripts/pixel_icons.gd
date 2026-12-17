extends RefCounted
## Hand-drawn 10x10 colour icons for the interface. An outline and edge shading are
## added automatically; the result is 12x12 art pixels.

const PAL := {
	"r": "e9473f", "R": "a02a2a", "w": "f4ead8", "g": "a4a2b0", "k": "6a6878", "G": "6ac04a", "D": "3a7a2c",
	"b": "a86a3a", "B": "6a4024", "Y": "ff9a2a", "y": "ffd65a", "c": "6ae0f4", "C": "2a7ab8", "s": "f0c8a0",
	"t": "e8d09a", "T": "a8845a", "p": "b070f0", "o": "1c1218",
}

const ICONS := {
	"heart": [".rr....rr.", "rwrr..rrrr", "rwrrrrrrrr", "rrrrrrrrrR", "rrrrrrrrRR", ".rrrrrrRR.", "..rrrrRR..", "...rrRR...", "....RR....", ".........."],
	"utensils": ["....bbbb..", "...bYYbbb.", "..bYbbbbbB", "..bbbbbbbB", "..bbbbbbB.", "...bbbBB..", "..ww.BB...", ".ww.......", "www.......", ".w........"],
	"backpack": ["...BBBB...", "..B....B..", ".bbbbbbbb.", ".bTTTTTTb.", ".bbbbbbbb.", ".bbbyybbb.", ".bbbbbbbb.", ".bbbbbbbB.", ".BbbbbbbB.", "..BBBBBB.."],
	"hammer": [".gggggg...", "gwwwwwgk..", "ggggggkk..", ".kkkkkk...", "....bb....", "....bb....", "....bb....", "....bb....", "....bb....", "....BB...."],
	"pickaxe": ["...gggg...", ".ggwwwwgg.", "gk..bb..kg", "k...bb...k", "....bb....", "....bb....", "....bb....", "....bb....", "....bb....", "....BB...."],
	"sword": ["........ww", ".......wwg", "......wwg.", ".....wwg..", "....wwg...", ".y.wwg....", "..yyg.....", "..by......", ".b..y.....", "b........."],
	"flame": ["....r.....", "....rr....", "...rYr....", "...rYYr...", "..rYYYr.r.", "..rYyYYrr.", ".rYyyyYYr.", ".rYyyyyYr.", ".rYYyyYYr.", "..rrYYrr.."],
	"book-open": [".RRRRRRR..", ".RyyyyyRw.", ".RyRRRyRw.", ".RyyyyyRw.", ".RRRRRRRw.", ".RRRRRRRw.", ".RRRRRRRw.", ".RRRRRRRw.", ".RRRRRRRw.", "..wwwwwww."],
	"map": ["tttttttttt", "tTTttttttt", "tttTtttrtr", "ttttTtttrt", "tttttTtrtr", "ttttttTttt", "tttttttTtt", "ttttttttTt", "tttttttttt", "TTTTTTTTTT"],
	"settings": ["....gg....", ".gg.gg.gg.", ".gggggggg.", "..gg..gg..", "gggg..gggg", "gggg..gggg", "..gg..gg..", ".gggggggg.", ".gg.gg.gg.", "....gg...."],
	"star": ["....yy....", "....yy....", "...yyyy...", "yyyywyyyyy", ".yyyyyyyy.", "..yyyyyy..", "..yyyyyy..", ".yyy..yyy.", ".yy....yy.", ".........."],
	"footprints": ["..bbbb....", "..bbbb....", "..bbbb....", "..bbbb....", "..bbbbb...", "..bbbbbbb.", ".bbbbbbbbb", ".BBBBBBBBB", "..........", ".........."],
	"hand": ["...s.s....", "..ss.ss.s.", "..ss.ss.ss", "s.ss.ss.ss", "ssssssssss", "ssssssssss", ".ssssssss.", "..ssssss..", "..ssssss..", ".........."],
	"skull": ["..wwwwww..", ".wwwwwwww.", "wwwwwwwwww", "woowwwwoow", "woowwwwoow", "wwwwoowwww", ".wwwwwwww.", "..wwwwww..", "..w.ww.w..", ".........."],
	"gem": ["..cccccc..", ".cwwccccc.", "cwccccccCC", "CccccccCCC", ".CcccccCC.", "..CccCCC..", "...CcCC...", "....CC....", "..........", ".........."],
	"compass": ["..yyyyyy..", ".ywwwwwwy.", "ywwwwwrwwy", "ywwwwrrwwy", "ywwwrrwwwy", "ywwwkkwwwy", "ywwkkwwwwy", "ywkkwwwwwy", ".ywwwwwwy.", "..yyyyyy.."],
	"crosshair": ["..rrrrrr..", ".r......r.", "r..rrrr..r", "r.r....r.r", "r.r.ww.r.r", "r.r.ww.r.r", "r.r....r.r", "r..rrrr..r", ".r......r.", "..rrrrrr.."],
	"shield": ["gggggggggg", "gCCCwCCCCg", "gCCwCCCCCg", "gCCCCCCCCg", "gCCCCCCCCg", ".gCCCCCCg.", ".gCCCCCCg.", "..gCCCCg..", "...gCCg...", "....gg...."],
	"sprout": ["......GG..", "..GG.GGGG.", ".GGGGGGGG.", ".GGGGG.G..", "...GGG....", "....G.....", "....G.....", "....G.....", "..bbbbb...", ".bbbbbbb.."],
	"package": ["bbbbbbbbbb", "bTTTyyTTTb", "bbbbyybbbb", "bbbbyybbbb", "bbbbbbbbbb", "bbbbbbbbbB", "bbbbbbbbbB", "bbbbbbbbbB", "BBBBBBBBBB", ".........."],
	"x": ["ww......ww", "www....www", ".www..www.", "..wwwwww..", "...wwww...", "...wwww...", "..wwwwww..", ".www..www.", "www....www", "ww......ww"],
	"lock": ["...gggg...", "..g....g..", "..g....g..", ".yyyyyyyy.", ".yyyyyyyy.", ".yyyooyyy.", ".yyyooyyy.", ".yyyyyyyy.", ".YYYYYYYY.", ".........."],
	"check": [".........G", "........GG", ".......GG.", "G.....GG..", "GG...GG...", ".GG.GG....", "..GGG.....", "...G......", "..........", ".........."],
	"plus": ["....ww....", "....ww....", "....ww....", "wwwwwwwwww", "wwwwwwwwww", "....ww....", "....ww....", "....ww....", "..........", ".........."],
	"house": ["....rr....", "...rrrr...", "..rrrrrr..", ".rrrrrrrr.", "rrrrrrrrrr", ".tttttttt.", ".tbbttwwt.", ".tbbttwwt.", ".tbbtttttt", ".tbbttttt."],
	"bow-arrow": ["...bbb...w", "..b....ww.", ".b....ww..", ".b...ww...", "b...ww....", "b..ww.....", ".bww......", ".gw.......", "g.bb......", "...bbb...."],
	"sparkles": ["....y.....", "....y.....", "..yyyyy...", "....y...y.", "....y..yyy", "........y.", ".y........", "yyy.......", ".y........", ".........."],
	"moon": ["...yyyy...", "..yyy.....", ".yyy......", ".yy.......", ".yy.......", ".yy.......", ".yyy......", "..yyy.....", "...yyyy...", ".........."],
	"trophy": ["yyyyyyyyyy", "y.yyyyyy.y", "y.yyyyyy.y", ".yyyyyyyy.", "..yyyyyy..", "...yyyy...", "....yy....", "....yy....", "..YYYYYY..", "..YYYYYY.."],
	"key": ["..yyy.....", ".y...y....", ".y...y....", "..yyy.....", "...y......", "...y......", "...yyy....", "...y......", "...yy.....", ".........."],
	"door-open": ["bbbbbbbb..", "bBBBBBBb..", "bBbbbbBb..", "bBbbbbBb..", "bBbbbyBb..", "bBbbbbBb..", "bBbbbbBb..", "bBBBBBBb..", "bbbbbbbb..", ".........."],
	"anvil": ["gggggggg..", "gwwwwwwggg", ".gggggggg.", "...gggg...", "...gggg...", "..kkkkkk..", ".kkkkkkkk.", "..........", "..........", ".........."],
	"leaf": [".......GGG", ".....GGGGG", "...GGGGGGG", "..GGGDGGGG", ".GGGDGGGG.", ".GGDGGGG..", ".GDGGGG...", "DDGGG.....", "D.........", ".........."],
	"droplet": ["....c.....", "....c.....", "...ccc....", "...ccc....", "..cwccc...", "..cwcccC..", ".cccccCC..", ".ccccCCC..", "..cCCCC...", ".........."],
	"coins": ["..yyyy....", ".yYYYYy...", ".yyyyyy...", ".yYYYYyyy.", ".yyyyyyYYy", "....yyyyyy", "....yYYYYy", "....yyyyyy", "..........", ".........."],
	"clock": ["..wwwwww..", ".wwwwwwww.", "wwwwkwwwww", "wwwwkwwwww", "wwwwkkkwww", "wwwwwwwwww", "wwwwwwwwww", ".wwwwwwww.", "..wwwwww..", ".........."],
	"eye": ["..........", "..wwwwww..", ".wwwCCwww.", "wwwCooCwww", "wwwCooCwww", ".wwwCCwww.", "..wwwwww..", "..........", "..........", ".........."],
	"zap": ["......yy..", ".....yy...", "....yy....", "...yyyyyy.", "......yy..", ".....yy...", "....yy....", "...yy.....", "..y.......", ".........."],
}

const ALIAS := {"trending-up": "star", "pickaxe": "pickaxe", "swords": "sword", "target": "crosshair", "wand-sparkles": "sparkles",
	"sparkle": "sparkles", "shield-half": "shield", "heart-pulse": "heart", "castle": "house", "gauge": "clock", "timer": "clock",
	"hourglass": "clock", "axe": "hammer", "wheat": "sprout", "fish": "droplet", "scroll": "book-open", "scroll-text": "book-open",
	"layout-grid": "package", "boxes": "package", "flask-conical": "droplet", "bolt": "zap", "close": "x"}


static func has(name: String) -> bool:
	return ICONS.has(name) or ALIAS.has(name)


static func make(name: String) -> Image:
	var key: String = ALIAS.get(name, name)
	var rows: Array = ICONS[key]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var r: String = rows[y]
		for x in r.length():
			var ch := r[x]
			if ch == ".":
				continue
			img.set_pixel(x + 1, y + 1, Color(PAL[ch]))
	# shade lower-right edges, then outline the shape
	var shaded := img.duplicate()
	for y in 12:
		for x in 12:
			var c := img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var rt := img.get_pixel(x + 1, y).a if x < 11 else 0.0
			var dn := img.get_pixel(x, y + 1).a if y < 11 else 0.0
			if rt <= 0.0 or dn <= 0.0:
				shaded.set_pixel(x, y, c.darkened(0.22))
	var out := shaded.duplicate()
	for y in 12:
		for x in 12:
			if shaded.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < 12 and q.y < 12 and shaded.get_pixel(q.x, q.y).a > 0.0:
					out.set_pixel(x, y, Color(PAL["o"]))
					break
	return out
