extends CanvasLayer
## Full-screen menus (pauses the game): bag, crafting, hearth & requests, skills,
## journal, map, settings. Also dialogue, chests, waystones and boss altars.

const D = preload("res://scripts/data.gd")
const U = preload("res://scripts/util.gd")
const ART = preload("res://scripts/art.gd")
const HUD = preload("res://scripts/hud.gd")

const TABS := [["bag", "Bag", "backpack"], ["craft", "Craft", "hammer"], ["hearth", "Hearth", "flame"], ["skills", "Skills", "trending-up"],
	["journal", "Journal", "book-open"], ["map", "Map", "map"], ["settings", "Settings", "settings"]]

var play
var root: Control
var rail: HBoxContainer
var body: Control
var dlg: Control
var tab := "bag"
var upd_lbl: Label
var upd_btn: Button
var ctx := {}
var sel := -1 # selected bag slot, or -100-i for equipment
var sk_sel := "mining" # skill shown in the talent tree
var tal_sel := 0 # talent selected in that tree
var queued := false
var press_scroll := {}
var map_tex := {}
var map_dirty := {}
var map_off := Vector2.ZERO
var map_zoom := 4.0
var map_drag := -1
var map_last := Vector2.ZERO
var map_view: Control
var drag_sc: ScrollContainer # scroll list under the finger
var drag_from := Vector2.ZERO
var drag_on := false
var drag_vel := 0.0
var fling_sc: ScrollContainer
var dragged := false # the last touch scrolled a list, so it is not a tap
# dragging items between slots
const SLOT := 60.0
var move_amt := "all" # how much a tap or drag moves: all, half or one
var dnd_btn: Button # slot the finger went down on
var dnd_on := false
var dnd_from := Vector2.ZERO
var dnd_ghost: Control
var dnd_hover: Control


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	# keep the Updates section live while it's on screen
	Updater.changed.connect(func():
		if root.visible and tab == "settings":
			_build())
	Updater.progress.connect(func(_f: float):
		if is_instance_valid(upd_lbl):
			upd_lbl.text = "Version %s.  %s" % [Updater.version(), Updater.status_text()]
		if is_instance_valid(upd_btn):
			upd_btn.text = Updater.button_text())
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.02, 0.93)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 18)
	root.add_child(m)
	var hb := VBoxContainer.new()
	hb.add_theme_constant_override("separation", -3)
	m.add_child(hb)
	rail = HBoxContainer.new()
	rail.add_theme_constant_override("separation", 4)
	rail.custom_minimum_size = Vector2(0, 66)
	hb.add_child(rail)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", U.glass(26, 16))
	pan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_child(pan)
	body = MarginContainer.new()
	pan.add_child(body)
	dlg = Control.new()
	dlg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dlg.visible = false
	add_child(dlg)
	Game.changed.connect(_on_changed)


func is_open() -> bool:
	return root.visible or dlg.visible


func _on_changed() -> void:
	if not root.visible or queued:
		return
	queued = true
	call_deferred("_refresh")


func _refresh() -> void:
	queued = false
	if not root.visible:
		return
	var keep := []
	for s in body.find_children("*", "ScrollContainer", true, false):
		keep.append([s.scroll_vertical, s.scroll_horizontal])
	_build()
	if keep.is_empty():
		return
	# the new lists need a layout pass before they can scroll back
	await get_tree().process_frame
	await get_tree().process_frame
	var now := body.find_children("*", "ScrollContainer", true, false)
	if now.size() == keep.size():
		for i in now.size():
			now[i].scroll_vertical = keep[i][0]
			now[i].scroll_horizontal = keep[i][1]


## Touch scrolling that works even when the finger starts on a button: Godot's own
## drag scrolling is turned off (see _scroll) and done here instead.
func _input(e: InputEvent) -> void:
	if not is_open():
		return
	if _dnd_input(e):
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			fling_sc = null
			drag_sc = _scroll_at(e.position)
			drag_from = e.position
			drag_on = false
			dragged = false
			drag_vel = 0.0
			if drag_sc != null:
				drag_sc.scroll_deadzone = 100000
		elif drag_sc != null:
			if drag_on:
				fling_sc = drag_sc
			drag_sc = null
	elif e is InputEventScreenDrag and drag_sc != null and is_instance_valid(drag_sc):
		if not drag_on and (e.position - drag_from).length() > 14.0:
			drag_on = true
			dragged = true
		if drag_on:
			if drag_sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				drag_sc.scroll_vertical -= int(e.relative.y)
				drag_vel = lerpf(drag_vel, e.relative.y, 0.5)
			if drag_sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				drag_sc.scroll_horizontal -= int(e.relative.x)


func _process(_dt: float) -> void:
	# a little glide after letting go
	if fling_sc == null:
		return
	if not is_instance_valid(fling_sc) or absf(drag_vel) < 0.6:
		fling_sc = null
		return
	fling_sc.scroll_vertical -= int(drag_vel)
	drag_vel *= 0.9


func _scroll_at(p: Vector2) -> ScrollContainer:
	var holder: Control = dlg if dlg.visible else root
	var best: ScrollContainer = null
	for s: ScrollContainer in holder.find_children("*", "ScrollContainer", true, false):
		if s.is_visible_in_tree() and s.get_global_rect().has_point(p):
			best = s # later ones are nested deeper
	return best


func _pause(on: bool) -> void:
	get_tree().paused = on
	if play and play.hud:
		play.hud.visible = not (on and root.visible)
	if not on:
		Game.save_game()


func open_tab(t: String, c: Dictionary = {}) -> void:
	tab = t
	ctx = c
	sel = -1
	root.visible = true
	_pause(true)
	Sfx.play("ui")
	_build()


func open_for(kind: String, cell: Vector2i) -> void:
	match kind:
		"station":
			open_tab("craft", {"station": D.BLOCKS[Game.world.block(cell.x, cell.y)]["id"]})
		"chest":
			open_tab("bag", {"chest": cell})
		"cache":
			play.open_cache(cell)
			open_tab("bag", {"chest": cell, "cache": true})
		"hearth":
			open_tab("hearth", {"at_hearth": true})
		"waystone":
			open_tab("travel", {"from": cell})


func close() -> void:
	root.visible = false
	ctx = {}
	if not dlg.visible:
		_pause(false)
	Sfx.play("ui")


# ---------------- helpers ----------------

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _lbl(t: String, size: int = 20, col: Color = U.INK, kind: String = "body", wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", U.font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size.x = 80
	return l


func _btn(t: String, cb: Callable, col: Color = U.AC, enabled: bool = true, minw: float = 0.0) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", U.font("bold"))
	b.add_theme_font_size_override("font_size", 20)
	var dark := col.get_luminance() > 0.5 and col.a > 0.5
	b.add_theme_color_override("font_color", Color("05070d") if dark else U.INK)
	b.add_theme_color_override("font_hover_color", Color("05070d") if dark else U.INK)
	b.add_theme_color_override("font_pressed_color", Color("05070d") if dark else U.INK)
	b.add_theme_color_override("font_disabled_color", U.DIM)
	b.add_theme_stylebox_override("normal", U.box(col, Color(1, 1, 1, 0.12), 16, 2, 14))
	b.add_theme_stylebox_override("hover", U.box(col.lightened(0.08), Color(1, 1, 1, 0.2), 16, 2, 14))
	b.add_theme_stylebox_override("pressed", U.box(col.darkened(0.15), Color(1, 1, 1, 0.2), 16, 2, 14))
	b.add_theme_stylebox_override("disabled", U.box(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.06), 16, 2, 14))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(minw, 56)
	b.disabled = not enabled
	b.button_down.connect(func(): press_scroll[b] = _scroll_pos())
	b.pressed.connect(func():
		if dragged or absf(_scroll_pos() - float(press_scroll.get(b, 0.0))) > 12.0:
			return
		Sfx.play("ui")
		cb.call())
	return b


## Tab: pixel frame open at the bottom so the active one joins the panel below.
func _tab_box(fill: Color, edge: Color) -> StyleBoxTexture:
	var sb := U.pixbox(fill, edge, 2, 0, true, 2)
	sb.texture_margin_bottom = 3
	sb.region_rect = Rect2(0, 0, 36, 33)
	return sb


func _scroll_pos() -> float:
	var s := body.find_children("*", "ScrollContainer", true, false)
	var t := 0.0
	for x in s:
		t += x.scroll_vertical + x.scroll_horizontal
	return t


