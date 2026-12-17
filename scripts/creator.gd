extends Control
## Character creation: name, looks and a starting background.

signal done

const U = preload("res://scripts/util.gd")
const ART = preload("res://scripts/art.gd")
const D = preload("res://scripts/data.gd")

var look := {}
var bg := "delver"
var t := 0.0
var preview: Control
var name_edit: LineEdit
var bg_btns := {}
var bg_desc: Label
var style_lbl: Label
var swatches := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	look = ART.LOOK.duplicate()
	look["skin"] = D.SKIN_TONES[randi() % 3 + 1]
	look["hc"] = D.HAIR_COLS[randi() % D.HAIR_COLS.size()]
	look["shirt"] = D.CLOTH_COLS[randi() % D.CLOTH_COLS.size()]
	look["hair"] = randi() % D.HAIR_STYLES.size()
	draw.connect(_bg_draw)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 28
	root.offset_right = -28
	root.offset_top = 70
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	# ---- left: preview + name
	var left := _panel(Vector2(300, 0))
	root.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)
	preview = Control.new()
	preview.custom_minimum_size = Vector2(260, 330)
	preview.draw.connect(_draw_preview)
	lv.add_child(preview)
	lv.add_child(_label("Name", 16, U.MUT))
	name_edit = LineEdit.new()
	name_edit.text = ["Ash", "Wren", "Kestrel", "Ember", "Sable", "Rook", "Tamsin", "Corin"][randi() % 8]
	name_edit.max_length = 14
	name_edit.add_theme_font_override("font", U.font("bold"))
	name_edit.add_theme_font_size_override("font_size", 24)
	name_edit.add_theme_color_override("font_color", U.INK)
	name_edit.add_theme_stylebox_override("normal", U.pixbox(Color("120c0a"), U.LINE, 1, 14))
	name_edit.add_theme_stylebox_override("focus", U.pixbox(Color("120c0a"), U.AC, 1, 14))
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(name_edit)

	# ---- middle: appearance
	var mid := _panel(Vector2(400, 0))
	root.add_child(mid)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	mid.add_child(mv)
	mv.add_child(_label("Appearance", 24, U.INK, "display"))
	var hs := HBoxContainer.new()
	hs.add_theme_constant_override("separation", 8)
	mv.add_child(_label("Hair style", 16, U.MUT))
	mv.add_child(hs)
	hs.add_child(_small_btn("<", func(): _style(-1)))
	style_lbl = _label("", 20, U.INK)
	style_lbl.custom_minimum_size = Vector2(150, 0)
	style_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hs.add_child(style_lbl)
	hs.add_child(_small_btn(">", func(): _style(1)))
	for row in [["Skin", "skin", D.SKIN_TONES], ["Hair colour", "hc", D.HAIR_COLS], ["Shirt", "shirt", D.CLOTH_COLS], ["Trousers", "pants", D.CLOTH_COLS + ["4a4038"]]]:
		mv.add_child(_label(row[0], 16, U.MUT))
		var g := GridContainer.new()
		g.columns = 9
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 6)
		mv.add_child(g)
		swatches[row[1]] = []
		for c: String in row[2]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(36, 36)
			b.focus_mode = Control.FOCUS_NONE
			var key: String = row[1]
			b.pressed.connect(func(): _pick(key, c))
			g.add_child(b)
			swatches[key].append([b, c])

	# ---- right: background
	var right := _panel(Vector2(0, 0))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	rv.add_child(_label("Background", 24, U.INK, "display"))
	var bgrid := GridContainer.new()
	bgrid.columns = 2
	bgrid.add_theme_constant_override("h_separation", 8)
	bgrid.add_theme_constant_override("v_separation", 8)
	rv.add_child(bgrid)
	for b in D.BACKGROUNDS:
		var btn := Button.new()
		btn.text = b["n"]
		btn.icon = U.icon(b["i"])
		btn.expand_icon = false
		btn.add_theme_constant_override("icon_max_width", 27)
		btn.custom_minimum_size = Vector2(0, 54)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_override("font", U.font("bold"))
		btn.add_theme_font_size_override("font_size", 20)
		var id: String = b["id"]
		btn.pressed.connect(func(): _pick_bg(id))
		bgrid.add_child(btn)
		bg_btns[id] = btn
	bg_desc = _label("", 18, U.INK)
	bg_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bg_desc.custom_minimum_size = Vector2(0, 80)
	rv.add_child(bg_desc)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(sp)
	var go := Button.new()
	go.text = "Begin"
	go.custom_minimum_size = Vector2(0, 70)
	go.add_theme_font_override("font", U.font("display"))
	go.add_theme_font_size_override("font_size", 34)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		go.add_theme_color_override(k, Color("1a0f06"))
	go.add_theme_stylebox_override("normal", U.grad_box(U.AC, U.AC))
	go.add_theme_stylebox_override("hover", U.grad_box(U.AC.lightened(0.1), U.AC.lightened(0.1)))
	go.add_theme_stylebox_override("pressed", U.grad_box(U.AC.darkened(0.1), U.AC.darkened(0.1)))
	go.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	go.pressed.connect(_finish)
	rv.add_child(go)
	_refresh()


