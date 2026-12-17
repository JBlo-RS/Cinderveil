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
				if h < 0.18 and bs[j * CH + i] == 0:
					var dt: Texture2D = ART.decal(g, int(h * 1000.0))
					if dt:
						var off := Vector2(world.h01(x, y, 78), world.h01(x, y, 79)) * ts * 0.4
						draw_texture_rect(dt, Rect2(r.position + off + Vector2(ts, ts) * 0.05, Vector2(ts, ts) * 0.55), false, Color(1, 1, 1, 0.85))
		# soft shadows on ground next to walls
		var sh: Texture2D = ART.edge_shadow()
		for j in CH:
			for i in CH:
				if D.BLOCKS[bs[j * CH + i]]["solid"] and D.BLOCKS[bs[j * CH + i]]["kind"] in ["wall", "ore", "veil", "built"]:
					continue
				var x := ox + i
				var y := oy + j
				var p := Vector2(i, j) * ts
				if _wall(x, y - 1):
					draw_texture_rect(sh, Rect2(p + Vector2(0, ts * 0.32), Vector2(ts, ts * 0.5)), false, Color(0, 0, 0, 0.55))
				if _wall(x - 1, y):
					draw_set_transform(p + Vector2(0, ts), -PI / 2.0)
					draw_texture_rect(sh, Rect2(Vector2.ZERO, Vector2(ts, ts * 0.42)), false, Color(0, 0, 0, 0.45))
					draw_set_transform(Vector2.ZERO)
				if _wall(x + 1, y):
					draw_set_transform(p + Vector2(ts, 0), PI / 2.0)
					draw_texture_rect(sh, Rect2(Vector2.ZERO, Vector2(ts, ts * 0.42)), false, Color(0, 0, 0, 0.45))
					draw_set_transform(Vector2.ZERO)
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
			draw_texture_rect(ot, r.grow(-ts * 0.04), false)
		else:
			draw_circle(r.get_center(), ts * 0.22, Color(B["map"]))
	# rims where the wall meets open ground
	var rim := Color(1, 1, 1, 0.3)
	var dark := Color(0, 0, 0, 0.35)
	if not _wall(x, y - 1):
		draw_rect(Rect2(p, Vector2(ts, 4)), rim)
	if not _wall(x - 1, y):
		draw_rect(Rect2(p, Vector2(3, ts)), Color(1, 1, 1, 0.14))
	if not _wall(x + 1, y):
		draw_rect(Rect2(p + Vector2(ts - 3, 0), Vector2(3, ts)), dark)
	# front face hanging over the ground below
	if not _wall(x, y + 1):
		var fh := ts * 0.42
		var face: Texture2D = ART.wall_face(B)
		var fr := Rect2(p + Vector2(0, ts), Vector2(ts, fh))
		if face:
			draw_texture_rect(face, fr, false, Color(0.82, 0.8, 0.8))
		else:
			draw_rect(fr, Color(B["map"]))
		draw_rect(Rect2(fr.position, Vector2(ts, 2)), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(fr.position + Vector2(0, fh - 3), Vector2(ts, 3)), Color(0, 0, 0, 0.55))
		if B["kind"] == "ore":
			draw_rect(Rect2(fr.position + Vector2(ts * 0.3, fh * 0.3), Vector2(ts * 0.4, fh * 0.35)), Color(Color(B["map"]), 0.6))


func _draw_object(B: Dictionary, x: int, y: int, p: Vector2, ts: float) -> void:
	var k: String = B["kind"]
	var tex: Texture2D = ART.obj(B["id"], x, y)
	var size := 1.15
	var lift := 0.1
	match k:
		"hearth":
			size = 2.6
			lift = 0.55
		"altar":
			size = 2.2
			lift = 0.45
		"plant":
			size = 0.95
			lift = 0.04
		"deco":
			size = 1.0
			lift = 0.05
		"torch":
			size = 1.05 if B["id"] == "torch" else 1.5
			lift = 0.2
		"station", "chest", "waystone":
			size = 1.3
			lift = 0.18
		"door":
			size = 1.1
			lift = 0.1
	var w := ts * size
	var c := p + Vector2(ts * 0.5, ts * 0.5)
	var rect := Rect2(c - Vector2(w * 0.5, w * 0.5 + ts * lift), Vector2(w, w))
	if k != "plant" and k != "torch":
		draw_set_transform(c + Vector2(0, ts * 0.32), 0.0, Vector2(1.0, 0.42))
		draw_circle(Vector2.ZERO, w * 0.36, Color(0, 0, 0, 0.32))
		draw_set_transform(Vector2.ZERO)
	if k == "planter":
		var m: Dictionary = world.meta.get(Vector2i(x, y), {})
		if tex:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(Rect2(p + Vector2(4, 4), Vector2(ts - 8, ts - 8)), Color("5a3a22"))
		if m.has("crop"):
			var grow := clampf((Game.s["time"] - float(m.get("t0", 0.0))) / 240.0, 0.15, 1.0)
			var ct: Texture2D = ART.item(m["crop"])
			var cw := ts * 0.8 * grow
			if ct:
				draw_texture_rect(ct, Rect2(c - Vector2(cw * 0.5, cw * 0.62), Vector2(cw, cw)), false, Color(1, 1, 1, 0.6 + 0.4 * grow))
			if grow >= 1.0:
				draw_circle(c + Vector2(ts * 0.32, -ts * 0.36), 5.0, Color("4cf0a0"))
		return
	if tex:
		draw_texture_rect(tex, rect, false)
	else:
		draw_circle(c, ts * 0.3 * size, Color(B["map"]))
