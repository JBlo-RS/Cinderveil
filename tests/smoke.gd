extends Node
## Plays the game headless: walks, mines, fights, crafts, opens every menu,
## wakes and beats every boss, saves and loads. Prints SMOKE DONE, failures: N.

const ART = preload("res://scripts/art.gd")
const D = preload("res://scripts/data.gd")
const PLAY = preload("res://scripts/play.gd")

var fails := 0
var play


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	Game.no_save = true
	Game.new_game(4242)
	Game.s["pending"] = []
	play = PLAY.new()
	add_child(play)
	await frames(5)
	check(play.views.size() > 0, "chunks drawn")
	# data sanity
	for r in D.RECIPES:
		check(D.ITEMS.has(r["out"]), "recipe output exists: " + r["out"])
		for k in r["cost"]:
			check(D.ITEMS.has(k), "recipe cost item exists: " + k)
	for b in D.BIOMES:
		for e in b["enemies"]:
			check(D.ENEMIES.has(e), "enemy exists " + e)
		if b["boss"] != "echo":
			check(D.BOSSES.has(b["boss"]), "boss exists " + b["boss"])
		check(D.ITEMS.has(b["food"]) and D.ITEMS.has(b["mat"]) and D.ITEMS.has(b["gem"]), "biome items " + b["id"])
	for k in D.BOSSES:
		check(D.ITEMS.has(D.BOSSES[k]["unique"]), "unique exists " + k)
	# walk and mine for a while in every direction
	var t0 := Time.get_ticks_msec()
	var mined0 := Game.st("mined")
	for dir in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		play.move = dir
		play.action_held = true
		for k in 400:
			play._process(0.03)
		await frames(2)
	play.move = Vector2.ZERO
	play.action_held = false
	print("deaths during walk: ", Game.st("deaths"), " kills: ", Game.st("kills"))
	play.mobs.clear()
	play.dead_t = 0.0
	play.hp = 100.0
	var ms := Time.get_ticks_msec() - t0
	print("walk+mine 360 frames: %d ms, mined %d" % [ms, int(Game.st("mined") - mined0)])
	check(Game.st("mined") > mined0, "mined something")
	# light timing
	var lt := Time.get_ticks_msec()
	for i in 10:
		play._update_light(true)
	print("light update avg: %.1f ms" % ((Time.get_ticks_msec() - lt) / 10.0))
	var ft := Time.get_ticks_msec()
	for i in 10:
		play._build_flow(play.tile_of(play.pp) + Vector2i(i, 0))
	print("flow update avg: %.1f ms" % ((Time.get_ticks_msec() - ft) / 10.0))
	# crafting chain
	Game.add_item("wood", 200)
	Game.add_item("fiber", 100)
	Game.add_item("stone", 300)
	Game.add_item("copper_ore", 100)
	Game.add_item("tin_ore", 100)
	var r_bench := _recipe("workbench")
	check(Game.craft(r_bench) == 1, "craft workbench")
	# place it
	Game.s["inv"][0] = {"id": "workbench", "n": 1, "lv": 0}
	Game.s["sel"] = 0
	play.pp = Vector2(0.5, 3.5) * D.TS
	play.face = Vector2.RIGHT
	play._aim()
	play.use_item()
	await frames(2)
	var near: Dictionary = play.menu.near_stations()
	check(near.has("workbench"), "workbench placed nearby")
	check(Game.craft(_recipe("furnace")) == 1, "craft furnace")
	check(Game.craft(_recipe("bronze_bar"), 20) == 20, "smelt bronze from copper and tin")
	check(_recipe("bronze_bar")["cost"] == {"copper_ore": 1, "tin_ore": 1} and Game.count("copper_ore") < 100, "bronze uses one copper and one tin per bar")
	Game.add_item("iron_ore", 3)
	check(Game.craft(_recipe("steel_bar")) == 0, "no steel without coal")
	Game.add_item("coal", 2)
	check(Game.craft(_recipe("steel_bar")) == 1 and Game.count("coal") <= 2, "steel from iron ore and coal")
	check(_recipe("mithril_bar")["cost"].get("coal", 0) == 2, "mithril needs two coal")
	check(Game.item("adamant_bar") != null and Game.item("chest_6")["n"] == "Adamant Chestplate", "metal names follow the new ladder")
	var o2 := 0
	var wc: Vector2i = play.tile_of(play.pp)
	for yy in range(-60, 60):
		for xx in range(-60, 60):
			if Game.world.block(wc.x + xx, wc.y + yy) == D.bid("o2_0"):
				o2 += 1
	check(o2 > 0, "tin veins near the start (%d)" % o2)
	check(Game._norm({"id": "emberite_bar", "n": 3})["id"] == "steel_bar", "old saves get the new metal names")
	check(Game.craft(_recipe("anvil")) == 1, "craft anvil")
	check(Game.craft(_recipe("sword_1")) == 1, "craft copper sword")
	var i := _find("sword_1")
	Game.equip(i)
	check(Game.s["eq"]["sword"]["id"] == "sword_1", "equip sword")
	# the great hearth stands on a 5x2 dais you can't walk through
	check(Game.world.solid(-2, 1) and Game.world.solid(2, 0) and not Game.world.solid(0, 2), "hearth dais is solid, the spawn row is clear")
	check(D.BLOCKS[Game.world.block(1, 1)]["kind"] == "hearth", "the dais counts as the hearth")
	# one weapon at a time
	Game.add_item("staff_1", 1)
	Game.equip(_find("staff_1"))
	check(Game.s["eq"].get("sword") == null and Game.s["eq"]["ranged"]["id"] == "staff_1", "a staff replaces the sword")
	check(_find("sword_1") >= 0, "the sword goes back to the bag")
	check(Game.weapon_style() == "magic", "staff fights with magic")
	Game.equip(_find("sword_1"))
	check(Game.s["eq"].get("ranged") == null and Game.weapon_style() == "melee", "the sword replaces the staff")
	for eid in D.ENEMIES:
		check(D.ENEMIES[eid].has("weak") and D.ENEMIES[eid]["weak"] != D.ENEMIES[eid]["res"], "weakness set for " + eid)
	for bid in D.BOSSES:
		check(D.BOSSES[bid]["res"] != "" and D.BOSSES[bid]["weak"] != D.BOSSES[bid]["res"], "boss weakness set for " + bid)
	var tm = play.make_mob("crawler", play.pp + Vector2(200, 0), 0.0)
	play.mobs.append(tm)
	play.sure_hit = true
	var st0 := Game.stats()
	var h0: float = tm.hp
	play._hit_mob(tm, 10.0, {"crit": 0.0, "critd": 0.0, "maxhp": st0["maxhp"], "poison": 0.0, "burn": 0.0, "freeze": 0.0, "chain": 0.0}, Vector2.ZERO, "magic")
	var dm: float = h0 - tm.hp
	h0 = tm.hp
	play._hit_mob(tm, 10.0, {"crit": 0.0, "critd": 0.0, "maxhp": st0["maxhp"], "poison": 0.0, "burn": 0.0, "freeze": 0.0, "chain": 0.0}, Vector2.ZERO, "ranged")
	var dr: float = h0 - tm.hp
	check(dm > 13.0 and dr < 6.0, "weakness x1.5 and resist x0.5 (%.1f / %.1f)" % [dm, dr])
	play.sure_hit = false
	play.mobs.erase(tm)
	check(Game.craft(_recipe("pick_1")) == 0, "copper pick locked before first boss")
	# upgrades
	Game.add_item("bronze_bar", 50)
	check(Game.upgrade("sword"), "upgrade sword")
	check(int(Game.s["eq"]["sword"]["lv"]) == 1, "sword level 1")
	# every menu tab
	for t in ["bag", "craft", "hearth", "skills", "journal", "map", "settings"]:
		play.menu.open_tab(t)
		await frames(2)
		check(play.menu.body.get_child_count() > 0, "tab builds " + t)
	play.menu.open_tab("bag", {"chest": Vector2i(3, 3)})
	await frames(2)
	play.menu.close()
	# stations only show their own recipes
	play.menu.open_tab("craft", {"station": "furnace"})
	await frames(2)
	var ftxt := _texts(play.menu.body)
	check("Bronze Bar" in ftxt and not "Bronze Sword" in ftxt, "furnace shows only furnace recipes")
	# recipe cards are all the same size and fill the width
	play.menu.open_tab("craft", {"station": "anvil"})
	await frames(4)
	var grids: Array = play.menu.body.find_children("*", "GridContainer", true, false)
	var sizes := {}
	var cols := 0
	for gg in grids:
		cols = maxi(cols, gg.columns)
		for cd in gg.get_children():
			sizes[Vector2i(cd.size)] = true
	var hs := {}
	var wmin := 99999
	var wmax := 0
	for sz: Vector2i in sizes:
		hs[sz.y] = true
		wmin = mini(wmin, sz.x)
		wmax = maxi(wmax, sz.x)
	check(grids.size() > 0 and hs.size() == 1 and wmax - wmin <= 8, "anvil recipe cards are one size %s" % str(sizes.keys()))
	check(cols >= 3, "recipe grid uses several columns (%d)" % cols)
	play.menu.open_tab("craft")
	await frames(2)
	var htxt := _texts(play.menu.body)
	check("Workbench" in htxt and not "Bronze Bar" in htxt, "craft tab shows hand recipes only")
	# every item has an info card
	var bad := 0
	for id in D.ITEMS:
		var rr = _recipe(id)
		play.menu.item_popup(id, null, rr if not rr.is_empty() else null)
		if play.menu.dlg.get_child_count() == 0 or _texts(play.menu.dlg).length() < 10:
			bad += 1
	check(bad == 0, "info card for every item (%d bad)" % bad)
	play.menu.dlg.visible = false
	play.menu.close()
	await frames(2)
	# treasure chests open like chests, and break into loot plus a chest
	var cc := Vector2i(6, -4)
	Game.world.set_block(cc.x, cc.y, D.bid("cache"))
	Game.world.meta.erase(cc)
	play.menu.open_for("cache", cc)
	await frames(2)
	var cinv: Array = Game.world.meta.get(cc, {}).get("inv", [])
	var filled := 0
	for x in cinv:
		if x != null:
			filled += 1
	check(filled >= 2, "treasure chest opens with loot inside")
	play.menu.close()
	play.drops.clear()
	play._break(cc, D.BLOCKS[D.bid("cache")])
	var got_chest := false
	var dn := 0
	for dd in play.drops:
		dn += 1
		if dd.id == "chest":
			got_chest = true
	check(got_chest and dn == filled + 1, "breaking it drops the contents and the chest")
	play.drops.clear()
	await frames(2)
	check(not get_tree().paused, "unpaused after closing menu")
	# every item has a picture
	var noart := 0
	for id in D.ITEMS:
		if ART.item(id) == null:
			noart += 1
			print("no picture: ", id)
	check(noart == 0, "every item has a picture")
	# leg and shield slots
	Game.s["inv"][Game.HOT] = {"id": "legs_2", "n": 1, "lv": 0}
	var a0: float = Game.stats()["armor"]
	Game.equip(Game.HOT)
	check(Game.s["eq"].get("legs") != null and float(Game.stats()["armor"]) > a0, "platelegs go in the leg slot and add armour")
	Game.s["inv"][Game.HOT] = {"id": "shield_2", "n": 1, "lv": 0}
	Game.equip(Game.HOT)
	check(Game.s["eq"].get("shield") != null, "shield goes in the shield slot")
	play.menu.open_tab("bag")
	await frames(2)
	play.menu.close()
	# creatures only notice you up close
	play.mobs.clear()
	play.dead_t = 0.0
	var sbase: Vector2i = play.tile_of(play.pp)
	for yy in range(-3, 4):
		for xx in range(-12, 13):
			Game.world.set_block(sbase.x + xx, sbase.y + yy, D.bid("air"))
	await frames(2)
	var fmob = play.make_mob("grub", play.pp + Vector2(play.TS * 10.0, 0), 0.0)
	play.mobs.append(fmob)
	for k in 60:
		play._mobs(0.05)
	check(not fmob.aggro and (fmob.p - play.pp).length() > play.TS * 7.5, "a creature 10 tiles away doesn't come for you")
	var nmob = play.make_mob("grub", play.pp + Vector2(play.TS * 2.0, 0), 0.0)
	play.mobs.append(nmob)
	play._mobs(0.05)
	check(nmob.aggro, "a creature 2 tiles away notices you")
	play.mobs.clear()
	# no hitting through two walls that meet at a corner
	var wbk := D.bid("wall_brick")
	Game.world.set_block(sbase.x + 1, sbase.y, wbk)
	Game.world.set_block(sbase.x, sbase.y + 1, wbk)
	var la: Vector2 = (Vector2(sbase) + Vector2(0.5, 0.5)) * play.TS
	var lb: Vector2 = (Vector2(sbase) + Vector2(1.5, 1.5)) * play.TS
	check(not play._los(la, lb), "no line of sight through a diagonal wall gap")
	Game.world.set_block(sbase.x + 1, sbase.y, D.bid("air"))
	check(play._los(la, lb), "line of sight once the corner is open")
	Game.world.set_block(sbase.x, sbase.y + 1, D.bid("air"))
	check(Updater.newer("1.10.0", "1.9.2") and not Updater.newer("1.6.0", "1.6.0") and not Updater.newer("1.5.9", "1.6.0"), "version compare")
	# food + potion
	play.mobs.clear()
	play.dead_t = 0.0
	play.hp = 10.0
	Game.s["inv"][1] = {"id": "glow_soup", "n": 2, "lv": 0}
	Game.s["sel"] = 1
	play.use_item()
	check(play.hp > 10.0, "food heals")
	check(not Game.s["buff"].is_empty(), "meal buff")
	# spawn creatures and fight
	play.teleport(Vector2(0.5, 3.5) * D.TS)
	for k in D.ENEMIES:
		var m = play.make_mob(k, play.pp + Vector2(D.TS * 3, 0), 0.0)
		play.mobs.append(m)
	play.action_held = true
	for k in 600:
		play._process(0.03)
	await frames(2)
	play.action_held = false
	check(Game.st("kills") > 0, "killed creatures")
	play.mobs.clear()
	play.iframe = 0.0
	# bosses
	Game.add_item("pick_8", 1)
	var hp_ok := true
	for a in Game.world.arenas:
		if a["idx"] >= 100 and a["idx"] > 101:
			continue
		play.teleport((Vector2(a["c"]) + Vector2(0.5, 3.5)) * D.TS)
		play.wake_boss(a)
		await frames(2)
		check(play.boss != null, "boss woke " + str(a["idx"]))
		play.hp = 1e9
		for f in 300:
			play.iframe = 99.0
			play._process(0.03)
		await frames(1)
		if play.boss == null:
			print("boss gone early idx=", a["idx"], " dead_t=", play.dead_t, " pp=", play.pp / D.TS, " c=", a["c"])
		if play.boss:
			play.boss.hp = 1.0
			play._hit_mob(play.boss, 100.0, Game.stats(), Vector2.RIGHT, "blast")
		await frames(3)
		check(play.boss == null, "boss defeated " + str(a["idx"]))
		check(Game.boss_kills(a["idx"]) > 0, "boss kill counted " + str(a["idx"]))
	check(Game.hearth_level() == 7, "hearth level 7, got %d" % Game.hearth_level())
	Game.add_item("wood", 20)
	check(Game.craft(_recipe("pick_1")) == 1, "bronze pick unlocked")
	# requests
	var q: Dictionary = Game.s["quests"][0]
	q["have"] = q["n"]
	if q["t"] == "have":
		Game.add_item(q["target"], int(q["n"]))
	check(Game.claim_quest(0), "claim request")
	# save / load round trip
	play.hp = 50.0
	Game.no_save = false
	var path := Game.SAVE
	var had := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_string(path) if had else ""
	# hunger, food and backgrounds
	check(Game.food_value("glowcap") > 0.0 and Game.food_value("glow_soup") > Game.food_value("glowcap"), "meals fill more than raw food")
	Game.s["bg"] = "warden"
	Game._dirty = true
	check(float(Game.stats()["maxhp"]) >= 120.0, "warden background adds health")
	Game.s["look"] = {"hair": 2, "skin": "8a5434", "hc": "b8342c", "shirt": "4a8a3c", "pants": "3a3a44"}
	check(ART.player(Game.s["look"], "side", 2) != null, "player sprite composites")
	# skills and talents
	check(D.SKILLS.size() == 12, "twelve skills")
	for sk in D.SKILLS:
		check(sk["t"].size() == 8, sk["id"] + " has eight talents")
	Game.s["sk"]["mining"]["lv"] = 0
	Game.s["sk"]["mining"]["xp"] = 0.0
	Game.add_xp("mining", 100000.0)
	check(int(Game.s["sk"]["mining"]["lv"]) == D.SKILL_CAP, "skills stop at the cap")
	check(Game.talent_points("mining") == 25, "25 talent points at the cap")
	check(not Game.learn_talent("mining", 3), "locked talent refuses")
	var mp0: float = Game.stats()["mine"]
	for _n in 5:
		Game.learn_talent("mining", 0)
	check(Game.talent_rank("mining", 0) == 5 and float(Game.stats()["mine"]) > mp0, "deep cuts raises mining power")
	check(Game.talent_open("mining", 1) and Game.talent_open("mining", 2) and not Game.talent_open("mining", 3), "tier 2 opens after tier 1")
	Game.learn_talent("mining", 2)
	check(Game.talent_points("mining") == 19, "points spent")
	Game.reset_talents("mining")
	check(Game.talent_points("mining") == 25, "reset refunds points")
	Game.s["sk"]["crafting"]["lv"] = 0
	Game.s["sk"]["crafting"]["xp"] = 0.0
	Game.add_item("wood", 40)
	Game.add_item("stone", 40)
	for r in D.RECIPES:
		if Game.recipe_ok(r) and r["st"] != "cookpot":
			Game.craft(r)
			break
	check(float(Game.s["sk"]["crafting"]["xp"]) > 0.0 or int(Game.s["sk"]["crafting"]["lv"]) > 0, "crafting gives crafting xp")
	Game.s["sk"]["mining"]["t"] = [0, 0, 0, 0, 0, 0, 0, 0]
	Game._dirty = true
	# magic, familiars, bombs, fishing
	check(Game.item("staff_3").get("magic", false) and Game.eq_slot_for("staff_3") == "ranged", "staffs go in the weapon slot")
	check(float(Game.stats()["maxmana"]) >= 100.0 and float(Game.stats()["manareg"]) > 0.0, "mana stats")
	for f in D.FISH:
		for fi in f:
			check(Game.item(fi[0]).get("fish", false) and ART.item(fi[0]) != null, fi[0] + " exists with art")
	for id in ["rod_1", "rod_5", "tome_1", "tome_4", "staff_1", "staff_8", "blast_charge", "fire_flask", "fish_skewer"]:
		check(ART.item(id) != null, id + " has art")
	check(ART.minion(Color.RED) != null, "familiar sprite")
	# boats: water needs one, and a boat can't leave the water
	var boat_c := Vector2i(40, 40)
	var boat_g := D.gid("water")
	var boat_old: Array = []
	for bdx in range(0, 4):
		var boat_cell := boat_c + Vector2i(bdx, 0)
		boat_old.append([boat_cell, play.world.ground(boat_cell.x, boat_cell.y), play.world.block(boat_cell.x, boat_cell.y)])
		play.world.set_block(boat_cell.x, boat_cell.y, 0)
		play.world.set_ground(boat_cell.x, boat_cell.y, boat_g if bdx >= 2 else D.gid("floor_planks"))
	play.in_boat = false
	check(play._blocked(boat_c.x + 2, boat_c.y, true) and not play._blocked(boat_c.x, boat_c.y, true), "water blocks you without a boat")
	play.in_boat = true
	check(not play._blocked(boat_c.x + 2, boat_c.y, true) and play._blocked(boat_c.x, boat_c.y, true), "a boat stays on the water")
	play.in_boat = false
	check(ART.obj("boat", 0, 0) != null and Game.item("boat")["k"] == "place", "rowboat item and art")
	for bog in boat_old:
		play.world.set_ground(bog[0].x, bog[0].y, bog[1])
		play.world.set_block(bog[0].x, bog[0].y, bog[2])
	# moving items: part of a stack, swapping, sorting
	var ta: Array = []
	ta.resize(6)
	var tb: Array = []
	tb.resize(6)
	ta[0] = {"id": "stone", "n": 10, "lv": 0}
	ta[1] = {"id": "wood", "n": 3, "lv": 0}
	Game.transfer(ta, 0, tb, 2, 1)
	check(int(ta[0]["n"]) == 9 and tb[2]["id"] == "stone" and int(tb[2]["n"]) == 1, "move a single item")
	Game.transfer(ta, 0, tb, 2, 9)
	check(ta[0] == null and int(tb[2]["n"]) == 10, "a stack merges onto its own kind")
	Game.transfer(ta, 1, tb, 2, 3)
	check(ta[1]["id"] == "stone" and tb[2]["id"] == "wood", "different stacks swap")
	Game.move_some(tb, 2, ta, 1)
	check(int(tb[2]["n"]) == 2, "move_some moves just one")
	tb[5] = {"id": "stone", "n": 4, "lv": 0}
	tb[0] = {"id": "pick_1", "n": 1, "lv": 0}
	Game.sort_items(tb)
	check(tb[0]["id"] == "pick_1" and tb[1] != null and tb[3] == null, "sort packs items to the front")
	# can't place a block on a cell the player's body overlaps
	play.pp = Vector2(0.5, 3.5) * D.TS + Vector2(D.TS * 0.4, 0)
	check(play._touches_player(Vector2i(1, 3)) and not play._touches_player(Vector2i(3, 3)), "placement avoids the player's body")
	# 1.9: every item exists and has art, coal is one item
	var missing := []
	for id in D.ITEMS:
		if ART.item(id) == null:
			missing.append(id)
	check(missing.is_empty(), "every item has art " + str(missing.slice(0, 8)))
	check(D.ring_ore(0) == "copper_ore" and D.ITEMS.has(D.ring_bar(7)), "ring ores and bars are real items")
	var mobs_missing := []
	for id in D.ENEMIES:
		if ART.mob(id) == null:
			mobs_missing.append(id)
	check(mobs_missing.is_empty() and ART.mob("merchant") != null, "every creature has art " + str(mobs_missing))
	# combat styles: plate ruins magic accuracy, robes help it
	var st_eq: Dictionary = Game.s["eq"].duplicate()
	for sl in Game.EQ_SLOTS:
		Game.s["eq"][sl] = null
	Game.changed.emit()
	var bare := Game.hit_chance("magic", 2)
	for sl in D.ARMOUR_SLOTS:
		Game.s["eq"][sl] = {"id": "%s_3" % sl, "n": 1, "lv": 0}
	Game.changed.emit()
	var plate_mag := Game.hit_chance("magic", 2)
	var plate_mel := Game.hit_chance("melee", 2)
	for sl in D.ARMOUR_SLOTS:
		Game.s["eq"][sl] = {"id": "robe_%s_3" % sl, "n": 1, "lv": 0}
	Game.changed.emit()
	var robe_mag := Game.hit_chance("magic", 2)
	check(plate_mag < 0.4 and plate_mel > bare and robe_mag > bare, "plate ruins magic, robes help it (%.2f %.2f %.2f)" % [plate_mag, bare, robe_mag])
	check(Game.upgrade_cost(Game.s["eq"]["chest"]).has("cloth"), "robes upgrade with cloth")
	Game.s["eq"]["chest"] = {"id": "hide_chest_2", "n": 1, "lv": 0}
	check(Game.upgrade_cost(Game.s["eq"]["chest"]).has("snakeskin"), "leather upgrades with its hide")
	Game.s["eq"] = st_eq
	Game.changed.emit()
	check(_recipe("robe_chest_1").get("st", "") == "tailor" and _recipe("hide_helm_1")["cost"].has("cowhide"), "tailor makes robes and leather")
	# trader: stock, buying and selling
	var trng := RandomNumberGenerator.new()
	trng.seed = 7
	var stock: Array = Game.trader_stock(trng)
	check(stock.size() >= 5, "trader has wares")
	Game.s["trader"]["stock"] = stock
	Game.s["trader"]["left"] = 100.0
	Game.s["trader"]["x"] = play.pp.x + D.TS
	Game.s["trader"]["y"] = play.pp.y
	var price: int = stock[0]["price"]
	Game.remove_from(Game.s["inv"], "coin", Game.count("coin"))
	check(not Game.trader_buy(0), "can't buy without coins")
	Game.add_item("coin", price)
	var want: String = stock[0]["id"]
	var had_w := Game.count(want)
	check(Game.trader_buy(0) and Game.count(want) > had_w and Game.count("coin") == 0, "buying takes coins and gives the item")
	Game.add_item("iron_bar", 3)
	var bi := _find("iron_bar")
	var paid := Game.trader_sell(bi, 3)
	check(paid > 0 and Game.count("coin") == paid, "selling pays coins")
	play.menu.open_tab("trade")
	check(_texts(play.menu.body).contains("For sale"), "trade screen builds")
	play.menu.close()
	Game.s["trader"]["left"] = 0.0
	# bridges: only on water by land; boats can't cross them
	var br_c := Vector2i(40, 40)
	for y in range(38, 43):
		for x in range(38, 45):
			play.world.set_block(x, y, 0)
			play.world.set_ground(x, y, D.gid("water") if x >= 40 else D.gid("hearthstone"))
	check(play.can_bridge(br_c) and not play.can_bridge(Vector2i(42, 40)) and not play.can_bridge(Vector2i(39, 40)), "bridges start at the shore")
	play.world.set_ground(br_c.x, br_c.y, D.gid("bridge"))
	check(play.can_bridge(Vector2i(41, 40)), "bridges extend from bridges")
	play.in_boat = true
	check(play._blocked(br_c.x, br_c.y, true), "a boat can't pass a bridge")
	play.in_boat = false
	check(not play._blocked(br_c.x, br_c.y, true), "you can walk on a bridge")
	# animals are harmless and drop farm goods
	var cow = play.make_mob("cow", play.pp, 0.0)
	check(cow.dmg == 0.0 and D.ENEMIES["hen"].get("lays", "") == "egg", "farm animals are harmless")
	# hidden altars: unknown at first, marked after enough searching
	var boat_hunt: Dictionary = Game.s["hunt"].duplicate()
	Game.s["hunt"] = {}
	check(not Game.altar_hinted(0), "altars start hidden")
	Game.s["hunt"]["0"] = Game.hunt_need(0) + 1.0
	check(Game.altar_hinted(0) and Game.altar_known(play.world.arenas[0]), "Wick marks an altar after a long search")
	Game.s["hunt"] = boat_hunt
	# live systems
	play.mobs.clear()
	play.hazards.clear()
	play.dead_t = 0.0
	play.pp = Vector2(0.5, 3.5) * D.TS
	var foe = play.make_mob("grub", play.pp + Vector2(D.TS * 2.5, 0), 1.0)
	foe.hp = 1.0e6
	foe.mhp = 1.0e6
	play.mobs.append(foe)
	play.mana = 100.0
	play._summon(Game.item("tome_1"))
	check(play.minions.size() >= 1 and play.mana < 100.0, "tome summons a familiar for mana")
	for _n in 120:
		play._minions(0.03, Game.stats())
	check(foe.hp < 1.0e6, "familiar attacks creatures")
	Game.s["eq"]["ranged"] = {"id": "staff_5", "n": 1, "lv": 0}
	Game._dirty = true
	play.mana = 100.0
	play._fire(Game.stats(), foe)
	check(play.shots.size() >= 3 and play.mana < 100.0, "staff casts three bolts for mana")
	play.mana = 0.0
	check(not play._can_fire(), "no casting without mana")
	play.shots.clear()
	play.minions.clear()
	var hp0: float = foe.hp
	var h = PLAY.Haz.new()
	h.p = foe.p
	h.r = 1.8
	h.t = 0.0
	h.kind = "bomb"
	h.dmg = 50.0
	h.a = 1.0
	play._explode(h)
	check(foe.hp < hp0 and play.hazards.any(func(x): return x.kind == "fire"), "fire flask blast hurts and leaves fire")
	play.hazards.clear()
	play.mobs.clear()
	# fishing on a pond next to the player
	var c0: Vector2i = play.tile_of(play.pp)
	for dx in range(1, 4):
		Game.world.set_block(c0.x + dx, c0.y, 0)
		Game.world.set_ground(c0.x + dx, c0.y, D.gid("water"))
	play.face = Vector2.RIGHT
	play.move = Vector2.ZERO
	for hi in Game.HOT:
		Game.s["inv"][hi] = null
	Game.s["inv"][0] = {"id": "rod_2", "n": 1, "lv": 0}
	Game.s["sel"] = 0
	var ring: int = Game.world.ring_at(c0.x + 2, c0.y)
	if D.FISH[ring].is_empty():
		check(true, "no fish in ring 0 (dry biome)")
	else:
		play._start_fish(Game.item("rod_2"))
		check(not play.fish.is_empty(), "casting a line")
	# force a reel in any ring to test the minigame
	play.fish = {"st": "bite", "p": play.pp + Vector2(D.TS * 2, 0), "ring": 1, "pow": 20.0, "rod": "rod_2", "t": 1.0}
	var d0: int = play.drops.size()
	play._fish_tap()
	check(play.fish["st"] == "reel", "hooked a fish")
	for _n in 3:
		play.fish["n"] = play.fish["zone"]
		play._fish_tap()
	check(play.fish.is_empty() and play.drops.size() > d0, "landed a catch")
	Game.s["food"] = 42.5
	Game.world.set_block(5, 5, D.bid("torch"))
	Game.save_game()
	var inv_before: int = Game.count("bronze_bar")
	check(Game.load_game(), "load game")
	check(Game.count("bronze_bar") == inv_before, "inventory survives save")
	check(Game.world.block(5, 5) == D.bid("torch"), "world edit survives save")
	check(absf(float(Game.s["food"]) - 42.5) < 0.01 and Game.s["bg"] == "warden", "hunger and background survive save")
	check(int(Game.s["sk"]["mining"]["lv"]) == D.SKILL_CAP and Game.s["sk"]["mining"]["t"].size() == 8, "skills and talents survive save")
	if had:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.no_save = true
	print("SMOKE DONE, failures: ", fails)
	get_tree().quit()


func _texts(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	return out


func _recipe(out: String) -> Dictionary:
	for r in D.RECIPES:
		if r["out"] == out:
			return r
	return {}


func _find(id: String) -> int:
	for i in Game.INV:
		var it = Game.s["inv"][i]
		if it != null and it["id"] == id:
			return i
	return -1
