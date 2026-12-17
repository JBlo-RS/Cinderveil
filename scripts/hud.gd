extends CanvasLayer
## On-screen controls and status: joystick, action/use/dodge buttons, hotbar,
## health, minimap, compass, boss bar, toasts and banners. Keyboard works too.

const D = preload("res://scripts/data.gd")
const U = preload("res://scripts/util.gd")
const ART = preload("res://scripts/art.gd")

var play
var g: Control
var sz := Vector2(1280, 720)

var joy_id := -1
var joy_base := Vector2.ZERO
var joy_pos := Vector2.ZERO
var act_id := -1
var keys_move := Vector2.ZERO
var key_act := false
var toasts: Array = []
var ban := {}
var mini_img: Image
var mini_tex: ImageTexture
var mini_t := 0.0
var press_fx := {}
const MINI := 64


func _ready() -> void:
	layer = 5
	g = Control.new()
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(_draw_hud)
	add_child(g)
	mini_img = Image.create(MINI, MINI, false, Image.FORMAT_RGBA8)
	mini_tex = ImageTexture.create_from_image(mini_img)


func _blocked() -> bool:
	return play.menu.is_open()


# ---------------- layout ----------------

func _safe() -> Vector2:
	return U.safe_lr(g)


func act_c() -> Vector2:
	return Vector2(sz.x - 150 - _safe().y, sz.y - 150)


func use_c() -> Vector2:
	return Vector2(sz.x - 318 - _safe().y, sz.y - 92)


func dodge_c() -> Vector2:
	return Vector2(sz.x - 300 - _safe().y, sz.y - 238)


func talk_c() -> Vector2:
	return Vector2(sz.x - 150 - _safe().y, sz.y - 318)


func hot_rect(i: int) -> Rect2:
	var s := 76.0
	var gap := 8.0
	var w := Game.HOT * s + (Game.HOT - 1) * gap
	var x0 := sz.x * 0.5 - w * 0.5 - 40.0
	return Rect2(Vector2(x0 + i * (s + gap), sz.y - s - 16.0), Vector2(s, s))


func bag_rect() -> Rect2:
	var r := hot_rect(Game.HOT - 1)
	return Rect2(r.position + Vector2(r.size.x + 14, 0), r.size)


func mini_rect() -> Rect2:
	var s := 190.0
	return Rect2(Vector2(sz.x - s - 20 - _safe().y, 20), Vector2(s, s))


func menu_rect() -> Rect2:
	var m := mini_rect()
	return Rect2(m.position + Vector2(-80, 0), Vector2(66, 66))


# ---------------- input ----------------

func _input(e: InputEvent) -> void:
	if _blocked():
		_release_all()
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			_press(e.index, p)
		else:
			if e.index == joy_id:
				joy_id = -1
				play.move = keys_move
			if e.index == act_id:
				act_id = -1
				play.action_held = key_act
	elif e is InputEventScreenDrag:
		if e.index == joy_id:
			joy_pos = e.position
			var d := joy_pos - joy_base
			var mx := 70.0
			if d.length() > mx:
				joy_base += d.normalized() * (d.length() - mx)
				d = joy_pos - joy_base
			play.move = d / mx
	elif e is InputEventKey:
		_key(e)


func _release_all() -> void:
	joy_id = -1
	act_id = -1
	if play:
		play.move = Vector2.ZERO
		play.action_held = false


func _press(idx: int, p: Vector2) -> void:
	if p.distance_to(act_c()) < 92:
		act_id = idx
		play.action_held = true
		press_fx["act"] = 0.15
		return
	if p.distance_to(use_c()) < 56:
		play.use_item()
		press_fx["use"] = 0.15
		return
	if p.distance_to(dodge_c()) < 52:
		play.dodge()
		press_fx["dodge"] = 0.15
		return
	if play.interact_kind != "" and p.distance_to(talk_c()) < 58:
		play.interact()
		return
	for i in Game.HOT:
		if hot_rect(i).grow(4).has_point(p):
			if int(Game.s["sel"]) == i and Game.s["inv"][i] != null:
				play.use_item()
			Game.s["sel"] = i
			Sfx.play("ui")
			return
	if bag_rect().grow(4).has_point(p):
		play.menu.open_tab("bag")
		return
	if mini_rect().has_point(p):
		play.menu.open_tab("map")
		return
	if menu_rect().grow(6).has_point(p):
		play.menu.open_tab("settings")
		return
	if p.x < sz.x * 0.5 and joy_id == -1:
		joy_id = idx
		joy_base = p
		joy_pos = p
		play.move = Vector2.ZERO


