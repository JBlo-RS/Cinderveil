extends Node2D
## Draws one 16x16 chunk. mode 0 = ground layer, mode 1 = walls and objects.

const D = preload("res://scripts/data.gd")
const ART = preload("res://scripts/art.gd")
const CH := 16

var world
var cc := Vector2i.ZERO
var mode := 0
var t_anim := 0.0


func _draw() -> void:
	var c: Dictionary = world.chunk(cc)
	var gs: PackedInt32Array = c["g"]
	var bs: PackedInt32Array = c["b"]
	var ts := D.TS
	var ox := cc.x * CH
	var oy := cc.y * CH
	if mode == 0:
		for j in CH:
			for i in CH:
				var g := gs[j * CH + i]
				var x := ox + i
				var y := oy + j
				var r := Rect2(Vector2(i, j) * ts, Vector2(ts, ts))
				var tex: Texture2D = ART.ground(g, x, y)
				if tex:
					draw_texture_rect(tex, r, false)
				else:
					draw_rect(r, Color(D.GROUNDS[g]["map"]))
				# decals
				var h: float = world.h01(x, y, 77)
				if h < 0.2 and bs[j * CH + i] == 0:
					var dt: Texture2D = ART.decal(g, int(h * 1000.0))
					if dt:
						var off := Vector2(floorf(world.h01(x, y, 78) * 5.0 - 2.0), floorf(world.h01(x, y, 79) * 5.0 - 2.0)) * D.PIX
						draw_texture_rect(dt, Rect2(r.position + off, Vector2(ts, ts)), false)
		# stepped pixel shadows on the ground next to walls
		var P := D.PIX
		for j in CH:
			for i in CH:
				if D.BLOCKS[bs[j * CH + i]]["solid"] and D.BLOCKS[bs[j * CH + i]]["kind"] in ["wall", "ore", "veil", "built"]:
					continue
				var x := ox + i
				var y := oy + j
				var p := Vector2(i, j) * ts
				if _wall(x, y - 1):
					draw_rect(Rect2(p + Vector2(0, ts * 0.5), Vector2(ts, P * 2)), Color(0, 0, 0, 0.42))
					draw_rect(Rect2(p + Vector2(0, ts * 0.5 + P * 2), Vector2(ts, P * 2)), Color(0, 0, 0, 0.2))
				if _wall(x - 1, y):
					draw_rect(Rect2(p, Vector2(P * 2, ts)), Color(0, 0, 0, 0.32))
					draw_rect(Rect2(p + Vector2(P * 2, 0), Vector2(P, ts)), Color(0, 0, 0, 0.15))
				if _wall(x + 1, y):
					draw_rect(Rect2(p + Vector2(ts - P * 2, 0), Vector2(P * 2, ts)), Color(0, 0, 0, 0.32))
					draw_rect(Rect2(p + Vector2(ts - P * 3, 0), Vector2(P, ts)), Color(0, 0, 0, 0.15))
		return
	# mode 1: walls, then objects
	for j in CH:
		for i in CH:
			var b := bs[j * CH + i]
			if b == 0:
				continue
			var B: Dictionary = D.BLOCKS[b]
			var k: String = B["kind"]
			var x := ox + i
			var y := oy + j
			var p := Vector2(i, j) * ts
			if k in ["wall", "ore", "veil", "built"]:
				_draw_wall(B, x, y, p, ts)
	for j in CH:
		for i in CH:
			var b := bs[j * CH + i]
			if b == 0:
				continue
			var B: Dictionary = D.BLOCKS[b]
			var k: String = B["kind"]
			if k in ["wall", "ore", "veil", "built"]:
				continue
			var x := ox + i
			var y := oy + j
			var p := Vector2(i, j) * ts
			_draw_object(B, x, y, p, ts)


func _wall(x: int, y: int) -> bool:
	var B: Dictionary = D.BLOCKS[world.block(x, y)]
	return B["kind"] in ["wall", "ore", "veil", "built"]


