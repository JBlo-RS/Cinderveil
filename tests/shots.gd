extends Node
## Windowed screenshot tour: title, hearth, deeper rings, menus, a boss.
## godot --path . res://tests/shots.tscn  -> build/shot_*.png

const D = preload("res://scripts/data.gd")
const PLAY = preload("res://scripts/play.gd")
const MAIN = preload("res://scripts/main.gd")

var play


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func snap(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	img.save_png("res://build/shot_%s.png" % name)
	print("shot ", name)


func go(cell: Vector2) -> void:
	var c0 := Vector2i(cell)
	play.world.block(c0.x, c0.y)
	var best := c0
	var found := false
	for r in 40:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if found or maxi(absi(dx), absi(dy)) != r:
					continue
				var c := c0 + Vector2i(dx, dy)
				if play.world.open_for_mobs(c.x, c.y) and play.world.open_for_mobs(c.x, c.y + 1) and play.world.open_for_mobs(c.x + 1, c.y):
					best = c
					found = true
	cell = Vector2(best)
	play.pp = cell * play.TS + Vector2(play.TS, play.TS) * 0.5
	play.mobs.clear()
	play._update_chunks(true)
	play._update_light(true)
	play.cam.position = play.pp
	play.cam.reset_smoothing()


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.no_save = true
	Game.new_game(4242)
	# show the update button as a phone would see it
	Updater.state = "available"
	Updater.latest = "1.8.0"
	var m := MAIN.new()
	add_child(m)
	await frames(30)
	await snap("title")
	Updater.state = "idle"
	m.queue_free()
	var cr := preload("res://scripts/creator.gd").new()
	add_child(cr)
	await frames(30)
	await snap("creator")
	cr._pick_bg("forager")
	cr._finish()
	cr.queue_free()
	await frames(2)
	Game.s["pending"] = []
	play = PLAY.new()
	add_child(play)
	await frames(20)
	var hc: Vector2i = play.tile_of(play.pp)
	var px := 2
	for st in ["workbench", "furnace", "anvil", "cookpot", "chest", "alchemy", "torch"]:
		play.world.set_block(hc.x + px, hc.y + 2, D.bid(st))
		px += 1
	play._update_chunks(true)
	await frames(6)
	await snap("hearth")
	var bk = Game.s["bosses"].duplicate()
	for i in 4:
		Game.s["bosses"][str(i)] = 1
	play.pp = Vector2(3.6, 3.4) * D.TS
	await frames(30)
	await snap("hearth_lit")
	for i in 7:
		Game.s["bosses"][str(i)] = 1
	play.pp = Vector2(0.6, 4.2) * D.TS
	await frames(30)
	await snap("hearth_whole")
	Game.s["bosses"] = bk
	# a rowboat on a little pond
	for yy in range(5, 10):
		for xx in range(5, 12):
			play.world.set_block(xx, yy, 0)
			play.world.set_ground(xx, yy, D.gid("water"))
	play.world.set_block(9, 8, D.bid("boat"))
	play.in_boat = true
	play.face = Vector2(1, 0)
	play.pp = Vector2(7.5, 6.5) * D.TS
	play._update_chunks(true)
	await frames(20)
	await snap("boat")
	play.in_boat = false
	# a bridge over the pond, farm animals and the trader
	for xx in range(12, 18):
		for yy in range(3, 12):
			play.world.set_block(xx, yy, 0)
	for xx in range(5, 12):
		play.world.set_ground(xx, 6, D.gid("bridge"))
	play.mobs.clear()
	for p in [[14.5, 9.5, "cow"], [16.0, 8.2, "cow"], [12.8, 10.2, "hen"], [13.6, 10.6, "hen"]]:
		play.mobs.append(play.make_mob(p[2], Vector2(p[0], p[1]) * D.TS, 0.0))
	Game.s["trader"]["left"] = 200.0
	Game.s["trader"]["x"] = 15.5 * D.TS
	Game.s["trader"]["y"] = 5.5 * D.TS
	var tr_rng := RandomNumberGenerator.new()
	tr_rng.seed = 11
	Game.s["trader"]["stock"] = Game.trader_stock(tr_rng)
	Game.s["trader"]["stock"].append({"id": "staff_4", "n": 1, "lv": 3, "price": 2400, "rare": true})
	play.world.set_block(13, 8, D.bid("lamp"))
	play.world.set_block(16, 10, D.bid("lamp"))
	play.pp = Vector2(9.5, 6.5) * D.TS
	play.face = Vector2(1, 0)
	play._update_chunks(true)
	await frames(20)
	await snap("bridge_farm")
	play.mobs.clear()
	Game.add_item("coin", 640)
	play.menu.open_tab("trade")
	await frames(10)
	await snap("trade")
	play.menu.close()
	Game.s["trader"]["left"] = 0.0
	# a chest with a few things in it
	var ch := Vector2i(3, 3)
	play.world.set_block(ch.x, ch.y, D.bid("chest"))
	var cinv := []
	cinv.resize(Game.CHEST)
	cinv[0] = {"id": "stone", "n": 48, "lv": 0}
	cinv[1] = {"id": "wood", "n": 20, "lv": 0}
	cinv[2] = {"id": "copper_ore", "n": 7, "lv": 0}
	play.world.meta[ch] = {"inv": cinv}
	for id in ["torch", "glowcap", "wood"]:
		Game.add_item(id, 9)
	play.menu.open_for("chest", ch)
	await frames(10)
	await snap("chest")
	# drag one stone from the chest into bag slot 10, using real touch events
	play.menu.move_amt = "one"
	play.menu._build()
	await frames(4)
	var from_b: Button = null
	var to_b: Button = null
	for b: Button in play.menu.root.find_children("*", "Button", true, false):
		if b.has_meta("arr"):
			if is_same(b.get_meta("arr"), cinv) and int(b.get_meta("i")) == 0:
				from_b = b
			if is_same(b.get_meta("arr"), Game.s["inv"]) and int(b.get_meta("i")) == 10:
				to_b = b
	var a: Vector2 = from_b.get_global_rect().get_center()
	var z: Vector2 = to_b.get_global_rect().get_center()
	var ev := InputEventScreenTouch.new()
	ev.pressed = true
	ev.position = a
	Input.parse_input_event(ev)
	await frames(2)
	for k in range(1, 11):
		var dv := InputEventScreenDrag.new()
		dv.position = a.lerp(z, k / 10.0)
		dv.relative = (z - a) / 10.0
		Input.parse_input_event(dv)
		await frames(1)
	await snap("chest_drag")
	var up := InputEventScreenTouch.new()
	up.pressed = false
	up.position = z
	Input.parse_input_event(up)
	await frames(4)
	var got = Game.s["inv"][10]
	print("DND ", "OK" if got != null and got["id"] == "stone" and int(got["n"]) == 1 and int(cinv[0]["n"]) == 47 else "FAILED %s %s" % [got, cinv[0]])
	play.menu.move_amt = "all"
	play.menu.close()
	play.menu.open_tab("bag")
	await frames(10)
	await snap("bag")
	play.menu.close()
	# a mage in robes: the stat panel shows how often each style lands
	var keep_eq: Dictionary = Game.s["eq"].duplicate()
	for sl in D.ARMOUR_SLOTS:
		Game.s["eq"][sl] = {"id": "robe_%s_3" % sl, "n": 1, "lv": 0}
	Game.s["eq"]["sword"] = null
	Game.s["eq"]["ranged"] = {"id": "staff_3", "n": 1, "lv": 0}
	Game.changed.emit()
	play.menu.open_tab("bag")
	await frames(10)
	await snap("bag_robes")
	var ri := Game.EQ_SLOTS.find("chest")
	play.menu.sel = -100 - ri
	play.menu._build()
	await frames(6)
	await snap("robe_info")
	play.menu.close()
	Game.s["eq"] = keep_eq
	Game.changed.emit()
	play.pp = Vector2(0.5, 2.6) * D.TS
	await frames(10)
	# give some kit so the HUD has things in it
	for id in ["copper_pick" if Game.D.ITEMS.has("copper_pick") else "pick_1", "sword_1", "ranged_1", "helm_1", "lantern_1"]:
		if Game.D.ITEMS.has(id):
			Game.add_item(id, 1)
	for id in ["torch", "workbench", "glowcap", "bomb", "bronze_bar", "wood", "stone"]:
		if Game.D.ITEMS.has(id):
			Game.add_item(id, 12)
	var spots := {"moss": Vector2(105, 8), "ashen": Vector2(0, 190), "glass": Vector2(-285, 0), "rime": Vector2(0, -505), "veil": Vector2(450, 450)}
	for k in spots:
		go(spots[k])
		await frames(4)
		for i in 5:
			var at: Vector2 = play._free_spot_near(play.pp, 2.0, 4.5)
			if at == Vector2.ZERO:
				continue
			var ring: float = play.ring_power(play.tile_of(at))
			var B: Dictionary = Game.D.BIOMES[mini(int(ring), Game.D.BIOMES.size() - 1)]
			play.mobs.append(play.make_mob(B["enemies"][i % 3], at, ring))
		print(k, " spawned ", play.mobs.size())
		play.iframe = 99.0
		for i in 12:
			play._process(0.03)
		var info := []
		for mb in play.mobs:
			info.append([mb.id, snappedf((mb.p - play.pp).length() / play.TS, 0.1), mb.hidden])
		print(k, " mobs ", info)
		await snap(k)
	# fishing with a familiar out
	go(Vector2(-285, 0))
	var c0: Vector2i = play.tile_of(play.pp)
	for dy in range(-1, 3):
		for dx in range(2, 6):
			play.world.set_block(c0.x + dx, c0.y + dy, 0)
			play.world.set_ground(c0.x + dx, c0.y + dy, Game.D.gid("water"))
	play._update_chunks(true)
	play._update_light(true)
	Game.s["inv"][0] = {"id": "rod_2", "n": 1, "lv": 0}
	Game.s["inv"][1] = {"id": "tome_1", "n": 1, "lv": 0}
	Game.s["inv"][2] = {"id": "fish_glass_perch", "n": 3, "lv": 0}
	Game.s["inv"][3] = {"id": "fire_flask", "n": 5, "lv": 0}
	Game.s["sel"] = 0
	play.face = Vector2.RIGHT
	play.mana = 100.0
	play._summon(Game.item("tome_1"))
	play._start_fish(Game.item("rod_2"))
	play.fish["st"] = "bite"
	play._fish_tap()
	play.fish["hits"] = 1
	play.fish["n"] = 0.3
	for i in 30:
		play._minions(0.03, Game.stats())
	await frames(4)
	await snap("fishing")
	play.fish = {}
	var A: Dictionary = play.world.arenas[2]
	go(Vector2(A["c"]) + Vector2(0, 4))
	play.wake_boss(A)
	for i in 50:
		play._process(0.03)
	await snap("boss")
	go(Vector2(0, 3))
	await frames(5)
	for skn in [["mining", 38], ["melee", 14], ["vitality", 9], ["crafting", 6], ["explorer", 11]]:
		Game.s["sk"][skn[0]]["lv"] = skn[1]
		Game.s["sk"][skn[0]]["xp"] = Game.xp_need(skn[1]) * 0.6
	Game.s["sk"]["mining"]["t"] = [5, 0, 1, 0, 0, 0, 0, 0]
	Game._dirty = true
	play.menu.sk_sel = "magic"
	Game.s["sk"]["magic"]["lv"] = 27
	Game.s["sk"]["magic"]["t"] = [5, 3, 0, 0, 0, 0, 0, 0]
	play.menu.tal_sel = 1
	for t in ["bag", "craft", "hearth", "skills", "journal", "map"]:
		play.menu.open_tab(t)
		await frames(6)
		await snap("menu_" + t)
	Game.add_item("sword_1", 1)
	for ii in Game.INV:
		var x = Game.s["inv"][ii]
		if x != null and x["id"] == "sword_1":
			Game.equip(ii)
			break
	Game.add_item("bronze_bar", 30)
	Game.add_item("iron_bar", 12)
	play.menu.open_tab("craft", {"station": "anvil"})
	await frames(6)
	await snap("menu_anvil")
	Game.add_item("legs_1", 1)
	Game.add_item("shield_1", 1)
	Game.add_item("chest_1", 1)
	for ii in Game.INV:
		var x = Game.s["inv"][ii]
		if x != null and x["id"] in ["legs_1", "shield_1", "chest_1", "helm_1"]:
			Game.equip(ii)
	play.menu.open_tab("bag")
	await frames(6)
	await snap("menu_bag_gear")
	get_window().size = Vector2i(1600, 1000)
	play.menu.open_tab("craft", {"station": "anvil"})
	await frames(8)
	await snap("menu_anvil_tablet")
	get_window().size = Vector2i(1280, 720)
	play.menu.open_tab("craft", {"station": "anvil"})
	await frames(6)
	for r in D.RECIPES:
		if r["out"] == "sword_2":
			play.menu.item_popup("sword_2", null, r)
	await frames(6)
	await snap("popup_sword")
	play.menu.item_popup("tonic_1")
	await frames(6)
	await snap("popup_tonic")
	play.menu.dlg.visible = false
	play.menu.close()
	get_window().size = Vector2i(1280, 720)
	await frames(8)
	await snap("hud_wide")
	print("SHOTS DONE")
	get_tree().quit()