func _panel(min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	p.add_theme_stylebox_override("panel", U.glass(28, 18))
	return p


func _label(text: String, size: int, col: Color, kind: String = "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", U.font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _small_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(48, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", U.font("bold"))
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", U.INK)
	b.add_theme_stylebox_override("normal", U.grad_box(Color("5a3e2c"), Color("5a3e2c")))
	b.add_theme_stylebox_override("hover", U.grad_box(Color("6b4a34"), Color("6b4a34")))
	b.add_theme_stylebox_override("pressed", U.grad_box(Color("4a3224"), Color("4a3224")))
	b.pressed.connect(cb)
	return b


func _style(d: int) -> void:
	look["hair"] = posmod(int(look["hair"]) + d, D.HAIR_STYLES.size())
	Sfx.play("click")
	_refresh()


func _pick(key: String, c: String) -> void:
	look[key] = c
	Sfx.play("click")
	_refresh()


func _pick_bg(id: String) -> void:
	bg = id
	Sfx.play("click")
	_refresh()


func _refresh() -> void:
	style_lbl.text = D.HAIR_STYLES[int(look["hair"])]
	for key in swatches:
		for e in swatches[key]:
			var b: Button = e[0]
			var c := Color(str(e[1]))
			var on: bool = str(look.get(key, "")) == str(e[1])
			for st in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, U.pixbox(c, U.GOLD if on else Color(0, 0, 0, 0), 1, 0, not on, 2 if on else 1))
	for id in bg_btns:
		var b: Button = bg_btns[id]
		var on: bool = id == bg
		var fill := Color("5a3e2c") if on else Color("2c201a")
		b.add_theme_stylebox_override("normal", U.pixbox(fill, U.GOLD if on else U.LINE, 1, 12, not on, 2 if on else 1))
		b.add_theme_stylebox_override("hover", U.pixbox(fill.lightened(0.08), U.GOLD if on else U.LINE, 1, 12, not on, 2 if on else 1))
		b.add_theme_stylebox_override("pressed", U.pixbox(fill.darkened(0.1), U.GOLD, 1, 12))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, U.GOLD if on else U.INK)
		b.add_theme_color_override("icon_normal_color", U.GOLD if on else U.MUT)
	for b in D.BACKGROUNDS:
		if b["id"] == bg:
			bg_desc.text = b["d"]


func _finish() -> void:
	Game.s["look"] = look.duplicate()
	Game.s["bg"] = bg
	Game.s["name"] = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Wanderer"
	for b in D.BACKGROUNDS:
		if b["id"] == bg:
			for k in b["kit"]:
				Game.add_item(k, int(b["kit"][k]))
	Game._dirty = true
	Game.save_game()
	done.emit()


func _process(dt: float) -> void:
	t += dt
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	preview.queue_redraw()
	queue_redraw()


func _bg_draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d0908"))
	U.text_c(self, U.font("display"), "Create your character", Vector2(size.x * 0.5, 38), 44, Color("ffe2c0"), 8, U.OUT)


func _draw_preview() -> void:
	var s := preview.size
	var floor_y := s.y - 30.0
	preview.draw_rect(Rect2(Vector2(0, 0), s), Color("120c0a"))
	# tiled floor so the character has ground to stand on
	var gt: Texture2D = ART.tex("res://art/tiles/g_hearthstone_0.png")
	if gt:
		var x := 0.0
		while x < s.x:
			preview.draw_texture_rect(gt, Rect2(Vector2(x, floor_y - 48), Vector2(48, 48)), false, Color(0.75, 0.7, 0.68))
			preview.draw_texture_rect(gt, Rect2(Vector2(x, floor_y), Vector2(48, 30)), false, Color(0.5, 0.45, 0.45))
			x += 48.0
	var dirs := ["down", "side", "up", "side"]
	var di := int(t / 1.6) % 4
	var dir: String = dirs[di]
	var tex := ART.player(look, dir, int(t * 7.0) % 4)
	var k := 8.0
	var w := tex.get_width() * k
	var h := tex.get_height() * k
	var pos := Vector2(roundf(s.x * 0.5 - w * 0.5), floor_y - h + 6)
	preview.draw_rect(Rect2(Vector2(s.x * 0.5 - 56, floor_y - 6), Vector2(112, 16)), Color(0, 0, 0, 0.35))
	if di == 3:
		preview.draw_set_transform(Vector2(pos.x * 2.0 + w, 0), 0.0, Vector2(-1, 1))
	preview.draw_texture_rect(tex, Rect2(pos, Vector2(w, h)), false)
	preview.draw_set_transform(Vector2.ZERO)