func _card(col: Color = Color(1, 1, 1, 0.04)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", U.box(col, Color(1, 1, 1, 0.07), 18, 2, 14))
	return p


func _icon(id: String, s: float = 56.0) -> Control:
	var t: Texture2D = ART.item(id)
	if t:
		var tr := TextureRect.new()
		tr.texture = t
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(s, s)
		return tr
	var c := ColorRect.new()
	c.color = Color(Game.item(id)["c"])
	c.custom_minimum_size = Vector2(s * 0.6, s * 0.6)
	var cc := CenterContainer.new()
	cc.custom_minimum_size = Vector2(s, s)
	cc.add_child(c)
	return cc


func _glyph(name: String, s: float = 26.0, col: Color = U.INK) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = U.icon(name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if U.is_pixel_icon(name):
		s = maxf(12.0, roundf(s / 12.0) * 12.0)
		col = U.icon_mod(col)
	tr.custom_minimum_size = Vector2(s, s)
	tr.size = Vector2(s, s)
	tr.modulate = col
	return tr


func _scroll(content: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.scroll_deadzone = 100000 # touch dragging is handled in _input
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	return sc


func _let_scroll(n: Node) -> void:
	for c in n.get_children():
		if c is Control and not c is ScrollContainer and c.mouse_filter == Control.MOUSE_FILTER_STOP:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
		_let_scroll(c)


func _cost_row(cost: Dictionary, have_check: bool = true, isz: float = 30.0) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 10 if isz < 30.0 else 12)
	for k in cost:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		h.add_child(_icon(k, isz))
		var have := Game.count(k)
		var ok := have >= int(cost[k])
		h.add_child(_lbl("%s/%s" % [U.fmt(have), U.fmt(cost[k])] if have_check else U.fmt(cost[k]), 17 if isz < 30.0 else 18, U.GOOD if ok or not have_check else U.BAD, "semi"))
		r.add_child(h)
	return r


# ---------------- building ----------------

func _build() -> void:
	_clear(rail)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(14, 0)
	rail.add_child(pad)
	for t in TABS:
		var on: bool = t[0] == tab or (tab == "travel" and t[0] == "map")
		var b := Button.new()
		b.custom_minimum_size = Vector2(72, 66 if on else 60)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.tooltip_text = t[1]
		var fill := U.PANEL if on else Color("17100d")
		var edge := U.GOLD.darkened(0.25) if on else U.LINE.darkened(0.2)
		b.add_theme_stylebox_override("normal", _tab_box(fill, edge))
		b.add_theme_stylebox_override("hover", _tab_box(fill.lightened(0.06), edge.lightened(0.15)))
		b.add_theme_stylebox_override("pressed", _tab_box(fill.lightened(0.08), U.GOLD))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var gl := _glyph(t[2], 36, U.INK if on else U.DIM)
		gl.position = Vector2(18, 15 if on else 12)
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(gl)
		var tid: String = t[0]
		b.pressed.connect(func():
			Sfx.play("ui")
			tab = tid
			if tid != "bag" and tid != "craft":
				ctx = {}
			sel = -1
			_build())
		rail.add_child(b)
	var title := ""
	for t in TABS:
		if t[0] == tab:
			title = t[1]
	if tab == "travel":
		title = "Waystones"
	if tab == "trade":
		title = "Wandering Trader"
	if tab == "bag" and ctx.get("chest") != null:
		title = "Treasure" if ctx.get("cache", false) else "Chest"
	var tl := _lbl(title, 28, U.GOLD, "bold")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rail.add_child(tl)
	var x := Button.new()
	x.custom_minimum_size = Vector2(60, 60)
	x.size_flags_vertical = Control.SIZE_SHRINK_END
	x.add_theme_stylebox_override("normal", U.pixbox(Color("6a2a22"), Color("a04a3a"), 1, 0))
	x.add_theme_stylebox_override("hover", U.pixbox(Color("7a3228"), Color("c05a44"), 1, 0))
	x.add_theme_stylebox_override("pressed", U.pixbox(Color("5a2018"), Color("a04a3a"), 1, 0))
	x.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var xg := _glyph("x", 24, U.INK)
	xg.position = Vector2(18, 18)
	xg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x.add_child(xg)
	x.pressed.connect(close)
	rail.add_child(x)
	var pad2 := Control.new()
	pad2.custom_minimum_size = Vector2(10, 0)
	rail.add_child(pad2)
	_clear(body)
	var c: Control
	match tab:
		"bag":
			c = _bag()
		"craft":
			c = _craft()
		"hearth":
			c = _hearth()
		"skills":
			c = _skills()
		"journal":
			c = _journal()
		"map":
			c = _map()
		"settings":
			c = _settings()
		"travel":
			c = _travel()
		"trade":
			c = _trade()
		_:
			c = _lbl("?")
	body.add_child(c)
	for s in c.find_children("*", "ScrollContainer", true, false):
		_let_scroll(s)


func _title(t: String, sub: String = "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_child(_lbl(t, 26, U.INK, "display"))
	if sub != "":
		v.add_child(_lbl(sub, 18, U.MUT, "body", true))
	return v


# ---------------- dragging items ----------------

## Picks up a stack when the finger goes down on a filled slot and moves far enough.
## Returns true while a drag is in charge of the finger.
func _dnd_input(e: InputEvent) -> bool:
	if e is InputEventScreenTouch and e.pressed:
		_dnd_end()
		dnd_btn = _slot_at(e.position)
		if dnd_btn != null and _slot_item(dnd_btn) == null:
			dnd_btn = null
		dnd_from = e.position
		return false
	if e is InputEventScreenDrag and dnd_btn != null and is_instance_valid(dnd_btn):
		if not dnd_on and (e.position - dnd_from).length() > 12.0:
			dnd_on = true
			dragged = true
			drag_sc = null
			_dnd_make_ghost()
		if dnd_on:
			dnd_ghost.position = (e.position - dnd_ghost.size * 0.5 - Vector2(0, 34)).round()
			var over := _slot_at(e.position)
			if over != dnd_hover:
				if is_instance_valid(dnd_hover):
					dnd_hover.modulate = Color.WHITE
				dnd_hover = over
				if over != null and over != dnd_btn:
					over.modulate = Color(1.35, 1.25, 0.9)
			return true
		return false
	if e is InputEventScreenTouch and not e.pressed:
		if dnd_on and is_instance_valid(dnd_btn):
			_dnd_drop(e.position)
			_dnd_end()
			get_viewport().set_input_as_handled()
			return true
		_dnd_end()
	return false


func _dnd_make_ghost() -> void:
	var it: Dictionary = _slot_item(dnd_btn)
	dnd_ghost = Control.new()
	dnd_ghost.size = Vector2(SLOT, SLOT) * 1.15
	dnd_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := _amount(int(it["n"]))
	var ic := _icon(it["id"], 64)
	ic.position = (dnd_ghost.size - Vector2(64, 64)) * 0.5
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dnd_ghost.add_child(ic)
	if n > 1:
		var l := _lbl(U.fmt(n), 16, U.INK, "bold")
		l.position = Vector2(4, dnd_ghost.size.y - 24)
		dnd_ghost.add_child(l)
	dnd_ghost.position = dnd_from - dnd_ghost.size * 0.5 - Vector2(0, 34)
	add_child(dnd_ghost)
	dnd_btn.modulate = Color(1, 1, 1, 0.35)
	Sfx.play("ui")


func _dnd_drop(p: Vector2) -> void:
	var src: Array = dnd_btn.get_meta("arr")
	var si: int = dnd_btn.get_meta("i")
	var it = src[si]
	if it == null:
		return
	var n := _amount(int(it["n"]))
	var to := _slot_at(p)
	if to != null:
		Game.transfer(src, si, to.get_meta("arr"), to.get_meta("i"), n)
		Sfx.play("pickup")
		return
	# dropped on a panel but not on a slot: put it anywhere in there
	for pn: Control in root.find_children("*", "PanelContainer", true, false):
		if pn.has_meta("arr") and pn.is_visible_in_tree() and pn.get_global_rect().has_point(p):
			var dst: Array = pn.get_meta("arr")
			if not is_same(dst, src):
				Game.move_some(src, si, dst, n)
				Sfx.play("pickup")
			return


func _dnd_end() -> void:
	if is_instance_valid(dnd_ghost):
		dnd_ghost.queue_free()
	if is_instance_valid(dnd_btn):
		dnd_btn.modulate = Color.WHITE
	if is_instance_valid(dnd_hover):
		dnd_hover.modulate = Color.WHITE
	dnd_ghost = null
	dnd_hover = null
	dnd_btn = null
	dnd_on = false


func _slot_at(p: Vector2) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.has_meta("arr") and b.is_visible_in_tree() and b.get_global_rect().has_point(p):
			return b
	return null


func _slot_item(b: Button):
	var a: Array = b.get_meta("arr")
	return a[int(b.get_meta("i"))]


func _amount(n: int) -> int:
	match move_amt:
		"half":
			return maxi(1, ceili(n / 2.0))
		"one":
			return 1
	return n


## A slot that can be dragged from and dropped on.
func _islot(arr: Array, i: int, selected: bool, cb: Callable, hot: bool = false) -> Button:
	var b := _slot(arr[i], selected, cb, SLOT, hot)
	b.set_meta("arr", arr)
	b.set_meta("i", i)
	return b


func _grid(arr: Array, from: int, to: int, sel_i: int, tap: Callable, hot: bool) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	for i in range(from, to):
		var idx := i
		g.add_child(_islot(arr, i, sel_i == i, func(): tap.call(idx), hot))
	return g


## A framed panel of slots with a header (icon, title, how full) and a footer row.
func _inv_pane(arr: Array, title: String, glyph: String, hot: int, sel_i: int, tap: Callable, footer: Array) -> PanelContainer:
	var pn := PanelContainer.new()
	pn.add_theme_stylebox_override("panel", U.pixbox(Color("1c1411"), U.LINE.darkened(0.15), 2, 14))
	pn.set_meta("arr", arr)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pn.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_glyph(glyph, 28, U.GOLD))
	var tl := _lbl(title, 22, U.INK, "bold")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var used := 0
	for it in arr:
		if it != null:
			used += 1
	head.add_child(_lbl("%d / %d" % [used, arr.size()], 16, U.MUT, "semi"))
	v.add_child(head)
	var rule := ColorRect.new()
	rule.color = Color(U.LINE, 0.6)
	rule.custom_minimum_size = Vector2(0, 2)
	v.add_child(rule)
	if hot > 0:
		v.add_child(_grid(arr, 0, hot, sel_i, tap, true))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 2)
		v.add_child(gap)
	v.add_child(_grid(arr, hot, arr.size(), sel_i, tap, false))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 6)
	for f in footer:
		fr.add_child(f)
	v.add_child(fr)
	return pn


func _small_btn(t: String, cb: Callable, on: bool = false, w: float = 0.0) -> Button:
	var b := _btn(t, cb, U.GOLD if on else Color(1, 1, 1, 0.1), true, w)
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 18)
	return b


## All / Half / 1: how much a tap or a drag moves.
func _amount_picker() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var l := _lbl("Move", 16, U.MUT, "semi")
	l.custom_minimum_size.x = 46
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	for o in [["all", "All"], ["half", "Half"], ["one", "1"]]:
		var k: String = o[0]
		h.add_child(_small_btn(o[1], func():
			move_amt = k
			_build(), move_amt == k, 64))
	return h


# ---------------- bag ----------------

