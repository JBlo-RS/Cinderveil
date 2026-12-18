extends Node
## Title screen, then the game.

const U = preload("res://scripts/util.gd")
const ART = preload("res://scripts/art.gd")
const PLAY = preload("res://scripts/play.gd")
const CREATOR = preload("res://scripts/creator.gd")

var title: Control
var t := 0.0
var embers: Array = []


func _ready() -> void:
	get_tree().paused = false
	_title()


func _title() -> void:
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.draw.connect(_draw_title)
	add_child(title)
	for i in 70:
		embers.append([randf(), randf(), randf_range(0.02, 0.08), randf_range(1.5, 4.0), randf()])
	var v := VBoxContainer.new()
	v.anchor_left = 0.5
	v.anchor_right = 0.5
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.offset_left = -160.0
	v.offset_right = 160.0
	v.offset_top = -210.0
	v.offset_bottom = -80.0
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	v.add_theme_constant_override("separation", 12)
	title.add_child(v)
	var has_save := float(Game.s.get("time", 0.0)) > 5.0
	var b := _button("Continue" if has_save else "Begin", Color("ffb04a"))
	b.pressed.connect(_start if has_save or not Game.s.get("look", {}).is_empty() else _create)
	v.add_child(b)
	var l := Label.new()
	l.text = "Time played: %s" % U.fmt_time(float(Game.s["time"])) if has_save else "A new world awaits"
	l.add_theme_font_override("font", U.font("body"))
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", U.MUT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	# update notice, bottom right
	var up := VBoxContainer.new()
	up.anchor_left = 1.0
	up.anchor_right = 1.0
	# keep clear of rounded corners and camera cut-outs, and grow leftwards so long
	# text never pushes the button off the screen
	var inset: float = 28.0 + U.safe_lr(title).y
	up.offset_left = -360.0 - inset
	up.offset_right = -inset
	up.anchor_top = 1.0
	up.anchor_bottom = 1.0
	up.offset_bottom = -24.0
	up.offset_top = -24.0
	up.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	up.grow_vertical = Control.GROW_DIRECTION_BEGIN
	up.alignment = BoxContainer.ALIGNMENT_END
	title.add_child(up)
	var vl := Label.new()
	vl.add_theme_font_override("font", U.font("body"))
	vl.add_theme_font_size_override("font_size", 16)
	vl.add_theme_color_override("font_color", U.DIM)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	up.add_child(vl)
	var ub := _button("Update", Color("6ad08a"))
	ub.custom_minimum_size = Vector2(360, 60)
	ub.add_theme_font_size_override("font_size", 24)
	ub.clip_text = true
	ub.visible = false
	ub.pressed.connect(func(): Updater.download())
	up.add_child(ub)
	var show := func():
		vl.text = "Version %s" % Updater.version()
		if Updater.state in ["available", "downloading", "ready"]:
			vl.text = "Version %s is out! You have %s." % [Updater.latest, Updater.version()]
			if Updater.error != "":
				vl.text = Updater.error
			ub.text = Updater.button_text()
			ub.disabled = Updater.state == "downloading"
		ub.visible = Updater.state in ["available", "downloading", "ready"]
	Updater.changed.connect(func():
		if is_instance_valid(ub):
			show.call())
	Updater.progress.connect(func(_f: float):
		if is_instance_valid(ub):
			ub.text = Updater.button_text())
	show.call()
	if Updater.state == "idle" and DisplayServer.get_name() != "headless":
		Updater.check()


func _button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 74)
	b.add_theme_font_override("font", U.font("display"))
	b.add_theme_font_size_override("font_size", 37)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color("1a0f06"))
	b.add_theme_stylebox_override("normal", U.grad_box(col, col.lightened(0.25), 36))
	b.add_theme_stylebox_override("hover", U.grad_box(col.lightened(0.08), col.lightened(0.3), 36))
	b.add_theme_stylebox_override("pressed", U.grad_box(col.darkened(0.1), col, 36))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _create() -> void:
	Sfx.play("click")
	title.queue_free()
	title = null
	var c := CREATOR.new()
	add_child(c)
	c.done.connect(func():
		c.queue_free()
		Sfx.play("teleport")
		add_child(PLAY.new()))


func _start() -> void:
	Sfx.play("teleport")
	title.queue_free()
	title = null
	var p := PLAY.new()
	add_child(p)


func _process(dt: float) -> void:
	t += dt
	if title:
		title.queue_redraw()


func _draw_title() -> void:
	var sz := title.size
	title.draw_rect(Rect2(Vector2.ZERO, sz), Color("080608"))
	var g := ART.glow()
	var c := Vector2(sz.x * 0.5, sz.y * 0.5)
	var pulse := 1.0 + sin(t * 1.7) * 0.04 + sin(t * 5.3) * 0.015
	title.draw_texture_rect(g, Rect2(c - Vector2(520, 520) * pulse, Vector2(1040, 1040) * pulse), false, Color(1.0, 0.45, 0.15, 0.35))
	title.draw_texture_rect(g, Rect2(c - Vector2(220, 220) * pulse, Vector2(440, 440) * pulse), false, Color(1.0, 0.7, 0.35, 0.45))
	var k := 2.0 if sz.y < 900.0 else 3.0
	ART.draw_hearth(title, Vector2(sz.x * 0.5, sz.y * 0.655), k, t, 7, true)
	for e in embers:
		var y: float = fmod(e[1] - t * e[2] + 1.0, 1.0)
		var x: float = e[0] + sin(t * 0.7 + e[4] * 9.0) * 0.02
		var a := clampf((1.0 - y) * 1.2, 0.0, 1.0) * (0.5 + 0.5 * sin(t * 3.0 + e[4] * 20.0))
		var es := 3.0 if e[3] < 2.8 else 6.0
		title.draw_rect(Rect2((Vector2(x * sz.x, y * sz.y) / 3.0).round() * 3.0, Vector2(es, es)), Color(1.0, 0.6, 0.25, a))
	var f := U.font("display")
	U.text_c(title, f, "CINDERVEIL", Vector2(sz.x * 0.5, sz.y * 0.16), 112, Color("ffe2c0"), 18, Color(0.25, 0.08, 0.0, 0.9))
	U.text_c(title, U.font("body"), "Relight the hearth. Reclaim the dark.", Vector2(sz.x * 0.5, sz.y * 0.16 + 66), 24, Color(1.0, 0.75, 0.5, 0.85))