func _key(e: InputEventKey) -> void:
	if e.echo:
		return
	var on: bool = e.pressed
	match e.keycode:
		KEY_W, KEY_UP:
			keys_move.y = -1.0 if on else (0.0 if keys_move.y < 0 else keys_move.y)
		KEY_S, KEY_DOWN:
			keys_move.y = 1.0 if on else (0.0 if keys_move.y > 0 else keys_move.y)
		KEY_A, KEY_LEFT:
			keys_move.x = -1.0 if on else (0.0 if keys_move.x < 0 else keys_move.x)
		KEY_D, KEY_RIGHT:
			keys_move.x = 1.0 if on else (0.0 if keys_move.x > 0 else keys_move.x)
		KEY_J, KEY_ENTER:
			key_act = on
			play.action_held = on or act_id != -1
		KEY_K:
			if on:
				play.use_item()
		KEY_SPACE:
			if on:
				play.dodge()
		KEY_E:
			if on:
				play.interact()
		KEY_I, KEY_TAB:
			if on:
				play.menu.open_tab("bag")
		KEY_M:
			if on:
				play.menu.open_tab("map")
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if on:
				Game.s["sel"] = e.keycode - KEY_1
	if joy_id == -1:
		play.move = keys_move


# ---------------- messages ----------------

func toast(t: String, col: Color = U.INK) -> void:
	for x in toasts:
		if x["t"] == t:
			x["life"] = 3.0
			return
	toasts.append({"t": t, "c": col, "life": 3.0})
	if toasts.size() > 4:
		toasts.pop_front()


func banner(title: String, sub: String = "") -> void:
	ban = {"t": title, "s": sub, "life": 3.2}


# ---------------- update & draw ----------------

func _process(dt: float) -> void:
	sz = g.size
	for x in toasts:
		x["life"] -= dt
	toasts = toasts.filter(func(x): return x["life"] > 0.0)
	if not ban.is_empty():
		ban["life"] -= dt
		if ban["life"] <= 0.0:
			ban = {}
	for k in press_fx.keys():
		press_fx[k] -= dt
		if press_fx[k] <= 0.0:
			press_fx.erase(k)
	mini_t -= dt
	if mini_t <= 0.0:
		mini_t = 0.4
		_build_mini()
	g.queue_redraw()


func _build_mini() -> void:
	var c: Vector2i = play.tile_of(play.pp)
	var w = play.world
	var data := PackedByteArray()
	data.resize(MINI * MINI * 4)
	var h := MINI / 2
	for y in MINI:
		for x in MINI:
			var tx := c.x - h + x
			var ty := c.y - h + y
			var i := (y * MINI + x) * 4
			if not w.was_seen(tx, ty):
				data[i + 3] = 0
				continue
			var col := map_color(w, tx, ty)
			data[i] = int(col.r * 255.0)
			data[i + 1] = int(col.g * 255.0)
			data[i + 2] = int(col.b * 255.0)
			data[i + 3] = 255
	mini_img.set_data(MINI, MINI, false, Image.FORMAT_RGBA8, data)
	mini_tex.update(mini_img)


static func map_color(w, x: int, y: int) -> Color:
	var b: int = w.block(x, y)
	if b != 0:
		var B: Dictionary = D.BLOCKS[b]
		var col := Color(B["map"])
		if B["kind"] == "wall":
			return col.darkened(0.45)
		return col
	return Color(D.GROUNDS[w.ground(x, y)]["map"]).lightened(0.18)