func _slot(it, selected: bool, cb: Callable, size: float = 80.0, hot: bool = false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	var tint := Color(U.AC, 0.12) if hot else Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", U.slot_box(selected, false, tint))
	b.add_theme_stylebox_override("hover", U.slot_box(selected, true, tint))
	b.add_theme_stylebox_override("pressed", U.slot_box(true, true, tint))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if it != null:
		var is_ := floorf((size - 12.0) / 16.0) * 16.0
		var ic := _icon(it["id"], is_)
		ic.position = Vector2((size - is_) * 0.5, (size - is_) * 0.5 - 2.0).round()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		if int(it["n"]) > 1:
			var l := _lbl(U.fmt(it["n"]), 14, U.INK, "bold")
			l.position = Vector2(8, size - 28)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(l)
		if int(it.get("lv", 0)) > 0:
			var l2 := _lbl("+%d" % int(it["lv"]), 14, U.GOLD, "bold")
			l2.position = Vector2(size - 34, 4)
			l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(l2)
	b.button_down.connect(func(): press_scroll[b] = _scroll_pos())
	b.pressed.connect(func():
		if dragged or absf(_scroll_pos() - float(press_scroll.get(b, 0.0))) > 12.0:
			return
		Sfx.play("ui")
		cb.call())
	return b


func _bag() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	var inv: Array = Game.s["inv"]
	var chest_cell = ctx.get("chest")
	if chest_cell != null:
		return _chest_view(chest_cell)
	var foot := [_amount_picker(), _spacer(), _small_btn("Sort", func(): Game.sort_items(inv, Game.HOT))]
	hb.add_child(_inv_pane(inv, "Bag", "backpack", Game.HOT, sel, func(i: int): _bag_tap(i), foot))
	# equipment column
	var eqv := VBoxContainer.new()
	eqv.add_theme_constant_override("separation", 6)
	eqv.add_child(_lbl("Gear", 18, U.MUT, "semi"))
	# armour on the left, tools on the right, the character in the middle
	var names := {"pick": "Pick", "sword": "Weapon", "ranged": "Weapon", "helm": "Head", "chest": "Body", "legs": "Legs", "boots": "Feet", "shield": "Shield", "lantern": "Lantern", "charm1": "Charm", "charm2": "Charm", "hands": "Hands"}
	var eq_slot := func(slot: String) -> Control:
		# swords, bows and staffs share one weapon slot
		if slot == "weapon":
			slot = Game.weapon_slot() if Game.weapon_slot() != "" else "sword"
		var k := Game.EQ_SLOTS.find(slot)
		var s := _slot(Game.s["eq"].get(slot), sel == -100 - k, func(): _eq_tap(k), 66.0)
		s.tooltip_text = names[slot]
		if Game.s["eq"].get(slot) == null:
			# a faded outline of what goes here
			var hi := {"helm": "helm_1", "chest": "chest_1", "legs": "legs_1", "boots": "boots_1", "shield": "shield_1", "pick": "pick_1",
				"sword": "sword_1", "ranged": "ranged_2", "lantern": "lantern_1", "charm1": "amber_charm", "charm2": "amber_charm", "hands": "hands_1"}
			var hint := _icon(hi[slot], 48)
			hint.modulate = Color(0.0, 0.0, 0.0, 0.45)
			hint.position = Vector2(9, 9)
			hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			s.add_child(hint)
		return s
	var fig := HBoxContainer.new()
	fig.add_theme_constant_override("separation", 6)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 6)
	for sl in ["helm", "chest", "legs", "boots"]:
		lc.add_child(eq_slot.call(sl))
	fig.add_child(lc)
	var pv := Control.new()
	pv.custom_minimum_size = Vector2(120, 282)
	pv.draw.connect(func():
		pv.draw_style_box(U.pixbox(Color("120c0a"), U.LINE.darkened(0.3), 1, 0), Rect2(Vector2.ZERO, pv.size))
		var tx := ART.player(Game.s.get("look", ART.LOOK), "down", 0)
		var k := 5.0
		var sz := Vector2(tx.get_width(), tx.get_height()) * k
		var at := (pv.size * 0.5 - sz * 0.5 + Vector2(0, 10)).round()
		pv.draw_rect(Rect2(Vector2(at.x + 15, at.y + sz.y - 14), Vector2(sz.x - 30, 10)), Color(0, 0, 0, 0.4))
		pv.draw_texture_rect(tx, Rect2(at, sz), false))
	fig.add_child(pv)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 6)
	for sl in ["pick", "weapon", "shield", "hands"]:
		rc.add_child(eq_slot.call(sl))
	fig.add_child(rc)
	eqv.add_child(fig)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 6)
	low.alignment = BoxContainer.ALIGNMENT_CENTER
	for sl in ["lantern", "charm1", "charm2"]:
		low.add_child(eq_slot.call(sl))
	eqv.add_child(low)
	var nm := _lbl(str(Game.s.get("name", "")), 18, U.GOLD, "bold")
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eqv.add_child(nm)
	hb.add_child(eqv)
	# detail
	var det := VBoxContainer.new()
	det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det.add_theme_constant_override("separation", 10)
	var it = null
	if sel >= 0:
		it = inv[sel]
	elif sel <= -100:
		it = Game.s["eq"].get(Game.EQ_SLOTS[-100 - sel])
	if it == null:
		det.add_child(_title("Your gear", "Tap an item to see it. Tap a hotbar item twice in the game to use it."))
		det.add_child(_stat_block())
	else:
		det.add_child(_item_detail(it))
	hb.add_child(_scroll(det))
	return hb


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## The chest screen: your bag and the chest as matching panels, with the ways to
## move things between them down the middle.
func _chest_view(cell: Vector2i) -> Control:
	var inv: Array = Game.s["inv"]
	var m: Dictionary = Game.world.meta.get(cell, {})
	if not m.has("inv"):
		var a := []
		a.resize(Game.CHEST)
		m["inv"] = a
		Game.world.meta[cell] = m
	var cinv: Array = m["inv"]
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 20)
	var bag := _inv_pane(inv, "Bag", "backpack", Game.HOT, -1, func(i: int):
		Game.move_some(inv, i, cinv, _amount(int(inv[i]["n"])) if inv[i] != null else 1),
		[_small_btn("Sort", func(): Game.sort_items(inv, Game.HOT), false, 120)])
	hb.add_child(bag)
	# the middle: how much to move, and moving lots at once
	var mid := VBoxContainer.new()
	mid.custom_minimum_size.x = 230
	mid.add_theme_constant_override("separation", 10)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	var tip := _lbl("Tap a stack to send it across.\nDrag it to put it exactly where you want.", 16, U.MUT, "body", true)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(tip)
	var amt := _amount_picker()
	amt.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(amt)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	mid.add_child(gap)
	var arrow_btn := func(t: String, glyph: String, right: bool, cb: Callable, col: Color) -> Button:
		var b := _btn(t, cb, col, true, 230)
		b.custom_minimum_size.y = 56
		b.add_theme_font_size_override("font_size", 19)
		var g := _glyph(glyph, 22, U.INK)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(g)
		g.anchor_top = 0.5
		g.anchor_bottom = 0.5
		g.offset_top = -11
		g.offset_bottom = 11
		if right:
			g.anchor_left = 1.0
			g.anchor_right = 1.0
			g.offset_left = -36
			g.offset_right = -14
		else:
			g.offset_left = 14
			g.offset_right = 36
		return b
	mid.add_child(arrow_btn.call("Store all", "chevron-right", true, func():
		for i in range(Game.HOT, Game.INV):
			if inv[i] != null:
				Game.move_stack(inv, i, cinv), U.GOLD))
	mid.add_child(arrow_btn.call("Store same", "chevron-right", true, func():
		var have := {}
		for it in cinv:
			if it != null:
				have[it["id"]] = true
		for i in range(Game.HOT, Game.INV):
			if inv[i] != null and have.has(inv[i]["id"]):
				Game.move_stack(inv, i, cinv), Color(1, 1, 1, 0.12)))
	mid.add_child(arrow_btn.call("Take all", "chevron-left", false, func():
		for i in cinv.size():
			if cinv[i] != null:
				Game.move_stack(cinv, i, inv), Color(1, 1, 1, 0.12)))
	var note := _lbl("Store skips your hotbar.", 14, U.DIM, "body", true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(note)
	hb.add_child(mid)
	var chest := _inv_pane(cinv, "Treasure" if ctx.get("cache", false) else "Chest", "package", 0, -1, func(i: int):
		Game.move_some(cinv, i, inv, _amount(int(cinv[i]["n"])) if cinv[i] != null else 1),
		[_small_btn("Sort", func(): Game.sort_items(cinv), false, 120)])
	hb.add_child(chest)
	return hb


func _stat_block() -> Control:
	var st := Game.stats()
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	var rows := [["Health", U.fmt(st["maxhp"])], ["Armour", U.fmt(st["armor"])], ["Melee", U.fmt(st["melee"])],
		["Ranged", U.fmt(st["ranged"]) if float(st["ranged"]) > 0.0 else "-"], ["Magic", U.fmt(st["magic"]) if float(st["magic"]) > 0.0 else "-"], ["Mining power", U.fmt(st["mine"])],
		["Pickaxe tier", str(st["pick"])], ["Crit", "%d%%" % int(st["crit"])], ["Move speed", "%.1f" % float(st["speed"])],
		["Light", "%.1f" % float(st["light"])], ["Loot bonus", "%d%%" % int(st["luck"])]]
	# how often each style lands on creatures here, from your gear's accuracy
	var ring: int = Game.world.ring_at(play.tile_of(play.pp).x, play.tile_of(play.pp).y) if play != null else 0
	var n := 0
	for sty in [["melee", "Melee hits"], ["ranged", "Ranged hits"], ["magic", "Magic hits"]]:
		var ch := Game.hit_chance(sty[0], ring)
		rows.insert(2 + n, [sty[1], "%d%%" % roundi(ch * 100.0), U.GOOD if ch >= 0.8 else (U.INK if ch >= 0.55 else U.BAD)])
		n += 1
	for r in rows:
		g.add_child(_lbl(r[0], 18, U.MUT))
		g.add_child(_lbl(r[1], 18, r[2] if r.size() > 2 else U.INK, "semi"))
	return g


func _item_detail(it: Dictionary) -> Control:
	var I: Dictionary = Game.item(it["id"])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.add_child(_icon(it["id"], 72))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm: String = I["n"] + ("  +%d" % int(it["lv"]) if int(it.get("lv", 0)) > 0 else "")
	tv.add_child(_lbl(nm, 24, Color(I["c"]).lightened(0.35), "bold", true))
	var kinds := {"mat": "Material", "food": "Food", "potion": "Tonic", "place": "Buildable", "pick": "Pickaxe", "sword": "Melee weapon",
		"ranged": "Ranged weapon", "helm": "Head armour", "chest": "Body armour", "legs": "Leg armour", "boots": "Foot armour", "shield": "Shield", "lantern": "Lantern", "charm": "Charm",
		"rune": "Rune", "bomb": "Throwable", "rod": "Fishing rod", "tome": "Summoning tome", "hands": "Hand armour"}
	var sub: String = kinds.get(I["k"], "")
	if I.has("style"):
		sub = {"melee": "Melee", "ranged": "Ranged", "magic": "Magic"}[I["style"]] + " " + sub.to_lower()
	if I.get("magic", false):
		sub = "Magic staff"
	if I.has("tier"):
		sub += "  ·  tier %d" % int(I["tier"])
	tv.add_child(_lbl(sub, 17, U.MUT))
	top.add_child(tv)
	v.add_child(top)
	v.add_child(_info(it, sel >= 0, true))
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 8)
	if sel >= 0:
		var i := sel
		if Game.eq_slot_for(it["id"]) != "":
			acts.add_child(_btn("Equip", func():
				Game.equip(i)
				sel = -1))
		if I["k"] in ["food", "potion", "rune", "bomb", "place"] and i >= Game.HOT:
			acts.add_child(_btn("Move to hotbar", func(): _to_hotbar(i), Color(1, 1, 1, 0.12)))
		if I["k"] in ["food", "potion"]:
			acts.add_child(_btn("Use", func():
				var old := int(Game.s["sel"])
				var inv: Array = Game.s["inv"]
				if i >= Game.HOT:
					Game.swap(inv, i, inv, old)
					play.use_item()
					Game.swap(inv, i, inv, old)
				else:
					Game.s["sel"] = i
					play.use_item()
					Game.s["sel"] = old, Color(1, 1, 1, 0.12)))
		acts.add_child(_btn("Drop", func():
			var it2 = Game.s["inv"][i]
			if it2 != null:
				Game.s["inv"][i] = null
				play._spawn_drop(play.pp + play.face * D.TS * 1.4, it2["id"], int(it2["n"]), int(it2["lv"]))
				sel = -1
				Game.changed.emit(), Color("ff5470", 0.5)))
	else:
		var slot: String = Game.EQ_SLOTS[-100 - sel]
		acts.add_child(_btn("Unequip", func():
			Game.unequip(slot)
			sel = -1, Color(1, 1, 1, 0.12)))
	v.add_child(acts)
	return v