func _draw_wall(B: Dictionary, x: int, y: int, p: Vector2, ts: float) -> void:
	var r := Rect2(p, Vector2(ts, ts))
	var top: Texture2D = ART.wall_top(B, x, y)
	if top:
		draw_texture_rect(top, r, false)
	else:
		draw_rect(r, Color(B["map"]).darkened(0.35))
	if B["kind"] == "ore":
		var ot: Texture2D = ART.ore_overlay(B)
		if ot:
			draw_texture_rect(ot, r, false)
		else:
			draw_circle(r.get_center(), ts * 0.22, Color(B["map"]))
	# pixel rims where the wall meets open ground: lit top edge, dark outline round the block
	var P := D.PIX
	var out := Color(0.05, 0.03, 0.04, 0.85)
	var open_n := not _wall(x, y - 1)
	var open_w := not _wall(x - 1, y)
	var open_e := not _wall(x + 1, y)
	if open_n:
		draw_rect(Rect2(p, Vector2(ts, P)), out)
		draw_rect(Rect2(p + Vector2(0, P), Vector2(ts, P)), Color(1, 1, 1, 0.22))
	if open_w:
		draw_rect(Rect2(p, Vector2(P, ts)), out)
		draw_rect(Rect2(p + Vector2(P, 0), Vector2(P, ts)), Color(1, 1, 1, 0.1))
	if open_e:
		draw_rect(Rect2(p + Vector2(ts - P, 0), Vector2(P, ts)), out)
		draw_rect(Rect2(p + Vector2(ts - P * 2, 0), Vector2(P, ts)), Color(0, 0, 0, 0.25))
	# front face hanging over the ground below
	if not _wall(x, y + 1):
		var face: Texture2D = ART.wall_face(B)
		var fh := ts * 0.5
		var fr := Rect2(p + Vector2(0, ts), Vector2(ts, fh))
		if face:
			draw_texture_rect(face, fr, false)
		else:
			draw_rect(fr, Color(B["map"]).darkened(0.3))
		if open_w:
			draw_rect(Rect2(fr.position, Vector2(P, fh)), out)
		if open_e:
			draw_rect(Rect2(fr.position + Vector2(ts - P, 0), Vector2(P, fh)), out)
		draw_rect(Rect2(fr.position + Vector2(0, fh - P), Vector2(ts, P)), out)
		if B["kind"] == "ore":
			var c := Color(B["map"])
			draw_rect(Rect2(fr.position + Vector2(P * 4, P * 2), Vector2(P * 2, P * 2)), c)
			draw_rect(Rect2(fr.position + Vector2(P * 10, P * 4), Vector2(P * 2, P)), c.darkened(0.2))
			draw_rect(Rect2(fr.position + Vector2(P * 4, P * 2), Vector2(P, P)), c.lightened(0.4))


func _draw_object(B: Dictionary, x: int, y: int, p: Vector2, ts: float) -> void:
	var k: String = B["kind"]
	if k == "hearth":
		return # the great hearth is drawn with the creatures, so you can walk behind it
	var tex: Texture2D = ART.obj(B["id"], x, y)
	var P := D.PIX
	var c := p + Vector2(ts * 0.5, ts * 0.5)
	# sprites stand on the bottom of their cell; big ones (hearth, altars) sit on its centre
	var foot := p.y + ts - P * 2.0
	if k in ["hearth", "altar"]:
		foot = c.y + ts * 0.55
	if tex == null:
		draw_circle(c, ts * 0.3, Color(B["map"]))
		return
	var w := tex.get_width() * P
	var h := tex.get_height() * P
	var flip: bool = k in ["plant", "deco"] and world.h01(x, y, 5) < 0.5
	if k != "plant" and k != "torch":
		var sw := floorf(w * 0.34 / P) * P
		draw_rect(Rect2(Vector2(c.x - sw, foot - P * 2), Vector2(sw * 2, P * 2)), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(Vector2(c.x - sw + P, foot - P * 3), Vector2(sw * 2 - P * 2, P)), Color(0, 0, 0, 0.18))
	var rect := Rect2(Vector2(roundf(c.x - w * 0.5), foot - h), Vector2(w, h))
	if k == "planter":
		var m: Dictionary = world.meta.get(Vector2i(x, y), {})
		draw_texture_rect(tex, rect, false)
		if m.has("crop"):
			var grow := clampf((Game.s["time"] - float(m.get("t0", 0.0))) / 240.0, 0.15, 1.0)
			var ct: Texture2D = ART.item(m["crop"])
			if grow < 0.5 or ct == null:
				var g := Color("6ac04a")
				draw_rect(Rect2(c + Vector2(-P, -P * 4), Vector2(P, P * 3)), g)
				draw_rect(Rect2(c + Vector2(0, -P * 5), Vector2(P * 2, P)), g.lightened(0.2))
				if grow >= 0.3:
					draw_rect(Rect2(c + Vector2(-P * 3, -P * 5), Vector2(P * 2, P)), g)
			else:
				var cw := ct.get_width() * P
				draw_texture_rect(ct, Rect2(c - Vector2(cw * 0.5, cw * 0.75), Vector2(cw, cw)), false, Color(1, 1, 1, 0.55 + 0.45 * grow))
			if grow >= 1.0:
				draw_rect(Rect2(c + Vector2(ts * 0.3, -ts * 0.42), Vector2(P * 2, P * 2)), Color("4cf0a0"))
		return
	if flip:
		draw_set_transform(Vector2(rect.position.x * 2.0 + w, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect(tex, rect, false)
	if flip:
		draw_set_transform(Vector2.ZERO)