func _draw_hud() -> void:
	var f := U.font("bold")
	var fb := U.font("body")
	var st := Game.stats()
	var sf := _safe()
	# health
	var hx := 24.0 + sf.x
	var mhp: float = st["maxhp"]
	var frac := clampf(play.hp / mhp, 0.0, 1.0)
	g.draw_style_box(U.box(Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.08), 14, 2), Rect2(hx, 20, 330, 34))
	g.draw_style_box(U.box(Color("ff4d6d") if frac < 0.3 else Color("ff6b5a"), Color(0, 0, 0, 0), 12, 0), Rect2(hx + 3, 23, 324 * frac, 28))
	U.draw_icon(g, "heart", Vector2(hx + 20, 37), 20, U.INK)
	g.draw_string(f, Vector2(hx + 38, 45), "%s / %s" % [U.fmt(play.hp), U.fmt(mhp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, U.INK)
	var y := 66.0
	var b: Dictionary = Game.s.get("buff", {})
	if not b.is_empty():
		var it: Dictionary = Game.item(b["id"])
		var t: Texture2D = ART.item(b["id"])
		if t:
			g.draw_texture_rect(t, Rect2(hx, y, 34, 34), false)
		g.draw_string(fb, Vector2(hx + 40, y + 24), "%s  %s" % [it["n"], U.fmt_time(float(b["t"]))], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, U.MUT)
		y += 40
	if play.potion_cd > 0.0:
		g.draw_string(fb, Vector2(hx, y + 20), "Tonic ready in %ds" % ceili(play.potion_cd), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, U.MUT)
	# ring name + depth
	var c: Vector2i = play.tile_of(play.pp)
	var ring: int = play.cur_ring if play.cur_ring >= 0 else 0
	var mr := mini_rect()
	# minimap
	g.draw_style_box(U.box(Color(0, 0, 0, 0.6), Color(1, 1, 1, 0.1), 18, 2), mr.grow(4))
	g.draw_texture_rect(mini_tex, mr, false)
	g.draw_circle(mr.get_center() + Vector2(1.5, 1.5), 5.0, U.AC)
	U.text_c(g, fb, D.BIOMES[ring]["n"], Vector2(mr.get_center().x, mr.end.y + 22), 18, U.INK, 4)
	U.text_c(g, fb, "%d m from the hearth" % int(Vector2(c).length()), Vector2(mr.get_center().x, mr.end.y + 44), 15, U.MUT, 4)
	# compass to the next altar
	var target := _compass_target(ring)
	if target != Vector2i(999999, 0):
		var to := (Vector2(target) - Vector2(c))
		if to.length() > 6.0:
			var a := to.angle()
			var mc := mr.get_center()
			var tip := mc + Vector2(cos(a), sin(a)) * (mr.size.x * 0.5 - 8)
			var col := Color("ff5a6a")
			g.draw_colored_polygon(PackedVector2Array([tip + Vector2(cos(a), sin(a)) * 12, tip + Vector2(cos(a + 2.5), sin(a + 2.5)) * 9, tip + Vector2(cos(a - 2.5), sin(a - 2.5)) * 9]), col)
	# menu button
	var mb := menu_rect()
	g.draw_style_box(U.box(Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.1), 18, 2), mb)
	U.draw_icon(g, "settings", mb.get_center(), 30, U.INK)
	# hotbar
	for i in Game.HOT:
		var r := hot_rect(i)
		var sel := i == int(Game.s["sel"])
		g.draw_style_box(U.box(Color(0, 0, 0, 0.6) if not sel else Color(U.AC, 0.22), U.AC if sel else Color(1, 1, 1, 0.1), 16, 3 if sel else 2), r)
		var it = Game.s["inv"][i]
		if it != null:
			_item_icon(it, r.grow(-8))
			if int(it["n"]) > 1:
				g.draw_string(f, r.position + Vector2(8, r.size.y - 8), U.fmt(it["n"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, U.INK)
		g.draw_string(fb, r.position + Vector2(r.size.x - 16, 20), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, U.DIM)
	var br := bag_rect()
	g.draw_style_box(U.box(Color(U.AC2, 0.35), Color(1, 1, 1, 0.15), 16, 2), br)
	U.draw_icon(g, "backpack", br.get_center(), 36, U.INK)
	if Game.free_slots() == 0:
		g.draw_circle(br.position + Vector2(br.size.x - 8, 8), 8, U.BAD)
	# buttons
	if play.dead_t <= 0.0:
		var near_enemy := false
		for m in play.mobs:
			if (m.p - play.pp).length() < D.TS * 3.0:
				near_enemy = true
				break
		_round_btn(act_c(), 86, "sword" if near_enemy else "pickaxe", Color(U.AC, 0.9), press_fx.has("act") or play.action_held, "")
		var sel = Game.selected()
		_round_btn(use_c(), 52, "hand", Color(1, 1, 1, 0.16), press_fx.has("use"), "")
		if sel != null:
			_item_icon(sel, Rect2(use_c() - Vector2(32, 32), Vector2(64, 64)))
		var dc: float = play.dash_cd
		_round_btn(dodge_c(), 46, "footprints", Color(1, 1, 1, 0.16) if dc <= 0.0 else Color(1, 1, 1, 0.06), press_fx.has("dodge"), "")
		if play.interact_kind != "":
			var names := {"station": "Use", "chest": "Open", "hearth": "Hearth", "waystone": "Travel", "altar": "Altar", "planter": "Tend"}
			var k: String = play.interact_kind
			var label: String = names.get(k, "Use")
			if k == "station":
				var B: Dictionary = D.BLOCKS[play.world.block(play.interact_cell.x, play.interact_cell.y)]
				label = D.STATION_NAMES.get(B["id"], "Use")
			_pill(talk_c(), label)
	# boss bar
	if play.boss:
		var m = play.boss
		var w := clampf(sz.x - 820.0, 220.0, 460.0)
		var r := Rect2(Vector2(sz.x * 0.5 - w * 0.5, 22), Vector2(w, 22))
		g.draw_style_box(U.box(Color(0, 0, 0, 0.65), Color(1, 1, 1, 0.12), 11, 2), r.grow(3))
		g.draw_style_box(U.box(Color(m.def["c"]).lerp(U.BAD, 0.4), Color(0, 0, 0, 0), 10, 0), Rect2(r.position, Vector2(w * clampf(m.hp / m.mhp, 0.0, 1.0), 22)))
		var nm: String = m.def["n"] + ("  +%d" % m.kills if m.kills > 0 else "")
		U.text_c(g, f, nm, Vector2(sz.x * 0.5, r.end.y + 22), 20, U.INK, 4)
	# toasts
	var ty := 106.0 if play.boss else 70.0
	for x in toasts:
		var a := clampf(x["life"] * 2.0, 0.0, 1.0)
		var tw := fb.get_string_size(x["t"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 36
		var r := Rect2(Vector2(sz.x * 0.5 - tw * 0.5, ty), Vector2(tw, 40))
		g.draw_style_box(U.box(Color(0.04, 0.05, 0.08, 0.82 * a), Color(x["c"], 0.4 * a), 20, 2), r)
		U.text_c(g, fb, x["t"], r.get_center() + Vector2(0, -2), 20, Color(x["c"], a))
		ty += 46
	# banner
	if not ban.is_empty():
		var a := clampf(minf(ban["life"], 3.2 - ban["life"]) * 3.0, 0.0, 1.0)
		var df := U.font("display")
		U.text_c(g, df, ban["t"], Vector2(sz.x * 0.5, sz.y * 0.32), 44, Color(U.INK, a), 8, Color(0, 0, 0, 0.6 * a))
		if ban["s"] != "":
			U.text_c(g, fb, ban["s"], Vector2(sz.x * 0.5, sz.y * 0.32 + 48), 22, Color(U.GOLD, a), 6, Color(0, 0, 0, 0.6 * a))
	# joystick
	if joy_id != -1:
		g.draw_circle(joy_base, 76, Color(1, 1, 1, 0.08))
		g.draw_arc(joy_base, 76, 0, TAU, 48, Color(1, 1, 1, 0.22), 3, true)
		var k := joy_base + (joy_pos - joy_base).limit_length(70)
		g.draw_circle(k, 34, Color(1, 1, 1, 0.35))
	elif OS.has_feature("mobile") and Game.st("moved") < 1.0:
		U.text_c(g, fb, "Touch and drag here to move", Vector2(sz.x * 0.22, sz.y * 0.6), 22, Color(U.INK, 0.6), 4)
	if play.dead_t > 0.0:
		g.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.45))


func _compass_target(ring: int) -> Vector2i:
	var w = play.world
	var r := mini(ring, D.BIOMES.size() - 2)
	# point at the first unbeaten altar at or below the current ring
	for a in w.arenas:
		if a["idx"] <= r and Game.boss_kills(a["idx"]) == 0:
			return a["c"]
	if ring == D.BIOMES.size() - 1:
		var best := Vector2i(999999, 0)
		var bd := 1e9
		var me: Vector2i = play.tile_of(play.pp)
		for a in w.arenas:
			if a["idx"] >= 100:
				var d := (Vector2(a["c"]) - Vector2(me)).length()
				if d < bd:
					bd = d
					best = a["c"]
		return best
	return Vector2i(999999, 0)


func _item_icon(it: Dictionary, r: Rect2) -> void:
	var t: Texture2D = ART.item(it["id"])
	if t:
		g.draw_texture_rect(t, r, false)
	else:
		g.draw_circle(r.get_center(), r.size.x * 0.3, Color(Game.item(it["id"])["c"]))
	if int(it.get("lv", 0)) > 0:
		g.draw_string(U.font("bold"), r.position + Vector2(r.size.x - 26, 14), "+%d" % int(it["lv"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, U.GOLD)


func _round_btn(c: Vector2, r: float, ic: String, col: Color, pressed: bool, _label: String) -> void:
	var rr := r * (0.94 if pressed else 1.0)
	g.draw_circle(c, rr, Color(0, 0, 0, 0.35))
	g.draw_circle(c, rr - 3, Color(col, col.a * (1.3 if pressed else 1.0)))
	g.draw_arc(c, rr - 2, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.5, true)
	U.draw_icon(g, ic, c, rr * 0.8, U.INK if col.a < 0.5 else Color("05070d"))


func _pill(c: Vector2, label: String) -> void:
	var f := U.font("bold")
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 48
	var r := Rect2(c - Vector2(w * 0.5, 30), Vector2(w, 60))
	g.draw_style_box(U.box(U.GOLD, Color(1, 1, 1, 0.3), 30, 2), r)
	U.text_c(g, f, label, c, 22, Color("1a1206"))
