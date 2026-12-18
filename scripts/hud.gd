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
	var s := 72.0
	var gap := 6.0
	var w := Game.HOT * s + (Game.HOT - 1) * gap
	var x0 := sz.x * 0.5 - w * 0.5 - 40.0
	# keep a clear gap between the bag button and the round use button
	x0 = minf(x0, use_c().x - 52.0 - 30.0 - (s + 14.0) - w)
	return Rect2(Vector2(x0 + i * (s + gap), sz.y - s - 16.0), Vector2(s, s))


func bag_rect() -> Rect2:
	var r := hot_rect(Game.HOT - 1)
	return Rect2(r.position + Vector2(r.size.x + 14, 0), r.size)


func mini_rect() -> Rect2:
	var s := 190.0
	return Rect2(Vector2(sz.x - s - 28 - _safe().y, 28), Vector2(s, s))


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
	_seg_bar(Vector2(hx, 18), 300.0, frac, Color("e9473f") if frac >= 0.3 else Color("ff2a3a"), "heart", "%s / %s" % [U.fmt(play.hp), U.fmt(mhp)])
	var food: float = Game.s.get("food", 100.0)
	var fcol := Color("e8a23a") if food >= 20.0 else (Color("ff6a2a") if fmod(Time.get_ticks_msec() / 400.0, 2.0) < 1.0 else Color("8a3a1a"))
	_seg_bar(Vector2(hx, 60), 220.0, food / 100.0, fcol, "utensils", "")
	_seg_bar(Vector2(hx, 60 + 42), 220.0, play.mana / maxf(1.0, float(st["maxmana"])), Color("4a8aff"), "droplet", "")
	var y := 144.0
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
	if not play.fish.is_empty():
		_draw_fishing()
	# ring name + depth
	var c: Vector2i = play.tile_of(play.pp)
	var ring: int = play.cur_ring if play.cur_ring >= 0 else 0
	var mr := mini_rect()
	# minimap
	g.draw_style_box(U.pixbox(Color(U.PANEL, 0.95), U.LINE, 2, 0, true, 2), mr.grow(12))
	g.draw_texture_rect(mini_tex, mr, false)
	g.draw_rect(Rect2(mr.get_center() - Vector2(3, 3), Vector2(9, 9)), U.OUT)
	g.draw_rect(Rect2(mr.get_center(), Vector2(3, 3)), U.AC)
	U.text_c(g, fb, D.BIOMES[ring]["n"], Vector2(mr.get_center().x, mr.end.y + 36), 18, U.INK, 4)
	U.text_c(g, fb, "%d m from the hearth" % int(Vector2(c).length()), Vector2(mr.get_center().x, mr.end.y + 58), 15, U.MUT, 4)
	# compass to the next altar
	var target := _compass_target(ring)
	if target != Vector2i(999999, 0):
		var to := (Vector2(target) - Vector2(c))
		if to.length() > 6.0:
			var a := to.angle()
			var mc := mr.get_center()
			var tip := mc + Vector2(cos(a), sin(a)) * (mr.size.x * 0.5 - 8)
			var col := Color("ff5a6a")
			var q := (tip / 3.0).round() * 3.0
			for i in 3:
				var w := 9 - i * 3
				g.draw_rect(Rect2(q + Vector2(cos(a), sin(a)) * i * 4.0 - Vector2(w, w) * 0.5, Vector2(w, w)), U.OUT if i == 0 else col)
			g.draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), col)
	# menu button
	var mb := menu_rect()
	g.draw_style_box(U.pixbox(Color(U.PANEL, 0.92), U.LINE, 2, 0), mb)
	U.draw_icon(g, "settings", mb.get_center(), 30, U.INK)
	# hotbar
	for i in Game.HOT:
		var r := hot_rect(i)
		var sel := i == int(Game.s["sel"])
		g.draw_style_box(U.slot_box(sel), r)
		var it = Game.s["inv"][i]
		if it != null:
			_item_icon(it, r.grow(-9))
			if int(it["n"]) > 1:
				U.text_r(g, f, U.fmt(it["n"]), r.end - Vector2(7, 8), 18, U.INK)
		g.draw_string(fb, r.position + Vector2(8, 19), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, U.GOLD if sel else U.DIM)
	var br := bag_rect()
	g.draw_style_box(U.grad_box(Color("8a5a34"), Color("8a5a34")), br)
	U.draw_icon(g, "backpack", br.get_center() + Vector2(0, -2), 36, U.INK)
	if Game.free_slots() == 0:
		g.draw_rect(Rect2(br.position + Vector2(br.size.x - 15, 3), Vector2(12, 12)), U.OUT)
		g.draw_rect(Rect2(br.position + Vector2(br.size.x - 12, 6), Vector2(6, 6)), U.BAD)
	# buttons
	if play.dead_t <= 0.0:
		var near_enemy := false
		for m in play.mobs:
			if (m.p - play.pp).length() < D.TS * 3.0:
				near_enemy = true
				break
		var ws: String = Game.weapon_slot()
		var tool_id = Game.s["eq"].get(ws if near_enemy and ws != "" else "pick")
		_round_btn(act_c(), 86, "sword" if near_enemy else "pickaxe", Color(0.2, 0.14, 0.11, 0.88), press_fx.has("act") or play.action_held, "", tool_id["id"] if tool_id != null else "")
		var sel = Game.selected()
		_round_btn(use_c(), 52, "hand", Color(0.16, 0.11, 0.09, 0.85), press_fx.has("use"), "", sel["id"] if sel != null else "")
		var dc: float = play.dash_cd
		_round_btn(dodge_c(), 46, "footprints", Color(0.16, 0.11, 0.09, 0.85) if dc <= 0.0 else Color(0.1, 0.07, 0.06, 0.6), press_fx.has("dodge"), "")
		if play.interact_kind != "":
			var names := {"station": "Use", "chest": "Open", "cache": "Open", "hearth": "Hearth", "waystone": "Travel", "altar": "Altar", "planter": "Tend", "boat": "Board", "shore": "Shore", "trader": "Trade"}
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
		g.draw_style_box(U.pixbox(Color(0.08, 0.04, 0.04, 0.95), Color("6b3a2a"), 1, 0, true, 1), r.grow(6))
		var bw := floorf(w * clampf(m.hp / m.mhp, 0.0, 1.0) / 3.0) * 3.0
		var bc := Color(m.def["c"]).lerp(U.BAD, 0.55)
		g.draw_rect(Rect2(r.position, Vector2(bw, 22)), bc)
		g.draw_rect(Rect2(r.position, Vector2(bw, 3)), bc.lightened(0.35))
		g.draw_rect(Rect2(r.position + Vector2(0, 19), Vector2(bw, 3)), bc.darkened(0.35))
		U.draw_icon(g, "skull", r.position + Vector2(-26, 11), 30, U.INK)
		var nm: String = m.def["n"] + ("  +%d" % m.kills if m.kills > 0 else "")
		U.text_c(g, f, nm, Vector2(sz.x * 0.5, r.end.y + 22), 20, U.INK, 4)
		U.text_c(g, f, "Weak to %s  ·  resists %s" % [D.STYLE_NAMES[m.def["weak"]], D.STYLE_NAMES[m.def["res"]]], Vector2(sz.x * 0.5, r.end.y + 44), 15, Color("9cff6a"), 4)
	# toasts
	var ty := 128.0 if play.boss else 70.0
	for x in toasts:
		var a := clampf(x["life"] * 2.0, 0.0, 1.0)
		var tw := fb.get_string_size(x["t"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 36
		var r := Rect2(Vector2(sz.x * 0.5 - tw * 0.5, ty), Vector2(tw, 40))
		g.draw_style_box(U.pixbox(Color(U.PANEL, 0.94 * a), Color(U.LINE, a), 2, 0), r)
		U.text_c(g, fb, x["t"], r.get_center() + Vector2(0, -2), 20, Color(x["c"], a))
		ty += 46
	# banner
	if not ban.is_empty():
		var a := clampf(minf(ban["life"], 3.2 - ban["life"]) * 3.0, 0.0, 1.0)
		var df := U.font("display")
		U.text_c(g, df, ban["t"], Vector2(sz.x * 0.5, sz.y * 0.3), 28, Color(U.INK, a), 8, Color(U.OUT, 0.9 * a))
		if ban["s"] != "":
			U.text_c(g, fb, ban["s"], Vector2(sz.x * 0.5, sz.y * 0.3 + 38), 16, Color(U.GOLD, a), 6, Color(U.OUT, 0.9 * a))
	# joystick
	if joy_id != -1:
		var jt := U.disc_tex(Color(0.1, 0.07, 0.06, 0.45), 26)
		g.draw_texture_rect(jt, Rect2(joy_base.round() - Vector2(78, 78), Vector2(156, 156)), false)
		var k := (joy_base + (joy_pos - joy_base).limit_length(70)).round()
		g.draw_texture_rect(U.disc_tex(Color(0.85, 0.7, 0.5, 0.75), 12), Rect2(k - Vector2(36, 36), Vector2(72, 72)), false)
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
			return a["c"] if Game.altar_known(a) else Vector2i(999999, 0)
	if ring == D.BIOMES.size() - 1:
		var best := Vector2i(999999, 0)
		var bd := 1e9
		var me: Vector2i = play.tile_of(play.pp)
		for a in w.arenas:
			if a["idx"] >= 100 and Game.altar_known(a):
				var d := (Vector2(a["c"]) - Vector2(me)).length()
				if d < bd:
					bd = d
					best = a["c"]
		return best
	return Vector2i(999999, 0)


func _item_icon(it: Dictionary, r: Rect2) -> void:
	var t: Texture2D = ART.item(it["id"])
	if t:
		# whole-pixel scale so the sprite stays crisp
		var k := maxf(1.0, floorf(minf(r.size.x, r.size.y) / t.get_width()))
		var s := Vector2(t.get_width(), t.get_height()) * k
		g.draw_texture_rect(t, Rect2((r.get_center() - s * 0.5).round(), s), false)
	else:
		g.draw_circle(r.get_center(), r.size.x * 0.3, Color(Game.item(it["id"])["c"]))
	if int(it.get("lv", 0)) > 0:
		g.draw_string(U.font("bold"), r.position + Vector2(r.size.x - 26, 14), "+%d" % int(it["lv"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, U.GOLD)


func _round_btn(c: Vector2, r: float, ic: String, col: Color, pressed: bool, _label: String, item_id: String = "") -> void:
	var rad := int(r / 3.0)
	var fill := col.lightened(0.15) if pressed else col
	var off := Vector2(0, 3) if pressed else Vector2.ZERO
	g.draw_texture_rect(U.disc_tex(Color(0, 0, 0, 0.35), rad), Rect2((c - Vector2(r, r) + Vector2(0, 6)).round(), Vector2(rad * 6, rad * 6)), false)
	g.draw_texture_rect(U.disc_tex(fill, rad), Rect2((c - Vector2(r, r) + off).round(), Vector2(rad * 6, rad * 6)), false)
	var t: Texture2D = ART.item(item_id) if item_id != "" else null
	if t:
		var k := floorf(r * 1.1 / t.get_width())
		var s := Vector2(t.get_width(), t.get_height()) * maxf(k, 1.0)
		g.draw_texture_rect(t, Rect2((c + off - s * 0.5).round(), s), false)
	else:
		U.draw_icon(g, ic, c + off, r * 0.8, U.INK)


## Segmented pixel bar with an icon badge on the left.
func _seg_bar(at: Vector2, w: float, frac: float, col: Color, ic: String, label: String) -> void:
	var h := 30.0
	var box := Rect2(at + Vector2(24, 3), Vector2(w, h))
	g.draw_style_box(U.pixbox(Color(0.07, 0.04, 0.035, 0.92), Color("5a3e2c"), 1, 0, true, 1), box)
	var inner := Rect2(box.position + Vector2(9, 9), box.size - Vector2(18, 18))
	var fw := floorf(inner.size.x * clampf(frac, 0.0, 1.0) / 3.0) * 3.0
	g.draw_rect(Rect2(inner.position, Vector2(fw, inner.size.y)), col)
	g.draw_rect(Rect2(inner.position, Vector2(fw, 3)), col.lightened(0.4))
	g.draw_rect(Rect2(inner.position + Vector2(0, inner.size.y - 3), Vector2(fw, 3)), col.darkened(0.35))
	var seg := 24.0
	var x := inner.position.x + seg
	while x < inner.end.x - 1.0:
		g.draw_rect(Rect2(Vector2(x - 3, inner.position.y), Vector2(3, inner.size.y)), Color(0, 0, 0, 0.35))
		x += seg
	# badge
	var bd := Rect2(at, Vector2(36, 36))
	g.draw_style_box(U.pixbox(Color("3a2a20"), Color("8a6446"), 1, 0, true, 1), bd)
	U.draw_icon(g, ic, bd.get_center(), 21, col.lightened(0.25))
	if label != "":
		U.text_c(g, U.font("body"), label, box.get_center() + Vector2(6, 0), 14, U.INK, 5, U.OUT)


func _pill(c: Vector2, label: String) -> void:
	var f := U.font("bold")
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 48
	var r := Rect2(c - Vector2(w * 0.5, 30), Vector2(w, 60))
	g.draw_style_box(U.grad_box(U.GOLD, U.GOLD), r)
	U.text_c(g, f, label, c, 22, Color("1a1206"))


func _draw_fishing() -> void:
	var f: Dictionary = play.fish
	var sz := get_viewport().get_visible_rect().size
	var c := Vector2(sz.x * 0.5, sz.y - 230.0)
	var fb := U.font("bold")
	match f["st"]:
		"wait":
			U.text_c(g, fb, "Waiting for a bite...", c, 18, U.MUT, 5, U.OUT)
		"bite":
			var on := fmod(Time.get_ticks_msec() / 150.0, 2.0) < 1.0
			U.text_c(g, fb, "Bite!  Tap USE", c, 28, U.GOLD if on else U.INK, 8, U.OUT)
		"reel":
			var w := 420.0
			var box := Rect2(c - Vector2(w * 0.5, 24), Vector2(w, 48))
			g.draw_style_box(U.pixbox(Color(0.07, 0.04, 0.035, 0.95), Color("8a6446"), 1, 0, true, 1), box)
			var inner := Rect2(box.position + Vector2(9, 9), box.size - Vector2(18, 18))
			g.draw_rect(inner, Color("1a3a5a"))
			var zw := floorf(inner.size.x * float(f["w"]) / 3.0) * 3.0
			var zx := floorf((inner.position.x + inner.size.x * float(f["zone"]) - zw * 0.5) / 3.0) * 3.0
			g.draw_rect(Rect2(zx, inner.position.y, zw, inner.size.y), Color("d9a033"))
			g.draw_rect(Rect2(zx, inner.position.y, zw, 3), U.GOLD)
			var nx := floorf((inner.position.x + inner.size.x * float(f["n"])) / 3.0) * 3.0
			g.draw_rect(Rect2(nx - 6, box.position.y + 3, 12, box.size.y - 6), U.OUT)
			g.draw_rect(Rect2(nx - 3, box.position.y + 6, 6, box.size.y - 12), Color("f6ead6"))
			for i in 3:
				var pr := Rect2(c + Vector2(-48 + i * 36, 36), Vector2(24, 24))
				g.draw_rect(pr, U.OUT)
				g.draw_rect(pr.grow(-3), U.GOOD if i < int(f["hits"]) else Color("3a2a20"))
			for i in int(f["miss"]):
				U.draw_icon(g, "x", c + Vector2(w * 0.5 + 30 + i * 30, 0), 24, U.BAD)
			U.text_c(g, fb, "Tap USE in the gold!", c + Vector2(0, -48), 18, U.INK, 5, U.OUT)