## Everything worth knowing about an item: what it does, its numbers, and how it
## compares with what you have equipped.
func _info(it: Dictionary, compare: bool = true, made_at: bool = true) -> VBoxContainer:
	var id: String = it["id"]
	var I: Dictionary = Game.item(id)
	var k: String = I["k"]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if I.get("d", "") != "":
		v.add_child(_lbl(I["d"], 18, U.INK, "body", true))
	var st := Game.stats()
	if I.has("stats"):
		var mine := Game.item_stats(it)
		var other := {}
		var other_n := ""
		var slot := "" if k == "charm" else Game.eq_slot_for(id)
		if slot in ["sword", "ranged"] and Game.weapon_slot() != "":
			slot = Game.weapon_slot()
		if compare and slot != "" and Game.s["eq"].get(slot) != null:
			var e: Dictionary = Game.s["eq"][slot]
			other = Game.item_stats(e)
			other_n = Game.item(e["id"])["n"] + (" +%d" % int(e["lv"]) if int(e.get("lv", 0)) > 0 else "")
		if other_n != "":
			v.add_child(_lbl("Compared with your %s:" % other_n, 16, U.MUT, "body", true))
		var keys: Array = mine.keys()
		for kk in other:
			if not kk in keys:
				keys.append(kk)
		for kk in keys:
			var val: float = mine.get(kk, 0.0)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var nm: String = D.STAT_NAMES.get(kk, kk)
			var txt := ""
			if kk in ["chain", "pierce"]:
				txt = "%s %d" % [nm, int(val)]
			elif kk in ["poison", "burn", "freeze"]:
				txt = nm if val > 0.0 else "No " + nm.to_lower()
			elif kk in D.PCT_STATS:
				txt = "%s%s%% %s" % ["+" if val >= 0.0 else "-", U.fmt(absf(val)), nm]
			elif kk == "regen":
				txt = "+%.1f%% health per second" % val
			else:
				txt = "%s%s %s" % ["+" if val >= 0.0 else "-", U.fmt(absf(val)), nm]
			row.add_child(_lbl(txt, 19, U.GOOD if val > 0.0 else (U.BAD if val < 0.0 else U.MUT), "semi"))
			if other_n != "" and not kk in ["poison", "burn", "freeze"]:
				var diff: float = val - float(other.get(kk, 0.0))
				if absf(diff) >= 0.05:
					var pct: bool = kk in D.PCT_STATS
					row.add_child(_lbl("(%s%s%s)" % ["+" if diff > 0.0 else "-", U.fmt(absf(diff)), "%" if pct else ""], 17, U.GOOD if diff > 0.0 else U.BAD, "semi"))
				else:
					row.add_child(_lbl("(same)", 17, U.MUT))
			v.add_child(row)
	match k:
		"food":
			v.add_child(_lbl("Heals %d%% of your health" % int(float(I["heal"]) * 100.0), 19, U.GOOD, "semi"))
			v.add_child(_lbl("Fills %d hunger" % int(Game.food_value(id)), 19, U.GOOD, "semi"))
			if I.has("buff"):
				v.add_child(_lbl("Its bonus lasts %d minutes. Eating another meal replaces it." % int(10.0 * (1.0 + float(st.get("t_buffdur", 0.0)) / 100.0)), 17, U.MUT, "body", true))
		"potion":
			v.add_child(_lbl("Heals %d%% of your health at once" % int(float(I["heal"]) * 100.0), 19, U.GOOD, "semi"))
			v.add_child(_lbl("You can drink a tonic every 10 seconds. Put it on your hotbar and tap the hand button.", 17, U.MUT, "body", true))
		"tome":
			var dmg := float(I["minion"]) * (1.0 + float(st["minionp"]) / 100.0)
			v.add_child(_lbl("Familiar hits for about %s damage" % U.fmt(dmg), 19, U.GOOD, "semi"))
			v.add_child(_lbl("Costs 40 mana. Each familiar stays for a minute, and up to 3 can fight at once. Put it on your hotbar and tap the hand button.", 17, U.MUT, "body", true))
		"bomb":
			var bd := 12.0 * pow(1.9, maxi(Game.pick_tier(), 1)) * float(I.get("mult", 4.0)) * (1.0 + float(st["explp"]) / 100.0)
			v.add_child(_lbl("Blast deals about %s damage" % U.fmt(bd), 19, U.GOOD, "semi"))
			v.add_child(_lbl("Damage grows with your pickaxe tier. Blasts also break walls. Throw it from the hotbar with the hand button.", 17, U.MUT, "body", true))
		"rod":
			v.add_child(_lbl("Face water and tap the hand button to cast. When you get a bite, tap it again, then tap whenever the marker is in the gold zone.", 17, U.MUT, "body", true))
		"rune":
			v.add_child(_lbl("Used up when you read it.", 17, U.MUT, "body", true))
		"mat":
			var uses := []
			for r in D.RECIPES:
				if r["cost"].has(id):
					var on: String = Game.item(r["out"])["n"]
					if not on in uses:
						uses.append(on)
			if not uses.is_empty():
				var more := uses.size() - 5
				var txt := "Used to make: " + ", ".join(uses.slice(0, 5))
				if more > 0:
					txt += " and %d more" % more
				v.add_child(_lbl(txt + ".", 17, U.MUT, "body", true))
	if I.get("magic", false):
		v.add_child(_lbl("Goes in your ranged slot. Each spell costs 8 mana; with no mana left you swing your sword instead.", 17, U.MUT, "body", true))
	if made_at:
		for r in D.RECIPES:
			if r["out"] == id:
				v.add_child(_lbl("Made at: " + ("anywhere (by hand)" if r["st"] == "" else D.STATION_NAMES[r["st"]]), 17, U.MUT))
				break
	return v


## Makes a panel act like a button: a tap (not a scroll) calls cb.
func _tap_to_open(c: Control, cb: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				c.set_meta("down", _scroll_pos())
			elif c.has_meta("down") and not dragged and absf(_scroll_pos() - float(c.get_meta("down"))) < 12.0:
				c.remove_meta("down")
				Sfx.play("ui")
				cb.call())


## Pop-up card describing an item. With a recipe it also shows the cost and Make buttons.
func item_popup(id: String, it = null, r = null) -> void:
	if it == null:
		it = {"id": id, "n": 1, "lv": 0}
	var I: Dictionary = Game.item(id)
	_clear(dlg)
	dlg.visible = true
	_pause(true)
	var shut := func():
		dlg.visible = false
		if not root.visible:
			_pause(false)
	var dim := Button.new()
	dim.focus_mode = Control.FOCUS_NONE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0, 0, 0, 0.6)
	for s in ["normal", "hover", "pressed"]:
		dim.add_theme_stylebox_override(s, dsb)
	dim.pressed.connect(shut)
	dlg.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", U.glass(26, 22, 0.97, Color(1, 0.75, 0.4, 0.35)))
	p.custom_minimum_size = Vector2(minf(680.0, dlg.size.x - 80.0), 0)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.add_child(_icon(id, 80))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm: String = I["n"] + (" x%d" % int(r["n"]) if r != null and int(r["n"]) > 1 else "")
	tv.add_child(_lbl(nm, 26, Color(I["c"]).lightened(0.35), "bold", true))
	var kinds := {"mat": "Material", "food": "Food", "potion": "Tonic", "place": "Buildable", "pick": "Pickaxe", "sword": "Melee weapon",
		"ranged": "Magic staff" if I.get("magic", false) else "Ranged weapon", "helm": "Head armour", "chest": "Body armour", "legs": "Leg armour", "boots": "Foot armour", "shield": "Shield", "hands": "Hand armour",
		"lantern": "Lantern", "charm": "Charm", "rune": "Rune", "bomb": "Throwable", "rod": "Fishing rod", "tome": "Summoning tome"}
	var sub: String = kinds.get(I["k"], "")
	if I.has("tier"):
		sub += "  ·  tier %d" % int(I["tier"])
	tv.add_child(_lbl(sub, 17, U.MUT))
	top.add_child(tv)
	var x := _btn("", shut, Color("6a2a22"), true, 60)
	var xg := _glyph("x", 24, U.INK)
	xg.position = Vector2(18, 16)
	xg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x.add_child(xg)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(x)
	v.add_child(top)
	v.add_child(_info(it, true, r == null))
	if r != null:
		var locked := Game.hearth_level() < int(r["hl"])
		v.add_child(_lbl("Needs %d ember shards at the hearth first." % int(r["hl"]) if locked else "Costs:", 18, U.BAD if locked else U.MUT, "semi"))
		if not locked:
			v.add_child(_cost_row(r["cost"]))
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			h.alignment = BoxContainer.ALIGNMENT_END
			var mx := Game.max_craft(r)
			if int(I["stack"]) > 1 and mx > 1:
				var n := mini(mx, 10)
				h.add_child(_btn("Make x%d" % n, func():
					Game.craft(r, n)
					item_popup(id, null, r), Color(1, 1, 1, 0.12), true, 150))
			h.add_child(_btn("Make", func():
				Game.craft(r, 1)
				item_popup(id, null, r), U.AC, Game.recipe_ok(r), 150))
			v.add_child(h)


func _to_hotbar(i: int) -> void:
	var inv: Array = Game.s["inv"]
	for h in Game.HOT:
		if inv[h] == null:
			Game.swap(inv, i, inv, h)
			sel = h
			return
	Game.swap(inv, i, inv, Game.HOT - 1)
	sel = Game.HOT - 1


func _bag_tap(i: int) -> void:
	var inv: Array = Game.s["inv"]
	if sel >= 0 and sel != i and inv[sel] != null:
		# second tap on another slot: move there (merging or swapping), by the chosen amount
		var from := sel
		sel = -1
		Game.transfer(inv, from, inv, i, _amount(int(inv[from]["n"])))
		return
	sel = -1 if sel == i else i
	_build()


func _eq_tap(k: int) -> void:
	sel = -1 if sel == -100 - k else -100 - k
	_build()


# ---------------- crafting ----------------

func near_stations() -> Dictionary:
	var out := {"": true}
	var c: Vector2i = play.tile_of(play.pp)
	for y in range(-7, 8):
		for x in range(-7, 8):
			var B: Dictionary = D.BLOCKS[Game.world.block(c.x + x, c.y + y)]
			if B["kind"] == "station":
				out[B["id"]] = true
	return out


func _craft() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var station: String = ctx.get("station", "")
	if station == "":
		v.add_child(_title("Crafting by hand", "Stand next to a workbench, furnace, anvil, cookpot or other station and tap its gold button to see what it makes. Tap any recipe to see what it does."))
	else:
		v.add_child(_lbl("Tap a recipe to see what it does.", 17, U.MUT))
	var groups := [station]
	var hl := Game.hearth_level()
	for gname in groups:
		v.add_child(_lbl(D.STATION_NAMES[gname], 22, U.GOLD, "display"))
		var flow := _ugrid(CARD_W)
		for r in D.RECIPES:
			if r["st"] != gname:
				continue
			# hide gear far beyond reach to keep the list readable
			var I: Dictionary = Game.item(r["out"])
			if I.has("tier") and int(I["tier"]) > hl + 2 and I["k"] != "mat":
				continue
			flow.add_child(_recipe_card(r))
		v.add_child(flow)
		if gname in ["anvil", "arcane"]:
			v.add_child(_upgrades())
	return _scroll(v)


const CARD_W := 236.0
const CARD_H := 212.0


## A grid of equal cards that uses the whole width: as many columns as fit.
func _ugrid(cw: float) -> GridContainer:
	var g := GridContainer.new()
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vw: float = get_viewport().get_visible_rect().size.x - 160.0
	g.columns = maxi(1, int((vw + 10.0) / (cw + 10.0)))
	g.resized.connect(func():
		var c := maxi(1, int((g.size.x + 10.0) / (cw + 10.0)))
		if c != g.columns:
			g.columns = c)
	return g


## Card body shared by recipes and upgrades: icon and name on top, a fixed-height
## middle part, and buttons along the bottom, so every card is the same size.
func _ucard(id: String, title: String, mid: Control, btns: Array, col: Color) -> PanelContainer:
	var card := _card(col)
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.add_child(_icon(id, 56))
	var nl := _lbl(title, 17, U.INK, "semi", true)
	nl.max_lines_visible = 2
	nl.custom_minimum_size = Vector2(60, 64)
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nl.add_theme_constant_override("line_spacing", -2)
	top.add_child(nl)
	v.add_child(top)
	mid.custom_minimum_size.y = 52
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(mid)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 6)
	for b: Button in btns:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 50)
		bh.add_child(b)
	v.add_child(bh)
	card.add_child(v)
	return card


func _recipe_card(r: Dictionary) -> Control:
	var I: Dictionary = Game.item(r["out"])
	var ok := Game.recipe_ok(r)
	var locked := Game.hearth_level() < int(r["hl"])
	var nm: String = I["n"] + (" x%d" % int(r["n"]) if int(r["n"]) > 1 else "")
	var mid: Control
	if locked:
		mid = _lbl("Needs %d ember shards" % int(r["hl"]), 16, U.BAD, "body", true)
	else:
		mid = _cost_row(r["cost"], true, 26)
	var btns := [_btn("Make", func(): Game.craft(r, 1), U.AC, ok)]
	var mx := Game.max_craft(r)
	if int(I["stack"]) > 1 and mx > 1:
		var n := mini(mx, 10)
		btns.append(_btn("x%d" % n, func(): Game.craft(r, n), Color(1, 1, 1, 0.12), true))
	var card := _ucard(r["out"], nm, mid, btns, Color(U.AC, 0.07) if ok else Color(1, 1, 1, 0.035))
	_tap_to_open(card, func(): item_popup(r["out"], null, r))
	return card


func _upgrades() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(_lbl("Upgrade equipped gear  ·  +12% stats per level, no limit", 18, U.MUT, "semi"))
	var flow := _ugrid(CARD_W)
	for slot in Game.EQ_SLOTS:
		var it = Game.s["eq"].get(slot)
		if it == null:
			continue
		var cost := Game.upgrade_cost(it)
		var sl: String = slot
		var title := "%s  +%d → +%d" % [Game.item(it["id"])["n"], int(it["lv"]), int(it["lv"]) + 1]
		flow.add_child(_ucard(it["id"], title, _cost_row(cost, true, 26), [_btn("Upgrade", func(): Game.upgrade(sl), U.GOLD, Game.can_afford(cost))], Color(1, 1, 1, 0.04)))
	v.add_child(flow)
	return v


# ---------------- hearth & requests ----------------

func _hearth() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var hl := Game.hearth_level()
	v.add_child(_title("The Hearth", "Ember shards recovered: %d of 7" % hl))
	var shards := HBoxContainer.new()
	shards.add_theme_constant_override("separation", 10)
	for r in 7:
		var have := Game.boss_kills(r) > 0
		var c := _card(Color(1, 0.6, 0.3, 0.18) if have else Color(1, 1, 1, 0.03))
		var vv := VBoxContainer.new()
		vv.add_child(_glyph("flame", 34, Color("ffb04a") if have else U.DIM))
		var bname: String = D.BOSSES[D.BIOMES[r]["boss"]]["n"].replace("The ", "")
		var l := _lbl(bname if have else "?", 14, U.INK if have else U.DIM, "semi")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 96
		vv.add_child(l)
		c.add_child(vv)
		shards.add_child(c)
	v.add_child(shards)
	var goal := ""
	if hl < 7:
		var B: Dictionary = D.BIOMES[hl]
		goal = "Next: find and defeat %s, whose altar is hidden somewhere in %s. Explore to find it. If it stays hidden a long while, Wick will sense the way and mark it for you." % [D.BOSSES[B["boss"]]["n"], B["n"]]
		if Game.altar_known(Game.world.arenas[hl]):
			goal = "Next: defeat %s in %s. The red arrow on your minimap points to its altar." % [D.BOSSES[B["boss"]]["n"], B["n"]]
	else:
		goal = "The sun-ember is whole. Explore the Beyond and wake echo altars for greater rewards."
	v.add_child(_lbl(goal, 19, U.INK, "body", true))
	var gift := "Every shard makes the fire bigger and gives you +15 max health (now +%d). The hearth's light and its safe ring, where creatures can't appear, grow wider, and new recipes unlock." % (hl * 15)
	if hl >= 7:
		gift += "\n\nThe Sunfire burns: the Sunfire Blessing gives you +%d%% to all stats, for good." % int(Game.SUNFIRE_ALL)
	else:
		gift += "\n\nReturn all seven and the hearth becomes the Sunfire, with a blessing of +%d%% to all stats." % int(Game.SUNFIRE_ALL)
	v.add_child(_lbl(gift, 17, U.MUT, "body", true))
	if ctx.get("at_hearth", false):
		v.add_child(_btn("Rest by the fire (full heal)", func():
			play.hp = Game.stats()["maxhp"]
			play.hud.toast("You feel rested.", U.GOOD), U.GOLD))
	v.add_child(_lbl("Wick's requests", 22, U.GOLD, "display"))
	for i in Game.s["quests"].size():
		var q: Dictionary = Game.s["quests"][i]
		var card := _card()
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.add_child(_glyph(Game.Q_TYPES[q["t"]][1], 36, U.AC))
		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_child(_lbl(Game.quest_text(q), 20, U.INK, "semi", true))
		var have := float(Game.count(q["target"])) if q["t"] == "have" else float(q["have"])
		var bar := ProgressBar.new()
		bar.max_value = float(q["n"])
		bar.value = minf(have, float(q["n"]))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(200, 12)
		bar.add_theme_stylebox_override("background", U.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 6, 0, 0))
		bar.add_theme_stylebox_override("fill", U.box(U.AC, Color(0, 0, 0, 0), 6, 0, 0))
		mid.add_child(bar)
		var rw := HFlowContainer.new()
		rw.add_theme_constant_override("h_separation", 10)
		rw.add_child(_lbl("%s / %s   Reward:" % [U.fmt(minf(have, float(q["n"]))), U.fmt(q["n"])], 17, U.MUT))
		for r in q["reward"]:
			var hh := HBoxContainer.new()
			if r[0] == "relic":
				hh.add_child(_glyph("gem", 24, U.GOLD))
				hh.add_child(_lbl("Relic", 17, U.GOLD, "semi"))
			else:
				hh.add_child(_icon(r[0], 28))
				hh.add_child(_lbl("x%d" % int(r[1]), 17, U.INK, "semi"))
			rw.add_child(hh)
		mid.add_child(rw)
		h.add_child(mid)
		var qi: int = i
		var ready := Game.quest_ready(q)
		var bv := VBoxContainer.new()
		bv.add_child(_btn("Claim", func(): Game.claim_quest(qi), U.GOOD, ready, 110))
		bv.add_child(_btn("Swap", func(): Game.reroll_quest(qi), Color(1, 1, 1, 0.1), true, 110))
		h.add_child(bv)
		card.add_child(h)
		v.add_child(card)
	v.add_child(_lbl("Requests completed: %d" % int(Game.s["qdone"]), 17, U.MUT))
	return _scroll(v)


# ---------------- skills ----------------

func _skills() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# left: skill list
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	for sk in D.SKILLS:
		lv.add_child(_skill_row(sk))
	var tp := Game.talent_points_all()
	lv.add_child(_lbl("Talent points to spend: %d" % tp if tp > 0 else "Use a skill to level it up.", 14, U.GOLD if tp > 0 else U.MUT, "body", true))
	var ls := _scroll(lv)
	ls.custom_minimum_size = Vector2(330, 0)
	ls.size_flags_horizontal = Control.SIZE_FILL
	h.add_child(ls)
	# right: talent tree + details
	var sk: Dictionary = Game.skill_def(sk_sel)
	var k: Dictionary = Game.s["sk"][sk_sel]
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_glyph(sk["i"], 36, U.AC))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_lbl("%s  ·  Level %d / %d" % [sk["n"], int(k["lv"]), D.SKILL_CAP], 20, U.GOLD, "display"))
	hv.add_child(_lbl("%s  Bonus now: %s" % [sk["how"], _skill_bonus(sk, int(k["lv"]))], 14, U.MUT, "body", true))
	head.add_child(hv)
	var pts := Game.talent_points(sk_sel)
	pts = maxi(pts, 0)
	var badge := _lbl("%d point%s" % [pts, "" if pts == 1 else "s"], 16, U.GOLD if pts > 0 else U.DIM, "bold")
	head.add_child(badge)
	rv.add_child(head)
	var tw := HBoxContainer.new()
	tw.add_theme_constant_override("separation", 14)
	tw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tw.add_child(_talent_tree(sk))
	tw.add_child(_talent_info(sk))
	rv.add_child(tw)
	h.add_child(rv)
	return h


func _skill_bonus(sk: Dictionary, lv: int) -> String:
	var v := float(sk["per"]) * lv
	match sk["stat"]:
		"maxhp":
			return "+%s max health" % U.fmt(v)
		"minep":
			return "+%s%% mining power" % U.fmt(v)
		"meleep":
			return "+%s%% melee damage" % U.fmt(v)
		"rangedp":
			return "+%s%% ranged damage" % U.fmt(v)
		"forage":
			return "+%s%% double harvests" % U.fmt(v)
		"speedp":
			return "+%s%% move speed" % U.fmt(v)
		"armorp":
			return "+%s%% armour" % U.fmt(v)
		"t_extrameal":
			return "+%s%% extra meals" % U.fmt(v)
		"magicp":
			return "+%s%% magic damage" % U.fmt(v)
		"minionp":
			return "+%s%% familiar damage" % U.fmt(v)
		"explp":
			return "+%s%% blast damage" % U.fmt(v)
		"fishing":
			return "+%s fishing power" % U.fmt(v)
	return "+%s" % U.fmt(v)


func _skill_row(sk: Dictionary) -> Button:
	var k: Dictionary = Game.s["sk"][sk["id"]]
	var on: bool = sk["id"] == sk_sel
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", U.slot_box(on))
	b.add_theme_stylebox_override("hover", U.slot_box(on, true))
	b.add_theme_stylebox_override("pressed", U.slot_box(true))
	var id: String = sk["id"]
	b.pressed.connect(func():
		if dragged:
			return
		Sfx.play("ui")
		sk_sel = id
		tal_sel = 0
		_refresh())
	var ic := _glyph(sk["i"], 36, U.AC)
	ic.position = Vector2(12, 11)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var n := _lbl(sk["n"], 16, U.GOLD if on else U.INK, "bold")
	n.position = Vector2(58, 5)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(n)
	var l := _lbl("Lv %d" % int(k["lv"]), 16, U.INK, "bold")
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.position = Vector2(-74, 5)
	l.size = Vector2(62, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	var lvl := int(k["lv"])
	var frac := 1.0 if lvl >= D.SKILL_CAP else float(k["xp"]) / Game.xp_need(lvl)
	var bar := _xp_bar(frac)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.position = Vector2(58, 34)
	bar.offset_right = -12
	b.add_child(bar)
	var pts := Game.talent_points(id)
	if pts > 0:
		var dot := _lbl("+%d" % pts, 16, U.GOLD, "bold")
		dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		dot.position = Vector2(-120, 5)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
	return b


func _xp_bar(frac: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 12)
	c.size = Vector2(240, 12)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var w := c.size.x
		c.draw_rect(Rect2(0, 0, w, 12), U.OUT)
		c.draw_rect(Rect2(3, 3, w - 6, 6), Color("2a1e17"))
		var fw := floorf((w - 6) * clampf(frac, 0.0, 1.0) / 3.0) * 3.0
		if fw > 0.0:
			c.draw_rect(Rect2(3, 3, fw, 6), Color("d9a033"))
			c.draw_rect(Rect2(3, 3, fw, 3), U.GOLD))
	return c


## Tree layout: tier rows 1 / 2 / 3 / 2, columns in thirds.
const TAL_POS := [Vector2(1, 0), Vector2(0.5, 1), Vector2(1.5, 1), Vector2(0, 2), Vector2(1, 2), Vector2(2, 2), Vector2(0.5, 3), Vector2(1.5, 3)]


func _talent_tree(sk: Dictionary) -> Control:
	var id: String = sk["id"]
	var c := Control.new()
	c.custom_minimum_size = Vector2(330, 420)
	var cell := Vector2(114, 108)
	var org := Vector2(9, 6)
	var node := 78.0
	var centers := []
	for p in TAL_POS:
		centers.append(org + Vector2(p.x * cell.x, p.y * cell.y) + Vector2(node, node) * 0.5)
	# connector lines, in pixel steps
	c.draw.connect(func():
		for i in 8:
			for j in D.TALENT_REQ[i]:
				var a: Vector2 = centers[j]
				var b: Vector2 = centers[i]
				var lit: bool = Game.talent_rank(id, j) >= D.TALENT_MAX
				var col := Color("e0a63a") if lit else Color("4a3a2e")
				var my := floorf((a.y + b.y) * 0.5 / 3.0) * 3.0
				for seg in [[a, Vector2(a.x, my)], [Vector2(a.x, my), Vector2(b.x, my)], [Vector2(b.x, my), b]]:
					var r := Rect2(seg[0], Vector2.ZERO).expand(seg[1]).grow(4.5)
					c.draw_rect(r.grow(3), U.OUT)
				for seg in [[a, Vector2(a.x, my)], [Vector2(a.x, my), Vector2(b.x, my)], [Vector2(b.x, my), b]]:
					var r := Rect2(seg[0], Vector2.ZERO).expand(seg[1]).grow(4.5)
					c.draw_rect(r, col))
	for i in 8:
		var tal: Array = sk["t"][i]
		var rank := Game.talent_rank(id, i)
		var open := Game.talent_open(id, i)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.position = org + Vector2(TAL_POS[i].x * cell.x, TAL_POS[i].y * cell.y)
		b.size = Vector2(node, node)
		var on := i == tal_sel
		var tint := Color(0.85, 0.6, 0.2, 0.25) if rank >= D.TALENT_MAX else Color(0, 0, 0, 0)
		b.add_theme_stylebox_override("normal", U.slot_box(on, false, tint))
		b.add_theme_stylebox_override("hover", U.slot_box(on, true, tint))
		b.add_theme_stylebox_override("pressed", U.slot_box(true, false, tint))
		var ii := i
		b.pressed.connect(func():
			if dragged:
				return
			Sfx.play("ui")
			tal_sel = ii
			_refresh())
		var ic := _glyph(tal[2], 36, U.INK if open else U.DIM)
		if not open:
			ic.modulate = Color(0.35, 0.3, 0.28)
		elif rank == 0:
			ic.modulate = Color(0.7, 0.65, 0.6)
		ic.position = Vector2(21, 15)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		var rl := _lbl("%d/%d" % [rank, D.TALENT_MAX] if open else "", 14, U.GOLD if rank >= D.TALENT_MAX else U.INK, "bold")
		rl.position = Vector2(0, node - 26)
		rl.size = Vector2(node - 8, 20)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(rl)
		if not open:
			var lk := _glyph("lock", 24, U.MUT)
			lk.position = Vector2(node - 30, node - 30)
			lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(lk)
		c.add_child(b)
	return c


func _talent_info(sk: Dictionary) -> Control:
	var id: String = sk["id"]
	var tal: Array = sk["t"][tal_sel]
	var rank := Game.talent_rank(id, tal_sel)
	var open := Game.talent_open(id, tal_sel)
	var pts := maxi(0, Game.talent_points(id))
	var card := PanelContainer.new()
	var sb := U.slot_box(false).duplicate()
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", sb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(_glyph(tal[2], 36, U.INK))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.add_child(_lbl(tal[1], 20, U.GOLD, "display"))
	tv.add_child(_lbl("Rank %d of %d" % [rank, D.TALENT_MAX], 14, U.MUT))
	top.add_child(tv)
	v.add_child(top)
	var per := float(tal[4])
	var now_txt: String = str(tal[5]).replace("{v}", U.fmt(per * maxi(rank, 1)))
	v.add_child(_lbl(now_txt if rank > 0 else "Not learned.  At rank 1: " + now_txt, 16, U.INK if rank > 0 else U.MUT, "body", true))
	if rank > 0 and rank < D.TALENT_MAX:
		v.add_child(_lbl("Next rank: " + str(tal[5]).replace("{v}", U.fmt(per * (rank + 1))), 14, U.GOOD, "body", true))
	if not open:
		var req: Array = D.TALENT_REQ[tal_sel]
		var names := []
		for j in req:
			names.append(sk["t"][j][1])
		v.add_child(_lbl("Locked. Fill %s to rank %d first." % [" or ".join(names), D.TALENT_MAX], 14, U.BAD, "body", true))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var ti := tal_sel
	if rank < D.TALENT_MAX:
		v.add_child(_btn("Learn  (%d left)" % pts, func(): Game.learn_talent(id, ti), U.AC, open and pts > 0))
	else:
		v.add_child(_lbl("Mastered", 18, U.GOLD, "bold"))
	var spent := 0
	for r in Game.s["sk"][id].get("t", []):
		spent += int(r)
	var cost := {"bronze_bar": 5}
	v.add_child(_btn("Reset tree  (5 Bronze Bars)", func():
		for kk in cost:
			Game.remove_from(Game.s["inv"], kk, int(cost[kk]))
		Game.reset_talents(id), Color(0.5, 0.18, 0.14), spent > 0 and Game.can_afford(cost)))
	card.add_child(v)
	return card


# ---------------- journal ----------------

func _journal() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(_title("Journal"))
	v.add_child(_lbl("Bosses", 22, U.GOLD, "display"))
	var bf := HFlowContainer.new()
	bf.add_theme_constant_override("h_separation", 10)
	bf.add_theme_constant_override("v_separation", 10)
	for r in D.BIOMES.size() - 1:
		var bd: Dictionary = D.BOSSES[D.BIOMES[r]["boss"]]
		var k := Game.boss_kills(r)
		var c := _card(Color(1, 1, 1, 0.05) if k > 0 else Color(1, 1, 1, 0.02))
		c.custom_minimum_size = Vector2(300, 0)
		var vv := VBoxContainer.new()
		vv.add_child(_lbl(bd["n"] if k > 0 else "???", 19, Color(bd["c"]).lightened(0.3) if k > 0 else U.DIM, "semi"))
		vv.add_child(_lbl("%s  ·  defeated %d times" % [D.BIOMES[r]["n"], k] if k > 0 else D.BIOMES[r]["n"], 15, U.MUT, "body", true))
		vv.add_child(_lbl("Weak to %s  ·  resists %s" % [D.STYLE_NAMES[bd["weak"]], D.STYLE_NAMES[bd["res"]]], 15, Color("9cff6a"), "body", true))
		c.add_child(vv)
		bf.add_child(c)
	v.add_child(bf)
	var echo := 0
	for k in Game.s["echo"]:
		echo += int(Game.s["echo"][k])
	if echo > 0:
		v.add_child(_lbl("Echo bosses defeated: %d" % echo, 18, U.INK))
	v.add_child(_lbl("Your stats", 22, U.GOLD, "display"))
	v.add_child(_stat_block())
	v.add_child(_lbl("Relics  ·  %d of %d" % [Game.s["relics"].size(), D.RELICS.size()], 22, U.GOLD, "display"))
	v.add_child(_lbl("Found in treasure caches, bosses and Wick's requests. Each one is a permanent bonus.", 16, U.MUT, "body", true))
	var rf := HFlowContainer.new()
	rf.add_theme_constant_override("h_separation", 8)
	rf.add_theme_constant_override("v_separation", 8)
	for r in D.RELICS:
		var have: bool = r[0] in Game.s["relics"]
		var c := _card(Color(1, 0.8, 0.3, 0.1) if have else Color(1, 1, 1, 0.02))
		c.custom_minimum_size = Vector2(220, 0)
		var vv := VBoxContainer.new()
		vv.add_child(_lbl(r[1] if have else "Unknown relic", 16, U.GOLD if have else U.DIM, "semi", true))
		if have:
			var val: float = r[3]
			var txt := "+%s%% %s" % [U.fmt(val), D.STAT_NAMES.get(r[2], r[2])] if r[2] in D.PCT_STATS else "+%s %s" % [U.fmt(val), D.STAT_NAMES.get(r[2], r[2])]
			vv.add_child(_lbl(txt, 14, U.GOOD, "body", true))
		c.add_child(vv)
		rf.add_child(c)
	v.add_child(rf)
	v.add_child(_lbl("Story", 22, U.GOLD, "display"))
	var sf := HFlowContainer.new()
	sf.add_theme_constant_override("h_separation", 8)
	sf.add_theme_constant_override("v_separation", 8)
	for k in D.STORY:
		if Game.s["story"].has(k):
			var key: String = k
			var title: String = "Awakening" if k == "intro" else ("Shard %d" % (int(k.substr(5)) + 1) if k.begins_with("boss_") else k.capitalize())
			sf.add_child(_btn(title, func(): dialogue(D.STORY[key][0], D.STORY[key][1]), Color(1, 1, 1, 0.1)))
	v.add_child(sf)
	v.add_child(_lbl("Records", 22, U.GOLD, "display"))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 22)
	var recs := [["Walls mined", Game.st("mined")], ["Creatures defeated", Game.st("kills")], ["Plants harvested", Game.st("harvested")],
		["Items crafted", Game.st("crafted")], ["Tiles explored", Game.st("explored")], ["Caches opened", Game.st("caches")],
		["Gear upgrades", Game.st("upgrades")], ["Time played", U.fmt_time(float(Game.s["time"]))]]
	for r in recs:
		g.add_child(_lbl(r[0], 17, U.MUT))
		g.add_child(_lbl(r[1] if r[1] is String else U.fmt(r[1]), 17, U.INK, "semi"))
	v.add_child(g)
	return _scroll(v)


# ---------------- map ----------------

func _map() -> Control:
	var v := VBoxContainer.new()
	var top := HBoxContainer.new()
	top.add_child(_title("Map"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(_btn("−", func():
		map_zoom = maxf(1.0, map_zoom / 1.5)
		map_view.queue_redraw(), Color(1, 1, 1, 0.1), true, 60))
	top.add_child(_btn("+", func():
		map_zoom = minf(12.0, map_zoom * 1.5)
		map_view.queue_redraw(), Color(1, 1, 1, 0.1), true, 60))
	top.add_child(_btn("Center", func():
		map_off = Vector2.ZERO
		map_view.queue_redraw(), Color(1, 1, 1, 0.1)))
	v.add_child(top)
	map_view = Control.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.clip_contents = true
	map_view.draw.connect(_draw_map)
	map_view.gui_input.connect(_map_input)
	v.add_child(map_view)
	return v


func _map_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		map_drag = e.index if e.pressed else -1
		map_last = e.position
	elif e is InputEventScreenDrag and e.index == map_drag:
		map_off += (e.position - map_last) / map_zoom
		map_last = e.position
		map_view.queue_redraw()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			map_zoom = minf(12.0, map_zoom * 1.2)
			map_view.queue_redraw()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			map_zoom = maxf(1.0, map_zoom / 1.2)
			map_view.queue_redraw()


func _chunk_tex(cc: Vector2i) -> Texture2D:
	var w = Game.world
	if map_tex.has(cc) and not w.seen_dirty.has(cc):
		return map_tex[cc]
	w.seen_dirty.erase(cc)
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var s: PackedByteArray = w.seen[cc]
	for j in 16:
		for i in 16:
			if s[j * 16 + i] == 0:
				continue
			img.set_pixel(i, j, HUD.map_color(w, cc.x * 16 + i, cc.y * 16 + j))
	var t := ImageTexture.create_from_image(img)
	map_tex[cc] = t
	return t


func _draw_map() -> void:
	var w = Game.world
	var sz := map_view.size
	map_view.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.35))
	var me := Vector2(play.tile_of(play.pp))
	var center := sz * 0.5
	var z := map_zoom
	var origin := center - (me - map_off) * z
	var view := Rect2(-origin / z, sz / z)
	var built := 0
	for cc in w.seen:
		var r := Rect2(Vector2(cc) * 16.0, Vector2(16, 16))
		if not r.intersects(view):
			continue
		if built > 120 and not map_tex.has(cc):
			continue
		if not map_tex.has(cc) or w.seen_dirty.has(cc):
			built += 1
		var t := _chunk_tex(cc)
		map_view.draw_texture_rect(t, Rect2(origin + Vector2(cc) * 16.0 * z, Vector2(16, 16) * z), false)
	if built > 120:
		map_view.queue_redraw()
	# rings
	for r in D.BIOMES.size() - 1:
		map_view.draw_arc(origin, float(D.BIOMES[r]["r"]) * z, 0, TAU, 128, Color(1, 1, 1, 0.08), 1.5, true)
	var f := U.font("semi")
	# markers
	map_view.draw_circle(origin + Vector2(0.5, 0.5) * z, maxf(5.0, z), Color("ffb04a"))
	for a in w.arenas:
		var c: Vector2i = a["c"]
		if not Game.altar_known(a):
			continue
		var p := origin + (Vector2(c) + Vector2(0.5, 0.5)) * z
		var done := Game.boss_kills(a["idx"]) > 0
		map_view.draw_circle(p, maxf(6.0, z * 1.2), Color("ff5a6a") if not done else Color("8d97b5"))
	for cell in w.meta:
		if w.meta[cell].has("way"):
			map_view.draw_circle(origin + (Vector2(cell) + Vector2(0.5, 0.5)) * z, maxf(5.0, z), Color("8ae0ff"))
	if play.trader_here():
		map_view.draw_circle(origin + play.trader_pos() / D.TS * z, maxf(6.0, z * 1.1), U.GOLD)
	map_view.draw_circle(origin + (me + Vector2(0.5, 0.5)) * z, maxf(6.0, z * 1.1), U.AC)
	map_view.draw_arc(origin + (me + Vector2(0.5, 0.5)) * z, maxf(10.0, z * 2.0), 0, TAU, 24, U.AC, 2.0, true)
	map_view.draw_string(f, Vector2(14, sz.y - 14), "Drag to look around. Orange: hearth · Red: boss altars · Blue: waystones · Gold: trader", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, U.MUT)


# ---------------- trade ----------------

## Buy from the trader on the left, sell from your bag on the right.
func _trade() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	var inv: Array = Game.s["inv"]
	var T: Dictionary = Game.s["trader"]
	# wares
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", U.pixbox(Color("1c1411"), U.LINE.darkened(0.15), 2, 14))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var ht := _lbl("For sale", 22, U.INK, "bold")
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ht)
	head.add_child(_icon("coin", 32))
	head.add_child(_lbl(U.fmt(Game.count("coin")), 22, U.GOLD, "bold"))
	lv.add_child(head)
	var mins := ceili(maxf(0.0, float(T["left"])) / 60.0)
	lv.add_child(_lbl("Leaving in about %d minute%s. Prices are three times what they pay you." % [mins, "" if mins == 1 else "s"], 16, U.MUT, "body", true))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	var stock: Array = T["stock"]
	if stock.is_empty():
		list.add_child(_lbl("Sold out. Come back next time.", 18, U.MUT))
	for i in stock.size():
		var e: Dictionary = stock[i]
		var I: Dictionary = Game.item(e["id"])
		var row := PanelContainer.new()
		var rare: bool = e.get("rare", false)
		row.add_theme_stylebox_override("panel", U.pixbox(Color("2a1e14") if rare else Color(1, 1, 1, 0.04), U.GOLD if rare else Color(1, 1, 1, 0.08), 1, 8))
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 10)
		row.add_child(rh)
		rh.add_child(_icon(e["id"], 48))
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nm: String = I["n"] + (" +%d" % int(e["lv"]) if int(e["lv"]) > 0 else "") + (" ×%d" % int(e["n"]) if int(e["n"]) > 1 else "")
		nv.add_child(_lbl(nm, 19, U.GOLD if rare else U.INK, "semi", true))
		nv.add_child(_lbl("Rare find" if rare else str(I.get("d", "")).get_slice(".", 0), 15, U.GOLD if rare else U.MUT, "body", true))
		rh.add_child(nv)
		var price: int = e["price"]
		var idx := i
		var can := Game.count("coin") >= price
		var bb := _btn("%s" % U.fmt(price), func():
			if Game.trader_buy(idx):
				_build()
			else:
				play.hud.toast("Not enough coins or no room in your bag.", U.MUT), U.GOLD, can, 110)
		rh.add_child(bb)
		var ib := Button.new()
		ib.flat = true
		ib.custom_minimum_size = Vector2(48, 48)
		ib.add_child(_glyph("info", 22, U.MUT))
		ib.get_child(0).position = Vector2(13, 13)
		var iid: String = e["id"]
		var ilv: int = e["lv"]
		ib.pressed.connect(func(): item_popup(iid, {"id": iid, "n": 1, "lv": ilv}))
		rh.add_child(ib)
		list.add_child(row)
	lv.add_child(_scroll(list))
	list.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_child(left)
	# sell from the bag
	var foot := [_amount_picker()]
	if sel >= 0 and inv[sel] != null and inv[sel]["id"] != "coin":
		var it: Dictionary = inv[sel]
		var n := _amount(int(it["n"]))
		var got: int = Game.item_value(it["id"], int(it.get("lv", 0))) * n
		var si := sel
		foot.append(_spacer())
		foot.append(_small_btn("Sell %d for %s" % [n, U.fmt(got)], func():
			Game.trader_sell(si, n)
			if Game.s["inv"][si] == null:
				sel = -1
			_build(), true))
	var pane := _inv_pane(inv, "Your bag", "backpack", Game.HOT, sel, func(i: int):
		sel = -1 if sel == i else i
		_build(), foot)
	hb.add_child(pane)
	return hb


# ---------------- travel ----------------

func _travel() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(_title("Waystones", "Step through to any waystone you've built, or home to the hearth."))
	v.add_child(_btn("The Hearth", func():
		close()
		play.teleport(Vector2(0.5, 2.5) * D.TS), U.GOLD))
	var from = ctx.get("from")
	for cell in Game.world.meta:
		var m: Dictionary = Game.world.meta[cell]
		if not m.has("way") or cell == from:
			continue
		var c: Vector2i = cell
		var dist := int(Vector2(c).length())
		v.add_child(_btn("%s  ·  %d m from the hearth" % [m["way"], dist], func():
			close()
			play.teleport((Vector2(c) + Vector2(0.5, 1.6)) * D.TS), Color(1, 1, 1, 0.1)))
	return _scroll(v)


# ---------------- settings ----------------

func _settings() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(_title("Settings"))
	for k in [["sfx", "Sound effects"], ["music", "Music"], ["vib", "Vibration"], ["shake", "Screen shake"]]:
		var key: String = k[0]
		var on := Game.setting(key)
		var h := HBoxContainer.new()
		var l := _lbl(k[1], 22)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(_btn("On" if on else "Off", func():
			Game.s["settings"][key] = not Game.setting(key)
			_build(), U.AC if on else Color(1, 1, 1, 0.1), true, 110))
		v.add_child(h)
	v.add_child(_lbl("Updates", 22, U.GOLD, "display"))
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 12)
	var ul := _lbl("Version %s.  %s" % [Updater.version(), Updater.status_text()], 18, U.INK, "body", true)
	upd_lbl = ul
	uh.add_child(ul)
	if Updater.state in ["available", "downloading", "ready"]:
		upd_btn = _btn(Updater.button_text(), func(): Updater.download(), Color("6ad08a"), Updater.state != "downloading", 240)
		uh.add_child(upd_btn)
	else:
		uh.add_child(_btn("Check now", func(): Updater.check(), Color(1, 1, 1, 0.12), Updater.state != "checking", 170))
	v.add_child(uh)
	v.add_child(_lbl("Updates download inside the game, then Android asks you to install. The first time, Android may ask you to allow installs from Cinderveil: turn that on and go back. Your world is kept.", 16, U.MUT, "body", true))
	v.add_child(_lbl("How to play", 22, U.GOLD, "display"))
	v.add_child(_lbl("Drag on the left half of the screen to move. Hold the big button to fight creatures in reach, or mine the wall you're facing. The hand button uses your selected hotbar item: place it, eat it, or drink it. The footprints button dodges. You fight with one weapon at a time (a sword, a bow or a staff), and every creature is weak to one style and resists another: green damage numbers mean you hit its weakness. When you're next to a station, chest or the hearth, a gold button appears to open it.", 18, U.INK, "body", true))
	for t in D.TIPS:
		v.add_child(_lbl("•  " + t, 17, U.MUT, "body", true))
	v.add_child(_lbl("Danger zone", 22, U.BAD, "display"))
	var conf := {"n": 0}
	var nb := _btn("Start a new world", func():
		conf["n"] += 1
		if conf["n"] == 1:
			conf["b"].text = "Tap again to erase this world"
		else:
			Game.reset()
			get_tree().paused = false
			get_tree().reload_current_scene(), Color("ff5470", 0.5))
	conf["b"] = nb
	v.add_child(nb)
	v.add_child(_lbl("Cinderveil 1.0", 15, U.DIM))
	return _scroll(v)


# ---------------- dialogue & popups ----------------

func dialogue(who: String, text: String) -> void:
	_clear(dlg)
	dlg.visible = true
	_pause(true)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dlg.add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 120)
	m.add_theme_constant_override("margin_right", 120)
	m.add_theme_constant_override("margin_top", 60)
	m.add_theme_constant_override("margin_bottom", 40)
	dlg.add_child(m)
	var cc := CenterContainer.new()
	m.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", U.glass(28, 26, 0.95, Color(1, 0.7, 0.4, 0.35)))
	p.custom_minimum_size = Vector2(minf(900, dlg.size.x - 240), 0)
	cc.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	p.add_child(h)
	var face := TextureRect.new()
	face.texture = ART.tex("res://art/obj/wick.png")
	if face.texture == null:
		face.texture = U.icon("flame")
		face.modulate = Color("ffb04a")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(130, 130)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(face)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	v.add_child(_lbl(who, 26, Color("ffb04a"), "display"))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, minf(360, dlg.size.y - 280))
	var l := _lbl(text, 21, U.INK, "body", true)
	sc.add_child(l)
	v.add_child(sc)
	var ok := _btn("Continue", func():
		dlg.visible = false
		if not root.visible:
			_pause(false)
		if play:
			play._check_story(), U.GOLD)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.custom_minimum_size.x = 200
	v.add_child(ok)
	h.add_child(v)


func altar(a: Dictionary) -> void:
	var idx: int = a["idx"]
	var kills := Game.boss_kills(idx)
	var bid: String = D.BIOMES[idx]["boss"] if idx < 100 else ""
	var title := ""
	var text := ""
	if idx < 100:
		var bd: Dictionary = D.BOSSES[bid]
		title = bd["n"]
		if kills == 0:
			text = "%s sleeps here.\n\n\"%s\"\n\nWeak to %s, resists %s.\n\nWake it? Step out of the ring to give up the fight." % [bd["n"], bd["t"], D.STYLE_NAMES[bd["weak"]], D.STYLE_NAMES[bd["res"]]]
		else:
			text = "%s has been beaten %d times. Its echo can be woken again, stronger, for more loot." % [bd["n"], kills]
	else:
		title = "Echo Altar"
		text = "An echo of an old foe waits here. Echoes grow stronger every time you beat them, and drop better loot."
	_clear(dlg)
	dlg.visible = true
	_pause(true)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dlg.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dlg.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", U.glass(28, 26, 0.95, Color(1, 0.35, 0.4, 0.4)))
	p.custom_minimum_size = Vector2(640, 0)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(_lbl(title, 30, Color("ff6a7a"), "display"))
	v.add_child(_lbl(text, 20, U.INK, "body", true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(_btn("Not yet", func():
		dlg.visible = false
		_pause(false), Color(1, 1, 1, 0.1), true, 160))
	h.add_child(_btn("Wake it", func():
		dlg.visible = false
		_pause(false)
		play.wake_boss(a), Color("ff5a6a"), true, 180))
	v.add_child(h)
